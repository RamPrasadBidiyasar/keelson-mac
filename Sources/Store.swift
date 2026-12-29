import Foundation

/// A calendar day without time or zone, counted like Java's LocalDate.toEpochDay.
struct Day: Comparable, Hashable {
    let year, month, day: Int

    static let monthsShort = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    static let monthsLong = ["January", "February", "March", "April", "May", "June", "July", "August", "September",
                             "October", "November", "December"]
    static let weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The day of an epoch day number (days since 1 January 1970).
    init(epochDay: Int64) {
        let z = epochDay + 719468
        let era = (z >= 0 ? z : z - 146096) / 146097
        let doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        self.init(year: Int(yoe + era * 400 + (m <= 2 ? 1 : 0)), month: Int(m), day: Int(d))
    }

    /// Today, or the day of a moment, in the Mac's time zone.
    init(date: Date = Date()) {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// Reads "2028-06-30".
    init?(iso: String) {
        let parts = iso.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    var epochDay: Int64 {
        let y = Int64(month <= 2 ? year - 1 : year)
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let m = Int64(month)
        let doy = (153 * (m > 2 ? m - 3 : m + 9) + 2) / 5 + Int64(day) - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

    func plus(_ days: Int) -> Day { Day(epochDay: epochDay + Int64(days)) }

    /// 1 for Monday to 7 for Sunday.
    var weekday: Int { Int(((epochDay % 7) + 7 + 3) % 7) + 1 }

    var iso: String { String(format: "%04d-%02d-%02d", year, month, day) }

    /// "30 Jun".
    var dayAndMonth: String { "\(day) \(Day.monthsShort[month - 1])" }

    /// "30 June 2028".
    var full: String { "\(day) \(Day.monthsLong[month - 1]) \(year)" }

    /// "Tuesday, 29 December".
    var weekdayDate: String { "\(Day.weekdays[weekday - 1]), \(day) \(Day.monthsLong[month - 1])" }

    var date: Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day)) ?? Date()
    }

    static func < (lhs: Day, rhs: Day) -> Bool { lhs.epochDay < rhs.epochDay }
}

/// Milliseconds since 1970, as the phone app stores times.
func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

/// One test attempt in progress or finished. Time counts only while the test is open.
final class MockSession {
    static let modeApp = "app", modeOmr = "omr"

    let paper: String
    let minutes: Int
    let mode: String
    var answers: [Int]
    var marked: [Bool]
    var secs: [Int]
    var submitted = false
    private var elapsedMs: Int64 = 0
    private var resumedAt: Int64 = 0
    private(set) var isRunning = false
    var submittedAt: Int64 = 0
    var questionIds: [String] = []

    init(paper: String, count: Int, minutes: Int, mode: String) {
        self.paper = paper
        self.minutes = minutes
        self.mode = mode
        answers = Array(repeating: Scoring.blank, count: count)
        marked = Array(repeating: false, count: count)
        secs = Array(repeating: 0, count: count)
    }

    func resume(_ now: Int64) {
        if !isRunning {
            resumedAt = now
            isRunning = true
        }
    }

    func pause(_ now: Int64) {
        if isRunning {
            elapsedMs += max(0, now - resumedAt)
            isRunning = false
        }
    }

    func elapsed(_ now: Int64) -> Int64 { elapsedMs + (isRunning ? max(0, now - resumedAt) : 0) }

    func remainingMs(_ now: Int64) -> Int64 { max(0, Int64(minutes) * 60_000 - elapsed(now)) }

    func remainingWithExtraMs(_ now: Int64, _ extraMinutes: Int) -> Int64 {
        max(0, Int64(minutes + extraMinutes) * 60_000 - elapsed(now))
    }

    var untouched: Bool { !answers.contains { $0 != Scoring.blank } && !marked.contains(true) }

    var answeredCount: Int { answers.filter { $0 != Scoring.blank }.count }

    /// paper|mode|submitted|elapsed|submittedAt|answers|marked|secs|minutes[|questionIds], as on the phone.
    func encode() -> String {
        let line = [paper, mode, submitted ? "1" : "0", String(elapsedMs), String(submittedAt),
                    answers.map(String.init).joined(separator: ","), marked.map { $0 ? "1" : "0" }.joined(),
                    secs.map(String.init).joined(separator: ","), String(minutes)].joined(separator: "|")
        return questionIds.isEmpty ? line : line + "|" + questionIds.joined(separator: ",")
    }

    static func decode(_ text: String) -> MockSession? {
        let parts = text.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 9 || parts.count == 10, let minutes = Int(parts[8]), let elapsed = Int64(parts[3]),
              let submittedAt = Int64(parts[4]) else { return nil }
        let answers = parts[5].split(separator: ",", omittingEmptySubsequences: false).map { Int($0) }
        guard !answers.contains(where: { $0 == nil }) else { return nil }
        let session = MockSession(paper: parts[0], count: answers.count, minutes: minutes, mode: parts[1])
        session.submitted = parts[2] == "1"
        session.elapsedMs = elapsed
        session.submittedAt = submittedAt
        session.answers = answers.map { $0! }
        for (index, mark) in parts[6].enumerated() where index < answers.count {
            session.marked[index] = mark == "1"
        }
        for (index, value) in parts[7].split(separator: ",").enumerated() where index < answers.count {
            guard let seconds = Int(value) else { return nil }
            session.secs[index] = seconds
        }
        if parts.count == 10 && !parts[9].isEmpty {
            session.questionIds = parts[9].split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        }
        return session
    }
}

/// Everything the app remembers about the learner; the same records as the phone's progress file.
final class Progress {
    static let xpRight = 10, xpWrong = 2
    static let maxSpentMs: Int64 = 120_000
    static let maxReminders = 4
    static let defaultReminders = [10 * 60 + 30, 13 * 60, 16 * 60, 19 * 60 + 30]

    final class Attempt {
        var tries = 0, right = 0, last = -1
        var at: Int64 = 0
        var lastRight = false
    }

    final class DayRecord {
        var done = 0, right = 0, xp = 0, secs = 0, newCards = 0, goal = 0
        var minutes: Int { secs / 60 }
        /// Practice answers only; revision ratings add to done but not to XP or right.
        var answered: Int { right + (xp - right * Progress.xpRight) / Progress.xpWrong }
    }

    var attempts: [String: Attempt] = [:]
    var revision: [String: Ladder.Card] = [:]
    var days: [Int64: DayRecord] = [:]
    var mocks: [String: MockSession] = [:]
    var noteRead: [String: Int] = [:]
    var examDate = Plan.expectedExam
    var exam = Subjects.both
    var examDateSet = false
    var goal = Plan.goalDefault
    var goalCustom = false
    var remind = true
    var remindAt = Progress.defaultReminders
    var lastSubject = "", lastTopic = "", lastNote = ""
    var lastNoteAt: Double = 0
    var lastWasNote = false
    var theme = "system"
    var colours = "teal"
    var themeAsked = false
    var guidesSeen: [String] = []
    var noteSize = 1
    var mockMode = MockSession.modeOmr

    static func cleanTimes(_ times: [Int]) -> [Int] {
        let sorted = Array(Set(times.map { max(0, min(24 * 60 - 1, $0)) })).sorted()
        return sorted.isEmpty ? defaultReminders : Array(sorted.prefix(maxReminders))
    }

    func epochDay(_ now: Int64) -> Int64 {
        return Day(date: Date(timeIntervalSince1970: Double(now) / 1000)).epochDay
    }

    func dayAt(_ epochDay: Int64) -> DayRecord {
        if let day = days[epochDay] {
            return day
        }
        let day = DayRecord()
        days[epochDay] = day
        return day
    }

    func today(_ now: Int64) -> DayRecord { dayAt(epochDay(now)) }

    /// Records a practice answer: attempt, today's totals and XP; a wrong answer goes into revision.
    func record(_ question: Question, _ chosen: Int, _ now: Int64, _ spentMs: Int64) {
        let right = question.accepts(chosen)
        let attempt = attempts[question.id] ?? Attempt()
        attempts[question.id] = attempt
        attempt.tries += 1
        if right {
            attempt.right += 1
        }
        attempt.last = chosen
        attempt.lastRight = right
        attempt.at = now
        let day = today(now)
        countDone(day)
        if right {
            day.right += 1
        }
        day.xp += right ? Progress.xpRight : Progress.xpWrong
        day.secs += Int(max(0, min(Progress.maxSpentMs, spentMs)) / 1000)
        if !right {
            addToRevision(question.id, now)
        } else if let card = revision[question.id] {
            revision[question.id] = Ladder.next(card, .good, epochDay(now))
        }
    }

    /// Counts a submitted test's answers as practice; blank and circle E are not attempts.
    func recordMock(_ questions: [Question], _ session: MockSession, _ now: Int64) {
        for index in 0..<min(questions.count, session.answers.count) {
            let answer = session.answers[index]
            if answer == Scoring.blank || answer == Scoring.notAttempted {
                continue
            }
            record(questions[index], answer, now, Int64(session.secs[index]) * 1000)
        }
    }

    func addToRevision(_ id: String, _ now: Int64) {
        revision[id] = Ladder.next(revision[id], .again, epochDay(now))
    }

    /// A flashcard was rated; it counts toward today's goal.
    func rate(_ id: String, _ rating: Rating, _ now: Int64) {
        if revision[id] == nil {
            today(now).newCards += 1
        }
        revision[id] = Ladder.next(revision[id], rating, epochDay(now))
        countDone(today(now))
    }

    private func countDone(_ day: DayRecord) {
        if day.goal == 0 || day.done < day.goal {
            day.goal = Plan.clampGoal(goal)
        }
        day.done += 1
    }

    func goalMet(_ epochDay: Int64) -> Bool {
        guard let day = days[epochDay] else { return false }
        var target = Plan.clampGoal(goal)
        if day.goal > 0 {
            target = min(target, day.goal)
        }
        return day.done >= target
    }

    /// Ids of revision cards due today, most overdue first.
    func dueRevision(_ now: Int64) -> [String] {
        let today = epochDay(now)
        return revision.filter { $0.value.isDue(today) }
            .sorted { $0.value.dueDay != $1.value.dueDay ? $0.value.dueDay < $1.value.dueDay : $0.key < $1.key }
            .map { $0.key }
    }

    func streak(_ today: Int64) -> Int {
        let met = Set(days.keys.filter { goalMet($0) })
        return Streak.count(met, today)
    }

    func streakIfTodayMet(_ today: Int64) -> Int {
        return (goalMet(today - 1) ? streak(today - 1) : 0) + 1
    }

    var totalXp: Int { days.values.reduce(0) { $0 + $1.xp } }

    /// Submitted tests, oldest first.
    var submittedMocks: [MockSession] {
        return mocks.values.filter { $0.submitted }.sorted { $0.submittedAt < $1.submittedAt }
    }

    var mocksDone: Int { submittedMocks.count }

    var plan: Plan { Plan(exam: examDate) }
}

/// The progress file's line format, one record per line: kind TAB key TAB value, as on the phone.
enum ProgressCodec {
    static func encode(_ progress: Progress) -> String {
        var lines = ["v\t1\t1"]
        func line(_ kind: String, _ key: String, _ value: String) {
            let clean: (String) -> String = { text in
                text.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ")
                    .replacingOccurrences(of: "\r", with: " ")
            }
            lines.append(kind + "\t" + clean(key) + "\t" + clean(value))
        }
        for (id, attempt) in progress.attempts.sorted(by: { $0.key < $1.key }) {
            line("a", id, "\(attempt.tries),\(attempt.right),\(attempt.last),\(attempt.at),\(attempt.lastRight ? 1 : 0)")
        }
        for (id, card) in progress.revision.sorted(by: { $0.key < $1.key }) {
            line("r", id, card.encode())
        }
        for (day, record) in progress.days.sorted(by: { $0.key < $1.key }) {
            line("d", String(day), "\(record.done),\(record.right),\(record.xp),\(record.secs),\(record.newCards),\(record.goal)")
        }
        for (paper, session) in progress.mocks.sorted(by: { $0.key < $1.key }) {
            line("m", paper, session.encode())
        }
        for (key, read) in progress.noteRead.sorted(by: { $0.key < $1.key }) {
            line("p", key, String(read))
        }
        line("s", "goal", String(progress.goal))
        line("s", "goalCustom", progress.goalCustom ? "1" : "0")
        line("s", "remind", progress.remind ? "1" : "0")
        line("s", "remindAt", progress.remindAt.map(String.init).joined(separator: ","))
        line("s", "lastSubject", progress.lastSubject)
        line("s", "lastTopic", progress.lastTopic)
        line("s", "lastNote", progress.lastNote)
        line("s", "lastNoteAt", String(progress.lastNoteAt))
        line("s", "lastWasNote", progress.lastWasNote ? "1" : "0")
        line("s", "theme", progress.theme)
        line("s", "colours", progress.colours)
        line("s", "themeAsked", progress.themeAsked ? "1" : "0")
        line("s", "noteSize", String(progress.noteSize))
        line("s", "mockMode", progress.mockMode)
        line("s", "examDate", progress.examDate.iso)
        line("s", "exam", progress.exam)
        line("s", "examDateSet", progress.examDateSet ? "1" : "0")
        line("s", "guidesSeen", progress.guidesSeen.joined(separator: ","))
        return lines.joined(separator: "\n") + "\n"
    }

    static func decode(_ text: String) -> Progress {
        let progress = Progress()
        text.enumerateLines { line, _ in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            if fields.count == 3 {
                read(progress, fields[0], fields[1], fields[2])
            }
        }
        return progress
    }

    private static func read(_ progress: Progress, _ kind: String, _ key: String, _ value: String) {
        let numbers = value.split(separator: ",", omittingEmptySubsequences: false).map { Int64($0) }
        switch kind {
        case "a":
            guard numbers.count >= 4, let tries = numbers[0], let right = numbers[1], let last = numbers[2],
                  let at = numbers[3] else { return }
            let attempt = Progress.Attempt()
            attempt.tries = Int(tries)
            attempt.right = Int(right)
            attempt.last = Int(last)
            attempt.at = at
            attempt.lastRight = numbers.count > 4 ? numbers[4] == 1 : right > 0
            progress.attempts[key] = attempt
        case "r":
            if let card = Ladder.Card.decode(value) {
                progress.revision[key] = card
            }
        case "d":
            guard let day = Int64(key), numbers.count >= 4, !numbers.contains(where: { $0 == nil }) else { return }
            let record = Progress.DayRecord()
            record.done = Int(numbers[0]!)
            record.right = Int(numbers[1]!)
            record.xp = Int(numbers[2]!)
            record.secs = Int(numbers[3]!)
            if numbers.count > 4 { record.newCards = Int(numbers[4]!) }
            if numbers.count > 5 { record.goal = Int(numbers[5]!) }
            progress.days[day] = record
        case "m":
            if let session = MockSession.decode(value) {
                progress.mocks[key] = session
            }
        case "p":
            if let read = Int(value) {
                progress.noteRead[key] = read
            }
        case "s":
            setting(progress, key, value)
        default:
            break
        }
    }

    private static func setting(_ progress: Progress, _ key: String, _ value: String) {
        switch key {
        case "goal": progress.goal = Int(value) ?? progress.goal
        case "goalCustom": progress.goalCustom = value == "1"
        case "remind": progress.remind = value == "1"
        case "remindAt":
            progress.remindAt = Progress.cleanTimes(value.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) })
        case "lastSubject": progress.lastSubject = value
        case "lastTopic": progress.lastTopic = value
        case "lastNote": progress.lastNote = value
        case "lastNoteAt": progress.lastNoteAt = max(0, min(1, Double(value) ?? 0))
        case "lastWasNote": progress.lastWasNote = value == "1"
        case "theme": progress.theme = value
        case "colours": progress.colours = value
        case "themeAsked": progress.themeAsked = value == "1"
        case "noteSize": progress.noteSize = max(0, min(2, Int(value) ?? 1))
        case "mockMode": progress.mockMode = value
        case "examDate": progress.examDate = Day(iso: value) ?? progress.examDate
        case "exam": progress.exam = value
        case "examDateSet": progress.examDateSet = value == "1"
        case "guidesSeen": progress.guidesSeen = value.split(separator: ",").map(String.init)
        default: break
        }
    }
}

/// Reads and writes ~/Library/Application Support/Keelson/progress.txt. A file that cannot be read is moved aside, so
/// that the next save cannot overwrite it; when even that fails, saving is blocked.
final class ProgressStore {
    let folder: URL
    private var file: URL { folder.appendingPathComponent("progress.txt") }
    private(set) var saveBlocked = false
    private(set) var problem: String?

    init(folder: URL) {
        self.folder = folder
    }

    static var standardFolder: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return support.appendingPathComponent("Keelson", isDirectory: true)
    }

    func load() -> Progress {
        guard FileManager.default.fileExists(atPath: file.path) else {
            return Progress()
        }
        do {
            let data = try Data(contentsOf: file)
            guard let text = String(data: data, encoding: .utf8) else {
                throw CocoaError(.fileReadInapplicableStringEncoding)
            }
            return ProgressCodec.decode(text)
        } catch {
            let aside = folder.appendingPathComponent("progress.unreadable-\(nowMs())")
            if (try? FileManager.default.moveItem(at: file, to: aside)) == nil {
                saveBlocked = true
            }
            problem = "The progress file could not be read: " + error.localizedDescription
            return Progress()
        }
    }

    /// Writes the progress to a temporary file, then moves it over the real one.
    func save(_ progress: Progress) {
        guard !saveBlocked else { return }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(ProgressCodec.encode(progress).utf8).write(to: file, options: .atomic)
        } catch {
            problem = "Progress could not be saved: " + error.localizedDescription
        }
    }
}
