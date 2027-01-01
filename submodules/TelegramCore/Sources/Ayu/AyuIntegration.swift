import Foundation
import Postbox
import SwiftSignalKit

public extension AyuFlag {
    /// Re-evaluate the live read and presence gates when settings change.
    static var changes: Signal<Void, NoError> {
        return Signal { subscriber in
            let token = NotificationCenter.default.addObserver(forName: changed, object: nil, queue: nil) { _ in
                subscriber.putNext(())
            }
            subscriber.putNext(())
            return ActionDisposable { NotificationCenter.default.removeObserver(token) }
        }
    }
}

public extension AyuJournal.Key {
    init(_ message: MessageId) {
        self.init(peer: message.peerId.toInt64(), id: message.id, global: message.peerId.namespace != Namespaces.Peer.CloudChannel)
    }
}

public extension AyuJournal {
    func trackDeletions(_ manager: AccountStateManager) -> Disposable {
        return manager.deletedMessages.start(next: { [weak self] ids in
            guard AyuFlag.saveHistory.enabled else { return }
            var global = Set<Int32>()
            var local = Set<Key>()
            for id in ids {
                switch id {
                case let .global(value): global.insert(value)
                case let .messageId(value): local.insert(Key(value))
                }
            }
            self?.delete(global: global, local: local)
        })
    }
}

public extension Message {
    /// Fail closed for media and chats with special sharing or expiry rules.
    var ayuAllowsTextTools: Bool {
        guard id.namespace == Namespaces.Message.Cloud, id.peerId.namespace != Namespaces.Peer.SecretChat,
              let peer = peers[id.peerId], !peer.isCopyProtectionEnabled,
              !isCopyProtected(), !containsSecretMedia, !isEphemeral else { return false }
        if attributes.contains(where: {
            $0 is AutoremoveTimeoutMessageAttribute || $0 is AutoclearTimeoutMessageAttribute || $0 is RestrictedContentMessageAttribute
        }) { return false }
        return !media.contains(where: {
            $0 is TelegramMediaExpiredContent || $0 is TelegramMediaAction || $0 is TelegramMediaPaidContent ||
            $0 is TelegramMediaInvoice || $0 is TelegramMediaStory
        })
    }
}
