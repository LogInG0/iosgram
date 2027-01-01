import SwiftUI
import TelegramCore
import UIKit

/// Only a single eligible message can be offered to the assistant.
public struct AyuSource {
    let key: AyuJournal.Key
    let text: String
    let timestamp: Int32
    let account: Int64?
    public init(key: AyuJournal.Key, text: String, timestamp: Int32, account: Int64? = nil) {
        self.account = account
        self.key = key
        self.text = text
        self.timestamp = timestamp
    }
}

public enum AyuPanel {
    public static func make(journal: AyuJournal, source: AyuSource? = nil, appendDraft: ((String) -> Void)? = nil) -> UIViewController {
        UIHostingController(rootView: AssistantScreen(journal: journal, source: source, appendDraft: appendDraft))
    }
}

private struct AssistantScreen: View {
    let journal: AyuJournal
    let source: AyuSource?
    let appendDraft: ((String) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @StateObject private var model = LocalModel()
    @StateObject private var clips = LocalClips()
    @StateObject private var microphone = AssistantMicrophone()
    @State private var dictated = false
    @State private var expanded = false
    @StateObject private var voice = AssistantVoice()
    @State private var draft = ""
    @State private var history: [AssistantTurn] = []
    @State private var problem: String?
    @State private var pending: Task<Void, Never>?
    @State private var cloud = false
    @State private var apiKey = ""
    @State private var autoRead = false
    @State private var settings = false
    @State private var hidden = false
    @State private var chatPrivate = false
    @FocusState private var typing: Bool
    private let accent = Color(red: 0.98, green: 0.64, blue: 0.77)

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 16) {
                Button { cancel(); voice.stop(); dismiss() } label: { Image(systemName: "xmark.circle.fill") }.accessibilityLabel("Закрыть")
                VStack(alignment: .leading) {
                    Text("Femme Soule").bold()
                    Text(cloud ? "OpenAI · GPT-4.1 mini" : "На устройстве · Apple Intelligence")
                        .foregroundColor(accent).font(.caption2)
                }
                Spacer()
                Button { clear() } label: { Image(systemName: "trash") }.accessibilityLabel("Очистить диалог")
                Button { typing = false; voice.stop(); settings = true } label: {
                    Image(systemName: "slider.horizontal.3")
                }.accessibilityLabel("Настройки Ayu и ИИ")
            }.font(.title3).padding(.horizontal).padding(.top, 14)
            GeometryReader { geo in
                VStack(spacing: 6) {
                    if let scene = model.scene, !settings {
                        ModelView(scene: scene, speaking: voice.speaking, waiting: pending != nil, word: voice.word)
                            .id(ObjectIdentifier(scene))
                            .frame(maxWidth: .infinity)
                            .frame(height: max(0, geo.size.height * (typing ? 0.3 : (expanded || microphone.recording ? 0.72 : 0.5))))
                            .background(LinearGradient(colors: [Color.pink.opacity(0.13), Color.purple.opacity(0.18)], startPoint: .top, endPoint: .bottom))
                            .clipShape(RoundedRectangle(cornerRadius: 22))
                            .accessibilityLabel("Локальная модель")
                            .overlay(alignment: .topTrailing) {
                                Button {
                                    typing = false
                                    expanded.toggle()
                                } label: {
                                    Image(systemName: expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                                        .frame(width: 44, height: 44)
                                }.accessibilityLabel(expanded ? "Уменьшить сцену" : "Увеличить сцену")
                            }
                    } else if !clips.urls.isEmpty && !settings {
                        AssistantAvatar(clips: clips, state: voice.speaking ? .talking : pending == nil ? .idle : .thinking)
                            .frame(height: min(320, geo.size.height * (typing ? 0.27 : 0.44)))
                            .clipShape(RoundedRectangle(cornerRadius: 22))
                            .accessibilityLabel("Локальная анимация")
                    }
                    if geo.size.height > 260, model.scene == nil, clips.urls.isEmpty, let portrait = UIImage(named: "AyuAssistantPortrait") {
                        Image(uiImage: portrait).resizable().scaledToFit()
                            .frame(maxWidth: .infinity)
                            .frame(height: min(292, geo.size.height * (typing ? 0.23 : 0.41)))
                            .background(LinearGradient(colors: [Color.pink.opacity(0.16), Color.purple.opacity(0.14)], startPoint: .top, endPoint: .bottom))
                            .clipShape(RoundedRectangle(cornerRadius: 22))
                            .accessibilityLabel("Femme Soule")
                    }
                    Text("Фанатская работа по Drunken Goddess Reflux").font(.caption2).foregroundColor(.secondary)
                    conversation
                }.padding(.horizontal, 12)
            }
            if microphone.busy {
                Text(microphone.recording ? "Слушаю… Останови запись и проверь текст перед отправкой." : "Подключаю микрофон…")
                    .foregroundColor(accent).font(.footnote).padding(.horizontal)
            } else if let problem = microphone.issue ?? problem {
                Text(problem).foregroundColor(.orange).font(.footnote).padding(.horizontal)
            }
            HStack(alignment: .bottom) {
                Button(action: dictate) {
                    Image(systemName: microphone.busy ? "stop.circle.fill" : "mic.fill")
                        .font(.title2).foregroundColor(microphone.busy ? .red : accent)
                        .frame(width: 44, height: 54)
                }
                .accessibilityLabel(microphone.busy ? "Остановить запись" : "Надиктовать вопрос")
                .disabled(pending != nil)
                TextEditor(text: $draft).disabled(pending != nil || microphone.busy).focused($typing).frame(height: typing ? 90 : 54)
                    .padding(3).background(Color(uiColor: .systemBackground)).cornerRadius(14)
                    .overlay(alignment: .topLeading) {
                        if draft.isEmpty {
                            Text("Спроси Femme Soule…").foregroundColor(.secondary).padding(10).allowsHitTesting(false)
                        }
                    }
                Button {
                    if pending != nil { cancel() } else { send() }
                } label: {
                    Image(systemName: pending == nil ? "arrow.up.circle.fill" : "stop.circle.fill")
                        .font(.system(size: 42)).foregroundColor(accent).padding(.bottom, 6)
                }.disabled(microphone.busy).accessibilityLabel(pending == nil ? "Отправить" : "Остановить")
            }.padding(.horizontal).padding(.bottom, 10)
        }
        .background(Color(red: 0.085, green: 0.069, blue: 0.14).ignoresSafeArea())
        .preferredColorScheme(.dark).tint(accent)
        .sheet(isPresented: $settings) {
            AyuSettings(journal: journal, model: model, clips: clips, cloud: $cloud, apiKey: $apiKey, autoRead: $autoRead)
        }
        .onChange(of: draft) { value in
            if value.isEmpty && pending == nil { dictated = false }
        }
        .onChange(of: settings) { visible in
            if visible { microphone.stop(); voice.stop() }
        }
        .onChange(of: cloud) { enabled in
            // Never forward previous conversation turns to a different provider.
            cancel()
            voice.stop()
            history.removeAll()
            problem = nil
            if !enabled { apiKey = "" }
        }
        .onChange(of: scene) { phase in
            if phase != .active { voice.stop(); if microphone.recording { microphone.stop() } }
            if phase == .background { microphone.stop(); cancel() }
        }
        .onAppear {
            if let source, let account = source.account {
                chatPrivate = AyuFlag.privateChat(account: account, peer: source.key.peer)
            }
        }
        .onDisappear { microphone.stop(); cancel(); voice.stop() }
    }

    private var conversation: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let source {
                        sourceTools(source)
                    } else if history.isEmpty {
                        AssistantPrompts(source: "") { draft = $0; typing = true }
                            .disabled(!draft.isEmpty || pending != nil || microphone.busy)
                        Button("Настроить модель и функции Ayu") { settings = true }
                    }
                    ForEach(history.indices, id: \.self) { i in
                        let turn = history[i]
                        VStack(alignment: .leading, spacing: 8) {
                            Text(turn.content).textSelection(.enabled)
                            if turn.role == "assistant" {
                                if let appendDraft {
                                    Button("Добавить в черновик чата") {
                                        appendDraft(turn.content)
                                        dismiss()
                                    }.font(.footnote.bold())
                                }
                                HStack(spacing: 22) {
                                    Button("Копировать") { UIPasteboard.general.string = turn.content }
                                    Button(voice.speaking ? "Стоп" : "Озвучить") {
                                        if voice.speaking { voice.stop() } else { voice.speak(turn.content) }
                                    }
                                }.font(.footnote).disabled(microphone.busy)
                            }
                        }.padding(12)
                        .background(turn.role == "user" ? Color.purple.opacity(0.36) : Color.white.opacity(0.09))
                        .cornerRadius(16)
                        .frame(maxWidth: .infinity, alignment: turn.role == "user" ? .trailing : .leading)
                    }
                    if pending != nil { HStack { ProgressView(); Text("Думаю…") } }
                    Color.clear.frame(height: 1).id("end")
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: history.count) { _ in reader.scrollTo("end", anchor: .bottom) }
        }
    }

    private func sourceTools(_ source: AyuSource) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !AyuFlag.hideDetails.enabled { Text("Сообщение №\(source.key.id) · \(Date(timeIntervalSince1970: Double(source.timestamp)).formatted(date: .numeric, time: .standard))").font(.caption) }
            if AyuFlag.peerId.enabled { Text("Peer ID  \(String(source.key.peer))").font(.caption.monospaced()).textSelection(.enabled) }
            if !source.text.isEmpty {
                Text(source.text).lineLimit(3).foregroundColor(.secondary)
                AssistantPrompts(source: source.text) { draft = $0; typing = true }
                    .disabled(!draft.isEmpty || pending != nil || microphone.busy)
            }
            Menu("Действия с сообщением") {
                if !source.text.isEmpty {
                    if !AyuFlag.hideRepeater.enabled, let appendDraft {
                        Button("Повторить в черновике") {
                            appendDraft(source.text)
                            dismiss()
                        }
                    }
                    Button("Вставить в вопрос") { draft = source.text }.disabled(!draft.isEmpty || pending != nil || microphone.busy)
                    if !AyuFlag.hideCard.enabled { Button("Копировать карточку") { copyCard(source) } }
                    if !AyuFlag.hideFilterAction.enabled {
                    Button("Добавить текст в фильтр") {
                        let old = UserDefaults.standard.string(forKey: AyuFlag.filtersKey) ?? ""
                        let rule = String(source.text.prefix(120)).replacingOccurrences(of: "\n", with: " ")
                        UserDefaults.standard.set(rule + "\n" + old, forKey: AyuFlag.filtersKey)
                    }
                }
                }
                if let account = source.account {
                    Button(chatPrivate ? "Выключить призрака чата" : "Включить призрака чата") {
                        chatPrivate.toggle()
                        UserDefaults.standard.set(chatPrivate, forKey: AyuFlag.chatPrivacyKey(account: account, peer: source.key.peer))
                        NotificationCenter.default.post(name: AyuFlag.changed, object: nil)
                    }
                }
                Button("Копировать ID") { UIPasteboard.general.string = String(source.key.id) }
                if !AyuFlag.hideHider.enabled {
                    Button("Скрыть до перезапуска") { journal.hide(source.key); hidden = true }
                }
            }
            if chatPrivate { Text("В этом чате скрыты чтение, набор, просмотр историй и загрузка. Статус онлайн настраивается отдельно.").font(.caption) }
            if hidden { Text("Скроется при обновлении чата.").font(.caption) }
        }
    }

    private func copyCard(_ source: AyuSource) {
        var lines: [String] = []
        if !AyuFlag.cardNoHeader.enabled { lines.append("iosgram") }
        if AyuFlag.cardDate.enabled { lines.append(Date(timeIntervalSince1970: Double(source.timestamp)).formatted(date: .numeric, time: .shortened)) }
        let text = lines.isEmpty ? source.text : lines.joined(separator: "  ·  ") + "\n\n" + source.text
        let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 21), .foregroundColor: UIColor.white]
        let label = NSAttributedString(string: String(text.prefix(1200)), attributes: attributes)
        let bounds = label.boundingRect(with: CGSize(width: 336, height: 3000), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        let size = CGSize(width: 400, height: ceil(bounds.height) + 64)
        UIPasteboard.general.image = UIGraphicsImageRenderer(size: size).image { renderer in
            UIColor(red: 0.19, green: 0.12, blue: 0.29, alpha: 1).setFill()
            if !AyuFlag.cardNoBackground.enabled { renderer.fill(CGRect(origin: .zero, size: size)) }
            label.draw(in: CGRect(x: 32, y: 32, width: 336, height: size.height - 64))
        }
    }

    private func dictate() {
        if microphone.busy { microphone.stop(); return }
        typing = false
        voice.stop()
        problem = nil
        let prefix = draft.isEmpty || draft.last?.isWhitespace == true ? draft : draft + " "
        microphone.begin { text in
            draft = prefix + text
            dictated = true
        }
    }

    private func clear() {
        microphone.stop()
        dictated = false
        cancel()
        voice.stop()
        history.removeAll()
        draft = ""
        problem = nil
    }

    private func cancel() {
        guard let task = pending else { return }
        task.cancel()
        pending = nil
        if let prompt = history.popLast() { draft = prompt.content }
    }

    private func send() {
        guard !microphone.busy else { return }
        microphone.stop()
        let prompt = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        if cloud && apiKey.isEmpty { settings = true; return }
        voice.stop()
        let previous = history
        let key = cloud ? apiKey : nil
        history.append(AssistantTurn(role: "user", content: prompt))
        problem = nil
        typing = false
        draft = ""
        pending = Task { @MainActor in
            do {
                let answer = try await AssistantClient.answer(history: previous, prompt: prompt, key: key)
                guard !Task.isCancelled else { return }
                history.append(AssistantTurn(role: "assistant", content: answer))
                pending = nil
                if (autoRead || dictated) && !settings && scene == .active { voice.speak(answer) }
                dictated = false
            } catch {
                guard !Task.isCancelled else { return }
                pending = nil
                history.removeLast()
                draft = prompt
                problem = (error as? AssistantError)?.errorDescription ?? "Не удалось ответить. Проверьте подключение, язык модели и длину диалога."
            }
        }
    }
}
