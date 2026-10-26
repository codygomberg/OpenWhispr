import SwiftUI
import AppKit

// MARK: - Stats derived from the daily totals

private struct UsageStats {
    let totalWords: Int
    let totalSeconds: Double
    let currentStreak: Int
    let longestStreak: Int
    let wordsThisWeek: Int
    let topApps: [(bundleID: String, words: Int)]

    static let typingWPM = 45.0

    init(daily: [String: DayStats]) {
        totalWords = daily.values.reduce(0) { $0 + $1.words }
        totalSeconds = daily.values.reduce(0) { $0 + $1.seconds }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let activeDays = Set(daily.filter { $0.value.words > 0 }.keys)
        func key(_ date: Date) -> String { HistoryStore.dayKeyFormatter.string(from: date) }

        // Current streak: consecutive active days ending today (or yesterday, so it
        // doesn't read 0 every morning before the first dictation)
        var cursor = activeDays.contains(key(today)) ? today : calendar.date(byAdding: .day, value: -1, to: today)!
        var streak = 0
        while activeDays.contains(key(cursor)) {
            streak += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor)!
        }
        currentStreak = streak

        // Longest streak across all recorded days
        let sortedDays = activeDays.compactMap { HistoryStore.dayKeyFormatter.date(from: $0) }.sorted()
        var longest = 0, run = 0
        var previous: Date?
        for day in sortedDays {
            if let previous, calendar.dateComponents([.day], from: previous, to: day).day == 1 {
                run += 1
            } else {
                run = 1
            }
            longest = max(longest, run)
            previous = day
        }
        longestStreak = longest

        let weekStart = calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? today
        wordsThisWeek = daily.reduce(0) { sum, item in
            guard let date = HistoryStore.dayKeyFormatter.date(from: item.key), date >= weekStart else { return sum }
            return sum + item.value.words
        }

        var apps: [String: Int] = [:]
        for day in daily.values {
            for (app, words) in day.appWords { apps[app, default: 0] += words }
        }
        topApps = apps
            .sorted { $0.value > $1.value }
            .prefix(5)
            .map { (bundleID: $0.key, words: $0.value) }
    }

    // Words ÷ recording minutes. Recording time includes pauses, so this runs a bit low.
    var wordsPerMinute: Int? {
        guard totalSeconds >= 10 else { return nil }
        return Int((Double(totalWords) / (totalSeconds / 60)).rounded())
    }

    // Time typing the same words would have taken, minus the time spent speaking
    var minutesSaved: Double {
        max(0, Double(totalWords) / Self.typingWPM - totalSeconds / 60)
    }
}

private func durationLabel(minutes: Double) -> String {
    let total = Int(minutes.rounded())
    if total < 1 { return "under a minute" }
    if total < 60 { return "\(total) min" }
    let hours = total / 60, mins = total % 60
    return mins == 0 ? "\(hours) hr" : "\(hours) hr \(mins) min"
}

private enum AppLookup {
    static func name(for bundleID: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
        return bundleID.components(separatedBy: ".").last ?? bundleID
    }

    static func icon(for bundleID: String) -> NSImage {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSWorkspace.shared.icon(for: .application)
    }
}

// MARK: - Home

struct HomeView: View {
    @ObservedObject var store: HistoryStore
    var onShowHistory: () -> Void = {}

    var body: some View {
        let stats = UsageStats(daily: store.dailyStats)

        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xxl) {
                greeting
                hero(stats)
                tiles(stats)
                PageSection(title: "Activity") {
                    ActivityHeatmap(daily: store.dailyStats)
                }
                if !stats.topApps.isEmpty {
                    PageSection(title: "Where you dictate") {
                        TopApps(apps: stats.topApps)
                    }
                }
                recent
            }
            .padding(Theme.Space.xxl)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var greeting: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(greetingText)
                .font(.system(size: 26, weight: .semibold))
                .tracking(-0.4)
                .foregroundColor(Theme.text)
            HStack(spacing: Theme.Space.xs) {
                Text("Hold")
                KeyCap(label: "fn")
                Text("in any app to dictate.")
            }
            .font(.system(size: 13))
            .foregroundColor(Theme.textSecondary)
        }
    }

    private var greetingText: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        default: return "Good evening"
        }
    }

    // The focal number: everything you've said, and what it saved you
    private func hero(_ stats: UsageStats) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text("WORDS DICTATED")
                .font(.system(size: 11, weight: .medium))
                .tracking(0.6)
                .foregroundColor(Theme.textTertiary)
            Text(stats.totalWords, format: .number)
                .font(.system(size: 48, weight: .semibold).monospacedDigit())
                .tracking(-1.2)
                .foregroundColor(Theme.text)
                .contentTransition(.numericText())
            Text(stats.totalWords == 0
                 ? "Your first dictation starts the count."
                 : "About \(durationLabel(minutes: stats.minutesSaved)) saved compared with typing at 45 wpm")
                .font(.system(size: 13))
                .foregroundColor(Theme.textSecondary)
        }
    }

    private func tiles(_ stats: UsageStats) -> some View {
        HStack(spacing: Theme.Space.md) {
            StatTile(
                label: "Speaking speed",
                value: stats.wordsPerMinute.map { "\($0)" } ?? "—",
                unit: stats.wordsPerMinute == nil ? nil : "wpm",
                detail: "Includes pauses"
            )
            StatTile(
                label: "Streak",
                value: "\(stats.currentStreak)",
                unit: stats.currentStreak == 1 ? "day" : "days",
                detail: "Longest: \(stats.longestStreak) \(stats.longestStreak == 1 ? "day" : "days")"
            )
            StatTile(
                label: "This week",
                value: stats.wordsThisWeek.formatted(.number),
                unit: "words",
                detail: nil
            )
        }
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            HStack {
                Text("Recent")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Theme.text)
                Spacer()
                if !store.entries.isEmpty {
                    Button("View All", action: onShowHistory)
                        .buttonStyle(.link)
                        .font(.system(size: 12))
                }
            }

            if store.entries.isEmpty {
                Text("Nothing yet — your latest dictations will show up here.")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
            } else {
                VStack(spacing: 0) {
                    let latest = Array(store.entries.prefix(5))
                    ForEach(Array(latest.enumerated()), id: \.element.id) { index, entry in
                        RecentRow(entry: entry)
                        if index < latest.count - 1 {
                            Divider().padding(.leading, Theme.Space.lg)
                        }
                    }
                }
                .background(RoundedRectangle(cornerRadius: Theme.Radius.md).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.md).strokeBorder(Theme.divider, lineWidth: 1))
            }
        }
    }
}

// MARK: - Pieces

private struct StatTile: View {
    let label: String
    let value: String
    let unit: String?
    let detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Theme.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 24, weight: .semibold).monospacedDigit())
                    .foregroundColor(Theme.text)
                if let unit {
                    Text(unit)
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textSecondary)
                }
            }
            Text(detail ?? " ")
                .font(.system(size: 11))
                .foregroundColor(Theme.textTertiary)
        }
        .padding(Theme.Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.md).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.md).strokeBorder(Theme.divider, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

// Last 20 weeks, one square per day, columns are weeks (Sun–Sat).
// One hue (the app's ink), light → dark, in five bands.
private struct ActivityHeatmap: View {
    let daily: [String: DayStats]
    @State private var hovered: Date?

    private let weeks = 20
    private let cell: CGFloat = 13
    private let gap: CGFloat = 3

    private static let readoutFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEE MMM d")
        return f
    }()
    private static let monthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("MMM")
        return f
    }()

    // Columns of 7 days, oldest first; nil = a future day in the current week
    private var columns: [[Date?]] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let thisWeekStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let firstWeek = calendar.date(byAdding: .weekOfYear, value: -(weeks - 1), to: thisWeekStart)!
        return (0..<weeks).map { w in
            let weekStart = calendar.date(byAdding: .weekOfYear, value: w, to: firstWeek)!
            return (0..<7).map { d in
                let day = calendar.date(byAdding: .day, value: d, to: weekStart)!
                return day > today ? nil : day
            }
        }
    }

    private func words(on date: Date) -> Int {
        daily[HistoryStore.dayKeyFormatter.string(from: date)]?.words ?? 0
    }

    private func band(_ words: Int) -> Int {
        switch words {
        case 0: return 0
        case 1..<250: return 1
        case 250..<500: return 2
        case 500..<750: return 3
        default: return 4
        }
    }

    private func fill(for band: Int) -> Color {
        switch band {
        case 0: return Theme.fieldBg
        case 1: return Theme.text.opacity(0.18)
        case 2: return Theme.text.opacity(0.38)
        case 3: return Theme.text.opacity(0.62)
        default: return Theme.text.opacity(0.88)
        }
    }

    var body: some View {
        let cols = columns

        VStack(alignment: .leading, spacing: Theme.Space.sm) {
            // Hover readout (replaces the caption while a day is hovered)
            Group {
                if let hovered {
                    let count = words(on: hovered)
                    Text("\(Self.readoutFormatter.string(from: hovered)) · \(count.formatted()) \(count == 1 ? "word" : "words")")
                        .foregroundColor(Theme.text)
                } else {
                    Text("Last \(weeks) weeks")
                        .foregroundColor(Theme.textSecondary)
                }
            }
            .font(.system(size: 12).monospacedDigit())

            VStack(alignment: .leading, spacing: 4) {
                // Month labels above the first week of each month
                HStack(spacing: gap) {
                    ForEach(Array(cols.enumerated()), id: \.offset) { index, column in
                        let first = column.compactMap { $0 }.first
                        let showMonth = first.map { date in
                            index == 0 || Calendar.current.component(.day, from: date) <= 7
                        } ?? false
                        Text(showMonth && first != nil ? Self.monthFormatter.string(from: first!) : "")
                            .font(.system(size: 10))
                            .foregroundColor(Theme.textTertiary)
                            .fixedSize()
                            .frame(width: cell, alignment: .leading)
                    }
                }

                HStack(alignment: .top, spacing: gap) {
                    ForEach(Array(cols.enumerated()), id: \.offset) { _, column in
                        VStack(spacing: gap) {
                            ForEach(0..<7, id: \.self) { d in
                                if let day = column[d] {
                                    let count = words(on: day)
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(fill(for: band(count)))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 3)
                                                .strokeBorder(hovered == day ? Theme.text : Color.clear, lineWidth: 1.5)
                                        )
                                        .frame(width: cell, height: cell)
                                        .onHover { inside in
                                            if inside { hovered = day } else if hovered == day { hovered = nil }
                                        }
                                        .accessibilityLabel("\(Self.readoutFormatter.string(from: day)), \(count) words")
                                } else {
                                    Color.clear.frame(width: cell, height: cell)
                                }
                            }
                        }
                    }
                }
            }

            // Legend
            HStack(spacing: 4) {
                Text("Less")
                ForEach(0..<5, id: \.self) { b in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(fill(for: b))
                        .frame(width: 10, height: 10)
                }
                Text("More")
            }
            .font(.system(size: 10))
            .foregroundColor(Theme.textTertiary)
        }
    }
}

private struct TopApps: View {
    let apps: [(bundleID: String, words: Int)]

    var body: some View {
        let maxWords = max(apps.map(\.words).max() ?? 1, 1)

        VStack(spacing: Theme.Space.sm) {
            ForEach(apps, id: \.bundleID) { app in
                HStack(spacing: Theme.Space.md) {
                    Image(nsImage: AppLookup.icon(for: app.bundleID))
                        .resizable()
                        .frame(width: 18, height: 18)
                    Text(AppLookup.name(for: app.bundleID))
                        .font(.system(size: 13))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                        .frame(width: 140, alignment: .leading)
                    GeometryReader { geo in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Theme.text.opacity(0.7))
                            .frame(width: max(4, geo.size.width * CGFloat(app.words) / CGFloat(maxWords)), height: 8)
                            .frame(maxHeight: .infinity, alignment: .center)
                    }
                    .frame(height: 18)
                    Text(app.words.formatted())
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundColor(Theme.textSecondary)
                        .frame(width: 64, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct RecentRow: View {
    let entry: DictationEntry

    private static let timeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f
    }()

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.md) {
            Group {
                if let app = entry.appBundleID {
                    Image(nsImage: AppLookup.icon(for: app))
                        .resizable()
                } else {
                    Image(systemName: "waveform")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textTertiary)
                }
            }
            .frame(width: 16, height: 16)
            .padding(.top, 1)

            Text(entry.text)
                .font(.system(size: 13))
                .foregroundColor(Theme.text)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(Self.timeFormatter.localizedString(for: entry.date, relativeTo: Date()))
                .font(.system(size: 11).monospacedDigit())
                .foregroundColor(Theme.textTertiary)
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.vertical, Theme.Space.md)
    }
}
