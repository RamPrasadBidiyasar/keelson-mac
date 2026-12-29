import Foundation

/// Checks of the data and logic against the shipped files and the phone app's rules. Run with `Keelson --selftest`;
/// prints one line per failed check and a total, and exits with 1 when anything failed.
enum SelfTest {
    private static var failures = 0
    private static var checks = 0

    private static func check(_ condition: Bool, _ what: String) {
        checks += 1
        if !condition {
            failures += 1
            print("FAIL: " + what)
        }
    }

    static func run(resources: URL) -> Int32 {
        let bankText = (try? String(contentsOf: resources.appendingPathComponent("bank.tsv"), encoding: .utf8)) ?? ""
        let paperText = (try? String(contentsOf: resources.appendingPathComponent("papers.tsv"), encoding: .utf8)) ?? ""
        let indexText = (try? String(contentsOf: resources.appendingPathComponent("notes/index.tsv"), encoding: .utf8)) ?? ""
        let rows = BankParser.questions(bankText)
        let bank = Bank(rows: rows, papers: BankParser.papers(paperText, questions: rows))
        let notes = NotesIndex(text: indexText)
        contentChecks(bankText, rows, bank, notes)
        dayChecks()
        ladderChecks()
        scoringChecks(bank)
        codecChecks(bank)
        planChecks()
        practiceChecks(bank)
        mockPlanChecks(bank)
        studyGuideChecks(bank, notes)
        print("\(checks - failures) of \(checks) checks passed")
        return failures == 0 ? 0 : 1
    }

    private static func contentChecks(_ text: String, _ rows: [Question], _ bank: Bank, _ notes: NotesIndex) {
        var lines = 0
        text.enumerateLines { _, _ in lines += 1 }
        let mocks = rows.filter { $0.group == "mock" }.count
        let retired = rows.filter { $0.isRetired }.count
        check(rows.count == lines, "every bank line is read (\(rows.count) of \(lines))")
        check(lines == bank.all.count + bank.cards.count + mocks + retired, "lines are questions, cards, mocks and retired")
        check(bank.all.count == 11082, "11,082 practice questions (got \(bank.all.count))")
        check(mocks == 4500, "4,500 mock questions (got \(mocks))")
        check(bank.papers(Subjects.both).count == 86, "86 tests for both exams (got \(bank.papers(Subjects.both).count))")
        check(bank.papers(Subjects.programmer).count == 51, "51 tests for Programmer")
        check(bank.papers(Subjects.acp).count == 50, "50 tests for ACP")
        for question in bank.all {
            check(Set(question.options).count == 4, question.id + " has 4 different options")
            check(!question.explanation.isEmpty, question.id + " has an explanation")
            check(question.isPast || question.rightOptions.count == 1, question.id + " has one right option")
        }
        for paper in bank.papers(Subjects.both) where paper.isMock {
            check(paper.questions.count == 100, paper.id + " has 100 questions")
            check(bank.mockPartner(paper, paper.id.contains("acp") ? Subjects.acp : Subjects.programmer) != nil, paper.id + " has a partner")
        }
        check(notes.subjects.count == 7, "notes of 7 subjects (got \(notes.subjects.count))")
        check(notes.byKey("dbms/06")?.title == "SQL", "chapter dbms/06 is SQL")
    }

    private static func dayChecks() {
        check(Day(year: 1970, month: 1, day: 1).epochDay == 0, "1 Jan 1970 is day 0")
        check(Day(year: 2028, month: 6, day: 30).epochDay == 21365, "30 Jun 2028 is day 21365")
        check(Day(epochDay: 21365) == Day(year: 2028, month: 6, day: 30), "day 21365 is 30 Jun 2028")
        check(Day(year: 2026, month: 12, day: 29).weekday == 2, "29 Dec 2026 is a Tuesday")
        check(Day(year: 2024, month: 2, day: 28).plus(1) == Day(year: 2024, month: 2, day: 29), "leap day follows 28 Feb 2024")
    }

    private static func ladderChecks() {
        let wrong = Ladder.next(nil, .again, 100)
        check(wrong.step == 0 && wrong.dueDay == 101, "a wrong answer comes back tomorrow")
        let known = Ladder.next(nil, .good, 100)
        check(known.step == 2 && known.dueDay == 107, "a new known card starts at 7 days")
        let up = Ladder.next(wrong, .good, 101)
        check(up.step == 1 && up.dueDay == 104, "knew it moves one rung up")
        let hard = Ladder.next(up, .hard, 104)
        check(hard.step == 1 && hard.dueDay == 107, "hard comes back in 3 days")
        let top = Ladder.next(Ladder.Card(step: 3, dueDay: 0, lapses: 0), .good, 0)
        check(top.isMastered && !top.isDue(Int64.max - 1), "the last rung makes a card known")
        check(Ladder.Card.decode("2|107|1")?.encode() == "2|107|1", "a card survives encoding")
    }

    private static func scoringChecks(_ bank: Bank) {
        guard let paper = bank.papers(Subjects.both).first(where: { $0.isMock }) else {
            check(false, "a mock paper exists")
            return
        }
        var answers = paper.questions.map { $0.rightOptions.first ?? 0 }
        answers[0] = (answers[0] + 1) % 4
        answers[1] = Scoring.blank
        answers[2] = Scoring.notAttempted
        let result = Scoring.score(paper.questions, answers)
        check(result.right == 97 && result.wrong == 1 && result.blank == 1 && result.notAttempted == 1, "outcomes are counted")
        check(Scoring.marksText(result.marks) == "96.33", "marks are 97 − ⅔ (got \(Scoring.marksText(result.marks)))")
        check(!result.isDisqualified, "one blank does not disqualify")
        check(Scoring.marksText(23) == "23", "whole marks have no decimals")
    }

    private static func codecChecks(_ bank: Bank) {
        let progress = Progress()
        let question = bank.all[0]
        progress.record(question, (question.rightOptions[0] + 1) % 4, 1_767_000_000_000, 30_000)
        progress.rate(bank.cards[0].id, .good, 1_767_000_000_000)
        let session = MockSession(paper: "mock_p1_01", count: 3, minutes: 120, mode: "omr")
        session.answers = [0, Scoring.blank, Scoring.notAttempted]
        session.marked = [false, true, false]
        session.questionIds = ["a", "b", "c"]
        progress.mocks["mock_p1_01"] = session
        progress.noteRead["dbms/06"] = 45
        progress.examDate = Day(year: 2028, month: 7, day: 2)
        progress.examDateSet = true
        let text = ProgressCodec.encode(progress)
        let again = ProgressCodec.decode(text)
        check(ProgressCodec.encode(again) == text, "progress survives saving and loading")
        check(again.revision[question.id]?.dueDay == progress.epochDay(1_767_000_000_000) + 1, "a wrong answer is in revision")
        check(again.today(1_767_000_000_000).done == 2, "an answer and a card count toward the goal")
        let old = MockSession.decode("mock_p1_01|omr|1|60000|1767000000000|0,-1,4|010|5,6,7|120")
        check(old != nil && old!.questionIds.isEmpty && old!.secs == [5, 6, 7], "a session saved before app 2.1 is read")
        check(old?.encode() == "mock_p1_01|omr|1|60000|1767000000000|0,-1,4|010|5,6,7|120", "an old session keeps its line")
        check(MockSession.decode("x|omr|1") == nil, "a broken session is skipped")
        let phone = ProgressCodec.decode("v\t1\t1\na\tq1\t3,2,1,1767000000000\ns\tlastNoteAt\t0.25\ns\tremindAt\t600, 540\n")
        check(phone.attempts["q1"]?.lastRight == true, "an attempt without the last field counts as right once right")
        check(phone.lastNoteAt == 0.25 && phone.remindAt == [540, 600], "settings are read and cleaned")
    }

    private static func planChecks() {
        let plan = Plan(exam: Plan.expectedExam)
        check(plan.phaseStart(4) == Plan.expectedExam, "phase 4 starts on the exam day")
        check(plan.phaseStart(3) == Day(year: 2028, month: 5, day: 31), "revision starts 30 days before")
        check(plan.phase(Day(year: 2026, month: 12, day: 29)) == 1, "today is in phase 1")
        check(plan.autoGoal(9000, Day(year: 2026, month: 12, day: 29)) == 30, "the automatic goal is at least 30")
        check(plan.autoGoal(30000, Day(year: 2028, month: 1, day: 1)) == 200, "the automatic goal rounds up to 10")
        check(plan.mockDate(1) == plan.phaseStart(2), "mock 1 is on the first day of phase 2")
    }

    private static func practiceChecks(_ bank: Bank) {
        let progress = Progress()
        let set = PracticeSet.build(bank.bySubject("dbms"), progress, size: 10, mode: .newFirst, now: nowMs())
        check(set.count == 10 && set.allSatisfy { $0.paper.isEmpty }, "a new set has 10 questions of no test not yet taken")
        let past = PracticeSet.build(bank.bySubject("dbms"), progress, size: 50, mode: .pastOnly, now: nowMs())
        check(!past.isEmpty && past.allSatisfy { $0.isPast }, "past papers mode has only past questions")
        check(PracticeSet.level(0.4) == 2 && PracticeSet.level(1) == 5, "levels are full 20% steps")
        let steps = StudyGuide.next(bank, progress, NotesIndex(), 3)
        check(steps.count == 3 && steps[0].state.share == 50, "the first step is a subject with 50 exam questions")
    }

    /// The exam is on 30 June 2028: mocks from 22 January to 22 May, revision from 31 May.
    private static func mockPlanChecks(_ bank: Bank) {
        let early = Day(year: 2026, month: 12, day: 29)
        func day(_ month: Int, _ day: Int) -> Day { Day(year: 2028, month: month, day: day) }
        func learner() -> Progress {
            let progress = Progress()
            progress.exam = Subjects.programmer
            progress.examDate = Plan.expectedExam
            return progress
        }
        func submit(_ progress: Progress, _ paper: String, _ on: Day) {
            let noon = Calendar.current.date(from: DateComponents(year: on.year, month: on.month, day: on.day, hour: 12))!
            let session = MockSession(paper: paper, count: 100, minutes: 120, mode: MockSession.modeApp)
            session.submitted = true
            session.submittedAt = Int64(noon.timeIntervalSince1970 * 1000)
            progress.mocks[paper] = session
        }
        func take(_ progress: Progress, _ number: Int, _ on: Day) {
            for paper in MockPlan(bank, progress, early).papers[number]! {
                submit(progress, paper.id, on)
            }
        }

        var progress = learner()
        for taken in 0..<Plan.mocks {
            let today = taken == 0 ? early : progress.plan.mockDate(taken)
            if taken > 0 {
                take(progress, taken, today)
            }
            let onTime = MockPlan(bank, progress, today)
            check((taken + 1...Plan.mocks).allSatisfy { onTime.date($0) == progress.plan.mockDate($0) },
                  "after \(taken) mocks on time the others keep their usual dates")
        }

        progress = learner()
        var plan = MockPlan(bank, progress, early)
        check(plan.nextNumber == 1 && plan.missedDate == nil, "mock 1 is next and not late")
        check(plan.date(1) == day(1, 22) && plan.date(2) == day(1, 30) && plan.date(15) == day(5, 22), "nothing taken keeps the usual dates")
        plan = MockPlan(bank, progress, day(2, 21))
        check(plan.date(1) == day(2, 21) && plan.missedDate == day(1, 22), "a missed mock is due today")
        check(plan.date(2) == day(2, 27) && plan.date(15) == day(5, 22), "the others close up after a missed mock")
        check(plan.dateLine(1) == "Due today, was planned for 22 January 2028", "a late mock says when it was planned")
        plan = MockPlan(bank, progress, day(6, 15))
        check(plan.date(2) == day(6, 16) && plan.date(9) == day(6, 23) && plan.date(10) == nil, "late mocks stop a week before the exam")
        check(MockPlan(bank, progress, day(7, 5)).date(1) == nil, "no mock is planned after the exam")

        for number in 1...5 {
            take(progress, number, Day(year: 2027, month: 10, day: number))
        }
        plan = MockPlan(bank, progress, Day(year: 2027, month: 11, day: 1))
        check(plan.nextNumber == 6 && plan.date(5) == nil, "mock 6 follows five taken early")
        check(plan.date(6) == day(1, 22) && plan.date(7) == day(2, 4) && plan.date(15) == day(5, 22), "early mocks give wider gaps")

        progress = learner()
        submit(progress, "prog_2024_p1", day(1, 10))
        check(MockPlan(bank, progress, day(1, 11)).date(1) == day(1, 22), "past papers do not move the dates")
        submit(progress, "mock_p1_01", day(1, 22))
        check(MockPlan(bank, progress, day(1, 22)).nextNumber == 1, "one paper does not finish a mock")
        submit(progress, "mock_prog_p2_01", day(1, 22))
        plan = MockPlan(bank, progress, day(1, 23))
        check(plan.nextNumber == 2 && plan.date(2) == day(1, 30), "mock 2 keeps its date after mock 1 on time")
        check(MockPlan(bank, progress, day(1, 30)).missedDate == nil && MockPlan(bank, progress, day(1, 31)).missedDate == day(1, 30),
              "a mock is late only after its day")
        progress.exam = Subjects.both
        check(MockPlan(bank, progress, day(1, 23)).nextNumber == 1, "with both exams a mock has three papers")
        progress.exam = Subjects.programmer
        for number in 2...15 {
            take(progress, number, day(5, number))
        }
        check(MockPlan(bank, progress, day(5, 23)).nextNumber == 0, "no mock is left when all are taken")
    }

    private static func studyGuideChecks(_ bank: Bank, _ notes: NotesIndex) {
        let progress = Progress()
        func first() -> StudyGuide.Step { StudyGuide.next(bank, progress, notes, 3)[0] }
        func answer(_ questions: [Question]) {
            for question in questions {
                progress.record(question, question.rightOptions.first ?? 0, nowMs(), 1000)
            }
        }
        check(first().isReading && first().chapter?.no == 1 && first().percentRead == 0, "a new learner reads a first chapter")
        progress.lastNote = "net/03"
        progress.noteRead["net/03"] = 60
        check(first().isReading && first().chapter?.key == "net/03" && first().percentRead == 60, "an unfinished chapter goes on")
        progress.noteRead["net/03"] = 90
        var step = first()
        check(!step.isReading && step.chapter?.key == "net/03" && step.answered == 0 && step.questions > 0, "its questions follow a read chapter")
        let pool = PracticeSet.available(bank.byTopics("net", step.topics), progress)
        answer(Array(pool.dropLast()))
        check(first().answered == step.questions - 1, "the chapter stays while a question is open")
        progress.lastSubject = "net"
        progress.lastTopic = step.topics[0]
        check(StudyGuide.resume(bank, progress, [first()]) == nil, "the practice row does not repeat the main step")
        answer(Array(pool.suffix(1)))
        step = first()
        check(step.isReading && step.chapter?.key == "net/04", "the next chapter follows the last question")
        let steps = StudyGuide.next(bank, progress, notes, 3)
        check(Set(steps.map { $0.subject }).count == 3, "the three steps are of three subjects")
        progress.lastSubject = "dbms"
        progress.lastTopic = bank.topics("dbms")[0]
        check(StudyGuide.resume(bank, progress, steps)?.subject == "dbms", "another practice is offered again")

        // Several GK chapters teach one topic: it is practised only after the last of them.
        let chapters = notes.chapters("gk").filter { !$0.isQuick && !$0.topics.isEmpty }
        if let chapter = chapters.first(where: { one in chapters.contains { $0.no > one.no && Set(one.topics).isSubset(of: $0.topics) } }) {
            progress.lastNote = chapter.key
            progress.noteRead[chapter.key] = 95
            check(first().isReading && first().chapter != chapter, "a shared topic waits for its last chapter")
        } else {
            check(false, "GK has a topic taught by several chapters")
        }
    }
}
