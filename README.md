# OpenContainer

**OpenContainer** — это iOS-приложение (SwiftUI), которое превращает iPhone в локальную ИИ-песочницу: внутри работают `.gguf`-модели через `llama.cpp`, ИИ-агент с инструментами для работы с файлами, встроенный Linux-подобный терминал и файловый менеджер.

Проект не требует App Store, macOS или Xcode на вашем компьютере: сборка `.ipa` и `.tipa` полностью автоматизирована через GitHub Actions.

- **Текущая версия:** `1.3` (build 10)
- **Минимальная версия iOS:** 16.4
- **Последний релиз:** [v1.3](https://github.com/v97715061-maker/OpenContainer/releases/tag/v1.3)
- **Репозиторий:** [github.com/v97715061-maker/OpenContainer](https://github.com/v97715061-maker/OpenContainer)

---

## Возможности

### Чат с ИИ-агентом
- Локальные модели `.gguf` через `llama.cpp` (полностью офлайн).
- Поддержка OpenAI-совместимого API (OpenAI, DeepSeek, OpenRouter и др.) с потоковым выводом.
- Агент умеет работать с рабочей областью и средой выполнения:
  - `create_file` — создать файл;
  - `edit_file` — изменить файл;
  - `read_file` — прочитать файл;
  - `delete_file` — удалить файл;
  - `list_files` — показать список файлов;
  - `analyze_file` — структурный анализ файла;
  - `run_sandbox` — выполнить JavaScript в изолированной песочнице;
  - `compile_code` — проверить и выполнить код JavaScript;
  - `run_terminal` — выполнить команду во встроенном терминале.
- Агент сам исправляет ошибки инструментов (до 8 шагов за запрос).
- Если маленькая модель вместо JSON присылает код в markdown, агент всё равно создаёт файл сам (страховочный разбор ответа).
- **Карточки действий** под ответом: что агент делал и что проверял.
- **Окно терминала прямо в чате**, если агент использовал среду выполнения.
- **Итоговый отчёт**: какие файлы созданы, изменены или удалены.
- **Бенчмарк** под каждым ответом (карточка «БЕНЧМАРК»): время работы, скорость в токенах/с, количество сгенерированных токенов и размер промпта.
- **Консоль агента** в чате: окно с текущим действием («Сейчас: …») и полной историей записей — все шаги, команды, вывод среды и ошибки.
- **Скачивание файлов**: кнопка «Скачать» у каждого файла и в редакторе сохраняет его в приложение «Файлы».
- **Раздел «Проверка»** (в настройках и в чате): самотест сборки — создаёт файл с кодом, читает, анализирует, изменяет его, запускает в песочнице, проверяет через терминал и удаляет; результат по каждому шагу виден сразу.

### Модели
- Каталог популярных моделей Hugging Face (13 моделей разных размеров).
- Загрузка с прогрессом, скоростью, ETA, паузой и докачкой.
- Проверка формата `GGUF`.
- Профиль устройства: объём RAM, текущий footprint, оценка лимита jetsam и автоматическая рекомендация модели, которая поместится в память.
- Выбор активной локальной модели.

### TrollStore: фон и максимальный лимит памяти
- В «Настройках → Фон и память (TrollStore)» включается режим «Оставаться в фоне»: приложение удерживается тихим аудиоканалом (`UIBackgroundModes: audio`) и фоновой задачей, поэтому агент, загрузки и терминал продолжают работать при свёрнутом окне (по умолчанию включено в `.tipa`).
- Приложение само вызывает `memorystatus_control(SET_JETSAM_TASK_LIMIT)` (entitlements `com.apple.private.memorystatus` и `com.apple.private.kernel.jetsam`) и ставит лимит «вся RAM минус 128 МБ». Множитель Jetsam в Dopamine применяется только к атрибутам `posix_spawn`, а TrollStore-приложение launchd запускает с лимитом `unlimited`, поэтому лимит выставляется напрямую из процесса.
- Дополнительно в `.tipa` вшиты `com.apple.developer.kernel.increased-memory-limit`, `com.apple.developer.kernel.increased-debugging-memory-limit` и `com.apple.developer.kernel.extended-virtual-addressing` — штатный лимит ядра для модели устройства.
- Экран показывает текущий лимит Jetsam, цель, расход, запас до Jetsam и общий объём RAM. Полностью отключить Jetsam без уязвимости ядра нельзя: при превышении лимита система убивает приложение; при заполнении RAM под предел возможна перезагрузка/kernel panic.
- Функция доступна только в сборке для TrollStore (`.tipa`); в обычной `.ipa` тумблер неактивен.

### Встроенный Linux-терминал (`ocsh`)
- Полностью встроенный shell без `Process`, `system`, `popen`, QEMU и внешних бинарников.
- Команды: `help`, `man`, `ls`, `cat`, `cd`, `pwd`, `echo`, `mkdir`, `touch`, `rm`, `cp`, `mv`, `grep`, `wc`, `head`, `tail`, `find`, `tree`, `uname`, `whoami`, `hostname`, `date`, `env`, `history`, `free`, `df`, `models`, `neofetch`, `clear`, `js`/`node` и другие.
- Поддержка пайпов `|`, перенаправлений `>` и `>>`, цепочек `&&` и `;`.
- Файловая система терминала отображается на рабочую область пользователя.
- Выполнение JavaScript через `JavaScriptCore` (`js`, `node`).

### Файлы и рабочая область
- По умолчанию рабочая папка — `Documents/Workspace` внутри приложения.
- Можно выбрать любую папку из системного приложения «Файлы» (доступ сохраняется между запусками через security-scoped bookmark).
- Просмотр, создание, редактирование и удаление файлов и папок.
- Выбор папки доступен во вкладке «Файлы» и в «Настройках».

### Оформление
- Тёмная и светлая темы, градиентный фон, карточки, кастомная иконка приложения.
- Русскоязычный интерфейс.

---

## Установка

В каждом релизе публикуются два артефакта:

| Файл | Назначение | Как устанавливать |
|------|------------|-------------------|
| `OpenContainer.ipa` | Стандартная сборка (ad-hoc подпись) | Feather, AltStore, Sideloadly и другие установщики с вашим сертификатом и provisioning profile |
| `OpenContainer.tipa` | Сборка для TrollStore (fakesign, entitlements `platform-application` + `no-sandbox`) | TrollStore |

### Через Feather / AltStore / Sideloadly
1. Скачайте `OpenContainer.ipa` из последнего релиза.
2. Импортируйте в установщик действующий сертификат (`.p12`) и provisioning profile (`.mobileprovision`).
3. Выберите `OpenContainer.ipa` — установщик переподпишет его вашим сертификатом и установит.
4. Убедитесь, что на устройстве iOS **16.4 или новее**.

> Файл `.tipa` предназначен только для TrollStore — Feather его подписывать не должен.

### Через TrollStore
1. Скачайте `OpenContainer.tipa`.
2. Откройте файл через TrollStore и установите.

Поддерживаемые версии TrollStore: iOS 14.0–16.6.1, 16.7 RC и 17.0.

---

## Сборка

Проект использует **XcodeGen** (`project.yml`) и Swift Package Manager.

### Локально (macOS)
```bash
brew install xcodegen
xcodegen generate
open OpenContainer.xcodeproj
```

Или из командной строки:
```bash
xcodebuild -project OpenContainer.xcodeproj -scheme OpenContainerApp \
  -sdk iphoneos -configuration Release \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
```

### CI (GitHub Actions)
Workflow `.github/workflows/build-ipa.yml`:
- запускается на `push` в `main`, pull request, по тегам `v*` и вручную;
- генерирует проект через XcodeGen;
- запускает unit-тесты;
- собирает стандартную и TrollStore-версии;
- подписывает вложенный `llama.framework` и стандартное приложение (`codesign`), а TrollStore-версию — `ldid` с `Config/TrollStore.entitlements`;
- упаковывает `OpenContainer.ipa` и `OpenContainer.tipa`;
- по тегу `v*` публикует prerelease с артефактами.

---

## Архитектура

```
Sources/
  App/         — точка входа, ContentView, BackgroundKeeper, Info.plist
  Workspace/   — WorkspaceManager: рабочая папка, bookmarks, файловые операции
  LLM/         — LLMProvider, LocalLlamaProvider (llama.cpp), OpenAICompatibleProvider, ProviderFactory
  Agent/       — AgentLoop, AgentTool, AgentToolParser, AgentToolExecutor
  Hub/         — каталог моделей, загрузка, профиль устройства
  Linux/       — встроенный shell ocsh, ShellFS, команды
  Sandbox/     — SandboxEngine на JavaScriptCore
  UI/          — экраны чата, моделей, файлов, терминала, настроек, фона/памяти, компоненты
  OpenContainerAppTests/ — unit-тесты
Config/
  TrollStore.entitlements
```

### Как агент вызывает инструменты
Модель возвращает JSON-объект:

```json
{"tool":"create_file","arguments":{"filename":"script.py","content":"print('hello')"}}
```

Парсер `AgentToolParser` терпимо относится к markdown-обёртке, нескольким вызовам в одном ответе, «сырым» переводам строк и обрезанному JSON. `AgentToolExecutor` выполняет инструмент, а `AgentLoop` возвращает результат модели, чтобы она могла продолжить работу или дать итоговый ответ.

---

## Ограничения

- Встроенная песочница выполняет **только JavaScript** (через `JavaScriptCore`). Python, Swift и нативные бинарники не исполняются.
- Приложение не использует `Foundation.Process`, `system()`, `popen()`, QEMU, UTM или эмуляторы Linux.
- Локальные модели требуют достаточно свободной памяти: приложение показывает оценку лимита jetsam и рекомендует подходящую модель.
- Для установки на iPhone нужен сертификат Apple ID / разработчика либо TrollStore.

---

## Технологии

- Swift 5, SwiftUI (iOS 16.4+)
- [llama.swift](https://github.com/mattt/llama.swift) (`llama.cpp` XCFramework)
- JavaScriptCore
- URLSession (стриминг загрузок и SSE)
- XcodeGen, GitHub Actions, XCTest

---

## Лицензия

Проект распространяется как есть, без гарантий. Сторонние зависимости (`llama.cpp`, `llama.swift`) распространяются под своими лицензиями.
