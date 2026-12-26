import Foundation
import SATProtocol
import SATCatalog

/// Uses the SATClient already owned by the active device session.
struct DeviceWiFiService {
    let client: SATClient

    func status() async throws -> WifiStatus {
        let result = try await client.commands.invoke(WifiCommands.status)
        guard result.isOK else { throw DeviceSystemError.refused }
        return result.response
    }

    func scan() async throws -> WifiScan {
        let result = try await client.commands.invoke(WifiCommands.scan, timeout: 40)
        guard result.isOK else { throw DeviceSystemError.refused }
        return result.response
    }

    func profile(_ slot: UInt8) async throws -> CommandResult<WifiProfile> {
        try await client.commands.invoke(WifiCommands.readProfile, slot)
    }

    func addProfile(ssid: WireString, password: String) async throws -> CommandResult<WifiAddedProfile> {
        try await client.commands.invoke(WifiCommands.addProfile, WifiAddProfile(ssid: ssid, password: password))
    }

    func removeProfile(_ slot: UInt8) async throws -> CommandResult<WifiProfileResult> {
        try await client.commands.invoke(WifiCommands.removeProfile, slot)
    }

    @MainActor
    func connect(_ slot: UInt8, ssid: WireString, onStatus: (WifiStatus) -> Void) async throws {
        let clock = ContinuousClock()
        let settleDeadline = clock.now.advanced(by: .seconds(5))
        let preparation = try await prepareWiFiConnection(
            status: {
                let current = try await status()
                onStatus(current)
                return WiFiConnectionPhase(
                    ready: current.isReady,
                    associated: current.isAssociated,
                    connecting: current.operation == .connecting,
                    idleOperation: current.operation == .none,
                    matchesProfile: Int(current.profile) == Int(slot) && current.ssid == ssid
                )
            },
            disconnect: { try await disconnect(); return true },
            deadlineReached: { clock.now >= settleDeadline },
            waitForStatus: { try await Task.sleep(for: .seconds(1)) }
        )
        switch preparation {
        case .alreadyConnected: return
        case .disconnectRefused: throw DeviceSystemError.refused
        case .timedOut: throw DeviceSystemError.valueNotConfirmed
        case .attemptInProgress: break
        case .readyToConnect:
            try Task.checkCancellation()
            let result = try await client.commands.invoke(WifiCommands.connect, slot)
            guard result.isOK, result.response == 0 else { throw DeviceSystemError.refused }
        }

        let deadline = clock.now.advanced(by: .seconds(30))
        repeat {
            let current = try await status()
            onStatus(current)
            if current.isAssociated, Int(current.profile) == Int(slot), current.ssid == ssid {
                if current.ip != WifiIPAddress() { return }
            } else if current.isReady, current.operation == .none {
                throw DeviceSystemError.refused
            }
            try await Task.sleep(for: .seconds(1))
        } while clock.now < deadline

        // Association and DHCP are reported independently by the observed status.
        guard let current = try? await status() else { throw DeviceSystemError.valueNotConfirmed }
        onStatus(current)
        guard current.isAssociated, Int(current.profile) == Int(slot), current.ssid == ssid else {
            throw DeviceSystemError.valueNotConfirmed
        }
    }

    func disconnect() async throws {
        let result = try await client.commands.invoke(WifiCommands.disconnect)
        guard result.isOK else { throw DeviceSystemError.refused }
    }
}

struct WiFiConnectionPhase {
    let ready: Bool
    let associated: Bool
    let connecting: Bool
    let idleOperation: Bool
    let matchesProfile: Bool
}

enum WiFiConnectionPreparation {
    case alreadyConnected, attemptInProgress, readyToConnect, disconnectRefused, timedOut
}

/// Both settings routes require an idle STA before sending a new connect.
@MainActor
func prepareWiFiConnection(
    status: () async throws -> WiFiConnectionPhase,
    disconnect: () async throws -> Bool,
    alwaysDisconnect: Bool = false,
    deadlineReached: () -> Bool,
    waitForStatus: () async throws -> Void
) async throws -> WiFiConnectionPreparation {
    var disconnected = false
    while true {
        let phase = try await status()
        try Task.checkCancellation()
        if phase.ready, phase.idleOperation, !phase.associated { return .readyToConnect }
        if !disconnected, phase.matchesProfile, !alwaysDisconnect {
            if phase.associated { return .alreadyConnected }
            if phase.connecting { return .attemptInProgress }
        }
        let canStopCurrentAttempt = (phase.associated && phase.idleOperation) || phase.connecting
        if !disconnected, canStopCurrentAttempt, alwaysDisconnect || !phase.matchesProfile {
            guard try await disconnect() else { return .disconnectRefused }
            disconnected = true
            continue
        }
        if deadlineReached() { return .timedOut }
        try await waitForStatus()
    }
}

enum DeviceSystemError: Error {
    case refused, requiresManualTime, invalidNTPSettings, valueNotConfirmed, invalidDeviceTime
}

struct DeviceClockReading: Equatable {
    let date: Date?
    var source: TimeSource? = nil
    var lastSynchronization: Date? = nil
    var lastMeasurement: Date? = nil
}

struct DeviceClockService {
    static let timestampRange: ClosedRange<Int64> = 0...7_258_118_399
    static let dateRange: ClosedRange<Date> = {
        let start = Date(timeIntervalSince1970: Double(timestampRange.lowerBound))
        let end = Date(timeIntervalSince1970: Double(timestampRange.upperBound))
        return start...end
    }()

    let client: SATClient

    func readClock() async throws -> DeviceClockReading {
        let records: [ParameterRecord]
        do {
            records = try await client.parameters.readGroup(.time)
        } catch SATError.refused(.unsupported) {
            return try await readLegacyClock()
        } catch SATError.access(let failure) where failure.result == .notFound {
            return try await readLegacyClock()
        }
        if records.isEmpty { return try await readLegacyClock() }
        guard let isValid = try records.get(TimeParameters.isValid) else {
            throw DeviceSystemError.invalidDeviceTime
        }
        guard isValid else { return DeviceClockReading(date: nil) }
        guard let utc = try records.get(TimeParameters.utc), Self.timestampRange.contains(utc) else {
            throw DeviceSystemError.invalidDeviceTime
        }
        return DeviceClockReading(
            date: Date(timeIntervalSince1970: TimeInterval(utc)),
            source: try records.get(TimeParameters.source),
            lastSynchronization: try records.get(TimeParameters.lastSync)
                .map { Date(timeIntervalSince1970: TimeInterval($0)) },
            lastMeasurement: try records.get(TimeParameters.lastMeasurement)
                .map { Date(timeIntervalSince1970: TimeInterval($0)) }
        )
    }

    private func readLegacyClock() async throws -> DeviceClockReading {
        switch try await client.commands.invoke(TimeCommands.readUTC) {
        case .ok(let seconds):
            guard Self.timestampRange.contains(seconds) else { throw DeviceSystemError.invalidDeviceTime }
            return DeviceClockReading(date: Date(timeIntervalSince1970: TimeInterval(seconds)))
        case .failed(0):
            return DeviceClockReading(date: nil)
        case .failed:
            throw DeviceSystemError.refused
        }
    }

    func mode() async throws -> TimeMode {
        try await client.settings.read(TimeSettings.mode)
    }

    func setMode(_ mode: TimeMode) async throws {
        try await client.settings.write(mode, to: TimeSettings.mode)
        guard try await self.mode() == mode else { throw DeviceSystemError.valueNotConfirmed }
    }

    func setTime(_ date: Date) async throws -> DeviceClockReading {
        guard try await mode() == .manual else { throw DeviceSystemError.requiresManualTime }
        let timestamp = date.timeIntervalSince1970.rounded(.down)
        guard Self.dateRange.contains(date) else {
            throw DeviceSystemError.invalidDeviceTime
        }
        let result = try await client.commands.invoke(TimeCommands.setUTC, Int64(timestamp))
        guard result.isOK else { throw DeviceSystemError.refused }
        let actual = try await readClock()
        guard actual.date != nil else { throw DeviceSystemError.valueNotConfirmed }
        return actual
    }

    func ntp() async throws -> (server: String, interval: UInt32) {
        let server = try await client.settings.read(TimeSettings.sntpServer)
        let interval = try await client.settings.read(TimeSettings.sntpInterval)
        return (server, interval)
    }

    func setNTP(server: String, interval: UInt32) async throws {
        guard server.utf8.count <= 253, !server.utf8.contains(0), (1...24).contains(interval) else {
            throw DeviceSystemError.invalidNTPSettings
        }
        try await client.settings.write(server, to: TimeSettings.sntpServer)
        try await client.settings.write(interval, to: TimeSettings.sntpInterval)
        let actual = try await ntp()
        guard actual.server == server, actual.interval == interval else { throw DeviceSystemError.valueNotConfirmed }
    }
}
