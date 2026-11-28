import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/find" as Find
import "support" as Support

// The store behind the sheet "Add <title>", alone, on the stand-in client: when the list of
// seasons and episodes is asked for and which answer is taken, its states and words, the
// choices the answer allows, the ticks and how long they are kept, the summary and the blue
// button, exactly what the add sends for each choice, and what its answer means. The client is
// used unkindly on purpose: ends come a turn after their answer, the same add answered twice
// says nothing, another add's answer can land in the same turn, an older load can fail after a
// newer one was sent, the list is emptied before every request, and a sign-out cuts things off.
TestCase {
    id: testCase
    name: "GlasshouseScopeStore"
    when: windowShown

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // A fresh client, the store and the blue button's Ask, as a page holds them.
    Component {
        id: rigMaker
        Item {
            property alias client: apiClient
            property alias store: scope
            property alias adding: adding
            Support.FindClient { id: apiClient }
            Find.ScopeStore { id: scope; loadLimit: 200 }
            Glasshouse.Ask {
                id: adding
                failWords: scope.addFailWords
                onFinished: function(ok, result) { scope.addEnded(ok, result) }
            }
        }
    }

    property var rig: null
    property var client: null
    property var store: null
    property var adding: null

    SignalSpy { id: addedSpy; signalName: "added" }
    SignalSpy { id: resetSpy; signalName: "modelReset" }
    SignalSpy { id: choicesSpy; signalName: "choicesChanged" }
    SignalSpy { id: seasonsSpy; signalName: "seasonsChanged" }
    SignalSpy { id: sourcesSpy; signalName: "sourceChoicesChanged" }
    SignalSpy { id: blockersSpy; signalName: "blockersChanged" }

    function init() {
        rig = createTemporaryObject(rigMaker, host)
        client = rig.client
        store = rig.store
        adding = rig.adding
        addedSpy.clear()
        addedSpy.target = store
        resetSpy.clear()
        resetSpy.target = store.episodes
    }

    // ---- the shapes: a search result as the page holds it, and the server's list ----

    function lantern() {
        return { title: "Lantern Bay", year: 2020, kind: "series", overview: "A harbour town keeps its lighthouse.",
                 externalIds: { tvdbSeries: "81189", imdb: "tt0903747" }, providerId: "sonarr-1" }
    }
    function sources() {
        return [{ id: "src-1", label: "Torrentio (torrentio)" }, { id: "src-2", label: "Comet" }]
    }
    function pad(n) { return n < 10 ? "0" + n : String(n) }
    function ep(s, e, abs, title, air) {
        return { targetKey: "S" + pad(s) + "E" + pad(e), seasonNumber: s, episodeNumber: e, absoluteEpisodeNumber: abs,
                 title: title, airDate: air, thumbnailUrl: null, overview: null, runtimeMinutes: 45 }
    }
    function seasonOne() {
        return { seasonNumber: 1, episodeCount: 3, episodes: [
            ep(1, 1, 1, "Arrival", "2020-03-01"), ep(1, 2, 2, "Tide Tables", "2020-03-08"), ep(1, 3, 3, "Breakwater", "2020-03-15")] }
    }
    function seasonTwo() {
        var names = ["Low Water", "The Keeper's Log", "Foghorn", "Night Ferry", "Salt Lines", "The Light Goes Out",
                     "Harbour Fair", "Last Lamp"]
        var days = ["2021-03-04", "2021-03-11", "2021-03-18", "2021-03-25", "2021-04-01", "2021-04-08", "2021-04-15", "2021-04-22"]
        var episodes = []
        for (var i = 0; i < names.length; ++i) {
            episodes.push(ep(2, i + 1, i + 4, names[i], days[i]))
        }
        return { seasonNumber: 2, episodeCount: 8, episodes: episodes }
    }
    function seasonThree() {
        return { seasonNumber: 3, episodeCount: 2, episodes: [ep(3, 1, 12, "New Light", "2022-05-01"), ep(3, 2, 13, null, null)] }
    }
    function preview(change) {
        return Object.assign({
            media: { kind: "series", title: "Lantern Bay", year: 2020,
                     externalIds: { tvdbSeries: "81189", tvdb: "81189", imdb: "tt0903747" }, aliases: [] },
            capabilities: { entireTitle: true, seasons: true, episodeRange: true, selectedEpisodes: true, animeArcs: false },
            seasons: [seasonOne(), seasonTwo(), seasonThree()],
            arcs: [],
            blockers: []
        }, change || ({}))
    }
    function moonlit(title) {
        return { title: title || "Moonlit Relay", year: 2023, kind: "anime", externalIds: { anilist: "153288" } }
    }
    function animePreview(title, seasons) {
        var episodes = []
        for (var i = 1; i <= 24; ++i) {
            episodes.push(ep(1, i, i, "Leg " + i, "2023-01-" + pad(Math.min(28, i))))
        }
        return {
            media: { kind: "anime", title: title || "Moonlit Relay", year: 2023, externalIds: { anilist: "153288" }, aliases: [] },
            capabilities: { entireTitle: true, seasons: true, episodeRange: true, selectedEpisodes: true, animeArcs: false },
            seasons: seasons || [{ seasonNumber: 1, episodeCount: 24, episodes: episodes }],
            arcs: [],
            blockers: []
        }
    }

    function openLantern() {
        store.active = true
        store.open("series", lantern(), "src-1", sources(), "tv:81189")
    }
    function answered(answer) {
        openLantern()
        client.previewArrives(answer || preview())
        client.turn()
    }
    function ready(answer) {
        answered(answer)
        compare(store.phase, "ready")
    }
    function rowOf(key) {
        var at = store.episodes.indexOfKey(key)
        return at >= 0 ? store.episodes.get(at) : null
    }
    function ids(list) {
        return list.map(function(one) { return one.id })
    }
    function json(value) { return client.canonical(value) }
    function scopedAnswer(id) {
        return { accepted: true, subscriptionId: id || "sub-1", requestMode: "one_shot", requestOrigin: "find_media",
                 requestScope: "season", targetCount: 8, status: "queued" }
    }
    function addNow() {
        verify(adding.run(function() { store.add() }))
    }

    // ---- asking for the list ----

    function test_opening_asks_once_under_its_own_ticket_and_sends_what_today_sends() {
        openLantern()
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 1)
        var request = client.lastRequest("preview")
        verify(request.ticket !== 0, "the load is under a ticket of the store's own")
        compare(json(request.body), json({
            mediaType: "series", providerId: "src-1",
            result: { title: "Lantern Bay", year: 2020, kind: "series", overview: "A harbour town keeps its lighthouse.",
                      externalIds: { tvdbSeries: "81189", imdb: "tt0903747" }, providerId: "sonarr-1" }
        }))
        compare(store.phase, "loading")
        compare(store.loadingWords, "Loading the episodes…")
        compare(store.heading, "Add Lantern Bay")
        compare(store.subWords, "TV show  ·  2020")
        verify(!store.canAdd)
        compare(store.buttonWords, "Add")

        client.previewArrives(preview())
        compare(store.phase, "loading", "nothing is taken before the store's own ticket ends")
        client.turn()
        compare(store.phase, "ready")
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 1)
    }

    function test_nothing_is_asked_while_hidden_and_what_was_owed_is_asked_once_shown() {
        store.active = false
        store.open("series", lantern(), "src-1", sources(), "tv:81189")
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 0)
        compare(store.phase, "loading")
        store.active = true
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 1)
        store.active = false
        store.active = true
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 1, "asked once, not on every showing")

        // An answer that comes while the page is hidden is still taken.
        store.active = false
        client.previewArrives(preview())
        client.turn()
        compare(store.phase, "ready")
    }

    function test_what_the_client_held_before_the_store_asked_is_not_shown() {
        client.fetchFindMediaScopePreview("series", lantern(), "src-1")
        client.previewArrives(preview())
        client.turn()
        verify(client.mediaScopePreview.seasons !== undefined)
        openLantern()
        compare(store.phase, "loading")
        compare(store.episodes.count, 0)
    }

    // Nothing else in the new look asks for this list, and the client drops the answers of all
    // but its newest request; a list of another kind is still not this sheet's.
    function test_a_list_of_another_kind_is_not_taken() {
        openLantern()
        var mine = client.lastRequest("preview").id
        client.fetchFindMediaScopePreview("movie", { title: "Copper Sky", year: 2024 }, "src-1")
        var theirs = client.lastRequest("preview").id
        client.previewArrives(preview({ media: { kind: "movie", title: "Copper Sky", year: 2024 }, seasons: [] }), theirs)
        client.previewArrives(preview(), mine)
        client.turn()
        compare(store.phase, "loading", "a film's list is not this sheet's")
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 3, "the store asks once more")
        client.previewArrives(preview())
        client.turn()
        compare(store.phase, "ready")
        compare(store.heading, "Add Lantern Bay")
    }

    // The server writes the title's ids its own way (for anime, the ids of the season chain's
    // root): the list held when the store's own ticket ends is its list, whatever its ids and
    // title say.
    function test_the_list_the_store_s_own_ticket_ends_with_is_taken_whatever_its_ids() {
        store.active = true
        store.open("anime", { title: "Moonlit Relay 2nd Season", year: 2024, kind: "anime",
                              externalIds: { anilist: "153288", mal: "1" } }, "src-1", sources(), "anime:153288")
        var answer = animePreview("Moonlit Relay")
        answer.media.externalIds = { anilist: "100", mal: "2" }
        client.previewArrives(answer)
        client.turn()
        compare(store.phase, "ready")
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 1, "asked once")

        store.close()
        var asked = lantern()
        asked.externalIds = { imdb: "tt7000001", tvdbSeries: "400100" }
        store.open("series", asked, "src-1", sources(), "tv:81189")
        client.previewArrives(preview({ media: { kind: "series", title: "Lantern Bay", year: 2020,
                                                 externalIds: { imdb: "tt7999999", tvdb: "81189" } } }))
        client.turn()
        compare(store.phase, "ready", "other ids: still the list this sheet asked for")
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 2)
    }

    function test_a_load_whose_answer_is_dropped_twice_says_it_could_not_load() {
        openLantern()
        client.fetchFindMediaScopePreview("series", lantern(), "src-1")      // empties the list again
        client.previewArrives(preview(), client.requests[0].id)
        client.turn()
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 3)
        client.fetchFindMediaScopePreview("series", lantern(), "src-1")
        client.previewArrives(preview(), client.requests[2].id)
        client.turn()
        compare(store.phase, "failed")
        compare(store.loadFailedWords, "Could not load the episodes.")
        compare(store.loadReason, "")
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 4, "no third ask by itself")
    }

    function test_an_older_load_s_failure_does_not_touch_the_newer_one() {
        openLantern()
        var older = client.lastRequest("preview").id
        tryCompare(store, "phase", "failed", 2000)
        verify(store.reload())
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 2)
        // The load given up on fails late.
        client.previewFails("Connection refused", older, { status: 0 })
        client.turn()
        compare(store.phase, "loading")
        verify(store.reloading)
        client.previewArrives(preview())
        client.turn()
        compare(store.phase, "ready")
        verify(store.canAdd)
    }

    // One list at a time: "Try again" and "Downloads through" ask nothing while one is out, and
    // the store says one is out in every phase, so the pressed control can show it is busy.
    function test_a_list_is_not_asked_for_again_while_one_is_out() {
        answered(preview({ seasons: [], blockers: [{ code: "metadata_unavailable", message: "x", detail: null }] }))
        compare(store.phase, "blocked")
        verify(!store.reloading)
        verify(store.reload())
        verify(store.reloading, "blocked, and a list is out")
        compare(store.phase, "blocked")
        verify(!store.reload(), "a second press while it runs does nothing")
        verify(!store.setSource("src-2"))
        compare(store.sourceId, "src-1")
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 2)
        client.previewArrives(preview())
        client.turn()
        compare(store.phase, "ready")
        verify(!store.reloading)

        // While the first list is out, and while "Could not load" holds a list.
        store.close()
        openLantern()
        verify(store.reloading)
        compare(store.phase, "loading")
        verify(!store.reload())
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 3)
        client.previewArrives(preview())
        client.turn()
        verify(store.setSource("src-2"))
        verify(!store.setSource("src-1"))
        client.previewFails("Connection refused", undefined, { status: 0 })
        client.turn()
        compare(store.phase, "failed")
        verify(!store.reloading)
        verify(store.reload())
        verify(store.reloading)
        verify(!store.reload())
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 5)
    }

    function test_a_failed_load_says_why_and_try_again_asks_again() {
        openLantern()
        client.previewFails("Connection refused", undefined, { status: 0 })
        client.turn()
        compare(store.phase, "failed")
        compare(store.loadFailedWords, "Could not load the episodes.")
        compare(store.loadReason, "The server did not answer.")
        compare(store.tryAgainWords, "Try again")
        verify(!store.canAdd)
        verify(store.reload())
        compare(store.phase, "loading")
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 2)
        client.previewArrives(preview())
        client.turn()
        compare(store.phase, "ready")
    }

    function test_an_answer_that_cannot_be_read() {
        openLantern()
        client.oddAnswer("preview")
        client.turn()
        compare(store.phase, "failed")
        compare(store.loadReason, "The server's answer could not be read.")
        store.reload()
        client.garbledAnswer("preview")
        client.turn()
        compare(store.loadReason, "The server's answer could not be read.")
    }

    function test_a_load_that_never_answers_gives_up_and_a_late_answer_is_left() {
        openLantern()
        tryCompare(store, "phase", "failed", 2000)
        compare(store.loadReason, "The server did not answer.")
        client.previewArrives(preview())
        client.turn()
        compare(store.phase, "failed", "the answer to a load given up on is not this sheet's any more")
    }

    // ---- why it cannot be added ----

    function test_each_reason_from_the_server_in_plain_words() {
        var cases = [
            ["missing_metadata_credentials", "Elixir needs its TV listings key to list episodes.", "settings", "Open Settings"],
            ["source_provider_unavailable", "Nothing can download episodes yet.", "addons", "Open Add-ons"],
            ["missing_provider", "Nothing can download episodes yet.", "addons", "Open Add-ons"],
            ["ambiguous_identity", "Elixir could not tell which show this is.", "", ""],
            ["metadata_unavailable", "The episode list could not be fetched just now.", "retry", "Try again"],
            ["quota_exceeded", "“The metadata quota is used up.”", "", ""]
        ]
        for (var i = 0; i < cases.length; ++i) {
            answered(preview({ seasons: [], capabilities: { entireTitle: true, seasons: false, episodeRange: false, selectedEpisodes: false },
                            blockers: [{ code: cases[i][0], message: cases[i][0] === "quota_exceeded" ? "The metadata quota is used up." : "x", detail: null }] }))
            compare(store.phase, "blocked", cases[i][0])
            compare(store.blockerWords, cases[i][1], cases[i][0])
            compare(store.blockerAction, cases[i][2], cases[i][0])
            compare(store.blockerActionWords, cases[i][3], cases[i][0])
            verify(!store.canAdd)
            compare(store.summaryWords, "")
            store.close()
        }
    }

    function test_two_reasons_that_say_the_same_are_said_once() {
        answered(preview({ seasons: [], blockers: [
            { code: "missing_provider", message: "No source.", detail: null },
            { code: "source_provider_unavailable", message: "Not ready.", detail: null },
            { code: "missing_metadata_credentials", message: "No key.", detail: null }] }))
        compare(store.blockers.length, 2)
        compare(store.blockers[0].words, "Nothing can download episodes yet.")
        compare(store.blockers[1].words, "Elixir needs its TV listings key to list episodes.")
    }

    function test_with_nothing_to_download_through_it_cannot_be_added() {
        store.active = true
        store.open("series", lantern(), "", [], "tv:81189")
        compare(client.lastRequest("preview").body.providerId, undefined, "asked with no source, as today")
        client.previewArrives(preview())
        client.turn()
        compare(store.phase, "blocked")
        compare(store.blockerWords, "Nothing can download episodes yet.")
        compare(store.blockerAction, "addons")
        verify(!store.canAdd)
        verify(!store.add())
        compare(client.sentTo("/api/v1/find-media/scoped-add"), 0)
    }

    function test_a_show_with_no_episodes_listed() {
        answered(preview({ seasons: [], capabilities: { entireTitle: true, seasons: false, episodeRange: false, selectedEpisodes: false } }))
        compare(store.phase, "empty")
        compare(store.emptyWords, "Elixir found no episodes of this show to add yet.")
        verify(!store.canAdd)
    }

    // ---- the choices ----

    function test_the_choices_a_show_with_three_seasons_allows() {
        ready()
        compare(ids(store.choices), ["whole", "season", "some", "run"])
        compare(store.choices[0].title, "The whole show")
        compare(store.choices[0].detail, "13 episodes, once")
        compare(store.choices[1].title, "One season")
        compare(store.choices[1].detail, "Season 1  ·  3 episodes")
        compare(store.choices[2].title, "Some episodes")
        compare(store.choices[2].detail, "Tick the ones you want")
        compare(store.choices[3].title, "A run of episodes")
        compare(store.choices[3].detail, "From one episode to another")
        compare(store.how, "season", "one season is chosen first, as today")
        compare(store.season, 1)
        compare(store.seasons.map(function(one) { return one.text }), ["Season 1", "Season 2", "Season 3"])
        verify(store.showSeasons)
        verify(store.showSources)
        compare(store.sourceChoices.map(function(one) { return one.text }), ["Torrentio", "Comet"])
        compare(store.sourceWords, "Downloads through")
        verify(!store.showDub)
    }

    function test_choices_the_answer_turns_off_are_not_shown() {
        ready(preview({ capabilities: { entireTitle: false, seasons: true, episodeRange: false, selectedEpisodes: true } }))
        compare(ids(store.choices), ["season", "some"])
        verify(!store.choose("whole"))
        verify(!store.choose("run"))
        compare(store.how, "season")
    }

    function test_one_season_alone_is_the_whole_show() {
        ready(preview({ seasons: [seasonTwo()] }))
        compare(ids(store.choices), ["whole", "some", "run"])
        compare(store.how, "whole")
        verify(!store.showSeasons)
        compare(store.season, 2)
    }

    function test_the_whole_show() {
        ready()
        verify(store.choose("whole"))
        verify(!store.showSeasons)
        compare(store.summaryWords, "All 13 episodes, once. New episodes are not added.")
        verify(!store.summaryOff)
        compare(store.buttonWords, "Add the whole show")
        verify(store.canAdd)
        addNow()
        var body = client.lastRequest("addScoped").body
        compare(json(body), json({
            providerId: "src-1", mediaType: "series",
            result: { title: "Lantern Bay", year: 2020, kind: "series", overview: "A harbour town keeps its lighthouse.",
                      externalIds: { tvdbSeries: "81189", imdb: "tt0903747" }, providerId: "sonarr-1" },
            scope: { type: "entire_title" }
        }))
        compare(client.calls[client.calls.length - 1].args[4], "", "no way of downloading is named, as today")
    }

    function test_one_season() {
        ready()
        store.chooseSeason(2)
        compare(store.choices[1].detail, "Season 2  ·  8 episodes")
        compare(store.summaryWords, "8 episodes: all of Season 2.")
        compare(store.buttonWords, "Add Season 2")
        addNow()
        compare(json(client.lastRequest("addScoped").body.scope), json({ type: "season", seasonNumber: 2 }))
        verify(!store.chooseSeason(7), "a season the list does not hold")
        compare(store.season, 2)
    }

    function test_the_episodes_of_the_season_as_rows() {
        ready()
        store.choose("some")
        store.chooseSeason(2)
        compare(store.episodes.count, 8)
        compare(store.episodes.get(0).key, "S02E01")
        compare(store.episodes.get(0).number, "1")
        compare(store.episodes.get(0).title, "Low Water")
        compare(store.episodes.get(0).airWords, "Mar 4, 2021")
        compare(store.episodes.get(0).ticked, false)
        store.chooseSeason(3)
        compare(store.episodes.count, 2)
        compare(store.episodes.get(1).title, "Episode 2", "an episode with no name")
        compare(store.episodes.get(1).airWords, "")
    }

    function test_ticks_are_kept_across_seasons_a_reload_and_a_change_of_source() {
        ready()
        store.choose("some")
        compare(store.summaryWords, "Tick at least one episode.")
        verify(store.summaryOff)
        verify(!store.canAdd)
        compare(store.buttonWords, "Add episodes")

        store.setTicked("S01E01", true)
        store.setTicked("S01E02", true)
        store.chooseSeason(2)
        var resets = resetSpy.count
        store.setTicked("S02E01", true)
        store.setTicked("S02E02", true)
        store.setTicked("S02E05", true)
        compare(resetSpy.count, resets, "a tick changes its row in place")
        verify(rowOf("S02E05").ticked)
        verify(!rowOf("S02E03").ticked)
        compare(store.tickedWords, "5 ticked")
        compare(store.allInSeasonWords, "All in Season 2")
        compare(store.noneWords, "None")
        compare(store.summaryWords, "5 episodes: 2 from Season 1, 3 from Season 2.")
        verify(!store.summaryOff)
        compare(store.buttonWords, "Add 5 episodes")

        // Another source: the list is emptied by the client and asked for again; the ticks stay.
        store.setSource("src-2")
        compare(store.tickedWords, "5 ticked")
        var answer = preview()
        answer.seasons[1].episodes.splice(4, 1)            // S02E05 is no longer listed
        client.previewArrives(answer)
        client.turn()
        compare(store.tickedWords, "4 ticked")
        compare(store.noticeWords, "1 ticked episode is no longer listed.")
        compare(store.summaryWords, "4 episodes: 2 from Season 1, 2 from Season 2.")

        // Said once.
        store.reload()
        client.previewArrives(answer)
        client.turn()
        compare(store.noticeWords, "")
        compare(store.tickedWords, "4 ticked")
        compare(store.season, 2, "the season chosen is kept")
        compare(store.how, "some")

        addNow()
        compare(json(client.lastRequest("addScoped").body.scope),
                json({ type: "selected_targets", targetKeys: ["S01E01", "S01E02", "S02E01", "S02E02"] }))
        compare(client.lastRequest("addScoped").body.providerId, "src-2")
    }

    function test_ticks_of_one_season_and_of_a_one_season_show() {
        ready()
        store.choose("some")
        store.chooseSeason(2)
        store.setTicked("S02E03", true)
        compare(store.summaryWords, "1 episode from Season 2.")
        compare(store.buttonWords, "Add 1 episode")
        store.close()
        ready(preview({ seasons: [seasonTwo()] }))
        store.choose("some")
        store.setTicked("S02E03", true)
        store.setTicked("S02E04", true)
        compare(store.summaryWords, "2 episodes.")
    }

    function test_all_in_season_adds_and_none_takes_only_that_season() {
        ready()
        store.choose("some")
        store.setTicked("S01E03", true)
        store.chooseSeason(2)
        store.tickAllInSeason()
        compare(store.tickedWords, "9 ticked", "the season is added to what was ticked")
        verify(rowOf("S02E08").ticked)
        store.tickNone()
        compare(store.tickedWords, "1 ticked", "None unticks the season shown")
        verify(!rowOf("S02E01").ticked)
        store.chooseSeason(1)
        verify(rowOf("S01E03").ticked)
    }

    function test_a_tick_on_an_episode_not_listed_is_refused() {
        ready()
        store.choose("some")
        verify(!store.setTicked("S09E09", true))
        compare(store.tickedWords, "0 ticked")
    }

    function test_a_run_of_episodes_read_as_today() {
        ready()
        store.choose("run")
        store.chooseSeason(2)
        compare(store.fromWords, "From")
        compare(store.toWords, "To")
        compare(store.runHintWords, "Episode numbers, like 3 and 8.")
        compare(store.summaryWords, "Type the first and last episode.")
        verify(store.summaryOff)
        store.setRunFrom("3")
        compare(store.summaryWords, "Type the first and last episode.")
        store.setRunTo("8")
        compare(store.summaryWords, "6 episodes: 3 to 8 of Season 2.")
        compare(store.buttonWords, "Add 6 episodes")
        addNow()
        compare(json(client.lastRequest("addScoped").body.scope), json({
            type: "range", targetKeys: ["S02E03", "S02E04", "S02E05", "S02E06", "S02E07", "S02E08"],
            seasonNumber: 2, episodeStart: 3, episodeEnd: 8 }))
        client.addAnswers(scopedAnswer())
        client.turn()
        store.open("series", lantern(), "src-1", sources(), "tv:81189")
        client.previewArrives(preview())
        client.turn()

        // Backwards: the same episodes, the bounds sent low then high.
        compare(store.how, "run")
        store.setRunFrom("8")
        store.setRunTo("E3")
        compare(store.summaryWords, "6 episodes: 3 to 8 of Season 2.")
        var scope = store.scopeNow()
        compare(scope.episodeStart, 3)
        compare(scope.episodeEnd, 8)

        // A season named in the words picks the episodes, and is the season sent, whatever
        // season is shown: the server writes "S01E02-S01E03 requested" from it.
        store.setRunFrom("s01e02")
        store.setRunTo("S01E03")
        compare(store.summaryWords, "2 episodes: 2 to 3 of Season 1.")
        compare(json(store.scopeNow()), json({ type: "range", targetKeys: ["S01E02", "S01E03"], seasonNumber: 1,
                                                 episodeStart: 2, episodeEnd: 3 }))
        store.setRunFrom("S1E1")
        store.setRunTo("2")
        compare(json(store.scopeNow()), json({ type: "range", targetKeys: ["S01E01", "S01E02"], seasonNumber: 1,
                                                 episodeStart: 1, episodeEnd: 2 }))

        // Numbers counted from the first episode of the show: no season is sent, as the run is
        // in none (the server then writes "Episodes 3-5 requested").
        store.setRunFrom("A3")
        store.setRunTo("A5")
        compare(store.summaryWords, "3 episodes: 3 to 5, counted from the first episode.")
        compare(json(store.scopeNow()), json({ type: "range", targetKeys: ["S01E03", "S02E01", "S02E02"],
                                                 absoluteEpisodeStart: 3, absoluteEpisodeEnd: 5 }))

        store.setRunFrom("3")
        store.setRunTo("x")
        compare(store.summaryWords, "Type episode numbers, like 3 and 8.")
        verify(!store.canAdd)
        store.setRunFrom("30")
        store.setRunTo("40")
        compare(store.summaryWords, "No episode of Season 2 is numbered 30 to 40. Season 2 has 8 episodes.")
        verify(!store.canAdd)
        store.setRunFrom("S01E01")
        store.setRunTo("S02E02")
        compare(store.summaryWords, "A run stays in one season.")
        verify(!store.canAdd)
    }

    function test_anime_a_run_and_an_english_dub() {
        store.active = true
        store.open("anime", moonlit(), "src-1", sources(), "anime:153288")
        compare(store.subWords, "Anime  ·  2023")
        client.previewArrives(animePreview())
        client.turn()
        compare(ids(store.choices), ["whole", "some", "run"])
        compare(store.choices[0].detail, "24 episodes, once")
        verify(store.showDub)
        compare(store.dubWords, "Prefer an English dub")
        verify(!store.dub)
        store.choose("run")
        store.setRunFrom("13")
        store.setRunTo("24")
        compare(store.summaryWords, "12 episodes: 13 to 24.")
        compare(store.buttonWords, "Add 12 episodes")
        store.setDub(true)
        addNow()
        var call = client.calls[client.calls.length - 1]
        compare(call.name, "addScopedMediaFromFind")
        compare(call.args[0], "anime")
        compare(json(call.args[5]), json({ mode: "prefer_dub", language: "en" }))
        compare(json(client.lastRequest("addScoped").body.animeAudioPreference), json({ mode: "prefer_dub", language: "en" }))
        compare(client.lastRequest("addScoped").body.scope.seasonNumber, 1)
    }

    function test_no_dub_is_sent_unless_ticked_or_for_a_show() {
        store.active = true
        store.open("anime", moonlit(), "src-1", sources(), "anime:153288")
        client.previewArrives(animePreview())
        client.turn()
        addNow()
        compare(json(client.calls[client.calls.length - 1].args[5]), json({}))
        compare(client.lastRequest("addScoped").body.animeAudioPreference, undefined)
        client.addAnswers(scopedAnswer())
        client.turn()

        ready()
        verify(!store.setDub(true), "only anime asks about a dub")
        addNow()
        compare(json(client.calls[client.calls.length - 1].args[5]), json({}))
    }

    function test_an_anime_s_season_is_guessed_from_its_title_as_today() {
        store.active = true
        var title = "Moonlit Relay 2nd Season"
        store.open("anime", moonlit(title), "src-1", sources(), "anime:2")
        var second = { seasonNumber: 2, episodeCount: 2, episodes: [ep(2, 1, 25, "Relay", null), ep(2, 2, 26, "Baton", null)] }
        client.previewArrives(animePreview(title, [seasonOne(), second]))
        client.turn()
        compare(store.how, "season")
        compare(store.season, 2)
        compare(store.summaryWords, "2 episodes: all of Season 2.")
    }

    function test_choices_are_kept_for_each_title_while_the_store_lives() {
        ready()
        store.choose("some")
        store.chooseSeason(2)
        store.setTicked("S02E02", true)
        store.close()
        verify(!store.opened)
        store.open("anime", moonlit(), "src-1", sources(), "anime:153288")
        compare(store.how, "", "nothing is chosen before the list is in")
        client.previewArrives(animePreview())
        client.turn()
        compare(store.how, "whole")
        compare(store.tickedWords, "0 ticked")
        store.close()
        openLantern()
        client.previewArrives(preview())
        client.turn()
        compare(store.how, "some")
        compare(store.season, 2)
        compare(store.tickedWords, "1 ticked")
    }

    function test_a_choice_the_person_made_is_not_undone_by_the_next_list() {
        ready()
        store.choose("whole")
        store.reload()
        client.previewArrives(preview())
        client.turn()
        compare(store.how, "whole")
    }

    // "No season yet" is never a season, and a season of number 0 is never sent as a season:
    // the server refuses one (scoped_add.rs, validate_positive_required for a season).
    function test_no_season_yet_is_never_a_season_and_specials_go_as_their_episodes() {
        store.active = true
        store.open("anime", moonlit(), "src-1", sources(), "anime:153288")
        compare(store.season, -1, "no season before the list")
        var specials = { seasonNumber: 0, episodeCount: 2, episodes: [ep(0, 1, 0, "Recap", null), ep(0, 2, 0, "Beach Day", null)] }
        client.previewArrives(animePreview("Moonlit Relay", [specials, seasonOne()]))
        client.turn()
        compare(store.how, "season")
        compare(store.season, 1, "the first list chooses the default season")
        compare(store.buttonWords, "Add Season 1")
        verify(store.chooseSeason(0))
        compare(store.buttonWords, "Add Specials")
        verify(store.canAdd)
        addNow()
        compare(json(client.lastRequest("addScoped").body.scope),
                json({ type: "selected_targets", targetKeys: ["S00E01", "S00E02"] }))
        client.addAnswers(scopedAnswer())
        client.turn()
        compare(addedSpy.signalArguments[0][2], "Asked for Specials of Moonlit Relay.")

        // A show whose list starts with its specials opens on its first numbered season.
        var showSpecials = { seasonNumber: 0, episodeCount: 1, episodes: [ep(0, 1, 0, "Making Of", null)] }
        ready(preview({ seasons: [showSpecials, seasonOne(), seasonTwo()] }))
        compare(store.season, 1)
        compare(store.choices[1].detail, "Season 1  ·  3 episodes")
    }

    // An episode with no season number belongs to the season it is listed under; a season
    // number of 0 is a number.
    function test_a_run_counts_an_episode_in_the_season_it_is_listed_under() {
        var one = seasonOne()
        for (var i = 0; i < one.episodes.length; ++i) {
            delete one.episodes[i].seasonNumber
        }
        var specials = { seasonNumber: 0, episodeCount: 2, episodes: [ep(0, 1, 0, "Making Of", null), ep(0, 2, 0, "Bloopers", null)] }
        ready(preview({ seasons: [specials, one, seasonTwo()] }))
        store.choose("run")
        store.chooseSeason(2)
        store.setRunFrom("S01E01")
        store.setRunTo("S01E02")
        compare(store.summaryWords, "2 episodes: 1 to 2 of Season 1.")
        store.chooseSeason(1)
        store.setRunFrom("S00E01")
        store.setRunTo("S00E02")
        compare(store.summaryWords, "2 episodes: 1 to 2 of Specials.")
    }

    // The words and the count are of the episodes that exist; a bound past the season's end is
    // said; the bounds sent are the lowest and highest episodes found, so the server's
    // "S02E03-S02E06 requested" says what the sheet said.
    function test_a_run_past_the_season_s_end_says_what_it_comes_to() {
        var two = seasonTwo()
        two.episodes = two.episodes.slice(0, 6)
        two.episodeCount = 6
        ready(preview({ seasons: [seasonOne(), two] }))
        store.choose("run")
        store.chooseSeason(2)
        store.setRunFrom("8")
        store.setRunTo("3")
        compare(store.summaryWords, "4 episodes: 3 to 6 of Season 2. Season 2 has 6 episodes.")
        verify(!store.summaryOff)
        compare(store.buttonWords, "Add 4 episodes")
        addNow()
        compare(json(client.lastRequest("addScoped").body.scope), json({
            type: "range", targetKeys: ["S02E03", "S02E04", "S02E05", "S02E06"],
            seasonNumber: 2, episodeStart: 3, episodeEnd: 6 }))
        client.addAnswers(scopedAnswer())
        client.turn()
        ready(preview({ seasons: [seasonOne(), two] }))
        store.setRunFrom("4")
        store.setRunTo("2")
        compare(store.summaryWords, "3 episodes: 2 to 4 of Season 2.")
        store.setRunFrom("A2")
        store.setRunTo("A40")
        compare(store.summaryWords, "8 episodes: 2 to 9, counted from the first episode. The last episode is number 9.")
        compare(json(store.scopeNow()), json({ type: "range",
            targetKeys: ["S01E02", "S01E03", "S02E01", "S02E02", "S02E03", "S02E04", "S02E05", "S02E06"],
            absoluteEpisodeStart: 2, absoluteEpisodeEnd: 9 }))
    }

    // Which of the two fields cannot be read, so the sheet can mark it.
    function test_the_run_says_which_field_cannot_be_read() {
        ready()
        store.choose("run")
        store.chooseSeason(2)
        verify(!store.runFromBad)
        verify(!store.runToBad)
        store.setRunFrom("8ab")
        verify(store.runFromBad)
        verify(!store.runToBad, "an empty field is not unreadable")
        store.setRunTo("x")
        verify(store.runToBad)
        store.setRunFrom("3")
        verify(!store.runFromBad)
        store.setRunTo("0")
        verify(store.runToBad, "there is no episode 0")
        store.setRunTo("S02E04")
        verify(!store.runToBad)
        store.setRunTo("a4")
        verify(!store.runToBad)
        store.close()
        verify(!store.runFromBad)
    }

    function longSeason() {
        var names = ["Low Water", "Foghorn", "Night Ferry", "Salt Lines", "Harbour Fair", "Last Lamp", "Driftwood",
                     "Gull Rock", "Mooring", "Pilot Boat", "Sea Glass", "Tidepool", "Undertow", "Fog Bank"]
        var episodes = []
        for (var i = 0; i < names.length; ++i) {
            episodes.push(ep(2, i + 1, 101 + i, names[i], null))
        }
        return { seasonNumber: 2, episodeCount: names.length, episodes: episodes }
    }

    function test_a_long_season_can_be_filtered_and_only_its_shown_rows_ticked() {
        ready(preview({ seasons: [seasonOne(), longSeason()] }))
        store.choose("some")
        verify(!store.filterShown, "Season 1 has 3 episodes")
        store.chooseSeason(2)
        verify(store.filterShown, "Season 2 has 14")
        compare(store.filterText, "")
        compare(store.episodes.count, 14)
        compare(store.allInSeasonWords, "All in Season 2")
        store.setTicked("S02E05", true)                     // Harbour Fair: the filter hides it

        verify(store.setFilter("FOG"))
        compare(store.filterText, "FOG")
        compare(store.episodes.count, 2, "names, case ignored")
        compare(store.episodes.get(0).key, "S02E02")
        compare(store.episodes.get(1).key, "S02E14")
        compare(store.allInSeasonWords, "All 2 shown")
        verify(store.tickAllInSeason())
        compare(store.tickedWords, "3 ticked")
        verify(rowOf("S02E02").ticked)
        verify(store.tickNone())
        compare(store.tickedWords, "1 ticked", "None unticks the rows shown; the hidden tick is kept")

        store.setFilter("13")
        compare(store.episodes.count, 1, "the episode's number")
        compare(store.episodes.get(0).key, "S02E13")
        store.setFilter("103")
        compare(store.episodes.count, 1, "the absolute number")
        compare(store.episodes.get(0).key, "S02E03")
        store.setFilter("1")
        compare(store.episodes.count, 14, "every absolute number holds a 1")
        compare(store.allInSeasonWords, "All 14 shown", "while a filter is typed")
        store.setFilter("zzz")
        compare(store.episodes.count, 0)
        compare(store.allInSeasonWords, "")
        verify(!store.tickAllInSeason())
        store.setFilter("   ")
        compare(store.episodes.count, 14)
        compare(store.allInSeasonWords, "All in Season 2")

        store.setFilter("fog")
        store.chooseSeason(1)
        compare(store.filterText, "", "emptied when the season changes")
        store.chooseSeason(2)
        compare(store.episodes.count, 14)
        store.setFilter("fog")
        store.close()
        compare(store.filterText, "")
        openLantern()
        compare(store.filterText, "")
        client.previewArrives(preview({ seasons: [seasonOne(), longSeason()] }))
        client.turn()
        compare(store.season, 2)
        compare(store.episodes.count, 14, "emptied when the sheet opens")
        compare(store.tickedWords, "1 ticked")
    }

    // Where the rows would be, the sheet says why there are none: only while a filter is typed
    // and lets no row through.
    function test_a_filter_that_lets_no_row_through_says_so() {
        ready(preview({ seasons: [seasonOne(), longSeason()] }))
        store.choose("some")
        store.chooseSeason(2)
        compare(store.filterEmptyWords, "")
        store.setFilter("fog")
        compare(store.filterEmptyWords, "", "two rows are shown")
        store.setFilter("  zzz ")
        compare(store.episodes.count, 0)
        compare(store.filterEmptyWords, "No episode matches “zzz”.")
        store.setFilter("   ")
        compare(store.filterEmptyWords, "", "blank words filter nothing")
        store.setFilter("zzz")
        store.chooseSeason(1)
        compare(store.filterEmptyWords, "", "the filter goes with the season")
        verify(store.setFilter("zzz"))
        compare(store.episodes.count, 3, "a short season is not filtered")
        compare(store.filterEmptyWords, "")
        store.chooseSeason(2)
        store.setFilter("zzz")
        compare(store.filterEmptyWords, "No episode matches “zzz”.")
        store.close()
        compare(store.filterEmptyWords, "")
    }

    function test_clear_all_unticks_every_season() {
        ready()
        store.choose("some")
        verify(!store.clearAllShown)
        store.setTicked("S01E01", true)
        verify(!store.clearAllShown, "the only tick is in the season shown")
        store.chooseSeason(2)
        verify(store.clearAllShown, "a tick lies in Season 1")
        store.setTicked("S02E01", true)
        store.tickNone()
        verify(store.clearAllShown)
        store.setTicked("S02E02", true)
        verify(store.clearAll())
        compare(store.tickedWords, "0 ticked")
        verify(!store.clearAllShown)
        store.chooseSeason(1)
        verify(!rowOf("S01E01").ticked)
        store.close()
        verify(!store.clearAll())
    }

    function test_the_one_add_on_that_downloads_is_named() {
        store.active = true
        store.open("series", lantern(), "src-1", [{ id: "src-1", label: "Torrentio (torrentio)" }], "tv:81189")
        client.previewArrives(preview())
        client.turn()
        compare(store.singleSourceWords, "Downloads through Torrentio.")
        verify(!store.showSources)
        store.close()
        ready()
        compare(store.singleSourceWords, "", "two add-ons: the sheet offers the choice")
        store.close()
        store.open("series", lantern(), "", [], "tv:81189")
        client.previewArrives(preview())
        client.turn()
        compare(store.singleSourceWords, "")
    }

    // The lists the sheet's Repeaters show are new only when what they hold is new.
    function test_the_lists_shown_change_only_when_what_they_hold_does() {
        ready()
        store.choose("some")
        store.chooseSeason(2)
        choicesSpy.target = store
        seasonsSpy.target = store
        sourcesSpy.target = store
        blockersSpy.target = store
        choicesSpy.clear(); seasonsSpy.clear(); sourcesSpy.clear(); blockersSpy.clear()
        store.setTicked("S02E01", true)
        store.setTicked("S02E02", true)
        store.setTicked("S02E01", false)
        store.tickAllInSeason()
        store.tickNone()
        store.choose("run")
        store.setRunFrom("3")
        store.setRunTo("5")
        compare(choicesSpy.count, 0)
        compare(seasonsSpy.count, 0)
        compare(sourcesSpy.count, 0)
        compare(blockersSpy.count, 0)
        store.chooseSeason(3)
        compare(choicesSpy.count, 1, "One season's detail names the season")
        compare(seasonsSpy.count, 0)
    }

    // The chosen add-on cannot list the show, and there is another: the other can be chosen.
    function test_a_list_the_chosen_add_on_cannot_give_leaves_the_others_to_choose() {
        answered(preview({ seasons: [], blockers: [{ code: "source_provider_unavailable", message: "x", detail: null }] }))
        compare(store.phase, "blocked")
        verify(store.showSources)
        compare(store.sourceChoices.map(function(one) { return one.id }), ["src-1", "src-2"])
        verify(store.setSource("src-2"))
        compare(client.lastRequest("preview").body.providerId, "src-2")
        client.previewArrives(preview())
        client.turn()
        compare(store.phase, "ready")
        compare(store.sourceId, "src-2")
    }

    // What the page hands in may be a window onto the client's property, which reads the
    // client's next answer: the store keeps a copy.
    function test_what_the_page_hands_in_is_copied() {
        client.keep("mediaFindResult", { results: [lantern()], sources: sources() })
        var held = client.mediaFindResult
        store.active = true
        store.open("series", held.results[0], "src-1", held.sources, "tv:81189")
        client.keep("mediaFindResult", { results: [{ title: "Copper Sky", year: 2024, kind: "series", overview: "",
                                                     externalIds: { tvdbSeries: "1" }, providerId: "sonarr-1" }],
                                         sources: [{ id: "src-9", label: "Other" }, { id: "src-8", label: "Else" }] })
        client.previewArrives(preview())
        client.turn()
        compare(store.heading, "Add Lantern Bay")
        compare(store.subWords, "TV show  ·  2020")
        compare(store.sourceChoices.map(function(one) { return one.text }), ["Torrentio", "Comet"])
        addNow()
        compare(client.lastRequest("addScoped").body.result.title, "Lantern Bay")
        compare(client.lastRequest("addScoped").body.providerId, "src-1")
    }

    // ---- the add and its answer ----

    function test_an_add_that_worked_gives_the_row_its_id_and_the_notice_its_words() {
        ready()
        store.choose("some")
        store.chooseSeason(2)
        store.setTicked("S02E01", true)
        store.setTicked("S02E02", true)
        store.chooseSeason(1)
        store.setTicked("S01E01", true)
        addNow()
        verify(adding.busy)
        client.addAnswers(scopedAnswer("sub-77"))
        compare(addedSpy.count, 0, "nothing is said before the press's ticket ends")
        client.turn()
        compare(addedSpy.count, 1)
        compare(addedSpy.signalArguments[0][0], "tv:81189")
        compare(addedSpy.signalArguments[0][1], "sub-77")
        compare(addedSpy.signalArguments[0][2], "Asked for 3 episodes of Lantern Bay.")
        verify(!store.opened, "the sheet closes")
        verify(adding.done)
    }

    function test_the_notice_for_each_choice() {
        var cases = [["whole", 0, "Asked for all of Lantern Bay."], ["season", 2, "Asked for Season 2 of Lantern Bay."]]
        for (var i = 0; i < cases.length; ++i) {
            ready()
            store.choose(cases[i][0])
            if (cases[i][1] > 0) store.chooseSeason(cases[i][1])
            addNow()
            client.addAnswers(scopedAnswer("sub-" + i))
            client.turn()
            compare(addedSpy.signalArguments[i][2], cases[i][2])
        }
    }

    function test_the_same_add_twice_still_closes_with_its_id() {
        ready()
        store.chooseSeason(2)
        addNow()
        client.addAnswers(scopedAnswer("sub-9"))
        client.turn()
        compare(addedSpy.count, 1)

        // The server updates the same request and gives the same answer: the client says nothing.
        openLantern()
        client.previewArrives(preview())
        client.turn()
        var told = 0
        client.mediaAddResultChanged.connect(function() { told += 1 })
        addNow()
        client.addAnswers(scopedAnswer("sub-9"))
        client.turn()
        compare(told, 0)
        compare(addedSpy.count, 2)
        compare(addedSpy.signalArguments[1][1], "sub-9")
        verify(!store.opened)
    }

    function test_another_add_answered_in_the_same_turn_does_not_give_its_id() {
        ready()
        store.chooseSeason(2)
        addNow()
        // A row of the page adds another title meanwhile.
        client.addMediaToAcquisition("series", { title: "Copper Sky", year: 2024 }, { sourceProviderId: "src-1" })
        client.addAnswers(scopedAnswer("sub-mine"), "Lantern Bay")
        client.addAnswers({ created: true, existing: false, detail: { subscription: { subscriptionId: "sub-theirs", title: "Copper Sky" } } },
                          "Copper Sky")
        compare(client.mediaAddResult.intentId, "sub-theirs")
        client.turn()
        compare(addedSpy.count, 1)
        compare(addedSpy.signalArguments[0][1], "sub-mine")
    }

    function test_the_same_add_twice_overwritten_in_the_same_turn_keeps_its_id() {
        ready()
        store.chooseSeason(2)
        addNow()
        client.addAnswers(scopedAnswer("sub-9"))
        client.turn()
        openLantern()
        client.previewArrives(preview())
        client.turn()
        addNow()
        client.addMediaToAcquisition("series", { title: "Copper Sky", year: 2024 }, { sourceProviderId: "src-1" })
        client.addAnswers(scopedAnswer("sub-9"), "Lantern Bay")          // the same: no signal
        client.addAnswers({ detail: { subscription: { subscriptionId: "sub-theirs", title: "Copper Sky" } } }, "Copper Sky")
        client.turn()
        compare(addedSpy.count, 2)
        compare(addedSpy.signalArguments[1][1], "sub-9")
    }

    function test_an_add_whose_answer_cannot_be_found_still_worked() {
        ready()
        store.chooseSeason(2)
        addNow()
        client.addMediaToAcquisition("series", { title: "Copper Sky", year: 2024 }, {})
        // Answers of other titles come before and after the sheet's own, all in one turn.
        client.addAnswers({ detail: { subscription: { subscriptionId: "sub-theirs", title: "Copper Sky" } } }, "Copper Sky")
        client.addAnswers(scopedAnswer("sub-mine"), "Lantern Bay")
        client.addMediaToAcquisition("series", { title: "Tidewater", year: 2022 }, {})
        client.addAnswers({ detail: { subscription: { subscriptionId: "sub-other", title: "Tidewater" } } }, "Tidewater")
        client.turn()
        compare(addedSpy.count, 1)
        compare(addedSpy.signalArguments[0][1], "sub-mine", "caught as it came")
    }

    function test_an_add_that_fails_keeps_the_sheet_and_try_again_sends_the_same() {
        ready()
        store.chooseSeason(2)
        addNow()
        var first = json(client.lastRequest("addScoped").body)
        client.addFails("The selected acquisition source is not installed or enabled.", undefined, { status: 400, code: "bad_request" })
        client.turn()
        compare(adding.error, "Could not add them. The server said: “The selected acquisition source is not installed or enabled”.")
        compare(addedSpy.count, 0)
        verify(store.opened)
        compare(store.how, "season")
        compare(store.season, 2)
        verify(adding.retry())
        compare(json(client.lastRequest("addScoped").body), first)
        compare(client.sentTo("/api/v1/find-media/scoped-add"), 2)
        client.addFails("Connection refused", undefined, { status: 0 })
        client.turn()
        compare(adding.error, "Could not add them. The server did not answer.")
    }

    function test_add_refuses_what_cannot_be_sent() {
        openLantern()
        verify(!store.add(), "the list is not in")
        client.previewArrives(preview())
        client.turn()
        store.choose("some")
        verify(!store.add(), "nothing ticked")
        compare(client.sentTo("/api/v1/find-media/scoped-add"), 0)
        store.close()
        verify(!store.add())
    }

    function test_the_result_the_page_handed_in_is_never_changed() {
        var item = lantern()
        var before = json(item)
        store.active = true
        store.open("series", item, "src-1", sources(), "tv:81189")
        client.previewArrives(preview())
        client.turn()
        store.choose("some")
        store.setTicked("S01E01", true)
        addNow()
        client.addAnswers(scopedAnswer())
        client.turn()
        compare(json(item), before)
    }

    // ---- signing out and another server ----

    function test_a_sign_out_drops_everything_and_the_stuck_flags_do_not_matter() {
        ready()
        store.choose("some")
        store.setTicked("S01E01", true)
        addNow()
        store.reload()
        client.signOut()
        verify(!store.opened)
        compare(store.phase, "closed")
        compare(store.episodes.count, 0)
        compare(store.tickedWords, "0 ticked")
        client.turn()
        compare(addedSpy.count, 0)
        verify(client.mediaAddLoading, "the client's flag stays up after the sign-out")
        verify(client.mediaScopePreviewLoading)

        client.authToken = "token-2"
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 2, "signing in asks nothing")
        openLantern()
        client.previewArrives(preview())
        client.turn()
        compare(store.how, "season", "the last person's choices are gone")
        verify(store.canAdd, "the stuck flags are not read")
        addNow()
        compare(client.sentTo("/api/v1/find-media/scoped-add"), 2)
    }

    function test_a_sign_out_while_the_list_is_out() {
        openLantern()
        client.signOut()
        compare(store.phase, "closed")
        compare(store.loadFailedWords, "Could not load the episodes.")
        verify(!store.loadFailed)
        client.turn()
        verify(!store.loadFailed, "a cancelled load says nothing")
        client.authToken = "token-2"
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 1)
    }

    function test_another_server_drops_everything() {
        ready()
        store.choose("some")
        store.setTicked("S01E01", true)
        client.changeServer("10.0.0.9:44301")
        verify(!store.opened)
        compare(store.tickedWords, "0 ticked")
        client.authToken = "token-2"
        openLantern()
        client.previewArrives(preview())
        client.turn()
        store.choose("some")
        compare(store.tickedWords, "0 ticked")
    }

    function test_a_sign_in_that_runs_out_while_the_list_is_out() {
        openLantern()
        client.previewFails("Invalid or expired token", undefined, { status: 401 })
        verify(!store.opened)
        client.turn()
        verify(!store.loadFailed)
        compare(store.phase, "closed")
    }

    function test_a_list_that_waits_for_a_renewed_sign_in() {
        client.hasRefreshToken = true
        openLantern()
        client.previewFails("Invalid or expired token", undefined, { status: 401 })
        compare(store.phase, "loading")
        client.renewed("token-2")
        verify(store.opened, "a renewed sign-in is the same person")
        client.previewArrives(preview())
        client.turn()
        compare(store.phase, "ready")
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 1)
    }

    function test_a_renewal_that_fails_while_the_list_is_out() {
        client.hasRefreshToken = true
        openLantern()
        client.previewFails("Invalid or expired token", undefined, { status: 401 })
        client.renewalFails("Refresh token expired.")
        verify(!store.opened)
        client.turn()
        verify(!store.loadFailed)
    }

    // ---- closing ----

    function test_closing_lets_go_of_the_load() {
        openLantern()
        store.close()
        compare(store.phase, "closed")
        client.previewArrives(preview())
        client.turn()
        compare(store.phase, "closed")
        store.active = false
        store.active = true
        compare(client.sentTo("/api/v1/find-media/scope-preview"), 1, "nothing is owed for a closed sheet")
    }
}
