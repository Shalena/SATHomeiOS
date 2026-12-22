#if DEBUG
import SwiftUI

struct DevConsoleScreen: View {
    @Bindable var model: DevConsoleModel
    @State private var selectedTab = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerLayout {
                    Text("Керування зі стенда через LAN")
                        .satFont(.secondary)
                        .foregroundStyle(SATStyle.secondary)
                    if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                    Text("DEBUG")
                        .font(.caption.monospaced())
                        .padding(7)
                        .background(SATStyle.control, in: RoundedRectangle(cornerRadius: 6))
                }
                status
                Picker("Розділ консолі", selection: $selectedTab) {
                    Text("Підключення").tag(0)
                    Text("Події сеансу").tag(1)
                }
                .pickerStyle(.segmented)
                if selectedTab == 0 {
                    DevConsoleConnectionForm(model: model)
                } else {
                    DevConsoleJournal(entries: model.journal)
                }
            }
            .padding(24)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .background(SATStyle.surface)
        .scrollDismissesKeyboard(.immediately)
        .modifier(SATNavigationTitle(title: "Dev console"))
        .task { model.refreshAddress() }
    }

    private var headerLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout())
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(model.stateTitle).satFont(.caption)
            } icon: {
                Image(systemName: model.state == .connected ? "checkmark.circle.fill" : "network")
            }
            .accessibilityIdentifier("devConsoleStatus")
            .foregroundStyle(model.state == .connected ? SATStyle.information : model.networkError != nil ? SATStyle.accent : SATStyle.ink)
            if let peer = model.peerAddress {
                Text("Комп’ютер: \(peer)")
                    .font(.subheadline.monospaced())
                    .textSelection(.enabled)
            }
            if let error = model.networkError {
                Text(error).satFont(.caption).foregroundStyle(SATStyle.accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(model.state == .connected ? SATStyle.connected : model.networkError != nil ? SATStyle.accent.opacity(0.08) : SATStyle.card,
                    in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct DevConsoleConnectionForm: View {
    @Bindable var model: DevConsoleModel
    private enum Field { case port, token }
    @FocusState private var focusedField: Field?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SATCard {
                Text("IP iPhone").satFont(.caption).foregroundStyle(SATStyle.secondary)
                HStack {
                    Text(model.address ?? String(localized: "Wi-Fi недоступна"))
                        .font(.body.monospaced())
                        .textSelection(.enabled)
                    Spacer(minLength: 8)
                    if let address = model.address {
                        Button { UIPasteboard.general.string = address } label: {
                            Image(systemName: "doc.on.doc")
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Копіювати")
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Порт").satFont(.secondary)
                TextField("8765", text: $model.portText, prompt: Text("8765").foregroundStyle(SATStyle.secondary))
                    .focused($focusedField, equals: .port)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("devConsolePort")
                    .disabled(model.enabled)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Токен сеансу").satFont(.secondary)
                SecureField("Введіть токен", text: $model.token, prompt: Text("Введіть токен").foregroundStyle(SATStyle.secondary))
                    .focused($focusedField, equals: .token)
                    .submitLabel(.done)
                    .onSubmit { focusedField = nil }
                    .keyboardType(.asciiCapable)
                    .textContentType(.oneTimeCode)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("devConsoleToken")
                    .disabled(model.enabled)
            }
            Toggle("Не гасити екран, поки DEV Console увімкнена", isOn: $model.keepAwake)
                .satFont(.secondary)
                .tint(SATStyle.accent)
            if let error = model.validationError {
                Text(error).foregroundStyle(SATStyle.accent).satFont(.caption)
            }
            Button {
                focusedField = nil
                if model.enabled { model.disable() } else { model.enable() }
            } label: {
                Text(model.enabled ? "Вимкнути DEV Console" : "Увімкнути DEV Console")
            }
            .buttonStyle(SATPrimaryButtonStyle())
            .accessibilityIdentifier("devConsoleToggle")
            Text("ПК підключається до IP і порту цього iPhone. Залишайте застосунок відкритим; можна переходити між його екранами.")
                .satFont(.caption)
                .foregroundStyle(SATStyle.secondary)
            Text("Використовуйте лише довірену локальну мережу. TCP-трафік не зашифрований.")
                .satFont(.caption)
                .foregroundStyle(SATStyle.secondary)
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово") { focusedField = nil }
            }
        }
    }
}

private struct DevConsoleJournal: View {
    let entries: [DevJournalEntry]

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            if entries.isEmpty {
                Text("Події з’являться після ввімкнення консолі.")
                    .foregroundStyle(SATStyle.secondary)
            }
            ForEach(entries.reversed()) { entry in
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.date, style: .time)
                        .font(.caption2)
                        .foregroundStyle(SATStyle.secondary)
                    Text(entry.text).font(.footnote.monospaced())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Divider().overlay(SATStyle.border)
            }
            Text("Останні 200 подій. Повний JSONL-журнал зберігається на комп’ютері.")
                .satFont(.caption)
                .foregroundStyle(SATStyle.secondary)
        }
    }
}
#endif
