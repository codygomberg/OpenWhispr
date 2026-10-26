import SwiftUI

struct DictionaryView: View {
    @AppStorage("dictionaryEnabled") private var dictionaryEnabled = true
    @State private var entries: [String: String] = [:]
    @State private var search = ""
    @State private var showingAddSheet = false
    private let dictionary = DictionaryStore.shared

    private var filtered: [(heard: String, corrected: String)] {
        entries
            .map { (heard: $0.key, corrected: $0.value) }
            .filter {
                search.isEmpty
                    || $0.heard.localizedCaseInsensitiveContains(search)
                    || $0.corrected.localizedCaseInsensitiveContains(search)
            }
            .sorted { $0.corrected.localizedCaseInsensitiveCompare($1.corrected) == .orderedAscending }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                PageHeader(
                    title: "Dictionary",
                    subtitle: "Names and terms OpenWhispr should always spell your way."
                )

                enableCard

                if entries.isEmpty {
                    emptyState
                } else {
                    VStack(alignment: .leading, spacing: Theme.Space.md) {
                        toolbar
                        list
                    }
                    .opacity(dictionaryEnabled ? 1 : 0.55)
                }
            }
            .padding(Theme.Space.xxl)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sheet(isPresented: $showingAddSheet) {
            AddWordSheet { heard, corrected in
                dictionary.add(original: heard, corrected: corrected)
                entries = dictionary.entries
            }
        }
        .onAppear { entries = dictionary.entries }
    }

    private var enableCard: some View {
        HStack(spacing: Theme.Space.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Use dictionary corrections")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.text)
                Text("Also learns automatically when you fix a word right after dictating.")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
            }
            Spacer()
            Toggle("", isOn: $dictionaryEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .padding(Theme.Space.md)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.md).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.md).strokeBorder(Theme.divider, lineWidth: 1))
    }

    private var toolbar: some View {
        HStack(spacing: Theme.Space.sm) {
            SearchField(text: $search, prompt: "Search words")
                .frame(maxWidth: 260)
            Text("\(entries.count) \(entries.count == 1 ? "word" : "words")")
                .font(.system(size: 12).monospacedDigit())
                .foregroundColor(Theme.textTertiary)
            Spacer()
            Button {
                showingAddSheet = true
            } label: {
                Label("Add Word", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            if filtered.isEmpty {
                Text("No words match “\(search)”")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(Theme.Space.xl)
            } else {
                ForEach(Array(filtered.enumerated()), id: \.element.heard) { index, entry in
                    DictionaryRow(heard: entry.heard, corrected: entry.corrected) {
                        dictionary.remove(original: entry.heard)
                        entries = dictionary.entries
                    }
                    if index < filtered.count - 1 {
                        Divider().padding(.leading, Theme.Space.md)
                    }
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: Theme.Radius.md).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.md).strokeBorder(Theme.divider, lineWidth: 1))
    }

    private var emptyState: some View {
        VStack(spacing: Theme.Space.md) {
            Image(systemName: "character.book.closed")
                .font(.system(size: 28, weight: .light))
                .foregroundColor(Theme.textTertiary)
            Text("No words yet")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Theme.text)
            Text("Fix a misheard word after dictating and OpenWhispr learns it — or add one yourself.")
                .font(.system(size: 12))
                .foregroundColor(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
            Button {
                showingAddSheet = true
            } label: {
                Label("Add Word", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, Theme.Space.xs)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 56)
    }
}

private struct DictionaryRow: View {
    let heard: String
    let corrected: String
    let onRemove: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: Theme.Space.sm) {
            Text(heard)
                .font(.system(size: 13))
                .foregroundColor(Theme.textSecondary)
            Image(systemName: "arrow.right")
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(Theme.textTertiary)
            Text(corrected)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(Theme.text)
            Spacer()
            Button(action: onRemove) {
                Image(systemName: "trash")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Remove")
            .opacity(isHovered ? 1 : 0)
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, Theme.Space.sm)
        .background(isHovered ? Theme.fieldBg.opacity(0.6) : Color.clear)
        .onHover { isHovered = $0 }
    }
}

private struct AddWordSheet: View {
    let onAdd: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var heard = ""
    @State private var corrected = ""

    private var trimmedHeard: String { heard.trimmingCharacters(in: .whitespaces) }
    private var trimmedCorrected: String { corrected.trimmingCharacters(in: .whitespaces) }
    private var canAdd: Bool {
        !trimmedHeard.isEmpty && !trimmedCorrected.isEmpty
            && trimmedHeard.lowercased() != trimmedCorrected.lowercased()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text("Add a word")
                    .font(.system(size: 15, weight: .semibold))
                Text("Whenever OpenWhispr hears the first, it writes the second.")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
            }

            VStack(alignment: .leading, spacing: Theme.Space.md) {
                labeledField("It hears", placeholder: "e.g. open whisper", text: $heard)
                labeledField("Spell it as", placeholder: "e.g. OpenWhispr", text: $corrected)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add Word") {
                    onAdd(trimmedHeard, trimmedCorrected)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canAdd)
            }
        }
        .padding(Theme.Space.xl)
        .frame(width: 380)
    }

    private func labeledField(_ label: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Theme.textSecondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
        }
    }
}

// In-page search field shared by Dictionary and History
struct SearchField: View {
    @Binding var text: String
    let prompt: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundColor(Theme.textTertiary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textTertiary)
                }
                .buttonStyle(.plain)
                .help("Clear search")
            }
        }
        .padding(.horizontal, Theme.Space.sm + 2)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.sm).fill(Theme.fieldBg))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.sm).strokeBorder(Theme.divider, lineWidth: 1))
    }
}
