import Foundation

/// Poses respond to interaction edges. No playback timer or fixed length clip is used in the UI.
struct Performance {
    typealias V = SIMD3<Double>
    private(set) var wave = 0.0, flutter = 0.0, ponder = 0.0, offer = 0.0, hip = 0.90
    private(set) var chest = V.zero, head = V.zero, offset = V.zero
    private(set) var smile = 0.0, lift = 0.0, squeeze = 0.0
    private(set) var delight = 0.0, hug = 0.0, laugh = 0.0
    private var thinkingTarget = 0.0, speechTarget = 0.0
    private var lastSpeech = false, lastListen = false, lastAction = false
    private var speechStart = -100.0, listenStart = -100.0, stepStart = -100.0
    private var leadLeft = false
    private var focus = 0.0, sway = 0.0, stride = 0.0, stride2 = 0.0
    private var accentStart = -100.0, thinkStart = -100.0
    private var lastThinking = false, previousWordAge = -1.0

    mutating func update(time: Double, dt: Double, tapAge: Double, wordAge: Double,
                         listening: Bool, composing: Bool, thinking: Bool, speaking: Bool,
                         acting: Bool, towardsLeft: Bool, responseAge: Double = 100, hugAge: Double = 100) {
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
        if thinking && !lastThinking { thinkStart = time }
        lastThinking = thinking
        // Mark the beginning of a phrase after a pause. A new word alone is not a new gesture.
        if speaking && (!lastSpeech || (wordAge < previousWordAge && previousWordAge > 0.78)) {
            accentStart = time
        }
        previousWordAge = wordAge
        lastSpeech = speaking
        lastListen = engaged
        lastAction = acting

        let step = time - stepStart
        let talk = time - speechStart
        let accent = pulse(time - accentStart, 0.14, 0.105)
        let nod = pulse(time - listenStart, 0.36, 0.125)
        let attention = engaged ? (listening ? 1.0 : 0.72) : 0
        let hello = ease((tapAge - 0.09) / 0.43) * ease((1.66 - tapAge) / 0.56)
        let free = acting ? 0.0 : 1.0
        let welcome = ease((hugAge - 0.15) / 0.4) * ease((2.12 - hugAge) / 0.6)
        hug = follow(hug, welcome * free, acting ? 24 : 14)
        let pleased = ease(responseAge / 0.32) * ease((1.32 - responseAge) / 0.5)
        delight = follow(delight, pleased * free * (1 - hug), acting ? 24 : 13)
        let dip = pulse(responseAge, 0.31, 0.18) * delight
        let close = ease((responseAge - 0.18) / 0.12) * ease((0.79 - responseAge) / 0.19)
        let happy = ease((hugAge - 0.38) / 0.13) * ease((1.48 - hugAge) / 0.28)
        laugh = speaking ? 0 : max(delight * pulse(responseAge, 0.59, 0.23) * 0.47, hug * happy * 0.75)
        wave = follow(wave, thinking || speaking ? 0 : hello * free, acting ? 19 : 14)
        flutter = wave * (0.22 * pulse(tapAge, 0.65, 0.16) - 0.19 * pulse(tapAge, 0.98, 0.18))
        focus = follow(focus, attention, 6.5)
        thinkingTarget = follow(thinkingTarget, thinking ? free * ease((time - thinkStart - 0.30) / 0.44) : 0, acting ? 20 : 11)
        ponder = follow(ponder, thinkingTarget, acting ? 20 : 10)
        let phrase = 0.77 * ease((talk - 0.26) / 0.39) * ease((2.3 - talk) / 0.76)
        speechTarget = follow(speechTarget, speaking ? free * phrase : 0, acting ? 20 : 12)
        offer = follow(offer, speechTarget, acting ? 20 : 11)
        hip = follow(hip, free * (0.90 + 0.08 * ponder - 0.04 * offer), 6)
        sway = follow(sway, free * (0.006 - 0.008 * ponder), 2.7)
        stride = pulse(step, 0.16, 0.094) * ease(step / 0.1)
        stride2 = pulse(step, 0.41, 0.092)
        let settle = 0.004 * pulse(step, 0.53, 0.09)
        offset = V(sway, -settle - sway * sway, 0)
        let lead = (leadLeft ? -1.0 : 1.0) * (0.28 * stride - 0.10 * stride2)
        chest.x = 0.078 * dip + 0.091 * hug + 0.053 * focus + 0.041 * ponder
        chest.y = lead + 0.052 * free - 0.092 * ponder + 0.022 * offer
        chest.z = -sway * 1.2
        head.x = 0.115 * dip - 0.072 * delight - 0.118 * hug + 0.056 * nod - 0.015 * focus - 0.035 * ponder + 0.023 * accent
        head.y = 0.7 * lead - 0.046 * free
        head.z = 0.129 * delight - 0.095 * hug + 0.025 * wave - 0.067 * focus - 0.036 * ponder
        smile = min(1, delight + hug + 0.42 * wave + 0.14 * focus + 0.32 * offer)
        lift = 0.44 * delight + 0.34 * hug + 0.26 * nod + 0.39 * accent
        squeeze = max(close * min(1, 1.45 * delight), happy * min(1, 1.45 * hug), 0.16 * accent)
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
        result.jaw = max(result.jaw, laugh)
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
        let ripple = 0.34 * sin(phase) + 0.13 * sin(1.74 * phase)
        let greet = left ? 0 : wave
        let pleased = left ? 0 : delight
        let show = left ? 0 : offer
        let think = left ? 0 : ponder
        let rest = left ? hip : 0
        let lag = time * 7.8 - 0.78 * d - 0.36 * segment
        let flick = greet * (0.5 + 0.5 * cos(lag))
        let released = 1 - pointing
        if digit == 4 {
            // Opposition at the saddle joint, with a smaller bend at the tip.
            let spread = 0.25 * hug + 0.11 + 0.26 * greet + 0.18 * show + 0.06 * flick - 0.12 * think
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
        bend += rest * (digit < 2 ? 0.18 : -0.13) + 0.19 * pleased
        bend += think * (digit == 3 ? -0.25 : 0.61 - 0.13 * d)
        bend += show * (-0.22 + 0.095 * sin(lag * 0.41))
        bend += greet * (0.065 - bend) + 0.32 * flick
        bend += hug * (0.1 + 0.06 * ripple - bend)
        let point = digit == 3 ? (knuckle ? 0.085 * press : 0.025 * press) : (1.36 - 0.085 * d + 0.055 * press)
        let flex = (ratio + (knuckle && digit != 3 ? 0.13 * pointing : 0)) * (min(1.22, max(0.015, bend)) * released + point * pointing)
        let fan = 0.16 * hug + 0.022 + 0.112 * greet + 0.076 * show + 0.012 * ripple + 0.029 * flick
        let split = knuckle ? (d - 1.53) * fan * released * 0.7071 : 0
        return V(-split, -side * split, -side * flex)
    }
}
