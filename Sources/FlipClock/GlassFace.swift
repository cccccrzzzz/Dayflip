import AppKit
#if compiler(>=6.2)
import SwiftUI
#endif

/// The window server composites the native material. An outline remains
/// available for offscreen rendering, older Macs and reduced transparency.
@MainActor
final class GlassFace: DialFace {
    let layer = CALayer()
    private let landscape = CALayer()
    private let scene = GlassLandscape.shared()
    private let edge = CAShapeLayer()
    private var host: NSView?
    private var lastKey = ""
    private var lastPath: CGPath?
    private var present: ((CGPath) -> Void)?

    init() {
        landscape.contents = scene.image
        layer.zPosition = 1
        landscape.contentsGravity = .resizeAspectFill
        landscape.masksToBounds = true
        layer.addSublayer(edge)
    }

    func attach(to view: NSView) {
        if let root = view.layer, landscape.superlayer !== root {
            root.insertSublayer(landscape, below: layer)
        }
        #if compiler(>=6.2)
        if #available(macOS 26, *), view.window != nil, host == nil {
            let native = GlassHost(rootView: GlassDigits(path: CGMutablePath()))
            native.sizingOptions = []
            native.setAccessibilityElement(false)
            view.addSubview(native)
            host = native
            present = { [weak native] path in
                native?.rootView = GlassDigits(path: path)
            }
            lastKey = ""
        }
        #endif
    }

    func detach() {
        host?.removeFromSuperview()
        landscape.removeFromSuperlayer()
        host = nil
        present = nil
    }

    func layout(frame: CGRect, bounds: CGRect) {
        landscape.frame = bounds
        edge.frame = layer.bounds
        if let host {
            // Bound the system material pass on Retina and multi-display
            // setups. The thin vector rim stays at the full display scale.
            let backing = host.window?.backingScaleFactor ?? 1
            let factor = max(1, frame.width * backing / 760)
            let size = CGSize(width: frame.width / factor, height: frame.height / factor)
            let target = CGRect(origin: frame.origin, size: size)
            if host.frame != target { host.frame = target }
            host.layer?.setAffineTransform(.init(scaleX: factor, y: factor))
        }
    }

    func update(reading: ClockReading, date: Date?, now: Date, scale: CGFloat, animated: Bool) {
        let parts = date.map { StatusDate.monthDay(for: $0) }
        let text = parts.map { "\($0.month)/\($0.day)" } ?? "\(reading.hours):\(reading.minutes)"
        let marker = parts == nil ? reading.period : nil
        let key = text + (marker ?? "")
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let useSystem = host != nil && !reduced
        host?.isHidden = !useSystem
        edge.contentsScale = scale
        edge.fillColor = useSystem ? nil : dialColor(0xFFFFFF, alpha: reduced ? 0.96 : 0.58)
        edge.strokeColor = dialColor(0xFFFFFF, alpha: useSystem ? 0.55 : 0.85)
        edge.lineWidth = useSystem ? 2 : 2.5
        if lastKey != key {
            let font = NSFont.monospacedDigitSystemFont(ofSize: 500, weight: .bold)
            let rounded = font.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 500) }
            let digits = CGMutablePath()
            digits.addPath(DialType.path(text, font: rounded ?? font, tracking: -16,
                                         in: CGRect(x: 25, y: marker == nil ? 45 : 104, width: 1950,
                                                    height: marker == nil ? 630 : 590)))
            if let marker {
                digits.addPath(DialType.path(marker, font: .systemFont(ofSize: 100, weight: .bold),
                                             in: CGRect(x: 894, y: 0, width: 212, height: 70)))
            }
            lastPath = digits
            present?(digits)
            if animated && useSystem {
                let lift = CABasicAnimation(keyPath: "position.y")
                lift.isAdditive = true
                lift.fromValue = date != nil ? -7 : 7
                lift.toValue = 0
                lift.duration = 0.18
                lift.timingFunction = CAMediaTimingFunction(name: .easeOut)
                host?.layer?.add(lift, forKey: "lift")
                layer.add(lift, forKey: "lift")
            }
            lastKey = key
        }
        if !useSystem && animated && edge.path !== lastPath {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.18
            edge.add(fade, forKey: "fade")
        }
        edge.path = lastPath
    }
}

#if compiler(>=6.2)
@available(macOS 26, *)
private final class GlassHost: NSHostingView<GlassDigits> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

@available(macOS 26, *)
private struct GlassDigits: View {
    let path: CGPath

    private struct Glyphs: Shape {
        let outline: Path
        func path(in rect: CGRect) -> Path {
            outline.applying(CGAffineTransform(a: rect.width / 2000, b: 0, c: 0,
                                                     d: -rect.height / 720, tx: rect.minX, ty: rect.maxY))
        }
    }

    var body: some View {
        let glyphs = Glyphs(outline: Path(path))
        glyphs.fill(.linearGradient(colors: [.white.opacity(0.48), .white.opacity(0.2), .white.opacity(0.37)],
                                    startPoint: .top, endPoint: .bottom))
            .glassEffect(.clear, in: glyphs)
            .environment(\.colorScheme, .light)
            .allowsHitTesting(false)
    }
}
#endif

/// A small, static backdrop. The cut-glass contours sample this image,
/// without reading pixels from the user's desktop or polling for updates.
@MainActor
private final class GlassLandscape {
    private static weak var active: GlassLandscape?
    static func shared() -> GlassLandscape {
        if let active { return active }
        let landscape = GlassLandscape()
        active = landscape
        return landscape
    }

    let image = make()

    private static func make() -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: 1280, height: 800, bitsPerComponent: 8,
                                bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        func shade(_ colors: [UInt32], from start: CGPoint, to end: CGPoint) {
            let ramp = CGGradient(colorsSpace: space, colors: colors.map { dialColor($0) } as CFArray,
                                  locations: nil)!
            c.drawLinearGradient(ramp, start: start, end: end,
                                 options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        shade([0x071C44, 0x464B99, 0xAB739F, 0xF39977], from: CGPoint(x: 530, y: 800),
              to: CGPoint(x: 735, y: 310))
        func ridge(_ left: CGFloat, _ cp1: CGPoint, _ cp2: CGPoint, _ right: CGFloat,
                   _ colors: [UInt32], _ start: CGPoint, _ end: CGPoint) {
            c.saveGState()
            c.move(to: .zero)
            c.addLine(to: CGPoint(x: 0, y: left))
            c.addCurve(to: CGPoint(x: 1280, y: right), control1: cp1, control2: cp2)
            c.addLine(to: CGPoint(x: 1280, y: 0))
            c.closePath()
            c.clip()
            shade(colors, from: start, to: end)
            c.restoreGState()
        }
        ridge(615, CGPoint(x: 390, y: 610), CGPoint(x: 625, y: 165), 325,
              [0x99C9FE, 0x6673DB, 0x3E337D], CGPoint(x: 50, y: 638), CGPoint(x: 320, y: 272))
        ridge(152, CGPoint(x: 578, y: 140), CGPoint(x: 845, y: 565), 505,
              [0xFAA597, 0xBA6AB2, 0x202564], CGPoint(x: 1008, y: 499), CGPoint(x: 1106, y: 208))
        ridge(108, CGPoint(x: 522, y: 146), CGPoint(x: 745, y: 264), 471,
              [0xFE9DAF, 0x8E62C2, 0x172A6B], CGPoint(x: 1040, y: 394), CGPoint(x: 1109, y: 214))
        ridge(526, CGPoint(x: 330, y: 475), CGPoint(x: 875, y: 24), 162,
              [0x2F8CF6, 0x1A47AD, 0x071A4B], CGPoint(x: 20, y: 577), CGPoint(x: 255, y: 135))
        ridge(337, CGPoint(x: 482, y: 344), CGPoint(x: 835, y: -125), 22,
              [0x2763C7, 0x0C276C, 0x080F2D], CGPoint(x: 120, y: 384), CGPoint(x: 220, y: 22))
        return c.makeImage()
    }
}
