#if DEBUG
import Foundation
import Testing
import SATBluetooth
import SATProtocol
import SATProtocolTesting
@testable import SATHomeiOS

// Iteration 30: requests, fragments and repeats are tested in SATProtocol itself.
// Here: the error table of the screens, the raw terminal and the Wi-Fi model.

@MainActor
private func pump() async {
    for _ in 0..<20 { await Task.yield() }
}

private struct OtherError: Error {}

struct SATCallErrorTableTests {
    @Test func refusalsAndNotSent() {
        #expect(SATCallError(SATError.refused(.unsupported)) == .protocolRefused(0x83))
        #expect(SATCallError(SATError.refused(.bufferTooSmall)) == .protocolRefused(0x84))
        #expect(SATCallError(SATError.refused(.malformed)) == .protocolRefused(0x85))
        #expect(SATCallError(SATError.sendFailed(BLEError.deviceBusy)) == .notSent(.busy))
        #expect(SATCallError(SATError.notConnected) == .notSent(.noConnection))
        #expect(SATCallError(SATError.invalidRequest(OtherError())) == .notSent(.noConnection))
    }

    @Test func everythingElseIsUnknown() {
        #expect(SATCallError(SATError.timeout) == .outcomeUnknown)
        #expect(SATCallError(SATError.connectionLost(nil)) == .outcomeUnknown)
        #expect(SATCallError(SATError.invalidResponse(OtherError())) == .outcomeUnknown)
        #expect(SATCallError(SATError.sendFailed(BLEError.writeTimeout)) == .outcomeUnknown)
        #expect(SATCallError(CancellationError()) == .outcomeUnknown)
        #expect(SATCallError(SATCallError.denied) == .denied)
    }
}

@MainActor
struct WiFiSATControlTests {
    @Test func invalidCredentialsAreNotSent() async throws {
        var asked = false
        let control = WiFiSATControl(client: { asked = true; return nil })
        let result = try await control.addProfile(ssid: Data("SAT Demo".utf8), password: "short")
        #expect(result.result == .invalidCredentials)
        #expect(!asked)
    }

    @Test func withoutControlSessionNothingIsSent() async {
        let control = WiFiSATControl(client: { nil })
        await #expect(throws: SATCallError.notSent(.noConnection)) { try await control.status() }
    }
}

@MainActor
struct SATRawTerminalTests {
    @Test func echoIsReceivedAndDeliveryAcknowledged() async throws {
        let transport = TestTransport { $0 }
        let history = SATExchangeHistory()
        let terminal = SATRawTerminal(deviceID: UUID(), transport: transport, history: history)
        let id = try #require(terminal.send(Data([0x06, 0x00, 0x01, 0x00, 0x04, 0x01])))
        #expect(!terminal.canSend)
        await pump()
        #expect(terminal.canSend)
        #expect(history.messages.first { $0.id == id }?.delivery == .acknowledged)
        #expect(history.messages.contains { $0.direction == .incoming })
        // The reply came before `send` returned: no waiting state.
        #expect(history.replyPhase == .received)
    }

    @Test func busyMeansNotSentAndTheConnectionStays() async throws {
        let transport = TestTransport { _ in throw BLEError.deviceBusy }
        let history = SATExchangeHistory()
        let terminal = SATRawTerminal(deviceID: UUID(), transport: transport, history: history)
        let id = try #require(terminal.send(Data("A".utf8)))
        await pump()
        #expect(history.messages.first { $0.id == id }?.delivery == .failed)
        #expect(history.replyPhase == .idle)
        #expect(terminal.isOpen)
    }

    @Test func otherSendErrorMeansUnknown() async throws {
        let transport = TestTransport { _ in throw BLEError.writeTimeout }
        let history = SATExchangeHistory()
        let terminal = SATRawTerminal(deviceID: UUID(), transport: transport, history: history)
        let id = try #require(terminal.send(Data("A".utf8)))
        await pump()
        #expect(history.messages.first { $0.id == id }?.delivery == .unknown)
        #expect(history.replyPhase == .unknown)
    }

    @Test func silenceWaitsAndAClosedChannelMakesItUnknown() async throws {
        let transport = TestTransport { _ in nil }
        let history = SATExchangeHistory()
        let terminal = SATRawTerminal(deviceID: UUID(), transport: transport, history: history)
        #expect(terminal.send(Data()) == nil)
        _ = try #require(terminal.send(Data("A".utf8)))
        await pump()
        #expect(history.replyPhase == .waiting)
        transport.disconnect(BLEError.connectionLost(nil))
        await pump()
        #expect(!terminal.isOpen)
        #expect(history.replyPhase == .unknown)
        #expect(terminal.send(Data("B".utf8)) == nil)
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
