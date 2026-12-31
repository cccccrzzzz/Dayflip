import Foundation

struct ClockReading: Equatable, Sendable {
    let hours: String
    let minutes: String
    let period: String?

    private let use24Hour: Bool
    private let minuteIndex: Int
    private let utcOffset: Int
    let timeZone: TimeZone

    /// Other labels on the dial must refer to the same local minute as the digits.
    var minuteStart: Date { Date(timeIntervalSinceReferenceDate: TimeInterval(minuteIndex) * 60) }

    init(date: Date, use24Hour: Bool, calendar: Calendar = .autoupdatingCurrent) {
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        hours = use24Hour ? String(format: "%02d", hour) : String((hour + 11) % 12 + 1)
        minutes = String(format: "%02d", minute)
        period = use24Hour ? nil : (hour < 12 ? "AM" : "PM")
        self.use24Hour = use24Hour
        minuteIndex = Self.minuteIndex(for: date)
        timeZone = calendar.timeZone
        utcOffset = timeZone.secondsFromGMT(for: date)
    }

    var accessibilityText: String {
        "\(hours):\(minutes)" + (period.map { " " + $0 } ?? "")
    }

    func follows(_ previous: ClockReading) -> Bool {
        // A change in UTC offset skips or repeats local time, even on consecutive ticks.
        use24Hour == previous.use24Hour
            && minuteIndex == previous.minuteIndex + 1
            && utcOffset == previous.utcOffset
    }

    static func nextMinute(after date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: TimeInterval(minuteIndex(for: date) + 1) * 60)
    }

    private static func minuteIndex(for date: Date) -> Int {
        Int((date.timeIntervalSinceReferenceDate / 60).rounded(.down))
    }
}
