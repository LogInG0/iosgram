import Foundation

/// Poses respond to interaction edges. No playback timer or fixed length clip is used in the UI.
struct Performance {
    typealias V = SIMD3<Double>
    private(set) var wave = 0.0, flutter = 0.0, ponder = 0.0, offer = 0.0, hip = 0.57
    private(set) var chest = V.zero, head = V.zero, offset = V.zero
    private(set) var smile = 0.0, lift = 0.0, squeeze = 0.0
    private var thinkingTarget = 0.0, speechTarget = 0.0
    private var lastSpeech = false, lastListen = false, lastAction = false
    private var speechStart = -100.0, listenStart = -100.0, stepStart = -100.0
    private var leadLeft = false
    private var focus = 0.0, sway = 0.0, stride = 0.0, stride2 = 0.0
    private var lastWord = -100.0, accentStart = -100.0

    mutating func update(time: Double, dt: Double, tapAge: Double, wordAge: Double,
                         listening: Bool, composing: Bool, thinking: Bool, speaking: Bool,
                         acting: Bool, towardsLeft: Bool) {
        func ease(_ x: Double) -> Double {
            let u = min(1, max(0, x))
            return u * u * (3 - 2 * u)
        }
        func pulse(_ t: Double, _ peak: Double, _ width: Double) -> Double {
            let x = (t - peak) / width
            return exp(-x * x)
        }
        func follow(_ previous: Double, _ target: Double, _ rate: Double) -> Double {
            previous + (target - previous) * (1 - exp(-rate * max(0, min(dt, 0.08))))
        }

        let engaged = (listening || composing) && !acting
        if speaking && !lastSpeech { speechStart = time }
        if engaged && !lastListen { listenStart = time }
        if acting != lastAction {
            stepStart = time
            leadLeft = acting ? towardsLeft : !leadLeft
        }
        if speaking && wordAge < lastWord && time - accentStart > 0.52 { accentStart = time }
        lastWord = wordAge
        lastSpeech = speaking
        lastListen = engaged
        lastAction = acting

        let step = time - stepStart
        let talk = time - speechStart
        let accent = pulse(time - accentStart, 0.14, 0.105)
        let nod = pulse(time - listenStart, 0.36, 0.125)
        let attention = engaged ? (listening ? 1.0 : 0.72) : 0
        let hello = ease((tapAge - 0.04) / 0.33) * ease((1.47 - tapAge) / 0.42)
        let free = acting ? 0.0 : 1.0
        wave = follow(wave, thinking || speaking ? 0 : hello * free, acting ? 19 : 14)
        flutter = wave * (0.33 * sin(14 * tapAge - 0.6) + 0.11 * sin(7 * tapAge))
        focus = follow(focus, attention, 6.5)
        thinkingTarget = follow(thinkingTarget, thinking ? free : 0, acting ? 20 : 11)
        ponder = follow(ponder, thinkingTarget, acting ? 20 : 10)
        let phrase = 0.68 + 0.21 * cos(3.76 * talk) + 0.11 * sin(5.29 * talk)
        speechTarget = follow(speechTarget, speaking ? free * min(1, phrase + 0.32 * accent) : 0, acting ? 20 : 12)
        offer = follow(offer, speechTarget, acting ? 20 : 11)
        hip = follow(hip, free * min(1, 0.53 + 0.40 * wave + 0.38 * ponder + 0.52 * offer + 0.16 * sin(1.04 * time)), 7)
        sway = follow(sway, free * (0.011 * sin(1.31 * time) + 0.015 * wave - 0.019 * ponder + 0.013 * offer), 5)
        stride = pulse(step, 0.16, 0.094) * ease(step / 0.1)
        stride2 = pulse(step, 0.41, 0.092)
        let dip = 0.016 * pulse(tapAge, 0.16, 0.12) + 0.008 * nod
        let settle = 0.006 * pulse(step, 0.53, 0.09) + 0.005 * accent
        offset = V(sway, -dip - settle - sway * sway, 0)
        let bounce = pulse(tapAge, 0.39, 0.14) - 0.6 * pulse(tapAge, 0.68, 0.18)
        let lead = (leadLeft ? -1.0 : 1.0) * (0.29 * stride - 0.12 * stride2)
        chest.x = 0.14 * focus + 0.12 * ponder + 0.06 * accent + 0.08 * wave
        chest.y = lead + 0.15 * wave - 0.18 * ponder + 0.18 * offer
        chest.z = -sway * 3.4 + 0.15 * wave - 0.04 * ponder + 0.045 * accent
        head.x = 0.135 * nod - 0.07 * focus - 0.1 * bounce - 0.1 * ponder + 0.064 * accent
        head.y = 0.7 * lead - 0.21 * wave - 0.10 * offer
        head.z = 0.13 * wave - 0.18 * focus - 0.115 * ponder + 0.14 * offer - 0.12 * accent
        smile = min(1, 0.85 * wave + 0.47 * focus + 0.55 * offer)
        lift = 0.52 * bounce + 0.42 * nod + 0.31 * accent
        squeeze = speaking ? pulse(talk, 0.54, 0.145) * 0.88 : 0
    }

    /// Keep the support foot under the original floor point as the hip shifts.
    func leg(_ id: Int) -> V {
        let left = id < 208
        let up = (left == leadLeft) ? stride : stride2
        let counter = offset.x / 0.478
        switch id {
        case 193, 208: return V(-0.37 * up, 0, -counter)
        case 204, 219: return V(0.73 * up, 0, 0)
        case 205, 220: return V(-0.36 * up, 0, counter)
        default: return .zero
        }
    }

    func expression(_ source: RigMotion) -> RigMotion {
        var result = source
        result.headX += head.x
        result.headY += head.y
        result.headZ += head.z
        result.blink += squeeze * (1 - result.blink)
        result.rightBlink += squeeze * (1 - result.rightBlink)
        result.smile = min(1, result.smile + smile)
        result.brow = min(1, result.brow + lift)
        result.rightBrow = min(1, result.rightBrow + lift * 0.62)
        return result
    }
}

extension Performance {
    /// Each hand has five chains of three joints. Digits run from little finger to thumb.
    /// Local Z flexes across the palm. A diagonal axis through each knuckle fans the fingertips.
    func finger(_ digit: Int, joint: Int, time: Double, left: Bool, pointing: Double, press: Double) -> V {
        let side = left ? 1.0 : -1.0
        let d = Double(digit)
        let segment = Double(joint)
        let phase = time * (2.6 + d * 0.16) - segment * 0.38 - d * 0.67 + side
        let ripple = sin(phase) + 0.38 * sin(1.74 * phase)
        let greet = left ? 0 : wave
        let show = left ? 0 : offer
        let think = left ? 0 : ponder
        let rest = left ? hip : 0
        let lag = time * 11.6 - 0.78 * d - 0.36 * segment
        let flick = greet * (0.5 + 0.5 * cos(lag))
        let released = 1 - pointing
        if digit == 4 {
            // Opposition at the saddle joint, with a smaller bend at the tip.
            let spread = 0.11 + 0.26 * greet + 0.18 * show + 0.06 * flick - 0.12 * think
            let fold = (0.12 + 0.11 * rest + 0.22 * think + 0.033 * ripple) * released + 0.32 * pointing
            let abduction = spread * released + 0.05 * pointing
            switch joint {
            case 0: return V(-abduction + 0.08 * fold, side * (0.55 * abduction - fold), -side * (fold + 0.018 * ripple))
            case 1: return V(0.35 * fold, -side * 0.34 * fold, -side * (fold + 0.03 * sin(phase)))
            default: return V(0.21 * fold, -side * 0.23 * fold, -side * (0.72 * fold + 0.045 * sin(phase)))
            }
        }
        let knuckle = joint == 0
        let ratio = joint == 1 ? 1.0 : (knuckle ? 0.66 : 0.54)
        var bend = 0.55 - d * 0.066 + 0.076 * ripple
        bend += rest * (0.095 - 0.07 * d)
        bend += think * (digit == 3 ? -0.25 : 0.61 - 0.13 * d)
        bend += show * (-0.22 + 0.095 * sin(lag * 0.41))
        bend += greet * (0.065 - bend) + 0.32 * flick
        let point = digit == 3 ? (knuckle ? 0.085 * press : 0.025 * press) : (1.36 - 0.085 * d + 0.055 * press)
        let flex = (ratio + (knuckle && digit != 3 ? 0.13 * pointing : 0)) * (min(1.22, max(0.015, bend)) * released + point * pointing)
        let fan = 0.022 + 0.112 * greet + 0.076 * show + 0.012 * ripple + 0.029 * flick
        let split = knuckle ? (d - 1.53) * fan * released * 0.7071 : 0
        return V(-split, -side * split, -side * flex)
    }
}
