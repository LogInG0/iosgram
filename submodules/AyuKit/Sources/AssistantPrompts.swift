import SwiftUI

/// The same suggestions work with a selected message or with text the user enters next.
struct AssistantPrompts: View {
    let source: String
    let choose: (String) -> Void
    var body: some View {
        Group {
            action("Ответить", "Предложи ответ на сообщение")
            action("Сократить", "Сократи текст")
            action("Перевести", "Переведи на русский")
            action("Объяснить", "Объясни простыми словами")
        }
    }

    private func action(_ label: String, _ command: String) -> some View {
        Button(label) {
            choose(command + "\n" + (source.isEmpty ? "" : "«" + source + "»"))
        }
    }
}
