import AppKit

// Work in a 1024-point square, with the fold at y = 512.
func color(_ rgb: Int) -> CGColor {
    CGColor(srgbRed: CGFloat(rgb >> 16) / 255,
            green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
}

func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func numerals() -> CGPath {
    var transform = CGAffineTransform(a: 0.76, b: 0, c: 0, d: 0.76, tx: 132, ty: 132)
    return DialDigits.path(for: "12").copy(using: &transform)!
}

let digits = numerals()
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func render(_ pixels: Int) -> Data {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                        bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(pixels) / 1024
    ctx.scaleBy(x: scale, y: scale)

    func shade(_ path: CGPath, _ stops: [Int]) {
        let gradient = CGGradient(colorsSpace: space, colors: stops.map(color) as CFArray,
                                  locations: nil)!
        let rect = path.boundingBoxOfPath
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.maxY),
                               end: CGPoint(x: rect.midX, y: rect.minY), options: [])
        ctx.restoreGState()
    }

    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14 * scale), blur: 24 * scale,
                  color: CGColor(gray: 0, alpha: 0.38))
    ctx.addPath(rounded(body, 186))
    ctx.fillPath()
    ctx.restoreGState()
    shade(rounded(body, 186), [0x696a6c, 0x26272a, 0x141517])
    shade(rounded(body.insetBy(dx: 6, dy: 6), 180), [0x222325, 0x08090a])

    let plate = rounded(body.insetBy(dx: 20, dy: 20), 166)
    ctx.saveGState()
    ctx.addPath(plate)
    ctx.clip()
    shade(plate, [0x494a4d, 0x292a2d, 0x17181a])
    shade(digits, [0xfffdf6, 0xeae8e2])

    // Give the lower leaf a thin lit lip; keep the split readable in the Dock.
    let seam = max(12, 0.75 / scale)
    ctx.setFillColor(CGColor(gray: 0, alpha: 0.13))
    ctx.fill(CGRect(x: 100, y: 512, width: 824, height: 412))
    ctx.setFillColor(CGColor(gray: 1, alpha: 0.19))
    ctx.fill(CGRect(x: 100, y: 509 - seam / 2, width: 824, height: 3))
    ctx.setFillColor(color(0x080809))
    ctx.fill(CGRect(x: 100, y: 512 - seam / 2, width: 824, height: seam))
    ctx.restoreGState()

    for x: CGFloat in [152, 872] {
        let pin = CGRect(x: x - 15, y: 472, width: 30, height: 80)
        shade(rounded(pin.insetBy(dx: -6, dy: -6), 13), [0x080809, 0x343538])
        shade(rounded(pin, 8), [0x343537, 0x929396, 0x48494c, 0x191a1d])
    }
    let bitmap = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return bitmap.representation(using: .png, properties: [:])!
}

@main
enum MakeIcon {
    static func main() throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let suffix = scale == 2 ? "@2x" : ""
                let file = output.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
                try render(size * scale).write(to: file)
            }
        }
    }
}
