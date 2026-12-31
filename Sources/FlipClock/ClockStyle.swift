import Foundation

/// Stable values in UserDefaults. No view or artwork is loaded by the menu.
enum ClockStyle: String, CaseIterable, Sendable {
    case classic, ghost, departures, mono, matrix, studio, pixel
    case glass, braun, terminal, nixie, word, metro

    enum Motion {
        case flip, dissolve, slide, scan, scatter

        func duration(forDate: Bool) -> TimeInterval {
            switch self {
            case .flip: forDate ? 0.40 : 0.50
            case .dissolve: 0.20
            case .slide: 0.24
            case .scan: 0.27
            case .scatter: forDate ? 0.44 : 0.58
            }
        }
    }

    /// Composed dials own their transitions, independent of the card timeline.
    var motion: Motion? {
        switch self {
        case .classic, .departures, .studio: .flip
        case .ghost: .dissolve
        case .mono: .slide
        case .matrix: .scan
        case .pixel: .scatter
        case .glass, .braun, .terminal, .nixie, .word, .metro: nil
        }
    }

    init(preference: String?) {
        self = preference.flatMap(Self.init(rawValue:)) ?? .classic
    }

    var title: String {
        switch self {
        case .classic: "Classic · 经典翻牌"
        case .ghost: "Ghost · 无框悬字"
        case .departures: "Departures · 航站楼"
        case .mono: "Mono · 瑞士排版"
        case .matrix: "Matrix · 琥珀点阵"
        case .studio: "Studio · 机械桌钟"
        case .pixel: "Pixel · 像素街机"
        case .glass: "Glass · 液态玻璃"
        case .braun: "Braun · 工业指针"
        case .terminal: "Terminal · 绿色终端"
        case .nixie: "Nixie · 辉光管"
        case .word: "Word · 中文时刻"
        case .metro: "NYC Metro · 纽约地铁"
        }
    }

    var canvasSize: CGSize? {
        switch self {
        case .glass: CGSize(width: 2000, height: 720)
        case .braun: CGSize(width: 1000, height: 1000)
        case .terminal: CGSize(width: 2000, height: 760)
        case .nixie: CGSize(width: 2000, height: 800)
        case .word: CGSize(width: 2000, height: 840)
        case .metro: CGSize(width: 2000, height: 940)
        default: nil
        }
    }

    var tileCount: Int {
        if canvasSize != nil { return 1 }
        return self == .departures ? 4 : 2
    }

    func neighbor(previous: Bool) -> Self {
        let choices = Self.allCases
        let index = choices.firstIndex(of: self)!
        return choices[(index + (previous ? choices.count - 1 : 1)) % choices.count]
    }
}
