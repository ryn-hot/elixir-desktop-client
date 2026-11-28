import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/details" as Details
import "support" as Support

// The store behind "Get episodes" on a title's page, alone, on the stand-in client: which
// episodes can be asked for and why, the choices, the ticks and the run, what can download
// (asked for once when the sheet opens, under the store's own ticket), exactly what is sent for
// each choice (what the kept classic dialog sent), and the words after sending, read from the
// server's answer. The client is used the way the real one behaves: ends come a turn later,
// the same answer twice says nothing, another add's answer can land in the same turn, and a
// sign-out cuts requests off.
TestCase {
    id: testCase
    name: "GlasshouseGetEpisodesStore"
    when: windowShown

    Support.FindClient { id: apiClient }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component {
        id: storeComponent
        Details.GetStore { }
    }
    // The page's own press: the store's sender runs inside it.
    Component {
        id: askComponent
        Glasshouse.Ask { failWords: "Could not ask for them."; limit: 60000 }
    }

    SignalSpy { id: requestedSpy; signalName: "requested" }
    SignalSpy { id: finishedSpy; signalName: "finished" }
    SignalSpy { id: preferencesSpy; target: apiClient; signalName: "mediaManagerPreferencesChanged" }
    SignalSpy { id: addResultSpy; target: apiClient; signalName: "mediaAddResultChanged" }

    // A page's slot that fetches something from inside an add's answer, as a classic Find & Add
    // page kept alive does: it joins the press's ticket as a follow-up.
    property bool slotFetches: false
    Connections {
        target: apiClient
        function onMediaAddResultChanged() {
            if (testCase.slotFetches) {
                apiClient.fetchManagerPreferences()
            }
        }
    }

    property var ask: null

    readonly property var names: ["Homecoming", "Paper and Wire", "The Ledger", "The Night Market", "Rain Week",
                                  "A Borrowed Flame", "What the River Took", "Festival"]

    // ---- the server's shapes, cut to what the store reads ----

    function episode(n, change) {
        return Object.assign({ id: "ep-20" + n, season_number: 2, episode_number: n, title: names[n - 1],
                               has_file: n <= 6, acquisition: {}, lifecycle: {} }, change || ({}))
    }
    // Season 2 of Paper Lanterns: 1 to 6 in the library, 7 and 8 not.
    function seasonTwo(changes) {
        var out = []
        for (var n = 1; n <= 8; ++n) {
            out.push(episode(n, (changes || ({}))[n]))
        }
        return out
    }
    // Every kind of row: 3 hidden, 4 being looked for, 5 found nothing, 6 failed, 7 and 8 never
    // looked for.
    function mixedSeason() {
        return seasonTwo({
            3: { has_file: false, lifecycle: { blocked_in_elixir: true } },
            4: { has_file: false, acquisition: { state: "searching", action: "view_progress" } },
            5: { has_file: false, acquisition: { state: "no_results", action: "search_again" } },
            6: { has_file: false, acquisition: { state: "failed", action: "try_again" } }
        })
    }
    function details() {
        return { id: "media-1", title: "Paper Lanterns", year: 2021, type: "series",
                 external_ids: { tvdb: "81234", imdb: "tt7654321" } }
    }
    function seasons() {
        return [{ id: "season-1", season_number: 1, title: "Season 1" },
                { id: "season-2", season_number: 2, title: "Season 2" },
                { id: "season-3", season_number: 3, title: "Season 3" }]
    }
    // GET /api/v1/find/preferences, in the server's shape.
    function prefs(change) {
        return Object.assign({
            preferences: { tvDefaultSourceProviderId: "src-b", animeDefaultSourceProviderId: "" },
            tvSourceCandidates: [{ providerId: "src-a", label: "Torrentio (torrentio)" },
                                 { providerId: "src-b", label: "Comet (comet)" }],
            animeSourceCandidates: [{ providerId: "src-c", label: "Nyaa (nyaa)" }]
        }, change || ({}))
    }
    // A target of the record, as the server keeps it (AcquisitionTarget, subscriptions.rs:515):
    // its key upper-cased (normalized_target_key), its state in snake case.
    function stored(key, state, reason) {
        var full = String(key).toUpperCase()
        var parts = full.match(/^S(\d+)E(\d+)$/)
        return { targetId: "t-" + full, subscriptionId: "sub-1", targetKey: full, mediaType: "series", title: full,
                 seasonNumber: parts ? Number(parts[1]) : null, episodeNumber: parts ? Number(parts[2]) : null,
                 state: state || "pending", stateReason: reason === undefined ? null : reason }
    }
    // POST /api/v1/find/acquisition's answer (AcquisitionIntentCreation::from_detail,
    // subscriptions.rs:710-722): the counts and the blockers are of EVERY target of the record,
    // and expandedTargetCount is how many it holds. A press the server folds into an older
    // record with the same title, kind, ways and scope (create_or_update_acquisition_intent,
    // 764-822) is answered created false, existing true, with that record's other targets too.
    function record(targets, created, scope) {
        var counts = { pending: 0, searching: 0, submitted: 0, blocked: 0, imported: 0, excluded: 0, total: targets.length }
        var blockers = []
        for (var i = 0; i < targets.length; ++i) {
            counts[targets[i].state] += 1
            if (targets[i].state === "blocked") {
                blockers.push({ targetId: targets[i].targetId, targetKey: targets[i].targetKey, title: targets[i].title,
                                reason: targets[i].stateReason || "Acquisition target is blocked." })
            }
        }
        return {
            created: created !== false, existing: created === false, expandedTargetCount: targets.length,
            targetCounts: counts, blockers: blockers,
            detail: { subscription: { subscriptionId: "sub-1", title: "Paper Lanterns", mediaType: "series",
                                      requestMode: "one_shot", requestScope: scope || "season" },
                      targets: targets }
        }
    }
    // A new record holding just the keys asked for.
    function intent(keys, change, scope) {
        return Object.assign(record(keys.map(function(key) { return stored(key) }), true, scope), change || ({}))
    }

    // The kept dialog's fingerprint of the keys asked for.
    function fingerprint(keys) {
        var hash = 5381
        var text = keys.join("|")
        for (var i = 0; i < text.length; ++i) {
            hash = ((hash << 5) + hash + text.charCodeAt(i)) | 0
        }
        return (hash >>> 0).toString(16)
    }

    function init() {
        apiClient.turn()
        apiClient.posted = []
        apiClient.requests = []
        apiClient.out = []
        apiClient.tickets = ({})
        apiClient.scopes = []
        apiClient.waiting = []
        apiClient.openTicket = 0
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.hasRefreshToken = false
        apiClient.refreshInFlight = false
        apiClient.baseUrl = "http://192.168.1.20:44301"
        apiClient.capabilities = ["settings_view", "settings_manage"]
        apiClient.keep("mediaManagerPreferences", ({}))
        apiClient.keep("mediaAddResult", ({}))
        apiClient.mediaAddLoading = false
        slotFetches = false
        requestedSpy.clear()
        finishedSpy.clear()
        preferencesSpy.clear()
        addResultSpy.clear()
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    // The page's inputs are the client's values (the arguments of mediaDetailsReceived,
    // seasonsReceived and episodesReceived): lists that are not arrays, a fresh object on each
    // read, writes lost.
    function makeStore(properties) {
        var given = Object.assign({
            active: true, mediaId: "media-1", details: details(), kind: "series", seasons: seasons(),
            seasonId: "season-2", seasonNumber: 2, episodes: seasonTwo()
        }, properties || ({}))
        var names = ["details", "seasons", "episodes"]
        for (var i = 0; i < names.length; ++i) {
            given[names[i]] = apiClient.foreign(given[names[i]])
        }
        var store = createTemporaryObject(storeComponent, host, given)
        verify(store !== null)
        var press = createTemporaryObject(askComponent, host)
        verify(press !== null)
        press.finished.connect(function(ok, result) { store.answered(ok, result) })
        ask = press
        requestedSpy.target = store
        finishedSpy.target = store
        return store
    }
    // Opened for the season with what can download in.
    function loadedStore(properties, body) {
        var store = makeStore(properties)
        verify(store.openForSeason())
        verify(apiClient.preferencesArrive(body === undefined ? prefs() : body) !== 0)
        apiClient.turn()
        compare(store.sourcesState, "ready")
        apiClient.forget()
        return store
    }
    // A list of the season's episodes the page took from the server: its number grows.
    function listCame(store, list) {
        store.listSerial += 1
        store.episodes = apiClient.foreign(list)
    }
    function send(store) {
        return ask.run(function() { store.send() })
    }
    function rowIds(store) {
        var out = []
        for (var i = 0; i < store.rows.count; ++i) {
            out.push(store.rows.keyAt(i))
        }
        return out
    }
    function row(store, id) {
        var at = store.rows.indexOfKey(id)
        verify(at >= 0, "no row " + id)
        return store.rows.get(at)
    }
    function choiceIds(store) {
        var out = []
        for (var i = 0; i < store.choices.count; ++i) {
            out.push(store.choices.keyAt(i))
        }
        return out
    }
    function choice(store, id) {
        var at = store.choices.indexOfKey(id)
        verify(at >= 0, "no choice " + id)
        return store.choices.get(at)
    }
    function sentOptions() {
        var call = apiClient.last("addMediaToAcquisition")
        verify(call !== null, "nothing was sent")
        return call
    }
    function same(actual, expected) {
        compare(apiClient.canonical(actual), apiClient.canonical(expected))
    }
    function target(n, change) {
        return Object.assign({ targetKey: "S02E0" + n, mediaType: "series", title: names[n - 1], state: "pending",
                               metadata: { mediaItemId: "media-1", libraryEpisodeId: "ep-20" + n },
                               seasonNumber: 2, episodeNumber: n }, change || ({}))
    }

    // ---- what can download ----

    function test_what_can_download_is_asked_for_once_when_it_opens_under_its_own_ticket() {
        var store = makeStore()
        compare(apiClient.sent("fetchManagerPreferences"), 0)          // nothing until it opens
        verify(store.openForSeason())
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        verify(apiClient.last("fetchManagerPreferences").ticket !== 0)
        compare(store.sourcesState, "loading")
        compare(store.loadingWords, "Loading…")
        verify(!store.canSend)
        compare(store.buttonWords, "Look for 2 episodes")               // the button waits until it knows

        apiClient.preferencesArrive(prefs())
        compare(store.sourcesState, "loading")                          // the end comes a turn later
        apiClient.turn()
        compare(store.sourcesState, "ready")
        verify(store.canSend)
        compare(store.sourceId, "src-b")                                // the saved one
        compare(store.sourceName, "Comet")
        verify(store.showSourceChoice)
        compare(store.sourceChoices, [{ id: "src-a", text: "Torrentio" }, { id: "src-b", text: "Comet" }])

        // Not every four seconds: nothing more while it is open.
        wait(120)
        apiClient.turn()
        compare(apiClient.sent("fetchManagerPreferences"), 1)

        // Opened again: asked once more. A second opening while that one is out asks nothing.
        verify(store.openForEpisode(apiClient.foreign(episode(7))))
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        verify(store.openForSeason())
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        compare(store.sourcesState, "loading")
    }

    function test_a_record_the_client_already_held_is_shown_only_after_its_own_answer() {
        // Someone else asked earlier (or another person, before a sign-out): the client holds it.
        apiClient.fetchManagerPreferences()
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        compare(preferencesSpy.count, 1)
        apiClient.forget()

        var store = makeStore()
        store.openForSeason()
        compare(store.sourcesState, "loading")
        verify(!store.canSend)
        // The same record again: the client says nothing, and the store still takes it.
        apiClient.preferencesArrive(prefs())
        compare(preferencesSpy.count, 1)
        apiClient.turn()
        compare(store.sourcesState, "ready")
        compare(store.sourceName, "Comet")
        // Another caller's answer replaces what the client holds: the store keeps its own copy
        // until its own next load.
        apiClient.fetchManagerPreferences()
        apiClient.preferencesArrive(prefs({ tvSourceCandidates: [] }))
        apiClient.turn()
        compare(preferencesSpy.count, 2)
        compare(store.sourceChoices, [{ id: "src-a", text: "Torrentio" }, { id: "src-b", text: "Comet" }])
        compare(store.sourceName, "Comet")
        verify(store.canSend)
        store.openForSeason()
        apiClient.preferencesArrive(prefs({ tvSourceCandidates: [] }))
        apiClient.turn()
        compare(store.sourcesState, "none")
    }

    function test_nothing_can_download_and_a_load_that_failed() {
        var store = makeStore()
        store.openForSeason()
        apiClient.preferencesArrive(prefs({ tvSourceCandidates: [] }))
        apiClient.turn()
        compare(store.sourcesState, "none")
        compare(store.noneWords, "Nothing can download episodes yet.")
        compare(store.noneActionWords, "Open Add-ons")
        verify(!store.canSend)

        verify(store.openForSeason())
        apiClient.preferencesFail("Internal Server Error")
        apiClient.turn()
        compare(store.sourcesState, "failed")
        compare(store.sourcesFailedWords, "Could not check what can download episodes. Something went wrong on the server.")
        verify(!store.canSend)

        // "Try again" asks once more; an answer that is not JSON is said plainly.
        verify(store.loadSources())
        compare(apiClient.sent("fetchManagerPreferences"), 3)
        compare(store.sourcesState, "loading")
        apiClient.garbledAnswer("preferences")
        apiClient.turn()
        compare(store.sourcesFailedWords, "Could not check what can download episodes. The server's answer could not be read.")
        verify(store.loadSources())
        apiClient.oddAnswer("preferences")
        apiClient.turn()
        compare(store.sourcesFailedWords, "Could not check what can download episodes. The server's answer could not be read.")
        verify(store.loadSources())
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        compare(store.sourcesState, "ready")
    }

    function test_a_load_that_never_answers_gives_up_and_a_late_answer_is_not_its_own() {
        var store = makeStore({ loadLimit: 50 })
        store.openForSeason()
        tryCompare(store, "sourcesState", "failed")
        compare(store.sourcesFailedWords, "Could not check what can download episodes. The server did not answer.")
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        compare(store.sourcesState, "failed")
        verify(store.loadSources())
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        compare(store.sourcesState, "ready")
    }

    function test_nothing_is_asked_while_hidden_and_what_was_asked_is_owed() {
        var store = makeStore({ active: false })
        verify(store.openForSeason())
        compare(apiClient.sent("fetchManagerPreferences"), 0)
        compare(store.sourcesState, "loading")
        verify(!store.loadSources())
        compare(apiClient.sent("fetchManagerPreferences"), 0)
        store.active = true
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        store.active = false
        store.active = true
        compare(apiClient.sent("fetchManagerPreferences"), 1)           // owed once, asked once
        // A press while hidden sends nothing.
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        store.active = false
        verify(!store.send())
        compare(apiClient.sent("addMediaToAcquisition"), 0)
    }

    function test_the_add_on_used_is_the_one_chosen_else_the_saved_one_else_the_first() {
        var store = loadedStore()
        compare(store.sourceId, "src-b")
        store.chooseSource("src-a")
        compare(store.sourceId, "src-a")
        compare(store.sourceName, "Torrentio")
        store.chooseSource("nothing-like-it")
        compare(store.sourceId, "src-a")                                // not offered: not taken
        // Opened again: the person's choice is kept while it is still offered.
        store.openForSeason()
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        compare(store.sourceId, "src-a")
        // No longer offered: the saved one; none saved: the first.
        store.openForSeason()
        apiClient.preferencesArrive(prefs({ tvSourceCandidates: [{ providerId: "src-b", label: "Comet (comet)" },
                                                                 { providerId: "src-d", label: "Zilean" }] }))
        apiClient.turn()
        compare(store.sourceId, "src-b")
        verify(store.showSourceChoice)
        store.openForSeason()
        apiClient.preferencesArrive(prefs({ preferences: {}, tvSourceCandidates: [{ providerId: "src-d", label: "Zilean" }] }))
        apiClient.turn()
        compare(store.sourceId, "src-d")
        compare(store.sourceName, "Zilean")
        verify(!store.showSourceChoice)                                 // one: nothing to choose

        // Anime reads the anime list.
        var anime = loadedStore({ kind: "anime", details: Object.assign(details(), { type: "anime" }) })
        compare(anime.sourceId, "src-c")
        compare(anime.sourceName, "Nyaa")
        verify(anime.showDub)
        verify(!store.showDub)
    }

    // ---- which episodes, and why ----

    function test_only_episodes_that_can_be_asked_for_are_listed_each_with_why() {
        var store = loadedStore({ episodes: mixedSeason() })
        compare(rowIds(store), ["ep-205", "ep-206", "ep-207", "ep-208"])
        compare(store.gettableCount, 4)
        compare(row(store, "ep-205").whyWords, "Nothing found last time")
        compare(row(store, "ep-206").whyWords, "The last search failed")
        compare(row(store, "ep-207").whyWords, "Not in your library yet")
        compare(row(store, "ep-207").number, 7)
        compare(row(store, "ep-207").title, "What the River Took")
        compare(store.titleWords, "Get episodes")
        compare(store.subtitleWords, "Paper Lanterns · Season 2")

        // A row the server says to get is offered even with a file left behind; one whose
        // server action is something else is not.
        store.episodes = apiClient.foreign(seasonTwo({ 2: { acquisition: { state: "failed", action: "try_again" } },
                                                       7: { acquisition: { state: "review_needed", action: "review" } } }))
        compare(rowIds(store), ["ep-202", "ep-208"])
    }

    function test_the_choices_offered() {
        var store = loadedStore()
        compare(choiceIds(store), ["season", "selected_targets", "range"])
        compare(store.scope, "season")
        compare(choice(store, "season").title, "Every missing episode in Season 2")
        compare(choice(store, "season").detail, "2 episodes")
        compare(choice(store, "selected_targets").title, "Some episodes")
        compare(choice(store, "selected_targets").detail, "Tick the ones you want")
        compare(choice(store, "range").title, "A run of episodes")
        compare(choice(store, "range").detail, "From one episode to another")
        compare(store.howMuchWords, "How much")

        store.openForEpisode(apiClient.foreign(episode(7)))
        compare(choiceIds(store), ["episode", "season", "selected_targets", "range"])
        compare(store.scope, "episode")
        compare(choice(store, "episode").title, "This episode")
        compare(choice(store, "episode").detail, "S2 · E7  What the River Took")

        // One that can be asked for: only the one way there is.
        var one = loadedStore({ episodes: seasonTwo({ 8: { has_file: true } }) })
        compare(choiceIds(one), ["season"])
        compare(choice(one, "season").detail, "1 episode")
        one.openForEpisode(apiClient.foreign(episode(7)))
        compare(choiceIds(one), ["episode"])
        verify(!one.choose("range"))
        compare(one.scope, "episode")
    }

    function test_opened_from_an_episode_that_cannot_be_asked_for_says_why() {
        var store = loadedStore({ episodes: mixedSeason() })
        verify(store.openForEpisode(apiClient.foreign(episode(4, { has_file: false, acquisition: { state: "searching" } }))))
        compare(store.noteWords, "Elixir is already getting E4.")
        compare(store.scope, "season")                                  // the rest are still offered
        verify(store.openForEpisode(apiClient.foreign(episode(2))))
        compare(store.noteWords, "E2 is already in your library.")
        verify(store.openForEpisode(apiClient.foreign(episode(3, { has_file: false, lifecycle: { blocked_in_elixir: true } }))))
        compare(store.noteWords, "E3 is hidden, so it is not looked for.")
        verify(store.openForEpisode(apiClient.foreign(episode(7))))
        compare(store.noteWords, "")

        var none = loadedStore({ episodes: seasonTwo({ 7: { has_file: true }, 8: { has_file: true } }) })
        verify(none.openForSeason())
        compare(none.noteWords, "Every episode of Season 2 is in your library or already being looked for.")
        compare(none.choices.count, 0)
        verify(!none.canSend)
    }

    // title-n1: the server refuses a target whose season or episode number is below 1
    // (subscriptions.rs, validate_target_input), so an episode of the Specials (season 0) is
    // never offered and nothing of them is ever sent, the stand-in refusing what the server does.
    // The server's list offers each missing special as get_episode.
    function special(n, change) {
        return Object.assign({ id: "ep-00" + n, season_number: 0, episode_number: n, title: "Lantern Night " + n,
                               has_file: false, acquisition: { state: "missing", action: "get_episode" }, lifecycle: {} },
                             change || ({}))
    }
    function specialsGiven(change) {
        return Object.assign({ seasons: [{ id: "season-0", season_number: 0, title: "Specials" }].concat(seasons()),
                               seasonId: "season-0", seasonNumber: 0, episodes: [special(1), special(2), special(3)] },
                             change || ({}))
    }
    function nothingOffered(store, words) {
        compare(store.noteWords, words)
        compare(choiceIds(store), [])
        compare(store.scope, "")
        compare(store.rows.count, 0)
        compare(store.gettableCount, 0)
        verify(!store.canSend)
        verify(!store.send())
        compare(apiClient.sent("addMediaToAcquisition"), 0)
    }
    function test_specials_are_not_offered_and_nothing_of_them_is_sent() {
        // What the store sent before: the stand-in, as the server, refuses it.
        apiClient.addMediaToAcquisition("series", { title: "Paper Lanterns" }, {
            requestScope: "episode", target: { kind: "episode", title: "Lantern Night 2" },
            targets: [{ targetKey: "S00E02", mediaType: "series", title: "Lantern Night 2", seasonNumber: 0, episodeNumber: 2 }] })
        compare(apiClient.lastRequest("addToAcquisition").refusal, "seasonNumber and episodeNumber must be greater than zero")
        apiClient.turn()
        apiClient.forget()

        var store = loadedStore(specialsGiven())
        compare(store.subtitleWords, "Paper Lanterns · Specials")
        nothingOffered(store, "Elixir cannot look for specials yet.")
        // Opened from one of them.
        verify(store.openForEpisode(apiClient.foreign(special(2))))
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        compare(store.sourcesState, "ready")
        nothingOffered(store, "Elixir cannot look for specials yet.")
        // The episodes handed in again, from the server, change nothing.
        listCame(store, [special(1), special(2), special(3), special(4)])
        nothingOffered(store, "Elixir cannot look for specials yet.")

        // An anime's specials known only by their number in the show are still the Specials.
        var bare = [1, 2].map(function(n) { return { id: "ep-a0" + n, absolute_episode_number: n, title: "Extra " + n,
                                                     has_file: false, acquisition: { action: "get_episode" }, lifecycle: {} } })
        var anime = loadedStore(specialsGiven({ kind: "anime", details: Object.assign(details(), { type: "anime" }), episodes: bare }),
                                prefs({ animeSourceCandidates: [{ providerId: "src-c", label: "Nyaa (nyaa)" }] }))
        compare(anime.subtitleWords, "Paper Lanterns · Specials")
        nothingOffered(anime, "Elixir cannot look for specials yet.")
        verify(anime.openForEpisode(apiClient.foreign(bare[0])))
        nothingOffered(anime, "Elixir cannot look for specials yet.")
    }
    // Nothing numbered below 1 is sent from any other season either: an episode numbered 0 is
    // not offered, and a count in the show of 0 beside a good season and episode is left out.
    function test_no_number_below_one_is_ever_sent() {
        var store = loadedStore({ episodes: seasonTwo({ 6: { has_file: false, episode_number: 0 },
                                                        7: { absolute_episode_number: 0 } }) })
        compare(rowIds(store), ["ep-207", "ep-208"])
        verify(store.openForEpisode(apiClient.foreign(episode(6, { has_file: false, episode_number: 0 }))))
        compare(store.noteWords, "E0 cannot be asked for here.")
        compare(store.scope, "season")
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        verify(send(store))
        var sent = sentOptions().args[2].targets
        compare(sent.length, 2)
        same(sent[0], target(7))
        compare(apiClient.lastRequest("addToAcquisition").refusal, "")
    }

    // ---- ticks, picks and the run ----

    function test_ticks_are_kept_while_the_rows_are_handed_in_again() {
        var store = loadedStore({ episodes: mixedSeason() })
        verify(store.choose("selected_targets"))
        compare(store.tickedWords, "4 ticked")                          // opened for the season: all ticked
        verify(store.setTicked("ep-205", false))
        verify(store.setTicked("ep-206", false))
        compare(store.tickedWords, "2 ticked")
        compare(row(store, "ep-205").ticked, false)
        compare(row(store, "ep-207").ticked, true)

        var resets = createTemporaryObject(resetSpy, testCase, { target: store.rows })
        // The page hands the rows in again, the same and then with E7 now in the library.
        store.episodes = apiClient.foreign(JSON.parse(JSON.stringify(mixedSeason())))
        compare(store.tickedWords, "2 ticked")
        compare(row(store, "ep-205").ticked, false)
        store.episodes = apiClient.foreign((function() { var list = mixedSeason(); list[6].has_file = true; return list })())
        compare(rowIds(store), ["ep-205", "ep-206", "ep-208"])
        compare(store.tickedWords, "1 ticked")
        compare(store.summaryWords, "1 episode of Season 2: E8.")
        compare(resets.count, 0)                                        // updated in place
        // Back out of the library: its tick is still the person's.
        store.episodes = apiClient.foreign(mixedSeason())
        compare(store.tickedWords, "2 ticked")

        // Choosing another way and back keeps the ticks.
        store.choose("season")
        compare(row(store, "ep-205").ticked, true)                      // the whole season is shown ticked
        store.choose("selected_targets")
        compare(store.tickedWords, "2 ticked")

        // Another season: nothing of the last one is kept.
        store.seasonId = "season-3"
        compare(store.tickedWords, "0 ticked")
    }
    Component { id: resetSpy; SignalSpy { signalName: "modelReset" } }

    function test_a_tick_changed_on_the_whole_season_becomes_some_episodes() {
        var store = loadedStore()
        compare(store.scope, "season")
        verify(store.setTicked("ep-208", false))
        compare(store.scope, "selected_targets")
        compare(store.tickedWords, "1 ticked")
        compare(store.summaryWords, "1 episode of Season 2: E7.")
        verify(!store.setTicked("ep-203", true))                        // in the library: no tick
    }

    function test_the_small_picks_over_the_list() {
        var store = loadedStore({ episodes: mixedSeason() })
        compare(store.picks, [{ id: "all", text: "All in Season 2" }, { id: "none", text: "None" },
                              { id: "not_tried", text: "Never looked for" }, { id: "nothing_found", text: "Found nothing" },
                              { id: "failed", text: "Failed" }])
        verify(store.pick("none"))
        compare(store.scope, "selected_targets")
        compare(store.tickedWords, "0 ticked")
        compare(store.summaryWords, "Tick at least one episode.")
        compare(store.summaryTone, "attention")
        verify(!store.canSend)
        verify(store.pick("failed"))
        compare(store.summaryWords, "1 episode of Season 2: E6.")
        verify(store.pick("not_tried"))
        compare(store.summaryWords, "2 episodes of Season 2: E7 and E8.")
        verify(store.pick("all"))
        compare(store.summaryWords, "4 episodes of Season 2: E5 to E8.")
        // One kind of row only: no picks by kind.
        var plain = loadedStore()
        compare(plain.picks, [{ id: "all", text: "All in Season 2" }, { id: "none", text: "None" }])
    }

    function test_the_run_of_episodes() {
        var store = loadedStore({ episodes: mixedSeason() })
        verify(store.choose("range"))
        compare(store.runHintWords, "Episode numbers, like 3 and 8.")
        compare(store.summaryWords, "Type a first and last episode, like 3 and 8.")
        compare(store.summaryTone, "attention")
        verify(!store.canSend)
        store.setRun("5", "7")
        compare(store.runWords, "3 episodes: 5 to 7 of Season 2.")
        compare(store.summaryWords, "3 episodes of Season 2: E5 to E7.")
        compare(store.summaryTone, "")
        compare(store.buttonWords, "Look for 3 episodes")
        store.setRun("E8", "s02e03")                                    // reversed, either spelling
        compare(store.runWords, "Only 4 of episodes 3 to 8 can be asked for.")      // get-episodes-6
        compare(store.summaryWords, "4 episodes of Season 2: E5 to E8.")
        store.setRun("S01E3", "8")                                      // another season's episode
        compare(store.summaryWords, "Type a first and last episode, like 3 and 8.")
        store.setRun("1", "4")
        compare(store.summaryWords, "None of episodes 1 to 4 can be asked for.")
        compare(store.summaryTone, "attention")
        verify(!store.canSend)
        // Kept while the rows are handed in again.
        store.setRun("7", "8")
        store.episodes = apiClient.foreign(mixedSeason())
        compare(store.rangeFrom, "7")
        compare(store.rangeTo, "8")
        // Opened from an episode, the run starts and ends at it.
        store.openForEpisode(apiClient.foreign(episode(7)))
        compare(store.rangeFrom, "7")
        compare(store.rangeTo, "7")
    }

    // add-sheet-5, store side: which field of the run cannot be read.
    function test_the_run_says_which_field_cannot_be_read() {
        var store = loadedStore()
        store.choose("range")
        compare(store.runFromBad, false)                                // empty is not wrong
        compare(store.runToBad, false)
        store.setRun("8ab", "5")
        compare(store.runFromBad, true)
        compare(store.runToBad, false)
        store.setRun("5", "S01E3")                                      // another season's episode
        compare(store.runFromBad, false)
        compare(store.runToBad, true)
        store.setRun(" e7 ", "S02E08")
        compare(store.runFromBad, false)
        compare(store.runToBad, false)
        compare(store.summaryWords, "2 episodes of Season 2: E7 and E8.")
    }

    // get-episodes-7: an anime season whose episodes carry only their number in the show.
    function test_a_run_falls_back_to_the_number_in_the_show() {
        var list = []
        for (var n = 13; n <= 18; ++n) {
            list.push({ id: "ep-a" + n, season_number: 1, absolute_episode_number: n, title: "Part " + n,
                        has_file: n <= 14, acquisition: {}, lifecycle: {} })
        }
        var store = loadedStore({ kind: "anime", details: Object.assign(details(), { type: "anime" }),
                                  seasonId: "season-1", seasonNumber: 1, episodes: list })
        verify(store.choose("range"))
        store.setRun("15", "17")
        compare(store.runWords, "3 episodes: 15 to 17 of Season 1.")
        compare(store.summaryWords, "3 episodes of Season 1: E15 to E17.")
        verify(store.canSend)
        verify(send(store))
        same(sentOptions().args[2].target.metadata.targetKeys, ["A0015", "A0016", "A0017"])
        // A season number with no episode number the server refuses ("seasonNumber and
        // episodeNumber must be provided together", validate_target_input): it is not sent.
        same(sentOptions().args[2].targets[0], { targetKey: "A0015", mediaType: "anime", title: "Part 15", state: "pending",
                                                 metadata: { mediaItemId: "media-1", libraryEpisodeId: "ep-a15" },
                                                 absoluteEpisodeNumber: 15 })
    }

    // nothing-lost-5: with exactly one add-on that can download, it is named.
    function test_the_one_add_on_that_downloads_is_named() {
        var two = loadedStore()
        compare(two.singleSourceWords, "")                              // the choice names them
        var one = loadedStore({}, prefs({ tvSourceCandidates: [{ providerId: "src-d", label: "Zilean (zilean)" }] }))
        compare(one.singleSourceWords, "Downloads through Zilean.")
        one.openForSeason()
        compare(one.singleSourceWords, "")                              // asked again: not known yet
        apiClient.preferencesArrive(prefs({ tvSourceCandidates: [] }))
        apiClient.turn()
        compare(one.sourcesState, "none")
        compare(one.singleSourceWords, "")
    }

    // Fact (d): what the page handed in may be a window onto the client's property, which reads
    // the client's next answer. What was handed in is what is shown and sent until it is handed
    // in again.
    property var heldDetails: ({})
    function test_what_the_page_handed_in_is_kept_as_it_was() {
        heldDetails = details()
        var window = apiClient.view(function() { return testCase.heldDetails }, [])
        var store = loadedStore()
        store.details = window                                          // made objects' own values are copied
        compare(store.subtitleWords, "Paper Lanterns · Season 2")
        heldDetails = { id: "media-9", title: "Copper Sky", year: 1999, type: "series", external_ids: { tvdb: "1" } }
        store.choose("selected_targets")
        verify(send(store))
        same(sentOptions().args[1], { title: "Paper Lanterns", year: 2021, externalIds: { tvdb: "81234", imdb: "tt7654321" } })
        compare(store.subtitleWords, "Paper Lanterns · Season 2")
    }

    function test_the_summary_and_the_button() {
        var store = loadedStore()
        compare(store.summaryWords, "2 episodes of Season 2: E7 and E8.")
        compare(store.buttonWords, "Look for 2 episodes")
        store.openForEpisode(apiClient.foreign(episode(7)))
        compare(store.summaryWords, "1 episode of Season 2: E7.")
        compare(store.buttonWords, "Look for this episode")
        verify(!store.canSend)                                          // asked again on opening
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        verify(store.canSend)
        store.choose("selected_targets")
        compare(store.buttonWords, "Look for 1 episode")
    }

    // ---- what is sent ----

    function test_what_is_sent_for_the_whole_season() {
        var store = loadedStore()
        verify(send(store))
        compare(apiClient.sent("addMediaToAcquisition"), 1)
        var call = sentOptions()
        verify(call.ticket !== 0)
        compare(call.args[0], "series")
        same(call.args[1], { title: "Paper Lanterns", year: 2021, externalIds: { tvdb: "81234", imdb: "tt7654321" } })
        var keys = ["S02E07", "S02E08"]
        same(call.args[2], {
            sourceProviderId: "src-b", routePolicy: "debrid_first", requestMode: "one_shot", requestScope: "season",
            metadataPolicy: "initial_only", completionPolicy: "terminal_selected_targets", monitorPolicy: "selected_targets",
            idempotencyKey: "one-shot:media-1:season:season-2:2:S02E07:S02E08:" + fingerprint(keys) + ":src-b",
            target: { kind: "season", seasonNumber: 2, metadata: { mediaItemId: "media-1", seasonId: "season-2", targetKeys: keys } },
            targets: [target(7), target(8)],
            scope: { requestedFrom: "media_detail", mediaItemId: "media-1", requestScope: "season", targetCount: 2 }
        })
        compare(requestedSpy.count, 1)
        compare(requestedSpy.signalArguments[0][0], ["ep-207", "ep-208"])
        // A second press while it is out sends nothing.
        verify(!send(store))
        compare(apiClient.sent("addMediaToAcquisition"), 1)
    }

    function test_what_is_sent_for_one_episode() {
        var store = loadedStore()
        store.openForEpisode(apiClient.foreign(episode(7)))
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        store.chooseSource("src-a")
        verify(send(store))
        var keys = ["S02E07"]
        same(sentOptions().args[2], {
            sourceProviderId: "src-a", routePolicy: "debrid_first", requestMode: "one_shot", requestScope: "episode",
            metadataPolicy: "initial_only", completionPolicy: "terminal_selected_targets", monitorPolicy: "selected_targets",
            idempotencyKey: "one-shot:media-1:episode:season-2:1:S02E07:S02E07:" + fingerprint(keys) + ":src-a",
            // get-new-1: the key goes once, in `targets`. A key or numbers in `target` would
            // each be expanded into the same key again, and the server refuses repeated keys.
            target: { kind: "episode", title: "What the River Took", metadata: { mediaItemId: "media-1", libraryEpisodeId: "ep-207" } },
            targets: [target(7)],
            scope: { requestedFrom: "media_detail", mediaItemId: "media-1", requestScope: "episode", targetCount: 1 }
        })
        compare(apiClient.lastRequest("addToAcquisition").refusal, "")
        compare(requestedSpy.signalArguments[0][0], ["ep-207"])
        apiClient.addAnswers(intent(keys, {}, "episode"))
        apiClient.turn()
        compare(finishedSpy.signalArguments[0][0], true)
        compare(finishedSpy.signalArguments[0][1], "Looking for this episode.")
    }

    // get-new-1: the server joins `targets` with what `target` expands to (its targetKey, each of
    // its targetKeys, season with episode, the absolute number, the ranges) and refuses a body
    // whose keys repeat. No kind of press repeats one: for a series, for an anime counted from
    // the start of the show too, for an episode known only by its id, and for a list that holds
    // the same episode twice.
    function test_no_kind_of_press_sends_a_key_twice() {
        var anime = { kind: "anime", details: Object.assign(details(), { type: "anime" }),
                      episodes: mixedSeason().map(function(one) { one.absolute_episode_number = 12 + one.episode_number; return one }) }
        var unnumbered = seasonTwo()
        unnumbered[6] = { id: "ep-x", title: "Unnumbered", has_file: false, acquisition: {}, lifecycle: {} }
        var twice = seasonTwo()
        twice.push(episode(8, { id: "ep-208b" }))
        var lists = [{ episodes: mixedSeason() }, anime, { episodes: unnumbered }]
        var presses = 0
        for (var l = 0; l < lists.length; ++l) {
            var ways = ["episode", "season", "selected_targets", "range"]
            for (var w = 0; w < ways.length; ++w) {
                var store = loadedStore(lists[l])
                if (ways[w] === "episode") {
                    store.openForEpisode(apiClient.foreign(lists[l].episodes[6]))
                    apiClient.preferencesArrive(prefs())
                    apiClient.turn()
                } else if (ways[w] === "range") {
                    store.choose("range")
                    store.setRun("1", "8")
                } else {
                    store.choose(ways[w])
                }
                compare(store.scope, ways[w])
                verify(send(store), ways[w])
                compare(apiClient.lastRequest("addToAcquisition").refusal, "", ways[w] + " of list " + l)
                presses += 1
            }
        }
        compare(presses, 12)

        // The same episode twice in a list is one row, counted and sent once.
        var doubled = loadedStore({ episodes: twice })
        compare(doubled.gettableCount, 2)
        compare(rowIds(doubled), ["ep-207", "ep-208"])
        compare(doubled.buttonWords, "Look for 2 episodes")
        requestedSpy.clear()
        verify(send(doubled))
        var options = sentOptions().args[2]
        compare(apiClient.lastRequest("addToAcquisition").refusal, "")
        same(options.targets, [target(7), target(8)])
        same(options.target.metadata.targetKeys, ["S02E07", "S02E08"])
        compare(requestedSpy.signalArguments[0][0], ["ep-207", "ep-208"])
    }

    function test_what_is_sent_for_a_run_and_for_ticked_episodes_and_a_dub() {
        // An anime whose episodes count from the start of the show as well.
        var list = mixedSeason().map(function(one) { one.absolute_episode_number = 12 + one.episode_number; return one })
        var store = loadedStore({ kind: "anime", details: Object.assign(details(), { type: "anime" }), episodes: list })
        store.choose("range")
        store.setRun("8", "5")
        store.setPreferDub(true)
        verify(send(store))
        var keys = ["S02E05", "S02E06", "S02E07", "S02E08"]
        var anime = function(n) { return target(n, { mediaType: "anime", absoluteEpisodeNumber: 12 + n }) }
        compare(sentOptions().args[0], "anime")
        same(sentOptions().args[2], {
            sourceProviderId: "src-c", routePolicy: "debrid_first", requestMode: "one_shot", requestScope: "range",
            metadataPolicy: "initial_only", completionPolicy: "terminal_selected_targets", monitorPolicy: "selected_targets",
            idempotencyKey: "one-shot:media-1:range:season-2:4:S02E05:S02E08:" + fingerprint(keys) + ":src-c",
            target: { kind: "range", seasonNumber: 2, metadata: { mediaItemId: "media-1", seasonId: "season-2", targetKeys: keys } },
            targets: [anime(5), anime(6), anime(7), anime(8)],
            scope: { requestedFrom: "media_detail", mediaItemId: "media-1", requestScope: "range", targetCount: 4 },
            animeAudioPreference: { mode: "prefer_dub", language: "en" }
        })
        apiClient.addAnswers(intent(keys, { detail: { subscription: { title: "Paper Lanterns", mediaType: "anime" },
                                                      targets: keys.map(function(k) { return { targetKey: k } }) } }))
        apiClient.turn()
        compare(finishedSpy.count, 1)

        // Ticked episodes, with no dub.
        var ticked = loadedStore({ kind: "anime", details: Object.assign(details(), { type: "anime" }), episodes: list })
        ticked.pick("nothing_found")
        ticked.setTicked("ep-208", true)
        verify(send(ticked))
        keys = ["S02E05", "S02E08"]
        var options = sentOptions().args[2]
        compare(options.requestScope, "selected_targets")
        compare(options.idempotencyKey, "one-shot:media-1:selected_targets:season-2:2:S02E05:S02E08:" + fingerprint(keys) + ":src-c")
        same(options.target, { kind: "selected_targets", seasonNumber: 2,
                               metadata: { mediaItemId: "media-1", seasonId: "season-2", targetKeys: keys } })
        same(options.targets, [anime(5), anime(8)])
        verify(options.animeAudioPreference === undefined)
        // The dub is the person's own: kept when the sheet is opened again.
        verify(store.preferDub)
        store.openForSeason()
        verify(store.preferDub)
    }

    function test_nothing_is_sent_without_an_add_on_or_an_episode() {
        var store = makeStore()
        store.openForSeason()
        verify(!store.send())                                           // still loading
        apiClient.preferencesArrive(prefs({ tvSourceCandidates: [] }))
        apiClient.turn()
        verify(!store.send())
        compare(apiClient.sent("addMediaToAcquisition"), 0)
        var untitled = loadedStore({ details: { year: 2021 } })
        verify(!untitled.canSend)                                       // the client would refuse it
        verify(!untitled.send())
        compare(apiClient.sent("addMediaToAcquisition"), 0)
    }

    // ---- the words after sending ----

    function test_the_words_after_sending_come_from_the_answer() {
        var store = loadedStore()
        var keys = ["S02E07", "S02E08"]
        send(store)
        apiClient.addAnswers(intent(keys))
        compare(finishedSpy.count, 0)                                   // the end comes a turn later
        apiClient.turn()
        compare(finishedSpy.count, 1)
        compare(finishedSpy.signalArguments[0][0], true)
        compare(finishedSpy.signalArguments[0][1], "Looking for 2 episodes.")
        compare(store.sentWords, "Looking for 2 episodes.")
        compare(store.sentIntentId, "sub-1")

        // The page's next list, asked for before the press: they are still missing there.
        store.episodes = apiClient.foreign(seasonTwo())
        store.openForSeason()
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        compare(store.gettableCount, 0)                                 // just asked for: not offered again
    }

    // get-episodes-1, -2: "Get" on E7, then on E8: both are one episode of the same title with
    // the same scope, so the server folds E8 into E7's record and answers for the two.
    function test_a_press_folded_into_an_older_record_is_told_of_alone() {
        var store = loadedStore()
        store.openForEpisode(apiClient.foreign(episode(8)))
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        send(store)
        apiClient.addAnswers(record([stored("S02E07", "searching"), stored("S02E08")], false, "episode"))
        apiClient.turn()
        compare(finishedSpy.count, 1)
        compare(finishedSpy.signalArguments[0][0], true)
        compare(finishedSpy.signalArguments[0][1], "Looking for this episode.")
        compare(store.sentWords, "Looking for this episode.")

        // Every missing episode of Season 2 folded into Season 1's record: the other season's
        // episodes in the library, being fetched or refused are not this press's.
        var season = loadedStore()
        finishedSpy.clear()                                             // the spy now follows this store
        send(season)
        apiClient.addAnswers(record([stored("S01E01", "imported"), stored("S01E02", "submitted"),
                                     stored("S01E03", "blocked", "The show has no air dates yet."),
                                     stored("S02E07"), stored("S02E08")], false))
        apiClient.turn()
        compare(finishedSpy.signalArguments[0][1], "Looking for 2 episodes.")
        compare(season.gettableCount, 0)
    }

    function test_some_refused_and_all_refused_are_said() {
        var some = loadedStore()
        send(some)
        apiClient.addAnswers(record([stored("S02E07"), stored("S02E08", "blocked", "The show has no air dates yet.")]))
        apiClient.turn()
        compare(finishedSpy.signalArguments[0][0], true)
        compare(some.sentWords, "Looking for 1 episode. 1 could not be asked for.")
        // The one the server would not look for can be asked for again.
        compare(rowIds(some), ["ep-208"])
        compare(some.refusedWords, "")

        // Every one refused: the press did nothing, and says why in the server's words.
        var none = loadedStore()
        finishedSpy.clear()
        send(none)
        apiClient.addAnswers(record([stored("S02E07", "blocked", "The show has no air dates yet."),
                                     stored("S02E08", "blocked", "The show has no air dates yet.")]))
        apiClient.turn()
        compare(finishedSpy.count, 1)
        compare(finishedSpy.signalArguments[0][0], false)
        compare(finishedSpy.signalArguments[0][1], "Could not ask for them. The server said: “The show has no air dates yet”.")
        compare(none.refusedWords, "Could not ask for them. The server said: “The show has no air dates yet”.")
        compare(none.sentWords, "")
        compare(none.sentIntentId, "")
        compare(rowIds(none), ["ep-207", "ep-208"])                     // still offered
        // A reason in the server's own codes is not said.
        finishedSpy.clear()
        send(none)
        compare(none.refusedWords, "")                                  // another press: forgotten
        apiClient.addAnswers(record([stored("S02E07", "blocked"), stored("S02E08", "blocked")]))
        apiClient.turn()
        compare(finishedSpy.signalArguments[0][1], "Could not ask for them.")
        // A refusal elsewhere in the record is not this press's.
        var other = loadedStore()
        finishedSpy.clear()
        send(other)
        apiClient.addAnswers(record([stored("S01E01", "blocked", "The show has no air dates yet."),
                                     stored("S02E07"), stored("S02E08")], false))
        apiClient.turn()
        compare(finishedSpy.signalArguments[0][1], "Looking for 2 episodes.")
    }

    // get-episodes-5: an episode with no numbers is asked for by its id, which the server
    // upper-cases.
    function test_keys_are_compared_without_regard_to_case() {
        var list = seasonTwo()
        list[6] = { id: "ep-x", title: "Unnumbered", has_file: false, acquisition: {}, lifecycle: {} }
        var store = loadedStore({ episodes: list })
        store.openForEpisode(apiClient.foreign(list[6]))
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        send(store)
        compare(sentOptions().args[2].targets[0].targetKey, "ep-x")
        apiClient.addAnswers(record([stored("ep-x")], true, "episode"))
        apiClient.turn()
        compare(finishedSpy.signalArguments[0][1], "Looking for this episode.")
        compare(store.sentIntentId, "sub-1")
        compare(rowIds(store), ["ep-208"])                              // just asked for: not offered
        // Refused under its upper-cased key: offered again.
        var refused = loadedStore({ episodes: list })
        refused.openForEpisode(apiClient.foreign(list[6]))
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        finishedSpy.clear()
        send(refused)
        apiClient.addAnswers(record([stored("ep-x", "blocked", "The show has no air dates yet.")], true, "episode"))
        apiClient.turn()
        compare(finishedSpy.signalArguments[0][0], false)
        compare(rowIds(refused), ["ep-x", "ep-208"])
    }

    function test_the_same_answer_twice_still_gives_its_words() {
        var keys = ["S02E07", "S02E08"]
        var store = loadedStore()
        send(store)
        apiClient.addAnswers(intent(keys))
        apiClient.turn()
        compare(addResultSpy.count, 1)
        compare(store.sentWords, "Looking for 2 episodes.")
        // The same press made again elsewhere on the page: the server gives the same answer.
        var again = loadedStore()
        finishedSpy.clear()                                             // the spy now follows this store
        send(again)
        apiClient.addAnswers(intent(keys))
        apiClient.turn()
        compare(addResultSpy.count, 1)                                  // the client said nothing
        compare(finishedSpy.count, 1)
        compare(again.sentWords, "Looking for 2 episodes.")
    }

    function test_another_add_answered_in_the_same_turn_is_not_taken_for_this_one() {
        var store = loadedStore()
        send(store)
        var ours = apiClient.lastRequest("addToAcquisition").id
        // Find & Add adds a film meanwhile; both answers land before this press's end.
        apiClient.addMediaToAcquisition("movie", { title: "Iron Meadow", year: 2017 }, {})
        apiClient.addAnswers(intent(["S02E07", "S02E08"]), ours)
        apiClient.addAnswers({ created: true, existing: false, targetCounts: { total: 1 }, blockers: [],
                               detail: { subscription: { subscriptionId: "sub-9", title: "Iron Meadow", mediaType: "movie" },
                                         targets: [{ targetKey: "MOVIE" }] } }, "Iron Meadow")
        apiClient.turn()
        compare(finishedSpy.count, 1)
        compare(finishedSpy.signalArguments[0][0], true)
        compare(finishedSpy.signalArguments[0][1], "Asked for 2 episodes.")
        compare(store.sentIntentId, "")
    }

    function test_a_follow_up_that_failed_does_not_undo_the_press() {
        var store = loadedStore()
        slotFetches = true
        send(store)
        apiClient.addAnswers(intent(["S02E07", "S02E08"]))
        verify(apiClient.lastRequest("preferences").followUp)
        apiClient.preferencesFail("Internal Server Error")
        apiClient.turn()
        compare(finishedSpy.count, 1)
        compare(finishedSpy.signalArguments[0][0], true)
        compare(finishedSpy.signalArguments[0][1], "Looking for 2 episodes.")
    }

    function test_a_failed_press_keeps_everything_and_says_why() {
        var store = loadedStore()
        store.choose("selected_targets")
        store.setTicked("ep-208", false)
        send(store)
        // While it is out, the rows and the choices stay as they were.
        compare(rowIds(store), ["ep-207", "ep-208"])
        compare(store.tickedWords, "1 ticked")
        apiClient.addFails("Internal Server Error")
        apiClient.turn()
        compare(finishedSpy.count, 1)
        compare(finishedSpy.signalArguments[0][0], false)
        compare(finishedSpy.signalArguments[0][1], "Could not ask for them. Something went wrong on the server.")
        compare(ask.error, "Could not ask for them. Something went wrong on the server.")
        compare(store.tickedWords, "1 ticked")
        compare(rowIds(store), ["ep-207", "ep-208"])
        // "Try again" sends the same again.
        var first = apiClient.canonical(sentOptions().args[2])
        verify(ask.retry())
        compare(apiClient.sent("addMediaToAcquisition"), 2)
        compare(apiClient.canonical(sentOptions().args[2]), first)
        apiClient.addAnswers(intent(["S02E07"], {}, "selected_targets"))
        apiClient.turn()
        compare(finishedSpy.signalArguments[1][1], "Looking for 1 episode.")
    }

    function test_a_press_that_never_answers_is_given_up_modestly() {
        var store = loadedStore()
        ask.limit = 50
        send(store)
        tryCompare(finishedSpy, "count", 1)
        compare(finishedSpy.signalArguments[0][0], false)
        compare(finishedSpy.signalArguments[0][1], "No answer came. Check whether it happened before you try again.")
        compare(store.gettableCount, 2)                                 // nothing is assumed
        apiClient.addAnswers(intent(["S02E07", "S02E08"]))
        apiClient.turn()
        compare(finishedSpy.count, 1)                                   // no longer its own
    }

    function test_episodes_just_asked_for_stay_out_until_the_server_says_otherwise() {
        var store = loadedStore()
        send(store)
        apiClient.addAnswers(intent(["S02E07", "S02E08"]))
        apiClient.turn()
        compare(store.gettableCount, 0)
        compare(rowIds(store), [])
        // A list asked for before the press, answered after it: still missing there.
        listCame(store, seasonTwo())
        compare(store.gettableCount, 0)
        verify(store.openForEpisode(apiClient.foreign(episode(7))))
        compare(store.noteWords, "E7 is already being looked for.")
        // The server's word: E7 is being looked for, E8 found nothing.
        listCame(store, seasonTwo({ 7: { acquisition: { state: "searching", action: "view_progress" } },
                                    8: { acquisition: { state: "searching" } } }))
        compare(store.gettableCount, 0)
        listCame(store, seasonTwo({ 7: { acquisition: { state: "searching" } },
                                    8: { acquisition: { state: "no_results", action: "search_again" } } }))
        compare(rowIds(store), ["ep-208"])
        compare(row(store, "ep-208").whyWords, "Nothing found last time")
        // Another title: nothing of the last one is kept.
        store.mediaId = "media-2"
        listCame(store, seasonTwo())
        compare(store.gettableCount, 2)
    }

    // get-episodes-4: a search that ended at once leaves the episode offered in every list: it
    // is offered again by the second list after the answer (the first may have been asked for
    // before the press).
    function test_episodes_just_asked_for_come_back_at_the_second_list() {
        var store = loadedStore()
        send(store)
        apiClient.addAnswers(intent(["S02E07", "S02E08"]))
        apiClient.turn()
        compare(store.gettableCount, 0)
        listCame(store, seasonTwo())
        compare(store.gettableCount, 0)
        listCame(store, seasonTwo({ 7: { acquisition: { state: "no_results", action: "search_again" } },
                                    8: { acquisition: { state: "failed", action: "try_again" } } }))
        compare(rowIds(store), ["ep-207", "ep-208"])
        verify(store.openForEpisode(apiClient.foreign(episode(7, { acquisition: { state: "no_results", action: "search_again" } }))))
        compare(store.noteWords, "")
        compare(store.scope, "episode")
    }

    // get-new-2: only lists that came from the server count towards the two. The page hands
    // the list it holds in again each time the sheet opens; that is not a new list. The page
    // may give the list's number before or after the list.
    function test_only_lists_from_the_server_count_towards_the_two() {
        var store = loadedStore({ listSerial: 4 })
        send(store)
        apiClient.addAnswers(intent(["S02E07", "S02E08"]))
        apiClient.turn()
        compare(store.gettableCount, 0)
        store.listSerial = 5                                            // the first list after the answer
        store.episodes = apiClient.foreign(seasonTwo())
        compare(store.gettableCount, 0)
        // Opened again, twice, with the same list handed in each time.
        store.episodes = apiClient.foreign(seasonTwo())
        verify(store.openForSeason())
        store.episodes = apiClient.foreign(seasonTwo())
        verify(store.openForSeason())
        compare(store.gettableCount, 0)
        compare(store.noteWords, "Every episode of Season 2 is in your library or already being looked for.")
        // The second list from the server, its number given after it: offered again.
        store.episodes = apiClient.foreign(seasonTwo())
        compare(store.gettableCount, 0)
        store.listSerial = 6
        compare(rowIds(store), ["ep-207", "ep-208"])
        compare(store.noteWords, "")
    }

    // get-new-3: the note never says the opposite of what the sheet offers.
    function test_the_note_follows_what_is_offered_while_the_sheet_is_open() {
        var store = loadedStore()
        send(store)
        apiClient.addAnswers(intent(["S02E07", "S02E08"]))
        apiClient.turn()
        verify(store.openForSeason())
        compare(store.noteWords, "Every episode of Season 2 is in your library or already being looked for.")
        // The server's word on both, and then a list in which E8 found nothing: E8 is offered,
        // and the note goes.
        listCame(store, seasonTwo({ 7: { acquisition: { state: "searching" } }, 8: { acquisition: { state: "searching" } } }))
        compare(store.noteWords, "Every episode of Season 2 is in your library or already being looked for.")
        listCame(store, seasonTwo({ 7: { acquisition: { state: "searching" } },
                                    8: { acquisition: { state: "no_results", action: "search_again" } } }))
        compare(rowIds(store), ["ep-208"])
        compare(store.noteWords, "")

        // Opened from E7 while it is being got; then E7 found nothing: it is offered, no note.
        verify(store.openForEpisode(apiClient.foreign(episode(7, { acquisition: { state: "searching" } }))))
        compare(store.noteWords, "Elixir is already getting E7.")
        listCame(store, seasonTwo({ 7: { acquisition: { state: "no_results", action: "search_again" } },
                                    8: { acquisition: { state: "no_results", action: "search_again" } } }))
        compare(choiceIds(store), ["episode", "season", "selected_targets", "range"])
        compare(store.noteWords, "")
        // And the other way: a list in which E7 is now being got says so.
        listCame(store, seasonTwo({ 7: { acquisition: { state: "searching" } },
                                    8: { acquisition: { state: "no_results", action: "search_again" } } }))
        compare(choiceIds(store), ["season"])
        compare(store.noteWords, "Elixir is already getting E7.")
        // Another season: nothing opened, nothing noted.
        store.seasonId = "season-3"
        compare(store.noteWords, "")
    }

    // Known N2: the words of a press that did nothing go once the person changes the choice,
    // and when the sheet opens.
    function test_a_refusal_is_forgotten_when_the_choice_changes() {
        var changes = [
            function(store) { verify(store.choose("selected_targets")) },
            function(store) { verify(store.setTicked("ep-208", false)) },
            function(store) { verify(store.pick("none")) },
            function(store) { store.setRun("7", "8") },
            function(store) { store.setPreferDub(true) },
            function(store) { verify(store.chooseSource("src-a")) },
            function(store) { verify(store.openForSeason()) },
            function(store) { verify(store.openForEpisode(apiClient.foreign(episode(7)))) }
        ]
        for (var i = 0; i < changes.length; ++i) {
            var store = loadedStore()
            send(store)
            apiClient.addAnswers(record([stored("S02E07", "blocked", "The show has no air dates yet."),
                                         stored("S02E08", "blocked", "The show has no air dates yet.")]))
            apiClient.turn()
            compare(store.refusedWords, "Could not ask for them. The server said: “The show has no air dates yet”.")
            changes[i](store)
            compare(store.refusedWords, "", "change " + i)
        }
    }

    function test_words_name_the_title_when_the_page_has_moved_on() {
        var store = loadedStore()
        send(store)
        store.mediaId = "media-2"
        store.details = apiClient.foreign({ title: "Lantern Bay", year: 2020, type: "series" })
        apiClient.addAnswers(intent(["S02E07", "S02E08"]))
        apiClient.turn()
        compare(finishedSpy.signalArguments[0][1], "Looking for 2 episodes of Paper Lanterns.")
    }

    // ---- signing out, another server, a sign-in that runs out ----

    function test_a_sign_out_mid_request_drops_everything_and_says_nothing() {
        var store = makeStore()
        store.openForSeason()
        apiClient.signOut()
        compare(apiClient.authToken, "")
        compare(store.sourcesState, "loading")
        compare(store.sourceChoices, [])
        apiClient.turn()
        verify(!store.canSend)

        // Signed in again: opened, asked, sent; then signed out while the press is out.
        apiClient.authToken = "token-2"
        store.openForSeason()
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        send(store)
        verify(apiClient.mediaAddLoading)
        apiClient.signOut()
        apiClient.turn()
        verify(apiClient.mediaAddLoading)                               // the client's flag stays up
        compare(finishedSpy.count, 0)                                   // nothing to tell anyone
        compare(ask.error, "")
        compare(store.sourceChoices, [])
        // The next person: the stuck flag means nothing to the store.
        apiClient.authToken = "token-3"
        store.openForSeason()
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        verify(store.canSend)
        compare(store.gettableCount, 2)
        verify(send(store))
    }

    function test_another_server_drops_what_can_download() {
        var store = loadedStore()
        compare(store.sourceName, "Comet")
        apiClient.changeServer("192.168.1.30:44301")
        compare(store.sourceChoices, [])
        compare(store.sourceName, "")
        verify(!store.canSend)
        apiClient.authToken = "token"
        store.openForSeason()
        compare(store.sourcesState, "loading")                          // the old record is not used
        apiClient.preferencesArrive(prefs({ tvSourceCandidates: [{ providerId: "src-x", label: "Elsewhere" }] }))
        apiClient.turn()
        compare(store.sourceId, "src-x")
    }

    function test_a_sign_in_that_runs_out_mid_press() {
        var store = loadedStore()
        send(store)
        apiClient.addFails("Invalid or expired token.", null, { status: 401 })
        compare(apiClient.authToken, "")
        apiClient.turn()
        compare(finishedSpy.count, 0)                                   // the frame asks to sign in
        compare(store.sourceChoices, [])
        verify(!store.canSend)
    }

    function test_a_press_waiting_for_a_renewed_sign_in_is_still_taken() {
        apiClient.hasRefreshToken = true
        var store = loadedStore()
        send(store)
        apiClient.addFails("Invalid or expired token.", null, { status: 401 })
        verify(apiClient.refreshInFlight)
        apiClient.renewed("token-renewed")
        apiClient.addAnswers(intent(["S02E07", "S02E08"]))
        apiClient.turn()
        compare(finishedSpy.count, 1)
        compare(finishedSpy.signalArguments[0][1], "Looking for 2 episodes.")
    }

    // ---- words ----

    function test_no_word_a_person_sees_is_a_code() {
        var store = loadedStore({ episodes: mixedSeason() })
        var said = [store.titleWords, store.subtitleWords, store.loadingWords, store.noneWords, store.noneActionWords,
                    store.runHintWords, store.dubWords, store.sourceLabelWords, store.summaryWords, store.buttonWords,
                    store.failWords, store.howMuchWords, store.episodesWords, store.singleSourceWords, store.runWords]
        for (var i = 0; i < store.choices.count; ++i) {
            said.push(store.choices.get(i).title, store.choices.get(i).detail)
        }
        for (var r = 0; r < store.rows.count; ++r) {
            said.push(store.rows.get(r).title, store.rows.get(r).whyWords)
        }
        for (var c = 0; c < store.sourceChoices.length; ++c) {
            said.push(store.sourceChoices[c].text)
        }
        for (var p = 0; p < store.picks.length; ++p) {
            said.push(store.picks[p].text)
        }
        store.openForEpisode(apiClient.foreign(episode(7)))
        said.push(store.choices.get(0).detail)
        var banned = /provider|acquisition|target|scope|source|extension|monitored|one-shot|one_shot|request|S\d\dE\d\d|\(/i
        for (var w = 0; w < said.length; ++w) {
            verify(!banned.test(String(said[w])), "a code on screen: " + said[w])
        }
    }

    // With one episode to ask for "Some episodes" is not offered, so its tick is not a control:
    // a press on it is refused and nothing changes.
    function test_the_tick_of_the_only_episode_is_not_taken() {
        var store = makeStore({ episodes: seasonTwo({ 8: { has_file: true } }) })   // only 7 is missing
        verify(store.openForSeason())
        apiClient.preferencesArrive(prefs())
        apiClient.turn()
        compare(store.rows.count, 1)
        var before = store.summaryWords
        compare(store.setTicked(store.rows.get(0).id, false), false)
        compare(store.rows.get(0).ticked, true)
        compare(store.summaryWords, before)
        compare(store.scope, "season")
    }
}
