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
        let comps = Calendar.current.dateComponents([.year, .month], from: date)
        return String(format: "%04d.%02d", comps.year ?? 2026, comps.month ?? 1)
    }

    public static func weekdayShortTitle(for date: Date = Date()) -> String {
        let weekdays = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
        let idx = max(1, min(7, Calendar.current.component(.weekday, from: date))) - 1
        return weekdays[idx]
    }

    public static func weekdayCNTitle(for date: Date = Date()) -> String {
        let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let idx = max(1, min(7, Calendar.current.component(.weekday, from: date))) - 1
        return weekdays[idx]
    }

    public static func clockTimeString(for date: Date = Date()) -> String {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", comps.hour ?? 0, comps.minute ?? 0)
    }

    public static func clockTimeWithSecondsString(for date: Date = Date()) -> String {
        let comps = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        return String(format: "%02d:%02d:%02d", comps.hour ?? 0, comps.minute ?? 0, comps.second ?? 0)
    }

    public static func secondsOnlyString(for date: Date = Date()) -> String {
        let sec = Calendar.current.component(.second, from: date)
        return String(format: ":%02d", sec)
    }

    public static func fullDateHeaderTitle(for date: Date = Date(), compact: Bool = false) -> String {
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: date)
        if compact {
            return String(format: "%02d.%02d", comps.month ?? 1, comps.day ?? 1)
        }
        return String(format: "%04d.%02d.%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    // MARK: - EventKit Live Schedule & Apple Reminders (To-Do) Sync

    #if canImport(EventKit)
    /// Single persistent `EKEventStore` per process avoids `remindd`/`calaccessd` XPC churn and ensures
    /// reminders created via `createSystemReminder` are immediately locatable by `setSystemReminderCompletion`.
    nonisolated(unsafe) private static let sharedEventStore = EKEventStore()
    #endif

    public static func fetchUpcomingSystemEvents(
        fallback: [CalendarEventSummary],
        requestAuthorizationIfNeeded: Bool = false
    ) async -> [CalendarEventSummary] {
        let manualTodos = fallback.filter(\.isManualTodo)
        #if canImport(EventKit)
        let store = sharedEventStore

        // 1. Calendar Events Authorization & Fetch (Today + Next 7 Days)
        let calStatus = EKEventStore.authorizationStatus(for: .event)
        var calGranted = (calStatus == .fullAccess)
        #if !KIWI_WIDGET_EXTENSION
        if requestAuthorizationIfNeeded && calStatus == .notDetermined {
            calGranted = (try? await store.requestFullAccessToEvents()) ?? false
        }
        #endif

        // 2. System Reminders (待办事项) Authorization & Fetch
        let remStatus = EKEventStore.authorizationStatus(for: .reminder)
        var remGranted = (remStatus == .fullAccess)
        #if !KIWI_WIDGET_EXTENSION
        if requestAuthorizationIfNeeded && remStatus == .notDetermined {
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
                // IMPORTANT: Pass `ending: nil` so incomplete reminders WITHOUT a due date are included too!
                let predicate = store.predicateForIncompleteReminders(
                    withDueDateStarting: nil,
                    ending: nil,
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
                    let mapped: [CalendarEventSummary] = sorted.prefix(24).map { rem in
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
                            isManualTodo: false,
                            isCompleted: rem.isCompleted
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
                .prefix(8)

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

        return Array(combined.prefix(32))
        #else
        return fallback
        #endif
    }

    // MARK: - Bidirectional System Reminders (Apple 提醒事项) Write & Complete Sync

    #if canImport(EventKit)
    private static func locateReminder(rawIdentifier: String, in store: EKEventStore) async -> EKReminder? {
        if let direct = store.calendarItem(withIdentifier: rawIdentifier) as? EKReminder {
            return direct
        }
        // Fallback: query all reminders in case `calendarItem(withIdentifier:)` hasn't indexed a newly created item yet
        return await withCheckedContinuation { cont in
            let pred = store.predicateForReminders(in: nil)
            store.fetchReminders(matching: pred) { list in
                let matched = (list ?? []).first {
                    $0.calendarItemIdentifier == rawIdentifier || $0.calendarItemExternalIdentifier == rawIdentifier
                }
                cont.resume(returning: matched)
            }
        }
    }
    #endif

    /// Creates a real `EKReminder` in Apple's System Reminders app so tasks added in KIWI sync across iOS & iCloud!
    public static func createSystemReminder(
        title: String,
        tag: String = "今日",
        colorHex: String = "#5CE1F5"
    ) async -> CalendarEventSummary? {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return nil }
        #if canImport(EventKit)
        let store = sharedEventStore
        let status = EKEventStore.authorizationStatus(for: .reminder)
        var granted = (status == .fullAccess)
        #if !KIWI_WIDGET_EXTENSION
        if status == .notDetermined {
            granted = (try? await store.requestFullAccessToReminders()) ?? false
        }
        #endif
        guard granted else { return nil }
        guard let targetCalendar = store.defaultCalendarForNewReminders()
            ?? store.calendars(for: .reminder).first(where: \.allowsContentModifications) else {
            return nil
        }

        let reminder = EKReminder(eventStore: store)
        reminder.title = cleanTitle
        reminder.calendar = targetCalendar
        reminder.isCompleted = false
        do {
            try store.save(reminder, commit: true)
            return CalendarEventSummary(
                id: "rem-" + reminder.calendarItemIdentifier,
                title: cleanTitle,
                timeText: tag.isEmpty ? "待办" : tag,
                colorHex: colorHex,
                isAllDay: false,
                isReminder: true,
                isManualTodo: false,
                isCompleted: false
            )
        } catch {
            return nil
        }
        #else
        return nil
        #endif
    }

    /// Writes check-off / uncheck completion state directly back to Apple's System Reminders (`EKReminder`).
    @discardableResult
    public static func setSystemReminderCompletion(itemID: String, isCompleted: Bool) async -> Bool {
        guard itemID.hasPrefix("rem-") else { return false }
        let rawIdentifier = String(itemID.dropFirst(4))
        guard !rawIdentifier.isEmpty else { return false }
        #if canImport(EventKit)
        let store = sharedEventStore
        let status = EKEventStore.authorizationStatus(for: .reminder)
        var granted = (status == .fullAccess)
        #if !KIWI_WIDGET_EXTENSION
        if status == .notDetermined {
            granted = (try? await store.requestFullAccessToReminders()) ?? false
        }
        #endif
        guard granted else { return false }
        guard let reminder = await locateReminder(rawIdentifier: rawIdentifier, in: store) else {
            return false
        }
        reminder.isCompleted = isCompleted
        reminder.completionDate = isCompleted ? Date() : nil
        do {
            try store.save(reminder, commit: true)
            return true
        } catch {
            return false
        }
        #else
        return false
        #endif
    }

    @discardableResult
    public static func deleteSystemReminder(itemID: String) async -> Bool {
        guard itemID.hasPrefix("rem-") else { return false }
        let rawIdentifier = String(itemID.dropFirst(4))
        guard !rawIdentifier.isEmpty else { return false }
        #if canImport(EventKit)
        let store = sharedEventStore
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess,
              let reminder = await locateReminder(rawIdentifier: rawIdentifier, in: store) else {
            return false
        }
        do {
            try store.remove(reminder, commit: true)
            return true
        } catch {
            return false
        }
        #else
        return false
        #endif
    }
}
