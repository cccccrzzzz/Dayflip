import AppKit
import CoreText

struct ClockWords: Equatable {
    let phrase: String

    private static let digits = Array("零一二三四五六七八九")

    private static func number(_ n: Int) -> String {
        if n < 10 { return String(digits[n]) }
        let tens = n < 20 ? "" : String(digits[n / 10])
        return tens + "十" + (n % 10 == 0 ? "" : String(digits[n % 10]))
    }

    init(reading: ClockReading) {
        let hour = Int(reading.hours) ?? 0
        let minute = Int(reading.minutes) ?? 0
        let prefix: String
        if let period = reading.period {
            prefix = switch hour % 12 + (period == "PM" ? 12 : 0) {
            case 0: "午夜"
            case 1...4: "凌晨"
            case 5...7: "清晨"
            case 8...11: "上午"
            case 12: "中午"
            case 13...17: "下午"
            case 18: "傍晚"
            case 19...22: "晚上"
            default: "深夜"
            }
        } else {
            prefix = ""
        }
        let suffix = switch minute {
        case 0: "整"
        case 15: "一刻"
        case 30: "半"
        case 45: "三刻"
        default: (minute < 10 ? "零" : "") + Self.number(minute) + "分"
        }
        phrase = prefix + (hour == 2 ? "两" : Self.number(hour)) + "点" + suffix
    }

    init(date: Date, timeZone: TimeZone = .autoupdatingCurrent) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        phrase = Self.number(month) + "月" + Self.number(day) + "日"
    }
}

@MainActor
final class WordFace: DialFace {
    let layer = CALayer()
    private var pages: [Page] = []

    func update(reading: ClockReading, date: Date?, scale: CGFloat, animated: Bool) {
        let words = date.map { ClockWords(date: $0) } ?? ClockWords(reading: reading)
        let changed = pages.first?.words != words
        if changed {
            if pages.last?.words == words {
                pages.swapAt(0, 1)
            } else {
                if pages.count == 2 { pages.removeLast().root.removeFromSuperlayer() }
                let page = Page(words: words)
                pages.insert(page, at: 0)
                layer.addSublayer(page.root)
            }
        }
        for (index, page) in pages.enumerated() {
            page.root.contentsScale = scale
            if changed || !animated {
                page.show(index == 0, animated: animated && pages.count == 2)
            }
        }
    }

    /// A page keeps only its glyph outlines. Reversing Space reuses both
    /// pages and starts from the visible ink density, even mid-transition.
    @MainActor
    private final class Page {
        let root = CAShapeLayer()
        let words: ClockWords

        init(words: ClockWords) {
            self.words = words
            root.opacity = 0
            let path = Self.outlines(words.phrase)
            let bounds = path.boundingBoxOfPath.insetBy(dx: -2, dy: -2)
            root.bounds = bounds
            root.position = CGPoint(x: 1000, y: 420)
            root.path = path
            root.fillColor = dialColor(0x28241F)
        }

        private static func outlines(_ text: String) -> CGPath {
            let size: CGFloat = 284
            let tracking: CGFloat = 14
            let font = NSFont(name: "STSongti-SC-Regular", size: 1000)
                ?? NSFont(name: "PingFangSC-Regular", size: 1000) ?? NSFont.systemFont(ofSize: 1000)
            let face = CTFontCreateForString(font, text as CFString, CFRangeMake(0, text.utf16.count))
            // Use a common optical baseline. Centering individual glyph bounds
            // would move the horizontal stroke of 一 out of its normal position.
            var sample = UInt16(0x4E2D), center = CGGlyph()
            CTFontGetGlyphsForCharacters(face, &sample, &center, 1)
            let baseline = CTFontGetBoundingRectsForGlyphs(face, .horizontal, &center, nil, 1).midY
            let sizes = text.map { "点分刻月日".contains($0) ? size * 0.80 : size }
            let width = sizes.reduce(0, +) + tracking * CGFloat(sizes.count - 1)
            let shrink = min(1, 1640 / width)
            let path = CGMutablePath()
            var x: CGFloat = 0
            for (code, em) in zip(text.utf16, sizes) {
                var character = code, glyph = CGGlyph()
                let factor = shrink * em / 1000
                if CTFontGetGlyphsForCharacters(face, &character, &glyph, 1),
                   let outline = CTFontCreatePathForGlyph(face, glyph, nil) {
                    let origin = -baseline * factor - (size - em) * shrink * 0.25
                    path.addPath(outline, transform: .init(a: factor, b: 0, c: 0, d: factor, tx: x, ty: origin))
                }
                x += (em + tracking) * shrink
            }
            return path
        }

        func show(_ visible: Bool, animated: Bool) {
            let from = (root.presentation() ?? root).opacity
            root.opacity = visible ? 1 : 0
            root.removeAnimation(forKey: "ink")
            guard animated, from != root.opacity else { return }
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = from
            fade.toValue = root.opacity
            fade.duration = 0.22 * Double(abs(from - root.opacity))
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            root.add(fade, forKey: "ink")
        }
    }
}
