import Foundation

/// Signed Euler angles in radians in the normalized USDZ joint space.
struct SecondaryMotion {
    typealias Angles = SIMD3<Double>
    let time: Double
    let momentum: Double
    let emphasis: Double
    let tilt: Double

    init(time: Double, momentum: Double, emphasis: Double, tilt: Double) {
        self.time = time
        self.momentum = min(1, max(-1, momentum))
        self.emphasis = min(1, max(0, emphasis))
        self.tilt = min(0.2, max(-0.2, tilt))
    }

    func angles(_ id: Int) -> Angles {
        let t = time * Double.pi / 4
        let breath = sin(t * 2)
        let sway = sin(t + 0.3)
        switch id {
        case 223...286:
            // Sixteen radial panels with four linked joints. Keep the waistband almost still.
            let azimuth = Double((id - 223) / 4) * .pi / 8
            let j = Double((id - 223) % 4)
            let flutter = sin(3 * t + azimuth * 2 - j * 0.62)
            let flare = (0.004 + j * 0.002) * flutter + abs(momentum) * 0.024
            let trail = (0.012 * sway - momentum * 0.035) * (0.32 + 0.29 * j)
            return Angles(sin(azimuth) * flare, trail, cos(azimuth) * flare)
        case 287...296:
            // Local angles accumulate along the tail. A traveling wave curls the tip.
            let j = Double(id - 287)
            let lag = 2 * t - j * 0.43
            let pitch = (id == 287 ? -0.54 : 0.055 + j * 0.032) + 0.039 * sin(lag)
            let yaw = 0.163 + 0.048 * cos(lag) - 0.045 * momentum
            let roll = 0.038 * sin(3 * t - j * 0.48) + 0.008 * emphasis
            return Angles(pitch, yaw, roll)
        case 56...75:
            let j = Double((id - 56) % 4)
            let side = Double((id - 56) / 4 - 2)
            let lag = 3 * t - j * 0.56 + side * 0.19
            return Angles(0.016 * cos(lag) + 0.018 * abs(momentum), -0.048 * momentum,
                          0.021 * sin(lag) - 0.21 * tilt + 0.045 * momentum)
        case 76...91:
            let lag = t * 3 - Double(id - 76) * 0.41
            let scale = id < 82 ? 1.0 : 0.44
            return Angles(0.015 * cos(lag), -0.02 * momentum, 0.019 * sin(lag) - 0.14 * tilt) * scale
        case 51: return Angles(0.006 * breath, 0.046 * momentum, 0.005 * sway)
        case 193, 208:
            return Angles(0.009 * breath, 0.009 * sway, 0.008 * sway)
        case 203, 218:
            return Angles(-0.006 * breath, 0.025 * momentum, -0.009 * sway)
        case 204, 219: return Angles(0.008 * breath, 0, 0)
        case 205, 220: return Angles(-0.005 * breath, -0.025 * momentum, 0.001 * sway)
        case 206, 221: return Angles(0.003 * breath, 0, 0)
        default:
            let left = id < 141
            let local = left ? id : id - 49
            let sign = left ? 1.0 : -1.0
            let lift = 0.009 * breath + 0.002 * emphasis
            switch local {
            case 92, 93: return Angles(0, 0.005 * sway, sign * lift)
            case 95, 97, 99: return Angles(0, 0.006 * breath, -sign * 0.004 * sway)
            case 102...104: return Angles(0.036 * breath, -sign * 0.04 * emphasis, -sign * (0.08 + 0.038 * sway))
            case 125, 134...136: return Angles(0.004 * breath, 0, sign * 0.004 * sway)
            default: return .zero
            }
        }
    }
}
