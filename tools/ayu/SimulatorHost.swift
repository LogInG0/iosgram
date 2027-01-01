import SwiftUI
import TelegramCore
import UIKit

@main
struct SimulatorHost: App {
    // Exercise the same account-scoped controls as the app, with no Telegram account.
    private let journal = AyuJournal(account: 101)
    @StateObject private var model = LocalModel()
    @State private var cloud = false
    @State private var apiKey = ""
    @State private var autoRead = false

    var body: some Scene {
        WindowGroup {
            if CommandLine.arguments.contains("--settings") {
                AyuSettings(journal: journal, model: model,
                            cloud: $cloud, apiKey: $apiKey, autoRead: $autoRead)
            } else {
                HostView(journal: journal).ignoresSafeArea()
            }
        }
    }
}

struct HostView: UIViewControllerRepresentable {
    let journal: AyuJournal

    func makeUIViewController(context: Context) -> UIViewController {
        let message = AyuSource(key: .init(peer: 5, id: 21, global: true),
                                text: "Встречаемся в пятницу? Уточни, пожалуйста, во сколько.",
                                timestamp: 1778429980, account: journal.account)
        let parent = UIViewController()
        parent.view.backgroundColor = .systemBackground
        let host = AyuPanel.make(journal: journal, source: CommandLine.arguments.contains("--message") ? message : nil)
        AyuPanel.attach(host, to: parent)
        return parent
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}
