import SwiftUI
import WebKit

/// Notes: search, subject chips, "Continue reading", and the chapters with their reading state.
struct NotesPage: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    @State private var subject = ""
    @State private var query = ""
    @State private var search: NotesSearch?
    @State private var hits: [NotesSearch.Hit] = []

    var body: some View {
        let _ = state.version
        let notes = state.notes
        let reading = notes.subjects.reduce(0) { $0 + notes.chapters($1).filter { !$0.isQuick }.count }
        Page {
            if wanted.count >= 2 {
                searchResults
            } else {
                subjectChips(notes.subjects)
                subjectHeader
                chapterList
            }
        }
        .navigationTitle("Notes")
        .navigationSubtitle("\(reading) chapters · offline")
        .searchable(text: $query, placement: .toolbar, prompt: "Search in the notes")

        .onAppear {
            if let asked = state.notesSubject {
                subject = asked
                state.notesSubject = nil
            }
        }
        .onChange(of: query) { _ in find() }
    }

    private var wanted: String { query.trimmingCharacters(in: .whitespaces) }

    private var currentSubject: String {
        if !subject.isEmpty && !state.notes.chapters(subject).isEmpty {
            return subject
        }
        return state.notes.byKey(state.progress.lastNote)?.subject ?? state.notes.subjects.first ?? ""
    }

    private func find() {
        let words = wanted
        guard words.count >= 2 else {
            hits = []
            return
        }
        if search == nil {
            search = NotesSearch(index: state.notes, folder: state.notesFolder)
        }
        hits = search?.find(words) ?? []
    }

    private var searchResults: some View {
        Card(padding: 8) {
            if hits.isEmpty {
                Text("Nothing found for “\(wanted)”").font(Typeface.regular(15)).foregroundColor(palette.ink2).padding(10)
            }
            ForEach(hits) { hit in
                Button {
                    state.open(.chapter(hit.chapter.key, wanted))
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(hit.chapter.label).font(Typeface.semi(15)).foregroundColor(palette.ink)
                        Text(hit.excerpt).font(Typeface.regular(13)).foregroundColor(palette.ink2).lineLimit(3)
                        Text("\(Subjects.label(hit.chapter.subject)) · \(hit.count) \(hit.count == 1 ? "place" : "places")")
                            .font(Typeface.regular(12)).foregroundColor(palette.muted)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                }
                .buttonStyle(RowButton())
            }
        }
    }

    /// The subjects as chips with their icons; the chosen one is filled with its colour.
    private func subjectChips(_ codes: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(codes, id: \.self) { code in
                    let isOn = code == currentSubject
                    let look = SubjectLook.of(code)
                    Button {
                        subject = code
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: look.symbol).font(.system(size: 11, weight: .semibold))
                            Text(Subjects.label(code)).font(.system(size: 12, weight: isOn ? .semibold : .medium))
                        }
                        .foregroundColor(isOn ? .white : palette.ink)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Capsule().fill(isOn ? look.color(palette) : palette.card))
                        .overlay(Capsule().stroke(isOn ? Color.clear : palette.line, lineWidth: 1))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    /// The chosen subject: its icon, how much is read, and where to carry on.
    private var subjectHeader: some View {
        let progress = state.progress
        let code = currentSubject
        let look = SubjectLook.of(code)
        let chapters = state.notes.chapters(code)
        let reading = chapters.filter { !$0.isQuick }
        let read = reading.filter { NotesIndex.state(progress.noteRead[$0.key]) == .done }.count
        let last = state.notes.byKey(progress.lastNote).flatMap { $0.subject == code ? $0 : nil }
        let following = last.flatMap { NotesIndex.state(progress.noteRead[$0.key]) == .done ? state.notes.next($0) : nil }
        let next = following ?? last ?? reading.first { NotesIndex.state(progress.noteRead[$0.key]) != .done } ?? chapters.first
        let nextRead = next.flatMap { progress.noteRead[$0.key] } ?? 0
        return HStack(spacing: 18) {
            SubjectIcon(code: code, size: 56, filled: true)
            VStack(alignment: .leading, spacing: 3) {
                Text(Subjects.name(code)).font(.system(size: 20, weight: .bold)).foregroundColor(palette.ink)
                Text("\(reading.count) chapters · \(read) read · read a chapter, then practise its questions")
                    .font(.system(size: 12)).foregroundColor(palette.ink2)
            }
            Spacer(minLength: 12)
            if let next = next {
                VStack(alignment: .trailing, spacing: 4) {
                    Text(following != nil ? "Read next" : last != nil ? "Continue reading" : "Start with").font(.system(size: 10, weight: .semibold)).foregroundColor(palette.muted)
                    Text(next.label).font(.system(size: 12, weight: .semibold)).foregroundColor(palette.ink).lineLimit(1).frame(maxWidth: 280, alignment: .trailing)
                    Bar(fraction: Double(nextRead) / 100, color: look.color(palette), track: look.wash(palette), height: 4).frame(width: 160)
                }
                Button {
                    state.open(.chapter(next.key, nil))
                } label: {
                    Label(last != nil && following == nil ? "Continue" : "Read", systemImage: "book.fill").padding(.horizontal, 4)
                }
                .buttonStyle(.borderedProminent).tint(look.color(palette)).controlSize(.large)
            }
            Ring(fraction: Double(read) / Double(max(1, reading.count)), color: look.color(palette), track: look.wash(palette), lineWidth: 6, size: 58) {
                VStack(spacing: -2) {
                    Text("\(read)/\(reading.count)").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundColor(palette.ink)
                    Text("read").font(.system(size: 8)).foregroundColor(palette.muted)
                }
            }
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(look.wash(palette).opacity(0.6)))
        .raised(radius: 16, fill: Color.clear)
    }

    /// The chapters as cards in two or three columns, with how far each is read and its questions.
    private var chapterList: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 14)], alignment: .leading, spacing: 14) {
            ForEach(state.notes.chapters(currentSubject)) { chapter in
                ChapterCard(chapter: chapter)
            }
        }
    }
}

/// One chapter: its number in the subject's colour, title, what it covers, how far it is read, and its questions.
private struct ChapterCard: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    let chapter: NotesIndex.Chapter
    @State private var isHovered = false

    var body: some View {
        let progress = state.progress
        let read = progress.noteRead[chapter.key] ?? 0
        let readState = NotesIndex.state(progress.noteRead[chapter.key])
        let look = SubjectLook.of(chapter.subject)
        let pool = chapter.topics.isEmpty ? [] : state.bank.byTopics(chapter.subject, chapter.topics)
        let count = PracticeSet.available(pool, progress).count
        let totals = Stats.attempts(pool, progress)
        let status = readState == .done ? (totals.tries > 0 ? "Read · \(Stats.accuracy(totals.right, totals.tries)) right" : "Read")
            : readState == .mid ? "\(read)% read" : "Not read yet"
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(readState == .done ? look.color(palette) : look.wash(palette))
                    if readState == .done {
                        Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundColor(.white)
                    } else {
                        Text(chapter.isQuick ? "★" : "\(chapter.no)").font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(look.color(palette))
                    }
                }
                .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 3) {
                    Text(chapter.title).font(.system(size: 13, weight: .semibold)).foregroundColor(palette.ink)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    if !chapter.description.isEmpty {
                        Text(chapter.description).font(.system(size: 11)).foregroundColor(palette.muted).lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            Bar(fraction: Double(read) / 100, color: look.color(palette), track: look.wash(palette), height: 4)
            HStack {
                Text(status).font(.system(size: 11, weight: .medium)).foregroundColor(readState == .todo ? palette.muted : palette.ink2)
                Spacer()
                if count > 0 {
                    Button {
                        state.practise(PracticeRequest(subject: chapter.subject, topic: chapter.topics.count == 1 ? chapter.topics[0] : nil,
                                                       topics: chapter.topics.count == 1 ? nil : chapter.topics,
                                                       title: chapter.topics.count == 1 ? nil : chapter.title))
                    } label: {
                        Label("\(count) questions", systemImage: "play.fill").font(.system(size: 11, weight: .semibold))
                    }
                    .buttonStyle(.borderless)
                    .foregroundColor(look.color(palette))
                    .help("Practise the questions of this chapter")
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .topLeading)
        .raised(radius: 14, fill: isHovered ? palette.hover : nil)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { state.open(.chapter(chapter.key, nil)) }
        .help("Click to read")
    }
}

/// Reads one notes chapter in the notes' own stylesheet, remembers how far it was read, and ends with links to
/// practise it and to the next chapter.
struct ReaderPage: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.palette) private var palette
    let key: String
    let find: String?
    @State private var readPercent = 0
    @State private var zoom = 1

    private static let zooms: [CGFloat] = [1.0, 1.15, 1.3]

    var body: some View {
        if let chapter = state.notes.byKey(key) {
            VStack(spacing: 0) {
                Bar(fraction: Double(readPercent) / 100, height: 2)
                NotesWebView(page: page(chapter), folder: state.notesFolder, subject: chapter.subject, dark: palette.dark,
                             zoom: ReaderPage.zooms[zoom],
                             resumeAt: chapter.key == state.progress.lastNote ? state.progress.lastNoteAt : 0, find: find,
                             onScroll: { seen, position in saveRead(chapter, seen, position) },
                             onLink: { link(chapter, $0) })
            }
            .navigationTitle(chapter.title)
            .navigationSubtitle(Subjects.label(chapter.subject) + (chapter.isQuick ? " · quick revision" : " · chapter \(chapter.no)") + " · \(readPercent)% read")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        zoom = (zoom + 1) % ReaderPage.zooms.count
                        state.progress.noteSize = zoom
                        state.changed()
                    } label: {
                        Label("Text size", systemImage: "textformat.size")
                    }
                    .help("Text size")
                }
            }
            .onAppear {
                zoom = max(0, min(2, state.progress.noteSize))
                readPercent = state.progress.noteRead[chapter.key] ?? 0
            }
            .onDisappear { state.changed() }
        } else {
            Text("This chapter could not be opened.").font(.system(size: 13)).foregroundColor(palette.muted)
        }
    }

    /// The chapter's HTML, then the links at its end.
    private func page(_ chapter: NotesIndex.Chapter) -> String {
        let section = (try? String(contentsOf: state.notesFolder.appendingPathComponent(chapter.file), encoding: .utf8))
            ?? "<p class=\"missing\">This chapter could not be opened.</p>"
        var links = ""
        let count = chapter.topics.isEmpty ? 0
            : PracticeSet.available(state.bank.byTopics(chapter.subject, chapter.topics), state.progress).count
        if count > 0 {
            links += "<a href=\"keelson://practice\" class=\"go\">Practise the \(count) questions of this chapter</a>"
        }
        if let next = state.notes.next(chapter) {
            links += "<a href=\"keelson://next\" class=\"\">Next: \(escape(next.label)) →</a>"
        } else {
            links += "<a href=\"keelson://list\" class=\"\">All chapters</a>"
        }
        return section + "<div class=\"end\">" + links + "</div>"
    }

    private func escape(_ text: String) -> String {
        return text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    private func saveRead(_ chapter: NotesIndex.Chapter, _ seen: Double, _ position: Double) {
        let percent = Int((min(1, seen) * 100).rounded())
        let progress = state.progress
        if percent > (progress.noteRead[chapter.key] ?? -1) {
            progress.noteRead[chapter.key] = percent
        }
        progress.lastNote = chapter.key
        progress.lastNoteAt = position
        progress.lastWasNote = true
        readPercent = progress.noteRead[chapter.key] ?? 0
    }

    private func link(_ chapter: NotesIndex.Chapter, _ url: String) {
        switch url {
        case "keelson://practice":
            state.changed()
            state.practise(PracticeRequest(subject: chapter.subject, topic: chapter.topics.count == 1 ? chapter.topics[0] : nil,
                                           topics: chapter.topics.count == 1 ? nil : chapter.topics,
                                           title: chapter.topics.count == 1 ? nil : chapter.title))
        case "keelson://next":
            if let next = state.notes.next(chapter) {
                state.changed()
                state.replaceTop(.chapter(next.key, nil))
            }
        case "keelson://list":
            state.back()
        default:
            break
        }
    }
}

/// Serves the notes files and the page being read to the web view, from the app's own folder only.
final class NotesSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "keelson-notes"
    let folder: URL
    var page = ""

    init(folder: URL) {
        self.folder = folder
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        let path = url.path.split(separator: "/").map(String.init).filter { $0 != ".." && $0 != "." }
        let data: Data?
        if path.last == "page.html" {
            data = Data(page.utf8)
        } else {
            // The app's own fonts sit beside the notes folder, in Resources/fonts.
            let base = path.first == "fonts" ? folder.deletingLastPathComponent() : folder
            data = try? Data(contentsOf: path.reduce(base) { $0.appendingPathComponent($1) })
        }
        guard let body = data else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let types = ["html": "text/html", "css": "text/css", "svg": "image/svg+xml", "png": "image/png", "jpg": "image/jpeg",
                     "woff2": "font/woff2", "ttf": "font/ttf", "js": "text/javascript"]
        let type = types[url.pathExtension.lowercased()] ?? "application/octet-stream"
        task.didReceive(URLResponse(url: url, mimeType: type, expectedContentLength: body.count, textEncodingName: "utf-8"))
        task.didReceive(body)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

/// The web view of the reader. JavaScript only reports the scroll position and restores it.
struct NotesWebView: NSViewRepresentable {
    /// The notes' own fonts point at files that are not shipped, so the Mac reader uses the app's Mukta, which has both
    /// Latin and Devanagari letters, in place of the system serif.
    static let fontCss = ["400": "mukta_regular", "600": "mukta_semibold", "700": "mukta_bold"]
        .map { "@font-face{font-family:'KMukta';font-weight:\($0.key);src:url('/fonts/\($0.value).ttf') format('truetype');}" }
        .joined()
        + ":root{--font-body:'KMukta',sans-serif;--font-head:'KMukta',sans-serif;--font-mono:Menlo,monospace;}"

    let page: String
    let folder: URL
    let subject: String
    let dark: Bool
    let zoom: CGFloat
    let resumeAt: Double
    let find: String?
    let onScroll: (Double, Double) -> Void
    let onLink: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        let handler = NotesSchemeHandler(folder: folder)
        context.coordinator.handler = handler
        configuration.setURLSchemeHandler(handler, forURLScheme: NotesSchemeHandler.scheme)
        let script = """
        (function(){var t;function report(){var h=document.documentElement.scrollHeight,v=window.innerHeight,y=window.scrollY;
        window.webkit.messageHandlers.reader.postMessage({seen:h>0?(y+v)/h:1,at:h-v>0?y/(h-v):0});}
        window.addEventListener('scroll',function(){clearTimeout(t);t=setTimeout(report,200);});
        window.keelsonReport=report;})();
        """
        configuration.userContentController.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        configuration.userContentController.add(context.coordinator, name: "reader")
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.navigationDelegate = context.coordinator
        web.setValue(false, forKey: "drawsBackground")
        web.pageZoom = zoom
        load(web, context.coordinator)
        return web
    }

    func updateNSView(_ web: WKWebView, context: Context) {
        context.coordinator.parent = self
        if web.pageZoom != zoom {
            web.pageZoom = zoom
        }
        if context.coordinator.loadedDark != dark {
            load(web, context.coordinator)
        }
    }

    static func dismantleNSView(_ web: WKWebView, coordinator: Coordinator) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "reader")
    }

    private func load(_ web: WKWebView, _ coordinator: Coordinator) {
        coordinator.loadedDark = dark
        coordinator.handler?.page = "<!DOCTYPE html><html><head><meta charset=\"utf-8\">"
            + "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">"
            + "<link rel=\"stylesheet\" href=\"../book.css\"><link rel=\"stylesheet\" href=\"theme.css\">"
            + (dark ? "<link rel=\"stylesheet\" href=\"../dark.css\">" : "")
            + "<style>" + NotesWebView.fontCss + "body{max-width:820px;margin:0 auto;padding:8px 28px 40px;}</style>"
            + "</head><body>" + page + "</body></html>"
        if let url = URL(string: NotesSchemeHandler.scheme + "://notes/" + subject + "/page.html") {
            web.load(URLRequest(url: url))
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: NotesWebView
        var handler: NotesSchemeHandler?
        var loadedDark: Bool?
        private var isRestored = false

        init(_ parent: NotesWebView) {
            self.parent = parent
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else {
                decisionHandler(.cancel)
                return
            }
            if url.scheme == NotesSchemeHandler.scheme {
                decisionHandler(.allow)
                return
            }
            decisionHandler(.cancel)
            if url.scheme == "keelson" {
                parent.onLink(url.absoluteString)
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            let restore: String
            if !isRestored, let words = parent.find, !words.isEmpty {
                let quoted = words.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")
                restore = "window.find('\(quoted)', false, false, true);"
            } else if !isRestored {
                restore = "window.scrollTo(0, \(parent.resumeAt) * Math.max(0, document.documentElement.scrollHeight - window.innerHeight));"
            } else {
                restore = ""
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                webView.evaluateJavaScript(restore + "window.keelsonReport && window.keelsonReport();")
                self.isRestored = true
            }
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let seen = (body["seen"] as? NSNumber)?.doubleValue,
                  let at = (body["at"] as? NSNumber)?.doubleValue else { return }
            parent.onScroll(seen, max(0, min(1, at)))
        }
    }
}
