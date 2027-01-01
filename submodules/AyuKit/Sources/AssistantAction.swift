import Foundation

/// Local commands are accepted only from the editable input, never from an AI answer.
public enum AssistantAction: Equatable {
    case settings, editProfile, chats, contacts, search, compose, appIcon, birthday, photos
    case firstName(String), lastName(String), about(String)
    case option(String, Bool)

    public static func parse(_ text: String) -> AssistantAction? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.contains(where: { $0.isNewline }), clean.utf8.count < 1024 else { return nil }
        let lower = clean.lowercased().replacingOccurrences(of: "ё", with: "е")
        let key = lower.trimmingCharacters(in: CharacterSet(charactersIn: ".! "))
        switch key {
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
        for title in ["режим призрака", "призрака", "режим стримера", "тихую отправку", "секунды", "счетчики", "истории", "хвостики", "быструю пересылку", "реакции в группах", "реакции в каналах", "реакции в личке", "моноширинный шрифт"] {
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
        case let .option(title, enabled): return (enabled ? "Включить " : "Выключить ") + title + " для всех аккаунтов на устройстве?"
        default: return nil
        }
    }
}
