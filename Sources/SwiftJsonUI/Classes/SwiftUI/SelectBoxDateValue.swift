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

    /// The value's formatter: en_US_POSIX on the Gregorian calendar (a 24-hour
    /// clock whatever the device's setting), in the device's time zone.
    static func valueFormatter(_ mode: SelectBoxView.DatePickerMode) -> DateFormatter {
        let formatter = AppLanguageDateFormat.posixFormatter(pattern(for: mode))
        formatter.timeZone = TimeZone.current
        return formatter
    }
}
