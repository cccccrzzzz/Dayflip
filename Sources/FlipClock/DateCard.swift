import AppKit

/// A passive calendar card. Its lifetime is limited to a single hover.
@MainActor
final class DateCard: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(info: StatusDate.Info, anchor: NSRect, screen: NSScreen) {
        let card = DateCardView(info: info)
        // On a notched display the button can be shorter than the menu bar.
        let bar = anchor.union(NSRect(x: anchor.minX, y: screen.visibleFrame.maxY,
                                      width: anchor.width, height: 1))
        let frame = Self.placement(size: card.frame.size, below: bar, within: screen.frame)
        super.init(contentRect: frame, styleMask: [.nonactivatingPanel, .borderless],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        level = .popUpMenu
        collectionBehavior = [.transient, .fullScreenAuxiliary, .ignoresCycle, .canJoinAllSpaces]
        animationBehavior = .none
        contentView = card
        setFrame(frame, display: false)
    }

    static func placement(size: NSSize, below button: NSRect, within screen: NSRect) -> NSRect {
        let x = min(max(screen.minX + 8, (button.midX - size.width / 2).rounded()),
                    screen.maxX - size.width - 8)
        return NSRect(origin: NSPoint(x: x, y: button.minY - size.height - 6), size: size)
    }
}

@MainActor
final class DateCardView: NSView {
    private let info: StatusDate.Info

    init(info: StatusDate.Info) {
        self.info = info
        let width: CGFloat = info.year == info.weekYear ? 236 : 280
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 100))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        func gray(_ level: CGFloat) -> NSColor { NSColor(srgbRed: level, green: level, blue: level, alpha: 1) }
        func box(_ rect: CGRect, radius: CGFloat) -> NSBezierPath {
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        }
        func text(_ label: String, size: CGFloat, weight: NSFont.Weight, gray level: CGFloat,
                  x: CGFloat, centerY: CGFloat, center: Bool = false) {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: gray(level)
            ]
            let string = label as NSString
            let measured = string.size(withAttributes: attributes)
            let point = NSPoint(x: x - (center ? measured.width / 2 : 0), y: centerY - measured.height / 2)
            string.draw(at: point, withAttributes: attributes)
        }

        let background = box(bounds.insetBy(dx: 0.5, dy: 0.5), radius: 15)
        NSGradient(starting: gray(0.108), ending: gray(0.16))?.draw(in: background, angle: 90)
        gray(0.31).setStroke()
        background.lineWidth = 0.75
        background.stroke()

        // Reuse the clock's artwork and its center seam, including on single-digit days.
        let face = NSRect(x: 14, y: 14, width: 72, height: 72)
        let outline = box(face, radius: face.width * CardArtwork.cornerFraction)
        let scale = max(1, abs(context.ctm.a))
        let side = (face.width * scale).rounded()
        if let image = CardArtwork.render(String(info.day), period: nil, pixels: CGSize(width: side, height: side)) {
            context.saveGState()
            outline.addClip()
            context.draw(image, in: face)
            context.restoreGState()
            outline.lineWidth = 0.5
            gray(0.24).setStroke()
            outline.stroke()
        }

        text("\(info.year) 年 \(info.month) 月", size: 13, weight: .medium, gray: 0.76, x: 102, centerY: 78)
        text(info.weekday, size: 19, weight: .semibold, gray: 0.97, x: 101, centerY: 51)
        let week = NSRect(x: 167, y: 41, width: bounds.width - 181, height: 20)
        gray(0.217).setFill()
        box(week, radius: 6).fill()
        text(info.weekLabel, size: 11, weight: .medium, gray: 0.86, x: week.midX, centerY: week.midY, center: true)
        let key = NSRect(x: 102, y: 14, width: 20, height: 15)
        gray(0.37).setStroke()
        let cap = box(key, radius: 3.5)
        cap.lineWidth = 0.75
        cap.stroke()
        text("⌥", size: 11, weight: .medium, gray: 0.76, x: key.midX, centerY: key.midY, center: true)
        text("点按复制日期", size: 11.5, weight: .regular, gray: 0.68, x: 128, centerY: key.midY)
    }
}
