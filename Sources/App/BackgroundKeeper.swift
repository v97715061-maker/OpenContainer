import Foundation
import AVFoundation
import UIKit
import Darwin
import os

private struct MemoryLimitProperties {
    var active: Int32 = 0
    var activeAttr: UInt32 = 0
    var inactive: Int32 = 0
    var inactiveAttr: UInt32 = 0
}

@_silgen_name("memorystatus_control")
private func ocMemoryStatusControl(
    _ command: UInt32,
    _ pid: Int32,
    _ flags: UInt32,
    _ buffer: UnsafeMutableRawPointer?,
    _ buffersize: Int
) -> Int32

/// Фоновая работа приложения (TrollStore-сборка): удерживает процесс активным
/// через тихий аудиоканал и поднимает лимит памяти Jetsam до максимума.
final class BackgroundKeeper: NSObject, ObservableObject {
    static let shared = BackgroundKeeper()
    static let enabledKey = "trollstoreBackgroundKeepAlive"

    private static let cmdSetJetsamTaskLimit: UInt32 = 6
    private static let cmdGetMemlimitProperties: UInt32 = 8
    /// Запас, который оставляем системе, чтобы не уйти в kernel panic.
    static let systemReserveMB = 128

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
    @Published private(set) var memoryLimitMB = 0
    @Published private(set) var memoryLimitTargetMB = 0
    @Published private(set) var memoryLimitStatus = "Лимит не выставлен"

    private var player: AVAudioPlayer?
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var observers: [NSObjectProtocol] = []
    private var reapplyWorkItem: DispatchWorkItem?

    private override init() {
        super.init()
        if Self.isTrollStoreBuild {
            applyMaximumMemoryLimit()
        } else {
            refreshMemory()
        }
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
            guard let self else { return }
            self.applyMaximumMemoryLimit()
            self.scheduleReapply()
            guard self.isEnabled else { return }
            if self.isRunning { self.player?.play() } else { self.startAudio() }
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
        if Self.isTrollStoreBuild { applyMaximumMemoryLimit() }
        if enabled { start() } else { stop() }
        refreshMemory()
    }

    func startIfEnabled() {
        if Self.isTrollStoreBuild {
            applyMaximumMemoryLimit()
            scheduleReapply()
        } else {
            refreshMemory()
        }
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
        applyMaximumMemoryLimit()
        scheduleReapply()
        guard !isRunning else { return }
        startAudio()
        beginBackgroundTask()
        refreshMemory()
    }

    /// Ядро может применить лимит только после перехода процесса в active;
    /// поэтому повторяем установку лимита с небольшой задержкой.
    private func scheduleReapply() {
        reapplyWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, Self.isTrollStoreBuild else { return }
            self.applyMaximumMemoryLimit()
        }
        reapplyWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: item)
    }

    func stop() {
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        endBackgroundTask()
        isRunning = false
        statusText = "Выключено"
    }

    /// Максимальный лимит задачи: вся физическая RAM минус резерв системе.
    static func maximumLimitMB(physicalMB: Int) -> Int {
        max(512, physicalMB - systemReserveMB)
    }

    /// Поднимает лимит задачи в ядре через memorystatus_control.
    /// Dopamine-множитель jetsam применяется только к атрибутам posix_spawn
    /// (а для TrollStore-приложения launchd передаёт лимит «unlimited»),
    /// поэтому лимит выставляем напрямую из процесса.
    func applyMaximumMemoryLimit() {
        guard Self.isTrollStoreBuild else {
            memoryLimitStatus = "Доступно только в TrollStore-сборке"
            return
        }
        let physical = Int(ProcessInfo.processInfo.physicalMemory / (1024 * 1024))
        let target = Self.maximumLimitMB(physicalMB: physical)
        memoryLimitTargetMB = target
        let before = Self.readMemoryLimitMB()
        let result = ocMemoryStatusControl(
            Self.cmdSetJetsamTaskLimit,
            getpid(),
            UInt32(clamping: target),
            nil,
            0
        )
        if result == 0 {
            let after = Self.readMemoryLimitMB()
            memoryLimitMB = after > 0 ? after : target
            memoryLimitStatus = "Активен: \(memoryLimitMB) МБ (было \(before) МБ)"
        } else {
            let code = errno
            memoryLimitMB = before
            memoryLimitStatus = "Ошибка \(code): \(String(cString: strerror(code)))"
        }
        refreshMemory()
    }

    /// Обновляет данные о памяти: доступный запас до Jetsam и текущий footprint.
    func refreshMemory() {
        physicalMemoryMB = Int(ProcessInfo.processInfo.physicalMemory / (1024 * 1024))
        if Self.isTrollStoreBuild {
            let limit = Self.readMemoryLimitMB()
            if limit > 0 { memoryLimitMB = limit }
        }
        let available = os_proc_available_memory()
        availableMemoryMB = available > 0 ? Int(available / (1024 * 1024)) : 0
        footprintMB = Self.currentFootprintMB()
    }

    private static func readMemoryLimitMB() -> Int {
        var props = MemoryLimitProperties()
        let size = MemoryLayout<MemoryLimitProperties>.stride
        let result = withUnsafeMutablePointer(to: &props) { pointer in
            pointer.withMemoryRebound(to: UInt8.self, capacity: size) { bytePointer in
                ocMemoryStatusControl(cmdGetMemlimitProperties, getpid(), 0, bytePointer, size)
            }
        }
        guard result == 0 else { return 0 }
        return Int(props.active)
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
