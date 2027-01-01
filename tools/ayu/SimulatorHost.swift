import SwiftUI
import TelegramCore
import UIKit

@main
struct SimulatorHost: App {
    var body: some Scene {
        WindowGroup {
            if CommandLine.arguments.contains("--settings") {
                AyuSettings(journal: AyuJournal(), model: LocalModel(), clips: LocalClips(),
                            cloud: .constant(false), apiKey: .constant(""), autoRead: .constant(false))
            } else {
                HostView().ignoresSafeArea()
            }
        }
    }
}

struct HostView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        let message = AyuSource(key: .init(peer: 5, id: 21, global: true),
                                text: "Встречаемся в пятницу? Уточни, пожалуйста, во сколько.",
                                timestamp: 1778429980)
        return AyuPanel.make(journal: AyuJournal(), source: CommandLine.arguments.contains("--message") ? message : nil)
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}
