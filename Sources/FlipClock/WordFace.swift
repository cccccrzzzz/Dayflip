import AppKit
import CoreText

struct ClockWords: Equatable {
    let heading: String
    let phrase: String
    let seal: String

    private static let digits = Array("零一二三四五六七八九")

    private static func number(_ n: Int) -> String {
        if n < 10 { return String(digits[n]) }
        let tens = n < 20 ? "" : String(digits[n / 10])
        return tens + "十" + (n % 10 == 0 ? "" : String(digits[n % 10]))
    }

    init(reading: ClockReading) {
        let hour = Int(reading.hours) ?? 0
        let minute = Int(reading.minutes) ?? 0
        let absolute = reading.period == nil ? hour : hour % 12 + (reading.period == "PM" ? 12 : 0)
        heading = switch absolute {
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
        let suffix = switch minute {
        case 0: "整"
        case 15: "一刻"
        case 30: "半"
        case 45: "三刻"
        default: (minute < 10 ? "零" : "") + Self.number(minute) + "分"
        }
        phrase = (hour == 2 ? "两" : Self.number(hour)) + "点" + suffix
        // The first of the twelve double hours spans 23:00 through 00:59.
        seal = String(Array("子丑寅卯辰巳午未申酉戌亥")[(absolute + 1) / 2 % 12]) + "时"
    }

    init(date: Date, timeZone: TimeZone = .autoupdatingCurrent) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        let weekday = calendar.component(.weekday, from: date)
        let numerals = Array("〇一二三四五六七八九")
        heading = String(String(year).compactMap { $0.wholeNumberValue.map { numerals[$0] } }) + "年"
        phrase = Self.number(month) + "月" + Self.number(day) + "日"
        seal = "周" + String(Array("日一二三四五六")[weekday - 1])
    }
}

@MainActor
final class WordFace: DialFace {
    let layer = CALayer()
    private var pages: [Page] = []

    private(set) var transition: CardTimeline?
    private var completion: Task<Void, Never>?

    func update(reading: ClockReading, date: Date?, scale: CGFloat, animated: Bool) {
        update(reading: reading, date: date, scale: scale, animated: animated,
               at: CACurrentMediaTime(), frameRate: .default)
    }

    func update(reading: ClockReading, date: Date?, scale: CGFloat, animated: Bool,
                at time: CFTimeInterval, frameRate: CAFrameRateRange) {
        let words = date.map { ClockWords(date: $0) } ?? ClockWords(reading: reading)
        let changed = pages.first?.words != words
        let reversing = changed && pages.last?.words == words
        let wasPressing = pages.first?.isDate == true && pages.last?.isDate == false
        if changed {
            if reversing {
                pages.swapAt(0, 1)
            } else {
                if pages.count == 2 { pages.removeLast().root.removeFromSuperlayer() }
                let page = Page(words: words, isDate: date != nil)
                pages.insert(page, at: 0)
                layer.addSublayer(page.root)
            }
        }
        for page in pages {
            for shape in page.root.sublayers ?? [] where shape.contentsScale != scale {
                shape.contentsScale = scale
            }
        }
        guard animated, pages.count == 2 else { finish(); return }
        guard changed else { return }
        if reversing, let transition {
            play(transition, from: transition.position(at: time), returning: !transition.returning, at: time)
            return
        }

        // Always build a date gesture in the clock-to-calendar direction.
        // If the minute ticked while Space was down, replace its clock endpoint.
        let returning = pages[1].isDate && !pages[0].isDate
        let resume = returning && wasPressing ? transition?.position(at: time) : nil
        finish()
        let start = pages[returning ? 0 : 1]
        let end = pages[returning ? 1 : 0]
        let timeline = CardTimeline(on: layer, duration: 0.44, frameRate: frameRate)
        transition = timeline
        for page in pages { page.root.opacity = 0 }
        WordInk.install(on: timeline, from: start, to: end, scale: scale)
        play(timeline, from: resume ?? (returning ? timeline.duration : 0), returning: returning, at: time)
    }

    private func play(_ timeline: CardTimeline, from position: CFTimeInterval,
                      returning: Bool, at time: CFTimeInterval) {
        completion?.cancel()
        let deadline = timeline.play(from: position, returning: returning, at: time)
        completion = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(max(0, deadline - CACurrentMediaTime()))) }
            catch { return }
            guard !Task.isCancelled else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self?.finish()
            CATransaction.commit()
        }
    }

    private func finish() {
        completion?.cancel()
        completion = nil
        transition?.stack.removeFromSuperlayer()
        transition = nil
        for (i, page) in pages.enumerated() { page.root.opacity = i == 0 ? 1 : 0 }
    }

    /// Static pages keep the original three shapes. Their glyph outlines
    /// also serve as the pieces of a temporary, reversible ink transition.
    @MainActor
    final class Page {
        let root = CALayer()
        let words: ClockWords
        let isDate: Bool
        let characters: [CGPath]
        let title: CGPath
        let seal: CGPath

        func titleLayer() -> CAShapeLayer { Self.shape(title, color: dialColor(0x6A5B4C)) }
        func sealLayer() -> CAShapeLayer { Self.shape(seal, color: dialColor(0xB93D2C), carved: true) }

        init(words: ClockWords, isDate: Bool) {
            self.words = words
            self.isDate = isDate
            root.opacity = 0
            root.allowsGroupOpacity = false
            let title = Self.outlines(words.heading, size: 65, tracking: 19, y: 682)
            let gap = title.boundingBoxOfPath.width / 2 + 57
            for x in [1000 - gap - 170, 1000 + gap] {
                title.addRect(CGRect(x: x, y: 681, width: 170, height: 2))
            }
            self.title = title
            var pieces: [CGPath] = []
            let phrase = Self.outlines(words.phrase, size: 305, tracking: 9, y: 416, fit: 1720) {
                pieces.append($0)
            }
            characters = pieces

            let seal = CGMutablePath()
            seal.addRoundedRect(in: CGRect(x: 925, y: 99, width: 150, height: 85),
                                cornerWidth: 7, cornerHeight: 7)
            seal.addRoundedRect(in: CGRect(x: 931, y: 105, width: 138, height: 73),
                                cornerWidth: 2, cornerHeight: 2)
            seal.addRect(CGRect(x: 934, y: 108, width: 132, height: 67))
            seal.addPath(Self.outlines(words.seal, size: 52, tracking: 5, y: 142, bold: true))
            self.seal = seal
            root.addSublayer(titleLayer())
            root.addSublayer(Self.shape(phrase, color: dialColor(0x231F1A)))
            root.addSublayer(sealLayer())
        }

        static func shape(_ path: CGPath, color: CGColor, carved: Bool = false) -> CAShapeLayer {
            let shape = CAShapeLayer()
            let bounds = path.boundingBoxOfPath.insetBy(dx: -2, dy: -2)
            shape.bounds = bounds
            shape.position = CGPoint(x: bounds.midX, y: bounds.midY)
            shape.path = path
            shape.fillColor = color
            shape.fillRule = carved ? .evenOdd : .nonZero
            return shape
        }

        private static func outlines(_ text: String, size: CGFloat, tracking: CGFloat,
                                     y: CGFloat, fit: CGFloat? = nil, bold: Bool = false,
                                     piece: ((CGPath) -> Void)? = nil) -> CGMutablePath {
            let font = NSFont(name: bold ? "STSongti-SC-Bold" : "STSongti-SC-Regular", size: 1000)
                ?? NSFont(name: "PingFangSC-Regular", size: 1000) ?? NSFont.systemFont(ofSize: 1000)
            let face = CTFontCreateForString(font, text as CFString, CFRangeMake(0, text.utf16.count))
            // Use a common optical baseline. Centering individual glyph bounds
            // would move the horizontal stroke of 一 out of its normal position.
            var sample = UInt16(0x4E2D), center = CGGlyph()
            CTFontGetGlyphsForCharacters(face, &sample, &center, 1)
            let baseline = CTFontGetBoundingRectsForGlyphs(face, .horizontal, &center, nil, 1).midY
            let sizes = text.map { fit != nil && "点分刻月日".contains($0) ? size * 0.74 : size }
            let width = sizes.reduce(0, +) + tracking * CGFloat(sizes.count - 1)
            let shrink = min(1, (fit ?? width) / width)
            let path = CGMutablePath()
            var x = 1000 - shrink * width / 2
            for (code, em) in zip(text.utf16, sizes) {
                var character = code, glyph = CGGlyph()
                let factor = shrink * em / 1000
                if CTFontGetGlyphsForCharacters(face, &character, &glyph, 1),
                   let outline = CTFontCreatePathForGlyph(face, glyph, nil) {
                    let origin = y - baseline * factor - (size - em) * shrink * 0.25
                    var placement = CGAffineTransform(a: factor, b: 0, c: 0, d: factor, tx: x, ty: origin)
                    path.addPath(outline, transform: placement)
                    if let piece, let glyphPath = outline.copy(using: &placement) { piece(glyphPath) }
                }
                x += (em + tracking) * shrink
            }
            return path
        }
    }
}
