import Foundation

/// Optional performances scoped to the normalized Femme rig. They don't invoke Telegram commands.
enum TableReaction: String, CaseIterable {
    case toast = "За удачу!"
    case sip = "Проба напитка"
    case sour = "Кисло!"
    case bluff = "Блеф"
    case giggle = "Хитрый смешок"
    case surprise = "Неожиданный ход"
    case doubt = "Подозрение"
    case dare = "Твой ход"
    case win = "Победа"
    case bow = "Поклон"
    case pour = "Налить и выпить"
    case doze = "Задремала"
    case stretch = "Потянуться"
    case whisper = "По секрету"
    case yawn = "Сдержать зевок"
    case tail = "Поймать хвост взглядом"
    case invite = "Ещё партию?"

    var duration: Double {
        switch self {
        case .pour: return 10
        case .sip, .toast, .sour: return 5.2
        case .doze, .stretch, .whisper, .yawn, .tail, .invite: return 4
        default: return 3.65
        }
    }
}

struct TablePose {
    typealias V = SIMD3<Double>
    var head = V.zero, chest = V.zero
    var raise = 0.0, hand = 0.0, sip = 0.0, prop = 0.0, fill = 1.0
    var carry = 0.0, bottle = 0.0, bottleLift = 0.0, tilt = 0.0
    var flow = 0.0, bottleVisible = 0.0
    var cover = 0.0, open = 0.0, think = 0.0, palm = 0.0, heart = 0.0
    var grin = 0.0, mouth = 0.0, squint = 0.0, wink = 0.0, brow = 0.0
    var gaze = 0.0, round = 0.0, impulse = 0.0, weight = 0.0

    init(_ cue: TableReaction? = nil, age t: Double = 100) {
        guard let cue, t >= 0, t < 3 else { return }
        func ease(_ x: Double) -> Double {
            let v = min(1, max(0, x))
            return v * v * (3 - 2 * v)
        }
        func span(_ start: Double, _ top: Double, _ hold: Double, _ end: Double) -> Double {
            ease((t - start) / (top - start)) * ease((end - t) / (end - hold))
        }
        func beat(_ when: Double, _ width: Double) -> Double {
            let x = (t - when) / width
            return exp(-x * x)
        }
        let act = span(0, 0.48, 2.04, 2.86)
        let accent = span(0.26, 0.57, 1.58, 2.34)
        let prep = beat(0.29, 0.16) * act
        let hit = beat(0.63, 0.16) * act
        weight = act
        impulse = 0.43 * prep - 0.64 * hit + 0.27 * beat(0.92, 0.21)
        switch cue {
        case .toast, .sip, .sour:
            hand = span(0.03, 0.41, 2.58, 2.97)
            raise = span(0.43, 0.89, 2.11, 2.55)
            prop = span(0.37, 0.43, 2.56, 2.62)
            let drink = cue != .toast
            if drink {
                sip = span(0.99, 1.28, 1.58, 1.93)
                fill = 1 - 0.87 * ease((t - 1.25) / 0.35)
            }
            gaze = -0.19 * span(0.18, 0.37, 0.68, 0.91)
            let sour = cue == .sour ? span(1.69, 1.86, 2.20, 2.64) : 0
            let shake = sour * (beat(1.78, 0.07) - beat(1.96, 0.09) + 0.46 * beat(2.15, 0.09))
            head = V(0.063 * prep - 0.22 * sip + 0.21 * sour, -0.11 * accent + 0.27 * shake, 0.13 * (accent - sip) - 0.18 * sour)
            chest = V(0.105 * sour, -0.10 * hand, -0.048 * hit)
            let fetch = hand * (1 - raise)
            head.y -= 0.31 * fetch
            chest.z += 0.115 * fetch
            wink = drink ? 0 : span(0.71, 0.81, 1.05, 1.32)
            squint = max(sip, sour)
            grin = drink ? max(0, act - sip - sour) : act
            mouth = 0.2 * sip + 0.66 * sour + 0.49 * hit
            round = max(sip, sour)
            brow = 0.54 * hit - 0.56 * sour
            impulse += shake
        case .pour:
            // Three beats in ten seconds. Both wrists settle before the stream starts.
            hand = span(0.04, 0.31, 2.72, 2.98)
            prop = span(0.29, 0.32, 2.71, 2.75)
            raise = span(0.32, 0.58, 2.43, 2.71)
            carry = span(0, 0.27, 1.66, 1.94)
            bottle = span(0.34, 0.61, 1.66, 1.88)
            bottleVisible = span(0.59, 0.62, 1.65, 1.69)
            bottleLift = span(0.62, 0.85, 1.45, 1.66)
            tilt = span(0.83, 1.01, 1.29, 1.48)
            flow = span(1.01, 1.04, 1.25, 1.29)
            sip = span(1.98, 2.13, 2.28, 2.42)
            fill = 0.01 + 0.93 * ease((t - 1.024) / 0.26) - 0.93 * ease((t - 2.105) / 0.18)
            let fetch = span(0.01, 0.21, 0.28, 0.47)
            let find = span(0.32, 0.5, 0.63, 0.88)
            let watch = span(0.7, 0.94, 1.42, 1.68)
            let lift = span(1.66, 1.81, 1.96, 2.09)
            let gulp = beat(2.31, 0.055)
            let sigh = beat(2.49, 0.11)
            gaze = -0.22 * fetch + 0.19 * span(0.29, 0.35, 0.61, 0.73) - 0.1 * watch
            head.x = 0.14 * watch - 0.22 * sip + 0.17 * sigh - 0.04 * gulp
            head.y = -0.31 * fetch + 0.34 * find - 0.11 * (watch + sip)
            head.z = 0.09 * watch - 0.14 * lift + 0.17 * sigh
            chest = V(0.066 * sigh, -0.10 * hand + 0.19 * find, 0.11 * (fetch - find))
            brow = 0.4 * find + 0.78 * lift - 0.29 * gulp
            squint = 0.28 * watch - 0.14 * lift + span(2.06, 2.12, 2.36, 2.53)
            grin = 0.64 * watch + lift + 0.79 * span(2.45, 2.58, 2.71, 2.92)
            mouth = 0.24 * sip + 0.57 * sigh
            round = sip
            wink = span(2.57, 2.62, 2.66, 2.74)
            impulse = 0.32 * find - 0.49 * lift + 0.54 * gulp - 0.47 * sigh
        case .doze:
            let nod = span(0.19, 1.13, 1.69, 1.95)
            let jolt = beat(1.99, 0.13)
            head = V(0.32 * nod - 0.14 * jolt, 0.12 * jolt, 0.18 * nod)
            chest.x = 0.13 * nod - 0.066 * jolt
            think = span(0, 0.46, 1.71, 2.27)
            squint = span(0.41, 0.89, 1.82, 1.93) + beat(2.21, 0.055)
            mouth = 0.36 * jolt
            brow = 0.85 * jolt
            impulse = -0.85 * jolt
        case .stretch:
            open = span(0.22, 1.02, 1.49, 2.36)
            chest = V(0.08 * prep - 0.13 * open, 0, 0.082 * accent)
            head = V(-0.15 * open, 0.18 * act, -0.2 * beat(1.48, 0.47))
            squint = span(0.56, 0.99, 1.56, 2.26)
            grin = open
            mouth = 0.38 * beat(1.9, 0.27)
        case .whisper:
            cover = span(0.41, 0.76, 1.91, 2.32)
            gaze = -0.23 * span(0, 0.09, 0.37, 0.55)
            chest = V(0.14 * accent, -0.19 * act, 0.09 * accent)
            head = V(-0.075 * act, 0.18 * accent, 0.17 * act)
            mouth = 0.39 * beat(0.94, 0.12) + 0.23 * beat(1.21, 0.095) + 0.48 * beat(1.48, 0.15)
            grin = span(1.55, 1.9, 2.14, 2.62)
            wink = beat(2.06, 0.13)
        case .yawn:
            cover = span(0.21, 0.71, 1.89, 2.52)
            mouth = span(0.42, 1.17, 1.51, 2.07)
            head = V(-0.22 * mouth + 0.14 * beat(2.12, 0.24), 0.077 * act, -0.098 * mouth)
            chest.x = -0.055 * mouth + 0.088 * beat(2.09, 0.23)
            squint = span(0.36, 0.84, 1.83, 2.25)
            round = mouth
            brow = 0.52 * mouth
        case .tail:
            let turn = span(0.21, 0.68, 1.53, 2.43)
            palm = 0.78 * span(0, 0.51, 2.04, 2.84)
            gaze = -0.25 * span(0, 0.17, 1.57, 1.79)
            head = V(0.23 * turn, -0.54 * turn, -0.14 * beat(1.34, 0.28))
            chest = V(0, -0.39 * turn, 0.085 * act)
            brow = 0.74 * hit
            grin = span(1.22, 1.73, 2.12, 2.66)
            impulse = 0.87 * hit - 0.72 * beat(1.76, 0.25)
        case .invite:
            let nod = beat(1.12, 0.15) + 0.67 * beat(1.52, 0.13)
            palm = span(0.26, 0.74, 1.64, 2.2)
            heart = span(1.9, 2.29, 2.55, 2.97)
            head = V(0.135 * nod - 0.09 * accent, -0.13 * act, 0.18 * heart)
            chest.y = -0.21 * palm
            brow = 0.54 * palm
            grin = act
            impulse = 0.53 * nod
        case .bluff:
            cover = span(0.18, 0.81, 1.41, 2.32)
            head = V(0.093 * act, -0.31 * accent, 0.166 * act)
            chest = V(0.07 * act, 0.19 * act, -0.048 * act)
            gaze = 0.23 * span(0.04, 0.21, 0.98, 1.13)
            squint = 0.34 * accent
            wink = span(1.24, 1.36, 1.6, 1.81)
            grin = act
            brow = 0.63 * accent
        case .giggle:
            let chuckle = beat(0.76, 0.10) + 0.76 * beat(1.08, 0.086) + 0.47 * beat(1.52, 0.13)
            cover = act
            chest.x = 0.083 * act + 0.057 * chuckle
            head = V(-0.15 * chuckle, 0.082 * act, -0.14 * accent)
            squint = span(0.44, 0.54, 1.48, 1.85)
            mouth = 0.21 * act + 0.61 * chuckle
            grin = act
            impulse += 0.32 * chuckle
        case .surprise:
            open = 0.74 * span(0.24, 0.58, 1.17, 1.87)
            head.x = 0.16 * prep - 0.13 * accent
            chest.x = -0.13 * hit
            brow = 0.86 * accent
            mouth = 0.61 * accent
            round = act
            squint = -0.16 * accent
            heart = span(1.52, 1.89, 2.15, 2.71)
        case .doubt:
            think = act
            gaze = -0.228 * span(0, 0.14, 0.89, 1.12) + 0.16 * span(1.15, 1.26, 1.63, 1.88)
            head = V(0.065 * act, -0.19 * accent, -0.18 * act)
            chest = V(0.095 * accent, 0.15 * act, 0.024 * accent)
            brow = 0.73 * act
            squint = 0.48 * accent
        case .dare:
            palm = span(0.28, 0.73, 1.96, 2.73)
            head = V(-0.15 * accent + 0.115 * beat(1.36, 0.18), 0.14 * act, 0.12 * accent)
            chest = V(0.073 * act, -0.30 * accent, 0.025 * act)
            brow = 0.56 * accent
            grin = act
            wink = span(1.27, 1.42, 1.57, 1.84)
        case .win:
            open = span(0.29, 0.63, 1.65, 2.4)
            head = V(0.17 * prep - 0.17 * accent, 0.08 * act, -0.14 * act)
            chest = V(0.11 * prep - 0.069 * hit, 0, 0.043 * accent)
            mouth = 0.80 * accent
            grin = act
            squint = span(0.52, 0.68, 1.46, 1.73)
        case .bow:
            let bend = span(0.36, 0.91, 1.25, 2.02)
            heart = act
            head = V(0.174 * bend - 0.086 * beat(2.04, 0.17), 0, 0.10 * act)
            chest = V(0.34 * bend, -0.18 * act, 0.054 * bend)
            squint = span(0.26, 0.47, 1.49, 1.81)
            grin = act
            impulse = 0.72 * beat(0.78, 0.21) - 0.65 * beat(1.97, 0.23)
        }
    }
}

/// Owns the accessory until the hand has put it down. Never resume a cancelled skit.
struct IdleDirector {
    private var next = 4.2
    private var started = 0.0
    private var selection: TableReaction?
    private var order: [TableReaction] = [.pour]
    private var last: TableReaction?
    private var manual = false
    private var queued: TableReaction?
    private var cueID = 0
    private var interrupted: Double?
    private var held = TablePose()
    private var previousTime = 0.0

    mutating func sample(at time: Double, enabled: Bool, busy: Bool,
                         requested: TableReaction? = nil, id: Int = 0) -> TablePose {
        if time - previousTime > 0.65 || time < previousTime {
            selection = nil
            queued = nil
            interrupted = nil
            next = time + 4.2
        }
        previousTime = time
        if id != cueID {
            cueID = id
            if !busy { queued = requested }
        }
        if busy { queued = nil }
        if busy || !enabled { next = time + 5.5 }
        // Finish releasing both props before switching to a manually selected animation.
        if selection != nil && (busy || queued != nil || (!enabled && !manual)) {
            interrupted = time
            selection = nil
        }
        if let stop = interrupted {
            let age = time - stop
            if age < 0.83 {
                return held.stowing(after: age)
            }
            interrupted = nil
        }
        if let queued {
            self.queued = nil
            selection = queued
            if order == [queued] { order.removeAll() }
            manual = true
            started = time
        } else if !busy && enabled && selection == nil && time >= next {
            manual = false
            if order.isEmpty {
                order = TableReaction.allCases.shuffled()
                if order.last == last { order.swapAt(0, order.count - 1) }
            }
            selection = order.popLast()
            started = time
        }
        guard let selection else { return TablePose() }
        let duration = selection.duration
        let age = time - started
        if age >= duration {
            last = selection
            self.selection = nil
            next = time + Double.random(in: 6.0...13.0)
            return TablePose()
        }
        held = TablePose(selection, age: age * 3 / duration)
        return held
    }
}

extension TablePose {
    func stowing(after t: Double) -> TablePose {
        func fall(_ start: Double, _ duration: Double) -> Double {
            let v = min(1, max(0, (t - start) / duration))
            return (1 - v) * (1 - v) * (1 + 2 * v)
        }
        let fade = fall(0, 0.26)
        var v = self
        v.head *= fade
        v.chest *= fade
        v.hand *= fall(0.52, 0.31)
        v.sip *= fall(0, 0.21)
        v.raise *= fall(0.10, 0.4)
        v.prop *= fall(0.49, 0.05)
        v.flow *= fall(0, 0.06)
        v.tilt *= fall(0.06, 0.19)
        v.bottleLift *= fall(0.23, 0.27)
        v.bottleVisible *= fall(0.49, 0.05)
        v.bottle *= fall(0.52, 0.31)
        v.cover *= fade
        v.open *= fade
        v.think *= fade
        v.palm *= fade
        v.heart *= fade
        v.grin *= fade
        v.mouth *= fade
        v.squint *= fade
        v.wink *= fade
        v.brow *= fade
        v.gaze *= fade
        v.round *= fade
        v.impulse *= fade
        v.weight *= fade
        return v
    }
}
