import SwiftUI

/// Revision: the due wrong questions first, then today's flashcards on the 1-3-7-21 ladder.
struct RevisionPage: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    @State private var deck: [Question] = []
    @State private var index = 0
    @State private var good = 0
    @State private var rated = 0
    @State private var isFlipped = false
    @State private var isReplay = false
    @State private var isReady = false

    var body: some View {
        let _ = state.version
        let wrongDue = RevisionDeck.wrongMcqsDue(state.bank, state.progress, nowMs())
        Page {
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Flashcards").font(.system(size: 15, weight: .semibold)).foregroundColor(palette.ink)
                        Spacer()
                        Text(deck.isEmpty ? "none today" : "card \(min(index + 1, deck.count)) of \(deck.count)")
                            .font(.system(size: 11)).foregroundColor(palette.muted)
                    }
                    Bar(fraction: deck.isEmpty ? 1 : min(1, Double(index) / Double(deck.count)), height: 4)
                    if isReady {
                        if index < deck.count {
                            card(deck[index])
                        } else {
                            finished(wrongDue)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 12) {
                    todayCard
                    mistakesCard(wrongDue)
                    ladder
                }
                .frame(width: 300)
            }
        }
        .navigationTitle("Revision")
        .navigationSubtitle("1-3-7-21 day ladder")
        .onAppear {
            if !isReplay || index >= deck.count {
                deck = RevisionDeck.today(state.bank, state.progress, nowMs())
                index = 0
                good = 0
                rated = 0
                isReplay = false
            }
            isFlipped = false
            isReady = true
        }
    }

    private func card(_ question: Question) -> some View {
        VStack(spacing: 12) {
            Button {
                withAnimation(.easeInOut(duration: 0.3)) { isFlipped.toggle() }
            } label: {
                ZStack {
                    face(question, back: false).opacity(isFlipped ? 0 : 1)
                    face(question, back: true).opacity(isFlipped ? 1 : 0)
                        .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                }
                .rotation3DEffect(.degrees(isFlipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])
            if isFlipped {
                let card = state.progress.revision[question.id]
                let goodDays = Ladder.gapDays(card, .good)
                HStack(spacing: 10) {
                    rateButton("Forgot", "tomorrow", palette.wrongInk, "1", .again)
                    rateButton("Hard", "\(Ladder.hardDays) days later", palette.saffronInk, "2", .hard)
                    rateButton("Knew it", goodDays == 0 ? "known" : "\(goodDays) days later", palette.correctInk, "3", .good)
                }
            } else {
                Text("Think of the answer first, then turn the card (space)").font(.system(size: 11)).foregroundColor(palette.muted)
            }
        }
    }

    private func face(_ question: Question, back: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if back {
                RichText.inline(question.text, font: .system(size: 13), smallFont: .system(size: 10))
                    .foregroundColor(palette.ink2).fixedSize(horizontal: false, vertical: true)
                Text("Answer").font(.system(size: 11, weight: .semibold)).foregroundColor(palette.brand).padding(.top, 6)
                RichText.inline(question.back, font: .system(size: 24, weight: .semibold), smallFont: .system(size: 15, weight: .semibold))
                    .foregroundColor(palette.ink).fixedSize(horizontal: false, vertical: true)
                if !question.explanation.isEmpty {
                    Divider().padding(.vertical, 4)
                    Text(question.explanation).font(.system(size: 13)).foregroundColor(palette.body).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            } else {
                HStack(spacing: 8) {
                    SubjectIcon(code: question.subjectCode, size: 24)
                    Text(Subjects.label(question.subjectCode) + " · " + question.topic).font(.system(size: 12, weight: .medium)).foregroundColor(palette.ink2)
                        .lineLimit(1)
                    Spacer()
                    Text("\(index + 1) / \(deck.count)").font(Typeface.bold(12)).foregroundColor(palette.muted)
                }
                Spacer(minLength: 0)
                RichText.inline(question.text, font: .system(size: 22, weight: .semibold), smallFont: .system(size: 14, weight: .semibold))
                    .foregroundColor(palette.ink).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text("Click to see the answer").font(.system(size: 12)).foregroundColor(palette.brand).frame(maxWidth: .infinity)
            }
        }
        .padding(26)
        .frame(maxWidth: .infinity, minHeight: 320, alignment: .topLeading)
        .raised(radius: 16, fill: back ? palette.brandBg : nil)
    }

    private func rateButton(_ label: String, _ sub: String, _ color: Color, _ key: String, _ rating: Rating) -> some View {
        Button {
            rate(rating)
        } label: {
            VStack(spacing: 0) {
                Text(label).font(.system(size: 13, weight: .medium)).foregroundColor(color)
                Text(sub + " · " + key).font(.system(size: 10)).foregroundColor(palette.muted)
            }
            .frame(width: 130)
            .padding(.vertical, 2)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .keyboardShortcut(KeyEquivalent(Character(key)), modifiers: [])
    }

    private func rate(_ rating: Rating) {
        let question = deck[index]
        if !isReplay {
            state.progress.rate(question.id, rating, nowMs())
            state.changed()
        }
        rated += 1
        if rating == .good { good += 1 }
        isFlipped = false
        index += 1
    }

    private func finished(_ wrongDue: Int) -> some View {
        let none = deck.isEmpty
        let wrongLine = wrongDue > 0 ? " · \(wrongDue) wrong questions are waiting in practice." : ""
        let more = RevisionDeck.extraNew(state.bank, state.progress, 10)
        return Card(padding: 20) {
            VStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 28)).foregroundColor(palette.correct)
                Text(none ? "No cards today" : "Today's cards are done").font(.system(size: 15, weight: .semibold)).foregroundColor(palette.ink)
                Text(none ? "New cards come tomorrow." + wrongLine : "\(good) cards known, \(rated - good) will be back soon." + wrongLine)
                    .font(.system(size: 12)).foregroundColor(palette.ink2).multilineTextAlignment(.center)
                HStack(spacing: 8) {
                if !more.isEmpty {
                    Button("\(more.count) more new cards") {
                        isReplay = false
                        deck = more
                        index = 0
                        good = 0
                        rated = 0
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.brand)
                }
                if !none {
                    Button("Show again") {
                        isReplay = true
                        index = 0
                        good = 0
                        rated = 0
                    }
                    .buttonStyle(.bordered)
                }
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// Today's cards: how many are left, known and coming back, by subject.
    private var todayCard: some View {
        let left = Array(deck.dropFirst(index))
        let counts = Dictionary(grouping: left, by: { $0.subjectCode }).mapValues { $0.count }.sorted { $0.value > $1.value }
        return Card {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(max(0, deck.count - index))").font(Numeral.big(34)).foregroundColor(palette.ink)
                Text("cards left today").font(.system(size: 12)).foregroundColor(palette.ink2)
            }
            HStack(spacing: 14) {
                Label("\(good) known", systemImage: "checkmark.circle.fill").foregroundColor(palette.correctInk)
                Label("\(rated - good) again", systemImage: "arrow.clockwise.circle.fill").foregroundColor(palette.saffronInk)
            }
            .font(.system(size: 11, weight: .medium))
            .padding(.top, 2)
            if !counts.isEmpty {
                Divider().padding(.vertical, 10)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(counts, id: \.key) { code, count in
                        HStack(spacing: 8) {
                            SubjectIcon(code: code, size: 22)
                            Text(Subjects.label(code)).font(.system(size: 12)).foregroundColor(palette.ink)
                            Spacer()
                            Text("\(count)").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundColor(palette.ink2)
                        }
                    }
                }
            }
        }
    }

    private func mistakesCard(_ wrongDue: Int) -> some View {
        Card {
            HStack(spacing: 10) {
                Image(systemName: "arrow.uturn.backward.circle.fill").font(.system(size: 26)).foregroundColor(palette.wrong)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Past mistakes").font(.system(size: 13, weight: .semibold)).foregroundColor(palette.ink)
                    Text(wrongDue == 0 ? "None due today" : "\(wrongDue) due today").font(.system(size: 11)).foregroundColor(palette.muted)
                }
            }
            Text("Questions you got wrong in practice and tests come back here until you answer them right three times.")
                .font(.system(size: 11)).foregroundColor(palette.ink2).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            Button {
                state.practise(PracticeRequest(mode: .wrongOnly, title: "Past mistakes", size: 50))
            } label: {
                Text(wrongDue > 0 ? "Repeat \(wrongDue) mistakes" : "Nothing to repeat").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(wrongDue == 0)
            .padding(.top, 10)
        }
    }

    /// The ladder a card climbs, as a short vertical timeline.
    private var ladder: some View {
        Card {
            Text("When a card comes back").font(.system(size: 13, weight: .semibold)).foregroundColor(palette.ink).padding(.bottom, 8)
            ForEach([("1 day", "after a mistake", palette.wrong), ("3 days", "first right answer", palette.saffron),
                     ("7 days", "second right answer", palette.brand), ("21 days", "third right answer", palette.correct)], id: \.0) { step in
                HStack(spacing: 10) {
                    Circle().fill(step.2).frame(width: 8, height: 8)
                    Text(step.0).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundColor(palette.ink).frame(width: 52, alignment: .leading)
                    Text(step.1).font(.system(size: 11)).foregroundColor(palette.muted)
                }
                .padding(.vertical, 3)
            }
            Text("Then it counts as known.").font(.system(size: 11, weight: .medium)).foregroundColor(palette.correctInk).padding(.top, 4)
        }
    }

    private var arrow: some View {
        Text("→").font(Typeface.bold(13)).foregroundColor(palette.muted)
    }
}
