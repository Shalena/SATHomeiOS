//
//  Services.swift
//  SATHomeiOS
//
//  Created by Елена Острожинская on 13.10.2026.
//

import SwiftUI
import CoreBluetooth

struct ServicesView: View {
    let bluetoothManager: BluetoothManager
    let peripheral: CBPeripheral

    private var services: [CBService] {
        bluetoothManager.servicesByPeripheralID[peripheral.identifier] ?? []
    }


    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: SATLayout.Services.listSpacing) {
                ForEach(Array((bluetoothManager.discoveryErrorsByPeripheralID[peripheral.identifier] ?? []).enumerated()), id: \.offset) { _, error in
                    Text(error)
                        .satFont(.caption)
                        .foregroundStyle(SATStyle.accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                ForEach(services, id: \.uuid) { service in
                    let characteristics =
                          bluetoothManager.characteristicsByPeripheralID[peripheral.identifier]?[service.uuid.uuidString] ?? []
                    DisclosureGroup {
                        ForEach(characteristics, id: \.uuid) { characteristic in
                            CharacteristicRow(
                                characteristic: characteristic,
                                bluetoothManager: bluetoothManager,
                                peripheral: peripheral
                            )
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
                            Text(serviceName(for: service))
                            Text(service.uuid.uuidString)
                                .font(.caption.monospaced())
                                .foregroundStyle(SATStyle.secondary)
                            Text("\(service.characteristics?.count ?? 0) characteristics")
                                .satFont(.caption)
                        }
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SATStyle.card, in: RoundedRectangle(cornerRadius: SATLayout.Radius.control))
                }
            }
            .padding()
        }
        .background(SATScreenBackground())
        .modifier(SATNavigationTitle(title: "Services"))
    }
}

private struct CharacteristicRow: View {
    let characteristic: CBCharacteristic
    let bluetoothManager: BluetoothManager
    let peripheral: CBPeripheral

    @State private var selection: CharacteristicActionSelection?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), alignment: .leading),
              count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SATLayout.Services.listSpacing) {
            Text(characteristic.uuid.uuidString)
                .font(.caption.monospaced())

            if supportedActions.isEmpty {
                Text("No supported actions")
                    .satFont(.caption)
                    .foregroundStyle(SATStyle.secondary)
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: SATLayout.Services.listSpacing) {
                    ForEach(supportedActions) { action in
                        Button {
                            selection = CharacteristicActionSelection(
                                action: action,
                                characteristic: characteristic
                            )
                        } label: {
                            Label(action.title, systemImage: action.symbol)
                                .satFont(.button)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(SATLayout.Services.chipPadding)
                                .background(SATStyle.information.opacity(0.08), in: RoundedRectangle(cornerRadius: SATLayout.Radius.chip))
                                .overlay {
                                    RoundedRectangle(cornerRadius: SATLayout.Radius.chip)
                                        .stroke(SATStyle.information.opacity(0.15), lineWidth: SATLayout.Size.hairline)
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, SATLayout.Services.rowVerticalPadding)
        .sheet(item: $selection) { selection in
            CharacteristicActionDetailView(
                action: selection.action,
                characteristic: selection.characteristic,
                bluetoothManager: bluetoothManager,
                peripheral: peripheral
            )
            .presentationDetents([.medium, .large])
        }
    }

    private var supportedActions: [CharacteristicAction] {
        let properties = characteristic.properties
        return CharacteristicAction.allCases.filter { action in
            switch action {
            case .read: properties.contains(.read)
            case .write: properties.contains(.write)
            case .writeWithoutResponse: properties.contains(.writeWithoutResponse)
            case .notify: properties.contains(.notify)
            case .indicate: properties.contains(.indicate)
            }
        }
    }
}

private enum CharacteristicAction: String, CaseIterable, Identifiable {
    case read
    case write
    case writeWithoutResponse
    case notify
    case indicate

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .read: "Read"
        case .write: "Write"
        case .writeWithoutResponse: "Write without response"
        case .notify: "Notify"
        case .indicate: "Indicate"
        }
    }

    var symbol: String {
        switch self {
        case .read: "arrow.down.to.line"
        case .write, .writeWithoutResponse: "arrow.up.to.line"
        case .notify, .indicate: "bell"
        }
    }
}

private struct CharacteristicActionSelection: Identifiable {
    let action: CharacteristicAction
    let characteristic: CBCharacteristic

    var id: String {
        "\(action.rawValue)-\(characteristic.service?.uuid.uuidString ?? "unknown-service")-\(characteristic.uuid.uuidString)"
    }
}

private struct CharacteristicActionDetailView: View {
    let action: CharacteristicAction
    let characteristic: CBCharacteristic
    let bluetoothManager: BluetoothManager
    let peripheral: CBPeripheral

    var body: some View {
        Group {
            switch action {
            case .read:
                ReadCharacteristicView(
                    characteristic: characteristic,
                    bluetoothManager: bluetoothManager,
                    peripheral: peripheral
                )
            case .write, .writeWithoutResponse:
                WriteCharacteristicView(
                    action: action,
                    characteristic: characteristic,
                    bluetoothManager: bluetoothManager,
                    peripheral: peripheral
                )
            case .notify, .indicate:
                SubscriptionCharacteristicView(
                    action: action,
                    characteristic: characteristic,
                    bluetoothManager: bluetoothManager,
                    peripheral: peripheral
                )
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct ReadCharacteristicView: View {
    let characteristic: CBCharacteristic
    let bluetoothManager: BluetoothManager
    let peripheral: CBPeripheral

    var body: some View {
        VStack(alignment: .leading, spacing: SATLayout.Services.readSpacing) {
            Text("Read value")
                .satFont(.screenTitle)
            Text(characteristic.uuid.uuidString)
                .font(.caption.monospaced())
                .foregroundStyle(SATStyle.secondary)

            if let status = bluetoothManager.status(for: characteristic, on: peripheral) {
                Text(status)
                    .satFont(.caption)
            }

            Group {
                if let value = bluetoothManager.value(for: characteristic, on: peripheral) {
                    Text(value)
                } else {
                    Text("No value read yet.")
                }
            }
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button("Read again") {
                bluetoothManager.readValue(for: characteristic, from: peripheral)
            }
            .satFont(.button)
            .buttonStyle(SATPrimaryButtonStyle())
        }
        .onAppear {
            bluetoothManager.readValue(for: characteristic, from: peripheral)
        }
    }
}

private struct WriteCharacteristicView: View {
    let action: CharacteristicAction
    let characteristic: CBCharacteristic
    let bluetoothManager: BluetoothManager
    let peripheral: CBPeripheral

    @State private var message = "Hello"
    @State private var sentAt: Date?

    private var writeType: CBCharacteristicWriteType {
        action == .write ? .withResponse : .withoutResponse
    }

    var body: some View {
        let messages = bluetoothManager.incomingMessages(on: peripheral)
        let response = messages.last(where: { incoming in
            sentAt.map { $0 < incoming.receivedAt } ?? false
        })

        return ScrollView {
            VStack(alignment: .leading, spacing: SATLayout.Screen.cardSpacing) {
                Text(action.title)
                    .satFont(.screenTitle)
                Text(characteristic.uuid.uuidString)
                    .font(.caption.monospaced())
                    .foregroundStyle(SATStyle.secondary)

                TextField("String to send", text: $message, prompt: Text("String to send").foregroundStyle(SATStyle.secondary))
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()

                Button("Send string") {
                    let sendTime = Date()
                    if bluetoothManager.writeValue(
                        message,
                        to: characteristic,
                        on: peripheral,
                        type: writeType
                    ) {
                        sentAt = sendTime
                    }
                }
                .satFont(.button)
                .buttonStyle(SATPrimaryButtonStyle())
                .disabled(message.isEmpty || !bluetoothManager.canSend(to: characteristic, on: peripheral))

                if let status = bluetoothManager.status(for: characteristic, on: peripheral) {
                    Text(status)
                        .satFont(.caption)
                }

                Divider().overlay(SATStyle.border)
                Label("Device response", systemImage: "bubble.left.and.bubble.right")
                    .satFont(.section)

                if let response {
                    VStack(alignment: .leading, spacing: SATLayout.Services.detailSpacing) {
                        Label("Message received after send", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(SATStyle.information)
                        Text(response.characteristicUUID)
                            .font(.caption.monospaced())
                            .foregroundStyle(SATStyle.secondary)
                        Text(response.value)
                            .textSelection(.enabled)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SATStyle.connected, in: RoundedRectangle(cornerRadius: SATLayout.Radius.bubble))
                } else if sentAt != nil {
                    Label("Waiting for a device message…", systemImage: "clock")
                        .foregroundStyle(SATStyle.secondary)
                } else {
                    Text("Send a string to watch for the device's response.")
                        .foregroundStyle(SATStyle.secondary)
                }

                Text("Listening characteristics")
                    .satFont(.section)
                if bluetoothManager.responseCharacteristics(on: peripheral).isEmpty {
                    Text("No Notify or Indicate characteristics were discovered.")
                        .satFont(.caption)
                        .foregroundStyle(SATStyle.secondary)
                } else {
                    ForEach(bluetoothManager.responseCharacteristics(on: peripheral), id: \.uuid) { responseCharacteristic in
                        VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
                            Text(responseCharacteristic.uuid.uuidString)
                                .font(.caption.monospaced())
                            Text(bluetoothManager.status(for: responseCharacteristic, on: peripheral)
                                 ?? "Subscribing…")
                                .satFont(.caption)
                                .foregroundStyle(SATStyle.secondary)
                        }
                    }
                }

                Text("Messages are shown with their source characteristic. A message received after sending is not necessarily correlated to that write.")
                    .satFont(.caption)
                    .foregroundStyle(SATStyle.secondary)

                if !messages.isEmpty {
                    Text("Incoming messages")
                        .satFont(.section)
                    ForEach(messages.reversed()) { incomingMessage in
                        VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
                            Text(incomingMessage.characteristicUUID)
                                .font(.caption.monospaced())
                                .foregroundStyle(SATStyle.secondary)
                            Text(incomingMessage.value)
                                .textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(SATLayout.Services.messagePadding)
                        .background(SATStyle.card, in: RoundedRectangle(cornerRadius: SATLayout.Radius.chip))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear {
            bluetoothManager.subscribeToResponseCharacteristics(on: peripheral)
        }
    }
}

private struct SubscriptionCharacteristicView: View {
    let action: CharacteristicAction
    let characteristic: CBCharacteristic
    let bluetoothManager: BluetoothManager
    let peripheral: CBPeripheral

    var body: some View {
        VStack(alignment: .leading, spacing: SATLayout.Screen.cardSpacing) {
            Text(action.title)
                .satFont(.screenTitle)
            Text(characteristic.uuid.uuidString)
                .font(.caption.monospaced())
                .foregroundStyle(SATStyle.secondary)
            Text(action == .notify
                 ? LocalizedStringResource("Listen for notifications from this characteristic.")
                 : LocalizedStringResource("Listen for indications from this characteristic."))

            Button(characteristic.isNotifying ? LocalizedStringResource("Stop listening") : LocalizedStringResource("Start listening")) {
                bluetoothManager.setNotifications(
                    enabled: !characteristic.isNotifying,
                    for: characteristic,
                    on: peripheral
                )
            }
            .satFont(.button)
            .buttonStyle(SATPrimaryButtonStyle())

            if let status = bluetoothManager.status(for: characteristic, on: peripheral) {
                Text(status)
                    .satFont(.caption)
            }

            Text("Latest device message")
                .satFont(.section)
            if let message = bluetoothManager.incomingMessages(on: peripheral).last(where: {
                $0.characteristicUUID == characteristic.uuid.uuidString
            }) {
                Text(message.value)
                    .textSelection(.enabled)
            } else {
                Text("No message received yet.")
            }
        }
    }
}

private func serviceName(for service: CBService) -> LocalizedStringResource {
    switch service.uuid.uuidString.uppercased() {
    case "180A": "Device Information"
    default: "Service"
    }
}
