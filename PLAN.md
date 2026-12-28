# План разработки проекта OpenContainer (iOS)

**Источник требований:** `AGENT.md` (проект `opencontaner iOS`).

Цель плана: создать iOS-приложение с LLM-агентом, описываемое через `project.yml` (XcodeGen) и собираемое в `.ipa` через GitHub Actions, разбитое на 5 этапов.

---

## Этап 1. Инфраструктура и генерация проекта

**Цель:** развернуть базу, которая генерируется из `project.yml` и собирается в CI без Xcode на локальной машине (разработка ведётся под Windows).

**Задачи:**
1. [ ] Создать базовый `project.yml` (XcodeGen): цель `OpenContainerApp` (iOS Application), deployment target iOS 16.0+, Swift 5.9+, groupes исходников `App/`, `Workspace/`, `LLM/`, `Hub/`, `Sandbox/`, `Agent/`, `UI/`.
2. [ ] Добавить `.gitignore` для Xcode/Swift/macOS (игнорировать `*.xcodeproj`, `DerivedData`, `build/`, `.xcuserdata` и т.п.). `.xcodeproj` **не коммитится** — генерируется через `xcodegen generate`.
3. [ ] Создать `.github/workflows/build-ipa.yml`:
     - триггеры: `push` в `main`, `pull_request`, `workflow_dispatch`;
     - запуск на `macos-latest`;
     - шаги: checkout → установка `xcodegen` (`brew install xcodegen`) → `xcodegen generate` → `xcodebuild` archive без кодсайна (`CODE_SIGNING_ALLOWED=NO`, `CODE_SIGNING_REQUIRED=NO`, `-sdk iphoneos`, `-configuration Release`) → упаковка `.app` в `Payload/` → `PocketCode.ipa` (`zip -r PocketCode.ipa Payload`) → загрузка артефакта `PocketCode.ipa`.
4. [ ] Инициализировать Git-репозиторий, сделать первый коммит, запушить в GitHub, проверить прохождение workflow.

**Критерии завершения этапа:**
- `xcodegen generate` создаёт валидный `.xcodeproj`;
- push в `main` запускает workflow и заканчивается загрузкой `PocketCode.ipa` в артефакты.

---

## Этап 2. Базовое приложение и навигация

**Цель:** скомпоновать скелон iOS-приложения на SwiftUI (iOS 16.0+) с точками входа и основным экраном.

**Задачи:**
1. [ ] Создать `Sources/App/App.swift` (`@main struct OpenContainerApp: App`) и `Sources/App/ContentView.swift`.
2. [ ] Создать `Sources/App/Info.plist` с `CFBundleDisplayName`, `UILaunchScreen`, `LSRequiresIPhoneOS`.
3. [ ] Добавить навигацию (`NavigationStack`) между экранами: главный экран, экран чата с LLM, экран списка моделей Hugging Face.
4. [ ] Сгенерировать проект (`xcodegen`) и проверить запуск в симуляторе Xcode (через CI или локальный macOS).

**Критерии завершения этапа:**
- Приложение компилируется и запускается;
- Есть базовая навигация между основными экранами.

---

## Этап 3. Ядро агента: LLMProvider и AgentLoop

**Цель:** реализовать слой взаимодействия с LLM и цикл агента с инструментами.

**Задачи:**
1. [ ] Создать протокол `LLMProvider` в `Sources/LLM/` с методами генерации текста.
2. [ ] Реализовать `LocalLlamaProvider` (локальные `.gguf` через `llama.cpp` / `LLM.swift`).
3. [ ] Реализовать `OpenAICompatibleProvider` (OpenAI, DeepSeek, OpenRouter и совместимые API).
4. [ ] Создать `AgentLoop` в `Sources/Agent/` с инструментами: `create_file`, `edit_file`, `read_file`, `delete_file`, `list_files`, `run_sandbox`.
5. [ ] Связать agente с UI (SwiftUI экран чата).

**Критерии завершения этапа:**
- Протокол и оба провайдера компилируются;
- AgentLoop может обрабатывать базовый набор инструментов.

---

## Этап 4. Hub (модели) и Sandbox (выполнение кода)

**Цель:** добавить загрузку `.gguf`-моделей с Hugging Face и изолированное выполнение кода.

**Задачи:**
1. [ ] Создать `Sources/Hub/` для скачивания `.gguf` с Hugging Face (через API HF), сохранение в `Application Support/Models`.
2. [ ] Создать `Sources/Sandbox/` с `SandboxEngine` (выполнение кода без macOS-only API: без `Foundation.Process`, `system()`, `popen()` — использовать `JavaScriptCore` или альтернативы, результат `ExecutionResult(exitCode: Int, stdout: String, stderr: String)`).
3. [ ] Добавить `Sources/Workspace/` для работы с файлами пользователя (`FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)`).
4. [ ] В `Info.plist` добавить `UIFileSharingEnabled = true`, `LSSupportsOpeningDocumentsInPlace = true`.
5. [ ] Написать unit-тесты для ключевой логики (минимум один тестовый таргет).

**Критерии завершения этапа:**
- Модели можно скачивать из Hub;
- Sandbox выполняет код и возвращает результат;
- Есть критическое покрытие тестами.

---

## Этап 5. Сборка .ipa, .tipa (Troll Store), CI и релиз

**Цель:** наладить стабильную сборку `.ipa` и `.tipa` в CI и подготовить к распространению.

**Задачи:**
1. [ ] Прогнать полный набор тестов на CI (`xcodebuild -test`).
2. [ ] Проверить, что workflow собирает `PocketCode.ipa` без кодсайна (`CODE_SIGNING_ALLOWED=NO`).
3. [ ] Добавить цель `OpenContainerAppTrollStore` в `project.yml` — приложение без sandbox для Troll Store (другой `PRODUCT_BUNDLE_IDENTIFIER`).
4. [ ] Собрать `PocketCode.tipa` из таргета `OpenContainerAppTrollStore` (без sandbox-ограничений, для установки через Troll Store).
5. [ ] Загружать `.ipa` и `.tipa` в GitHub Artefacts и/или GitHub Releases после успешной сборки.
6. [ ] Создать релизный тег (`v1.0.0`) и составить changelog.
7. [ ] Добавить шаблоны Pull Request и Issue в `.github/`, защиту ветки `main`.
8. [ ] Поддерживать актуальность `PLAN.md` (отмечать выполненные пункты `[x]`, обновлять при изменении `project.yml`).

**Критерии завершения этапа:**
- Все тесты проходят на CI;
- `PocketCode.ipa` стабильно собирается и публикуется;
- `PocketCode.tipa` стабильно собирается и публикуется (версия для Troll Store без sandbox);
- Репозиторий готов к командной разработке.

---

### Таблица этапов

| Этап | Срок (примерно) | Основной результат |
|------|-----------------|--------------------|
| 1. Инфраструктура | 1–2 дня | `project.yml`, workflow, `.gitignore`, первый коммит, IPA в CI |
| 2. Базовое приложение | 2–3 дня | Скелет SwiftUI, навигация, Info.plist |
| 3. Ядро агента | 1–2 недели | `LLMProvider`, `LocalLlamaProvider`, `OpenAICompatibleProvider`, `AgentLoop`, инструменты |
| 4. Hub и Sandbox | 3–5 дней | Загрузка `.gguf` с Hugging Face, выполнение кода в沙блоке, unit-тесты |
| 5. Сборка и релиз | 2–3 дня | Тесты на CI, `PocketCode.ipa` + `PocketCode.tipa` артефакты, тег v1.0.0, шаблоны PR/Issue |

---

### Рекомендации по инструментам

- **Генератор проекта:** XcodeGen (`project.yml` → `*.xcodeproj`, не коммитится)
- **Сборка:** Xcode 15+, `xcodebuild` (без кодсайна для `.ipa` и `.tipa`)
- **CI:** GitHub Actions на `macos-latest`
- **Язык:** Swift 5.9+, SwiftUI (iOS 16.0+)
- **Менеджер пакетов:** Swift Package Manager (SPM) через `project.yml`
- **Тесты:** XCTest
- **Модели:** `.gguf` (llama.cpp / LLM.swift) локально + OpenAI-совместимые API удалённо
- **Хранение моделей:** `Application Support/Models`
- **Troll Store:** отдельный таргет `OpenContainerAppTrollStore` без sandbox, сборка `.tipa`

---

### Различие между .ipa и .tipa

| Параметр | `.ipa` (стандартный) | `.tipa` (Troll Store) |
|----------|---------------------|----------------------|
| Таргет | `OpenContainerApp` | `OpenContainerAppTrollStore` |
| Bundle ID | `com.example.opencontainer` | `com.example.opencontainer.trollstore` |
| Sandbox | Стандартные ограничения iOS | Без sandbox (Troll Store обходит ограничения) |
| Установка | App Store / TestFlight / Ad-hoc | Troll Store (требуется jailbreak / альтернативный магазин) |
| Кодсайн | Без кодсайна (CI) | Без кодсайна (CI) |
