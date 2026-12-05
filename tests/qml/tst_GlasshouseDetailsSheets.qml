import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import Elixir 1.0
import Elixir.Testing 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/details" as Details
import "support" as Support

// The sheets "Get episodes" and "Fix match…" driven inside the real Details page, on a client
// that ends tickets as the real one does (a turn after the answer) and hands out what the real
// one hands out (DetailsFindClient, which is FindClient): which sheet each press opens and with
// what; what can download asked for and answered in the server's shape; an episode asked for,
// its row marked, and the page's notice only when the press worked (a failure, or an answer
// that refused every episode, is said by the sheet alone); a title used, said and the title
// asked for again; an entry found gone, and the files looked at again so "Fix match…" leaves
// that file; and the sheet's count of files following the page.
TestCase {
    id: testCase
    name: "GlasshouseDetailsSheets"
    when: windowShown
    // The tests' own picture: a file of the tests, so that no test leans on the app's resources.
    readonly property string standInPicture: Qt.resolvedUrl("support/stand-in-picture.svg")

    LibraryModel { id: libraryModel }
    Support.DetailsFindClient { id: apiClient }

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
    }
    Component {
        id: stackComponent
        StackView { property var frame: standInFrame; anchors.fill: parent }
    }
    Component { id: baseComponent; Item { objectName: "basePage" } }
    Component { id: pageComponent; Details.DetailsPage { } }
    Component {
        id: progressStandIn
        Item { objectName: "progressStandIn"; property StackView stackView: null; property string focusIntentId: ""; property bool justAsked: false }
    }

    readonly property string filmId: "040a5795-39c6-5bc3-8455-aa598cb0421a"
    readonly property string seriesId: "fb864c18-73c3-5388-b8ad-a7b93696924f"
    readonly property string entryId: "97ce1e80-137a-5170-b8c1-02cbe2f35f01"
    readonly property string e4: "8552f2dc-cdb3-570f-98f4-f0848d682dd4"
    readonly property string e5: "934ff20f-9e69-58ac-9ae4-0dcd08158bc0"
    readonly property string e7: "4fcf02e3-a897-5c0d-9653-6b503dc82e92"
    readonly property string e8: "61d0384e-d76c-5417-913a-bd14e7323129"
    readonly property string e9: "7a1c0a9e-5f0b-4b8e-9d55-2f4c3c1d0e19"

    // ---- the server's shapes ----

    function file(id, name) {
        return { id: id, path: "/srv/media/Movies/Quiet Orbit (2022)/" + name, container: "mkv",
                 video_codec: "h264", audio_codec: "eac3", tracks: [] }
    }
    function filmDetails(files) {
        return {
            id: filmId, title: "Quiet Orbit", type: "movie", year: 2022, runtime_seconds: 7080,
            description: "A lone engineer keeps a station turning.", genres: ["Drama", "Science fiction"],
            poster_url: "", banner_url: null, backdrop_url: standInPicture,
            lifecycle: { trackedByManager: false, canStopTracking: false, blockedEpisodeCount: 0, canRestoreBlockedEpisodes: false },
            files: files || [file("file-1", "Quiet Orbit (2022).mkv")]
        }
    }
    function seriesDetails() {
        return {
            id: seriesId, title: "Paper Lanterns", type: "series", year: 2021, runtime_seconds: null,
            description: "Three siblings inherit a failing lantern workshop.", genres: ["Drama", "Family"],
            poster_url: "", banner_url: null, backdrop_url: standInPicture,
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
    // GET /api/v1/find/preferences, in the server's shape (the client normalises it).
    function prefs() {
        return {
            preferences: { tvDefaultSourceProviderId: "p1", animeDefaultSourceProviderId: "p9" },
            tvSourceCandidates: [{ providerId: "p1", label: "Torrentio" }],
            animeSourceCandidates: [{ providerId: "p9", label: "Nyaa" }]
        }
    }
    // POST /api/v1/find/acquisition's answer (AcquisitionIntentCreation::from_detail,
    // subscriptions.rs): one target of the record per key, in the given state.
    function addRecord(key, state, reason) {
        var blocked = state === "blocked"
        var target = { targetId: "t-" + key, subscriptionId: "sub-5", targetKey: key, mediaType: "series", title: key,
                       seasonNumber: 3, episodeNumber: 6, state: state, stateReason: reason === undefined ? null : reason }
        return {
            created: true, existing: false, expandedTargetCount: 1,
            targetCounts: { pending: blocked ? 0 : 1, searching: 0, submitted: 0, blocked: blocked ? 1 : 0, imported: 0, excluded: 0, total: 1 },
            blockers: blocked ? [{ targetId: target.targetId, targetKey: key, title: key, reason: reason || "Acquisition target is blocked." }] : [],
            detail: { subscription: { subscriptionId: "sub-5", title: "Paper Lanterns", mediaType: "series",
                                      requestMode: "one_shot", requestScope: "episode" },
                      targets: [target] }
        }
    }
    // The review list's entry for the film's file, and the entry itself, as the sample server
    // gives them.
    function queueEntry() {
        return { id: entryId, media_file_id: "file-1", status: "pending", confidence: 0.58,
                 path: "/srv/media/Movies/Quiet Orbit (2022)/Quiet Orbit (2022).mkv" }
    }
    function noIds() {
        return { imdb: null, tvdbSeries: null, tvdbMovie: null, anilist: null, anidb: null, mal: null, kitsu: null, tmdb: null }
    }
    function hypothesis(index, title, year, ids, score) {
        return {
            hintIndex: 0, candidateIndex: index,
            candidate: { provider: "cinemeta", kind: "movie", ids: Object.assign(noIds(), ids), title: title,
                         altTitles: [], year: year, score: score },
            score: score
        }
    }
    function reviewDetail() {
        return {
            id: entryId, media_file_id: "file-1", status: "pending", confidence: 0.58,
            candidates: { hypotheses: [
                hypothesis(0, "Quiet Orbit", 2022, { imdb: "tt9900100", tmdb: "900100" }, 0.58),
                hypothesis(1, "Quiet Orbit Redux", 2023, { imdb: "tt9800500", tmdb: "910500" }, 0.52)
            ] },
            file: { id: "file-1", path: "/srv/media/Movies/Quiet Orbit (2022)/Quiet Orbit (2022).mkv",
                    scan_state: "ok", size_bytes: 21474836480 },
            current_match: { id: filmId, kind: "movie", title: "Quiet Orbit", year: 2022 }
        }
    }

    // ---- making and finding things ----

    function init() {
        apiClient.startOver()
        apiClient.authToken = "token"
        libraryModel.setItems([])
        standInFrame.toasts = []
        standInFrame.episodeNames.forget()
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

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
        verify(apiClient.detailsArrive(filmDetails()) !== 0)
        apiClient.turn()                                     // the details' ticket ends: the rest is asked for
        verify(apiClient.watchStateArrives({ ok: true, action: "get",
                                             playback_state: { resume_seconds: 0, duration_seconds: 7080, watched: false } }) !== 0)
        verify(apiClient.queueArrives(reviews || []) !== 0)
        apiClient.turn()
        verify(page.title.loaded)
        waitForRendering(page)
        return page
    }
    function openSeries() {
        libraryModel.setItems([seriesRow()])
        var page = makePage({ mediaId: seriesId })
        verify(apiClient.detailsArrive(seriesDetails()) !== 0)
        apiClient.turn()
        verify(apiClient.seasonsArrive(seasons()) !== 0)
        verify(apiClient.queueArrives([]) !== 0)
        apiClient.turn()
        compare(page.seasonId, "season-2")
        verify(apiClient.episodesArrive(seasonTwo(), "season-2") !== 0)
        apiClient.turn()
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
    // The sheet "Get episodes" open on Season 3's missing episode, what can download answered.
    function getOpenOnSeasonThree() {
        var page = openSeries()
        find(page, "seasonBar").picked("season-3")
        verify(apiClient.episodesArrive(seasonThree(), "season-3") !== 0)
        apiClient.turn()
        verify(page.season.showsChosen)
        waitForRendering(page)
        press(page, find(row(page, "s3-e6"), "episodeAction"))
        var dialog = page.findDialog
        verify(dialog !== null)
        tryVerify(function() { return dialog.opened })
        verify(apiClient.preferencesArrive(prefs()) !== 0)
        var confirm = find(dialog.contentItem, "getConfirm")
        tryVerify(function() { return confirm.enabled })
        waitForRendering(dialog.contentItem)
        return { page: page, dialog: dialog, confirm: confirm }
    }

    // ---- the sheet "Get episodes" ----

    function test_08_get_opens_the_get_episodes_sheet_for_that_episode() {
        var page = openSeries()
        verify(page.findDialog === null)               // made only when first needed
        press(page, find(row(page, e7), "episodeAction"))
        var dialog = page.findDialog
        verify(dialog !== null)
        compare(dialog.objectName, "getEpisodesSheet")
        tryCompare(dialog, "visible", true)
        compare(dialog.store.scope, "episode")
        compare(dialog.store.openEpisodeId, e7)
        verify(dialog.active)                          // the page's own in-sight flag
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        compare(dialog.mediaId, seriesId)
        compare(dialog.kind, "series")
        compare(String(dialog.details.id), seriesId)
        compare(dialog.seasons.length, 3)
        compare(dialog.seasonId, "season-2")
        compare(dialog.seasonNumber, 2)
        compare(dialog.episodes.length, 9)
        verify(dialog.parent === page.sheetParent)
        dialog.close()
        tryCompare(dialog, "visible", false)
        // What it says when its press worked, and the season asked for again.
        apiClient.forget()
        dialog.finished(true, "Looking for this episode.")
        compare(standInFrame.lastToast().text, "Looking for this episode.")
        compare(apiClient.sent("fetchEpisodes"), 1)
        compare(apiClient.last("fetchEpisodes").args, ["season-2"])
        verify(apiClient.episodesArrive(seasonTwo(), "season-2") !== 0)
        apiClient.turn()
    }

    // A press that failed is said by the sheet alone; the season is asked for
    // again all the same, so the next list takes "Searching…" off the rows.
    function test_08b_a_failure_is_said_by_the_sheet_alone_and_the_season_is_asked_again() {
        var page = openSeries()
        press(page, find(row(page, e7), "episodeAction"))
        var dialog = page.findDialog
        tryCompare(dialog, "visible", true)
        apiClient.forget()
        var before = standInFrame.toasts.length
        dialog.finished(false, "Could not ask for them. The server did not answer.")
        compare(standInFrame.toasts.length, before, "no notice of a failure behind the sheet")
        compare(apiClient.sent("fetchEpisodes"), 1)
        compare(apiClient.last("fetchEpisodes").args, ["season-2"])
    }

    function test_08c_a_press_that_failed_leaves_the_words_to_the_open_sheet() {
        var made = getOpenOnSeasonThree()
        apiClient.forget()
        mouseClick(made.confirm)
        verify(apiClient.last("addMediaToAcquisition") !== null, "nothing was sent")
        verify(apiClient.addFails("The server did not answer.", undefined, { status: 0 }) !== 0)
        apiClient.turn()
        tryVerify(function() { return made.dialog.failText !== "" })
        verify(made.dialog.opened)
        compare(standInFrame.toasts.length, 0, "the sheet says it; no notice behind it")
        tryVerify(function() { return apiClient.sent("fetchEpisodes") === 1 })
        compare(apiClient.last("fetchEpisodes").args, ["season-3"])
        made.dialog.close()
        tryCompare(made.dialog, "visible", false)
    }

    function test_08d_an_answer_that_refused_every_episode_is_said_by_the_sheet_alone() {
        var made = getOpenOnSeasonThree()
        apiClient.forget()
        mouseClick(made.confirm)
        verify(apiClient.last("addMediaToAcquisition") !== null, "nothing was sent")
        verify(apiClient.addAnswers(addRecord("S03E06", "blocked", "The show has no air dates yet.")) !== 0)
        apiClient.turn()
        tryVerify(function() { return made.dialog.failText !== "" })
        verify(made.dialog.failText.indexOf("The show has no air dates yet") >= 0, made.dialog.failText)
        verify(made.dialog.opened)
        wait(30)
        compare(standInFrame.toasts.length, 0, "the sheet says it; no notice behind it")
        made.dialog.close()
        tryCompare(made.dialog, "visible", false)
    }

    function test_09_get_missing_episodes_opens_the_get_episodes_sheet_for_the_season() {
        var page = openSeries()
        verify(page.findDialog === null)
        var button = find(page, "headerGetMissing")
        verify(button.visible)
        mouseClick(button)
        var dialog = page.findDialog
        verify(dialog !== null)
        tryCompare(dialog, "visible", true)
        compare(dialog.store.scope, "season")
        compare(dialog.seasonId, "season-2")
        dialog.close()
        tryCompare(dialog, "visible", false)
    }

    function test_24_get_is_given_the_season_its_rows_belong_to_and_marks_them_searching() {
        var page = openSeries()
        // Another season on its way: the rows shown are still Season 2's, so nothing opens.
        find(page, "seasonBar").picked("season-3")
        verify(!page.season.showsChosen)
        mouseClick(find(page, "headerGetMissing"))
        press(page, find(row(page, e7), "episodeAction"))
        verify(page.findDialog === null)
        // It failed to load: still nothing.
        verify(apiClient.episodesFail("Connection refused", "season-3") !== 0)
        apiClient.turn()
        verify(page.season.failed)
        press(page, find(row(page, e7), "episodeAction"))
        verify(page.findDialog === null)
        // Season 3 comes: its own Get opens the sheet for Season 3, with its rows.
        page.season.refresh()
        verify(apiClient.episodesArrive(seasonThree(), "season-3") !== 0)
        apiClient.turn()
        verify(page.season.showsChosen)
        waitForRendering(page)
        press(page, find(row(page, "s3-e6"), "episodeAction"))
        var dialog = page.findDialog
        verify(dialog !== null)
        tryVerify(function() { return dialog.opened })
        compare(dialog.seasonId, "season-3")
        compare(dialog.seasonNumber, 3)
        compare(dialog.episodes.length, 6)
        compare(String(dialog.episodes[5].id), "s3-e6")
        compare(dialog.store.openEpisodeId, "s3-e6")
        // What can download is asked for when it opens; the button waits for it.
        var confirm = find(dialog.contentItem, "getConfirm")
        verify(!confirm.enabled)
        verify(apiClient.preferencesArrive(prefs()) !== 0)
        tryVerify(function() { return confirm.enabled })
        waitForRendering(dialog.contentItem)
        apiClient.forget()
        mouseClick(confirm)
        var call = apiClient.last("addMediaToAcquisition")
        verify(call !== null, "nothing was sent")
        compare(apiClient.lastRequest("addToAcquisition").body.sourceProviderId, "p1")
        var options = call.args[2]
        compare(options.requestScope, "episode")
        // The key goes once, in `targets`: the server refuses a request that repeats it.
        compare(options.targets.length, 1)
        compare(options.targets[0].targetKey, "S03E06")
        compare(options.targets[0].seasonNumber, 3)
        compare(options.target.targetKey, undefined)
        compare(options.target.metadata.libraryEpisodeId, "s3-e6")
        verify(options.idempotencyKey.indexOf(":episode:season-3:") > 0, options.idempotencyKey)
        // The row asked for says so at once, with no button.
        var asked = row(page, "s3-e6")
        compare(asked.trailingWords, "Searching…")
        compare(asked.action, "")
        verify(dialog.opened)                                // held open while its press is out
        // The answer: said once the ticket ends, and the season asked for again.
        verify(apiClient.addAnswers(addRecord("S03E06", "pending")) !== 0)
        compare(standInFrame.toasts.length, 0, "nothing is said before the client's turn")
        apiClient.turn()
        tryVerify(function() { return standInFrame.lastToast() !== null })
        compare(standInFrame.lastToast().text, "Looking for this episode.")
        compare(standInFrame.lastToast().options.tone, undefined)
        tryVerify(function() { return apiClient.sent("fetchEpisodes") === 1 })
        compare(apiClient.last("fetchEpisodes").args, ["season-3"])
        tryVerify(function() { return !dialog.visible })
    }

    // Season 3 as a list from the server gives it, the missing episode in the given state.
    function seasonThreeWith(state, action, extra) {
        var out = seasonThree()
        out[5] = episode("s3-e6", 6, "Third 6", Object.assign({ season_number: 3 }, missing(state, action, extra)))
        return out
    }
    // The sheet open on Season 3's missing episode, its press answered: it worked.
    function getAnsweredOnSeasonThree() {
        var made = getOpenOnSeasonThree()
        apiClient.forget()
        mouseClick(made.confirm)
        verify(apiClient.last("addMediaToAcquisition") !== null, "nothing was sent")
        verify(apiClient.addAnswers(addRecord("S03E06", "pending")) !== 0)
        apiClient.turn()
        tryVerify(function() { return !made.dialog.visible })
        tryVerify(function() { return apiClient.sent("fetchEpisodes") === 1 })
        return made
    }
    function openForSeasonAndWait(made) {
        made.page.findMissing()
        tryVerify(function() { return made.dialog.opened })
        verify(apiClient.preferencesArrive(prefs()) !== 0)
        tryCompare(made.dialog, "ready", true)
    }
    function closeAndWait(dialog) {
        dialog.close()
        tryCompare(dialog, "visible", false)
    }

    // An episode just asked for comes back into the sheet at the second list from the
    // server after the answer, and only a list from the server counts: opening the sheet again
    // hands in the list the page holds, which is no new word on it.
    function test_25_only_lists_from_the_server_count_towards_offering_an_episode_again() {
        var made = getAnsweredOnSeasonThree()
        // The first list after the answer was read before the search was set up.
        verify(apiClient.episodesArrive(seasonThree(), "season-3") !== 0)
        apiClient.turn()
        openForSeasonAndWait(made)
        compare(made.dialog.store.gettableCount, 0, "asked for, so not offered yet")
        closeAndWait(made.dialog)
        openForSeasonAndWait(made)
        compare(made.dialog.store.gettableCount, 0, "an opening is not a list from the server")
        closeAndWait(made.dialog)
        // The second list from the server still has it missing: the search ended at once.
        made.page.season.refresh()
        verify(apiClient.episodesArrive(seasonThree(), "season-3") !== 0)
        apiClient.turn()
        openForSeasonAndWait(made)
        compare(made.dialog.store.gettableCount, 1, "offered again at the second list")
        closeAndWait(made.dialog)
    }

    // A press still out when the page moved on is said by the page when it fails, as
    // the sheet that would have said it is closed.
    function test_26_a_press_that_fails_after_the_sheet_was_closed_is_said_by_the_page() {
        var made = getOpenOnSeasonThree()
        apiClient.forget()
        mouseClick(made.confirm)
        verify(apiClient.last("addMediaToAcquisition") !== null, "nothing was sent")
        made.page.mediaId = filmId                           // the person went on to another title
        tryVerify(function() { return !made.dialog.visible })
        compare(standInFrame.toasts.length, 0)
        verify(apiClient.addFails("The server did not answer.", undefined, { status: 0 }) !== 0)
        apiClient.turn()
        tryVerify(function() { return standInFrame.lastToast() !== null }, 2000, "the failure is said somewhere")
        var said = standInFrame.lastToast().text
        verify(said.indexOf("Could not ask for them.") === 0 && said.indexOf("The server did not answer") > 0, said)
        compare(standInFrame.lastToast().detail, "Paper Lanterns")
        compare(standInFrame.lastToast().options.tone, "bad")
        compare(standInFrame.toasts.length, 1)
    }

    // Known: "See progress" on an episode asked for in this page's life, that the page's own
    // list does not show as looked for yet, tells Downloads it was just asked for: its list may
    // not hold it yet. Once the list shows it looked for, or after a sign-out, it is not.
    function test_27_see_progress_on_an_episode_just_asked_for_says_so_to_downloads() {
        var made = getAnsweredOnSeasonThree()
        var page = made.page
        page.progressPage = progressStandIn
        var stack = page.stackView
        verify(apiClient.episodesArrive(seasonThreeWith("queued", "view_progress", { subscription_id: "sub-5" }), "season-3") !== 0)
        apiClient.turn()
        waitForRendering(page)
        compare(row(page, "s3-e6").action, "progress")
        press(page, find(row(page, "s3-e6"), "episodeAction"))
        tryCompare(stack, "busy", false)
        compare(stack.currentItem.objectName, "progressStandIn")
        compare(stack.currentItem.focusIntentId, "sub-5")
        compare(stack.currentItem.justAsked, true)
        stack.pop(StackView.Immediate)
        waitForRendering(page)
        // The list now shows it being looked for: Downloads holds it.
        page.season.refresh()
        verify(apiClient.episodesArrive(seasonThreeWith("searching", "view_progress", { subscription_id: "sub-5" }), "season-3") !== 0)
        apiClient.turn()
        waitForRendering(page)
        press(page, find(row(page, "s3-e6"), "episodeAction"))
        tryCompare(stack, "busy", false)
        compare(stack.currentItem.objectName, "progressStandIn")
        compare(stack.currentItem.justAsked, false)
        stack.pop(StackView.Immediate)
        waitForRendering(page)
        // Nothing of it outlives a sign-out.
        apiClient.forget()
        apiClient.authToken = ""
        apiClient.authToken = "token"
        tryVerify(function() { return apiClient.sent("fetchEpisodes") >= 1 })
        verify(apiClient.episodesArrive(seasonThreeWith("queued", "view_progress", { subscription_id: "sub-5" }), "season-3") !== 0)
        apiClient.turn()
        waitForRendering(page)
        press(page, find(row(page, "s3-e6"), "episodeAction"))
        tryCompare(stack, "busy", false)
        compare(stack.currentItem.objectName, "progressStandIn")
        compare(stack.currentItem.justAsked, false)
    }

    // ---- the sheet "Fix match…" ----

    function test_10_fix_match_opens_its_sheet_and_a_title_used_says_so_and_reloads() {
        var page = openFilm([queueEntry()])
        verify(page.fixDialog === null)
        apiClient.forget()
        press(page, find(page, "fileFixMatch"))
        var dialog = page.fixDialog
        verify(dialog !== null)
        compare(dialog.objectName, "fixMatchSheet")
        tryCompare(dialog, "visible", true)
        verify(dialog.parent === page.sheetParent)
        compare(apiClient.last("fetchReviewQueueDetail").args, [entryId])
        compare(dialog.mediaId, filmId)
        compare(dialog.kind, "movie")
        compare(dialog.mediaTitle, "Quiet Orbit")
        compare(dialog.year, 2022)
        compare(dialog.fileCount, 1)
        verify(dialog.active)
        verify(apiClient.detailArrives(reviewDetail()) !== 0)
        apiClient.turn()
        tryVerify(function() { return dialog.ready })
        dialog.store.choose(dialog.store.rows.get(1).key)
        var use = find(dialog.contentItem, "fixUse")
        verify(use !== null)
        tryVerify(function() { return use.enabled })
        apiClient.forget()
        tryVerify(function() { return dialog.opened })
        mouseClick(use)
        compare(apiClient.sent("applyReviewMatch"), 1)
        verify(apiClient.matchApplied() !== 0)
        apiClient.turn()
        tryVerify(function() { return standInFrame.lastToast() !== null })
        compare(standInFrame.lastToast().text, "Quiet Orbit is now taken to be Quiet Orbit Redux.")
        tryVerify(function() { return apiClient.sent("fetchReviewQueue") === 1 })
        compare(apiClient.sent("fetchMediaDetails"), 1)
        compare(apiClient.sent("fetchMediaItemWatchState"), 1)
        tryCompare(dialog, "visible", false)
    }

    // The server no longer waits for a choice on the file: the page looks at the title's
    // files again, and "Fix match…" leaves that file.
    function test_10b_an_entry_found_gone_takes_fix_match_off_its_file() {
        var page = openFilm([queueEntry()])
        var button = find(page, "fileFixMatch")
        verify(button.visible)
        press(page, button)
        var dialog = page.fixDialog
        tryCompare(dialog, "visible", true)
        apiClient.forget()
        verify(apiClient.detailFails("review entry not found", undefined, { status: 404, code: "not_found" }) !== 0)
        apiClient.turn()
        tryCompare(dialog, "stage", "gone")
        tryVerify(function() { return apiClient.sent("fetchReviewQueue") === 1 }, 2000, "the files are looked at again")
        compare(apiClient.last("fetchReviewQueue").args, ["pending", 200, 0])
        verify(apiClient.queueArrives([]) !== 0)
        apiClient.turn()
        tryVerify(function() {
            var still = find(page, "fileFixMatch")
            return still === null || !still.visible
        })
        wait(30)
        compare(apiClient.sent("fetchReviewQueue"), 1, "asked once")
    }

    // The sheet's count of files follows the page.
    function test_10c_the_sheet_s_count_of_files_follows_the_page() {
        var page = openFilm([queueEntry()])
        press(page, find(page, "fileFixMatch"))
        var dialog = page.fixDialog
        tryCompare(dialog, "visible", true)
        compare(dialog.fileCount, 1)
        page.title.refreshDetails()
        verify(apiClient.detailsArrive(filmDetails([file("file-1", "Quiet Orbit (2022).mkv"),
                                                    file("file-2", "Quiet Orbit (2022) Extras.mkv")])) !== 0)
        apiClient.turn()
        tryCompare(page.title, "fileCount", 2)
        compare(dialog.fileCount, 2)
        compare(dialog.store.fileCount, 2)
    }
}
