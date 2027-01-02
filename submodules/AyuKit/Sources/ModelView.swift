import Foundation
import SceneKit
import simd
import UIKit
import SwiftUI
import UniformTypeIdentifiers

/// Optional, device-local USDZ viewer. Loads a local file or a personalized bundle.
@MainActor
final class LocalModel: ObservableObject {
    @Published private(set) var scene: SCNScene?
    @Published var issue: String?
    @Published private(set) var supportsTable = false
    @Published private(set) var details = ""
    @Published var importing = false
    private let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("UserAvatar.usdz")

    init() {
        if FileManager.default.fileExists(atPath: file.path) {
            load(file, save: false)
        } else if !UserDefaults.standard.bool(forKey: "iosgram.hideDefaultModel"),
                  let bundled = Bundle.main.url(forResource: "Femme-Soule-iosgram", withExtension: "usdz") {
            load(bundled, save: false)
        }
    }

    func load(_ source: URL, save: Bool) {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        do {
            guard source.isFileURL, source.pathExtension.lowercased() == "usdz",
                  let count = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize, count <= 64 * 1024 * 1024 else {
                issue = "Выберите локальный USDZ до 64 МБ."
                return
            }
            let model = try SCNScene(url: source, options: [.checkConsistency: true])
            let root = model.rootNode
            let (low, high) = root.boundingBox
            let height = high.y - low.y
            guard [low.x, low.y, low.z, high.x, high.y, high.z].allSatisfy({ $0.isFinite && abs($0) < 1e8 }), height > 0 else {
                issue = "Не удалось определить размеры модели."
                return
            }
            root.enumerateChildNodes { node, _ in
                node.camera = nil
                node.light = nil
                node.removeAllAudioPlayers()
                node.removeAllAnimations()
            }
            let pivot = SCNNode()
            pivot.name = "AssistantPivot"
            pivot.position = SCNVector3((low.x + high.x) / 2, low.y, 0)
            let contents = SCNNode()
            contents.position = SCNVector3(-pivot.position.x, -pivot.position.y, 0)
            for child in root.childNodes { contents.addChildNode(child) }
            pivot.addChildNode(contents)
            root.addChildNode(pivot)
            let camera = SCNNode()
            camera.camera = SCNCamera()
            camera.camera?.usesOrthographicProjection = true
            camera.camera?.orthographicScale = Double(height) * 1.10
            camera.camera?.automaticallyAdjustsZRange = true
            camera.position = SCNVector3((low.x + high.x) / 2, low.y + height * 0.5, high.z + height * 2)
            camera.name = "AssistantCamera"
            root.addChildNode(camera)
            if save {
                let folder = file.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let data = try Data(contentsOf: source, options: .mappedIfSafe)
                try data.write(to: file, options: [.atomic, .completeFileProtection])
                var url = file
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try url.setResourceValues(values)
            }
            let rig = RigDriver(scene: model)
            supportsTable = rig.supportsTable
            details = rig.summary
            scene = model
            issue = nil
        } catch { issue = "Не удалось открыть USDZ. Проверьте файл и текстуры." }
    }

    func clear() {
        do {
            if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
            UserDefaults.standard.set(true, forKey: "iosgram.hideDefaultModel")
            details = ""
            supportsTable = false
            scene = nil
            issue = nil
        } catch { issue = "Не удалось удалить модель." }
    }
}

struct ModelSettings: View {
    @ObservedObject var model: LocalModel
    var body: some View {
        Section {
            Button(model.scene == nil ? "Выбрать 3D-модель" : "Заменить 3D-модель") { model.importing = true }
            if !model.details.isEmpty { Text(model.details).font(.footnote).foregroundColor(.secondary) }
            if model.scene != nil || model.issue != nil {
                Button("Убрать модель", role: .destructive) { model.clear() }
            }
            if let issue = model.issue { Text(issue).foregroundColor(.orange) }
        } header: { Text("Локальная 3D-модель") } footer: {
            Text("USDZ до 64 МБ. Для движений нужны именованные кости и морфы. Модель видна всем аккаунтам на устройстве.")
        }
        .fileImporter(isPresented: $model.importing, allowedContentTypes: [.usdz]) { result in
            if case let .success(url) = result { model.load(url, save: true) }
        }
    }
}

/// Drives a rig provided by the user. Collect bindings once, then apply offsets relative to the bind pose.
final class RigDriver: NSObject, SCNSceneRendererDelegate {
    private struct Input {
        var acting = false
        var towardsLeft = false
        var turnTime: Double = 0
        var listening = false
        var composing = false
        var cue: TableReaction?
        var idleEnabled = true
        var cueID = 0
        var reaction = 0
        var speaking = false
        var waiting = false
        var still = false
        var word = 0
        var shape = Articulation("")
        var responseTime = -100.0
        var hugTime = -100.0
        var wordTime: Double = -100
        var tapTime: Double = -100
        var x = 0.0
        var y = 0.0
    }
    private let lock = NSLock()
    private var input = Input()
    private var previous: Double = 0
    private var release = GestureRelease()
    private var director = IdleDirector()
    private var motion = RigMotion()
    private var performance = Performance()
    private var sliders: [(SCNNode, SCNVector3, String)] = []
    private var unit: Float = 1
    private weak var pivot: SCNNode?
    private var initialCamera: (SCNVector3, Double)?
    private var start: Double?
    private var fullBody: Bool?
    private var secondary: [(SCNNode, SCNVector3, Int)] = []
    private var angularVelocity = 0.0
    private var arms = [ArmRig]()
    private var basePivot = SIMD3<Float>.zero
    private var returningReach: Float = 0
    private var towardsLeft = false
    private var returningFrom = 0.0
    private var bones: [(SCNNode, SCNVector3, String)] = []
    private var weights: [(SCNMorpher, Int, String, CGFloat)] = []

    init(scene: SCNScene) {
        super.init()
        var nodes = [SCNNode]()
        var seen = Set<ObjectIdentifier>()
        scene.rootNode.enumerateChildNodes { node, _ in
            for candidate in [node] + (node.skinner?.bones ?? []) {
                if seen.insert(ObjectIdentifier(candidate)).inserted { nodes.append(candidate) }
            }
        }
        let bindings = Dictionary(nodes.map { (Self.key($0.name), $0) }, uniquingKeysWith: { a, _ in a })
        arms = [true, false].compactMap { ArmRig(joints: bindings, left: $0) }
        if arms.count != 2 { arms.removeAll() }
        for node in nodes {
            let name = Self.key(node.name)
            if !arms.isEmpty {
                let number = Int(name.drop(while: { !$0.isNumber })) ?? (name == "neck" ? 51 : -1)
                if (56...91).contains(number) || (192...296).contains(number) || number == 51 ||
                    [92, 93, 95, 97, 99, 125, 134, 135, 136, 141, 142, 144, 146, 148, 174, 183, 184, 185].contains(number) {
                    secondary.append((node, node.eulerAngles, number))
                    continue
                }
            }
            if name == "assistantpivot" { pivot = node; basePivot = node.simdPosition }
            if name == "assistantcamera", let camera = node.camera {
                initialCamera = (node.position, camera.orthographicScale)
            }
            if name == "head" {
                let len = simd_length(node.simdPosition)
                if len > 0.00001 { unit = len / 0.035556 }
            }
            if ["fsblink", "fsrblink", "fsspeak", "fsbrowlift", "fsrbrowlift", "fssmileup", "fsround"].contains(where: { name.hasPrefix($0) }) {
                sliders.append((node, node.position, name))
            }
            if ["head", "lefteye", "righteye", "eyel", "eyer", "hair", "hairl", "hairr", "jaw", "chest", "spine2", "upperarml", "upperarmr", "elbowl", "elbowr"].contains(name) || name.hasPrefix("hairstrand") || name.hasPrefix("tail2") || ["n155","n156","n157","n159","n160","n161","n163","n164","n165"].contains(name) {
                self.bones.append((node, node.eulerAngles, name))
            }
            if let morpher = node.morpher {
                for (i, target) in morpher.targets.enumerated() {
                    let key = Self.key(target.name)
                    if key.hasPrefix("eyeblink") || key.hasPrefix("mouthsmile") || key == "jawopen" || key == "browinnerup" {
                        self.weights.append((morpher, i, key, morpher.weight(forTargetAt: i)))
                    }
                }
            }
        }
    }

    var supportsTable: Bool { arms.count == 2 }

    var summary: String {
        if bones.isEmpty && weights.isEmpty {
            return "Совместимые кости и морфы не найдены. Модель будет неподвижной."
        }
        if arms.count == 2 { return "Femme Soule · обе руки, пальцы, лицо, хвост, юбка и волосы" }
        let jaw = sliders.contains { $0.2 == "fsspeakdown" } || bones.contains { $0.2 == "jaw" } || weights.contains { $0.2 == "jawopen" }
        return "Костей — \(bones.count + sliders.count), морфов — \(weights.count). " +
            (jaw ? "Движение губ доступно." : "Для движения губ нужен Jaw или JawOpen.")
    }

    private static func key(_ name: String?) -> String {
        String((name ?? "").split(separator: "/").last ?? "").lowercased().replacingOccurrences(of: "mixamorig", with: "").filter { $0.isLetter || $0.isNumber }
    }

    func frame(_ camera: SCNNode?, full: Bool) {
        guard let (base, scale) = initialCamera, let camera, fullBody != full else { return }
        fullBody = full
        var position = base
        if !full { position.y += Float(scale * 0.217) }
        camera.position = position
        camera.camera?.orthographicScale = scale * (full ? 0.96 : 0.54)
    }

    func set(speaking: Bool, waiting: Bool, still: Bool, word: Int, shape: Articulation, listening: Bool, composing: Bool, idleEnabled: Bool, reaction: Int, cue: TableReaction?, cueID: Int, acting: Bool, towardsLeft: Bool) {
        lock.lock()
        defer { lock.unlock() }
        if acting && !input.acting { input.turnTime = CACurrentMediaTime() }
        if input.cueID != cueID {
            input.cueID = cueID
            input.cue = cue
        }
        if acting || still { input.cue = nil }
        input.acting = acting
        input.towardsLeft = towardsLeft
        input.listening = listening
        input.composing = composing
        input.idleEnabled = idleEnabled
        if input.reaction != reaction {
            input.reaction = reaction
            input.responseTime = CACurrentMediaTime()
        }
        input.speaking = speaking
        input.waiting = waiting
        input.still = still
        if !speaking { input.wordTime = -100 }
        if speaking && (input.word != word || input.wordTime < 0) {
            input.shape = shape
            input.word = word
            input.wordTime = CACurrentMediaTime()
        }
    }

    @objc func hold(_ sender: UILongPressGestureRecognizer) {
        guard sender.state == .began else { return }
        lock.lock()
        input.hugTime = CACurrentMediaTime()
        lock.unlock()
    }

    @objc func tap(_ sender: UITapGestureRecognizer) {
        guard let view = sender.view else { return }
        let point = sender.location(in: view)
        lock.lock()
        input.tapTime = CACurrentMediaTime()
        input.x = Double(point.x / max(1, view.bounds.width) * 2 - 1)
        input.y = Double(point.y / max(1, view.bounds.height) * 2 - 1)
        lock.unlock()
    }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        lock.lock()
        let current = input
        lock.unlock()
        let clock = CACurrentMediaTime()
        if start == nil { start = clock }
        let elapsed = clock - (start ?? clock)
        let age = clock - current.tapTime
        let strength = max(0, min(1, 2 - age))
        if current.still {
            motion = RigMotion()
            self.performance = Performance()
        } else {
            self.performance.update(time: elapsed, dt: time - previous, tapAge: age, wordAge: clock - current.wordTime,
                               listening: current.listening, composing: current.composing, thinking: current.waiting,
                               speaking: current.speaking, acting: current.acting, towardsLeft: current.towardsLeft,
                               responseAge: clock - current.responseTime, hugAge: clock - current.hugTime, entranceAge: elapsed)
            motion.update(time: elapsed, dt: time - previous, lookX: current.x * strength + (current.listening ? 0.46 : 0), lookY: current.y * strength + (current.composing ? 0.82 : 0),
                          tapAge: age, wordAge: clock - current.wordTime, thinking: current.waiting, speaking: current.speaking, articulation: current.shape)
        }
        let busy = current.still || current.acting || current.composing || current.waiting || current.listening ||
            current.speaking || age < 1.9 || clock - current.hugTime < 2.35 || clock - current.responseTime < 1.55
        let cue = director.sample(at: elapsed, enabled: current.idleEnabled && supportsTable,
                                  busy: busy, requested: current.cue, id: current.cueID)
        let performance = self.performance.performing(current.still || current.acting ? TablePose() : cue)
        let expression = performance.expression(motion)
        let deltaTime = time - previous
        previous = time
        let gesture = AssistantGesture(age: current.acting && !current.still ? clock - current.turnTime : 0)
        let lastYaw = returningFrom
        if current.still || current.acting {
            towardsLeft = current.towardsLeft
            returningFrom = gesture.yaw * (towardsLeft ? -1 : 1)
            returningReach = Float(gesture.reach)
            release.hold(yaw: returningFrom, reach: gesture.reach)
        } else {
            let returning = release.advance(dt: deltaTime)
            returningReach = Float(returning.reach)
            returningFrom = returning.yaw
        }
        pivot?.eulerAngles.y = Float(returningFrom)
        let dt = max(0.001, min(0.1, deltaTime))
        let velocity = (returningFrom - lastYaw) / (dt * 6)
        angularVelocity += (velocity - angularVelocity) * min(1, 9 * dt)
        let motionTime = current.still ? 0 : elapsed
        let dynamics = SecondaryMotion(time: motionTime, momentum: current.still ? 0 : angularVelocity + performance.trail,
                                       emphasis: motion.jaw, tilt: -motion.hair + performance.head.z * 0.74)
        for (node, _, number) in secondary {
            var a = dynamics.angles(number) + performance.leg(number)
            if number == 99 { a *= 1 - performance.table.bottle }
            if number == 148 { a *= 1 - performance.table.hand }
            node.eulerAngles = SCNVector3(Float(a.x), Float(a.y), Float(a.z))
        }
        let wave = current.still ? 0 : max(0, 1 - age) * sin(min(age, 1) * Double.pi)
        for (node, _, name) in sliders {
            var position = SCNVector3Zero
            let offset = expression.faceOffset(name)
            if name == "fsroundleft" { position.x = unit * Float(expression.rounding) * 0.02 }
            if name == "fsroundright" { position.x = -unit * Float(expression.rounding) * 0.02 }
            position.y += unit * Float(offset.y)
            position.z += unit * Float(offset.z)
            node.position = position
        }
        for (node, base, name) in bones {
            if !arms.isEmpty && (name.hasPrefix("upperarm") || name.hasPrefix("elbow") || name.hasPrefix("n")) { continue }
            var angles = arms.isEmpty ? base : SCNVector3Zero
            switch name {
            case "head":
                angles.x += Float(expression.headX)
                angles.y += Float(expression.headY)
                angles.z += Float(expression.headZ)
            case "hair", "hairl", "hairr": angles.z += Float(motion.hair)
            case "chest", "spine2":
                angles.x += Float(motion.shoulder + performance.chest.x)
                angles.y += Float(performance.chest.y)
                angles.z += Float(performance.chest.z)
            case "upperarml", "upperarmr":
                angles.z += Float((name == "upperarml" ? 1 : -1) * (motion.shoulder + 0.12 * wave))
                if name == "upperarmr" {
                    angles.x -= Float(gesture.reach * 0.26 + 0.09 * gesture.press)
                    angles.z += Float(gesture.reach * 0.12)
                }
            case "elbowl", "elbowr":
                angles.x -= Float(0.52 * wave + motion.jaw * 0.09)
                if name == "elbowr" { angles.x -= Float(0.25 * gesture.reach - 0.06 * gesture.press) }
            case "n156", "n160", "n164": angles.z += Float(gesture.reach * 0.92)
            case "n155", "n157", "n159", "n161", "n163", "n165": angles.z += Float(gesture.reach * 0.51)
            case let strand where strand.hasPrefix("hairstrand"):
                let delay = Double(strand.suffix(2)) ?? 0
                angles.z += Float(motion.hair * 0.28)
                if !current.still { angles.x += Float(0.012 * sin(time * 2.7 - delay * 0.32)) }
            case let tail where tail.hasPrefix("tail2"):
                let delay = (Double(tail.suffix(3)) ?? 287) - 287
                if !current.still { angles.y += Float(0.11 * sin(time * 1.2 - delay * 0.28)) }
            case "jaw":
                if !weights.contains(where: { $0.2 == "jawopen" }) { angles.x += Float(motion.jaw * 0.27) }
            default:
                angles.x += Float(motion.eyeX)
                angles.y += Float(motion.eyeY)
            }
            node.eulerAngles = angles
        }
        if !arms.isEmpty, let pivot {
            let beat = 0.25 + 0.02 * sin(elapsed * 1.57)
            for arm in arms {
                arm.pose(time: Float(motionTime), beat: current.still ? 0.24 : Float(beat), reach: returningReach,
                         press: Float(gesture.press), towardsLeft: towardsLeft, pose: performance)
            }
            arms[0].pour(into: arms[1], cue: performance.table)
            pivot.simdPosition = basePivot + SIMD3<Float>(performance.offset + performance.arrival) * Float((initialCamera?.1 ?? 1.085) / 1.085)
            if gesture.press > 0, let camera = renderer.pointOfView, let lens = camera.camera {
                let tip = arms[towardsLeft ? 0 : 1].contact(in: pivot, unit: unit)
                let size = renderer.currentViewport.size
                let height = Float(lens.orthographicScale)
                let width = height * Float(size.width / max(1, size.height))
                let anchor = camera.simdPosition + SIMD3<Float>(width * (towardsLeft ? -0.39 : 0.39), -height * 0.18, 0)
                let correction = SIMD3<Float>(anchor.x - tip.x, anchor.y - tip.y, 0)
                if simd_length(correction) < height * 0.2 {
                    pivot.simdPosition += correction * Float(gesture.press)
                }
            }
        }
        for (morpher, index, name, base) in weights {
            let value: Double
            if name.hasPrefix("eyeblink") { value = name.hasSuffix("right") ? motion.rightBlink : motion.blink }
            else if name == "jawopen" { value = motion.jaw }
            else if name == "browinnerup" { value = motion.brow }
            else { value = motion.smile }
            morpher.setWeight(base + (1 - base) * CGFloat(value), forTargetAt: index)
        }
    }

    func reset() {
        pivot?.eulerAngles.y = 0
        pivot?.simdPosition = basePivot
        for (node, base, _) in sliders { node.position = base }
        for (node, base, _) in bones { node.eulerAngles = base }
        for (node, base, _) in secondary { node.eulerAngles = base }
        for arm in arms { arm.reset() }
        for (morpher, index, _, base) in weights { morpher.setWeight(base, forTargetAt: index) }
    }
}

struct ModelView: UIViewRepresentable {
    let scene: SCNScene
    let speaking: Bool
    let waiting: Bool
    let word: Int
    let shape: Articulation
    let listening: Bool
    let composing: Bool
    let idleEnabled: Bool
    let reaction: Int
    let cue: TableReaction?
    let cueID: Int
    let fullBody: Bool
    let acting: Bool
    let towardsLeft: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase

    func makeCoordinator() -> RigDriver { RigDriver(scene: scene) }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.backgroundColor = .clear
        view.isOpaque = false
        view.antialiasingMode = .multisampling2X
        view.scene = scene
        view.pointOfView = scene.rootNode.childNode(withName: "AssistantCamera", recursively: false)
        view.autoenablesDefaultLighting = true
        view.preferredFramesPerSecond = ProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : 60
        view.delegate = context.coordinator
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(RigDriver.tap(_:)))
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(RigDriver.hold(_:)))
        tap.require(toFail: hold)
        view.addGestureRecognizer(hold)
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.frame(view.pointOfView, full: fullBody)
        context.coordinator.set(speaking: speaking, waiting: waiting, still: still, word: word, shape: shape, listening: listening, composing: composing, idleEnabled: idleEnabled, reaction: reaction, cue: cue, cueID: cueID, acting: acting, towardsLeft: towardsLeft)
        view.isPlaying = phase == .active && !still
        view.setNeedsDisplay()
    }

    static func dismantleUIView(_ view: SCNView, coordinator: RigDriver) {
        view.isPlaying = false
        view.delegate = nil
        view.scene = nil
        coordinator.reset()
    }
}
