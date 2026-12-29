import SwiftUI

/// Today: countdown and phases, then today's goal, what to study next and today's plan, in that order.
struct HomePage: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette

    var body: some View {
        let _ = state.version
        let progress = state.progress
        let bank = state.bank
        let _ = Plan.syncAutoGoal(progress, bank.all)
        let today = Day()
        Page {
            hero(progress, bank, today)
            HStack(alignment: .top, spacing: 16) {
                NextStepCard().frame(maxWidth: .infinity)
                planCard(progress, bank, today).frame(width: 360)
            }
            subjectGrid(progress, bank)
        }
        .navigationTitle("Today")
        .navigationSubtitle(today.weekdayDate)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening"
    }

    /// The day at a glance: the countdown, the plan's phases, today's goal ring and the figures that matter.
    private func hero(_ progress: Progress, _ bank: Bank, _ today: Day) -> some View {
        let plan = progress.plan
        let left = plan.daysLeft(today)
        let goal = Plan.clampGoal(progress.goal)
        let day = progress.days[today.epochDay] ?? Progress.DayRecord()
        let need = goal - day.done
        let current = plan.phase(today)
        let fraction = plan.phaseFraction(today)
        let streak = progress.streak(today.epochDay)
        return HStack(alignment: .center, spacing: 28) {
            VStack(alignment: .leading, spacing: 4) {
                Text(greeting).font(.system(size: 13, weight: .medium)).foregroundColor(palette.brand)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(left > 0 ? "\(left)" : "0").font(Numeral.big(52)).foregroundColor(palette.ink)
                    Text(left > 0 ? "days to the exam" : today > plan.exam ? "the exam is over" : "exam day, good luck")
                        .font(.system(size: 17, weight: .semibold)).foregroundColor(palette.ink2)
                }
                Text(plan.exam.full + (progress.examDateSet ? "" : " · expected date, change it in Settings"))
                    .font(.system(size: 12)).foregroundColor(palette.muted)
                HStack(alignment: .top, spacing: 10) {
                    ForEach(1...3, id: \.self) { phase in
                        let label = plan.phaseLabel(phase)
                        VStack(alignment: .leading, spacing: 5) {
                            Bar(fraction: phase < current ? 1 : phase == current ? max(0.03, fraction) : 0,
                                color: phase == current ? palette.brand : palette.softBar, track: palette.lineSoft, height: 5)
                            Text(label.0).font(.system(size: 11, weight: phase == current ? .semibold : .regular))
                                .foregroundColor(phase == current ? palette.ink : palette.ink2)
                            Text(label.1).font(.system(size: 10)).foregroundColor(palette.muted)
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.top, 14)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Divider().frame(height: 120)
            HStack(spacing: 18) {
                Ring(fraction: Double(day.done) / Double(max(1, goal)), color: palette.brand, track: palette.lineSoft, lineWidth: 10, size: 112) {
                    VStack(spacing: 0) {
                        Text("\(day.done)").font(Numeral.big(30)).foregroundColor(palette.ink)
                        Text("of \(goal) today").font(.system(size: 10)).foregroundColor(palette.muted)
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    heroStat("flame.fill", palette.saffron, daysText(streak), "streak")
                    heroStat("bolt.fill", palette.brand, "\(day.xp) XP", day.answered == 0 ? "no answers yet today" : "today · \(Stats.accuracy(day.right, day.answered)) right")
                    heroStat("checkmark.seal.fill", palette.correct, "\(Weakest.coverage(bank, progress))%", "syllabus covered")
                    heroStat("doc.text.fill", palette.ink2, "\(progress.mocksDone) / \(bank.papers(progress.exam).count)", "tests taken")
                }
            }
            .help(need > 0 ? "\(need) more questions today bring your streak to \(daysText(progress.streakIfTodayMet(today.epochDay)))" : "Goal met")
        }
        .padding(22)
        .raised(radius: 16, fill: palette.dark ? palette.card : palette.card)
    }

    private func heroStat(_ symbol: String, _ color: Color, _ value: String, _ label: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 12)).foregroundColor(color).frame(width: 16)
            Text(value).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundColor(palette.ink).monospacedDigit()
            Text(label).font(.system(size: 11)).foregroundColor(palette.muted)
        }
    }

    /// Every subject as a small tile: its icon and colour, how much is done, and a click to open it.
    private func subjectGrid(_ progress: Progress, _ bank: Bank) -> some View {
        let codes = bank.subjects(progress.exam)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Your subjects")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12)], spacing: 12) {
                ForEach(codes, id: \.self) { code in
                    SubjectTile(code: code)
                }
            }
        }
        .padding(.top, 4)
    }

    private func planCard(_ progress: Progress, _ bank: Bank, _ today: Day) -> some View {
        let now = nowMs()
        let cards = RevisionDeck.today(bank, progress, now).count + RevisionDeck.wrongMcqsDue(bank, progress, now)
        let weak = Weakest.topic(bank, progress, 5)
        let next = nextTest(bank, progress, today)
        return Card {
            Text("Today's plan").font(.system(size: 13, weight: .semibold)).foregroundColor(palette.ink).padding(.bottom, 6)
            if cards > 0 {
                TaskRow(symbol: "arrow.counterclockwise", tileBg: palette.saffronBg, tileFg: palette.saffronIcon,
                        title: "\(cards) cards and questions to revise",
                        sub: "Past mistakes and flashcards · ~\(max(1, Int((Double(cards) * 0.4).rounded()))) min", pill: "first") {
                    state.go(.revision)
                }
            } else {
                TaskRow(symbol: "arrow.counterclockwise", tileBg: palette.saffronBg, tileFg: palette.saffronIcon,
                        title: "Nothing to revise today", sub: "Wrong answers come back here the next day")
            }
            if let weak = weak {
                TaskRow(symbol: "exclamationmark.triangle", tileBg: palette.wrongBg, tileFg: palette.wrong,
                        title: "Weak topic: " + weak.topic,
                        sub: "\(Subjects.label(weak.subject)) · \(weak.accuracy) right · \(weak.count) questions") {
                    state.practise(PracticeRequest(subject: weak.subject, topic: weak.topic))
                }
            } else {
                TaskRow(symbol: "exclamationmark.triangle", tileBg: palette.wrongBg, tileFg: palette.wrong,
                        title: "Weak topic", sub: "Shown here once you have done 5 questions of a topic") {
                    state.go(.subjects)
                }
            }
            if let next = next {
                TaskRow(symbol: "clock", tileBg: palette.brandSoft, tileFg: palette.brand, title: "Test: " + next.title,
                        sub: "\(next.questions.count)\(next.isMock ? " new questions · " : " real questions · ")\(next.timeText())",
                        pill: next.isMock ? "due" : nil) {
                    state.testsPaper = next.id
                    state.go(.tests)
                }
            }
            TaskRow(symbol: "chart.bar", tileBg: palette.correctBg, tileFg: palette.correct,
                    title: "How every subject is going", sub: "What is done, and where you are weak") {
                state.go(.progress)
            }
        }
    }

    /// The next mock once its planned day has come, otherwise the first other test not yet taken.
    private func nextTest(_ bank: Bank, _ progress: Progress, _ today: Day) -> Paper? {
        let mocks = MockPlan(bank, progress, today)
        let isMockDue = mocks.isDue(mocks.nextNumber)
        return bank.papers(progress.exam).first { paper in
            progress.mocks[paper.id]?.submitted != true && (isMockDue ? paper.mockNumber == mocks.nextNumber : !paper.isMock)
        }
    }
}

/// "Up next": where to go on (the chapter opened last, its questions or the next chapter) as the main button, two other
/// subjects as rows, and the practice opened last unless one of those covers it.
struct NextStepCard: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette

    var body: some View {
        let _ = state.version
        let progress = state.progress
        let steps = StudyGuide.next(state.bank, progress, state.notes, 3)
        let resume = StudyGuide.resume(state.bank, progress, steps)
        Card(padding: 18) {
            HStack(alignment: .firstTextBaseline) {
                Text("Up next").font(.system(size: 15, weight: .semibold)).foregroundColor(palette.ink)
                Spacer()
                if progress.attempts.isEmpty && progress.revision.isEmpty && progress.noteRead.isEmpty {
                    Tag(text: "New here? The first set takes about 10 minutes", background: palette.brandSoft, foreground: palette.brand)
                }
            }
            if steps.isEmpty {
                Text("Every question of every subject is done. Now work on tests and revision.")
                    .font(Typeface.regular(15)).foregroundColor(palette.ink2).padding(.top, 10)
            } else {
                mainStep(steps[0]).padding(.top, 8).padding(.bottom, 2)
                if steps.count > 1 {
                    Text("Or another subject").font(.system(size: 11, weight: .semibold)).foregroundColor(palette.muted).padding(.top, 6)
                }
                ForEach(1..<steps.count, id: \.self) { index in
                    let step = steps[index]
                    let look = SubjectLook.of(step.subject)
                    TaskRow(symbol: look.symbol, tileBg: look.wash(palette), tileFg: look.color(palette), title: title(step), sub: why(step)) {
                        go(step)
                    }
                }
                if let resume = resume {
                    let place = Subjects.label(resume.subject) + (resume.topic.isEmpty ? "" : " · " + resume.topic)
                    TaskRow(symbol: "play.fill", tileBg: palette.hover, tileFg: palette.ink2,
                            title: "Continue practice", sub: place + " · \(resume.left) questions left") {
                        state.practise(PracticeRequest(subject: resume.subject, topic: resume.topic.isEmpty ? nil : resume.topic))
                    }
                }
            }
        }
    }

    /// The suggested step as a feature: the subject's icon and colour, the chapter, and one clear action.
    private func mainStep(_ step: StudyGuide.Step) -> some View {
        let look = SubjectLook.of(step.subject)
        return HStack(alignment: .center, spacing: 14) {
            SubjectIcon(code: step.subject, size: 48, filled: true)
            VStack(alignment: .leading, spacing: 3) {
                Text(action(step).uppercased() + " · " + Subjects.label(step.subject).uppercased())
                    .font(.system(size: 10, weight: .semibold)).tracking(0.6).foregroundColor(look.color(palette))
                Text(name(step))
                    .font(.system(size: 16, weight: .semibold)).foregroundColor(palette.ink).lineLimit(2)
                Bar(fraction: step.fraction, color: look.color(palette), track: look.color(palette).opacity(0.2), height: 5)
                    .frame(maxWidth: 360).padding(.vertical, 3)
                Text(progressLine(step)).font(.system(size: 11)).foregroundColor(palette.ink2).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button {
                go(step)
            } label: {
                Text(step.fraction > 0 ? "Continue" : step.isReading ? "Start reading" : "Start practice").padding(.horizontal, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(look.color(palette))
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(look.wash(palette)))
    }

    private func action(_ step: StudyGuide.Step) -> String {
        if !step.isReading {
            return step.chapter == nil ? "Practise" : "Practise what you read"
        }
        return step.percentRead > 0 ? "Continue reading" : "Read next"
    }

    private func name(_ step: StudyGuide.Step) -> String {
        guard step.isReading, let chapter = step.chapter else { return step.topics.joined(separator: ", ") }
        return "Chapter \(chapter.no): \(chapter.title)"
    }

    private func title(_ step: StudyGuide.Step) -> String { Subjects.label(step.subject) + " · " + name(step) }

    /// How far the step is and what comes after it.
    private func progressLine(_ step: StudyGuide.Step) -> String {
        let following = step.chapter.flatMap { state.notes.next($0) }.flatMap { $0.isQuick ? nil : $0 }
        let nextChapter = following.map { " · then chapter \($0.no)" } ?? ""
        if !step.isReading {
            return "\(step.answered) of \(step.questions) questions done" + nextChapter
        }
        return "\(step.percentRead)% read" + (step.answered < step.questions ? " · then its \(step.questions) questions" : nextChapter)
    }

    private func why(_ step: StudyGuide.Step) -> String {
        return (step.isReading ? "Read" : "Practise") + " · exam: \(step.state.share) questions · \(step.state.seenPercent)% done"
    }

    private func go(_ step: StudyGuide.Step) {
        if step.isReading, let chapter = step.chapter {
            state.open(.chapter(chapter.key, nil))
        } else if step.topics.count == 1 {
            state.practise(PracticeRequest(subject: step.subject, topic: step.topics[0]))
        } else {
            state.practise(PracticeRequest(subject: step.subject, topics: step.topics, title: step.chapter?.title))
        }
    }
}

/// One figure of the Today dashboard: a small label, the number, a note, and an optional thin bar.
struct Figure: View {
    @Environment(\.palette) private var palette
    let label: String
    let value: String
    let note: String
    var fraction: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 11)).foregroundColor(palette.muted)
            Text(value).font(Numeral.big(22)).foregroundColor(palette.ink).monospacedDigit()
            if let fraction = fraction {
                Bar(fraction: fraction, height: 3)
            }
            Text(note).font(.system(size: 11)).foregroundColor(palette.ink2).lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .raised()
    }
}

/// A subject on Today: icon, name, a ring of how much is done, and its share of the exam.
struct SubjectTile: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    let code: String
    @State private var isHovered = false

    var body: some View {
        let subject = StudyGuide.state(state.bank, state.progress, state.notes, code)
        let look = SubjectLook.of(code)
        Button {
            state.open(.topic(code))
        } label: {
            HStack(spacing: 12) {
                SubjectIcon(code: code, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Subjects.label(code)).font(.system(size: 13, weight: .semibold)).foregroundColor(palette.ink).lineLimit(1)
                    Text("\(subject.share) Qs in the exam")
                        .font(.system(size: 11)).foregroundColor(palette.muted).lineLimit(1)
                }
                Spacer(minLength: 4)
                Ring(fraction: Double(subject.seenPercent) / 100, color: look.color(palette), track: look.wash(palette), lineWidth: 4, size: 38) {
                    Text("\(subject.seenPercent)%").font(.system(size: 9, weight: .bold, design: .rounded)).foregroundColor(palette.ink)
                }
            }
            .padding(12)
            .raised(radius: 12, fill: isHovered ? palette.hover : nil)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("\(Subjects.name(code)): \(subject.seenPercent)% of questions done")
    }
}
