import SwiftUI

/// A submitted test's result: marks against the qualifying and cut-off lines, trend, lessons, marks by part, accuracy
/// by type of question, and the solutions.
struct AnalysisPage: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    let paperId: String
    @State private var isShowingSolutions = false
    @State private var filter = -1

    private static let qualifyingScSt = 36.0
    private static let programmerCutoff = 69.97, acpCutoff = 75.17
    private static let programmerCutoffMarks = 139.94, acpCutoffMarks = 150.33
    private static let hurriedSeconds = 15
    private static let slowFactor = 1.5

    var body: some View {
        let _ = state.version
        if let paper = state.bank.paper(paperId), let session = state.progress.mocks[paperId], session.submitted {
            let questions = state.bank.asTaken(paperId, session.questionIds)
            let insights = MockInsights(questions, session)
            Page {
                let day = Day(date: Date(timeIntervalSince1970: Double(session.submittedAt) / 1000))
                Text("\(day.weekdayDate) · \(session.elapsed(session.submittedAt) / 60_000) min of \(paper.timeText())")
                    .font(.system(size: 11)).foregroundColor(palette.muted)
                scoreCard(insights.result)
                HStack(alignment: .top, spacing: 12) {
                    linesCard(paper, insights).frame(maxWidth: .infinity)
                    trendCard.frame(maxWidth: .infinity)
                }
                lessonsCard(insights, session, questions.count)
                partTable(insights, questions)
                formatCard(insights)
                actions(insights, questions, session)
            }
            .navigationTitle("Result")
            .navigationSubtitle(paper.title)
        } else {
            Text("This test has no result yet.").font(.system(size: 13)).foregroundColor(palette.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func scoreCard(_ result: Scoring.Result) -> some View {
        HStack(spacing: 12) {
            Figure(label: "Marks", value: Scoring.marksText(result.marks) + " / \(result.questions)",
                   note: "\(Int(result.percent.rounded()))% of full marks", fraction: result.percent / 100)
            Figure(label: "Right", value: "\(result.right)", note: "+1 each")
            Figure(label: "Wrong", value: "\(result.wrong)", note: "−⅓ each")
            Figure(label: "Circle E · blank", value: "\(result.notAttempted) · \(result.blank)", note: "0 · −⅓ each")
            Figure(label: "Accuracy", value: Stats.accuracy(result.right, result.right + result.wrong), note: "of the answered")
        }
    }

    private func linesCard(_ paper: Paper, _ insights: MockInsights) -> some View {
        let exam = state.progress.exam
        let percent = insights.result.percent
        return Card {
            Text("Against the exam").font(Typeface.bold(15)).foregroundColor(palette.ink)
            if paper.isMock {
                mockTotal(paper, insights, Subjects.programmer, "Programmer", AnalysisPage.programmerCutoffMarks)
                mockTotal(paper, insights, Subjects.acp, "ACP", AnalysisPage.acpCutoffMarks)
            } else {
                percentLine("Qualifying marks", TestsPage.qualifyingPercent, percent)
                if exam != Subjects.acp {
                    percentLine("Programmer 2024 cut-off (general)", AnalysisPage.programmerCutoff, percent)
                }
                if exam != Subjects.programmer {
                    percentLine("ACP 2024 cut-off (general)", AnalysisPage.acpCutoff, percent)
                }
            }
            if insights.result.isDisqualified {
                Text("More than 10% of the questions had no circle. In the exam this means disqualification.")
                    .font(Typeface.semi(13)).foregroundColor(palette.wrongInk).padding(.top, 8)
            }
        }
    }

    @ViewBuilder
    private func mockTotal(_ paper: Paper, _ insights: MockInsights, _ exam: String, _ name: String, _ cutoff: Double) -> some View {
        let learnerExam = state.progress.exam
        if let partner = state.bank.mockPartner(paper, exam), learnerExam == Subjects.both || learnerExam == exam {
            if let other = state.progress.mocks[partner.id], other.submitted {
                let otherResult = Scoring.score(state.bank.asTaken(partner.id, other.questionIds), other.answers)
                let total = insights.result.marks + otherResult.marks
                let outOf = Double(insights.result.questions + otherResult.questions)
                Text("\(name), both papers: \(Scoring.marksText(total)) / \(Int(outOf))").font(Typeface.semi(14)).foregroundColor(palette.ink)
                    .padding(.top, 10)
                marksLine("Qualifying marks (general)", TestsPage.qualifyingPercent * outOf / 100, total)
                marksLine("Qualifying marks (SC/ST)", AnalysisPage.qualifyingScSt * outOf / 100, total)
                marksLine("\(name) 2024 cut-off (general)", cutoff, total)
            } else {
                Text("Take \(partner.title) to see your \(name) total against the cut-off.")
                    .font(Typeface.regular(13)).foregroundColor(palette.ink2).padding(.top, 8)
            }
        }
    }

    private func marksLine(_ label: String, _ line: Double, _ marks: Double) -> some View {
        let isReached = marks >= line - 0.005
        return HStack {
            Text(label).font(Typeface.regular(13)).foregroundColor(palette.ink2)
            Spacer()
            Text(Scoring.marksText((line * 100).rounded() / 100) + " · " + (isReached ? "reached" : Scoring.marksText(((line - marks) * 100).rounded() / 100) + " to go"))
                .font(Typeface.bold(13)).foregroundColor(isReached ? palette.correctInk : palette.wrongInk)
        }
        .padding(.top, 6)
    }

    private func percentLine(_ label: String, _ line: Double, _ percent: Double) -> some View {
        let isReached = percent >= line
        return HStack {
            Text(label).font(Typeface.regular(13)).foregroundColor(palette.ink2)
            Spacer()
            Text(String(format: "%.0f%% · ", line) + (isReached ? "reached" : String(format: "%.0f to go", (line - percent).rounded(.up))))
                .font(Typeface.bold(13)).foregroundColor(isReached ? palette.correctInk : palette.wrongInk)
        }
        .padding(.top, 8)
    }

    private var trendCard: some View {
        let percents = state.progress.submittedMocks.compactMap { test -> Double? in
            guard state.bank.paper(test.paper) != nil else { return nil }
            return Scoring.score(state.bank.asTaken(test.paper, test.questionIds), test.answers).percent
        }
        return Card {
            Text("Test by test").font(Typeface.bold(15)).foregroundColor(palette.ink)
            LineChart(values: percents).frame(height: 140).padding(.top, 10)
            if percents.count == 1 {
                Text("A line appears here after your next test.").font(Typeface.regular(12)).foregroundColor(palette.muted)
            }
        }
    }

    private func lessonsCard(_ insights: MockInsights, _ session: MockSession, _ count: Int) -> some View {
        let result = insights.result
        let hurried = insights.hurriedAnswers(AnalysisPage.hurriedSeconds)
        var lessons: [(String, String)] = []
        if result.blank > 0 {
            lessons.append(("\(result.blank) left without a circle.", " Each one cost a third of a mark. Fill E when you do not answer."))
        } else if hurried.wrong > 0 {
            lessons.append(("\(hurried.wrong) wrong in a hurry.",
                            " You gave \(hurried.hurried) answers in under \(AnalysisPage.hurriedSeconds) seconds. Read the whole question first."))
        } else if result.wrong > 0 {
            lessons.append(("Wrong answers cost \(Scoring.marksText(Double(result.wrong) / 3)) marks.",
                            " Guess only when you can rule out at least one option."))
        }
        if let slowest = insights.slowestPart(), let tally = insights.tally(slowest) {
            let seconds = insights.secondsByPart()[slowest] ?? 0
            let total = session.secs.reduce(0, +)
            let perQuestion = Double(seconds) / Double(tally.questions)
            let average = Double(total) / Double(count)
            if average >= Double(AnalysisPage.hurriedSeconds) {
                var text = String(format: " %.0f seconds a question, against %.0f on average.", perQuestion, average)
                if perQuestion >= AnalysisPage.slowFactor * average {
                    text += " Leave a long question and come back to it."
                }
                lessons.append(("Most time: \(partName(slowest, insights)).", text))
            }
        }
        let weakest = insights.weakestParts(2)
        if !weakest.isEmpty {
            let names = partName(weakest[0], insights) + (weakest.count > 1 ? " and " + partName(weakest[1], insights) : "")
            lessons.append((names + ".", " You lost the largest share of marks here. Start your practice with this."))
        }
        return Card {
            Text("What to learn from this test").font(Typeface.bold(15)).foregroundColor(palette.ink)
            ForEach(lessons, id: \.0) { lesson in
                (Text(lesson.0).font(Typeface.bold(14)) + Text(lesson.1).font(Typeface.regular(14)))
                    .foregroundColor(palette.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            }
        }
    }

    private func partName(_ part: String, _ insights: MockInsights) -> String {
        return insights.partsAreTopics ? part : Subjects.name(part)
    }

    private func partTable(_ insights: MockInsights, _ questions: [Question]) -> some View {
        let seconds = insights.secondsByPart()
        let weakest = insights.weakestParts(2)
        return Card(padding: 12) {
            Text(insights.partsAreTopics ? "By topic" : "By subject").font(Typeface.bold(15)).foregroundColor(palette.ink).padding(6)
            tableRow("", "Right", "Marks", "Min", palette.muted, true)
            ForEach(insights.parts, id: \.0) { part, tally in
                Divider()
                Button {
                    if insights.partsAreTopics {
                        state.practise(PracticeRequest(subject: questions[0].subjectCode, topic: part))
                    } else {
                        state.open(.topic(part))
                    }
                } label: {
                    // Only flag the weakest part when there is a real choice; with two parts both would be marked.
                    let isWeakest = insights.parts.count > 2 && weakest.contains(part)
                    tableRow(partName(part, insights) + (isWeakest ? "  · lost most marks" : ""), "\(tally.right)/\(tally.questions)",
                             Scoring.marksText(tally.marks), "\(Int((Double(seconds[part] ?? 0) / 60).rounded()))",
                             isWeakest ? palette.wrongInk : palette.ink, false)
                }
                .buttonStyle(RowButton())
                .help("Practise this part")
            }
        }
    }

    private func tableRow(_ name: String, _ right: String, _ marks: String, _ minutes: String, _ colour: Color, _ isHead: Bool) -> some View {
        let font = isHead ? Typeface.bold(12) : Typeface.regular(13)
        return HStack {
            Text(name).font(Typeface.semi(13)).foregroundColor(colour).frame(maxWidth: .infinity, alignment: .leading)
            Text(right).font(font).foregroundColor(isHead ? palette.muted : palette.ink).frame(width: 70, alignment: .trailing)
            Text(marks).font(font).foregroundColor(isHead ? palette.muted : palette.ink).frame(width: 70, alignment: .trailing)
            Text(minutes).font(font).foregroundColor(isHead ? palette.muted : palette.ink).frame(width: 50, alignment: .trailing)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 7)
    }

    private func formatCard(_ insights: MockInsights) -> some View {
        let formats = insights.byFormat()
        return Card {
            Text("Accuracy by type of question").font(Typeface.bold(15)).foregroundColor(palette.ink)
            if formats.isEmpty {
                Text("No question was answered.").font(Typeface.regular(13)).foregroundColor(palette.muted).padding(.top, 9)
            }
            ForEach(formats, id: \.0) { format, right, answered in
                HStack(spacing: 10) {
                    Text(format.label).font(Typeface.regular(13)).foregroundColor(palette.ink2).frame(width: 160, alignment: .leading)
                    Bar(fraction: Double(right) / Double(answered), height: 8)
                    Text("\(right)/\(answered)").font(Typeface.bold(13)).foregroundColor(palette.ink).frame(width: 60, alignment: .trailing)
                }
                .padding(.top, 9)
            }
        }
    }

    @ViewBuilder
    private func actions(_ insights: MockInsights, _ questions: [Question], _ session: MockSession) -> some View {
        let wrongIds = questions.indices.filter { Scoring.outcome(questions[$0], session.answers[$0]) == .wrong }.map { questions[$0].id }
        let current = filter >= 0 ? filter : (wrongIds.isEmpty ? 2 : 0)
        HStack(spacing: 8) {
            Button(isShowingSolutions ? "Hide solutions" : "Show solutions") { isShowingSolutions.toggle() }
                .buttonStyle(.bordered)
            Spacer()
            if !wrongIds.isEmpty {
                Button("Solve the \(wrongIds.count) wrong ones again") {
                    state.practise(PracticeRequest(ids: wrongIds, title: "Mistakes of this test", size: wrongIds.count))
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.brand)
            }
        }
        .controlSize(.large)
        if isShowingSolutions {
            HStack(spacing: 8) {
                ForEach(Array(["Wrong", "Left out", "All"].enumerated()), id: \.offset) { index, name in
                    Chip(text: name, isOn: index == current) { filter = index }
                }
            }
            let shown = questions.indices.filter { index in
                let outcome = Scoring.outcome(questions[index], session.answers[index])
                switch current {
                case 0: return outcome == .wrong
                case 1: return outcome == .blank || outcome == .notAttempted
                default: return true
                }
            }
            if shown.isEmpty {
                Text("No questions in this group.").font(Typeface.regular(14)).foregroundColor(palette.muted)
            }
            ForEach(shown, id: \.self) { index in
                solution(questions[index], index, session.answers[index])
            }
        }
    }

    private func solution(_ question: Question, _ place: Int, _ answer: Int) -> some View {
        let outcome = Scoring.outcome(question, answer)
        let yours: String
        switch outcome {
        case .blank: yours = "Blank"
        case .notAttempted: yours = "Circle E"
        case .right: yours = "Right: " + Question.letter(answer)
        case .wrong: yours = "Wrong: " + Question.letter(answer)
        }
        let isRight = outcome == .right
        return Card {
            HStack {
                Text("Question \(question.number > 0 ? question.number : place + 1)").font(Typeface.bold(12)).foregroundColor(palette.muted)
                Spacer()
                Tag(text: yours, background: isRight ? palette.correctBg : palette.wrongBg, foreground: isRight ? palette.correctInk : palette.wrongInk)
            }
            RichText(text: question.text, size: 15).padding(.top, 8)
            ForEach(question.rightOptions, id: \.self) { option in
                HStack(alignment: .top, spacing: 8) {
                    Text(Question.letter(option) + ".").font(Typeface.bold(15)).foregroundColor(palette.correctInk)
                    OptionText(text: question.options[option])
                }
                .padding(.top, 8)
            }
            Explanation(question: question).padding(.top, 6)
        }
    }
}

/// A plain line chart of test results in percent, with a dot and a label on each point.
struct LineChart: View {
    @Environment(\.palette) private var palette
    let values: [Double]

    var body: some View {
        GeometryReader { geometry in
            let low = min(0, values.min() ?? 0), high = max(100, values.max() ?? 100)
            let width = geometry.size.width, height = geometry.size.height - 34
            let point: (Int) -> CGPoint = { index in
                let x = values.count == 1 ? width / 2 : 20 + (width - 40) * CGFloat(index) / CGFloat(values.count - 1)
                let y = 16 + height * CGFloat((high - values[index]) / (high - low))
                return CGPoint(x: x, y: y)
            }
            ZStack(alignment: .topLeading) {
                ForEach([0.0, 40, 100], id: \.self) { mark in
                    let y = 16 + height * CGFloat((high - mark) / (high - low))
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: width, y: y))
                    }
                    .stroke(mark == 40 ? palette.saffron.opacity(0.6) : palette.lineSoft, style: StrokeStyle(lineWidth: 1, dash: mark == 40 ? [4, 3] : []))
                }
                if values.count > 1 {
                    Path { path in
                        path.move(to: point(0))
                        for index in 1..<values.count {
                            path.addLine(to: point(index))
                        }
                    }
                    .stroke(palette.brand, lineWidth: 2)
                }
                ForEach(values.indices, id: \.self) { index in
                    let at = point(index)
                    Circle().fill(palette.brand).frame(width: 8, height: 8).position(at)
                    Text("\(Int(values[index].rounded()))%").font(Typeface.bold(11)).foregroundColor(palette.ink)
                        .position(x: at.x, y: at.y - 13)
                    if values.count <= 12 {
                        Text("Test \(index + 1)").font(Typeface.regular(11)).foregroundColor(palette.muted)
                            .position(x: at.x, y: geometry.size.height - 6)
                    }
                }
            }
        }
    }
}
