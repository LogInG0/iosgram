import SwiftUI

/// The same suggestions work with a selected message or with text the user enters next.
struct AssistantPrompts: View {
    let source: String
    let choose: (String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if source.isEmpty {
                Text("Чем помочь?").font(.title2).bold()
                Text("Выбери действие и добавь текст. Я не вижу другие чаты.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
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
                .frame(maxWidth: .infinity)
        }.buttonStyle(.bordered).controlSize(.large)
    }
}
