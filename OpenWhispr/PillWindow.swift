import AppKit
import SwiftUI
import Combine

enum PillState: Equatable {
    case idle
    case downloading(progress: Double)
    case recording
    case recordingLocked
    case recordingSummarize
    case recordingLockedSummarize
    case recordingQuestion
    case processing
    case polishing
    case error(String)
    case learned(String)
    case answer(String)
}

// Flat top corners, rounded bottom corners — blends flush with the MacBook Pro notch
struct NotchShape: Shape {
    var cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        // SwiftUI coords: (minX, minY) = top-left, (maxX, maxY) = bottom-right
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cornerRadius))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX - cornerRadius, y: rect.maxY),
            control: CGPoint(x: rect.maxX, y: rect.maxY)
        )
        p.addLine(to: CGPoint(x: rect.minX + cornerRadius, y: rect.maxY))
        p.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - cornerRadius),
            control: CGPoint(x: rect.minX, y: rect.maxY)
        )
        p.closeSubpath()
        return p
    }
}

class PillWindow: NSPanel {
    private let pillState = PillStateModel()
    private var hostingView: NSHostingView<PillView>!
    var onRightClick: (() -> Void)?
    var onIdleClick: (() -> Void)?
    // Hover buttons on a locked (hands-free) recording
    var onStop: (() -> Void)? {
        get { pillState.onStop }
        set { pillState.onStop = newValue }
    }
    var onCancel: (() -> Void)? {
        get { pillState.onCancel }
        set { pillState.onCancel = newValue }
    }

    private var notchHeight: CGFloat {
        NSScreen.main?.safeAreaInsets.top ?? 0
    }
    private var hasNotch: Bool { notchHeight > 0 }

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 32, height: 8),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )

        let nh = notchHeight
        // Must be above the menu bar on notch Macs so the island overlaps the notch area
        level = nh > 0
            ? NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
            : .floating
        pillState.notchHeight = nh

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = false

        hostingView = NSHostingView(rootView: PillView(state: pillState))
        hostingView.translatesAutoresizingMaskIntoConstraints = true
        contentView = hostingView

        let trackingArea = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        hostingView.addTrackingArea(trackingArea)

        updateFrame()
    }

    override func mouseEntered(with event: NSEvent) {
        pillState.isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        pillState.isHovered = false
    }

    override func rightMouseDown(with event: NSEvent) {
        onRightClick?()
    }

    override func mouseDown(with event: NSEvent) {
        if case .answer(let text) = pillState.state {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            pillState.state = .learned("Copied to clipboard")
            updateFrame()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.pillState.state = .idle
                self?.updateFrame()
            }
            return
        }
        if case .idle = pillState.state {
            onIdleClick?()
            return
        }
    }

    func show() {
        if case .idle = pillState.state { return }
        orderFrontRegardless()
    }

    var currentState: PillState { pillState.state }
    var isHovered: Bool { pillState.isHovered }

    func setState(_ state: PillState) {
        DispatchQueue.main.async {
            self.pillState.state = state
            self.updateFrame()
            if case .idle = state {
                self.orderOut(nil)
            } else {
                self.orderFrontRegardless()
            }
        }
    }

    func pushLevel(_ level: Float) {
        DispatchQueue.main.async {
            self.pillState.pushLevel(level)
        }
    }

    private func updateFrame() {
        guard let screen = NSScreen.main else { return }
        let nh = notchHeight
        let isNotch = nh > 0

        if case .idle = pillState.state {
            hasShadow = false
            if !isNotch {
                let size = NSSize(width: 32, height: 8)
                let x = (screen.frame.width - size.width) / 2
                animateFrame(NSRect(x: x, y: 12, width: size.width, height: size.height))
                hostingView.frame = NSRect(origin: .zero, size: size)
            }
            return
        }

        let width: CGFloat
        let contentH: CGFloat
        switch pillState.state {
        case .idle:
            return
        case .downloading:
            width = 260; contentH = 40
        case .recording, .recordingLocked, .recordingSummarize, .recordingLockedSummarize, .recordingQuestion:
            width = 220; contentH = 40
        case .processing:
            width = 200; contentH = 40
        case .polishing:
            width = 200; contentH = 40
        case .error:
            width = 320; contentH = 40
        case .learned:
            width = 300; contentH = 40
        case .answer:
            width = 380; contentH = 84
        }

        // Notch island has no shadow — the black shape blends into the physical notch
        hasShadow = !isNotch

        let height = isNotch ? nh + contentH : contentH
        let x = (screen.frame.width - width) / 2
        // On notch Mac: flush with screen top. On non-notch: 12pt from bottom (legacy pill position)
        let y: CGFloat = isNotch ? screen.frame.maxY - height : 12

        let newFrame = NSRect(x: x, y: y, width: width, height: height)
        animateFrame(newFrame)
        hostingView.frame = NSRect(origin: .zero, size: newFrame.size)
    }

    private func animateFrame(_ frame: NSRect) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.4
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
            self.animator().setFrame(frame, display: true)
        }
    }
}

class PillStateModel: ObservableObject {
    @Published var state: PillState = .idle
    @Published var isHovered: Bool = false
    @Published var levels: [Float] = Array(repeating: 0, count: 24)
    var notchHeight: CGFloat = 0
    var onStop: (() -> Void)?
    var onCancel: (() -> Void)?

    func pushLevel(_ level: Float) {
        levels.append(level)
        if levels.count > 24 {
            levels.removeFirst()
        }
    }
}

// MARK: - Views

struct PillView: View {
    @ObservedObject var state: PillStateModel

    var body: some View {
        Group {
            switch state.state {
            case .idle:
                idlePill
            case .downloading(let progress):
                downloadingPill(progress: progress)
            case .recording:
                recordingPill(mode: .dictate)
            case .recordingLocked:
                recordingPill(mode: .locked)
            case .recordingSummarize:
                recordingPill(mode: .summarize)
            case .recordingQuestion:
                recordingPill(mode: .question)
            case .recordingLockedSummarize:
                recordingPill(mode: .lockedSummarize)
            case .processing:
                processingPill
            case .polishing:
                polishingPill
            case .error(let msg):
                errorPill(message: msg)
            case .learned(let msg):
                learnedPill(message: msg)
            case .answer(let msg):
                answerPill(message: msg)
            }
        }
        .id(state.state.transitionKey)
        .transition(.opacity)
        .animation(.easeOut(duration: 0.18), value: state.state.transitionKey)
    }

    // Tiny translucent bar — only used on non-notch Macs when idle
    private var idlePill: some View {
        Capsule()
            .fill(.white.opacity(state.isHovered ? 0.4 : 0.15))
            .overlay(
                Capsule()
                    .strokeBorder(.white.opacity(state.isHovered ? 0.3 : 0), lineWidth: 1)
            )
            .frame(width: 32, height: 5)
            .padding(.top, 1.5)
            .animation(.easeInOut(duration: 0.15), value: state.isHovered)
            .onHover { hovering in
                state.isHovered = hovering
            }
    }

    // Wraps content in the island shape. On notch Macs: black NotchShape with top padding
    // so content sits below the physical notch. On non-notch Macs: legacy capsule style.
    private func islandContent<C: View>(cornerRadius: CGFloat = 18, @ViewBuilder content: () -> C) -> some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: state.notchHeight)
            content()
                .padding(.bottom, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if state.notchHeight > 0 {
                NotchShape(cornerRadius: cornerRadius).fill(Color.black)
            } else {
                Capsule().fill(.ultraThinMaterial)
            }
        }
    }

    private func downloadingPill(progress: Double) -> some View {
        islandContent {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                    .tint(.white)
                Text("Downloading model… \(Int(progress * 100))%")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
            }
            .padding(.horizontal, 14)
        }
    }

    // One recording view for every mode; each mode keeps its own icon and color
    private func recordingPill(mode: RecordingMode) -> some View {
        let showControls = mode.isLocked && state.isHovered
        // Make room for the stop/cancel buttons by showing the most recent bars only
        let levels = showControls ? Array(state.levels.suffix(14)) : state.levels

        return islandContent {
            HStack(spacing: 3) {
                Group {
                    if let icon = mode.icon {
                        Image(systemName: icon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(mode.tint)
                    } else {
                        Circle()
                            .fill(mode.tint)
                            .frame(width: 7, height: 7)
                    }
                }
                .frame(width: 14)
                .padding(.trailing, 4)

                ForEach(0..<levels.count, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(mode.barColor)
                        .frame(width: 3, height: barHeight(for: levels[i]))
                }
                .animation(.easeOut(duration: 0.08), value: levels)

                if showControls {
                    Spacer(minLength: 6)
                    IslandButton(systemName: "stop.fill", help: "Stop and paste") { state.onStop?() }
                    IslandButton(systemName: "xmark", help: "Cancel") { state.onCancel?() }
                }
            }
            .padding(.horizontal, 14)
        }
    }

    private var processingPill: some View {
        islandContent {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                    .tint(.white)
                Text("Transcribing…")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
            }
            .padding(.horizontal, 14)
        }
    }

    private var polishingPill: some View {
        islandContent {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.8))
                    .symbolEffect(.pulse)
                ShimmerText(text: "Polishing…")
            }
            .padding(.horizontal, 14)
        }
    }

    private func errorPill(message: String) -> some View {
        islandContent {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundColor(.orange)
                Text(message)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
        }
    }

    private func learnedPill(message: String) -> some View {
        islandContent {
            HStack(spacing: 8) {
                Image(systemName: "book.closed.fill")
                    .font(.system(size: 11))
                    .foregroundColor(.green)
                Text(message)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
        }
    }

    private func answerPill(message: String) -> some View {
        islandContent(cornerRadius: 20) {
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 9))
                        .foregroundColor(.blue)
                    Text("Answer")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.5))
                    Spacer()
                    Text("click to copy")
                        .font(.system(size: 9))
                        .foregroundColor(.white.opacity(0.3))
                }
                Text(message)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.9))
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    private func barHeight(for level: Float) -> CGFloat {
        let min: CGFloat = 3
        let max: CGFloat = 22
        return min + CGFloat(level) * (max - min)
    }
}

// MARK: - HUD helpers

extension PillState {
    // Identity used for the cross-fade: changes when the kind of state changes,
    // not on every download-progress tick
    var transitionKey: String {
        switch self {
        case .downloading: return "downloading"
        default: return String(describing: self)
        }
    }
}

enum RecordingMode {
    case dictate, locked, summarize, question, lockedSummarize

    var icon: String? {
        switch self {
        case .dictate: return nil  // red dot
        case .locked, .lockedSummarize: return "lock.fill"
        case .summarize: return "text.redaction"
        case .question: return "questionmark.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .dictate: return .red
        case .locked: return .orange
        case .summarize, .lockedSummarize: return .purple
        case .question: return .blue
        }
    }

    var barColor: Color {
        switch self {
        case .dictate, .locked: return .white.opacity(0.8)
        case .summarize, .lockedSummarize: return .purple.opacity(0.6)
        case .question: return .blue.opacity(0.6)
        }
    }

    var isLocked: Bool { self == .locked || self == .lockedSummarize }
}

// Small round control inside the island
private struct IslandButton: View {
    let systemName: String
    let help: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(.white.opacity(isHovered ? 1 : 0.8))
                .frame(width: 22, height: 22)
                .background(Circle().fill(.white.opacity(isHovered ? 0.25 : 0.14)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(help)
    }
}

// Text with a soft highlight sweeping across it
private struct ShimmerText: View {
    let text: String
    @State private var phase: CGFloat = -1

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(.white.opacity(0.6))
            .overlay(
                GeometryReader { geo in
                    LinearGradient(
                        colors: [.clear, .white.opacity(0.9), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: geo.size.width * 0.6)
                    .offset(x: phase * geo.size.width * 1.4)
                }
                .mask(Text(text).font(.system(size: 11, weight: .medium)))
            )
            .onAppear {
                withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) {
                    phase = 1
                }
            }
    }
}
