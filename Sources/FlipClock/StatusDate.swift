import Foundation

enum StatusDate {
    static func dayNumber(for date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        String(localCalendar(timeZone).component(.day, from: date))
    }

    static func title(for date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        let calendar = localCalendar(timeZone)
        return "\(calendar.component(.month, from: date))月\(calendar.component(.day, from: date))日"
    }

    static func nextUpdate(after date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> Date {
        // A local day can be shorter or longer than 24 hours.
        localCalendar(timeZone).dateInterval(of: .day, for: date)?.end
            ?? date.addingTimeInterval(60)
    }

    private static func localCalendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}
