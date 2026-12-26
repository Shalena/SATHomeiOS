import Foundation
import Observation
import SATProtocol

/// In-memory device state; never persisted locally. The device is the only source of truth.
struct RGBLightSelection: Equatable {
    var power: Bool
    var hue: Double
    var saturation: Double
    var brightness: Double
    var colorValue: Double = 1
}

struct RGBLightFields: OptionSet {
    let rawValue: Int
    static let power = Self(rawValue: 1)
    static let color = Self(rawValue: 2)
    static let brightness = Self(rawValue: 4)
}

enum RGBLightUpdateRate: Int, CaseIterable {
    case hz10 = 10, hz20 = 20, hz25 = 25, hz30 = 30, hz60 = 60
}

enum RGBLightPersistenceResult: Equatable {
    case accepted, acceptedWithStorageError, rejected, partialFailure, unknown
}

/// Bound to a single live session.
@MainActor
protocol RGBLightControlling {
    func readState() async throws -> RGBLightSelection
    func apply(_ selection: RGBLightSelection, fields: RGBLightFields) async throws
    func saveDefaults(_ observed: RGBLightSelection) async throws -> RGBLightPersistenceResult
}

@MainActor @Observable
final class RGBLightViewModel {
    enum Status: Equatable {
        case unavailable, idle, pending, stale, failed
    }

    private(set) var desired: RGBLightSelection?
    private(set) var confirmed: RGBLightSelection?
    private(set) var status: Status
    private(set) var operationFailed = false
    private(set) var isSaving = false
    private(set) var saveResult: RGBLightPersistenceResult?
    private(set) var submittedCount = 0
    private(set) var sentCount = 0
    private(set) var confirmedCount = 0
    private(set) var coalescedCount = 0
    private(set) var lastConfirmationLatency: Duration?
    private(set) var lastMeasuredColorRate: Double?

    private let controller: (any RGBLightControlling)?
    private let interval: Duration
    private let colorInterval = Duration.seconds(1.0 / 15)
    private let supportsSaving: Bool
    @ObservationIgnored private var dirty: RGBLightFields = []
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var active = true
    @ObservationIgnored private var isReading = false
    private var editingFields: RGBLightFields = []
    @ObservationIgnored private var needsReadBack = false
    @ObservationIgnored private var saveRequested = false
    @ObservationIgnored private var lastSend: ContinuousClock.Instant?
    @ObservationIgnored private var lastColorSend: ContinuousClock.Instant?
    @ObservationIgnored private var lastColorResponse: ContinuousClock.Instant?

    /// Starts empty: controls appear only after the first successful read from the device.
    init(
        controller: (any RGBLightControlling)? = nil,
        rate: RGBLightUpdateRate = .hz25,
        supportsSaving: Bool = false
    ) {
        self.controller = controller
        self.supportsSaving = supportsSaving
        interval = .seconds(1.0 / Double(rate.rawValue))
        status = controller == nil ? .unavailable : .idle
    }

    var canEdit: Bool {
        active && controller != nil && confirmed != nil && desired != nil && !isSaving && status != .stale
    }

    var canSave: Bool { canEdit && supportsSaving && editingFields.isEmpty }

    func monitor() async {
        guard controller != nil else { return }
        while active && !Task.isCancelled {
            await refresh()
            do { try await Task.sleep(for: .milliseconds(1500)) } catch { return }
        }
    }

    private func refresh() async {
        guard active, let controller, worker == nil, !isReading, !isSaving, editingFields.isEmpty else { return }
        isReading = true
        defer {
            isReading = false
            if active, !Task.isCancelled, !dirty.isEmpty || saveRequested { startWorker() }
        }
        if confirmed == nil { status = .pending }
        do {
            let state = try await controller.readState()
            try Task.checkCancellation()
            guard active else { return }
            confirmed = state
            if dirty.isEmpty {
                desired = state
                status = .idle
            }
        } catch {
            guard active else { return }
            status = confirmed == nil ? .failed : .stale
        }
    }

    func setEditing(_ fields: RGBLightFields, _ editing: Bool) {
        if editing {
            editingFields.formUnion(fields)
        } else {
            editingFields.subtract(fields)
            if needsReadBack { startWorker() }
        }
    }

    func setPower(_ power: Bool) {
        update(.power) { $0.power = power }
    }

    func setColor(hue: Double, saturation: Double) {
        update(.color) {
            $0.hue = min(1, max(0, hue))
            $0.saturation = min(1, max(0, saturation))
            $0.colorValue = 1
        }
    }

    func setBrightness(_ brightness: Double) {
        update(.brightness) { $0.brightness = min(1, max(0, brightness)) }
    }

    func saveDefaults() {
        guard canSave else { return }
        saveResult = nil
        saveRequested = true
        isSaving = true
        startWorker()
    }

    func dismissOperationError() {
        operationFailed = false
    }

    func invalidate() {
        active = false
        worker?.cancel()
        dirty = []
        saveRequested = false
        isSaving = false
        status = confirmed == nil ? .unavailable : .stale
    }

    private func update(_ fields: RGBLightFields, change: (inout RGBLightSelection) -> Void) {
        guard canEdit, var next = desired else { return }
        change(&next)
        guard next != desired else { return }
        if !dirty.intersection(fields).isEmpty { coalescedCount += 1 }
        submittedCount += 1
        dirty.formUnion(fields)
        desired = next
        saveResult = nil
        status = .pending
        startWorker()
    }

    private func startWorker() {
        guard worker == nil, !isReading, let controller else { return }
        worker = Task { [weak self] in
            await self?.drain(controller)
        }
    }

    private func drain(_ controller: any RGBLightControlling) async {
        defer {
            worker = nil
            if active { isSaving = false }
        }
        let clock = ContinuousClock()
        var saveWriteStarted = false
        do {
            repeat {
                while active, !dirty.isEmpty {
                    if let lastSend {
                        try await clock.sleep(until: lastSend.advanced(by: interval))
                    }
                    try Task.checkCancellation()
                    guard active, let desired else { return }
                    var fields = dirty
                    let started = clock.now
                    if fields.contains(.color), let lastColorSend {
                        let nextColorSend = lastColorSend.advanced(by: colorInterval)
                        if started < nextColorSend {
                            fields.remove(.color)
                            if fields.isEmpty {
                                try await clock.sleep(until: nextColorSend)
                                continue
                            }
                        }
                    }
                    dirty.subtract(fields)
                    lastSend = started
                    if fields.contains(.color) { lastColorSend = started }
                    sentCount += 1
                    try await controller.apply(desired, fields: fields)
                    let response = clock.now
                    lastConfirmationLatency = started.duration(to: response)
                    if fields.contains(.color) {
                        if let lastColorResponse {
                            let elapsed = lastColorResponse.duration(to: response)
                            // A pause between adjustments is not part of the measured rate.
                            if elapsed > .zero, elapsed <= .seconds(1) {
                                lastMeasuredColorRate = Duration.seconds(1) / elapsed
                            }
                        }
                        lastColorResponse = response
                    }
                    needsReadBack = true
                }
                if active, needsReadBack, editingFields.isEmpty, !saveRequested {
                    let actual = try await controller.readState()
                    try Task.checkCancellation()
                    guard active else { return }
                    confirmed = actual
                    confirmedCount += 1
                    needsReadBack = false
                    operationFailed = false
                }
            } while active && !dirty.isEmpty

            if active, saveRequested {
                saveRequested = false
                let actual = try await controller.readState()
                try Task.checkCancellation()
                guard active else { return }
                confirmed = actual
                confirmedCount += 1
                needsReadBack = false
                saveWriteStarted = true
                let result = try await controller.saveDefaults(actual)
                try Task.checkCancellation()
                guard active else { return }
                saveResult = result
                if result == .accepted { operationFailed = false }
            }
            if active { status = needsReadBack ? .pending : .idle }
        } catch {
            guard active else { return }
            if isSaving {
                let canHaveWritten = (error as? SATError)?.isOutcomeUnknown ?? true
                saveResult = saveWriteStarted && canHaveWritten ? .unknown : .rejected
            } else {
                operationFailed = true
            }
            dirty = []
            needsReadBack = false
            saveRequested = false
            // Reconcile without replaying a mutation whose outcome may be unknown.
            let actual = try? await controller.readState()
            guard active else { return }
            if let actual {
                confirmed = actual
                desired = actual
                status = .idle
            } else {
                status = .stale
            }
        }
    }
}
