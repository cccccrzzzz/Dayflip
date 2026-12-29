import AppKit

@MainActor
struct ClockLayout {
    let left: CGRect
    let right: CGRect

    init(size: CGSize, scale: CGFloat, zoom: Int) {
        // Snap the hinge and both edges to device pixels, even on a 1× display.
        let widthFraction = 0.92 + CGFloat(zoom) * (zoom > 0 ? 0.015 : 0.045)
        let available = min(size.width / 2.08, size.height)
        let w = floor(available * widthFraction * scale / 2) * 2
        let h = w
        let halfGap = (w * 0.04).rounded()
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
    private var preview: (month: String, day: String)?
    private var dimmed = false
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

    func display(_ next: ClockReading, animate: Bool, previewDate: Date? = nil, dimmed: Bool = false) {
        let changedMode = (preview == nil) != (previewDate == nil)
        let shouldFlip = animate && (changedMode || reading.map(next.follows) == true)
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        reading = next
        self.dimmed = dimmed
        preview = previewDate.map { StatusDate.monthDay(for: $0) }
        setAccessibilityLabel(preview == nil ? "当前时间" : "今天的日期")
        setAccessibilityValue(previewDate.map { StatusDate.title(for: $0) } ?? next.accessibilityText)
        render(animated: shouldFlip, upward: changedMode && previewDate == nil)
    }

    private func render(animated: Bool, upward: Bool = false) {
        guard let reading, bounds.width > 0, bounds.height > 0 else { return }
        let scale = window?.backingScaleFactor ?? 1
        let layout = ClockLayout(size: bounds.size, scale: scale, zoom: zoom)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        hours.layer.frame = layout.left
        minutes.layer.frame = layout.right
        // Dimming is local to the two faces. The system brightness never changes.
        hours.layer.opacity = dimmed ? 0.48 : 1
        minutes.layer.opacity = hours.layer.opacity
        // Let Core Animation scale the existing faces during a live resize.
        if !inLiveResize {
            // Both cards must reverse at the same instant, including rapid taps.
            let time = CACurrentMediaTime()
            if let preview {
                hours.show(preview.month, caption: "MONTH", scale: scale, animated: animated, at: time)
                minutes.show(preview.day, caption: "DAY", scale: scale, animated: animated, at: time)
            } else {
                hours.show(reading.hours, period: reading.period, scale: scale, animated: animated,
                           upward: upward, at: time)
                minutes.show(reading.minutes, scale: scale, animated: animated, upward: upward, at: time)
            }
        }
    }

    override func mouseMoved(with event: NSEvent) {
        onMouseMoved?()
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { window?.toggleFullScreen(nil) }
    }
}
