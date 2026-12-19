"""One-PC iPhone LAN + existing ESP32 USB stand check. No flashing or resets."""
import argparse
import asyncio
from datetime import datetime, timezone
import getpass
import json
import os
from pathlib import Path
import sys
import threading
import zlib

from sat_console import ConsoleError, SATConsole


class Journal:
    def __init__(self, path):
        self.file = Path(path).open("a", encoding="utf-8")
        self.lock = threading.Lock()

    def write(self, text):
        with self.lock:
            self.file.write(text)
            self.file.flush()

    def flush(self):
        pass

    def close(self):
        self.file.close()


class USBLog:
    def __init__(self, journal):
        self.journal = journal

    def write(self, text):
        self.journal.write(json.dumps({"time": datetime.now(timezone.utc).isoformat(),
                                      "source": "esp32.usb", "text": text}) + "\n")

    def flush(self):
        pass


async def run(args):
    # Reuse the supplied stand rather than introducing another serial protocol.
    stand_path = Path(args.handoff_root) / "verification" / "ble_central" / "pc"
    if not (stand_path / "sat_device.py").is_file():
        raise ConsoleError("Cannot find the existing handoff verification/ble_central/pc/sat_device.py")
    sys.path.insert(0, str(stand_path))
    from sat_device import SatDevice

    token = os.environ.get("SAT_CONSOLE_TOKEN") or getpass.getpass("Session token: ")
    journal = Journal(args.log)
    dut = None
    client = SATConsole(args.host, args.port, token=token, log=journal)
    try:
        dut = SatDevice(args.usb_port, USBLog(journal), "00:00:00:00:00:00")
        await asyncio.to_thread(dut.command, "gatt start")
        await asyncio.to_thread(dut.command, "gatt echo off")
        await asyncio.to_thread(dut.advertise)
        await client.connect()
        await client.request("bt.scan.start")
        found = await client.wait_event("bt.devices.updated", lambda data: any(
            d.get("serialNumber") == 1258 and d.get("productID") == 0x0405 and d.get("selectable")
            for d in data.get("devices", [])), timeout=15)
        candidates = [d for d in found["data"]["devices"] if d.get("serialNumber") == 1258 and d.get("selectable")]
        if len(candidates) != 1:
            raise ConsoleError("Reference Discovery candidate is not unique")
        device = candidates[0]["device"]

        async def connect_channel():
            mark = dut.mark()
            start = client.sequence
            await client.request("bt.connect", {"device": device})
            await client.wait_event("gatt.state", lambda data: data.get("device") == device and data.get("ready"), timeout=25, after=start)
            connection, _, _ = await asyncio.to_thread(dut.connected, mark, 10)
            channel = await asyncio.to_thread(dut.opened, mark, connection, 10)
            return channel

        channel = await connect_channel()

        async def exchange(payload):
            crc = f"{zlib.crc32(payload):08x}"
            # iPhone -> ESP32, plus firmware echo for full byte comparison.
            await asyncio.to_thread(dut.command, "gatt echo on")
            mark = dut.mark()
            start = client.sequence
            result = await client.request("gatt.send", {"device": device, "hex": payload.hex()})
            operation = result["operation"]
            await client.wait_event("gatt.sent", lambda data: data.get("operation") == operation, timeout=20)
            echo = await client.wait_event("gatt.received", lambda data: data.get("device") == device and
                                           data.get("hex") == payload.hex(), timeout=20, after=start)
            size, firmware_crc, prefix = await asyncio.to_thread(dut.received, mark, channel, 10)
            if (size, firmware_crc, prefix) != (len(payload), crc, dut.shown(payload)):
                raise ConsoleError("ESP32 length, CRC or prefix mismatch")
            if echo["data"]["size"] != len(payload) or echo["data"]["crc32"] != crc:
                raise ConsoleError("Echo length or CRC mismatch")
            await asyncio.to_thread(dut.tx_result, mark, channel, 40)
            await asyncio.to_thread(dut.command, "gatt echo off")
            # Independent ESP32 -> iPhone message, not attributed to the prior request.
            start = client.sequence
            usb_mark = await asyncio.to_thread(dut.send, channel, payload)
            incoming = await client.wait_event("gatt.received", lambda data: data.get("device") == device and
                                               data.get("hex") == payload.hex(), timeout=40, after=start)
            if incoming["data"]["size"] != len(payload) or incoming["data"]["crc32"] != crc:
                raise ConsoleError("ESP32 -> iPhone payload mismatch")
            kind, size, _, _ = await asyncio.to_thread(dut.tx_result, usb_mark, channel, 40)
            if kind != "sent" or size != len(payload):
                raise ConsoleError("ESP32 transmission failed")
            duplicates = [event for event in client.events if event.get("name") in
                          ("gatt.sent", "gatt.failed", "gatt.unknown") and event.get("data", {}).get("operation") == operation]
            if duplicates:
                raise ConsoleError("Duplicate terminal send result")
            print(f"Both directions verified: {len(payload)} bytes, CRC {crc}")

        await exchange(b"Hello")
        await exchange(bytes(range(256)) * 4)

        # New PC control session must not close an existing BLE channel.
        await client.close()
        await client.connect()
        if not (await client.request("gatt.status", {"device": device})).get("ready"):
            raise ConsoleError("BLE did not survive control-session reconnect")
        mark = dut.mark()
        start = client.sequence
        await client.request("bt.disconnect", {"device": device})
        await client.wait_event("bt.connection.changed", lambda data: data.get("device") == device and
                                data.get("phase") == "disconnected" and not data.get("connected"), timeout=15, after=start)
        await asyncio.to_thread(dut.closed, mark, channel, 10)
        await asyncio.to_thread(dut.advertise)
        channel = await connect_channel()
        await exchange(b"Hello")
        print("Hardware scenario passed; console listener remains enabled on iPhone")
    finally:
        await client.close()
        if dut:
            try:
                await asyncio.to_thread(dut.command, "gatt echo off")
            finally:
                await asyncio.to_thread(dut.close)
        journal.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("host")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--handoff-root", required=True)
    parser.add_argument("--usb-port", required=True)
    parser.add_argument("--log", default="sat-hardware.jsonl")
    try:
        asyncio.run(run(parser.parse_args()))
    except (ConsoleError, OSError, asyncio.TimeoutError, ImportError) as error:
        print(f"Hardware check stopped: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
