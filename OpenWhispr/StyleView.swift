import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Tone cards (also used by onboarding)

struct ToneOption: Identifiable {
    let id: String      // stored value: "casual" | "neutral" | "professional"
    let title: String
    let example: String

    static let spokenExample = "hey can you send me that thing"

    static let all: [ToneOption] = [
        ToneOption(id: "casual", title: "Casual", example: "hey, can you send me that thing?"),
        ToneOption(id: "neutral", title: "Neutral", example: "Hey, can you send me that thing we talked about?"),
        ToneOption(id: "professional", title: "Professional", example: "Could you please send me the item we discussed?"),
    ]
}

struct ToneCardPicker: View {
    @Binding var selection: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            HStack(spacing: 6) {
                Image(systemName: "waveform")
                    .font(.system(size: 11))
                Text("You say “\(ToneOption.spokenExample)”")
                    .font(.system(size: 12))
            }
            .foregroundColor(Theme.textSecondary)

            HStack(alignment: .top, spacing: Theme.Space.md) {
                ForEach(ToneOption.all) { option in
                    ToneCard(option: option, isSelected: selection == option.id) {
                        selection = option.id
                    }
                }
            }
        }
    }
}

private struct ToneCard: View {
    let option: ToneOption
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Theme.Space.sm) {
                HStack {
                    Text(option.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 14))
                        .foregroundColor(isSelected ? .accentColor : Theme.textTertiary)
                }
                Text(option.example)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
            }
            .padding(Theme.Space.md)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.md)
                    .fill(isSelected ? Color.accentColor.opacity(0.08) : Theme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.md)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Theme.divider.opacity(isHovered ? 1 : 0.8),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.md))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Style page

struct StyleView: View {
    @AppStorage("baseTone") private var baseTone = "neutral"
    @AppStorage("userStyleDescription") private var styleDescription = ""
    @AppStorage("polishingEnabled") private var polishingEnabled = false
    @State private var toneOverrides: [String: String] = [:]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xxl) {
                PageHeader(title: "Style", subtitle: "How OpenWhispr writes what you say.")

                if !polishingEnabled {
                    polishingOffNotice
                }

                PageSection(title: "Default tone") {
                    ToneCardPicker(selection: $baseTone)
                        .opacity(polishingEnabled ? 1 : 0.55)
                }

                PageSection(
                    title: "Your style",
                    caption: "A few words added to every polish."
                ) {
                    TextField("e.g. Clean and direct. No fluff.", text: $styleDescription)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .padding(Theme.Space.sm + 2)
                        .background(
                            RoundedRectangle(cornerRadius: Theme.Radius.sm).fill(Theme.fieldBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Theme.Radius.sm).strokeBorder(Theme.divider, lineWidth: 1)
                        )
                }

                PageSection(
                    title: "Per-app tone",
                    caption: "Override the default in specific apps. Raw skips polishing entirely — best for code editors and terminals."
                ) {
                    perAppList
                }
            }
            .padding(Theme.Space.xxl)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { toneOverrides = ToneManager.shared.allOverrides }
    }

    private var polishingOffNotice: some View {
        HStack(spacing: Theme.Space.md) {
            Image(systemName: "sparkles")
                .foregroundColor(Theme.textSecondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Polishing is off")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.text)
                Text("Only punctuation, paragraphs and lists are fixed. Tones apply once polishing is on.")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
            }
            Spacer()
            Button("Turn On") { polishingEnabled = true }
                .controlSize(.regular)
        }
        .padding(Theme.Space.md)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.md).fill(Theme.fieldBg))
    }

    // MARK: Per-app list

    private var perAppList: some View {
        VStack(spacing: 0) {
            ForEach(toneOverrides.keys.sorted(by: { appName(for: $0) < appName(for: $1) }), id: \.self) { bundleID in
                AppToneRow(
                    bundleID: bundleID,
                    name: appName(for: bundleID),
                    tone: Binding(
                        get: { toneOverrides[bundleID] ?? "neutral" },
                        set: { setTone($0, for: bundleID) }
                    ),
                    onRemove: {
                        ToneManager.shared.removeOverride(bundleID: bundleID)
                        toneOverrides = ToneManager.shared.allOverrides
                    }
                )
                Divider().padding(.leading, 44)
            }

            HStack {
                Menu {
                    let running = runningApps.filter { !toneOverrides.keys.contains($0.bundleID) }
                    if !running.isEmpty {
                        Section("Open apps") {
                            ForEach(running, id: \.bundleID) { app in
                                Button(app.name) { setTone(baseTone, for: app.bundleID) }
                            }
                        }
                    }
                    Divider()
                    Button("Choose App…") { chooseApp() }
                } label: {
                    Label("Add App", systemImage: "plus")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Spacer()
            }
            .padding(.horizontal, Theme.Space.md)
            .padding(.vertical, Theme.Space.sm + 2)
        }
        .background(RoundedRectangle(cornerRadius: Theme.Radius.md).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.md).strokeBorder(Theme.divider, lineWidth: 1))
    }

    private func setTone(_ tone: String, for bundleID: String) {
        ToneManager.shared.setOverride(bundleID: bundleID, tone: tone)
        toneOverrides = ToneManager.shared.allOverrides
    }

    private var runningApps: [(name: String, bundleID: String)] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil }
            .compactMap { app in
                guard let bid = app.bundleIdentifier, bid != Bundle.main.bundleIdentifier else { return nil }
                return (name: app.localizedName ?? bid, bundleID: bid)
            }
            .sorted { $0.name < $1.name }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.prompt = "Add"
        guard panel.runModal() == .OK,
              let url = panel.url,
              let bundleID = Bundle(url: url)?.bundleIdentifier else { return }
        setTone(baseTone, for: bundleID)
    }

    private func appName(for bundleID: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
        return bundleID.components(separatedBy: ".").last ?? bundleID
    }
}

private struct AppToneRow: View {
    let bundleID: String
    let name: String
    @Binding var tone: String
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: Theme.Space.md) {
            Image(nsImage: appIcon)
                .resizable()
                .frame(width: 20, height: 20)
            Text(name)
                .font(.system(size: 13))
                .foregroundColor(Theme.text)
            Spacer()
            Picker("", selection: $tone) {
                Text("Casual").tag("casual")
                Text("Neutral").tag("neutral")
                Text("Professional").tag("professional")
                Divider()
                Text("Raw").tag("raw")
            }
            .labelsHidden()
            .fixedSize()
            Button(action: onRemove) {
                Image(systemName: "minus.circle.fill")
                    .foregroundColor(Theme.textTertiary)
            }
            .buttonStyle(.plain)
            .help("Remove override")
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, Theme.Space.sm)
    }

    private var appIcon: NSImage {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSWorkspace.shared.icon(for: .application)
    }
}

// MARK: - Shared page scaffolding

struct PageHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(title)
                .font(.system(size: 26, weight: .semibold))
                .tracking(-0.4)
                .foregroundColor(Theme.text)
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundColor(Theme.textSecondary)
        }
    }
}

struct PageSection<Content: View>: View {
    let title: String
    var caption: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Theme.text)
                if let caption {
                    Text(caption)
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            content
        }
    }
}
