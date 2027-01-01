import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

final class AssistantVoice: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    private var current: AVSpeechUtterance?
    @Published var speaking = false
    private(set) var shape = Articulation("")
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
        shape = Articulation("")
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
        let shape = Articulation((utterance.speechString as NSString).substring(with: range))
        DispatchQueue.main.async {
            if self.current === utterance {
                self.shape = shape
                self.word += 1
            }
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
