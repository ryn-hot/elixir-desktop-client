import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import Elixir 1.0
import Elixir.Testing 1.0
import "../../src/qml/glasshouse/details" as Details
import "support" as Support

// Everything under the header of a series, and the files of any title, on real stores fed
// through the stand-in client: the season picker and the count, the episode rows and each of
// their presses, the toasts with Undo, the delete sheet, the loading, failed and empty states,
// and the files at the foot. What matters: nothing changes on a press, only on the server's
// answer; one request per press; each row says its own trouble; rows keep their items.
TestCase {
    id: testCase
    name: "GlasshouseDetailsSeason"
    when: windowShown

    LibraryModel { id: libraryModel }
    Support.DetailsClient { id: apiClient }

    Window {
        id: testWindow
        width: 1100; height: 800
        visible: true
        Item {
            id: host
            anchors.fill: parent
            // What the page gives its parts: a way to show a toast, and where sheets go.
            Item {
                id: fakePage
                anchors.fill: parent
                property var toasts: []
                property Item sheetParent: host
                function toast(text, detail, options) {
                    toasts = toasts.concat([{ text: text, detail: detail, options: options }])
                }
            }
        }
    }

    Component { id: titleComponent; Details.TitleStore { loadLimit: 60000 } }
    Component { id: seasonComponent; Details.SeasonStore { } }
    Component { id: barComponent; Details.SeasonBar { x: 20; y: 20; width: 1000; page: fakePage } }
    Component { id: listComponent; Details.EpisodeList { x: 20; y: 20; width: 1000; page: fakePage } }
    Component { id: filesComponent; Details.FilesGroup { x: 20; y: 20; width: 1000; page: fakePage } }
    SignalSpy { id: spy }

    readonly property string filmId: "040a5795-39c6-5bc3-8455-aa598cb0421a"
    readonly property string seriesId: "fb864c18-73c3-5388-b8ad-a7b93696924f"
    readonly property string season2: "821e1d1c-ae6f-509d-94ca-b3b445009ce3"
    readonly property string season3: "a3b0f6a1-0f43-5f0e-9d2c-3c1f3c1e7a01"
    readonly property string e1: "db01b391-01c0-5034-b120-705e44852c2a"
    readonly property string e4: "8552f2dc-cdb3-570f-98f4-f0848d682dd4"
    readonly property string e5: "934ff20f-9e69-58ac-9ae4-0dcd08158bc0"
    readonly property string e6: "5c773d3e-b017-51b6-bb1a-5fe82721af83"
    readonly property string e7: "4fcf02e3-a897-5c0d-9653-6b503dc82e92"
    readonly property string e8: "61d0384e-d76c-5417-913a-bd14e7323129"

    // ---- the server's shapes: Paper Lanterns, season 2, from the stand-in's sample library ----

    function episode(id, number, title, runtime, change) {
        return Object.assign({
            id: id, season_number: 2, episode_number: number, absolute_episode_number: null,
            title: title, runtime_seconds: runtime,
            description: "Paper Lanterns, season 2, episode " + number + ": " + title + ".",
            // No still: a picture would be fetched from a server the test does not have.
            thumbnail_url: null,
            has_file: true,
            lifecycle: { blockedInElixir: false, canDeleteLocally: true, canBlockInElixir: true, canRestore: false },
            acquisition: { state: "available", label: "Available", message: "Ready to play.", action: "play",
                targetKey: null, subscriptionId: null, releaseId: null }
        }, change || ({}))
    }
    function watchedState(duration, day) {
        return { resume_seconds: 0.0, duration_seconds: duration, watched: true,
            watched_at: "2026-11-" + day + "T20:30:00+00:00", last_played_at: "2026-11-" + day + " 20:30:00", state_source: "playback" }
    }
    function missingWith(state, label, message, action) {
        return {
            has_file: false,
            lifecycle: { blockedInElixir: false, canDeleteLocally: false, canBlockInElixir: false, canRestore: false },
            acquisition: { state: state, label: label, message: message, action: action }
        }
    }
    function seasonTwo() {
        return [
            episode(e1, 1, "Homecoming", 2880, { playback_state: watchedState(2880, 17) }),
            episode("667a94d3-adcc-5872-978d-87a6218789ae", 2, "Paper and Wire", 2940, { playback_state: watchedState(2940, 16) }),
            episode("439bb43e-e2c9-5bc1-ad05-61c8ad70e3c1", 3, "The Ledger", 2820, { playback_state: watchedState(2820, 15) }),
            episode(e4, 4, "The Night Market", 2880, { playback_state: { resume_seconds: 1209.0, duration_seconds: 2880, watched: false,
                watched_at: null, last_played_at: "2026-11-14 20:30:00", state_source: "playback" } }),
            episode(e5, 5, "Rain Week", 2940),
            episode(e6, 6, "A Borrowed Flame", 2820),
            episode(e7, 7, "What the River Took", 2880, missingWith("missing", "Missing", "No file is linked yet.", "get_episode")),
            episode(e8, 8, "Festival", 2940, {
                has_file: false,
                lifecycle: { blockedInElixir: true, canDeleteLocally: false, canBlockInElixir: false, canRestore: true },
                acquisition: { state: "blocked", label: "Blocked", message: "This episode is blocked in Elixir.", action: "allow_again" }
            })
        ]
    }
    function seasonThree() {
        var out = []
        for (var i = 1; i <= 6; ++i) {
            out.push(episode("s3-e" + i, i, "Third " + i, 2700, { season_number: 3 }))
        }
        return out
    }
    function seriesDetails() {
        return {
            id: seriesId, title: "Paper Lanterns", type: "series", year: 2021, runtime_seconds: null,
            description: "Three siblings inherit a failing lantern workshop.", genres: ["Drama", "Family"],
            poster_url: "/api/v1/artwork/poster-2", banner_url: null, backdrop_url: null,
            lifecycle: { trackedByManager: true, managerLabel: "Sonarr", managerImplementation: "sonarr", canStopTracking: true,
                blockedEpisodeCount: 1, canRestoreBlockedEpisodes: true },
            files: [
                { id: "file-11", path: "/srv/elixir/media/TV/Paper Lanterns/Season 01/Paper Lanterns - S01E01 - A Year and a Day.mkv",
                  container: "mkv", video_codec: "hevc", audio_codec: "aac",
                  tracks: [{ track_type: "audio", codec: "aac", channels: 2, is_default: true }] },
                { id: "file-12", path: "/srv/elixir/media/TV/Paper Lanterns/Season 01/Paper Lanterns S01E02.mp4",
                  container: "mp4", video_codec: null, audio_codec: null, tracks: [] }
            ]
        }
    }
    function filmDetails() {
        return {
            id: filmId, title: "Quiet Orbit", type: "movie", year: 2022, runtime_seconds: 7080,
            description: "A lone engineer keeps a station turning.", genres: ["Drama", "Science fiction"],
            poster_url: "/api/v1/artwork/poster-1", banner_url: null, backdrop_url: "/api/v1/artwork/back-1",
            lifecycle: { trackedByManager: false, canStopTracking: false, blockedEpisodeCount: 0, canRestoreBlockedEpisodes: false },
            files: [{
                id: "file-1", path: "/srv/elixir/media/Movies/Quiet Orbit (2022)/Quiet Orbit (2022).mkv",
                container: "mkv", video_codec: "h264", audio_codec: "eac3", scan_state: "ok",
                tracks: [
                    { track_type: "audio", codec: "eac3", channels: 6, is_default: true },
                    { track_type: "video", codec: "h264", is_default: true, width: 1920, height: 1080 }
                ]
            }]
        }
    }
    function seasons(count) {
        var out = []
        var many = count === undefined ? 4 : count
        for (var i = 0; i < many; ++i) {
            out.push({ id: "season-" + i, season_number: i, title: i === 0 ? "" : "Season " + i,
                       episode_count: 8, has_files: i > 0 })
        }
        return out
    }

    // ---- making things ----

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        libraryModel.setItems([])
        fakePage.toasts = []
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        mouseMove(host, 1090, 790)                       // the pointer starts away from everything
    }

    function openSeries(reviews) {
        var title = createTemporaryObject(titleComponent, host, { mediaId: seriesId, active: true })
        verify(title !== null)
        title.load()
        apiClient.detailsArrive(seriesDetails())
        apiClient.seasonsArrive(seriesId, seasons())
        apiClient.reviewsArrive(reviews || [])
        verify(title.loaded)
        return title
    }
    function openFilm() {
        var title = createTemporaryObject(titleComponent, host, { mediaId: filmId, active: true })
        verify(title !== null)
        title.load()
        apiClient.detailsArrive(filmDetails())
        apiClient.watchStateArrives(filmId, "movie", { resume_seconds: 0, duration_seconds: 7080, watched: false })
        apiClient.reviewsArrive([])
        verify(title.loaded)
        return title
    }
    // A season store with season 2 in, unless told to wait.
    function openSeason(episodes, waitForIt) {
        var season = createTemporaryObject(seasonComponent, host, { seriesId: seriesId, seasonId: season2, active: true })
        verify(season !== null)
        if (waitForIt !== true) {
            apiClient.episodesArrive(season2, episodes === undefined ? seasonTwo() : episodes)
            verify(season.loaded)
        }
        return season
    }
    // Lets pending layout finish before a click. A frame may not come (a sheet or a menu that is
    // already open), so this waits for the layout, not for a frame.
    function settle() {
        verify(waitForPolish(testWindow, 1000))
    }
    function make(component, properties) {
        var item = createTemporaryObject(component, host, properties || ({}))
        verify(item !== null)
        waitForRendering(item)
        return item
    }
    function makeList(season, episodes) {
        var store = season || openSeason(episodes)
        var list = make(listComponent, { season: store })
        return list
    }
    function watch(target, signalName) {
        spy.signalName = ""
        spy.target = target
        spy.signalName = signalName
        spy.clear()
        verify(spy.valid)
    }
    function named(item, name) {
        var out = []
        function walk(at) {
            if (at.objectName === name) out.push(at)
            for (var i = 0; i < at.children.length; ++i) walk(at.children[i])
        }
        walk(item)
        return out
    }
    // On screen: it and everything above it inside `within` are visible.
    function shown(within, name) {
        var item = typeof name === "string" ? findChild(within, name) : name
        verify(item !== null, String(name))
        for (var at = item; at !== null && at !== within; at = at.parent) {
            if (!at.visible) return false
        }
        return within.visible
    }
    function row(list, id) {
        var item = list.rowItem(id)
        verify(item !== null, "no row " + id)
        return item
    }
    function lastToast() {
        verify(fakePage.toasts.length > 0, "no toast")
        return fakePage.toasts[fakePage.toasts.length - 1]
    }
    function marks() {
        return apiClient.calls.filter(function(call) { return call.name === "updateMediaItemWatchState" })
    }
    function menuTexts(item) {
        return item.menu.map(function(entry) { return entry.text })
    }
    // Opens a row's "…" and picks the entry with these words, as a person would.
    function pickFromMenu(item, words) {
        var more = findChild(item, "episodeMore")
        verify(more !== null)
        more.openMenu()
        tryVerify(function() { return more.open })
        var panel = findChild(more.Overlay.overlay, "morePanel")
        verify(panel !== null)
        var lines = named(panel, "moreOption")
        var hit = null
        for (var i = 0; i < lines.length; ++i) {
            if (lines[i].Accessible.name === words) hit = lines[i]
        }
        verify(hit !== null, "no entry " + words)
        settle()
        mouseClick(hit)
        tryVerify(function() { return !more.menuShowing })
    }
    function sheetPart(sheet, name) {
        var item = findChild(sheet.contentItem, name)
        verify(item !== null, name)
        return item
    }

    // ---- the season bar ----

    function test_the_bar_shows_segments_and_a_pick_does_not_move_it() {
        var title = openSeries()
        var season = openSeason()
        var bar = make(barComponent, { title: title, season: season, seasonId: "season-2" })
        var segments = findChild(bar, "seasonSegments")
        verify(segments.visible)
        verify(!findChild(bar, "seasonSelect").visible)
        // each season says how many episodes it has
        compare(segments.options.map(function(one) { return one.label }), ["Specials", "Season 1", "Season 2", "Season 3"])
        compare(segments.options.map(function(one) { return one.count }), [8, 8, 8, 8])
        compare(segments.index, 2)
        compare(segments.label, "Season")
        compare(segments.padH, 18)
        compare(segments.segH, 32)

        watch(bar, "picked")
        var parts = named(segments, "segment")
        compare(parts.length, 4)
        mouseClick(parts[3])
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], "season-3")
        compare(segments.index, 2)                       // it does not move by itself
        bar.seasonId = "season-3"                        // the page moves it
        compare(segments.index, 3)

        // the count and the strip are the season store's
        compare(findChild(bar, "seasonCount").text, "3 of 8 watched")
        compare(findChild(bar, "seasonCount").font.pixelSize, 13)
        compare(findChild(bar, "seasonCount").font.weight, Font.DemiBold)
        var strip = findChild(bar, "seasonStrip")
        compare(strip.segments.length, 8)
        compare(strip.segments[3].state, "progress")
        verify(strip.visible)
        verify(!findChild(bar, "seasonLoading").visible)

        // a change made in place reaches the strip without anything else
        apiClient.mediaWatchStateUpdated(e5, "episode", "watched", { watched: true, resume_seconds: 0 })
        compare(findChild(bar, "seasonCount").text, "4 of 8 watched")
        compare(findChild(bar, "seasonStrip").segments[4].state, "watched")
    }

    function test_the_bar_shows_a_select_when_the_seasons_do_not_fit() {
        var title = openSeries()
        var season = openSeason()
        var bar = make(barComponent, { title: title, season: season, seasonId: "season-2", width: 300 })
        var select = findChild(bar, "seasonSelect")
        verify(select.visible)
        verify(!findChild(bar, "seasonSegments").visible)
        compare(select.width, 200)
        compare(select.label, "Season")
        compare(findChild(select, "selectValue").text, "Season 2 · 8 episodes")

        watch(bar, "picked")
        select.openMenu()
        tryVerify(function() { return select.open })
        var panel = findChild(select.Overlay.overlay, "selectPanel")
        verify(panel !== null)
        panel.picked(3)
        tryVerify(function() { return !select.menuShowing })
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], "season-3")
        compare(findChild(select, "selectValue").text, "Season 2 · 8 episodes")    // not moved by itself
        bar.seasonId = "season-3"
        compare(findChild(select, "selectValue").text, "Season 3 · 8 episodes")

        // wide enough again: segments; more than eight seasons: a select, however wide
        bar.width = 1000
        verify(findChild(bar, "seasonSegments").visible)
        apiClient.seasonsReceived(seriesId, seasons(10))
        compare(findChild(bar, "seasonSelect").options.length, 10)
        verify(findChild(bar, "seasonSelect").visible)
        verify(!findChild(bar, "seasonSegments").visible)

        // one season: the picker still says which it is; one episode, or none known
        apiClient.seasonsReceived(seriesId, [{ id: "season-1", season_number: 1, title: "", episode_count: 1, has_files: true }])
        bar.seasonId = "season-1"
        verify(findChild(bar, "seasonSegments").visible)
        compare(findChild(bar, "seasonSegments").options[0].label, "Season 1")
        compare(findChild(bar, "seasonSegments").options[0].count, 1)
        compare(findChild(bar, "seasonSegments").index, 0)
        compare(bar.choices[0].label, "Season 1 · 1 episode")
        apiClient.seasonsReceived(seriesId, [{ id: "season-1", season_number: 1, title: "", episode_count: 0, has_files: true }])
        compare(findChild(bar, "seasonSegments").options, ["Season 1"])
        compare(bar.choices[0].label, "Season 1")
    }

    function test_the_bar_says_another_season_is_on_its_way() {
        var title = openSeries()
        var season = openSeason()
        var bar = make(barComponent, { title: title, season: season, seasonId: "season-2" })
        verify(!findChild(bar, "seasonLoading").visible)
        season.seasonId = season3
        verify(season.loading)
        verify(findChild(bar, "seasonLoading").visible)
        apiClient.episodesArrive(season3, seasonThree())
        verify(!findChild(bar, "seasonLoading").visible)
        compare(findChild(bar, "seasonCount").text, "0 of 6 watched")
    }

    // ---- the rows ----

    function test_the_list_shows_each_row_as_the_store_says() {
        var list = makeList()
        compare(named(list, "episodeRow").length, 8)
        verify(shown(list, "episodesGroup"))
        verify(!findChild(list, "episodesNotice").visible)
        verify(!findChild(list, "episodesEmpty").parent.visible)
        compare(row(list, e1).state, "watched")
        compare(row(list, e4).state, "progress")
        compare(row(list, e4).percentWords, "42%")
        compare(row(list, e4).leftWords, "28 min left")
        compare(row(list, e5).state, "unwatched")
        compare(row(list, e5).trailingWords, "49 min")
        compare(row(list, e5).title, "Rain Week")
        compare(row(list, e5).number, 5)
        compare(row(list, e5).label, "S2 · E5  Rain Week")
        verify(row(list, e5).canPlay)
        compare(row(list, e7).state, "missing")
        compare(row(list, e7).actionWords, "Get")
        compare(row(list, e8).trailingWords, "Hidden")
        compare(row(list, e8).actionWords, "Allow again")
        verify(row(list, e8).last)
        verify(!row(list, e7).last)
        verify(!row(list, e5).dimmed)
        // the description is on the line under the title
        compare(row(list, e5).description, "Paper Lanterns, season 2, episode 5: Rain Week.")
        compare(findChild(row(list, e5), "episodeSub").text, "Paper Lanterns, season 2, episode 5: Rain Week.")
        // the play buttons and the Get button end in one column
        var play = findChild(row(list, e5), "episodePlay")
        var get = findChild(row(list, e7), "episodeAction")
        compare(play.mapToItem(list, play.width, 0).x, get.mapToItem(list, get.width, 0).x)
        // the list is as tall as its rows: the page scrolls, not the list
        compare(list.implicitHeight, 8 * 58)
    }

    function test_a_mark_sends_one_request_and_changes_on_the_answer_with_undo() {
        var list = makeList()
        var item = row(list, e5)
        var mark = findChild(item, "episodeMark")
        mouseClick(mark)
        compare(marks().length, 1)
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [e5, "episode", "watched"])
        verify(apiClient.ticketOf("updateMediaItemWatchState") !== 0)
        verify(item.markBusy)
        verify(shown(item, "episodeMarkBusy"))
        mouseClick(mark)                                  // a second press while it runs: nothing
        compare(marks().length, 1)
        compare(item.state, "unwatched")                  // nothing changed yet
        compare(fakePage.toasts.length, 0)

        apiClient.markAnswered(e5, "episode", "watched", { watched: true, resume_seconds: 0 })
        compare(item.state, "watched")
        verify(!item.markBusy)
        compare(fakePage.toasts.length, 1)
        var toast = lastToast()
        compare(toast.text, "Marked as watched")
        compare(toast.detail, "S2 · E5  Rain Week")
        compare(toast.options.action, "Undo")

        toast.options.onAction()                          // Undo sends the opposite, from that row
        compare(marks().length, 2)
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [e5, "episode", "unwatched"])
        verify(item.markBusy)
        compare(item.state, "watched")
        apiClient.markAnswered(e5, "episode", "unwatched", { watched: false, resume_seconds: 0 })
        compare(item.state, "unwatched")
        compare(fakePage.toasts.length, 2)
        compare(lastToast().text, "Marked as not watched")
        compare(lastToast().detail, "S2 · E5  Rain Week")
        verify(lastToast().options === undefined)         // no Undo after an Undo

        // a press of the person's own afterwards offers Undo again
        mouseClick(mark)
        apiClient.markAnswered(e5, "episode", "watched", { watched: true, resume_seconds: 0 })
        compare(lastToast().options.action, "Undo")
    }

    function test_undo_after_a_part_way_episode_says_the_place_is_lost() {
        var list = makeList()
        var item = row(list, e4)
        verify(item.state === "progress")
        mouseClick(findChild(item, "episodeMark"))
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [e4, "episode", "watched"])
        apiClient.markAnswered(e4, "episode", "watched", { watched: true, resume_seconds: 0 })
        compare(item.state, "watched")
        compare(lastToast().text, "Marked as watched")
        compare(lastToast().detail, "S2 · E4  The Night Market")
        lastToast().options.onAction()
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [e4, "episode", "unwatched"])
        apiClient.markAnswered(e4, "episode", "unwatched", { watched: false, resume_seconds: 0 })
        compare(item.state, "unwatched")
        compare(lastToast().text, "Marked as not watched")
        compare(lastToast().detail, "The place you had reached could not be put back.")
        verify(lastToast().options === undefined)
    }

    function test_a_failed_mark_is_said_on_its_row_with_try_again() {
        var list = makeList()
        var item = row(list, e5)
        mouseClick(findChild(item, "episodeMark"))
        var ticket = apiClient.ticketOf("updateMediaItemWatchState")
        apiClient.answer("Connection refused", ticket)
        compare(item.problem, "Could not mark this episode. The server did not answer.")
        verify(item.canRetry)
        compare(row(list, e6).problem, "")               // only that row
        compare(item.state, "unwatched")
        compare(fakePage.toasts.length, 0)
        settle()
        var again = findChild(item, "episodeTryAgain")
        verify(shown(item, again))
        mouseClick(again)
        compare(marks().length, 2)
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [e5, "episode", "watched"])
        compare(item.problem, "")
        apiClient.markAnswered(e5, "episode", "watched", { watched: true, resume_seconds: 0 })
        compare(item.state, "watched")
    }

    function test_playing_an_episode_sends_one_request_until_the_player_opens() {
        var list = makeList()
        var item = row(list, e5)
        var play = findChild(item, "episodePlay")
        mouseClick(play)
        compare(apiClient.sent("startEpisodePlayback"), 1)
        compare(apiClient.last("startEpisodePlayback").args, [seriesId, e5])
        verify(apiClient.ticketOf("startEpisodePlayback") !== 0)
        verify(item.playBusy)
        mouseClick(play)
        mouseClick(item, 400, 29)                        // the row itself plays too, but not now
        compare(apiClient.sent("startEpisodePlayback"), 1)
        apiClient.playStarts()
        verify(!item.playBusy)

        // a failure is said on the row, with Try again
        mouseClick(play)
        apiClient.answer("Connection refused", apiClient.ticketOf("startEpisodePlayback"))
        compare(item.problem, "Could not start playing. The server did not answer.")
        verify(item.canRetry)
        item.retryPressed()
        compare(apiClient.sent("startEpisodePlayback"), 3)
    }

    function test_allow_again_is_one_request_on_its_row() {
        var list = makeList()
        var item = row(list, e8)
        settle()
        var button = findChild(item, "episodeAction")
        verify(shown(item, button))
        compare(button.text, "Allow again")
        mouseClick(button)
        compare(apiClient.sent("restoreEpisode"), 1)
        compare(apiClient.last("restoreEpisode").args, [e8])
        verify(apiClient.ticketOf("restoreEpisode") !== 0)
        verify(item.actionBusy)
        mouseClick(button)
        compare(apiClient.sent("restoreEpisode"), 1)
        apiClient.answer("Connection refused", apiClient.ticketOf("restoreEpisode"))
        verify(!item.actionBusy)
        compare(item.problem, "Could not allow it again. The server did not answer.")
        verify(item.canRetry)
        settle()
        mouseClick(findChild(item, "episodeTryAgain"))
        compare(apiClient.sent("restoreEpisode"), 2)
        apiClient.answer(undefined, apiClient.ticketOf("restoreEpisode"))
        compare(item.problem, "")
    }

    function test_get_review_and_progress_are_handed_to_the_page() {
        var episodes = seasonTwo()
        episodes[4] = episode(e5, 5, "Rain Week", 2940, missingWith("review_needed", "Needs review", "Pick a release.", "review"))
        episodes[5] = episode(e6, 6, "A Borrowed Flame", 2820, missingWith("downloading", "Downloading", "On its way.", "view_progress"))
        episodes[3] = episode(e4, 4, "The Night Market", 2880, missingWith("no_results", "No results", "Nothing found.", "search_again"))
        var list = makeList(null, episodes)
        var found = []
        var reviewed = []
        var progressed = []
        list.findWanted.connect(function(id) { found.push(id) })
        list.reviewWanted.connect(function(id) { reviewed.push(id) })
        list.progressWanted.connect(function(id) { progressed.push(id) })
        mouseClick(findChild(row(list, e7), "episodeAction"))     // Get
        mouseClick(findChild(row(list, e4), "episodeAction"))     // Search again
        compare(findChild(row(list, e4), "episodeAction").text, "Search again")
        compare(found, [e7, e4])
        mouseClick(findChild(row(list, e5), "episodeAction"))
        compare(findChild(row(list, e5), "episodeAction").text, "Review")
        compare(reviewed, [e5])
        mouseClick(findChild(row(list, e6), "episodeAction"))
        compare(findChild(row(list, e6), "episodeAction").text, "See progress")
        compare(progressed, [e6])
        compare(apiClient.calls.filter(function(call) { return call.name !== "fetchEpisodes" }).length, 0)
    }

    // A watched episode can keep a place (watched again and stopped part-way). The classic card
    // offered Reset for it; the row offers "Start from the beginning", and the mark stays.
    function test_a_watched_episode_with_a_place_can_start_from_the_beginning() {
        var episodes = seasonTwo()
        episodes[0].playback_state = { resume_seconds: 900.0, duration_seconds: 2880, watched: true,
            watched_at: "2026-11-17T20:30:00+00:00", last_played_at: "2026-11-18 20:30:00", state_source: "playback" }
        var list = makeList(undefined, episodes)
        var item = row(list, e1)
        compare(item.state, "watched")
        compare(menuTexts(item), ["About this episode", "Mark as not watched", "Start from the beginning", "Delete episode…"])
        pickFromMenu(item, "Start from the beginning")
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [e1, "episode", "reset"])
        apiClient.markAnswered(e1, "episode", "reset", { watched: true, resume_seconds: 0 })
        compare(item.state, "watched")
        compare(lastToast().text, "Starts from the beginning")
        verify(lastToast().options === undefined)
        compare(menuTexts(item), ["About this episode", "Mark as not watched", "Delete episode…"])
        // a place of under 30 seconds is the start of the episode: no entry
        episodes = seasonTwo()
        episodes[0].playback_state = { resume_seconds: 12.0, duration_seconds: 2880, watched: true,
            watched_at: "2026-11-17T20:30:00+00:00", last_played_at: "2026-11-18 20:30:00", state_source: "playback" }
        compare(menuTexts(row(makeList(undefined, episodes), e1)), ["About this episode", "Mark as not watched", "Delete episode…"])
    }

    function test_the_row_menu_holds_what_applies() {
        var list = makeList()
        compare(menuTexts(row(list, e1)), ["About this episode", "Mark as not watched", "Delete episode…"])
        compare(menuTexts(row(list, e4)), ["About this episode", "Mark as watched", "Start from the beginning", "Delete episode…"])
        compare(menuTexts(row(list, e5)), ["About this episode", "Mark as watched", "Delete episode…"])
        compare(menuTexts(row(list, e7)), ["About this episode"])
        compare(menuTexts(row(list, e8)), ["About this episode"])
        verify(row(list, e5).menu[2].destructive === true)

        // "Start from the beginning" goes through the row's mark, and says so after, with no Undo
        var item = row(list, e4)
        pickFromMenu(item, "Start from the beginning")
        compare(marks().length, 1)
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [e4, "episode", "reset"])
        verify(item.markBusy)
        apiClient.markAnswered(e4, "episode", "reset", { watched: false, resume_seconds: 0 })
        compare(item.state, "unwatched")
        compare(lastToast().text, "Starts from the beginning")
        compare(lastToast().detail, "S2 · E4  The Night Market")
        verify(lastToast().options === undefined)
        compare(menuTexts(item), ["About this episode", "Mark as watched", "Delete episode…"])

        // the menu's mark is the mark's own
        pickFromMenu(row(list, e1), "Mark as not watched")
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [e1, "episode", "unwatched"])
        verify(row(list, e1).markBusy)
    }

    function test_the_delete_sheet_with_hiding() {
        var list = makeList()
        pickFromMenu(row(list, e5), "Delete episode…")
        var sheet = list.deleteSheet                     // built when it is first asked for
        tryVerify(function() { return sheet.opened })
        compare(sheet.parent, host)
        compare(sheet.title, "Delete S2 · E5?")
        compare(sheetPart(sheet, "deleteEpisodeMessage").text, "Its file is removed from this server's disk. This cannot be undone.")
        verify(sheetPart(sheet, "deleteEpisodeHideNote").visible)
        compare(sheetPart(sheet, "deleteEpisodeHideNote").text,
                "Delete and hide also stops Elixir from getting it again, until you allow it again.")
        var cancel = sheetPart(sheet, "deleteEpisodeCancel")
        var plain = sheetPart(sheet, "deleteEpisodeDelete")
        var hide = sheetPart(sheet, "deleteEpisodeHide")
        compare(cancel.text, "Cancel")
        compare(plain.text, "Delete")
        compare(hide.text, "Delete and hide")
        verify(hide.visible)
        settle()

        mouseClick(plain)
        compare(apiClient.sent("deleteEpisode"), 1)
        compare(apiClient.last("deleteEpisode").args, [e5, false])
        verify(apiClient.ticketOf("deleteEpisode") !== 0)
        verify(plain.busy)
        verify(!hide.busy)                               // only the pressed one
        mouseClick(plain)
        mouseClick(hide)
        compare(apiClient.sent("deleteEpisode"), 1)      // nothing more while it runs
        verify(sheet.busy)
        verify(!cancel.enabled)
        keyClick(Qt.Key_Escape)
        verify(sheet.opened)                             // not closable while it is out

        apiClient.answer("Episode file is locked", apiClient.ticketOf("deleteEpisode"))
        verify(sheet.opened)
        compare(sheetPart(sheet, "deleteEpisodeProblem").text, "Could not delete it. The server said: “Episode file is locked”.")
        verify(sheetPart(sheet, "deleteEpisodeProblem").visible)
        verify(!sheet.busy)

        settle()
        mouseClick(hide)
        compare(apiClient.sent("deleteEpisode"), 2)
        compare(apiClient.last("deleteEpisode").args, [e5, true])
        verify(hide.busy)
        verify(!plain.busy)
        compare(sheetPart(sheet, "deleteEpisodeProblem").visible, false)
        var ticket = apiClient.ticketOf("deleteEpisode")
        apiClient.episodeDeleted(e5, { blockedInElixir: true })
        tryVerify(function() { return !sheet.visible })
        compare(lastToast().text, "S2 · E5  Rain Week was deleted and hidden. Elixir will not get it again until you allow it again.")
        apiClient.answer(undefined, ticket)
        verify(!sheet.opened)
    }

    function test_the_delete_sheet_without_hiding() {
        var list = makeList()
        list.deleteSheet.ask({ id: e6, label: "S2 · E6  A Borrowed Flame", canHide: false })
        var sheet = list.deleteSheet                     // built when it is first asked for
        tryVerify(function() { return sheet.opened })
        compare(sheet.title, "Delete S2 · E6?")
        verify(!sheetPart(sheet, "deleteEpisodeHide").visible)
        verify(!sheetPart(sheet, "deleteEpisodeHideNote").visible)
        settle()
        mouseClick(sheetPart(sheet, "deleteEpisodeDelete"))
        compare(apiClient.last("deleteEpisode").args, [e6, false])
        apiClient.answer(undefined, apiClient.ticketOf("deleteEpisode"))
        tryVerify(function() { return !sheet.visible })
        compare(apiClient.sent("deleteEpisode"), 1)

        // Cancel sends nothing
        sheet.ask({ id: e6, label: "S2 · E6  A Borrowed Flame", canHide: false })
        tryVerify(function() { return sheet.opened })
        settle()
        mouseClick(sheetPart(sheet, "deleteEpisodeCancel"))
        tryVerify(function() { return !sheet.visible })
        compare(apiClient.sent("deleteEpisode"), 1)
    }

    function test_a_row_keeps_its_item_through_a_refresh_and_a_mark() {
        var season = openSeason()
        var list = makeList(season)
        var before = row(list, e5)
        season.refresh()
        compare(apiClient.sent("fetchEpisodes"), 2)
        var episodes = seasonTwo()
        episodes[4].title = "Rain Week, Again"
        apiClient.episodesArrive(season2, episodes)
        verify(row(list, e5) === before)
        compare(before.title, "Rain Week, Again")
        mouseClick(findChild(before, "episodeMark"))
        apiClient.markAnswered(e5, "episode", "watched", { watched: true, resume_seconds: 0 })
        verify(row(list, e5) === before)
        compare(before.state, "watched")
        compare(named(list, "episodeRow").length, 8)
    }

    function test_rows_dim_while_another_season_is_on_its_way() {
        var season = openSeason()
        var list = makeList(season)
        season.seasonId = season3
        verify(season.loading)
        verify(row(list, e5).dimmed)
        verify(shown(list, "episodesGroup"))             // the rows stay
        apiClient.episodesArrive(season3, seasonThree())
        compare(named(list, "episodeRow").length, 6)
        verify(!list.rowItem("s3-e1").dimmed)
    }

    function test_loading_failed_and_empty() {
        var season = openSeason(undefined, true)
        var list = make(listComponent, { season: season })
        var notice = findChild(list, "loadNotice")
        verify(notice.loading)
        tryVerify(function() { return shown(list, "loadNoticeLoading") })
        compare(findChild(list, "loadNoticeLoading").text, "Loading episodes…")
        verify(!findChild(list, "episodesGroup").visible)

        apiClient.answer("Connection refused", apiClient.ticketOf("fetchEpisodes"))
        verify(season.failed)
        verify(shown(list, "loadNoticeFailed"))
        compare(findChild(list, "loadNoticeFailed").text, "Could not load the episodes of this season. The server did not answer.")
        settle()
        mouseClick(findChild(list, "loadNoticeAgain"))
        compare(apiClient.sent("fetchEpisodes"), 2)

        apiClient.episodesArrive(season2, [])
        verify(!findChild(list, "episodesNotice").visible)
        verify(shown(list, "episodesEmpty"))
        compare(findChild(list, "episodesEmpty").text, "No episodes in this season yet.")
        verify(list.implicitHeight > 0)

        apiClient.episodesReceived(season2, seasonTwo())
        verify(!findChild(list, "episodesEmpty").parent.visible)
        verify(shown(list, "episodesGroup"))
    }

    // ---- what the review asked for ----

    function test_the_count_and_the_strip_show_only_while_the_rows_are_the_chosen_season() {
        var title = openSeries()
        var season = openSeason()
        var bar = make(barComponent, { title: title, season: season, seasonId: "season-2" })
        verify(findChild(bar, "seasonCount").visible)
        verify(findChild(bar, "seasonStrip").visible)
        season.seasonId = season3
        bar.seasonId = "season-3"
        verify(!season.showsChosen)
        verify(!findChild(bar, "seasonCount").visible)  // season 2's words under season 3's name: no
        verify(!findChild(bar, "seasonStrip").visible)
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchEpisodes"))
        verify(season.failed)
        verify(!findChild(bar, "seasonCount").visible)
        verify(!findChild(bar, "seasonStrip").visible)
        season.load()
        apiClient.episodesArrive(season3, seasonThree())
        verify(findChild(bar, "seasonCount").visible)
        compare(findChild(bar, "seasonCount").text, "0 of 6 watched")
        compare(findChild(bar, "seasonStrip").segments.length, 6)
    }

    function test_a_season_not_in_the_list_shows_the_picker_with_nothing_chosen() {
        var title = openSeries()
        var season = openSeason()
        var bar = make(barComponent, { title: title, season: season, seasonId: "season-gone" })
        var segments = findChild(bar, "seasonSegments")
        verify(segments.visible)
        compare(segments.index, -1)
        verify(segments.target === null)                 // nothing raised
        bar.width = 300
        var select = findChild(bar, "seasonSelect")
        verify(select.visible)
        compare(findChild(select, "selectValue").text, "Choose a season")
    }

    function test_the_picker_is_held_while_a_season_is_marked() {
        var title = openSeries()
        var season = openSeason()
        var bar = make(barComponent, { title: title, season: season, seasonId: "season-2" })
        var segments = findChild(bar, "seasonSegments")
        verify(!segments.busy)
        verify(season.markSeason(true))
        verify(season.seasonBusy)
        verify(segments.busy)
        verify(findChild(bar, "seasonLoading").visible)
        watch(bar, "picked")
        settle()
        mouseClick(named(segments, "segment")[3])
        keyClick(Qt.Key_Right)
        compare(spy.count, 0)                            // a pick would stop the run part way
        bar.width = 300
        verify(findChild(bar, "seasonSelect").busy)
        apiClient.answer("Connection refused", apiClient.ticketOf("updateMediaItemWatchState"))
        verify(!season.seasonBusy)
        verify(!findChild(bar, "seasonSelect").busy)
        bar.width = 1000
        verify(!segments.busy)
    }

    function test_the_strip_fits_beside_the_season_control() {
        var title = openSeries()
        var many = []
        for (var i = 1; i <= 24; ++i) {
            many.push(episode("long-" + i, i, "Long " + i, 1440))
        }
        var season = openSeason(many)
        var bar = make(barComponent, { title: title, season: season, seasonId: "season-2", width: 980 })
        var count = findChild(bar, "seasonCount")
        var strip = findChild(bar, "seasonStrip")
        compare(count.text, "0 of 24 watched")
        verify(strip.visible)
        compare(strip.segments.length, 24)
        verify(strip.fitW < strip.segW)                  // it shrank to fit
        settle()
        var control = bar.useSelect ? findChild(bar, "seasonSelect") : findChild(bar, "seasonSegments")
        var controlEnd = control.mapToItem(bar, control.width, 0).x
        var countStart = count.mapToItem(bar, 0, 0).x
        var countEnd = count.mapToItem(bar, count.width, 0).x
        var stripStart = strip.mapToItem(bar, 0, 0).x
        var stripEnd = strip.mapToItem(bar, strip.width, 0).x
        verify(countStart >= controlEnd + 12, "the count starts " + countStart + ", the control ends " + controlEnd)
        verify(stripStart >= countEnd, "the strip starts before the count ends")
        verify(stripEnd <= bar.width + 0.5)
        // too narrow for even the smallest segments: the words stand alone
        bar.width = 560
        verify(!strip.visible)
        compare(strip.width, 0)
        verify(count.visible)
        settle()
        control = bar.useSelect ? findChild(bar, "seasonSelect") : findChild(bar, "seasonSegments")
        verify(count.mapToItem(bar, 0, 0).x >= control.mapToItem(bar, control.width, 0).x)
    }

    function test_up_and_down_go_from_row_to_row() {
        var season = openSeason()
        var list = makeList(season)
        var first = row(list, e1)
        var second = list.rowItem("667a94d3-adcc-5872-978d-87a6218789ae")
        compare(first.above, null)
        verify(first.below === second)
        verify(second.above === first)
        compare(row(list, e8).below, null)
        first.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(second.activeFocus)
        keyClick(Qt.Key_Up)
        verify(first.activeFocus)
        row(list, e8).forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(row(list, e8).activeFocus)                // the end of the list: nowhere further
        // another season's rows are linked too
        season.seasonId = season3
        apiClient.episodesArrive(season3, seasonThree())
        tryVerify(function() { return list.rowItem("s3-e1").below === list.rowItem("s3-e2") })
        compare(list.rowItem("s3-e1").above, null)
        compare(list.rowItem("s3-e6").below, null)
        verify(list.rowItem("s3-e6").above === list.rowItem("s3-e5"))
    }

    function test_about_this_episode_shows_the_description_and_the_servers_words() {
        var episodes = seasonTwo()
        episodes[5].description = ""
        var list = makeList(null, episodes)
        pickFromMenu(row(list, e7), "About this episode")
        var sheet = list.infoSheet                       // built when it is first asked for
        tryVerify(function() { return sheet.opened })
        compare(sheet.parent, host)
        compare(sheet.title, "S2 · E7  What the River Took")
        compare(sheetPart(sheet, "episodeInfoLength").text, "48 min")
        compare(sheetPart(sheet, "episodeInfoDescription").text, "Paper Lanterns, season 2, episode 7: What the River Took.")
        verify(sheetPart(sheet, "episodeInfoState").visible)
        compare(sheetPart(sheet, "episodeInfoState").text, "Not in your library yet")
        verify(sheetPart(sheet, "episodeInfoMessage").visible)
        compare(sheetPart(sheet, "episodeInfoMessage").text, "The server says: No file is linked yet.")
        var close = sheetPart(sheet, "episodeInfoClose")
        compare(close.text, "Close")
        settle()
        mouseClick(close)
        tryVerify(function() { return !sheet.visible })

        // an episode in the library has no state lines; none of the server's words are shown
        pickFromMenu(row(list, e5), "About this episode")
        tryVerify(function() { return sheet.opened })
        compare(sheet.title, "S2 · E5  Rain Week")
        verify(!sheetPart(sheet, "episodeInfoState").visible)
        verify(!sheetPart(sheet, "episodeInfoMessage").visible)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !sheet.visible })

        // no description: it says so
        sheet.showEpisode({ label: "S2 · E6  A Borrowed Flame", subWords: "47 min", description: "", state: "unwatched" })
        tryVerify(function() { return sheet.opened })
        compare(sheetPart(sheet, "episodeInfoDescription").text, "No description available.")
        sheet.close()
        tryVerify(function() { return !sheet.visible })
        compare(apiClient.calls.filter(function(call) { return call.name !== "fetchEpisodes" }).length, 0)
    }

    function test_a_place_under_thirty_seconds_offers_no_start_from_the_beginning() {
        var episodes = seasonTwo()
        episodes[4].playback_state = { resume_seconds: 10.0, duration_seconds: 2940, watched: false }
        var list = makeList(null, episodes)
        compare(row(list, e5).state, "unwatched")
        compare(menuTexts(row(list, e5)), ["About this episode", "Mark as watched", "Delete episode…"])
    }

    function test_an_episode_delete_with_no_answer_gives_up_and_can_be_closed() {
        var list = makeList()
        list.askLimit = 150
        list.deleteSheet.ask({ id: e5, label: "S2 · E5  Rain Week", canHide: true })
        var sheet = list.deleteSheet                     // built when it is first asked for
        compare(sheet.askLimit, 150)
        tryVerify(function() { return sheet.opened })
        settle()
        mouseClick(sheetPart(sheet, "deleteEpisodeDelete"))
        verify(sheet.busy)
        tryVerify(function() { return !sheet.busy })
        compare(sheetPart(sheet, "deleteEpisodeProblem").text, "No answer came. Check whether it was deleted before you try again.")
        verify(sheetPart(sheet, "deleteEpisodeCancel").enabled)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !sheet.visible })
        compare(apiClient.sent("deleteEpisode"), 1)
    }

    function test_undo_after_the_row_has_gone_runs_in_the_lists_own_request() {
        var season = openSeason()
        var list = makeList(season)
        mouseClick(findChild(row(list, e5), "episodeMark"))
        apiClient.markAnswered(e5, "episode", "watched", { watched: true, resume_seconds: 0 })
        var undo = lastToast().options
        compare(undo.action, "Undo")
        season.seasonId = season3
        apiClient.episodesArrive(season3, seasonThree())
        verify(list.rowItem(e5) === null)

        undo.onAction()
        compare(marks().length, 2)
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [e5, "episode", "unwatched"])
        verify(apiClient.ticketOf("updateMediaItemWatchState") !== 0)
        compare(list.undoBusyId, e5)
        undo.onAction()                                   // a second press while it runs: nothing
        compare(marks().length, 2)

        apiClient.answer("Connection refused", apiClient.ticketOf("updateMediaItemWatchState"))
        compare(list.undoBusyId, "")
        var failed = lastToast()
        compare(failed.text, "Could not undo that.")
        compare(failed.detail, "The server did not answer.")
        compare(failed.options.tone, "bad")
        compare(failed.options.action, "Try again")      // no further Undo

        failed.options.onAction()
        compare(marks().length, 3)
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [e5, "episode", "unwatched"])
        apiClient.markAnswered(e5, "episode", "unwatched", { watched: false, resume_seconds: 0 })
        compare(lastToast().text, "Marked as not watched")
        compare(lastToast().detail, "S2 · E5  Rain Week")   // the row has gone; the name is kept
        verify(lastToast().options === undefined)

        // no answer at all: given up after the limit and said the same way
        settle()
        mouseClick(findChild(row(list, "s3-e2"), "episodeMark"))
        apiClient.markAnswered("s3-e2", "episode", "watched", { watched: true, resume_seconds: 0 })
        list.askLimit = 100
        lastToast().options.onAction()
        verify(row(list, "s3-e2").markBusy)
        tryVerify(function() { return list.undoBusyId === "" })
        compare(lastToast().text, "Could not undo that.")
        compare(lastToast().detail, "No answer came. Check whether it happened before you try again.")
        compare(lastToast().options.action, "Try again")
    }

    function test_try_again_after_a_failed_undo_keeps_the_words_about_the_place() {
        var list = makeList()
        var item = row(list, e4)
        mouseClick(findChild(item, "episodeMark"))
        apiClient.markAnswered(e4, "episode", "watched", { watched: true, resume_seconds: 0 })
        lastToast().options.onAction()
        verify(item.markBusy)
        apiClient.answer("Connection refused", apiClient.ticketOf("updateMediaItemWatchState"))
        verify(!item.markBusy)
        compare(item.state, "watched")
        compare(lastToast().text, "Could not undo that.")
        lastToast().options.onAction()
        apiClient.markAnswered(e4, "episode", "unwatched", { watched: false, resume_seconds: 0 })
        compare(item.state, "unwatched")
        compare(lastToast().text, "Marked as not watched")
        compare(lastToast().detail, "The place you had reached could not be put back.")
        verify(lastToast().options === undefined)
        compare(marks().length, 3)
    }

    QtObject { id: guard; property Item item: null }
    function test_undo_after_the_list_is_gone_does_nothing_and_says_nothing() {
        var season = openSeason()
        var list = listComponent.createObject(host, { season: season })
        verify(list !== null)
        guard.item = list
        waitForRendering(list)
        mouseClick(findChild(list.rowItem(e5), "episodeMark"))
        apiClient.markAnswered(e5, "episode", "watched", { watched: true, resume_seconds: 0 })
        var undo = lastToast().options
        compare(undo.action, "Undo")
        list.destroy()
        tryVerify(function() { return guard.item === null })
        var before = fakePage.toasts.length
        undo.onAction()
        compare(marks().length, 1)
        compare(fakePage.toasts.length, before)
    }

    // ---- the files ----

    function test_files_are_open_for_a_film_and_play_one_file() {
        var title = openFilm()
        var files = make(filesComponent, { title: title })
        verify(files.visible)
        verify(files.open)
        compare(findChild(files, "filesTitle").text, "Files")
        compare(findChild(files, "filesCount").text, "1")
        var lines = named(files, "fileRow")
        compare(lines.length, 1)
        var line = lines[0]
        verify(shown(files, "filesGroup"))
        compare(findChild(line, "fileName").text, "Quiet Orbit (2022).mkv")
        compare(findChild(line, "fileWords").text, title.files.get(0).words)
        compare(findChild(line, "filePath").text, "/srv/elixir/media/Movies/Quiet Orbit (2022)/Quiet Orbit (2022).mkv")
        compare(findChild(line, "filePath").elide, Text.ElideMiddle)
        verify(!findChild(line, "fileFixMatch").visible)
        var play = findChild(line, "filePlay")
        compare(play.text, "Play this file")
        settle()
        mouseClick(play)
        compare(apiClient.sent("startPlayback"), 1)
        compare(apiClient.last("startPlayback").args, [filmId, "file-1"])
        verify(apiClient.ticketOf("startPlayback") !== 0)
        verify(play.busy)
        mouseClick(play)
        compare(apiClient.sent("startPlayback"), 1)
        apiClient.playStarts()
        verify(!play.busy)

        mouseClick(play)
        apiClient.answer("Connection refused", apiClient.ticketOf("startPlayback"))
        compare(findChild(line, "fileProblem").text, "Could not start playing. The server did not answer.")
        verify(shown(line, "fileProblem"))
        settle()
        mouseClick(findChild(line, "fileTryAgain"))
        compare(apiClient.sent("startPlayback"), 3)
        apiClient.playStarts()

        // A file the server no longer finds on its disk cannot be played, as on the classic page before it.
        var lostFile = title.files.get(0)
        lostFile.gone = true
        title.files.upsert(lostFile)
        tryVerify(function() { return !play.enabled })
        settle()
        mouseClick(play)
        compare(apiClient.sent("startPlayback"), 3)
    }

    function test_files_are_folded_for_a_series_and_fix_match_shows_where_a_review_waits() {
        var title = openSeries([{ id: "review-1", media_file_id: "file-12", status: "pending" }])
        var files = make(filesComponent, { title: title })
        verify(files.visible)
        verify(!files.open)
        verify(!findChild(files, "filesGroup").visible)
        compare(findChild(files, "filesCount").text, "2")
        var header = findChild(files, "filesHeader")
        mouseClick(header)
        verify(files.open)
        verify(findChild(files, "filesGroup").visible)
        settle()

        var lines = named(files, "fileRow")
        compare(lines.length, 2)
        verify(!findChild(lines[0], "fileFixMatch").visible)
        var fix = findChild(lines[1], "fileFixMatch")
        verify(shown(lines[1], fix))
        compare(fix.text, "Fix match…")
        watch(files, "fixMatchWanted")
        mouseClick(fix)
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], "file-12")
        compare(apiClient.sent("startPlayback"), 0)

        mouseClick(header)
        verify(!files.open)
        header.forceActiveFocus()
        keyClick(Qt.Key_Space)
        verify(files.open)

        // no files: nothing at all
        apiClient.mediaDetailsReceived(Object.assign(seriesDetails(), { files: [] }))
        verify(!files.visible)
        compare(files.implicitHeight, 0)
    }
}
