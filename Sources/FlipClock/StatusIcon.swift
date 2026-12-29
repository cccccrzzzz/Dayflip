import AppKit

@MainActor
enum StatusIcon {
    static func make(dayNumber: String) -> NSImage {
        let size = CGSize(width: 19, height: 16)
        let image = NSImage(size: size, flipped: false) { bounds in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(gray: 0, alpha: 1)
            context.addPath(CGPath(roundedRect: bounds, cornerWidth: 3, cornerHeight: 3, transform: nil))
            context.fillPath()
            context.setBlendMode(.clear)
            context.saveGState()
            context.translateBy(x: 2.3, y: 0.5)
            context.scaleBy(x: 0.015, y: 0.015)
            context.addPath(DialDigits.path(for: dayNumber))
            context.fillPath(using: .evenOdd)
            context.restoreGState()
            context.fill(CGRect(x: 0, y: 7.5, width: 19, height: 1))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "\(dayNumber)日"
        return image
    }
}
