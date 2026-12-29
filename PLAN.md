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
2. [x] Реализовать `LocalLlamaProvider` (реальные локальные `.gguf` через `llama.cpp`, SPM-пакет `mattt/llama.swift` 2.9999.0 с XCFramework b9999: device + simulator) — `Sources/LLM/LocalLlamaEngine.swift`.
3. [x] Реализовать `OpenAICompatibleProvider` (OpenAI, DeepSeek, OpenRouter и совместимые API) с потоковым выводом SSE.
4. [x] Создать `AgentLoop` в `Sources/Agent/` с инструментами: `create_file`, `edit_file`, `read_file`, `delete_file`, `list_files`, `run_sandbox`, `analyze_file`, `compile_code`; самокоррекция до 5 попыток; поддержка истории диалога и стриминга.
5. [x] Связать выбор провайдера с `SettingsView` / `ChatView` (`ProviderFactory`: локальная модель или удалённый API, выбор активной модели).
6. [x] Подключить `edit_file` в `AgentLoop` (инструмент объявлен и обрабатывается в `executeToolCall`).

**Критерии завершения этапа:**
- Протокол и оба провайдера компилируются;
- AgentLoop может обрабатывать базовый набор инструментов;
- Настройки API из UI реально используются чатом.

---

## Этап 4. Hub (модели) и Sandbox (выполнение кода)

**Цель:** добавить загрузку `.gguf`-моделей с Hugging Face и изолированное выполнение кода.

**Задачи:**
1. [x] Создать `Sources/Hub/` для скачивания `.gguf` с Hugging Face, сохранение в `Application Support/Models` с прогрессом (скорость, ETA), паузой/докачкой (resume data), проверкой сигнатуры `GGUF` и очисткой временных файлов при отмене (`URLSessionDownloadTask`).
2. [x] Создать `Sources/Sandbox/` с `SandboxEngine` (выполнение кода без macOS-only API: без `Foundation.Process`, `system()`, `popen()` — `JavaScriptCore`, результат `ExecutionResult(exitCode: Int, stdout: String, stderr: String)`), с захватом вывода `log(...)` / `console.log(...)`.
3. [x] Добавить `Sources/Workspace/` для работы с файлами пользователя (`FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)`) и выбора папки из «Файлов» через security-scoped bookmark (`WorkspaceManager.setRoot`).
4. [x] В `Info.plist` добавить `UIFileSharingEnabled = true`, `LSSupportsOpeningDocumentsInPlace = true`.
5. [x] Написать unit-тесты для ключевой логики и добавить тестовый таргет `OpenContainerAppTests` в `project.yml` и схему; тесты запускаются в CI.
6. [x] Привести `ModelsListView` в порядок: секции в `ScrollView`, рабочие кнопки скачивания, отмена с очисткой временного файла, профиль устройства (`DeviceProfile`) с оценкой лимита jetsam (`os_proc_available_memory` + `task_vm_info`) и автоматическая рекомендация модели из каталога (`ModelCatalog`), каталог из 13 `.gguf`-моделей вместо двух заглушек.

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
6. [x] Создать релизные теги beta-версий и changelog: `v0.1-beta` (артефакты `PocketCode.*`), `v0.1.5-beta` (артефакты `OpenContainer.ipa` / `OpenContainer.tipa`).
7. [ ] Добавить шаблоны Pull Request и Issue в `.github/`, защиту ветки `main`.
8. [x] Поддерживать актуальность `PLAN.md` (отмечать выполненные пункты `[x]`, обновлять при изменении `project.yml`).

---

## Этап 6. Linux-окружение, выбор папки, авто-подбор моделей, дизайн и иконка (v0.1.5 beta)

**Цель:** довести приложение до рабочего состояния и закрыть замечания пользователя (нет Linux-окружения, нельзя выбрать папку из «Файлов», не работает загрузка моделей, две жёстко заданные модели вместо подбора под устройство, слабое оформление, нет иконки).

**Задачи:**
1. [x] Встроенное «Linux-окружение» (`Sources/Linux/`): виртуальный shell `ocsh` поверх рабочей области (без `Process`/`system`/`popen`/QEMU, в рамках `AGENT.md`): `ls/cd/pwd/cat/echo/mkdir/touch/rm/cp/mv/head/tail/wc/grep/find/tree`, пайпы `|`, перенаправления `>`/`>>`, `js`/`node` через `JavaScriptCore`, `uname/whoami/date/env/history/fetch/free/df/models/help/clear`. Экран `TerminalView` с историей, быстрыми командами и тёмной темой.
2. [x] Выбор папки из «Файлов»: `fileImporter(.folder)` + security-scoped bookmark в `WorkspaceManager`, сброс к `Documents/Workspace`, навигация по подпапкам, редактор файлов (`FileEditorView`), создание/удаление файлов и папок.
3. [x] Реальное скачивание моделей: каталог `ModelCatalog` (13 моделей от 270 МБ до 4,7 ГБ), `HubManager` на `URLSessionDownloadDelegate` с прогрессом, скоростью, ETA, паузой/докачкой, проверкой `GGUF`-сигнатуры, загрузка по своей ссылке.
4. [x] Подбор модели под устройство: `DeviceProfile` (RAM, `os_proc_available_memory`, `task_vm_info.phys_footprint`, оценка лимита jetsam, имя устройства) + вердикты «Рекомендуем / Поместится / Рискованно / Мало памяти».
5. [x] Реальный локальный инференс: SPM-пакет `mattt/llama.swift` 2.9999.0 (XCFramework llama.cpp b9999, device + simulator), `LocalLlamaEngine` (загрузка `.gguf`, chat template, потоковая генерация), чат со стримингом, markdown/кодом и кнопкой остановки.
6. [x] Профессиональное оформление: единая тема (`Theme`), градиентный фон, карточки, градиентные кнопки, бейджи, 5 вкладок (`Чат`, `Модели`, `Linux`, `Файлы`, `Настройки`).
7. [x] Иконка приложения: сгенерирован `AppIcon` 1024×1024 (терминал `>_` на индиго-градиенте) в `Sources/App/Assets.xcassets`.
8. [x] Переименовать артефакты релиза в честь проекта: `OpenContainer.ipa` / `OpenContainer.tipa`, версия `0.1.5` (build 2), тег `v0.1.5-beta`.
9. [x] Обновить unit-тесты (shell, каталог/профиль устройства, GGUF-сигнатура, парсинг tool-call, AgentLoop с mock-провайдером, markdown) и `project.yml`.

**Критерии завершения этапа:**
- Приложение собирается в CI (стандартный `.ipa` и TrollStore `.tipa`), тесты зелёные;
- В релизе `v0.1.5-beta` опубликованы `OpenContainer.ipa` и `OpenContainer.tipa`;
- Чат отвечает через локальную `llama.cpp`-модель или API, модели скачиваются с прогрессом, папка выбирается из «Файлов», терминал выполняет команды.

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
