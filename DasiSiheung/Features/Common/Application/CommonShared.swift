import Foundation
import SwiftUI

// MARK: - Load State

/// 목록·상세 불러오기 상태. 300ms 안에 응답이 오면 스켈레톤 없이 바로 그린다(깜빡임 방지).
enum CommonLoadState<T> {
    case pending
    case skeleton
    case loaded(T)
    case failed

    var dataOrNil: T? {
        if case .loaded(let data) = self {
            return data
        }
        return nil
    }

    var isFailed: Bool {
        if case .failed = self {
            return true
        }
        return false
    }

    var isPendingOrSkeleton: Bool {
        switch self {
        case .pending, .skeleton:
            return true
        case .loaded, .failed:
            return false
        }
    }
}

extension CommonLoadState: Equatable where T: Equatable {}
extension CommonLoadState: Sendable where T: Sendable {}

// MARK: - Skeleton Timer

enum CommonSkeletonTimer {
    static func schedule(
        delayMs: UInt64 = 300,
        onSkeleton: @escaping @MainActor () -> Void
    ) -> Task<Void, Never> {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int64(clamping: delayMs)))
            guard !Task.isCancelled else { return }
            onSkeleton()
        }
    }
}

// MARK: - Common Load Content

struct CommonLoadContent<T, Content: View>: View {
    private let state: CommonLoadState<T>
    private let failedTitle: String
    private let onRetry: (() -> Void)?
    private let content: (T) -> Content

    init(
        state: CommonLoadState<T>,
        failedTitle: String,
        onRetry: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (T) -> Content
    ) {
        self.state = state
        self.failedTitle = failedTitle
        self.onRetry = onRetry
        self.content = content
    }

    var body: some View {
        switch state {
        case .pending:
            EmptyView()
        case .skeleton:
            VStack(alignment: .leading, spacing: 20) {
                ForEach(0..<4, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 8) {
                        DsSkeleton(.box)
                            .frame(width: 40, height: 20)
                        skeletonLine(ratio: 0.8, height: 14)
                        skeletonLine(ratio: 0.3, height: 12)
                    }
                }
            }
            .padding(.vertical, 16)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("불러오는 중")
        case .failed:
            DsErrorState(
                message: "잠시 뒤 다시 시도해 주세요.",
                title: failedTitle,
                onRetry: onRetry
            )
        case .loaded(let data):
            content(data)
        }
    }

    private func skeletonLine(ratio: CGFloat, height: CGFloat) -> some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    DsSkeleton(.line)
                        .frame(width: proxy.size.width * ratio, height: height)
                }
            }
    }
}

// MARK: - Formatters

enum CommonFormatters {
    static let seoulTimeZone: TimeZone = TimeZone(identifier: "Asia/Seoul")!

    static var seoulCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = seoulTimeZone
        calendar.locale = Locale(identifier: "ko_KR")
        return calendar
    }

    static func resolveImageURL(_ raw: String?, baseURL: URL = AppConfig.apiBaseURL) -> URL? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let url = URL(string: trimmed, relativeTo: baseURL)?.absoluteURL else { return nil }
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return nil
        }
        return url
    }

    static func parseDateTime(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Check ISO-8601 with explicit timezone / offset first.
        if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(trimmed) {
            return date
        }
        if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: false).parse(trimmed) {
            return date
        }

        // Handle ISO-8601 timestamps that include an offset with 6+ fractional digits or custom spacing.
        let isoFormats = [
            "yyyy-MM-dd'T'HH:mm:ss.SSSSSSXXXXX",
            "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX",
            "yyyy-MM-dd'T'HH:mm:ssXXXXX",
        ]
        for format in isoFormats {
            let formatter = makeFormatter(format: format, timeZone: seoulTimeZone)
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }

        // Local date-time without timezone is interpreted in Asia/Seoul.
        let hasExplicitTimezone = trimmed.hasSuffix("Z")
            || trimmed.hasSuffix("z")
            || hasTimeOffsetSuffix(trimmed)
        if !hasExplicitTimezone {
            let localFormats = [
                "yyyy-MM-dd'T'HH:mm:ss.SSSSSS",
                "yyyy-MM-dd'T'HH:mm:ss.SSS",
                "yyyy-MM-dd'T'HH:mm:ss",
                "yyyy-MM-dd HH:mm:ss",
            ]
            for format in localFormats {
                let formatter = makeFormatter(format: format, timeZone: seoulTimeZone)
                if let date = formatter.date(from: trimmed) {
                    return date
                }
            }
            if trimmed.count >= 19 {
                let prefix = String(trimmed.prefix(19))
                let formatter = makeFormatter(format: "yyyy-MM-dd'T'HH:mm:ss", timeZone: seoulTimeZone)
                if let date = formatter.date(from: prefix) {
                    return date
                }
            }
        }

        return nil
    }

    static func parseDate(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let trimmed = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(10))
        let parts = trimmed.split(separator: "-")
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            return nil
        }
        let calendar = seoulCalendar
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else {
            return nil
        }
        let check = calendar.dateComponents([.year, .month, .day], from: date)
        guard check.year == year, check.month == month, check.day == day else {
            return nil
        }
        return calendar.startOfDay(for: date)
    }

    static func agoLabel(_ raw: String?, now: Date = Date()) -> String {
        guard let date = parseDateTime(raw) else { return "" }
        let seconds = Int(now.timeIntervalSince(date))
        if seconds < 60 { return "방금" }
        if seconds < 3600 { return "\(seconds / 60)분 전" }
        if seconds < 86400 { return "\(seconds / 3600)시간 전" }
        if seconds < 7 * 86400 { return "\(seconds / 86400)일 전" }
        return ymd(date)
    }

    static func dotDate(_ raw: String?) -> String {
        if let dateTime = parseDateTime(raw) {
            return ymd(dateTime)
        }
        if let date = parseDate(raw) {
            return ymd(date)
        }
        return ""
    }

    static func ymd(_ date: Date) -> String {
        let formatter = makeFormatter(format: "yyyy.MM.dd", timeZone: seoulTimeZone)
        return formatter.string(from: date)
    }

    static func md(_ date: Date) -> String {
        let formatter = makeFormatter(format: "MM.dd", timeZone: seoulTimeZone)
        return formatter.string(from: date)
    }

    static func shortDate(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.count >= 10 {
            let idx4 = trimmed.index(trimmed.startIndex, offsetBy: 4)
            let idx7 = trimmed.index(trimmed.startIndex, offsetBy: 7)
            if (trimmed[idx4] == "." || trimmed[idx4] == "-") && (trimmed[idx7] == "." || trimmed[idx7] == "-") {
                return String(trimmed.dropFirst(5).prefix(5)).replacingOccurrences(of: "-", with: ".")
            }
        }
        if trimmed.count >= 5 {
            let idx2 = trimmed.index(trimmed.startIndex, offsetBy: 2)
            if trimmed[idx2] == "." || trimmed[idx2] == "-" {
                return String(trimmed.prefix(5)).replacingOccurrences(of: "-", with: ".")
            }
        }
        return trimmed
    }

    static func clockTime(_ raw: String) -> String {
        guard raw.count >= 16 else { return "" }
        let slice = String(raw.dropFirst(11).prefix(5))
        let chars = Array(slice)
        guard chars.count == 5, chars[2] == ":",
              chars[0].isNumber, chars[1].isNumber, chars[3].isNumber, chars[4].isNumber else {
            return ""
        }
        return slice
    }

    static func dayLabel(_ raw: String) -> String {
        guard raw.count >= 10 else { return "" }
        let slice = String(raw.prefix(10))
        let chars = Array(slice)
        guard chars.count == 10, chars[4] == "-", chars[7] == "-",
              chars[0].isNumber, chars[1].isNumber, chars[2].isNumber, chars[3].isNumber,
              chars[5].isNumber, chars[6].isNumber, chars[8].isNumber, chars[9].isNumber else {
            return ""
        }
        return slice.replacingOccurrences(of: "-", with: ".")
    }

    static func shortChatTime(_ raw: String, todayYMD: String) -> String {
        let normalizedToday = todayYMD.replacingOccurrences(of: ".", with: "-")
        if !normalizedToday.isEmpty && raw.hasPrefix(normalizedToday) {
            return clockTime(raw)
        }
        guard raw.count >= 10 else { return "" }
        let slice = String(raw.dropFirst(5).prefix(5))
        let chars = Array(slice)
        guard chars.count == 5, chars[2] == "-",
              chars[0].isNumber, chars[1].isNumber, chars[3].isNumber, chars[4].isNumber else {
            return ""
        }
        return slice.replacingOccurrences(of: "-", with: ".")
    }

    static func seoulTodayYMD(now: Date = Date()) -> String {
        let formatter = makeFormatter(format: "yyyy-MM-dd", timeZone: seoulTimeZone)
        return formatter.string(from: now)
    }

    static func formatWon(_ amount: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.numberStyle = .decimal
        let number = formatter.string(from: NSNumber(value: amount)) ?? String(amount)
        return "\(number)원"
    }

    static func maskPhone(_ phone: String?) -> String {
        guard let phone, phone.count >= 8 else { return "" }
        return "\(phone.prefix(3))-****-\(phone.suffix(4))"
    }

    static func formatBytes(_ bytes: Int64) -> String {
        let clamped = max(0, bytes)
        let posix = Locale(identifier: "en_US_POSIX")
        if clamped >= 1024 * 1024 {
            return String(format: "%.1fMB", locale: posix, Double(clamped) / 1024.0 / 1024.0)
        }
        if clamped >= 1024 {
            return String(format: "%.0fKB", locale: posix, Double(clamped) / 1024.0)
        }
        return "\(clamped)B"
    }

    private static func makeFormatter(format: String, timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter
    }

    private static func hasTimeOffsetSuffix(_ value: String) -> Bool {
        guard let tIndex = value.firstIndex(of: "T") else { return false }
        let afterT = value[value.index(after: tIndex)...]
        return afterT.contains("+") || afterT.contains("-")
    }
}
