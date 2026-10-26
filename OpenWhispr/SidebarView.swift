import SwiftUI

enum SidebarItem: String, CaseIterable, Identifiable {
    case home = "Home"
    case history = "History"
    case style = "Style"
    case dictionary = "Dictionary"
    case settings = "Settings"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "house"
        case .history: return "clock"
        case .style: return "textformat"
        case .dictionary: return "character.book.closed"
        case .settings: return "gearshape"
        }
    }
}

struct SidebarView: View {
    @Binding var selection: SidebarItem?

    var body: some View {
        List(SidebarItem.allCases, selection: $selection) { item in
            Label(item.rawValue, systemImage: item.icon)
                .tag(item)
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            SidebarFooter()
        }
        .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 260)
    }
}

// Model status in a small black island (echoing the notch HUD) + the hotkey hint
private struct SidebarFooter: View {
    @EnvironmentObject private var transcriber: Transcriber

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.sm) {
            HStack(spacing: 6) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 6, height: 6)
                Text(statusLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(Theme.island))
            .help(statusHelp)

            HStack(spacing: Theme.Space.xs) {
                Text("Hold")
                KeyCap(label: "fn")
                Text("to dictate")
            }
            .font(.system(size: 11))
            .foregroundColor(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.Space.lg)
        .padding(.bottom, Theme.Space.lg)
    }

    private var statusLabel: String {
        switch transcriber.modelState {
        case .checking: return "Loading model…"
        case .notDownloaded: return "Model not downloaded"
        case .downloading(let progress): return "Downloading \(Int(progress * 100))%"
        case .ready: return "On-device · Ready"
        case .error: return "Model error"
        }
    }

    private var statusHelp: String {
        if case .error(let message) = transcriber.modelState { return message }
        return "Speech recognition runs entirely on this Mac"
    }

    private var dotColor: Color {
        switch transcriber.modelState {
        case .ready: return Theme.success
        case .error: return Theme.recording
        default: return Theme.locked
        }
    }
}
