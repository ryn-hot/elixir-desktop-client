# Elixir Desktop Client (Qt 6 + QML + mpvqt)

The Elixir desktop client, in Qt 6 and QML. It speaks to the Rust server over HTTP and plays
video with libmpv through KDE's mpvqt. It builds and passes its tests on macOS and on Windows 11.

## Prerequisites

- CMake 3.21+
- Qt 6.5+ (Core, Gui, Qml, Quick, QuickControls2, Network; Test and QuickTest for the tests)
- libmpv + KDE/mpvqt (Qt 6 wrapper)
- On Windows: Visual Studio's compiler (MSVC)

## Build

```
mkdir -p build
cd build
cmake ..
cmake --build .
```

On Windows, run these (with `mkdir build`) from a Visual Studio developer prompt, with `CMAKE_PREFIX_PATH` naming
the Qt and mpvqt installs.

## Tests

CTest includes deterministic C++ scheduler/network fixtures, QML tests, and the
client authentication transport tests:

```sh
cmake -S . -B build -DBUILD_TESTING=ON
cmake --build build
ctest --test-dir build --output-on-failure
```

On a Mac that is also used day to day, run them through the guarded runner instead. It builds
`build/tests` if needed and runs `ctest` inside a macOS sandbox: this computer's network only,
writing only to the build folder and temp folders, and no access to the everyday app's settings,
data, cache or keychain files. No test it runs needs a real Elixir server.

```sh
tools/run_tests_sandboxed.py                 # every registered test
tools/run_tests_sandboxed.py -R auth         # ctest options pass through
tools/run_tests_sandboxed.py --program elixir-client-qml-tests   # every QML test function, warnings not fatal
```

Most QML runs treat a QML warning as fatal, so one warning in a screen stops every test that
loads it. The `--program` form runs without that rule and shows each test function's own result.

On Windows the runner (`tools/run_tests_windows.py`) does not build. Build the tests into
`build\tests` (its default folder) from the developer prompt, then run them from a plain prompt:

```bat
py tools\run_tests_windows.py --build-dir build\tests
py tools\run_tests_windows.py --build-dir build\tests -R auth
```

It gives the run a clean environment and no window, and leaves out the whole-app tests while
something answers on the real server's port, as on the Mac. Windows has no sandbox for it: it
cannot keep the tests off the network or stop a write outside the build folder. It checks the
everyday app's registry key and folders before and after, and fails the run if they changed.

Three checks in `tests/AuthTransportTests.cpp` read a marketplace fixture that is not in this
repository; without it they fail.

For an LLVM source-coverage report, use a separate Clang build:

```sh
cmake -S . -B build-coverage -DBUILD_TESTING=ON -DELIXIR_ENABLE_CLIENT_COVERAGE=ON
cmake --build build-coverage --target elixir-client-coverage
```

## The look

The app has one look, Glasshouse. Its frame is `src/qml/glasshouse/Frame.qml`, a frosted sidebar
and toolbar around the pages. Each sidebar destination has its own page stack, kept when you
leave it. The files beside it (`Tokens`, `Glass`, `Icon`, `NavItem` and the rest) are the
approved design's building blocks, for the frame and for the rebuilt screens.

Home and the Movies, TV Shows and Anime entries are `src/qml/glasshouse/HomePage.qml`, made from
`Shelf`, `PosterCard`, `ContinueCard`, `Art`, `HeroBackdrop`, `Btn`, `SectionHeader` and
`EpisodeNames` beside it. Settings, the page for one title, Downloads, the review of downloads,
Find & Add, the video player, the sign-in page, Add-ons, one add-on's page, the add-on store with
its install sheet, the first start, Live TV, one programme and the Live player are rebuilt too
(below). A rebuilt page asks for its data inside a request ticket, keeps its cards and its place
when the data arrives again, and builds only the cards near the window.

The app used to have a second, classic look, and a switch between the two, while its screens
were rebuilt one at a time in the new look. Once every screen had been rebuilt, the classic look
was retired: its frame, its pages, its icons, its colours file and their tests were removed.
Nothing of it is left; it is in the repository's history.

The window (`src/qml/main.qml`) keeps its own ground colour, and its own colours and font for the
words it shows when its frame cannot be built, so that those words do not lean on the kit that
failed; the page stacks (`glasshouse/DestinationStack.qml`) use the same ground.
`tst_FirstWindow.qml` checks that both colours of those words reach a contrast of at least 4.5
to 1 on that ground, and `tst_ShippedWindowCompiles.qml` compiles the window and its frame from
the app's resources.

### The first window

`src/qml/main.qml` is the window. It reads the look an earlier version kept, builds the frame,
and starts the session. The start waits for two things, whichever comes last: the kept look read,
and the window complete. So the frame is built before the session is started, and is there to
hear how the session starts (a kept sign-in brought back tells its first change at once). The
window offers tests and tools a few names of the frame's (`navigationStack`, `sidebar`,
`goHome()` and so on).

- **The kept look is read once.** `src/qml/KeptLook.qml` reads the look an earlier version kept
  and says whether it found the classic look. A person an earlier version left in the classic
  look is told once: the frame shows a blue toast, "The classic look has been retired.", for
  seven seconds. Only once the frame is built and has been told is the kept value written back as
  the new look, and stored in the file at once, so the next start says nothing. With the new look
  kept, or nothing kept, nothing is said.
- **A frame that cannot be built** (a part of Qt it needs is missing from this install, say): the
  window shows "Elixir can't open its window. Install Elixir again." with what Qt said under it,
  which can be selected. The window stays open, and on a Mac it can still be moved by a strip of
  its own over the title bar. These words use the window's own colours and font (kept in
  `main.qml`), not the frame's kit. Nothing is written, so a person who still had the classic
  look kept is told at the next start whose frame is built.
- **Its size and frame.** The window is at least 960 px wide on every system; narrower, Settings
  no longer fits beside its list of groups. On Windows its title bar and frame are dark whatever
  the system is set to (`src/main.cpp`, with Qt 6.8 or newer). `tst_FirstWindow.qml` checks the
  smallest width.

The blur needs the graphics card; without one (the software renderer the tests use) the glass is
a plain tint. On a Mac the frame runs under the title bar when Qt is 6.9 or newer.

Tests: `tests/qml/tst_KeptLook.qml` holds the part alone, each test with a settings file of its
own; `tst_FirstWindow.qml` makes the shipped window with a sign-in kept and finds the frame there
when the session is started; `tst_ShippedWindowCompiles.qml` compiles the window and its frame
from the app's resources. The whole-app test program (`tests/FullApplicationMarketplaceTests.cpp`)
starts the real app with the classic look kept (`--offline-kept-classic`, registered as
`full-app-starts-in-the-new-look`) and checks that the sentence is seen on the sign-in page, and
that the settings file says the new look straight after the frame is built and again after the
app has quit. The QML test program keeps every test's settings in a folder made for the run,
never in this computer's own preferences.

The preview program (`tools/preview/PreviewMain.cpp`) takes `--kept-classic-look` to start as an
app that an earlier version left in the classic look. Its `--look` takes only `glasshouse`, so
that older command lines still run.

### The rebuilt Settings screen

Settings is `src/qml/glasshouse/settings/SettingsPage.qml`: a short list of groups on the left
and the one that is open on the right.

- **The words** of every row (title, help line, who it is for) are in `SettingsIndex.qml` and
  nowhere else. The page, the groups and the toolbar's search all read them from there, so what
  the search finds is what the screen shows. A row is written `Setting { name: "playback.quality" }`
  and shows only to the people the index says it is for (`SettingsPage.can()`); a section or a
  group with no row for the person is not shown, and nothing is asked of the server on their
  behalf. The server does not enforce most of this: the hiding is the app's.
- **A group** is one file with `SettingsPane` as its root (`PlaybackGroup.qml`, `LibraryGroup.qml`,
  `PeopleGroup.qml`), or a few lines that put parts together (`PrivacyGroup.qml`,
  `SourcesGroup.qml`, `ServerGroup.qml`, `AdvancedGroup.qml`; a part has `SettingsPart` as its
  root). A group is built the first time it is opened and kept. It asks the server for what it
  shows when it comes into sight (`onShown`) and does nothing while it is out of sight.
- **A store** (`PlaybackStore`, `ProtectionStore`, `VpnImportStore`, `RoutesStore`, `FindStore`,
  `SourcesStore`, `ServerStore`, `AbilitiesStore`, `PlayingStore`, `DownloadAppsStore`, and the
  add-on store's `addons/StoreSettingsStore`, which the first start shares) talks to the server for one
  part of Settings and turns what it says into plain words and ready-to-show values, once per
  change. The page owns the stores. `loaded` turns true at a store's first good answer and
  stays true; a later refresh that fails changes nothing on screen.
- **A change** is one request tied to the press that caused it: a row owns an `Ask`
  (`glasshouse/Ask.qml`) and runs the store's plain sender inside it. The control (`Toggle`,
  `Select`, `Check`, `Segmented`, `NumberBox`) shows what the server says and never changes
  itself: it moves when the store's value does. The row (`SettingsRow`) shows a spinner when the
  answer is slow, "Saved" when it worked, and what went wrong with "Try again" when it did not.
  When the words would have less than 180 px beside the control, the control goes under them,
  and so do the spinner, "Saved" or the note when there is no room beside it. This holds for
  every `SettingsRow` that is neither stacked nor pressable, in Settings and elsewhere.
  Anything hard to take back asks first (`page.confirm({...})`, a `ConfirmSheet`).
- **A request that never answers.** The app's requests have no time limit of their own, so
  nothing on the screen may wait for one to end. A change gives up through its `Ask` (ten
  minutes unless the row says otherwise) and says that no answer came. A store's request for a
  list or a state has a `LoadWatch` on its ticket: after a minute the store forgets the ticket,
  a first load says the server did not answer, with "Try again", and a later refresh changes
  nothing on screen. Whatever a press raised (a count, a guard) comes down on every way the
  press can end, and what is not known after a give-up is said in words: no control stays shut
  until the app is restarted. "Sign out…" acts at once for the same reason:
  `apiClient.signOutTellingServer()` forgets the sign-in, drops what is under way (a renewal of
  the sign-in among it) and tells the server in the background with a time limit; the frame
  says so if the server could not be told.
- **A row that is one button.** A `SettingsRow` with `pressable: true` is pressed whole, by the
  pointer and by Return, Enter or Space (a held key presses once), and shows a status word and a
  chevron where another row shows its control.
- **Live TV's two rows** (`ServerLivePart.qml`) are such rows and open Live TV set-up, which is
  rebuilt (see the Live TV pages, below), through `frame.openLiveSetup(group)`: "Set up Live
  TV…", for whoever may manage Live TV or its security keys, at its top; "Protect Live TV", for
  the owner who may manage Live TV and change settings, at its VPN rule, which the row's status
  word names. That word comes from `LiveSetupKeeper.qml`, which the Settings page owns
  (`liveSetupKeeper`) and hands to the set-up page; for the person who sees "Protect Live TV" the
  part asks it to read when it comes into sight and after a new sign-in. With Live TV switched off on the server both rows say so, and "Protect Live TV" opens
  nothing.
- **"Manage add-ons…"** is shown to the person who runs the server only, and opens the rebuilt
  Add-ons place (`frame.open("extensions")`). The add-on store's own rows and the download apps'
  rows are rebuilt (see the add-on store, below).
- **One row from elsewhere.** `openRow(rowName)` opens the row's group and brings the row into
  sight once it is shown; the frame's `openSettingsAt(rowName)` uses it, and
  `openLiveSetup(group)` opens Live TV set-up over Settings at one of its groups.

To add a row: add it to `SettingsIndex.qml`, write the `Setting` in its group or part, and give
it a test (`tests/qml/tst_GlasshouseSettings*.qml`; `tests/qml/support/` has stand-ins for the
client, the session, server discovery and the online account). `tst_GlasshouseSettingsWhole.qml`
fails if a row in the index is not built, or one is built that the index does not list.

### The rebuilt Details page

The page for one movie, show or anime is `src/qml/glasshouse/details/DetailsPage.qml`. It keeps
the name the classic page had, for the frame and the tools (`objectName: "detailsView"`).
`DestinationStack` hands every page a `detailsPage`, and whoever opens a title pushes that.

- **Two stores.** `TitleStore` holds the title itself: the details, the library row read live,
  a film's watched state, the seasons, the files with their pending reviews, and what the big
  button says. `SeasonStore` holds the episodes of the season shown, as rows in a
  `KeyedListModel` that are updated in place, with the count and the strip.
- **Marks come from the server.** A press on an episode's mark sends one request; the mark
  changes when the server's answer for that one episode arrives (`mediaWatchStateUpdated`), not
  from a refetch and never by itself. A toast then offers Undo, which sends the opposite mark.
  The server cannot put back the place an episode had reached, and the toast says so.
- **The big button plays what it names.** "Resume S2 · E4" plays that episode by name; "Play"
  lets the server choose.
- **Parts** (`DetailsHeader`, `SeasonBar`, `EpisodeList`, `FilesGroup`, the two delete sheets)
  bind to the stores and own the `Ask` of each of their buttons. `EpisodeRow`, `MoreMenu`,
  `WatchedStrip`, `ProgressRing` and `Tag` are shared parts in `glasshouse/`.
- **"Get episodes" and "Fix match…"** are sheets of the new look, rebuilt with Find & Add
  (below): `GetEpisodesSheet` and `FixMatchSheet`, each with its store.
- Nothing is asked of the server while the page is hidden; when it is shown again it asks again
  for what it shows, and the rows and the chosen season stay.
- **Built as needed.** A row builds a part only while its state shows it (a part that holds the
  keyboard or a request stays built, hidden). A menu builds its list when first opened, and a
  sheet when first asked for. The episode list builds the first ten rows of a season when they
  arrive and ten more on each frame after, each row's place held at a plain row's height, so a
  long season does not hold the window. `tst_GlasshouseDetailsSpeed.qml` pins this down.

Tests are `tests/qml/tst_GlasshouseDetails*.qml`, with `tests/qml/support/DetailsClient.qml` as
the stand-in client.

### The rebuilt Downloads and review pages

Downloads is `src/qml/glasshouse/downloads/DownloadsPage.qml` and the review of downloads that
wait for a person is `ReviewPage.qml` beside it. Both keep the names the classic pages had, for
the frame and the tools (`objectName: "acquisitionView"` and `"acquisitionReviewView"`).

- **Downloads.** `DownloadsStore` turns the client's list of downloads into rows in a
  `KeyedListModel`, keyed by the server's id and updated in place: the frame looks at that list
  every 4 seconds, and every answer differs by its time, so the page updates rows and does
  nothing else when it changes. The store also holds the groups ("Needs you", "In progress",
  "Done"), the tabs, the search, which rows are open, and the plain words of every state.
  `DownloadRow`, `Pill` and `ProtectionCard` are shared parts in `glasshouse/`; `DownloadGroup`
  and `DownloadParts` draw a group and an opened row's parts. A row is on one line while there
  is room and on two in a narrow window.
- **Which list is the truth.** The page asks for 50 downloads; the frame asks for 12 while
  another page is on top, and the client asks for 12 by itself after every action. A list of
  12 that the server's counts do not prove whole only updates the rows it holds; any other
  list replaces what the page shows. A list of 50 with more counted says "Only the first 50
  downloads are shown." A page that is just made shows nothing the client held from before:
  it may be another person's.
- **The server says which buttons a download has.** The store turns the ones it knows into the
  row's button and its "…" menu; one that cannot be undone asks first. The pressed row shows
  busy, the result is the row's new state and a toast, and a failure is said under that row.
- **Review.** `ReviewStore` holds the downloads that wait, the chosen one's detail, and what
  the person chooses before deciding (which files to use, which file is which episode, the way
  to download), kept per download. The client keeps one release's detail in a shared property,
  so the store takes a detail only when it is the chosen download's. On the server, asking for
  the waiting list or for one download also tidies the queue, so the page asks once when it is
  shown and once when a download is chosen, and never because a signal fired. What was decided
  in this sitting stays under "Decided just now", read-only.
- **The decisions** ("Use these files", "Find another copy", "Wrong download…" and the entries
  of "…") are one request each, in the `Ask` of their own button, and each asks first. The
  client goes on to fetch both lists under the decision's ticket, so the button's busy ends
  when the client says the decision was answered (`Ask.release()`), not when the ticket does.
- **Three ways of the client the stores are built around.** A list asked for while one of its
  kind is in flight is not sent under the asker's ticket (the ticket ends "not sent"), so a
  load then waits for the list instead of failing. The waiting list and a detail tell of
  themselves only when they differ, so a page counts its own request's end, not a signal. One
  loading flag serves every review request, so it proves nothing about any one of them.
- While Downloads is on top the frame's 4-second look asks for 50 downloads, otherwise 12. The
  frame reads both pages ahead after sign-in, as it does a title's page and Settings.
- A page that opens Downloads at a download it has just asked for says so (`justAsked`), and
  Downloads then reads "Elixir is setting it up. It will show here in a moment." until the list
  holds it.

Tests are `tests/qml/tst_GlasshouseDownloads*.qml` and `tst_GlasshouseReview*.qml`, with
`tests/qml/support/DownloadsClient.qml` as the stand-in client.

### The rebuilt Find & Add page

Find & Add is `src/qml/glasshouse/find/FindPage.qml` (it keeps the name the classic page had,
`objectName: "findMediaView"`), with the sheet "Add <title>" beside it (`AddSheet.qml`). Two
sheets of a title's page were rebuilt with it, because they share its parts: "Get episodes"
(`details/GetEpisodesSheet.qml`) and "Fix match…" (`details/FixMatchSheet.qml`).

- **The search.** `find/SearchStore.qml` holds the words, the kind, the rows and each row's
  buttons. A search is two requests of the client under one ticket; the store reads the shared
  result only when its own ticket ends, and only when the answer is for the words and kind it
  asked. Rows live in a `KeyedListModel` and stay, dimmed, while a new search is out. It
  searches after two letters and a short pause, at once on Return, and gives up after 30
  seconds with "Try again".
- **Where a result stands.** The search answer does not say whether a title is already asked
  for. The page keeps a `DownloadsStore` that asks for nothing and takes the list the frame
  fetches (50 while Find & Add is on top), so a row shows the same pill and sentence as
  Downloads. It takes that list only while results are on screen (`listening`): taking it costs
  a part of a frame, and with it the page took twice as long to open. A result is matched to a
  download by the id its own add returned, else by a shared id, else by title and year, and
  only within its own kind (a film never matches a show). The client keeps its last downloads
  list across a sign-out, so the page takes what the client holds only once the frame has heard
  a list in this sign-in (`Frame.downloadsHeard`).
- **Adding.** Each row has its own `Ask`. The three kinds of add share one answer in the client,
  so a row takes an id from it only when no other add of the same title was out at the same
  time, and never from the sheet's answer.
- **Where new titles come from** is the Settings store (`settings/FindStore.qml`), not a second
  copy: `WhereLine` shows its choice as one quiet line, and "Change…" (for someone who may
  change it in Settings) saves through that store.
- **The sheet "Add <title>".** `find/ScopeStore.qml` asks for the title's episodes once and holds
  the choice: the whole show, one season, ticked episodes, or a run. A season of more than 12
  episodes gets a filter. The summary line and the failure line sit in the part of `Sheet` that
  never scrolls. `ChoiceList` and `EpisodeTicks` (in `glasshouse/`) are the lists all three
  sheets use; both build only the rows in sight.
- **"Get episodes".** `details/GetStore.qml`. It asks once what can download, not every four
  seconds. A press for one episode sends that episode's key once: the classic dialog sent it
  three times, which the server refuses. The server takes no request for an episode of season 0,
  so the sheet does not offer one and says so. The words after a press come only from the keys
  that press sent, because the server folds a press into an older request for the same title.
- **"Fix match…".** `details/FixStore.qml`. Rows found by two lookups for one title are shown
  once; two titles of one name and year stay two rows, each with the id it is known by. A row
  can be used only when it carries an id the server writes for that kind of title. The sentence
  before the press says what the server will do for a film, a show or an anime, and that it
  cannot be undone from here. `ApiClient::applyReviewMatch` takes the server's plain "ok", and so
  does `ApiClient::runScan`: the server answers an applied match and a finished scan with that
  word, and the client used to tell both as failures.
- **What the client hands a page is not plain JavaScript.** Measured on Qt 6.9: a list from the
  C++ fails `Array.isArray()` (use `instanceof Array`); each read of a list's item, or of a
  client property, is a fresh object; a write into it is lost; and a value kept from a client
  property is a window onto that property, not a snapshot, so it reads the next answer. A page
  copies what it keeps. `tests/ClientListsCheck.cmake` (registered as
  `glasshouse-takes-the-clients-lists`) fails if a rebuilt page asks `Array.isArray`.
- **The downloads list is taken as texts.** Reading a list from the C++ value by value costs
  about a millisecond a download, at every four-second look. `ApiClient::mediaAcquisitionItemTexts()`
  gives each download as one line of compact JSON, made once per list; `DownloadsStore.take()`
  reads again only a download whose text changed. A client that has no such call has its list
  copied whole, as before.

Tests are `tests/qml/tst_GlasshouseFind*.qml`, `tst_GlasshouseScope*.qml`,
`tst_GlasshouseGetEpisodes*.qml`, `tst_GlasshouseFixMatch*.qml`, `tst_GlasshouseSheetParts.qml`
and `tst_GlasshouseDetailsSheets.qml`. Their stand-in client is
`tests/qml/support/FindClient.qml`, which hands out data the way the real client does (the four
facts above), ends tickets a turn later as the real client does, and refuses an add the server
would refuse; `tst_FindClientStandIn.qml` pins those ways. `DetailsFindClient.qml` adds the few
calls a title's page makes.

### The rebuilt player

The video player is `src/qml/glasshouse/player/PlayerPage.qml`. It keeps the name the classic
page had and its ways with the frame (`objectName: "playerView"`, it takes `stackView`, Back pops
it, and leaving ends the playback whatever happened). The page has the title of what plays, the
usual keys
(Space, Left and Right by 10 seconds, Up and Down for the volume, M, F, Escape), a click on the
picture to pause and a double click for full screen, the volume kept on this computer, the
pointer hidden with the controls, and a sign when the picture stalls.

With a capable server, **Audio and subtitles** offers subtitle search and download and a
timing correction preview with **Restore original**. The track menu keeps the current stream
available while the server prepares a bitmap subtitle switch. The scrubber can show a preview
frame above its timestamp and seeks when the viewer releases the control.

- **The files.** `PlayerPage` puts the parts together and decides what shows when.
  `PlayerCore` is the logic, not visual. `PlayerText` makes every word, and the rows of
  "Technical details". `NowPlaying` finds the title: the server's answer to "play" names none, so
  it reads what the page that pressed Play told the frame, the library and the episode names.
  `PlayerAutomation` is the scripted test runner, kept event for event. `PlayerSurface` is the
  mpv picture, alone so a test can give another. `PlayerTop` is Back, the title and the info
  button; `PlayerBar` the one floating bar, with `Scrubber`, `VolumeControl` and `TrackMenu`
  ("Audio and subtitles"). `SkipButton` and `NextCard` sit bottom right and stay when the
  controls hide. `BusyDisc` is the spinner and its line, `SeekNotice` the line for a refused
  seek, `StatePanel` "Finished", "Playback stopped" and "No answer came from the server.",
  `FailurePanel` a start that failed, `TechPanel` "Technical details", and `PlayerGlass` the
  tint under all of them.
- **The logic was carried over, not written again.** Each function, timer and handler of the
  classic player page (`views/PlayerView.qml`, removed with the classic look) is in
  `PlayerCore.qml` under its own name and with its own body. The table at the top of that file
  gives each one's lines in the old file and says "as it was" or what changed. The two drop-downs
  became `audioIndex` and `subtitleIndex`.
- **The machine of the reads** (written out where `PlayerCore.qml` handles them):
  - A load is a stream address given to mpv. The first read after it is thrown away: mpv may
    still answer for the file it is leaving.
  - A film the player seeks itself is loaded at the saved place. Nothing is fed to the clock
    until mpv's time reaches that start; then mpv's time less the offset is fed.
  - If the end is read before the start is reached, the file lacks the saved place: the film
    plays from its beginning, once. Four looks in a row that still show the end are the end.
  - On a stream the server restarts, one seek is out at a time. A newer place is kept, shown on
    the bar, and sent at the answer, whether that worked or was refused.
  - While a film opens, a seek or a Skip asks nothing of anyone. The place is kept and goes once
    the picture is there; if the start fails or Back is pressed, it is dropped.
  - On a stream the server restarts, nothing is fed to the logic while a place the person asked
    for is kept, so that place goes first: the logic's own skip of a part never goes out ahead
    of it.
  - After a seek's answer nothing is fed until the new picture moves; that ends the busy state.
  - The end is told once, and not while the next episode's countdown can run.
  - Anything busy for 60 seconds ends as "No answer came from the server.". "Try again" is
    offered only when a playback is held, so a second start never stands beside the first.
  - While a picture is awaited the surface is watched every 100 ms, so "Starting…" goes within
    a moment of the picture moving; the clock is still fed at most every half second.
- **Five corrections in the page.** A film sent as it is resumes with the picture at the saved
  place, not at its first second. The end of a film shows "Finished" over the last picture and
  ends the playback, instead of a black screen that went on asking the server. "Skip intro" moves
  the picture, not only the clock. The subtitle choice is kept: "Off" stays off, and another
  language stays through the restart it asks of a converted stream. A playback the server has
  ended is asked about no more.
- **The stand-ins** in `tests/qml/support/` are written from the real C++, line by line, because
  pages that passed every test were wrong in the real app. `PlayerDouble` imitates
  `playerController` as corrected: a property tells of a change only when it differs, and lists
  and maps come out as the C++ hands them over, which is not plain JavaScript. `MpvDouble`
  imitates the surface: mpv tells of nothing by itself, a read while a file opens gives an error
  value, and a load or a stop is carried out later, so a read may answer for the file being left.
  `PlaybackClient` answers nothing until the test says so, so late, crossed and missing answers
  can be played out. `PlaybackSession` holds the subtitle and volume settings.
- **Names a test or a capture plan presses:** `playerView`, `playerBack`, `playerTitle`,
  `playerLine`, `playerInfo`, `playerPicture`, `playerBar`, `playerScrubber`, `playerPlayPause`,
  `playerClock`, `playerVolume`, `playerVolumeSlider`, `playerTracks`, `playerTrackMenu`,
  `playerAudioRow<i>`, `playerSubtitleRow<i>`, `playerFullScreen`, `playerSkip`,
  `playerNextCard`, `playerNextPlay`, `playerNextCancel`, `playerBusy`, `playerStatePanel`,
  `playerStateAgain`, `playerStateBack`, `playerFailure`, `playerRetry`, `playerRetryFrom`,
  `playerRetryLower`, `playerFailureClose`, `playerFailureDetails`, `playerFailureCopy`,
  `playerTech`, `playerTechCopy`, `playerTechClose`, `playerSeekNotice`.

Tests are `tests/qml/tst_GlasshousePlayer*.qml` and, for the C++, `tests/PlayerControllerTests.cpp`.
Run them with the guarded runner: `tools/run_tests_sandboxed.py -R 'c10-qml|player-controller'`,
or `--program elixir-client-qml-tests` to see each QML test function's own result.

### The player's logic, corrected

Four corrections in the player's C++, and the volume kept.
Their tests are `tests/PlayerControllerTests.cpp` (registered as `player-controller`) and, for
the sign-in, beside the tests of `stopPlaybackSessionIfStillThere` in
`tests/AuthTransportTests.cpp`.

- **A failure's details stay words.** `PlayerController` asks "is this a text?" before "is this a
  list?" when it cleans a failure of secrets: in Qt 6 a text also converts to a list, so every word
  reached the screen letter by letter and the main line fell back to "Playback failed.". Now the
  main line is the server's own message.
- **Only a refusal of a request that carried a sign-in signs anybody out.** The client notes,
  each time it sends a request, whether a sign-in went with it. A 401 forgets the sign-in and
  tells `authExpired` only then. A request asked for when nobody is signed in and refused by the
  server fails like any other request: it says nothing about a sign-in. Before, such a refusal
  put "You were signed out." on the sign-in page after a person's own sign-out. The test
  stand-ins follow it.
- **A reset of the frame shows no old page again.** `Frame.resetAll` hides every old
  place before it changes which place is in sight, so a page kept from before (Home, most often)
  is never shown for an instant and asks for nothing. The Home page and the frame's keeper of
  episode names also ask for nothing while nobody is signed in.
- **Nobody is signed out by a playback that ended.** The server answers a seek, a heartbeat or a
  progress report with 401 "invalid session" when it no longer holds the playback. Refused again
  with a sign-in that was just renewed, that now means the playback ended: the client sends
  `playbackSessionGone(sessionId)` (and, for a seek, `seekFailed`) instead of signing out, and
  `PlayerController` sets `active` false but keeps `sessionId`, so leaving still tells the
  server. `sessionState` becomes "ended", but a playback that had already failed stays failed, so
  it can still be tried again. The seeks still out end with it: a later answer changes nothing,
  and the clock goes back to the last place the server really moved to, so leaving saves the
  true place.
- **A refused seek puts the clock back.** `seekFailed(sessionId, error, seconds)` names the target
  that failed. A failure of an older seek changes nothing while a newer one is out. A failure of
  the newest puts `seekOffset` and `localPosition` back to the last place the server really moved
  to: where the picture was before the seeks, or an older seek's place if that one worked, with
  that seek's address. Then it sends one progress report, so the saved place is true again; no
  report goes once the server has said the playback ended or failed, and a failed playback keeps
  its own reason on screen. A seek the client refuses before sending it (no server address, or
  during a sign-out) leaves the clock where it was.
- **A skip on a stream the server restarts happens only if the server moves there.** A part set
  to skip by itself is skipped only when a time is fed or where a seek lands: never inside
  `beginPlayback`, where its seek was asked and then forgotten, so the clock ran ahead of the
  picture, and never inside a refusal. Parts that skip by themselves one after another go with
  one seek. The "segment_skip" report goes only once the skip's own seek has worked and no seek
  of the person's overtook it, and never to a playback the server has ended or failed. A skip the
  server refuses did not happen: its parts are no longer marked, so "Skip intro" is offered again,
  also for a part set to skip by itself, which had no button, and that part is not skipped by
  itself again in that playback. A new playback or a retry tries again.
- **The scripted playback matrix gives each case a known subtitle choice.**
  `scripts/playback_client_automation_matrix.py` adds `subtitle_mode` "track",
  `preferred_subtitle_language` "eng" and an empty `preferred_subtitle_title` to every case's
  capabilities unless the case sets its own, so what an earlier run left stored no longer reaches
  the server. The page's own choice on a film sent as it is still follows the stored one.
- **The volume is kept on this computer.** `sessionManager.playbackVolume` (0 to 100, 100 at
  first) and `playbackMuted` are stored as `playback/volume` and `playback/muted`, beside the
  subtitle choice. A stored volume that is not a number reads as 100.

### The rebuilt Welcome and sign-in page

The sign-in page is `src/qml/glasshouse/welcome/WelcomePage.qml`: one glass card over drawn
hills, with no sidebar and no toolbar. It keeps the name the classic page had and its ways with
the frame (`objectName: "connectView"`, it takes `stackView`, `notice` and `noticeKind`). After a
sign-in the frame chooses the first page: the first start for the person who runs the server,
else the library (see the add-on store, below).

- **The files.** `WelcomePage` puts the parts together. `WelcomeStore` is the logic, not visual:
  which face shows, the servers offered, the address typed and its check, each account request by
  the number of its press, the online account, and each field's error. `WelcomeText` makes every
  word, and is the one place that turns an answer into a field and a sentence. `WelcomeCard` is the
  card: the drop, "Elixir", the line of welcome, the note or the line that belongs to no field, and
  a scrolling middle with one of four faces: `SignInFace`, `ServerFace` (with `MoreOptions`),
  `CreateFace` and `PasswordFace`. `ServerRow`, `NoticePill`, `ServerLine` and `HillsGround` are its
  parts. Settings' `ServerStore` is made by the store and lends the card its checks and words for
  addresses, rows and how to reach the server.
- **Only Continue changes the server.** Typing an address writes nothing. At Continue a row is
  taken as it is; a typed address is checked with Settings' own checks, then asked for
  `GET /health` (`apiClient.checkServer`): only an Elixir server's answer is written, with the name
  it gave. With no port and no `https://` typed and no answer, it is tried once more at port 44301.
  Continue also writes the chosen server's id as the classic page's "Use" did (the online
  account's id for one of its rows, empty otherwise); it does not write how to reach the server,
  which has its own control under "More options".
  Continue on the server already in use writes nothing at all (unless one of the online account's
  rows carries an id that differs). Taking
  a different server empties the password typed and forgets a new password under way. Nothing
  chooses a server by itself: on a first start (no email kept, the address a fresh installation
  starts with) the first server that answers is offered, and taken only at Continue; opened from
  the sign-in face, the server face offers the server in use while its row can be chosen. Every row
  is checked with `checkServer`, so "Answers" means an Elixir server answered. A sign-in kept for
  the chosen server is brought back by the card ("Signing in to …").
- **A press has a number.** `signIn`, `createAccount`, `askPasswordReset` and `finishPasswordReset`
  give one back, and the card acts only on the `accountRequestFinished` with that number. One press
  at a time; after 30 seconds the press gives up and says no answer came, and a late sign-in that
  worked still signs the person in (a reset that worked after its give-up is told too). A sign-in
  or a new account pressed while a renewal of the kept sign-in is out is held, and what
  became of the renewal is judged a turn after it ends: the press is sent when the renewal got no
  answer and the sign-in is still kept, and dropped when it signed the person in or was refused
  (the frame then builds the page again with its note); the frame's half-minute
  check asks for no renewal while the page has a press under way. "Try again" while a renewal that
  gave up is still out shows the wait again and sends nothing. Empty fields and a new password
  under 8 characters are said under their fields and nothing is sent. The email is kept when a
  request is sent, not at every key; the password is never kept, is selected after a refusal, and
  is emptied when the page goes.
- **Answers in words.** `WelcomeText.said` reads an answer by its status and code (and, where two
  refusals share both, by the server's exact message) and gives the field and
  the sentence; the server's text is never shown. 502, 503 and 504 read as "isn't answering", and
  a server whose name is known and whose answer cannot be read is told so by its name.
- **The online account** under "More options": one press at a time, busy, with the same 30-second
  give-up. Its answers carry no number: a refusal is shown for the press under way, a sign-in that
  works always ends that press and clears its errors, and so a late refusal of an earlier press can
  be shown under a newer one until that one's own answer comes. Its own
  code is read (a wrong password, a taken email), anything else is one plain line, and its
  password is emptied when a sign-in to it works. Where Settings' line for its list would name a
  place the card does not have, the card says its own words.
- **Signed in, the road the classic page took:** "Signed in" for a moment, then `fetchLibrary`,
  the stack cleared and the frame's first page pushed (a stack with no frame, made in a test, gets
  the first start). A sign-in that appears while the card shows (the frame's
  half-minute check renewing a kept sign-in) takes that road too; one brought back with
  `sessionRestored` is opened by the frame.
- **A kept sign-in whose server does not answer is kept.** The card says "<server> isn't answering.
  Elixir will sign you in when it is back." and the frame's half-minute check brings the person in.
  Once the server has answered a press of the card's own, the line is no longer said.
  While a kept sign-in is being brought back the card shows "Welcome back." and a wait, with no
  fields.
- **The notice** comes from the frame as a kind ("signedOut", "online"); the card says its own
  words for it and never the server's text. The frame clears it at a sign-in that worked and at the
  next sign-out; when the online account's sign-in runs out while the page shows, the frame hands
  the page the notice in place, without building it again, and the card says it. A new password is
  set in two steps; the reset code the server hands back is kept out of sight.
- **A small window.** The card is 420 wide down to a 468-wide window, then the window's width less
  32. When it does not fit in height its middle scrolls inside the card, what is cut fading out at
  each cut edge (through a mask: nothing is painted over the glass), and a part just unfolded is
  brought into sight; under 620 high the drop is smaller and the card may come within 12 of its
  room's edges, so the sign-in, new-account and new-password faces fit an 800 by 600 window.
- **Under the window's buttons** the hills run to the window's top; the card stays clear of that
  strip, and the frame lets the strip move the window.
- **Names a test or a capture plan presses:** `connectView`, `welcomeCard`, `welcomeLine`,
  `welcomeNotice`, `welcomeProblem`, `welcomeProblemAction`, `welcomeBack`, `welcomeRestoring`,
  `connectAccountEmail`, `connectAccountPassword`, `welcomeShowPassword`, `welcomeEmailError`,
  `welcomePasswordError`, `connectSignIn`, `welcomeForgot`, `welcomeCreate`, `welcomeDifferent`,
  `serverRow:home:N`, `serverRow:account:N`, `serverLookAgain`, `serverAddress`,
  `serverAddressError`, `serverContinue`, `serverMore`, `serverReach`, `onlineAddress`,
  `onlineEmail`, `onlinePassword`, `onlineSignIn`, `onlineCreate`, `onlineError`, `createEmail`,
  `createPassword`, `createSubmit`, `createAlready`, `createSignInInstead`, `resetEmail`,
  `resetCode`, `resetNewPassword`, `resetContinue`, `resetSave`, `resetHaveCode`; the timer
  `accountAuthGiveUp`. The page exposes `store`, `text` and `card`.

Tests are `tests/qml/tst_GlasshouseWelcome*.qml` and `tst_WelcomeStandIns.qml`; the frame's part,
with the real page in the real frame, is in `tst_GlasshouseFrame.qml`. The stand-ins
`tests/qml/support/WelcomeClient.qml`, `WelcomeSession.qml`, `WelcomeDiscovery.qml` and
`WelcomeOnline.qml` are written from the real C++: the two new signals come a turn later, a list
from the C++ is read by `count` and `get(i)` and fails `Array.isArray`, and a change of address
drops what is under way in the client's order.

### The sign-in's C++, corrected

Additions to `ApiClient` beside the old calls, which are unchanged, and two corrections. Their
tests are in `tests/AuthTransportTests.cpp` (registered as `a13-auth-transport`).

- **Numbered account requests.** `signIn`, `createAccount`, `askPasswordReset` and
  `finishPasswordReset` send what `login`, `signup`, `startPasswordReset` and
  `completePasswordReset` send, by the same code and with the same old signals, and return a
  number, never 0, from one counter. Exactly one `accountRequestFinished(id, ok, detail)` comes for
  each number, a turn later and after the old signals, also when the request is dropped. `detail`
  holds `kind`, `stage`, `status`, `code`, `message` (for the record only), `answered`, `readable`
  and `cancelled`, and for a reset's start that worked `resetCode` and `expiresAt`. The reset code
  is never logged.
- **A check of an address.** `checkServer(address)` asks `GET <address>/health` with no sign-in,
  no redirects and a limit of 8 seconds, outside the app's own requests; several may be out at
  once. `serverChecked(id, result)` gives `address`, `answered`, `status`, `isElixir`, `name` (the
  server's `mdns.name`), `error` and `timedOut`.
- **A password reset that worked is no longer told as failed.** `completePasswordReset` takes the
  server's plain "ok", so `passwordResetCompleted` comes.
- **A server that is off no longer makes the app forget the sign-in.** A renewal of the sign-in
  that the server refuses (400, 401, 403) ends it as before. Any other failure (no answer, a 5xx,
  an answer that cannot be read) keeps the kept sign-in, tells no `authExpired`, and sets
  `signInKeptUnanswered`; the next renewal that succeeds tells `sessionRestored`, so the frame
  opens the app as after a restore. Each of a renewal's two requests (`POST /api/v1/auth/refresh`,
  then `GET /api/v1/auth/session`) has 20 seconds; then it ends as nothing answered, so a server
  that takes the connection and says nothing is treated as one that is off. No other request has
  that limit. The frame's 8-second wait for the stored sign-in of a newly chosen server no
  longer signs out while that renewal is still out or got no answer.
- **A reset started without a code, the set-up code, too many tries, a right refused.** A
  reset's start answered `{"status": "accepted"}` without a code is a reset started, with
  `resetCode` "" in `detail` (any other answer without a code is not an Elixir server's, as
  before): the card shows "Reset code" at once, with the quiet line "Ask the person who runs this
  server for a reset code." under it (the field's helper, also what a screen reader is told with
  the field) and the hint "Type or paste the code". A code handed back is kept out of sight as
  before.
  `createAccount` and `signup` take a third value, the first account's set-up code, sent as
  `setup_code` only when it is not empty (otherwise the request is exactly the old one).
  Sign-up's refusals are read by their code: `signup_closed` is said under no field (and the
  set-up code field goes); `setup_code_required` brings the "Set-up code" field onto the create
  face (`createSetupCode`) with the quiet line "This server has no account yet. Type the set-up
  code shown on the server's computer when it starts." under it, keeping what was typed; and
  `setup_code_wrong` is said under that field (`createSetupCodeError`), as is "Type the set-up
  code." when it is pressed empty, and then nothing is sent. The field and what is in it stay
  through Back; they go with a change of address, with `signup_closed`, and once the account is
  made. While the code is asked for, "I already have an account" and the password's "At least 8
  characters" are not shown (Back stays); both come back when the field goes. A 429 from a
  sign-in, a new account, either step of a reset or the online account says "Too many tries."
  with the wait in words when the answer's `Retry-After` gives whole seconds (`retryAfterSeconds` in `detail` and
  in `requestFailedDetailed`'s error): seconds, minutes, hours above an hour, "a day" from a day
  on. Of an ordinary request's answers only a 401 ends a sign-in: a 403 or a 429 renews nothing
  and forgets nothing, and a renewal answered 429 keeps the kept sign-in. The add-on shop's
  "set-up needed" answer (409) is given in one plain line instead of the server's text on the
  add-on routes, network protection's routes, an add-on's set-up retried and the library's delete
  and restore routes; the shop's own pages keep the words they had.

### The rebuilt Add-ons page and one add-on's page

The Add-ons place is `src/qml/glasshouse/addons/AddonsPage.qml`, and one add-on's page (also a
set's page) is `AddonPage.qml` beside it. They keep the names the classic pages had, for the
frame and the tools (`objectName: "extensionsView"` and `"extensionControlView"`), so the sidebar
lights "Add-ons" for both and the toolbar says "Add-ons".

- **Where they open.** The frame's "extensions" page is `addons/AddonsPage.qml`, handed
  `stackView` and `openLiveRequested`. `frame.openAddon(extensionId, instanceId)` opens one
  add-on's page in the Add-ons place wherever it was asked for: the list first, the add-on's page
  over it (handed `stackView`, `extensionId` and, when one is said, `instanceId`, the copy of an
  add-on set up more than once), so Back leads to the list and a second Back to where the person
  was. The same add-on's page already over the list is shown as it was left (when a copy is said,
  only that copy's page; another copy's page is replaced); signed out it is the
  same as opening Add-ons; an empty id does nothing. From another place the add-on's page is built
  over the list while the Add-ons place is still hidden (anything else above the list is taken
  away first, at once), and only then does the place come into sight, so the list is never shown
  and only the add-on's page reads the status. With the place in sight, pages above the list are
  replaced by the add-on's page in one step. Inside the Add-ons place a card pushes the add-on's page on its own stack, and a set's
  page pushes a part's page on its own stack, so Back from a part leads to the set. Downloads'
  "Open the add-on…" calls `openAddon`. A test or a capture plan finds the Add-ons page as the
  first page of the Add-ons stack (`get(1)`), never by its name alone (the classic Add-ons pages
  carried the same name). "Get more add-ons" and "Get add-ons" push the add-on store on the page's
  own stack, and a button of an add-on's page that asks for add-ons of a kind pushes the store
  over that page with that kind (see the add-on store, below).
- **"What's wrong" when every copy is off.** When the server says every copy of an add-on is
  turned off (`instances_disabled`), "What's wrong" says "Everything in it is turned off." with
  "Turn it back on to use it." and the button "Turn on" (not for an add-on from the store that is
  itself off: that one says it cannot be turned on from here yet). The button turns ONE copy back
  on, right there: the one the server calls "default", else the first
  (`setExtensionInstanceEnabled(id, true)`). When the copies are not known yet (the details were
  not opened) the press reads them first, under the same `Ask`, then sends; busy throughout, one
  press at a time, each step heard by its own ticket. When it ends the status is read again, so
  "What's wrong" and the head say what the server says. A refusal is said on the button's own line
  ("Couldn't turn it on." and why) with "Try again"; copies that cannot be read, or none at all,
  end the press in words too. Nothing is sent while signed out. The list's card for such an
  add-on, which has no button, says "Everything in it is turned off. Turn it back on from its
  page."
- **The files.** `AddonsText` makes every word of both pages and is the one place that turns a
  state or an answer of the server into plain words (`statusOf`, `sentenceOf`, `canTurnOff`,
  `canTurnOn`, `iconOf`, `whatsWrongOf`, `pressFailed`, `summary`, `keySheet` and the rest); it
  keeps nothing and reads no client. `AddonsStore` is the list's logic; `AddonStore` and
  `KeysStore` are one add-on's page and its saved keys. The list's parts are `AddonCard`,
  `AddonsSummary`, `AddonsBanner` (the add-on engine while it is unwell) with `EngineSheet`,
  `AddonsPanel` (the calm panel for someone the server refuses, the orange one for a server whose
  owner is not yet known to it, and "Nothing from the add-on store yet."). The
  add-on page's parts are `AddonHeader`, `WhatsWrong`, `AddonSection` (one of the server's
  sections), `AccountGroup` (an account's fields, and the wait while it is connected in the
  browser), `AddonDetails` (closed: version, kind, where it came from, its copies, the server's
  inner sections), the rows `FieldRow`, `ValueRow`, `EntityRow` (a list row, a saved key, an
  extra, the empty row), `PartRow` and `NoticeLine`, the line under a control `ActionLine`, and
  the sheets `KeySheet` (with `KeyField`) and `PromptSheet`. A More menu is the kit's `MoreMenu`.
- **What the list's store promises.** The cards are a `KeyedListModel` keyed by the add-on's id,
  ordered by name, one card for a set; an answer changes cards in place and builds none anew. The
  status is asked for when the page comes into sight, then every 5 seconds while it stays in
  sight, one request at a time, and once each time it comes back; the 5-second clock starts again
  whenever a status read ends. The catalogue follows only a status read that ended well; after a
  catalogue read failed or was given up on, it is asked again at the next good read that came
  from coming into sight or from "Check again", and from the clock no sooner than 30 seconds
  after the failed ask. "Check again" while a read is out takes that read as its own. Nothing is
  asked out of sight (`active` is `visible` and signed in). A press on a card is its own request
  ticket. A press of the card's own button is busy on that button, then shows the done tick or
  goes back; a press from More shows "Turning off" or "Turning on" as the card's status and no
  tick. The reason is in red on that card alone, and a card whose add-on is not working has its
  line in red with the mark. A card's sentence takes the room its button leaves, wraps to two
  lines and is cut after the second (whole in its tooltip). A failed read keeps the last answer
  and says "May be out of date" once. Refused as not the owner: the calm panel and no more
  asking; refused until the server is set up: the orange panel with "Check again". "Turn off"
  asks nothing; "Remove…" asks first, and an add-on from the store is removed through the
  store's own call. A removed card stays "Removing" until its ticket ends and is then gone at
  once (the client's removal signal); a status answer that still lists it right afterwards does
  not bring it back, only one two answers later does (it was installed again). A failed removal
  comes back with its reason. When a card that holds the keyboard goes, the keyboard goes to the
  next card, else the one before, else "Get more add-ons". A reset of the add-on engine asks
  first; then the page checks again on its own clock and gives up after 90 seconds with what the
  server last said; once the engine works the sheet offers only "Close". A change of person or
  profile starts the store anew, and so does a sign-in that comes back after a sign-out. The
  emptying of the client's lists at a sign-out is seen whichever of its signals comes first.
- **What one add-on's stores promise.** The page is drawn from the server's page for the add-on;
  the store keeps its own copy, and takes the client's one shared slot only for its own add-on
  and only when no newer request is out. Each section owns keyed lists of its fields, rows,
  notices and buttons, so a row keeps its object, what was typed and the keyboard through an
  answer. Every save and button is its own ticket under the pressed control's `Ask`; one write at
  a time; a switch or a choice shows the new value only once the server has taken it. After a
  write the page takes the answer it got and reads the status once; it reads again every 2.5
  seconds only while the server's page says work is going on and the page is in sight, and
  every 1.5 seconds while an account set-up in the browser is waited for ("Cancel" ends it; a
  second "Connect" is not live meanwhile, and the connect press shows no done tick). The store
  also hears the end of its write by the ticket itself, a turn after the client's
  `requestFinished`: when the answer removed the pressed control's row (a key removed from its
  own row), and its `Ask` with it, the page still ends the write and reads the status once. A
  write, the set-up check and the status read each have a time limit of their own. While a write
  is out, or the add-on is gone (removed from here, or no longer in the status), `locked` keeps
  every write control off; a gone add-on shows no old status word and its page is not read
  again, and a first load or a "Check again" that finds it gone says so in place of a failure. A
  button that needs keys asks only for the missing ones, stores them, then runs. A removal pops
  the page only when it is on top. `KeysStore` filters the saved keys itself by the add-on's
  copies. A sign-out, or the store starting anew, sends `forgetTyped()`: the page closes its
  sheets and every typed key is emptied.
- **Keys.** One field for every key, password and file (`KeyField`): dots, the eye, emptied the
  moment it is saved (undo cannot bring it back), never shown again; the eye closes when the
  field loses the keyboard, leaves sight, or the sheet closes. The sheet's Save is live only when
  every field holds something other than spaces. A value is never written to a log, a toast or
  the console, and the stand-in client hides it in its notes.
- **Names a test or a capture plan presses** (the full lists are at the top of each file):
  `extensionsView`, `addonsScroller`, `addonsGrid`, `addonsHeadline`, `addonsDetail`,
  `addonsStale`, `addonsGetMore`, `addonsCheckAgain`, `addonsLoad`, `addonsBanner`,
  `addonsChecking`, `addonsCheckingRing`, `addonsBannerButton`, `addonsPanel`, `addonsPanelButton`, `addonsNothingFromStore`,
  `addonsGetAddOns`, `addonsQuestion`, `addonsEngineSheet`, `addonsEngineReset`,
  `addonCard:<id>`, `addonStatus:<id>`, `addonSentence:<id>`, `addonAction:<id>`,
  `addonMore:<id>`; the timers `addonsClock`, `addonsEngineFollow`, `addonsPressWatch`,
  `addonsResetWatch`. On one add-on's page: `extensionControlView`, `addonScroller`,
  `addonLoading`, `addonLoadFailed`, `addonTryAgain`, `addonGone`, `addonHeader`,
  `addonHeaderAction:<id>`, `addonMore`, `addonWhatsWrong`, `addonWhatsWrongAction`,
  `addonSection:<id>`, `addonField:<id>`, `addonToggle:<id>`, `addonSelect:<id>`,
  `addonEntity:<section>:<id>`, `addonNotice:<section>:<code>`, `addonParts`, `addonPart:<id>`,
  `addonExtras`, `addonExtra:<id>`, `addonKeys`, `addonKey:<id>`, `addonKeyReplace:<id>`,
  `addonKeyRemove:<id>`, `addonRightNow`, `addonDetails`, `addonDetailsToggle`,
  `keySheet`, `keySheetField:<key>`, `keySheetSave`, `promptSheet`,
  `promptField:<id>`, `promptSubmit`, `confirmSheet`; the timers `addonWorkTimer`,
  `addonSetupTimer` and `addonSetupDoneTimer`. Both pages expose `store` and `text`; the add-on page also `keys`.

Tests are `tests/qml/tst_GlasshouseAddons*.qml`, `tst_GlasshouseAddon*.qml` and
`tst_GlasshouseKeysStore.qml`, each also registered on its own (`ctest -L addons`, which takes in
`tst_AddonsStandIn.qml` too); `tst_GlasshouseAddons.qml` also puts both real pages in the real
frame, checks that the files of both pages and of the add-on store's page load from the app's
resources, and counts one
status read for an add-on opened in the real frame by every road. The frame's part is in
`tst_GlasshouseFrame.qml`. The one stand-in client is `tests/qml/support/AddonsClient.qml`,
written from the corrected C++ (lists that fail `Array.isArray`, fresh reads, lost writes, kept
values that are live; the emptying at a sign-out, every slot emptied first and then the signals
in the C++'s order; an old status answer thrown away), pinned by `tst_AddonsStandIn.qml`. The
whole QML run (`c10-qml`) has 30 minutes.

### The add-on pages' C++, corrected

Two additions to `ApiClient`, and three corrections. Their tests
are in `tests/AuthTransportTests.cpp` (registered as `a13-auth-transport`).

- **A saved key replaced or removed.** `updateSecret(secretId, value)` sends
  `PATCH /api/v1/extensions/secrets/<id>` with `{"value": ...}` (the value exactly as given), and
  `deleteSecret(secretId)` sends `DELETE` to the same address. An empty id, or an empty value, is
  refused before sending with "Secret id is required." or "Secret value is required.". On an
  answer that worked, each reads the whole list of saved keys again under the same request
  ticket. They have no signal of their own; a refusal comes on the usual failure signals. Only
  the body's key names reach the log, never the value.
- **Emptied at a sign-out and a change of server or profile.** The add-on lists, the status of
  each, the last add-on's page, plans and runs and the names of saved keys are emptied, and their
  change signals sent (only where a slot held something), before the sign-in's own change is
  told. A request asked for from inside one of those signals is turned away and not sent. So is
  one asked for while the requests still out are being cut off and failed (from a failed
  request's error handler or a `requestFailed` listener): it ends at once with the road's own
  words ("Signed out.", "Server changed." or "Profile changed."), goes to no server and starts no
  renewal of the sign-in.
- **An older status answer is thrown away.** Each status read takes a number from a counter that
  only grows; an answer older than the newest one kept changes nothing and still ends its ticket
  well. A failed answer never moves the mark.
- **A removal from the add-on store is given time.** It has 5 minutes
  (`marketplaceRemovalTimeLimitMs()`) in place of the 15 seconds every other store call keeps;
  when it runs out it ends as nothing answered ("No answer in time.", code `timed_out`).

### The rebuilt add-on store, install sheet and first start

The add-on store is `src/qml/glasshouse/addons/StorePage.qml`, installing is one sheet over every
page (`InstallSheet.qml`), and the first start, shown once to the person who runs the server, is
`FirstStartPage.qml`. They keep the names the classic pages had (`objectName:
"communityMarketplaceView"` and `"marketplaceSetupView"`), so the sidebar lights "Add-ons" for the
store and the first start takes the whole window. The Welcome page's fallback for a stack without
a frame (made in a test) names the same first start the frame does.

- **Where the store opens.** "Get more add-ons" and "Get add-ons" on the Add-ons page push the
  store on that page's own stack, showing every kind of add-on; a button of an add-on's page that
  asks for add-ons of a kind pushes the store over that page with that kind, so Back comes back
  to it. The frame's page source "store" and `frame.openStore(filter)` (the filter is `{ kind,
  capability, label }`, plain strings) open it from anywhere else, as `openAddon` does: the list
  first, the store over it, built while the place is still hidden; no page calls it yet. A test
  or a capture plan finds the store through its `store`, never by its name alone.
- **The store's page.** A search field and the kinds of add-on, then one list in up to three
  groups: "From Elixir" (what Elixir brings itself) and "From your lists" (the entries of the
  outside lists the server is set up with), each drawn only when it has rows, and "From other
  people" (the add-on store's search), with "More results", or one line saying why it is empty. Beside it, or under it in a narrow window,
  "Before you install" and "Have a file from a developer?". One status line says when the store
  is not set up, not connected, connecting or could not connect, what a failed search said, and
  an install under way. A row opens "About this add-on" (or, once installed, the add-on's own
  page); its button starts the install. A refusal of the server shows the add-on pages' panel in
  place of everything else. The keyboard: once the store has been judged, the search field takes
  it when the store can be searched; otherwise the page takes it and no control is ringed.
- **What the store's page promises** (`StorePageStore`). Only in sight, one request of a kind at a
  time, each with a limit: the store's settings when the page comes into sight, every 5 seconds
  while it is loading or connecting and every 20 seconds otherwise; the search after a pause in
  the typing (at once for a kind or Enter), read a quarter of a second after its first answer,
  every second while the store is still checking and every 25 seconds once ready; the list of
  installed add-ons only when the client holds none. The rows are three `KeyedListModel`s, changed
  in place. A refusal is said once and nothing more is asked until "Check again". What the client
  empties is never taken as an answer: in sight the store starts anew, out of sight it marks what
  it holds as old and starts anew when it comes back. The page calls `store.letGo()` when it goes.
- **One install at a time, the frame's.** The frame owns the only `InstallStore`
  (`frame.installs`) and builds the sheet the first time it is wanted, in its layer
  `installSheets`; `frame.openInstall(request)` begins an install and opens the sheet (while
  another runs, the sheet shows that one; a person the install store refuses gets no sheet), and
  `frame.seeInstall()` opens it again. So an install goes on whichever page the person moves to:
  the store's status line and the Add-ons page's summary say "Installing <name>" with "See steps"
  (`InstallLine.qml`). A sign-out or another person throws the install away with what was typed.
  The sheet shows the steps its kind of install has, four for an add-on from the add-on store
  and two for one from the server's lists, as rows of a keyed list patched in place; only the
  open step's inside is built. Every press is its own request ticket, busy on its own button
  while every other button waits. A press made while the app's own check of the install is out
  waits, busy, and goes when the check ends if it still fits; after 20 seconds it is let go with
  words. The install is checked once a second while the sheet is open (an add-on from a list
  every 2 seconds, a set from a list never) and every 5 seconds while only the store's page is in
  sight, never otherwise; after a failed check every 5 seconds, and only while the sheet is open;
  never while a step waits for the person. One failed check never takes the steps away: the sheet says so over the last view the
  server sent. A typed key lives in its field only: "Continue" hands the store a function that
  reads and empties the fields at the moment the set-up really goes out, and every close empties
  them.
- **The store's rows in Settings** (Add-ons & sources, `SourcesStorePart.qml`, for the person who
  runs the server only): how the store is connected, with "Try connecting again"; the safe
  connection; helping run the store; the data limit; paid support; a VPN file of your own; and
  details for fixing problems, closed at first. Each change is sent at once, alone, under the
  pressed control's `Ask`, which stays busy on its old value until the server answers; the other
  rows wait meanwhile. Turning the safe connection on, "Automatic" for helping, and paid support
  ask first in a sheet that shows what is agreed to (`StoreTermsSheet.qml`); turning the safe
  connection off asks a question. The VPN file is pasted into one hidden field
  (`StoreVpnFileSheet.qml`); "Saved" is said only for a save of this visit, because the server's
  list of protection profiles leaves the store's own file out, and no "Remove…" is offered. The
  store (`StoreSettingsStore`) reads by the client's light read, which empties nothing other
  screens show, again 10 seconds after each read while the group is in sight. "Check for new
  add-ons" and the sources' switches are the owner's too; anyone else sees the switches off with
  one line saying who can change them.
- **The download apps' rows** (Downloads & privacy, `settings/PrivacyDownloadAppsPart.qml` with
  `DownloadAppsStore`, the owner's only): the server's own download speeds, sent at once, and how
  each of Elixir's download apps is doing, read while the rows are in sight and again every 15
  seconds.
- **The first start.** The frame's page source "setup". The frame makes it after a start or a
  sign-in only for the person the client takes for the one who runs the server
  (`frame.firstStartWanted()`); everyone else gets the library at once and never sees it. The page
  checks again, reads the store's settings once, and goes to the library at once unless the
  server runs the store and its choices are not made yet. Its card offers the safe connection
  (where the server uses it), helping run the store and the data limit; "Continue" saves them in
  one request (after the agreement, when helping is chosen and not yet agreed to) and turns the
  safe connection on after them; "Not now" saves nothing, and the page is offered again at the
  next start. It starts no search and installs nothing. Refused as not the owner it goes to the
  library without a word; a server that cannot tell yet who runs it shows the orange panel with
  "Check again" and "Not now".
- **Words.** `StoreText.qml` makes every word of the store, the sheet, the store's rows and the
  first start, and takes the words both share from `AddonsText`; the store's own refusals are
  turned into plain words in one place (`Plain.storeRefusal`). One sweep in
  `tst_GlasshouseAddonsText.qml` holds both files to the app's plain words.
- **Names a test or a capture plan presses** (the full lists are at the top of each file):
  `communityMarketplaceView`, `storeSearch`, `storeTags`, `storeStatus`, `storeGroup:<group>`,
  `storeRow:<id>`, `storeRowButton:<id>`, `storeMoreResults`, `storeFileLink`, `storeAboutSheet`,
  `storeFileSheet`; `installSheet`, `installStep:<n>`, `installCancel`, `installSecondary`,
  `installPrimary`, `installLine`, `installLineOpen`; `storeConnectionWord`, `storeVpnSwitch`,
  `storeHelpChoice`, `storeLimitChoice`, `storePaidSwitch`, `storeVpnFileButton`,
  `storeDetailsToggle`, `storeTermsSheet`, `storeVpnFileSheet`, `downloadSpeedChoice`,
  `downloadApp:<id>`; `marketplaceSetupView`, `firstStartCard`, `firstStartContinue`,
  `marketplaceSetupLater`.

Tests are `tests/qml/tst_GlasshouseStore*.qml`, `tst_GlasshouseInstall*.qml`,
`tst_GlasshouseSettingsStoreRows.qml`, `tst_GlasshouseSettingsDownloadApps.qml` and
`tst_GlasshouseFirstStart.qml`, each also registered on its own with a limit fitting its run
(`ctest -L addons`). The frame's part is in `tst_GlasshouseFrame.qml`. They use the one stand-in
client, `tests/qml/support/AddonsClient.qml`, which now has the store's calls too, in the C++'s
order (the change in the answer's own turn, a follow-up read under the same ticket, the end of
the ticket a turn later); the download apps' rows use Settings'
`tests/qml/support/SettingsClient.qml`.

### The add-on store's C++, corrected

One new signal and three new properties of `ApiClient` that the install store needs, and
corrections. Their tests are in `tests/AuthTransportTests.cpp`
(registered as `a13-auth-transport`).

- **The install's own notice.** `marketplaceInstallationViewChanged` is told only when the
  install's own view changed (the install and its id, whether an install request is out and
  whether it is the app's own check, its notice, the kept start and decision, the developer's
  file, the last good view), never by the search, whose every answer still tells
  `marketplaceInstallationChanged`. It comes after that signal, in the same turn. A page that
  follows an install listens here.
- **The app's own check, told from a press.** `marketplaceInstallationPolling` is true while the
  install read that is out is one a page asked for (`pollMarketplaceInstallation`,
  `fetchCurrentMarketplaceInstallation`), and false for the read the client sends by itself after
  a start or a decision. It adds no call and holds no press: the install store holds a press made
  meanwhile.
- **The last good view.** `marketplaceInstallationLastGood` and
  `marketplaceInstallationLastGoodAt` (milliseconds; 0 when there is none) keep the last view of
  an install the server sent. They are kept when a check fails or cannot be read and across a
  change of session that keeps the same person; emptied when the server holds no install, at a
  new start, and when the store is emptied for another person or another server.
- **A set-up sent again.** A set-up sent again with other values goes out under a new request
  number, so the server takes it as a new set-up; the very same values keep their number, so a
  lost answer can be asked for again. The values are told apart by a keyed fingerprint; they
  themselves are never kept. (The classic install pane's corrected set-up was refused by the
  server before this.)
- **The store's lists emptied.** At a sign-out and a change of server or of profile, the store's
  settings, its connection's line, the search and the install (its view, its targets, the
  developer's file) are emptied first, then each change is told once, only where something was
  held, inside the window that turns away what a page asks for from those signals, as the add-on
  lists are. At a change of session that keeps the person signed in they are emptied the same
  way and nothing is turned away.

### The rebuilt Live TV pages

Live TV is `src/qml/glasshouse/live/LivePage.qml`, the place's first page, handed its own
`stackView` and nothing else: it reads the Live connection itself through the browse calls below,
never through `liveCatalogModel`, the model the classic Live page read. One programme is
`ProgrammePage.qml` and the Live player is `LivePlayerPage.qml`, both pushed on the same stack.
They keep the names the classic pages had (`objectName: "liveView"`, `"liveDetailsView"` and
`"livePlayerView"`), so the sidebar lights "Live TV" for all three, the player takes the whole
window (with the strip under the window's buttons black, as over a film), and the frame closes a
player before it goes to another place.

- **The roads between them.** A card opens its programme; the play button of a card on now, and
  "Watch" on a programme, open the player with `{ stackView, providerId, itemKey,
  streamOptionKey, title, listedEnd, provider, programme }` (`listedEnd` a number of milliseconds
  or null). Back from the player ends the playback and leads to the page it was opened from; the
  player's "Open the programme" pops back to that programme's page and reads it again, or takes
  the player's place with it. The toolbar's Back pops a programme.
- **The roads out.** "Connect <name>…" on Live TV and on a programme calls the frame's
  `openAddon` with the add-on's id and, when it is known, the add-on's copy as a second value;
  in the player the add-on's page is pushed over the player on the Live stack (the
  frame's page source "addon"), and popped again when the add-on's account is connected, and the
  player tries once more. "Open the add-on store" calls `frame.openStore()` with no filter; "Set
  it up" for the VPN calls `frame.openLiveSetup("protect")`. Add-ons' "Open live TV" calls
  `frame.openLive()`.
- **The toolbar's refresh.** The frame draws one refresh button at the toolbar's right for the
  page on top when that page offers `refreshShown`, `refreshBusy`, `refreshLabel` (its spoken
  name) and `refreshNow()`: the button `liveRefreshButton` in its slot `liveRefreshSlot`, and the
  spinner `liveRefreshBusy` in its place while the page reads. Live TV offers it in every state
  but its first loading and signed out; its name is "Refresh Live streams".
- **The keyboard.** `frame.openLive()` (the sidebar's "Live TV", Add-ons' "Open live TV" and
  tools) gives the Live page on top the keyboard: Live TV, or one programme's page when the person
  left from there. Live TV and a programme take it back when they come on top again while in
  sight and hand it to the card or button that had it; the player takes it when it comes on top.
  When the frame closes a player on the way out of a place (the film player or the Live player,
  with or without a page over it), the page under it becomes the one on top in a place now out
  of sight; the frame takes the keyboard out of that place, at once and again a moment later,
  and leaves it on the frame itself, with nothing ringed, until a page or a click takes it.
- **What the pages promise.** Live TV keeps its cards in a keyed list, changed in place, so a
  read never rebuilds the grid, the scroll stays and the card under the pointer or the keyboard
  stays that card. A card's key is what stays the same for one programme from read to read (the
  add-on, the kind, the title, the second line and the start to the minute), because the server
  seals a programme's key anew at every read; the newest sealed key is read at the press. It reads
  again when it comes back into sight: with a list shown, when the list is older than 5 minutes;
  with nothing to show (Live TV switched off, no add-on, nothing ready), at once. It reads every
  5 minutes in sight, and at most once a minute when a card's listed start or end passes; only in
  sight, one read at a time. The player's states come from the Live player's state and values, never from its status
  text.
- **Words.** `LiveText.qml` makes every word of Live TV and a programme, and is the one place that
  turns the server's answers and codes into plain words (`reasonOf(error, doing, where)`);
  `LivePlayerText.qml` makes the player's own words.
- **Live TV set-up.** `LiveSetupPage.qml` (`objectName: "liveSetupPage"`) is pushed over the
  Settings place's first page by the frame's `openLiveSetup(group)`, which shows it at one of its
  six groups: where Live TV comes from, who can watch, watching now, protecting Live TV, the
  allowed addresses and the security keys (the last two folded, read when first opened). Each
  group is shown only to whoever the server lets use it; a person who may use none gets a calm
  panel. `LiveSetupStore.qml` reads and changes, one change at a time, each said on its own row
  or sheet; `LiveSetupKeeper.qml`, which the Settings page owns and hands over, keeps the word of
  the "Protect Live TV" row and the notes of who was just set; `LiveSetupText.qml` makes every
  word, and `LiveText.reasonOf(error, "setup", where)` the words of a refusal. A change that
  takes something away (turning an add-on off, a stop, changing or removing an address, a weaker
  VPN rule) asks first; the sheet for another key says first what changing it stops. Refresh
  is the toolbar's, by its four names ("Refresh Live TV set-up"). The keyboard is the Settings
  screen's: Qt's Tab chain and the controls' own keys; the page takes the keyboard when it is
  opened.

Tests are `tests/qml/tst_GlasshouseLive*.qml` (Live TV set-up's among them:
`tst_GlasshouseLiveSetup*.qml`), `tst_GlasshouseProgramme*.qml`, `tst_LiveBrowseStandIn.qml`,
`tst_LivePlayerStandIn.qml` and `tst_LiveSetupStandIn.qml`, each also registered on its own with
a limit fitting its run (`ctest -L live`). The frame's part is in `tst_GlasshouseFrame.qml`. The
stand-ins `tests/qml/support/LiveBrowseStandIn.qml` (the Live connection's browse calls),
`LiveAccountClient.qml` (the sign-in around it), `LivePlayerStandIn.qml` (the Live player) and
`LiveSetupStandIn.qml` (the Live connection's set-up calls and the client's VPN rule, profile
list and add-on switch) are written from the C++ and follow its order of signals. The preview
tool takes `--person-profile-id <uuid>`, kept with the sign-in as the app keeps the active
profile's id.

### Live TV's C++, corrected

Two additions for the new pages and four corrections. Their tests
are in `tests/LiveClientTests.cpp` (`c11-live-client`), `tests/LivePlayerTests.cpp`
(`c20-live-player`) and `tests/AuthTransportTests.cpp` (`a13-auth-transport`).

- **Browse calls, each tied to its own answer.** `liveApiClient.browseProviders(generation)`,
  `browseCatalogs(generation)`, `browseCatalogItems(providerId, catalogId, filters, cursor,
  limit, generation)` and `browseItem(providerId, itemKey, generation)` send exactly the requests
  of the existing calls, by the same code, and return a request number at once (never 0). The
  answer comes only on `browseAnswered(requestId, generation, kind, data)`, with `kind`
  "providers", "catalogs", "page" or "item", never on `liveCatalogModel`'s signals; a failure on
  `requestFailed`, a cancellation on `requestCancelled`, and `cancel(id)` works on them. Bad input
  fails one turn later, never inside the call. A page's generations start at
  `browseGenerationStart` (2 to the 40th), above any `liveCatalogModel` uses, so neither ever takes
  the other's answer.
- **Why the app ended a playback.** `livePlayerController.closedReason` (with
  `closedReasonChanged`) is "" until the app itself closes a playback, then one word:
  `signInChanged` (the sign-in, the server, the profile or the person's rights changed under it),
  `programmeEnded` (the stream ended near the programme's end) or `serverEnded` (the server said
  the playback ended). It is set before the state changes, and emptied at the next start and
  when the page stops or leaves the playback (`stop`, `routeExited`, `cancelRecovery`).
- **A refusal in Live's network settings** is read in Live's own form of an error, so the failure
  carries the server's code and sentence, never the raw answer.
- **Live's network settings are emptied** (the status and its busy mark, with their change
  signals) at a sign-out and at a change of server or profile, where the add-on lists are
  emptied.
- **Three codes the server sends are known**: `LIVE_CLEANUP_INCOMPLETE`, `LIVE_KEY_NOT_CONFIGURED`
  and `LIVE_KEY_ROTATION_INCOMPLETE`. Only the words change; the player takes the same roads as
  for a network fault where it meets the first, and tries no more and no less than before.
- **The end of a playback reaches the server.** `apiClient` tells `signInEnding()` while the
  sign-in that is ending can still be used (at a sign-out, a forgotten sign-in, a change of
  profile), and the Live connection relays it and tells it itself before a change of its context
  cancels anything. The player then sends the end at once with that sign-in, to the server the
  playback was opened on, and goes quiet. Ends are handed to the network at once, in the order
  they were made, and none is dropped while another is out; an end that cannot be sent is kept,
  up to eight, and sent at the next chance, never under another sign-in. At a quit the app waits
  for the ends out, at most 2 seconds (`finishBeforeQuit`).

## Building blocks for screens

Two parts of the C++ layer exist so that a screen does not jump or go grey when its data is
fetched again.

- **Lists that keep their rows.** `KeyedListModel` (in QML: `import Elixir 1.0`) is given the
  whole list again after every refresh. It matches rows to the old ones by key and tells the
  view only what changed, so a row that is still there keeps its item on screen and the view
  keeps its scroll position. A plain list handed to a `Repeater` or `ListView` rebuilds every
  row instead. How to use it is at the top of `src/backend/KeyedListModel.h`. The library model
  behind Home updates the same way, and each of its rows says where playback stopped and how
  long the title is (`resumeSeconds`, `durationSeconds`), which is where "46 min left" comes from.
  For a series in progress a row also names the episode it stopped in and its season, by id
  (`resumeEpisodeId`, `resumeSeasonId`).
- **A quiet request.** `apiClient.fetchEpisodeNames(seasonId)` asks for a season's episodes and
  answers on `episodeNamesReceived` alone. If it fails, no shared signal (`requestFailed`,
  `requestFailedDetailed`) fires, so no other screen takes the failure for its own; a request
  ticket still hears of it. `glasshouse/EpisodeNames.qml` uses it to say which episode a series
  stopped in ("S2 · E4  The Night Market"): one request per season, kept for the session by the
  frame. Use the same pattern for any detail a card wants that is not worth an error message.
- **A press that nothing under it can take too.** Qt goes on offering a press to the handlers
  of everything under the pointer, even after an item on top has accepted it. So a button under
  an open menu, or behind a question, would be pressed by the same click. The controls of the
  new look take a press for themselves (`gesturePolicy: TapHandler.ReleaseWithinBounds`), and
  menus and panels lay a `PressShield` over what is behind them, which takes the press first and
  keeps it. A new control must do the same.
- **Request tickets.** Wrap any existing `apiClient` call in `beginRequestTicket()` and
  `endRequestTicket(ticket)`, and `requestFinished(ticket, ok, result)` arrives once when
  everything that call caused has finished. That ties an answer to the click that asked for it,
  where the shared `requestFailed` signal and the shared busy flags cannot. The rules and the
  fields of `result` are at the top of `src/backend/ApiClientTickets.cpp`.

## Run

On a Mac the build makes an app bundle:

```
open build/elixir-client.app
```

On Windows, the built `elixir-client.exe` starts only where Windows can find the Qt and mpv DLLs
(with their folders on `PATH`, for example); there is no deploy step or installer yet.

## macOS packaging (macdeployqt)

```
./scripts/package_macos.sh build
```

Pass a custom app bundle path if needed:

```
./scripts/package_macos.sh build /path/to/elixir-client.app
```

## mpvqt (Qt 6) install on macOS (Homebrew)

```
brew install qt@6 cmake ninja pkg-config extra-cmake-modules mpv
git clone https://github.com/KDE/mpvqt.git
cmake -S mpvqt -B mpvqt/build \
  -DCMAKE_PREFIX_PATH="$(brew --prefix qt@6)" \
  -DCMAKE_INSTALL_PREFIX="$(brew --prefix qt@6)" \
  -DLibmpv_INCLUDE_DIRS="$(brew --prefix mpv)/include"
cmake --build mpvqt/build
cmake --install mpvqt/build
```

Then build this client with `CMAKE_PREFIX_PATH` pointing at your Qt 6 install.
