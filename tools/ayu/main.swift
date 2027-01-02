import Foundation

func expect(_ error: AssistantError, _ operation: () throws -> Void) {
    do {
        try operation()
        fatalError("Expected failure")
    } catch let actual as AssistantError {
        precondition(actual == error)
    } catch {
        fatalError("Unexpected error")
    }
}

let defaults = UserDefaults.standard
let flags = AyuFlag.allCases
precondition(Set(flags.map(\.key)).count == flags.count)
for flag in flags {
    defaults.set(true, forKey: flag.key)
    precondition(flags.filter(\.enabled) == [flag], "Unexpected setting changed with \(flag)")
    defaults.removeObject(forKey: flag.key)
    precondition(!flag.enabled)
}
print("PASS: \(flags.count) independent device settings")

let account: Int64 = 910
let peer: Int64 = 120
for option in AyuFlag.ChatOption.allCases {
    let key = option.key(account: account, peer: peer)
    defaults.set(true, forKey: key)
    precondition(option.enabled(account: account, peer: peer))
    precondition(!option.enabled(account: account, peer: nil))
    precondition(!option.enabled(account: account + 1, peer: peer))
    precondition(!option.enabled(account: account, peer: peer + 1))
    defaults.removeObject(forKey: key)
}
let silenceKeys = [
    AyuFlag.silent.key, AyuFlag.ChatOption.silent.key(account: account, peer: peer),
    AyuFlag.silentGhost.key, AyuFlag.ghost.key, AyuFlag.accountGhostKey(account),
    AyuFlag.chatPrivacyKey(account: account, peer: peer)
]
for mask in 0..<(1 << silenceKeys.count) {
    for (bit, key) in silenceKeys.enumerated() {
        defaults.set(mask & (1 << bit) != 0, forKey: key)
    }
    let all = mask & 1 != 0
    let chat = mask & 2 != 0
    let whenPrivate = mask & 4 != 0
    let globalGhost = mask & 8 != 0
    let accountGhost = mask & 16 != 0
    let chatGhost = mask & 32 != 0
    let globalSilent = all || (whenPrivate && globalGhost)
    let accountSilent = globalSilent || (whenPrivate && accountGhost)
    let chatSilent = accountSilent || chat || (whenPrivate && chatGhost)
    precondition(AyuFlag.silentSend(account: account, peer: peer) == chatSilent)
    precondition(AyuFlag.silentSend(account: account, peer: nil) == accountSilent)
    precondition(AyuFlag.silentSend(account: account, peer: peer + 1) == accountSilent)
    precondition(AyuFlag.silentSend(account: account + 1, peer: peer) == globalSilent)
}
for key in silenceKeys { defaults.removeObject(forKey: key) }
print("PASS: per-chat settings and 64 silent-send combinations across two accounts")

let journal = AyuJournal()
let other = AyuJournal()
let a = AyuJournal.Key(peer: 200, id: 8, global: true)
let b = AyuJournal.Key(peer: 201, id: 8, global: false)
defaults.set(false, forKey: AyuFlag.saveHistory.key)
journal.observe(a, text: "ignored")
defaults.set(true, forKey: AyuFlag.saveHistory.key)
journal.observe(a, text: "first")
journal.observe(a, text: "first")
journal.observe(b, text: "channel")
precondition(journal.history().isEmpty)
journal.observe(a, text: "second")
precondition(journal.history().first?.versions == ["first", "second"])
journal.delete(global: [8], local: [])
precondition(journal.history().count == 1 && journal.history()[0].deleted)
journal.delete(global: [], local: [b])
precondition(journal.history().count == 2 && other.history().isEmpty)
journal.forget(b)
precondition(journal.history().count == 1)
let excessiveMarks = "A" + String(repeating: "\u{301}", count: 10000)
journal.observe(a, text: excessiveMarks)
precondition(journal.history().isEmpty)
journal.hide(b)
precondition(journal.isHidden(b) && !other.isHidden(b))
journal.revealAll()
precondition(!journal.isHidden(b))
for id in 1...310 {
    let key = AyuJournal.Key(peer: 300, id: Int32(id), global: false)
    for version in 1...6 { journal.observe(key, text: String(version)) }
}
precondition(journal.history().count == 300)
precondition(journal.history()[0].versions == ["2", "3", "4", "5", "6"])
defaults.set(false, forKey: AyuFlag.saveHistory.key)
NotificationCenter.default.post(name: AyuFlag.changed, object: nil)
precondition(journal.history().isEmpty)
defaults.set(true, forKey: AyuFlag.ghost.key)
precondition(AyuFlag.noReads.suppressed && AyuFlag.noTyping.suppressed && AyuFlag.noStoriesRead.suppressed)
defaults.removeObject(forKey: AyuFlag.ghost.key)
defaults.removeObject(forKey: AyuFlag.saveHistory.key)
let chatKey = AyuFlag.chatPrivacyKey(account: 7, peer: 8)
defaults.set(true, forKey: chatKey)
defaults.set(true, forKey: AyuFlag.silentGhost.key)
precondition(AyuFlag.silentSend(account: 7, peer: 8))
precondition(!AyuFlag.silentSend(account: 9, peer: 8) && !AyuFlag.silentSend(account: 7, peer: 9))
defaults.removeObject(forKey: chatKey)
defaults.removeObject(forKey: AyuFlag.silentGhost.key)
defaults.set(true, forKey: AyuFlag.saveHistory.key)
defaults.set(true, forKey: AyuFlag.skipEdits.key)
journal.observe(a, text: "initial")
journal.observe(a, text: "latest")
precondition(journal.history().isEmpty)
journal.delete(global: [8], local: [])
precondition(journal.history().first?.versions == ["latest"])
defaults.removeObject(forKey: AyuFlag.skipEdits.key)
defaults.set(true, forKey: AyuFlag.skipDeletes.key)
journal.observe(b, text: "new")
journal.delete(global: [], local: [b])
defaults.removeObject(forKey: AyuFlag.skipDeletes.key)
precondition(journal.history().count == 1)
journal.clear()
defaults.removeObject(forKey: AyuFlag.saveHistory.key)
print("PASS: per-account chat privacy, silent mode, independent deletion and edit history")
let filters = AyuFlag.filters("  Акция \n\ncoffee ")
precondition(AyuFlag.matches("АКЦИЯ!", rules: filters, zalgo: false))
precondition(!AyuFlag.matches("café 🖤", rules: filters, zalgo: true))
precondition(AyuFlag.matches("A" + String(repeating: "\u{301}", count: 6), rules: [], zalgo: true))
precondition(AyuFlag.filters(String(repeating: "rule\n", count: 90)).count == 64)

let turns = try AssistantClient.context(history: (0..<10).map {
    AssistantTurn(role: $0 % 2 == 0 ? "user" : "assistant", content: String($0))
}, prompt: "Привет")
precondition(turns.count == 8 && turns.first?.role == "system" && turns[1].content == "4")
let request = try AssistantClient.request(key: "unit-test", messages: turns)
precondition(request.url?.host == "api.openai.com" && request.httpMethod == "POST")
let payload = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
precondition(payload["store"] as? Bool == false && payload.count == 4)
precondition(request.value(forHTTPHeaderField: "Authorization") == "Bearer unit-test")
let body = Data(#"{"choices":[{"message":{"role":"assistant","content":"Привет!"}}]}"#.utf8)
let answer = try AssistantClient.decode(status: 200, data: body)
precondition(answer == "Привет!")
expect(.credentials) { _ = try AssistantClient.request(key: "", messages: turns) }
expect(.limit) { _ = try AssistantClient.decode(status: 429, data: body) }
expect(.credentials) { _ = try AssistantClient.decode(status: 401, data: body) }
expect(.empty) { _ = try AssistantClient.decode(status: 200, data: Data(#"{"choices":[]}"#.utf8)) }
expect(.longInput) { _ = try AssistantClient.context(history: [], prompt: String(repeating: "a", count: 4001)) }
expect(.longInput) { _ = try AssistantClient.context(history: [], prompt: excessiveMarks) }
let largeHistory = [AssistantTurn(role: "user", content: excessiveMarks), AssistantTurn(role: "assistant", content: "Ok")]
let trimmed = try AssistantClient.context(history: largeHistory, prompt: String(repeating: "я", count: 2000))
precondition(trimmed.count == 2 && trimmed.last?.role == "user")
print("PASS: privacy, journal, filters, AI payload, limits, response parsing")

for fps in [24, 30, 60, 120] {
    var rig = RigMotion()
    var blink = 0.0
    var voice = 0.0
    var turn = 0.0
    var hair = 0.0
    for frame in 0..<(fps * 9) {
        let t = Double(frame) / Double(fps)
        let speaking = t >= 3 && t < 6
        rig.update(time: t, dt: 1 / Double(fps), lookX: t < 2 ? 1 : 0, lookY: t < 2 ? -0.5 : 0,
                   tapAge: t, wordAge: t.truncatingRemainder(dividingBy: 0.35), thinking: t < 3, speaking: speaking)
        precondition((0...1).contains(rig.jaw) && (0...1).contains(rig.blink) && (0...1).contains(rig.smile))
        precondition(abs(rig.headX) <= 0.2 && abs(rig.headY) <= 0.23 && abs(rig.hair) < 0.4)
        blink = max(blink, rig.blink)
        voice = max(voice, rig.jaw)
        turn = max(turn, rig.headY)
        hair = max(hair, abs(rig.hair))
    }
    precondition(blink > 0.85 && voice > 0.55 && turn > 0.2 && hair > 0.06)
    precondition(rig.jaw < 0.001)
}
print("PASS: skeleton motion and face weights at 24/30/60/120 fps")

precondition(AssistantAction.parse("Открой настройки ТГ!") == .settings)
precondition(AssistantAction.parse("Измени имя на Саша") == .firstName("Саша"))
precondition(AssistantAction.parse("включи режим призрака") == .option("режим призрака", true))
precondition(AssistantAction.parse("Объясни простыми словами\n«измени имя на Саша»") == nil)
precondition(AssistantAction.parse("отправь всем") == nil)
precondition(AssistantAction.parse("не открывай настройки") == nil)
precondition(AssistantAction.about("тест").confirmation != nil)
var face = RigMotion()
face.blink = 1
face.jaw = 1
precondition(face.faceOffset("fsblinkup").y == 0.05 && face.faceOffset("fsspeakdown").y == -0.03)
print("PASS: local commands, confirmations, face joint offsets")
precondition(AssistantGesture(age: 0).yaw == 0)
precondition(AssistantGesture(age: 0.55).yaw > 2.8 && AssistantGesture(age: 0.55).press == 0)
precondition(AssistantGesture(age: 0.80).press > 0.99 && AssistantGesture(age: 0.80).reach == 1)
precondition(AssistantGesture(age: 0.96).press == 0)
print("PASS: turn, reach, press and release order")
var wink = RigMotion()
for i in 0...90 {
    let t = Double(i) / 60
    wink.update(time: t, dt: 1.0 / 60, lookX: 0, lookY: 0, tapAge: t, wordAge: t, thinking: false, speaking: true)
    precondition((0...1).contains(wink.rightBlink))
    if i == 15 {
        precondition(wink.rightBlink > 0.98 && wink.blink < 0.32)
        precondition(wink.faceOffset("fssmileup").y > 0.009)
    }
}
precondition(wink.jaw < 0.001)
print("PASS: independent wink, cheek movement and speech pause")
for id in Array(223...296) + Array(56...91) {
    let samples = (0..<192).map { step -> SIMD3<Double> in
        let motion = SecondaryMotion(time: Double(step) / 24, momentum: 0, emphasis: 0, tilt: 0)
        return motion.angles(id)
    }
    precondition(samples.contains { $0 != samples[0] })
    for (a,b) in zip(samples, samples.dropFirst() + [samples[0]]) {
        for k in 0...2 { precondition(abs(a[k] - b[k]) < 0.02 && abs(a[k]) < 0.7) }
    }
}
print("PASS: hair strands, 16 skirt panels and 10 tail joints across the loop seam")
precondition(AssistantAction.parse("Открой чёрный список") == .section("privacy/blocked"))
precondition(AssistantAction.parse("Найди в чатах Подъезд") == .searchFor("Подъезд"))
precondition(AssistantAction.parse("открой избранное") == .saved)
for key in AssistantAction.options.keys {
    precondition(AssistantAction.parse("Включи " + key) == .option(key, true))
    precondition(AssistantAction.parse("Выключи " + key)?.confirmation != nil)
}
for (key, path) in AssistantAction.destinations {
    precondition(AssistantAction.parse("Открой " + key) == .section(path))
}
print("PASS: exported Telegram destinations and Ayu commands")
for (request, expected) in [
    ("Фам, поменяй имя на Саша", AssistantAction.firstName("Саша")),
    ("Смени фамилию на Иванова", .lastName("Иванова")),
    ("Поставь био: Ушла на обед!", .about("Ушла на обед!")),
    ("Выключи призрака здесь", .accountGhost(false)),
    ("Включи журнал текста", .option("журнал текста", true))
] {
    let command = AssistantAction.parse(request)
    precondition(command == expected && command?.confirmation != nil)
    for suggestion in ["Предложи ответ на сообщение", "Сократи текст", "Переведи на русский", "Объясни простыми словами"] {
        precondition(AssistantAction.parse(suggestion + "\n«" + request + "»") == nil)
    }
}
print("PASS: profile and privacy confirmations, quoted message prompts")
defaults.set(true, forKey: AyuFlag.accountGhostKey(700))
defaults.set(true, forKey: AyuFlag.silentGhost.key)
for flag in [AyuFlag.noOnline, .noReads, .noStoriesRead, .noTyping, .noUpload] {
    precondition(flag.suppressed(account: 700) && !flag.suppressed(account: 701))
}
precondition(AyuFlag.silentSend(account: 700, peer: 800))
precondition(!AyuFlag.silentSend(account: 701, peer: 800))
defaults.removeObject(forKey: AyuFlag.accountGhostKey(700))
defaults.removeObject(forKey: AyuFlag.silentGhost.key)
print("PASS: account-specific ghost controls and silent mode")
precondition(AssistantAction.parse("Фам, пожалуйста, открой настройки") == .settings)
precondition(AssistantAction.parse("Включи призрака здесь") == .accountGhost(true))
precondition(AssistantAction.accountGhost(true).confirmation != nil)
let chatJournal = AyuJournal(account: 801)
defaults.set(true, forKey: AyuFlag.saveHistory.key)
for message in [a,b] {
    chatJournal.observe(message, text: "Version 1")
    chatJournal.observe(message, text: "Version 2")
}
precondition(chatJournal.history().count == 2)
chatJournal.excludeChat(a.peer, excluded: true)
chatJournal.observe(a, text: "Version 3")
chatJournal.observe(a, text: "Version 4")
precondition(chatJournal.history().map(\.key) == [b])
chatJournal.excludeChat(a.peer, excluded: false)
defaults.removeObject(forKey: AyuFlag.saveHistory.key)
let oneChat = AyuFlag.ChatOption.silent.key(account: 801, peer: 21)
defaults.set(true, forKey: oneChat)
precondition(AyuFlag.silentSend(account: 801, peer: 21) && !AyuFlag.silentSend(account: 802, peer: 21))
defaults.removeObject(forKey: oneChat)
print("PASS: local chat overrides, exclusion removes old entries and prevents new ones")

for fps in [24, 30, 60, 120] {
    var performance = Performance()
    let step = 1.0 / Double(fps)
    var start = [SIMD3<Double>]()
    var changed = Set<Int>()
    for i in 0..<(fps * 8) {
        let t = Double(i) * step
        let age = t - 5
        let action = AssistantGesture(age: age)
        let before = performance.ponder
        performance.update(time: t, dt: step, tapAge: t, wordAge: t.truncatingRemainder(dividingBy: 0.4),
                           listening: t < 1.7, composing: false, thinking: t >= 1.7 && t < 3.2,
                           speaking: t >= 3.2 && t < 5, acting: t >= 5 && t < 6.1, towardsLeft: false)
        precondition(abs(performance.ponder - before) < 4.1 * step)
        if i == fps { precondition(performance.wave > 0.94) }
        if i == fps * 3 { precondition(performance.ponder > 0.98) }
        if i == fps * 4 { precondition(performance.offer > 0.42 && performance.ponder < 0.04) }
        if i == fps * 6 { precondition(performance.offer < 0.01 && performance.hip < 0.01) }
        for index in 0..<30 {
            let digit = (index / 3) % 5
            let left = index >= 15
            let finger = performance.finger(digit, joint: index % 3, time: t, left: left,
                pointing: left || t > 6.1 ? 0 : action.reach, press: action.press)
            for k in 0...2 { precondition(finger[k].isFinite && abs(finger[k]) < 1.45) }
            if i == 0 { start.append(finger) }
            if abs(start[index].z - finger.z) > 0.03 { changed.insert(index) }
            if !left && action.press > 0.9 {
                if digit == 3 { precondition(abs(finger.z) < 0.06) }
                if digit < 3 { precondition(abs(finger.z) > 0.58) }
            }
        }
    }
    precondition(changed.count == 30)
}
print("PASS: reaction transitions and independent motion of 30 finger joints at four frame rates")

for fps in [24, 30, 60, 120] {
    var pose = Performance()
    var release = GestureRelease()
    release.hold(yaw: -2.83, reach: 1)
    let step = 1.0 / Double(fps)
    var last = -2.83
    for i in 0..<(8 * fps) {
        let t = Double(i) * step
        let result = release.advance(dt: step)
        precondition(result.yaw <= 0 && result.yaw >= last && result.yaw - last < 8 * step)
        if i >= fps { precondition(result.reach == 0 && result.yaw == 0) }
        last = result.yaw
        pose.update(time: t, dt: step, tapAge: 100, wordAge: 100, listening: false, composing: false,
                    thinking: false, speaking: false, acting: false, towardsLeft: false,
                    responseAge: t >= 2 ? t - 2 : 100, hugAge: t >= 4 ? t - 4 : 100)
        precondition(pose.wave == 0 && abs(pose.offset.x) <= 0.0061)
        if t < 2 { precondition(pose.delight == 0 && pose.hug == 0 && pose.head == SIMD3(0, -0.046, 0)) }
        if i == 5 * fps / 2 { precondition(pose.delight > 0.95 && pose.squeeze > 0.99 && pose.hug == 0) }
        if i == 5 * fps { precondition(pose.hug > 0.99 && pose.laugh > 0.65) }
        if i == 7 * fps { precondition(pose.hug < 0.001 && pose.delight < 0.001) }
    }
}
precondition(Articulation("о").sample(at: 0.08).round > 0.9)
precondition(Articulation("а").sample(at: 0.08).open > Articulation("и").sample(at: 0.08).open)
precondition(Articulation("Пока").sample(at: 0.02).open == 0)
precondition(Articulation("Пока").sample(at: 0.26).round == 0)
precondition(Articulation("Пока").sample(at: 1).open == 0)
print("PASS: steady idle, smile and embrace cues, smooth return and vowel articulation")

let accountFlags: [AyuFlag] = [.noReads, .noStoriesRead, .noOnline, .noTyping, .noUpload]
for option in accountFlags {
    defaults.set(true, forKey: option.accountKey(103))
    for flag in accountFlags {
        precondition(flag.suppressed(account: 103) == (option == flag))
        precondition(!flag.suppressed(account: 104))
    }
    defaults.set(false, forKey: option.accountKey(103))
    defaults.set(true, forKey: option.key)
    precondition(option.suppressed(account: 103) && option.suppressed(account: 104))
    defaults.removeObject(forKey: option.accountKey(103))
    defaults.removeObject(forKey: option.key)
}
for mask in 0..<8 {
    let keys = [AyuFlag.ghost, .silent, .silentGhost].map { $0.accountKey(103) }
    for (bit, key) in keys.enumerated() { defaults.set(mask & (1 << bit) != 0, forKey: key) }
    precondition(AyuFlag.silentSend(account: 103, peer: nil) == ((mask & 2 != 0) || (mask & 5 == 5)))
    precondition(!AyuFlag.silentSend(account: 104, peer: nil))
    for key in keys { defaults.removeObject(forKey: key) }
}
print("PASS: independent account privacy, global priority and per-account silent conditions")

for fps in [24, 30, 60, 120] {
    var pose = Performance()
    let dt = 1.0 / Double(fps)
    var previousX = -0.624
    for i in 0...fps * 4 {
        let age = Double(i) * dt
        pose.update(time: age, dt: dt, tapAge: 100, wordAge: 100, listening: false, composing: age > 1.5,
                    thinking: false, speaking: false, acting: false, towardsLeft: false, entranceAge: age)
        precondition(abs(pose.arrival.x - previousX) < 1.72 * dt)
        previousX = pose.arrival.x
        precondition(pose.wave == 0 && pose.hug == 0)
        if i == 0 { precondition(pose.arrival.x < -0.6 && pose.arrival.y < -0.18) }
        if i == fps / 2 { precondition(pose.arrival.x < -0.15 && pose.chest.z < -0.21) }
        if i == fps { precondition(pose.aside > 0.9 && pose.smile < 0.1) }
        if i >= 2 * fps { precondition(abs(pose.arrival.x) < 0.001 && pose.aside == 0) }
    }
}
print("PASS: entry, hold, hand to lips, settle without a repeated greeting")

for fps in [24, 30, 60, 120] {
    for cue in TableReaction.allCases {
        var seen = false
        for frame in 0...3 * fps {
            let t = Double(frame) / Double(fps)
            let pose = TablePose(cue, age: t)
            let face = Performance().performing(pose).expression(RigMotion())
            for value in [pose.hand, pose.fill, pose.sip, pose.prop, pose.raise, pose.tilt, pose.bottle, pose.bottleLift, pose.flow, pose.bottleVisible, face.blink, face.rightBlink, face.jaw] {
                precondition(value.isFinite && value >= 0 && value <= 1.001)
            }
            if pose.prop > 0.1 { precondition(pose.hand > 0.93) }
            if pose.bottleVisible > 0.1 { precondition(pose.bottle > 0.93) }
            if pose.flow > 0 {
                precondition(pose.prop == 1 && pose.bottleVisible == 1 && pose.tilt == 1)
                precondition(pose.carry == 1 && pose.raise == 1 && pose.bottleLift == 1)
            }
            if abs(pose.head.x) + abs(pose.head.y) + abs(pose.head.z) > 0.051 { seen = true }
            if t == 3 { precondition(pose.prop == 0 && pose.head == .zero) }
        }
        precondition(seen)
    }
    var director = IdleDirector()
    for i in 0...fps * 25 {
        let t = Double(i) / Double(fps)
        let playing = director.sample(at: t, enabled: true, busy: t >= 8.25 && t < 19)
        if t < 4.2 { precondition(playing.weight == 0) }
        if t >= 7.72 && t < 8.23 { precondition(playing.flow == 1 && playing.prop == 1) }
        if t > 8.36 && t < 19 { precondition(playing.flow == 0) }
        if t > 9.2 && t < 24.3 { precondition(playing.bottle == 0 && playing.bottleVisible == 0 && playing.prop == 0 && playing.hand == 0 && playing.weight == 0) }
        if t > 24.95 { precondition(playing.weight > 0) }
    }
    var disabled = IdleDirector()
    for i in 0...fps * 16 {
        let value = disabled.sample(at: Double(i) / Double(fps), enabled: false, busy: false)
        precondition(value.weight == 0)
    }
}
print("PASS: 17 skits, two-hand pour, grip, sip, interruption, held draft and idle resumption at four frame rates")

for fps in [24, 30, 60, 120] {
    var director = IdleDirector()
    var full = false, consumed = false
    for i in 0...10 * fps {
        let t = Double(i) / Double(fps)
        let v = director.sample(at: t, enabled: false, busy: false, requested: .pour, id: 1)
        if t > 1.1 && t < 3.35 { precondition(v.prop == 1 && v.fill < 0.02) }
        if t > 4.4 && t < 6.9 { precondition(v.fill > 0.92 && v.flow == 0); full = true }
        if v.sip > 0 { precondition(full && v.bottleVisible == 0 && v.flow == 0) }
        if t > 7.65 && t < 8.0 { precondition(v.fill < 0.02); consumed = true }
        let stopped = v.stowing(after: 0.83)
        precondition(stopped.bottleVisible == 0 && stopped.flow == 0 && stopped.prop == 0)
    }
    precondition(full && consumed)
}
print("PASS: empty glass, fill, bottle returned, sip, empty again and clean cancellation")

for cancel in [false, true] {
    var director = IdleDirector()
    for i in 0...600 {
        let t = Double(i) / 60
        let switchNow = i >= 480
        let v = director.sample(at: t, enabled: !switchNow, busy: false,
                                requested: cancel ? nil : .stretch, id: switchNow ? 1 : 0)
        if i == 480 { precondition(v.flow == 1) }
        if i >= 485 { precondition(v.flow == 0) }
        if i >= 531 { precondition(v.prop == 0 && v.bottleVisible == 0) }
        if i == 600 { precondition(cancel ? v.weight == 0 : v.open > 0.8) }
    }
}
print("PASS: disabling autoplay or choosing another skit safely releases both props")

// The glove should remain fixed in prop space even when a blink or breath changes the pose.
for cue in [TableReaction.pour, .toast, .sip, .sour] {
    for left in [false, true] {
        var baseline: [SIMD3<Double>]?
        for frame in 0..<360 {
            let time = Double(frame) / 120
            let skit = TablePose(cue, age: time)
            guard (left ? skit.bottleVisible : skit.prop) > 0 else { continue }
            let pose = Performance().performing(skit)
            let angles = (0..<15).map { i in
                pose.finger(i / 3, joint: i % 3, time: time, left: left, pointing: 0, press: 0)
            }
            if let baseline {
                for (a, b) in zip(angles, baseline) {
                    let d = a - b
                    precondition(abs(d.x) + abs(d.y) + abs(d.z) < 0.00001)
                }
            } else {
                baseline = angles
            }
        }
        precondition((baseline != nil) == (!left || cue == .pour))
    }
}
print("PASS: both fitted grips stay stable through the pour, toast, sip and sour reaction")
