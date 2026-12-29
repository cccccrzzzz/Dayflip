import Foundation

struct MonthCalendar {
    let year: Int
    let month: Int
    let today: Int
    let firstColumn: Int
    let dayCount: Int
    let lunarDate: String
    private let timeZone: TimeZone

    init(_ date: Date, timeZone: TimeZone = .autoupdatingCurrent) {
        self.timeZone = timeZone
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        year = calendar.component(.year, from: date)
        month = calendar.component(.month, from: date)
        today = calendar.component(.day, from: date)
        let start = calendar.dateInterval(of: .month, for: date)?.start ?? date
        firstColumn = calendar.component(.weekday, from: start) - 1
        dayCount = calendar.range(of: .day, in: .month, for: date)?.count ?? 0

        lunarDate = Self.lunarLabel(for: date, timeZone: timeZone)
    }

    var rowCount: Int { (firstColumn + dayCount + 6) / 7 }

    func column(for day: Int) -> Int { (firstColumn + day - 1) % 7 }

    func row(for day: Int) -> Int { (firstColumn + day - 1) / 7 }

    func lunarDate(for day: Int) -> String {
        guard day > 0, day <= dayCount else { return "" }
        if day == today { return lunarDate }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        // Noon avoids skipped or repeated midnight hours during local time changes.
        let parts = DateComponents(year: year, month: month, day: day, hour: 12)
        guard let date = calendar.date(from: parts) else { return "" }
        return Self.lunarLabel(for: date, timeZone: timeZone)
    }

    private static func lunarLabel(for date: Date, timeZone: TimeZone) -> String {
        var lunar = Calendar(identifier: .chinese)
        lunar.timeZone = timeZone
        let parts = lunar.dateComponents([.month, .day], from: date)
        let months = [
            "正月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "冬月", "腊月",
        ]
        let days = [
            "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
            "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
            "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十",
        ]
        guard let month = parts.month, (1...months.count).contains(month),
            let day = parts.day, (1...days.count).contains(day)
        else { return "" }
        return (parts.isLeapMonth == true ? "闰" : "") + months[month - 1] + days[day - 1]
    }
}
