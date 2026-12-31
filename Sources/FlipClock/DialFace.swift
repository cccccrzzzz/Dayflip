import AppKit

/// A composed face works in fixed design coordinates. ClockView scales a
/// single root layer across displays, including during live zoom.
@MainActor
protocol DialFace: AnyObject {
    var layer: CALayer { get }
    func update(reading: ClockReading, date: Date?, scale: CGFloat, animated: Bool)
}

extension ClockStyle {
    @MainActor
    func makeDial() -> (any DialFace)? {
        switch self {
        case .terminal: TerminalFace()
        case .nixie: NixieFace()
        case .word: WordFace()
        case .metro: MetroFace()
        default: nil
        }
    }

    var isLight: Bool { self == .mono || self == .word }

    var backdrop: CGColor {
        switch self {
        case .mono: dialColor(0xFFFFFF)
        case .word: dialColor(0xF3EFE6)
        default: dialColor(0)
        }
    }
}

func dialColor(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

/// Keep the contours as vectors, including on external Retina displays.
@MainActor
enum DialType {
    static func path(_ text: String, font: NSFont, in box: CGRect) -> CGPath {
        let path = CardArtwork.outlines(text, font: font, tracking: 0)
        let ink = path.boundingBoxOfPath
        guard !ink.isEmpty else { return path }
        let fit = min(box.width / ink.width, box.height / ink.height)
        let x = box.midX - ink.midX * fit
        var transform = CGAffineTransform(a: fit, b: 0, c: 0, d: fit,
                                         tx: x, ty: box.midY - ink.midY * fit)
        return path.copy(using: &transform) ?? path
    }
}
