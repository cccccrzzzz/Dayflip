import AppKit

/// An ink front crosses each changed character. One small brush is shared
/// by all masks. Core Animation moves it without drawing new bitmaps.
@MainActor
enum WordInk {
    typealias Page = WordFace.Page

    static func install(on timeline: CardTimeline, from old: Page, to new: Page, scale: CGFloat) {
        func place(_ shape: CAShapeLayer) {
            shape.contentsScale = scale
            timeline.stack.addSublayer(shape)
        }

        let ink = dialColor(0x231F1A)
        // Compare positioned paths, not just text: a wider phrase can move
        // otherwise identical characters. Keep stationary ink fully opaque.
        for path in old.characters where new.characters.contains(path) {
            place(Page.shape(path, color: ink))
        }
        for (page, other, entering) in [(old, new, false), (new, old, true)] {
            for path in page.characters where !other.characters.contains(path) {
                let letter = Page.shape(path, color: ink)
                place(letter)
                wash(letter, entering: entering, on: timeline)
            }
            if !entering || old.words.heading != new.words.heading {
                let title = page.titleLayer()
                place(title)
                if old.words.heading != new.words.heading {
                    let y = title.position.y
                    let delay = entering ? 0.105 : 0
                    timeline.add(title, "opacity", values: entering ? [0, 1] : [1, 0],
                                 delay: delay, length: 0.105)
                    timeline.add(title, "position.y", values: entering ? [y - 11, y] : [y, y + 11],
                                 delay: delay, length: 0.105)
                }
            }
            if !entering || old.words.seal != new.words.seal {
                let seal = page.sealLayer()
                place(seal)
                if old.words.seal != new.words.seal {
                    stamp(seal, entering: entering, on: timeline)
                }
            }
        }
    }

    private static func wash(_ letter: CAShapeLayer, entering: Bool, on timeline: CardTimeline) {
        let box = letter.bounds
        let em = max(box.width, box.height)
        let mask = CALayer()
        mask.bounds = CGRect(x: 0, y: 0, width: em, height: em * 3)
        mask.position = CGPoint(x: box.midX, y: box.midY)
        mask.contents = brush
        if !entering { mask.setAffineTransform(CGAffineTransform(scaleX: -1, y: -1)) }
        letter.mask = mask

        // Stagger by the horizontal position on the paper, so unequal-length
        // phrases clear the same area before the incoming ink reaches it.
        let x = min(1, max(0, (box.midX - 185) / 1630))
        let delay = 0.229 * x + (entering ? 0.028 : 0)
        let length = entering ? 0.157 : 0.137
        let travel = box.height / 2 + em * 0.41
        timeline.add(mask, "position.y", values: [box.midY + travel, box.midY - travel],
                     curves: [CAMediaTimingFunction(controlPoints: 0.28, 0.10, 0.55, 0.94)],
                     delay: delay, length: length)
        timeline.add(letter, "opacity", values: entering ? [0.44, 1] : [1, 0.18],
                     delay: delay, length: length)
    }

    private static func stamp(_ seal: CAShapeLayer, entering: Bool, on timeline: CardTimeline) {
        let length = 0.108
        let delay = entering ? timeline.duration - length : 0
        timeline.add(seal, "transform.scale", values: entering ? [1.24, 1] : [1, 1.24],
                     curves: [CAMediaTimingFunction(name: entering ? .easeOut : .easeIn)],
                     delay: delay, length: length)
        timeline.add(seal, "transform.rotation.z", values: entering ? [-0.085, 0] : [0, 0.085],
                     delay: delay, length: length)
        timeline.add(seal, "opacity", values: entering ? [0, 0.50, 1] : [1, 0.50, 0],
                     times: entering ? [0, 0.38, 1] : [0, 0.62, 1], delay: delay, length: length)
    }

    // A tilted brush tip with uneven tufts and short dry streaks. It is
    // transparent below its edge and opaque above it, including both ends
    // of the mask's travel. Rotating by 180° makes the outgoing edge.
    private static let brush: CGImage = {
        let width = 128, height = width * 3
        let flags = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: flags)!
        let pixels = c.data!.assumingMemoryBound(to: UInt32.self)
        var seed: UInt32 = 238
        func noise() -> Double {
            seed = seed &* 1664525 &+ 1013904223
            return Double(seed >> 16) / 65536 - 0.5
        }
        for x in 0..<width {
            let u = Double(x) - 64
            let edge = 192 - u * 0.46 + 4.2 * sin(u * 0.14) + 2.4 * sin(u * 0.47) + 10 * noise()
            for row in 0..<height {
                let d = edge - Double(row)
                let alpha = min(1, max(0, 0.5 + (d + noise() * 3) / 12))
                pixels[row * width + x] = UInt32(alpha * 255) * 0x01010101
            }
        }
        return c.makeImage()!
    }()
}
