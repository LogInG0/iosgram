import UIKit

/// A still shortcut to the assistant. The user can place it clear of the current conversation.
final class AyuAssistantButton: UIButton {
    private var allowed = CGRect.zero
    private var moved = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.19, green: 0.12, blue: 0.22, alpha: 1)
        layer.cornerRadius = 30
        layer.borderWidth = 1.5
        layer.borderColor = UIColor.systemPink.cgColor
        clipsToBounds = true
        setImage(UIImage(named: "AyuAssistantPortrait") ?? UIImage(systemName: "sparkles"), for: .normal)
        imageView?.contentMode = .scaleAspectFit
        accessibilityLabel = "Femme Soule, открыть помощницу"
        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(self.moveButton(_:))))
    }

    required init?(coder: NSCoder) { return nil }

    func position(size: CGSize, top: CGFloat, bottom: CGFloat, side: CGFloat) {
        allowed = CGRect(x: 38 + side, y: top + 38, width: max(0, size.width - 76 - side * 2), height: max(0, size.height - top - bottom - 76))
        isHidden = allowed.isEmpty
        let point = moved ? center : CGPoint(x: allowed.maxX, y: allowed.minY + 36)
        center = bounded(point)
    }

    private func bounded(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(allowed.maxX, max(allowed.minX, point.x)), y: min(allowed.maxY, max(allowed.minY, point.y)))
    }

    @objc private func moveButton(_ recognizer: UIPanGestureRecognizer) {
        guard let parent = superview else { return }
        let delta = recognizer.translation(in: parent)
        moved = true
        center = bounded(CGPoint(x: center.x + delta.x, y: center.y + delta.y))
        recognizer.setTranslation(.zero, in: parent)
    }
}
