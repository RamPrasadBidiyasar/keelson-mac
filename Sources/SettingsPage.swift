import AppKit
import SwiftUI

/// The Settings window (⌘,), with a toolbar of panes as Apple's guidelines ask. It uses the same look and colour as
/// the main window and opens on the pane used last.
struct SettingsWindow: View {
    @EnvironmentObject private var state: AppState
    @AppStorage("settingsPane") private var pane = SettingsPage.Pane.study.rawValue
    @Environment(\.colorScheme) private var systemScheme

    var body: some View {
        let palette = Palette(dark: state.progress.theme == "dark" || (state.progress.theme == "system" && systemScheme == .dark))
        TabView(selection: $pane) {
            ForEach(SettingsPage.Pane.allCases, id: \.rawValue) { item in
                SettingsPage(pane: item)
                    .tabItem { Label(item.rawValue, systemImage: item.symbol) }
                    .tag(item.rawValue)
            }
        }
        .frame(width: 560, height: 520)
        .environment(\.palette, palette)
        .preferredColorScheme(state.progress.theme == "dark" ? .dark : state.progress.theme == "light" ? .light : nil)
        .tint(palette.brand)
    }
}

/// One pane of Settings: the exam, date and goal; look and colour; reminders; and the report, reset and about.
struct SettingsPage: View {
    enum Pane: String, CaseIterable {
        case study = "Study", look = "Look", reminders = "Reminders", data = "Data"

        var symbol: String {
            switch self {
            case .study: return "graduationcap"
            case .look: return "paintpalette"
            case .reminders: return "bell"
            case .data: return "externaldrive"
            }
        }
    }

    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    /// One pane in the Settings window; nil on the sidebar page, which shows every section.
    var pane: Pane?
    @State private var isAskingReset = false
    @State private var isChangingDate = false
    @State private var newDate = Date()
    @State private var message: String?

    var body: some View {
        let _ = state.version
        let progress = state.progress
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let message = message {
                    Text(message).font(.system(size: 12, weight: .medium)).foregroundColor(palette.correctInk)
                }
                if pane == nil {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(spacing: 12) {
                            examCard(progress)
                            dateCard(progress)
                            goalCard(progress)
                            reminderCard(progress)
                        }
                        .frame(maxWidth: .infinity)
                        VStack(spacing: 12) {
                            lookCard(progress)
                            reportCard
                            resetCard
                            aboutCard
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                if pane == .study {
                    examCard(progress)
                    dateCard(progress)
                    goalCard(progress)
                }
                if pane == .look {
                    lookCard(progress)
                }
                if pane == .reminders {
                    reminderCard(progress)
                }
                if pane == .data {
                    reportCard
                    resetCard
                    aboutCard
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Settings")
        .background(palette.paper)
        .alert("Delete all progress?", isPresented: $isAskingReset) {
            Button("Keep it", role: .cancel) {}
            Button("Yes, delete", role: .destructive) {
                state.resetProgress()
                message = "Progress has been reset"
            }
        } message: {
            Text("This cannot be undone. All answers, revision cards, tests and the streak on this Mac will be gone.")
        }
    }

    private func heading(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundColor(palette.ink)
            Text(note).font(.system(size: 11)).foregroundColor(palette.muted).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func examCard(_ progress: Progress) -> some View {
        Card {
            heading("Exam", "Paper I is the same for both exams. Changing this hides or shows subjects and tests, and no progress is lost.")
            HStack(spacing: 8) {
                ForEach([(Subjects.both, "Both"), (Subjects.programmer, "Programmer"), (Subjects.acp, "ACP")], id: \.0) { exam, label in
                    Chip(text: label, isOn: progress.exam == exam) {
                        progress.exam = exam
                        state.changed()
                    }
                }
            }
            .padding(.top, 10)
        }
    }

    private func dateCard(_ progress: Progress) -> some View {
        Card {
            heading("Exam date", "The countdown and the phases are worked out from this date.")
            Text(progress.examDate.full + (progress.examDateSet ? "" : " · expected")).font(Typeface.bold(17)).foregroundColor(palette.ink)
                .padding(.top, 8)
            if !progress.examDateSet {
                Text("This is a guess: no date has been announced. Change it when the notice comes, and the whole plan changes with it.")
                    .font(Typeface.regular(13)).foregroundColor(palette.ink2).fixedSize(horizontal: false, vertical: true)
            }
            if isChangingDate {
                HStack(spacing: 10) {
                    DatePicker("", selection: $newDate, in: Date()..., displayedComponents: .date)
                        .datePickerStyle(.field)
                        .labelsHidden()
                        .frame(width: 160)
                    Button("Save") {
                        progress.examDate = Day(date: newDate)
                        progress.examDateSet = true
                        isChangingDate = false
                        state.changed()
                    }
                    .buttonStyle(FilledButton())
                    .frame(width: 100)
                    Button("Cancel") { isChangingDate = false }.buttonStyle(OutlineButton()).frame(width: 100)
                }
                .padding(.top, 10)
            } else {
                Button("Change the exam date") {
                    newDate = progress.examDate.date
                    isChangingDate = true
                }
                .buttonStyle(OutlineButton())
                .padding(.top, 10)
            }
        }
    }

    private func goalCard(_ progress: Progress) -> some View {
        let goal = Plan.clampGoal(progress.goal)
        let left = state.bank.all.count - Stats.solved(state.bank.all, progress)
        let days = max(1, progress.plan.daysLeft(Day()) - Plan.phaseDays[2])
        return Card {
            heading("Daily goal", "Doing this many questions in a day makes your streak grow. Revision cards count towards the goal too.")
            HStack(spacing: 12) {
                Button {
                    setGoal(goal - 10)
                } label: {
                    Image(systemName: "minus").frame(width: 36, height: 36)
                }
                .buttonStyle(OutlineButton())
                .frame(width: 48)
                .help("Lower the goal")
                Text("\(goal) questions").font(Typeface.bold(20)).foregroundColor(palette.ink).frame(minWidth: 150)
                Button {
                    setGoal(goal + 10)
                } label: {
                    Image(systemName: "plus").frame(width: 36, height: 36)
                }
                .buttonStyle(OutlineButton())
                .frame(width: 48)
                .help("Raise the goal")
                Spacer()
            }
            .padding(.top, 10)
            if progress.goalCustom {
                Button("Let the app set the goal again") {
                    progress.goalCustom = false
                    Plan.syncAutoGoal(progress, state.bank.all)
                    state.changed()
                }
                .buttonStyle(.plain)
                .font(Typeface.bold(13))
                .foregroundColor(palette.brand)
                .padding(.top, 8)
            } else {
                Text("Set by the app: all remaining questions are finished 30 days before the exam, with at least 30 a day. "
                     + "\(grouped(left)) questions ÷ \(days) days.")
                    .font(Typeface.regular(13)).foregroundColor(palette.ink2).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            }
        }
    }

    private func setGoal(_ goal: Int) {
        state.progress.goal = Plan.clampGoal(goal)
        state.progress.goalCustom = true
        state.changed()
    }

    private func lookCard(_ progress: Progress) -> some View {
        Card {
            heading("Look", "Light, dark, or follow the Mac. Dark is easier on the eyes at night.")
            HStack(spacing: 8) {
                ForEach([("system", "Same as the Mac"), ("light", "Light"), ("dark", "Dark")], id: \.0) { theme, label in
                    Chip(text: label, isOn: progress.theme == theme) {
                        progress.theme = theme
                        state.changed()
                    }
                }
            }
            .padding(.top, 10)
        }
    }

    private func reminderCard(_ progress: Progress) -> some View {
        Card {
            heading("Daily reminder", "Up to 4 times a day, as Mac notifications. Once the goal is met, the rest of the day's are skipped. "
                    + "macOS asks once whether Keelson may send them.")
            Toggle("Reminders on", isOn: Binding(get: { progress.remind }, set: { value in
                progress.remind = value
                state.changed()
            }))
            .toggleStyle(.switch)
            .font(Typeface.semi(14))
            .padding(.top, 10)
            if progress.remind {
                HStack(spacing: 10) {
                    ForEach(Array(progress.remindAt.enumerated()), id: \.offset) { index, minutes in
                        reminderTime(progress, index, minutes)
                    }
                    if progress.remindAt.count < Progress.maxReminders {
                        Button("+ Add a time") {
                            let last = progress.remindAt.last ?? 18 * 60
                            progress.remindAt = Progress.cleanTimes(progress.remindAt + [min(23 * 60, last + 60)])
                            state.changed()
                        }
                        .buttonStyle(.plain)
                        .font(Typeface.bold(13))
                        .foregroundColor(palette.brand)
                    }
                }
                .padding(.top, 10)
            } else {
                Text("Daily reminders are off").font(Typeface.regular(13)).foregroundColor(palette.muted).padding(.top, 6)
            }
        }
    }

    private func reminderTime(_ progress: Progress, _ index: Int, _ minutes: Int) -> some View {
        let binding = Binding<Date>(get: {
            Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
        }, set: { value in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: value)
            var times = progress.remindAt
            times[index] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            progress.remindAt = Progress.cleanTimes(times)
            state.changed()
        })
        return HStack(spacing: 4) {
            DatePicker("", selection: binding, displayedComponents: .hourAndMinute).labelsHidden().datePickerStyle(.field).frame(width: 80)
            if progress.remindAt.count > 1 {
                Button {
                    var times = progress.remindAt
                    times.remove(at: index)
                    progress.remindAt = Progress.cleanTimes(times)
                    state.changed()
                } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundColor(palette.muted)
                }
                .buttonStyle(.plain)
                .help("Remove this reminder")
            }
        }
    }

    private var reportCard: some View {
        Card {
            heading("Save a progress report", "Makes one text file with all your progress on this Mac: daily work, accuracy by subject and topic, "
                    + "tests and wrong questions. You choose where to save it.")
            Button("Save the report…") { saveReport() }
                .buttonStyle(OutlineButton(color: palette.brand))
                .padding(.top, 10)
        }
    }

    private func saveReport() {
        let now = nowMs()
        let report = Report.build(state.bank, state.progress, state.notes, now)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = Report.fileName(now)
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Data(report.utf8).write(to: url, options: .atomic)
            message = "The report was saved as " + url.lastPathComponent
        } catch {
            state.problem = "The report could not be saved: " + error.localizedDescription
        }
    }

    private var resetCard: some View {
        Card {
            heading("Reset progress", "All answers, revision, tests and the streak on this Mac are deleted. The exam choice, exam date, goal and "
                    + "reminders stay. The phone's progress is not touched.")
            Button(role: .destructive) {
                isAskingReset = true
            } label: {
                Label("Reset progress…", systemImage: "trash")
            }
            .buttonStyle(.bordered)
            .tint(palette.wrong)
            .controlSize(.large)
            .padding(.top, 10)
        }
    }

    private var aboutCard: some View {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        return Card {
            heading("About Keelson", "Version \(version) for the Mac.")
            Text("An unofficial study app, not linked to any commission or government body. Past questions come from published papers "
                 + "and official keys; where a key looks wrong, a note says so. Works fully offline: nothing leaves this Mac unless you "
                 + "save the report and send it yourself. Progress on the Mac and on the phone are kept apart.")
                .font(Typeface.regular(13)).foregroundColor(palette.body).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
        }
    }
}
