import Foundation

/// Модель из каталога Hugging Face (`.gguf`, квантование Q4_K_M).
struct CatalogModel: Identifiable, Hashable {
    let id: String
    let name: String
    let family: String
    let params: String
    let fileName: String
    let repo: String
    let sizeBytes: Int64
    let summary: String
    var coding: Bool = false
    var minRAMBytes: Int64 { sizeBytes }

    var downloadURL: URL {
        URL(string: "https://huggingface.co/\(repo)/resolve/main/\(fileName)")!
    }

    var sizeText: String { SizeFormat.text(sizeBytes) }
}

/// Курируемый каталог компактных GGUF-моделей под мобильные ограничения памяти.
enum ModelCatalog {
    static let all: [CatalogModel] = [
        CatalogModel(
            id: "smollm2-360m", name: "SmolLM2 360M Instruct", family: "SmolLM2", params: "360M",
            fileName: "SmolLM2-360M-Instruct-Q4_K_M.gguf", repo: "bartowski/SmolLM2-360M-Instruct-GGUF",
            sizeBytes: 270_590_880,
            summary: "Самая лёгкая модель: запустится даже на старых iPhone. Отлично для коротких ответов."
        ),
        CatalogModel(
            id: "qwen2.5-0.5b", name: "Qwen2.5 0.5B Instruct", family: "Qwen2.5", params: "0.5B",
            fileName: "Qwen2.5-0.5B-Instruct-Q4_K_M.gguf", repo: "bartowski/Qwen2.5-0.5B-Instruct-GGUF",
            sizeBytes: 397_808_192,
            summary: "Сбалансированная малышка с хорошим русским языком и контекстом 32K."
        ),
        CatalogModel(
            id: "qwen2.5-coder-0.5b", name: "Qwen2.5 Coder 0.5B", family: "Qwen2.5 Coder", params: "0.5B",
            fileName: "Qwen2.5-Coder-0.5B-Instruct-Q4_K_M.gguf", repo: "bartowski/Qwen2.5-Coder-0.5B-Instruct-GGUF",
            sizeBytes: 397_808_288,
            summary: "Версия для программирования: генерация и объяснение кода на минимальной памяти.",
            coding: true
        ),
        CatalogModel(
            id: "llama-3.2-1b", name: "Llama 3.2 1B Instruct", family: "Llama 3.2", params: "1B",
            fileName: "Llama-3.2-1B-Instruct-Q4_K_M.gguf", repo: "bartowski/Llama-3.2-1B-Instruct-GGUF",
            sizeBytes: 807_694_464,
            summary: "Быстрая универсальная модель Meta с хорошим следованием инструкциям."
        ),
        CatalogModel(
            id: "qwen2.5-1.5b", name: "Qwen2.5 1.5B Instruct", family: "Qwen2.5", params: "1.5B",
            fileName: "Qwen2.5-1.5B-Instruct-Q4_K_M.gguf", repo: "bartowski/Qwen2.5-1.5B-Instruct-GGUF",
            sizeBytes: 986_048_768,
            summary: "Заметный шаг в качестве рассуждений и языка при размере меньше гигабайта."
        ),
        CatalogModel(
            id: "qwen2.5-coder-1.5b", name: "Qwen2.5 Coder 1.5B", family: "Qwen2.5 Coder", params: "1.5B",
            fileName: "Qwen2.5-Coder-1.5B-Instruct-Q4_K_M.gguf", repo: "bartowski/Qwen2.5-Coder-1.5B-Instruct-GGUF",
            sizeBytes: 986_048_800,
            summary: "Сильный помощник по коду среди моделей до 1 ГБ.",
            coding: true
        ),
        CatalogModel(
            id: "gemma-2-2b", name: "Gemma 2 2B Instruct", family: "Gemma 2", params: "2B",
            fileName: "gemma-2-2b-it-Q4_K_M.gguf", repo: "bartowski/gemma-2-2b-it-GGUF",
            sizeBytes: 1_708_582_752,
            summary: "Модель Google с выразительным стилем ответов. Требует больше памяти."
        ),
        CatalogModel(
            id: "qwen2.5-3b", name: "Qwen2.5 3B Instruct", family: "Qwen2.5", params: "3B",
            fileName: "Qwen2.5-3B-Instruct-Q4_K_M.gguf", repo: "bartowski/Qwen2.5-3B-Instruct-GGUF",
            sizeBytes: 1_929_903_264,
            summary: "Универсальная модель для сложных вопросов и длинных ответов."
        ),
        CatalogModel(
            id: "qwen2.5-coder-3b", name: "Qwen2.5 Coder 3B", family: "Qwen2.5 Coder", params: "3B",
            fileName: "Qwen2.5-Coder-3B-Instruct-Q4_K_M.gguf", repo: "bartowski/Qwen2.5-Coder-3B-Instruct-GGUF",
            sizeBytes: 1_929_903_360,
            summary: "Кодинг-модель для серьёзных задач: рефакторинг, объяснение, генерация.",
            coding: true
        ),
        CatalogModel(
            id: "llama-3.2-3b", name: "Llama 3.2 3B Instruct", family: "Llama 3.2", params: "3B",
            fileName: "Llama-3.2-3B-Instruct-Q4_K_M.gguf", repo: "bartowski/Llama-3.2-3B-Instruct-GGUF",
            sizeBytes: 2_019_377_696,
            summary: "Трёхмиллиардная Llama: сильный общий ассистент для устройств с большим объёмом RAM."
        ),
        CatalogModel(
            id: "phi-3.5-mini", name: "Phi-3.5 Mini Instruct", family: "Phi 3.5", params: "3.8B",
            fileName: "Phi-3.5-mini-instruct-Q4_K_M.gguf", repo: "bartowski/Phi-3.5-mini-instruct-GGUF",
            sizeBytes: 2_393_232_672,
            summary: "Модель Microsoft с упором на логику и рассуждения."
        ),
        CatalogModel(
            id: "qwen2.5-7b", name: "Qwen2.5 7B Instruct", family: "Qwen2.5", params: "7B",
            fileName: "Qwen2.5-7B-Instruct-Q4_K_M.gguf", repo: "bartowski/Qwen2.5-7B-Instruct-GGUF",
            sizeBytes: 4_683_074_240,
            summary: "Только для iPhone/iPad с 8+ ГБ RAM и большим запасом памяти."
        ),
        CatalogModel(
            id: "qwen2.5-coder-7b", name: "Qwen2.5 Coder 7B", family: "Qwen2.5 Coder", params: "7B",
            fileName: "Qwen2.5-Coder-7B-Instruct-Q4_K_M.gguf", repo: "bartowski/Qwen2.5-Coder-7B-Instruct-GGUF",
            sizeBytes: 4_683_074_336,
            summary: "Лучший код-ассистент каталога, но требует 8+ ГБ RAM.",
            coding: true
        )
    ]

    static func model(withFileName name: String) -> CatalogModel? {
        all.first { $0.fileName == name }
    }

    static func model(for url: URL) -> CatalogModel? {
        all.first { $0.fileName == url.lastPathComponent }
    }
}
