import SwiftUI
import AVFoundation
import ApplicationServices

// MARK: - Settings

struct SettingsContentView: View {
    @EnvironmentObject private var transcriber: Transcriber
    @AppStorage("polishingEnabled") private var polishingEnabled = false
    @AppStorage("alwaysEnglish") private var alwaysEnglish = false
    @State private var micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
    @State private var accessibilityTrusted = AXIsProcessTrusted()

    var body: some View {
        Form {
            Section("General") {
                Toggle(isOn: $alwaysEnglish) {
                    Text("Always output in English")
                    Text(alwaysEnglish
                         ? "Non-English dictation is translated before pasting."
                         : "Whisper detects the language you speak automatically.")
                }
            }

            Section {
                Toggle(isOn: $polishingEnabled) {
                    Text("Polish my writing")
                    Text(polishingEnabled
                         ? "Tone adapts per app. Set tones on the Style page."
                         : "Formatting only — punctuation, paragraphs, lists.")
                }
            } header: {
                Text("Polishing")
            }

            Section {
                Picker(selection: Binding(
                    get: { transcriber.engine },
                    set: { transcriber.switchEngine(to: $0) }
                )) {
                    ForEach(SpeechEngine.allCases) { engine in
                        Text(engine.displayName).tag(engine)
                    }
                } label: {
                    Text("Speech recognition")
                    Text(transcriber.engine.detail)
                }
                LabeledContent {
                    speechStatus
                } label: {
                    Text("Status")
                    if let seconds = transcriber.lastTranscriptionSeconds {
                        Text("Last transcription took \(String(format: "%.2f", seconds))s")
                    }
                }
                LabeledContent {
                    Text("On-device")
                        .foregroundColor(Theme.textSecondary)
                } label: {
                    Text("Polishing")
                    Text("Qwen3 0.6B")
                }
            } header: {
                Text("Models")
            } footer: {
                Text("Everything runs on this Mac. Parakeet downloads once (~500 MB) the first time you pick it.")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textTertiary)
            }

            Section("Shortcuts") {
                ForEach(Self.shortcuts, id: \.action) { shortcut in
                    LabeledContent(shortcut.action) {
                        HStack(spacing: 3) {
                            if let prefix = shortcut.prefix {
                                Text(prefix)
                                    .font(.system(size: 12))
                                    .foregroundColor(Theme.textSecondary)
                                    .padding(.trailing, 2)
                            }
                            ForEach(shortcut.keys, id: \.self) { key in
                                KeyCap(label: key)
                            }
                        }
                    }
                }
            }

            Section {
                permissionRow(
                    title: "Microphone",
                    detail: "Needed to hear you.",
                    granted: micStatus == .authorized,
                    settingsAnchor: "Privacy_Microphone"
                )
                permissionRow(
                    title: "Accessibility",
                    detail: "Needed to paste text and detect the fn key.",
                    granted: accessibilityTrusted,
                    settingsAnchor: "Privacy_Accessibility"
                )
            } header: {
                Text("Permissions")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .task {
            // Keep permission status live while Settings is on screen
            while !Task.isCancelled {
                micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
                accessibilityTrusted = AXIsProcessTrusted()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    @ViewBuilder
    private var speechStatus: some View {
        switch transcriber.modelState {
        case .ready:
            StatusLabel(text: "Ready", color: Theme.success)
        case .checking:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Loading…").foregroundColor(Theme.textSecondary)
            }
        case .downloading(let progress):
            HStack(spacing: 6) {
                ProgressView(value: progress).frame(width: 80)
                Text("\(Int(progress * 100))%")
                    .monospacedDigit()
                    .foregroundColor(Theme.textSecondary)
            }
        case .notDownloaded:
            StatusLabel(text: "Not downloaded", color: Theme.locked)
        case .error(let message):
            StatusLabel(text: "Error", color: Theme.recording)
                .help(message)
        }
    }

    private func permissionRow(title: String, detail: String, granted: Bool, settingsAnchor: String) -> some View {
        LabeledContent {
            if granted {
                StatusLabel(text: "Allowed", color: Theme.success)
            } else {
                Button("Open System Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(settingsAnchor)") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        } label: {
            Text(title)
            Text(detail)
        }
    }

    private struct Shortcut {
        let action: String
        var prefix: String? = nil
        let keys: [String]
    }

    private static let shortcuts: [Shortcut] = [
        Shortcut(action: "Dictate", prefix: "Hold", keys: ["fn"]),
        Shortcut(action: "Hands-free (lock)", prefix: "Double-tap", keys: ["fn"]),
        Shortcut(action: "Summarize", prefix: "Hold", keys: ["⌃", "fn"]),
        Shortcut(action: "Ask a question", prefix: "Hold", keys: ["⌥", "fn"]),
        Shortcut(action: "Cancel recording", keys: ["esc"]),
        Shortcut(action: "Paste last transcription", keys: ["⌃", "⌘", "V"]),
    ]
}

private struct StatusLabel: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).foregroundColor(Theme.textSecondary)
        }
    }
}

// Standalone Settings window (⌘,)
struct SettingsView: View {
    var body: some View {
        SettingsContentView()
            .frame(width: 520, height: 600)
    }
}
