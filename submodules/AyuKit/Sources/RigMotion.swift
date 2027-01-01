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
    var blink: Double = 0
    var jaw: Double = 0
    var smile: Double = 0
    var brow: Double = 0
    private var speed: Double = 0

    mutating func update(time: Double, dt: Double, lookX: Double, lookY: Double, tapAge: Double, wordAge: Double, thinking: Bool, speaking: Bool) {
        let delta = min(0.05, max(0, dt))
        let tap = max(0, 1 - tapAge) * sin(min(.pi / 2, max(0, tapAge * 13)))
        let x = min(1, max(-1, lookX + (thinking ? 0.6 : 0.17 * sin(time * 1.17))))
        let y = min(1, max(-1, lookY + (thinking ? -0.65 : 0.10 * cos(time * 0.76))))
        eyeY += (x * 0.19 - eyeY) * delta * 17
        eyeX += (y * 0.13 - eyeX) * delta * 17
        headY += (0.22 * x - headY) * delta * 5
        headX += (0.12 * y - 0.05 * tap + 0.016 * sin(time * 2.8) - headX) * delta * 5
        headZ += (0.035 * sin(time * 1.9) + 0.16 * tap + (thinking ? -0.09 : 0) - headZ) * delta * 7
        speed += ((-0.8 * headZ - hair) * 55 - speed * 8) * delta
        hair += speed * delta
        shoulder = 0.013 * sin(time * 1.6) + 0.06 * tap
        blink = pow(max(0, sin(time * 1.87 - 2)), 155)
        let syllable = 0.12 + 0.5 * abs(sin(time * 12.6)) + 0.33 * exp(-max(0, wordAge) * 8)
        jaw += ((speaking ? syllable : 0) - jaw) * delta * 16
        smile += (min(1, 0.16 + 0.85 * tap + (speaking ? 0.2 : 0)) - smile) * delta * 9
        brow += ((thinking ? 0.48 : tap * 0.7) - brow) * delta * 7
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
        yaw = 2.85 * ease(age / 0.54)
        reach = ease((age - 0.28) / 0.38)
        press = ease((age - 0.64) / 0.15) * (1 - ease((age - 0.8) / 0.15))
    }
}
