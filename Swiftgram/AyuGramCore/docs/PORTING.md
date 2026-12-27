# Карта портирования AyuGram → iOS

## Что и откуда взято

| Компонент | Android (AyuGram4A) | Desktop (AyuGramDesktop) | iOS-реализация |
|---|---|---|---|
| Настройки (ghost, история, медиа, фильтры) | `AyuConfig.java` | `ayu_settings.cpp` | `AyuSettings.swift` (ключи 1:1 с Android, suite `ayuconfig`) |
| Ghost mode | `AyuConfig.isGhostModeActive`, `AyuState`, `AyuGhostUtils` | `ayu_settings.cpp` | `GhostModePolicy.swift` (`AyuGhostPolicy` + `AyuGhostModeController`) |
| Модель сообщения | `AyuMessageBase`, `DeletedMessage`, `EditedMessage` | `entities.h` | `AyuMessageModels.swift` (`AyuMessageRecord`) |
| База истории | Room `AyuDatabase`, DAO | `ayu_database.cpp` (sqlite_orm) | `AyuHistoryStore.swift` (SQLite3, те же имена таблиц/колонок) |
| Правила сохранения | `saveDeletedMessageFor`, `saveEditedMessageFor`, `AyuSavePreferences` | `ayu_settings.cpp` | `AyuMessageSavePolicy.swift` |
| Regex-фильтры | `AyuFilter.java` | — | `AyuFilter.swift` |
| Точка входа | `AyuMessagesController` | `ayu_messages_controller.cpp` | `AyuHistoryManager.swift` |

## Что уже есть в форке mapix3/AyuGram-iOS

В ветке `custom` форка уже есть большой Swift-слой AyuGram:

- `Swiftgram/SGSimpleSettings/Sources/AyuGram*.swift` — настройки и логика;
- `Swiftgram/SGSettingsUI/Sources/AyuGram*.swift` — экраны настроек;
- `submodules/TelegramCore/Sources/TelegramEngine/Messages/AyuGram*.swift` — история, ghost sending, удалённые чаты;
- `ci/ayugram_*.py` — CI-проверки.

`AyuGramCore` не заменяет его целиком, а даёт **независимое, тестируемое ядро** с чистыми Swift-типами. При интеграции:

1. Сравни ключи `AyuSettings` с текущими `SGSimpleSettings`/`AyuGramSettings` и выбери одно хранилище (рекомендуется оставить `ayuconfig`-совместимые ключи).
2. Замени чтение флагов в существующих `AyuGramGhost*`/`AyuGramMessageHistory*` на `AyuGhostPolicy`/`AyuHistoryManager`, чтобы правила были в одном месте.
3. Готовый UI настроек оставь, но привяжи его к `AyuSettings` (или добавь синхронизацию значений).

## Что НЕ портировано (нужны отдельные адаптеры)

- **Сеть**: отправка/перехват MTProto-запросов (`messages.readHistory`, `account.updateStatus`, `messages.setTyping`) — делает адаптер Telegram-iOS; ядро только отвечает «можно/нельзя».
- **Медиа**: скачивание и сохранение файлов, `mediaPath`/`hqThumbPath` заполняет адаптер.
- **TL-сериализация**: `textEntities`, `documentSerialized`, `thumbsSerialized`, `documentAttributesSerialized` хранятся как opaque `Data`; кодирование/декодирование — на стороне адаптера.
- **Реакции**: в Android есть отдельная таблица `DeletedMessageReaction`; в ядре она не реализована (флаг `saveReactions` учитывается в решениях).
- **AyuSync**: синхронизация между устройствами (WebSocket, модели `SyncBatch`/`SyncEvent`) — вне ядра.
- **Плагины/скрипты, темы, эффекты, Spotify и т.п.** — уже реализованы в форке mapix3 и в это ядро не входят.
- **UI**: экраны настроек, просмотр истории, метки в чатах — подключаются к `AyuHistoryManager`.

## Тесты

`Tests/AyuGramCoreTests` покрывают:

- значения по умолчанию и персистентность настроек;
- условия активности ghost mode и временное разрешение read-пакетов;
- CRUD regex-фильтров, флаги регистронезависимости/многострочности, кэш;
- вставку/дедупликацию удалённых сообщений, диапазоны, топики, группы;
- ревизии изменённых сообщений, обновление пути вложения;
- правила сохранения для ботов и типов чатов, очистку истории, файловую БД.
