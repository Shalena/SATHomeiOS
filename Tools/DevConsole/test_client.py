import asyncio
import io
import json
import unittest

from sat_console import ConsoleError, SATConsole


class ClientTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.auths = 0
        self.requests = []
        self.server = await asyncio.start_server(self.serve, "127.0.0.1", 0)
        self.port = self.server.sockets[0].getsockname()[1]
        self.peers = set()

    async def asyncTearDown(self):
        for peer in self.peers:
            peer.close()
        self.server.close()
        await self.server.wait_closed()

    async def serve(self, reader, writer):
        self.peers.add(writer)
        try:
            writer.write(b'{"type":"hel')
            await writer.drain()
            await asyncio.sleep(0)
            writer.write(b'lo","protocol":1}\n')
            await writer.drain()
            auth = json.loads(await reader.readline())
            self.auths += 1
            ok = auth.get("token") == "short"
            writer.write(json.dumps({"type": "auth", "ok": ok}).encode() + b"\n")
            await writer.drain()
            if not ok:
                return
            sequence = 0
            while line := await reader.readline():
                request = json.loads(line)
                self.requests.append(request)
                name = request["command"]
                if name == "drop":
                    return
                if name == "timeout":
                    continue
                if name == "oversize":
                    writer.write(b"x" * 17000 + b"\n")
                    await writer.drain()
                    continue
                if name == "event":
                    sequence += 1
                    event = {"type": "event", "name": "gatt.received", "seq": sequence,
                             "data": {"hex": "0080ff", "size": 3}}
                    writer.write(json.dumps(event).encode() + b"\n")
                response = {"type": "response", "id": request["id"], "ok": True, "result": {"pong": True}}
                writer.write(json.dumps(response).encode() + b"\n")
                await writer.drain()
        except (ConnectionError, ValueError):
            pass
        finally:
            writer.close()
            await writer.wait_closed()
            self.peers.discard(writer)

    def client(self, **kwargs):
        return SATConsole("127.0.0.1", self.port, token=kwargs.pop("token", "short"), **kwargs)

    async def test_event_before_response_is_available_and_reconnect_authenticates(self):
        client = self.client()
        try:
            await client.connect()
            self.assertTrue((await client.request("event"))["pong"])
            event = await client.wait_event("gatt.received", lambda data: data["hex"] == "0080ff", timeout=1)
            self.assertEqual(event["seq"], 1)
            await client.close()
            await client.connect()
            await client.request("event")
            self.assertEqual((await client.wait_event("gatt.received", timeout=1))["seq"], 1)
            self.assertEqual(self.auths, 2)
        finally:
            await client.close()

    async def test_auth_token_is_not_written_to_journal(self):
        log = io.StringIO()
        client = self.client(token="do-not-log-me", log=log)
        with self.assertRaisesRegex(ConsoleError, "Authentication rejected"):
            await client.connect()
        self.assertNotIn("do-not-log-me", log.getvalue())
        self.assertNotIn('"token"', log.getvalue())

    async def test_timeout_does_not_repeat_a_command(self):
        client = self.client(timeout=0.2)
        try:
            await client.connect()
            with self.assertRaises(asyncio.TimeoutError):
                await client.request("timeout")
            self.assertEqual(len(self.requests), 1)
            self.assertTrue((await client.request("console.ping"))["pong"])
        finally:
            await client.close()

    async def test_disconnect_fails_pending_request_and_fresh_session_works(self):
        client = self.client()
        try:
            await client.connect()
            with self.assertRaisesRegex(ConsoleError, "outcomes may be unknown"):
                await client.request("drop")
            await client.close()
            await client.connect()
            self.assertTrue((await client.request("console.ping"))["pong"])
        finally:
            await client.close()

    async def test_oversized_server_frame_fails_session(self):
        client = self.client()
        try:
            await client.connect()
            with self.assertRaises(ConsoleError):
                await client.request("oversize")
        finally:
            await client.close()


if __name__ == "__main__":
    unittest.main()
