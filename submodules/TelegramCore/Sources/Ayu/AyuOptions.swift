import Foundation

/// Device preferences. Nothing is synced to the server or enabled on first launch.
public enum AyuFlag: String, CaseIterable {
    case ghost, noReads, noStoriesRead, noOnline, noTyping, noUpload, silent
    case hideStories, hideBadges, streamer, seconds, noFastShare, noReactions
    case confirmSticker, confirmGif, confirmVoice, confirmVideo
    case silentGhost, noMic, noViewReports, noPrivateReactions, noGroupReactions, noChannelReactions
    case hideRepeater, hideFilterAction, hideDetails, hideHider, hideCard, forwardCount
    case skipEdits, skipDeletes, saveBots, pauseFilters, skipDirectFilter, fadeDeleted
    case cardDate, cardNoBackground, cardNoHeader, uniformRadius
    case hideAssistant
    case noAttach, noCommands, noEmoji, noTimer, noGift, noScheduled, noStatus, squareAvatars
    case saveHistory, filterZalgo, hideGreeting, noTails, peerId, mono

    public var key: String { "ayu.v1." + rawValue }
    public var enabled: Bool { UserDefaults.standard.bool(forKey: key) }
    public var suppressed: Bool { enabled || AyuFlag.ghost.enabled }
    public static let deletedLabelKey = "ayu.v1.deletedLabel"
    public static let editedLabelKey = "ayu.v1.editedLabel"

    public static func accountGhostKey(_ account: Int64) -> String {
        "ayu.ghost.account.\(account)"
    }

    public static func ghostActive(account: Int64) -> Bool {
        ghost.active(account: account)
    }

    public func accountKey(_ account: Int64) -> String {
        self == .ghost ? Self.accountGhostKey(account) : "ayu.account.\(account).\(rawValue)"
    }

    /// The account can add restrictions, never weaken an enabled global restriction.
    public func active(account: Int64) -> Bool {
        enabled || UserDefaults.standard.bool(forKey: accountKey(account))
    }

    public func suppressed(account: Int64) -> Bool {
        active(account: account) || Self.ghostActive(account: account)
    }

    public static func chatPrivacyKey(account: Int64, peer: Int64) -> String {
        "ayu.private.\(account).\(peer)"
    }

    public static func privateChat(account: Int64, peer: Int64?) -> Bool {
        guard let peer else { return false }
        return UserDefaults.standard.bool(forKey: chatPrivacyKey(account: account, peer: peer))
    }

    public enum ChatOption: String, CaseIterable {
        case silent, skipFilters, excludeJournal
        public func key(account: Int64, peer: Int64) -> String {
            "ayu.chat.\(rawValue).\(account).\(peer)"
        }

        public func enabled(account: Int64, peer: Int64?) -> Bool {
            guard let peer else { return false }
            return UserDefaults.standard.bool(forKey: key(account: account, peer: peer))
        }
    }

    public static func silentSend(account: Int64, peer: Int64?) -> Bool {
        if silent.active(account: account) || ChatOption.silent.enabled(account: account, peer: peer) { return true }
        return silentGhost.active(account: account) && (ghostActive(account: account) || privateChat(account: account, peer: peer))
    }

    public static let filtersKey = "ayu.v1.filters"
    public static let radiusKey = "ayu.v1.radius"
    public static let changed = Notification.Name("ayu.settings.changed")

    public static func filters(_ input: String) -> [String] {
        input.split(whereSeparator: { $0.isNewline }).prefix(64).compactMap {
            let rule = $0.trimmingCharacters(in: .whitespaces)
            return rule.isEmpty ? nil : String(rule.prefix(120))
        }
    }

    /// Avoid hiding ordinary accents or emoji sequences.
    public static func matches(_ text: String, rules: [String], zalgo: Bool) -> Bool {
        if zalgo {
            var marks = 0
            for scalar in text.unicodeScalars {
                marks = scalar.properties.generalCategory == .nonspacingMark ? marks + 1 : 0
                if marks >= 6 { return true }
            }
        }
        return rules.contains { text.localizedCaseInsensitiveContains($0) }
    }
}

/// Ephemeral, per-login journal of eligible cloud text observed in the chat history view.
/// The last version is retained to detect edits. Only confirmed deletions are labelled as such.
public final class AyuJournal {
    public struct Key: Hashable {
        public let peer: Int64
        public let id: Int32
        public let global: Bool
        public init(peer: Int64, id: Int32, global: Bool) {
            self.peer = peer
            self.id = id
            self.global = global
        }
    }

    public struct Record {
        public let key: Key
        public fileprivate(set) var versions: [String]
        public fileprivate(set) var deleted: Bool
        public fileprivate(set) var date: Date
    }

    private let lock = NSLock()
    private var records: [Key: Record] = [:]
    private var hidden = Set<Key>()
    private let capacity = 300

    private var settingsObserver: NSObjectProtocol?

    public let account: Int64?

    public init(account: Int64? = nil) {
        self.account = account
        settingsObserver = NotificationCenter.default.addObserver(forName: AyuFlag.changed, object: nil, queue: nil) { [weak self] _ in
            if !AyuFlag.saveHistory.enabled { self?.clear() }
        }
    }

    deinit {
        if let settingsObserver { NotificationCenter.default.removeObserver(settingsObserver) }
    }

    public func observe(_ key: Key, text: String) {
        lock.lock()
        defer { lock.unlock() }
        guard AyuFlag.saveHistory.enabled, !text.isEmpty else { return }
        if let account, AyuFlag.ChatOption.excludeJournal.enabled(account: account, peer: key.peer) { return }
        guard text.utf8.count <= 16384 else {
            records.removeValue(forKey: key)
            return
        }
        let value = String(text.prefix(4096))
        if var previous = records[key] {
            guard !previous.deleted, previous.versions.last != value else { return }
            previous.versions = AyuFlag.skipEdits.enabled ? [value] : Array(previous.versions.suffix(4)) + [value]
            previous.date = Date()
            records[key] = previous
        } else {
            if records.count >= capacity, let oldest = records.min(by: { $0.value.date < $1.value.date }) {
                records.removeValue(forKey: oldest.key)
            }
            records[key] = Record(key: key, versions: [value], deleted: false, date: Date())
        }
    }

    public func excludeChat(_ peer: Int64, excluded: Bool) {
        guard let account else { return }
        lock.lock()
        defer { lock.unlock() }
        UserDefaults.standard.set(excluded, forKey: AyuFlag.ChatOption.excludeJournal.key(account: account, peer: peer))
        if excluded { records = records.filter { $0.key.peer != peer } }
    }

    public func forget(_ key: Key) {
        lock.lock()
        records.removeValue(forKey: key)
        lock.unlock()
    }

    public func delete(global: Set<Int32>, local: Set<Key>) {
        lock.lock()
        defer { lock.unlock() }
        for key in Array(records.keys) where local.contains(key) || (key.global && global.contains(key.id)) {
            if AyuFlag.skipDeletes.enabled {
                records.removeValue(forKey: key)
                continue
            }
            records[key]?.deleted = true
            records[key]?.date = Date()
        }
    }

    public func history() -> [Record] {
        lock.lock()
        defer { lock.unlock() }
        let edits = !AyuFlag.skipEdits.enabled
        let deletes = !AyuFlag.skipDeletes.enabled
        return records.values.filter { $0.deleted ? deletes : (edits && $0.versions.count > 1) }.map { record in
            var value = record
            if !edits { value.versions = Array(record.versions.suffix(1)) }
            return value
        }.sorted { $0.date > $1.date }
    }

    public func clear() {
        lock.lock()
        records.removeAll()
        lock.unlock()
    }

    public func hide(_ key: Key) {
        lock.lock()
        hidden.insert(key)
        lock.unlock()
    }

    public func isHidden(_ key: Key) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return hidden.contains(key)
    }

    public func revealAll() {
        lock.lock()
        hidden.removeAll()
        lock.unlock()
    }
}
