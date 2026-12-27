# AyuGramCore (iOS)

Ядро AyuGram для iOS на чистом Swift: настройки, ghost mode, локальная история удалённых и изменённых сообщений и regex-фильтры. Логика портирована из [AyuGram4A](https://github.com/AyuGram/AyuGram4A) (Android) и [AyuGramDesktop](https://github.com/AyuGram/AyuGramDesktop), но не зависит от UIKit, Telegram-iOS или сторонних библиотек — только `Foundation` и системный `SQLite3`.

Пакет собирается как обычный Swift Package (iOS 15+, macOS 12+) и предназначен для подключения к форку [mapix3/AyuGram-iOS](https://github.com/mapix3/AyuGram-iOS) (ветка `custom` / `standard`).

## Что внутри

| Файл | Назначение | Источник в AyuGram4A |
|---|---|---|
| `AyuSettings.swift` | Потокобезопасные настройки на `UserDefaults` (suite `ayuconfig`), ключи как в Android | `AyuConfig.java` |
| `GhostModePolicy.swift` | Чистая политика ghost mode + контроллер с временным разрешением read-пакетов | `AyuConfig.isGhostModeActive`, `AyuState`, `AyuGhostUtils` |
| `AyuMessageModels.swift` | `AyuMessageRecord` (база удалённого/изменённого сообщения), `AyuDeletedMessage`, `AyuEditedMessage` | `AyuMessageBase.java`, `DeletedMessage.java`, `EditedMessage.java` |
| `AyuHistoryStore.swift` | SQLite-хранилище: таблицы `DeletedMessage` и `EditedMessage`, индексы и запросы | `AyuDatabase.java`, `DeletedMessageDao.java`, `EditedMessageDao.java` |
| `AyuMessageSavePolicy.swift` | Правила: сохранять ли сообщение/медиа/форматирование/реакции для типа чата и ботов | `AyuConfig.saveDeletedMessageFor`, `saveEditedMessageFor`, `AyuSavePreferences` |
| `AyuFilter.swift` | Regex-фильтры с `MULTILINE`, `CASE_INSENSITIVE`, кэшем по `(dialogId, messageId)` | `AyuFilter.java` |
| `AyuHistoryManager.swift` | Высокоуровневая точка входа: запись истории, фильтрация, метки удаления/редактирования | `AyuMessagesController` (часть) |
| `AyuConstants.swift` | Константы: типы документов, метки, официальные каналы | `AyuConstants.java` |

## Ключевые правила, перенесённые 1:1

- **Ghost mode активен**, только если одновременно: `sendReadPackets == false`, `sendOnlinePackets == false`, `sendUploadProgress == false`, `sendOfflinePacketAfterOnline == true`.
- **Удалённые сообщения** дедуплицируются по `userId + dialogId + topicId + messageId` (повторная вставка возвращает существующий `fakeId`).
- **Изменённые сообщения** хранят все ревизии, сортировка по `entityCreateDate`.
- **Боты**: сохраняются только при `saveForBots == true`.
- **Медиа** по умолчанию: приватные чаты — да, публичные каналы — нет, приватные каналы — да, публичные группы — нет, приватные группы — да.
- **Метка удаления** по умолчанию `🧹`; пустая строка заменяется на неё.
- **Regex-фильтр** скрывает сообщение, если любой шаблон найден в тексте (`firstMatch`), пустой текст не фильтруется, некорректные шаблоны пропускаются.

## Требования

- Xcode 15+ (Swift 5.9), macOS 12+ или iOS 15+.
- Системный `sqlite3` (уже есть в iOS SDK; в `Package.swift` подключён через `.linkedLibrary("sqlite3")`).

## Проверка

```bash
cd AyuGramCore
swift test
```

На Windows собрать/протестировать нельзя — нужен macOS или Linux со Swift-тулчейном. В CI репозитория добавлен workflow `.github/workflows/ayugram-core-tests.yml`, который запускает `swift test` на `macos-15`.

## Подключение к Telegram-iOS

1. Скопируй каталог `AyuGramCore` в `Swiftgram/AyuGramCore` форка (пакет уже лежит внутри `AyuGram-iOS`, если он был распакован).
2. Добавь пакет в `BUILD` / workspace Telegram-iOS (см. `docs/INTEGRATION.md`) **или** добавь `Sources/AyuGramCore/*.swift` как `swift_library` в `Swiftgram/SGSimpleSettings/BUILD` / новый таргет.
3. Создай один экземпляр `AyuHistoryManager` на аккаунт и вызывай его из адаптеров (см. пример ниже).

```swift
import AyuGramCore

let settings = AyuSettings()
let store = try AyuHistoryStore(path: AyuHistoryStore.defaultDatabasePath())
let ayu = AyuHistoryManager(settings: settings, store: store)

// Ghost mode
if ayu.ghost.isGhostModeActive {
    // не отправлять read/online/upload-пакеты
}
if ayu.ghost.shouldSendReadPackets() {
    // отправить messages.readHistory / channels.readHistory
}

// Удалённое сообщение
try ayu.recordDeletedMessage(record, chatKind: .privateChat)

// Изменённое сообщение
try ayu.recordEditedMessage(revision, chatKind: .publicChannel)

// Фильтр
if ayu.isMessageFiltered(text: text, dialogId: dialogId, messageId: messageId) {
    // скрыть сообщение
}
```

## Лицензия

GPL-2.0, как и Telegram-iOS / Swiftgram. Оригинальный код AyuGram — `Copyright @Radolyn`; этот порт распространяется на тех же условиях.
