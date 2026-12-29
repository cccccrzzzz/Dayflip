import AppKit

@MainActor
struct ClockLayout {
    let left: CGRect
    let right: CGRect

    init(size: CGSize, scale: CGFloat, zoom: Int) {
        // Snap the hinge and both edges to device pixels, even on a 1× display.
        let widthFraction = 0.80 + CGFloat(zoom) * 0.04
        let available = min(size.width / 2.045, size.height * CardArtwork.aspect)
        let w = floor(available * widthFraction * scale / 2) * 2
        let h = floor(w / CardArtwork.aspect / 2) * 2
        let halfGap = (w * 0.0225).rounded()
        let mid = (size.width * scale / 2).rounded()
        let y = ((size.height * scale - h) / 2).rounded()
        left = CGRect(x: (mid - halfGap - w) / scale, y: y / scale, width: w / scale, height: h / scale)
        right = left.offsetBy(dx: (w + 2 * halfGap) / scale, dy: 0)
    }
}

@MainActor
final class ClockView: NSView {
    static let zoomRange = -10...4

    private let hours = FlipCard()
    private let minutes = FlipCard()
    private var reading: ClockReading?
    var onMouseMoved: (() -> Void)?
    var zoom = 0 {
        didSet { needsLayout = true }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.addSublayer(hours.layer)
        layer?.addSublayer(minutes.layer)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.inVisibleRect, .activeInKeyWindow, .mouseMoved],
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

    func display(_ next: ClockReading, animate: Bool) {
        let shouldFlip = animate && reading.map(next.follows) == true
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        reading = next
        setAccessibilityValue(next.accessibilityText)
        render(animated: shouldFlip)
    }

    private func render(animated: Bool) {
        guard let reading, bounds.width > 0, bounds.height > 0 else { return }
        let scale = window?.backingScaleFactor ?? 1
        let layout = ClockLayout(size: bounds.size, scale: scale, zoom: zoom)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        hours.layer.frame = layout.left
        minutes.layer.frame = layout.right
        // Let Core Animation scale the existing faces during a live resize.
        if !inLiveResize {
            hours.show(reading.hours, period: reading.period, scale: scale, animated: animated)
            minutes.show(reading.minutes, scale: scale, animated: animated)
        }
    }

    override func mouseMoved(with event: NSEvent) {
        onMouseMoved?()
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { window?.toggleFullScreen(nil) }
    }
}
