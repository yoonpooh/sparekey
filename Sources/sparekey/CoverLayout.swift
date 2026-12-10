import AppKit

// One centered group: mark, title, subtitle, Take Control button, and caption. The main display
// shows the whole group; other displays show the mark and text and point to the main display.
enum CoverLayout {
    static let buttonLabel = "Take Control"
    static let verifyingLabel = "Verifying…"
    static let buttonHelp = "Confirm with Touch ID or your password to see your screen."
    private static let title = "Your agent is using this Mac"
    private static let subtitle = "Your screen stays hidden while it works."
    private static let secondarySubtitle = "To take control, use the button on your main display."
    private static let titleFont = NSFont.systemFont(ofSize: 28, weight: .semibold)
    private static let subtitleFont = NSFont.systemFont(ofSize: 16)
    private static let captionFont = NSFont.systemFont(ofSize: 13)
    private static let buttonFont = NSFont.systemFont(ofSize: 16, weight: .semibold)
    private static let symbolSize: CGFloat = 16
    private static let symbolGap: CGFloat = 8
    private static let markWidth: CGFloat = 176
    private static let markGap: CGFloat = 36, titleHeight: CGFloat = 34, subtitleGap: CGFloat = 10
    private static let textHeight: CGFloat = 22, buttonGap: CGFloat = 36, buttonHeight: CGFloat = 48
    private static let captionGap: CGFloat = 14
    private static let secondaryTextColor = NSColor.white.withAlphaComponent(0.62)
    private static let captionColor = NSColor.white.withAlphaComponent(0.48)

    private static var markHeight: CGFloat { (markWidth / SparekeyMark.aspectRatio).rounded() }

    static var buttonSize: NSSize {
        let label = max(textWidth(buttonLabel, buttonFont), textWidth(verifyingLabel, buttonFont))
        return NSSize(width: ceil(label + symbolSize + symbolGap + 56), height: buttonHeight)
    }

    // Bottom edge of the group, which sits slightly above the display's center.
    private static func groupBottom(in frame: NSRect, primary: Bool) -> CGFloat {
        let below = primary ? buttonGap + buttonHeight + captionGap + textHeight : 0
        let height = markHeight + markGap + titleHeight + subtitleGap + textHeight + below
        return (frame.midY - height / 2 + 30).rounded()
    }

    static func buttonFrame(in frame: NSRect) -> NSRect {
        let size = buttonSize
        let bottom = groupBottom(in: frame, primary: true) + textHeight + captionGap
        return NSRect(x: (frame.midX - size.width / 2).rounded(), y: bottom, width: size.width, height: size.height)
    }

    private static func subtitleY(in bounds: NSRect, primary: Bool) -> CGFloat {
        primary ? buttonFrame(in: bounds).maxY + buttonGap : groupBottom(in: bounds, primary: false)
    }

    static func titleFrame(in bounds: NSRect, primary: Bool = true) -> NSRect {
        let y = subtitleY(in: bounds, primary: primary) + textHeight + subtitleGap
        let width = min(bounds.width - 40, ceil(textWidth(title, titleFont)) + 4)
        return NSRect(x: bounds.midX - width / 2, y: y, width: width, height: titleHeight)
    }

    static func drawTitle(in rect: NSRect, color: NSColor) {
        drawText(title, in: rect, font: titleFont, color: color)
    }

    static func drawArtwork(in bounds: NSRect, primary: Bool = true, titleColor: NSColor = .white) {
        NSColor.black.setFill()
        bounds.fill()
        let title = titleFrame(in: bounds, primary: primary)
        let mark = NSRect(x: bounds.midX - markWidth / 2, y: title.maxY + markGap, width: markWidth, height: markHeight)
        if let context = NSGraphicsContext.current?.cgContext { SparekeyMark.draw(in: mark, context: context) }
        drawTitle(in: title, color: titleColor)
        let line = NSRect(x: 20, y: subtitleY(in: bounds, primary: primary), width: bounds.width - 40, height: textHeight)
        drawText(primary ? subtitle : secondarySubtitle, in: line, font: subtitleFont, color: secondaryTextColor)
        if primary {
            let caption = NSRect(x: 20, y: buttonFrame(in: bounds).minY - captionGap - textHeight, width: bounds.width - 40, height: textHeight)
            drawText(buttonHelp, in: caption, font: captionFont, color: captionColor)
        }
    }

    private static func textWidth(_ text: String, _ font: NSFont) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width
    }

    private static func drawText(_ text: String, in rect: NSRect, font: NSFont, color: NSColor) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        (text as NSString).draw(in: rect, withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
    }

    static func drawButton(in bounds: NSRect, highlighted: Bool, authenticating: Bool = false) {
        let pill = NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        NSColor.white.withAlphaComponent(authenticating ? 0.55 : highlighted ? 1 : 0.9).setFill()
        pill.fill()
        let ink = NSColor.black.withAlphaComponent(0.88)
        let attributes: [NSAttributedString.Key: Any] = [.font: buttonFont, .foregroundColor: ink]
        let text = (authenticating ? verifyingLabel : buttonLabel) as NSString
        let textSize = text.size(withAttributes: attributes)
        let x = ((bounds.width - symbolSize - symbolGap - textSize.width) / 2).rounded()
        let symbol = NSImage(systemSymbolName: "lock.open.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: symbolSize, weight: .semibold))?
            .withSymbolConfiguration(.init(paletteColors: [ink]))
        symbol?.draw(in: NSRect(x: x, y: (bounds.height - symbolSize) / 2, width: symbolSize, height: symbolSize),
                     from: .zero, operation: .sourceOver, fraction: 1)
        text.draw(at: NSPoint(x: x + symbolSize + symbolGap, y: ((bounds.height - textSize.height) / 2).rounded()), withAttributes: attributes)
    }
}

final class CoverUnlockButtonView: NSView {
    var action: (() -> Void)?
    var authenticating = false { didSet { needsDisplay = true } }
    private var hovering = false { didSet { needsDisplay = true } }
    private var pressing = false { didSet { needsDisplay = true } }
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { authenticating ? CoverLayout.verifyingLabel : CoverLayout.buttonLabel }
    override func accessibilityHelp() -> String? { CoverLayout.buttonHelp }
    override func isAccessibilityEnabled() -> Bool { !authenticating }
    override func accessibilityPerformPress() -> Bool {
        guard !authenticating else { return false }
        action?()
        return true
    }
    override func draw(_ dirtyRect: NSRect) {
        CoverLayout.drawButton(in: bounds, highlighted: hovering || pressing, authenticating: authenticating)
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false; pressing = false }
    override func mouseDown(with event: NSEvent) {
        guard !authenticating else { return }
        pressing = true
        action?()
    }
    override func mouseUp(with event: NSEvent) { pressing = false }
}
