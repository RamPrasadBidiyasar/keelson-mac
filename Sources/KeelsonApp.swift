import AppKit
import SwiftUI

/// Keelson for the Mac: the phone app's study pages in one window, with a sidebar. Offline; progress is kept in
/// ~/Library/Application Support/Keelson, separate from the phone.
@main
struct KeelsonApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var state: AppState

    init() {
        let resources = ProcessInfo.processInfo.environment["KEELSON_RESOURCES"].map { URL(fileURLWithPath: $0) }
            ?? Bundle.main.resourceURL ?? URL(fileURLWithPath: ".")
        if CommandLine.arguments.contains("--selftest") {
            exit(SelfTest.run(resources: resources))
        }
        Typeface.register(resources.appendingPathComponent("fonts"))
        let data = ProcessInfo.processInfo.environment["KEELSON_DATA"].map { URL(fileURLWithPath: $0) } ?? ProgressStore.standardFolder
        if let at = CommandLine.arguments.firstIndex(of: "--tour"), at + 1 < CommandLine.arguments.count {
            let app = NSApplication.shared
            app.setActivationPolicy(.regular)
            Tour.start(resources: resources, data: data, output: URL(fileURLWithPath: CommandLine.arguments[at + 1]))
            app.activate(ignoringOtherApps: true)
            app.run()
            exit(0)
        }
        _state = StateObject(wrappedValue: AppState(resources: resources, store: ProgressStore(folder: data)))
    }

    var body: some Scene {
        WindowGroup("Keelson") {
            RootView()
                .environmentObject(state)
                .frame(minWidth: 900, minHeight: 600)
                .onAppear { state.load() }
        }
        .defaultSize(width: 1180, height: 780)
        .windowToolbarStyle(.unified(showsTitle: true))
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Go") {
                ForEach(Array(Section.sidebar.enumerated()), id: \.offset) { index, section in
                    Button(section.rawValue) { state.go(section) }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                }
                Divider()
                Button("Back") { state.back() }
                    .keyboardShortcut("[", modifiers: .command)
                    .disabled(state.path.isEmpty)
            }
        }
        Settings {
            SettingsWindow()
                .environmentObject(state)
        }
    }
}

/// Quits the app when its window is closed, like the phone app leaves when it is closed.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
}

/// The sidebar and the page, in the chosen look and colour theme.
struct RootView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var systemScheme

    private var isDark: Bool {
        switch state.progress.theme {
        case "dark": return true
        case "light": return false
        default: return systemScheme == .dark
        }
    }

    var body: some View {
        let palette = Palette(dark: isDark)
        Group {
            if state.isLoaded {
                NavigationSplitView {
                    Sidebar()
                } detail: {
                    NavigationStack(path: $state.path) {
                        SectionPage(section: state.section)
                            .navigationDestination(for: Route.self) { route in
                                RoutePage(route: route)
                            }
                    }
                }
            } else {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Opening the question bank…").font(Typeface.regular(15)).foregroundColor(palette.muted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.paper)
            }
        }
        .environment(\.palette, palette)
        .preferredColorScheme(state.progress.theme == "dark" ? .dark : state.progress.theme == "light" ? .light : nil)
        .tint(palette.brand)
        .alert("Something went wrong", isPresented: Binding(get: { state.problem != nil }, set: { if !$0 { state.problem = nil } })) {
            Button("OK") { state.problem = nil }
        } message: {
            Text(state.problem ?? "")
        }
    }
}

/// The system source list, in two short groups as Apple's guidelines ask. Settings live in their own window (⌘,).
struct Sidebar: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette

    var body: some View {
        let _ = state.version
        let selection = Binding<Section?>(get: { state.section }, set: { if let section = $0 { state.go(section) } })
        List(selection: selection) {
            SwiftUI.Section("Study") {
                ForEach([Section.today, .subjects, .notes, .revision]) { row($0) }
            }
            SwiftUI.Section("Check") {
                ForEach([Section.tests, .progress]) { row($0) }
            }
            SwiftUI.Section {
                row(.settings)
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 260)
        .safeAreaInset(edge: .bottom) {
            streakFooter
        }
    }

    private func row(_ section: Section) -> some View {
        Label(section.rawValue, systemImage: section.symbol)
            .badge(badge(section))
            .tag(section)
            .simultaneousGesture(TapGesture().onEnded { state.go(section) })
    }

    private func badge(_ section: Section) -> Int {
        guard section == .revision else { return 0 }
        let now = nowMs()
        return RevisionDeck.wrongMcqsDue(state.bank, state.progress, now) + RevisionDeck.today(state.bank, state.progress, now).count
    }

    private var streakFooter: some View {
        let today = Day().epochDay
        let streak = state.progress.streak(today)
        let done = state.progress.days[today]?.done ?? 0
        let goal = Plan.clampGoal(state.progress.goal)
        return HStack(spacing: 5) {
            Image(systemName: "flame").foregroundColor(palette.saffron)
            Text(streak == 1 ? "1-day streak" : "\(streak)-day streak")
            Spacer()
            Text("\(done)/\(goal) today").monospacedDigit()
        }
        .font(.system(size: 11))
        .foregroundColor(palette.ink2)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// The page of a sidebar section.
struct SectionPage: View {
    let section: Section

    var body: some View {
        switch section {
        case .today: HomePage()
        case .subjects: SubjectsPage()
        case .notes: NotesPage()
        case .revision: RevisionPage()
        case .tests: TestsPage()
        case .progress: ProgressPage()
        case .settings: SettingsPage()
        }
    }
}

/// A page opened on top of a section.
struct RoutePage: View {
    let route: Route

    var body: some View {
        switch route {
        case .topic(let code): TopicPage(subject: code)
        case .practice(let request, let serial): PracticePage(request: request).id(serial)
        case .chapter(let key, let find): ReaderPage(key: key, find: find).id(key)
        case .mockLive(let paper): MockLivePage(paperId: paper).id("live-" + paper)
        case .analysis(let paper): AnalysisPage(paperId: paper).id("result-" + paper)
        }
    }
}
