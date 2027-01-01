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
    var smile: Double = 0
    var brow: Double = 0
    private var speed: Double = 0

    mutating func update(time: Double, dt: Double, lookX: Double, lookY: Double, tapAge: Double, wordAge: Double, thinking: Bool, speaking: Bool) {
        let delta = min(0.05, max(0, dt))
        let tap = max(0, 1 - tapAge) * sin(min(.pi / 2, max(0, tapAge * 13)))
        let accent = speaking ? exp(-max(0, wordAge) * 8) : 0
        // Brief fixations and a slower following motion of the head.
        let glance = tanh(7 * sin(1.34 * time + 0.68 * sin(2.81 * time)))
        let x = min(1, max(-1, lookX + (thinking ? 0.6 : 0.17 * sin(time * 1.17) + 0.11 * glance)))
        let y = min(1, max(-1, lookY + (thinking ? -0.65 : 0.10 * cos(time * 0.76))))
        eyeY += (x * 0.19 - eyeY) * delta * 17
        eyeX += (y * 0.13 - eyeX) * delta * 17
        headY += (0.22 * x - headY) * delta * 5
        headX += (0.12 * y - 0.05 * tap + 0.042 * accent + 0.016 * sin(time * 2.8) - headX) * delta * 5
        headZ += (0.035 * sin(time * 1.9) + 0.16 * tap + (thinking ? -0.09 : 0) - headZ) * delta * 7
        speed += ((-0.8 * headZ - hair) * 55 - speed * 8) * delta
        hair += speed * delta
        shoulder = 0.013 * sin(time * 1.6) + 0.06 * tap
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
        let squint = 0.05 * sin(time * 1.6) + 0.065 * smile
        blink = closed + (1 - closed) * (0.09 + squint + (thinking ? 0.11 : 0))
        let right = max(wink, closed)
        rightBlink = right + (1 - right) * (0.14 + squint - 0.07 * jaw)
        let syllable = 0.05 + 0.53 * abs(sin(time * 12.6)) + 0.34 * accent
        let articulation = smooth((0.48 - wordAge) / 0.25)
        jaw += ((speaking ? syllable * articulation : 0) - jaw) * delta * 16
        smile += (min(1, 0.23 + 0.82 * tap + 0.36 * jaw - (thinking ? 0.21 : 0)) - smile) * delta * 9
        brow += ((thinking ? 0.95 : 0.21 + tap * 0.75 + accent * 0.32) - brow) * delta * 7
        rightBrow += ((thinking ? -0.31 : 0.16 + jaw * 0.84 - wink * 0.4) - rightBrow) * delta * 9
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
        yaw = 3.02 * ease(age / 0.54)
        reach = ease((age - 0.28) / 0.38)
        press = ease((age - 0.64) / 0.15) * (1 - ease((age - 0.8) / 0.15))
    }
}
