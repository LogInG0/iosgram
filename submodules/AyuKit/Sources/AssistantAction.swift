import Foundation
#if canImport(TelegramCore)
import TelegramCore
#endif

/// Local commands are accepted only from the editable input, never from an AI answer.
public enum AssistantAction: Equatable {
    case settings, editProfile, chats, contacts, search, compose, appIcon, birthday, photos
    case accountGhost(Bool)
    case saved, camera, searchFor(String), section(String)
    case firstName(String), lastName(String), about(String)
    case option(String, Bool)

    public static let destinations: [String: String] = [
        "устройства": "devices", "сеансы": "devices", "звонки": "calls", "папки": "folders",
        "уведомления": "notifications", "уведомления групп": "notifications/groups",
        "уведомления каналов": "notifications/channels", "уведомления чатов": "notifications/private-chats",
        "конфиденциальность": "privacy", "приватность": "privacy", "черный список": "privacy/blocked",
        "заблокированных": "privacy/blocked", "видимость номера": "privacy/phone-number",
        "видимость онлайн": "privacy/last-seen", "автоудаление": "privacy/auto-delete",
        "оформление": "appearance", "темы": "appearance/themes", "обои": "appearance/wallpapers",
        "стикеры": "appearance/stickers-and-emoji", "размер текста": "appearance/text-size",
        "язык": "language", "хранилище": "data/storage", "память": "data/storage",
        "прокси": "data/proxy", "трафик": "data/usage", "данные и память": "data",
        "энергосбережение": "power-saving", "имя пользователя": "edit/username",
        "цвет профиля": "profile-color", "мои подарки": "my-profile/gifts", "qr-код": "qr-code"
    ]

    public static let options: [String: (AyuFlag, Bool)] = [
        "режим призрака": (.ghost, false), "призрака": (.ghost, false),
        "режим стримера": (.streamer, false), "тихую отправку": (.silent, false),
        "секунды": (.seconds, false), "счетчики": (.hideBadges, true), "истории": (.hideStories, true),
        "хвостики": (.noTails, true), "быструю пересылку": (.noFastShare, true),
        "реакции в группах": (.noGroupReactions, true), "реакции в каналах": (.noChannelReactions, true),
        "реакции в личке": (.noPrivateReactions, true), "моноширинный шрифт": (.mono, false),
        "скрытие набора": (.noTyping, false), "скрытие прочтения": (.noReads, false),
        "скрытие онлайна": (.noOnline, false), "скрытие загрузки": (.noUpload, false),
        "скрытие просмотров историй": (.noStoriesRead, false), "фильтры": (.pauseFilters, true),
        "фильтр zalgo": (.filterZalgo, false), "фильтры в личке": (.skipDirectFilter, true),
        "журнал текста": (.saveHistory, false), "квадратные аватары": (.squareAvatars, false),
        "одинаковые углы": (.uniformRadius, false), "счетчик пересылок": (.forwardCount, false),
        "статусы premium": (.noStatus, true), "команды ботов": (.noCommands, true),
        "кнопку вложений": (.noAttach, true), "кнопку микрофона": (.noMic, true),
        "кнопку подарков": (.noGift, true), "кнопку эмодзи": (.noEmoji, true),
        "подтверждение стикеров": (.confirmSticker, false), "подтверждение gif": (.confirmGif, false),
        "предпросмотр голосовых": (.confirmVoice, false), "предпросмотр кружков": (.confirmVideo, false),
        "реакции в меню": (.noReactions, true), "приветственный стикер": (.hideGreeting, true)
    ]

    public static func parse(_ text: String) -> AssistantAction? {
        var clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for lead in ["фам, ", "фам ", "фем, ", "femme soule, ", "пожалуйста, ", "пожалуйста "] {
            if clean.lowercased().hasPrefix(lead) {
                clean = String(clean.dropFirst(lead.count)).trimmingCharacters(in: .whitespaces)
            }
        }
        guard !clean.contains(where: { $0.isNewline }), clean.utf8.count < 1024 else { return nil }
        let lower = clean.lowercased().replacingOccurrences(of: "ё", with: "е")
        let key = lower.trimmingCharacters(in: CharacterSet(charactersIn: ".! "))
        for prefix in ["открой ", "покажи ", "открой настройки ", "перейди в "] where key.hasPrefix(prefix) {
            if let id = destinations[String(key.dropFirst(prefix.count))] { return .section(id) }
        }
        for prefix in ["найди в тг ", "найди в телеграм ", "найди в чатах ", "поиск "] where lower.hasPrefix(prefix) {
            let query = clean.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
            if !query.isEmpty { return .searchFor(query) }
        }
        switch key {
        case "включи призрака для этого аккаунта", "включи призрака здесь": return .accountGhost(true)
        case "выключи призрака для этого аккаунта", "выключи призрака здесь": return .accountGhost(false)
        case "избранное", "открой избранное", "открой сохраненные сообщения": return .saved
        case "открой камеру": return .camera
        case "настройки", "открой настройки", "открой настройки тг", "открой настройки телеграм", "открыть настройки", "перейди в настройки", "/settings": return .settings
        case "профиль", "редактировать профиль", "измени профиль", "изменить профиль", "открой профиль", "открой мой профиль", "измени мой профиль", "/profile": return .editProfile
        case "чаты", "открой чаты", "открой список чатов", "перейди в чаты", "/chats": return .chats
        case "контакты", "открой контакты", "/contacts": return .contacts
        case "поиск", "открой поиск", "/search": return .search
        case "новое сообщение", "создай чат", "открой новый чат": return .compose
        case "иконка", "смени иконку", "открой иконки": return .appIcon
        case "день рождения", "измени день рождения", "открой день рождения": return .birthday
        case "покажи мои аватарки", "открой фото профиля": return .photos
        default: break
        }
        let fields: [(String, (String) -> AssistantAction)] = [
            ("имя", Self.firstName), ("фамилию", Self.lastName), ("описание", Self.about), ("био", Self.about)
        ]
        for (field, make) in fields {
            for verb in ["измени", "поменяй", "смени", "поставь"] {
                for glue in [" на ", ": "] {
                    let prefix = verb + " " + field + glue
                    if lower.hasPrefix(prefix) {
                        let value = clean.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
                        return make(value)
                    }
                }
            }
        }
        for title in options.keys {
            if key == "включи " + title { return .option(title, true) }
            if key == "выключи " + title || key == "отключи " + title { return .option(title, false) }
        }
        return nil
    }

    var confirmation: String? {
        switch self {
        case let .firstName(value): return "Изменить имя профиля на «\(value)»?"
        case let .lastName(value): return "Изменить фамилию на «\(value)»?"
        case let .about(value): return "Изменить описание профиля на «\(value)»?"
        case let .accountGhost(enabled): return (enabled ? "Включить" : "Выключить") + " режим призрака для текущего аккаунта?"
        case .option("журнал текста", false): return "Отключить журнал и очистить сохранённый текст всех аккаунтов на этом устройстве?"
        case .option("журнал текста", true): return "Запоминать доступный текст до 300 сообщений каждого аккаунта в памяти до перезапуска?"
        case let .option(title, enabled): return (enabled ? "Включить " : "Выключить ") + title + " для всех аккаунтов на устройстве?"
        default: return nil
        }
    }
}
