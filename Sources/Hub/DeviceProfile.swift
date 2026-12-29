import Foundation
import Darwin
import os

/// Вердикт совместимости модели с устройством.
enum ModelVerdict {
    case recommended
    case fits
    case risky
    case tooBig
}

/// Профиль устройства: RAM, оценка лимита jetsam и рекомендация модели.
struct DeviceProfile {
    let totalRAM: UInt64
    let currentFootprint: UInt64
    let availableBeforeJetsam: UInt64
    let estimatedJetsamLimit: UInt64
    let deviceIdentifier: String
    let deviceName: String
    let cpuCount: Int

    /// Безопасный запас под веса модели (с вычетом текущего потребления и буфера).
    var memoryBudget: UInt64 {
        let margin: UInt64 = 350 * 1024 * 1024
        let usable = estimatedJetsamLimit > currentFootprint ? estimatedJetsamLimit - currentFootprint : 0
        return usable > margin ? usable - margin : 0
    }

    /// Полная оценка памяти под модель: веса + KV-кэш и буферы llama.cpp.
    static func requiredMemory(for model: CatalogModel) -> UInt64 {
        let weights = UInt64(max(0, model.sizeBytes))
        let overhead = max(UInt64(300 * 1024 * 1024), weights / 12)
        return weights + overhead
    }

    func verdict(for model: CatalogModel) -> ModelVerdict {
        let required = Self.requiredMemory(for: model)
        let usable = estimatedJetsamLimit > currentFootprint ? estimatedJetsamLimit - currentFootprint : 0
        if recommendedModel?.id == model.id { return .recommended }
        if required <= memoryBudget { return .fits }
        if required <= usable { return .risky }
        return .tooBig
    }

    /// Самая крупная модель, которая гарантированно помещается в бюджет памяти.
    var recommendedModel: CatalogModel? {
        let sorted = ModelCatalog.all.sorted { $0.sizeBytes > $1.sizeBytes }
        if let fitting = sorted.first(where: { Self.requiredMemory(for: $0) <= memoryBudget }) {
            return fitting
        }
        return ModelCatalog.all.min { $0.sizeBytes < $1.sizeBytes }
    }

    var isUsingFallbackEstimate: Bool { availableBeforeJetsam == 0 }

    // MARK: - Сбор данных с устройства

    static func current() -> DeviceProfile {
        let totalRAM = ProcessInfo.processInfo.physicalMemory
        let footprint = Self.physFootprint()
        let available = Self.availableMemory()
        let identifier = Self.machineIdentifier()

        let jetsam: UInt64
        if available > 0 {
            jetsam = footprint + available
        } else {
            jetsam = Self.heuristicJetsamLimit(totalRAM: totalRAM)
        }

        return DeviceProfile(
            totalRAM: totalRAM,
            currentFootprint: footprint,
            availableBeforeJetsam: available,
            estimatedJetsamLimit: jetsam,
            deviceIdentifier: identifier,
            deviceName: Self.marketingName(for: identifier),
            cpuCount: ProcessInfo.processInfo.activeProcessorCount
        )
    }

    private static func physFootprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result: kern_return_t = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), rebound, &count)
            }
        }
        return result == KERN_SUCCESS ? info.phys_footprint : 0
    }

    private static func availableMemory() -> UInt64 {
        let value = os_proc_available_memory()
        return value > 0 ? UInt64(value) : 0
    }

    /// Консервативная оценка лимита jetsam, если система не сообщила доступную память.
    static func heuristicJetsamLimit(totalRAM: UInt64) -> UInt64 {
        let gb = Double(totalRAM) / 1_073_741_824.0
        let limitGB: Double
        switch gb {
        case ..<2.5: limitGB = 1.1
        case ..<3.5: limitGB = 1.7
        case ..<4.5: limitGB = 2.3
        case ..<6.5: limitGB = 3.0
        case ..<8.5: limitGB = 3.8
        default: limitGB = min(gb * 0.5, 6.0)
        }
        return UInt64(limitGB * 1_073_741_824.0)
    }

    private static func machineIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        let identifier = mirror.children.reduce(into: "") { result, element in
            if let value = element.value as? Int8, value != 0 {
                result.append(String(UnicodeScalar(UInt8(value))))
            }
        }
        return identifier.isEmpty ? "iPhone" : identifier
    }

    private static func marketingName(for identifier: String) -> String {
        let names: [String: String] = [
            "iPhone12,1": "iPhone 11", "iPhone12,3": "iPhone 11 Pro", "iPhone12,5": "iPhone 11 Pro Max",
            "iPhone12,8": "iPhone SE (2)", "iPhone13,1": "iPhone 12 mini", "iPhone13,2": "iPhone 12",
            "iPhone13,3": "iPhone 12 Pro", "iPhone13,4": "iPhone 12 Pro Max", "iPhone14,2": "iPhone 13 Pro",
            "iPhone14,3": "iPhone 13 Pro Max", "iPhone14,4": "iPhone 13 mini", "iPhone14,5": "iPhone 13",
            "iPhone14,6": "iPhone SE (3)", "iPhone14,7": "iPhone 14", "iPhone14,8": "iPhone 14 Plus",
            "iPhone15,2": "iPhone 14 Pro", "iPhone15,3": "iPhone 14 Pro Max", "iPhone15,4": "iPhone 15",
            "iPhone15,5": "iPhone 15 Plus", "iPhone16,1": "iPhone 15 Pro", "iPhone16,2": "iPhone 15 Pro Max",
            "iPhone17,1": "iPhone 16 Pro", "iPhone17,2": "iPhone 16 Pro Max", "iPhone17,3": "iPhone 16",
            "iPhone17,4": "iPhone 16 Plus", "iPhone17,5": "iPhone 16e", "iPhone18,1": "iPhone 17 Pro",
            "iPhone18,2": "iPhone 17 Pro Max", "iPhone18,3": "iPhone 17", "iPhone18,4": "iPhone Air",
            "iPod9,1": "iPod touch (7)", "iPad13,4": "iPad Pro 11 (M1)", "iPad14,3": "iPad Pro 11 (M2)"
        ]
        return names[identifier] ?? identifier
    }
}
