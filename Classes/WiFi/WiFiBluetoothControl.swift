#if DEBUG
import Foundation

// Wi-Fi commands of a real SAT device over the SAT protocol (SC-003).
// Commands: Subsystem 4, Operation 0A, group wifi = 1 (WifiManager_API.md).
// Error points: Subsystem 3, Operation 05, group 1, source.

enum WiFiCommand: UInt8, CaseIterable {
    case status = 1, scan, connect, disconnect, readProfile, addProfile, removeProfile

    var name: String {
        switch self {
        case .status: "status"
        case .scan: "scan"
        case .connect: "connect"
        case .disconnect: "disconnect"
        case .readProfile: "read_profile"
        case .addProfile: "add_profile"
        case .removeProfile: "remove_profile"
        }
    }
}

/// Request bodies and response decoding; Foundation only for tests.
enum WiFiProtocolCoding {
    static let group: UInt8 = 1
    static let maxSSIDLength = 32
    static let maxScanCount = 16

    /// `Group`, `ID`, then the command Request.
    static func invokeBody(_ command: WiFiCommand, request: Data = Data()) -> Data {
        Data([group, command.rawValue]) + request
    }

    static func addProfileRequest(ssid: Data, password: String) -> Data {
        var writer = SATByteWriter()
        writer.string(ssid)
        writer.string(Data(password.utf8))
        return writer.data
    }

    static func errorReadBody(source: UInt8) -> Data { Data([group, source]) }

    /// Results without an informative body become `WiFiCallError`; 00 and 06
    /// (when allowed) return a reader of the body.
    static func body(of response: SATProtocolResponse, allowsFailed: Bool = true) throws -> (failed: Bool, reader: SATByteReader) {
        switch response.result {
        case .ok:
            return (false, SATByteReader(response.body))
        case .failed where allowsFailed:
            return (true, SATByteReader(response.body))
        default:
            // Assumption: Invoke and Read carry no body with these results.
            guard response.body.isEmpty else { throw SATDecodeError.trailingBytes }
            switch response.result {
            case .notFound: throw WiFiCallError.notFound
            case .denied: throw WiFiCallError.denied
            case .bufferTooSmall: throw WiFiCallError.bufferTooSmall
            case .rejected: throw WiFiCallError.rejected
            case .unknownOperation, .responseTooLarge, .malformed:
                throw WiFiCallError.protocolRefused(response.result.rawValue)
            case .ok, .failed, .unsupported, .morePages:
                throw WiFiCallError.unexpectedResult(response.result.rawValue)
            }
        }
    }

    static func status(_ response: SATProtocolResponse) throws -> WiFiStatus {
        var reader = try body(of: response, allowsFailed: false).reader
        let ready = try reader.bool()
        let rawOperation = try reader.u8()
        guard let operation = WiFiOperation(rawValue: rawOperation) else {
            throw SATDecodeError.invalidValue("operation \(rawOperation)")
        }
        let status = WiFiStatus(ready: ready, operation: operation, associated: try reader.bool(),
                                ip: try reader.ipv4(), profile: try reader.i8(),
                                ssid: try reader.string(maxLength: maxSSIDLength),
                                bssid: try reader.take(6), rssi: try reader.i8(),
                                rssiValid: try reader.bool(), disconnectReason: try reader.u16())
        try reader.finish()
        return status
    }

    static func scan(_ response: SATProtocolResponse) throws -> WiFiScanOutcome {
        var (failed, reader) = try body(of: response)
        let count = Int(try reader.u16())
        let total = Int(try reader.u16())
        guard count <= maxScanCount else { throw SATDecodeError.invalidValue("count \(count)") }
        var points: [WiFiAccessPoint] = []
        for _ in 0..<count {
            points.append(WiFiAccessPoint(ssid: try reader.string(maxLength: maxSSIDLength), rssi: try reader.i8(),
                                          auth: try reader.u8(), bssid: try reader.take(6), channel: try reader.u8()))
        }
        try reader.finish()
        // On failure the counters are zero and the contents are not used.
        return failed ? .failed : .found(accessPoints: points, total: total)
    }

    static func connect(_ response: SATProtocolResponse) throws -> Int32 {
        var reader = try body(of: response).reader
        let code = try reader.i32()
        try reader.finish()
        return code
    }

    /// No body: 00 is true, 06 is false.
    static func disconnect(_ response: SATProtocolResponse) throws -> Bool {
        let (failed, reader) = try body(of: response)
        try reader.finish()
        return !failed
    }

    static func readProfile(_ response: SATProtocolResponse) throws -> (result: ProfileResult, ssid: Data) {
        var reader = try body(of: response).reader
        let result = try profileResult(reader.u8())
        let ssid = try reader.string(maxLength: maxSSIDLength)
        try reader.finish()
        return (result, ssid)
    }

    static func addProfile(_ response: SATProtocolResponse) throws -> (result: AddProfileResult, slot: UInt8?) {
        var reader = try body(of: response).reader
        let raw = try reader.u8()
        guard let result = AddProfileResult(rawValue: raw) else { throw SATDecodeError.invalidValue("add result \(raw)") }
        let index = try reader.u8()
        try reader.finish()
        guard result == .added else { return (result, nil) }
        guard index <= 3 else { throw SATDecodeError.invalidValue("slot \(index)") }
        return (result, index)
    }

    static func removeProfile(_ response: SATProtocolResponse) throws -> ProfileResult {
        var reader = try body(of: response).reader
        let result = try profileResult(reader.u8())
        try reader.finish()
        return result
    }

    /// Error Read: `Type`, `State`.
    static func errorPoint(_ response: SATProtocolResponse) throws -> (type: UInt8, state: UInt8) {
        var reader = try body(of: response, allowsFailed: false).reader
        let point = (type: try reader.u8(), state: try reader.u8())
        try reader.finish()
        return point
    }

    private static func profileResult(_ raw: UInt8) throws -> ProfileResult {
        guard let result = ProfileResult(rawValue: raw) else { throw SATDecodeError.invalidValue("profile result \(raw)") }
        return result
    }
}

/// `WiFiControlling` over Bluetooth. Credential checks run before sending.
@MainActor
final class WiFiBluetoothControl: WiFiControlling {
    private let client: SATProtocolClient
    private let log: SATProtocolLog?

    init(client: SATProtocolClient, log: SATProtocolLog? = nil) {
        self.client = client
        self.log = log
    }

    func status() async throws -> WiFiStatus {
        try decode(.status, try await invoke(.status), WiFiProtocolCoding.status)
    }

    func scan() async throws -> WiFiScanOutcome {
        try decode(.scan, try await invoke(.scan, deadline: SATProtocolClient.Deadline.scan), WiFiProtocolCoding.scan)
    }

    func connect(slot: UInt8) async throws -> Int32 {
        try decode(.connect, try await invoke(.connect, request: Data([slot])), WiFiProtocolCoding.connect)
    }

    func disconnect() async throws -> Bool {
        try decode(.disconnect, try await invoke(.disconnect), WiFiProtocolCoding.disconnect)
    }

    func readProfile(slot: UInt8) async throws -> (result: ProfileResult, ssid: Data) {
        try decode(.readProfile, try await invoke(.readProfile, request: Data([slot])), WiFiProtocolCoding.readProfile)
    }

    func addProfile(ssid: Data, password: String) async throws -> (result: AddProfileResult, slot: UInt8?) {
        guard WiFiCredentials.isValid(ssid: ssid, password: password) else { return (.invalidCredentials, nil) }
        // Trusted test environment: the journal shows the password text (product decision).
        let detail = "SSID «\(WiFiText.ssid(ssid))», пароль «\(password)»"
        let response = try await invoke(.addProfile,
                                        request: WiFiProtocolCoding.addProfileRequest(ssid: ssid, password: password),
                                        detail: detail)
        return try decode(.addProfile, response, WiFiProtocolCoding.addProfile)
    }

    func removeProfile(slot: UInt8) async throws -> ProfileResult {
        try decode(.removeProfile, try await invoke(.removeProfile, request: Data([slot])), WiFiProtocolCoding.removeProfile)
    }

    func readWiFiError(source: UInt8) async throws -> UInt8 {
        let response = try await perform {
            try await client.request(subsystem: SATSubsystem.error, operation: SATOperation.read,
                                     body: WiFiProtocolCoding.errorReadBody(source: source),
                                     name: "error.wifi/\(source)")
        }
        do {
            return try WiFiProtocolCoding.errorPoint(response).state
        } catch let error as SATDecodeError {
            log?.add(.error, "error.wifi/\(source): відповідь відкинуто (\(error))")
            throw WiFiCallError.outcomeUnknown
        }
    }

    private func invoke(_ command: WiFiCommand, request: Data = Data(), detail: String? = nil,
                        deadline: Duration = SATProtocolClient.Deadline.standard) async throws -> SATProtocolResponse {
        try await perform {
            try await client.request(subsystem: SATSubsystem.commands, operation: SATOperation.invoke,
                                     body: WiFiProtocolCoding.invokeBody(command, request: request),
                                     name: "wifi.\(command.name)", detail: detail, deadline: deadline)
        }
    }

    private func perform(_ call: () async throws -> SATProtocolResponse) async throws -> SATProtocolResponse {
        do {
            return try await call()
        } catch let error as SATClientError {
            throw Self.map(error)
        }
    }

    /// A broken command response is discarded whole: the result is unknown.
    private func decode<T>(_ command: WiFiCommand, _ response: SATProtocolResponse,
                           _ decoder: (SATProtocolResponse) throws -> T) throws -> T {
        do {
            return try decoder(response)
        } catch let error as SATDecodeError {
            log?.add(.error, "wifi.\(command.name): відповідь відкинуто (\(error))")
            throw WiFiCallError.outcomeUnknown
        }
    }

    static func map(_ error: SATClientError) -> WiFiCallError {
        switch error {
        case let .notSent(reason): .notSent(reason)
        case .messageTooLong: .notSent(.noConnection)
        case .noResponse, .channelClosed, .corrupted, .assemblyFailed: .outcomeUnknown
        }
    }
}
#endif
