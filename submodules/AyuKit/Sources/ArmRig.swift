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
        let fingers = (0..<4).map { finger in
            (0..<3).compactMap { joints["n" + String(start + finger * 4 + $0)] }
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

    /// Aim each segment in its parent's coordinates. Cuffs follow the forearm.
    func pose(time: Float, beat: Float, reach: Float, press: Float, towardsLeft: Bool) {
        let left = sign > 0
        let blend: Float = left == towardsLeft ? reach : 0
        let rest: [Vector] = [
            Vector(left ? 0.49 + 0.14 * beat : 0.29, -1, 0.16),
            left ? Vector(0.42 - 0.38 * beat, -0.95 + 0.41 * beat, 0.52 + 0.36 * beat) : Vector(-0.48, -0.18 + beat * 0.49, 0.85),
            left ? Vector(0.27 - 0.35 * beat, -0.9 + 0.62 * beat, 0.39 + 0.55 * beat) : Vector(-0.65, -0.25 + beat * 0.55, 0.75)
        ]
        let extended = [Vector(0.62, -0.85, 0.16), Vector(0.47, -0.75 + 0.24 * press, 0.50 + 0.52 * press),
                        Vector(0.59, -0.27 - 0.12 * press, 0.82)]
        var rotation = simd_quatf(real: 1, imag: .zero)
        for (k, joint) in [upper, elbow, hand].enumerated() {
            var axis = simd_normalize(rest[k]) * (1 - blend) + simd_normalize(extended[k]) * blend
            axis.x *= sign
            let local = simd_quatf(from: axes[k], to: rotation.inverse.act(simd_normalize(axis)))
            joint.simdOrientation = local
            rotation = rotation * local
        }
        for (index, finger) in fingers.enumerated() {
            for (k, joint) in finger.enumerated() {
                let curl: Float = (k == 1 ? 0.52 : 0.28) + 0.035 * Float(3 - index)
                let point: Float = index == 3 ? 0 : (k == 1 ? 1.23 : 0.88)
                let flex = 0.034 * sin(time * .pi + Float(index) * 0.6 + Float(k) * 0.24)
                let angle = flex * (1 - blend) - sign * (curl * (1 - blend) + point * blend)
                joint.simdOrientation = simd_quatf(angle: angle, axis: Vector(0, 0, 1))
            }
        }
    }

    /// Use the fingertip, beyond the final phalanx, as the contact point.
    func contact(in pivot: SCNNode, unit: Float) -> SIMD3<Float> {
        fingers[3][2].simdConvertPosition(Vector(sign * 0.010, -0.008, 0.001) * unit, to: pivot.parent)
    }
}
