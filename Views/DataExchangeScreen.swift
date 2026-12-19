import SwiftUI

struct DataExchangeScreen: View {
    let bluetoothManager: BluetoothManager
    let device: DiscoveredDevice
    @State private var message = "Hello"
    @State private var format: MessageFormat = .text
    @State private var showSendError = false
    @FocusState private var isEditing: Bool

    private var payload: Data? { format.decode(message) }
    private var messages: [ExchangeMessage] {
        bluetoothManager.exchangeMessages[device.id] ?? []
    }
    private var isReady: Bool {
        bluetoothManager.phase(on: device.peripheral) == .ready
    }
    private var canSend: Bool {
        guard let payload, (1...1024).contains(payload.count),
              let rx = bluetoothManager.satRX(on: device.peripheral) else { return false }
        return bluetoothManager.canSend(to: rx, on: device.peripheral)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Пристрій SAT")
                    .font(SATStyle.font(23, weight: .bold, relativeTo: .title2))
                SATConnectionCard(bluetoothManager: bluetoothManager, device: device)
                if !isReady {
                    Button("Підключитися") {
                        bluetoothManager.connect(device.peripheral)
                    }
                    .buttonStyle(SATPrimaryButtonStyle())
                    .disabled(bluetoothManager.phase(on: device.peripheral) == .connecting
                              || bluetoothManager.phase(on: device.peripheral) == .preparing)
                }
                if let rx = bluetoothManager.satRX(on: device.peripheral),
                   let status = bluetoothManager.status(for: rx, on: device.peripheral) {
                    Text(status)
                        .font(SATStyle.font(13))
                        .foregroundStyle(SATStyle.secondary)
                }
                ReplyStatusView(phase: bluetoothManager.replyPhases[device.id] ?? .idle)

                HStack {
                    Text("Повідомлення")
                        .font(SATStyle.font(18, weight: .bold))
                    Spacer()
                    Text(messages.count.formatted())
                        .foregroundStyle(SATStyle.secondary)
                }
                if messages.isEmpty {
                    Text("Надішліть повідомлення. Отримані від пристрою дані з’являться тут.")
                        .foregroundStyle(SATStyle.secondary)
                } else {
                    ForEach(messages.reversed()) { entry in
                        ExchangeMessageRow(message: entry)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 24)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .modifier(SATNavigationTitle(title: "Обмін даними"))
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Формат повідомлення", selection: $format) {
                    Text("Текст").tag(MessageFormat.text)
                    Text("HEX").tag(MessageFormat.hex)
                }
                .pickerStyle(.segmented)
                .tint(SATStyle.accent)
                TextField(format == .text ? "Повідомлення" : "48 65 6C 6C 6F", text: $message, axis: .vertical)
                    .lineLimit(1...4)
                    .font(SATStyle.font(16))
                    .padding(14)
                    .background(SATStyle.card, in: RoundedRectangle(cornerRadius: 12))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($isEditing)
                HStack {
                    if let payload {
                        Text("\(payload.count) / 1024 байти")
                    } else {
                        Text("Введіть повні HEX-пари, наприклад 48 65.")
                    }
                }
                .font(SATStyle.font(12))
                .foregroundStyle((payload?.count ?? 1025) > 1024 ? SATStyle.accent : SATStyle.secondary)
                Button("Надіслати") {
                    guard let payload else { return }
                    isEditing = false
                    if !bluetoothManager.sendMessage(payload, on: device.peripheral) {
                        showSendError = true
                    }
                }
                .buttonStyle(SATPrimaryButtonStyle())
                .disabled(!canSend)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(SATStyle.surface)
        }
        .onChange(of: format) { oldValue, newValue in
            if let data = oldValue.decode(message) {
                message = newValue == .hex
                    ? data.map { String(format: "%02X", $0) }.joined(separator: " ")
                    : String(data: data, encoding: .utf8) ?? ""
            } else {
                message = ""
            }
        }
        .alert("Не вдалося надіслати повідомлення", isPresented: $showSendError) {
            Button("Гаразд", role: .cancel) {}
        } message: {
            Text("Перевірте з’єднання й повторіть спробу.")
        }
    }
}

enum MessageFormat: Hashable {
    case text, hex

    func decode(_ value: String) -> Data? {
        if self == .text { return Data(value.utf8) }
        let compact = value.filter { !$0.isWhitespace }
        guard compact.count.isMultiple(of: 2),
              compact.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) })
        else { return nil }
        let characters = Array(compact)
        var bytes: [UInt8] = []
        for index in stride(from: 0, to: characters.count, by: 2) {
            guard let byte = UInt8(String(characters[index...index + 1]), radix: 16) else { return nil }
            bytes.append(byte)
        }
        return Data(bytes)
    }
}

private struct ReplyStatusView: View {
    let phase: SATReplyPhase

    var body: some View {
        switch phase {
        case .idle:
            EmptyView()
        case .waiting:
            Label("Очікуємо повідомлення від пристрою…", systemImage: "clock")
                .font(SATStyle.font(13))
        case .received:
            Label("Отримано повідомлення від пристрою", systemImage: "arrow.down.circle")
                .font(SATStyle.font(13))
        case .noResponse:
            Text("Повідомлення від пристрою ще не надійшло. Автоматичного повтору не було.")
                .font(SATStyle.font(13))
                .foregroundStyle(SATStyle.secondary)
        case .unknown:
            Text("Результат обміну невідомий. Повідомлення не надсилалося повторно.")
                .font(SATStyle.font(13))
                .foregroundStyle(SATStyle.secondary)
        }
    }
}

private struct ExchangeMessageRow: View {
    let message: ExchangeMessage

    var body: some View {
        SATCard {
            HStack {
                Label(
                    message.direction == .outgoing ? "З телефона" : "Від пристрою",
                    systemImage: message.direction == .outgoing ? "arrow.up.right" : "arrow.down.left"
                )
                .font(SATStyle.font(12, weight: .semibold))
                Spacer()
                Text(message.date, style: .time)
                    .font(SATStyle.font(12))
                    .foregroundStyle(SATStyle.secondary)
            }
            Text(message.value)
                .font(SATStyle.font(17))
                .textSelection(.enabled)
            Text(message.data.map { String(format: "%02X", $0) }.joined(separator: " "))
                .font(.caption.monospaced())
                .foregroundStyle(SATStyle.secondary)
                .textSelection(.enabled)
            if message.direction == .outgoing {
                Text(deliveryText)
                    .font(SATStyle.font(12))
                    .foregroundStyle(SATStyle.secondary)
            }
        }
    }

    private var deliveryText: LocalizedStringKey {
        switch message.delivery {
        case .sending: "Надсилання…"
        case .acknowledged: "Усі фрагменти прийнято"
        case .failed: "Не надіслано"
        case .unknown: "Доставку не підтверджено"
        }
    }
}
