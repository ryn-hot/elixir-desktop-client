import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import Elixir 1.0
import Elixir.Testing 1.0
import "../../src/qml/glasshouse/details" as Details
import "support" as Support

// The top of the Details page, on the real stores, a stand-in client and the real library
// model: what it shows for a film and a series, that the big button sends one start per press
// and stays busy until the player opens, a film's mark with its toast and Undo, a season's
// mark that asks first and says how far it got, "Get missing episodes", the "…" menu in each
// case, the delete sheet, and the loading and failed states.
TestCase {
    id: testCase
    name: "GlasshouseDetailsHeader"
    when: windowShown
    // The tests' own picture: a file of the tests, so that no test leans on the app's resources.
    readonly property string standInPicture: Qt.resolvedUrl("support/stand-in-picture.svg")

    LibraryModel { id: libraryModel }
    Support.DetailsClient { id: apiClient }

    Window {
        id: testWindow
        width: 1200; height: 800
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // The page, as far as a part uses it: its toasts and the item sheets are centred on.
    QtObject {
        id: stubPage
        property var toasts: []
        property Item sheetParent: host
        function toast(text, detail, options) {
            var all = toasts.slice()
            all.push({ text: text, detail: detail, options: options || ({}) })
            toasts = all
        }
        function lastToast() { return toasts.length > 0 ? toasts[toasts.length - 1] : null }
    }

    Component { id: titleComponent; Details.TitleStore { loadLimit: 5000 } }
    Component { id: seasonComponent; Details.SeasonStore { loadLimit: 5000; markLimit: 5000 } }
    Component { id: headerComponent; Details.DetailsHeader { x: 32; y: 30; width: 1120 } }
    SignalSpy { id: getMissingSpy; signalName: "getMissing" }
    SignalSpy { id: deletedSpy; signalName: "deleted" }

    readonly property string filmId: "040a5795-39c6-5bc3-8455-aa598cb0421a"
    readonly property string seriesId: "fb864c18-73c3-5388-b8ad-a7b93696924f"
    readonly property string season2: "season-2"
    readonly property string e4: "8552f2dc-cdb3-570f-98f4-f0848d682dd4"
    readonly property string e5: "934ff20f-9e69-58ac-9ae4-0dcd08158bc0"
    readonly property string e6: "5c773d3e-b017-51b6-bb1a-5fe82721af83"
    readonly property string e7: "4fcf02e3-a897-5c0d-9653-6b503dc82e92"

    // Shapes from the stand-in's sample library.
    function filmDetails(change) {
        return Object.assign({
            id: filmId, title: "Quiet Orbit", type: "movie", year: 2022, runtime_seconds: 7080,
            description: "A lone engineer keeps a station turning.", genres: ["Drama", "Science fiction"],
            poster_url: "", banner_url: null, backdrop_url: null,
            lifecycle: { trackedByManager: false, managerLabel: null, managerImplementation: null, canStopTracking: false,
                blockedEpisodeCount: 0, canRestoreBlockedEpisodes: false },
            files: []
        }, change || ({}))
    }
    function seriesDetails(lifecycle) {
        return {
            id: seriesId, title: "Paper Lanterns", type: "series", year: 2021, runtime_seconds: null,
            description: "Three siblings inherit a failing lantern workshop.", genres: ["Drama", "Family"],
            poster_url: "", banner_url: null, backdrop_url: null,
            lifecycle: Object.assign({ trackedByManager: true, managerLabel: "Sonarr", managerImplementation: "sonarr",
                canStopTracking: true, blockedEpisodeCount: 1, canRestoreBlockedEpisodes: true }, lifecycle || ({})),
            files: []
        }
    }
    function seasons() {
        return [
            { id: "season-1", season_number: 1, title: "Season 1", episode_count: 8, has_files: true },
            { id: "season-2", season_number: 2, title: "Season 2", episode_count: 8, has_files: true },
            { id: "season-3", season_number: 3, title: "Season 3", episode_count: 6, has_files: false }
        ]
    }
    function episode(id, number, title, change) {
        return Object.assign({
            id: id, season_number: 2, episode_number: number, absolute_episode_number: null,
            title: title, runtime_seconds: 2880, description: "", thumbnail_url: "", has_file: true,
            lifecycle: { blockedInElixir: false, canDeleteLocally: true, canBlockInElixir: true, canRestore: false },
            acquisition: { state: "available", label: "Available", message: "Ready to play.", action: "play" }
        }, change || ({}))
    }
    function watchedState() {
        return { resume_seconds: 0, duration_seconds: 2880, watched: true }
    }
    // Season 2: three watched, one part way, two not watched, one missing that can be got.
    function seasonTwo(withMissing) {
        var list = [
            episode("ep-1", 1, "Homecoming", { playback_state: watchedState() }),
            episode("ep-2", 2, "Paper and Wire", { playback_state: watchedState() }),
            episode("ep-3", 3, "The Ledger", { playback_state: watchedState() }),
            episode(e4, 4, "The Night Market", { playback_state: { resume_seconds: 1209, duration_seconds: 2880, watched: false } }),
            episode(e5, 5, "Rain Week"),
            episode(e6, 6, "A Borrowed Flame")
        ]
        if (withMissing !== false) {
            list.push(episode(e7, 7, "What the River Took", {
                has_file: false,
                lifecycle: { blockedInElixir: false, canDeleteLocally: false, canBlockInElixir: false, canRestore: false },
                acquisition: { state: "missing", label: "Missing", message: "No file is linked yet.", action: "get_episode" }
            }))
        }
        return list
    }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        libraryModel.setItems([])
        stubPage.toasts = []
        getMissingSpy.clear()
        deletedSpy.clear()
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        mouseMove(host, 1190, 790)                        // the pointer starts away from everything
    }

    function makeHeader(title, season) {
        var header = createTemporaryObject(headerComponent, host, { title: title, season: season, page: stubPage, seasonTitle: "Season 2" })
        verify(header !== null)
        getMissingSpy.target = header
        deletedSpy.target = header
        waitForRendering(header)
        return header
    }
    // A film whose details are in, with its watched state as given.
    function openFilm(state, change) {
        var title = createTemporaryObject(titleComponent, host, { mediaId: filmId, active: true })
        var season = createTemporaryObject(seasonComponent, host, {})
        title.load()
        apiClient.detailsArrive(filmDetails(change))
        if (state !== null) {
            apiClient.watchStateArrives(filmId, "movie", state || { resume_seconds: 0, duration_seconds: 7080, watched: false })
        }
        apiClient.reviewsArrive([])
        verify(title.loaded)
        return makeHeader(title, season)
    }
    // A series with season 2 shown.
    function openSeries(episodes, lifecycle) {
        var title = createTemporaryObject(titleComponent, host, { mediaId: seriesId, active: true })
        title.load()
        apiClient.detailsArrive(seriesDetails(lifecycle))
        apiClient.seasonsArrive(seriesId, seasons())
        apiClient.reviewsArrive([])
        var season = createTemporaryObject(seasonComponent, host, { seriesId: seriesId, seasonId: season2, active: true })
        apiClient.episodesArrive(season2, episodes === undefined ? seasonTwo() : episodes)
        verify(season.loaded)
        return makeHeader(title, season)
    }

    function part(header, name) {
        var item = findChild(header, name)
        verify(item !== null, name)
        return item
    }
    // Shown on screen: it and everything above it inside the header are visible.
    function shown(header, name) {
        var item = part(header, name)
        for (var at = item; at !== null && at !== header; at = at.parent) {
            if (!at.visible) return false
        }
        return true
    }
    function menuIds(header) { return header.menuItems.map(function(one) { return one.id }) }
    function options(panel) {
        var out = []
        function walk(item) {
            if (item.objectName === "moreOption") out.push(item)
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(panel)
        return out
    }
    // Opens the "…" menu with the pointer and presses the line with these words.
    function pickFromMenu(header, words) {
        var more = part(header, "headerMore")
        mouseClick(findChild(more, "moreButton"))
        tryCompare(more, "open", true)
        // Open means its fade-in has ended, so it has been drawn: no wait for a frame is needed.
        var panel = findChild(header.Overlay.overlay, "morePanel")
        verify(panel !== null)
        var lines = options(panel)
        for (var i = 0; i < lines.length; ++i) {
            if (lines[i].Accessible.name === words) {
                mouseClick(lines[i])
                tryCompare(more, "menuShowing", false)      // gone, its fade included
                return
            }
        }
        fail("No line in the menu says " + words)
    }
    function question(header) { return part(header, "seasonQuestion") }
    function sheetPart(header, name) {
        var sheet = part(header, "deleteTitleSheet")
        var item = findChild(sheet.contentItem, name)
        verify(item !== null, name)
        return item
    }

    // ---- what is shown ----

    function test_a_film_from_real_details() {
        var header = openFilm()
        compare(part(header, "headerKind").text, "Movie")
        compare(part(header, "headerTitle").text, "Quiet Orbit")
        compare(part(header, "headerTitle").font.pixelSize, 42)
        compare(part(header, "headerMeta").text, "2022 · 1h 58m · Drama, Science fiction")
        compare(part(header, "headerDescription").text, "A lone engineer keeps a station turning.")
        compare(part(header, "headerDescription").maximumLineCount, 3)
        compare(part(header, "headerPoster").width, 152)
        compare(part(header, "headerPoster").height, 228)
        compare(part(header, "headerPlay").text, "Play")
        compare(part(header, "headerPlay").detail, "")
        verify(shown(header, "headerMark"))
        compare(part(header, "headerMark").text, "Mark as watched")
        verify(part(header, "headerMark").onArt)
        verify(!shown(header, "headerSeasonMark"))
        verify(!shown(header, "headerGetMissing"))
        verify(shown(header, "headerMore"))
        compare(part(header, "headerMore").label, "More for Quiet Orbit")
        compare(part(header, "headerMore").variant, "onArt")
        verify(!shown(header, "headerLoading"))
        verify(!shown(header, "headerProblems"))
        verify(header.implicitHeight >= 228)
    }

    function test_a_film_with_a_place_says_resume() {
        var header = openFilm({ resume_seconds: 1380, duration_seconds: 7080, watched: false })
        compare(part(header, "headerPlay").text, "Resume")
        compare(part(header, "headerPlay").detail, "1h 35m left")
    }

    function test_a_series_from_real_details() {
        var header = openSeries()
        compare(part(header, "headerKind").text, "TV show · 3 seasons")
        compare(part(header, "headerTitle").text, "Paper Lanterns")
        compare(part(header, "headerMeta").text, "2021 · Drama, Family")
        compare(part(header, "headerPlay").text, "Play")
        verify(!shown(header, "headerMark"))
        verify(shown(header, "headerSeasonMark"))
        compare(part(header, "headerSeasonMark").text, "Mark season as watched…")
        verify(shown(header, "headerGetMissing"))
        compare(part(header, "headerGetMissing").text, "Get missing episodes")
        compare(part(header, "headerGetMissing").icon, "download")
    }

    function test_the_keyboard_reaches_every_button_in_the_order_drawn() {
        var header = openSeries()
        part(header, "headerPlay").forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(part(header, "headerSeasonMark").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(part(header, "headerGetMissing").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(findChild(part(header, "headerMore"), "moreButton").activeFocus)
        keyClick(Qt.Key_Return)
        verify(part(header, "headerGetMissing").visible)
        compare(getMissingSpy.count, 0)
        tryCompare(part(header, "headerMore"), "open", true)
        keyClick(Qt.Key_Escape)
        tryCompare(part(header, "headerMore"), "open", false)
    }

    // ---- the big button ----

    function test_one_press_sends_one_start_and_it_stays_busy_until_the_player_opens() {
        var header = openFilm()
        var play = part(header, "headerPlay")
        mouseClick(play)
        compare(apiClient.sent("startPlayback"), 1)
        compare(apiClient.last("startPlayback").args, [filmId, ""])
        verify(apiClient.last("startPlayback").ticket !== 0)
        verify(play.busy)
        mouseClick(play)
        keyClick(Qt.Key_Space)
        compare(apiClient.sent("startPlayback"), 1)
        apiClient.playStarts()
        verify(!play.busy)
        verify(!shown(header, "headerProblems"))
        mouseClick(play)
        compare(apiClient.sent("startPlayback"), 2)
    }

    function test_a_start_that_failed_is_said_under_the_buttons() {
        var header = openFilm()
        mouseClick(part(header, "headerPlay"))
        apiClient.answer("Connection refused", apiClient.ticketOf("startPlayback"))
        verify(!part(header, "headerPlay").busy)
        verify(shown(header, "headerPlayProblem"))
        compare(part(header, "headerPlayProblemWords").text, "Could not start playing. The server did not answer.")
        // A start the client reports as failed while its request still ends well.
        mouseClick(part(header, "headerPlay"))
        apiClient.playbackFailed({ message: "Connection refused" })
        apiClient.answer(undefined, apiClient.ticketOf("startPlayback"))
        compare(part(header, "headerPlayProblemWords").text, "Could not start playing. The server did not answer.")
    }

    // Another control's start that fails while the big button's is out is not the button's.
    function test_another_controls_failed_start_is_not_the_big_buttons() {
        var header = openFilm()
        mouseClick(part(header, "headerPlay"))
        verify(part(header, "headerPlay").busy)
        var other = apiClient.beginRequestTicket()
        apiClient.startEpisodePlayback(filmId, "a-file")
        apiClient.endRequestTicket(other)
        apiClient.playbackFailed({ message: "Connection refused" })
        apiClient.answer("Connection refused", other)
        verify(part(header, "headerPlay").busy)
        apiClient.answer(undefined, apiClient.ticketOf("startPlayback"))
        verify(!part(header, "headerPlay").busy)
        verify(!shown(header, "headerPlayProblem"))
        verify(!shown(header, "headerProblems"))
    }

    // ---- a film's mark ----

    function test_a_films_mark_toasts_with_undo_and_undo_sends_the_opposite() {
        var header = openFilm()
        var mark = part(header, "headerMark")
        mouseClick(mark)
        compare(apiClient.sent("updateMediaItemWatchState"), 1)
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [filmId, "movie", "watched"])
        verify(mark.busy)
        mouseClick(mark)
        compare(apiClient.sent("updateMediaItemWatchState"), 1)
        compare(mark.text, "Mark as watched")                    // nothing changes before the answer
        compare(stubPage.toasts.length, 0)

        apiClient.markAnswered(filmId, "movie", "watched", { watched: true, resume_seconds: 0 })
        verify(!mark.busy)
        compare(mark.text, "Mark as not watched")
        compare(stubPage.toasts.length, 1)
        var toast = stubPage.lastToast()
        compare(toast.text, "Marked as watched")
        compare(toast.detail, "Quiet Orbit")
        compare(toast.options.action, "Undo")

        toast.options.onAction()
        compare(apiClient.sent("updateMediaItemWatchState"), 2)
        compare(apiClient.last("updateMediaItemWatchState").args[2], "unwatched")
        apiClient.markAnswered(filmId, "movie", "unwatched", { watched: false, resume_seconds: 0 })
        compare(mark.text, "Mark as watched")
        compare(stubPage.toasts.length, 2)
        compare(stubPage.lastToast().text, "Marked as not watched")
        compare(stubPage.lastToast().detail, "Quiet Orbit")
        verify(stubPage.lastToast().options.action === undefined)     // no Undo after an Undo
    }

    function test_undo_after_a_film_with_a_place_says_the_place_is_gone() {
        var header = openFilm({ resume_seconds: 1380, duration_seconds: 7080, watched: false })
        mouseClick(part(header, "headerMark"))
        apiClient.markAnswered(filmId, "movie", "watched", { watched: true, resume_seconds: 0 })
        compare(stubPage.lastToast().detail, "Quiet Orbit")
        stubPage.lastToast().options.onAction()
        apiClient.markAnswered(filmId, "movie", "unwatched", { watched: false, resume_seconds: 0 })
        compare(stubPage.lastToast().text, "Marked as not watched")
        compare(stubPage.lastToast().detail, "The place you had reached could not be put back.")
    }

    // The toast lives in the frame and can outlive the page: once the header is gone, Undo
    // sends nothing and warns nothing.
    function test_undo_after_the_header_is_gone_does_nothing() {
        var header = openFilm()
        mouseClick(part(header, "headerMark"))
        apiClient.markAnswered(filmId, "movie", "watched", { watched: true, resume_seconds: 0 })
        var act = stubPage.lastToast().options.onAction
        header.destroy()
        wait(0)
        act()
        compare(apiClient.sent("updateMediaItemWatchState"), 1)
    }

    // A film whose watched state could not be read says so under the buttons, with Try again.
    function test_a_film_whose_watched_state_failed_says_so_and_tries_again() {
        var header = openFilm(null)
        verify(!shown(header, "headerMark"))
        verify(!shown(header, "headerWatchProblem"))
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchMediaItemWatchState"))
        verify(!shown(header, "headerMark"))
        verify(shown(header, "headerWatchProblem"))
        compare(part(header, "headerWatchProblemWords").text, "Could not find out whether you have watched this. The server did not answer.")
        var again = part(header, "headerWatchProblemAgain")
        compare(again.text, "Try again")
        waitForRendering(again)
        mouseClick(again)
        compare(apiClient.sent("fetchMediaItemWatchState"), 2)
        verify(again.busy)
        mouseClick(again)
        compare(apiClient.sent("fetchMediaItemWatchState"), 2)
        apiClient.watchStateArrives(filmId, "movie", { resume_seconds: 0, duration_seconds: 7080, watched: true })
        verify(!shown(header, "headerWatchProblem"))
        verify(!shown(header, "headerProblems"))
        verify(shown(header, "headerMark"))
        compare(part(header, "headerMark").text, "Mark as not watched")
    }

    function test_a_mark_made_elsewhere_brings_no_toast_and_a_failure_is_said() {
        var header = openFilm()
        apiClient.markAnswered(filmId, "movie", "watched", { watched: true })
        compare(part(header, "headerMark").text, "Mark as not watched")
        compare(stubPage.toasts.length, 0)

        mouseClick(part(header, "headerMark"))
        apiClient.answer("Database is locked", apiClient.ticketOf("updateMediaItemWatchState"))
        verify(shown(header, "headerMarkProblem"))
        verify(part(header, "headerMarkProblemWords").text.indexOf("Could not mark this movie.") === 0)
        compare(part(header, "headerMark").text, "Mark as not watched")
        compare(stubPage.toasts.length, 0)
    }

    function test_start_from_the_beginning_has_no_undo() {
        var header = openFilm({ resume_seconds: 1380, duration_seconds: 7080, watched: false })
        pickFromMenu(header, "Start from the beginning")
        compare(apiClient.sent("updateMediaItemWatchState"), 1)
        compare(apiClient.last("updateMediaItemWatchState").args[2], "reset")
        apiClient.markAnswered(filmId, "movie", "reset", { watched: false, resume_seconds: 0 })
        compare(stubPage.toasts.length, 1)
        compare(stubPage.lastToast().text, "Starts from the beginning")
        compare(stubPage.lastToast().detail, "Quiet Orbit")
        verify(stubPage.lastToast().options.action === undefined)
        compare(part(header, "headerPlay").text, "Play")
        compare(menuIds(header), ["delete"])
    }

    // ---- a season's mark ----

    function test_the_season_mark_asks_first_then_runs_and_says_a_problem() {
        var header = openSeries()
        var button = part(header, "headerSeasonMark")
        mouseClick(button)
        var ask = question(header)
        tryCompare(ask, "opened", true)
        compare(ask.title, "Mark 3 episodes of Season 2 as watched?")
        compare(ask.message, "Elixir marks them one by one. There is no Undo for this. The place you had reached in 1 of them is lost.")
        compare(ask.confirmText, "Mark as watched")
        compare(apiClient.sent("updateMediaItemWatchState"), 0)    // nothing before the answer

        var accept = findChild(ask.contentItem, "confirmAccept")
        mouseClick(accept)
        tryCompare(ask, "visible", false)                         // gone, its fade included
        compare(apiClient.sent("updateMediaItemWatchState"), 1)
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [e4, "episode", "watched"])
        verify(button.busy)
        compare(button.text, "Marking 1 of 3")
        mouseClick(button)
        compare(ask.opened, false)                                  // busy: no second question

        apiClient.markAnswered(e4, "episode", "watched", watchedState())
        tryCompare(button, "text", "Marking 2 of 3")
        apiClient.answer("Connection refused", apiClient.ticketOf("updateMediaItemWatchState"))
        verify(!button.busy)
        verify(shown(header, "headerSeasonProblem"))
        compare(part(header, "headerSeasonProblemWords").text, "Marked 1 of 3. The server did not answer.")
        verify(part(header, "headerSeasonProblemAgain").visible)

        // Try again asks again, about what is left, then goes on.
        var again = part(header, "headerSeasonProblemAgain")
        waitForRendering(again)
        mouseClick(again)
        tryCompare(ask, "opened", true)
        compare(ask.title, "Mark 2 episodes of Season 2 as watched?")
        compare(ask.message, "Elixir marks them one by one. There is no Undo for this.")
        compare(apiClient.sent("updateMediaItemWatchState"), 2)
        accept = findChild(ask.contentItem, "confirmAccept")
        mouseClick(accept)
        tryCompare(ask, "visible", false)                         // gone, its fade included
        compare(apiClient.sent("updateMediaItemWatchState"), 3)
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [e5, "episode", "watched"])
        compare(button.text, "Marking 2 of 3")
        verify(!shown(header, "headerSeasonProblem"))
    }

    // The count is what the store will mark: a watched episode whose file is gone counts for
    // "not watched", and one with a file still being brought in counts for "watched".
    function test_the_season_question_counts_what_the_store_will_mark() {
        var list = [
            episode("ep-1", 1, "Homecoming", { has_file: false, playback_state: watchedState(),
                acquisition: { state: "missing", label: "Missing", message: "", action: "get_episode" } }),
            episode("ep-2", 2, "Paper and Wire", { playback_state: watchedState() }),
            episode("ep-3", 3, "The Ledger", { acquisition: { state: "post_processing", label: "Importing", message: "", action: "" } }),
            episode(e4, 4, "The Night Market", { playback_state: { resume_seconds: 1209, duration_seconds: 2880, watched: false } }),
            episode(e5, 5, "Rain Week")
        ]
        var header = openSeries(list)
        var button = part(header, "headerSeasonMark")
        compare(button.text, "Mark season as watched…")
        mouseClick(button)
        var ask = question(header)
        tryCompare(ask, "opened", true)
        compare(ask.title, "Mark 3 episodes of Season 2 as watched?")
        compare(ask.message, "Elixir marks them one by one. There is no Undo for this. The place you had reached in 1 of them is lost.")
        mouseClick(findChild(ask.contentItem, "confirmAccept"))
        tryCompare(ask, "visible", false)
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), ["ep-3", "episode", "watched"])
        compare(button.text, "Marking 1 of 3")
    }

    function test_the_season_question_for_not_watched_counts_episodes_whose_file_is_gone() {
        var list = [
            episode("ep-1", 1, "Homecoming", { has_file: false, playback_state: watchedState(),
                acquisition: { state: "missing", label: "Missing", message: "", action: "get_episode" } }),
            episode("ep-2", 2, "Paper and Wire", { playback_state: watchedState() })
        ]
        var header = openSeries(list)
        var button = part(header, "headerSeasonMark")
        compare(button.text, "Mark season as not watched…")
        mouseClick(button)
        var ask = question(header)
        tryCompare(ask, "opened", true)
        compare(ask.title, "Mark 2 episodes of Season 2 as not watched?")
        compare(ask.message, "Elixir marks them one by one. There is no Undo for this.")
        mouseClick(findChild(ask.contentItem, "confirmCancel"))
        tryCompare(ask, "opened", false)
    }

    function test_the_season_question_for_one_episode() {
        var header = openSeries([episode(e4, 4, "The Night Market", {
            playback_state: { resume_seconds: 1209, duration_seconds: 2880, watched: false } })])
        mouseClick(part(header, "headerSeasonMark"))
        var ask = question(header)
        tryCompare(ask, "opened", true)
        compare(ask.title, "Mark the episode of Season 2 as watched?")
        compare(ask.message, "There is no Undo for this. The place you had reached in it is lost.")
        mouseClick(findChild(ask.contentItem, "confirmCancel"))
        tryCompare(ask, "opened", false)
    }

    // A run stopped by a change of season says so when that season is shown again, and Try
    // again goes on with what is left.
    function test_a_run_stopped_by_leaving_the_season_says_so_and_goes_on() {
        var header = openSeries()
        var season = header.season
        var button = part(header, "headerSeasonMark")
        mouseClick(button)
        var ask = question(header)
        tryCompare(ask, "opened", true)
        mouseClick(findChild(ask.contentItem, "confirmAccept"))
        tryCompare(ask, "visible", false)
        apiClient.markAnswered(e4, "episode", "watched", watchedState())
        tryCompare(button, "text", "Marking 2 of 3")

        season.seasonId = "season-3"
        verify(!button.busy)
        verify(!shown(header, "headerSeasonProblem"))           // not said over another season
        season.seasonId = season2
        var now = seasonTwo()
        now[3] = episode(e4, 4, "The Night Market", { playback_state: watchedState() })     // marked before it stopped
        apiClient.episodesArrive(season2, now)
        tryVerify(function() { return shown(header, "headerSeasonProblem") })
        compare(part(header, "headerSeasonProblemWords").text, "Marked 1 of 3. It stopped when you left this season.")
        var again = part(header, "headerSeasonProblemAgain")
        compare(again.text, "Try again…")
        waitForRendering(again)
        mouseClick(again)
        tryCompare(ask, "opened", true)
        compare(ask.title, "Mark 2 episodes of Season 2 as watched?")
        var before = apiClient.sent("updateMediaItemWatchState")
        mouseClick(findChild(ask.contentItem, "confirmAccept"))
        tryCompare(ask, "visible", false)
        compare(apiClient.sent("updateMediaItemWatchState"), before + 1)
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [e5, "episode", "watched"])
        compare(button.text, "Marking 2 of 3")
    }

    function test_a_season_all_watched_offers_not_watched() {
        var list = seasonTwo(false).slice(0, 3)
        var header = openSeries(list)
        var button = part(header, "headerSeasonMark")
        compare(button.text, "Mark season as not watched…")
        mouseClick(button)
        var ask = question(header)
        tryCompare(ask, "opened", true)
        compare(ask.title, "Mark 3 episodes of Season 2 as not watched?")
        compare(ask.message, "Elixir marks them one by one. There is no Undo for this.")
        compare(ask.confirmText, "Mark as not watched")
        var cancel = findChild(ask.contentItem, "confirmCancel")
        mouseClick(cancel)
        tryCompare(ask, "opened", false)
        compare(apiClient.sent("updateMediaItemWatchState"), 0)
    }

    // ---- getting missing episodes ----

    function test_get_missing_shows_only_when_there_is_something_to_get() {
        var header = openSeries(seasonTwo(false))
        verify(!shown(header, "headerGetMissing"))

        var other = openSeries()
        verify(shown(other, "headerGetMissing"))
        mouseClick(part(other, "headerGetMissing"))
        compare(getMissingSpy.count, 1)
    }

    // ---- the "…" menu ----

    function test_the_menu_has_what_applies() {
        compare(menuIds(openFilm()), ["delete"])
        compare(menuIds(openFilm({ resume_seconds: 1380, duration_seconds: 7080, watched: false })), ["start-over", "delete"])
        // a watched film can keep a place (watched again and stopped part-way): it can start over too
        compare(menuIds(openFilm({ resume_seconds: 1380, duration_seconds: 7080, watched: true })), ["start-over", "delete"])
        compare(menuIds(openFilm({ resume_seconds: 12, duration_seconds: 7080, watched: true })), ["delete"])
        compare(menuIds(openFilm(null)), ["delete"])            // not known yet: not offered
        compare(menuIds(openSeries()), ["allow-hidden", "delete"])
        compare(menuIds(openSeries(undefined, { canRestoreBlockedEpisodes: false })), ["delete"])
        var header = openSeries()
        var texts = header.menuItems.map(function(one) { return one.text })
        compare(texts, ["Allow hidden episodes again", "Delete…"])
        verify(header.menuItems[1].destructive)
    }

    function test_allow_hidden_episodes_again() {
        var header = openSeries()
        pickFromMenu(header, "Allow hidden episodes again")
        compare(apiClient.sent("restoreBlockedEpisodes"), 1)
        compare(apiClient.last("restoreBlockedEpisodes").args, [seriesId])
        compare(stubPage.toasts.length, 0)
        // The real client says so, then ends the request: the rows and the details are asked for again.
        var episodesBefore = apiClient.sent("fetchEpisodes")
        var detailsBefore = apiClient.sent("fetchMediaDetails")
        apiClient.blockedEpisodesRestored(seriesId, {})
        apiClient.answer(undefined, apiClient.ticketOf("restoreBlockedEpisodes"))
        compare(apiClient.sent("fetchEpisodes"), episodesBefore + 1)
        compare(apiClient.last("fetchEpisodes").args, [season2])
        compare(apiClient.sent("fetchMediaDetails"), detailsBefore + 1)
        compare(stubPage.toasts.length, 1)
        compare(stubPage.lastToast().text, "Hidden episodes are allowed again")

        pickFromMenu(header, "Allow hidden episodes again")
        apiClient.answer("Database is locked", apiClient.ticketOf("restoreBlockedEpisodes"))
        verify(shown(header, "headerAllowProblem"))
        verify(part(header, "headerAllowProblemWords").text.indexOf("Could not allow them again.") === 0)
        compare(stubPage.toasts.length, 1)
    }

    // ---- deleting ----

    function test_the_delete_sheet_for_a_film() {
        var header = openFilm()
        pickFromMenu(header, "Delete…")
        var sheet = part(header, "deleteTitleSheet")
        tryCompare(sheet, "opened", true)
        compare(sheet.title, "Delete this movie?")
        compare(sheetPart(header, "deleteTitleWarning").text, "Its files are removed from this server's disk. This cannot be undone.")
        verify(!sheetPart(header, "deleteTitleTracking").visible)
        verify(!sheetPart(header, "deleteTitleStopTracking").visible)

        var cancel = sheetPart(header, "deleteTitleCancel")
        mouseClick(cancel)
        tryCompare(sheet, "opened", false)
        compare(apiClient.sent("deleteLibraryItemWithAction"), 0)
    }

    function test_the_delete_sheet_for_a_show_with_and_without_a_manager_name() {
        var header = openSeries()
        pickFromMenu(header, "Delete…")
        var sheet = part(header, "deleteTitleSheet")
        tryCompare(sheet, "opened", true)
        compare(sheet.title, "Delete this show?")
        verify(sheetPart(header, "deleteTitleTracking").visible)
        compare(sheetPart(header, "deleteTitleTracking").text, "Sonarr may get it again unless you also stop tracking it.")
        verify(sheetPart(header, "deleteTitleStopTracking").visible)
        compare(sheetPart(header, "deleteTitleStopTracking").text, "Delete and stop tracking")
        sheet.close()
        tryCompare(sheet, "visible", false)

        var unnamed = openSeries(undefined, { trackedByManager: false, managerLabel: null, managerImplementation: null })
        pickFromMenu(unnamed, "Delete…")
        var other = part(unnamed, "deleteTitleSheet")
        tryCompare(other, "opened", true)
        // Nothing tracks it: no line names an unknown manager.
        verify(!sheetPart(unnamed, "deleteTitleTracking").visible)
        compare(sheetPart(unnamed, "deleteTitleTracking").text, "")
        other.close()
        tryCompare(other, "visible", false)
    }

    function test_the_delete_sheet_names_elixir_when_its_own_monitoring_tracks_the_show() {
        var header = openSeries(undefined, { trackedByManager: false, managerLabel: null, managerImplementation: null,
            primaryOwner: { ownerType: "acquisition", active: true } })
        pickFromMenu(header, "Delete…")
        var sheet = part(header, "deleteTitleSheet")
        tryCompare(sheet, "opened", true)
        verify(sheetPart(header, "deleteTitleTracking").visible)
        compare(sheetPart(header, "deleteTitleTracking").text, "Elixir may get it again unless you also stop tracking it.")
        sheet.close()
        tryCompare(sheet, "visible", false)
    }

    function test_a_delete_that_gets_no_answer_gives_up_and_the_sheet_can_be_closed() {
        var header = openFilm()
        header.askLimit = 200
        pickFromMenu(header, "Delete…")
        var sheet = part(header, "deleteTitleSheet")
        tryCompare(sheet, "opened", true)
        var remove = sheetPart(header, "deleteTitleDelete")
        mouseClick(remove)
        compare(apiClient.sent("deleteLibraryItemWithAction"), 1)
        verify(remove.busy)
        verify(!sheetPart(header, "deleteTitleCancel").enabled)
        tryCompare(remove, "busy", false, 2000)
        verify(sheet.opened)
        compare(sheetPart(header, "deleteTitleProblem").text, "No answer came. Check whether it was deleted before you try again.")
        verify(sheetPart(header, "deleteTitleCancel").enabled)
        verify(findChild(sheet.contentItem, "sheetClose").enabled)
        mouseClick(sheetPart(header, "deleteTitleCancel"))
        tryCompare(sheet, "opened", false)
        // It may still have happened: a deletion heard now is passed on.
        apiClient.mediaItemDeleted(filmId, {})
        compare(deletedSpy.count, 1)
        compare(deletedSpy.signalArguments[0][0], "Quiet Orbit was deleted.")
    }

    function test_a_delete_is_one_request_busy_on_its_own_button_and_cannot_be_closed() {
        var header = openSeries()
        pickFromMenu(header, "Delete…")
        var sheet = part(header, "deleteTitleSheet")
        tryCompare(sheet, "opened", true)
        var remove = sheetPart(header, "deleteTitleDelete")
        var removeAll = sheetPart(header, "deleteTitleStopTracking")
        var cancel = sheetPart(header, "deleteTitleCancel")

        mouseClick(remove)
        compare(apiClient.sent("deleteLibraryItemWithAction"), 1)
        compare(apiClient.last("deleteLibraryItemWithAction").args, [seriesId, "delete_local_only", false])
        verify(remove.busy)
        verify(!removeAll.busy)
        verify(!removeAll.enabled)
        verify(!cancel.enabled)
        mouseClick(remove)
        mouseClick(removeAll)
        compare(apiClient.sent("deleteLibraryItemWithAction"), 1)
        keyClick(Qt.Key_Escape)
        wait(50)
        verify(sheet.opened)
        verify(!findChild(sheet.contentItem, "sheetClose").enabled)

        // A failure is said in the sheet, and both can be pressed again.
        apiClient.answer("Database is locked", apiClient.ticketOf("deleteLibraryItemWithAction"))
        verify(sheet.opened)
        verify(!remove.busy)
        verify(remove.enabled && removeAll.enabled && cancel.enabled)
        verify(sheetPart(header, "deleteTitleProblem").visible)
        verify(sheetPart(header, "deleteTitleProblem").text.indexOf("Could not delete it.") === 0)

        mouseClick(removeAll)
        compare(apiClient.sent("deleteLibraryItemWithAction"), 2)
        compare(apiClient.last("deleteLibraryItemWithAction").args, [seriesId, "delete_and_release_owner", false])
        verify(removeAll.busy)
        verify(!remove.busy)
        verify(!remove.enabled)

        // The store says it is gone: the sheet closes and the page is told.
        apiClient.mediaItemDeleted(seriesId, { message: "" })
        apiClient.answer(undefined, apiClient.ticketOf("deleteLibraryItemWithAction"))
        tryCompare(sheet, "opened", false)
        compare(deletedSpy.count, 1)
        compare(deletedSpy.signalArguments[0][0], "Paper Lanterns was deleted, and Sonarr no longer tracks it.")
    }

    // ---- loading and failed ----

    function test_while_loading_it_shows_the_library_row_and_says_so() {
        libraryModel.setItems([{ id: filmId, type: "movie", title: "Quiet Orbit", year: 2022, updated_at: "2026-11-20 20:00:00",
            runtime_seconds: 7080, description: "From the library.", genres: ["Drama"], progress: 0,
            poster_url: standInPicture, backdrop_url: "" }])
        var title = createTemporaryObject(titleComponent, host, { mediaId: filmId, active: true })
        var season = createTemporaryObject(seasonComponent, host, {})
        title.load()
        var header = makeHeader(title, season)
        verify(title.loading)
        compare(part(header, "headerTitle").text, "Quiet Orbit")
        verify(shown(header, "headerLoading"))
        compare(part(header, "headerLoading").text, "Loading this title…")
        verify(!shown(header, "headerDescription"))
        verify(!shown(header, "headerMore"))
        verify(!shown(header, "headerMark"))
        verify(!part(header, "headerLoadNotice").visible)

        // The first load fails: what went wrong, with Try again, in place of the buttons.
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchMediaDetails"))
        verify(title.failed)
        verify(!shown(header, "headerButtons"))
        verify(!shown(header, "headerLoading"))
        verify(part(header, "headerLoadNotice").visible)
        compare(findChild(header, "loadNoticeFailed").text, "Could not load this title. The server did not answer.")
        var again = findChild(header, "loadNoticeAgain")
        waitForRendering(again)
        mouseClick(again)
        compare(apiClient.sent("fetchMediaDetails"), 2)

        apiClient.detailsArrive(filmDetails())
        verify(title.loaded)
        verify(!part(header, "headerLoadNotice").visible)
        verify(shown(header, "headerButtons"))
        verify(shown(header, "headerDescription"))
    }

    // ---- what is built only when it is needed ----

    // Neither question is built before it is asked; each works the first time and is the same
    // sheet the next time.
    function test_the_two_questions_are_built_when_first_asked() {
        var header = openSeries()
        verify(findChild(header, "seasonQuestion") === null)
        verify(findChild(header, "deleteTitleSheet") === null)

        header.pick("delete")
        var sheet = part(header, "deleteTitleSheet")
        tryCompare(sheet, "opened", true)
        compare(sheet.title, "Delete this show?")
        compare(sheetPart(header, "deleteTitleTracking").text, "Sonarr may get it again unless you also stop tracking it.")
        mouseClick(sheetPart(header, "deleteTitleCancel"))
        tryCompare(sheet, "visible", false)
        compare(apiClient.sent("deleteLibraryItemWithAction"), 0)
        header.pick("delete")
        verify(part(header, "deleteTitleSheet") === sheet)
        tryCompare(sheet, "opened", true)
        mouseClick(sheetPart(header, "deleteTitleDelete"))
        compare(apiClient.sent("deleteLibraryItemWithAction"), 1)
        apiClient.mediaItemDeleted(seriesId, { message: "" })
        apiClient.answer(undefined, apiClient.ticketOf("deleteLibraryItemWithAction"))
        tryCompare(sheet, "opened", false)
        compare(deletedSpy.count, 1)

        var other = openSeries()
        verify(findChild(other, "seasonQuestion") === null)
        other.askSeason(false)
        var ask = question(other)
        tryCompare(ask, "opened", true)
        compare(ask.title, "Mark 3 episodes of Season 2 as watched?")
        mouseClick(findChild(ask.contentItem, "confirmCancel"))
        tryCompare(ask, "visible", false)
        compare(apiClient.sent("updateMediaItemWatchState"), 0)
        other.askSeason(false)
        verify(question(other) === ask)
        tryCompare(ask, "opened", true)
        mouseClick(findChild(ask.contentItem, "confirmAccept"))
        tryCompare(ask, "visible", false)
        compare(apiClient.sent("updateMediaItemWatchState"), 1)
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [e4, "episode", "watched"])
    }

    // A problem line is built with its words, and its "Try again" only when it offers one.
    function test_a_problem_lines_try_again_is_built_when_it_is_offered() {
        var header = openFilm(null)
        verify(findChild(header, "headerWatchProblemWords") === null)
        verify(findChild(header, "headerWatchProblemAgain") === null)
        verify(findChild(header, "headerSeasonProblemAgain") === null)
        verify(findChild(header, "headerPlayProblemWords") === null)

        // A line that offers no retry has its words and no button.
        mouseClick(part(header, "headerPlay"))
        apiClient.answer("Connection refused", apiClient.ticketOf("startPlayback"))
        verify(shown(header, "headerPlayProblem"))
        compare(part(header, "headerPlayProblemWords").text, "Could not start playing. The server did not answer.")
        verify(findChild(header, "headerPlayProblemAgain") === null)

        apiClient.answer("Connection refused", apiClient.ticketOf("fetchMediaItemWatchState"))
        verify(shown(header, "headerWatchProblem"))
        var again = part(header, "headerWatchProblemAgain")
        verify(shown(header, "headerWatchProblemAgain"))
        compare(again.text, "Try again")
        waitForRendering(again)
        mouseClick(again)
        compare(apiClient.sent("fetchMediaItemWatchState"), 2)
        verify(again.busy)
        apiClient.watchStateArrives(filmId, "movie", { resume_seconds: 0, duration_seconds: 7080, watched: false })
        verify(!shown(header, "headerWatchProblem"))
        // taken down once it is no longer shown (its item goes at the next turn)
        tryVerify(function() { return findChild(header, "headerWatchProblemAgain") === null })
    }

    // The header's notice builds neither its spinner nor its failure's line while it is not
    // shown; shown, it says what went wrong and tries again.
    function test_the_load_notice_builds_its_parts_when_shown() {
        var title = createTemporaryObject(titleComponent, host, { mediaId: filmId, active: true })
        var season = createTemporaryObject(seasonComponent, host, {})
        title.load()
        var header = makeHeader(title, season)
        var notice = part(header, "headerLoadNotice")
        verify(!notice.visible)
        verify(findChild(notice, "loadNoticeSpinner") === null)
        verify(findChild(notice, "loadNoticeFailed") === null)
        verify(findChild(notice, "loadNoticeAgain") === null)

        apiClient.answer("Connection refused", apiClient.ticketOf("fetchMediaDetails"))
        verify(notice.visible)
        compare(part(notice, "loadNoticeFailed").text, "Could not load this title. The server did not answer.")
        var again = part(notice, "loadNoticeAgain")
        compare(again.text, "Try again")
        waitForRendering(again)
        mouseClick(again)
        compare(apiClient.sent("fetchMediaDetails"), 2)
        verify(again.busy)
        apiClient.detailsArrive(filmDetails())
        verify(!notice.visible)
        // taken down once it is no longer shown (its item goes at the next turn)
        tryVerify(function() { return findChild(notice, "loadNoticeAgain") === null })
    }
}
