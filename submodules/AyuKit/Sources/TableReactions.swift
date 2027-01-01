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
}

struct TablePose {
    typealias V = SIMD3<Double>
    var head = V.zero, chest = V.zero
    var raise = 0.0, hand = 0.0, sip = 0.0, prop = 0.0, fill = 1.0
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
    private var order: [TableReaction] = [.sip]
    private var last: TableReaction?
    private var cueID = 0
    private var interrupted: Double?
    private var held = TablePose()
    private var previousTime = 0.0

    mutating func sample(at time: Double, enabled: Bool, busy: Bool,
                         requested: TableReaction? = nil, id: Int = 0) -> TablePose {
        if time - previousTime > 0.65 || time < previousTime {
            selection = nil
            interrupted = nil
            next = time + 4.2
        }
        previousTime = time
        if id != cueID {
            cueID = id
            if !busy, let requested {
                selection = requested
                started = time
                interrupted = nil
            }
        }
        if busy || !enabled {
            next = time + 5.5
            if busy, selection != nil, interrupted == nil {
                interrupted = time
                selection = nil
            }
        }
        if let stop = interrupted {
            let age = time - stop
            if age < 0.83 {
                return held.stowing(after: age)
            }
            interrupted = nil
        }
        if !busy && enabled && selection == nil && time >= next {
            if order.isEmpty {
                order = TableReaction.allCases.shuffled()
                if order.last == last { order.swapAt(0, order.count - 1) }
            }
            selection = order.popLast()
            started = time
        }
        guard let selection else { return TablePose() }
        let duration = selection == .sip || selection == .toast || selection == .sour ? 5.2 : 3.65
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
