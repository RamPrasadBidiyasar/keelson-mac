import AppKit
import SwiftUI

/// The pages of the sidebar.
enum Section: String, CaseIterable, Identifiable {
    case today = "Today", subjects = "Subjects", notes = "Notes", revision = "Revision", tests = "Tests"
    case progress = "Progress", settings = "Settings"

    var id: String { rawValue }

    /// The pages in the sidebar and the Go menu; Settings has its own window.
    static let sidebar: [Section] = [.today, .subjects, .notes, .revision, .tests, .progress, .settings]

    var symbol: String {
        switch self {
        case .today: return "house"
        case .subjects: return "square.grid.2x2"
        case .notes: return "book"
        case .revision: return "arrow.counterclockwise"
        case .tests: return "clock"
        case .progress: return "chart.line.uptrend.xyaxis"
        case .settings: return "gearshape"
        }
    }
}

/// What a practice set is made of.
struct PracticeRequest: Hashable {
    var subject: String?
    var topic: String?
    var topics: [String]?
    var ids: [String]?
    var mode: PracticeSet.Mode = .newFirst
    var title: String?
    var timed = false
    var size = 0
}

/// A page opened on top of a sidebar page.
enum Route: Hashable {
    case topic(String)
    case practice(PracticeRequest, Int)
    case chapter(String, String?)
    case mockLive(String)
    case analysis(String)
}

/// The one state of the app: the bank, the notes, the learner's progress and where the window is.
final class AppState: ObservableObject {
    @Published private(set) var isLoaded = false
    @Published var section: Section = .today
    @Published var path: [Route] = []
    /// Changes whenever the progress changes, so that pages recompute.
    @Published private(set) var version = 0
    @Published var problem: String?

    private(set) var bank = Bank.empty
    private(set) var notes = NotesIndex()
    private(set) var progress = Progress()
    let resources: URL
    private let store: ProgressStore
    private var practiceCounter = 0

    init(resources: URL, store: ProgressStore = ProgressStore(folder: ProgressStore.standardFolder)) {
        self.resources = resources
        self.store = store
    }

    var notesFolder: URL { resources.appendingPathComponent("notes", isDirectory: true) }

    /// Reads the bank, the notes index and the progress on a background thread.
    func load() {
        guard !isLoaded else { return }
        let resources = self.resources
        let store = self.store
        DispatchQueue.global(qos: .userInitiated).async {
            let bankText = (try? String(contentsOf: resources.appendingPathComponent("bank.tsv"), encoding: .utf8)) ?? ""
            let paperText = (try? String(contentsOf: resources.appendingPathComponent("papers.tsv"), encoding: .utf8)) ?? ""
            let indexText = (try? String(contentsOf: resources.appendingPathComponent("notes/index.tsv"), encoding: .utf8)) ?? ""
            let rows = BankParser.questions(bankText)
            let bank = Bank(rows: rows, papers: BankParser.papers(paperText, questions: rows))
            let notes = NotesIndex(text: indexText)
            let progress = store.load()
            DispatchQueue.main.async {
                self.bank = bank
                self.notes = notes
                self.progress = progress
                self.problem = rows.isEmpty ? "The question files could not be read." : store.problem
                Plan.syncAutoGoal(progress, bank.all)
                self.isLoaded = true
                Reminders.refresh(progress)
            }
        }
    }

    /// Saves the progress and lets every page recompute.
    func changed() {
        store.save(progress)
        if let problem = store.problem {
            self.problem = problem
        }
        version += 1
        Reminders.refresh(progress)
    }

    /// Deletes answers, revision, tests, days and notes read; keeps the exam, date, goal, look and reminders.
    func resetProgress() {
        let kept = Progress()
        kept.exam = progress.exam
        kept.examDate = progress.examDate
        kept.examDateSet = progress.examDateSet
        kept.goal = progress.goal
        kept.goalCustom = progress.goalCustom
        kept.remind = progress.remind
        kept.remindAt = progress.remindAt
        kept.theme = progress.theme
        kept.colours = progress.colours
        kept.themeAsked = progress.themeAsked
        kept.noteSize = progress.noteSize
        kept.mockMode = progress.mockMode
        progress = kept
        path = []
        changed()
    }

    func go(_ section: Section) {
        self.section = section
        path = []
    }

    func open(_ route: Route) {
        path.append(route)
    }

    /// Opens a practice set; every request gets a new page, so "10 more" starts afresh.
    func practise(_ request: PracticeRequest) {
        practiceCounter += 1
        path.append(.practice(request, practiceCounter))
    }

    /// Replaces the top page, as the phone does when one screen leads to the next.
    func replaceTop(_ route: Route) {
        if !path.isEmpty {
            path.removeLast()
        }
        path.append(route)
    }

    func back() {
        if !path.isEmpty {
            path.removeLast()
        }
    }

    /// Opens the notes of a topic's chapter, or the subject's notes list when no chapter teaches it.
    func notesFor(_ subject: String, _ topic: String?) {
        if let topic = topic, let chapter = notes.chapterFor(subject, topic) {
            open(.chapter(chapter.key, nil))
        } else {
            notesSubject = subject
            go(.notes)
        }
    }

    /// The subject the Notes page shows; set when another page opens the notes of a subject.
    @Published var notesSubject: String?

    /// The test the Tests page shows first; set when another page leads to a test.
    @Published var testsPaper: String?
}
