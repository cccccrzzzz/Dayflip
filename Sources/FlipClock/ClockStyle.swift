import Foundation

/// Stable values in UserDefaults. No view or artwork is loaded by the menu.
enum ClockStyle: String, CaseIterable, Sendable {
    case classic, ghost, departures, mono, matrix, studio

    enum Motion {
        case flip, dissolve, slide, scan

        func duration(forDate: Bool) -> TimeInterval {
            switch self {
            case .flip: forDate ? 0.30 : 0.50
            case .dissolve: 0.20
            case .slide: 0.24
            case .scan: 0.27
            }
        }
    }

    var motion: Motion {
        switch self {
        case .classic, .departures, .studio: .flip
        case .ghost: .dissolve
        case .mono: .slide
        case .matrix: .scan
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
        }
    }

    var tileCount: Int { self == .departures ? 4 : 2 }

    func neighbor(previous: Bool) -> Self {
        let choices = Self.allCases
        let index = choices.firstIndex(of: self)!
        return choices[(index + (previous ? choices.count - 1 : 1)) % choices.count]
    }
}
