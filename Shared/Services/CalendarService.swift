import Foundation
#if canImport(EventKit)
import EventKit
#endif

// MARK: - Time Progress & Calendar Month Matrix Engine

public struct TimeProgressMetrics: Sendable {
    public let yearFraction: Double
    public let monthFraction: Double
    public let weekFraction: Double
    public let dayFraction: Double
    public let dayOfYear: Int
    public let totalDaysInYear: Int
    public let dayOfMonth: Int
    public let totalDaysInMonth: Int
    public let weekOfYear: Int
}

public struct CalendarGridCell: Identifiable, Sendable {
    public let id: Int
    public let dayNumber: Int?
    public let isToday: Bool
    public let isWeekend: Bool
    public let isPastInMonth: Bool
}

public enum CalendarService {
    // MARK: - Year / Month / Week / Day Progress Calculation

    public static func computeTimeProgress(for date: Date = Date()) -> TimeProgressMetrics {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2 // Monday start

        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: date) ?? 1
        let totalDaysInYear = calendar.range(of: .day, in: .year, for: date)?.count ?? 365

        let dayOfMonth = calendar.component(.day, from: date)
        let totalDaysInMonth = calendar.range(of: .day, in: .month, for: date)?.count ?? 30

        let rawWeekday = calendar.component(.weekday, from: date) // 1=Sun ... 7=Sat
        let mondayBasedIndex = ((rawWeekday + 5) % 7) + 1         // 1=Mon ... 7=Sun

        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let second = calendar.component(.second, from: date)
        let secondsElapsed = Double(hour * 3600 + minute * 60 + second)
        let dayFraction = min(max(secondsElapsed / 86400.0, 0.0), 1.0)

        let yearFraction = min(max((Double(dayOfYear - 1) + dayFraction) / Double(totalDaysInYear), 0.0), 1.0)
        let monthFraction = min(max((Double(dayOfMonth - 1) + dayFraction) / Double(totalDaysInMonth), 0.0), 1.0)
        let weekFraction = min(max((Double(mondayBasedIndex - 1) + dayFraction) / 7.0, 0.0), 1.0)
        let weekOfYear = calendar.component(.weekOfYear, from: date)

        return TimeProgressMetrics(
            yearFraction: yearFraction,
            monthFraction: monthFraction,
            weekFraction: weekFraction,
            dayFraction: dayFraction,
            dayOfYear: dayOfYear,
            totalDaysInYear: totalDaysInYear,
            dayOfMonth: dayOfMonth,
            totalDaysInMonth: totalDaysInMonth,
            weekOfYear: weekOfYear
        )
    }

    // MARK: - Monthly 6x7 Grid Cells (Monday-First)

    public static func generateMonthGrid(for date: Date = Date()) -> [CalendarGridCell] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2

        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let todayDay = comps.day ?? 1
        guard let firstOfMonth = calendar.date(from: DateComponents(year: comps.year, month: comps.month, day: 1)),
              let range = calendar.range(of: .day, in: .month, for: firstOfMonth) else {
            return []
        }

        let firstWeekday = calendar.component(.weekday, from: firstOfMonth)
        let leadingBlanks = (firstWeekday + 5) % 7 // Monday = 0 blanks, Sunday = 6 blanks
        let totalDays = range.count

        var cells: [CalendarGridCell] = []
        let cellCount = (leadingBlanks + totalDays > 35) ? 42 : 35

        for idx in 0..<cellCount {
            let col = idx % 7
            let isWeekend = (col == 5 || col == 6)
            let dayNum = idx - leadingBlanks + 1
            if dayNum >= 1 && dayNum <= totalDays {
                cells.append(
                    CalendarGridCell(
                        id: idx,
                        dayNumber: dayNum,
                        isToday: dayNum == todayDay,
                        isWeekend: isWeekend,
                        isPastInMonth: dayNum < todayDay
                    )
                )
            } else {
                cells.append(
                    CalendarGridCell(
                        id: idx,
                        dayNumber: nil,
                        isToday: false,
                        isWeekend: isWeekend,
                        isPastInMonth: false
                    )
                )
            }
        }
        return cells
    }

    public static func monthHeaderTitle(for date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy.MM"
        return formatter.string(from: date)
    }

    public static func weekdayShortTitle(for date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE"
        return formatter.string(from: date).uppercased()
    }

    // MARK: - EventKit Live Schedule Sync (When Authorized on iOS)

    public static func fetchUpcomingSystemEvents(fallback: [CalendarEventSummary]) async -> [CalendarEventSummary] {
        #if canImport(EventKit)
        let store = EKEventStore()
        let status = EKEventStore.authorizationStatus(for: .event)

        var granted = (status == .fullAccess)
        #if !KIWI_WIDGET_EXTENSION
        if status == .notDetermined {
            granted = (try? await store.requestFullAccessToEvents()) ?? false
        }
        #endif
        // Clear cached events whenever permission is revoked/denied or not granted!
        guard granted else { return [] }

        let now = Date()
        let end = now.addingTimeInterval(86400 * 2)
        let predicate = store.predicateForEvents(withStart: now, end: end, calendars: nil)
        let ekEvents = store.events(matching: predicate)
            .sorted(by: { $0.startDate < $1.startDate })
            .prefix(4)

        // When EventKit query succeeds with 0 upcoming events, clear old cached schedules!
        guard !ekEvents.isEmpty else { return [] }

        let tf = DateFormatter()
        tf.dateFormat = "HH:mm"

        return ekEvents.map { ev in
            CalendarEventSummary(
                id: ev.eventIdentifier ?? UUID().uuidString,
                title: ev.title ?? "日程事项",
                timeText: ev.isAllDay ? "ALL DAY" : tf.string(from: ev.startDate),
                colorHex: "#A3E635",
                isAllDay: ev.isAllDay
            )
        }
        #else
        return fallback
        #endif
    }
}
