import Foundation
import SceneKit
import UIKit
import SwiftUI
import UniformTypeIdentifiers

/// Optional, device-local USDZ viewer. No model is downloaded or bundled.
@MainActor
final class LocalModel: ObservableObject {
    @Published private(set) var scene: SCNScene?
    @Published var issue: String?
    @Published private(set) var details = ""
    @Published var importing = false
    private let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("UserAvatar.usdz")

    init() {
        if FileManager.default.fileExists(atPath: file.path) { load(file, save: false) }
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
            details = rig.summary
            scene = model
            issue = nil
        } catch { issue = "Не удалось открыть USDZ. Проверьте файл и текстуры." }
    }

    func clear() {
        do {
            if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
            details = ""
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
            Text("USDZ до 64 МБ. Для движений нужны именованные кости и морфы. Модель заменяет видео и видна всем аккаунтам на устройстве.")
        }
        .fileImporter(isPresented: $model.importing, allowedContentTypes: [.usdz]) { result in
            if case let .success(url) = result { model.load(url, save: true) }
        }
    }
}

/// Drives a rig provided by the user. Collect bindings once, then apply offsets relative to the bind pose.
final class RigDriver: NSObject, SCNSceneRendererDelegate {
    private struct Input {
        var speaking = false
        var waiting = false
        var still = false
        var word = 0
        var wordTime: Double = -100
        var tapTime: Double = -100
        var x = 0.0
        var y = 0.0
    }
    private let lock = NSLock()
    private var input = Input()
    private var previous: Double = 0
    private var motion = RigMotion()
    private var bones: [(SCNNode, SCNVector3, String)] = []
    private var weights: [(SCNMorpher, Int, String, CGFloat)] = []

    init(scene: SCNScene) {
        super.init()
        scene.rootNode.enumerateChildNodes { node, _ in
            let name = Self.key(node.name)
            if ["head", "lefteye", "righteye", "eyel", "eyer", "hair", "hairl", "hairr", "jaw", "chest", "spine2"].contains(name) {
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

    var summary: String {
        if bones.isEmpty && weights.isEmpty {
            return "Совместимые кости и морфы не найдены. Модель будет неподвижной."
        }
        let jaw = bones.contains { $0.2 == "jaw" } || weights.contains { $0.2 == "jawopen" }
        return "Костей — \(bones.count), морфов — \(weights.count). " +
            (jaw ? "Движение губ доступно." : "Для движения губ нужен Jaw или JawOpen.")
    }

    private static func key(_ name: String?) -> String {
        (name ?? "").lowercased().replacingOccurrences(of: "mixamorig", with: "").filter { $0.isLetter || $0.isNumber }
    }

    func set(speaking: Bool, waiting: Bool, still: Bool, word: Int) {
        lock.lock()
        defer { lock.unlock() }
        input.speaking = speaking
        input.waiting = waiting
        input.still = still
        if input.word != word {
            input.word = word
            input.wordTime = CACurrentMediaTime()
        }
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
        let age = clock - current.tapTime
        let strength = max(0, min(1, 2 - age))
        if current.still {
            motion = RigMotion()
        } else {
            motion.update(time: time, dt: time - previous, lookX: current.x * strength, lookY: current.y * strength,
                          tapAge: age, wordAge: clock - current.wordTime, thinking: current.waiting, speaking: current.speaking)
        }
        previous = time
        for (node, base, name) in bones {
            var angles = base
            switch name {
            case "head":
                angles.x += Float(motion.headX)
                angles.y += Float(motion.headY)
                angles.z += Float(motion.headZ)
            case "hair", "hairl", "hairr": angles.z += Float(motion.hair)
            case "chest", "spine2": angles.x += Float(motion.shoulder)
            case "jaw":
                if !weights.contains(where: { $0.2 == "jawopen" }) { angles.x += Float(motion.jaw * 0.27) }
            default:
                angles.x += Float(motion.eyeX)
                angles.y += Float(motion.eyeY)
            }
            node.eulerAngles = angles
        }
        for (morpher, index, name, base) in weights {
            let value: Double
            if name.hasPrefix("eyeblink") { value = motion.blink }
            else if name == "jawopen" { value = motion.jaw }
            else if name == "browinnerup" { value = motion.brow }
            else { value = motion.smile }
            morpher.setWeight(base + (1 - base) * CGFloat(value), forTargetAt: index)
        }
    }

    func reset() {
        for (node, base, _) in bones { node.eulerAngles = base }
        for (morpher, index, _, base) in weights { morpher.setWeight(base, forTargetAt: index) }
    }
}

struct ModelView: UIViewRepresentable {
    let scene: SCNScene
    let speaking: Bool
    let waiting: Bool
    let word: Int
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase

    func makeCoordinator() -> RigDriver { RigDriver(scene: scene) }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.backgroundColor = .clear
        view.scene = scene
        view.pointOfView = scene.rootNode.childNode(withName: "AssistantCamera", recursively: false)
        view.autoenablesDefaultLighting = true
        view.preferredFramesPerSecond = 30
        view.delegate = context.coordinator
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(RigDriver.tap(_:))))
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.set(speaking: speaking, waiting: waiting, still: still, word: word)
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
