import SwiftUI
import TelegramCore

struct AyuSettings: View {
    let journal: AyuJournal
    @ObservedObject var model: LocalModel
    @Binding var cloud: Bool
    @Binding var apiKey: String
    @Binding var autoRead: Bool
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AyuFlag.filtersKey) private var rules = ""
    @AppStorage(AyuFlag.radiusKey) private var radius = 0

    var body: some View {
        NavigationView {
            Form {
                Section {
                    OptionRow(.hideAssistant, "Скрыть кнопку поверх Telegram")
                    Toggle("Использовать OpenAI", isOn: $cloud)
                    if cloud {
                        SecureField("API-ключ OpenAI", text: $apiKey)
                            .textInputAutocapitalization(.never).disableAutocorrection(true)
                    }
                    Toggle("Читать и текстовые ответы вслух", isOn: $autoRead)
                    Text("Микрофон распознаёт русскую речь на устройстве до 45 секунд. После проверки и отправки вопроса ответ прозвучит вслух.").font(.footnote).foregroundColor(.secondary)
                } header: { Text("Femme Soule") } footer: {
                    Text(cloud ? "При отправке запрос и до трёх последних пар реплик уходят в OpenAI. API оплачивается отдельно. Ключ хранится только до закрытия Femme Soule. Смена режима очищает диалог." : "Нужны iOS 26, Apple Intelligence и поддерживаемый язык. Смена режима очищает диалог. Диалог Femme Soule не сохраняется.")
                }
                ModelSettings(model: model)
                Section {
                    OptionRow(.ghost, "Призрак для всех аккаунтов")
                    if let account = journal.account {
                        OptionRow(.ghost, "Призрак для этого аккаунта", account: account)
                        NavigationLink("Приватность этого аккаунта") { AccountPrivacySettings(account: account) }
                    }
                    OptionRow(.noReads, "Не отмечать чат прочитанным")
                    OptionRow(.noStoriesRead, "Не отмечать просмотр историй")
                    OptionRow(.noOnline, "Не объявлять статус онлайн")
                    OptionRow(.noTyping, "Скрыть набор текста и запись")
                    OptionRow(.noUpload, "Скрыть прогресс отправки")
                    OptionRow(.silent, "Всегда отправлять без звука")
                    OptionRow(.silentGhost, "Без звука в режиме призрака")
                } header: { Text("Приватность") } footer: {
                    Text("Призрак скрывает пять видов активности. Общий режим действует и при выключенном переключателе аккаунта. Ручные действия, ответы и другие устройства могут показать активность. Анонимность не гарантируется.")
                }
                Section("Скрыть кнопки ввода") {
                    OptionRow(.noMic, "Микрофон и видеосообщения")
                    OptionRow(.noAttach, "Вложения")
                    OptionRow(.noCommands, "Команды ботов")
                    OptionRow(.noEmoji, "Эмодзи и стикеры")
                    OptionRow(.noTimer, "Таймер автоудаления")
                    OptionRow(.noGift, "Подарки")
                    OptionRow(.noScheduled, "Отложенные сообщения")
                }
                Section("Подтверждение отправки") {
                    OptionRow(.confirmSticker, "Стикеры")
                    OptionRow(.confirmGif, "GIF из панели")
                    OptionRow(.confirmVoice, "Предпросмотр голосовых")
                    OptionRow(.confirmVideo, "Предпросмотр кружков")
                }
                Section {
                    OptionRow(.saveHistory, "Журнал текста") { enabled in
                        if !enabled { journal.clear() }
                    }
                    NavigationLink("Параметры Ayu") { ExtraAyuSettings(journal: journal) }
                    NavigationLink("Правки и удаления") { JournalScreen(journal: journal) }
                    OptionRow(.filterZalgo, "Скрывать текст Zalgo")
                    TextEditor(text: $rules).frame(minHeight: 75)
                    Button("Показать скрытые вручную сообщения") { journal.revealAll() }
                } header: { Text("История и фильтры") } footer: {
                    Text("Журнал хранится в памяти до выхода из аккаунта или перезапуска. До 300 сообщений и пяти версий. В поле выше укажите фразы по одной на строку. До 64 фраз по 120 символов. Совпадения скрываются во входящих сообщениях внутри чата.")
                }
                Section {
                    OptionRow(.streamer, "Скрыть имена и превью в списке")
                    OptionRow(.hideBadges, "Скрыть счётчики в списке")
                    OptionRow(.hideStories, "Скрыть ленту историй")
                    OptionRow(.noFastShare, "Скрыть быструю пересылку")
                    OptionRow(.noReactions, "Убрать реакции из меню")
                    OptionRow(.hideGreeting, "Без приветственного стикера")
                    OptionRow(.peerId, "Peer ID в карточке сообщения")
                    OptionRow(.noStatus, "Скрыть Premium и эмодзи-статусы")
                    OptionRow(.squareAvatars, "Скруглённые квадраты в списке")
                    OptionRow(.seconds, "Секунды в сообщениях")
                } header: { Text("Интерфейс") } footer: {
                    Text("Маскировка не скрывает аватары, открытые чаты, поиск или системные уведомления. Для обновления уже показанных элементов перезапустите клиент.")
                }
                Section("Сообщения") {
                    OptionRow(.mono, "Моноширинный шрифт")
                    OptionRow(.uniformRadius, "Одинаковые углы пузырей")
                    OptionRow(.noTails, "Убрать хвостики")
                    Stepper(radius == 0 ? "Радиус по умолчанию" : "Радиус пузырей  \(radius)", value: $radius, in: 0...20)
                }
            }
            .navigationTitle("Femme Soule и Ayu")
            .toolbar { Button("Готово") { dismiss() } }
        }.navigationViewStyle(.stack)
    }
}

private struct AccountPrivacySettings: View {
    let account: Int64

    var body: some View {
        Form {
            Section {
                OptionRow(.ghost, "Режим призрака", account: account)
                OptionRow(.noReads, "Не отмечать чат прочитанным", account: account)
                OptionRow(.noStoriesRead, "Не отмечать просмотр историй", account: account)
                OptionRow(.noOnline, "Не объявлять статус онлайн", account: account)
                OptionRow(.noTyping, "Скрыть набор текста и запись", account: account)
                OptionRow(.noUpload, "Скрыть прогресс отправки", account: account)
            } footer: {
                Text("Эти настройки действуют только для текущего аккаунта. Общие ограничения и режим призрака продолжают действовать, даже если здесь выключить отдельный пункт.")
            }
            Section("Тихая отправка") {
                OptionRow(.silent, "Всегда без звука", account: account)
                OptionRow(.silentGhost, "Без звука в режиме призрака", account: account)
            }
        }
        .navigationTitle("Этот аккаунт")
    }
}

private struct OptionRow: View {
    @AppStorage private var enabled: Bool
    let label: String
    let changed: (Bool) -> Void
    init(_ flag: AyuFlag, _ label: String, account: Int64? = nil, changed: @escaping (Bool) -> Void = { _ in }) {
        _enabled = AppStorage(wrappedValue: false, account.map { flag.accountKey($0) } ?? flag.key)
        self.label = label
        self.changed = changed
    }

    var body: some View {
        Toggle(label, isOn: $enabled).onChange(of: enabled) { value in
            changed(value)
            NotificationCenter.default.post(name: AyuFlag.changed, object: nil)
        }
    }
}

private struct ExtraAyuSettings: View {
    let journal: AyuJournal
    @AppStorage(AyuFlag.editedLabelKey) private var edited = "Изменено"
    @AppStorage(AyuFlag.deletedLabelKey) private var deleted = "Удалено"
    var body: some View {
        Form {
            Section {
                OptionRow(.skipEdits, "Пропускать правки") { _ in journal.clear() }
                OptionRow(.skipDeletes, "Пропускать удаления") { _ in journal.clear() }
                OptionRow(.saveBots, "Запоминать сообщения ботов") { _ in journal.clear() }
                OptionRow(.fadeDeleted, "Приглушать удалённые записи")
                TextField("Метка правки", text: $edited)
                TextField("Метка удаления", text: $deleted)
            } header: { Text("Журнал") } footer: {
                Text("Смена первых трёх опций очищает записи текущего аккаунта. Метки меняются только в журнале.")
            }
            Section("Фильтры") {
                OptionRow(.pauseFilters, "Приостановить фильтры")
                OptionRow(.skipDirectFilter, "Не фильтровать личные чаты")
            }
            Section("Скрыть реакции") {
                OptionRow(.noPrivateReactions, "Личные чаты")
                OptionRow(.noGroupReactions, "Группы")
                OptionRow(.noChannelReactions, "Каналы")
            }
            Section("Скрыть в меню сообщения") {
                OptionRow(.noViewReports, "Панель просмотров и прочтений")
                OptionRow(.hideRepeater, "Повтор в черновике")
                OptionRow(.hideHider, "Скрытие сообщения")
                OptionRow(.hideFilterAction, "Добавление в фильтр")
                OptionRow(.hideDetails, "Номер и дата")
                OptionRow(.hideCard, "Копирование карточки")
            }
            Section("Оформление") {
                OptionRow(.forwardCount, "Счётчик пересылок рядом со временем")
                OptionRow(.cardNoHeader, "Карточка без заголовка")
                OptionRow(.cardNoBackground, "Прозрачный фон карточки")
                OptionRow(.cardDate, "Дата сообщения на карточке")
            }
        }.navigationTitle("Параметры Ayu")
    }
}

private struct JournalScreen: View {
    @AppStorage(AyuFlag.editedLabelKey) private var edited = "Изменено"
    @AppStorage(AyuFlag.deletedLabelKey) private var deleted = "Удалено"
    let journal: AyuJournal
    @State private var records: [AyuJournal.Record] = []
    @State private var confirming = false
    var body: some View {
        List {
            if records.isEmpty { Text("Здесь появятся изменения после включения журнала.").foregroundColor(.secondary) }
            ForEach(records, id: \.key) { record in
                Section {
                    ForEach(record.versions.indices, id: \.self) { i in
                        Text(record.versions[i]).textSelection(.enabled).opacity(record.deleted && AyuFlag.fadeDeleted.enabled ? 0.6 : 1)
                    }
                } header: {
                    Text("\(record.deleted ? String(deleted.prefix(28)) : String(edited.prefix(28))) · \(String(record.key.peer)) / \(String(record.key.id))")
                }
            }
        }
        .onAppear { records = journal.history() }
        .navigationTitle("Журнал")
        .toolbar {
            Button("Очистить") { confirming = true }
        }
        .confirmationDialog("Удалить все версии?", isPresented: $confirming) {
            Button("Очистить журнал", role: .destructive) { journal.clear(); records.removeAll() }
        }
    }
}
