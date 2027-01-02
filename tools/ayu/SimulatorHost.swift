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

    init() {
        for bottle in [true, false] {
            guard let prop = ArmRig.loadVessel(bottle: bottle) else { fatalError("Missing or unreadable USDZ prop") }
            let bounds = prop.boundingBox
            let lip = prop.position.y + bounds.1.y * prop.scale.y
            precondition(abs(lip - (bottle ? 0.112 : 0.027)) < 0.0001)
        }
    }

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
        let parent = UIHostingController(rootView: BackgroundList().ignoresSafeArea(.keyboard))
        parent.view.backgroundColor = .systemBackground
        let host = AyuPanel.make(journal: journal, source: CommandLine.arguments.contains("--message") ? message : nil)
        AyuPanel.attach(host, to: parent)
        return parent
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

// Test-only background. A full-screen opaque panel would hide these rows.
// No Telegram messages, account credentials or private model assets are used here.
private struct BackgroundList: View {
    private let names = ["Избранное", "Команда", "Поездка", "Книжный клуб", "Музыка", "Проекты", "Заметки", "Встречи", "Семья", "Спорт", "Друзья", "Фотографии"]
    private let icons = ["bookmark.fill", "person.3.fill", "airplane", "book.fill", "headphones", "folder.fill", "pencil", "calendar", "house.fill", "figure.walk", "person.2", "photo"]
    var body: some View {
        NavigationView {
            List(names.indices, id: \.self) { i in
                HStack(spacing: 12) {
                    Image(systemName: icons[i]).font(.title2).foregroundColor(.white)
                        .frame(width: 48, height: 48).background(Color.accentColor, in: Circle())
                    VStack(alignment: .leading, spacing: 4) {
                        Text(names[i]).font(.headline)
                        Text(i == 1 ? "Встречаемся в пятницу?" : "Тестовый пример").font(.subheadline).foregroundColor(.secondary)
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("Чаты · Тест")
            .navigationBarTitleDisplayMode(.inline)
        }.navigationViewStyle(.stack)
    }
}
