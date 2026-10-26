import SwiftUI

struct MainAppView: View {
    @ObservedObject var historyStore: HistoryStore
    @State private var selection: SidebarItem?
    var onboardingMode: Bool = false
    var onOnboardingComplete: (() -> Void)?

    init(
        historyStore: HistoryStore,
        initialSelection: SidebarItem = .home,
        onboardingMode: Bool = false,
        onOnboardingComplete: (() -> Void)? = nil
    ) {
        self.historyStore = historyStore
        self._selection = State(initialValue: initialSelection)
        self.onboardingMode = onboardingMode
        self.onOnboardingComplete = onOnboardingComplete
    }

    var body: some View {
        if onboardingMode {
            OnboardingView(onComplete: onOnboardingComplete)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.bg)
        } else {
            NavigationSplitView {
                SidebarView(selection: $selection)
            } detail: {
                Group {
                    switch selection ?? .home {
                    case .home:
                        HomeView(store: historyStore) { selection = .history }
                    case .history:
                        HistoryView(store: historyStore)
                    case .style:
                        StyleView()
                    case .dictionary:
                        DictionaryView()
                    case .settings:
                        SettingsContentView()  // Form scrolls on its own
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.bg)
            }
        }
    }
}
