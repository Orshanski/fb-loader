# Project Instructions for AI Agents

This file provides instructions and context for AI coding agents working on this project.

## Development Process

Порядок — скилл `development` (`~/.claude/skills/development/`): классы задач, спека-намерение (плана нет), разработчик и ревьюеры тиммейтами, архитектурная приёмка, мерж и пуш по команде. Особенности FB Loader:

- Спеки — `docs/superpowers/specs/YYYY-MM-DD-<topic>-design.md`. `superpowers:writing-plans` не использовать (и не переходить в него из других скиллов): он пишет код в план.
- Тесты пишутся до реализации (TDD).
- UI — ручная проверка Alexey до мержа.
- Проектные принципы архитектуры — в `.claude/review-principles.md` (заводить по мере поимки).

## Beads Issue Tracker

This project uses **bd (beads)** for issue tracking. Run `bd prime` to see full workflow context and commands.

### Quick Reference

```bash
bd ready              # Find available work
bd show <id>          # View issue details
bd update <id> --claim  # Claim work
bd close <id>         # Complete work
```

### Rules

- Use `bd` for ALL task tracking — do NOT use TodoWrite, TaskCreate, or markdown TODO lists
- Run `bd prime` for detailed command reference
- Use `bd remember` for project knowledge — NOT memory files
- Personal feedback (how to work with Alexey) stays in memory files

## Session Completion

**When ending a work session**, complete these steps:

1. **File issues for remaining work** — create beads for anything that needs follow-up.
2. **Run quality gates** (if code changed) — tests, linters, builds.
3. **Update issue status** — close finished work, update in-progress items.
4. **`bd dolt push`** — только по явной команде Alexey, не автоматически.
5. **Hand off** — provide context for next session.
6. **Мерж/пуш в git** — ТОЛЬКО по явной команде Alexey (см. «Порядок разработки»). Незакоммиченную работу — оставить, и явно сообщить Alexey: «X закоммичено локально, не запушено, ждёт твоего ОК».

> Никаких «MANDATORY PUSH» — push в `origin` без явного разрешения Alexey запрещён.

## Build & Test

```bash
# macOS test suite (Swift Testing framework)
xcodebuild -project "FB Loader/FB Loader.xcodeproj" \
           -scheme "FB Loader" \
           -destination "platform=macOS" \
           test
```

## Architecture Overview

macOS Swift 6 / SwiftUI приложение, открывает INPX-индекс библиотеки Flibusta + папку zip-архивов, показывает каталог с группировкой по авторам/сериям/жанрам и выгружает выбранные FB2 файлы. Архитектура: `INPX → бинарный кэш Library → in-memory snapshot`. Все запросы (фильтр сайдбара, кросс-сущностный fuzzy-поиск, экспорт) — in-memory поверх готовой `Library`.

Подробности — в spec-файлах в `docs/superpowers/specs/`.

## Conventions & Patterns

- **Поиск по символам — через LSP, не через grep.** В проекте установлен `swift-lsp` plugin (SourceKit-LSP). Для всего, что есть символ — свойство, метод, тип, enum-case, протокол — использовать LSP-операции (`findReferences`, `goToDefinition`, `hover`, `workspaceSymbol`, `documentSymbol`). grep оставлен только для текстовых паттернов (TODO-комментарии, строковые литералы, поиск по regex). Семантические запросы grep'ом дают ложные срабатывания (комментарии, одноимённые локальные, строки) и пропуски (квалифицированные ссылки).
  SourceKit-LSP понимает `.xcodeproj` только через `xcode-build-server` (`brew install xcode-build-server`; `buildServer.json` в корне — в `.gitignore`, создаётся `xcode-build-server config -project "FB Loader/FB Loader.xcodeproj" -scheme "FB Loader"`). Флаги он берёт из самого свежего журнала сборки в DerivedData: если LSP не видит типы из соседних файлов («Cannot find type», пустой `findReferences`), последняя сборка ничего не компилировала — собрать с `clean build`.
- **Swift 6 strict concurrency.** Проект собирается с `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` — все типы/функции по умолчанию MainActor-isolated. Для CPU-bound кода (парсеры, скоры, индексы), который вызывается из background-задач (`Task.detached`, `DispatchQueue.concurrentPerform`), помечать **`nonisolated`** на типе или функции. Где нужно — `Sendable` conformance.
- **`Library` — `nonisolated final class … : Sendable`,** все stored properties — `let`-ы, mutate'ить нельзя после `init`. Любой новый параллельный массив (lowercased-кеш, search-key) добавляется по тому же паттерну.
- **Тесты — Swift Testing**, не XCTest. `import Testing`, `@Suite`, `@Test`, `#expect`. Файлы — в `FB Loader/FB LoaderTests/`.
- **Xcode `PBXFileSystemSynchronizedRootGroup`** — новые `.swift`-файлы внутри отслеживаемых директорий автоматически попадают в build target, никаких ручных правок `project.pbxproj` не требуется.
- **Комментарии — только неочевидное «почему»:** внешнее ограничение, отвергнутая альтернатива, обоснование константы, правило для будущих правок. Обычно одна строка. Пересказ того, что делает код, не писать.
- **Без `git worktree`.** Работа в основной папке репозитория, ветки переключаются там: Alexey собирает проект в Xcode из неё.
- **Сбой подписи тестового бандла.** Если сборка падает с `CodeSign failed … FB LoaderTests.xctest … is not signed`, в DerivedData остался бандл от прерванной сборки — пересобрать с `clean test`.
- **Вывод сборки не обрезать** `tail`/`head` (их блокирует хук) — фильтровать `grep`. Три предупреждения `appintentsmetadataprocessor … Metadata extraction skipped` — известный шум Xcode (App Intents в проекте нет); остальные предупреждения чинить.
