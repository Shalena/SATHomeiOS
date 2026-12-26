import SATCatalog
import SATProtocol
import SwiftUI

struct DeviceSystemSummary: View {
    let clock: DeviceClockService?
    let wifi: DeviceWiFiService?
    @State private var reading: DeviceClockReading?
    @State private var wifiStatus: WifiStatus?

    var body: some View {
        SATCard {
            Text("Device clock").satFont(.section)
            LabeledContent("Time") {
                if let date = reading?.date { Text(date, style: .time) } else { Text("—") }
            }
            LabeledContent("Date") {
                if let date = reading?.date { Text(date, style: .date) } else { Text("—") }
            }
            LabeledContent("Time source") { Text(sourceTitle(reading?.source)) }
            LabeledContent(reading?.source == .manual ? "Last time set" : "Last synchronization") {
                if let date = reading?.lastSynchronization {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                } else {
                    Text("—")
                }
            }
            if let date = reading?.lastMeasurement {
                LabeledContent("Last time measurement") {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                }
            }
            if reading?.date == nil {
                Text(reading == nil ? "No device data" : "Device time not set")
                    .satFont(.status)
            }
            NavigationLink {
                if let clock { DeviceClockSettings(clock: clock) }
            } label: {
                Text("Time settings").satFont(.button)
            }
            .disabled(clock == nil)
        }
        .satFont(.body)
        SATCard {
            Text("Wi-Fi").satFont(.section)
            DeviceWiFiStatus(status: wifiStatus)
            NavigationLink {
                if let wifi { DeviceWiFiSettings(wifi: wifi) }
            } label: {
                Text("Wi-Fi settings").satFont(.button)
            }
            .disabled(wifi == nil)
        }
        .satFont(.body)
        .task {
            reading = try? await clock?.readClock()
            wifiStatus = try? await wifi?.status()
        }
    }

    private func sourceTitle(_ source: TimeSource?) -> LocalizedStringKey {
        switch source {
        case nil: "—"
        case .other: "Other time source"
        case .rtc: "RTC"
        case .manual: "Manual time"
        case .sntp: "SNTP"
        case .phone: "Phone"
        case .coordinator: "Coordinator"
        case .gps: "GPS"
        default: "Unknown time source"
        }
    }

}

private struct DeviceWiFiStatus: View {
    let status: WifiStatus?

    var body: some View {
        if let status {
            if !status.isReady { Text("Wi-Fi is not ready") }
            if status.operation == .connecting { Text("Connecting…") }
            if status.operation == .disconnecting { Text("Disconnecting Wi-Fi…") }
            if status.isAssociated {
                Text(verbatim: status.ssid.description)
                if status.ip == WifiIPAddress() {
                    Text("Waiting for IP address")
                } else {
                    Text(verbatim: status.ip.description)
                }
            } else if status.isReady && status.operation == .none {
                Text("Не підключено")
            }
        } else {
            Text("No device data")
        }
    }
}

struct DeviceClockSettings: View {
    let clock: DeviceClockService
    @State private var mode: TimeMode?
    @State private var reading: DeviceClockReading?
    @State private var selectedDate = Date(timeIntervalSince1970: 0)
    @State private var server = ""
    @State private var interval = ""
    @State private var busy = false
    @State private var failed = false
    @State private var operation: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(spacing: SATLayout.Screen.cardSpacing) {
                SATCard {
                    if let date = reading?.date {
                        Text(date.formatted(date: .abbreviated, time: .standard))
                    } else {
                        Text(reading == nil ? "No device data" : "Device time not set")
                    }
                    Button(mode == .manual ? "Use automatic time" : "Use manual time") {
                        let requested: TimeMode = mode == .manual ? .automatic : .manual
                        run { try await clock.setMode(requested) }
                    }
                    .disabled(mode == nil)
                    if mode == .manual {
                        DatePicker("Date and time", selection: $selectedDate,
                                   in: Date(timeIntervalSince1970: 0)...Date(timeIntervalSince1970: 7_258_118_399))
                        Button("Set device time") { run { _ = try await clock.setTime(selectedDate) } }
                        Button("Set time from iPhone") { run { _ = try await clock.setTime(Date()) } }
                    }
                }
                SATCard {
                    TextField("NTP server", text: $server)
                        .textInputAutocapitalization(.never)
                    TextField("NTP interval (hours)", text: $interval)
                        .keyboardType(.numberPad)
                    Button("Save NTP settings") {
                        guard let hours = UInt32(interval) else { return }
                        run { try await clock.setNTP(server: server, interval: hours) }
                    }
                    .disabled(mode == nil || UInt32(interval).map { !(1...24).contains($0) } != false)
                }
                if failed { Text("Could not confirm device operation").satFont(.status) }
                if busy { ProgressView() }
            }
            .padding(SATLayout.Screen.horizontalInset)
        }
        .disabled(busy)
        .background(SATScreenBackground())
        .modifier(SATNavigationTitle(title: "Time settings"))
        .task { await refresh() }
        .onDisappear { operation?.cancel() }
    }

    private func refresh() async {
        mode = try? await clock.mode()
        reading = try? await clock.readClock()
        if let actual = try? await clock.ntp() {
            server = actual.server
            interval = String(actual.interval)
        }
    }

    private func run(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        failed = false
        operation = Task {
            defer { busy = false }
            do { try await action() } catch { failed = true }
            if !Task.isCancelled { await refresh() }
        }
    }
}

struct DeviceWiFiSettings: View {
    let wifi: DeviceWiFiService
    @State private var status: WifiStatus?
    @State private var networks: WifiScan?
    @State private var profiles: [UInt8: WifiProfile] = [:]
    @State private var selectedSSID: WireString?
    @State private var manualSSID = ""
    @State private var password = ""
    @State private var addOutcome: WifiAddProfileResult?
    @State private var busy = false
    @State private var failed = false
    @State private var operation: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(spacing: SATLayout.Screen.cardSpacing) {
                SATCard {
                    DeviceWiFiStatus(status: status)
                    Button("Scan for networks") { run { networks = try await wifi.scan() } }
                    if status?.isAssociated == true || status?.operation == .connecting {
                        Button("Disconnect Wi-Fi") { run { try await wifi.disconnect() } }
                    }
                }
                if let networks {
                    SATCard {
                        Text(verbatim: "\(networks.networks.count) / \(networks.total)")
                        ForEach(Array(networks.networks.enumerated()), id: \.offset) { _, network in
                            Button {
                                password = ""
                                selectedSSID = network.ssid
                            } label: {
                                if network.ssid.isEmpty { Text("Hidden network") }
                                else { Text(verbatim: network.ssid.description) }
                            }
                            .disabled(network.ssid.isEmpty)
                        }
                    }
                }
                SATCard {
                    if let selectedSSID {
                        Text(verbatim: selectedSSID.description)
                        Button("Use another Wi-Fi network") {
                            self.selectedSSID = nil
                            password = ""
                        }
                    } else {
                        TextField("Wi-Fi network name", text: $manualSSID)
                            .textInputAutocapitalization(.never)
                    }
                    SecureField("Wi-Fi password", text: $password)
                    Button("Add Wi-Fi profile", action: addProfile)
                        .disabled(profileSSID == nil || !validPassword)
                    if let addOutcome {
                        switch addOutcome {
                        case .added: Text("Wi-Fi profile added")
                        case .duplicateSSID: Text("Wi-Fi profile already exists")
                        case .invalidCredentials: Text("Invalid Wi-Fi credentials")
                        case .noFreeSlot: Text("No free Wi-Fi profile slot")
                        default: Text("Could not confirm device operation")
                        }
                    }
                }
                if !profiles.isEmpty {
                    SATCard {
                        Text("Wi-Fi profiles").satFont(.section)
                        ForEach(profiles.keys.sorted(), id: \.self) { slot in
                            if let profile = profiles[slot] {
                                Text(verbatim: profile.ssid.description)
                                Button("Підключитися") {
                                    run {
                                        let result = try await wifi.connect(slot)
                                        guard result.isOK else { throw DeviceSystemError.refused }
                                        let deadline = ContinuousClock.now.advanced(by: .seconds(30))
                                        repeat {
                                            let current = try await wifi.status()
                                            status = current
                                            if current.operation != .connecting {
                                                guard current.isAssociated, Int(current.profile) == Int(slot) else {
                                                    throw DeviceSystemError.refused
                                                }
                                                return
                                            }
                                            try await Task.sleep(for: .seconds(1))
                                        } while ContinuousClock.now < deadline
                                        throw DeviceSystemError.valueNotConfirmed
                                    }
                                }
                                Button("Remove Wi-Fi profile", role: .destructive) {
                                    run {
                                        let result = try await wifi.removeProfile(slot)
                                        guard result.isOK, result.response == .ok else { throw DeviceSystemError.refused }
                                    }
                                }
                            }
                        }
                    }
                }
                if failed { Text("Could not confirm device operation").satFont(.status) }
                if busy { ProgressView() }
            }
            .padding(SATLayout.Screen.horizontalInset)
        }
        .disabled(busy)
        .background(SATScreenBackground())
        .modifier(SATNavigationTitle(title: "Wi-Fi settings"))
        .task { await refresh() }
        .onDisappear {
            operation?.cancel()
            password = ""
        }
    }

    private var profileSSID: WireString? {
        if let selectedSSID { return selectedSSID }
        guard (1...32).contains(manualSSID.utf8.count) else { return nil }
        return try? WireString(manualSSID)
    }

    private var validPassword: Bool {
        let bytes = password.utf8
        guard !bytes.contains(0) else { return false }
        return bytes.isEmpty || (8...63).contains(bytes.count) || (
            bytes.count == 64 && bytes.allSatisfy { (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }
        )
    }

    private func addProfile() {
        guard let ssid = profileSSID, validPassword else { return }
        let credential = password
        password = ""
        addOutcome = nil
        run {
            let result = try await wifi.addProfile(ssid: ssid, password: credential)
            addOutcome = result.response.result
            if result.isOK, result.response.result == .added {
                guard result.response.index < 4 else { throw DeviceSystemError.valueNotConfirmed }
                selectedSSID = nil
                manualSSID = ""
            }
        }
    }

    private func refresh() async {
        status = try? await wifi.status()
        var observed: [UInt8: WifiProfile] = [:]
        for slot in UInt8(0)...3 {
            guard !Task.isCancelled else { return }
            if let result = try? await wifi.profile(slot), result.isOK, result.response.result == .ok {
                observed[slot] = result.response
            }
        }
        profiles = observed
    }

    private func run(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        failed = false
        operation = Task {
            defer { busy = false }
            do { try await action() } catch { failed = true }
            if !Task.isCancelled { await refresh() }
        }
    }
}
