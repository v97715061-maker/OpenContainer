# План разработки проекта opencontaner (iOS)

**Источник требований:** `AGENT.md` (проект `opencontaner iOS`).

Цель плана: создать iOS-приложение с LLM-агентом, описываемое через `project.yml` (XcodeGen) и собираемое в `.ipa` (стандартная версия) и `.tipa` (Troll Store, без sandbox) через GitHub Actions, разбитое на 5 этапов.

---

## Этап 1. Инфраструктура и генерация проекта

**Цель:** развернуть базу, которая генерируется из `project.yml` и собирается в CI без Xcode на локальной машине (разработка ведётся под Windows).

**Задачи:**
1. [x] Создать базовый `project.yml` (XcodeGen): цель `OpenContainerApp` (iOS Application), deployment target iOS 16.0+, язык Swift 5 (`SWIFT_VERSION: "5.0"`), группы исходников `App/`, `Workspace/`, `LLM/`, `Hub/`, `Sandbox/`, `Agent/`, `UI/`.
2. [x] Добавить `.gitignore` для Xcode/Swift/macOS (игнорировать `*.xcodeproj`, `DerivedData`, `build/`, `.xcuserdata` и т.п.). `.xcodeproj` **не коммитится** — генерируется через `xcodegen generate`.
3. [x] Создать `.github/workflows/build-ipa.yml`:
     - триггеры: `push` в `main` и теги `v*`, `pull_request`, `workflow_dispatch`;
     - запуск на Intel-пуле GitHub-hosted macOS-раннеров (`macos-15-intel`; `macos-latest` = arm64, сильная нехватка мощностей);
     - шаги: checkout → установка `xcodegen` и `ldid` → `xcodegen generate` → `xcodebuild test` на симуляторе → `xcodebuild build` без кодсайна (`CODE_SIGNING_ALLOWED=NO`, `CODE_SIGNING_REQUIRED=NO`, `-sdk iphoneos`, `-configuration Release`, `-destination "generic/platform=iOS"`) → подпись TrollStore-сборки через `ldid` → упаковка `.app` в `Payload/` → `PocketCode.ipa` / `PocketCode.tipa` (`zip -r ... Payload`) → загрузка артефактов → релиз на тегах `v*` (prerelease);
     - при падении сборки логи `xcodebuild` выгружаются артефактом `build-logs`.
4. [x] Инициализировать Git-репозиторий, сделать первый коммит, запушить в GitHub, проверить прохождение workflow.

**Критерии завершения этапа:**
- `xcodegen generate` создаёт валидный `.xcodeproj`;
- push в `main` запускает workflow и заканчивается загрузкой `PocketCode.ipa` и `PocketCode.tipa` в артефакты.

---

## Этап 2. Базовое приложение и навигация

**Цель:** скомпоновать скелет iOS-приложения на SwiftUI (iOS 16.0+) с точками входа и основным экраном.

**Задачи:**
1. [x] Создать `Sources/App/App.swift` (`@main struct OpenContainerApp: App`) и `Sources/App/ContentView.swift`.
2. [x] Создать `Sources/App/Info.plist` с `CFBundleDisplayName` = `opencontaner`, `CFBundleName` = `opencontaner`, `UILaunchScreen`, `LSRequiresIPhoneOS`, `UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`.
3. [x] Добавить навигацию (`NavigationStack`) между экранами: главный экран, экран чата с LLM, экран списка моделей Hugging Face, файлы, настройки.
4. [x] Сгенерировать проект (`xcodegen`) и проверить сборку/запуск через CI.

**Критерии завершения этапа:**
- Приложение компилируется и запускается (только API, доступные с iOS 16.0; без `ContentUnavailableView` и т.п.);
- Есть базовая навигация между основными экранами.

---

## Этап 3. Ядро агента: LLMProvider и AgentLoop

**Цель:** реализовать слой взаимодействия с LLM и цикл агента с инструментами.

**Задачи:**
1. [x] Создать протокол `LLMProvider` в `Sources/LLM/` с методами генерации текста.
2. [ ] Реализовать `LocalLlamaProvider` (реальные локальные `.gguf` через `llama.cpp` / `LLM.swift`, подключаемый через SPM). Сейчас — заглушка.
3. [x] Реализовать `OpenAICompatibleProvider` (OpenAI, DeepSeek, OpenRouter и совместимые API).
4. [x] Создать `AgentLoop` в `Sources/Agent/` с инструментами: `create_file`, `edit_file`, `read_file`, `delete_file`, `list_files`, `run_sandbox`, `analyze_file`, `compile_code`; самокоррекция до 5 попыток.
5. [ ] Связать выбор провайдера с `SettingsView` / `ChatView` (сейчас чат всегда использует заглушку `LocalLlamaProvider`).
6. [ ] Подключить `edit_file` в `AgentLoop` (инструмент объявлен, но не обрабатывается в `executeToolCall`).

**Критерии завершения этапа:**
- Протокол и оба провайдера компилируются;
- AgentLoop может обрабатывать базовый набор инструментов;
- Настройки API из UI реально используются чатом.

---

## Этап 4. Hub (модели) и Sandbox (выполнение кода)

**Цель:** добавить загрузку `.gguf`-моделей с Hugging Face и изолированное выполнение кода.

**Задачи:**
1. [ ] Создать `Sources/Hub/` для скачивания `.gguf` с Hugging Face, сохранение в `Application Support/Models` с прогрессом и докачкой. Базовое скачивание готово, но прогресс не обновляется во время загрузки, нет resume, путь `Application Support/OpenContainer/Models`.
2. [x] Создать `Sources/Sandbox/` с `SandboxEngine` (выполнение кода без macOS-only API: без `Foundation.Process`, `system()`, `popen()` — `JavaScriptCore`, результат `ExecutionResult(exitCode: Int, stdout: String, stderr: String)`), с захватом вывода `log(...)` / `console.log(...)`.
3. [x] Добавить `Sources/Workspace/` для работы с файлами пользователя (`FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)`).
4. [x] В `Info.plist` добавить `UIFileSharingEnabled = true`, `LSSupportsOpeningDocumentsInPlace = true`.
5. [x] Написать unit-тесты для ключевой логики и добавить тестовый таргет `OpenContainerAppTests` в `project.yml` и схему; тесты запускаются в CI.
6. [ ] Привести `ModelsListView` в порядок: все секции внутри одного `List`, рабочая кнопка скачивания у предустановленных моделей, отмена с очисткой временного файла.

**Критерии завершения этапа:**
- Модели можно скачивать из Hub (с прогрессом);
- Sandbox выполняет код и возвращает результат;
- Есть критическое покрытие тестами, тесты проходят на CI.

---

## Этап 5. Сборка .ipa, .tipa (Troll Store), CI и релиз

**Цель:** наладить стабильную сборку `.ipa` и `.tipa` в CI и подготовить к распространению.

**Задачи:**
1. [x] Прогнать полный набор тестов на CI (`xcodebuild test`).
2. [x] Проверить, что workflow собирает `PocketCode.ipa` без кодсайна (`CODE_SIGNING_ALLOWED=NO`), с корректной структурой архива `Payload/OpenContainerApp.app/...`.
3. [x] Добавить цель `OpenContainerAppTrollStore` в `project.yml` — версия для Troll Store (bundle ID `com.example.opencontainer.trollstore`).
4. [x] Собрать `PocketCode.tipa`: fakesign бинаря через `ldid -SConfig/TrollStore.entitlements` (`platform-application`, `com.apple.private.security.no-sandbox`, `com.apple.private.security.storage.AppDataContainers`), упаковка `Payload/OpenContainerAppTrollStore.app/...`.
5. [x] Загружать `.ipa` и `.tipa` в GitHub Artifacts и в GitHub Releases (prerelease) после успешной сборки по тегу.
6. [ ] Создать стабильный релизный тег (`v1.0.0`) и составить changelog (сейчас публикуется beta `v0.1-beta`).
7. [ ] Добавить шаблоны Pull Request и Issue в `.github/`, защиту ветки `main`.
8. [x] Поддерживать актуальность `PLAN.md` (отмечать выполненные пункты `[x]`, обновлять при изменении `project.yml`).

**Критерии завершения этапа:**
- Все тесты проходят на CI;
- `PocketCode.ipa` стабильно собирается и публикуется;
- `PocketCode.tipa` стабильно собирается и публикуется (версия для Troll Store без sandbox);
- Репозиторий готов к командной разработке.

---

### Таблица этапов

| Этап | Срок (примерно) | Основной результат |
|------|-----------------|--------------------|
| 1. Инфраструктура | 1–2 дня | `project.yml`, workflow, `.gitignore`, первый коммит, IPA/TIPA в CI |
| 2. Базовое приложение | 2–3 дня | Скелет SwiftUI, навигация, Info.plist |
| 3. Ядро агента | 1–2 недели | `LLMProvider`, `LocalLlamaProvider`, `OpenAICompatibleProvider`, `AgentLoop`, инструменты |
| 4. Hub и Sandbox | 3–5 дней | Загрузка `.gguf` с Hugging Face, выполнение кода в песочнице, unit-тесты |
| 5. Сборка и релиз | 2–3 дня | Тесты на CI, `PocketCode.ipa` + `PocketCode.tipa` артефакты, тег, шаблоны PR/Issue |

---

### Рекомендации по инструментам

- **Генератор проекта:** XcodeGen (`project.yml` → `*.xcodeproj`, не коммитится)
- **Сборка:** Xcode 16+, `xcodebuild build` (без кодсайна для `.ipa`; для `.tipa` — `xcodebuild build` + `ldid`)
- **CI:** GitHub Actions на `macos-15-intel` (сборка/тесты) и `ubuntu-latest` (релиз)
- **Язык:** Swift 5 (языковой режим `SWIFT_VERSION = 5.0`), SwiftUI (iOS 16.0+)
- **Менеджер пакетов:** Swift Package Manager (SPM) через `project.yml`
- **Тесты:** XCTest, симулятор iOS
- **Модели:** `.gguf` (llama.cpp / LLM.swift) локально + OpenAI-совместимые API удалённо
- **Хранение моделей:** `Application Support/Models`
- **Troll Store:** отдельный таргет `OpenContainerAppTrollStore` + `Config/TrollStore.entitlements` + `ldid`, сборка `.tipa`

---

### Различие между .ipa и .tipa

| Параметр | `.ipa` (стандартный) | `.tipa` (Troll Store) |
|----------|---------------------|----------------------|
| Таргет | `OpenContainerApp` | `OpenContainerAppTrollStore` |
| Bundle ID | `com.example.opencontainer` | `com.example.opencontainer.trollstore` |
| Sandbox | Стандартные ограничения iOS | Без sandbox (entitlements `no-sandbox` + `platform-application`) |
| Подпись в CI | Без кодсайна (устанавливающий инструмент переподписывает) | `ldid -SConfig/TrollStore.entitlements` |
| Установка | Sideloadly / AltStore / TrollStore | Troll Store (iOS 14.0–16.6.1, 16.7 RC, 17.0) |
