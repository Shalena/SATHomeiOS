import SATCatalog
import SATProducts
import SATProtocol
import UIKit

enum RGBLightAccessError: Error {
    case missingState
    case invalidState
    case mutationRefused([AccessResult])
    case unexpectedResponse
}

@MainActor
struct RGBLightSATControl: RGBLightControlling {
    let client: SATClient

    func readState() async throws -> RGBLightSelection {
        try await readState(using: .current)
    }

    func apply(_ selection: RGBLightSelection, fields: RGBLightFields) async throws {
        let power = RGBLightSettings.isOn
        let color = RGBLightSettings.color
        let brightness = RGBLightSettings.brightness
        let settings = client.settings
        switch fields {
        case .power:
            try await settings.write(selection.power, to: power)
        case .color:
            try await settings.write(selection.packedColor, to: color)
        case .brightness:
            try await settings.write(selection.brightnessPercent, to: brightness)
        default:
            var writes: [SettingWrite] = []
            if fields.contains(.power) { writes.append(try SettingWrite(power, selection.power)) }
            if fields.contains(.color) { writes.append(try SettingWrite(color, selection.packedColor)) }
            if fields.contains(.brightness) { writes.append(try SettingWrite(brightness, selection.brightnessPercent)) }
            guard !writes.isEmpty else { return }
            let results = try await settings.writeMany(writes)
            guard results.count == writes.count else { throw RGBLightAccessError.unexpectedResponse }
            guard results.allSatisfy({ $0 == .ok }) else { throw RGBLightAccessError.mutationRefused(results) }
        }
    }

    func saveDefaults(_ observed: RGBLightSelection) async throws -> RGBLightPersistenceResult {
        let results = try await client.settings.writeMany([
            SettingWrite(RGBLightSettings.startupIsOn, observed.power),
            SettingWrite(RGBLightSettings.startupColor, observed.packedColor),
            SettingWrite(RGBLightSettings.startupBrightness, observed.brightnessPercent)
        ])
        guard results.count == 3 else { return .unknown }
        let accepted = results.filter { $0 == .ok }.count
        switch accepted {
        case 0: return .rejected
        case 1, 2: return .partialFailure
        default: break
        }

        // Settings read-back confirms the values accepted by firmware, not a Flash commit.
        if let startup = try? await readState(using: .startup), startup != observed { return .unknown }
        try Task.checkCancellation()
        let diagnostics = try? await client.errors.readMany([SettingsErrors.store, SettingsErrors.flashInitialization])
        try Task.checkCancellation()
        if diagnostics?.contains(where: { (try? $0.result.get().isActive) == true }) == true {
            return .acceptedWithStorageError
        }
        return .accepted
    }

    func readDiagnostics() async throws -> [ErrorRecord] {
        try await client.errors.readMany([RGBLightErrors.initialization, RGBLightErrors.output])
    }

    private struct Keys {
        let power: SettingKey<Bool>
        let color: SettingKey<UInt32>
        let brightness: SettingKey<UInt8>

        static let current = Keys(power: RGBLightSettings.isOn, color: RGBLightSettings.color,
                                  brightness: RGBLightSettings.brightness)
        static let startup = Keys(power: RGBLightSettings.startupIsOn, color: RGBLightSettings.startupColor,
                                  brightness: RGBLightSettings.startupBrightness)
    }

    private func readState(using keys: Keys) async throws -> RGBLightSelection {
        let records = try await client.settings.readMany([keys.power.address, keys.color.address, keys.brightness.address])
        guard let power = try records.get(keys.power),
              let color = try records.get(keys.color),
              let brightness = try records.get(keys.brightness) else {
            throw RGBLightAccessError.missingState
        }
        guard color <= 0xFFFFFF, brightness <= 100 else { throw RGBLightAccessError.invalidState }
        func component(_ shift: UInt32) -> CGFloat { CGFloat((color >> shift) & 0xFF) / 255 }
        let rgb = UIColor(red: component(16), green: component(8), blue: component(0), alpha: 1)
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var value: CGFloat = 0
        guard rgb.getHue(&hue, saturation: &saturation, brightness: &value, alpha: nil) else {
            throw RGBLightAccessError.invalidState
        }
        return RGBLightSelection(power: power, hue: hue, saturation: saturation,
                                 brightness: Double(brightness) / 100, colorValue: value)
    }
}

private extension RGBLightSelection {
    var brightnessPercent: UInt8 { UInt8((brightness * 100).rounded()) }

    @MainActor var packedColor: UInt32 {
        let color = UIColor(hue: hue, saturation: saturation, brightness: colorValue, alpha: 1)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: nil)
        func octet(_ channel: CGFloat) -> UInt32 { UInt32((min(1, max(0, channel)) * 255).rounded()) }
        return (octet(red) << 16) | (octet(green) << 8) | octet(blue)
    }
}
