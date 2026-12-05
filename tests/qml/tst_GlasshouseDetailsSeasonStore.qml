import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse/details" as Details
import "support" as Support

// The store behind the episodes of the season the Details page shows, alone, on a stand-in
// client: every word of a row from the server's real shapes, the count and the strip, that a
// mark changes its one row from the server's answer, that a change of season keeps the rows
// until the new ones come, what it asks and when, and marking a whole season one by one.
TestCase {
    id: testCase
    name: "GlasshouseDetailsSeasonStore"
    when: windowShown

    Support.DetailsClient { id: apiClient }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component {
        id: storeComponent
        Details.SeasonStore { loadLimit: 50; markLimit: 50; downloadsGap: 200 }
    }

    SignalSpy { id: markedSpy; signalName: "marked" }
    SignalSpy { id: deletedSpy; signalName: "episodeDeleted" }
    SignalSpy { id: filesSpy; signalName: "changedFiles" }

    readonly property string seriesId: "fb864c18-73c3-5388-b8ad-a7b93696924f"
    readonly property string season2: "821e1d1c-ae6f-509d-94ca-b3b445009ce3"
    readonly property string season3: "a3b0f6a1-0f43-5f0e-9d2c-3c1f3c1e7a01"
    readonly property string e1: "db01b391-01c0-5034-b120-705e44852c2a"
    readonly property string e4: "8552f2dc-cdb3-570f-98f4-f0848d682dd4"
    readonly property string e5: "934ff20f-9e69-58ac-9ae4-0dcd08158bc0"
    readonly property string e6: "5c773d3e-b017-51b6-bb1a-5fe82721af83"
    readonly property string e7: "4fcf02e3-a897-5c0d-9653-6b503dc82e92"
    readonly property string e8: "61d0384e-d76c-5417-913a-bd14e7323129"

    // Shapes from the stand-in's sample library: Paper Lanterns, season 2.
    function episode(id, number, title, runtime, change) {
        return Object.assign({
            id: id, season_number: 2, episode_number: number, absolute_episode_number: null,
            title: title, runtime_seconds: runtime,
            description: "Paper Lanterns, season 2, episode " + number + ": " + title + ".",
            thumbnail_url: "/api/v1/artwork/4470e155-0d67-5f12-acaf-b36ba487729a",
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

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.mediaAcquisitionItems = []
        markedSpy.clear()
        deletedSpy.clear()
        filesSpy.clear()
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function makeStore(properties) {
        var store = createTemporaryObject(storeComponent, host, Object.assign({
            seriesId: testCase.seriesId, seasonId: testCase.season2, active: true
        }, properties || ({})))
        verify(store !== null)
        markedSpy.target = store
        deletedSpy.target = store
        filesSpy.target = store
        return store
    }
    // A store with season 2 in.
    function loadedStore(episodes) {
        var store = makeStore()
        compare(apiClient.last("fetchEpisodes").args[0], testCase.season2)
        apiClient.episodesArrive(testCase.season2, episodes === undefined ? seasonTwo() : episodes)
        verify(store.loaded)
        verify(!store.loading)
        return store
    }
    function rowOf(store, id) {
        var i = store.episodes.indexOfKey(id)
        verify(i >= 0, "no row " + id)
        return store.episodes.get(i)
    }
    // A press, as a part's Ask sends it: inside its own ticket.
    function press(send) {
        var ticket = apiClient.beginRequestTicket()
        send()
        apiClient.endRequestTicket(ticket)
        return ticket
    }
    function states(store) {
        return store.strip.map(function(one) { return one.state }).join(",")
    }

    // ---- the rows ----

    function test_every_word_of_a_row_from_real_shapes() {
        var store = loadedStore()
        compare(store.episodes.count, 8)

        var watched = rowOf(store, e1)
        compare(watched.number, 1)
        compare(watched.title, "Homecoming")
        compare(watched.label, "S2 · E1  Homecoming")
        compare(watched.state, "watched")
        compare(watched.trailingWords, "Watched")
        compare(watched.subWords, "48 min")
        compare(watched.percentWords, "")
        compare(watched.leftWords, "")
        compare(watched.progress, 0)
        compare(watched.tone, "quiet")
        compare(watched.action, "")
        compare(watched.actionWords, "")
        verify(watched.canPlay)
        verify(watched.canDelete)
        verify(watched.canHide)
        verify(!watched.hidden)
        verify(!watched.hasPlace)
        compare(watched.stillUrl, "http://192.168.1.20:44301/api/v1/artwork/4470e155-0d67-5f12-acaf-b36ba487729a?w=320&h=180")

        var partWay = rowOf(store, e4)
        compare(partWay.label, "S2 · E4  The Night Market")
        compare(partWay.state, "progress")
        fuzzyCompare(partWay.progress, 1209 / 2880, 0.0001)
        compare(partWay.percentWords, "42%")
        compare(partWay.leftWords, "28 min left")
        compare(partWay.trailingWords, "")
        compare(partWay.subWords, "48 min")
        verify(partWay.hasPlace)
        verify(partWay.canPlay)
        compare(partWay.action, "")

        var never = rowOf(store, e5)
        compare(never.state, "unwatched")
        compare(never.trailingWords, "49 min")
        compare(never.subWords, "49 min")
        compare(never.progress, 0)
        verify(!never.hasPlace)
        verify(never.canPlay)

        var missing = rowOf(store, e7)
        compare(missing.state, "missing")
        compare(missing.trailingWords, "Not in your library yet")
        compare(missing.tone, "quiet")
        compare(missing.action, "get")
        compare(missing.actionWords, "Get")
        verify(!missing.canPlay)
        verify(!missing.canDelete)
        verify(!missing.canHide)
        verify(!missing.hidden)

        var hidden = rowOf(store, e8)
        compare(hidden.state, "missing")
        compare(hidden.trailingWords, "Hidden")
        compare(hidden.action, "allow")
        compare(hidden.actionWords, "Allow again")
        verify(hidden.hidden)
        verify(!hidden.canPlay)
    }

    function test_the_count_and_the_strip() {
        var store = loadedStore()
        compare(store.watchedCount, 3)
        compare(store.episodeCount, 8)
        compare(store.countWords, "3 of 8 watched")
        compare(states(store), "watched,watched,watched,progress,unwatched,unwatched,missing,missing")
        fuzzyCompare(store.strip[3].progress, 1209 / 2880, 0.0001)
        compare(store.gettableCount, 1)
        verify(!store.allWatched)
    }

    function test_all_watched_leaves_out_what_is_not_in_the_library() {
        var list = seasonTwo()
        list[3].playback_state = watchedState(2880, 18)
        list[4].playback_state = watchedState(2940, 19)
        list[5].playback_state = watchedState(2820, 20)
        var store = loadedStore(list)
        verify(store.allWatched)
        compare(store.countWords, "6 of 8 watched")

        var empty = loadedStore([episode("x", 1, "Gone", 2880, missingWith("missing", "Missing", "", "get_episode"))])
        verify(!empty.allWatched)                         // nothing in the library: not "all watched"
    }

    function test_every_state_of_an_episode_not_in_the_library() {
        var cases = [
            ["queued", "view_progress", "Queued", "quiet", "progress", "See progress"],
            ["searching", "view_progress", "Searching…", "quiet", "progress", "See progress"],
            ["downloading", "view_progress", "Downloading…", "quiet", "progress", "See progress"],
            ["post_processing", "view_progress", "Almost ready…", "quiet", "progress", "See progress"],
            ["review_needed", "review", "Needs your review", "attention", "review", "Review"],
            ["no_results", "search_again", "No results", "quiet", "search-again", "Search again"],
            ["failed", "try_again", "Failed", "attention", "try-again", "Search again"],
            ["missing", "get_episode", "Not in your library yet", "quiet", "get", "Get"],
            // no action from the server: chosen from the state, as the classic page did
            ["failed", "", "Failed", "attention", "try-again", "Search again"],
            ["queued", "", "Queued", "quiet", "progress", "See progress"]
        ]
        var list = []
        for (var i = 0; i < cases.length; ++i) {
            list.push(episode("m" + i, i + 1, "Missing " + i, 2880, missingWith(cases[i][0], "Label", "Message.", cases[i][1])))
        }
        var store = loadedStore(list)
        for (var j = 0; j < cases.length; ++j) {
            var row = rowOf(store, "m" + j)
            compare(row.state, "missing", cases[j][0])
            compare(row.trailingWords, cases[j][2], cases[j][0])
            compare(row.tone, cases[j][3], cases[j][0])
            compare(row.action, cases[j][4], cases[j][0])
            compare(row.actionWords, cases[j][5], cases[j][0])
        }
        compare(store.gettableCount, 4)
    }

    function test_names_lengths_and_places_at_the_edges() {
        var list = [
            episode("special", 2, "Behind the Lanterns", 4000, { season_number: 0,
                playback_state: { resume_seconds: 100, duration_seconds: null, watched: false } }),
            episode("running", null, "Finale", 2880, { episode_number: null, absolute_episode_number: 25 }),
            episode("short", 3, "", 0, { playback_state: { resume_seconds: 20, duration_seconds: null, watched: false } }),
            episode("end", 4, "Nearly", 2880, { playback_state: { resume_seconds: 2850, duration_seconds: 2880, watched: false } })
        ]
        var store = loadedStore(list)
        var special = rowOf(store, "special")
        compare(special.label, "Special · E2  Behind the Lanterns")
        compare(special.state, "progress")
        compare(special.subWords, "1h 07m")
        compare(special.leftWords, "1h 05m left")           // the running time stands in for a missing duration
        compare(special.percentWords, "3%")
        compare(rowOf(store, "running").label, "E25  Finale")
        compare(rowOf(store, "running").number, 25)
        var brief = rowOf(store, "short")
        compare(brief.state, "unwatched")                     // under 30 seconds is not part way
        verify(!brief.hasPlace)                               // nor a place the row offers to undo
        compare(brief.label, "S2 · E3")
        compare(brief.title, "Episode 3")
        compare(brief.subWords, "")
        compare(brief.trailingWords, "")
        compare(rowOf(store, "end").leftWords, "Less than a minute left")
    }

    function test_raw_episodes_are_the_servers_own() {
        var store = loadedStore()
        compare(store.rawEpisodes().length, 8)
        compare(store.rawEpisode(e7).acquisition.action, "get_episode")
        compare(store.rawEpisode(e4).description, "Paper Lanterns, season 2, episode 4: The Night Market.")
        compare(store.rawEpisode("nobody"), null)
    }

    // ---- marks ----

    function test_a_mark_changes_one_row_from_the_answer_and_fetches_only_the_library() {
        var store = loadedStore()
        press(function() { store.mark(e5, "watched") })
        var sent = apiClient.last("updateMediaItemWatchState")
        compare(sent.args, [e5, "episode", "watched", 2940])
        compare(rowOf(store, e5).state, "unwatched")          // the press alone changes nothing
        compare(store.watchedCount, 3)

        apiClient.markAnswered(e5, "episode", "watched", { item_type: "episode", item_id: e5, resume_seconds: 0,
            duration_seconds: null, watched: true, watched_at: "2026-11-20T10:00:00+00:00" })
        compare(rowOf(store, e5).state, "watched")
        compare(rowOf(store, e5).trailingWords, "Watched")
        compare(store.watchedCount, 4)
        compare(store.countWords, "4 of 8 watched")
        compare(store.strip[4].state, "watched")
        compare(store.rawEpisode(e5).playback_state.watched, true)
        compare(markedSpy.count, 1)
        compare(markedSpy.signalArguments[0][0], e5)
        compare(markedSpy.signalArguments[0][1], "watched")
        compare(markedSpy.signalArguments[0][2], false)
        compare(markedSpy.signalArguments[0][3], "S2 · E5  Rain Week")
        tryVerify(function() { return apiClient.sent("fetchLibrary") === 1 })
        wait(30)
        compare(apiClient.sent("fetchLibrary"), 1)
        compare(apiClient.sent("fetchEpisodes"), 1)            // no refetch of the season
    }

    function test_marked_says_the_episode_had_a_place() {
        var store = loadedStore()
        press(function() { store.mark(e4, "watched") })
        compare(apiClient.last("updateMediaItemWatchState").args[3], 2880)
        apiClient.markAnswered(e4, "episode", "watched", { resume_seconds: 0, watched: true })
        compare(markedSpy.count, 1)
        compare(markedSpy.signalArguments[0][2], true)
        compare(markedSpy.signalArguments[0][3], "S2 · E4  The Night Market")
        var row = rowOf(store, e4)
        compare(row.state, "watched")
        verify(!row.hasPlace)
        compare(row.percentWords, "")
    }

    function test_an_answer_for_another_lists_episode_is_ignored() {
        var store = loadedStore()
        apiClient.markAnswered("another-episode", "episode", "watched", { watched: true })
        apiClient.markAnswered(e5, "movie", "watched", { watched: true })
        compare(store.watchedCount, 3)
        compare(rowOf(store, e5).state, "unwatched")
        compare(markedSpy.count, 0)
        wait(30)
        compare(apiClient.sent("fetchLibrary"), 0)
    }

    function test_a_mark_made_elsewhere_updates_its_row_without_marked() {
        var store = loadedStore()
        apiClient.markAnswered(e1, "episode", "unwatched", { resume_seconds: 0, watched: false })
        compare(rowOf(store, e1).state, "unwatched")
        compare(store.countWords, "2 of 8 watched")
        compare(markedSpy.count, 0)
        wait(30)
        compare(apiClient.sent("fetchLibrary"), 0)
    }

    function test_a_mark_that_failed_does_not_claim_a_later_answer() {
        var store = loadedStore()
        var ticket = press(function() { store.mark(e5, "watched") })
        apiClient.requestFailed("/api/v1/items/episode/" + e5 + "/watch-state/watched", "Database is locked")
        apiClient.answer("Database is locked", ticket)
        apiClient.markAnswered(e5, "episode", "watched", { watched: true })   // the player, say
        compare(rowOf(store, e5).state, "watched")
        compare(markedSpy.count, 0)
    }

    // ---- what it asks, and when ----

    function test_a_change_of_season_keeps_the_rows_until_the_new_ones_come() {
        var store = loadedStore()
        store.refresh()
        compare(apiClient.sent("fetchEpisodes"), 2)
        verify(!store.loading)                                  // a quiet refresh is not loading
        store.seasonId = testCase.season3
        compare(apiClient.sent("fetchEpisodes"), 3)
        compare(apiClient.last("fetchEpisodes").args[0], testCase.season3)
        verify(store.loading)
        compare(store.episodes.count, 8)                        // the rows of season 2 stay

        var late = seasonTwo()
        late[4].playback_state = watchedState(2940, 20)
        apiClient.episodesArrive(testCase.season2, late)        // the answer for the season left
        compare(rowOf(store, e5).state, "unwatched")
        verify(store.loading)

        apiClient.episodesArrive(testCase.season3, seasonThree())
        verify(!store.loading)
        compare(store.episodes.count, 6)
        compare(store.countWords, "0 of 6 watched")
        compare(rowOf(store, "s3-e2").label, "S3 · E2  Third 2")
    }

    SignalSpy { id: resetSpy; signalName: "modelReset" }
    SignalSpy { id: insertedSpy; signalName: "rowsInserted" }
    SignalSpy { id: removedSpy; signalName: "rowsRemoved" }
    SignalSpy { id: changedSpy; signalName: "dataChanged" }

    function test_rows_with_the_same_id_are_kept_in_place() {
        var store = loadedStore()
        resetSpy.target = store.episodes
        insertedSpy.target = store.episodes
        removedSpy.target = store.episodes
        changedSpy.target = store.episodes
        resetSpy.clear(); insertedSpy.clear(); removedSpy.clear(); changedSpy.clear()
        store.refresh()
        var again = seasonTwo()
        again[4].playback_state = watchedState(2940, 21)
        apiClient.episodesArrive(testCase.season2, again)
        compare(store.episodes.count, 8)
        compare(store.episodes.indexOfKey(e5), 4)
        compare(rowOf(store, e5).state, "watched")
        // Changed where it stands: no row was taken out, put in, or the whole list redrawn.
        compare(resetSpy.count, 0)
        compare(insertedSpy.count, 0)
        compare(removedSpy.count, 0)
        compare(changedSpy.count, 1)
        compare(changedSpy.signalArguments[0][0].row, 4)
        compare(changedSpy.signalArguments[0][1].row, 4)
    }

    function test_nothing_is_asked_while_hidden_and_it_asks_on_return() {
        var store = makeStore({ active: false })
        wait(20)
        compare(apiClient.sent("fetchEpisodes"), 0)
        store.refresh()
        store.load()
        store.seasonId = testCase.season3
        apiClient.mediaAcquisitionChanged()
        wait(20)
        compare(apiClient.sent("fetchEpisodes"), 0)
        store.active = true
        compare(apiClient.sent("fetchEpisodes"), 1)
        compare(apiClient.last("fetchEpisodes").args[0], testCase.season3)
        compare(apiClient.outsideTickets, 0)
        apiClient.episodesArrive(testCase.season3, seasonThree())
        store.active = false
        store.active = true                                     // back from the player
        compare(apiClient.sent("fetchEpisodes"), 2)
    }

    function test_nothing_is_asked_when_signed_out() {
        apiClient.authToken = ""
        var store = makeStore()
        wait(20)
        compare(apiClient.sent("fetchEpisodes"), 0)
        verify(!store.loading)
    }

    function test_a_first_load_that_fails() {
        var store = makeStore()
        verify(store.loading)
        compare(store.loadingWords, "Loading episodes…")
        apiClient.answer("Season not found", apiClient.ticketOf("fetchEpisodes"))
        verify(store.failed)
        compare(store.failure, "Season not found")
        compare(store.failedWords, "Could not load the episodes of this season.")
        verify(!store.loaded)
        verify(!store.loading)
        store.load()                                            // Try again
        verify(!store.failed)
        apiClient.episodesArrive(testCase.season2, seasonTwo())
        verify(store.loaded)
        verify(!store.failed)
    }

    function test_a_first_load_that_never_answers() {
        var store = makeStore()
        verify(store.loading)
        tryCompare(store, "failed", true)
        compare(store.failure, "The request timed out.")
        verify(!store.loading)
        store.load()
        compare(apiClient.sent("fetchEpisodes"), 2)
    }

    function test_a_refresh_that_fails_changes_nothing_shown() {
        var store = loadedStore()
        store.refresh()
        apiClient.answer("Database is locked", apiClient.ticketOf("fetchEpisodes"))
        verify(!store.failed)
        compare(store.failure, "")
        verify(store.loaded)
        compare(store.episodes.count, 8)
        store.refresh()
        tryCompare(store, "loadTicket", 0)                      // given up after the limit
        verify(!store.failed)
        compare(store.episodes.count, 8)
    }

    // One download of the downloads list, as the client keeps it.
    function download(owner, phase, children, change) {
        return Object.assign({
            intentId: "intent-" + owner, title: "Paper Lanterns", mediaType: "tv", mediaItemId: owner,
            phase: phase, stage: phase, targetCount: 2, displayedChildCount: children.length,
            progressPercent: 10, etaSeconds: 600, updatedAt: "2026-11-20T10:00:00Z",
            children: children
        }, change || ({}))
    }
    function child(id, phase, percent) {
        return { id: id, phase: phase, releaseId: "release-" + id, progressPercent: percent, downloadRateBps: 1000 }
    }

    function test_the_downloads_moving_asks_only_when_this_title_moved() {
        var store = loadedStore()
        // The client says the downloads changed on every poll, as its answer carries the time.
        apiClient.mediaAcquisitionChanged()
        apiClient.mediaAcquisitionChanged()
        compare(apiClient.sent("fetchEpisodes"), 1)
        apiClient.says({ mediaAcquisitionItems: [download("another-show", "downloading", [child("a", "downloading", 5)])] })
        compare(apiClient.sent("fetchEpisodes"), 1)             // another title's download
        apiClient.says({ mediaAcquisitionItems: [download(testCase.seriesId, "downloading", [child(e7, "downloading", 5)])] })
        compare(apiClient.sent("fetchEpisodes"), 2)             // one of this title appeared
        apiClient.episodesArrive(testCase.season2, seasonTwo())
        // Only the figures moved: the time, the percent, the speed.
        apiClient.says({ mediaAcquisitionItems: [download(testCase.seriesId, "downloading", [child(e7, "downloading", 60)],
            { progressPercent: 60, etaSeconds: 100, updatedAt: "2026-11-20T10:00:04Z" })] })
        wait(300)
        compare(apiClient.sent("fetchEpisodes"), 2)
    }

    function test_the_downloads_moving_asks_at_most_once_in_the_gap() {
        var store = loadedStore()
        apiClient.says({ mediaAcquisitionItems: [download(testCase.seriesId, "searching", [])] })
        compare(apiClient.sent("fetchEpisodes"), 2)
        apiClient.says({ mediaAcquisitionItems: [download(testCase.seriesId, "downloading", [])] })
        compare(apiClient.sent("fetchEpisodes"), 2)             // a request of its own is out
        apiClient.episodesArrive(testCase.season2, seasonTwo())
        apiClient.says({ mediaAcquisitionItems: [download(testCase.seriesId, "importing", [])] })
        apiClient.says({ mediaAcquisitionItems: [download(testCase.seriesId, "completed", [])] })
        compare(apiClient.sent("fetchEpisodes"), 2)             // still inside the gap
        tryVerify(function() { return apiClient.sent("fetchEpisodes") === 3 }, 1000)
        apiClient.episodesArrive(testCase.season2, seasonTwo())
        wait(300)
        compare(apiClient.sent("fetchEpisodes"), 3)             // nothing more moved
        store.active = false
        wait(250)
        apiClient.says({ mediaAcquisitionItems: [] })
        compare(apiClient.sent("fetchEpisodes"), 3)
    }

    function test_the_downloads_moving_does_not_retry_a_season_that_failed() {
        var store = loadedStore()
        store.seasonId = testCase.season3
        apiClient.answer("Season not found", apiClient.ticketOf("fetchEpisodes"))
        verify(store.failed)
        compare(apiClient.sent("fetchEpisodes"), 2)
        apiClient.says({ mediaAcquisitionItems: [download(testCase.seriesId, "downloading", [])] })
        wait(30)
        compare(apiClient.sent("fetchEpisodes"), 2)
        verify(store.failed)                                    // the notice stays, no blinking
        verify(!store.loading)
        store.load()                                            // Try again
        compare(apiClient.sent("fetchEpisodes"), 3)
    }

    // ---- playing, deleting, allowing again ----

    function test_play_names_the_episode() {
        var store = loadedStore()
        press(function() { store.playEpisode(e4) })
        compare(apiClient.last("startEpisodePlayback").args, [testCase.seriesId, e4])
    }

    // The page's hook hears each press once, before its request goes, with what is played.
    function test_before_play_is_called_once_per_press_before_the_request() {
        var store = loadedStore()
        var heard = []
        store.beforePlay = function(what) {
            heard.push({ what: JSON.parse(JSON.stringify(what)), sentBefore: apiClient.sent("startEpisodePlayback") })
        }
        press(function() { store.playEpisode(e4) })
        compare(heard.length, 1)
        compare(heard[0].what, { mediaId: testCase.seriesId, episodeId: e4, fileId: "" })
        compare(heard[0].sentBefore, 0)
        compare(apiClient.sent("startEpisodePlayback"), 1)
        press(function() { store.playEpisode(e4) })
        compare(heard.length, 2)
        compare(heard[1].sentBefore, 1)
    }

    function test_with_no_hook_play_sends_exactly_what_it_sent() {
        var store = loadedStore()
        compare(store.beforePlay, null)
        apiClient.forget()
        press(function() { store.playEpisode(e4) })
        compare(apiClient.calls.map(function(call) { return call.name }), ["startEpisodePlayback"])
        compare(apiClient.last("startEpisodePlayback").args, [testCase.seriesId, e4])
    }

    function test_delete_an_episode() {
        var store = loadedStore()
        press(function() { store.deleteEpisode(e5, false) })
        compare(apiClient.last("deleteEpisode").args, [e5, false])
        apiClient.episodeDeleted("another-episode", { message: "Deleted." })
        compare(deletedSpy.count, 0)
        compare(filesSpy.count, 0)
        compare(apiClient.sent("fetchEpisodes"), 1)
        apiClient.episodeDeleted(e5, { message: "Deleted episode S01E01 from Elixir. It can return later if it is downloaded again.", blockedInElixir: false })
        compare(deletedSpy.count, 1)
        compare(deletedSpy.signalArguments[0][0], e5)
        compare(deletedSpy.signalArguments[0][1], "S2 · E5  Rain Week was deleted.")
        compare(apiClient.sent("fetchEpisodes"), 2)
        compare(filesSpy.count, 1)                              // the title's files are asked for again

        apiClient.episodesArrive(testCase.season2, seasonTwo())
        press(function() { store.deleteEpisode(e6, true) })
        compare(apiClient.last("deleteEpisode").args, [e6, true])
        apiClient.episodeDeleted(e6, { blockedInElixir: true, message: "Deleted episode S01E01 from Elixir and blocked it from being re-imported here." })
        compare(deletedSpy.signalArguments[1][1], "S2 · E6  A Borrowed Flame was deleted and hidden. Elixir will not get it again until you allow it again.")
        compare(apiClient.sent("fetchEpisodes"), 3)
        compare(filesSpy.count, 2)                              // and the hidden count with them
    }

    function test_allow_an_episode_again() {
        var store = loadedStore()
        press(function() { store.allowAgain(e8) })
        compare(apiClient.last("restoreEpisode").args, [e8])
        apiClient.episodeRestored("another-episode", { restored: true })
        compare(apiClient.sent("fetchEpisodes"), 1)
        compare(filesSpy.count, 0)
        apiClient.episodeRestored(e8, { restored: true })
        compare(apiClient.sent("fetchEpisodes"), 2)
        compare(filesSpy.count, 1)
    }

    function test_allowing_every_hidden_episode_again_asks_for_the_season() {
        var store = loadedStore()
        apiClient.blockedEpisodesRestored("another-series", { restored: 2 })
        compare(apiClient.sent("fetchEpisodes"), 1)
        apiClient.blockedEpisodesRestored(testCase.seriesId, { restored: 2 })
        compare(apiClient.sent("fetchEpisodes"), 2)
        compare(filesSpy.count, 0)                              // the title store asks for its own
    }

    // ---- marking a whole season ----

    function answerMark(id, watched) {
        apiClient.markAnswered(id, "episode", watched ? "watched" : "unwatched", { resume_seconds: 0, watched: watched })
    }

    function test_marking_a_season_one_by_one_to_the_end() {
        var store = loadedStore()
        verify(store.markSeason(true))
        compare(store.seasonTotal, 3)                           // E4 to E6: the rest are watched or have no file
        compare(store.seasonStep, 1)
        verify(store.seasonBusy)
        compare(apiClient.last("updateMediaItemWatchState").args, [e4, "episode", "watched", 2880])
        verify(apiClient.last("updateMediaItemWatchState").ticket !== 0)
        verify(!store.markSeason(true))                         // one at a time
        compare(apiClient.sent("updateMediaItemWatchState"), 1)

        answerMark(e4, true)
        compare(rowOf(store, e4).state, "watched")
        tryCompare(store, "seasonStep", 2)
        compare(apiClient.last("updateMediaItemWatchState").args[0], e5)
        answerMark(e5, true)
        tryCompare(store, "seasonStep", 3)
        compare(apiClient.last("updateMediaItemWatchState").args[0], e6)
        compare(apiClient.sent("fetchLibrary"), 0)
        answerMark(e6, true)
        tryCompare(store, "seasonStep", 0)
        verify(store.seasonDone)
        verify(!store.seasonBusy)
        compare(store.seasonProblem, "")
        verify(store.allWatched)
        compare(store.countWords, "6 of 8 watched")
        compare(apiClient.sent("updateMediaItemWatchState"), 3)
        compare(apiClient.sent("fetchLibrary"), 1)
        compare(markedSpy.count, 0)                             // no Undo for a season
        compare(apiClient.sent("fetchEpisodes"), 1)
        tryCompare(store, "seasonDone", false, 3000)

        verify(store.markSeason(false))                         // and back: every watched one
        compare(store.seasonTotal, 6)
        compare(apiClient.last("updateMediaItemWatchState").args, [e1, "episode", "unwatched", 2880])
    }

    function test_marking_a_season_stops_where_one_is_refused_and_goes_on() {
        var store = loadedStore()
        store.markSeason(true)
        answerMark(e4, true)
        tryCompare(store, "seasonStep", 2)
        apiClient.answer("Database is locked", apiClient.ticketOf("updateMediaItemWatchState"))
        compare(store.seasonStep, 0)
        verify(!store.seasonBusy)
        verify(!store.seasonDone)
        compare(store.seasonProblem, "Marked 1 of 3. The server said: “Database is locked”.")
        compare(apiClient.sent("fetchLibrary"), 1)
        wait(30)
        compare(apiClient.sent("updateMediaItemWatchState"), 2)

        verify(store.continueSeason())
        compare(store.seasonProblem, "")
        compare(store.seasonStep, 2)
        compare(apiClient.last("updateMediaItemWatchState").args[0], e5)
        answerMark(e5, true)
        tryCompare(store, "seasonStep", 3)
        answerMark(e6, true)
        tryCompare(store, "seasonStep", 0)
        verify(store.seasonDone)
        compare(store.seasonTotal, 3)
        compare(apiClient.sent("updateMediaItemWatchState"), 4)
    }

    function test_marking_a_season_stops_when_one_is_never_answered() {
        var store = loadedStore()
        store.markSeason(true)
        tryCompare(store, "seasonProblem", "Marked 0 of 3. The server did not answer.")
        verify(!store.seasonBusy)
        compare(apiClient.sent("fetchLibrary"), 0)
        verify(store.continueSeason())
        compare(apiClient.last("updateMediaItemWatchState").args[0], e4)
    }

    function test_marking_a_season_with_nothing_to_do() {
        var list = seasonTwo().map(function(one) {
            if (one.has_file && !one.playback_state) {
                one.playback_state = watchedState(one.runtime_seconds, 20)
            } else if (one.playback_state && one.playback_state.watched !== true) {
                one.playback_state = watchedState(one.runtime_seconds, 21)
            }
            return one
        })
        var store = loadedStore(list)
        verify(!store.markSeason(true))
        verify(!store.seasonBusy)
        compare(store.seasonTotal, 0)
        compare(apiClient.sent("updateMediaItemWatchState"), 0)
        verify(!store.continueSeason())
    }

    function test_marking_a_season_stops_when_hidden_and_says_so() {
        var store = loadedStore()
        store.markSeason(true)
        verify(store.seasonBusy)
        store.active = false
        verify(!store.seasonBusy)
        compare(store.seasonProblem, "Marked 0 of 3. It stopped when you left this season.")
        answerMark(e4, true)
        wait(30)
        compare(apiClient.sent("updateMediaItemWatchState"), 1)
        verify(!store.continueSeason())                         // not while hidden

        store.active = true
        apiClient.episodesArrive(testCase.season2, seasonTwo())
        compare(store.seasonProblem, "Marked 0 of 3. It stopped when you left this season.")
        verify(store.continueSeason())
        compare(store.seasonProblem, "")
        compare(apiClient.last("updateMediaItemWatchState").args[0], e4)
    }

    function test_marking_a_season_stops_quietly_when_signed_out() {
        var store = loadedStore()
        verify(store.markSeason(true))
        apiClient.authToken = ""
        verify(!store.seasonBusy)
        compare(store.seasonProblem, "")
        compare(store.episodes.count, 0)                        // nothing of the last person is kept
        verify(!store.loaded)
    }

    function test_a_change_of_season_mid_run_says_how_far_it_got_and_tells_the_library() {
        var store = loadedStore()
        store.markSeason(true)
        answerMark(e4, true)
        tryCompare(store, "seasonStep", 2)
        compare(apiClient.sent("fetchLibrary"), 0)
        store.seasonId = testCase.season3
        verify(!store.seasonBusy)
        compare(apiClient.sent("fetchLibrary"), 1)              // one was marked: Home follows
        compare(store.seasonProblem, "")                        // not said under another season
        verify(!store.continueSeason())
        apiClient.episodesArrive(testCase.season3, seasonThree())
        compare(store.seasonProblem, "")
        verify(!store.continueSeason())

        store.seasonId = testCase.season2
        compare(store.seasonProblem, "")                        // season 3's rows are still shown
        apiClient.episodesArrive(testCase.season2, seasonTwo())
        compare(store.seasonProblem, "Marked 1 of 3. It stopped when you left this season.")
        verify(store.continueSeason())
        compare(apiClient.last("updateMediaItemWatchState").args[0], e5)   // on from where it stopped
        compare(store.seasonStep, 2)
    }

    function test_the_library_is_not_asked_while_hidden_but_when_shown_again() {
        var store = loadedStore()
        press(function() { store.mark(e5, "watched") })
        store.active = false
        apiClient.markAnswered(e5, "episode", "watched", { resume_seconds: 0, watched: true })
        compare(markedSpy.count, 1)
        wait(30)
        compare(apiClient.sent("fetchLibrary"), 0)
        store.active = true
        compare(apiClient.sent("fetchLibrary"), 1)
        store.active = false
        store.active = true
        compare(apiClient.sent("fetchLibrary"), 1)              // owed once, asked once
    }

    function test_a_list_asked_for_before_a_mark_does_not_undo_it() {
        var store = loadedStore()
        store.refresh()                                         // a list read before the mark
        compare(apiClient.sent("fetchEpisodes"), 2)
        press(function() { store.mark(e5, "watched") })
        apiClient.markAnswered(e5, "episode", "watched", { resume_seconds: 0, watched: true })
        compare(rowOf(store, e5).state, "watched")
        apiClient.episodesArrive(testCase.season2, seasonTwo()) // the older list, E5 not watched
        compare(rowOf(store, e5).state, "watched")
        compare(store.countWords, "4 of 8 watched")
        compare(apiClient.sent("fetchEpisodes"), 3)             // and the season once more
        var fresh = seasonTwo()
        fresh[4].playback_state = watchedState(2940, 20)
        apiClient.episodesArrive(testCase.season2, fresh)
        compare(rowOf(store, e5).state, "watched")
        wait(30)
        compare(apiClient.sent("fetchEpisodes"), 3)
        // A list asked for after the mark is the server's word, whatever it says.
        store.refresh()
        apiClient.episodesArrive(testCase.season2, seasonTwo())
        compare(rowOf(store, e5).state, "unwatched")
    }

    function test_a_short_place_is_not_a_place() {
        var list = seasonTwo()
        list[4].playback_state = { resume_seconds: 10, duration_seconds: 2940, watched: false }
        var store = loadedStore(list)
        verify(!rowOf(store, e5).hasPlace)
        press(function() { store.mark(e5, "watched") })
        apiClient.markAnswered(e5, "episode", "watched", { resume_seconds: 0, watched: true })
        compare(markedSpy.count, 1)
        compare(markedSpy.signalArguments[0][2], false)         // no place to say was lost
    }

    function test_descriptions_and_the_servers_words_reach_the_rows() {
        var list = seasonTwo()
        list[5].description = null
        list.push(episode("failed-one", 9, "Lost Reel", 2880, missingWith("failed", "Failed",
            "No safe release was found. You can search again.", "try_again")))
        var store = loadedStore(list)
        compare(rowOf(store, e4).description, "Paper Lanterns, season 2, episode 4: The Night Market.")
        compare(rowOf(store, e6).description, "")
        compare(rowOf(store, e4).message, "")                   // in the library: nothing to say
        compare(rowOf(store, e7).message, "No file is linked yet.")
        compare(rowOf(store, e8).message, "This episode is blocked in Elixir.")
        compare(rowOf(store, "failed-one").message, "No safe release was found. You can search again.")
        compare(rowOf(store, "failed-one").actionWords, "Search again")
    }

    function test_what_marking_the_season_would_mark() {
        var list = seasonTwo()
        // Watched, then deleted: still marked as not watched.
        list[1] = episode(list[1].id, 2, "Paper and Wire", 2940, Object.assign(missingWith("missing", "Missing", "", "get_episode"),
            { playback_state: watchedState(2940, 16) }))
        // A file that is still being brought in: marked as watched.
        list[6] = episode(e7, 7, "What the River Took", 2880, { acquisition: { state: "post_processing", action: "" } })
        list[5].playback_state = { resume_seconds: 600, duration_seconds: 2820, watched: false }
        var store = loadedStore(list)
        compare(rowOf(store, list[1].id).state, "missing")
        compare(store.wouldMark(true), 4)                       // E4, E5, E6 and E7
        compare(store.placesAmong(true), 2)                     // E4 and E6
        compare(store.wouldMark(false), 3)                      // E1, E2 and E3
        compare(store.placesAmong(false), 0)
        verify(store.markSeason(false))
        compare(store.seasonTotal, store.wouldMark(false))
    }

    function test_the_rows_name_their_own_season() {
        var store = makeStore()
        compare(store.rowsSeasonId, "")
        compare(store.rowsSeasonNumber, 0)
        verify(!store.showsChosen)
        compare(store.wouldMark(true), 0)
        apiClient.episodesArrive(testCase.season2, seasonTwo())
        compare(store.rowsSeasonId, testCase.season2)
        compare(store.rowsSeasonNumber, 2)
        verify(store.showsChosen)

        store.seasonId = testCase.season3
        compare(store.rowsSeasonId, testCase.season2)           // season 2's rows are still in
        compare(store.rowsSeasonNumber, 2)
        verify(!store.showsChosen)
        compare(store.wouldMark(true), 0)
        verify(!store.markSeason(true))                         // it would mark season 2
        compare(apiClient.sent("updateMediaItemWatchState"), 0)
        apiClient.answer("Season not found", apiClient.ticketOf("fetchEpisodes"))
        verify(store.failed)
        verify(!store.showsChosen)
        store.load()
        apiClient.episodesArrive(testCase.season3, seasonThree())
        compare(store.rowsSeasonId, testCase.season3)
        compare(store.rowsSeasonNumber, 3)
        verify(store.showsChosen)
    }

    function test_rows_a_search_was_started_for_say_searching() {
        var list = seasonTwo()
        list.push(episode("failed-one", 9, "Lost Reel", 2880, missingWith("failed", "Failed", "No safe release.", "try_again")))
        var store = loadedStore(list)
        compare(store.gettableCount, 2)
        store.searching([e7, "failed-one", e5])
        compare(rowOf(store, e7).trailingWords, "Searching…")
        compare(rowOf(store, e7).action, "")
        compare(rowOf(store, e7).actionWords, "")
        compare(rowOf(store, "failed-one").trailingWords, "Searching…")
        compare(rowOf(store, "failed-one").tone, "quiet")
        compare(rowOf(store, e5).trailingWords, "49 min")       // in the library: nothing to search
        compare(store.gettableCount, 0)
        store.refresh()
        apiClient.episodesArrive(testCase.season2, list)        // the next list has the server's word
        compare(rowOf(store, e7).trailingWords, "Not in your library yet")
        compare(rowOf(store, e7).actionWords, "Get")
        compare(store.gettableCount, 2)
    }
}
