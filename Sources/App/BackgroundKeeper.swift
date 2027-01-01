import Foundation
import AVFoundation
import UIKit
import os

/// Фоновая работа приложения (TrollStore-сборка): удерживает процесс активным
/// через тихий аудиоканал и показывает реальный лимит памяти Jetsam.
final class BackgroundKeeper: NSObject, ObservableObject {
    static let shared = BackgroundKeeper()
    static let enabledKey = "trollstoreBackgroundKeepAlive"

    /// В обычной сборке фон и расширенный лимит недоступны.
    static var isTrollStoreBuild: Bool {
        #if TROLLSTORE
        return true
        #else
        return false
        #endif
    }

    @Published private(set) var isRunning = false
    @Published private(set) var statusText = "Выключено"
    @Published private(set) var availableMemoryMB = 0
    @Published private(set) var footprintMB = 0
    @Published private(set) var physicalMemoryMB = 0

    private var player: AVAudioPlayer?
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var observers: [NSObjectProtocol] = []

    private override init() {
        super.init()
        refreshMemory()
        guard Self.isTrollStoreBuild else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            self?.handleInterruption(note)
        })
        observers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.isEnabled, !self.isRunning else { return }
            self.startAudio()
        })
        observers.append(center.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.isEnabled else { return }
            if self.isRunning { self.player?.play() } else { self.startAudio() }
            self.refreshMemory()
        })
        observers.append(center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.isEnabled else { return }
            if self.isRunning { self.player?.play() } else { self.startAudio() }
        })
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    var isEnabled: Bool {
        get {
            if let stored = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool {
                return stored
            }
            return Self.isTrollStoreBuild
        }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.enabledKey)
        }
    }

    /// Включает/выключает фоновый режим и сохраняет выбор пользователя.
    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        if enabled { start() } else { stop() }
        refreshMemory()
    }

    func startIfEnabled() {
        refreshMemory()
        guard isEnabled else {
            statusText = Self.isTrollStoreBuild ? "Выключено пользователем" : "Доступно только в TrollStore-сборке"
            return
        }
        start()
    }

    func start() {
        guard Self.isTrollStoreBuild else {
            statusText = "Доступно только в TrollStore-сборке (.tipa)"
            isRunning = false
            return
        }
        guard !isRunning else { return }
        startAudio()
        beginBackgroundTask()
        refreshMemory()
    }

    func stop() {
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        endBackgroundTask()
        isRunning = false
        statusText = "Выключено"
    }

    /// Обновляет данные о памяти: доступный запас до Jetsam и текущий footprint.
    func refreshMemory() {
        physicalMemoryMB = Int(ProcessInfo.processInfo.physicalMemory / (1024 * 1024))
        let available = os_proc_available_memory()
        availableMemoryMB = available > 0 ? Int(available / (1024 * 1024)) : 0
        footprintMB = Self.currentFootprintMB()
    }

    // MARK: - Аудио

    private func startAudio() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            if player == nil {
                let audio = try AVAudioPlayer(data: Self.silentWAV(duration: 1.0))
                audio.numberOfLoops = -1
                audio.volume = 1.0
                audio.prepareToPlay()
                player = audio
            }
            player?.play()
            isRunning = true
            statusText = "Фоновая работа активна (тихий аудиоканал)"
        } catch {
            isRunning = false
            statusText = "Не удалось включить фон: \(error.localizedDescription)"
        }
    }

    private func handleInterruption(_ note: Notification) {
        guard isEnabled,
              let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .ended {
            startAudio()
        }
    }

    private func beginBackgroundTask() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "OpenContainerKeepAlive") { [weak self] in
            guard let self else { return }
            self.endBackgroundTask()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, self.isEnabled else { return }
                if let player = self.player, !player.isPlaying {
                    player.play()
                }
                self.beginBackgroundTask()
            }
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    // MARK: - Тихий WAV

    private static func silentWAV(duration: Double) -> Data {
        let sampleRate = 8000
        let frames = Int(Double(sampleRate) * duration)
        let dataSize = frames * 2 // 16-bit mono
        var data = Data()
        func append32(_ value: UInt32) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        func append16(_ value: UInt16) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8))
        append32(UInt32(36 + dataSize))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        append32(16)
        append16(1) // PCM
        append16(1) // mono
        append32(UInt32(sampleRate))
        append32(UInt32(sampleRate * 2))
        append16(2)
        append16(16)
        data.append(contentsOf: Array("data".utf8))
        append32(UInt32(dataSize))
        data.append(Data(count: dataSize))
        return data
    }

    // MARK: - Память

    private static func currentFootprintMB() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size
        )
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPointer in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), intPointer, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return Int(info.phys_footprint / (1024 * 1024))
    }
}
