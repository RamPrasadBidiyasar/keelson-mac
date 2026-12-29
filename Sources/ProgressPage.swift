import SwiftUI

/// Progress: readiness, every subject, the streak calendar, XP bars, totals and the next milestones.
struct ProgressPage: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    @State private var isMonth = false

    private static let weekdays = ["M", "T", "W", "T", "F", "S", "S"]

    var body: some View {
        let _ = state.version
        let progress = state.progress
        let bank = state.bank
        let _ = Plan.syncAutoGoal(progress, bank.all)
        let today = Day().epochDay
        Page {
            totals(progress, bank)
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 12) {
                    readiness(progress, bank)
                    streak(progress, today)
                    milestones(progress, bank)
                }
                .frame(maxWidth: .infinity)
                VStack(spacing: 12) {
                    subjects(progress, bank)
                    xp(progress, today)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Progress")
        .navigationSubtitle("How every subject and test is going")
    }

    private func percent(_ session: MockSession) -> Double {
        return Scoring.score(state.bank.asTaken(session.paper, session.questionIds), session.answers).percent
    }

    private func readiness(_ progress: Progress, _ bank: Bank) -> some View {
        let coverage = Weakest.coverage(bank, progress)
        let totals = Stats.attempts(bank.all, progress)
        let accuracy: Double? = totals.tries == 0 ? nil : Double(totals.right) / Double(totals.tries)
        let done = progress.submittedMocks
        let last = done.suffix(3)
        let average: Double? = last.isEmpty ? nil : last.map(percent).reduce(0, +) / Double(last.count)
        let score = ProgressStats.readiness(Double(coverage) / 100, accuracy, average)
        var line = "Syllabus \(coverage)% · accuracy \(Stats.accuracy(totals.right, totals.tries))"
        if let average = average {
            line += " · last " + (last.count == 1 ? "test" : "\(last.count) tests, average") + " \(Int(average.rounded()))%"
        }
        return Card {
            HStack(spacing: 18) {
                Ring(fraction: Double(score) / 100, color: palette.brand, track: palette.lineSoft) {
                    VStack(spacing: -2) {
                        Text("\(score)").font(.system(size: 17, weight: .semibold)).foregroundColor(palette.ink)
                        Text("/ 100").font(Typeface.regular(11)).foregroundColor(palette.muted)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Exam readiness").font(Typeface.bold(18)).foregroundColor(palette.ink)
                    Text(line).font(Typeface.regular(13)).foregroundColor(palette.ink2)
                    if done.count >= 2 {
                        let change = Int((percent(done[done.count - 1]) - percent(done[done.count - 2])).rounded())
                        Text(change == 0 ? "Same score as the test before" : (change > 0 ? "▲ " : "▼ ") + "\(abs(change))% against the test before")
                            .font(Typeface.bold(13)).foregroundColor(change == 0 ? palette.ink2 : change > 0 ? palette.correctInk : palette.wrongInk)
                    } else {
                        let week = ProgressStats.xpByWeek(progress, Day().epochDay, 1)[0]
                        if week > 0 {
                            Text("This week \(week) XP").font(Typeface.bold(13)).foregroundColor(palette.correctInk)
                        }
                    }
                    Text("70% is the syllabus done, weighted by accuracy; 30% your last tests.")
                        .font(Typeface.regular(12)).foregroundColor(palette.muted).padding(.top, 2)
                }
                Spacer()
            }
        }
    }

    private func subjects(_ progress: Progress, _ bank: Bank) -> some View {
        Card(padding: 12) {
            Text("Progress by subject").font(Typeface.bold(18)).foregroundColor(palette.ink).padding(.horizontal, 6)
            Text("More exam questions first · click to practise").font(Typeface.regular(13)).foregroundColor(palette.muted)
                .padding(.horizontal, 6).padding(.bottom, 6)
            ForEach(StudyGuide.subjects(bank, progress, state.notes), id: \.code) { subject in
                let look = SubjectLook.of(subject.code)
                Button {
                    state.open(.topic(subject.code))
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                    SubjectIcon(code: subject.code, size: 30)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(Subjects.label(subject.code)).font(Typeface.bold(15)).foregroundColor(palette.ink)
                            Spacer()
                            Text("\(subject.seenPercent)% done").font(Typeface.bold(13)).foregroundColor(subject.seen == 0 ? palette.muted : palette.ink)
                        }
                        Bar(fraction: Double(subject.seenPercent) / 100, color: look.color(palette), track: look.wash(palette), height: 6)
                        Text("Exam: \(subject.share) questions · right \(subject.accuracy)"
                             + (subject.chapters > 0 ? " · chapters read \(subject.chaptersRead)/\(subject.chapters)" : ""))
                            .font(Typeface.regular(12)).foregroundColor(palette.muted)
                    }
                    }
                    .padding(.horizontal, 6).padding(.vertical, 8)
                }
                .buttonStyle(RowButton())
            }
        }
    }

    private func streak(_ progress: Progress, _ today: Int64) -> some View {
        let cells = ProgressStats.calendar(progress, today)
        let start = ProgressStats.calendarStart(today)
        return Card {
            HStack {
                Text("Streak").font(Typeface.bold(15)).foregroundColor(palette.ink)
                Spacer()
                (Text("\(progress.streak(today))").font(Typeface.bold(13)).foregroundColor(palette.saffronInk)
                    + Text(" now  ").font(Typeface.regular(13)).foregroundColor(palette.ink2)
                    + Text("\(ProgressStats.longestStreak(progress))").font(Typeface.bold(13)).foregroundColor(palette.ink)
                    + Text(" longest").font(Typeface.regular(13)).foregroundColor(palette.ink2))
            }
            let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(0..<7, id: \.self) { index in
                    Text(ProgressPage.weekdays[index]).font(Typeface.regular(11)).foregroundColor(palette.muted)
                }
                ForEach(0..<35, id: \.self) { index in
                    let day = start + Int64(index)
                    calendarCell(Day(epochDay: day).day, cells[index], day == today)
                }
            }
            .padding(.top, 10)
            HStack(spacing: 14) {
                legend(palette.brand, "Goal met")
                legend(palette.softBar, "Some practice")
                legend(palette.saffron, "Today")
            }
            .padding(.top, 10)
        }
    }

    private func calendarCell(_ number: Int, _ cell: ProgressStats.Cell, _ isToday: Bool) -> some View {
        let fill: Color, ink: Color
        switch cell {
        case .met: (fill, ink) = (palette.brand, palette.card)
        case .some: (fill, ink) = (palette.softBar, palette.ink)
        case .future: (fill, ink) = (Color.clear, palette.disabledInk)
        case .none: (fill, ink) = (palette.calendarEmpty, palette.disabledInk)
        }
        return Text("\(number)").font(Typeface.semi(11)).foregroundColor(ink)
            .frame(maxWidth: .infinity, minHeight: 30)
            .background(RoundedRectangle(cornerRadius: 7).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(isToday && cell != .met ? palette.saffron : cell == .future ? palette.buttonLine : Color.clear,
                                                              style: StrokeStyle(lineWidth: 1.5, dash: cell == .future && !isToday ? [4, 3] : [])))
    }

    private func legend(_ colour: Color, _ label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3).fill(colour).frame(width: 12, height: 12)
            Text(label).font(Typeface.regular(12)).foregroundColor(palette.ink2)
        }
    }

    private func xp(_ progress: Progress, _ today: Int64) -> some View {
        let values: [Int]
        let labels: [String]
        var note: String
        if !isMonth {
            values = ProgressStats.xpByDay(progress, today, 7)
            labels = (0..<7).map { ProgressPage.weekdays[Day(epochDay: today - 6 + Int64($0)).weekday - 1] }
            let weeks = ProgressStats.xpByWeek(progress, today, 2)
            note = "This week \(weeks[1]) XP"
            if weeks[0] > 0 {
                let change = Int((Double(weeks[1] - weeks[0]) * 100 / Double(weeks[0])).rounded())
                note += " · against last week: \(abs(change))% " + (change >= 0 ? "more" : "less")
            }
        } else {
            values = ProgressStats.xpByWeek(progress, today, 4)
            labels = (0..<4).map { Day(epochDay: today - 27 + Int64($0 * 7)).dayAndMonth }
            note = "Last 4 weeks: \(values.reduce(0, +)) XP"
        }
        let most = max(1, values.max() ?? 1)
        return Card {
            HStack {
                Text("XP").font(Typeface.bold(15)).foregroundColor(palette.ink)
                Spacer()
                Picker("", selection: $isMonth) {
                    Text("7 days").tag(false)
                    Text("4 weeks").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 160)
            }
            Text(note).font(Typeface.regular(13)).foregroundColor(palette.ink2).padding(.top, 4)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(values.indices, id: \.self) { index in
                    VStack(spacing: 4) {
                        Text("\(values[index])").font(Typeface.semi(10)).foregroundColor(palette.muted)
                        UnevenBar(colour: index == values.count - 1 ? palette.brand : palette.softBar)
                            .frame(height: max(3, 150 * CGFloat(values[index]) / CGFloat(most)))
                        Text(labels[index]).font(Typeface.regular(11)).foregroundColor(palette.muted).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 200, alignment: .bottom)
            .padding(.top, 8)
        }
    }

    private func totals(_ progress: Progress, _ bank: Bank) -> some View {
        let seconds = progress.days.values.reduce(0) { $0 + $1.secs }
        let time = seconds >= 3600 ? "\(seconds / 3600) hours" : "\(seconds / 60) min"
        return HStack(spacing: 10) {
            tile(grouped(Stats.solved(bank.all, progress)), "questions solved (of \(grouped(bank.all.count)))")
            tile(time, "total practice time")
            tile("\(progress.totalXp)", "XP in all")
        }
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(Typeface.bold(22)).foregroundColor(palette.ink)
            Text(label).font(Typeface.regular(12)).foregroundColor(palette.muted)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(palette.card))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.line, lineWidth: 0.5))
    }

    private func milestones(_ progress: Progress, _ bank: Bank) -> some View {
        let solved = Stats.solved(bank.all, progress)
        let next = ProgressStats.nextMilestone(solved, bank.all.count)
        let tests = bank.papers(progress.exam).count
        return Card {
            Text("Next milestones").font(Typeface.bold(15)).foregroundColor(palette.ink)
            milestone("Solve \(grouped(next)) questions", "\(grouped(solved)) / \(grouped(next))", Double(solved) / Double(max(1, next)))
            milestone("Take all \(tests) tests", "\(progress.mocksDone) / \(tests)", Double(progress.mocksDone) / Double(max(1, tests)))
        }
    }

    private func milestone(_ title: String, _ value: String, _ fraction: Double) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).font(Typeface.semi(14)).foregroundColor(palette.ink)
                Spacer()
                Text(value).font(Typeface.bold(13)).foregroundColor(palette.ink2)
            }
            Bar(fraction: fraction, height: 6)
        }
        .padding(.top, 10)
    }
}

/// A bar with round top corners and small bottom ones.
private struct UnevenBar: View {
    let colour: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 5).fill(colour)
    }
}
