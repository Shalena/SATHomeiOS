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

    func connect(_ slot: UInt8) async throws -> CommandResult<Int32> {
        try await client.commands.invoke(WifiCommands.connect, slot)
    }

    func disconnect() async throws {
        let result = try await client.commands.invoke(WifiCommands.disconnect)
        guard result.isOK else { throw DeviceSystemError.refused }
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
        guard let utc = try records.get(TimeParameters.utc) else {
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
        guard (0...7_258_118_399).contains(timestamp) else { throw DeviceSystemError.invalidDeviceTime }
        let result = try await client.commands.invoke(TimeCommands.setUTC, Int64(timestamp))
        guard result.isOK else { throw DeviceSystemError.refused }
        _ = try await readLegacyClock()
        return try await readClock()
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
