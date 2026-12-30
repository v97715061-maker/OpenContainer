import Foundation
import LlamaSwift

enum LlamaEngineError: Error, LocalizedError {
    case modelNotFound
    case loadFailed
    case contextFailed
    case notLoaded
    case tokenizeFailed
    case decodeFailed
    case cancelled

    var errorDescription: String? {
        switch self {
        case .modelNotFound:
            return "Файл модели не найден"
        case .loadFailed:
            return "Не удалось загрузить модель. Возможно, файл повреждён или не хватает памяти."
        case .contextFailed:
            return "Не удалось создать контекст модели (недостаточно памяти под контекст)"
        case .notLoaded:
            return "Модель не загружена"
        case .tokenizeFailed:
            return "Не удалось разбить запрос на токены"
        case .decodeFailed:
            return "Ошибка вычисления модели (превышен контекст или не хватает памяти)"
        case .cancelled:
            return "Генерация остановлена"
        }
    }
}

/// Обёртка над llama.cpp (пакет LlamaSwift / XCFramework llama.cpp).
/// Генерация выполняется на выделенной последовательной очереди, поэтому
/// интерфейс не блокируется. Модель загружается один раз и переиспользуется.
final class LocalLlamaEngine {
    static let shared = LocalLlamaEngine()

    private let queue = DispatchQueue(label: "com.opencontainer.llama", qos: .userInitiated)
    private var model: OpaquePointer?
    private var context: OpaquePointer?
    private var loadedPath: String?
    private var backendReady = false
    private var chatTemplate: String = ""

    private init() {}

    /// Выгружает модель из памяти.
    func unload() {
        queue.sync {
            freeLocked()
        }
    }

    private func freeLocked() {
        if let context {
            llama_free(context)
            self.context = nil
        }
        if let model {
            llama_model_free(model)
            self.model = nil
        }
        loadedPath = nil
        chatTemplate = ""
    }

    private func loadLocked(path: String) throws {
        guard FileManager.default.fileExists(atPath: path) else {
            throw LlamaEngineError.modelNotFound
        }
        if loadedPath == path, model != nil, context != nil {
            return
        }
        freeLocked()
        if !backendReady {
            llama_backend_init()
            backendReady = true
        }

        var modelParams = llama_model_default_params()
        modelParams.n_gpu_layers = 0
        modelParams.use_mmap = true
        modelParams.use_mlock = false

        guard let newModel = llama_model_load_from_file(path, modelParams) else {
            throw LlamaEngineError.loadFailed
        }

        let threads = Int32(max(2, min(6, ProcessInfo.processInfo.activeProcessorCount)))
        var contextParams = llama_context_default_params()
        contextParams.n_ctx = 4096
        contextParams.n_batch = 512
        contextParams.n_ubatch = 512
        contextParams.n_threads = threads
        contextParams.n_threads_batch = threads

        guard let newContext = llama_init_from_model(newModel, contextParams) else {
            llama_model_free(newModel)
            throw LlamaEngineError.contextFailed
        }

        self.model = newModel
        self.context = newContext
        self.loadedPath = path
        if let templatePointer = llama_model_chat_template(newModel, nil) {
            self.chatTemplate = String(cString: templatePointer)
        } else {
            self.chatTemplate = ""
        }
    }

    // MARK: - Chat template

    private func formatPrompt(messages: [LLMMessage]) -> String {
        let template = chatTemplate.lowercased()

        if template.contains("start_header_id") {
            // Llama 3.x
            var result = "<|begin_of_text|>"
            for message in messages {
                result += "<|start_header_id|>\(message.role)<|end_header_id|>\n\n\(message.content)<|eot_id|>"
            }
            result += "<|start_header_id|>assistant<|end_header_id|>\n\n"
            return result
        }

        if template.contains("start_of_turn") {
            // Gemma 2
            var result = ""
            for message in messages {
                let role = message.role == "assistant" ? "model" : "user"
                result += "<start_of_turn>\(role)\n\(message.content)<end_of_turn>\n"
            }
            result += "<start_of_turn>model\n"
            return result
        }

        if template.contains("im_start") || template.isEmpty {
            // Qwen 2.5 / ChatML (а также разумный fallback)
        }

        var result = ""
        for message in messages {
            let role = message.role == "assistant" ? "assistant" : (message.role == "system" ? "system" : "user")
            result += "<|im_start|>\(role)\n\(message.content)<|im_end|>\n"
        }
        result += "<|im_start|>assistant\n"
        return result
    }

    // MARK: - Tokens

    private func tokenize(_ text: String, vocab: OpaquePointer, addSpecial: Bool) -> [llama_token] {
        let byteCount = Int32(text.utf8.count)
        let needed = llama_tokenize(vocab, text, byteCount, nil, 0, addSpecial, true)
        guard needed < 0 else {
            if needed == 0 { return [] }
            var tokens = [llama_token](repeating: 0, count: Int(needed))
            let written = llama_tokenize(vocab, text, byteCount, &tokens, needed, addSpecial, true)
            guard written > 0 else { return [] }
            return Array(tokens.prefix(Int(written)))
        }
        let count = Int(-needed)
        var tokens = [llama_token](repeating: 0, count: count)
        let written = llama_tokenize(vocab, text, byteCount, &tokens, Int32(count), addSpecial, true)
        guard written > 0 else { return [] }
        return Array(tokens.prefix(Int(written)))
    }

    private func piece(for token: llama_token, vocab: OpaquePointer) -> String {
        var buffer = [CChar](repeating: 0, count: 16)
        var length = llama_token_to_piece(vocab, token, &buffer, Int32(buffer.count), 0, false)
        if length < 0 {
            let needed = Int(-length)
            buffer = [CChar](repeating: 0, count: needed)
            length = llama_token_to_piece(vocab, token, &buffer, Int32(needed), 0, false)
        }
        guard length > 0 else { return "" }
        let bytes = buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    private func decode(tokens: [llama_token], context: OpaquePointer) -> Bool {
        var chunk = tokens
        let rc: Int32 = chunk.withUnsafeMutableBufferPointer { pointer -> Int32 in
            guard let base = pointer.baseAddress else { return -1 }
            let batch = llama_batch_get_one(base, Int32(pointer.count))
            return llama_decode(context, batch)
        }
        return rc == 0
    }

    // MARK: - Generation

    /// Синхронная генерация ответа. Вызывайте с фонового потока.
    func generate(
        modelPath: String,
        messages: [LLMMessage],
        maxTokens: Int = 512,
        temperature: Float = 0.7,
        isCancelled: @escaping () -> Bool,
        onToken: @escaping (String) -> Void,
        onStats: ((GenerationStats) -> Void)? = nil
    ) throws -> String {
        try queue.sync {
            let requestStart = Date()
            try loadLocked(path: modelPath)
            guard let model, let context else { throw LlamaEngineError.notLoaded }
            guard let vocab = llama_model_get_vocab(model) else { throw LlamaEngineError.notLoaded }

            // Сбрасываем KV-кэш предыдущего диалога: каждый запрос декодируется заново.
            llama_memory_clear(llama_get_memory(context), true)

            let prompt = formatPrompt(messages: messages)
            var promptTokens = tokenize(prompt, vocab: vocab, addSpecial: true)
            guard !promptTokens.isEmpty else { throw LlamaEngineError.tokenizeFailed }

            let contextSize = Int(llama_n_ctx(context))
            let budget = max(16, maxTokens)
            if promptTokens.count > contextSize - budget {
                let keep = max(8, contextSize - budget)
                promptTokens = Array(promptTokens.suffix(keep))
            }

            // Декодируем промпт частями по 512 токенов.
            var index = 0
            while index < promptTokens.count {
                let end = min(index + 512, promptTokens.count)
                let chunk = Array(promptTokens[index..<end])
                guard decode(tokens: chunk, context: context) else {
                    throw LlamaEngineError.decodeFailed
                }
                index = end
            }

            let chainParams = llama_sampler_chain_default_params()
            guard let sampler = llama_sampler_chain_init(chainParams) else {
                throw LlamaEngineError.notLoaded
            }
            defer { llama_sampler_free(sampler) }
            llama_sampler_chain_add(sampler, llama_sampler_init_top_k(40))
            llama_sampler_chain_add(sampler, llama_sampler_init_top_p(0.95, 1))
            llama_sampler_chain_add(sampler, llama_sampler_init_temp(max(0.01, temperature)))
            llama_sampler_chain_add(sampler, llama_sampler_init_dist(UInt32.random(in: 1..<UInt32.max)))

            let generationStart = Date()
            var output = ""
            var generated = 0
            while generated < maxTokens {
                if isCancelled() { throw LlamaEngineError.cancelled }
                let token = llama_sampler_sample(sampler, context, -1)
                if llama_vocab_is_eog(vocab, token) { break }
                llama_sampler_accept(sampler, token)
                let text = piece(for: token, vocab: vocab)
                if !text.isEmpty {
                    output += text
                    onToken(text)
                }
                generated += 1
                guard decode(tokens: [token], context: context) else { break }
            }
            let finished = Date()
            let stats = GenerationStats(
                duration: finished.timeIntervalSince(requestStart),
                generationDuration: finished.timeIntervalSince(generationStart),
                promptTokens: promptTokens.count,
                completionTokens: generated
            )
            onStats?(stats)
            return output
        }
    }
}
