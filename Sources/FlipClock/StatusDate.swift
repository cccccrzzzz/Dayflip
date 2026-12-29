import Foundation

enum StatusDate {
    static func details(for date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        var iso = Calendar(identifier: .iso8601)
        iso.timeZone = timeZone
        let weekYear = iso.component(.yearForWeekOfYear, from: date)
        let week = iso.component(.weekOfYear, from: date)
        let index = iso.component(.weekday, from: date) - 1
        let weekday = ["日", "一", "二", "三", "四", "五", "六"][index]
        return "\(title(for: date, timeZone: timeZone)) · 星期\(weekday) · \(weekYear) 年第 \(week) 周"
    }

    static func copyText(for date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        let calendar = localCalendar(timeZone)
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    static func monthDay(
        for date: Date, timeZone: TimeZone = .autoupdatingCurrent
    ) -> (month: String, day: String) {
        let calendar = localCalendar(timeZone)
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        return (String(format: "%02d", month), String(format: "%02d", day))
    }

    static func isNight(at date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> Bool {
        let hour = localCalendar(timeZone).component(.hour, from: date)
        return hour >= 22 || hour < 7
    }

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
