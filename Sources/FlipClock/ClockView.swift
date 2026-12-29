import AppKit

@MainActor
struct ClockLayout {
    let frames: [CGRect]
    var left: CGRect { frames[0] }
    var right: CGRect { frames[1] }

    init(size: CGSize, scale: CGFloat, zoom: Int, style: ClockStyle = .classic) {
        // Calculate everything in whole pixels, keeping the hinge exactly halfway down each leaf.
        let widthFraction = 0.92 + CGFloat(zoom) * (zoom > 0 ? 0.015 : 0.045)
        let mid = (size.width * scale / 2).rounded()
        let gap: CGFloat = switch style {
        case .departures: 0.14
        case .mono: 0.18
        case .studio: 0.055
        case .matrix: 0.13
        case .classic, .ghost: 0.08
        }
        let span = style == .departures ? 2.456 : 2.0
        let available = min(size.width / (span + gap), size.height)
        let height = floor(available * widthFraction * scale / 2) * 2
        let halfGap = (height * gap / 2).rounded()
        let y = ((size.height * scale - height) / 2).rounded()
        func tile(_ x: CGFloat, _ width: CGFloat) -> CGRect {
            CGRect(x: x / scale, y: y / scale, width: width / scale, height: height / scale)
        }
        if style == .departures {
            let width = floor(height * 0.60)
            let pitch = width + (height * 0.028).rounded()
            let left = mid - halfGap - width
            let right = mid + halfGap
            frames = [left - pitch, left, right, right + pitch].map { tile($0, width) }
        } else {
            frames = [tile(mid - halfGap - height, height), tile(mid + halfGap, height)]
        }
    }
}

@MainActor
final class ClockView: NSView {
    static let zoomRange = -10...4

    private var cards: [FlipCard] = []
    private var separator: CAShapeLayer?
    private var nightShade: CALayer?
    var style: ClockStyle = .classic {
        didSet {
            guard oldValue != style else { return }
            installStyle()
            render(animated: false)
        }
    }
    private var reading: ClockReading?
    private var preview: (month: String, day: String)?
    private var dimmed = false
    var onMouseMoved: (() -> Void)?
    var zoom = 0 {
        didSet { needsLayout = true }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        installStyle()
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.inVisibleRect, .activeInActiveApp, .mouseMoved],
            owner: self, userInfo: nil
        ))
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel("当前时间")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isOpaque: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }

    override func layout() {
        super.layout()
        render(animated: false)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        needsLayout = true
    }

    func display(_ next: ClockReading, animate: Bool, previewDate: Date? = nil, dimmed: Bool = false,
                 at time: CFTimeInterval = CACurrentMediaTime()) {
        let changedMode = (preview == nil) != (previewDate == nil)
        let shouldFlip = animate && (changedMode || reading.map(next.follows) == true)
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        reading = next
        self.dimmed = dimmed
        preview = previewDate.map { StatusDate.monthDay(for: $0) }
        setAccessibilityLabel(preview == nil ? "当前时间" : "今天的日期")
        setAccessibilityValue(previewDate.map { StatusDate.title(for: $0) } ?? next.accessibilityText)
        render(animated: shouldFlip, upward: changedMode && previewDate == nil, at: time)
    }

    private func render(animated: Bool, upward: Bool = false, at time: CFTimeInterval = CACurrentMediaTime()) {
        guard let reading, bounds.width > 0, bounds.height > 0 else { return }
        let scale = window?.backingScaleFactor ?? 1
        let layout = ClockLayout(size: bounds.size, scale: scale, zoom: zoom, style: style)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        for (index, card) in cards.enumerated() {
            card.layer.frame = layout.frames[index]
            card.layer.opacity = dimmed && style != .mono ? 0.48 : 1
        }
        if let separator {
            let h = layout.left.height
            let x = (layout.left.maxX + layout.right.minX) / 2
            let path = CGMutablePath()
            if preview == nil {
                let r = max(1, (h * 0.022 * scale).rounded()) / scale
                for y in [-h * 0.14, h * 0.14] {
                    path.addEllipse(in: CGRect(x: -r, y: y - r, width: r * 2, height: r * 2))
                }
            } else {
                // Month and day are not a time. Keep the slash inside the gap between the leaves.
                path.move(to: CGPoint(x: -h * 0.074, y: -h * 0.26))
                path.addLine(to: CGPoint(x: -h * 0.053, y: -h * 0.26))
                path.addLine(to: CGPoint(x: h * 0.074, y: h * 0.26))
                path.addLine(to: CGPoint(x: h * 0.053, y: h * 0.26))
                path.closeSubpath()
            }
            separator.bounds = path.boundingBoxOfPath.insetBy(dx: -1, dy: -1)
            separator.position = CGPoint(x: x, y: layout.left.midY)
            separator.contentsScale = scale
            separator.path = path
            nightShade?.frame = bounds
            nightShade?.opacity = dimmed ? 0.72 : 0
        }

        // Scale the existing faces during a live resize. Share a single animation start time.
        guard !inLiveResize else { return }
        let left = preview?.month ?? reading.hours
        let right = preview?.day ?? reading.minutes
        let period = preview == nil ? reading.period : nil
        let month = preview == nil ? nil : "MONTH"
        let day = preview == nil ? nil : "DAY"
        func show(_ index: Int, _ text: String, _ period: String?, _ caption: String?) {
            cards[index].show(text, period: period, caption: caption, scale: scale,
                              animated: animated, upward: upward, at: time)
        }
        if style == .departures {
            // The leftmost module is blank except for AM/PM at single-digit hours.
            let dateLeaf = preview == nil ? nil : ""
            show(0, String(left.dropLast()), period, month)
            show(1, String(left.suffix(1)), nil, dateLeaf)
            show(2, String(right.dropLast()), nil, day)
            show(3, String(right.suffix(1)), nil, dateLeaf)
        } else {
            show(0, left, period, month)
            show(1, right, nil, day)
        }
    }

    private func installStyle() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        cards.forEach { $0.layer.removeFromSuperlayer() }
        separator?.removeFromSuperlayer()
        nightShade?.removeFromSuperlayer()
        separator = nil
        nightShade = nil
        cards = (0..<style.tileCount).map { _ in FlipCard(style: style) }
        layer?.backgroundColor = (style == .mono ? NSColor.white : .black).cgColor
        for card in cards { layer?.addSublayer(card.layer) }
        if style == .mono {
            let mark = CAShapeLayer()
            mark.fillColor = NSColor(white: 0.09, alpha: 1).cgColor
            layer?.addSublayer(mark)
            separator = mark
            // Shade the paper and ink together so the card edges stay invisible.
            let shade = CALayer()
            shade.backgroundColor = NSColor.black.cgColor
            shade.opacity = 0
            layer?.addSublayer(shade)
            nightShade = shade
        }
    }

    override func mouseMoved(with event: NSEvent) {
        onMouseMoved?()
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { window?.toggleFullScreen(nil) }
    }
}
