import Foundation

struct CaptureDateRange: Equatable {
    var start: Int?
    var end: Int?
    var period: LibraryDatePeriod? = nil

    var title: String {
        if let period { return period.title }
        guard let start, let end, end > start else { return "Date range" }
        let format = Date.FormatStyle().month(.abbreviated).day()
        let first = Date(timeIntervalSince1970: Double(start)).formatted(format)
        let last = Date(timeIntervalSince1970: Double(end) - 1).formatted(format)
        return "\(first) – \(last)"
    }

    static func days(_ first: Date, _ last: Date, calendar: Calendar = .current) -> Self? {
        let start = calendar.startOfDay(for: min(first, last))
        let lastDay = calendar.startOfDay(for: max(first, last))
        guard let end = calendar.date(byAdding: .day, value: 1, to: lastDay) else { return nil }
        return Self(start: Int(start.timeIntervalSince1970), end: Int(end.timeIntervalSince1970))
    }
}

enum LibraryDatePeriod: String, CaseIterable, Codable {
    case today
    case thisWeek = "this_week"
    case lastWeek = "last_week"
    case thisMonth = "this_month"
    case lastMonth = "last_month"

    var title: String {
        switch self {
        case .today: "Today"
        case .thisWeek: "This week"
        case .lastWeek: "Last week"
        case .thisMonth: "This month"
        case .lastMonth: "Last month"
        }
    }

    func range(now: Date = .now, calendar: Calendar = .current) -> CaptureDateRange? {
        let component: Calendar.Component = switch self {
        case .today: .day
        case .thisWeek, .lastWeek: .weekOfYear
        case .thisMonth, .lastMonth: .month
        }
        guard let current = calendar.dateInterval(of: component, for: now) else { return nil }
        if self == .lastWeek || self == .lastMonth {
            guard let previous = calendar.dateInterval(of: component, for: current.start.addingTimeInterval(-1)) else { return nil }
            return CaptureDateRange(start: Int(previous.start.timeIntervalSince1970),
                                    end: Int(current.start.timeIntervalSince1970), period: self)
        }
        return CaptureDateRange(start: Int(current.start.timeIntervalSince1970),
                                end: Int(now.timeIntervalSince1970) + 1, period: self)
    }
}
