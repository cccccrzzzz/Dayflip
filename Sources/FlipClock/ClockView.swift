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
        if let canvas = style.canvasSize {
            let fit = min(size.width / canvas.width, size.height / canvas.height) * widthFraction
            let centerY = (size.height * scale / 2).rounded() / scale
            frames = [CGRect(x: mid / scale - canvas.width * fit / 2, y: centerY - canvas.height * fit / 2,
                             width: canvas.width * fit, height: canvas.height * fit)]
            return
        }
        let gap: CGFloat = switch style {
        case .departures: 0.14
        case .mono: 0.18
        case .studio: 0.055
        case .matrix: 0.13
        case .pixel: 0.095
        default: 0.08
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
    private var dial: (any DialFace)?
    var currentDate: () -> Date = Date.init
    private typealias MonthDay = (month: String, day: String)
    private var manualDate: MonthDay?
    private var drawnGeometry: Geometry?
    private struct Geometry: Equatable {
        let size: CGSize
        let scale: CGFloat
        let zoom: Int
    }
    var preparations: [Task<Void, Never>] {
        if let work = (dial as? NixieFace)?.preparation { return [work] }
        return cards.compactMap(\.preparation)
    }
    var isShowingDate: Bool { preview != nil }

    func endManualSession() {
        manualDate = nil
        for card in cards { card.clearSpare() }
    }
    private let nightShade = CALayer()
    var style: ClockStyle = .classic {
        didSet {
            guard oldValue != style else { return }
            installStyle()
            render(animated: false)
        }
    }
    private var reading: ClockReading?
    private var preview: Date?
    private var dimmed = false
    private var adjustingZoom = false
    var zoom = 0 {
        didSet { needsLayout = true }
    }

    func applyZoom(_ value: Int, dragging: Bool) {
        guard value != zoom || adjustingZoom != dragging else { return }
        adjustingZoom = dragging
        zoom = value
        layoutSubtreeIfNeeded()
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        nightShade.zPosition = 10
        nightShade.backgroundColor = NSColor.black.cgColor
        installStyle()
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
        // AppKit may request layout while a key is held. Leave an unchanged timeline alone.
        if drawnGeometry != geometry { render(animated: false) }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let glass = dial as? GlassFace {
            glass.attach(to: self)
            render(animated: false)
        }
    }

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        needsLayout = true
    }

    private var geometry: Geometry {
        Geometry(size: bounds.size, scale: window?.backingScaleFactor ?? 1, zoom: zoom)
    }

    func display(_ next: ClockReading, animate: Bool, previewDate: Date? = nil, dimmed: Bool = false,
                 prepareDate: Date? = nil, at time: CFTimeInterval = CACurrentMediaTime()) {
        let changedMode = (preview == nil) != (previewDate == nil)
        let shouldFlip = animate && (changedMode || reading.map(next.follows) == true)
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        reading = next
        self.dimmed = dimmed
        preview = previewDate
        if let prepareDate {
            manualDate = StatusDate.monthDay(for: previewDate ?? prepareDate)
        } else if manualDate != nil {
            endManualSession()
        }
        setAccessibilityLabel(preview == nil ? "当前时间" : "今天的日期")
        setAccessibilityValue(previewDate.map { StatusDate.title(for: $0) } ?? next.accessibilityText)
        render(animated: shouldFlip, upward: changedMode && previewDate == nil, at: time)
    }

    private func render(animated: Bool, upward: Bool = false, at time: CFTimeInterval = CACurrentMediaTime()) {
        guard let reading, bounds.width > 0, bounds.height > 0 else { return }
        let scale = geometry.scale
        let layout = ClockLayout(size: bounds.size, scale: scale, zoom: zoom, style: style)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if dimmed {
            nightShade.frame = bounds
            nightShade.opacity = style.isLight ? 0.72 : 0.52
            if nightShade.superlayer == nil { layer?.addSublayer(nightShade) }
        } else {
            nightShade.removeFromSuperlayer()
        }
        let resizing = inLiveResize || adjustingZoom
        drawnGeometry = resizing ? nil : geometry
        if let dial, let canvas = style.canvasSize {
            let frame = layout.left
            let fit = frame.width / canvas.width
            dial.layer.bounds = CGRect(origin: .zero, size: canvas)
            dial.layer.position = CGPoint(x: frame.midX, y: frame.midY)
            dial.layer.setAffineTransform(CGAffineTransform(scaleX: fit, y: fit))
            (dial as? GlassFace)?.layout(frame: frame, bounds: bounds)
            if !resizing || dial.layer.sublayers == nil {
                dial.update(reading: reading, date: preview, now: currentDate(),
                            scale: scale * fit, animated: animated)
                if let manualDate, preview == nil {
                    (dial as? NixieFace)?.prepare(month: manualDate.month, day: manualDate.day)
                }
            }
            return
        }
        var frames = layout.frames
        if style == .mono {
            // The separator is a narrow third tile. Its colon and slash share the exact
            // timing of the two numbers, including when Space is released mid-slide.
            frames.append(CGRect(x: layout.left.maxX, y: layout.left.minY,
                                 width: layout.right.minX - layout.left.maxX, height: layout.left.height))
        }
        // Request the local display's cadence only for the life of a CA animation.
        let maximum = Float(window?.screen?.maximumFramesPerSecond ?? 0)
        let rate = maximum > 0
            ? CAFrameRateRange(minimum: min(60, maximum), maximum: maximum, preferred: maximum)
            : .default
        for (card, frame) in zip(cards, frames) {
            card.frameRate = rate
            if card.layer.frame != frame { card.layer.frame = frame }
        }
        // Dragging a menu slider uses the same cheap preview as window resizing.
        guard !resizing else { return }
        let visible = values(for: reading, date: preview.map { StatusDate.monthDay(for: $0) })
        let alternate = manualDate.map { values(for: reading, date: preview == nil ? $0 : nil) }
        for (index, card) in cards.enumerated() {
            card.show(visible[index], scale: scale, animated: animated, upward: upward, at: time)
            if let alternate { card.prepare(alternate[index]) }
        }
    }

    private func values(for reading: ClockReading, date: MonthDay?) -> [CardValue] {
        let left = date?.month ?? reading.hours
        let right = date?.day ?? reading.minutes
        let period = date == nil ? reading.period : nil
        let month = date == nil ? nil : "MONTH"
        let day = date == nil ? nil : "DAY"
        if style == .departures {
            // Even an unchanged digit travels with the date, without a repeated caption.
            let dateLeaf = date == nil ? nil : ""
            return [
                CardValue(String(left.dropLast()), period: period, caption: month),
                CardValue(String(left.suffix(1)), caption: dateLeaf),
                CardValue(String(right.dropLast()), caption: day),
                CardValue(String(right.suffix(1)), caption: dateLeaf)
            ]
        }
        var values = [CardValue(left, period: period, caption: month), CardValue(right, caption: day)]
        if style == .mono { values.append(date == nil ? CardValue(":") : CardValue("/", caption: "")) }
        return values
    }

    private func installStyle() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        cards.forEach { $0.clearSpare(); $0.layer.removeFromSuperlayer() }
        cards.removeAll()
        (dial as? GlassFace)?.detach()
        dial?.layer.removeFromSuperlayer()
        nightShade.removeFromSuperlayer()
        layer?.backgroundColor = style.backdrop
        dial = style.makeDial()
        if let dial {
            layer?.addSublayer(dial.layer)
            (dial as? GlassFace)?.attach(to: self)
            return
        }
        let count = style.tileCount + (style == .mono ? 1 : 0)
        cards = (0..<count).map { _ in FlipCard(style: style) }
        for card in cards { layer?.addSublayer(card.layer) }
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { window?.toggleFullScreen(nil) }
    }
}
