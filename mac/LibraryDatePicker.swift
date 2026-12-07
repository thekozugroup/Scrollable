import SwiftUI

struct LibraryDatePicker: View {
    static let width: CGFloat = 264
    var cancel: (() -> Void)? = nil
    let apply: (CaptureDateRange) -> Void
    @Environment(\.calendar) private var calendar
    @Environment(\.dismiss) private var dismiss
    @State private var month = Date.now
    @State private var first: Date?
    @State private var hovered: Date?

    private var days: [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let range = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let offset = (calendar.component(.weekday, from: interval.start) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: offset) + range.map {
            calendar.date(byAdding: .day, value: $0 - 1, to: interval.start)
        }
    }

    var body: some View {
        let days = days
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(month.formatted(.dateTime.month(.wide).year()))
                    .fontWeight(.semibold)
                Spacer()
                monthButton("Previous month", icon: "chevron.left", step: -1)
                monthButton("Next month", icon: "chevron.right", step: 1)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 5) {
                ForEach(0..<7) { day in
                    Text(calendar.veryShortStandaloneWeekdaySymbols[(day + calendar.firstWeekday - 1) % 7])
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                ForEach(days.indices, id: \.self) { index in
                    if let day = days[index] { dayButton(day) }
                    else { Color.clear.frame(height: 27).accessibilityHidden(true) }
                }
            }
            Text(first == nil ? "Pick the first day" : "Pick the last day")
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(width: Self.width)
        .font(.system(size: 13))
        .onExitCommand {
            if let cancel { cancel() } else { dismiss() }
        }
    }

    private func monthButton(_ title: String, icon: String, step: Int) -> some View {
        Button(title, systemImage: icon) {
            guard let start = calendar.dateInterval(of: .month, for: month)?.start,
                  let next = calendar.date(byAdding: .month, value: step, to: start) else { return }
            month = next
            hovered = nil
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .frame(width: 20, height: 24)
    }

    private func dayButton(_ day: Date) -> some View {
        let selected = first == day
        let inPreview = first.map { (min($0, hovered ?? $0)...max($0, hovered ?? $0)).contains(day) } ?? false
        return Button {
            if let first, let range = CaptureDateRange.days(first, day, calendar: calendar) { apply(range) }
            else { first = day }
        } label: {
            Text(day.formatted(.dateTime.day()))
                .frame(maxWidth: .infinity)
                .frame(height: 27)
                .background(inPreview ? Color.primary.opacity(selected ? 0.18 : 0.08) : .clear, in: Capsule())
                .overlay {
                    if calendar.isDateInToday(day) { Circle().strokeBorder(.secondary.opacity(0.5)).frame(width: 26) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .onHover { if $0 { hovered = day } else if hovered == day { hovered = nil } }
    }
}

enum DateCascade {
    case periods, calendar

    struct Layout {
        static let menuWidth: CGFloat = 220
        let periods: CGPoint
        let calendar: CGPoint

        init(menuX: CGFloat, menuY: CGFloat, hasSource: Bool, size: CGSize) {
            let gap: CGFloat = 6
            let rowHeight: CGFloat = 32
            let periodsOnRight = menuX + 2 * Self.menuWidth + gap <= size.width
            let periodsX = periodsOnRight ? menuX + Self.menuWidth + gap : max(gap, menuX - Self.menuWidth - gap)
            let dateRow = menuY + (hasSource ? 3 : 2) * rowHeight
            let periodsY = max(gap, min(dateRow, size.height - 224))
            periods = CGPoint(x: periodsX, y: periodsY)

            let right = periodsX + Self.menuWidth + gap
            let left = periodsX - LibraryDatePicker.width - gap
            let fitsRight = right + LibraryDatePicker.width <= size.width
            let calendarX = fitsRight && (periodsOnRight || left < gap) ? right : max(gap, left)
            let customRow = periodsY + CGFloat(LibraryDatePeriod.allCases.count) * rowHeight + 11
            calendar = CGPoint(x: calendarX, y: max(gap, min(customRow, size.height - 288)))
        }
    }
}
