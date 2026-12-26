#if DEBUG
import Foundation
import Testing
@testable import SATHomeiOS

// SC-003: SAT protocol encoding, fragments, client and Wi-Fi commands.
// Vectors: Sandbox/SAT_Mobile_Integration/iPhone_First_Test.md (rows 1–5, 7–13)
// and Time_API.md; extra Wi-Fi vectors computed by the document rules (task part 1).

private func bytes(_ text: String) -> Data {
    guard let data = SATHex.data(text) else { fatalError("bad hex: \(text)") }
    return data
}

private func singleFragment(_ message: Data) -> Data {
    SATMessageAssembly.fragment(message: message, offset: 0, end: message.count)
}

private func fragments(_ message: Data, payload: Int) -> [Data] {
    stride(from: 0, to: message.count, by: payload).map {
        SATMessageAssembly.fragment(message: message, offset: $0, end: min($0 + payload, message.count))
    }
}

private func assemble(_ parts: [Data]) throws -> Data? {
    var assembly = SATMessageAssembly()
    var result: Data?
    for part in parts { result = try assembly.accept(part) }
    return result
}

private func response(_ message: Data, id: UInt16, subsystem: UInt8, operation: UInt8) throws -> SATProtocolResponse {
    try SATProtocolResponse.decode(message, for: SATProtocolRequest(requestID: id, subsystem: subsystem,
                                                                   operation: operation, body: Data()))
}

private func wifi(_ message: String, id: UInt16) throws -> SATProtocolResponse {
    try response(bytes(message), id: id, subsystem: SATSubsystem.commands, operation: SATOperation.invoke)
}

// MARK: - iPhone_First_Test.md

struct FirstTestRow: Sendable, CustomTestStringConvertible {
    let number: Int
    let requestID: UInt16
    let subsystem: UInt8
    let operation: UInt8
    let body: String
    let write: String
    let reply: String
    let result: UInt8
    let replyBody: String

    var testDescription: String { "row \(number)" }
}

private let firstTestRows: [FirstTestRow] = [
    FirstTestRow(number: 1, requestID: 1, subsystem: 4, operation: 0x01, body: "",
                 write: "06 80 06 00 01 00 04 01", reply: "09 80 09 00 01 00 04 81 00 01 03",
                 result: 0, replyBody: "01 03"),
    FirstTestRow(number: 2, requestID: 2, subsystem: 4, operation: 0x02, body: "03",
                 write: "07 80 07 00 02 00 04 02 03", reply: "09 80 09 00 02 00 04 82 00 01 02",
                 result: 0, replyBody: "01 02"),
    FirstTestRow(number: 3, requestID: 3, subsystem: 4, operation: 0x04, body: "03 00",
                 write: "08 80 08 00 03 00 04 04 03 00", reply: "0B 80 0B 00 03 00 04 84 00 01 02 02 01",
                 result: 0, replyBody: "01 02 02 01"),
    FirstTestRow(number: 4, requestID: 4, subsystem: 1, operation: 0x05, body: "03 09",
                 write: "08 80 08 00 04 00 01 05 03 09", reply: "0B 80 0B 00 04 00 01 85 00 0C 00 00 00",
                 result: 0, replyBody: "0C 00 00 00"),
    FirstTestRow(number: 5, requestID: 5, subsystem: 4, operation: 0x0A, body: "01 01",
                 write: "08 80 08 00 05 00 04 0A 01 01",
                 reply: "1A 80 1A 00 05 00 04 8A 00 01 00 00 00 00 00 00 FF 00 00 00 00 00 00 00 00 00 00 00",
                 result: 0, replyBody: "01 00 00 00 00 00 00 FF 00 00 00 00 00 00 00 00 00 00 00"),
    FirstTestRow(number: 7, requestID: 7, subsystem: 4, operation: 0x0A, body: "03 01",
                 write: "08 80 08 00 07 00 04 0A 03 01", reply: "0F 80 0F 00 07 00 04 8A 06 00 00 00 00 00 00 00 00",
                 result: 6, replyBody: "00 00 00 00 00 00 00 00"),
    FirstTestRow(number: 8, requestID: 8, subsystem: 1, operation: 0x08, body: "03 01 00",
                 write: "09 80 09 00 08 00 01 08 03 01 00", reply: "07 80 07 00 08 00 01 88 00",
                 result: 0, replyBody: ""),
    FirstTestRow(number: 9, requestID: 9, subsystem: 4, operation: 0x0A, body: "03 02 80 29 37 6A 00 00 00 00",
                 write: "10 80 10 00 09 00 04 0A 03 02 80 29 37 6A 00 00 00 00", reply: "07 80 07 00 09 00 04 8A 00",
                 result: 0, replyBody: ""),
    // Row 10 in the table is incomplete; the full reply is from Time_API.md.
    FirstTestRow(number: 10, requestID: 0x0A, subsystem: 4, operation: 0x0A, body: "03 01",
                 write: "08 80 08 00 0A 00 04 0A 03 01",
                 reply: "0F 80 0F 00 0A 00 04 8A 00 80 29 37 6A 00 00 00 00",
                 result: 0, replyBody: "80 29 37 6A 00 00 00 00"),
    FirstTestRow(number: 11, requestID: 0x0B, subsystem: 1, operation: 0x08, body: "03 01 01",
                 write: "09 80 09 00 0B 00 01 08 03 01 01", reply: "07 80 07 00 0B 00 01 88 00",
                 result: 0, replyBody: "")
]

struct SATProtocolMessageTests {
    @Test(arguments: firstTestRows)
    func firstTestRow(_ row: FirstTestRow) throws {
        let request = SATProtocolRequest(requestID: row.requestID, subsystem: row.subsystem,
                                         operation: row.operation, body: bytes(row.body))
        #expect(singleFragment(request.encoded) == bytes(row.write))
        let message = try #require(try assemble([bytes(row.reply)]))
        let reply = try SATProtocolResponse.decode(message, for: request)
        #expect(reply.result.rawValue == row.result)
        #expect(reply.body == bytes(row.replyBody))
    }

    @Test func row5StatusWithoutConnection() throws {
        let message = try #require(try assemble([bytes(firstTestRows[4].reply)]))
        let status = try WiFiProtocolCoding.status(try response(message, id: 5, subsystem: 4, operation: 0x0A))
        #expect(status == WiFiStatus(ready: true, operation: .none, associated: false))
        #expect(status.profile == -1)
    }

    @Test func rows9And10UnixTime() throws {
        var writer = SATByteWriter()
        writer.i64(0x6A37_2980)
        #expect(writer.data == bytes("80 29 37 6A 00 00 00 00"))
        var reader = SATByteReader(bytes("80 29 37 6A 00 00 00 00"))
        #expect(try reader.i64() == 0x6A37_2980)
    }

    @Test func row12MalformedLength() throws {
        // The request is broken on purpose: START says 6 bytes, Length says 9.
        let write = bytes("06 80 09 00 0C 00 04 01")
        #expect(write.count == 8)
        let request = SATProtocolRequest(requestID: 0x0C, subsystem: 4, operation: 0x01, body: Data())
        let message = try #require(try assemble([bytes("07 80 07 00 0C 00 04 81 85")]))
        let reply = try SATProtocolResponse.decode(message, for: request)
        #expect(reply.result == .malformed)
        #expect(reply.body.isEmpty)
        #expect(throws: WiFiCallError.protocolRefused(0x85)) { try WiFiProtocolCoding.body(of: reply) }
    }

    @Test func row13RequestInTwoWrites() throws {
        let request = SATProtocolRequest(requestID: 0x0D, subsystem: 4, operation: 0x01, body: Data())
        #expect(fragments(request.encoded, payload: 3) == [bytes("06 80 06 00 0D"), bytes("03 00 00 04 01")])
        let message = try #require(try assemble([bytes("09 80 09 00 0D 00 04 81 00 01 03")]))
        #expect(try SATProtocolResponse.decode(message, for: request).body == bytes("01 03"))
    }

    // MARK: Assembly

    @Test func sameResponseFromDifferentFragmentSizes() throws {
        let message = bytes("27 00 13 00 04 8A 00 02 00 03 00 53 41 54 20 44 65 6D 6F 00 D0 00 02 00 00 00 00 10 01 00 B2 03 02 00 00 00 00 1F 01")
        for payload in [1, 2, 5, 18, 38, 39, 251] {
            #expect(try assemble(fragments(message, payload: payload)) == message, "payload \(payload)")
        }
    }

    @Test func continuationWithoutStartIsRejected() {
        var assembly = SATMessageAssembly()
        #expect(throws: SATMessageAssembly.FragmentError.self) { try assembly.accept(bytes("03 00 00 04 01")) }
    }

    @Test func wrongOffsetIsRejected() throws {
        var assembly = SATMessageAssembly()
        #expect(try assembly.accept(bytes("06 80 06 00 0D")) == nil)
        #expect(throws: SATMessageAssembly.FragmentError.self) { try assembly.accept(bytes("04 00 00 04 01")) }
    }

    @Test func excessLengthIsRejected() throws {
        var assembly = SATMessageAssembly()
        #expect(try assembly.accept(bytes("06 80 06 00 0D")) == nil)
        #expect(throws: SATMessageAssembly.FragmentError.self) { try assembly.accept(bytes("03 00 00 04 01 FF")) }
    }

    @Test func breakInTheMiddleDropsThePartialMessage() throws {
        var assembly = SATMessageAssembly()
        #expect(try assembly.accept(bytes("06 80 06 00 0D")) == nil)
        // A broken channel discards the assembly; the rest alone is invalid.
        assembly = SATMessageAssembly()
        #expect(throws: SATMessageAssembly.FragmentError.self) { try assembly.accept(bytes("03 00 00 04 01")) }
        // A new START replaces an unfinished message.
        var replaced = SATMessageAssembly()
        #expect(try replaced.accept(bytes("06 80 06 00 0D")) == nil)
        #expect(try replaced.accept(bytes("06 80 06 00 0E 00 04 01")) == bytes("06 00 0E 00 04 01"))
    }

    // MARK: Scan of 16 networks

    @Test func scanOf16NetworksInSeveralFragments() throws {
        var body = SATByteWriter()
        body.u16(16)
        body.u16(19)
        for index in 0..<16 {
            let ssid: Data = switch index {
            case 0: Data()
            case 1: Data([0xFF, 0xFE, 0x41])
            default: Data("Net \(index)".utf8)
            }
            body.string(ssid)
            body.u8(UInt8(bitPattern: Int8(-40 - index)))
            body.u8(3)
            body.bytes(Data([2, 0, 0, 0, 0, UInt8(0x10 + index)]))
            body.u8(UInt8([1, 6, 11][index % 3]))
        }
        var message = SATByteWriter()
        message.u16(UInt16(7 + body.data.count))
        message.u16(0x13)
        message.u8(4)
        message.u8(0x8A)
        message.u8(0)
        message.bytes(body.data)
        let assembled = try #require(try assemble(fragments(message.data, payload: 18)))
        let outcome = try WiFiProtocolCoding.scan(try response(assembled, id: 0x13, subsystem: 4, operation: 0x0A))
        guard case let .found(points, total) = outcome else {
            Issue.record("expected found")
            return
        }
        #expect(points.count == 16)
        #expect(total == 19)
        #expect(points[0].ssid.isEmpty)
        #expect(points[1].ssid == Data([0xFF, 0xFE, 0x41]))
        #expect(WiFiText.ssid(points[1].ssid) == "HEX FF FE 41")
        #expect(points[15].bssid == [2, 0, 0, 0, 0, 0x1F])
        #expect(points[15].channel == 1)
        #expect(points[15].rssi == -55)
    }

    // MARK: Extra Wi-Fi vectors

    @Test func addProfileVectors() throws {
        let request = SATProtocolRequest(
            requestID: 0x10, subsystem: 4, operation: 0x0A,
            body: WiFiProtocolCoding.invokeBody(.addProfile, request: WiFiProtocolCoding.addProfileRequest(
                ssid: Data("SAT Demo".utf8), password: "12345678")))
        #expect(request.encoded == bytes("1A 00 10 00 04 0A 01 06 53 41 54 20 44 65 6D 6F 00 31 32 33 34 35 36 37 38 00"))
        let added = try WiFiProtocolCoding.addProfile(try wifi("09 00 10 00 04 8A 00 00 00", id: 0x10))
        #expect(added.result == .added && added.slot == 0)
        let duplicate = try WiFiProtocolCoding.addProfile(try wifi("09 00 10 00 04 8A 06 02 00", id: 0x10))
        #expect(duplicate.result == .duplicateSSID && duplicate.slot == nil)
    }

    @Test func connectVectors() throws {
        let request = SATProtocolRequest(requestID: 0x11, subsystem: 4, operation: 0x0A,
                                         body: WiFiProtocolCoding.invokeBody(.connect, request: Data([0])))
        #expect(request.encoded == bytes("09 00 11 00 04 0A 01 03 00"))
        #expect(try WiFiProtocolCoding.connect(try wifi("0B 00 11 00 04 8A 00 00 00 00 00", id: 0x11)) == 0)
        #expect(try WiFiProtocolCoding.connect(try wifi("0B 00 11 00 04 8A 06 03 01 00 00", id: 0x11)) == 0x103)
    }

    @Test func statusConnectedVector() throws {
        let status = try WiFiProtocolCoding.status(try wifi(
            "22 00 12 00 04 8A 00 01 00 01 C0 00 02 46 00 53 41 54 20 44 65 6D 6F 00 02 00 00 00 00 10 D0 01 00 00", id: 0x12))
        #expect(status == WiFiStatus(ready: true, operation: .none, associated: true, ip: [192, 0, 2, 70],
                                     profile: 0, ssid: Data("SAT Demo".utf8), bssid: [2, 0, 0, 0, 0, 0x10],
                                     rssi: -48, rssiValid: true, disconnectReason: 0))
    }

    @Test func scanVectors() throws {
        let outcome = try WiFiProtocolCoding.scan(try wifi(
            "27 00 13 00 04 8A 00 02 00 03 00 53 41 54 20 44 65 6D 6F 00 D0 00 02 00 00 00 00 10 01 00 B2 03 02 00 00 00 00 1F 01",
            id: 0x13))
        #expect(outcome == .found(accessPoints: [
            WiFiAccessPoint(ssid: Data("SAT Demo".utf8), rssi: -48, auth: 0, bssid: [2, 0, 0, 0, 0, 0x10], channel: 1),
            WiFiAccessPoint(ssid: Data(), rssi: -78, auth: 3, bssid: [2, 0, 0, 0, 0, 0x1F], channel: 1)
        ], total: 3))
        #expect(try WiFiProtocolCoding.scan(try wifi("0B 00 13 00 04 8A 06 00 00 00 00", id: 0x13)) == .failed)
    }

    @Test func connectionErrorVectors() throws {
        let request = SATProtocolRequest(requestID: 0x14, subsystem: 3, operation: 0x05,
                                         body: WiFiProtocolCoding.errorReadBody(source: 5))
        #expect(request.encoded == bytes("08 00 14 00 03 05 01 05"))
        let reply = try SATProtocolResponse.decode(bytes("09 00 14 00 03 85 00 04 04"), for: request)
        let point = try WiFiProtocolCoding.errorPoint(reply)
        #expect(point.type == 4 && point.state == WiFiErrorState.timeout)
    }

    @Test func disconnectHasNoBody() throws {
        #expect(try WiFiProtocolCoding.disconnect(try wifi("07 00 01 00 04 8A 00", id: 1)) == true)
        #expect(try WiFiProtocolCoding.disconnect(try wifi("07 00 01 00 04 8A 06", id: 1)) == false)
    }

    // MARK: Corrupted responses

    private static let connected = "22 00 12 00 04 8A 00 01 00 01 C0 00 02 46 00 53 41 54 20 44 65 6D 6F 00 02 00 00 00 00 10 D0 01 00 00"

    @Test func wrongLengthIsDiscarded() {
        #expect(throws: SATDecodeError.lengthMismatch) {
            try wifi("23" + Self.connected.dropFirst(2), id: 0x12)
        }
    }

    @Test func foreignRequestIDIsDiscarded() {
        #expect(throws: SATDecodeError.requestIDMismatch) { try wifi(Self.connected, id: 0x13) }
    }

    @Test func unknownResultIsDiscarded() {
        #expect(throws: SATDecodeError.unknownResult(0x07)) { try wifi("07 00 12 00 04 8A 07", id: 0x12) }
    }

    @Test func boolMustBeZeroOrOne() throws {
        var raw = Array(bytes(Self.connected))
        raw[7] = 0x02
        let reply = try response(Data(raw), id: 0x12, subsystem: 4, operation: 0x0A)
        #expect(throws: SATDecodeError.invalidBool(2)) { try WiFiProtocolCoding.status(reply) }
    }

    @Test func unknownOperationInStatusIsDiscarded() throws {
        var raw = Array(bytes(Self.connected))
        raw[8] = 0x03
        let reply = try response(Data(raw), id: 0x12, subsystem: 4, operation: 0x0A)
        #expect(throws: SATDecodeError.self) { try WiFiProtocolCoding.status(reply) }
    }

    @Test func stringWithoutTerminatorIsDiscarded() throws {
        let reply = try wifi("0A 00 12 00 04 8A 00 00 41 42", id: 0x12)
        #expect(throws: SATDecodeError.unterminatedString) { try WiFiProtocolCoding.readProfile(reply) }
    }

    @Test func scanCountAbove16IsDiscarded() throws {
        let reply = try wifi("0B 00 13 00 04 8A 00 11 00 11 00", id: 0x13)
        #expect(throws: SATDecodeError.self) { try WiFiProtocolCoding.scan(reply) }
    }

    @Test func trailingBytesAreDiscarded() throws {
        let reply = try wifi("0C 00 11 00 04 8A 00 00 00 00 00 FF", id: 0x11)
        #expect(throws: SATDecodeError.trailingBytes) { try WiFiProtocolCoding.connect(reply) }
    }

    @Test func accessResultsMapToCallErrors() throws {
        #expect(throws: WiFiCallError.denied) { try WiFiProtocolCoding.body(of: try wifi("07 00 01 00 04 8A 02", id: 1)) }
        #expect(throws: WiFiCallError.notFound) { try WiFiProtocolCoding.body(of: try wifi("07 00 01 00 04 8A 01", id: 1)) }
        #expect(throws: WiFiCallError.rejected) { try WiFiProtocolCoding.body(of: try wifi("07 00 01 00 04 8A 05", id: 1)) }
        #expect(throws: WiFiCallError.unexpectedResult(0x40)) { try WiFiProtocolCoding.body(of: try wifi("07 00 01 00 04 8A 40", id: 1)) }
        #expect(throws: WiFiCallError.unsupported) { try WiFiProtocolCoding.body(of: try wifi("07 00 01 00 04 8A 03", id: 1)) }
    }

    // MARK: ATT 0x80

    @Test func busyRetryRepeatsTheSameFragmentFor20Seconds() throws {
        let message = bytes("1A 00 10 00 04 0A 01 06 53 41 54 20 44 65 6D 6F 00 31 32 33 34 35 36 37 38 00")
        var transfer = SATPendingWrite(message: message, messageID: UUID(), isProtocol: true)
        transfer.fragment = SATMessageAssembly.fragment(message: message, offset: 18, end: message.count)
        transfer.offset = message.count
        let start = Date(timeIntervalSince1970: 1000)
        let first = try #require(SATBusyRetry.next(after: transfer, now: start))
        #expect(first.fragment == transfer.fragment)
        #expect(first.offset == transfer.offset)
        let later = try #require(SATBusyRetry.next(after: first, now: start.addingTimeInterval(19.9)))
        #expect(later.fragment == transfer.fragment)
        #expect(SATBusyRetry.next(after: later, now: start.addingTimeInterval(20)) == nil)
    }
}

// MARK: - Client

@MainActor
private final class FakeTransport {
    var sent: [Data] = []
    func send(_ message: Data) -> Bool {
        sent.append(message)
        return true
    }
}

@MainActor
private final class ManualSleeper {
    private(set) var durations: [Duration] = []
    private var waiters: [CheckedContinuation<Void, Error>] = []

    func sleep(_ duration: Duration) async throws {
        durations.append(duration)
        try await withCheckedThrowingContinuation { waiters.append($0) }
    }

    func fireAll() {
        let ready = waiters
        waiters.removeAll()
        ready.forEach { $0.resume() }
    }
}

@MainActor
private func pump() async {
    for _ in 0..<20 { await Task.yield() }
}

/// A well-formed reply to a sent message.
private func reply(to message: Data, result: UInt8 = 0, body: Data = Data()) throws -> Data {
    let header = try #require(SATProtocolHeader(message))
    var writer = SATByteWriter()
    writer.u16(UInt16(7 + body.count))
    writer.u16(header.requestID)
    writer.u8(header.subsystem)
    writer.u8(header.operation | 0x80)
    writer.u8(result)
    writer.bytes(body)
    return writer.data
}

@MainActor
struct SATProtocolClientTests {
    private let transport = FakeTransport()
    private let sleeper = ManualSleeper()
    private let log = SATProtocolLog()

    private func makeClient() -> SATProtocolClient {
        let transport = self.transport
        let sleeper = self.sleeper
        return SATProtocolClient(send: { transport.send($0) }, sleep: { try await sleeper.sleep($0) }, log: log)
    }

    private func start(_ client: SATProtocolClient, name: String = "status",
                       deadline: Duration = SATProtocolClient.Deadline.standard) -> Task<SATProtocolResponse, Error> {
        Task { try await client.request(subsystem: 4, operation: 0x0A, body: Data([1, 1]), name: name, deadline: deadline) }
    }

    private func accept(_ client: SATProtocolClient) {
        client.handle(.fragmentWritten(Data(), isLast: true))
        client.handle(.messageAccepted)
    }

    @Test func queueSendsOneRequestAtATime() async throws {
        let client = makeClient()
        let first = start(client)
        let second = start(client)
        await pump()
        #expect(transport.sent.count == 1)
        #expect(client.isBusy)
        accept(client)
        client.handle(.messageReceived(try reply(to: transport.sent[0])))
        #expect(try await first.value.requestID == 1)
        await pump()
        #expect(transport.sent.count == 2)
        accept(client)
        client.handle(.messageReceived(try reply(to: transport.sent[1])))
        #expect(try await second.value.requestID == 2)
        await pump()
        #expect(!client.isBusy)
        sleeper.fireAll()
    }

    @Test func requestIDWrapsTo1() async throws {
        let client = makeClient()
        client.nextRequestID = UInt16.max
        let last = start(client)
        await pump()
        client.handle(.messageReceived(try reply(to: transport.sent[0])))
        #expect(try await last.value.requestID == UInt16.max)
        let wrapped = start(client)
        await pump()
        client.handle(.messageReceived(try reply(to: transport.sent[1])))
        #expect(try await wrapped.value.requestID == 1)
    }

    @Test func deadlineStartsWhenTheLastFragmentIsAccepted() async throws {
        let client = makeClient()
        let task = start(client)
        await pump()
        #expect(sleeper.durations.isEmpty)
        accept(client)
        await pump()
        #expect(sleeper.durations == [.seconds(20)])
        sleeper.fireAll()
        await #expect(throws: SATClientError.noResponse) { try await task.value }
    }

    @Test func scanDeadlineIs30Seconds() async throws {
        let client = makeClient()
        let task = start(client, name: "scan", deadline: SATProtocolClient.Deadline.scan)
        await pump()
        accept(client)
        await pump()
        #expect(sleeper.durations == [.seconds(30)])
        sleeper.fireAll()
        _ = try? await task.value
    }

    @Test func responseBeforeTheWriteConfirmationIsAccepted() async throws {
        let client = makeClient()
        let task = start(client)
        await pump()
        client.handle(.messageReceived(try reply(to: transport.sent[0])))
        #expect(try await task.value.result == .ok)
        client.handle(.messageAccepted)
        #expect(!client.isBusy)
    }

    @Test func lateResponseIsJournaledAndIgnored() async throws {
        let client = makeClient()
        let first = start(client)
        await pump()
        accept(client)
        await pump()
        sleeper.fireAll()
        await #expect(throws: SATClientError.noResponse) { try await first.value }
        let second = start(client)
        await pump()
        #expect(transport.sent.count == 2)
        accept(client)
        // The late reply to request 1 must not finish request 2.
        client.handle(.messageReceived(try reply(to: transport.sent[0])))
        #expect(client.isBusy)
        #expect(log.entries.contains { $0.kind == .foreign })
        client.handle(.messageReceived(try reply(to: transport.sent[1])))
        #expect(try await second.value.requestID == 2)
        sleeper.fireAll()
    }

    @Test func busyFragmentFor20SecondsMeansNotSent() async throws {
        let client = makeClient()
        let task = start(client)
        await pump()
        client.handle(.fragmentWritten(Data(), isLast: true))
        client.handle(.writeResponse(att: 0x80))
        #expect(client.isBusy)
        client.handle(.transferFailed(.busy))
        await #expect(throws: SATClientError.notSent(.busy)) { try await task.value }
        #expect(transport.sent.count == 1)
    }

    @Test func channelClosedBeforeTheLastFragmentMeansNotSent() async throws {
        let client = makeClient()
        let current = start(client)
        let queued = start(client)
        await pump()
        client.handle(.fragmentWritten(Data(), isLast: false))
        client.handle(.channelClosed)
        await #expect(throws: SATClientError.notSent(.noConnection)) { try await current.value }
        await #expect(throws: SATClientError.notSent(.noConnection)) { try await queued.value }
    }

    @Test func channelClosedAfterTheLastFragmentMeansUnknown() async throws {
        let client = makeClient()
        let task = start(client)
        await pump()
        client.handle(.fragmentWritten(Data(), isLast: true))
        client.handle(.channelClosed)
        await #expect(throws: SATClientError.channelClosed) { try await task.value }
    }

    @Test func corruptedResponseMakesTheResultUnknown() async throws {
        let client = makeClient()
        let task = start(client)
        await pump()
        var broken = try reply(to: transport.sent[0])
        broken.append(0xFF)
        client.handle(.messageReceived(broken))
        await #expect(throws: SATClientError.corrupted(.lengthMismatch)) { try await task.value }

        let next = start(client)
        await pump()
        client.handle(.assemblyFailed)
        await #expect(throws: SATClientError.assemblyFailed) { try await next.value }
    }

    @Test func addProfileAndConnectAreNeverRepeated() async throws {
        let client = makeClient()
        let control = WiFiBluetoothControl(client: client)
        let add = Task { try await control.addProfile(ssid: Data("SAT Demo".utf8), password: "12345678") }
        await pump()
        client.handle(.fragmentWritten(Data(), isLast: true))
        client.handle(.channelClosed)
        await #expect(throws: WiFiCallError.outcomeUnknown) { try await add.value }
        await pump()
        #expect(transport.sent.count == 1)

        let connect = Task { try await control.connect(slot: 0) }
        await pump()
        accept(client)
        await pump()
        sleeper.fireAll()
        await #expect(throws: WiFiCallError.outcomeUnknown) { try await connect.value }
        await pump()
        #expect(transport.sent.count == 2)
    }

    @Test func invalidCredentialsAreNotSent() async throws {
        let control = WiFiBluetoothControl(client: makeClient())
        let result = try await control.addProfile(ssid: Data("SAT Demo".utf8), password: "short")
        #expect(result.result == .invalidCredentials)
        #expect(transport.sent.isEmpty)
    }
}

// MARK: - Model

@MainActor
private final class SuspendedScanControl: WiFiControlling {
    var statusCalls = 0
    var profileReads = 0
    var scanContinuation: CheckedContinuation<WiFiScanOutcome, Error>?

    func status() async throws -> WiFiStatus {
        statusCalls += 1
        return WiFiStatus(ready: true, operation: .none, associated: false)
    }

    func scan() async throws -> WiFiScanOutcome {
        try await withCheckedThrowingContinuation { scanContinuation = $0 }
    }

    func connect(slot: UInt8) async throws -> Int32 { 0 }
    func disconnect() async throws -> Bool { true }

    func readProfile(slot: UInt8) async throws -> (result: ProfileResult, ssid: Data) {
        profileReads += 1
        return (.empty, Data())
    }

    func addProfile(ssid: Data, password: String) async throws -> (result: AddProfileResult, slot: UInt8?) { (.added, 0) }
    func removeProfile(slot: UInt8) async throws -> ProfileResult { .ok }
    func readWiFiError(source: UInt8) async throws -> UInt8 { 0 }
    func readIPConfig() async throws -> WiFiIPConfig { .zeroDHCP }
    func setIPConfig(_ config: WiFiIPConfig) async throws -> WiFiIPUpdate { WiFiIPUpdate(outcome: .deferred, error: 0) }
}

@MainActor
struct WiFiModelReconnectTests {
    @Test func reconnectWhileScanIsStillFinishingRereads() async throws {
        let control = SuspendedScanControl()
        let model = WiFiTestModel(control: control)
        await model.activate()
        #expect(control.statusCalls == 1 && control.profileReads == 4)

        let scan = Task { await model.scan() }
        await pump()
        #expect(model.isBusy && model.isScanning)
        model.deactivate()               // Bluetooth lost
        await model.activate()           // reconnected before the scan ended
        #expect(control.statusCalls == 1)

        control.scanContinuation?.resume(throwing: WiFiCallError.notSent(.noConnection))
        await scan.value
        #expect(control.statusCalls == 2 && control.profileReads == 8)
        #expect(model.scanState == .failed)
        #expect(!model.isBusy)
    }

    @Test func reconnectAfterAnInterruptedScanRereads() async throws {
        let control = SuspendedScanControl()
        let model = WiFiTestModel(control: control)
        await model.activate()
        let scan = Task { await model.scan() }
        await pump()
        model.deactivate()
        control.scanContinuation?.resume(throwing: WiFiCallError.outcomeUnknown)
        await scan.value
        #expect(model.scanState == .failed)
        #expect(model.message == "Пристрій не відповів.")
        await model.activate()
        #expect(control.statusCalls == 2 && control.profileReads == 8)
    }
}
#endif
