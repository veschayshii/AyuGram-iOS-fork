# Интеграция AyuGramCore в Telegram-iOS (форк mapix3/AyuGram-iOS)

Ядро (`AyuGramCore`) намеренно не импортирует Telegram-iOS: оно работает с простыми Swift-типами. Адаптеры ниже — единственное место, где нужно связывать его с `TelegramCore` и `TelegramUI`.

## 1. Подключение пакета

### Вариант A: Swift Package (рекомендуется для тестов и постепенного переноса)

1. Положи `AyuGramCore` в `Swiftgram/AyuGramCore`.
2. В `BUILD`-файлах, которым нужен доступ, добавь зависимость на пакет (Bazel `swift_library`), например:

```python
swift_library(
    name = "AyuGramCore",
    srcs = glob(["Sources/AyuGramCore/*.swift"]),
    module_name = "AyuGramCore",
    sdk_frameworks = ["Foundation"],
    linkopts = ["-lsqlite3"],
    visibility = ["//visibility:public"],
)
```

> Точный набор атрибутов зависит от версии `rules_swift` в репозитории. Проще всего добавить исходники как отдельный `swift_library` в `Swiftgram/SGSimpleSettings/BUILD` или создать `Swiftgram/AyuGramCore/BUILD` по образцу соседних таргетов.

### Вариант B: включить файлы в существующий таргет

Добавь `Sources/AyuGramCore/*.swift` в `srcs` таргета `AyuGramProfileExtras` (или нового `AyuGramCore`) и `linkopts = ["-lsqlite3"]`. Никаких ObjC-заголовков не требуется.

## 2. Точка входа на аккаунт

Создай адаптер (например, `Swiftgram/AyuGramCoreAdapter/Sources/AyuCoreAdapter.swift`):

```swift
import Foundation
import AyuGramCore

public final class AyuCoreAdapter {
    public static let shared = AyuCoreAdapter()

    public let settings: AyuSettings
    public let store: AyuHistoryStore
    public let manager: AyuHistoryManager

    private init() {
        settings = AyuSettings()
        store = try! AyuHistoryStore(path: AyuHistoryStore.defaultDatabasePath())
        manager = AyuHistoryManager(settings: settings, store: store)
    }
}
```

`try!` замени на безопасную обработку: при ошибке открытия БД создай `try AyuHistoryStore(inMemory: true)` как fallback и залогируй ошибку.

## 3. Ghost mode: куда встраивать

| Что проверять | Где в Telegram-iOS искать вызов | Что вернуть |
|---|---|---|
| Отправка read-пакетов | `messages.readHistory`, `channels.readHistory`, `messages.readMessageContents` | `manager.ghost.shouldSendReadPackets()` |
| Онлайн-статус | `account.updateStatus(offline: false)` | `manager.ghost.shouldSendOnlinePackets()` |
| Прогресс загрузки/typing | `messages.setTyping`, `messages.sendMedia` progress | `manager.ghost.shouldSendUploadProgress()` |
| Оффлайн после онлайна | `account.updateStatus(offline: true)` при выходе | `manager.ghost.shouldSendOfflinePacketAfterOnline()` |
| Локальная отметка прочитанным после отправки | `MessagesController` | `manager.ghost.shouldMarkReadAfterSend()` |

Явное «отметить прочитанным на сервере» оборачивай так:

```swift
manager.ghost.withTemporaryReadAllowance {
    // отправить read-пакет, даже если ghost mode включён
}
```

## 4. История удалённых и изменённых сообщений

При получении `messages.deleteMessages` / `channelAdminLog` / `updateDeleteMessages`:

```swift
let record = AyuMessageRecord(
    userId: accountId,
    dialogId: dialogId,
    groupedId: groupedId,
    topicId: topicId,
    messageId: messageId,
    text: text,
    textEntities: entitiesData,
    mediaPath: savedMediaURL?.path,
    hqThumbPath: savedThumbURL?.path,
    documentType: documentType,
    mimeType: mimeType,
    entityCreateDate: Int64(Date().timeIntervalSince1970 * 1000)
)
try? manager.recordDeletedMessage(record, chatKind: chatKind(for: peerId))
```

При `updateEditMessage` / `updateEditChannelMessage` — аналогично, но `recordEditedMessage` и с `editDate`.

Определение `AyuChatKind`:

- личка с ботом (`peerId > 0` и `user.isBot`) → `.bot`
- личка с пользователем → `.privateChat`
- группа без публичного username → `.privateGroup`
- группа с username → `.publicGroup`
- канал без username → `.privateChannel`
- канал с username → `.publicChannel`

## 5. Regex-фильтры

После изменения настроек фильтров вызови `manager.reloadFilters()` (или подпишись на `.ayuRegexFiltersDidChange`).

В `ChatMessageItemNode` / `ChatList`:

```swift
if manager.isMessageFiltered(text: message.text, dialogId: dialogId, messageId: message.id) {
    // скрыть сообщение / чат
}
```

## 6. Метки

```swift
let deletedMark = manager.deletedMark // 🧹 по умолчанию
let editedMark = manager.editedMark   // пусто => локализованное "изменено"
```

## 7. Экран настроек

Готовый экран уже есть в форке (`Swiftgram/SGSettingsUI/Sources/AyuGramSettingsScreen.swift` и др.). Чтобы он писал в `AyuSettings`, замени прямые обращения к `SGSimpleSettings` на `AyuCoreAdapter.shared.settings` либо синхронизируй оба хранилища. Поля и значения по умолчанию совпадают с Android, поэтому маппинг 1:1.
