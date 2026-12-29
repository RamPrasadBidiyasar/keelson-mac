import AppKit
import SwiftUI
import WebKit

/// A check of the real window: `Keelson --tour <folder>` opens the app with an empty progress folder of its own (set
/// KEELSON_DATA), steps through the pages, presses keys as a learner would, and saves a picture of each step into the
/// folder. Pictures are taken from inside the app, so no screen-recording permission is needed. Never touches the
/// learner's own progress unless KEELSON_DATA points at it.
enum Tour {
    private static var window: NSWindow!
    private static var state: AppState!
    private static var folder: URL!
    private static var steps: [(String, Double, () -> Void)] = []
    private static var log: [String] = []

    static func start(resources: URL, data: URL, output: URL) {
        folder = output
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        state = AppState(resources: resources, store: ProgressStore(folder: data))
        let root = RootView().environmentObject(state).frame(width: 1240, height: 820)
        window = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 1240, height: 820),
                          styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        let hosting = NSHostingView(rootView: root)
        if #available(macOS 14.0, *) {
            hosting.sceneBridgingOptions = [.toolbars, .title]
        }
        window.contentView = hosting
        window.toolbarStyle = .unified
        window.makeKeyAndOrderFront(nil)
        state.load()
        plan()
        run(0)
    }

    private static func plan() {
        steps = [
            ("loading", 4.0, {}),
            ("look", 0.5, {
                state.progress.theme = ProcessInfo.processInfo.environment["KEELSON_TOUR_LOOK"] ?? "light"
                state.changed()
            }),
            ("01-today", 0.8, { shot("01-today") }),
            ("subjects", 0.8, { state.go(.subjects) }),
            ("02-subjects", 0.3, { shot("02-subjects") }),
            ("topic", 0.8, { state.open(.topic("dbms")) }),
            ("03-topic", 0.3, { shot("03-topic") }),
            ("practice", 1.0, { state.practise(PracticeRequest(subject: "dbms", topic: state.bank.topics("dbms")[0])) }),
            ("04-question", 0.3, { shot("04-question") }),
            ("answer", 0.8, { key("2") }),
            ("05-feedback", 0.3, { shot("05-feedback") }),
            ("finish set", 0.2, {
                for _ in 0..<9 {
                    key("\r")
                    key("1")
                }
            }),
            ("next", 0.8, { key("\r") }),
            ("06-summary", 0.3, { shot("06-summary") }),
            ("timed", 1.0, { state.practise(PracticeRequest(subject: "net", timed: true)) }),
            ("07-timed", 0.3, { shot("07-timed") }),
            ("revision", 1.0, { state.go(.revision) }),
            ("08-revision", 0.3, { shot("08-revision") }),
            ("flip", 0.8, { key(" ") }),
            ("09-card-back", 0.3, { shot("09-card-back") }),
            ("rate", 0.8, { key("3") }),
            ("notes", 1.0, { state.go(.notes) }),
            ("10-notes", 0.3, { shot("10-notes") }),
            ("chapter", 3.0, { state.open(.chapter("dbms/06", nil)) }),
            ("11-reader", 0.3, { shot("11-reader") }),
            ("tests", 1.0, { state.go(.tests) }),
            ("12-tests", 0.3, { shot("12-tests") }),
            ("mock omr", 1.5, {
                state.progress.mockMode = MockSession.modeOmr
                state.open(.mockLive("mock_p1_01"))
            }),
            ("13-mock-omr", 0.3, { shot("13-mock-omr") }),
            ("mock app", 1.5, {
                state.back()
                state.progress.mocks["mock_prog_p2_01"] = nil
                state.progress.mockMode = MockSession.modeApp
                state.open(.mockLive("mock_prog_p2_01"))
            }),
            ("answer mock", 0.3, {
                for _ in 0..<30 {
                    key("1")
                    key(String(UnicodeScalar(NSRightArrowFunctionKey)!))
                }
            }),
            ("14-mock-app", 0.3, { shot("14-mock-app") }),
            ("submit", 1.5, { submitTakenMocks() }),
            ("15-analysis", 0.3, { shot("15-analysis") }),
            ("progress", 1.0, { state.go(.progress) }),
            ("16-progress", 0.3, { shot("16-progress") }),
            ("settings", 1.0, { state.go(.settings) }),
            ("17-settings", 0.3, { shot("17-settings") }),
            ("dark", 1.5, {
                state.progress.theme = "dark"
                state.changed()
                state.go(.today)
            }),
            ("18-today-dark", 0.3, { shot("18-today-dark") }),
            ("dark practice", 1.0, { state.practise(PracticeRequest(subject: "prog")) }),
            ("answer dark", 0.8, { key("1") }),
            ("19-practice-dark", 0.3, { shot("19-practice-dark") }),
            ("light", 1.0, {
                state.progress.theme = "light"
                state.changed()
                state.go(.today)
            }),
            ("20-today-light", 0.3, { shot("20-today-light") }),
            ("test link", 1.0, {
                state.testsPaper = "prog_2024_p1"
                state.go(.tests)
            }),
            ("21-test-link", 0.3, { shot("21-test-link") }),
            ("today again", 1.0, { state.go(.today) }),
            ("up next", 3.0, { key("\r") }),
            ("22-up-next", 0.8, { shot("22-up-next") }),
            ("done", 0.2, { finish() }),
        ]
    }

    private static func run(_ index: Int) {
        guard index < steps.count else { return }
        let step = steps[index]
        step.2()
        log.append(step.0)
        DispatchQueue.main.asyncAfter(deadline: .now() + step.1) { run(index + 1) }
    }

    /// Sends a key press to the window, as the keyboard would.
    private static func key(_ characters: String) {
        let code: UInt16 = characters == "\r" ? 36 : characters == " " ? 49 : 0
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: window.windowNumber, context: nil, characters: characters,
                                           charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code) else { return }
        if !window.performKeyEquivalent(with: event) {
            window.sendEvent(event)
        }
    }

    /// Submits the two mock papers of the tour so that the result page has a mock total.
    private static func submitTakenMocks() {
        let progress = state.progress
        for id in ["mock_p1_01", "mock_prog_p2_01"] {
            guard let paper = state.bank.paper(id) else { continue }
            let session = progress.mocks[id] ?? MockSession(paper: id, count: paper.questions.count, minutes: paper.minutes, mode: "omr")
            session.questionIds = paper.questions.map { $0.id }
            for index in session.answers.indices {
                let right = paper.questions[index].rightOptions.first ?? 0
                session.answers[index] = index % 5 == 0 ? (right + 1) % 4 : index % 17 == 0 ? Scoring.notAttempted : right
                session.secs[index] = 40 + index % 50
            }
            let now = nowMs()
            session.pause(now)
            session.submitted = true
            session.submittedAt = now
            progress.mocks[id] = session
            progress.recordMock(state.bank.asTaken(id, session.questionIds), session, now)
        }
        state.changed()
        state.path = [.analysis("mock_prog_p2_01")]
    }

    private static func shot(_ name: String) {
        guard let content = window.contentView, let view = content.superview ?? window.contentView else { return }
        if let web = findWeb(view) {
            web.takeSnapshot(with: nil) { image, _ in
                saveWindow(view, name, web: image, webFrame: web.convert(web.bounds, to: nil))
            }
        } else {
            saveWindow(view, name, web: nil, webFrame: .zero)
        }
    }

    private static func findWeb(_ view: NSView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        for sub in view.subviews {
            if let web = findWeb(sub) { return web }
        }
        return nil
    }

    private static func saveWindow(_ view: NSView, _ name: String, web: NSImage?, webFrame: NSRect) {
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let image = NSImage(size: view.bounds.size)
        image.addRepresentation(bitmap)
        if let web = web {
            image.lockFocus()
            web.draw(in: webFrame)
            image.unlockFocus()
        }
        if let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent(name + ".png"))
        }
    }

    private static func finish() {
        let progress = state.progress
        let today = progress.today(nowMs())
        var lines = log
        lines.append("answers recorded: \(progress.attempts.count), today done: \(today.done), xp: \(today.xp)")
        lines.append("revision cards: \(progress.revision.count), mocks submitted: \(progress.mocksDone)")
        lines.append("notes read dbms/06: \(progress.noteRead["dbms/06"].map(String.init) ?? "none")")
        try? lines.joined(separator: "\n").write(to: folder.appendingPathComponent("tour.txt"), atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }
}
