import UIKit

/// A system shortcut to the assistant. The user can place it clear of the current conversation.
final class AyuAssistantButton: UIButton {
    private var allowed = CGRect.zero
    private static let key = "iosgram.assistant.anchor"
    private var fraction = CGPoint(x: 1, y: 1)

    override init(frame: CGRect) {
        super.init(frame: frame)
        if let position = UserDefaults.standard.array(forKey: Self.key) as? [Double],
           position.count == 2, position.allSatisfy({ (0...1).contains($0) }) {
            fraction = CGPoint(x: position[0], y: position[1])
        }
        var style: UIButton.Configuration
        if #available(iOS 26, *) {
            style = .glass()
        } else {
            style = .tinted()
            style.background.backgroundColor = .secondarySystemBackground
        }
        style.image = UIImage(systemName: "sparkles")
        style.cornerStyle = .capsule
        configuration = style
        accessibilityLabel = "Femme Soule, открыть помощницу"
        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(self.moveButton(_:))))
    }

    required init?(coder: NSCoder) { return nil }

    func position(size: CGSize, top: CGFloat, bottom: CGFloat, side: CGFloat) {
        allowed = CGRect(x: 38 + side, y: top + 38, width: max(0, size.width - 76 - side * 2), height: max(0, size.height - top - bottom - 76))
        isHidden = allowed.isEmpty
        let point = CGPoint(x: allowed.minX + allowed.width * fraction.x, y: allowed.minY + allowed.height * fraction.y)
        center = bounded(point)
    }

    private func bounded(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(allowed.maxX, max(allowed.minX, point.x)), y: min(allowed.maxY, max(allowed.minY, point.y)))
    }

    @objc private func moveButton(_ recognizer: UIPanGestureRecognizer) {
        guard let parent = superview else { return }
        let delta = recognizer.translation(in: parent)
        center = bounded(CGPoint(x: center.x + delta.x, y: center.y + delta.y))
        fraction = CGPoint(x: (center.x - allowed.minX) / max(1, allowed.width), y: (center.y - allowed.minY) / max(1, allowed.height))
        if recognizer.state == .ended {
            UserDefaults.standard.set([Double(fraction.x), Double(fraction.y)], forKey: Self.key)
        }
        recognizer.setTranslation(.zero, in: parent)
    }
}
