# Elixir Desktop Client (Qt 6 + QML + QTMPV)

This is the Qt 6/QML rewrite of the Elixir desktop client. It speaks to the Rust server over HTTP and uses QTMPV (libmpv) for playback.

## Prerequisites

- Qt 6.5+ (Core, Gui, Qml, Quick, QuickControls2, Network, Test, QuickTest)
- libmpv + KDE/mpvqt (Qt 6 wrapper)

## Build

```
mkdir -p build
cd build
cmake ..
cmake --build .
```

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
tools/run_tests_sandboxed.py -R sign-in      # ctest options pass through
tools/run_tests_sandboxed.py --program elixir-client-qml-tests   # every QML test function, warnings not fatal
```

Most QML runs treat a QML warning as fatal, so one warning in a screen stops every test that
loads it. The `--program` form runs without that rule and shows each test function's own result.

For an LLVM source-coverage report, use a separate Clang build:

```sh
cmake -S . -B build-coverage -DBUILD_TESTING=ON -DELIXIR_ENABLE_CLIENT_COVERAGE=ON
cmake --build build-coverage --target elixir-client-coverage
```

## Two looks

The app has two looks while its screens are being rebuilt, and a switch between them that is
remembered between runs (the new look when nothing is stored):

- **The classic look** is the frame the app has always had: `src/qml/ClassicFrame.qml`, with
  `components/Sidebar.qml` and `components/TopBar.qml`.
- **The Glasshouse look** is the new frame: `src/qml/glasshouse/Frame.qml`, a frosted sidebar and
  toolbar around the same pages. Each sidebar destination has its own page stack, kept when you
  leave it. The files beside it (`Tokens`, `Glass`, `Icon`, `NavItem` and the rest) are the
  approved design's building blocks, for the frame and for the rebuilt screens.

Screens are rebuilt one at a time, and only in the new look. So far: Home and the Movies, TV
Shows and Anime entries, which in the new look are `src/qml/glasshouse/HomePage.qml`, made from
`Shelf`, `PosterCard`, `ContinueCard`, `Art`, `HeroBackdrop`, `Btn`, `SectionHeader` and
`EpisodeNames` beside it.
The classic look keeps `views/HomeView.qml`. Settings, the page for one title, Downloads, the
review of downloads and Find & Add are rebuilt too (below). Every other page is still the classic
one in both looks. A rebuilt page asks for its data inside a request
ticket, keeps its cards and its place when the data arrives again, and builds only the cards
near the window.

### The rebuilt Settings screen

In the new look Settings is `src/qml/glasshouse/settings/SettingsPage.qml`: a short list of
groups on the left and the one that is open on the right. The classic look keeps
`views/SettingsView.qml`, one long page.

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
  `SourcesStore`, `ServerStore`, `AbilitiesStore`, `PlayingStore`) talks to the server for one
  part of Settings and turns what it says into plain words and ready-to-show values, once per
  change. The page owns the stores. `loaded` turns true at a store's first good answer and
  stays true; a later refresh that fails changes nothing on screen.
- **A change** is one request tied to the press that caused it: a row owns an `Ask`
  (`glasshouse/Ask.qml`) and runs the store's plain sender inside it. The control (`Toggle`,
  `Select`, `Check`, `Segmented`, `NumberBox`) shows what the server says and never changes
  itself: it moves when the store's value does. The row (`SettingsRow`) shows a spinner when the
  answer is slow, "Saved" when it worked, and what went wrong with "Try again" when it did not.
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
- **Kept as they are**, until their own screens are rebuilt: the add-ons manager and the Live TV
  set-up page are pushed as the classic buttons push them, and the add-on store's connection and
  the Live TV protection are the classic blocks, loaded only while their group is open.

To add a row: add it to `SettingsIndex.qml`, write the `Setting` in its group or part, and give
it a test (`tests/qml/tst_GlasshouseSettings*.qml`; `tests/qml/support/` has stand-ins for the
client, the session, server discovery and the online account). `tst_GlasshouseSettingsWhole.qml`
fails if a row in the index is not built, or one is built that the index does not list.

### The rebuilt Details page

In the new look the page for one movie, show or anime is
`src/qml/glasshouse/details/DetailsPage.qml`. It keeps the classic page's name for the frame
and the tools (`objectName: "detailsView"`); the classic look keeps `views/DetailsView.qml`.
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

In the new look, Downloads is `src/qml/glasshouse/downloads/DownloadsPage.qml` and the review of
downloads that wait for a person is `ReviewPage.qml` beside it. Both keep the classic pages'
names for the frame and the tools (`objectName: "acquisitionView"` and
`"acquisitionReviewView"`); the classic look keeps `views/AcquisitionView.qml`,
`views/AcquisitionReviewView.qml` and `components/AcquisitionReviewPanel.qml`.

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

In the new look, Find & Add is `src/qml/glasshouse/find/FindPage.qml` (it keeps the classic
page's name, `objectName: "findMediaView"`), with the sheet "Add <title>" beside it
(`AddSheet.qml`). Two sheets of a title's page were rebuilt with it, because they share its
parts: "Get episodes" (`details/GetEpisodesSheet.qml`) and "Fix match…"
(`details/FixMatchSheet.qml`). The classic look keeps `views/FindMediaView.qml` and
`components/ScopedAddDialog.qml`.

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

`src/qml/main.qml` holds the window, starts the session and loads one of the two frames. "Try the
new look" at the foot of the classic sidebar switches over; "Classic look" in the new sidebar
switches back. Both frames offer `main.qml` the same few names (`navigationStack`, `sidebarItem`,
`goHome()` and so on), so tests and tools work with either.

The window reads the stored choice before it builds a frame, so only one frame is ever built at
a start. If the new frame cannot be loaded it goes back to the classic look and remembers that.
A switch builds the other frame from nothing: pages and the library search start again; which
downloads you have already seen is carried over.

The blur needs the graphics card; without one (the software renderer the tests use) the glass is
a plain tint. On a Mac the new frame runs under the title bar when Qt is 6.9 or newer.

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

```
./elixir-client
```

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
