import SwiftUI
import AppKit

// MARK: - Date grouping

private struct DateGroup: Identifiable {
    let id: String
    let entries: [DictationEntry]
}

// Entries arrive newest-first; consecutive entries from the same day form a group
private func groupByDate(_ entries: [DictationEntry]) -> [DateGroup] {
    var groups: [DateGroup] = []
    for entry in entries {
        let label = dateLabel(for: entry.date)
        if let last = groups.last, last.id == label {
            groups[groups.count - 1] = DateGroup(id: label, entries: last.entries + [entry])
        } else {
            groups.append(DateGroup(id: label, entries: [entry]))
        }
    }
    return groups
}

private enum Formatters {
    static let day: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEEE MMM d")
        return f
    }()
    static let time: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        return f
    }()
    static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f
    }()
}

private func dateLabel(for date: Date) -> String {
    let calendar = Calendar.current
    if calendar.isDateInToday(date) { return "Today" }
    if calendar.isDateInYesterday(date) { return "Yesterday" }
    return Formatters.day.string(from: date)
}

private func timeLabel(for date: Date) -> String {
    Formatters.time.string(from: date)
}

// "5 min ago" within the last hour, otherwise the clock time
private func rowTimeLabel(for date: Date) -> String {
    let elapsed = Date().timeIntervalSince(date)
    if elapsed < 60 { return "Just now" }
    if elapsed < 3600 { return Formatters.relative.localizedString(for: date, relativeTo: Date()) }
    return timeLabel(for: date)
}

// MARK: - History View

struct HistoryView: View {
    @ObservedObject var store: HistoryStore
    @State private var search = ""
    @State private var confirmingClear = false

    private var filtered: [DictationEntry] {
        if search.isEmpty { return store.entries }
        return store.entries.filter { $0.text.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                header

                if store.entries.isEmpty {
                    emptyState
                } else if filtered.isEmpty {
                    Text("No dictations match “\(search)”")
                        .font(.system(size: 13))
                        .foregroundColor(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 48)
                } else {
                    LazyVStack(alignment: .leading, spacing: Theme.Space.xl) {
                        ForEach(groupByDate(filtered)) { group in
                            groupSection(group)
                        }
                    }
                }
            }
            .padding(Theme.Space.xxl)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .confirmationDialog(
            "Delete all \(store.entries.count) dictations?",
            isPresented: $confirmingClear
        ) {
            Button("Delete All", role: .destructive) { store.clear() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This can’t be undone.")
        }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: Theme.Space.md) {
            PageHeader(
                title: "History",
                subtitle: store.entries.isEmpty
                    ? "Everything you dictate, stored only on this Mac."
                    : "\(store.entries.count) \(store.entries.count == 1 ? "dictation" : "dictations") · stored only on this Mac"
            )
            Spacer()
            if !store.entries.isEmpty {
                SearchField(text: $search, prompt: "Search dictations")
                    .frame(width: 220)
                Button("Clear All…") { confirmingClear = true }
            }
        }
    }

    private func groupSection(_ group: DateGroup) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.sm) {
            HStack(spacing: Theme.Space.sm) {
                Text(group.id)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.text)
                Text("\(group.entries.count)")
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundColor(Theme.textTertiary)
            }

            VStack(spacing: 0) {
                ForEach(Array(group.entries.enumerated()), id: \.element.id) { index, entry in
                    HistoryRow(entry: entry, onDelete: { store.delete(entry) })
                    if index < group.entries.count - 1 {
                        Divider().padding(.leading, Theme.Space.lg)
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: Theme.Radius.md).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.md).strokeBorder(Theme.divider, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.md))
        }
    }

    private var emptyState: some View {
        VStack(spacing: Theme.Space.md) {
            Image(systemName: "waveform")
                .font(.system(size: 28, weight: .light))
                .foregroundColor(Theme.textTertiary)
            Text("No dictations yet")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Theme.text)
            HStack(spacing: Theme.Space.xs) {
                Text("Hold")
                KeyCap(label: "fn")
                Text("anywhere to start. Release to paste.")
            }
            .font(.system(size: 12))
            .foregroundColor(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 72)
    }
}

// MARK: - History Row

struct HistoryRow: View {
    let entry: DictationEntry
    let onDelete: () -> Void
    @State private var hovering = false
    @State private var expanded = false
    @State private var justCopied = false

    private var wordCount: Int {
        entry.text.split(whereSeparator: { $0.isWhitespace }).count
    }

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.md) {
            VStack(alignment: .leading, spacing: 6) {
                Text(entry.text)
                    .font(.system(size: 13))
                    .foregroundColor(Theme.text)
                    .lineLimit(expanded ? nil : 3)
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(metaLine)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundColor(Theme.textTertiary)
            }

            HStack(spacing: 2) {
                RowIconButton(
                    systemName: justCopied ? "checkmark" : "doc.on.doc",
                    help: justCopied ? "Copied" : "Copy",
                    tint: justCopied ? Theme.success : Theme.textSecondary,
                    action: copy
                )
                RowIconButton(systemName: "trash", help: "Delete", tint: Theme.textSecondary, action: onDelete)
            }
            .opacity(hovering || justCopied ? 1 : 0)
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.vertical, Theme.Space.md)
        .background(hovering ? Theme.fieldBg.opacity(0.6) : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { expanded.toggle() }
    }

    private var metaLine: String {
        var parts = [rowTimeLabel(for: entry.date), "\(wordCount) \(wordCount == 1 ? "word" : "words")"]
        if entry.durationSeconds >= 1 {
            parts.append("\(Int(entry.durationSeconds.rounded()))s")
        }
        return parts.joined(separator: "  ·  ")
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(entry.text, forType: .string)
        justCopied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { justCopied = false }
    }
}

private struct RowIconButton: View {
    let systemName: String
    let help: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12))
                .foregroundColor(tint)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

// MARK: - Quick Paste Popup
// Note: not currently opened anywhere — ⌃⌘V pastes the latest entry directly.

struct HistoryPopupView: View {
    @ObservedObject var store: HistoryStore
    let onSelect: (String) -> Void
    @State private var search = ""

    private var filtered: [DictationEntry] {
        let list = Array(store.entries.prefix(20))
        if search.isEmpty { return list }
        return list.filter { $0.text.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(Theme.textSecondary)
                    .font(.system(size: 13))
                TextField("Search…", text: $search)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundColor(Theme.text)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Rectangle().fill(Theme.divider).frame(height: 1)

            if filtered.isEmpty {
                VStack {
                    Spacer()
                    Text("No history")
                        .foregroundColor(Theme.textSecondary)
                        .font(.system(size: 13))
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { index, entry in
                            Button {
                                onSelect(entry.text)
                            } label: {
                                HStack(alignment: .top, spacing: 0) {
                                    Text(timeLabel(for: entry.date))
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(Theme.textSecondary)
                                        .frame(width: 70, alignment: .leading)

                                    Text(entry.text)
                                        .font(.system(size: 12))
                                        .lineLimit(2)
                                        .foregroundColor(Theme.text)
                                        .multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                            }
                            .buttonStyle(.plain)

                            if index < filtered.count - 1 {
                                Rectangle()
                                    .fill(Theme.divider)
                                    .frame(height: 1)
                                    .padding(.leading, 84)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .frame(width: 360, height: 400)
        .background(Theme.bg)
    }
}
