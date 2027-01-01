import UIKit

/// A system shortcut to the assistant. The user can place it clear of the current conversation.
final class AyuAssistantButton: UIButton {
    private var allowed = CGRect.zero
    private var fraction = CGPoint(x: 1, y: 0.14)

    override init(frame: CGRect) {
        super.init(frame: frame)
        var style = UIButton.Configuration.tinted()
        style.image = UIImage(systemName: "sparkles")
        style.cornerStyle = .capsule
        style.background.backgroundColor = .secondarySystemBackground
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
        recognizer.setTranslation(.zero, in: parent)
    }
}
