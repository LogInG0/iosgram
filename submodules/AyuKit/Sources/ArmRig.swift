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
            // The broad shoulder is not where the fingers touch. Measure the label band.
            if let wrap = model.childNode(withName: "Wrap", recursively: true) {
                let (minPoint, maxPoint) = wrap.boundingBox
                let lowEdge = wrap.convertPosition(minPoint, to: model)
                let highEdge = wrap.convertPosition(maxPoint, to: model)
                let width = abs(highEdge.x - lowEdge.x)
                if width > 0, width.isFinite {
                    let radial = min(scale * 1.35, max(scale * 0.75, 0.046 / width))
                    model.simdScale = Vector(radial, scale, radial)
                }
            }
            model.eulerAngles.y = -0.235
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
        simd_quatf(ix: -0.0753103, iy: 0.0553302, iz: -0.2164809, r: 0.9718040),
        simd_quatf(ix: -0.3576148, iy: 0.2200145, iz: -0.5247374, r: 0.7405106),
        simd_quatf(ix: 0.0196998, iy: -0.0361279, iz: -0.2474804, r: 0.9680187)
    ]
    private static let chin = [
        simd_quatf(ix: -0.2626057, iy: 0.1860928, iz: 0.1950570, r: 0.9264775),
        simd_quatf(ix: -0.4971568, iy: 0.7390544, iz: -0.3075704, r: 0.3347149),
        simd_quatf(ix: 0.0784431, iy: -0.0436231, iz: -0.1454775, r: 0.9852817)
    ]
    private static let palm = [
        simd_quatf(ix: -0.0417021, iy: 0.0300015, iz: 0.0293015, r: 0.9982496),
        simd_quatf(ix: -0.0318221, iy: 0.4934382, iz: -0.5187572, r: 0.6974217),
        simd_quatf(ix: 0.2613559, iy: -0.1032063, iz: -0.0979857, r: 0.9546938)
    ]
    private static let akimbo = [
        simd_quatf(ix: -0.0748931, iy: 0.0133910, iz: 0.2928885, r: 0.9531149),
        simd_quatf(ix: -0.1365326, iy: -0.0269887, iz: -0.7886544, r: 0.5988779),
        simd_quatf(ix: 0.1261932, iy: -0.1022802, iz: 0.0168586, r: 0.9865748)
    ]

    private static let heart = [
        simd_quatf(ix: -0.1247903, iy: 0.0871885, iz: 0.0631755, r: 0.9863237),
        simd_quatf(ix: -0.4609587, iy: 0.7112330, iz: -0.3478315, r: 0.4008464),
        simd_quatf(ix: -0.0394503, iy: 0.0518148, iz: -0.2400319, r: 0.9685781)
    ]
    private static let embrace = [
        simd_quatf(ix: -0.4465100, iy: 0.3242100, iz: -0.4706800, r: 0.6884600),
        simd_quatf(ix: -0.2940658, iy: 0.1951281, iz: -0.0080621, r: 0.9356203),
        simd_quatf(ix: 0.2227136, iy: -0.1911597, iz: -0.0147543, r: 0.9558446)
    ]

    private static let aside = [
        simd_quatf(ix: -0.3340403, iy: 0.2404902, iz: 0.0871001, r: 0.9071908),
        simd_quatf(ix: -0.5347337, iy: 0.6552622, iz: -0.2618575, r: 0.4648892),
        simd_quatf(ix: 0.0518947, iy: 0.0369825, iz: -0.1152612, r: 0.9912891)
    ]

    private static let cheers = [
        simd_quatf(ix: -0.0741654, iy: 0.0555369, iz: -0.4378870, r: 0.8942428),
        simd_quatf(ix: -0.8180535, iy: 0.0238434, iz: 0.4508316, r: 0.3563297),
        simd_quatf(ix: 0.0995306, iy: -0.1902584, iz: 0.0497240, r: 0.9754091)
    ]
    private static let drink = [
        simd_quatf(ix: -0.3493279, iy: 0.2542623, iz: -0.4986769, r: 0.7514267),
        simd_quatf(ix: -0.8778752, iy: 0.2312168, iz: 0.1746624, r: 0.3812702),
        simd_quatf(ix: 0.1740205, iy: -0.2320806, iz: 0.1253208, r: 0.9487624)
    ]

    private static let pickup = [
        simd_quatf(ix: -0.0046224, iy: 0.0033109, iz: 0.0048379, r: 0.9999721),
        simd_quatf(ix: -0.6495263, iy: -0.1404708, iz: -0.1864751, r: 0.7236094),
        simd_quatf(ix: -0.0447450, iy: -0.0333951, iz: 0.0922602, r: 0.9941683)
    ]

    private static let carry = [
        simd_quatf(ix: -0.1844257, iy: 0.1334829, iz: -0.1023638, r: 0.9683445),
        simd_quatf(ix: -0.5609147, iy: 0.2438709, iz: 0.4846106, r: 0.6253433),
        simd_quatf(ix: 0.0109461, iy: -0.0400377, iz: 0.0502547, r: 0.9978736)
    ]
    private static let upright = [
        simd_quatf(ix: -0.0097207, iy: 0.0080851, iz: -0.2294946, r: 0.9732278),
        simd_quatf(ix: -0.7196121, iy: 0.0952660, iz: 0.3230251, r: 0.6072376),
        simd_quatf(ix: -0.0019308, iy: -0.0631877, iz: -0.0140619, r: 0.9979007)
    ]
    private static let tip = [
        simd_quatf(ix: -0.3078711, iy: 0.2223472, iz: -0.0678569, r: 0.9225901),
        simd_quatf(ix: -0.3594390, iy: 0.5880645, iz: -0.5569796, r: 0.4634193),
        simd_quatf(ix: 0.0799760, iy: -0.0174578, iz: 0.0817113, r: 0.9932886)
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
            let shotCenter = Vector(-0.0083532, -0.038886, 0.0015)
            let bottleCenter = Vector(0.0041198, -0.043278, 0.0015)
            holder.simdPosition = (sign < 0 ? shotCenter : bottleCenter) * unit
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
                    band(0.0229, 0.005, -0.0495, gold)
                    band(0.0226, 0.089, -0.0025, rum)
                    band(0.0228, 0.050, -0.002, paper)
                    band(0.0229, 0.030, -0.003, red)
                    band(0.023, 0.003, -0.0195, gold)
                    band(0.023, 0.003, 0.0135, gold)
                    _ = add(SCNCone(topRadius: 0.009, bottomRadius: 0.0226, height: 0.024), y: 0.054, color: rum)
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
            Vector(left ? 0.49 + 0.14 * beat : 0.62, -1, left ? 0.16 : 0.34),
            left ? Vector(0.42 - 0.38 * beat, -0.95 + 0.41 * beat, 0.52 + 0.36 * beat) : Vector(0.32, -1, 0.58),
            left ? Vector(0.27 - 0.35 * beat, -0.9 + 0.62 * beat, 0.39 + 0.55 * beat) : Vector(0.19, -1, 0.45)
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
            // Bound anatomical flexion after blending. This also covers interruption,
            // pointing, the wave oscillation and transitions between unrelated gestures.
            if k == 2 {
                let palm = simd_normalize(Vector(0.72 * sign, -0.694, 0))
                target = Self.limitBend(target, from: axes[1], to: palm, radians: 0.67)
            } else if k == 1 {
                target = Self.limitBend(target, from: axes[0], to: axes[1], radians: 2.43)
            }
            joint.simdOrientation = target.normalized
        }
        for (index, finger) in fingers.enumerated() {
            for (k, joint) in finger.enumerated() {
                let a = pose.finger(index, joint: k, time: Double(time), left: left,
                                    pointing: Double(blend), press: Double(press))
                let x = simd_quatf(angle: Float(a.x), axis: Vector(1, 0, 0))
                let y = simd_quatf(angle: Float(a.y), axis: Vector(0, 1, 0))
                let z = simd_quatf(angle: Float(a.z), axis: Vector(0, 0, 1))
                joint.simdOrientation = z * y * x
            }
        }
    }

    private static func limitBend(_ rotation: simd_quatf, from axis: Vector, to bone: Vector, radians: Float) -> simd_quatf {
        let direction = rotation.act(bone)
        let cosine = simd_dot(direction, axis)
        guard cosine < cos(radians) else { return rotation }
        let angle = acos(max(-1, min(1, cosine)))
        let correction = simd_quatf(from: direction, to: axis)
        let identity = simd_quatf(real: 1, imag: .zero)
        return simd_slerp(identity, correction, 1 - radians / angle) * rotation
    }

    /// Use the fingertip, beyond the final phalanx, as the contact point.
    func contact(in pivot: SCNNode, unit: Float) -> SIMD3<Float> {
        fingers[3][2].simdConvertPosition(Vector(sign * 0.010, -0.008, 0.001) * unit, to: pivot.parent)
    }
}
