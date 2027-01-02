import SceneKit
import UIKit
import simd

/// The normalized local axes and rest vectors are specific to the animated USDZ.
final class ArmRig {
    private typealias Vector = SIMD3<Float>
    private let upper: SCNNode
    private let elbow: SCNNode
    private let hand: SCNNode
    private let fingers: [[SCNNode]]
    private let original: [(SCNNode, simd_quatf)]
    private let sign: Float
    private let axes: [Vector]
    private let vesselModel: SCNNode?

    // Prepare once during rig binding, never decode a USDZ in the frame callback.
    static func loadVessel(bottle: Bool) -> SCNNode? {
        guard let url = Bundle.main.url(forResource: bottle ? "Vesper-Rum" : "Vesper-Shot", withExtension: "usdz"),
              let scene = try? SCNScene(url: url, options: [.checkConsistency: true]) else { return nil }
        let model = SCNNode()
        for child in scene.rootNode.childNodes { model.addChildNode(child) }
        let (low, high) = model.boundingBox
        let height = high.y - low.y
        guard height.isFinite, height > 0 else { return nil }
        // Keep the mouth aligned with the stream, independent of the importer's scene units.
        let scale: Float = (bottle ? 0.164 : 0.051) / height
        model.simdScale = Vector(repeating: scale)
        model.position.y = (bottle ? 0.112 : 0.027) - high.y * scale
        if bottle {
            model.eulerAngles.y = 1.415
        } else {
            model.enumerateChildNodes { node, _ in
                node.renderingOrder = 20
                for material in node.geometry?.materials ?? [] {
                    material.writesToDepthBuffer = false
                    material.isDoubleSided = true
                }
            }
        }
        return model
    }

    init?(joints: [String: SCNNode], left: Bool) {
        let side = left ? "l" : "r"
        guard joints["fsrbrowlift"] != nil,
              let upper = joints["upperarm" + side], let elbow = joints["elbow" + side],
              let hand = joints["hand" + side] else { return nil }
        let start = left ? 106 : 155
        let fingers = [0, 4, 8, 12, -4].map { offset in
            (0..<3).compactMap { joints["n" + String(start + offset + $0)] }
        }
        guard fingers.allSatisfy({ $0.count == 3 }) else { return nil }
        self.vesselModel = Self.loadVessel(bottle: left)
        self.upper = upper
        self.elbow = elbow
        self.hand = hand
        self.fingers = fingers
        self.original = ([upper, elbow, hand] + fingers.flatMap { $0 }).map { ($0, $0.simdOrientation) }
        let sideSign: Float = left ? 1 : -1
        self.sign = sideSign
        self.axes = [Vector(sideSign * 0.077, -0.1068, -0.0005),
                     Vector(sideSign * 0.074, -0.088, 0),
                     Vector(sideSign * 0.0449, -0.0427, 0.0178)].map { simd_normalize($0) }
    }

    func reset() {
        glass?.removeFromParentNode()
        glass = nil
        juice = nil
        stream = nil
        surface = nil
        for (node, base) in original { node.simdOrientation = base }
    }

    // Local rotations fitted to the normalized shoulders, cuffs and palms.
    // Interpolate in joint space so the elbow cannot flip when the wrist rises.
    private static let greeting = [
        simd_quatf(ix: -0.07531, iy: 0.05533, iz: -0.21648, r: 0.97180),
        simd_quatf(ix: -0.28338, iy: 0.23829, iz: -0.55744, r: 0.74308),
        simd_quatf(ix: -0.00661, iy: -0.11745, iz: -0.29821, r: 0.94722)
    ]
    private static let chin = [
        simd_quatf(ix: -0.24270, iy: 0.17416, iz: 0.18667, r: 0.93591),
        simd_quatf(ix: -0.66687, iy: 0.56078, iz: 0.33160, r: 0.36173),
        simd_quatf(ix: 0.42789, iy: 0.48923, iz: -0.18485, r: 0.73715)
    ]
    private static let palm = [
        simd_quatf(ix: -0.04170, iy: 0.03000, iz: 0.02930, r: 0.99820),
        simd_quatf(ix: -0.41390, iy: 0.34810, iz: -0.30590, r: 0.78360),
        simd_quatf(ix: 0.49320, iy: 0.24210, iz: -0.25450, r: 0.79580)
    ]
    private static let akimbo = [
        simd_quatf(ix: -0.00129, iy: -0.00141, iz: 0.10328, r: 0.99465),
        simd_quatf(ix: -0.22386, iy: -0.18825, iz: -0.68240, r: 0.66991),
        simd_quatf(ix: 0.06847, iy: 0.06219, iz: -0.02349, r: 0.99544)
    ]

    private static let heart = [
        simd_quatf(ix: -0.07362, iy: 0.05286, iz: 0.05096, r: 0.99458),
        simd_quatf(ix: -0.68504, iy: 0.57606, iz: 0.17970, r: 0.40815),
        simd_quatf(ix: 0.21650, iy: 0.54547, iz: -0.19730, r: 0.78528)
    ]
    private static let embrace = [
        simd_quatf(ix: -0.44651, iy: 0.32421, iz: -0.47068, r: 0.68846),
        simd_quatf(ix: -0.26787, iy: 0.22525, iz: -0.02300, r: 0.93647),
        simd_quatf(ix: 0.25624, iy: -0.27693, iz: -0.01797, r: 0.92592)
    ]

    private static let aside = [
        simd_quatf(ix: -0.33404, iy: 0.24049, iz: 0.08710, r: 0.90719),
        simd_quatf(ix: -0.66669, iy: 0.56063, iz: 0.01839, r: 0.49080),
        simd_quatf(ix: 0.22542, iy: 0.30206, iz: -0.11428, r: 0.91918)
    ]

    private static let cheers = [
        simd_quatf(ix: -0.23916, iy: 0.17372, iz: -0.26540, r: 0.91771),
        simd_quatf(ix: -0.91578, iy: 0.09264, iz: 0.00935, r: 0.39073),
        simd_quatf(ix: 0.27655, iy: -0.54088, iz: 0.21033, r: 0.76599)
    ]
    private static let drink = [
        simd_quatf(ix: -0.45880, iy: 0.33233, iz: -0.30946, r: 0.76374),
        simd_quatf(ix: -0.86074, iy: 0.26627, iz: -0.00822, r: 0.43378),
        simd_quatf(ix: 0.22033, iy: -0.38735, iz: 0.40675, r: 0.79748)
    ]

    private static let pickup = [
        simd_quatf(ix: -0.02138, iy: 0.01687, iz: -0.31050, r: 0.95018),
        simd_quatf(ix: -0.30648, iy: -0.39595, iz: 0.03124, r: 0.86505),
        simd_quatf(ix: -0.27546, iy: 0.06931, iz: 0.47309, r: 0.83397)
    ]

    private static let carry = [
        simd_quatf(ix: -0.12726, iy: 0.09134, iz: 0.09348, r: 0.98322),
        simd_quatf(ix: -0.67515, iy: 0.33223, iz: 0.20011, r: 0.62749),
        simd_quatf(ix: 0.09623, iy: -0.17597, iz: 0.33644, r: 0.92010)
    ]
    private static let upright = [
        simd_quatf(ix: -0.11455, iy: 0.08278, iz: -0.03670, r: 0.98928),
        simd_quatf(ix: -0.77940, iy: 0.09210, iz: -0.09266, r: 0.61276),
        simd_quatf(ix: 0.09961, iy: -0.26825, iz: 0.51451, r: 0.80833)
    ]
    private static let tip = [
        simd_quatf(ix: -0.51220, iy: 0.36981, iz: -0.09085, r: 0.76983),
        simd_quatf(ix: -0.26858, iy: 0.54350, iz: -0.45951, r: 0.64909),
        simd_quatf(ix: 0.12604, iy: -0.05332, iz: 0.90737, r: 0.39743)
    ]

    private var glass: SCNNode?
    private var juice: SCNNode?
    private var stream: SCNNode?
    private var surface: SCNNode?

    // Compute in bottle space after BOTH arms have moved, including the chest and wrists.
    func pour(into other: ArmRig, cue: TablePose) {
        guard let stream else { return }
        stream.isHidden = true
        guard cue.flow > 0, let bottle = glass, let cup = other.glass,
              !cup.isHidden, !bottle.isHidden else { return }
        let start = Vector(0, 0.112, 0)
        let end = cup.simdConvertPosition(Vector(0, -0.016 + Float(cue.fill) * 0.033, 0), to: bottle)
        let delta = end - start
        let length = simd_length(delta)
        guard length > 0.001 else { return }
        stream.simdPosition = (start + end) / 2
        stream.simdOrientation = simd_quatf(from: Vector(0, 1, 0), to: delta / length)
        stream.simdScale = Vector(Float(cue.flow), length, Float(cue.flow))
        stream.isHidden = false
    }

    private func updateGlass(_ cue: TablePose) {
        let visibility = sign < 0 ? cue.prop : cue.bottleVisible
        guard visibility > 0 else { glass?.isHidden = true; return }
        if glass == nil {
            let holder = SCNNode()
            let unit = simd_length(hand.simdPosition) / 0.11498
            holder.simdPosition = Vector(sign * 0.018, -0.049, 0) * unit
            holder.eulerAngles.x = .pi / 2
            holder.simdScale = Vector(repeating: unit)
            func add(_ geometry: SCNGeometry, y: Float, color: UIColor) -> SCNNode {
                let part = SCNNode(geometry: geometry)
                let material = SCNMaterial()
                material.diffuse.contents = color
                material.lightingModel = .blinn
                material.specular.contents = UIColor.white
                geometry.materials = [material]
                part.position.y = y
                holder.addChildNode(part)
                return part
            }
            let gold = UIColor(red: 1.0, green: 0.79, blue: 0.43, alpha: 1)
            let pink = UIColor(red: 0.97, green: 0.18, blue: 0.45, alpha: 1)
            if sign < 0 {
                if let vesselModel {
                    holder.addChildNode(vesselModel)
                } else {
                    _ = add(SCNTorus(ringRadius: 0.0186, pipeRadius: 0.001), y: 0.026, color: .white)
                    _ = add(SCNCylinder(radius: 0.0138, height: 0.007), y: -0.020, color: .white)
                    let wall = add(SCNCone(topRadius: 0.0195, bottomRadius: 0.0144, height: 0.042), y: 0.005, color: .white)
                    wall.opacity = 0.23
                    wall.geometry?.firstMaterial?.writesToDepthBuffer = false
                    wall.renderingOrder = 20
                }
                juice = add(SCNCone(topRadius: 0.0165, bottomRadius: 0.0125, height: 0.033), y: 0, color: pink)
                surface = add(SCNCylinder(radius: 0.0165, height: 0.001), y: 0,
                              color: UIColor(red: 1, green: 0.61, blue: 0.82, alpha: 1))
            } else {
                if let vesselModel {
                    holder.addChildNode(vesselModel)
                } else {
                    // A standalone simulator host may have no application resources.
                    let rum = UIColor(red: 0.39, green: 0.13, blue: 0.07, alpha: 1)
                    let paper = UIColor(red: 1, green: 0.88, blue: 0.65, alpha: 1)
                    let red = UIColor(red: 0.54, green: 0.09, blue: 0.14, alpha: 1)
                    func band(_ radius: CGFloat, _ height: CGFloat, _ center: Float, _ color: UIColor) {
                        _ = add(SCNCylinder(radius: radius, height: height), y: center, color: color)
                    }
                    band(0.0195, 0.005, -0.0495, gold)
                    band(0.019, 0.089, -0.0025, rum)
                    band(0.0196, 0.050, -0.002, paper)
                    band(0.0199, 0.030, -0.003, red)
                    band(0.020, 0.003, -0.0195, gold)
                    band(0.020, 0.003, 0.0135, gold)
                    _ = add(SCNCone(topRadius: 0.009, bottomRadius: 0.019, height: 0.024), y: 0.054, color: rum)
                    band(0.009, 0.046, 0.089, rum)
                    band(0.0096, 0.017, 0.0925, red)
                    band(0.011, 0.005, 0.1095, gold)
                }
                stream = add(SCNCone(topRadius: 0.0023, bottomRadius: 0.003, height: 1), y: 0, color: pink)
                stream?.isHidden = true
            }
            glass = holder
            hand.addChildNode(holder)
        }
        glass?.isHidden = false
        glass?.opacity = CGFloat(visibility)
        if let juice, let surface, let liquid = juice.geometry as? SCNCone {
            let fill = Float(cue.fill)
            juice.isHidden = fill < 0.015
            surface.isHidden = juice.isHidden
            let radius = 0.0125 + 0.004 * fill
            if liquid.topRadius != CGFloat(radius) { liquid.topRadius = CGFloat(radius) }
            juice.scale.y = max(0.001, fill)
            juice.position.y = -0.016 + fill * 0.0165
            surface.position.y = -0.016 + fill * 0.033
            surface.simdScale = Vector(radius / 0.0165, 1, radius / 0.0165)
        }
    }

    /// Aim each segment in its parent's coordinates. Cuffs follow the forearm.
    func pose(time: Float, beat: Float, reach: Float, press: Float, towardsLeft: Bool, pose: Performance) {
        updateGlass(pose.table)
        let left = sign > 0
        let blend: Float = left == towardsLeft ? reach : 0
        let rest: [Vector] = [
            Vector(left ? 0.49 + 0.14 * beat : 0.29, -1, 0.16),
            left ? Vector(0.42 - 0.38 * beat, -0.95 + 0.41 * beat, 0.52 + 0.36 * beat) : Vector(0.04, -1, 0.24),
            left ? Vector(0.27 - 0.35 * beat, -0.9 + 0.62 * beat, 0.39 + 0.55 * beat) : Vector(0.01, -1, 0.20)
        ]
        let extended = [Vector(0.62, -0.85, 0.16), Vector(0.47, -0.75 + 0.24 * press, 0.50 + 0.52 * press),
                        Vector(0.59, -0.27 - 0.12 * press, 0.82)]
        var rotation = simd_quatf(real: 1, imag: .zero)
        for (k, joint) in [upper, elbow, hand].enumerated() {
            var axis = simd_normalize(rest[k]) * (1 - blend) + simd_normalize(extended[k]) * blend
            axis.x *= sign
            let local = simd_quatf(from: axes[k], to: rotation.inverse.act(simd_normalize(axis)))
            rotation = rotation * local
            var target = local
            if left {
                target = simd_slerp(target, Self.akimbo[k], Float(pose.hip))
            } else {
                target = simd_slerp(target, Self.greeting[k], Float(pose.wave))
                if k > 0 { target = target * simd_quatf(angle: Float(pose.flutter) * (k == 2 ? 1 : 0.26), axis: Vector(0, 0, 1)) }
                target = simd_slerp(target, Self.chin[k], Float(pose.ponder))
                target = simd_slerp(target, Self.palm[k], Float(pose.offer))
                target = simd_slerp(target, Self.heart[k], Float(pose.delight))
                target = simd_slerp(target, Self.aside[k], Float(pose.aside))
            }
            let open = Self.embrace[k].vector
            let mirror: Float = left ? -1 : 1
            let goal = simd_quatf(ix: open.x, iy: open.y * mirror, iz: open.z * mirror, r: open.w)
            target = simd_slerp(target, goal, Float(pose.hug))
            if !left {
                let cheers = simd_slerp(Self.cheers[k], Self.drink[k], Float(pose.table.sip))
                let cup = simd_slerp(cheers, Self.carry[k], Float(pose.table.carry))
                let lift = simd_slerp(Self.pickup[k], cup, Float(pose.table.raise))
                target = simd_slerp(target, lift, Float(pose.table.hand))
            } else if pose.table.bottle > 0 {
                let bottle = simd_slerp(Self.upright[k], Self.tip[k], Float(pose.table.tilt))
                let lift = simd_slerp(Self.pickup[k], bottle, Float(pose.table.bottleLift)).vector
                let mirrored = simd_quatf(ix: lift.x, iy: -lift.y, iz: -lift.z, r: lift.w)
                target = simd_slerp(target, mirrored, Float(pose.table.bottle))
            }
            joint.simdOrientation = target.normalized
        }
        for (index, finger) in fingers.enumerated() {
            for (k, joint) in finger.enumerated() {
                let a = pose.finger(index, joint: k, time: Double(time), left: left,
                                    pointing: Double(blend), press: Double(press))
                joint.eulerAngles = SCNVector3(Float(a.x), Float(a.y), Float(a.z))
            }
        }
    }

    /// Use the fingertip, beyond the final phalanx, as the contact point.
    func contact(in pivot: SCNNode, unit: Float) -> SIMD3<Float> {
        fingers[3][2].simdConvertPosition(Vector(sign * 0.010, -0.008, 0.001) * unit, to: pivot.parent)
    }
}
