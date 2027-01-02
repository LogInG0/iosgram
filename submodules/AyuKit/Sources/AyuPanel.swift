import SwiftUI
#if canImport(Translation)
import Translation
#endif
import UniformTypeIdentifiers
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
    public typealias Perform = (AssistantAction, @escaping (String?) -> Void) -> Void
    public typealias Target = (AssistantAction) -> CGPoint?
    public typealias Launcher = (AyuSource?, ((String) -> Void)?) -> Void
    private static let launchers = NSMapTable<AyuJournal, LaunchBox>(keyOptions: [.weakMemory, .objectPointerPersonality], valueOptions: .strongMemory)
    private final class LaunchBox {
        let launch: Launcher
        init(_ launch: @escaping Launcher) { self.launch = launch }
    }

    public static func register(journal: AyuJournal, launch: @escaping Launcher) {
        launchers.setObject(LaunchBox(launch), forKey: journal)
    }

    public static func open(journal: AyuJournal, source: AyuSource? = nil, appendDraft: ((String) -> Void)? = nil) {
        launchers.object(forKey: journal)?.launch(source, appendDraft)
    }

    @MainActor public static func attach(_ host: UIViewController, to parent: UIViewController) {
        parent.addChild(host)
        let overlay = host.view!
        overlay.translatesAutoresizingMaskIntoConstraints = false
        parent.view.addSubview(overlay)
        // The avatar uses the entire Telegram surface. Only the foreground input follows the keyboard.
        NSLayoutConstraint.activate([
            overlay.leadingAnchor.constraint(equalTo: parent.view.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: parent.view.trailingAnchor),
            overlay.topAnchor.constraint(equalTo: parent.view.topAnchor),
            overlay.bottomAnchor.constraint(equalTo: parent.view.bottomAnchor)
        ])
        host.didMove(toParent: parent)
    }

    public static func make(journal: AyuJournal, source: AyuSource? = nil, appendDraft: ((String) -> Void)? = nil,
                            close: @escaping () -> Void = {}, target: @escaping Target = { _ in nil },
                            perform: Perform? = nil) -> UIViewController {
        let controller = UIHostingController(rootView: AssistantScreen(journal: journal, source: source, appendDraft: appendDraft,
                                                                       dismiss: close, target: target, perform: perform))
        controller.view.backgroundColor = .clear
        return controller
    }
}

private struct AssistantScreen: View {
    let journal: AyuJournal
    let source: AyuSource?
    let appendDraft: ((String) -> Void)?
    let dismiss: () -> Void
    let target: AyuPanel.Target
    let perform: AyuPanel.Perform?
    @State private var confirmation: AssistantAction?
    @State private var commandTask: Task<Void, Never>?
    @State private var acting = false
    @State private var executing = false
    @State private var point: CGPoint?
    @State private var status: String?
    @Environment(\.scenePhase) private var scene
    @StateObject private var model = LocalModel()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var choosingFile = false
    @State private var appeared = false
    @AppStorage("iosgram.femme.idle") private var idleEnabled = true
    @State private var cue: TableReaction?
    @State private var cueID = 0
    @State private var reaction = 0
    @StateObject private var microphone = AssistantMicrophone()
    @State private var dictated = false
    @State private var expanded = false
    @StateObject private var voice = AssistantVoice()
    @State private var draft = ""
    // Private context for follow-up questions. The overlay never displays a transcript.
    @State private var history: [AssistantTurn] = []
    @State private var problem: String?
    @State private var pending: Task<Void, Never>?
    @State private var cloud = false
    @State private var apiKey = ""
    @State private var autoRead = false
    @State private var settings = false
    @State private var hidden = false
    @State private var chatPrivate = false
    @State private var translating = false
    @FocusState private var typing: Bool
    private var actions: some View {
        Menu {
            Button { typing = false; settings = true } label: { Label("Настройки Ayu и ИИ", systemImage: "slider.horizontal.3") }
            Button { typing = false; choosingFile = true } label: { Label("Открыть модель USDZ", systemImage: "cube") }
            if model.scene != nil {
                Button { typing = false; expanded.toggle() } label: {
                    Label(expanded ? "В полный рост" : "По пояс", systemImage: "person")
                }
            }
            if model.supportsTable && !reduceMotion {
                Menu("Реакции Фам") {
                    Toggle("Сценки в ожидании", isOn: $idleEnabled)
                    ForEach([TableReaction.pour] + TableReaction.allCases.filter { $0 != .pour }, id: \.self) { action in
                        Button(action.rawValue) {
                            typing = false
                            cue = action
                            cueID += 1
                        }.disabled(!draft.isEmpty || microphone.busy || pending != nil || voice.speaking)
                    }
                }
            }
            Menu("Команды Telegram") {
                ForEach(["Открой настройки", "Открой мой профиль", "Открой избранное", "Открой уведомления", "Открой оформление", "Открой хранилище", "Включи призрака здесь"], id: \.self) { title in
                    Button(title) { draft = title; typing = true }
                }
            }.disabled(!draft.isEmpty || microphone.busy || pending != nil)
            if voice.speaking { Button("Остановить речь") { voice.stop() } }
            if let source {
                sourceTools(source)
            }
            if let answer = latestAnswer {
                Menu("Последний ответ") {
                    Button("Копировать") { UIPasteboard.general.string = answer }
                    Button(voice.speaking ? "Остановить речь" : "Озвучить") {
                        if voice.speaking { voice.stop() } else { voice.speak(answer) }
                    }.disabled(microphone.busy)
                    if let appendDraft {
                        Button("Добавить в черновик") { appendDraft(answer); close() }
                    }
                }
            }
            if source == nil && draft.isEmpty {
                Button("Ответить") { draft = "Предложи ответ на сообщение\n"; typing = true }
                Button("Сократить") { draft = "Сократи текст\n"; typing = true }
                Button("Перевести") { draft = "Переведи на русский\n"; typing = true }
                Button("Объяснить") { draft = "Объясни простыми словами\n"; typing = true }
            }
            Button(role: .destructive) { clear() } label: { Label("Забыть контекст", systemImage: "trash") }
        } label: { Image(systemName: "ellipsis.circle").frame(minWidth: 30, minHeight: 44) }
        .accessibilityLabel("Действия Femme Soule")
    }

    private func close() {
        commandTask?.cancel()
        cancel()
        voice.stop()
        microphone.stop()
        typing = false
        dismiss()
    }

    @ViewBuilder private var composer: some View {
        if let status { Text(status).font(.footnote).foregroundColor(.secondary) }
        if microphone.busy {
            Text(microphone.recording ? "Слушаю… Останови запись и проверь текст." : "Подключаю микрофон…").font(.footnote)
        } else if let problem = microphone.issue ?? problem ?? model.issue {
            Text(problem).foregroundColor(.secondary).font(.footnote).lineLimit(3)
        }
        HStack(spacing: 6) {
            Button(action: close) { Image(systemName: "xmark").frame(minWidth: 30, minHeight: 44) }
                .accessibilityLabel("Закрыть")
            actions
            Button(action: dictate) {
                Image(systemName: microphone.busy ? "stop.fill" : "mic.fill")
            }.frame(minWidth: 30, minHeight: 44)
            .accessibilityLabel(microphone.busy ? "Остановить запись" : "Надиктовать вопрос")
            .disabled(pending != nil)
            Group {
                if #available(iOS 16, *) {
                    TextField("Спроси Femme Soule…", text: $draft, axis: .vertical).lineLimit(1...4)
                } else {
                    TextField("Спроси Femme Soule…", text: $draft).onSubmit { send() }
                }
            }.textFieldStyle(.roundedBorder).focused($typing)
                .disabled(pending != nil || microphone.busy)
            Button {
                if pending != nil { cancel() } else { send() }
            } label: {
                Image(systemName: pending == nil ? "arrow.up" : "stop.fill")
            }.buttonStyle(.borderedProminent)
                .disabled(microphone.busy || (pending == nil && draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                .accessibilityLabel(pending == nil ? "Отправить" : "Остановить")
        }.controlSize(.regular)
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.clear.contentShape(Rectangle()).onTapGesture {
                if typing { typing = false } else { close() }
            }
            // Independent, full-height layer. The input and keyboard cover the character.
            GeometryReader { geo in
                let area = geo.frame(in: .global)
                let left = (point?.x ?? area.maxX) < area.midX
                let height = acting ? min(geo.size.height, min(geo.size.width, 340) * 0.87) : geo.size.height * 0.80
                let width = acting ? min(geo.size.width, 340) : min(geo.size.width * 0.88, height * 0.92)
                #if IOSGRAM_CAPTURE
                Color.clear
                    .onAppear { recordViewport(area, width, height) }
                    .onChange(of: area) { recordViewport($0, width, height) }
                #endif
                if let avatar = model.scene, !settings {
                    ModelView(scene: avatar, speaking: voice.speaking, waiting: pending != nil, word: voice.word, shape: voice.shape,
                              listening: microphone.recording, composing: !draft.isEmpty, idleEnabled: idleEnabled && !settings && !choosingFile && confirmation == nil, reaction: reaction, cue: cue, cueID: cueID, fullBody: !expanded && !acting, acting: acting, towardsLeft: left)
                        .id(ObjectIdentifier(avatar))
                        .frame(width: width, height: height)
                        .offset(x: acting ? offsetX(width: width, area: area, left: left) : -width * 0.06,
                                y: geo.size.height - height + (acting ? tabOffset(bottom: area.maxY, height: height) : -geo.size.height * 0.044))
                        .accessibilityLabel("Femme Soule, трёхмерная модель")
                        .accessibilityHint("Коснитесь для приветствия или удерживайте для объятия")
                }
            }
            .ignoresSafeArea(.all, edges: .vertical)
            GeometryReader { geo in
                VStack(spacing: 4) {
                    if !acting {
                        caption(maxHeight: min(112, max(44, geo.size.height * 0.18)))
                    }
                    if cloud { Text("Запрос получит OpenAI").font(.caption).foregroundColor(.secondary) }
                    composer
                }
                .disabled(executing)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .frame(maxWidth: 620)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .opacity(acting || !appeared ? 0 : 1)
                .allowsHitTesting(!acting)
                .padding(.horizontal, 8).padding(.bottom, 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .alert(confirmation?.confirmation ?? "", isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }), presenting: confirmation) { command in
            Button("Применить") { beginAction(command) }
            Button("Отмена", role: .cancel) {}
        }
        .task {
            try? await Task.sleep(nanoseconds: 35_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.52, dampingFraction: 0.77)) { appeared = true }
            #if IOSGRAM_CAPTURE
            if CommandLine.arguments.contains("--entrance") { return }
            #endif
            try? await Task.sleep(nanoseconds: reduceMotion || model.scene == nil ? 55_000_000 : 1_480_000_000)
            if !Task.isCancelled && !settings && !choosingFile { typing = true }
        }
        .modifier(SelectedMessageTranslation(text: source?.text, presented: $translating))
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.usdz]) { result in
            if case let .success(url) = result { model.load(url, save: true); typing = true }
        }
        .sheet(isPresented: $settings) {
            AyuSettings(journal: journal, model: model, cloud: $cloud, apiKey: $apiKey, autoRead: $autoRead)
        }
        .onChange(of: draft) { value in
            if value.isEmpty && pending == nil { dictated = false }
        }
        .onChange(of: choosingFile) { visible in
            if visible { microphone.stop(); voice.stop() }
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
            if phase != .active { commandTask?.cancel(); acting = false; executing = false; point = nil; voice.stop(); if microphone.recording { microphone.stop() } }
            if phase == .background { microphone.stop(); cancel(); if !choosingFile && !settings { dismiss() } }
        }
        .onAppear {
            if let source, let account = source.account {
                chatPrivate = AyuFlag.privateChat(account: account, peer: source.key.peer)
            }
        }
        .onDisappear { commandTask?.cancel(); microphone.stop(); cancel(); voice.stop() }
    }

    #if IOSGRAM_CAPTURE
    private func recordViewport(_ rect: CGRect, _ width: CGFloat, _ height: CGFloat) {
        let path = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("viewport.json")
        let bounds = [rect.minX, rect.minY, rect.width, rect.height, width, height]
        try? JSONEncoder().encode(bounds).write(to: path, options: .atomic)
    }
    #endif

    private var latestAnswer: String? {
        guard let last = history.last, last.role == "assistant" else { return nil }
        return last.content
    }

    /// Keep a single answer in the input bar. Never resize or replace the avatar.
    @ViewBuilder private func caption(maxHeight: CGFloat) -> some View {
        if pending != nil {
            ProgressView("Думаю…").font(.footnote).progressViewStyle(.circular)
        } else if let answer = latestAnswer, draft.isEmpty, status == nil, problem == nil, !microphone.busy {
            let text = Text(answer).font(.subheadline).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            if #available(iOS 16, *) {
                ViewThatFits(in: .vertical) {
                    text
                    ScrollView { text }.id(reaction)
                }.frame(maxHeight: maxHeight, alignment: .bottom)
            } else {
                ScrollView { text }.id(reaction).frame(height: maxHeight)
            }
        } else if let source, history.isEmpty, !source.text.isEmpty, draft.isEmpty, status == nil {
            Menu {
                sourceTools(source)
            } label: {
                Label(source.text, systemImage: "quote.bubble").font(.footnote).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder private func sourceTools(_ source: AyuSource) -> some View {
        if !AyuFlag.hideDetails.enabled {
            Text("Сообщение №\(source.key.id) · \(Date(timeIntervalSince1970: Double(source.timestamp)).formatted(date: .numeric, time: .standard))")
        }
        if AyuFlag.peerId.enabled { Text("Peer ID  \(String(source.key.peer))") }
        if !source.text.isEmpty {
            #if canImport(Translation) && !targetEnvironment(macCatalyst)
            if #available(iOS 18, *) {
                Button("Системный перевод") { typing = false; translating = true }
            }
            #endif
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
            if let account = source.account {
                ChatPrivacyMenu(account: account, peer: source.key.peer, journal: journal)
            }
            Button("Копировать ID") { UIPasteboard.general.string = String(source.key.id) }
            if !AyuFlag.hideHider.enabled {
                Button("Скрыть до перезапуска") { journal.hide(source.key); hidden = true }
            }
        }
        if chatPrivate { Text("В этом чате скрыты чтение, набор, просмотр историй и загрузка. Статус онлайн настраивается отдельно.").font(.caption) }
        if hidden { Text("Скроется при обновлении чата.").font(.caption) }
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

    private func tabOffset(bottom: CGFloat, height: CGFloat) -> CGFloat {
        guard acting, !reduceMotion, let point else { return 0 }
        return point.y - bottom + height * 0.32
    }

    private func offsetX(width: CGFloat, area: CGRect, left: Bool) -> CGFloat {
        guard acting, !reduceMotion, let point else { return 0 }
        return point.x - area.minX - width * (left ? 0.11 : 0.89)
    }

    private func beginAction(_ command: AssistantAction) {
        guard !executing else { return }
        guard let perform else { problem = "Команды доступны внутри Telegram."; return }
        executing = true
        voice.stop()
        problem = nil
        typing = false
        commandTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled && scene == .active else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.52)) {
                point = target(command)
                acting = !reduceMotion && model.scene != nil
            }
            if !reduceMotion && model.scene != nil {
                try? await Task.sleep(nanoseconds: 805_000_000)
            }
            guard !Task.isCancelled && scene == .active else { return }
            status = "Выполняю…"
            perform(command) { result in
                executing = false
                if let result {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.42)) { acting = false; point = nil }
                    reaction += 1
                    status = result
                    draft = ""
                } else {
                    commandTask = Task { @MainActor in
                        if acting { try? await Task.sleep(nanoseconds: 180_000_000) }
                        if !Task.isCancelled { close() }
                    }
                }
            }
        }
    }

    private func send() {
        guard !executing && !microphone.busy && pending == nil else { return }
        microphone.stop()
        let prompt = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        status = nil
        if let command = AssistantAction.parse(prompt) {
            dictated = false
            typing = false
            if command.confirmation == nil { beginAction(command) } else { confirmation = command }
            return
        }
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
                reaction += 1
                history.append(AssistantTurn(role: "assistant", content: answer))
                if history.count > 6 { history.removeFirst(history.count - 6) }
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

private struct SelectedMessageTranslation: ViewModifier {
    let text: String?
    @Binding var presented: Bool

    @ViewBuilder func body(content: Content) -> some View {
        #if canImport(Translation) && !targetEnvironment(macCatalyst)
        if #available(iOS 18, *), let text, !text.isEmpty {
            content.translationPresentation(isPresented: $presented, text: text)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

private struct ChatPrivacyMenu: View {
    let peer: Int64
    let journal: AyuJournal
    @AppStorage private var silent: Bool
    @AppStorage private var skipFilters: Bool
    @AppStorage private var excludeJournal: Bool

    init(account: Int64, peer: Int64, journal: AyuJournal) {
        self.peer = peer
        self.journal = journal
        _silent = AppStorage(wrappedValue: false, AyuFlag.ChatOption.silent.key(account: account, peer: peer))
        _skipFilters = AppStorage(wrappedValue: false, AyuFlag.ChatOption.skipFilters.key(account: account, peer: peer))
        _excludeJournal = AppStorage(wrappedValue: false, AyuFlag.ChatOption.excludeJournal.key(account: account, peer: peer))
    }

    var body: some View {
        Menu("Для этого чата") {
            Toggle("Отправлять без звука", isOn: $silent)
            Toggle("Пропускать фильтры", isOn: $skipFilters)
            Toggle("Исключить из журнала и забыть записи", isOn: Binding(
                get: { excludeJournal },
                set: { value in journal.excludeChat(peer, excluded: value) }
            ))
        }
    }
}
