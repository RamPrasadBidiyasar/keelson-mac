import SwiftUI

/// One row of the Subjects table.
private struct SubjectRow: Identifiable {
    let id: String
    let name: String
    let questions: Int
    let topics: Int
    let mastery: Double
    let tries: Int
    let right: Int
    let share: Int

    var masteryPercent: Int { Int((mastery * 100).rounded()) }
    var accuracy: Double { tries == 0 ? -1 : Double(right) / Double(tries) }
}

/// One row of a topic table.
private struct TopicRow: Identifiable {
    let id: String
    let subject: String
    let questions: Int
    let status: String
    let level: Int
}

/// Subjects: a sortable table of the subjects; the toolbar's search finds topics. Double-click opens a subject.
struct SubjectsPage: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    @State private var query = ""
    @State private var selection: String?
    @State private var order = [KeyPathComparator(\SubjectRow.share, order: .reverse)]

    var body: some View {
        let _ = state.version
        let bank = state.bank
        let codes = bank.subjects(state.progress.exam)
        let wanted = query.trimmingCharacters(in: .whitespaces).lowercased()
        Group {
            if wanted.isEmpty {
                Page {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 16)], spacing: 16) {
                        ForEach(codes, id: \.self) { code in
                            SubjectCard(code: code)
                        }
                    }
                }
            } else {
                topicResults(codes, wanted)
            }
        }
        .navigationTitle("Subjects")
        .navigationSubtitle("\(grouped(codes.reduce(0) { $0 + bank.bySubject($1).count })) questions · \(codes.count) subjects")
        .searchable(text: $query, placement: .toolbar, prompt: "Find a topic")
    }

    private func subjectTable(_ codes: [String]) -> some View {
        let rows = codes.map { code -> SubjectRow in
            let questions = state.bank.bySubject(code)
            let totals = Stats.attempts(questions, state.progress)
            return SubjectRow(id: code, name: Subjects.name(code), questions: questions.count, topics: state.bank.topics(code).count,
                              mastery: PracticeSet.mastery(questions, state.progress), tries: totals.tries, right: totals.right,
                              share: Subjects.examShare(code))
        }.sorted(using: order)
        return Table(rows, selection: $selection, sortOrder: $order) {
            TableColumn("Subject", value: \.name) { row in
                Text(row.name).fontWeight(.medium)
            }
            .width(min: 220, ideal: 300)
            TableColumn("In exam", value: \.share) { row in
                Text("\(row.share) questions").foregroundColor(palette.ink2)
            }
            .width(min: 80, ideal: 100)
            TableColumn("Questions", value: \.questions) { row in
                Text(grouped(row.questions)).monospacedDigit()
            }
            .width(min: 70, ideal: 80)
            TableColumn("Topics", value: \.topics) { row in
                Text("\(row.topics)").monospacedDigit()
            }
            .width(min: 50, ideal: 60)
            TableColumn("Mastery", value: \.mastery) { row in
                HStack(spacing: 8) {
                    Bar(fraction: row.mastery, color: row.tries > 0 && row.masteryPercent < 40 ? palette.weak : palette.brand, height: 4)
                        .frame(width: 90)
                    Text(row.tries == 0 ? "—" : "\(row.masteryPercent)%").monospacedDigit().foregroundColor(palette.ink2)
                }
            }
            .width(min: 130, ideal: 150)
            TableColumn("Right", value: \.accuracy) { row in
                Text(Stats.accuracy(row.right, row.tries)).monospacedDigit().foregroundColor(palette.ink2)
            }
            .width(min: 50, ideal: 60)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .contextMenu(forSelectionType: String.self) { items in
            if let code = items.first {
                Button("Open \(Subjects.label(code))") { state.open(.topic(code)) }
                Button("Read the notes") { state.notesFor(code, nil) }
            }
        } primaryAction: { items in
            if let code = items.first { state.open(.topic(code)) }
        }
    }

    private func topicResults(_ codes: [String], _ wanted: String) -> some View {
        var rows: [TopicRow] = []
        for code in codes {
            for topic in state.bank.topics(code) where topic.lowercased().contains(wanted) {
                rows.append(TopicRow(id: code + "/" + topic, subject: code, questions: state.bank.byTopic(code, topic).count, status: "", level: 0))
            }
        }
        return Table(rows) {
            TableColumn("Topic") { row in Text(String(row.id.split(separator: "/", maxSplits: 1)[1])) }
            TableColumn("Subject") { row in Text(Subjects.label(row.subject)).foregroundColor(palette.ink2) }
            TableColumn("Questions") { row in Text("\(row.questions)").monospacedDigit() }
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .contextMenu(forSelectionType: String.self) { _ in
        } primaryAction: { items in
            if let id = items.first, let row = rows.first(where: { $0.id == id }) {
                let topic = String(row.id.split(separator: "/", maxSplits: 1)[1])
                state.practise(PracticeRequest(subject: row.subject, topic: topic))
            }
        }
        .overlay {
            if rows.isEmpty {
                Text("“\(query)” matches no topic").font(.system(size: 13)).foregroundColor(palette.muted)
            }
        }
    }
}

/// One subject: the practice mode in the toolbar, a table of its topics with their 0–5 level, and Start. Double-click a
/// topic to practise it; Start practises the selected topic or, with none selected, the whole subject.
struct TopicPage: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    let subject: String
    @State private var mode = "learn"
    @State private var selection: String?

    private static let modes = [
        ("learn", "Learn", "Explanation after each answer, no timer"),
        ("timed", "Timed 20", "72 seconds a question, explanations at the end"),
        ("hard", "Hard ones", "Only questions of the highest level"),
        ("past", "Past papers", "Real RPSC questions, 2011 to 2024"),
    ]
    private static let pastCap = 50

    var body: some View {
        let _ = state.version
        let bank = state.bank
        let progress = state.progress
        let share = Subjects.examShare(subject)
        let rows = bank.topics(subject).map { topicRow($0) }
        let mastery = Int((PracticeSet.mastery(bank.bySubject(subject), progress) * 100).rounded())
        VStack(alignment: .leading, spacing: 0) {
            let look = SubjectLook.of(subject)
            let info = StudyGuide.state(bank, progress, state.notes, subject)
            HStack(spacing: 16) {
                SubjectIcon(code: subject, size: 52, filled: true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(Subjects.name(subject)).font(.system(size: 20, weight: .bold)).foregroundColor(palette.ink)
                    Text(TopicPage.modes.first { $0.0 == mode }.map { $0.1 + ": " + $0.2 } ?? "")
                        .font(.system(size: 12)).foregroundColor(palette.ink2)
                }
                Spacer()
                HStack(spacing: 22) {
                    headStat("\(info.seenPercent)%", "done")
                    headStat(info.accuracy, "right")
                    headStat("\(info.chaptersRead)/\(info.chapters)", "chapters read")
                    Ring(fraction: Double(mastery) / 100, color: look.color(palette), track: look.wash(palette), lineWidth: 6, size: 58) {
                        VStack(spacing: -2) {
                            Text("\(mastery)").font(.system(size: 16, weight: .bold, design: .rounded)).foregroundColor(palette.ink)
                            Text("mastery").font(.system(size: 7)).foregroundColor(palette.muted)
                        }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
            .background(look.wash(palette).opacity(0.7))
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 14)], alignment: .leading, spacing: 14) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { number, row in
                        TopicCard(subject: subject, number: number + 1, topic: row.id, questions: row.questions, status: row.status,
                                  level: row.level, isCurrent: row.status == "In progress") {
                            start(row.id)
                        }
                    }
                }
                .padding(20)
            }
        }
        .background(palette.paper)
        .navigationTitle(Subjects.label(subject))
        .navigationSubtitle("\(grouped(bank.bySubject(subject).count)) questions · \(rows.count) topics" + (share > 0 ? " · about \(share) in the exam" : ""))
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Mode", selection: $mode) {
                    ForEach(TopicPage.modes, id: \.0) { item in
                        Text(item.1).tag(item.0)
                    }
                }
                .pickerStyle(.segmented)
                .help("How to practise")
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    state.notesFor(subject, nil)
                } label: {
                    Label("Notes", systemImage: "book")
                }
                .help("Read the notes of this subject")
                Button(ctaLabel) { start(nil) }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.brand)
                    .keyboardShortcut(.defaultAction)
                    .help("Practise the whole subject; click a topic card to practise one topic")
            }
        }
    }

    private func headStat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundColor(palette.ink)
            Text(label).font(.system(size: 10)).foregroundColor(palette.muted)
        }
    }

    private var ctaLabel: String {
        switch mode {
        case "timed": return "Start timed · \(PracticeSet.timedSize)"
        case "hard": return "Start · \(PracticeSet.size)"
        case "past":
            let count = min(TopicPage.pastCap, PracticeSet.build(state.bank.bySubject(subject), state.progress, size: TopicPage.pastCap,
                                                                 mode: .pastOnly, now: nowMs()).count)
            return "Start · \(count)"
        default: return "Start · \(PracticeSet.size)"
        }
    }

    private func topicRow(_ topic: String) -> TopicRow {
        let progress = state.progress
        let questions = state.bank.byTopic(subject, topic)
        let count = PracticeSet.available(questions, progress).count
        let totals = Stats.attempts(questions, progress)
        let status: String
        if subject == progress.lastSubject && topic == progress.lastTopic {
            status = "In progress"
        } else if totals.tries == 0 {
            status = "Not started"
        } else {
            status = Stats.accuracy(totals.right, totals.tries) + " right"
        }
        let level = totals.tries == 0 ? 0 : PracticeSet.level(PracticeSet.mastery(questions, progress))
        return TopicRow(id: topic, subject: subject, questions: count, status: status, level: level)
    }

    /// Starts practice in the chosen mode, for one topic or the whole subject.
    private func start(_ topic: String?) {
        var request = PracticeRequest(subject: subject, topic: topic)
        switch mode {
        case "timed": request.timed = true
        case "hard": request.mode = .hardOnly
        case "past":
            request.mode = .pastOnly
            request.size = TopicPage.pastCap
        default: break
        }
        state.practise(request)
    }
}

/// A label with its icon after the text.
struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.title
            configuration.icon
        }
    }
}

/// One subject on the Subjects page: its icon and colour, mastery ring, figures, weakest topic and actions.
struct SubjectCard: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    let code: String
    @State private var isHovered = false

    var body: some View {
        let _ = state.version
        let questions = state.bank.bySubject(code)
        let progress = state.progress
        let mastery = PracticeSet.mastery(questions, progress)
        let subject = StudyGuide.state(state.bank, progress, state.notes, code)
        let look = SubjectLook.of(code)
        let weak = Weakest.topic(state.bank, progress, 5)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                SubjectIcon(code: code, size: 44, filled: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Subjects.name(code)).font(.system(size: 14, weight: .semibold)).foregroundColor(palette.ink)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Text("\(subject.share) questions in the exam").font(.system(size: 11)).foregroundColor(palette.muted).lineLimit(1)
                }
                Spacer(minLength: 4)
                Ring(fraction: mastery, color: look.color(palette), track: look.wash(palette), lineWidth: 6, size: 54) {
                    VStack(spacing: -2) {
                        Text("\(Int((mastery * 100).rounded()))").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundColor(palette.ink)
                        Text("mastery").font(.system(size: 7)).foregroundColor(palette.muted)
                    }
                }
            }
            HStack(spacing: 0) {
                stat(grouped(questions.count), "questions")
                stat("\(subject.seenPercent)%", "done")
                stat(subject.accuracy, "right")
                stat("\(subject.chaptersRead)/\(subject.chapters)", "read")
            }
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(look.wash(palette).opacity(0.6)))
            if let weak = weak, weak.subject == code {
                Label("Weak: \(weak.topic) · \(weak.accuracy) right", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11)).foregroundColor(palette.weak).lineLimit(1)
            } else {
                Label("\(state.bank.topics(code).count) topics", systemImage: "list.bullet")
                    .font(.system(size: 11)).foregroundColor(palette.muted)
            }
            HStack(spacing: 8) {
                Button("Open topics") { state.open(.topic(code)) }
                    .buttonStyle(.borderedProminent)
                    .tint(look.color(palette))
                Button("Notes") { state.notesFor(code, nil) }
                    .buttonStyle(.bordered)
                Spacer()
                Button {
                    state.practise(PracticeRequest(subject: code))
                } label: {
                    Label("Practise 10", systemImage: "play.fill")
                }
                .buttonStyle(.bordered)
                .help("Ten questions of this subject, new ones first")
            }
        }
        .padding(18)
        .raised(radius: 14, fill: isHovered ? palette.hover : nil)
        .onHover { isHovered = $0 }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { state.open(.topic(code)) }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundColor(palette.ink).monospacedDigit()
            Text(label).font(.system(size: 10)).foregroundColor(palette.muted)
        }
        .frame(maxWidth: .infinity)
    }
}

/// One topic of a subject: its number, name, level 0–5, how it is going, and a click to practise it in the chosen mode.
private struct TopicCard: View {
    @Environment(\.palette) private var palette
    let subject: String
    let number: Int
    let topic: String
    let questions: Int
    let status: String
    let level: Int
    let isCurrent: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        let look = SubjectLook.of(subject)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    Text("\(number)").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundColor(look.color(palette))
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(look.wash(palette)))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(topic).font(.system(size: 13, weight: .semibold)).foregroundColor(palette.ink)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                        Text("\(questions) questions").font(.system(size: 11)).foregroundColor(palette.muted)
                    }
                    Spacer(minLength: 0)
                    if isCurrent {
                        Text("In progress").font(.system(size: 10, weight: .semibold)).foregroundColor(palette.saffronInk)
                            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(palette.saffronBg))
                    }
                }
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    HStack(spacing: 3) {
                        ForEach(0..<5, id: \.self) { dot in
                            Capsule().fill(dot < level ? look.color(palette) : look.wash(palette)).frame(width: 22, height: 6)
                        }
                    }
                    Text("Level \(level)").font(.system(size: 10, weight: .semibold, design: .rounded)).foregroundColor(palette.ink2)
                    Spacer()
                    Text(isCurrent ? "" : status).font(.system(size: 11)).foregroundColor(palette.muted)
                    Image(systemName: "play.circle.fill").font(.system(size: 18))
                        .foregroundColor(isHovered ? look.color(palette) : look.color(palette).opacity(0.55))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .raised(radius: 14, fill: isHovered ? palette.hover : nil)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Practise “\(topic)”")
    }
}
