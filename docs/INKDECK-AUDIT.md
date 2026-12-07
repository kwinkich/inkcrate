# Аудит Inkdeck перед стартом Inkcrate

Дата: 2026-12-07. Источник: `~/Projects/inkdeck`, коммит `7e6610a`.
Метод: чтение исходников, истории git, тестов и документации; прогон тестов.

---

## 1. Карта кодовой базы

| Параметр | Значение |
|---|---|
| Исходники | 30 файлов, 6 312 строк Swift |
| Тесты | 861 строка, 47 тестов в 10 сюитах |
| Прогон тестов | **47/47 passed** за 0.441 с |
| Цель сборки | один executable-таргет `Inkdeck` |
| Зависимости | только `ZIPFoundation 0.9.21` |
| Платформа | macOS 14+, Universal 2 |
| Сборка | SwiftPM → `scripts/build-app.sh` → lipo → ad-hoc sign → `.pkg` |
| CI | отсутствует (`.github` нет) |
| CHANGELOG / CONTRIBUTING | отсутствуют |
| Открытый техдолг | 2 пункта в `BACKLOG.md` |

Структура: `App` (вход, команды, окно), `LibraryStore` (состояние и персистентность), экраны (`ShelfView`, `ReaderView`, `QuickSearchView`, `ShortcutsView`, `AppearanceSettings`), платформенные мосты (`PDFSurface`, `HTMLSurface`, `ReadingKeys`, `SearchInput`), утилиты (`LibraryJSON`, `BoundedCommand`, `BookArchive`, `BookFolder`, `BookImporter`).

---

## 2. Что в архитектуре работает и стоит перенять

1. **Тонкий слой входа.** `@main` + `Window` scene + `NSApplicationDelegateAdaptor`; делегат владеет стором, `AppCommands` публикует токены команд. Просто и без глобальных синглтонов.
2. **Один стейт-холдер на экран.** `LibraryStore` — `@MainActor ObservableObject`, вьюхи читают снапшоты. Для Inkcrate паттерн годен, но стор надо разделить.
3. **Ошибки не глотаются.** Все операции возвращают `message`, импорт собирает per-file failures и показывает первые 5 + счётчик. Это правильный UX для сканера музыки.
4. **Атомарная запись с бэкапом.** `LibraryJSON` пишет через `.atomic`, хранит `previous.json`, валидирует перед записью, не затирает хороший бэкап битым основным.
5. **Безопасность импорта.** `BookArchive` проверяет path traversal, zip-бомбы, checksum; `BookXMLPolicy` запрещает entity references; `BoundedCommand` убивает процесс по таймауту и ограничивает stdout. Для Inkcrate актуален последний.
6. **Клавиатура как данные.** `ReadingKeys`: центральный реестр шорткатов, физические key codes (работает в RU/EN раскладке), scope, отдельная чистая функция `action(...)`, покрытая тестами. Это лучший компонент кодовой базы.
7. **Доступность не для галочки.** Декоративные элементы `accessibilityHidden`, у иконок есть labels, уважается Reduce Motion, есть accessibility-значения прогресса.
8. **Визуальный язык.** `DeckColor` + `DeckButton` + книжные карточки + ASCII-экслибрисы + моноширинные подписи. Узнаваемо и дёшево в поддержке.
9. **Асинхронные загрузчики.** `ShelfCoverLoader` и `ReadingLengthLoader` — акторы с кэшем; вьюха не блокируется.
10. **Тесты на чистую логику.** Парсеры, позиции чтения, JSON, архив, клавиши. Никаких UI-тестов, но основа правильная.

---

## 3. Инвентарь UI-компонентов

| Компонент | Файл | Что делает | Для Inkcrate | Вердикт |
|---|---|---|---|---|
| `DeckColor`, `DeckButton` | `ShelfView.swift:3-32` | палитра, кнопки `[ … ]` | тема и кнопки | **Адаптировать** под 3 темы |
| `ShelfView` | `ShelfView.swift:34-420` | шапка, сетка, статус-бар, пустое состояние, drag&drop | полка альбомов | **Переиспользовать структуру** |
| `BookTile` | `ShelfView.swift:300-470` | карточка, обложка, прогресс | `AlbumTile` | **Адаптировать** |
| `Bookplate` | `ASCIIPattern.swift:17-46` | ASCII-экслибрис по метаданным | обложка без арта | **Переиспользовать** |
| `CollectionConstellation` | `ASCIIPattern.swift:48-75` | созвездие по UUID | заглушка плейлиста | **Адаптировать** |
| `QuickSearchView` | `QuickSearchView.swift:1-109` | палитра `⌘K`, стрелки, Enter | командная палитра | **Переиспользовать** |
| `SearchInput` | `QuickSearchView.swift:111-173` | `NSTextField` с навигацией | поле палитры | **Переиспользовать как есть** |
| `ReadingKeys` | `ReadingKeys.swift:1-150` | реестр шорткатов, key codes | `PlaybackKeys` | **Переиспользовать почти как есть** |
| `ShortcutsView` | `ShortcutsView.swift` | экран шорткатов | справка | **Переиспользовать** |
| `AmbientBackground` | `AmbientBackground.swift:33-142` | ASCII-фоны, Canvas + TimelineView | фон Now Playing | **Адаптировать**, капнуть FPS |
| `ReaderDesk` | `ReaderDesk.swift` | фильтруемый список заметок | очередь/плейлист | **Адаптировать** |
| `NoteMap` | `NoteMap.swift` | вертикальная карта меток | индикатор очереди | **Адаптировать или убрать** |
| `BookmarkRail` | `BookmarkRail.swift` | тонкая рейка закладок | рейка треков | **Адаптировать** |
| `ReaderSurface` | `ReaderSurface.swift` | PDFKit + WKWebView | не нужен; пригодится для лирики | **Не переносить** |
| `AppearanceSettings` | `AppearanceSettings.swift` | настройки фона/темы | настройки | **Адаптировать** |
| `L10n` + `EnglishStrings` | `L10n.swift`, `EnglishStrings.swift` | RU-ключи → EN | EN-only | **Выбросить** |

---

## 4. Ошибки, риски и техдолг

### 4.1 Блокеры для Inkcrate

1. **Вся библиотека перезаписывается на каждое изменение.**
   `LibraryStore.commit/write` (`LibraryStore.swift:467-485`) вызывает `LibraryJSON.save`, который кодирует весь массив `[Book]`. На 100 000 треков любая правка — это O(n) и десятки мегабайт. **Для Inkcrate недопустимо.** Нужен GRDB/SQLite с точечными апдейтами.

2. **Синхронная загрузка на главном потоке.**
   `LibraryStore.init` (`LibraryStore.swift:52-88`) читает и декодирует каталог, позиции, коллекции, источник через `Data(contentsOf:)` до появления окна. На большой библиотеке это прямой удар по бюджету «старт < 1 с». Нужен асинхронный bootstrap + экран загрузки.

3. **Импорт копирует каждый файл внутрь приложения.**
   `BookImporter.prepare` (`BookImporter.swift:28-31`) создаёт папку и копирует файл, `copyAndFingerprint` (`:94-117`) считает SHA-256. Для книг это оправдано, для музыки — двойной расход диска и минуты на скан. **Музыку только индексировать по месту.**

4. **Сканер не reconciled удаления.**
   `BookFolder.scan` (`BookFolder.swift:42-93`) возвращает только `changed`; пропавшие файлы не помечаются и не удаляются. Для Inkcrate это прямо противоречит FR-LIB-05 («недоступно, плейлисты не теряются»). Нужен полный reconcile: missing → `unavailable`, вернувшиеся → `available`.

5. **Хрупкий относительный путь.**
   `url.pathComponents.suffix(items.level)` (`BookFolder.swift:80`) зависит от семантики `DirectoryEnumerator.level`. Для музыкального сканера надёжнее считать путь от корня явно (`url.path.dropFirst(root.path.count)`), с тестом на вложенность.

6. **God object.**
   `LibraryStore` — 485 строк и шесть обязанностей: каталог, импорт, очередь импорта, коллекции, заметки, закладки, позиции, диалоги, ошибки. Для плеера это станет 1 500+ строк. Разделять на `LibraryStore`, `Scanner`, `PlaylistStore`, `PlaybackController`.

7. **Нет отмены и прогресса длинных операций.**
   Импорт — это `[ImportJob]` + `isImporting` (`LibraryStore.swift:149-188`), без отмены и без счётчика. Скан 100k треков должен уметь: пауза, отмена, прогресс, throttled-обновление UI.

8. **Кэш обложек только в памяти.**
   `ShelfCoverLoader` — `NSCache` на 48 изображений и 16 МБ (`BookImporter.swift:213-230`). Для 100k альбомов будет thrash. Нужны дисковые миниатюры + LRU в памяти + prefetch.

9. **Тема — статическая тёмная.**
   `DeckColor` — статические цвета, приложение везде форсит `.preferredColorScheme(.dark)`. Для трёх тем нужен `Theme`-протокол/структура в `Environment`, а не enum с хардкодом.

10. **Force unwrap в модели.**
    `UTType(filenameExtension: "docx")!` (`Models.swift:16`). Единственный `!` в проекте, но в Inkcrate таких быть не должно — безопасный fallback.

11. **Локализация на русских ключах.**
    `L10n.text("Русская строка")` + словарь `EnglishStrings`. Опечатка в ключе молча возвращает русский текст. Для EN-only Inkcrate проще `String(localized:)` / String Catalog.

12. **Фон до 120 FPS.**
    `BackgroundRate.fps120` + `TimelineView` (`AmbientBackground.swift:27,48`). Уважает Reduce Motion и `scenePhase`, но 120 FPS Canvas — это батарея. Для плеера: 30/60, пауза при скрытом окне.

13. **Detached-задачи без отмены.**
    `QuickSearchView.swift:62` строит индекс в `Task.detached` и проверяет отмену только после. При быстром вводе можно построить несколько индексов. Нужен `Task` с отменой и debounce.

14. **Нет CI, CHANGELOG, CONTRIBUTING.**
    При том что `ROADMAP.md` их прямо требует. Для Inkcrate — с первого дня.

15. **Нет performance-тестов.**
    47 тестов проверяют корректность, но не бюджеты: старт, скан, поиск, память. `BACKLOG.md` уже содержит два незакрытых пункта именно про масштаб: фоновая запись библиотеки и прерванный импорт.

### 4.2 Что уже было исправлено и чему это учит

- `d485457` «Recover from chapter loading failures»: добавили `failed`, проверку `isReadableFile`, обработчики `didFail`/`didFailProvisionalNavigation`/`webViewWebContentProcessDidTerminate`, экран «Открыть снова». **Урок:** асинхронная загрузка ресурса обязана иметь явное состояние ошибки и retry, а не молчаливый blank.
- Там же: `ReaderWebResources.rules` был `Task`, который навсегда кэшировал неудачу. Заменили на retryable-функцию. **Урок:** не кэшировать провал.
- `1597e12`: шорткаты сделали layout-independent через key codes и вынесли в реестр с тестами. **Урок:** ввод — это данные и тесты, а не россыпь `if keyCode ==`.
- `5f2e73f` / `2e531ec`: редирект-петля и SEO. **Урок:** после переезда сайта проверять canonical/hreflang, а не только контент.

---

## 5. Что переносим в Inkcrate

| Что | Как |
|---|---|
| `ReadingKeys` | → `PlaybackKeys`: Space, ←/→ seek, ⌘←/→ prev/next, ⌘K, ⌘F, ⌘⇧N. Тот же реестр + тесты. |
| `SearchInput` | → поле командной палитры без изменений. |
| `DeckButton` + `DeckColor` | → `Theme` + `DeckButton`; три темы через Environment. |
| `Bookplate` | → `Albumplate`: ASCII-обложка по `album+artist+year`. |
| `BoundedCommand` | → fallback-чтение тегов через `ffprobe`/`afinfo` с таймаутом и лимитом вывода. |
| `LibraryJSON` | → настройки и экспорт плейлистов, **не** библиотека. |
| `BookFolder` bookmarks | → доступ к папке через security-scoped bookmark (даже без sandbox). |
| Ошибки импорта | → тот же паттерн: первые N + счётчик, без «тихих» потерь. |
| Доступность | → те же правила с первого экрана. |
| `AmbientBackground` | → фон Now Playing, 30/60 FPS, пауза при неактивном окне. |

## 6. Чего не делаем

- Не храним библиотеку в одном JSON.
- Не копируем аудиофайлы.
- Не читаем диск на главном потоке.
- Не строим god object.
- Не хардкодим цвета.
- Не локализуем русскими ключами.
- Не оставляем detached-задачи без отмены.
- Не включаем 120 FPS по умолчанию.
- Не собираем `.pkg` — только DMG.
- Не молчим о пропавших файлах.

---

## 7. Предлагаемая архитектура Inkcrate

```
InkcrateCore/       модели, ошибки, форматирование, нормализация
InkcrateLibrary/    GRDB, Scanner, FTS5, ArtworkCache, reconciliation
InkcratePlayback/   SFBAudioEngine, Queue, NowPlaying, MediaKeys
InkcrateUI/         Theme, компоненты, экраны
InkcrateApp/        вход, окна, команды, меню-бар
```

Правила:
- **Один источник правды — SQLite.** Вьюхи читают снапшоты; никаких полных перезаписей.
- **Скан — актор.** `TaskGroup`, отмена, прогресс, батчи по 500–1000 в одной транзакции.
- **Файлы — по ссылке.** `path`, `file_id`, `size`, `mtime`; никакого копирования.
- **Reconcile.** Пропал → `unavailable`; вернулся → `available`; удалять только по явной команде.
- **Кэш обложек — двухуровневый.** Диск (thumbnail 512) + память LRU; prefetch для видимой полки.
- **Плеер — отдельный контроллер.** `@MainActor` фасад, движок на serial-очереди; никакого аудио в UI-коде.
- **Тема — данные.** `Theme` в `Environment`, три набора токенов.
- **EN-only.** String Catalog, без RU-ключей.
- **CI с первого дня.** Сборка, тесты, perf-бенчмарк, DMG-артефакт.

Черновик схемы:

```
tracks(id, path, file_id, size, mtime, title, artist_id, album_id,
       track_no, disc_no, duration_ms, format, bitrate, sample_rate,
       channels, art_hash, unavailable, play_count, last_played_at)
albums(id, title, album_artist_id, year, genre, art_hash, track_count, disc_count)
artists(id, name, sort_name)
playlists(id, name, created_at)
playlist_items(playlist_id, track_id, position)
folders(id, path, bookmark)
scan_runs(id, started_at, finished_at, added, updated, missing)
```

---

## 8. Этап E0 перед кодом

1. Зафиксировать дизайн-токены трёх тем и компонентный инвентарь.
2. Написать `docs/ARCHITECTURE.md` с модулями и правилами concurrency.
3. Написать `docs/TEST-PLAN.md`: golden-библиотека 5 000 треков, 10 форматов, грязные теги, perf-бюджеты.
4. Сгенерировать тестовую библиотеку (тишина + корректные теги) — не коммитить музыку.
5. Только после этого — E1: сканер, GRDB, полка.

---

## 9. Вердикт

Inkdeck — крепкий прототип на 6 000 строк: хорошая дисциплина тестов, сильная работа с безопасностью импорта, продуманная клавиатура и узнаваемый UI. Но его модель данных (полный JSON + копирование файлов + синхронная загрузка) не масштабируется на 100 000 треков и не годится для плеера.

**Переиспользуем слой взаимодействия и визуальный язык. Переписываем слой данных, сканер и плеер.**
