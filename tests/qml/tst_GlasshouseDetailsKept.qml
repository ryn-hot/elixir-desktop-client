import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse/details/kept" as Kept
import "support" as Support

// The two dialogs of the classic Details page that the rebuilt page keeps, made into components
// of their own, on a stand-in client: Find Episodes opens on the right scope, asks for the
// sources only while it is open and says it is loading them until they come, sends exactly what
// the classic page sent for every scope, cannot send twice, and says how its own request went
// and no other; Fix Match asks for the entry's detail and says it is loading it until it comes,
// lists its candidates, sends the match once per press and says how it went.
TestCase {
    id: testCase
    name: "GlasshouseDetailsKept"
    when: windowShown

    Support.DetailsClient { id: apiClient }

    Window {
        id: testWindow
        width: 1280; height: 900
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // A page of the new look that holds the dialog, and notes what the dialog says.
    Component {
        id: findPage
        Item {
            anchors.fill: parent
            property alias dialog: find
            property var requestedIds: []
            property var outcomes: []
            Kept.FindEpisodesDialog {
                id: find
                preferencesEvery: 50
                mediaId: "s1"
                kind: "series"
                details: ({ id: "s1", title: "Night Market", type: "series", year: 2021, external_ids: { tvdb: "123" } })
                seasons: [{ id: "season-2", season_number: 2, title: "Season 2", episode_count: 5, has_files: true }]
                seasonId: "season-2"
                seasonNumber: 2
                episodes: testCase.episodes()
                onRequested: function(ids) {
                    var all = parent.requestedIds.slice(); all.push(ids); parent.requestedIds = all
                }
                onFinished: function(ok, words) {
                    var all = parent.outcomes.slice(); all.push({ ok: ok, words: words }); parent.outcomes = all
                }
            }
        }
    }

    Component {
        id: fixPage
        Item {
            anchors.fill: parent
            property alias dialog: fix
            property int appliedCount: 0
            Kept.FixMatchDialog {
                id: fix
                mediaId: "m1"
                kind: "movie"
                title: "Quiet Orbit"
                onApplied: parent.appliedCount += 1
            }
        }
    }

    function episode(id, number, title, change) {
        return Object.assign({
            id: id, season_number: 2, episode_number: number, absolute_episode_number: null,
            title: title, runtime_seconds: 2820, has_file: false,
            lifecycle: { blockedInElixir: false, canDeleteLocally: false, canBlockInElixir: false, canRestore: false },
            acquisition: { state: "missing", label: "", message: "", action: "get_episode" }
        }, change || ({}))
    }
    // One in the library, two to ask for, one hidden, and one whose last search failed.
    function episodes() {
        return [
            episode("ep-1", 1, "Arrival", { has_file: true, acquisition: { state: "available", action: "play" } }),
            episode("ep-2", 2, "The Night Market"),
            episode("ep-3", 3, "Lanterns", { acquisition: { state: "no_results", label: "", message: "", action: "search_again" } }),
            episode("ep-4", 4, "Hidden", { lifecycle: { blockedInElixir: true } })
        ]
    }
    function sources(change) {
        return Object.assign({
            series_source_providers: [{ providerId: "p1", label: "Torrentio" }],
            anime_source_providers: [{ providerId: "p9", label: "Nyaa" }],
            preferences: { series_source_provider_id: "p1", anime_source_provider_id: "p9" }
        }, change || ({}))
    }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.mediaManagerPreferences = sources()
        apiClient.mediaAddResult = ({})
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function child(item, name) {
        var found = findChild(item, name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    function inside(dialog, name) { return child(dialog.contentItem, name) }
    function makeFind() {
        var page = createTemporaryObject(findPage, host)
        verify(page !== null)
        waitForRendering(page)
        return page
    }
    function shown(dialog) {
        tryVerify(function() { return dialog.opened })
        waitForRendering(dialog.contentItem)
    }
    function gone(dialog) { tryVerify(function() { return !dialog.visible }) }
    function addCall() {
        var call = apiClient.last("addMediaToAcquisition")
        verify(call !== null, "nothing was sent")
        return call
    }

    // ---- Find Episodes ----

    function test_it_opens_for_one_episode_with_that_episode_chosen() {
        var page = makeFind()
        var dialog = page.dialog
        dialog.openForEpisode(episodes()[1])
        shown(dialog)
        compare(dialog.acquisitionSheetScope, "episode")
        verify(inside(dialog, "scopeCard:episode").chosen)
        verify(!inside(dialog, "scopeCard:season").chosen)
        compare(child(inside(dialog, "scopeCard:episode"), "scopeDetail").text, "S02E02 · 2. The Night Market")
        compare(child(inside(dialog, "scopeCard:season"), "scopeDetail").text, "2 episodes")
        compare(inside(dialog, "findEpisodesTitle").text, "Find Episodes")
        compare(inside(dialog, "sourceBadge").text, "Torrentio")
        compare(inside(dialog, "sheetMessage").text, "Searching 1 episode from Season 2.")
        compare(dialog.recoveryRangeStart, "2")
        compare(dialog.recoveryRangeEnd, "2")
        verify(!inside(dialog, "audioRow").visible)            // only for anime
        compare(inside(dialog, "startSearch").text, "Start search")
        verify(inside(dialog, "startSearch").enabled)
    }

    function test_an_episode_in_the_library_or_hidden_does_not_open_it() {
        var page = makeFind()
        page.dialog.openForEpisode(episodes()[0])
        page.dialog.openForEpisode(episodes()[3])
        wait(60)
        verify(!page.dialog.visible)
        compare(apiClient.sent("fetchManagerPreferences"), 0)
    }

    function test_it_opens_for_the_season_with_the_missing_ones_chosen() {
        var page = makeFind()
        var dialog = page.dialog
        dialog.openForSeason()
        shown(dialog)
        compare(dialog.acquisitionSheetScope, "season")
        verify(inside(dialog, "scopeCard:season").chosen)
        compare(child(inside(dialog, "scopeCard:episode"), "scopeDetail").text, "Open from a missing episode.")
        compare(dialog.selectedRecoveryCount(), 2)
        compare(inside(dialog, "sheetMessage").text, "Searching 2 episodes from Season 2.")
        // the other scopes still work as before
        mouseClick(inside(dialog, "scopeCard:selected_targets"))
        waitForRendering(dialog.contentItem)
        verify(inside(dialog, "selectedList").visible)
        compare(inside(dialog, "selectedCount").text, "2 selected")
        mouseClick(inside(dialog, "selectClear"))
        compare(inside(dialog, "selectedCount").text, "0 selected")
        compare(inside(dialog, "sheetMessage").text, "Select one or more episodes.")
        verify(!inside(dialog, "startSearch").enabled)
        mouseClick(inside(dialog, "selectNoResults"))
        compare(inside(dialog, "selectedCount").text, "1 selected")
        waitForRendering(dialog.contentItem)
        mouseClick(inside(dialog, "scopeCard:range"))
        verify(inside(dialog, "rangeFields").visible)
        compare(inside(dialog, "sheetMessage").text, "Enter a range like 1 to 5 or S02E01 to S02E05.")
        inside(dialog, "rangeFrom").text = "S02E03"
        inside(dialog, "rangeTo").text = "4"
        compare(inside(dialog, "sheetMessage").text, "Searching 1 episode from Season 2.")
    }

    function test_a_season_with_nothing_to_ask_for_does_not_open_it() {
        var page = makeFind()
        page.dialog.episodes = [episodes()[0], episodes()[3]]
        page.dialog.openForSeason()
        wait(60)
        verify(!page.dialog.visible)
    }

    function sourcesTicket() { return apiClient.ticketOf("fetchManagerPreferences") }

    function test_it_asks_for_the_sources_on_opening_and_only_while_open() {
        var page = makeFind()
        var dialog = page.dialog
        wait(200)
        compare(apiClient.sent("fetchManagerPreferences"), 0)      // closed: nothing asked
        dialog.openForEpisode(episodes()[1])
        compare(apiClient.sent("fetchManagerPreferences"), 1)      // at once on opening
        verify(sourcesTicket() !== 0, "the request has a ticket of its own")
        shown(dialog)
        wait(200)
        compare(apiClient.sent("fetchManagerPreferences"), 1)      // one at a time: none while it is out
        // each answer lets the next poll go out
        tryVerify(function() {
            apiClient.answer(undefined, sourcesTicket())
            return apiClient.sent("fetchManagerPreferences") >= 3
        })
        mouseClick(inside(dialog, "cancelSearch"))
        gone(dialog)
        var asked = apiClient.sent("fetchManagerPreferences")
        wait(200)
        compare(apiClient.sent("fetchManagerPreferences"), asked)  // closed again: nothing more
        compare(apiClient.sent("addMediaToAcquisition"), 0)
    }

    function test_a_changed_source_list_keeps_a_source_that_is_offered() {
        var page = makeFind()
        var dialog = page.dialog
        dialog.openForEpisode(episodes()[1])
        shown(dialog)
        compare(dialog.selectedSourceProviderId, "p1")
        apiClient.mediaManagerPreferences = sources({
            series_source_providers: [{ providerId: "p2", label: "Other" }, { providerId: "p3", label: "Third" }],
            preferences: { series_source_provider_id: "p3" }
        })
        compare(dialog.selectedSourceProviderId, "p3")
        verify(inside(dialog, "sourceCombo").visible)
    }

    function test_with_no_source_it_says_so_and_cannot_start() {
        apiClient.mediaManagerPreferences = ({ preferences: {} })
        var page = makeFind()
        var dialog = page.dialog
        dialog.openForEpisode(episodes()[1])
        shown(dialog)
        compare(inside(dialog, "sheetMessage").text, "Loading the sources…")
        apiClient.answer(undefined, sourcesTicket())               // the list came, and is empty
        tryVerify(function() { return inside(dialog, "sourceBadge").visible })
        compare(inside(dialog, "sourceBadge").text, "No source installed")
        compare(inside(dialog, "sourceHint").text, "Install or enable a source extension before starting a search.")
        compare(inside(dialog, "sheetMessage").text, "Install or enable an acquisition source from Extensions.")
        verify(!inside(dialog, "startSearch").enabled)
        dialog.submitAcquisitionSheet()
        compare(apiClient.sent("addMediaToAcquisition"), 0)
    }

    function test_before_the_sources_come_it_says_it_is_loading_them() {
        apiClient.mediaManagerPreferences = ({})                   // nothing has asked for them yet
        var page = makeFind()
        var dialog = page.dialog
        dialog.openForEpisode(episodes()[1])
        shown(dialog)
        compare(inside(dialog, "sourceHint").text, "Loading the sources…")
        compare(inside(dialog, "sheetMessage").text, "Loading the sources…")
        verify(!inside(dialog, "sourceBadge").visible)             // no "No source installed"
        verify(!inside(dialog, "startSearch").enabled)
        dialog.submitAcquisitionSheet()
        compare(apiClient.sent("addMediaToAcquisition"), 0)
        // the request fails: said, and still not that no source is installed
        apiClient.answer("Connection refused", sourcesTicket())
        tryCompare(inside(dialog, "sheetMessage"), "text", "Could not load the sources. The server did not answer.")
        verify(!inside(dialog, "sourceBadge").visible)
        // the next poll's answer brings the list
        tryVerify(function() { return apiClient.waiting.indexOf(sourcesTicket()) >= 0 })
        apiClient.says({ mediaManagerPreferences: sources() })
        apiClient.answer(undefined, sourcesTicket())
        tryCompare(inside(dialog, "sheetMessage"), "text", "Searching 1 episode from Season 2.")
        compare(inside(dialog, "sourceBadge").text, "Torrentio")
        verify(inside(dialog, "startSearch").enabled)
    }

    function test_a_source_list_that_never_comes_is_given_up_on() {
        apiClient.mediaManagerPreferences = ({})
        var page = makeFind()
        var dialog = page.dialog
        compare(dialog.sourcesLimit, 60000)
        dialog.sourcesLimit = 100
        dialog.openForEpisode(episodes()[1])
        shown(dialog)
        compare(inside(dialog, "sheetMessage").text, "Loading the sources…")
        tryCompare(inside(dialog, "sheetMessage"), "text", "Could not load the sources. The server did not answer.")
        verify(!inside(dialog, "sourceBadge").visible)
        verify(!inside(dialog, "startSearch").enabled)
        // the request given up on is asked for again
        tryVerify(function() { return apiClient.sent("fetchManagerPreferences") >= 2 })
    }

    function test_one_episode_is_sent_exactly_as_the_classic_page_sent_it() {
        var page = makeFind()
        var dialog = page.dialog
        dialog.openForEpisode(episodes()[1])
        shown(dialog)
        mouseClick(inside(dialog, "startSearch"))
        compare(apiClient.sent("addMediaToAcquisition"), 1)
        var call = addCall()
        verify(call.ticket !== 0, "the request has a ticket of its own")
        compare(call.args[0], "series")
        compare(call.args[1].title, "Night Market")
        compare(call.args[1].year, 2021)
        compare(call.args[1].externalIds.tvdb, "123")
        compare(Object.keys(call.args[1]).sort(), ["externalIds", "title", "year"])
        var options = call.args[2]
        compare(options.sourceProviderId, "p1")
        compare(options.routePolicy, "debrid_first")
        compare(options.requestMode, "one_shot")
        compare(options.requestScope, "episode")
        compare(options.metadataPolicy, "initial_only")
        compare(options.completionPolicy, "terminal_selected_targets")
        compare(options.monitorPolicy, "selected_targets")
        compare(options.idempotencyKey, "one-shot:s1:episode:season-2:1:S02E02:S02E02:ccfc6001:p1")
        verify(options.animeAudioPreference === undefined)
        compare(options.scope.requestedFrom, "media_detail")
        compare(options.scope.mediaItemId, "s1")
        compare(options.scope.requestScope, "episode")
        compare(options.scope.targetCount, 1)
        compare(options.targets.length, 1)
        var target = options.targets[0]
        compare(target.targetKey, "S02E02")
        compare(target.mediaType, "series")
        compare(target.title, "The Night Market")
        compare(target.state, "pending")
        compare(target.metadata.mediaItemId, "s1")
        compare(target.metadata.libraryEpisodeId, "ep-2")
        compare(target.seasonNumber, 2)
        compare(target.episodeNumber, 2)
        verify(target.absoluteEpisodeNumber === undefined)
        compare(options.target.kind, "episode")
        compare(options.target.targetKey, "S02E02")
        compare(options.target.seasonNumber, 2)
        compare(options.target.episodeNumber, 2)
        verify(options.target.absoluteEpisodeNumber === undefined)
        compare(options.target.title, "The Night Market")
        compare(options.target.metadata.libraryEpisodeId, "ep-2")
        // the request has gone out: said once, and the sheet closes as before
        compare(page.requestedIds.length, 1)
        compare(page.requestedIds[0], ["ep-2"])
        compare(page.outcomes.length, 0)
        gone(dialog)
        apiClient.answer(undefined, call.ticket)
        tryCompare(page.outcomes, "length", 1)
        compare(page.outcomes[0].ok, true)
        compare(page.outcomes[0].words, "Looking for 1 episode.")
        verify(!dialog.busy)
    }

    function test_the_missing_ones_of_a_season_are_sent_exactly_as_before() {
        var page = makeFind()
        var dialog = page.dialog
        dialog.openForSeason()
        shown(dialog)
        mouseClick(inside(dialog, "startSearch"))
        var call = addCall()
        var options = call.args[2]
        compare(call.args[0], "series")
        compare(options.requestScope, "season")
        compare(options.idempotencyKey, "one-shot:s1:season:season-2:2:S02E02:S02E03:83e4fd9a:p1")
        compare(options.scope.targetCount, 2)
        compare(options.scope.requestScope, "season")
        compare(options.targets.length, 2)
        compare(options.targets[0].targetKey, "S02E02")
        compare(options.targets[1].targetKey, "S02E03")
        compare(options.targets[1].title, "Lanterns")
        compare(options.targets[1].metadata.libraryEpisodeId, "ep-3")
        compare(Object.keys(options.target).sort(), ["kind", "metadata", "seasonNumber"])
        compare(options.target.kind, "season")
        compare(options.target.seasonNumber, 2)
        compare(options.target.metadata.mediaItemId, "s1")
        compare(options.target.metadata.seasonId, "season-2")
        compare(options.target.metadata.targetKeys, ["S02E02", "S02E03"])
        compare(page.requestedIds[0], ["ep-2", "ep-3"])
        apiClient.answer(undefined, call.ticket)
        tryCompare(page.outcomes, "length", 1)
        compare(page.outcomes[0].words, "Looking for 2 episodes.")
    }

    // The classic page's idempotency key ends in a fingerprint of the target keys, worked out
    // here the way the classic page worked it out.
    function fingerprint(keys) {
        var hash = 5381
        var text = keys.join("|")
        for (var i = 0; i < text.length; ++i) {
            hash = ((hash << 5) + hash + text.charCodeAt(i)) | 0
        }
        return (hash >>> 0).toString(16)
    }

    // Everything a request for a slice of the season carries, as the classic page sent it.
    function checkSlice(call, scope, episodes) {
        var keys = []
        for (var k = 0; k < episodes.length; ++k) {
            keys.push(episodes[k].key)
        }
        compare(call.args[0], "series")
        compare(call.args[1].title, "Night Market")
        compare(call.args[1].year, 2021)
        compare(call.args[1].externalIds.tvdb, "123")
        compare(Object.keys(call.args[1]).sort(), ["externalIds", "title", "year"])
        var options = call.args[2]
        compare(options.sourceProviderId, "p1")
        compare(options.routePolicy, "debrid_first")
        compare(options.requestMode, "one_shot")
        compare(options.requestScope, scope)
        compare(options.metadataPolicy, "initial_only")
        compare(options.completionPolicy, "terminal_selected_targets")
        compare(options.monitorPolicy, "selected_targets")
        compare(options.idempotencyKey, "one-shot:s1:" + scope + ":season-2:" + keys.length + ":"
                + keys[0] + ":" + keys[keys.length - 1] + ":" + fingerprint(keys) + ":p1")
        verify(options.animeAudioPreference === undefined)
        compare(options.scope.requestedFrom, "media_detail")
        compare(options.scope.mediaItemId, "s1")
        compare(options.scope.requestScope, scope)
        compare(options.scope.targetCount, keys.length)
        compare(Object.keys(options.target).sort(), ["kind", "metadata", "seasonNumber"])
        compare(options.target.kind, scope)
        compare(options.target.seasonNumber, 2)
        compare(Object.keys(options.target.metadata).sort(), ["mediaItemId", "seasonId", "targetKeys"])
        compare(options.target.metadata.mediaItemId, "s1")
        compare(options.target.metadata.seasonId, "season-2")
        compare(options.target.metadata.targetKeys, keys)
        compare(options.targets.length, episodes.length)
        for (var i = 0; i < episodes.length; ++i) {
            var target = options.targets[i]
            compare(target.targetKey, episodes[i].key)
            compare(target.mediaType, "series")
            compare(target.title, episodes[i].title)
            compare(target.state, "pending")
            compare(target.metadata.mediaItemId, "s1")
            compare(target.metadata.libraryEpisodeId, episodes[i].id)
            compare(target.seasonNumber, 2)
            compare(target.episodeNumber, episodes[i].number)
            verify(target.absoluteEpisodeNumber === undefined)
        }
    }

    function test_a_range_is_sent_exactly_as_the_classic_page_sent_it() {
        var page = makeFind()
        var dialog = page.dialog
        dialog.openForSeason()
        shown(dialog)
        mouseClick(inside(dialog, "scopeCard:range"))
        waitForRendering(dialog.contentItem)
        inside(dialog, "rangeFrom").text = "S02E01"
        inside(dialog, "rangeTo").text = "3"
        compare(inside(dialog, "sheetMessage").text, "Searching 2 episodes from Season 2.")
        mouseClick(inside(dialog, "startSearch"))
        compare(apiClient.sent("addMediaToAcquisition"), 1)
        var call = addCall()
        verify(call.ticket !== 0)
        checkSlice(call, "range", [
            { key: "S02E02", id: "ep-2", number: 2, title: "The Night Market" },
            { key: "S02E03", id: "ep-3", number: 3, title: "Lanterns" }
        ])
        compare(page.requestedIds.length, 1)
        compare(page.requestedIds[0], ["ep-2", "ep-3"])
        compare(dialog.selectedRecoveryCount(), 0)                 // the choice is cleared once sent
        gone(dialog)
        apiClient.answer(undefined, call.ticket)
        tryCompare(page.outcomes, "length", 1)
        compare(page.outcomes[0].ok, true)
        compare(page.outcomes[0].words, "Looking for 2 episodes.")
    }

    function test_selected_episodes_are_sent_exactly_as_the_classic_page_sent_them() {
        var page = makeFind()
        var dialog = page.dialog
        dialog.openForSeason()
        shown(dialog)
        mouseClick(inside(dialog, "scopeCard:selected_targets"))
        waitForRendering(dialog.contentItem)
        mouseClick(inside(dialog, "selectClear"))
        waitForRendering(dialog.contentItem)
        mouseClick(child(inside(dialog, "pick:ep-3"), "pickBox"))
        compare(inside(dialog, "selectedCount").text, "1 selected")
        compare(inside(dialog, "sheetMessage").text, "Searching 1 episode from Season 2.")
        mouseClick(inside(dialog, "startSearch"))
        compare(apiClient.sent("addMediaToAcquisition"), 1)
        var call = addCall()
        verify(call.ticket !== 0)
        checkSlice(call, "selected_targets", [
            { key: "S02E03", id: "ep-3", number: 3, title: "Lanterns" }
        ])
        compare(page.requestedIds.length, 1)
        compare(page.requestedIds[0], ["ep-3"])
        compare(dialog.selectedRecoveryCount(), 0)                 // the choice is cleared once sent
        gone(dialog)
        apiClient.answer(undefined, call.ticket)
        tryCompare(page.outcomes, "length", 1)
        compare(page.outcomes[0].words, "Looking for 1 episode.")
    }

    function test_a_request_dropped_by_a_sign_out_is_not_said_as_a_failure() {
        var page = makeFind()
        var dialog = page.dialog
        dialog.openForEpisode(episodes()[1])
        shown(dialog)
        mouseClick(inside(dialog, "startSearch"))
        var ticket = addCall().ticket
        gone(dialog)
        verify(dialog.targetKeyIsPending("S02E02"))
        // the real client ends a ticket this way when the person signs out or changes server
        apiClient.requestFinished(ticket, false, { ticket: ticket, ok: false, requests: 1, failed: 0, failures: [], cancelled: true, notSent: false })
        wait(60)
        compare(page.outcomes.length, 0)
        verify(!dialog.busy)
        verify(!dialog.targetKeyIsPending("S02E02"))               // the episode can be asked for again
        dialog.openForEpisode(episodes()[1])
        shown(dialog)
        verify(inside(dialog, "startSearch").enabled)
    }

    function test_a_request_that_gets_no_answer_is_given_up_on_after_a_minute() {
        var page = makeFind()
        var dialog = page.dialog
        compare(dialog.sending.limit, 60000)                       // the page's own limit
        dialog.sending.limit = 100
        dialog.openForEpisode(episodes()[1])
        shown(dialog)
        mouseClick(inside(dialog, "startSearch"))
        compare(page.requestedIds[0], ["ep-2"])
        tryVerify(function() { return page.outcomes.length === 1 })
        compare(page.outcomes[0].ok, false)
        compare(page.outcomes[0].words, "No answer came. Check whether it happened before you try again.")
        verify(!dialog.busy)
        verify(!dialog.targetKeyIsPending("S02E02"))
    }

    function test_dub_is_asked_for_an_anime_when_chosen() {
        var page = makeFind()
        var dialog = page.dialog
        dialog.kind = "anime"
        dialog.details = ({ id: "s1", title: "Night Market", type: "anime", year: 2021 })
        dialog.openForEpisode(episodes()[1])
        shown(dialog)
        verify(inside(dialog, "audioRow").visible)
        compare(inside(dialog, "sourceBadge").text, "Nyaa")
        mouseClick(inside(dialog, "audio:dub"))
        mouseClick(inside(dialog, "startSearch"))
        var call = addCall()
        compare(call.args[0], "anime")
        verify(call.args[1].externalIds === undefined)
        compare(call.args[2].sourceProviderId, "p9")
        compare(call.args[2].targets[0].mediaType, "anime")
        compare(call.args[2].animeAudioPreference.mode, "prefer_dub")
        compare(call.args[2].animeAudioPreference.language, "en")
    }

    function test_it_cannot_be_sent_twice_while_the_request_is_out() {
        var page = makeFind()
        var dialog = page.dialog
        var more = episodes()
        more.push(episode("ep-5", 5, "Paper Moon", { acquisition: { state: "failed", label: "", message: "", action: "try_again" } }))
        dialog.episodes = more
        dialog.openForEpisode(more[1])
        shown(dialog)
        var start = inside(dialog, "startSearch")
        mouseClick(start)
        verify(!start.enabled)
        dialog.submitAcquisitionSheet()                            // a second press does nothing
        compare(apiClient.sent("addMediaToAcquisition"), 1)
        gone(dialog)
        // opened again for another episode while the first request is out
        dialog.openForEpisode(more[4])
        shown(dialog)
        compare(inside(dialog, "startSearch").text, "Requesting...")
        verify(!inside(dialog, "startSearch").enabled)
        verify(!inside(dialog, "cancelSearch").enabled)
        mouseClick(inside(dialog, "startSearch"))
        dialog.submitAcquisitionSheet()
        compare(apiClient.sent("addMediaToAcquisition"), 1)
        compare(page.requestedIds.length, 1)
        // the episode asked for is being searched for, so it cannot be asked for again meanwhile
        compare(child(inside(dialog, "scopeCard:season"), "scopeDetail").text, "2 episodes")
        apiClient.answer(undefined, addCall().ticket)
        tryVerify(function() { return inside(dialog, "startSearch").enabled })
        compare(inside(dialog, "startSearch").text, "Start search")
    }

    function test_a_failure_is_said_and_the_episodes_can_be_asked_for_again() {
        var page = makeFind()
        var dialog = page.dialog
        dialog.openForEpisode(episodes()[1])
        shown(dialog)
        mouseClick(inside(dialog, "startSearch"))
        gone(dialog)
        dialog.openForEpisode(episodes()[1])                       // being searched for: does not open
        wait(60)
        verify(!dialog.visible)
        apiClient.answer("Connection refused", addCall().ticket)
        tryCompare(page.outcomes, "length", 1)
        compare(page.outcomes[0].ok, false)
        compare(page.outcomes[0].words, "Could not ask for them. The server did not answer.")
        dialog.openForEpisode(episodes()[1])
        shown(dialog)
        verify(inside(dialog, "startSearch").enabled)
    }

    function test_after_a_good_answer_the_next_episode_list_says_what_the_server_says() {
        var page = makeFind()
        var dialog = page.dialog
        dialog.openForEpisode(episodes()[1])
        shown(dialog)
        mouseClick(inside(dialog, "startSearch"))
        gone(dialog)
        apiClient.answer(undefined, addCall().ticket)
        tryCompare(page.outcomes, "length", 1)
        verify(dialog.targetKeyIsPending("S02E02"))
        dialog.episodes = episodes()                               // the page hands in the new list
        verify(!dialog.targetKeyIsPending("S02E02"))
    }

    function test_another_screens_add_result_is_not_taken_for_its_own() {
        var page = makeFind()
        var dialog = page.dialog
        dialog.openForEpisode(episodes()[1])
        shown(dialog)
        mouseClick(inside(dialog, "startSearch"))
        var own = addCall().ticket
        // another screen asks for something and its answer comes first
        var other = apiClient.beginRequestTicket()
        apiClient.addMediaToAcquisition("movie", { title: "Elsewhere" }, { requestMode: "one_shot" })
        apiClient.endRequestTicket(other)
        apiClient.says({ mediaAddResult: { nativeAcquisition: true, requestMode: "one_shot", requestScope: "episode" } })
        apiClient.mediaAddLoading = true
        apiClient.mediaAddLoading = false
        apiClient.answer(undefined, other)
        wait(60)
        compare(page.outcomes.length, 0)
        verify(dialog.busy)
        apiClient.answer("Connection refused", own)
        tryCompare(page.outcomes, "length", 1)
        compare(page.outcomes[0].ok, false)
    }

    // ---- Fix Match ----

    function entry() { return { id: "r1", media_file_id: "f1", status: "pending" } }
    function detail(id) {
        return {
            id: id || "r1",
            current_match: { title: "Quiet Orbit", kind: "movie" },
            candidates: { candidates: [
                { title: "Quiet Orbit", year: 2021, ids: { tmdb: "555", imdb: "tt01" }, provider: "tmdb" },
                { title: "No Ids", year: 1999 }
            ] }
        }
    }
    function makeFix() {
        var page = createTemporaryObject(fixPage, host)
        verify(page !== null)
        waitForRendering(page)
        return page
    }

    function test_fix_match_asks_for_the_detail_and_lists_the_candidates() {
        var page = makeFix()
        var dialog = page.dialog
        dialog.openForEntry(entry())
        compare(apiClient.sent("fetchReviewQueueDetail"), 1)
        compare(apiClient.last("fetchReviewQueueDetail").args[0], "r1")
        shown(dialog)
        compare(inside(dialog, "fixMatchTitle").text, "Fix Match")
        // until the detail comes it says nothing about the match, only that it is loading
        compare(inside(dialog, "currentMatch").text, "")
        verify(inside(dialog, "noCandidates").visible)
        compare(inside(dialog, "noCandidates").text, "Loading the matches…")
        apiClient.reviewDetailReceived(detail("r2"))              // about another entry: not taken
        compare(inside(dialog, "currentMatch").text, "")
        compare(inside(dialog, "noCandidates").text, "Loading the matches…")
        apiClient.reviewDetailReceived(detail())
        apiClient.answer(undefined, apiClient.ticketOf("fetchReviewQueueDetail"))
        compare(inside(dialog, "currentMatch").text, "Quiet Orbit (movie)")
        verify(!inside(dialog, "noCandidates").visible)
        var first = inside(dialog, "candidate:0")
        compare(child(first, "candidateTitle").text, "Quiet Orbit (2021)")
        compare(child(first, "candidateIds").text, "IMDb tt01 • TMDB 555")
        compare(child(first, "candidateSource").text, "Source: tmdb")
        verify(child(first, "applyMatch").enabled)
        verify(!child(inside(dialog, "candidate:1"), "applyMatch").enabled)   // nothing to send
        compare(inside(dialog, "fixMatchMessage").text, "")
    }

    function test_apply_sends_once_and_says_it_worked() {
        var page = makeFix()
        var dialog = page.dialog
        dialog.openForEntry(entry())
        shown(dialog)
        apiClient.reviewDetailReceived(detail())
        apiClient.answer(undefined, apiClient.ticketOf("fetchReviewQueueDetail"))
        waitForRendering(dialog.contentItem)
        var apply = child(inside(dialog, "candidate:0"), "applyMatch")
        mouseClick(apply)
        mouseClick(apply)
        dialog.apply(detail().candidates.candidates[0])
        compare(apiClient.sent("applyReviewMatch"), 1)
        var call = apiClient.last("applyReviewMatch")
        verify(call.ticket !== 0)
        compare(call.args[0], "r1")
        compare(call.args[1], "movie")
        compare(Object.keys(call.args[2]).sort(), ["imdb", "tmdb"])
        compare(call.args[2].imdb, "tt01")
        compare(call.args[2].tmdb, "555")
        compare(call.args[3], "")
        verify(!apply.enabled)
        compare(page.appliedCount, 0)
        apiClient.answer(undefined, call.ticket)
        tryCompare(page, "appliedCount", 1)
        compare(inside(dialog, "fixMatchMessage").text, "Match applied.")
        verify(apply.enabled)
        verify(dialog.visible)                                     // it stays open, as before
    }

    function test_a_failed_apply_is_said_in_the_dialog() {
        var page = makeFix()
        var dialog = page.dialog
        dialog.openForEntry(entry())
        shown(dialog)
        apiClient.reviewDetailReceived(detail())
        apiClient.answer(undefined, apiClient.ticketOf("fetchReviewQueueDetail"))
        waitForRendering(dialog.contentItem)
        mouseClick(child(inside(dialog, "candidate:0"), "applyMatch"))
        apiClient.answer("Connection refused", apiClient.ticketOf("applyReviewMatch"))
        tryCompare(inside(dialog, "fixMatchMessage"), "text", "Request failed. The server did not answer.")
        compare(page.appliedCount, 0)
    }

    function test_a_failed_detail_is_said_in_the_dialog() {
        var page = makeFix()
        var dialog = page.dialog
        dialog.openForEntry(entry())
        shown(dialog)
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchReviewQueueDetail"))
        tryCompare(inside(dialog, "detailFailureWords"), "text", "Could not load the matches. The server did not answer.")
        verify(inside(dialog, "detailFailure").visible)
        verify(!inside(dialog, "noCandidates").visible)            // not "No candidates available."
        compare(inside(dialog, "currentMatch").text, "")           // not "Unmatched"
        // "Try again" asks for the same detail again
        waitForRendering(dialog.contentItem)
        mouseClick(inside(dialog, "retryDetail"))
        compare(apiClient.sent("fetchReviewQueueDetail"), 2)
        compare(apiClient.last("fetchReviewQueueDetail").args[0], "r1")
        verify(!inside(dialog, "detailFailure").visible)
        compare(inside(dialog, "noCandidates").text, "Loading the matches…")
        apiClient.reviewDetailReceived(detail())
        apiClient.answer(undefined, apiClient.ticketOf("fetchReviewQueueDetail"))
        compare(inside(dialog, "currentMatch").text, "Quiet Orbit (movie)")
        verify(!inside(dialog, "noCandidates").visible)
    }

    function test_a_detail_that_never_comes_is_given_up_on() {
        var page = makeFix()
        var dialog = page.dialog
        compare(dialog.detailLimit, 60000)
        dialog.detailLimit = 100
        dialog.openForEntry(entry())
        shown(dialog)
        compare(inside(dialog, "noCandidates").text, "Loading the matches…")
        tryCompare(inside(dialog, "detailFailureWords"), "text", "Could not load the matches. The server did not answer.")
        verify(inside(dialog, "detailFailure").visible)
        verify(!inside(dialog, "noCandidates").visible)
        compare(inside(dialog, "currentMatch").text, "")
        compare(apiClient.sent("fetchReviewQueueDetail"), 1)       // nothing more until asked
        waitForRendering(dialog.contentItem)
        mouseClick(inside(dialog, "retryDetail"))
        compare(apiClient.sent("fetchReviewQueueDetail"), 2)
        compare(inside(dialog, "noCandidates").text, "Loading the matches…")
    }
}
