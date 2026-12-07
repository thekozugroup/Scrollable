import Foundation

struct LaterPreset {
    let title: String
    let date: Date
    let key: String

    static func choices(now: Date = Date(), calendar: Calendar = .current) -> [LaterPreset] {
        let start = calendar.startOfDay(for: now)
        func date(days: Int, hour: Int) -> Date? {
            guard let day = calendar.date(byAdding: .day, value: days, to: start) else { return nil }
            return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)
        }
        let weekday = calendar.component(.weekday, from: now)
        var result: [LaterPreset] = []
        if calendar.component(.hour, from: now) < 17, let today = date(days: 0, hour: 18) {
            result.append(LaterPreset(title: "Later today", date: today, key: "1"))
        }
        if let tomorrow = date(days: 1, hour: 9) {
            result.append(LaterPreset(title: "Tomorrow", date: tomorrow, key: "2"))
        }
        if (2...6).contains(weekday), let saturday = date(days: 7 - weekday, hour: 9) {
            result.append(LaterPreset(title: "This weekend", date: saturday, key: "3"))
        }
        let daysToMonday = (9 - weekday) % 7
        if let monday = date(days: daysToMonday == 0 ? 7 : daysToMonday, hour: 9) {
            result.append(LaterPreset(title: "Next week", date: monday, key: "4"))
        }
        return result
    }
}
