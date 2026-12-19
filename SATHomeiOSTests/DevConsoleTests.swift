#if DEBUG
import Foundation
import Testing
@testable import SATHomeiOS

@MainActor
struct DevConsoleTests {
    private func auth(_ token: String = "short") throws -> Data {
        try DevValue.object(["type": .string("auth"), "protocol": .integer(1), "token": .string(token)]).line()
    }

    private func request(_ name: String, args: DevValue = .object([:]), id: String = "42") throws -> Data {
        try DevValue.object(["type": .string("request"), "id": .string(id),
                             "command": .string(name), "args": args]).line()
    }

    @Test func jsonlHandlesPartialUTF8AndCoalescedLines() throws {
        let first = try DevValue.object(["text": .string("Привіт")]).line()
        let second = try DevValue.object(["n": .integer(2)]).line()
        let wire = first + second
        for split in 0...wire.count {
            var parser = DevJSONL()
            let lines = try parser.append(Data(wire.prefix(split))) + parser.append(Data(wire.dropFirst(split)))
            #expect(lines.count == 2)
            #expect(try JSONDecoder().decode(DevValue.self, from: lines[0])["text"] == .string("Привіт"))
            #expect(try JSONDecoder().decode(DevValue.self, from: lines[1])["n"] == .integer(2))
        }
    }

    @Test func lineLimitAppliesToCompleteAndPartialFrames() throws {
        var parser = DevJSONL()
        #expect(try parser.append(Data(repeating: 32, count: DevJSONL.lineLimit)).isEmpty)
        #expect(throws: DevFault.self) { try parser.append(Data([32])) }
        var exact = DevJSONL()
        #expect(try exact.append(Data(repeating: 32, count: DevJSONL.lineLimit) + Data([10])).count == 1)
        var single = DevJSONL()
        #expect(throws: DevFault.self) {
            try single.append(Data(repeating: 32, count: DevJSONL.lineLimit + 1) + Data([10]))
        }
    }

    @Test func commandsCannotRunBeforeAuthentication() throws {
        let console = DevConsole()
        var calls = 0
        console.register(.init(name: "test.action", description: "Action", arguments: []) { _ in
            calls += 1
            return .object([:])
        })
        var outputs: [DevValue] = []
        var closed = false
        let session = DevSession(token: "short", console: console, output: { outputs.append($0) }, close: { closed = true })
        session.receive(try request("test.action") + auth() + request("test.action"))
        #expect(calls == 0)
        #expect(closed)
        #expect(!session.authenticated)
        #expect(outputs.count == 1)
        #expect(outputs[0]["error"]["code"] == .string("authentication_failed"))
    }

    @Test func wrongTokenAndVersionCloseOnlyTheirSession() throws {
        let console = DevConsole()
        for value in [
            DevValue.object(["type": .string("auth"), "protocol": .integer(1), "token": .string("wrong")]),
            DevValue.object(["type": .string("auth"), "protocol": .integer(2), "token": .string("short")])
        ] {
            var closed = false
            let session = DevSession(token: "short", console: console, output: { _ in }, close: { closed = true })
            session.receive(try value.line())
            #expect(closed)
            #expect(!session.authenticated)
        }
        let fresh = DevSession(token: "short", console: console, output: { _ in }, close: {})
        fresh.receive(try auth())
        #expect(fresh.authenticated)
    }

    @Test func responsesCorrelateAndRejectUnknownCommandsAndInvalidArgs() throws {
        let console = DevConsole()
        var calls = 0
        console.register(.init(name: "test.action", description: "Action",
                               arguments: [.init(name: "device", kind: .string, description: "UUID")]) { _ in
            calls += 1
            return .bool(true)
        })
        var outputs: [DevValue] = []
        let session = DevSession(token: "short", console: console, output: { outputs.append($0) }, close: {})
        session.receive(try auth())
        session.receive(try request("missing", id: "1") +
                        request("test.action", args: .object(["device": .number(1)]), id: "2") +
                        request("test.action", args: .object(["device": .string("uuid"), "extra": .bool(true)]), id: "3") +
                        request("console.ping", id: "4"))
        #expect(calls == 0)
        #expect(outputs.dropFirst().map { $0["id"] } == ["1", "2", "3", "4"].map(DevValue.string))
        #expect(outputs[1]["error"]["code"] == .string("unknown_command"))
        #expect(outputs[2]["error"]["code"] == .string("invalid_arguments"))
        #expect(outputs[3]["error"]["code"] == .string("invalid_arguments"))
        #expect(outputs[4]["result"]["pong"] == .bool(true))
    }

    @Test func responsePrecedesSynchronousEventsAndReconnectResetsSequence() throws {
        let console = DevConsole()
        var outputs: [DevValue] = []
        let session = DevSession(token: "short", console: console, output: { outputs.append($0) }, close: {})
        console.register(.init(name: "test.event", description: "Event", arguments: []) { _ in
            session.event("test.done", data: .object([:]))
            return .object(["accepted": .bool(true)])
        })
        session.receive(try auth() + request("test.event"))
        #expect(outputs.map { $0["type"] } == ["auth", "response", "event"].map(DevValue.string))
        #expect(outputs.last?["seq"] == .integer(1))
        session.invalidate()
        session.receive(try request("console.ping"))
        session.event("old.result", data: .null)
        #expect(outputs.count == 3)
        let fresh = DevSession(token: "short", console: console, output: { outputs.append($0) }, close: {})
        fresh.receive(try auth())
        fresh.event("new.event", data: .null)
        #expect(fresh.id != session.id)
        #expect(outputs.last?["seq"] == .integer(1))
    }

    @Test func malformedJSONIsRejectedAndOversizeClosesSession() throws {
        var outputs: [DevValue] = []
        var closed = false
        let session = DevSession(token: "short", console: DevConsole(), output: { outputs.append($0) }, close: { closed = true })
        session.receive(try auth())
        session.receive(Data("not json\n".utf8))
        #expect(outputs.last?["error"]["code"] == .string("invalid_json"))
        session.receive(try request("console.ping"))
        #expect(outputs.last?["result"]["pong"] == .bool(true))
        session.receive(Data(repeating: 32, count: DevJSONL.lineLimit + 1))
        #expect(closed)
        #expect(outputs.last?["type"] == .string("error"))
    }

    @Test func transportClosureStopsPipelinedCommandsAndAuthenticationCallback() throws {
        let console = DevConsole()
        var calls = 0
        console.register(.init(name: "test.action", description: "Action", arguments: []) { _ in
            calls += 1
            return .null
        })
        var session: DevSession?
        session = DevSession(token: "short", console: console, output: { value in
            if value["type"] == .string("response") { session?.invalidate() }
        }, close: {})
        session?.receive(try auth() + request("test.action") + request("test.action"))
        #expect(calls == 1)
        var authenticating: DevSession?
        var callbacks = 0
        authenticating = DevSession(token: "short", console: console, output: { _ in
            authenticating?.invalidate()
        }, close: {})
        authenticating?.didAuthenticate = { callbacks += 1 }
        authenticating?.receive(try auth())
        #expect(callbacks == 0)
        session = nil
        authenticating = nil
    }

    @Test func outboxBoundsIncludeTheInFlightMessage() throws {
        var outbox = DevOutbox()
        let frame = Data(repeating: 1, count: 16384)
        for _ in 0..<16 { try outbox.append(frame) }
        #expect(outbox.byteCount == DevOutbox.byteLimit)
        #expect(throws: DevFault.self) { try outbox.append(Data([10])) }
        outbox.removeFirst()
        try outbox.append(frame)
        #expect(outbox.byteCount == DevOutbox.byteLimit)
        var many = DevOutbox()
        for _ in 0..<DevOutbox.messageLimit { try many.append(Data([10])) }
        #expect(throws: DevFault.self) { try many.append(Data([10])) }
    }

    @Test func independentModuleRegistersTypedOptionalArguments() throws {
        let console = DevConsole()
        console.addModule("diagnostics")
        console.register(.init(name: "diagnostics.sample", description: "Example independent module", arguments: [
            .init(name: "count", kind: .number, description: "Sample count"),
            .init(name: "verbose", kind: .boolean, description: "Detailed results", required: false)
        ]) { args in .object(args) })
        #expect(try console.execute("diagnostics.sample", args: ["count": .integer(2)])["count"] == .integer(2))
        #expect(throws: DevFault.self) {
            try console.execute("diagnostics.sample", args: ["count": .string("2")])
        }
        #expect(try console.execute("console.status", args: [:])["modules"] ==
                .array([.string("console"), .string("diagnostics")]))
    }

    @Test func binaryEncodingAndCRCMatchPythonVectors() {
        #expect(DevBytes.crc32(Data("Hello".utf8)) == "f7d18982")
        #expect(DevBytes.crc32(Data("123456789".utf8)) == "cbf43926")
        let data = Data((0..<1024).map { UInt8(truncatingIfNeeded: $0) })
        #expect(DevBytes.decode(DevBytes.hex(data)) == data)
        #expect(DevBytes.decode("00FF80") == Data([0, 255, 128]))
        #expect(DevBytes.decode("GG") == nil)
        #expect(DevBytes.decode("a") == nil)
        #expect(DevBytes.decode(String(repeating: "00", count: 1025)) == nil)
    }
}
#endif
