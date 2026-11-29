import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import Elixir 1.0
import Elixir.Testing 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/details" as Details
import "support" as Support

// The whole Details page of the Glasshouse look, on the real stores and parts, a stand-in client,
// the real library model and a stand-in frame: what it asks for when a film or a series opens and
// in which order, how it fits the frame, the season chosen and kept, nothing asked while hidden
// and everything asked again when shown, the big button's episode, a row's mark, the pages a row
// opens, deleting the title, another title on the same page, a page with no frame; the seasons'
// notice and an empty season list, a season that leaves the list, the title asked for again
// after an episode's file changed, the page's own toast taken down when the page goes; and where
// the app opens it. The sheets "Get episodes" and "Fix match…" inside the page are tested in
// tst_GlasshouseDetailsSheets.qml, on a client as unkind as the real one.
TestCase {
    id: testCase
    name: "GlasshouseDetails"
    when: windowShown

    LibraryModel { id: libraryModel }
    Support.DetailsClient {
        id: apiClient
        // What Home needs besides, for the test of what Home opens.
        signal scanCompleted()
        function runScan(forceMetadata) { note("runScan", [forceMetadata]) }
    }

    Window {
        id: testWindow
        width: 1280; height: 900
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // What a page reads of the frame: its toasts and its keeper of episode names.
    QtObject {
        id: standInFrame
        property var toasts: []
        property Item episodeNames: Glasshouse.EpisodeNames {}
        function toast(text, detail, options) {
            toasts = toasts.concat([{ text: text, detail: detail, options: options || ({}) }])
        }
        function openLibraryList(name) {}
        function lastToast() { return toasts.length > 0 ? toasts[toasts.length - 1] : null }
        // What the player's title is made from: the note each start leaves.
        property var notes: []
        // And how many starts had gone when each note was left.
        property var sentAtNote: []
        function notePlaying(note) {
            sentAtNote = sentAtNote.concat([apiClient.sent("startEpisodePlayback") + apiClient.sent("startPlayback")])
            notes = notes.concat([JSON.parse(JSON.stringify(note))])
        }
        function lastNote() { return notes.length > 0 ? notes[notes.length - 1] : null }
    }
    Component {
        id: stackComponent
        StackView { property var frame: standInFrame; anchors.fill: parent }
    }
    Component { id: baseComponent; Item { objectName: "basePage" } }
    Component { id: pageComponent; Details.DetailsPage { } }
    // A frame with the real toast host, for the toast the page takes down when it goes.
    Component {
        id: toastFrameComponent
        Item {
            anchors.fill: parent
            readonly property alias toastHost: toastHost
            property Item episodeNames: Glasshouse.EpisodeNames {}
            function toast(text, detail, options) { toastHost.show(text, detail, options) }
            property alias stack: framedStack
            StackView { id: framedStack; property Item frame: parent; anchors.fill: parent }
            Glasshouse.ToastHost { id: toastHost; z: 5 }
        }
    }
    Component { id: homeComponent; Glasshouse.HomePage { } }
    Component { id: destinationComponent; Glasshouse.DestinationStack { anchors.fill: parent } }
    Component {
        id: readerComponent
        Item {
            property StackView stackView: null
            readonly property var detailsPage: stackView ? stackView.detailsPage : undefined
            // What a classic page such as AcquisitionView opens for a title: the stack's details
            // page when it has one, else the classic page beside it.
            readonly property var opens: stackView.detailsPage !== undefined
                                         ? stackView.detailsPage : Qt.resolvedUrl("../../src/qml/views/DetailsView.qml")
        }
    }
    // Stand-ins for the pages a row opens.
    Component {
        id: reviewStandIn
        Item { objectName: "reviewStandIn"; property StackView stackView: null; property string releaseId: ""; property string subscriptionId: "" }
    }
    Component {
        id: progressStandIn
        Item { objectName: "progressStandIn"; property StackView stackView: null; property string focusIntentId: ""; property bool justAsked: true }
    }

    readonly property string filmId: "040a5795-39c6-5bc3-8455-aa598cb0421a"
    readonly property string seriesId: "fb864c18-73c3-5388-b8ad-a7b93696924f"
    readonly property string e4: "8552f2dc-cdb3-570f-98f4-f0848d682dd4"
    readonly property string e5: "934ff20f-9e69-58ac-9ae4-0dcd08158bc0"
    readonly property string e7: "4fcf02e3-a897-5c0d-9653-6b503dc82e92"
    readonly property string e8: "61d0384e-d76c-5417-913a-bd14e7323129"
    readonly property string e9: "7a1c0a9e-5f0b-4b8e-9d55-2f4c3c1d0e19"

    // ---- the server's shapes ----

    function filmDetails() {
        return {
            id: filmId, title: "Quiet Orbit", type: "movie", year: 2022, runtime_seconds: 7080,
            description: "A lone engineer keeps a station turning.", genres: ["Drama", "Science fiction"],
            poster_url: "", banner_url: null, backdrop_url: "qrc:/icons/play.svg",
            lifecycle: { trackedByManager: false, canStopTracking: false, blockedEpisodeCount: 0, canRestoreBlockedEpisodes: false },
            files: [{ id: "file-1", path: "/srv/media/Movies/Quiet Orbit (2022)/Quiet Orbit (2022).mkv",
                      container: "mkv", video_codec: "h264", audio_codec: "eac3", tracks: [] }]
        }
    }
    function seriesDetails() {
        return {
            id: seriesId, title: "Paper Lanterns", type: "series", year: 2021, runtime_seconds: null,
            description: "Three siblings inherit a failing lantern workshop.", genres: ["Drama", "Family"],
            poster_url: "", banner_url: null, backdrop_url: "qrc:/icons/play.svg",
            lifecycle: { trackedByManager: false, canStopTracking: false, blockedEpisodeCount: 0, canRestoreBlockedEpisodes: false },
            files: []
        }
    }
    function seasons() {
        return [
            { id: "season-1", season_number: 1, title: "Season 1", episode_count: 8, has_files: true },
            { id: "season-2", season_number: 2, title: "Season 2", episode_count: 9, has_files: true },
            { id: "season-3", season_number: 3, title: "Season 3", episode_count: 6, has_files: true }
        ]
    }
    function episode(id, number, title, change) {
        return Object.assign({
            id: id, season_number: 2, episode_number: number, absolute_episode_number: null,
            title: title, runtime_seconds: 2940, description: "", thumbnail_url: null, has_file: true,
            lifecycle: { blockedInElixir: false, canDeleteLocally: true, canBlockInElixir: true, canRestore: false },
            acquisition: { state: "available", action: "play" }
        }, change || ({}))
    }
    function missing(state, action, extra) {
        return {
            has_file: false,
            lifecycle: { blockedInElixir: false, canDeleteLocally: false, canBlockInElixir: false, canRestore: false },
            acquisition: Object.assign({ state: state, action: action }, extra || ({}))
        }
    }
    function seasonTwo() {
        var watched = { resume_seconds: 0, duration_seconds: 2940, watched: true }
        return [
            episode("ep-1", 1, "Homecoming", { playback_state: watched }),
            episode("ep-2", 2, "Paper and Wire", { playback_state: watched }),
            episode("ep-3", 3, "The Ledger", { playback_state: watched }),
            episode(e4, 4, "The Night Market", { playback_state: { resume_seconds: 1209, duration_seconds: 2880, watched: false } }),
            episode(e5, 5, "Rain Week"),
            episode("ep-6", 6, "A Borrowed Flame"),
            episode(e7, 7, "What the River Took", missing("missing", "get_episode")),
            episode(e8, 8, "Festival", missing("review_needed", "review", { release_id: "rel-9", subscription_id: "sub-3" })),
            episode(e9, 9, "Lanterns Out", missing("downloading", "view_progress", { subscription_id: "sub-4" }))
        ]
    }
    // Six episodes, the last of them not in the library.
    function seasonThree() {
        var out = []
        for (var i = 1; i <= 5; ++i) {
            out.push(episode("s3-e" + i, i, "Third " + i, { season_number: 3 }))
        }
        out.push(episode("s3-e6", 6, "Third 6", Object.assign({ season_number: 3 }, missing("missing", "get_episode"))))
        return out
    }
    // The series' library row names the episode it stopped in, and its season, by id.
    function seriesRow() {
        return { id: seriesId, type: "series", title: "Paper Lanterns", year: 2021, updated_at: "2026-11-20 20:00:00",
                 runtime_seconds: 0, description: "", genres: ["Drama"], progress: 0, poster_url: "", backdrop_url: "",
                 playback_state: { item_type: "episode", item_id: e4, season_id: "season-2",
                                   resume_seconds: 1209, duration_seconds: 2880, watched: false, last_played_at: "2026-11-20 21:00:00" } }
    }

    // ---- making and finding things ----

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        libraryModel.setItems([])
        standInFrame.toasts = []
        standInFrame.notes = []
        standInFrame.sentAtNote = []
        standInFrame.episodeNames.forget()
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function names(list) { return list.map(function(call) { return call.name }) }
    function callsOf(name) { return apiClient.calls.filter(function(call) { return call.name === name }) }

    // A page on a stack in the stand-in frame, over a page it can go back to.
    function makePage(properties) {
        var stack = createTemporaryObject(stackComponent, host)
        verify(stack !== null)
        stack.push(baseComponent, {}, StackView.Immediate)
        var page = stack.push(pageComponent, Object.assign({ stackView: stack }, properties || ({})), StackView.Immediate)
        verify(page !== null)
        return page
    }
    function openFilm(reviews) {
        var page = makePage({ mediaId: filmId })
        apiClient.detailsArrive(filmDetails())
        apiClient.watchStateArrives(filmId, "movie", { resume_seconds: 0, duration_seconds: 7080, watched: false })
        apiClient.reviewsArrive(reviews || [])
        verify(page.title.loaded)
        waitForRendering(page)
        return page
    }
    function openSeries() {
        libraryModel.setItems([seriesRow()])
        var page = makePage({ mediaId: seriesId })
        apiClient.detailsArrive(seriesDetails())
        apiClient.seasonsArrive(seriesId, seasons())
        apiClient.reviewsArrive([])
        apiClient.episodesArrive("season-2", seasonTwo())
        verify(page.season.loaded)
        waitForRendering(page)
        return page
    }

    function findAll(item, name, out) {
        var found = out || []
        if (!item) return found
        if (item.objectName === name) found.push(item)
        for (var i = 0; i < item.children.length; ++i) findAll(item.children[i], name, found)
        return found
    }
    function find(item, name) {
        var all = findAll(item, name)
        return all.length > 0 ? all[0] : null
    }
    // A part built only when its state shows it: not there, or there and hidden.
    function hiddenOrNotBuilt(item, name) {
        var found = find(item, name)
        return found === null || !found.visible
    }
    function rows(page) { return findAll(page, "episodeRow") }
    function row(page, id) {
        var all = rows(page)
        for (var i = 0; i < all.length; ++i) {
            if (all[i].episodeId === id) return all[i]
        }
        return null
    }
    // Scrolls the page until the item is in the window.
    function reveal(page, item) {
        var flick = find(page, "detailsScroller")
        var top = item.mapToItem(flick.contentItem, 0, 0).y
        if (top + item.height > flick.contentY + flick.height - 20 || top < flick.contentY) {
            flick.contentY = Math.max(0, top - 120)
        }
        waitForRendering(page)
    }
    function press(page, item) {
        reveal(page, item)
        mouseClick(item)
    }
    function playWords(page) { return find(page, "headerPlay").text }

    // ---- opening ----

    function test_01_film_asks_for_its_details_then_its_state_and_reviews() {
        var page = makePage({ mediaId: filmId })
        compare(names(apiClient.calls), ["fetchMediaDetails"])
        compare(apiClient.calls[0].args, [filmId])
        apiClient.detailsArrive(filmDetails())
        compare(names(apiClient.calls), ["fetchMediaDetails", "fetchMediaItemWatchState", "fetchReviewQueue"])
        compare(apiClient.last("fetchMediaItemWatchState").args, ["movie", filmId])
        apiClient.watchStateArrives(filmId, "movie", { resume_seconds: 0, duration_seconds: 7080, watched: false })
        apiClient.reviewsArrive([])
        waitForRendering(page)
        wait(30)
        compare(names(apiClient.calls), ["fetchMediaDetails", "fetchMediaItemWatchState", "fetchReviewQueue"])
        compare(find(page, "headerTitle").text, "Quiet Orbit")
        compare(playWords(page), "Play")
        verify(hiddenOrNotBuilt(page, "seasonBar"))
        verify(hiddenOrNotBuilt(page, "episodeList"))
        compare(findAll(page, "fileRow").length, 1)
    }

    function test_02_series_asks_for_the_season_of_the_episode_in_progress() {
        libraryModel.setItems([seriesRow()])
        var page = makePage({ mediaId: seriesId })
        apiClient.detailsArrive(seriesDetails())
        compare(names(apiClient.calls), ["fetchMediaDetails", "fetchSeasons", "fetchReviewQueue"])
        apiClient.seasonsArrive(seriesId, seasons())
        apiClient.reviewsArrive([])
        compare(names(apiClient.calls), ["fetchMediaDetails", "fetchSeasons", "fetchReviewQueue", "fetchEpisodes"])
        compare(apiClient.last("fetchEpisodes").args, ["season-2"])
        compare(page.seasonId, "season-2")
        compare(playWords(page), "Resume")              // the numbers are not known yet
        apiClient.episodesArrive("season-2", seasonTwo())
        waitForRendering(page)
        wait(30)
        compare(rows(page).length, 9)
        compare(find(page, "seasonCount").text, "3 of 9 watched")
        // The season shown names the episode: the keeper is not asked.
        compare(playWords(page), "Resume S2 · E4")
        compare(apiClient.sent("fetchEpisodeNames"), 0)
        compare(names(apiClient.calls), ["fetchMediaDetails", "fetchSeasons", "fetchReviewQueue", "fetchEpisodes"])
    }

    function test_03_page_fits_the_frame() {
        var page = openSeries()
        compare(page.objectName, "detailsView")
        compare(page.seeThrough, true)
        compare(page.backdropSource, "qrc:/icons/play.svg")
        compare(page.toolbarTint, 0.22)
        verify(page.frame === standInFrame)
        compare(page.backdropShift, 0)
        var flick = find(page, "detailsScroller")
        flick.contentY = 60
        compare(page.backdropShift, 60)
        // The header starts as in the approved picture, at the content margin.
        var poster = find(page, "headerPoster")
        compare(poster.mapToItem(flick.contentItem, 0, 0).x, 32)
        compare(poster.mapToItem(flick.contentItem, 0, 0).y, 24)
    }

    // ---- the season chosen ----

    function test_04_a_pick_asks_keeps_the_rows_until_it_comes_and_holds_across_a_refresh() {
        var page = openSeries()
        var before = rows(page)
        apiClient.forget()
        find(page, "seasonBar").picked("season-3")
        compare(page.seasonId, "season-3")
        compare(names(apiClient.calls), ["fetchEpisodes"])
        compare(apiClient.last("fetchEpisodes").args, ["season-3"])
        waitForRendering(page)
        var during = rows(page)
        compare(during.length, 9)
        verify(during[0] === before[0])
        verify(during[0].dimmed)
        apiClient.episodesArrive("season-3", seasonThree())
        waitForRendering(page)
        compare(rows(page).length, 6)
        // Hidden and shown again: the title and the picked season are asked for again, and the
        // page's own request for the seasons, once answered, does not move the pick.
        var stack = page.stackView
        apiClient.forget()
        stack.push(baseComponent, {}, StackView.Immediate)
        stack.pop(StackView.Immediate)
        tryVerify(function() { return apiClient.sent("fetchMediaDetails") === 1 })
        compare(apiClient.sent("fetchEpisodes"), 1)
        compare(apiClient.last("fetchEpisodes").args, ["season-3"])
        compare(apiClient.sent("fetchSeasons"), 1)
        apiClient.detailsArrive(seriesDetails())
        verify(apiClient.seasonsArrive(seriesId, seasons()) !== 0)
        apiClient.episodesArrive("season-3", seasonThree())
        wait(30)
        compare(page.seasonId, "season-3")
        compare(apiClient.sent("fetchEpisodes"), 1)
    }

    // ---- hidden and shown again ----

    function test_05_hidden_asks_nothing_and_shown_again_asks_again() {
        var page = openSeries()
        var before = rows(page)
        var stack = page.stackView
        stack.push(baseComponent, {}, StackView.Immediate)
        verify(!page.visible)
        wait(30)
        apiClient.forget()
        apiClient.mediaAcquisitionChanged()
        wait(50)
        compare(apiClient.calls.length, 0)
        stack.pop(StackView.Immediate)
        verify(page.visible)
        tryVerify(function() { return apiClient.sent("fetchMediaDetails") === 1 })
        compare(apiClient.sent("fetchEpisodes"), 1)
        compare(apiClient.last("fetchEpisodes").args, ["season-2"])
        compare(apiClient.sent("fetchLibrary"), 1)
        // The seasons and the pending reviews are shown too, so they are asked for again.
        compare(apiClient.sent("fetchSeasons"), 1)
        compare(apiClient.last("fetchSeasons").args, [seriesId])
        compare(apiClient.sent("fetchReviewQueue"), 1)
        apiClient.detailsArrive(seriesDetails())
        apiClient.episodesArrive("season-2", seasonTwo())
        wait(30)
        compare(apiClient.sent("fetchEpisodes"), 1)        // asked once, not twice
        var after = rows(page)
        compare(after.length, 9)
        for (var i = 0; i < after.length; ++i) {
            verify(after[i] === before[i])
        }
    }

    // ---- the big button ----

    function test_06_big_button_keeps_the_episode_when_another_season_is_picked() {
        var page = openSeries()
        compare(playWords(page), "Resume S2 · E4")
        apiClient.forget()
        find(page, "seasonBar").picked("season-3")
        compare(playWords(page), "Resume S2 · E4")
        apiClient.episodesArrive("season-3", seasonThree())
        waitForRendering(page)
        wait(30)
        // Season 2 is no longer shown, but the page has kept what it learned: no keeper asked.
        compare(playWords(page), "Resume S2 · E4")
        compare(apiClient.sent("fetchEpisodeNames"), 0)
        // It plays that episode by name.
        mouseClick(find(page, "headerPlay"))
        compare(apiClient.last("startEpisodePlayback").args, [seriesId, e4])
    }

    function test_06b_big_button_asks_the_keeper_when_its_own_season_failed_to_load() {
        libraryModel.setItems([seriesRow()])
        var page = makePage({ mediaId: seriesId })
        apiClient.detailsArrive(seriesDetails())
        apiClient.seasonsArrive(seriesId, seasons())
        apiClient.reviewsArrive([])
        compare(page.seasonId, "season-2")
        wait(30)
        compare(apiClient.sent("fetchEpisodeNames"), 0)  // its own list will name it
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchEpisodes"))
        verify(page.season.failed)
        tryVerify(function() { return apiClient.sent("fetchEpisodeNames") === 1 })
        compare(apiClient.last("fetchEpisodeNames").args, ["season-2"])
        compare(playWords(page), "Resume")
        apiClient.episodeNamesReceived("season-2", [{ id: e4, season: 2, episode: 4, absolute: 0, title: "The Night Market" }])
        apiClient.answer(undefined, apiClient.ticketOf("fetchEpisodeNames"))
        compare(playWords(page), "Resume S2 · E4")
        verify(standInFrame.episodeNames.known(e4))
        wait(30)
        compare(apiClient.sent("fetchEpisodeNames"), 1)
    }

    // ---- what a start tells the frame, for the player's title ----

    function test_08_a_films_play_and_play_this_file_leave_their_note() {
        var page = openFilm()
        press(page, find(page, "headerPlay"))
        compare(apiClient.last("startPlayback").args, [filmId, ""])
        compare(standInFrame.notes.length, 1)
        var note = standInFrame.lastNote()
        compare(note.mediaId, filmId)
        compare(note.title, "Quiet Orbit")
        compare(note.year, 2022)
        compare(note.kind, "movie")
        compare(note.art, page.title.backdropUrl)
        verify(note.art !== "")
        compare(note.episodeId, "")
        compare(note.line, "")
        compare(Object.keys(note.lines).length, 0)
        apiClient.playStarts()

        var play = find(find(page, "fileRow"), "filePlay")
        press(page, play)
        compare(apiClient.last("startPlayback").args, [filmId, "file-1"])
        compare(standInFrame.notes.length, 2)
        note = standInFrame.lastNote()
        compare(note.mediaId, filmId)
        compare(note.title, "Quiet Orbit")
        compare(note.episodeId, "")
        compare(note.line, "")
    }

    function test_09_a_series_big_button_and_an_episodes_play_leave_their_words() {
        var page = openSeries()
        press(page, find(page, "headerPlay"))
        compare(apiClient.last("startEpisodePlayback").args, [seriesId, e4])
        var note = standInFrame.lastNote()
        compare(note.mediaId, seriesId)
        compare(note.title, "Paper Lanterns")
        compare(note.year, 2021)
        compare(note.kind, "series")
        compare(note.art, page.title.backdropUrl)
        compare(note.episodeId, e4)
        compare(note.line, "S2 · E4 · The Night Market")
        // every episode the page has loaded, for when the server chooses
        compare(Object.keys(note.lines).length, 9)
        compare(note.lines[e5], "S2 · E5 · Rain Week")
        compare(note.lines["ep-1"], "S2 · E1 · Homecoming")
        apiClient.playStarts()

        var item = row(page, e5)
        reveal(page, item)
        mouseMove(item, item.width / 2, item.height / 2)
        var play = find(item, "episodePlay")
        tryVerify(function() { return play.visible })
        press(page, play)
        compare(apiClient.last("startEpisodePlayback").args, [seriesId, e5])
        note = standInFrame.lastNote()
        compare(standInFrame.notes.length, 2)
        compare(note.mediaId, seriesId)
        compare(note.title, "Paper Lanterns")
        compare(note.episodeId, e5)
        compare(note.line, "S2 · E5 · Rain Week")
        compare(note.lines[e4], "S2 · E4 · The Night Market")
    }

    function test_10_the_big_button_names_an_episode_of_a_season_not_shown_by_the_keeper() {
        var page = openSeries()
        find(page, "seasonBar").picked("season-3")
        apiClient.episodesArrive("season-3", seasonThree())
        waitForRendering(page)
        standInFrame.episodeNames.names[e4] = { season: 2, episode: 4, absolute: 0, title: "The Night Market" }
        press(page, find(page, "headerPlay"))
        compare(apiClient.last("startEpisodePlayback").args, [seriesId, e4])
        var note = standInFrame.lastNote()
        compare(note.episodeId, e4)
        compare(note.line, "S2 · E4 · The Night Market")
        compare(note.lines["s3-e1"], "S3 · E1 · Third 1")
        compare(note.lines[e4], "S2 · E4 · The Night Market")
    }

    // The press of Play goes through the stores' own senders: the page only gives them its hook.
    function test_10b_the_page_gives_the_stores_its_hook_and_leaves_one_note_before_each_start() {
        var page = openSeries()
        verify(typeof page.title.beforePlay === "function")
        verify(typeof page.season.beforePlay === "function")
        page.title.play()
        page.season.playEpisode(e5)
        compare(standInFrame.sentAtNote, [0, 1])
        compare(standInFrame.notes[0].episodeId, e4)
        compare(standInFrame.notes[1].episodeId, e5)
        compare(names(callsOf("startEpisodePlayback")), ["startEpisodePlayback", "startEpisodePlayback"])
        compare(apiClient.last("startEpisodePlayback").args, [seriesId, e5])
    }

    // The words of a long season are written in one pass at the press, not one search each.
    function test_10c_a_long_season_s_words_are_written_in_one_pass() {
        libraryModel.setItems([seriesRow()])
        var page = makePage({ mediaId: seriesId })
        apiClient.detailsArrive(seriesDetails())
        apiClient.seasonsArrive(seriesId, seasons())
        apiClient.reviewsArrive([])
        var many = seasonTwo()
        for (var i = 10; i <= 3000; ++i) {
            many.push(episode("long-" + i, i, "Episode " + i, {
                description: "An overview of some length that a server sends for each episode, to be a little like the real thing in size."
            }))
        }
        apiClient.episodesArrive("season-2", many)
        verify(page.season.loaded)
        var started = Date.now()
        page.notePlaying(e4)
        var spent = Date.now() - started
        var note = standInFrame.lastNote()
        compare(Object.keys(note.lines).length, 3000)
        compare(note.lines["long-3000"], "S2 · E3000 · Episode 3000")
        compare(note.line, "S2 · E4 · The Night Market")
        // A search per episode took well over half a second here; one pass takes a tenth of it.
        verify(spent < 250, "the note took " + spent + " ms")
    }

    // ---- a row ----

    function test_07_a_mark_changes_its_row_from_the_answer_and_asks_only_for_the_library() {
        var page = openSeries()
        var target = row(page, e5)
        compare(target.state, "unwatched")
        apiClient.forget()
        press(page, find(target, "episodeMark"))
        compare(names(apiClient.calls), ["updateMediaItemWatchState"])
        compare(apiClient.last("updateMediaItemWatchState").args, [e5, "episode", "watched", 2940])
        compare(target.state, "unwatched")             // nothing changes on the press
        verify(target.markBusy)
        apiClient.markAnswered(e5, "episode", "watched", { watched: true, resume_seconds: 0 })
        compare(target.state, "watched")
        verify(row(page, e5) === target)
        tryVerify(function() { return apiClient.sent("fetchLibrary") === 1 })
        wait(30)
        compare(names(apiClient.calls), ["updateMediaItemWatchState", "fetchLibrary"])
        compare(standInFrame.lastToast().text, "Marked as watched")
        compare(standInFrame.lastToast().detail, "S2 · E5  Rain Week")
        compare(find(page, "seasonCount").text, "4 of 9 watched")
    }

    // ---- the pages a row opens ----

    function test_11_review_and_see_progress_open_the_new_pages() {
        var page = makePage({ mediaId: seriesId, reviewPage: reviewStandIn, progressPage: progressStandIn })
        libraryModel.setItems([seriesRow()])
        apiClient.detailsArrive(seriesDetails())
        apiClient.seasonsArrive(seriesId, seasons())
        apiClient.reviewsArrive([])
        apiClient.episodesArrive("season-2", seasonTwo())
        waitForRendering(page)
        var stack = page.stackView
        apiClient.forget()
        press(page, find(row(page, e8), "episodeAction"))
        tryCompare(stack, "busy", false)
        compare(stack.currentItem.objectName, "reviewStandIn")
        compare(stack.currentItem.releaseId, "rel-9")
        compare(stack.currentItem.subscriptionId, "sub-3")
        verify(stack.currentItem.stackView === stack)
        compare(names(apiClient.calls), [])             // the page asks when it is shown, not this one
        stack.pop(StackView.Immediate)
        verify(page.visible)
        waitForRendering(page)
        apiClient.forget()
        press(page, find(row(page, e9), "episodeAction"))
        tryCompare(stack, "busy", false)
        compare(stack.currentItem.objectName, "progressStandIn")
        compare(stack.currentItem.focusIntentId, "sub-4")
        compare(stack.currentItem.justAsked, false, "nothing was asked for here")
        verify(stack.currentItem.stackView === stack)
        compare(names(apiClient.calls), [])
    }

    function test_12_the_pages_are_the_new_ones() {
        var page = makePage({ mediaId: "" })
        verify(String(page.reviewPage).endsWith("/glasshouse/downloads/ReviewPage.qml"))
        verify(String(page.progressPage).endsWith("/glasshouse/downloads/DownloadsPage.qml"))
    }

    // ---- deleting the title ----

    function test_13_deleting_the_title_goes_back_and_says_so() {
        var page = openFilm()
        var stack = page.stackView
        compare(stack.depth, 2)
        find(page, "detailsHeader").deleted("Quiet Orbit was deleted.")
        tryCompare(stack, "depth", 1)
        compare(stack.currentItem.objectName, "basePage")
        compare(standInFrame.lastToast().text, "Quiet Orbit was deleted.")
    }

    // ---- another title ----

    function test_14_a_different_title_starts_again_from_nothing() {
        var page = openFilm()
        apiClient.forget()
        libraryModel.setItems([seriesRow()])
        page.mediaId = seriesId
        verify(!page.title.loaded)
        compare(page.title.title, "Paper Lanterns")    // from its library row alone
        compare(page.seasonId, "")
        tryVerify(function() { return apiClient.sent("fetchMediaDetails") === 1 })
        compare(apiClient.last("fetchMediaDetails").args, [seriesId])
        apiClient.detailsArrive(seriesDetails())
        apiClient.seasonsArrive(seriesId, seasons())
        apiClient.reviewsArrive([])
        compare(page.seasonId, "season-2")
        compare(apiClient.last("fetchEpisodes").args, ["season-2"])
        apiClient.episodesArrive("season-2", seasonTwo())
        waitForRendering(page)
        compare(find(page, "headerTitle").text, "Paper Lanterns")
        compare(rows(page).length, 9)
        compare(findAll(page, "fileRow").length, 0)
    }

    // ---- no frame ----

    function test_15_with_no_frame_and_no_stack_the_page_works_and_says_nothing() {
        var page = createTemporaryObject(pageComponent, host, { mediaId: filmId, width: 1280, height: 900 })
        verify(page !== null)
        verify(page.frame === null)
        verify(page.names !== null)                    // a keeper of its own
        apiClient.detailsArrive(filmDetails())
        apiClient.watchStateArrives(filmId, "movie", { resume_seconds: 0, duration_seconds: 7080, watched: false })
        apiClient.reviewsArrive([])
        waitForRendering(page)
        var mark = find(page, "headerMark")
        verify(mark.visible)
        mouseClick(mark)
        apiClient.markAnswered(filmId, "movie", "watched", { watched: true, resume_seconds: 0 })
        verify(page.title.watched)
        compare(standInFrame.toasts.length, 0)
        find(page, "detailsHeader").deleted("Quiet Orbit was deleted.")
        compare(standInFrame.toasts.length, 0)
        // A start with no frame tells nobody, and nothing warns.
        mouseClick(find(page, "headerPlay"))
        compare(apiClient.last("startPlayback").args, [filmId, ""])
        compare(standInFrame.notes.length, 0)
    }

    // ---- where the app opens it ----

    function test_16_home_opens_the_new_page() {
        var stack = createTemporaryObject(stackComponent, host)
        var home = stack.push(homeComponent, { stackView: stack }, StackView.Immediate)
        verify(home !== null)
        verify(String(home.detailsPage).endsWith("/glasshouse/details/DetailsPage.qml"))
        home.openDetails(filmId)
        tryCompare(stack, "busy", false)
        compare(stack.depth, 2)
        compare(stack.currentItem.objectName, "detailsView")
        compare(stack.currentItem.mediaId, filmId)
        verify(stack.currentItem.stackView === stack)
        compare(stack.currentItem.seeThrough, true)
        compare(apiClient.last("fetchMediaDetails").args, [filmId])
    }

    // AcquisitionView opens a title on its own stack, so on the new look's stacks it opens this
    // page, and on the classic frame's plain stack still the classic one.
    function test_17_a_page_in_a_destination_stack_opens_the_new_page() {
        var stack = createTemporaryObject(destinationComponent, host, { destination: "movies" })
        verify(stack !== null)
        var reader = stack.push(readerComponent, { stackView: stack }, StackView.Immediate)
        verify(reader !== null)
        verify(String(reader.detailsPage).endsWith("/glasshouse/details/DetailsPage.qml"))
        verify(String(reader.opens).endsWith("/glasshouse/details/DetailsPage.qml"))
        var page = stack.push(reader.opens, { stackView: stack, mediaId: filmId }, StackView.Immediate)
        verify(page !== null)
        compare(page.objectName, "detailsView")
        compare(page.mediaId, filmId)
        compare(apiClient.last("fetchMediaDetails").args, [filmId])
    }

    function test_17b_a_page_on_a_plain_stack_opens_the_classic_page() {
        var stack = createTemporaryObject(stackComponent, host)
        verify(stack !== null)
        var reader = stack.push(readerComponent, { stackView: stack }, StackView.Immediate)
        verify(reader !== null)
        verify(reader.detailsPage === undefined)
        verify(String(reader.opens).endsWith("/src/qml/views/DetailsView.qml"))
    }

    // ---- the seasons ----

    function test_18_the_seasons_notice_says_why_and_asks_for_the_seasons_alone() {
        libraryModel.setItems([seriesRow()])
        var page = makePage({ mediaId: seriesId })
        apiClient.detailsArrive(seriesDetails())
        apiClient.reviewsArrive([])
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchSeasons"))
        waitForRendering(page)
        var notice = find(page, "seasonsNotice")
        verify(notice.visible)
        compare(notice.detail, "Connection refused")
        var words = find(notice, "loadNoticeFailed").text
        verify(words.indexOf("Could not load the seasons. ") === 0, words)
        verify(words.length > "Could not load the seasons. ".length)
        // With no seasons the keeper is asked for the big button's numbers; that is not the notice's.
        tryVerify(function() { return apiClient.sent("fetchEpisodeNames") === 1 })
        apiClient.forget()
        press(page, find(notice, "loadNoticeAgain"))
        compare(names(apiClient.calls), ["fetchSeasons"])
        compare(apiClient.last("fetchSeasons").args, [seriesId])
        apiClient.seasonsArrive(seriesId, seasons())
        compare(page.seasonId, "season-2")
        tryCompare(notice, "visible", false)
    }

    function test_19_a_series_with_no_seasons_says_so() {
        var page = makePage({ mediaId: seriesId })
        apiClient.detailsArrive(seriesDetails())
        apiClient.reviewsArrive([])
        var line = find(page, "noSeasons")
        verify(!line.visible)
        apiClient.seasonsArrive(seriesId, [])
        waitForRendering(page)
        verify(line.visible)
        compare(line.text, "No seasons yet.")
        verify(hiddenOrNotBuilt(page, "seasonBar"))
        verify(hiddenOrNotBuilt(page, "episodeList"))
        verify(!find(page, "seasonsNotice").visible)
    }

    function test_20_a_season_that_leaves_the_list_gives_way_to_the_first() {
        var page = openSeries()
        find(page, "seasonBar").picked("season-3")
        apiClient.episodesArrive("season-3", seasonThree())
        compare(page.seasonId, "season-3")
        // A later list without it: the page falls back to the store's first choice.
        apiClient.seasonsReceived(seriesId, [seasons()[0], seasons()[1]])
        tryCompare(page, "seasonId", "season-2")
        compare(page.seasonTitle, "Season 2")
        // And with no seasons left, to none.
        apiClient.seasonsReceived(seriesId, [])
        tryCompare(page, "seasonId", "")
        verify(find(page, "noSeasons").visible)
    }

    // ---- the title asked for again ----

    function test_21_a_deleted_hidden_or_allowed_episode_asks_for_the_title_again() {
        var page = openSeries()
        apiClient.forget()
        apiClient.episodeDeleted(e5, { blockedInElixir: false })
        compare(apiClient.sent("fetchMediaDetails"), 1)
        compare(apiClient.last("fetchMediaDetails").args, [seriesId])
        compare(apiClient.sent("fetchEpisodes"), 1)
        apiClient.detailsArrive(seriesDetails())
        apiClient.episodesArrive("season-2", seasonTwo())
        apiClient.forget()
        apiClient.episodeRestored(e5, {})
        compare(apiClient.sent("fetchMediaDetails"), 1)
        compare(apiClient.sent("fetchEpisodes"), 1)
        // Another title's episode changes nothing here.
        apiClient.detailsArrive(seriesDetails())
        apiClient.episodesArrive("season-2", seasonTwo())
        apiClient.forget()
        apiClient.episodeDeleted("someone-else", {})
        wait(30)
        compare(apiClient.calls.length, 0)
    }

    // ---- the page's own toast ----

    function framedSeries() {
        libraryModel.setItems([seriesRow()])
        var frame = createTemporaryObject(toastFrameComponent, host)
        verify(frame !== null)
        frame.stack.push(baseComponent, {}, StackView.Immediate)
        var page = frame.stack.push(pageComponent, { stackView: frame.stack, mediaId: seriesId }, StackView.Immediate)
        verify(page !== null)
        verify(page.frame === frame)
        apiClient.detailsArrive(seriesDetails())
        apiClient.seasonsArrive(seriesId, seasons())
        apiClient.reviewsArrive([])
        apiClient.episodesArrive("season-2", seasonTwo())
        waitForRendering(page)
        return { frame: frame, page: page }
    }
    function markFive(page) {
        press(page, find(row(page, e5), "episodeMark"))
        apiClient.markAnswered(e5, "episode", "watched", { watched: true, resume_seconds: 0 })
    }

    function test_22_leaving_the_page_takes_its_undo_toast_down() {
        var made = framedSeries()
        var host = made.frame.toastHost
        markFive(made.page)
        tryCompare(host, "showing", true)
        compare(host.text, "Marked as watched")
        // Only hidden: the toast stays, and its Undo still works.
        made.frame.stack.push(baseComponent, {}, StackView.Immediate)
        wait(30)
        verify(host.showing)
        made.frame.stack.pop(StackView.Immediate)
        verify(host.showing)
        // Gone: nothing is left to press.
        made.frame.stack.pop(StackView.Immediate)
        tryCompare(host, "showing", false)
    }

    function test_23_leaving_the_page_leaves_another_toast_alone() {
        var made = framedSeries()
        var host = made.frame.toastHost
        markFive(made.page)
        tryCompare(host, "showing", true)
        made.frame.toast("Signed out on this computer", "", ({}))
        made.frame.stack.pop(StackView.Immediate)
        tryVerify(function() { return made.frame.stack.depth === 1 })
        wait(50)
        verify(host.showing)
        compare(host.text, "Signed out on this computer")
    }

    // ---- what the page builds only when it is needed ----

    // A film's page builds no season bar, no episodes and no questions; a series' builds the bar
    // and the episodes once it has a season to show, and keeps them.
    function test_30_a_film_builds_no_series_parts_and_a_series_builds_them_once() {
        var film = openFilm()
        compare(find(film, "seasonBar"), null)
        compare(find(film, "episodeList"), null)
        verify(findChild(film, "seasonQuestion") === null)
        verify(findChild(film, "deleteTitleSheet") === null)
        compare(find(find(film, "detailsHeader"), "loadNoticeAgain"), null)

        var page = openSeries()
        var bar = find(page, "seasonBar")
        var list = find(page, "episodeList")
        verify(bar !== null && bar.visible)
        verify(list !== null && list.visible)
        compare(rows(page).length, 9)
        // The same parts after another season is picked and comes.
        bar.picked("season-3")
        apiClient.episodesArrive("season-3", seasonThree())
        waitForRendering(page)
        verify(find(page, "seasonBar") === bar)
        verify(find(page, "episodeList") === list)
        compare(rows(page).length, 6)
    }

    // The seasons' notice builds its spinner and its failure's line only when it shows them,
    // and shown it looks and works as before.
    function test_31_the_seasons_notice_builds_its_parts_when_shown() {
        var page = makePage({ mediaId: seriesId })
        apiClient.detailsArrive(seriesDetails())
        apiClient.reviewsArrive([])
        var notice = find(page, "seasonsNotice")
        verify(notice.loading)
        verify(!notice.visible)                              // not before its delay
        compare(find(notice, "loadNoticeSpinner"), null)
        compare(find(notice, "loadNoticeFailed"), null)
        compare(find(notice, "loadNoticeAgain"), null)
        tryCompare(notice, "visible", true)
        var spinner = find(notice, "loadNoticeSpinner")
        verify(spinner !== null && spinner.visible)
        verify(find(notice, "loadNoticeLoading").visible)
        compare(find(notice, "loadNoticeLoading").text, "Loading the seasons…")
        compare(find(notice, "loadNoticeAgain"), null)

        apiClient.answer("Connection refused", apiClient.ticketOf("fetchSeasons"))
        waitForRendering(page)
        verify(notice.visible)
        verify(!find(notice, "loadNoticeLoading").visible)
        compare(find(notice, "loadNoticeFailed").text, "Could not load the seasons. The server did not answer.")
        var again = find(notice, "loadNoticeAgain")
        verify(again !== null && again.visible)
        compare(again.text, "Try again")
        apiClient.forget()
        press(page, again)
        compare(names(apiClient.calls), ["fetchSeasons"])
        verify(find(notice, "loadNoticeAgain").busy)
        apiClient.seasonsArrive(seriesId, seasons())
        tryCompare(notice, "visible", false)
        compare(find(notice, "loadNoticeAgain"), null)
    }

    // The season bar and the episodes are built once and kept: a moment with no season (the
    // series stops wanting the list) takes down neither, nor a row's request or an open sheet.
    function test_32_the_episodes_keep_their_requests_and_sheet_through_a_moment_with_no_season() {
        failOnWarning(/./)                                   // no warning of any kind
        var page = openSeries()
        var bar = find(page, "seasonBar")
        var list = find(page, "episodeList")
        verify(bar !== null && list !== null)
        var busy = row(page, e5)
        busy.markPressed()                                   // a mark with no answer yet
        verify(busy.markBusy)
        list.deleteSheet.ask({ id: "ep-6", label: "S2 · E6  A Borrowed Flame", canHide: true })
        var sheet = list.deleteSheet
        compare(sheet.objectName, "deleteEpisodeSheet")
        tryVerify(function() { return sheet.opened })

        page.seasonId = ""                                   // the list is not wanted for a moment
        verify(!list.visible)
        verify(find(page, "episodeList") === list)
        verify(find(page, "seasonBar") === bar)
        verify(sheet.opened)
        verify(list.deleteSheet === sheet)
        verify(row(page, e5) === busy)
        verify(busy.markBusy)

        // The page then falls back to the season it would choose first, and the list is wanted again.
        tryCompare(page, "seasonId", "season-2")
        waitForRendering(page)
        verify(list.visible)
        verify(find(page, "episodeList") === list)
        verify(find(page, "seasonBar") === bar)
        verify(sheet.opened)
        verify(list.deleteSheet === sheet)
        verify(row(page, e5) === busy)
        verify(busy.markBusy)
        apiClient.markAnswered(e5, "episode", "watched", { watched: true, resume_seconds: 0 })
        verify(!busy.markBusy)
        compare(busy.state, "watched")                       // its answer still landed
        compare(standInFrame.lastToast().text, "Marked as watched")
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !sheet.visible })
        compare(apiClient.sent("deleteEpisode"), 0)
    }
}
