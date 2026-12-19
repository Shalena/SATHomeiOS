#if DEBUG
import Foundation

enum DevValue: Codable, Equatable, Sendable {
    case object([String: DevValue]), array([DevValue]), string(String), number(Double), bool(Bool), null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode([String: DevValue].self) { self = .object(v) }
        else { self = .array(try c.decode([DevValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .object(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }

    subscript(_ key: String) -> DevValue { object?[key] ?? .null }
    var object: [String: DevValue]? { if case .object(let v) = self { v } else { nil } }
    var string: String? { if case .string(let v) = self { v } else { nil } }
    static func integer(_ value: some BinaryInteger) -> DevValue { .number(Double(value)) }

    func line() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self) + Data([10])
    }
}

struct DevFault: Error, Equatable {
    let code: String
    let message: String
    var value: DevValue { .object(["code": .string(code), "message": .string(message)]) }
    static let invalidArguments = DevFault(code: "invalid_arguments", message: "Arguments do not match the command schema")
}

// TCP may split anywhere, including in UTF-8. Decode only complete, bounded lines.
struct DevJSONL {
    static let lineLimit = 16 * 1024
    private var bytes = Data()

    mutating func append(_ data: Data) throws -> [Data] {
        var lines: [Data] = []
        for byte in data {
            if byte == 10 {
                lines.append(bytes)
                bytes = Data()
            } else {
                guard bytes.count < Self.lineLimit else {
                    throw DevFault(code: "line_too_large", message: "JSONL line exceeds 16 KiB")
                }
                bytes.append(byte)
            }
        }
        return lines
    }
}

struct DevArgument {
    enum Kind: String { case string, number, boolean, object, array }
    let name: String
    let kind: Kind
    let description: String
    var required = true

    var value: DevValue {
        .object(["name": .string(name), "type": .string(kind.rawValue),
                 "required": .bool(required), "description": .string(description)])
    }

    func accepts(_ value: DevValue?) -> Bool {
        guard let value else { return !required }
        return switch (kind, value) {
        case (.string, .string), (.number, .number), (.boolean, .bool), (.object, .object), (.array, .array): true
        default: false
        }
    }
}

@MainActor
final class DevConsole {
    struct Command {
        let name: String
        let description: String
        let arguments: [DevArgument]
        let handler: @MainActor ([String: DevValue]) throws -> DevValue

        var value: DevValue {
            .object(["command": .string(name), "description": .string(description),
                     "args": .array(arguments.map(\.value))])
        }
    }

    private(set) var commands: [String: Command] = [:]
    private(set) var modules: [String] = ["console"]

    init() {
        register(Command(name: "console.help", description: "List commands and argument schemas", arguments: []) { [weak self] _ in
            .object(["commands": .array(self?.commands.values.sorted { $0.name < $1.name }.map(\.value) ?? [])])
        })
        register(Command(name: "console.ping", description: "Check the control session", arguments: []) { _ in
            .object(["pong": .bool(true)])
        })
        register(Command(name: "console.status", description: "Console version and modules", arguments: []) { [weak self] _ in
            .object(["protocol": .integer(1), "appVersion": .string(Self.appVersion),
                     "modules": .array((self?.modules ?? []).map(DevValue.string))])
        })
    }

    static var appVersion: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return "\(info["CFBundleShortVersionString"] as? String ?? "unknown") (\(info["CFBundleVersion"] as? String ?? "unknown"))"
    }

    func register(_ command: Command) {
        precondition(commands[command.name] == nil, "Duplicate DEV command")
        commands[command.name] = command
    }

    func addModule(_ name: String) { if !modules.contains(name) { modules.append(name) } }

    func execute(_ name: String, args: [String: DevValue]) throws -> DevValue {
        guard let command = commands[name] else {
            throw DevFault(code: "unknown_command", message: "Command is not registered")
        }
        guard Set(args.keys).isSubset(of: Set(command.arguments.map(\.name))),
              command.arguments.allSatisfy({ $0.accepts(args[$0.name]) }) else {
            throw DevFault.invalidArguments
        }
        return try command.handler(args)
    }
}

@MainActor
final class DevSession {
    let id = UUID()
    private(set) var authenticated = false
    private(set) var closing = false
    private(set) var sequence = 0
    private var parser = DevJSONL()
    private let token: String
    private let console: DevConsole
    private let output: (DevValue) -> Void
    private let close: () -> Void
    var commandAccepted: ((String) -> Void)?
    var didAuthenticate: (() -> Void)?
    private var handlingRequest = false
    private var deferredEvents: [(String, DevValue)] = []

    init(token: String, console: DevConsole, output: @escaping (DevValue) -> Void, close: @escaping () -> Void) {
        self.token = token
        self.console = console
        self.output = output
        self.close = close
    }

    func hello() {
        output(.object(["type": .string("hello"), "protocol": .integer(1),
                        "appVersion": .string(DevConsole.appVersion)]))
    }

    func receive(_ data: Data) {
        guard !closing else { return }
        do {
            for line in try parser.append(data) {
                guard !closing else { break }
                guard let value = try? JSONDecoder().decode(DevValue.self, from: line), value.object != nil else {
                    output(.object(["type": .string("error"), "error":
                        DevFault(code: "invalid_json", message: "Expected a JSON object").value]))
                    continue
                }
                handle(value)
            }
        } catch {
            terminate(DevFault(code: "line_too_large", message: "JSONL line exceeds 16 KiB"))
        }
    }

    private func handle(_ value: DevValue) {
        if !authenticated {
            guard value["type"] == .string("auth"), value["protocol"] == .integer(1),
                  value["token"] == .string(token) else {
                terminate(DevFault(code: "authentication_failed", message: "Authentication or protocol version rejected"))
                return
            }
            authenticated = true
            output(.object(["type": .string("auth"), "ok": .bool(true), "protocol": .integer(1)]))
            if !closing { didAuthenticate?() }
            return
        }
        guard value["type"] == .string("request"), let id = value["id"].string,
              !id.isEmpty, id.utf8.count <= 128, let command = value["command"].string else {
            output(.object(["type": .string("error"), "error":
                DevFault(code: "invalid_request", message: "Expected request, string id and command").value]))
            return
        }
        var response: [String: DevValue] = ["type": .string("response"), "id": .string(id)]
        handlingRequest = true
        do {
            let args: [String: DevValue]
            if value["args"] == .null { args = [:] }
            else if let object = value["args"].object { args = object }
            else { throw DevFault.invalidArguments }
            let result = try console.execute(command, args: args)
            response["ok"] = .bool(true)
            response["result"] = result
            commandAccepted?(command)
        } catch {
            let fault = error as? DevFault ?? DevFault(code: "internal_error", message: "Command failed")
            response["ok"] = .bool(false)
            response["error"] = fault.value
        }
        output(.object(response))
        handlingRequest = false
        let events = deferredEvents
        deferredEvents.removeAll()
        for (name, data) in events { event(name, data: data) }
    }

    func event(_ name: String, data: DevValue) {
        guard authenticated, !closing else { return }
        if handlingRequest { deferredEvents.append((name, data)); return }
        sequence += 1
        output(.object(["type": .string("event"), "seq": .integer(sequence),
                        "name": .string(name), "data": data]))
    }

    func terminate(_ fault: DevFault) {
        guard !closing else { return }
        closing = true
        output(.object(["type": .string(authenticated ? "error" : "auth"), "ok": .bool(false), "error": fault.value]))
        close()
    }

    func invalidate() {
        closing = true
        deferredEvents.removeAll()
    }
}

enum DevBytes {
    static func hex(_ data: Data) -> String { data.map { String(format: "%02x", $0) }.joined() }

    static func decode(_ hex: String) -> Data? {
        let chars = Array(hex.utf8)
        guard chars.count % 2 == 0, chars.count <= 2048,
              chars.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else { return nil }
        var data = Data()
        for i in stride(from: 0, to: chars.count, by: 2) {
            guard let byte = UInt8(String(decoding: chars[i..<i+2], as: UTF8.self), radix: 16) else { return nil }
            data.append(byte)
        }
        return data
    }

    // CRC-32/ISO-HDLC (the same value as Python zlib.crc32).
    static func crc32(_ data: Data) -> String {
        var crc: UInt32 = 0xffffffff
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = (crc >> 1) ^ (crc & 1 == 1 ? 0xedb88320 : 0) }
        }
        return String(format: "%08x", crc ^ 0xffffffff)
    }
}
#endif
