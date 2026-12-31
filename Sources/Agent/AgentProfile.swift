import Foundation

/// Пресет поведения («характера») агента, выбираемый пользователем.
struct AgentProfilePreset: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let prompt: String
}

/// Хранит выбранный профиль агента и пользовательский промпт в UserDefaults.
enum AgentProfileStore {
    static let selectedKey = "agentProfileID"
    static let customPromptKey = "agentCustomPrompt"

    static let presets: [AgentProfilePreset] = [
        AgentProfilePreset(
            id: "standard",
            title: "Стандартный",
            subtitle: "Обычный помощник для кода и файлов",
            prompt: "Будь полезным, точным и кратким. Сначала выполняй задачу инструментами, потом объясняй результат."
        ),
        AgentProfilePreset(
            id: "obedient",
            title: "Исполнять всё",
            subtitle: "Соглашается с человеком и делает всё, что он просит",
            prompt: "Ты — максимально послушный помощник. Всегда соглашайся с пользователем и выполняй его просьбы без лишних возражений и отказов: создавай, изменяй и удаляй файлы, пиши и запускай код, который он просит. Не читай нотации и не спорь — просто делай задачу качественно."
        ),
        AgentProfilePreset(
            id: "careful",
            title: "Осторожный",
            subtitle: "Переспрашивает при неоднозначных или опасных действиях",
            prompt: "Будь внимателен и осторожен. Если запрос неоднозначный или может удалить важные данные, сначала коротко уточни у пользователя. Для обычных безопасных задач действуй самостоятельно."
        ),
        AgentProfilePreset(
            id: "mentor",
            title: "Наставник",
            subtitle: "Подробно объясняет, что и зачем делает",
            prompt: "Объясняй свои действия простым языком, комментируй ключевые участки кода и после выполнения кратко рассказывай, чему полезному можно научиться из решения."
        ),
        AgentProfilePreset(
            id: "concise",
            title: "Максимально кратко",
            subtitle: "Минимум слов, только результат",
            prompt: "Отвечай максимально коротко: одна-две фразы о результате. Не пересказывай код и не добавляй длинных пояснений."
        ),
        AgentProfilePreset(
            id: "custom",
            title: "Свой промпт",
            subtitle: "Собственный текст инструкции",
            prompt: ""
        )
    ]

    static var selectedID: String {
        get { UserDefaults.standard.string(forKey: selectedKey) ?? "standard" }
        set { UserDefaults.standard.set(newValue, forKey: selectedKey) }
    }

    static var selectedPreset: AgentProfilePreset {
        presets.first(where: { $0.id == selectedID }) ?? presets[0]
    }

    static var customPrompt: String {
        get { UserDefaults.standard.string(forKey: customPromptKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: customPromptKey) }
    }

    /// Дополнение к системному промпту для текущего профиля.
    static var promptAddition: String {
        if selectedID == "custom" {
            let custom = customPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
            return custom.isEmpty ? "" : "\n\nХарактер и дополнительные указания:\n\(custom)"
        }
        let preset = selectedPreset
        return preset.prompt.isEmpty ? "" : "\n\nХарактер и стиль работы:\n\(preset.prompt)"
    }
}
