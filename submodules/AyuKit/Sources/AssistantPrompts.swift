import SwiftUI

/// The same suggestions work with a selected message or with text the user enters next.
struct AssistantPrompts: View {
    let source: String
    let choose: (String) -> Void
    private let accent = Color(red: 0.96, green: 0.61, blue: 0.78)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if source.isEmpty {
                Text("Чем помочь?").font(.title2).bold().foregroundColor(.white)
                Text("Выбери действие и добавь текст. Я не вижу другие чаты.")
                    .font(.subheadline)
                    .foregroundColor(Color(red: 0.78, green: 0.74, blue: 0.84))
            }
            HStack(spacing: 8) {
                action("Ответить", "Предложи ответ на сообщение")
                action("Сократить", "Сократи текст")
            }
            HStack(spacing: 8) {
                action("Перевести", "Переведи на русский")
                action("Объяснить", "Объясни простыми словами")
            }
        }
    }

    private func action(_ label: String, _ command: String) -> some View {
        Button(action: {
            choose(command + "\n" + (source.isEmpty ? "" : "«" + source + "»"))
        }) {
            Text(label)
                .font(.subheadline)
                .foregroundColor(accent)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color(red: 0.20, green: 0.15, blue: 0.26))
                .cornerRadius(14)
        }
    }
}
