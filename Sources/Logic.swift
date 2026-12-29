import Foundation

/// RPSC marking as printed on the 2024 papers: +1 right, −⅓ wrong or blank, 0 for circle E.
enum Scoring {
    static let blank = -1
    static let notAttempted = 4
    static let circles = 5
    private static let blankLimit = 0.1

    enum Outcome { case right, wrong, notAttempted, blank }

    static func outcome(_ question: Question, _ answer: Int) -> Outcome {
        if answer == blank { return .blank }
        if answer == notAttempted { return .notAttempted }
        return question.accepts(answer) ? .right : .wrong
    }

    class Tally {
        var right = 0, wrong = 0, notAttempted = 0, blank = 0

        func add(_ outcome: Outcome) {
            switch outcome {
            case .right: right += 1
            case .wrong: wrong += 1
            case .notAttempted: notAttempted += 1
            case .blank: blank += 1
            }
        }

        var questions: Int { right + wrong + notAttempted + blank }
        var marks: Double { Double(right * 3 - wrong - blank) / 3 }
        var percent: Double { questions == 0 ? 0 : 100 * marks / Double(questions) }
    }

    final class Result: Tally {
        var perSubject: [(String, Tally)] = []
        var perTopic: [(String, Tally)] = []
        var isDisqualified: Bool { Double(blank) > blankLimit * Double(questions) }
    }

    static func score(_ questions: [Question], _ answers: [Int]) -> Result {
        let result = Result()
        var subjects: [String: Tally] = [:], topics: [String: Tally] = [:]
        for (index, question) in questions.enumerated() where index < answers.count {
            let outcome = self.outcome(question, answers[index])
            result.add(outcome)
            if subjects[question.subjectCode] == nil {
                subjects[question.subjectCode] = Tally()
                result.perSubject.append((question.subjectCode, subjects[question.subjectCode]!))
            }
            subjects[question.subjectCode]!.add(outcome)
            if topics[question.topic] == nil {
                topics[question.topic] = Tally()
                result.perTopic.append((question.topic, topics[question.topic]!))
            }
            topics[question.topic]!.add(outcome)
        }
        return result
    }

    /// "23" or "18.67".
    static func marksText(_ marks: Double) -> String {
        return marks == marks.rounded() ? String(Int(marks)) : String(format: "%.2f", marks)
    }
}

/// How well a flashcard was remembered.
enum Rating { case again, hard, good, easy }

/// The revision ladder: a mistake comes back after 1, 3, 7 and 21 days, then it is known.
enum Ladder {
    static let days = [1, 3, 7, 21]
    static let mastered = days.count
    static let hardDays = 3
    private static let knownNewStep = 2

    struct Card {
        var step = 0
        var dueDay: Int64 = 0
        var lapses = 0

        var isMastered: Bool { step >= Ladder.mastered }
        func isDue(_ today: Int64) -> Bool { !isMastered && dueDay <= today }
        func encode() -> String { "\(step)|\(dueDay)|\(lapses)" }

        static func decode(_ text: String) -> Card? {
            let parts = text.split(separator: "|", omittingEmptySubsequences: false)
            guard parts.count == 3, let step = Int(parts[0]), let due = Int64(parts[1]), let lapses = Int(parts[2]) else { return nil }
            return Card(step: step, dueDay: due, lapses: lapses)
        }
    }

    static func next(_ previous: Card?, _ rating: Rating, _ today: Int64) -> Card {
        var card = Card()
        if let previous = previous {
            card.step = previous.step
            card.lapses = previous.lapses
        }
        switch rating {
        case .again:
            if previous != nil { card.lapses += 1 }
            card.step = 0
        case .hard:
            card.step = max(1, min(card.step, mastered - 1))
            card.dueDay = today + Int64(hardDays)
            return card
        default:
            card.step = previous == nil ? knownNewStep : min(mastered, card.step + 1)
        }
        card.dueDay = card.isMastered ? Int64.max : today + Int64(days[card.step])
        return card
    }

    /// Days until the card returns with this rating; 0 means known.
    static func gapDays(_ previous: Card?, _ rating: Rating) -> Int {
        let card = next(previous, rating, 0)
        return card.isMastered ? 0 : Int(card.dueDay)
    }
}

enum Streak {
    /// Days in a row with the goal met, counting back from today (or from yesterday while today is not met yet).
    static func count(_ activeDays: Set<Int64>, _ today: Int64) -> Int {
        var day = activeDays.contains(today) ? today : today - 1
        var count = 0
        while activeDays.contains(day) {
            count += 1
            day -= 1
        }
        return count
    }
}

enum Stats {
    /// "78%", or "—" when nothing has been attempted.
    static func accuracy(_ right: Int, _ total: Int) -> String {
        return total <= 0 ? "—" : "\(Int((Double(right) * 100 / Double(total)).rounded()))%"
    }

    /// Accuracy 0...1, or -1 without attempts.
    static func ratio(_ right: Int, _ total: Int) -> Double {
        return total <= 0 ? -1 : Double(right) / Double(total)
    }

    /// (right, tries) over all attempts at these questions.
    static func attempts(_ questions: [Question], _ progress: Progress) -> (right: Int, tries: Int) {
        var right = 0, tries = 0
        for question in questions {
            if let attempt = progress.attempts[question.id] {
                right += attempt.right
                tries += attempt.tries
            }
        }
        return (right, tries)
    }

    static func solved(_ questions: [Question], _ progress: Progress) -> Int {
        return questions.filter { progress.attempts[$0.id] != nil }.count
    }
}

/// Picks the questions for one practice set.
enum PracticeSet {
    static let size = 10, timedSize = 20, timedSecondsPerQuestion = 72
    static let weakAccuracy = 0.6, weakMinTries = 3
    private static let hard = 3

    enum Mode: String { case newFirst, wrongOnly, pastOnly, hardOnly, mixed }

    /// Questions that can come up in practice: those of tests not yet taken stay hidden.
    static func available(_ pool: [Question], _ progress: Progress) -> [Question] {
        return pool.filter { question in
            if question.paper.isEmpty { return true }
            let full = question.paper.split(separator: ".").first.map(String.init) ?? question.paper
            return progress.mocks[question.paper]?.submitted == true || progress.mocks[full]?.submitted == true
        }
    }

    static func build(_ pool: [Question], _ progress: Progress, size: Int, mode: Mode, now: Int64) -> [Question] {
        var questions = (mode == .pastOnly ? pool : available(pool, progress)).shuffled()
        switch mode {
        case .wrongOnly:
            let today = progress.epochDay(now)
            questions = questions.filter { progress.revision[$0.id]?.isDue(today) == true }
                .sorted { progress.revision[$0.id]!.dueDay < progress.revision[$1.id]!.dueDay }
        case .pastOnly:
            questions = newFirst(questions.filter { $0.isPast }, progress)
        case .hardOnly:
            questions = newFirst(questions.filter { $0.level == hard }, progress)
        case .newFirst:
            questions = newFirst(questions, progress)
        case .mixed:
            break
        }
        return Array(questions.prefix(size))
    }

    /// Unseen first in the given order, then seen ones from the lowest accuracy up; stable.
    private static func newFirst(_ questions: [Question], _ progress: Progress) -> [Question] {
        func rank(_ question: Question) -> Double {
            guard let attempt = progress.attempts[question.id], attempt.tries > 0 else { return -1 }
            return Double(attempt.right) / Double(attempt.tries)
        }
        return questions.enumerated().sorted { first, second in
            let a = rank(first.element), b = rank(second.element)
            return a != b ? a < b : first.offset < second.offset
        }.map { $0.element }
    }

    /// Share of the practisable questions answered right at least once.
    static func mastery(_ pool: [Question], _ progress: Progress) -> Double {
        let open = available(pool, progress)
        guard !open.isEmpty else { return 0 }
        let known = open.filter { (progress.attempts[$0.id]?.right ?? 0) > 0 }.count
        return Double(known) / Double(open.count)
    }

    /// Level 0...5, one per full 20%.
    static func level(_ mastery: Double) -> Int {
        return max(0, min(5, Int((mastery * 5 + 1e-6).rounded(.down))))
    }
}

/// The preparation plan counted back from the exam date: three phases and the automatic daily goal.
struct Plan {
    static let expectedExam = Day(year: 2028, month: 6, day: 30)
    static let goalMin = 10, goalMax = 300, goalDefault = 30
    static let phaseDays = [390, 130, 30]
    static let mocks = 15
    private static let phaseNames = ["1 · Subjects", "2 · Mocks + weak", "3 · Revision"]
    private static let autoGoalMin = 30

    let exam: Day

    func daysLeft(_ today: Day) -> Int { max(0, Int(exam.epochDay - today.epochDay)) }

    /// First day of phase 1...3, or 4 for the exam day.
    func phaseStart(_ phase: Int) -> Day {
        var days = 0
        for index in max(0, phase - 1)..<Plan.phaseDays.count {
            days += Plan.phaseDays[index]
        }
        return exam.plus(-days)
    }

    func phase(_ today: Day) -> Int {
        if today < phaseStart(2) { return 1 }
        return today < phaseStart(3) ? 2 : 3
    }

    func phaseFraction(_ today: Day) -> Double {
        let current = phase(today)
        let passed = Double(today.epochDay - phaseStart(current).epochDay + 1)
        return max(0, min(1, passed / Double(Plan.phaseDays[current - 1])))
    }

    /// Name over dates, such as "2 · Mocks + weak" and "23 Jan – 30 May".
    func phaseLabel(_ phase: Int) -> (String, String) {
        let lastDay = phaseStart(phase + 1).plus(-1)
        let dates = phase == 1 ? "until \(lastDay.dayAndMonth) \(lastDay.year)" : "\(phaseStart(phase).dayAndMonth) – \(lastDay.dayAndMonth)"
        return (Plan.phaseNames[phase - 1], dates)
    }

    /// The usual day of a mock; `MockPlan` moves it after a missed or an early mock.
    func mockDate(_ number: Int) -> Day {
        return phaseStart(2).plus((number - 1) * Plan.phaseDays[1] / Plan.mocks)
    }

    func autoGoal(_ questions: Int, _ today: Day) -> Int {
        let activeDays = max(1, daysLeft(today) - Plan.phaseDays[2])
        let perDay = Int((Double(questions) / Double(activeDays) / 10).rounded(.up)) * 10
        return Plan.clampGoal(max(Plan.autoGoalMin, perDay))
    }

    /// Sets the goal to the automatic one, unless the learner chose one.
    static func syncAutoGoal(_ progress: Progress, _ questions: [Question]) {
        if !progress.goalCustom && !questions.isEmpty {
            let left = questions.count - Stats.solved(questions, progress)
            progress.goal = progress.plan.autoGoal(left, Day())
        }
    }

    static func clampGoal(_ goal: Int) -> Int { max(goalMin, min(goalMax, goal)) }
}

/// The days of the mocks still to be taken, worked out again from what was taken so far (same rules as the phone).
///
/// While the learner is on schedule, to within a day, every mock keeps its usual date of `Plan`. Otherwise the mocks left
/// are spread evenly up to the last mock day. A missed mock is due today and the others close up;
/// a mock taken early gives the others wider gaps. Two mocks never share a day: when the time is too short they run into
/// the revision phase, up to `freeDays` before the exam, and those that still do not fit get no date. Nothing is saved.
struct MockPlan {
    /// Days before the exam that are kept free of mocks.
    static let freeDays = 7

    /// Papers of the chosen exam by mock number, in their usual order.
    let papers: [Int: [Paper]]
    /// The first mock not finished yet, 0 when all are finished.
    private(set) var nextNumber = 0
    /// The day on which the next mock should have been taken; nil when it is not late.
    private(set) var missedDate: Day?
    private var dates: [Int: Day] = [:]
    private let plan: Plan
    private let today: Day

    init(_ bank: Bank, _ progress: Progress, _ today: Day) {
        papers = Dictionary(grouping: bank.papers(progress.exam).filter { $0.isMock }, by: { $0.mockNumber })
        plan = progress.plan
        self.today = today
        var left: [Int] = []
        var lastTaken: Day?
        for number in papers.keys.sorted() {
            let sessions = papers[number]!.map { progress.mocks[$0.id] }
            if sessions.contains(where: { $0?.submitted != true }) {
                left.append(number)
                continue
            }
            let finishedAt = sessions.compactMap { $0?.submittedAt }.max() ?? 0
            let taken = Day(epochDay: progress.epochDay(finishedAt))
            lastTaken = max(lastTaken ?? taken, taken)
        }
        if let first = left.first {
            nextNumber = first
            spread(left, lastTaken)
        }
    }

    private mutating func spread(_ left: [Int], _ lastTaken: Day?) {
        let lastMockDay = plan.mockDate(Plan.mocks)
        var first = plan.phaseStart(2)
        if let lastTaken = lastTaken {
            let gap = max(1, Int(lastMockDay.epochDay - lastTaken.epochDay) / left.count)
            first = max(first, lastTaken.plus(gap))
        }
        let usual = plan.mockDate(left[0])
        if abs(first.epochDay - usual.epochDay) <= 1 && !(usual < today) {
            for number in left {
                dates[number] = plan.mockDate(number)
            }
            return
        }
        if first < today {
            missedDate = first
            first = today
        }
        let gaps = left.count - 1
        let days = max(gaps, Int(lastMockDay.epochDay - first.epochDay))
        let lastAllowed = plan.exam.plus(-MockPlan.freeDays)
        for (index, number) in left.enumerated() {
            let date = index == 0 ? first : first.plus(index * days / gaps)
            if !(date > lastAllowed) {
                dates[number] = date
            }
        }
    }

    /// The day planned for a mock, today for a missed one; nil when it is finished or no longer fits before the exam.
    func date(_ number: Int) -> Day? { dates[number] }

    func isDue(_ number: Int) -> Bool { dates[number] == today }

    /// "Planned for 4 January 2027 (moved from 9 December 2026)", "Due today, was planned for 3 December 2026".
    func dateLine(_ number: Int) -> String {
        guard let date = dates[number] else { return "No free day left before the exam" }
        if number == nextNumber, let missed = missedDate {
            return "Due today, was planned for " + missed.full
        }
        let usual = plan.mockDate(number)
        return (date == today ? "Due today" : "Planned for " + date.full) + (date == usual ? "" : " (moved from \(usual.full))")
    }
}

/// Today's flashcards: those due, then up to 15 new ones a day.
enum RevisionDeck {
    static let dailyNew = 15

    static func today(_ bank: Bank, _ progress: Progress, _ now: Int64) -> [Question] {
        var deck = progress.dueRevision(now).compactMap { bank.byId($0) }.filter { $0.format == .shortAnswer }
        var allowance = max(0, dailyNew - progress.today(now).newCards)
        for card in bank.cards where allowance > 0 && progress.revision[card.id] == nil {
            deck.append(card)
            allowance -= 1
        }
        return deck
    }

    static func extraNew(_ bank: Bank, _ progress: Progress, _ count: Int) -> [Question] {
        return Array(bank.cards.filter { progress.revision[$0.id] == nil }.prefix(count))
    }

    static func wrongMcqsDue(_ bank: Bank, _ progress: Progress, _ now: Int64) -> Int {
        let today = progress.epochDay(now)
        return progress.revision.filter { entry in
            entry.value.isDue(today) && bank.byId(entry.key)?.hasOptions == true
        }.count
    }
}

/// Where each subject stands and what to study next (same rules as the phone).
///
/// First comes the chapter the learner is in, as "continue watching" does: read it to the end, then answer each of its
/// questions once, then go on to the next chapter of that subject. A topic that several chapters teach is practised after
/// the last of them. The other subjects follow by priority.
enum StudyGuide {
    static let weakMinTries = 10
    static let weakBelow = 0.6

    struct SubjectState {
        let code: String
        let mcqs, seen, right, tries, chapters, chaptersRead, share: Int

        var seenPercent: Int { mcqs == 0 ? 0 : Int((Double(seen) * 100 / Double(mcqs)).rounded(.down)) }
        var accuracy: String { Stats.accuracy(right, tries) }

        var priority: Double {
            let left = mcqs == 0 ? 0 : 1 - Double(seen) / Double(mcqs)
            let acc = tries == 0 ? 1 : Double(right) / Double(tries)
            let weak = tries >= StudyGuide.weakMinTries && acc < StudyGuide.weakBelow ? StudyGuide.weakBelow - acc : 0
            return Double(max(1, share)) * (left + weak)
        }
    }

    /// A suggested next step: read `chapter`, or practise `topics`.
    struct Step {
        let state: SubjectState
        /// The chapter to read or whose questions to answer; nil for a topic that belongs to no chapter step.
        let chapter: NotesIndex.Chapter?
        /// Topics to practise, empty for a chapter to read.
        let topics: [String]
        /// Practisable questions of the topics (for a chapter to read, those that follow it) and those answered once.
        let questions, answered: Int
        /// Percent of the chapter read, 0 without a chapter.
        let percentRead: Int

        var subject: String { state.code }
        var isReading: Bool { topics.isEmpty }
        var fraction: Double { isReading ? Double(percentRead) / 100 : Double(answered) / Double(max(1, questions)) }
    }

    /// The practice opened last that still has questions not yet answered; an empty topic means the whole subject.
    struct Resume {
        let subject, topic: String
        let left: Int
    }

    static func state(_ bank: Bank, _ progress: Progress, _ notes: NotesIndex, _ code: String) -> SubjectState {
        let questions = PracticeSet.available(bank.bySubject(code), progress)
        var seen = 0, right = 0, tries = 0
        for question in questions {
            guard let attempt = progress.attempts[question.id] else { continue }
            seen += 1
            right += attempt.right
            tries += attempt.tries
        }
        let reading = readingChapters(notes, code)
        let read = reading.filter { NotesIndex.state(progress.noteRead[$0.key]) == .done }.count
        return SubjectState(code: code, mcqs: questions.count, seen: seen, right: right, tries: tries,
                            chapters: reading.count, chaptersRead: read, share: Subjects.examShare(code))
    }

    /// Every subject with questions, biggest exam share first.
    static func subjects(_ bank: Bank, _ progress: Progress, _ notes: NotesIndex) -> [SubjectState] {
        let board = Subjects.codes(progress.exam)
        return board.map { state(bank, progress, notes, $0) }.filter { $0.mcqs > 0 }.sorted { a, b in
            a.share != b.share ? a.share > b.share : board.firstIndex(of: a.code)! < board.firstIndex(of: b.code)!
        }
    }

    /// One step for each subject: the one that goes on from the chapter opened last, then the highest priority first.
    static func next(_ bank: Bank, _ progress: Progress, _ notes: NotesIndex, _ count: Int) -> [Step] {
        let ranked = subjects(bank, progress, notes).filter { $0.priority > 0 || $0.chaptersRead < $0.chapters }
            .enumerated().sorted { $0.element.priority != $1.element.priority ? $0.element.priority > $1.element.priority : $0.offset < $1.offset }
            .map { $0.element }
        let current = currentStep(bank, progress, notes)
        var steps = current.map { [$0] } ?? []
        for subject in ranked where steps.count < count && subject.code != current?.subject {
            if let step = chapterStep(bank, progress, notes, subject, nil) ?? topicStep(bank, progress, subject) {
                steps.append(step)
            }
        }
        return steps
    }

    /// The step that goes on from the chapter opened last; nil when there is none or its subject has no chapter left.
    private static func currentStep(_ bank: Bank, _ progress: Progress, _ notes: NotesIndex) -> Step? {
        guard let last = notes.byKey(progress.lastNote), Subjects.codes(progress.exam).contains(last.subject) else { return nil }
        let subject = state(bank, progress, notes, last.subject)
        if !last.isQuick && NotesIndex.state(progress.noteRead[last.key]) != .done {
            return readingStep(bank, progress, notes, subject, last)
        }
        return chapterStep(bank, progress, notes, subject, last)
    }

    /// The first chapter not yet read, or read but with questions never answered. The search begins at the chapter opened
    /// last, if given, and goes round to chapter 1. Chapters without a bank topic (introductions) are skipped.
    private static func chapterStep(_ bank: Bank, _ progress: Progress, _ notes: NotesIndex, _ subject: SubjectState,
                                    _ last: NotesIndex.Chapter?) -> Step? {
        let chapters = readingChapters(notes, subject.code)
        let start = last.flatMap { chapters.firstIndex(of: $0) } ?? 0
        for chapter in chapters[start...] + chapters[..<start] where !chapter.topics.isEmpty {
            if NotesIndex.state(progress.noteRead[chapter.key]) != .done {
                return readingStep(bank, progress, notes, subject, chapter)
            }
            let topics = topicsToPractise(chapters, chapter)
            let count = counts(bank, progress, subject.code, topics)
            if count.answered < count.all {
                return Step(state: subject, chapter: chapter, topics: topics, questions: count.all, answered: count.answered, percentRead: 100)
            }
        }
        return nil
    }

    private static func readingStep(_ bank: Bank, _ progress: Progress, _ notes: NotesIndex, _ subject: SubjectState,
                                    _ chapter: NotesIndex.Chapter) -> Step {
        let count = counts(bank, progress, subject.code, topicsToPractise(readingChapters(notes, subject.code), chapter))
        return Step(state: subject, chapter: chapter, topics: [], questions: count.all, answered: count.answered,
                    percentRead: progress.noteRead[chapter.key] ?? 0)
    }

    /// The topics of a chapter that no later chapter teaches too, so that they are practised once all of it is read.
    private static func topicsToPractise(_ chapters: [NotesIndex.Chapter], _ chapter: NotesIndex.Chapter) -> [String] {
        let later = Set(chapters.filter { $0.no > chapter.no }.flatMap { $0.topics })
        return chapter.topics.filter { !later.contains($0) }
    }

    /// Practisable questions of some topics, and those answered at least once.
    private static func counts(_ bank: Bank, _ progress: Progress, _ subject: String, _ topics: [String]) -> (answered: Int, all: Int) {
        let questions = PracticeSet.available(bank.byTopics(subject, topics), progress)
        return (Stats.solved(questions, progress), questions.count)
    }

    /// A topic already started (the one practised last, else the one closest to done), else the one with the fewest
    /// questions answered, then the lowest accuracy.
    private static func topicStep(_ bank: Bank, _ progress: Progress, _ subject: SubjectState) -> Step? {
        var best: String?, started: String?
        var bestSeen = 2.0, bestAcc = 2.0, startedSeen = 0.0
        for topic in bank.topics(subject.code) {
            let questions = PracticeSet.available(bank.byTopic(subject.code, topic), progress)
            if questions.isEmpty { continue }
            let seen = Stats.solved(questions, progress)
            let totals = Stats.attempts(questions, progress)
            let fraction = Double(seen) / Double(questions.count)
            let acc = totals.tries == 0 ? 1 : Double(totals.right) / Double(totals.tries)
            let current = subject.code == progress.lastSubject && topic == progress.lastTopic
            if seen > 0 && seen < questions.count && (current ? 2 : fraction) > startedSeen {
                started = topic
                startedSeen = current ? 2 : fraction
            }
            if fraction < bestSeen || (fraction == bestSeen && acc < bestAcc) {
                best = topic
                bestSeen = fraction
                bestAcc = acc
            }
        }
        guard let topic = started ?? best else { return nil }
        let count = counts(bank, progress, subject.code, [topic])
        return Step(state: subject, chapter: nil, topics: [topic], questions: count.all, answered: count.answered, percentRead: 0)
    }

    /// The practice opened last; nil when all its questions were answered or a shown step already covers it.
    static func resume(_ bank: Bank, _ progress: Progress, _ shown: [Step]) -> Resume? {
        let subject = progress.lastSubject, topic = progress.lastTopic
        guard Subjects.codes(progress.exam).contains(subject),
              !shown.contains(where: { $0.subject == subject && !$0.isReading && (topic.isEmpty || $0.topics.contains(topic)) }) else { return nil }
        let count = counts(bank, progress, subject, topic.isEmpty ? bank.topics(subject) : [topic])
        return count.answered == count.all ? nil : Resume(subject: subject, topic: topic, left: count.all - count.answered)
    }

    private static func readingChapters(_ notes: NotesIndex, _ code: String) -> [NotesIndex.Chapter] {
        return notes.chapters(code).filter { !$0.isQuick }
    }
}

/// Home's weak topic and syllabus coverage.
enum Weakest {
    /// The topic with the lowest accuracy among those with enough answers.
    static func topic(_ bank: Bank, _ progress: Progress, _ minAttempts: Int)
        -> (subject: String, topic: String, accuracy: String, count: Int)? {
        var best: (String, String, String, Int)?
        var bestAcc = 2.0
        for code in Subjects.codes(progress.exam) {
            for topic in bank.topics(code) {
                let questions = bank.byTopic(code, topic)
                let totals = Stats.attempts(questions, progress)
                if totals.tries < minAttempts { continue }
                let acc = Double(totals.right) / Double(totals.tries)
                if acc < bestAcc {
                    bestAcc = acc
                    best = (code, topic, Stats.accuracy(totals.right, totals.tries), PracticeSet.available(questions, progress).count)
                }
            }
        }
        return best.map { (subject: $0.0, topic: $0.1, accuracy: $0.2, count: $0.3) }
    }

    /// Percent of the exam's questions answered at least once.
    static func coverage(_ bank: Bank, _ progress: Progress) -> Int {
        var seen = 0, total = 0
        for code in Subjects.codes(progress.exam) {
            for question in bank.bySubject(code) {
                total += 1
                if progress.attempts[question.id] != nil { seen += 1 }
            }
        }
        return total == 0 ? 0 : seen * 100 / total
    }
}

/// Numbers behind a test's result: hurried answers, time and weak spots for each part.
final class MockInsights {
    let questions: [Question]
    let session: MockSession
    let result: Scoring.Result
    let partsAreTopics: Bool
    let parts: [(String, Scoring.Tally)]

    init(_ questions: [Question], _ session: MockSession) {
        self.questions = questions
        self.session = session
        result = Scoring.score(questions, session.answers)
        partsAreTopics = result.perSubject.count == 1
        parts = partsAreTopics ? result.perTopic : result.perSubject
    }

    private func part(_ question: Question) -> String { partsAreTopics ? question.topic : question.subjectCode }

    func tally(_ part: String) -> Scoring.Tally? { parts.first { $0.0 == part }?.1 }

    func hurriedAnswers(_ underSeconds: Int) -> (hurried: Int, wrong: Int) {
        var hurried = 0, wrong = 0
        for (index, question) in questions.enumerated() {
            let outcome = Scoring.outcome(question, session.answers[index])
            if (outcome == .right || outcome == .wrong) && session.secs[index] < underSeconds {
                hurried += 1
                if outcome == .wrong { wrong += 1 }
            }
        }
        return (hurried, wrong)
    }

    func secondsByPart() -> [String: Int] {
        var seconds: [String: Int] = [:]
        for (index, question) in questions.enumerated() {
            seconds[part(question), default: 0] += session.secs[index]
        }
        return seconds
    }

    func slowestPart() -> String? {
        var slowest: String?
        var most = 0.0
        let seconds = secondsByPart()
        for (name, tally) in parts {
            let perQuestion = Double(seconds[name] ?? 0) / Double(tally.questions)
            if perQuestion > most {
                most = perQuestion
                slowest = name
            }
        }
        return slowest
    }

    func weakestParts(_ count: Int) -> [String] {
        return parts.filter { $0.1.right < $0.1.questions }.enumerated()
            .sorted { $0.element.1.percent != $1.element.1.percent ? $0.element.1.percent < $1.element.1.percent : $0.offset < $1.offset }
            .prefix(count).map { $0.element.0 }
    }

    func byFormat() -> [(Format, Int, Int)] {
        var order: [Format] = []
        var counts: [Format: (Int, Int)] = [:]
        for (index, question) in questions.enumerated() {
            let outcome = Scoring.outcome(question, session.answers[index])
            guard outcome == .right || outcome == .wrong else { continue }
            if counts[question.format] == nil { order.append(question.format) }
            let before = counts[question.format] ?? (0, 0)
            counts[question.format] = (before.0 + (outcome == .right ? 1 : 0), before.1 + 1)
        }
        return order.map { ($0, counts[$0]!.0, counts[$0]!.1) }
    }
}

/// Numbers behind the Progress page.
enum ProgressStats {
    enum Cell { case none, some, met, future }
    private static let steps = [100, 250, 500, 1000, 2000, 3000, 4000, 5000, 6000]

    static func longestStreak(_ progress: Progress) -> Int {
        var best = 0, run = 0
        var previous = Int64.min
        for day in progress.days.keys.sorted() {
            if !progress.goalMet(day) {
                run = 0
                continue
            }
            run = previous != Int64.min && day == previous + 1 ? run + 1 : 1
            previous = day
            best = max(best, run)
        }
        return best
    }

    /// 70% syllabus done weighted by accuracy, 30% the last tests.
    static func readiness(_ coverage: Double, _ accuracy: Double?, _ testPercent: Double?) -> Int {
        let known = accuracy.map { coverage * $0 } ?? 0
        let tests = testPercent.map { max(0, $0) / 100 } ?? 0
        return Int((100 * (0.7 * known + 0.3 * tests)).rounded())
    }

    static func nextMilestone(_ done: Int, _ total: Int) -> Int {
        return steps.first { $0 > done && $0 < total } ?? total
    }

    static func xpByDay(_ progress: Progress, _ today: Int64, _ count: Int) -> [Int] {
        return (0..<count).map { progress.days[today - Int64(count - 1 - $0)]?.xp ?? 0 }
    }

    static func xpByWeek(_ progress: Progress, _ today: Int64, _ count: Int) -> [Int] {
        let days = xpByDay(progress, today, count * 7)
        return (0..<count).map { week in days[(week * 7)..<(week * 7 + 7)].reduce(0, +) }
    }

    /// The Monday that starts the five-week calendar ending this week.
    static func calendarStart(_ today: Int64) -> Int64 {
        let day = Day(epochDay: today)
        return today - Int64(day.weekday - 1) - 28
    }

    static func calendar(_ progress: Progress, _ today: Int64) -> [Cell] {
        let start = calendarStart(today)
        return (0..<35).map { offset in
            let day = start + Int64(offset)
            if day > today { return .future }
            guard let record = progress.days[day], record.done > 0 else { return .none }
            return progress.goalMet(day) ? .met : .some
        }
    }
}

/// The progress report: a readable summary, then the raw progress file (same as the phone's report).
enum Report {
    static let rawMark = "=== RAW DATA (progress file, for analysis) ==="

    private static func stamp(_ ms: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    static func fileName(_ now: Int64) -> String {
        return "Keelson-report-" + Day(date: Date(timeIntervalSince1970: Double(now) / 1000)).iso + ".txt"
    }

    /// (answered at least once, all answers, right answers, last answer right).
    static func totals(_ questions: [Question], _ progress: Progress) -> (Int, Int, Int, Int) {
        var totals = (0, 0, 0, 0)
        for question in questions {
            guard let attempt = progress.attempts[question.id] else { continue }
            totals.0 += 1
            totals.1 += attempt.tries
            totals.2 += attempt.right
            if attempt.lastRight { totals.3 += 1 }
        }
        return totals
    }

    static func build(_ bank: Bank, _ progress: Progress, _ notes: NotesIndex, _ now: Int64) -> String {
        let today = Day(date: Date(timeIntervalSince1970: Double(now) / 1000))
        var text = "Keelson: progress report\n"
        text += "Made: \(stamp(now)) on the Mac · exam: \(progress.examDate.iso)\(progress.examDateSet ? "" : " (expected)")"
        text += " · preparing for: \(progress.exam) · days to exam: \(progress.plan.daysLeft(today))"
        text += " · bank: \(bank.all.count) questions, \(bank.papers(progress.exam).count) tests\n\n"
        text += summary(bank, progress, notes, today.epochDay, now)
        text += days(progress)
        text += subjects(bank, progress)
        text += topics(bank, progress)
        text += formats(bank, progress)
        text += mocks(bank, progress, now)
        text += weakTopics(bank, progress)
        text += missed(bank, progress)
        text += notesRead(progress, notes)
        return text + "\n" + rawMark + "\n" + ProgressCodec.encode(progress)
    }

    private static func summary(_ bank: Bank, _ progress: Progress, _ notes: NotesIndex, _ today: Int64, _ now: Int64) -> String {
        let questions = bank.all
        let totals = self.totals(questions, progress)
        var always = 0, mixed = 0, never = 0
        for question in questions {
            guard let attempt = progress.attempts[question.id] else { continue }
            if attempt.right == attempt.tries { always += 1 } else if attempt.right == 0 { never += 1 } else { mixed += 1 }
        }
        var secs = 0, practised = 0, met = 0
        for (day, record) in progress.days {
            secs += record.secs
            if record.done > 0 { practised += 1 }
            if progress.goalMet(day) { met += 1 }
        }
        var rungs = Array(repeating: 0, count: Ladder.mastered + 1)
        for card in progress.revision.values {
            rungs[min(Ladder.mastered, max(0, card.step))] += 1
        }
        var done = 0, started = 0, total = 0
        for code in notes.subjects {
            for chapter in notes.chapters(code) {
                total += 1
                switch NotesIndex.state(progress.noteRead[chapter.key]) {
                case .done: done += 1
                case .mid: started += 1
                case .todo: break
                }
            }
        }
        var text = "== SUMMARY ==\n"
        text += "MCQs answered at least once: \(totals.0) of \(questions.count) (\(Stats.accuracy(totals.0, questions.count)) of the bank)\n"
        text += "All answers: \(totals.1) · right: \(totals.2) · accuracy over all answers: \(Stats.accuracy(totals.2, totals.1))\n"
        text += "Last answer right: \(totals.3) of \(totals.0) (\(Stats.accuracy(totals.3, totals.0)))\n"
        text += "Always right: \(always) · right some times: \(mixed) · never right yet: \(never)\n"
        text += "Days practised: \(practised) · days goal met: \(met) · time: \(secs / 3600) h \(secs / 60 % 60) min"
        text += " · per practised day: \(practised == 0 ? 0 : secs / 60 / practised) min\n"
        text += "Streak now: \(progress.streak(today)) · longest: \(ProgressStats.longestStreak(progress)) · daily goal: "
        text += "\(Plan.clampGoal(progress.goal))\(progress.goalCustom ? " (set by hand)" : " (automatic)") · XP: \(progress.totalXp)\n"
        text += "Revision cards: \(progress.revision.count) · due today: \(progress.dueRevision(now).count)"
        text += " · by rung (1d/3d/7d/21d/mastered): " + rungs.map(String.init).joined(separator: "/") + "\n"
        text += "Tests submitted: \(progress.mocksDone) of \(bank.papers(progress.exam).count)\n"
        text += "Notes chapters: read \(done) · started \(started) · of \(total)\n"
        text += "Settings: look \(progress.theme) / \(progress.colours) · mock mode \(progress.mockMode)"
        text += " · reminders \(progress.remind ? "on" : "off")\n\n"
        return text
    }

    private static func days(_ progress: Progress) -> String {
        var text = "== DAY BY DAY ==\ndate | done | answered | right | accuracy | minutes | goal | goal met\n"
        for (day, record) in progress.days.sorted(by: { $0.key < $1.key }) {
            if record.done == 0 && record.secs == 0 { continue }
            let answered = record.answered
            text += "\(Day(epochDay: day).iso) | \(record.done) | \(answered) | \(record.right) | \(Stats.accuracy(record.right, answered))"
            text += " | \(record.minutes) | \(record.goal == 0 ? "-" : String(record.goal)) | \(progress.goalMet(day) ? "yes" : "no")\n"
        }
        return text + "\n"
    }

    private static func subjects(_ bank: Bank, _ progress: Progress) -> String {
        var text = "== SUBJECTS ==\nsubject | exam Qs | bank MCQs | answered | coverage | answers | accuracy | last answer right\n"
        for code in Subjects.codes(progress.exam) {
            let questions = bank.bySubject(code)
            let t = totals(questions, progress)
            text += "\(Subjects.name(code)) (\(code)) | \(Subjects.examShare(code)) | \(questions.count) | \(t.0) | "
            text += "\(Stats.accuracy(t.0, questions.count)) | \(t.1) | \(Stats.accuracy(t.2, t.1)) | \(Stats.accuracy(t.3, t.0))\n"
        }
        return text + "\n"
    }

    private static func topics(_ bank: Bank, _ progress: Progress) -> String {
        var text = "== TOPICS ==\ntopic | bank MCQs | answered | answers | accuracy\n"
        for code in Subjects.codes(progress.exam) {
            text += "-- \(Subjects.name(code))\n"
            for topic in bank.topics(code) {
                let questions = bank.byTopic(code, topic)
                let t = totals(questions, progress)
                text += "\(topic) | \(questions.count) | \(t.0) | \(t.1) | \(Stats.accuracy(t.2, t.1))\n"
            }
        }
        return text + "\n"
    }

    private static func formats(_ bank: Bank, _ progress: Progress) -> String {
        var text = "== QUESTION FORMATS ==\nformat | bank MCQs | answered | answers | accuracy\n"
        for format in Format.allCases {
            let questions = bank.all.filter { $0.format == format }
            if questions.isEmpty { continue }
            let t = totals(questions, progress)
            text += "\(format.rawValue) | \(questions.count) | \(t.0) | \(t.1) | \(Stats.accuracy(t.2, t.1))\n"
        }
        return text + "\n"
    }

    private static func mocks(_ bank: Bank, _ progress: Progress, _ now: Int64) -> String {
        var text = "== TESTS ==\n"
        var any = false
        for (_, session) in progress.mocks.sorted(by: { $0.key < $1.key }) {
            let questions = bank.asTaken(session.paper, session.questionIds)
            guard let paper = bank.paper(session.paper), questions.count == session.answers.count else { continue }
            any = true
            let insights = MockInsights(questions, session)
            let result = insights.result
            text += paper.title + (session.submitted ? ", submitted \(stamp(session.submittedAt))" : ", not submitted")
            text += " · mode \(session.mode) · time \(session.elapsed(now) / 60_000) min\n"
            text += "  marks \(Scoring.marksText(result.marks)) / \(result.questions) · right \(result.right) · wrong \(result.wrong)"
            text += " · not attempted \(result.notAttempted) · blank \(result.blank)\n  by part (right/questions):"
            for (name, tally) in insights.parts {
                text += " \(name) \(tally.right)/\(tally.questions);"
            }
            text += "\n  by format (right/answered):"
            for (format, right, answered) in insights.byFormat() {
                text += " \(format.label) \(right)/\(answered);"
            }
            text += "\n"
        }
        if !any { text += "No test started yet.\n" }
        return text + "\n"
    }

    private static func weakTopics(_ bank: Bank, _ progress: Progress) -> String {
        var rows: [(String, String, String, Int, Double)] = []
        for code in Subjects.codes(progress.exam) {
            for topic in bank.topics(code) {
                let totals = Stats.attempts(bank.byTopic(code, topic), progress)
                if totals.tries < 5 { continue }
                rows.append((Subjects.name(code), topic, Stats.accuracy(totals.right, totals.tries), totals.tries,
                             Double(totals.right) / Double(totals.tries)))
            }
        }
        let sorted = rows.enumerated().sorted { $0.element.4 != $1.element.4 ? $0.element.4 < $1.element.4 : $0.offset < $1.offset }
        var text = "== WEAKEST TOPICS (5+ answers) ==\nsubject | topic | accuracy | answers\n"
        for row in sorted.prefix(20).map({ $0.element }) {
            text += "\(row.0) | \(row.1) | \(row.2) | \(row.3)\n"
        }
        if sorted.isEmpty { text += "Not enough answers yet.\n" }
        return text + "\n"
    }

    private static func missed(_ bank: Bank, _ progress: Progress) -> String {
        let wrong = bank.all.filter { progress.attempts[$0.id].map { !$0.lastRight } ?? false }.sorted { x, y in
            let a = progress.attempts[x.id]!, b = progress.attempts[y.id]!
            let missedX = a.tries - a.right, missedY = b.tries - b.right
            return missedX != missedY ? missedX > missedY : x.id < y.id
        }
        var text = "== QUESTIONS STILL WRONG (last answer wrong), most missed first: \(wrong.count) ==\n"
        text += "id | subject | topic | tries/right | your answer → right answer | question\n"
        for question in wrong.prefix(60) {
            let attempt = progress.attempts[question.id]!
            let one = question.text.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "|", with: "/")
                .trimmingCharacters(in: .whitespaces)
            let short = one.count <= 90 ? one : String(one.prefix(90)) + "…"
            let letter = attempt.last == Scoring.blank ? "-" : Question.letter(attempt.last)
            text += "\(question.id) | \(question.subjectCode) | \(question.topic) | \(attempt.tries)/\(attempt.right) | "
            text += "\(letter) → \(question.rightLetters) | \(short)\n"
        }
        return text + "\n"
    }

    private static func notesRead(_ progress: Progress, _ notes: NotesIndex) -> String {
        var text = "== NOTES READ ==\n"
        if progress.noteRead.isEmpty { text += "No notes opened yet.\n" }
        for key in progress.noteRead.keys.sorted() {
            text += "\(key) | \(notes.byKey(key)?.title ?? "") | \(progress.noteRead[key]!)%\n"
        }
        return text
    }
}
