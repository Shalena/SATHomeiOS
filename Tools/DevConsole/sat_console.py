"""SAT iPhone LAN console client; Python 3.9+, standard library only."""
import argparse
import asyncio
from collections import deque
from datetime import datetime, timezone
import getpass
import json
import os
from pathlib import Path
import sys
import zlib


class ConsoleError(Exception):
    pass


class SATConsole:
    def __init__(self, host, port=8765, token=None, timeout=10, log=None, on_event=None):
        self.host, self.port, self.token = host, port, token
        self.timeout, self.log, self.on_event = timeout, log, on_event
        self.reader = self.writer = self.task = None
        self.pending = {}
        self.events = deque()
        self.condition = asyncio.Condition()
        self.counter = self.sequence = 0
        self.failure = None

    def _journal(self, direction, message):
        if self.log is None:
            return
        safe = dict(message)
        if safe.get("type") == "auth":
            safe.pop("token", None)
        row = {"time": datetime.now(timezone.utc).isoformat(), "direction": direction, "message": safe}
        self.log.write(json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n")
        self.log.flush()

    async def _send(self, message):
        data = json.dumps(message, separators=(",", ":"), ensure_ascii=False).encode("utf-8") + b"\n"
        if len(data) > 16385:
            raise ConsoleError("Request exceeds the 16 KiB line limit")
        if self.writer is None or self.writer.is_closing():
            raise ConsoleError("Not connected")
        self._journal("tx", message)
        self.writer.write(data)
        await asyncio.wait_for(self.writer.drain(), self.timeout)

    async def _read(self):
        line = await self.reader.readline()
        if not line:
            raise ConsoleError("Control connection closed; pending command outcomes may be unknown")
        if len(line) > 16385 or not line.endswith(b"\n"):
            raise ConsoleError("Invalid or oversized JSONL frame")
        try:
            message = json.loads(line)
        except (ValueError, UnicodeError):
            raise ConsoleError("Invalid JSONL message") from None
        if not isinstance(message, dict):
            raise ConsoleError("Expected JSON object")
        self._journal("rx", message)
        return message

    async def connect(self):
        if self.writer is not None:
            raise ConsoleError("Close the previous connection first")
        self.failure = None
        self.sequence = 0
        self.events.clear()
        try:
            self.reader, self.writer = await asyncio.wait_for(
                asyncio.open_connection(self.host, self.port, limit=16385), self.timeout)
            hello = await asyncio.wait_for(self._read(), self.timeout)
            if hello.get("type") != "hello" or type(hello.get("protocol")) is not int or hello["protocol"] != 1:
                raise ConsoleError("Incompatible console protocol")
            await self._send({"type": "auth", "protocol": 1, "token": self.token})
            auth = await asyncio.wait_for(self._read(), self.timeout)
            if auth.get("type") != "auth" or auth.get("ok") is not True:
                raise ConsoleError("Authentication rejected")
            self.task = asyncio.create_task(self._receive())
        except BaseException:
            await self.close()
            raise
        return self

    async def close(self):
        if self.task:
            self.task.cancel()
            try:
                await self.task
            except asyncio.CancelledError:
                pass
            self.task = None
        if self.writer:
            self.writer.close()
            try:
                await self.writer.wait_closed()
            except (ConnectionError, OSError):
                pass
        self.writer = self.reader = None
        self._fail(ConsoleError("Session closed"))
        async with self.condition:
            self.condition.notify_all()

    def _fail(self, error):
        self.failure = error
        for future in self.pending.values():
            if not future.done():
                future.set_exception(error)

    async def _receive(self):
        try:
            while True:
                message = await self._read()
                if message.get("type") == "response":
                    future = self.pending.get(message.get("id"))
                    if future and not future.done():
                        future.set_result(message)
                elif message.get("type") == "event":
                    seq = message.get("seq")
                    if type(seq) is not int or seq != self.sequence + 1:
                        raise ConsoleError("Event sequence gap or duplicate")
                    self.sequence = seq
                    if self.on_event:
                        self.on_event(message)
                    else:
                        async with self.condition:
                            if len(self.events) >= 1024:
                                raise ConsoleError("Unread event queue overflow")
                            self.events.append(message)
                            self.condition.notify_all()
                else:
                    raise ConsoleError("Server reported a protocol error")
        except (ConsoleError, OSError, ValueError) as error:
            self._fail(ConsoleError(str(error)))
            if self.writer:
                self.writer.close()
            async with self.condition:
                self.condition.notify_all()

    async def request(self, command, args=None, timeout=None):
        if self.failure:
            raise self.failure
        self.counter += 1
        request_id = str(self.counter)
        future = asyncio.get_running_loop().create_future()
        self.pending[request_id] = future
        try:
            await self._send({"type": "request", "id": request_id, "command": command, "args": args or {}})
            response = await asyncio.wait_for(future, timeout or self.timeout)
        finally:
            self.pending.pop(request_id, None)
        if response.get("ok") is not True:
            error = response.get("error", {})
            raise ConsoleError(f"{error.get('code', 'error')}: {error.get('message', 'Request rejected')}")
        return response.get("result", {})

    async def wait_event(self, name, predicate=lambda data: True, timeout=20, after=0):
        async def wait():
            async with self.condition:
                while True:
                    for event in self.events:
                        if event.get("seq", 0) > after and event.get("name") == name and predicate(event.get("data", {})):
                            self.events.remove(event)
                            return event
                    if self.failure:
                        raise self.failure
                    await self.condition.wait()
        return await asyncio.wait_for(wait(), timeout)


async def echo_check(client, device):
    """Enable the existing ESP32 'gatt echo on' via USB before running."""
    state = await client.request("gatt.status", {"device": device})
    if state.get("ready") is not True:
        raise ConsoleError("SAT channel must be ready before the echo check")
    for payload in (b"Hello", bytes(range(256)) * 4):
        start = client.sequence
        result = await client.request("gatt.send", {"device": device, "hex": payload.hex()})
        operation = result["operation"]
        await client.wait_event("gatt.sent", lambda data: data.get("operation") == operation)
        received = await client.wait_event("gatt.received", lambda data: data.get("device") == device and
                                           data.get("hex", "").lower() == payload.hex(), after=start)
        data = received["data"]
        if data.get("size") != len(payload) or data.get("crc32") != f"{zlib.crc32(payload):08x}":
            raise ConsoleError("Echo length or CRC mismatch")
        print(f"Echo matched: {len(payload)} bytes, CRC-32 {data['crc32']}")


async def run(options):
    token = os.environ.get("SAT_CONSOLE_TOKEN") or getpass.getpass("Session token: ")
    log = Path(options.log).open("a", encoding="utf-8")
    show_event = None if options.smoke or options.echo else lambda event: print(json.dumps(event, ensure_ascii=False))
    client = SATConsole(options.host, options.port, token, log=log, on_event=show_event)
    try:
        await client.connect()
        if options.smoke:
            for command in ("console.help", "console.ping", "console.status", "bt.status"):
                print(command, json.dumps(await client.request(command), ensure_ascii=False))
            await client.close()
            await client.connect()
            print("Reconnected:", await client.request("console.ping"))
        elif options.echo:
            await echo_check(client, options.echo)
        else:
            print('Connected. Enter: console.help or gatt.status {"device":"UUID"}. Exit: quit')
            while not client.failure:
                try:
                    line = (await asyncio.to_thread(input, "sat> ")).strip()
                except EOFError:
                    break
                if line in ("quit", "exit"):
                    break
                if not line:
                    continue
                command, _, raw_args = line.partition(" ")
                try:
                    args = json.loads(raw_args) if raw_args.strip() else {}
                    if not isinstance(args, dict):
                        raise ValueError("Arguments must be a JSON object")
                    print(json.dumps(await client.request(command, args), ensure_ascii=False, indent=2))
                except (ConsoleError, ValueError, asyncio.TimeoutError) as error:
                    print(type(error).__name__, str(error) or "Timed out; outcome unknown. Query status before retrying.")
            if client.failure:
                raise client.failure
    finally:
        await client.close()
        log.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("host", help="Wi-Fi IP shown on iPhone")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--log", default="sat-console.jsonl")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--smoke", action="store_true", help="Check commands, close, reconnect and ping")
    mode.add_argument("--echo", metavar="UUID", help="Verify Hello and 1024-byte echo on an already-ready device")
    try:
        asyncio.run(run(parser.parse_args()))
    except (ConsoleError, OSError, asyncio.TimeoutError) as error:
        print(f"Console stopped: {error}", file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        return 130
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
