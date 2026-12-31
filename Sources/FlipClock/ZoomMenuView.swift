import AppKit

/// The menu stays open while NSSlider tracks the pointer. Keep the final
/// commit separate from the live updates, including a drag back to its start.
@MainActor
private final class ZoomSlider: NSSlider {
    private(set) var isDragging = false

    override func mouseDown(with event: NSEvent) {
        isDragging = true
        super.mouseDown(with: event)
        isDragging = false
        sendAction(action, to: target)
    }
}

@MainActor
final class ZoomMenuView: NSView {
    private let slider = ZoomSlider()
    private let level = NSTextField(labelWithString: "")
    private let smaller = NSButton()
    private let larger = NSButton()
    private let reset = NSButton()
    private let range = ClockView.zoomRange
    private let change: (Int, Bool) -> Void

    init(zoom: Int, change: @escaping (Int, Bool) -> Void) {
        self.change = change
        super.init(frame: NSRect(x: 0, y: 0, width: 248, height: 64))
        autoresizingMask = [.width]
        let title = NSTextField(labelWithString: "时钟大小")
        title.font = .menuFont(ofSize: 0)
        title.frame = NSRect(x: 28, y: 37, width: 110, height: 19)
        addSubview(title)
        level.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
        level.textColor = .secondaryLabelColor
        level.alignment = .right
        level.frame = NSRect(x: 145, y: 38, width: 60, height: 16)
        level.autoresizingMask = [.minXMargin]
        addSubview(level)

        func button(_ control: NSButton, _ symbol: String, _ label: String, x: CGFloat, y: CGFloat,
                    action: Selector) {
            control.title = ""
            control.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
            control.imagePosition = .imageOnly
            control.isBordered = false
            control.controlSize = .small
            control.toolTip = label
            control.setAccessibilityLabel(label)
            control.frame = NSRect(x: x, y: y, width: 24, height: 24)
            if x > bounds.midX { control.autoresizingMask = [.minXMargin] }
            control.target = self
            control.action = action
            addSubview(control)
        }
        button(reset, "arrow.counterclockwise", "恢复默认大小", x: 212, y: 34, action: #selector(resetSize))
        button(smaller, "minus", "缩小", x: 10, y: 9, action: #selector(step(_:)))
        button(larger, "plus", "放大", x: 214, y: 9, action: #selector(step(_:)))

        slider.frame = NSRect(x: 36, y: 4, width: 176, height: 30)
        slider.autoresizingMask = [.width]
        slider.minValue = 1
        slider.maxValue = Double(range.count)
        slider.numberOfTickMarks = range.count
        slider.allowsTickMarkValuesOnly = true
        slider.isContinuous = true
        #if compiler(>=6.2)
        if #available(macOS 26, *) { slider.tintProminence = .primary }
        #endif
        slider.setAccessibilityLabel("时钟大小")
        slider.target = self
        slider.action = #selector(slid)
        addSubview(slider)
        update(zoom: zoom)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func update(zoom: Int) {
        let index = zoom - range.lowerBound + 1
        if slider.integerValue != index { slider.integerValue = index }
        level.stringValue = "\(index) / \(range.count)"
        slider.setAccessibilityValueDescription("第 \(index) 档，共 \(range.count) 档")
        smaller.isEnabled = zoom > range.lowerBound
        larger.isEnabled = zoom < range.upperBound
        reset.isEnabled = zoom != 0
    }

    private var zoom: Int { range.lowerBound + slider.integerValue - 1 }
    @objc private func slid() { change(zoom, slider.isDragging) }
    @objc private func resetSize() { change(0, false) }
    @objc private func step(_ sender: NSButton) { change(zoom + (sender === larger ? 1 : -1), false) }
}
