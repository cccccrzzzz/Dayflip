import AppKit

@MainActor
enum StudioArtwork {
    static func draw(_ c: CGContext, text: String, period: String?, caption: String?) {
        let canvas = CGRect(x: 0, y: 0, width: 1000, height: 1000)
        let gray = CGColorSpaceCreateDeviceGray()
        c.saveGState()
        defer { c.restoreGState() }

        func gradient(_ rect: CGRect, _ radius: CGFloat, _ tones: [CGFloat], across: Bool = false) {
            let colors = tones.map { CGColor(gray: $0, alpha: 1) }
            guard let ramp = CGGradient(colorsSpace: gray, colors: colors as CFArray, locations: nil) else { return }
            let end = across ? CGPoint(x: rect.maxX, y: rect.minY) : CGPoint(x: rect.minX, y: rect.maxY)
            c.saveGState()
            c.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            c.clip()
            c.drawLinearGradient(ramp, start: rect.origin, end: end, options: [])
            c.restoreGState()
        }

        // A narrow brushed rim, a recessed channel and the matte painted face.
        func panel(_ inset: CGFloat, _ tones: [CGFloat]) {
            gradient(canvas.insetBy(dx: inset, dy: inset), 78 - inset, tones)
        }
        panel(0, [0.11, 0.18, 0.25, 0.39])
        panel(2.5, [0.067, 0.11, 0.16, 0.21])
        panel(12, [0.17, 0.055, 0.025])
        panel(15, [0.012, 0.008])
        panel(20, [0.065, 0.12, 0.24])
        panel(22, [0.078, 0.096, 0.125, 0.148])

        let scale: CGFloat = caption == nil ? 0.935 : 0.89
        c.saveGState()
        c.translateBy(x: 500 * (1 - scale), y: 500 * (1 - scale))
        c.scaleBy(x: scale, y: scale)
        c.addPath(DialDigits.path(for: text))
        c.clip(using: .evenOdd)
        gradient(canvas, 0, [0.79, 0.855, 0.91])
        c.restoreGState()

        if let caption {
            CardArtwork.typeset(caption, font: .systemFont(ofSize: 46, weight: .semibold),
                                 in: CGRect(x: 380, y: 74, width: 240, height: 40),
                                 gray: 0.68, context: c, tracking: 7)
        } else if let period {
            CardArtwork.typeset(period, font: .systemFont(ofSize: 54, weight: .bold),
                                 in: CGRect(x: 74, y: 885, width: 109, height: 52),
                                 gray: 0.79, context: c)
        }

        // A shadow under the upper lip and a sliver of light on the lower lip.
        c.setFillColor(gray: 0, alpha: 0.36)
        c.fill(CGRect(x: 20, y: 506, width: 960, height: 3))
        c.setFillColor(gray: 1, alpha: 0.13)
        c.fill(CGRect(x: 20, y: 492, width: 960, height: 2))
        c.setFillColor(gray: 0.006, alpha: 1)
        c.fill(CGRect(x: 20, y: 494, width: 960, height: 12))

        for x: CGFloat in [48, 952] {
            let socket = CGRect(x: x - 17, y: 448, width: 34, height: 104)
            gradient(socket, 10, [0.23, 0.055, 0.025])
            gradient(socket.insetBy(dx: 2, dy: 2), 8, [0.018, 0.006])
            gradient(socket.insetBy(dx: 6, dy: 8), 6, [0.065, 0.27, 0.32, 0.15, 0.045], across: true)
        }
    }
}
