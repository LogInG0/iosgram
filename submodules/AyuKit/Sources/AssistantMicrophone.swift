import AVFoundation
import Speech
import SwiftUI

/// A single, explicitly started, on-device dictation. Only the editable text reaches the panel.
@MainActor
final class AssistantMicrophone: ObservableObject {
    @Published private(set) var busy = false
    @Published private(set) var recording = false
    @Published private(set) var issue: String?
    private var ticket = UUID()
    private var engine: AVAudioEngine?
    private var task: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var timeout: Task<Void, Never>?
    private var interrupted: NSObjectProtocol?
    private var restore: (() -> Void)?

    func begin(update: @escaping (String) -> Void) {
        guard !busy else { return }
        issue = nil
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ru-RU")),
              recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
            issue = "Локальное распознавание русской речи недоступно. Можно написать вопрос."
            return
        }
        let id = UUID()
        ticket = id
        busy = true
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            DispatchQueue.main.async {
                guard let self, self.ticket == id else { return }
                guard status == .authorized else {
                    self.stop("Разрешите распознавание речи в настройках iOS.")
                    return
                }
                AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
                    DispatchQueue.main.async {
                        guard let self, self.ticket == id else { return }
                        guard granted else {
                            self.stop("Разрешите доступ к микрофону в настройках iOS.")
                            return
                        }
                        self.start(recognizer, id: id, update: update)
                    }
                }
            }
        }
    }

    private func start(_ recognizer: SFSpeechRecognizer, id: UUID, update: @escaping (String) -> Void) {
        let session = AVAudioSession.sharedInstance()
        guard session.category != .record, session.category != .playAndRecord else {
            stop("Завершите запись или звонок и повторите.")
            return
        }
        let category = session.category
        let mode = session.mode
        let options = session.categoryOptions
        do {
            try session.setCategory(.record, mode: .measurement)
            restore = {
                guard session.category == .record, session.mode == .measurement else { return }
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
                try? session.setCategory(category, mode: mode, options: options)
            }
            try session.setActive(true)
            let audio = AVAudioEngine()
            let input = audio.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                stop("Микрофон недоступен.")
                return
            }
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = true
            self.request = request
            self.engine = audio
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }
            interrupted = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: .main) { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self, self.ticket == id else { return }
                    self.stop("Запись прервана.")
                }
            }
            task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let final = result?.isFinal == true
                DispatchQueue.main.async {
                    guard let self, self.ticket == id else { return }
                    if let text, !text.isEmpty { update(text) }
                    if final { self.stop() }
                    else if error != nil { self.stop("Не удалось распознать речь. Попробуйте ещё раз.") }
                }
            }
            try audio.start()
            recording = true
            timeout = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 45_000_000_000)
                guard !Task.isCancelled, self?.ticket == id else { return }
                self?.stop()
            }
        } catch {
            stop("Не удалось включить микрофон.")
        }
    }

    func stop(_ message: String? = nil) {
        ticket = UUID()
        timeout?.cancel()
        timeout = nil
        if let interrupted { NotificationCenter.default.removeObserver(interrupted) }
        interrupted = nil
        if let engine {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
        engine = nil
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
        restore?()
        restore = nil
        recording = false
        busy = false
        issue = message
    }
}
