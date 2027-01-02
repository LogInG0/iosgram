import Foundation

/// Poses respond to interaction edges. No playback timer or fixed length clip is used in the UI.
struct Performance {
    typealias V = SIMD3<Double>
    private(set) var wave = 0.0, flutter = 0.0, ponder = 0.0, offer = 0.0, hip = 0.90
    private(set) var chest = V.zero, head = V.zero, offset = V.zero
    private(set) var smile = 0.0, lift = 0.0, squeeze = 0.0
    private(set) var delight = 0.0, hug = 0.0, laugh = 0.0
    private(set) var arrival = V.zero, aside = 0.0, trail = 0.0
    private var glance = 0.0, smirk = 0.0, lid = 0.0, surprise = 0.0
    private var thinkingTarget = 0.0, speechTarget = 0.0
    private var lastSpeech = false, lastListen = false, lastAction = false
    private var speechStart = -100.0, listenStart = -100.0, stepStart = -100.0
    private var leadLeft = false
    private var focus = 0.0, sway = 0.0, stride = 0.0, stride2 = 0.0
    private var accentStart = -100.0, thinkStart = -100.0
    private var lastThinking = false, previousWordAge = -1.0

    mutating func update(time: Double, dt: Double, tapAge: Double, wordAge: Double,
                         listening: Bool, composing: Bool, thinking: Bool, speaking: Bool,
                         acting: Bool, towardsLeft: Bool, responseAge: Double = 100, hugAge: Double = 100,
                         entranceAge: Double = 100) {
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
        hip = follow(hip, free * (0.90 + 0.08 * ponder - 0.04 * offer) * (0.09 + 0.91 * ease((entranceAge - 0.42) / 0.53)), 8)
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

        // The gaze finds the viewer before the shoulder comes round the corner.
        let age = entranceAge
        let peek = 1 - ease((age - 0.54) / 0.45)
        let cross = ease(age / 0.41)
        let stepIn = ease((age - 0.60) / 0.52)
        let bow = pulse(age, 0.78, 0.155)
        let up = pulse(age, 1.09, 0.139)
        let settleIn = pulse(age, 1.32, 0.17)
        let grin = ease((age - 0.82) / 0.21) * ease((2.02 - age) / 0.62)
        let shy = ease((age - 0.44) / 0.39) * ease((1.68 - age) / 0.53)
        let sweep = 0.45 * (cross - 1) - 0.174 * (1 - stepIn)
        arrival = V(sweep + 0.009 * up, -0.19 * (1 - cross) - 0.061 * peek - 0.029 * bow + 0.009 * up, 0)
        trail = 0.72 * pulse(age, 0.31, 0.17) - 0.38 * pulse(age, 0.56, 0.14)
        trail += 0.86 * pulse(age, 0.98, 0.17) - 0.63 * pulse(age, 1.24, 0.18)
        if age < 1.5 {
            stride = max(stride, 0.84 * pulse(age, 0.70, 0.14))
            stride2 = max(stride2, 0.70 * pulse(age, 0.99, 0.12))
        }
        let relaxed = free * (1 - hug) * (1 - wave) * (1 - ponder) * (1 - delight)
        aside = relaxed * max(shy, 0.88 * pulse(responseAge, 0.86, 0.24))
        chest.z += -0.255 * peek + 0.067 * up - 0.021 * settleIn
        chest.y += 0.36 * peek - 0.20 * grin + 0.13 * focus
        chest.x += 0.165 * bow - 0.050 * up
        head.z += -0.145 * peek + 0.21 * grin - 0.075 * bow + 0.047 * settleIn
        head.y += -0.31 * (1 - ease((age - 0.41) / 0.37)) + 0.187 * grin - 0.105 * focus
        head.x += 0.083 * peek + 0.15 * bow - 0.091 * up
        glance = 0.192 * (1 - ease((age - 0.34) / 0.14))
        surprise = pulse(age, 0.43, 0.145)
        smirk = min(1, grin + 0.47 * peek + relaxed * (0.32 + 0.25 * focus))
        lid = max(ease((age - 0.61) / 0.11) * ease((0.99 - age) / 0.14), 0.26 * (1 - cross))
        squeeze = max(squeeze, lid)
        lift += 0.68 * surprise + 0.34 * grin
        if !speaking { laugh = max(laugh, 0.52 * up + 0.26 * surprise) }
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

    private(set) var table = TablePose()

    /// Compose on a snapshot. Repeated samples never feed back into the idle filters.
    func performing(_ cue: TablePose) -> Performance {
        var p = self
        p.table = cue
        p.chest += cue.chest
        p.head += cue.head
        p.trail += cue.impulse
        p.aside = max(p.aside, cue.cover)
        p.hug = max(p.hug, cue.open)
        p.ponder = max(p.ponder, cue.think)
        p.offer = max(p.offer, cue.palm)
        p.delight = max(p.delight, cue.heart)
        p.smile = max(p.smile, cue.grin)
        p.glance += cue.gaze
        p.laugh = max(p.laugh, cue.mouth)
        p.lift += cue.brow
        return p
    }

    func expression(_ source: RigMotion) -> RigMotion {
        var result = source
        result.jaw = max(result.jaw, laugh)
        result.headX += head.x
        result.headY += head.y
        result.headZ += head.z
        result.blink += squeeze * (1 - result.blink)
        result.rightBlink += squeeze * (1 - result.rightBlink)
        result.eyeY += glance
        result.blink += (1 - result.blink) * (0.21 * smirk - 0.092 * surprise)
        result.rightBlink += (1 - result.rightBlink) * (0.33 * smirk - 0.13 * surprise)
        result.smile = min(1, result.smile + smile + 0.72 * smirk)
        result.brow = min(1, result.brow + lift)
        result.rightBrow = min(1, result.rightBrow + lift * 0.62 - 0.39 * smirk)
        result.blink = max(0, min(1, result.blink + table.squint * (1 - result.blink)))
        result.rightBlink = max(0, min(1, result.rightBlink + max(table.wink, table.squint) * (1 - result.rightBlink)))
        result.rounding = max(result.rounding, table.round)
        result.smile *= 1 - table.round * 0.94
        return result
    }
}

extension Performance {
    // Per-phalanx rotations fitted against the skinned glove and the two vessel profiles.
    private static let shotFlex = [
        V(0.733, 0.220, 0.573), V(0.660, 0.531, 0.604),
        V(0.583, 0.713, 0.457), V(0.443, 0.628, 0.433)
    ]
    private static let bottleFlex = [
        V(0.431, 0.333, 0.286), V(0.448, 0.501, 0.335),
        V(0.484, 0.534, 0.351), V(0.445, 0.440, 0.343)
    ]
    private static let shotThumb = [
        V(0.30318, 0.69311, 0.87213), V(0.44567, -0.23061, 0.55928), V(0.42632, -0.33078, 0.23462)
    ]
    private static let bottleThumb = [
        V(0.66025, -0.79323, -1.26450), V(0.21854, 0.18713, -0.47308), V(-0.00174, 0.01218, 0.13446)
    ]

    /// Each hand has five chains of three joints. Digits run from little finger to thumb.
    /// Local Z flexes across the palm. A diagonal axis through each knuckle fans the fingertips.
    func finger(_ digit: Int, joint: Int, time: Double, left: Bool, pointing: Double, press: Double) -> V {
        let relaxed = freeFinger(digit, joint: joint, time: time, left: left, pointing: pointing, press: press)
        let reach = left ? table.bottle : table.hand
        if reach <= 0 { return relaxed }
        let target: V
        if digit == 4 {
            target = (left ? Self.bottleThumb : Self.shotThumb)[joint]
        } else {
            let angles = (left ? Self.bottleFlex : Self.shotFlex)[digit]
            target = V(0, 0, left ? -angles[joint] : angles[joint])
        }
        let progress = min(1, max(0, (reach - 0.36 - 0.035 * Double(digit)) / 0.43))
        return relaxed + (target - relaxed) * (progress * progress * (3 - 2 * progress))
    }

    private func freeFinger(_ digit: Int, joint: Int, time: Double, left: Bool, pointing: Double, press: Double) -> V {
        let side = left ? 1.0 : -1.0
        let d = Double(digit)
        let segment = Double(joint)
        let phase = time * (2.6 + d * 0.16) - segment * 0.38 - d * 0.67 + side
        let ripple = 0.34 * sin(phase) + 0.13 * sin(1.74 * phase)
        let greet = left ? 0 : wave
        let pleased = left ? 0 : delight
        let cover = left ? 0 : aside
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
        bend += cover * (0.36 + 0.07 * ripple - 0.078 * d - bend)
        bend += hug * (0.1 + 0.06 * ripple - bend)
        let point = digit == 3 ? (knuckle ? 0.085 * press : 0.025 * press) : (1.36 - 0.085 * d + 0.055 * press)
        let flex = (ratio + (knuckle && digit != 3 ? 0.13 * pointing : 0)) * (min(1.22, max(0.015, bend)) * released + point * pointing)
        let fan = 0.043 * cover + 0.16 * hug + 0.022 + 0.112 * greet + 0.076 * show + 0.012 * ripple + 0.029 * flick
        let split = knuckle ? (d - 1.53) * fan * released * 0.7071 : 0
        return V(-split, -side * split, -side * flex)
    }
}
