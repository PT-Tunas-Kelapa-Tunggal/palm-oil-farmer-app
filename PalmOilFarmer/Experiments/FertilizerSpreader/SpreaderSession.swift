import Foundation
import Observation

@MainActor
protocol SpreaderSession: AnyObject {
    var isDemo: Bool { get }
    var connection: SpreaderBLEManager.Connection { get }
    var discovered: [DiscoveredSpreader] { get }
    var isScanning: Bool { get }
    var connectingID: UUID? { get }
    var deviceName: String? { get }
    var message: String? { get }
    var run: DispenseRun? { get }
    var lastFinished: FinishedDispense? { get }
    func startScan()
    func connect(to id: UUID)
    func reconnect()
    func disconnect()
    @discardableResult func dispense(liters: Double, zoneID: Int) -> Bool
    func stop()
}

extension SpreaderSession {
    var isRunning: Bool { run != nil }
}

extension SpreaderBLEManager: SpreaderSession {
    var isDemo: Bool { false }
}

/// The example garden never creates a Bluetooth central or writes to a peripheral.
@Observable
@MainActor
final class DemoSpreaderSession: SpreaderSession {
    let isDemo = true
    private let device = DiscoveredSpreader(id: UUID(), name: "KROPS Demo", rssi: 0)
    private(set) var connection: SpreaderBLEManager.Connection = .idle
    private(set) var run: DispenseRun?
    private(set) var lastFinished: FinishedDispense?
    @ObservationIgnored private var timer: Task<Void, Never>?

    var discovered: [DiscoveredSpreader] { connection == .scanning ? [device] : [] }
    var isScanning: Bool { false }
    var connectingID: UUID? { nil }
    var deviceName: String? { connection == .ready ? device.name : nil }
    var message: String? { nil }

    func startScan() { connection = .scanning }
    func connect(to id: UUID) {
        guard connection == .scanning, device.id == id else { return }
        connection = .ready
    }
    func reconnect() { startScan() }
    func disconnect() {
        stop()
        connection = .idle
    }

    @discardableResult
    func dispense(liters: Double, zoneID: Int) -> Bool {
        guard connection == .ready, run == nil, liters > 0 else { return false }
        let sample = DispenseRun(zoneID: zoneID, liters: liters, milliseconds: 3_000, startedAt: .now)
        run = sample
        timer = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(sample.milliseconds))
            guard !Task.isCancelled, self?.run?.id == sample.id else { return }
            self?.finish(completed: true)
        }
        return true
    }

    func stop() {
        timer?.cancel()
        finish(completed: false)
    }

    private func finish(completed: Bool) {
        guard let run else { return }
        lastFinished = FinishedDispense(runID: run.id, zoneID: run.zoneID, completed: completed)
        self.run = nil
        timer = nil
    }
}
