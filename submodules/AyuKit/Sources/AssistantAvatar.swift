import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

final class AssistantVoice: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    private var current: AVSpeechUtterance?
    @Published var speaking = false
    @Published var word: Int = 0

    override init() {
        super.init()
        synth.delegate = self
    }

    func speak(_ text: String) {
        stop()
        let phrase = AVSpeechUtterance(string: text)
        phrase.voice = AVSpeechSynthesisVoice(language: "ru-RU")
        phrase.pitchMultiplier = 1.12
        phrase.rate = 0.49
        current = phrase
        speaking = true
        synth.speak(phrase)
    }

    func stop() {
        current = nil
        speaking = false
        synth.stopSpeaking(at: .immediate)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString range: NSRange, utterance: AVSpeechUtterance) {
        DispatchQueue.main.async {
            if self.current === utterance { self.word += 1 }
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async {
            if utterance === self.current {
                self.current = nil
                self.speaking = false
            }
        }
    }
}

/// User-selected clips stay local. Keep just a video track, with no soundtrack.
@MainActor
final class LocalClips: ObservableObject {
    enum State: String, CaseIterable {
        case idle = "Ожидание"
        case thinking = "Размышление"
        case talking = "Ответ"
        case touch = "Касание"
        var filename: String {
            switch self {
            case .idle: return "idle.mov"
            case .thinking: return "thinking.mov"
            case .talking: return "talking.mov"
            case .touch: return "touch.mov"
            }
        }
    }

    private let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("AssistantClips", isDirectory: true)
    @Published private(set) var urls: [State: URL] = [:]
    @Published private(set) var busy = false
    @Published var problem: String?

    init() {
        for state in State.allCases {
            let url = folder.appendingPathComponent(state.filename)
            if FileManager.default.fileExists(atPath: url.path) { urls[state] = url }
        }
    }

    func remove(_ state: State) {
        guard let url = urls[state] else { return }
        do {
            try FileManager.default.removeItem(at: url)
            urls.removeValue(forKey: state)
        } catch { problem = "Не удалось удалить анимацию." }
    }

    func load(_ input: URL, for state: State) async {
        guard !busy else { return }
        busy = true
        problem = nil
        defer { busy = false }
        let scoped = input.startAccessingSecurityScopedResource()
        defer { if scoped { input.stopAccessingSecurityScopedResource() } }
        let temp = folder.appendingPathComponent(UUID().uuidString + ".mov")
        defer { try? FileManager.default.removeItem(at: temp) }
        do {
            guard input.isFileURL, ["mov", "mp4"].contains(input.pathExtension.lowercased()) else {
                problem = "Выберите локальный MOV или MP4."
                return
            }
            let asset = AVURLAsset(url: input)
            let duration = try await asset.load(.duration)
            guard (0.25...60.0).contains(duration.seconds),
                  let track = try await asset.loadTracks(withMediaType: .video).first else {
                problem = "Нужен ролик от 0,25 до 60 секунд."
                return
            }
            var directory = folder
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try directory.setResourceValues(values)
            let movie = AVMutableComposition()
            guard let video = movie.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let range = try await track.load(.timeRange)
            try video.insertTimeRange(range, of: track, at: .zero)
            video.preferredTransform = try await track.load(.preferredTransform)
            guard let export = AVAssetExportSession(asset: movie, presetName: AVAssetExportPreset1280x720) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            export.outputFileType = .mov
            export.outputURL = temp
            await export.export()
            guard export.status == .completed else { throw CocoaError(.fileWriteUnknown) }
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: temp.path)
            let target = folder.appendingPathComponent(state.filename)
            if FileManager.default.fileExists(atPath: target.path) {
                _ = try FileManager.default.replaceItemAt(target, withItemAt: temp)
            } else {
                try FileManager.default.moveItem(at: temp, to: target)
            }
            urls[state] = target
        } catch {
            problem = "Не удалось импортировать. Проверьте формат и свободное место."
        }
    }
}

private final class LoopView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private let player = AVQueuePlayer()
    private var loop: AVPlayerLooper?
    private var url: URL?
    func update(url: URL, paused: Bool) {
        if self.url != url {
            self.url = url
            player.pause()
            loop?.disableLooping()
            player.removeAllItems()
            player.isMuted = true
            (layer as? AVPlayerLayer)?.player = player
            loop = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        }
        if paused { player.pause() } else { player.play() }
    }
    func stop() {
        player.pause()
        loop?.disableLooping()
        player.removeAllItems()
    }
}

private struct LoopPlayer: UIViewRepresentable {
    let url: URL
    let paused: Bool
    func makeUIView(context: Context) -> LoopView { LoopView() }
    func updateUIView(_ view: LoopView, context: Context) { view.update(url: url, paused: paused) }
    static func dismantleUIView(_ view: LoopView, coordinator: ()) { view.stop() }
}

struct AssistantAvatar: View {
    @ObservedObject var clips: LocalClips
    let state: LocalClips.State
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scene
    @State private var tapped = false
    @State private var tapTask: Task<Void, Never>?

    var body: some View {
        let url = (tapped ? clips.urls[.touch] : nil) ?? clips.urls[state] ?? clips.urls[.idle]
        Group {
            if let url {
                LoopPlayer(url: url, paused: reduceMotion || scene != .active)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard clips.urls[.touch] != nil, !reduceMotion else { return }
                        tapTask?.cancel()
                        tapped = true
                        tapTask = Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 1_600_000_000)
                            if !Task.isCancelled { tapped = false }
                        }
                    }
                    .onDisappear { tapTask?.cancel(); tapped = false }
            } else {
                Text(state.rawValue).font(.footnote).foregroundColor(.secondary)
            }
        }
    }
}

struct ClipSettings: View {
    @ObservedObject var clips: LocalClips
    @State private var state: LocalClips.State = .idle
    @State private var picking = false

    var body: some View {
        Section {
            ForEach(LocalClips.State.allCases, id: \.self) { item in
                HStack {
                    Button(item.rawValue) { state = item; picking = true }
                    Spacer()
                    if clips.urls[item] != nil {
                        Button(role: .destructive) { clips.remove(item) } label: { Image(systemName: "trash") }
                            .accessibilityLabel("Удалить ролик")
                    } else { Image(systemName: "plus") }
                }.buttonStyle(.borderless).disabled(clips.busy)
            }
            if clips.busy { ProgressView("Импорт…") }
            if let problem = clips.problem { Text(problem).foregroundColor(.orange) }
        } header: {
            Text("Своя анимация")
        } footer: {
            Text("Выберите свои MP4 или MOV до 60 секунд. Ролик ожидания используется для всех состояний без отдельного файла. Реакция на касание длится 1,6 с. Видео хранится без звука на устройстве для всех аккаунтов.")
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.mpeg4Movie, .quickTimeMovie]) { result in
            if case let .success(url) = result { Task { await clips.load(url, for: state) } }
        }
    }
}
