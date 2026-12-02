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

    public static func weekdayCNTitle(for date: Date = Date()) -> String {
        let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let idx = max(1, min(7, Calendar.current.component(.weekday, from: date))) - 1
        return weekdays[idx]
    }

    public static func clockTimeString(for date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    public static func clockTimeWithSecondsString(for date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }

    public static func secondsOnlyString(for date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = ":ss"
        return formatter.string(from: date)
    }

    public static func fullDateHeaderTitle(for date: Date = Date(), compact: Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = compact ? "MM.dd" : "yyyy.MM.dd"
        return formatter.string(from: date)
    }

    // MARK: - EventKit Live Schedule & Apple Reminders (To-Do) Sync

    public static func fetchUpcomingSystemEvents(fallback: [CalendarEventSummary]) async -> [CalendarEventSummary] {
        let manualTodos = fallback.filter(\.isManualTodo)
        #if canImport(EventKit)
        let store = EKEventStore()

        // 1. Calendar Events Authorization & Fetch (Today + Next 7 Days)
        let calStatus = EKEventStore.authorizationStatus(for: .event)
        var calGranted = (calStatus == .fullAccess)
        #if !KIWI_WIDGET_EXTENSION
        if calStatus == .notDetermined {
            calGranted = (try? await store.requestFullAccessToEvents()) ?? false
        }
        #endif

        // 2. System Reminders (待办事项) Authorization & Fetch
        let remStatus = EKEventStore.authorizationStatus(for: .reminder)
        var remGranted = (remStatus == .fullAccess)
        #if !KIWI_WIDGET_EXTENSION
        if remStatus == .notDetermined {
            remGranted = (try? await store.requestFullAccessToReminders()) ?? false
        }
        #endif

        let now = Date()
        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: now)
        let endWindow = now.addingTimeInterval(86400 * 7)

        let tf = DateFormatter()
        tf.locale = Locale(identifier: "en_US_POSIX")
        tf.dateFormat = "HH:mm"

        let mdFormatter = DateFormatter()
        mdFormatter.locale = Locale(identifier: "en_US_POSIX")
        mdFormatter.dateFormat = "MM/dd"

        var combined: [CalendarEventSummary] = manualTodos

        if remGranted {
            let reminderSummaries: [CalendarEventSummary] = await withCheckedContinuation { cont in
                let predicate = store.predicateForIncompleteReminders(
                    withDueDateStarting: nil,
                    ending: endWindow,
                    calendars: nil
                )
                store.fetchReminders(matching: predicate) { rawList in
                    let items = (rawList ?? []).filter { !$0.isCompleted }
                    let sorted = items.sorted { a, b in
                        let da = a.dueDateComponents.flatMap { cal.date(from: $0) } ?? .distantFuture
                        let db = b.dueDateComponents.flatMap { cal.date(from: $0) } ?? .distantFuture
                        if da != db { return da < db }
                        return a.priority < b.priority
                    }
                    let mapped: [CalendarEventSummary] = sorted.prefix(6).map { rem in
                        let timeLabel: String
                        if let comps = rem.dueDateComponents, let due = cal.date(from: comps) {
                            if comps.hour != nil {
                                timeLabel = cal.isDateInToday(due) ? tf.string(from: due) : mdFormatter.string(from: due)
                            } else {
                                timeLabel = cal.isDateInToday(due) ? "今日" : mdFormatter.string(from: due)
                            }
                        } else {
                            timeLabel = "待办"
                        }
                        return CalendarEventSummary(
                            id: "rem-" + rem.calendarItemIdentifier,
                            title: (rem.title?.isEmpty == false) ? rem.title! : "待办事项",
                            timeText: timeLabel,
                            colorHex: "#5CE1F5",
                            isAllDay: false,
                            isReminder: true,
                            isManualTodo: false
                        )
                    }
                    cont.resume(returning: mapped)
                }
            }
            combined.append(contentsOf: reminderSummaries)
        }

        if calGranted {
            let predicate = store.predicateForEvents(withStart: startOfToday, end: endWindow, calendars: nil)
            let ekEvents = store.events(matching: predicate)
                .filter { ev in
                    ev.isAllDay ? ev.endDate >= startOfToday : ev.endDate > now
                }
                .sorted(by: { $0.startDate < $1.startDate })
                .prefix(6)

            for ev in ekEvents {
                let timeLabel: String
                if ev.isAllDay {
                    timeLabel = cal.isDateInToday(ev.startDate) ? "全天" : mdFormatter.string(from: ev.startDate)
                } else {
                    timeLabel = cal.isDateInToday(ev.startDate) ? tf.string(from: ev.startDate) : mdFormatter.string(from: ev.startDate)
                }
                combined.append(
                    CalendarEventSummary(
                        id: "cal-" + (ev.eventIdentifier ?? UUID().uuidString),
                        title: (ev.title?.isEmpty == false) ? ev.title! : "日程事项",
                        timeText: timeLabel,
                        colorHex: "#A3E635",
                        isAllDay: ev.isAllDay,
                        isReminder: false,
                        isManualTodo: false
                    )
                )
            }
        }

        return Array(combined.prefix(8))
        #else
        return fallback
        #endif
    }
}
