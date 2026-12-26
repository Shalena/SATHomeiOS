import SwiftUI

/// Raw messages over a `terminal` connection. Opening it switches a `control` session to
/// `terminal`; leaving returns `control` only if the screen took it over and the session is
/// still open or being opened.
struct DataExchangeScreen: View {
    let sessions: SATDeviceSessions
    let device: DiscoveredDevice
    @State private var entryMode: SATConnectionMode?
    @State private var message = "Hello"
    @State private var format: MessageFormat = .text
    @State private var showSendError = false
    @FocusState private var isEditing: Bool

    private var payload: Data? { format.decode(message) }
    private var history: SATExchangeHistory { sessions.history(for: device.id) }
    private var messages: [ExchangeMessage] { history.messages }
    private var terminal: SATRawTerminal? { sessions.terminal(for: device.id) }
    private var isReady: Bool { terminal?.isOpen == true }
    private var canSend: Bool {
        guard let payload, (1...1024).contains(payload.count) else { return false }
        return terminal?.canSend == true
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SATLayout.DataExchange.contentSpacing) {
                Text("Пристрій SAT")
                    .satFont(.device)
                SATConnectionCard(sessions: sessions, device: device, mode: .terminal)
                if !isReady {
                    Button("Підключитися") {
                        sessions.connect(device.id, mode: .terminal)
                    }
                    .buttonStyle(SATPrimaryButtonStyle())
                    .disabled(sessions.phase(device.id) == .connecting)
                }
                if let status = terminal?.status {
                    Text(status)
                        .satFont(.caption)
                        .foregroundStyle(SATStyle.secondary)
                }
                ReplyStatusView(phase: history.replyPhase)

                HStack {
                    Text("Повідомлення")
                        .satFont(.section)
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
            .padding(.horizontal, SATLayout.Screen.horizontalInset)
            .padding(.top, SATLayout.DataExchange.topInset)
            .padding(.bottom, SATLayout.Screen.bottomInset)
            .frame(maxWidth: SATLayout.Screen.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .background(SATScreenBackground())
        .scrollDismissesKeyboard(.interactively)
        .modifier(SATNavigationTitle(title: "Обмін даними"))
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: SATLayout.DataExchange.panelSpacing) {
                Picker("Формат повідомлення", selection: $format) {
                    Text("Текст").tag(MessageFormat.text)
                    Text("HEX").tag(MessageFormat.hex)
                }
                .pickerStyle(.segmented)
                .tint(SATStyle.information)
                TextField(format == .text ? "Повідомлення" : "48 65 6C 6C 6F", text: $message, axis: .vertical)
                    .lineLimit(1...4)
                    .modifier(SATMessageInputFont(isHex: format == .hex))
                    .padding(SATLayout.DataExchange.fieldPadding)
                    .background(SATStyle.card, in: RoundedRectangle(cornerRadius: SATLayout.Radius.control))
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
                .satFont(.caption)
                .foregroundStyle((payload?.count ?? 1025) > 1024 ? SATStyle.accent : SATStyle.secondary)
                Button("Надіслати") {
                    guard let payload else { return }
                    isEditing = false
                    if terminal?.send(payload) == nil {
                        showSendError = true
                    }
                }
                .buttonStyle(SATPrimaryButtonStyle())
                .disabled(!canSend)
            }
            .padding(.horizontal, SATLayout.Screen.horizontalInset)
            .padding(.vertical, SATLayout.Panel.verticalInset)
            // No texture above the keyboard while the message is being edited.
            .background(SATPanelBackground(showsTexture: !isEditing))
        }
        .onAppear {
            // Only a connection that is open or being opened is switched; otherwise the
            // «Підключитися» button opens `terminal`.
            let phase = sessions.phase(device.id)
            guard entryMode == nil, phase == .ready || phase == .connecting,
                  sessions.mode(device.id) == .control else { return }
            entryMode = .control
            sessions.connect(device.id, mode: .terminal)
        }
        .onDisappear {
            defer { entryMode = nil }
            // Never reconnects after «Від’єднатися» or a lost connection.
            let phase = sessions.phase(device.id)
            guard entryMode == .control, phase == .ready || phase == .connecting else { return }
            sessions.connect(device.id, mode: .control)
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

private struct SATMessageInputFont: ViewModifier {
    let isHex: Bool
    @ScaledMetric(relativeTo: .body) private var pointSize: CGFloat = SATTypography.body.pointSize
    @ScaledMetric(relativeTo: .body) private var hexPointSize: CGFloat = 16

    func body(content: Content) -> some View {
        content.font(isHex
            ? .system(size: hexPointSize, design: .monospaced)
            : Font(SATTypography.body.uiFont(at: pointSize)))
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
                .satFont(.caption)
        case .received:
            Label("Отримано повідомлення від пристрою", systemImage: "arrow.down.circle")
                .satFont(.caption)
        case .noResponse:
            Text("Повідомлення від пристрою ще не надійшло. Автоматичного повтору не було.")
                .satFont(.caption)
                .foregroundStyle(SATStyle.secondary)
        case .unknown:
            Text("Результат обміну невідомий. Повідомлення не надсилалося повторно.")
                .satFont(.caption)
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
                .satFont(.caption)
                Spacer()
                Text(message.date, style: .time)
                    .satFont(.caption)
                    .foregroundStyle(SATStyle.secondary)
            }
            Text(message.value)
                .satFont(.body)
                .textSelection(.enabled)
            Text(message.data.map { String(format: "%02X", $0) }.joined(separator: " "))
                .font(.caption.monospaced())
                .foregroundStyle(SATStyle.secondary)
                .textSelection(.enabled)
            if message.direction == .outgoing {
                Text(deliveryText)
                    .satFont(.caption)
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
