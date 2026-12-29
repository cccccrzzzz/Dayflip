import Foundation

enum StatusDate {
    struct Info {
        let year, month, day, weekYear, week: Int
        let weekday: String

        init(_ date: Date, timeZone: TimeZone = .autoupdatingCurrent) {
            let local = StatusDate.localCalendar(timeZone)
            year = local.component(.year, from: date)
            month = local.component(.month, from: date)
            day = local.component(.day, from: date)
            var iso = Calendar(identifier: .iso8601)
            iso.timeZone = timeZone
            weekYear = iso.component(.yearForWeekOfYear, from: date)
            week = iso.component(.weekOfYear, from: date)
            let index = iso.component(.weekday, from: date) - 1
            weekday = "星期" + ["日", "一", "二", "三", "四", "五", "六"][index]
        }

        var weekLabel: String {
            (weekYear == year ? "" : "\(weekYear) 年") + "第 \(week) 周"
        }
    }

    static func details(for date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        let info = Info(date, timeZone: timeZone)
        return "\(info.month)月\(info.day)日 · \(info.weekday) · \(info.weekYear) 年第 \(info.week) 周"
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
