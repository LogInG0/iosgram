import SceneKit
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

    /// Aim each segment in its parent's coordinates. Cuffs follow the forearm.
    func pose(time: Float, beat: Float, reach: Float, press: Float, towardsLeft: Bool, pose: Performance) {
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
