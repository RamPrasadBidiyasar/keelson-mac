import Combine
import SwiftUI

/// One practice set as it runs: the questions, what became of each, and the clock.
final class PracticeRun: ObservableObject {
    enum Result { case none, right, wrong, skipped, answered }

    let request: PracticeRequest
    let pool: [Question]
    let title: String
    @Published var questions: [Question] = []
    @Published var index = 0
    @Published var results: [Result] = []
    @Published var picks: [Int] = []
    @Published var isAnswered = false
    @Published var isDone = false
    @Published var secondsLeft = 0
    var combo = 0, right = 0, xpEarned = 0, masteryBefore = 0
    var shownAt = Date(), startedAt = Date(), endsAt = Date()

    init(request: PracticeRequest, bank: Bank) {
        self.request = request
        if let ids = request.ids {
            pool = ids.compactMap { bank.byId($0) }
        } else if let subject = request.subject, let topics = request.topics {
            pool = bank.byTopics(subject, topics)
        } else if let subject = request.subject, let topic = request.topic {
            pool = bank.byTopic(subject, topic)
        } else if let subject = request.subject {
            pool = bank.bySubject(subject)
        } else {
            pool = bank.all
        }
        title = request.title ?? request.topic ?? request.subject.map { Subjects.label($0) } ?? "Mixed practice"
    }

    /// Picks a new set; empty when nothing can be practised.
    func start(_ progress: Progress) {
        let size = request.ids != nil ? Int.max : request.timed ? PracticeSet.timedSize : request.size > 0 ? request.size : PracticeSet.size
        questions = PracticeSet.build(pool, progress, size: size, mode: request.mode, now: nowMs())
        results = Array(repeating: .none, count: questions.count)
        picks = Array(repeating: -1, count: questions.count)
        index = 0
        combo = 0
        right = 0
        xpEarned = 0
        isAnswered = false
        isDone = false
        masteryBefore = PracticeSet.level(PracticeSet.mastery(pool, progress))
        startedAt = Date()
        shownAt = Date()
        endsAt = startedAt.addingTimeInterval(Double(questions.count * PracticeSet.timedSecondsPerQuestion))
        secondsLeft = Int(endsAt.timeIntervalSinceNow.rounded(.up))
    }

    var current: Question? { index < questions.count ? questions[index] : nil }

    /// Records an answer; in timed mode the next question follows without feedback.
    func answer(_ pick: Int, _ progress: Progress) {
        guard !isAnswered, let question = current else { return }
        isAnswered = true
        let isRight = question.accepts(pick)
        progress.record(question, pick, nowMs(), Int64(Date().timeIntervalSince(shownAt) * 1000))
        picks[index] = pick
        results[index] = isRight ? .right : .wrong
        if isRight { right += 1 }
        xpEarned += isRight ? Progress.xpRight : Progress.xpWrong
        if !request.timed {
            combo = isRight ? combo + 1 : 0
        }
    }

    func skip() {
        results[index] = .skipped
        combo = 0
        next()
    }

    func next() {
        if index + 1 < questions.count {
            index += 1
            isAnswered = false
            shownAt = Date()
        } else {
            isDone = true
        }
    }

    func tick() {
        guard request.timed, !isDone, !questions.isEmpty else { return }
        secondsLeft = max(0, Int(endsAt.timeIntervalSinceNow.rounded(.up)))
        if secondsLeft == 0 {
            isDone = true
        }
    }
}

/// Practice: one question at a time with instant feedback, then a summary of the set.
struct PracticePage: View {
    @EnvironmentObject private var state: AppState
    let request: PracticeRequest

    var body: some View {
        PracticePlayer(request: request, bank: state.bank)
    }
}

private struct PracticePlayer: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    @StateObject var run: PracticeRun
    @State private var isStarted = false
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(request: PracticeRequest, bank: Bank) {
        _run = StateObject(wrappedValue: PracticeRun(request: request, bank: bank))
    }

    var body: some View {
        Group {
            if !isStarted {
                Color.clear
            } else if run.questions.isEmpty {
                empty
            } else if run.isDone {
                PracticeSummary(run: run)
            } else {
                player
            }
        }
        .background(palette.paper)
        .navigationTitle(run.title)
        .navigationSubtitle(run.questions.isEmpty || run.isDone ? "" : "Question \(run.index + 1) of \(run.questions.count)"
            + (run.request.timed ? String(format: " · %d:%02d left", run.secondsLeft / 60, run.secondsLeft % 60) : ""))
        .toolbar {
            if isStarted && !run.questions.isEmpty && !run.isDone {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        state.back()
                    } label: {
                        Label("End set", systemImage: "xmark").labelStyle(.titleAndIcon)
                    }
                    .help("End this set now; the answers so far are kept")
                }
            }
        }
        .onAppear {
            guard !isStarted else { return }
            let progress = state.progress
            Plan.syncAutoGoal(progress, state.bank.all)
            if let subject = run.request.subject, run.request.ids == nil {
                progress.lastSubject = subject
                progress.lastTopic = run.request.topic ?? ""
                progress.lastWasNote = false
            }
            run.start(progress)
            isStarted = true
        }
        .onReceive(clock) { _ in run.tick() }
    }

    private var empty: some View {
        let isWrong = run.request.mode == .wrongOnly
        return VStack(spacing: 8) {
            Image(systemName: isWrong ? "checkmark.circle" : "tray").font(.system(size: 30)).foregroundColor(palette.muted)
            Text(isWrong ? "No mistakes to repeat today" : "No questions here").font(.system(size: 15, weight: .semibold)).foregroundColor(palette.ink)
            Text(isWrong ? "The mistakes due today are done. Try some new practice."
                 : "There is nothing to practise here now. Questions of a test open after you have taken the test.")
                .font(.system(size: 12)).foregroundColor(palette.ink2).multilineTextAlignment(.center).frame(maxWidth: 360)
            Button("Back") { state.back() }.buttonStyle(.bordered).padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var player: some View {
        VStack(spacing: 0) {
            topBar
            ScrollViewReader { reader in
                ScrollView {
                    HStack(alignment: .top, spacing: 18) {
                        VStack(alignment: .leading, spacing: 14) {
                            if let question = run.current {
                                QuestionBlock(run: run, question: question)
                                    .padding(24)
                                    .raised(radius: 16)
                                    .id("question-\(run.index)")
                                if run.isAnswered && !run.request.timed {
                                    feedback(question).id("feedback")
                                }
                            }
                        }
                        .frame(maxWidth: 820, alignment: .leading)
                        sidePanel.frame(width: 270)
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: run.isAnswered) { answered in
                    if answered {
                        withAnimation { reader.scrollTo("feedback", anchor: .bottom) }
                    }
                }
                .onChange(of: run.index) { _ in
                    reader.scrollTo("question-\(run.index)", anchor: .top)
                }
            }
            bottomBar
        }
        .background(keyHandlers)
    }

    /// Beside the question: the subject, the set as numbered dots, the running figures and the keys.
    private var sidePanel: some View {
        let answered = run.results.filter { $0 == .right || $0 == .wrong }.count
        let skipped = run.results.filter { $0 == .skipped }.count
        let code = run.current?.subjectCode ?? run.request.subject ?? ""
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    SubjectIcon(code: code, size: 34, filled: true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Subjects.label(code)).font(.system(size: 13, weight: .semibold)).foregroundColor(palette.ink)
                        Text(run.current?.topic ?? run.title).font(.system(size: 11)).foregroundColor(palette.muted).lineLimit(2)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 6), count: 6), alignment: .leading, spacing: 6) {
                    ForEach(0..<run.questions.count, id: \.self) { index in
                        let colour = segmentColor(index)
                        Text("\(index + 1)")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundColor(run.results[index] == .none && index != run.index ? palette.ink2 : .white)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(run.results[index] == .none && index != run.index ? palette.hover : colour))
                    }
                }
            }
            .padding(16)
            .raised(radius: 14)
            if !run.request.timed {
                HStack(spacing: 0) {
                    sideStat("\(run.right)", "right", palette.correctInk)
                    sideStat("\(answered - run.right)", "wrong", palette.wrongInk)
                    sideStat("\(skipped)", "skipped", palette.muted)
                    sideStat("+\(run.xpEarned)", "XP", palette.brand)
                }
                .padding(.vertical, 12)
                .raised(radius: 14)
                if run.combo >= 2 {
                    Label("\(run.combo) right in a row", systemImage: "flame.fill")
                        .font(.system(size: 12, weight: .semibold)).foregroundColor(palette.saffronInk)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10).fill(palette.saffronBg))
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Keys").font(.system(size: 11, weight: .semibold)).foregroundColor(palette.muted)
                keyHint(["1", "2", "3", "4"], "choose an answer")
                keyHint(["S"], "skip")
                keyHint(["⏎"], "next question")
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .raised(radius: 14)
        }
    }

    private func sideStat(_ value: String, _ label: String, _ colour: Color) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundColor(colour)
            Text(label).font(.system(size: 10)).foregroundColor(palette.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private func keyHint(_ keys: [String], _ label: String) -> some View {
        HStack(spacing: 4) {
            ForEach(keys, id: \.self) { KeyCap(key: $0) }
            Text(label).font(.system(size: 11)).foregroundColor(palette.ink2).padding(.leading, 4)
        }
    }

    /// The set's progress as one thin strip of segments under the toolbar.
    private var topBar: some View {
        HStack(spacing: run.questions.count > 20 ? 1 : 3) {
            ForEach(0..<run.questions.count, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1.5).fill(segmentColor(index)).frame(height: 3)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(palette.card)
        .overlay(Rectangle().fill(palette.line).frame(height: 0.5), alignment: .bottom)
    }

    private func segmentColor(_ index: Int) -> Color {
        var result = run.results[index]
        if run.request.timed && (result == .right || result == .wrong) {
            result = .answered
        }
        switch result {
        case .answered: return palette.softBar
        case .right: return palette.correct
        case .wrong: return palette.wrongSeg
        case .skipped: return palette.skipped
        case .none: return index == run.index ? palette.brand : palette.disabledBg
        }
    }

    /// The result as its own card: a big check or cross, the explanation, and the way to the notes.
    private func feedback(_ question: Question) -> some View {
        let isRight = run.results[run.index] == .right
        let colour = isRight ? palette.correct : palette.wrong
        return HStack(alignment: .top, spacing: 14) {
            Image(systemName: isRight ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: 28)).foregroundColor(colour)
            VStack(alignment: .leading, spacing: 8) {
                Text(isRight ? "Right!  +\(Progress.xpRight) XP" : "Not quite. The right answer is " + question.rightLetters)
                    .font(.system(size: 15, weight: .semibold)).foregroundColor(isRight ? palette.correctInk : palette.wrongInk)
                Explanation(question: question)
                HStack(spacing: 10) {
                    Button {
                        state.notesFor(question.subjectCode, question.topic)
                    } label: {
                        Label("Read the notes: \(question.topic)", systemImage: "book")
                    }
                    .buttonStyle(.bordered)
                    .lineLimit(1)
                    if !isRight {
                        Label("Added to revision, back tomorrow", systemImage: "arrow.uturn.backward")
                            .font(.system(size: 11)).foregroundColor(palette.muted)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .raised(radius: 16, fill: isRight ? palette.correctBg : palette.wrongBg)
    }

    /// Skip on the left of the hint, Next on the right: normal Mac push buttons, never stretched.
    private var bottomBar: some View {
        HStack(spacing: 10) {
            if run.isAnswered && !run.request.timed {
                Text("Return for the next question").font(.system(size: 11)).foregroundColor(palette.muted)
                Spacer()
                Button {
                    run.next()
                } label: {
                    Text(run.index + 1 >= run.questions.count ? "See result" : "Next").frame(minWidth: 70)
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.brand)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            } else {
                Text("Choose an answer · keys 1–4 or A–D").font(.system(size: 11)).foregroundColor(palette.muted)
                Spacer()
                Button {
                    run.skip()
                } label: {
                    Text("Skip").frame(minWidth: 60)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .keyboardShortcut("s", modifiers: [])
                .help("Skip (S)")
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(palette.card.overlay(Rectangle().fill(palette.divider).frame(height: 0.5), alignment: .top))
    }

    /// Keys 1–4 and A–D choose an option.
    private var keyHandlers: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { option in
                Button("") { choose(option) }.keyboardShortcut(KeyEquivalent(Character(String(option + 1))), modifiers: [])
                Button("") { choose(option) }
                    .keyboardShortcut(KeyEquivalent(Character(Question.letter(option).lowercased())), modifiers: [])
            }
        }
        .opacity(0)
        .allowsHitTesting(false)
    }

    private func choose(_ option: Int) {
        guard let question = run.current, option < question.options.count, !run.isAnswered else { return }
        run.answer(option, state.progress)
        state.changed()
        if run.request.timed {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                if run.isAnswered && !run.isDone {
                    run.next()
                }
            }
        }
    }
}

/// The question's tags, text and options.
private struct QuestionBlock: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    @ObservedObject var run: PracticeRun
    let question: Question

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Tag(text: question.format.label, background: palette.brandSoft, foreground: palette.brand)
                Tag(text: question.sourceLabel, background: palette.chip, foreground: palette.ink2)
                if run.combo >= 2 && !run.request.timed {
                    HStack(spacing: 3) {
                        Image(systemName: "flame.fill").font(.system(size: 10)).foregroundColor(palette.saffron)
                        Text("\(run.combo) in a row").font(Typeface.semi(12)).foregroundColor(palette.saffronInk)
                    }
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5).fill(palette.saffronBg))
                }
                Spacer()
                Text("\(run.index + 1) / \(run.questions.count)").font(Typeface.semi(13)).foregroundColor(palette.muted)
            }
            RichText(text: question.text, size: 19)
                .padding(.vertical, 4)
            VStack(spacing: 8) {
                ForEach(0..<question.options.count, id: \.self) { option in
                    optionRow(option)
                }
            }
            .padding(.top, 4)
        }
    }

    private enum Look { case plain, right, wrong, dim, selected }

    private func look(_ option: Int) -> Look {
        guard run.isAnswered else { return .plain }
        if run.request.timed {
            return run.picks[run.index] == option ? .selected : .plain
        }
        if question.rightOptions.contains(option) { return .right }
        if option == run.picks[run.index] { return question.accepts(option) ? .right : .wrong }
        return .dim
    }

    private func optionRow(_ option: Int) -> some View {
        let look = self.look(option)
        let fill: Color, border: Color, badgeFill: Color, badgeInk: Color
        switch look {
        case .right: (fill, border, badgeFill, badgeInk) = (palette.correctBg, palette.correct, palette.correct, palette.card)
        case .wrong: (fill, border, badgeFill, badgeInk) = (palette.wrongBg, palette.wrong, palette.wrong, palette.card)
        case .selected: (fill, border, badgeFill, badgeInk) = (palette.brandBg, palette.brand, palette.brand, palette.card)
        default: (fill, border, badgeFill, badgeInk) = (palette.card, palette.lineOpt, palette.hover, palette.ink)
        }
        return Button {
            guard !run.isAnswered else { return }
            run.answer(option, state.progress)
            state.changed()
            if run.request.timed {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    if run.isAnswered && !run.isDone {
                        run.next()
                    }
                }
            }
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Text(Question.letter(option)).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundColor(badgeInk)
                    .frame(width: 30, height: 30).background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(badgeFill))
                OptionText(text: question.options[option])
                if look == .right {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 16)).foregroundColor(palette.correct)
                } else if look == .wrong {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 16)).foregroundColor(palette.wrong)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(border, lineWidth: look == .plain ? 1 : 1.5))
            .opacity(look == .dim ? 0.55 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(run.isAnswered)
    }
}

/// The end of a set: the result, XP, streak, mastery, and what to do next.
private struct PracticeSummary: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    @ObservedObject var run: PracticeRun

    var body: some View {
        let progress = state.progress
        let now = nowMs()
        let count = run.questions.count
        let ratio = Double(run.right) / Double(max(1, count))
        let elapsed = Date().timeIntervalSince(run.startedAt)
        let minutes = max(1, Int((elapsed / 60).rounded()))
        let average = max(1, Int((elapsed / Double(max(1, count))).rounded()))
        let after = PracticeSet.level(PracticeSet.mastery(run.pool, progress))
        let wrongIds = run.questions.indices.filter { run.results[$0] == .wrong }.map { run.questions[$0].id }
        Page {
            HStack(alignment: .center, spacing: 24) {
                Ring(fraction: ratio, color: ratio >= 0.6 ? palette.correct : palette.saffron, track: palette.lineSoft, lineWidth: 12, size: 130) {
                    VStack(spacing: 0) {
                        Text("\(run.right)/\(count)").font(Numeral.big(30)).foregroundColor(palette.ink)
                        Text("right").font(.system(size: 11)).foregroundColor(palette.muted)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(ratio >= 0.8 ? "Excellent set!" : ratio >= 0.6 ? "Good set" : "A start. Now revise.")
                        .font(.system(size: 26, weight: .bold)).foregroundColor(palette.ink)
                    Text("\(run.title) · \(count) questions · \(minutes) min · \(average) s each")
                        .font(.system(size: 13)).foregroundColor(palette.ink2)
                    HStack(spacing: 8) {
                        Text(run.title + " mastery").font(.system(size: 12, weight: .medium)).foregroundColor(palette.ink2).lineLimit(1)
                        Bar(fraction: PracticeSet.mastery(run.pool, progress), track: palette.brandSoft, height: 6).frame(width: 200)
                        Text(after > run.masteryBefore ? "Level \(run.masteryBefore) → \(after)" : "Level \(after)")
                            .font(.system(size: 12, weight: .semibold)).foregroundColor(palette.brand)
                    }
                    .padding(.top, 6)
                }
                Spacer()
            }
            .padding(24)
            .raised(radius: 16)
            HStack(spacing: 14) {
                Figure(label: "Earned", value: "+\(run.xpEarned) XP", note: "this set")
                Figure(label: "Streak", value: daysText(progress.streak(progress.epochDay(now))), note: "goal met days in a row")
                Figure(label: "Today's goal", value: "\(progress.today(now).done) / \(Plan.clampGoal(progress.goal))", note: "questions today",
                       fraction: Double(progress.today(now).done) / Double(max(1, Plan.clampGoal(progress.goal))))
                Figure(label: "Revision", value: "\(wrongIds.count) added", note: "back tomorrow, then 3, 7, 21 days")
            }
            if average > 80 {
                Label("Speed: the exam gives 72 seconds for each question. Try the next set in timed mode.", systemImage: "timer")
                    .font(.system(size: 12, weight: .medium)).foregroundColor(palette.saffronInk)
            }
            HStack(spacing: 8) {
                if !wrongIds.isEmpty && run.request.mode != .wrongOnly {
                    Button("Try the \(wrongIds.count) wrong ones again") {
                        state.practise(PracticeRequest(ids: wrongIds, title: "Practising the wrong ones", size: wrongIds.count))
                    }
                    .buttonStyle(.bordered)
                }
                Spacer()
                Button("Go to Today") { state.go(.today) }.buttonStyle(.bordered)
                if run.request.ids == nil {
                    Button("\(PracticeSet.size) more questions") { run.start(state.progress) }
                        .buttonStyle(.borderedProminent)
                        .tint(palette.brand)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .controlSize(.large)
            TimedReview(run: run)
        }
    }

}

/// Timed mode's answers: wrong and skipped first, then right ones, each with its explanation.
private struct TimedReview: View {
    @Environment(\.palette) private var palette
    @ObservedObject var run: PracticeRun

    var body: some View {
        let order = run.questions.indices.filter { !isRight($0) } + run.questions.indices.filter { isRight($0) }
        Card(padding: 14) {
            Text("Your answers, wrong ones first").font(.system(size: 13, weight: .semibold)).foregroundColor(palette.ink)
            ForEach(order, id: \.self) { index in
                let question = run.questions[index]
                let pick = run.picks[index]
                VStack(alignment: .leading, spacing: 6) {
                    Divider().padding(.vertical, 6)
                    Text("Question \(index + 1)").font(Typeface.bold(12)).foregroundColor(palette.muted)
                    RichText(text: question.text, size: 15)
                    Text((pick < 0 ? "Skipped" : "Yours: \(Question.letter(pick))" + (isRight(index) ? " ✓" : " ✗")) + " · right: " + question.rightLetters)
                        .font(Typeface.bold(13))
                        .foregroundColor(pick < 0 ? palette.muted : isRight(index) ? palette.correctInk : palette.wrongInk)
                    ForEach(question.rightOptions, id: \.self) { option in
                        OptionText(text: question.options[option])
                    }
                    Explanation(question: question)
                }
            }
        }
    }

    private func isRight(_ index: Int) -> Bool {
        return run.picks[index] >= 0 && run.questions[index].accepts(run.picks[index])
    }
}
