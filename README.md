# Keelson for the Mac

A native SwiftUI port of the Keelson phone app (`../keelson-android`). It has the same pages, questions, notes, tests,
scoring, revision ladder, plan and report, in one window with a sidebar. It works fully offline: no server, no port,
no network use.

## Screenshots

| Today | Subjects |
| --- | --- |
| <img src="docs/screenshots/today.webp" width="420" alt="Exam countdown, daily goal and what to study next"> | <img src="docs/screenshots/subjects.webp" width="420" alt="All subjects with progress"> |

| Practice | Notes |
| --- | --- |
| <img src="docs/screenshots/feedback.webp" width="420" alt="A practice question with its explanation"> | <img src="docs/screenshots/reader.webp" width="420" alt="A chapter of the notes"> |

| Result | Dark |
| --- | --- |
| <img src="docs/screenshots/analysis.webp" width="420" alt="Result and analysis of a mock test"> | <img src="docs/screenshots/today-dark.webp" width="420" alt="The Today page in the dark look"> |

Sample progress. The pictures are taken from inside the app, which cannot draw the sidebar, so it is left out here.

## Build and install

```
./build.sh               # compile, copy content, make the icon, self-test, install to ~/Applications/Keelson.app
./build.sh --no-install  # the same without installing
```

- Needs only the Command Line Tools (no Xcode). The macOS 27 SDK makes SwiftUI's `@State` a macro whose plugin comes
  only with Xcode, so `build.sh` compiles against the 26.5 SDK of the Command Line Tools when that SDK is there.
- The content is copied at build time from the phone app: `app/src/main/assets` (bank.tsv, papers.tsv, notes/) and the
  Mukta fonts from `app/src/main/res/font`. After a content change in the phone app, run `./build.sh` again.
- Version: `VERSION` in `build.sh` (now 1.4).

## Progress

`~/Library/Application Support/Keelson/progress.txt`. It is kept apart from the phone, as the user decided: no sharing,
no import or export. The file uses the phone's line format (`ProgressCodec`). An unreadable file is moved aside as
`progress.unreadable-<time>` rather than overwritten.

## Checks

- `Keelson --selftest` (run by `build.sh`): 33,417 checks on the copied content and the logic (counts, every question,
  mock partners, notes, dates, ladder, scoring, codec round trip, old sessions, plan, moving mock dates, what to study next, practice sets).
- `KEELSON_DATA=<empty folder> Keelson --tour <out folder>`: opens the real window with its own progress folder, steps
  through every page (practice, timed set, revision, notes reader, OMR and app-mode tests, result, progress, settings,
  dark look, another colour), presses keys as a learner would, and saves a picture of each step. The pictures are taken
  from inside the app, because this Mac blocks screen capture. Never point `KEELSON_DATA` at the real folder for a tour.
- `KEELSON_RESOURCES=<folder>` runs the app on content outside the bundle.

## Files

`Sources/`: `Model` (content), `Store` (dates, progress, sessions, codec, file), `Logic` (scoring, ladder, plan, practice
sets, study guide, insights, report), `Theme` (palette and colour themes), `AppState` (navigation), `Components`, one
file per page, `Reminders` (Mac notifications), `SelfTest`, `Tour`. `tools/icon.swift` draws the icon from the phone's
mark.

## Design

Built to Apple's macOS Human Interface Guidelines (redesign 1.1): system sidebar in two groups, page titles, search and
main actions in the window toolbar, Settings in its own window (⌘,), sortable tables for subjects, topics and tests,
system font at Mac sizes (13 pt body), standard push buttons, colour used sparingly. `screens/` holds pictures from
`--tour`; `backup/` holds the sources of 1.0 to 1.3 and the 1.3 app.

## Known limits

- The notes' own CSS points its fonts at files that are not shipped (also true on the phone). The Mac reader uses the
  app's Mukta instead (`NotesWebView.fontCss`), without changing the shared CSS.
- Reminders need the user to allow notifications the first time macOS asks.
- Not code-signed with a developer identity (ad-hoc only); it is built and run on this Mac.
