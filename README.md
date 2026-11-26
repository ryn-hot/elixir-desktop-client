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
remembered between runs (off by default):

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
The classic look keeps `views/HomeView.qml`. Every other page is still the classic one in both
looks. A rebuilt page asks for its data inside a request ticket, keeps its cards and its place
when the data arrives again, and builds only the cards near the window.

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
