import Foundation

/// How a question is asked; the names are those written by tools/pack_bank.py.
enum Format: String, CaseIterable {
    case direct, exception, statements, match, assertion, worked
    case shortAnswer = "short_answer"

    var label: String {
        switch self {
        case .direct: return "Direct"
        case .exception: return "Which is not"
        case .statements: return "Statements"
        case .match: return "Matching"
        case .assertion: return "Assertion and reason"
        case .worked: return "Work it out"
        case .shortAnswer: return "Flashcard"
        }
    }

    /// The format for a name from bank.tsv, or `.direct` for an unknown name.
    static func of(_ name: String) -> Format {
        return Format(rawValue: name.lowercased()) ?? .direct
    }
}

/// The subjects of the Programmer and ACP exams, with their names and exam shares.
enum Subjects {
    static let both = "both", programmer = "programmer", acp = "acp"

    private struct Subject {
        let code, label, name: String
        let share: Int
        let exam: String
    }

    private static let all: [Subject] = [
        Subject(code: "dbms", label: "DBMS", name: "Database management systems", share: 30, exam: both),
        Subject(code: "net", label: "Networks", name: "Data communication and networks", share: 30, exam: both),
        Subject(code: "sad", label: "System analysis", name: "System analysis and software engineering", share: 50, exam: both),
        Subject(code: "prog", label: "Programming", name: "Programming, Java and .NET", share: 50, exam: programmer),
        Subject(code: "spm", label: "Project mgmt.", name: "Software project management", share: 50, exam: acp),
        Subject(code: "reason", label: "Reasoning", name: "Reasoning and numerical ability", share: 15, exam: both),
        Subject(code: "gk", label: "GK", name: "General knowledge", share: 25, exam: both),
    ]

    /// Subject codes of an exam, in the order of the exam papers.
    static func codes(_ exam: String) -> [String] {
        return all.filter { exam == both || $0.exam == both || $0.exam == exam }.map { $0.code }
    }

    static func examShare(_ code: String) -> Int {
        return all.first { $0.code == code }?.share ?? 0
    }

    static func label(_ code: String) -> String {
        return all.first { $0.code == code }?.label ?? ""
    }

    static func name(_ code: String) -> String {
        return all.first { $0.code == code }?.name ?? ""
    }
}

/// One question or flashcard from the bank.
final class Question: Identifiable, Hashable {
    let id: String
    /// "practice", "past", "mock", "retired" or "cards".
    let group: String
    let paper: String
    let number: Int
    let subjectCode: String
    let topic: String
    let format: Format
    let level: Int
    let text: String
    let options: [String]
    let rightOptions: [Int]
    let back: String
    let explanation: String
    let note: String

    init(fields: [String], options: [String], rightOptions: [Int]) {
        id = fields[0]
        group = fields[1]
        paper = fields[2]
        number = Int(fields[3]) ?? 0
        subjectCode = fields[4]
        topic = fields[5]
        format = Format.of(fields[6])
        level = Int(fields[7]) ?? 1
        text = fields[8]
        self.options = options
        self.rightOptions = rightOptions
        back = fields[11]
        explanation = fields[12]
        note = fields[13]
    }

    var hasOptions: Bool { !options.isEmpty }
    var isPast: Bool { group == "past" }
    var isRetired: Bool { group == "retired" }
    /// A question of a mock paper, now or before it was replaced.
    var isMock: Bool { group == "mock" || isRetired }

    /// Whether an option counts as right; when no printed option is right, every choice counts.
    func accepts(_ option: Int) -> Bool {
        return rightOptions.isEmpty || rightOptions.contains(option)
    }

    /// "B", "A or C", or "none".
    var rightLetters: String {
        return rightOptions.isEmpty ? "none" : rightOptions.map { Question.letter($0) }.joined(separator: " or ")
    }

    /// Where the question comes from: "ACP 2024, Paper I, Q41", or "Practice question".
    var sourceLabel: String {
        return isPast || isMock ? back : "Practice question"
    }

    static func letter(_ option: Int) -> String {
        return String(UnicodeScalar(UInt8(65 + option)))
    }

    static func == (lhs: Question, rhs: Question) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// A timed test: its title, time limit and questions in paper order.
final class Paper: Identifiable {
    let id, title, exam: String
    let minutes, extraMinutes: Int
    let questions: [Question]

    init(id: String, title: String, exam: String, minutes: Int, extraMinutes: Int, questions: [Question]) {
        self.id = id
        self.title = title
        self.exam = exam
        self.minutes = minutes
        self.extraMinutes = extraMinutes
        self.questions = questions
    }

    func isFor(_ learnerExam: String) -> Bool {
        return learnerExam == Subjects.both || exam == Subjects.both || exam == learnerExam
    }

    /// A whole paper (a mock or a full past paper) has extra minutes for circle E.
    var isWhole: Bool { extraMinutes > 0 }
    var isMock: Bool { id.hasPrefix("mock_") }

    /// 1 to 15 for a mock paper, 0 for any other test.
    var mockNumber: Int {
        guard isMock, let last = id.split(separator: "_").last else { return 0 }
        return Int(last) ?? 0
    }

    /// Id of the other paper of the same mock.
    func mockPartnerId(_ learnerExam: String) -> String? {
        guard isMock else { return nil }
        let number = String(format: "%02d", mockNumber)
        if !id.hasPrefix("mock_p1_") {
            return "mock_p1_" + number
        }
        return "mock_" + (learnerExam == Subjects.programmer ? "prog" : "acp") + "_p2_" + number
    }

    /// "120 + 10 min" for a whole paper, "36 min" for a test of one subject.
    func timeText(_ unit: String = " min") -> String {
        return "\(minutes)" + (isWhole ? " + \(extraMinutes)" : "") + unit
    }
}

/// Reads bank.tsv and papers.tsv as written by tools/pack_bank.py.
enum BankParser {
    private static let listSeparator: Character = "\u{1f}"
    private static let packedTab: Character = "\u{1d}"

    static func rows(_ text: String, fieldCount: Int) -> [[String]] {
        var rows: [[String]] = []
        text.enumerateLines { line, _ in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            if fields.count == fieldCount {
                rows.append(fields.map { field in
                    String(field).replacingOccurrences(of: "\\n", with: "\n").replacingOccurrences(of: String(packedTab), with: "\t")
                })
            }
        }
        return rows
    }

    static func split(_ list: String) -> [String] {
        return list.isEmpty ? [] : list.split(separator: listSeparator, omittingEmptySubsequences: false).map(String.init)
    }

    static func questions(_ text: String) -> [Question] {
        return rows(text, fieldCount: 14).map { fields in
            Question(fields: fields, options: split(fields[9]), rightOptions: split(fields[10]).compactMap { Int($0) })
        }
    }

    static func papers(_ text: String, questions: [Question]) -> [Paper] {
        var byPaper: [String: [Question]] = [:]
        var byId: [String: Question] = [:]
        for question in questions {
            byId[question.id] = question
            if !question.paper.isEmpty && !question.isRetired {
                byPaper[question.paper, default: []].append(question)
            }
        }
        var papers: [Paper] = []
        for fields in rows(text, fieldCount: 6) {
            let members = fields[5].isEmpty ? (byPaper[fields[0]] ?? []) : split(fields[5]).compactMap { byId[$0] }
            if !members.isEmpty {
                papers.append(Paper(id: fields[0], title: fields[1], exam: fields[2], minutes: Int(fields[3]) ?? 0,
                                    extraMinutes: Int(fields[4]) ?? 0, questions: members))
            }
        }
        return papers
    }
}

/// The question bank: practice questions by subject and topic, flashcards and tests.
final class Bank {
    let all: [Question]
    let cards: [Question]
    private var byIdMap: [String: Question] = [:]
    private var topicOrder: [String: [String]] = [:]
    private var byTopicMap: [String: [String: [Question]]] = [:]
    private let paperList: [Paper]
    private var paperMap: [String: Paper] = [:]
    private var retiredByPaper: [String: [Question]] = [:]

    init(rows: [Question], papers: [Paper]) {
        var questions: [Question] = []
        var flashcards: [Question] = []
        for row in rows {
            byIdMap[row.id] = row
            if row.isRetired {
                retiredByPaper[row.paper, default: []].append(row)
            }
            if row.isMock {
                continue
            }
            if row.hasOptions {
                questions.append(row)
                if byTopicMap[row.subjectCode]?[row.topic] == nil {
                    topicOrder[row.subjectCode, default: []].append(row.topic)
                }
                byTopicMap[row.subjectCode, default: [:]][row.topic, default: []].append(row)
            } else {
                flashcards.append(row)
            }
        }
        all = questions
        cards = flashcards
        paperList = papers
        for paper in papers {
            paperMap[paper.id] = paper
        }
    }

    static let empty = Bank(rows: [], papers: [])

    func byId(_ id: String) -> Question? { byIdMap[id] }

    func subjects(_ exam: String) -> [String] {
        return Subjects.codes(exam).filter { byTopicMap[$0] != nil }
    }

    func topics(_ code: String) -> [String] { topicOrder[code] ?? [] }

    func bySubject(_ code: String) -> [Question] { byTopics(code, topics(code)) }

    func byTopic(_ code: String, _ topic: String) -> [Question] { byTopicMap[code]?[topic] ?? [] }

    func byTopics(_ code: String, _ topics: [String]) -> [Question] {
        var seen = Set<String>()
        var questions: [Question] = []
        for topic in topics {
            for question in byTopic(code, topic) where seen.insert(question.id).inserted {
                questions.append(question)
            }
        }
        return questions
    }

    func papers(_ exam: String) -> [Paper] { paperList.filter { $0.isFor(exam) } }

    func paper(_ id: String) -> Paper? { paperMap[id] }

    /// The questions of a test as they were when an attempt was made; see Bank.asTaken in the phone app.
    func asTaken(_ paperId: String, _ questionIds: [String]) -> [Question] {
        guard let paper = paperMap[paperId] else { return [] }
        var questions = paper.questions
        if questionIds.count == questions.count {
            for (place, id) in questionIds.enumerated() {
                if let answered = byIdMap[id] {
                    questions[place] = answered
                }
            }
            return questions
        }
        var restored = Set<Int>()
        for retired in retiredByPaper[paperId] ?? [] {
            let place = retired.number - 1
            if place >= 0 && place < questions.count && restored.insert(place).inserted {
                questions[place] = retired
            }
        }
        return questions
    }

    func mockPartner(_ paper: Paper, _ exam: String) -> Paper? {
        guard paper.isMock, paper.isFor(exam), let id = paper.mockPartnerId(exam), let partner = paperMap[id],
              partner.isFor(exam) else { return nil }
        return partner
    }
}

/// Notes chapters from notes/index.tsv.
final class NotesIndex {
    enum ReadState { case todo, mid, done }

    final class Chapter: Identifiable, Hashable {
        let subject, key, title, type, description: String
        let no: Int
        let topics: [String]

        init(subject: String, key: String, no: Int, title: String, type: String, topics: [String], description: String) {
            self.subject = subject
            self.key = key
            self.no = no
            self.title = title
            self.type = type
            self.topics = topics
            self.description = description
        }

        var id: String { key }
        var isQuick: Bool { type == "quick" }
        /// Path inside the notes folder, such as "dbms/06.html".
        var file: String { subject + "/" + (isQuick ? "quick" : String(format: "%02d", no)) + ".html" }
        /// "Chapter 6 · SQL", or the quick reference's own title.
        var label: String { isQuick ? title : "Chapter \(no) · \(title)" }

        static func == (lhs: Chapter, rhs: Chapter) -> Bool { lhs.key == rhs.key }
        func hash(into hasher: inout Hasher) { hasher.combine(key) }
    }

    private(set) var subjects: [String] = []
    private var bySubject: [String: [Chapter]] = [:]
    private var byKeyMap: [String: Chapter] = [:]

    init(text: String = "") {
        text.enumerateLines { line, _ in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count >= 5, let no = Int(fields[2]) else { return }
            let topicText = fields.count > 5 ? fields[5].precomposedStringWithCanonicalMapping : ""
            let topics = topicText.isEmpty ? [] : topicText.split(separator: ";", omittingEmptySubsequences: false).map(String.init)
            let chapter = Chapter(subject: fields[0], key: fields[1], no: no, title: fields[3], type: fields[4], topics: topics,
                                  description: fields.count > 6 ? fields[6] : "")
            if self.bySubject[chapter.subject] == nil {
                self.subjects.append(chapter.subject)
            }
            self.bySubject[chapter.subject, default: []].append(chapter)
            self.byKeyMap[chapter.key] = chapter
        }
    }

    func chapters(_ code: String) -> [Chapter] { bySubject[code] ?? [] }

    func byKey(_ key: String) -> Chapter? { byKeyMap[key] }

    /// The chapter after this one in the same subject; nil after the last.
    func next(_ chapter: Chapter) -> Chapter? {
        let list = chapters(chapter.subject)
        guard let at = list.firstIndex(of: chapter), at + 1 < list.count else { return nil }
        return list[at + 1]
    }

    func chapterFor(_ code: String, _ topic: String) -> Chapter? {
        return chapters(code).first { $0.topics.contains(topic) }
    }

    /// TODO before reading, MID while under 90% read, DONE from 90%.
    static func state(_ percentRead: Int?) -> ReadState {
        guard let read = percentRead, read > 0 else { return .todo }
        return read >= 90 ? .done : .mid
    }
}

/// Finds words in the notes; the chapters are read as plain text at the first search.
final class NotesSearch {
    struct Hit: Identifiable {
        let chapter: NotesIndex.Chapter
        let excerpt: String
        let count: Int
        var id: String { chapter.key }
    }

    private var texts: [(NotesIndex.Chapter, String, String)] = []

    init(index: NotesIndex, folder: URL) {
        for subject in index.subjects {
            for chapter in index.chapters(subject) {
                let html = (try? String(contentsOf: folder.appendingPathComponent(chapter.file), encoding: .utf8)) ?? ""
                let plain = NotesSearch.plainText(html)
                texts.append((chapter, plain, plain.lowercased()))
            }
        }
    }

    static func plainText(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<style[^>]*>[\\s\\S]*?</style>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "<svg[\\s\\S]*?</svg>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let entities = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&nbsp;": " "]
        for (entity, plain) in entities {
            text = text.replacingOccurrences(of: entity, with: plain)
        }
        return text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }

    func find(_ words: String) -> [Hit] {
        let wanted = words.lowercased()
        var hits: [Hit] = []
        for (chapter, text, lower) in texts {
            guard let first = lower.range(of: wanted) else { continue }
            var count = 0
            var from = lower.startIndex
            while let found = lower.range(of: wanted, range: from..<lower.endIndex) {
                count += 1
                from = found.upperBound
            }
            let start = lower.distance(from: lower.startIndex, to: first.lowerBound)
            let chars = Array(text)
            let low = max(0, start - 40), high = min(chars.count, start + wanted.count + 80)
            let excerpt = String(chars[low..<high]).trimmingCharacters(in: .whitespaces)
            hits.append(Hit(chapter: chapter, excerpt: "… " + excerpt + " …", count: count))
        }
        return hits
    }
}
