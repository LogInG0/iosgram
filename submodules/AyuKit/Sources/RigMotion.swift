import Foundation

/// Motion in radians, plus normalized facial weights. The skeleton and mesh come from the user's file.
struct RigMotion {
    var headX: Double = 0
    var headY: Double = 0
    var headZ: Double = 0
    var eyeX: Double = 0
    var eyeY: Double = 0
    var hair: Double = 0
    var shoulder: Double = 0
    var blink: Double = 0.09
    var rightBlink: Double = 0.14
    var rightBrow: Double = 0.15
    var jaw: Double = 0
    var rounding: Double = 0
    var smile: Double = 0
    var brow: Double = 0
    private var speed: Double = 0

    mutating func update(time: Double, dt: Double, lookX: Double, lookY: Double, tapAge: Double, wordAge: Double, thinking: Bool, speaking: Bool, articulation: Articulation? = nil) {
        let delta = min(0.05, max(0, dt))
        let tap = max(0, 1 - tapAge) * sin(min(.pi / 2, max(0, tapAge * 13)))
        let accent = speaking ? exp(-max(0, wordAge) * 8) : 0
        // Brief fixations and a slower following motion of the head.
        let fixation = time.truncatingRemainder(dividingBy: 17.3)
        let glance = (2.65...3.18).contains(fixation) ? -0.22 : ((8.1...8.5).contains(fixation) ? 0.19 : 0.0)
        let x = min(1, max(-1, lookX + (thinking ? 0.6 : glance)))
        let y = min(1, max(-1, lookY + (thinking ? -0.65 : 0.015 * cos(time * 0.76))))
        eyeY += (x * 0.19 - eyeY) * delta * 17
        eyeX += (y * 0.13 - eyeX) * delta * 17
        headY += (0.22 * x - headY) * delta * 5
        headX += (0.12 * y - 0.05 * tap + 0.005 * accent + 0.004 * sin(time * 1.57) - headX) * delta * 5
        headZ += (0.006 * sin(time * 1.9) + 0.13 * tap + (thinking ? -0.09 : 0) - headZ) * delta * 7
        speed += ((-0.8 * headZ - hair) * 55 - speed * 8) * delta
        hair += speed * delta
        shoulder = 0.006 * sin(time * 1.6) + 0.012 * tap
        // Short close, slight hold, longer release. A tap triggers a unilateral wink.
        func smooth(_ x: Double) -> Double {
            let v = max(0, min(1, x))
            return v * v * (3 - 2 * v)
        }
        let phase = time.truncatingRemainder(dividingBy: 10.7)
        let closed = [1.38, 4.83, 5.13, 9.24].reduce(0.0) { value, onset in
            let age = phase - onset
            return max(value, smooth(age / 0.077) * smooth((0.205 - age) / 0.11))
        }
        let wink = smooth((tapAge - 0.08) / 0.115) * smooth((0.50 - tapAge) / 0.21)
        let squint = 0.069 + 0.025 * sin(time * 1.6) + 0.052 * smile
        blink = closed + (1 - closed) * (0.09 + squint + (thinking ? 0.11 : 0))
        let right = max(wink, closed)
        rightBlink = right + (1 - right) * (0.14 + squint - 0.07 * jaw)
        let shape = (articulation ?? Articulation.fallback).sample(at: wordAge)
        jaw += ((speaking ? shape.open : 0) - jaw) * delta * 19
        rounding += ((speaking ? shape.round : 0) - rounding) * delta * 18
        smile += (min(1, 0.23 + 0.82 * tap + 0.36 * jaw - (thinking ? 0.21 : 0)) - smile) * delta * 9
        brow += ((thinking ? 0.95 : 0.21 + tap * 0.75 + accent * 0.32) - brow) * delta * 7
        rightBrow += ((thinking ? -0.31 : 0.16 + jaw * 0.34 - wink * 0.4) - rightBrow) * delta * 9
    }
}

extension RigMotion {
    /// Face joints are direct children of Head. Signed offsets are in model space.
    func faceOffset(_ joint: String) -> (y: Double, z: Double) {
        switch joint {
        case "fsblinkdown": return (-0.05 * blink, 0)
        case "fsblinkup": return (0.05 * blink, 0)
        case "fsblinkback": return (0, -0.03 * blink)
        case "fsblinkfront": return (0, 0.03 * blink)
        case "fsrblinkdown": return (-0.05 * rightBlink, 0)
        case "fsrblinkup": return (0.05 * rightBlink, 0)
        case "fsrblinkback": return (0, -0.03 * rightBlink)
        case "fsrblinkfront": return (0, 0.03 * rightBlink)
        case "fssmileup": return (0.018 * smile, 0)
        case "fsrbrowlift": return (0.02 * rightBrow, 0)
        case "fsspeakdown": return (-0.03 * jaw, 0)
        case "fsspeakup": return (0.03 * jaw, 0)
        case "fsspeakfront": return (0, 0.03 * jaw)
        case "fsbrowlift": return (0.02 * brow, 0)
        default: return (0, 0)
        }
    }
}

/// Phase offsets let the head lead the body and the arm follow it.
struct AssistantGesture {
    let yaw: Double
    let reach: Double
    let press: Double

    init(age: Double) {
        func ease(_ t: Double) -> Double {
            let v = min(1, max(0, t))
            return v * v * (3 - 2 * v)
        }
        yaw = 2.83 * ease(age / 0.54)
        reach = ease((age - 0.28) / 0.38)
        press = ease((age - 0.64) / 0.15) * (1 - ease((age - 0.8) / 0.15))
    }
}

/// Match the shapes of the spoken vowels to the local voice's word callbacks.
/// This estimates timing within a word. It never uploads audio or message text.
struct Articulation {
    static let fallback = Articulation("а")
    private let vowels: [Character]
    private let delay: Double
    init(_ word: String) {
        let letters = word.lowercased().prefix(40)
        let all = "ауоыиэяюёеaeiouy"
        vowels = Array(letters.filter { all.contains($0) })
        delay = letters.first.map { all.contains($0) ? 0 : 0.038 } ?? 0
    }

    func sample(at age: Double) -> (open: Double, round: Double) {
        guard age >= delay, age < 1.9 else { return (0, 0) }
        let length = vowels.count < 2 ? 0.211 : 0.149
        let elapsed = (age - delay) / length
        let index = Int(elapsed)
        guard index < max(1, vowels.count) else { return (0, 0) }
        let vowel = vowels.isEmpty ? " " : vowels[index]
        let round = "оёуюou".contains(vowel)
        let open = "аяa".contains(vowel) ? 0.98 : (round ? 0.76 : (vowel == " " ? 0.12 : 0.44))
        let attack = min(1, (elapsed - Double(index)) * 4.5)
        let release = min(1, (1 - (elapsed - Double(index))) * 2.0)
        return (open * attack * release, round ? release : 0)
    }
}

/// Ease out of a held contact without a one-frame jump in angular velocity.
struct GestureRelease {
    private var startYaw = 0.0, startReach = 0.0, age = 1.0

    mutating func hold(yaw: Double, reach: Double) {
        startYaw = yaw
        startReach = reach
        age = 0
    }

    mutating func advance(dt: Double) -> (yaw: Double, reach: Double) {
        age += max(0, min(0.10, dt))
        func remaining(_ duration: Double) -> Double {
            let t = min(1, age / duration)
            return (1 - t) * (1 - t) * (1 + 2 * t)
        }
        return (startYaw * remaining(0.56), startReach * remaining(0.36))
    }
}
