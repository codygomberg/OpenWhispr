import SwiftUI
import AVFoundation
import ApplicationServices

struct OnboardingView: View {
    @AppStorage("baseTone") private var baseTone = "neutral"
    @AppStorage("userStyleDescription") private var styleDescription = ""
    @AppStorage("alwaysEnglish") private var alwaysEnglish = false
    @AppStorage("polishingEnabled") private var polishingEnabled = false
    @AppStorage("onboardingCompleted") private var onboardingCompleted = false
    @EnvironmentObject private var transcriber: Transcriber

    var onComplete: (() -> Void)?

    private enum Step: Int, CaseIterable {
        case welcome, microphone, accessibility, tryIt, style
    }

    @State private var step: Step = .welcome
    @State private var micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
    @State private var accessibilityTrusted = AXIsProcessTrusted()
    @State private var practiceText = ""

    var body: some View {
        VStack(spacing: 0) {
            progressDots
                .padding(.top, 40)

            Spacer(minLength: Theme.Space.xl)

            Group {
                switch step {
                case .welcome: welcome
                case .microphone: microphone
                case .accessibility: accessibility
                case .tryIt: tryIt
                case .style: style
                }
            }
            .frame(maxWidth: 480)
            .id(step)
            .transition(.asymmetric(
                insertion: .opacity.combined(with: .offset(x: 24)),
                removal: .opacity
            ))

            Spacer(minLength: Theme.Space.xl)

            footer
                .frame(maxWidth: 480)
                .padding(.bottom, 32)
        }
        .padding(.horizontal, Theme.Space.xxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
        .task {
            // Keep permission status live so checkmarks appear as soon as access is granted
            while !Task.isCancelled {
                micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
                accessibilityTrusted = AXIsProcessTrusted()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    // MARK: - Steps

    private var welcome: some View {
        VStack(spacing: Theme.Space.xl) {
            IslandPreview()
            VStack(spacing: Theme.Space.sm) {
                Text("Speak, and it’s written.")
                    .font(.system(size: 30, weight: .semibold))
                    .tracking(-0.6)
                    .foregroundColor(Theme.text)
                Text("OpenWhispr turns your voice into text in any app — entirely on this Mac. Nothing you say leaves it.")
                    .font(.system(size: 14))
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
            }
        }
    }

    private var microphone: some View {
        StepLayout(
            icon: "mic.fill",
            title: "Allow the microphone",
            message: "OpenWhispr only listens while you hold the fn key."
        ) {
            switch micStatus {
            case .authorized:
                GrantedBadge(text: "Microphone allowed")
            case .notDetermined:
                Button("Allow Microphone") {
                    AVCaptureDevice.requestAccess(for: .audio) { _ in
                        DispatchQueue.main.async {
                            micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            default:
                VStack(spacing: Theme.Space.sm) {
                    Text("Access was turned off earlier. Turn on OpenWhispr under Microphone.")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                    Button("Open System Settings") { openPrivacyPane("Privacy_Microphone") }
                        .controlSize(.large)
                }
            }
        }
    }

    private var accessibility: some View {
        StepLayout(
            icon: "hand.raised.fill",
            title: "Let OpenWhispr paste for you",
            message: "Accessibility access lets OpenWhispr notice the fn key and type into the app you’re using. Turn on OpenWhispr in the list, then come back here."
        ) {
            if accessibilityTrusted {
                GrantedBadge(text: "Accessibility allowed")
            } else {
                Button("Open Accessibility Settings") { openPrivacyPane("Privacy_Accessibility") }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        }
    }

    private var tryIt: some View {
        StepLayout(
            icon: "waveform",
            title: "Try it",
            message: nil
        ) {
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                HStack(spacing: Theme.Space.xs) {
                    Text("Click in the box, hold")
                    KeyCap(label: "fn")
                    Text(", say something, then let go.")
                }
                .font(.system(size: 13))
                .foregroundColor(Theme.textSecondary)
                .frame(maxWidth: .infinity)

                TextEditor(text: $practiceText)
                    .font(.system(size: 14))
                    .scrollContentBackground(.hidden)
                    .padding(Theme.Space.sm)
                    .frame(height: 110)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.md).fill(Theme.fieldBg))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.md).strokeBorder(Theme.divider, lineWidth: 1))

                Group {
                    if !practiceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        GrantedBadge(text: "Nice — that’s all there is to it.")
                    } else if transcriber.modelState != .ready {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("The speech model is still loading — the first launch can take a minute.")
                        }
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var style: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text("How should you sound?")
                    .font(.system(size: 22, weight: .semibold))
                    .tracking(-0.3)
                    .foregroundColor(Theme.text)
                Text("You can change all of this later on the Style page.")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.textSecondary)
            }

            Toggle(isOn: $polishingEnabled) {
                Text("Polish my writing")
                Text("Off: punctuation and formatting only. On: tone adapts to each app.")
            }
            .toggleStyle(.switch)

            ToneCardPicker(selection: $baseTone)
                .opacity(polishingEnabled ? 1 : 0.55)

            TextField("Describe your style, e.g. clean and direct, no fluff", text: $styleDescription)
                .textFieldStyle(.roundedBorder)

            Toggle("Always output in English", isOn: $alwaysEnglish)
                .toggleStyle(.switch)
        }
    }

    // MARK: - Chrome

    private var progressDots: some View {
        HStack(spacing: 6) {
            ForEach(Step.allCases, id: \.self) { s in
                Capsule()
                    .fill(s == step ? Theme.text : Theme.divider)
                    .frame(width: s == step ? 18 : 6, height: 6)
            }
        }
        .animation(.easeOut(duration: 0.2), value: step)
        .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
    }

    private var footer: some View {
        HStack {
            if step != .welcome {
                Button("Back") { go(to: step.rawValue - 1) }
                    .buttonStyle(.plain)
                    .foregroundColor(Theme.textSecondary)
            }
            Spacer()
            if step == .style {
                Button("Start Dictating") {
                    onboardingCompleted = true
                    onComplete?()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            } else {
                Button(continueLabel) { go(to: step.rawValue + 1) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    // Steps can always be skipped; the label says so when the step isn't done yet
    private var continueLabel: String {
        switch step {
        case .welcome: return "Get Started"
        case .microphone: return micStatus == .authorized ? "Continue" : "Skip for Now"
        case .accessibility: return accessibilityTrusted ? "Continue" : "Skip for Now"
        case .tryIt: return practiceText.isEmpty ? "Skip" : "Continue"
        case .style: return "Continue"
        }
    }

    private func go(to index: Int) {
        guard let next = Step(rawValue: index) else { return }
        withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.28)) { step = next }
    }

    private func openPrivacyPane(_ anchor: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Pieces

private struct StepLayout<Action: View>: View {
    let icon: String
    let title: String
    let message: String?
    @ViewBuilder let action: Action

    var body: some View {
        VStack(spacing: Theme.Space.lg) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .medium))
                .foregroundColor(.white)
                .frame(width: 52, height: 52)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.lg).fill(Theme.island))
            VStack(spacing: Theme.Space.sm) {
                Text(title)
                    .font(.system(size: 22, weight: .semibold))
                    .tracking(-0.3)
                    .foregroundColor(Theme.text)
                if let message {
                    Text(message)
                        .font(.system(size: 13))
                        .foregroundColor(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                }
            }
            action
                .padding(.top, Theme.Space.xs)
        }
    }
}

private struct GrantedBadge: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "checkmark.circle.fill")
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(Theme.success)
    }
}

// A miniature notch island with a live-looking waveform — the HUD you'll see while dictating
private struct IslandPreview: View {
    private let barCount = 18

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                Circle()
                    .fill(Theme.recording)
                    .frame(width: 6, height: 6)
                    .padding(.trailing, 4)
                ForEach(0..<barCount, id: \.self) { i in
                    let phase = sin(t * 3.2 + Double(i) * 0.55) * cos(t * 1.3 + Double(i) * 0.2)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(.white.opacity(0.85))
                        .frame(width: 3, height: 4 + CGFloat(abs(phase)) * 16)
                }
            }
            .frame(width: 200, height: 40)
            .padding(.top, 10)
            .background(NotchShape(cornerRadius: 18).fill(Theme.island))
        }
        .accessibilityHidden(true)
    }
}
