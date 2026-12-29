import Combine
import SwiftUI

/// Tests: the chosen test with the choice of app or OMR mode, the lists of mocks, full past papers and tests by
/// subject, and the marking rules.
struct TestsPage: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    @State private var selectedId: String?

    static let qualifyingPercent = 40.0
    private static let mocksNote = "Take the papers of a mock on the same day. The dates move when you miss a mock or take one early. "
        + "Mocks 6 to 15 get fresh current affairs before the exam."

    private static let dueNote = "due today"

    @State private var isShowingRules = false

    var body: some View {
        let _ = state.version
        let papers = state.bank.papers(state.progress.exam)
        let taken = papers.filter { state.progress.mocks[$0.id]?.submitted == true }.count
        let mocks = MockPlan(state.bank, state.progress, Day())
        let selected = papers.first { $0.id == selectedId } ?? suggested(papers, mocks)
        let wholes = papers.filter { !$0.isMock && $0.isWhole }
        let parts = papers.filter { !$0.isWhole }
        Page {
            HStack(alignment: .top, spacing: 16) {
                if let paper = selected {
                    hero(paper, mocks).frame(maxWidth: .infinity)
                }
                summary(papers, taken).frame(width: 300)
            }
            group("Mocks", TestsPage.mocksNote, "doc.text.fill",
                  mocks.papers.sorted { $0.key < $1.key }
                    .map { ("Mock \($0.key)", mocks.isDue($0.key) ? TestsPage.dueNote : mocks.date($0.key)?.full ?? "no day left", $0.value) },
                  selected?.id)
            group("Full past papers", "Real RPSC papers taken whole, with the time and marking of 2024.", "archivebox.fill",
                  ordered(wholes, key: { String($0.title.split(separator: ",").first ?? "") })
                    .map { ($0.0, "\($0.1.count) papers", $0.1) }, selected?.id)
            group("Past papers by subject", "The part of a real paper on one subject.", "square.split.2x2.fill",
                  ordered(parts, key: { String($0.title.split(separator: ":").first ?? "") })
                    .map { ($0.0, "\($0.1.count) subjects", $0.1) }, selected?.id)
        }
        .onAppear {
            if let paper = state.testsPaper {
                selectedId = paper
                state.testsPaper = nil
            }
        }
        .navigationTitle("Tests")
        .navigationSubtitle("\(taken) of \(papers.count) taken")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isShowingRules.toggle()
                } label: {
                    Label("Marking rules", systemImage: "info.circle").labelStyle(.titleAndIcon)
                }
                .help("Marking rules, as in 2024")
                .popover(isPresented: $isShowingRules, arrowEdge: .bottom) {
                    rules.frame(width: 380).padding(4)
                }
            }
        }
    }

    /// The test to take next: one left unfinished, else the next mock, else any other test not yet taken.
    private func suggested(_ papers: [Paper], _ mocks: MockPlan) -> Paper? {
        let open = papers.filter { state.progress.mocks[$0.id]?.submitted != true }
        return open.first { state.progress.mocks[$0.id]?.untouched == false }
            ?? open.first { $0.isMock && $0.mockNumber == mocks.nextNumber } ?? open.first
    }

    /// Groups papers by a key, keeping the order in which each key first appears.
    private func ordered(_ papers: [Paper], key: (Paper) -> String) -> [(String, [Paper])] {
        var keys: [String] = []
        var groups: [String: [Paper]] = [:]
        for paper in papers {
            let name = key(paper)
            if groups[name] == nil { keys.append(name) }
            groups[name, default: []].append(paper)
        }
        return keys.map { ($0, groups[$0]!) }
    }

    /// The test chosen to take next, with the answer mode and Start, as a large card.
    private func hero(_ paper: Paper, _ mocks: MockPlan) -> some View {
        let session = state.progress.mocks[paper.id]
        let isDone = session?.submitted == true
        let isStarted = !isDone && session != nil && !session!.untouched
        let isOmr = state.progress.mockMode == MockSession.modeOmr
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: paper.isMock ? "doc.text.fill" : "archivebox.fill")
                    .font(.system(size: 22, weight: .semibold)).foregroundColor(.white)
                    .frame(width: 52, height: 52)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.brand))
                VStack(alignment: .leading, spacing: 3) {
                    Text(isDone ? "TAKEN" : isStarted ? "IN PROGRESS" : "NEXT TEST")
                        .font(.system(size: 10, weight: .semibold)).tracking(0.6)
                        .foregroundColor(isStarted ? palette.saffronInk : palette.brand)
                    Text(paper.title).font(.system(size: 20, weight: .bold)).foregroundColor(palette.ink)
                    if !paper.isMock || !isDone {
                        Text(paper.isMock ? mocks.dateLine(paper.mockNumber) : "A real RPSC paper")
                            .font(.system(size: 12))
                            .foregroundColor(mocks.isDue(paper.mockNumber) ? palette.saffronInk : palette.muted)
                    }
                }
                Spacer()
            }
            HStack(spacing: 22) {
                heroFact("\(paper.questions.count)", "questions")
                heroFact(paper.timeText(""), "minutes")
                heroFact("−⅓", "for wrong or blank")
                if isStarted {
                    heroFact("\(session!.remainingWithExtraMs(nowMs(), paper.extraMinutes) / 60_000)", "min left")
                    heroFact("\(session!.answeredCount)", "answered")
                }
            }
            HStack(spacing: 12) {
                if !isDone && !isStarted {
                    Picker("Answer", selection: Binding(get: { state.progress.mockMode }, set: {
                        state.progress.mockMode = $0
                        state.changed()
                    })) {
                        Label("Click in the app", systemImage: "cursorarrow.click").tag(MockSession.modeApp)
                        Label("OMR sheet", systemImage: "circle.grid.3x3").tag(MockSession.modeOmr)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 280)
                    Text(isOmr ? "Fill the circles, like the real exam" : "Easier for daily use")
                        .font(.system(size: 11)).foregroundColor(palette.muted)
                }
                Spacer()
                if isDone {
                    Button("See the result") { state.open(.analysis(paper.id)) }
                        .buttonStyle(.borderedProminent).tint(palette.brand).controlSize(.large)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button {
                        open(paper)
                    } label: {
                        Label(isStarted ? "Continue" : "Start the test", systemImage: "play.fill").padding(.horizontal, 6)
                    }
                    .buttonStyle(.borderedProminent).tint(palette.brand).controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(22)
        .raised(radius: 16)
    }

    private func heroFact(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.system(size: 18, weight: .bold, design: .rounded)).foregroundColor(palette.ink)
            Text(label).font(.system(size: 10)).foregroundColor(palette.muted)
        }
    }

    /// Tests taken, the average and best score, and how far through the 15 mocks.
    private func summary(_ papers: [Paper], _ taken: Int) -> some View {
        let scores = papers.compactMap { paper -> Double? in
            guard let session = state.progress.mocks[paper.id], session.submitted else { return nil }
            return Scoring.score(state.bank.asTaken(paper.id, session.questionIds), session.answers).percent
        }
        let average = scores.isEmpty ? nil : scores.reduce(0, +) / Double(scores.count)
        let mockNumbers = Set(papers.filter { $0.isMock }.map { $0.mockNumber })
        let mocksDone = mockNumbers.filter { number in
            papers.filter { $0.isMock && $0.mockNumber == number }.allSatisfy { state.progress.mocks[$0.id]?.submitted == true }
        }.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Ring(fraction: Double(taken) / Double(max(1, papers.count)), color: palette.brand, track: palette.lineSoft, lineWidth: 8, size: 72) {
                    VStack(spacing: -1) {
                        Text("\(taken)").font(Numeral.big(20)).foregroundColor(palette.ink)
                        Text("of \(papers.count)").font(.system(size: 9)).foregroundColor(palette.muted)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tests taken").font(.system(size: 13, weight: .semibold)).foregroundColor(palette.ink)
                    Text("\(mocksDone) of \(mockNumbers.count) mocks complete").font(.system(size: 11)).foregroundColor(palette.muted)
                }
            }
            Divider()
            HStack(spacing: 0) {
                summaryStat(average.map { "\(Int($0.rounded()))%" } ?? "—", "average")
                summaryStat(scores.max().map { "\(Int($0.rounded()))%" } ?? "—", "best")
                summaryStat("\(Int(TestsPage.qualifyingPercent))%", "to qualify")
            }
        }
        .padding(18)
        .raised(radius: 16)
    }

    private func summaryStat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundColor(palette.ink)
            Text(label).font(.system(size: 10)).foregroundColor(palette.muted)
        }
        .frame(maxWidth: .infinity)
    }

    /// A section of tests: a heading and a grid of cards, one card per mock or per year's paper.
    @ViewBuilder
    private func group(_ title: String, _ note: String, _ symbol: String, _ cards: [(String, String, [Paper])], _ selected: String?) -> some View {
        if !cards.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: symbol).foregroundColor(palette.brand)
                    Text(title).font(.system(size: 15, weight: .semibold)).foregroundColor(palette.ink)
                    Text("\(cards.reduce(0) { $0 + $1.2.count })").font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundColor(palette.muted).padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill(palette.hover))
                }
                Text(note).font(.system(size: 11)).foregroundColor(palette.muted).fixedSize(horizontal: false, vertical: true)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 14)], alignment: .leading, spacing: 14) {
                    ForEach(cards, id: \.0) { card in
                        testCard(card.0, card.1, card.2, selected)
                    }
                }
            }
            .padding(.top, 10)
        }
    }

    private func testCard(_ title: String, _ note: String, _ papers: [Paper], _ selected: String?) -> some View {
        let done = papers.filter { state.progress.mocks[$0.id]?.submitted == true }.count
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(size: 14, weight: .bold)).foregroundColor(palette.ink)
                Spacer()
                if done == papers.count {
                    Image(systemName: "checkmark.seal.fill").foregroundColor(palette.correct)
                } else {
                    Text(note).font(.system(size: 11, weight: note == TestsPage.dueNote ? .semibold : .regular))
                        .foregroundColor(note == TestsPage.dueNote ? palette.saffronInk : palette.muted)
                }
            }
            ForEach(papers) { paper in
                paperLine(paper, isSelected: paper.id == selected)
            }
        }
        .padding(14)
        .raised(radius: 14)
    }

    private func paperLine(_ paper: Paper, isSelected: Bool) -> some View {
        let item = row(paper)
        let code = TestsPage.subjectCode(paper)
        let name = paper.title.contains(":") ? String(paper.title.split(separator: ":").last ?? "").trimmingCharacters(in: .whitespaces)
            : String(paper.title.split(separator: ",").dropFirst().joined(separator: ",")).trimmingCharacters(in: .whitespaces)
        return Button {
            if state.progress.mocks[paper.id]?.submitted == true {
                state.open(.analysis(paper.id))
            } else {
                selectedId = paper.id
            }
        } label: {
            HStack(spacing: 10) {
                if let code = code {
                    SubjectIcon(code: code, size: 22)
                } else {
                    Image(systemName: "doc.text").font(.system(size: 11)).foregroundColor(palette.brand)
                        .frame(width: 22, height: 22).background(RoundedRectangle(cornerRadius: 6).fill(palette.brandSoft))
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(name.isEmpty ? paper.title : name).font(.system(size: 12, weight: .medium)).foregroundColor(palette.ink).lineLimit(1)
                    Text("\(paper.questions.count) Qs · \(paper.timeText())").font(.system(size: 10)).foregroundColor(palette.muted)
                }
                Spacer()
                Text(item.status == "—" ? "Start" : item.status)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(item.status == "—" ? palette.brand : item.colour)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(item.status == "—" ? palette.brandSoft : item.colour.opacity(0.14)))
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isSelected ? palette.brandBg : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(isSelected ? palette.brand.opacity(0.5) : Color.clear, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture(count: 2).onEnded {
            if state.progress.mocks[paper.id]?.submitted != true { open(paper) }
        })
        .help(state.progress.mocks[paper.id]?.submitted == true ? "Click to see the result" : "Click to choose, double-click to start")
    }

    /// The subject of a one-subject paper, from the end of its id ("acp_2024_p1.DB" is DBMS).
    static func subjectCode(_ paper: Paper) -> String? {
        guard let suffix = paper.id.split(separator: ".").last, paper.id.contains(".") else { return nil }
        return ["DB": "dbms", "NW": "net", "RS": "reason", "GK": "gk", "SA": "sad", "PR": "prog", "PM": "spm"][String(suffix)]
    }

    /// One row of the tests table.
    private struct PaperRow: Identifiable {
        let paper: Paper
        let kind: String
        let status: String
        let colour: Color
        var id: String { paper.id }
    }

    private func row(_ paper: Paper) -> PaperRow {
        let session = state.progress.mocks[paper.id]
        var status = "—"
        var colour = palette.muted
        if session?.submitted == true {
            let percent = Scoring.score(state.bank.asTaken(paper.id, session!.questionIds), session!.answers).percent
            status = "\(Int(percent.rounded()))%"
            colour = percent >= TestsPage.qualifyingPercent ? palette.correctInk : palette.wrongInk
        } else if session != nil && !session!.untouched {
            status = "Unfinished"
            colour = palette.saffronInk
        }
        let kind = paper.isMock ? "Mock" : paper.isWhole ? "Past paper" : "Past · subject"
        return PaperRow(paper: paper, kind: kind, status: status, colour: colour)
    }

    private func open(_ paper: Paper) {
        let session = state.progress.mocks[paper.id]
        if session == nil || session!.untouched {
            state.progress.mocks[paper.id] = nil
        }
        state.open(.mockLive(paper.id))
    }

    /// The selected test, how to answer it, and Start: one slim bar above the table.
    private func startBar(_ paper: Paper) -> some View {
        let session = state.progress.mocks[paper.id]
        let isStarted = session != nil && !session!.untouched
        let isOmr = state.progress.mockMode == MockSession.modeOmr
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(paper.title).font(.system(size: 13, weight: .semibold)).foregroundColor(palette.ink)
                if isStarted {
                    let left = session!.remainingWithExtraMs(nowMs(), paper.extraMinutes) / 60_000
                    Text("Not finished: about \(left) min left, \(session!.answeredCount) answered")
                        .font(.system(size: 11)).foregroundColor(palette.saffronInk)
                } else {
                    Text("\(paper.questions.count) questions · \(paper.timeText(" minutes")) · "
                         + (isOmr ? "fill the circles on the OMR sheet, like the real exam" : "click an option to answer"))
                        .font(.system(size: 11)).foregroundColor(palette.muted).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if !isStarted {
                Picker("Answer", selection: Binding(get: { state.progress.mockMode }, set: {
                    state.progress.mockMode = $0
                    state.changed()
                })) {
                    Text("In the app").tag(MockSession.modeApp)
                    Text("OMR sheet").tag(MockSession.modeOmr)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 200)
                .help("Take some tests in OMR mode before the exam")
            }
            Button(isStarted ? "Continue" : "Start") { open(paper) }
                .buttonStyle(.borderedProminent)
                .tint(palette.brand)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .help(paper.isMock ? TestsPage.mocksNote : "")
    }

    private var rules: some View {
        Card(padding: 14) {
            Text("Marking, as in 2024").font(.system(size: 13, weight: .semibold)).foregroundColor(palette.ink)
            ForEach([("+1", "right answer"), ("−⅓", "wrong answer"), ("0", "circle E, “Question not attempted”"), ("−⅓", "no circle filled")],
                    id: \.1) { rule in
                HStack(spacing: 10) {
                    Text(rule.0).font(Typeface.bold(14)).foregroundColor(palette.ink).frame(width: 30, alignment: .leading)
                    Text(rule.1).font(Typeface.regular(14)).foregroundColor(palette.ink2)
                }
                .padding(.top, 4)
            }
            Text("More than 10% of the questions without any circle: disqualified. If you do not know, fill E. A whole paper has 2 hours, "
                 + "then 10 more minutes in which only E can be filled on blank questions.")
                .font(Typeface.regular(13)).foregroundColor(palette.body).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
        }
    }
}

/// A test in progress. App mode: click an option; OMR mode: answers go on the bubble sheet beside the question. Time
/// runs only while this page is open and is saved on every change. A whole paper then gets its extra minutes, in which
/// only circle E may be filled on blank questions.
struct MockLivePage: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    let paperId: String
    @State private var session: MockSession?
    @State private var questions: [Question] = []
    @State private var current = 0
    @State private var shownAt = Date()
    @State private var isExtraTime = false
    @State private var timerText = ""
    @State private var isConfirming = false
    @State private var isSubmitted = false
    @State private var notice: String?
    @State private var tick = 0
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private static let extraTimeNote = "Time is up. In the extra minutes you can only fill E on questions left blank."

    var body: some View {
        Group {
            if let paper = state.bank.paper(paperId), let session = session, !questions.isEmpty {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        questionArea(session)
                        bottomBar(session)
                    }
                    .frame(maxWidth: .infinity)
                    sidePanel(session).frame(width: 260)
                }
                .navigationTitle(paper.title)
                .navigationSubtitle("Question \(current + 1) of \(questions.count) · " + (isExtraTime ? "extra time " + timerText.replacingOccurrences(of: "E ", with: "") : timerText + " left"))
                .toolbar { header(paper) }
                .sheet(isPresented: $isConfirming) {
                    ConfirmSheet(session: session, onBlank: {
                        isConfirming = false
                        go(firstBlank(session))
                    }, onFillE: {
                        for index in session.answers.indices where session.answers[index] == Scoring.blank {
                            session.answers[index] = Scoring.notAttempted
                        }
                        persist()
                    }, onSubmit: {
                        isConfirming = false
                        submit(paper)
                    })
                    .environment(\.palette, palette)
                }
                .onReceive(clock) { _ in updateTimer(paper) }
            } else {
                Color.clear
            }
        }
        .background(palette.paper)
        .navigationTitle(state.bank.paper(paperId)?.title ?? "Test")
        .navigationBarBackButtonHidden(false)
        .onAppear(perform: open)
        .onDisappear(perform: close)
    }

    private func open() {
        guard session == nil, let paper = state.bank.paper(paperId) else { return }
        let progress = state.progress
        var mock = progress.mocks[paper.id]
        if mock == nil || mock!.submitted || mock!.answers.count != paper.questions.count {
            let fresh = MockSession(paper: paper.id, count: paper.questions.count, minutes: paper.minutes, mode: progress.mockMode)
            fresh.questionIds = paper.questions.map { $0.id }
            progress.mocks[paper.id] = fresh
            mock = fresh
        }
        questions = state.bank.asTaken(paper.id, mock!.questionIds)
        mock!.resume(nowMs())
        isExtraTime = mock!.remainingMs(nowMs()) == 0
        session = mock
        current = firstBlank(mock!)
        shownAt = Date()
        updateTimer(paper)
    }

    private func close() {
        guard let session = session, !isSubmitted else { return }
        countTime()
        session.pause(nowMs())
        state.changed()
    }

    private func firstBlank(_ session: MockSession) -> Int {
        return session.answers.firstIndex(of: Scoring.blank) ?? 0
    }

    private func countTime() {
        guard let session = session, current < session.secs.count else { return }
        session.secs[current] += Int(Date().timeIntervalSince(shownAt))
        shownAt = Date()
    }

    /// Folds running time into the session and writes it, so a closed app resumes where it was.
    private func persist() {
        guard let session = session else { return }
        let now = nowMs()
        session.pause(now)
        session.resume(now)
        state.changed()
        tick += 1
    }

    private func go(_ to: Int) {
        guard to >= 0 else { return }
        guard to < questions.count else {
            countTime()
            isConfirming = true
            return
        }
        countTime()
        current = to
        persist()
    }

    private func setAnswer(_ index: Int, _ value: Int) {
        guard let session = session else { return }
        if isExtraTime && !(value == Scoring.notAttempted && session.answers[index] == Scoring.blank) {
            notice = "Time is up: only E can be filled, on a blank question."
            return
        }
        session.answers[index] = session.answers[index] == value ? Scoring.blank : value
        persist()
    }

    private func updateTimer(_ paper: Paper) {
        guard let session = session, !isSubmitted else { return }
        let now = nowMs()
        let total = session.remainingWithExtraMs(now, paper.extraMinutes)
        if total <= 0 {
            submit(paper)
            return
        }
        let left = session.remainingMs(now)
        if left <= 0 && !isExtraTime {
            isExtraTime = true
            notice = MockLivePage.extraTimeNote
        }
        let seconds = (isExtraTime ? total : left) / 1000
        timerText = (isExtraTime ? "E " : "") + String(format: "%d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
    }

    private func submit(_ paper: Paper) {
        guard let session = session, !isSubmitted else { return }
        isSubmitted = true
        countTime()
        let now = nowMs()
        session.pause(now)
        session.submitted = true
        session.submittedAt = now
        state.progress.recordMock(questions, session, now)
        state.changed()
        state.replaceTop(.analysis(paper.id))
    }

    /// The clock and Submit, in the window's toolbar.
    @ToolbarContentBuilder
    private func header(_ paper: Paper) -> some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button("Submit…") {
                countTime()
                isConfirming = true
            }
            .buttonStyle(.borderedProminent)
            .tint(palette.brand)
            .help("Check the sheet, then submit")
        }
    }

    private func questionArea(_ session: MockSession) -> some View {
        let question = questions[current]
        let isOmr = session.mode == MockSession.modeOmr
        let _ = tick
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Tag(text: Subjects.label(question.subjectCode), background: palette.brandSoft, foreground: palette.brand)
                    Spacer()
                    Text("Question \(current + 1) / \(questions.count)").font(.system(size: 11)).foregroundColor(palette.muted)
                }
                RichText(text: question.text, size: 17)
                VStack(spacing: 6) {
                    ForEach(0..<Scoring.circles, id: \.self) { option in
                        optionRow(session, question, option, isOmr)
                    }
                }
                if let notice = notice {
                    Text(notice).font(.system(size: 12, weight: .medium)).foregroundColor(palette.wrongInk)
                }
                Text(isExtraTime ? MockLivePage.extraTimeNote : isOmr
                     ? "Fill your answer on the OMR sheet beside this question. Fill E if you leave the question out."
                     : "Click an answer again to clear it. A question with no choice at all costs a third of a mark, so choose E instead. Keys 1–5.")
                    .font(.system(size: 11, weight: isExtraTime ? .medium : .regular))
                    .foregroundColor(isExtraTime ? palette.wrongInk : palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 720, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity)
            .id(current)
        }
        .background(keys(session, isOmr))
    }

    private func optionRow(_ session: MockSession, _ question: Question, _ option: Int, _ isOmr: Bool) -> some View {
        let isChosen = session.answers[current] == option
        let row = HStack(alignment: .top, spacing: 10) {
            Text(Question.letter(option)).font(.system(size: 11, weight: .semibold)).foregroundColor(isChosen ? palette.card : palette.ink)
                .frame(width: 20, height: 20)
                .background(Circle().fill(isChosen ? palette.brand : palette.card))
                .overlay(Circle().stroke(isChosen ? Color.clear : palette.buttonLine, lineWidth: 1))
            if option == Scoring.notAttempted {
                Text("Question not attempted").font(.system(size: 13)).foregroundColor(palette.ink2).padding(.top, 1)
                Spacer()
            } else {
                OptionText(text: question.options[option]).padding(.top, 1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(isChosen ? palette.brandBg : palette.card))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(isChosen ? palette.brand : palette.lineOpt, lineWidth: isChosen ? 1 : 0.5))
        .contentShape(Rectangle())
        return Group {
            if isOmr {
                row
            } else {
                Button {
                    setAnswer(current, option)
                } label: {
                    row
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func keys(_ session: MockSession, _ isOmr: Bool) -> some View {
        ZStack {
            Button("") { go(current - 1) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("") { go(current + 1) }.keyboardShortcut(.rightArrow, modifiers: [])
            if !isOmr {
                ForEach(0..<Scoring.circles, id: \.self) { option in
                    Button("") { setAnswer(current, option) }.keyboardShortcut(KeyEquivalent(Character(String(option + 1))), modifiers: [])
                }
            }
        }
        .opacity(0)
        .allowsHitTesting(false)
    }

    private func bottomBar(_ session: MockSession) -> some View {
        let _ = tick
        let isMarked = session.marked[current]
        return HStack(spacing: 8) {
            Button {
                session.marked[current].toggle()
                persist()
            } label: {
                Label(isMarked ? "Marked" : "Mark for later", systemImage: isMarked ? "bookmark.fill" : "bookmark")
                    .foregroundColor(isMarked ? palette.mark : nil)
            }
            .buttonStyle(.bordered)
            Text("← → move between questions").font(.system(size: 11)).foregroundColor(palette.muted).padding(.leading, 6)
            Spacer()
            Button("Back") { go(current - 1) }
                .buttonStyle(.bordered)
                .disabled(current == 0)
            Button(session.mode == MockSession.modeOmr ? "Next" : "Save and next") { go(current + 1) }
                .buttonStyle(.borderedProminent)
                .tint(palette.brand)
                .keyboardShortcut(.defaultAction)
        }
        .controlSize(.large)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(palette.paper.overlay(Rectangle().fill(palette.line).frame(height: 0.5), alignment: .top))
    }

    /// The OMR sheet in OMR mode, the question palette in app mode.
    private func sidePanel(_ session: MockSession) -> some View {
        let _ = tick
        let isOmr = session.mode == MockSession.modeOmr
        let answered = session.answers.filter { $0 != Scoring.blank && $0 != Scoring.notAttempted }.count
        let blank = session.answers.filter { $0 == Scoring.blank }.count
        let marked = session.marked.filter { $0 }.count
        return VStack(alignment: .leading, spacing: 8) {
            Text(isOmr ? "OMR sheet" : "All questions").font(.system(size: 13, weight: .semibold)).foregroundColor(palette.ink)
            Text(isOmr ? "One circle for each question · click again to clear"
                 : "Answered \(answered) · marked \(marked) · blank \(blank)")
                .font(.system(size: 11)).foregroundColor(palette.muted)
            ScrollViewReader { reader in
                ScrollView {
                    if isOmr {
                        LazyVStack(spacing: 2) {
                            ForEach(0..<questions.count, id: \.self) { index in
                                omrRow(session, index).id(index)
                            }
                        }
                    } else {
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(36), spacing: 6), count: 5), spacing: 6) {
                            ForEach(0..<questions.count, id: \.self) { index in
                                paletteCell(session, index).id(index)
                            }
                        }
                    }
                }
                .onAppear { reader.scrollTo(max(0, current - 2), anchor: .top) }
                .onChange(of: current) { value in
                    withAnimation { reader.scrollTo(max(0, value - 2), anchor: .top) }
                }
            }
        }
        .padding(14)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(palette.card)
        .overlay(Rectangle().fill(palette.line).frame(width: 0.5), alignment: .leading)
    }

    private func omrRow(_ session: MockSession, _ index: Int) -> some View {
        HStack(spacing: 6) {
            Button {
                go(index)
            } label: {
                Text("\(index + 1)").font(.system(size: 11, weight: .medium)).monospacedDigit()
                    .foregroundColor(index == current ? palette.brand : palette.ink2)
                    .frame(width: 28, alignment: .trailing)
            }
            .buttonStyle(.plain)
            ForEach(0..<Scoring.circles, id: \.self) { option in
                let isOn = session.answers[index] == option
                Button {
                    setAnswer(index, option)
                } label: {
                    Text(Question.letter(option)).font(.system(size: 10, weight: .medium)).foregroundColor(isOn ? palette.card : palette.ink2)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(isOn ? palette.ink : palette.card))
                        .overlay(Circle().stroke(isOn ? Color.clear : palette.buttonLine, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            if session.marked[index] {
                Image(systemName: "bookmark.fill").font(.system(size: 10)).foregroundColor(palette.mark)
            }
        }
        .padding(.vertical, 2)
        .padding(.horizontal, 4)
        .background(RoundedRectangle(cornerRadius: 8).fill(index == current ? palette.brandBg : Color.clear))
    }

    private func paletteCell(_ session: MockSession, _ index: Int) -> some View {
        let fill: Color, ink: Color, border: Color
        if index == current {
            (fill, ink, border) = (palette.card, palette.brand, palette.brand)
        } else if session.marked[index] {
            (fill, ink, border) = (palette.markBg, palette.saffronInk, palette.mark)
        } else if session.answers[index] != Scoring.blank {
            (fill, ink, border) = (palette.brand, palette.card, Color.clear)
        } else {
            (fill, ink, border) = (palette.card, palette.ink2, palette.buttonLine)
        }
        return Button {
            go(index)
        } label: {
            Text("\(index + 1)").font(.system(size: 11, weight: .medium)).foregroundColor(ink)
                .frame(width: 36, height: 26)
                .background(RoundedRectangle(cornerRadius: 5).fill(fill))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(border, lineWidth: index == current ? 1.5 : 0.5))
        }
        .buttonStyle(.plain)
    }
}

/// "Check before you submit": the counts, a warning about blank questions, and the last choice.
private struct ConfirmSheet: View {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    let session: MockSession
    let onBlank: () -> Void
    let onFillE: () -> Void
    let onSubmit: () -> Void
    @State private var refresh = 0

    var body: some View {
        let _ = refresh
        let blank = session.answers.filter { $0 == Scoring.blank }.count
        let circleE = session.answers.filter { $0 == Scoring.notAttempted }.count
        let marked = session.marked.filter { $0 }.count
        let answered = session.answers.count - blank - circleE
        VStack(alignment: .leading, spacing: 14) {
            Text("Check before you submit").font(.system(size: 15, weight: .semibold)).foregroundColor(palette.ink)
            HStack(spacing: 8) {
                tile(answered, "Answered", palette.brandBg, palette.brand)
                tile(circleE, "Circle E", palette.calendarEmpty, palette.ink)
                tile(marked, "Marked", palette.calendarEmpty, palette.ink)
                tile(blank, "Blank", blank > 0 ? palette.wrongBg : palette.calendarEmpty, blank > 0 ? palette.wrong : palette.ink)
            }
            Text(blank > 0
                 ? "\(blank) questions have no circle. Each one costs a third of a mark, and more than 10% means disqualification. Fill E where you do not answer."
                 : "Every question has a circle filled. Ready to submit.")
                .font(.system(size: 12)).foregroundColor(blank > 0 ? palette.wrongInk : palette.correctInk)
                .fixedSize(horizontal: false, vertical: true)
            if blank > 0 {
                HStack(spacing: 8) {
                    Button("Go to the first blank question", action: onBlank)
                    Button("Fill E in all blank ones") {
                        onFillE()
                        refresh += 1
                    }
                }
            }
            HStack(spacing: 8) {
                Spacer()
                Button("Go back") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Submit", action: onSubmit)
                    .buttonStyle(.borderedProminent)
                    .tint(palette.brand)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 480)
        .background(palette.card)
    }

    private func tile(_ count: Int, _ label: String, _ fill: Color, _ ink: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(count)").font(.system(size: 17, weight: .semibold)).foregroundColor(ink)
            Text(label).font(.system(size: 11)).foregroundColor(palette.ink2)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(fill))
    }
}
