import Foundation

/// The value a date SelectBox reports through onValueChange and writes back to
/// selectedDate, and how it reads selectedDate / minimumDate / maximumDate.
///
/// The value is fixed by the picker's mode and apart from dateStringFormat,
/// which shapes the label only: .date "yyyy-MM-dd", .time "HH:mm",
/// .dateTime "yyyy-MM-dd HH:mm" (a space between), in en_US_POSIX on the
/// Gregorian calendar with a 24-hour clock, in the device's time zone — the
/// same strings Android and Web report (shared/core/select_box_date_value_vectors.json
/// in jsonui-cli). Reading tries the mode's fixed pattern first, then
/// dateStringFormat (the label's pattern, for values stored in it before),
/// in the app's language and then the device's locale, as String.toDate does.
public enum SelectBoxDateValue {

    /// .date "yyyy-MM-dd" / .time "HH:mm" / .dateTime "yyyy-MM-dd HH:mm"
    public static func pattern(for mode: SelectBoxView.DatePickerMode) -> String {
        switch mode {
        case .date:
            return "yyyy-MM-dd"
        case .time:
            return "HH:mm"
        case .dateTime:
            return "yyyy-MM-dd HH:mm"
        }
    }

    /// en_US_POSIX, Gregorian, TimeZone.current
    public static func string(from date: Date, mode: SelectBoxView.DatePickerMode) -> String {
        valueFormatter(mode).string(from: date)
    }

    /// nil / "" → nil. The fixed pattern (POSIX) first, then displayFormat
    /// (the app's language, then the device's locale).
    public static func date(from text: String?, mode: SelectBoxView.DatePickerMode, displayFormat: String? = nil) -> Date? {
        guard let text = text, !text.isEmpty else { return nil }
        if let date = valueFormatter(mode).date(from: text) {
            return date
        }
        guard let displayFormat = displayFormat, !displayFormat.isEmpty else { return nil }
        if let date = AppLanguageDateFormat.formatter(displayFormat).date(from: text) {
            return date
        }
        let device = DateFormatter()
        device.dateFormat = displayFormat
        return device.date(from: text)
    }

    /// A time field's minimum / maximum in effect on `day` (ticket
    /// 2026-12-13-selectbox-time-bounds-not-applied): each bound's hour and
    /// minute (Gregorian, the device's zone) on that day. A missing side is the
    /// day's 00:00 or 23:59:59; nil when neither is given, and when the minimum
    /// is later than the maximum (a range over midnight applies no bound). A
    /// "HH:mm" bound reads as 2000-01-01, so compared as it was it never held
    /// on the day being picked.
    static func timeRange(minimum: Date?, maximum: Date?, on day: Date) -> ClosedRange<Date>? {
        guard minimum != nil || maximum != nil else { return nil }
        let calendar = deviceCalendar
        func on(_ bound: Date?, orHour hour: Int, minute: Int, second: Int) -> Date? {
            var parts = calendar.dateComponents([.year, .month, .day], from: day)
            if let bound = bound {
                let time = calendar.dateComponents([.hour, .minute], from: bound)
                parts.hour = time.hour
                parts.minute = time.minute
                parts.second = 0
            } else {
                parts.hour = hour
                parts.minute = minute
                parts.second = second
            }
            return calendar.date(from: parts)
        }
        guard let lower = on(minimum, orHour: 0, minute: 0, second: 0),
              let upper = on(maximum, orHour: 23, minute: 59, second: 59),
              lower <= upper else { return nil }
        return lower...upper
    }

    /// A time pick held to its field's minimum / maximum on the pick's own day:
    /// outside the range it becomes the nearer end (as the wheel settles).
    static func clampTime(_ picked: Date, minimum: Date?, maximum: Date?) -> Date {
        guard let range = timeRange(minimum: minimum, maximum: maximum, on: picked) else { return picked }
        return min(max(picked, range.lowerBound), range.upperBound)
    }

    static var deviceCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        return calendar
    }

    /// The value's formatter: en_US_POSIX on the Gregorian calendar (a 24-hour
    /// clock whatever the device's setting), in the device's time zone.
    static func valueFormatter(_ mode: SelectBoxView.DatePickerMode) -> DateFormatter {
        let formatter = AppLanguageDateFormat.posixFormatter(pattern(for: mode))
        formatter.timeZone = TimeZone.current
        return formatter
    }
}
