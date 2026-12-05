import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/find" as Find
import "../../src/qml/glasshouse/settings" as Settings
import "../../src/qml/glasshouse/downloads" as Downloads
import "support" as Support

// The store behind the search of Find & Add, alone, on the stand-in client: when it searches
// and when it asks for nothing, which answer it takes, its states and their words, the rows and
// how they are kept, who found each result, "Search in", where an add goes and exactly what it
// sends, what an add's failure means, and where each result stands in Downloads. The client is
// used unkindly on purpose: ends come a turn after their answer, the same answer twice says
// nothing, an older search fails after a newer one was sent, another answer lands in the same
// turn, the empty search wipes the shared result, and a sign-out cuts things off.
TestCase {
    id: testCase
    name: "GlasshouseFindStore"
    when: windowShown

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // A fresh client, the stores a page holds, and two rows' Asks.
    Component {
        id: rigMaker
        Item {
            property alias client: apiClient
            property alias store: search
            property alias find: findStore
            property alias downloads: downloadsStore
            property alias askA: askA
            property alias askB: askB
            Support.FindClient { id: apiClient }
            Settings.FindStore { id: findStore; loadLimit: 500 }
            Downloads.DownloadsStore { id: downloadsStore; active: false }
            Find.SearchStore {
                id: search
                find: findStore
                downloads: downloadsStore
                typingPause: 40
                slowAfter: 250
                searchLimit: 500
                loadLimit: 500
            }
            Glasshouse.Ask { id: askA; failWords: search.addFailWords }
            Glasshouse.Ask { id: askB; failWords: search.addFailWords }
        }
    }

    property var rig: null
    property var client: null
    property var store: null
    property var find: null
    property var askA: null
    property var askB: null

    SignalSpy { id: addedSpy; signalName: "added" }
    SignalSpy { id: removedSpy; signalName: "rowsRemoved" }
    SignalSpy { id: resetSpy; signalName: "modelReset" }
    SignalSpy { id: resultSpy; signalName: "mediaFindResultChanged" }
    SignalSpy { id: addResultSpy; signalName: "mediaAddResultChanged" }

    function init() {
        rig = createTemporaryObject(rigMaker, host)
        client = rig.client
        store = rig.store
        find = rig.find
        askA = rig.askA
        askB = rig.askB
        addedSpy.clear(); addedSpy.target = store
        removedSpy.clear(); removedSpy.target = store.rows
        resetSpy.clear(); resetSpy.target = store.rows
        resultSpy.clear(); resultSpy.target = client
        addResultSpy.clear(); addResultSpy.target = client
    }

    // ---- the shapes: the server's own ----

    function provider(id, name, code) {
        return { providerId: id, extensionId: code, instanceId: id + "-i", instanceName: name, capability: "search",
                 implementation: code, healthState: "healthy", mediaTypes: ["tv"], label: name + " (" + code + ")" }
    }
    function tvTargets() {
        return {
            searchProviders: [provider("p-sonarr", "Sonarr", "sonarr"), provider("p-sonarr4k", "Sonarr 4K", "sonarr")],
            managerCandidates: [provider("m-sonarr", "Sonarr", "sonarr")],
            sourceCandidates: [provider("s-torrentio", "Torrentio", "torrentio")],
            defaultManagerProviderId: "m-sonarr", preferredManagerProviderId: null,
            defaultSourceProviderId: "s-torrentio", preferredSourceProviderId: null
        }
    }
    function movieTargets() {
        return {
            searchProviders: [provider("p-radarr", "Radarr", "radarr")],
            managerCandidates: [provider("m-radarr", "Radarr", "radarr")],
            sourceCandidates: [provider("s-torrentio", "Torrentio", "torrentio")],
            defaultManagerProviderId: "m-radarr", preferredManagerProviderId: null,
            defaultSourceProviderId: "s-torrentio", preferredSourceProviderId: null
        }
    }
    function animeTargets() {
        return {
            searchProviders: [provider("p-sonarr", "Sonarr", "sonarr")],
            managerCandidates: [provider("m-sonarr", "Sonarr", "sonarr")],
            sourceCandidates: [provider("s-torrentio", "Torrentio", "torrentio")],
            defaultManagerProviderId: "m-sonarr", defaultSourceProviderId: "s-torrentio"
        }
    }
    function ids(change) {
        return Object.assign({ imdb: null, tmdb: null, tvdb: null, tvdbSeries: null, tvdbMovie: null, anilist: null,
                               anidb: null, mal: null, kitsu: null }, change || ({}))
    }
    function show(title, year, idChange, by, label) {
        return { title: title, type: "series", year: year, externalIds: ids(idChange),
                 description: "When the keeper of the <b>harbour light</b> goes missing\n on the night of the storm.",
                 posterUrl: "https://img.example/" + title.length + ".jpg", popularityScore: 12.5,
                 sourceProviderIds: by === undefined ? ["p-sonarr"] : by,
                 sourceLabels: label === undefined ? ["Sonarr (sonarr)"] : label }
    }
    function lanternBay() { return show("Lantern Bay", 2020, { imdb: "tt1000001", tmdb: "5001", tvdbSeries: "81189" }) }
    function lanternmaker() {
        return show("The Lanternmaker", 2017, { imdb: "tt1000002", tvdbSeries: "81190" }, ["p-sonarr4k"], ["Sonarr 4K (sonarr)"])
    }
    function lanternWatch() { return show("Lantern Watch", 2016, { tvdbSeries: "81300" }) }
    function lamplight() {
        var one = show("Lamplight Lane", 2021, {}, ["p-sonarr4k"], ["Sonarr 4K (sonarr)"])
        one.posterUrl = null
        return one
    }
    function tvAnswer(words, results, errors) {
        return { query: words, mediaType: "tv", results: results, providerErrors: errors || [] }
    }
    function film(title, year, by, label) {
        return { title: title, type: "movie", year: year, externalIds: ids({ imdb: "tt20" + year, tmdb: "70" + year, tvdbMovie: "9" + year }),
                 description: "A retired lighthouse keeper and his grandson restore the old lamp.", posterUrl: null,
                 popularityScore: null, sourceProviderIds: by === undefined ? ["p-radarr"] : by,
                 sourceLabels: label === undefined ? ["Radarr (radarr)"] : label }
    }
    // The record of where titles come from, in the server's shape. `tvManager` names a saved
    // manager for TV shows; else Elixir's own sources are saved for every kind.
    function preferences(tvManager, empty) {
        var sonarr = provider("m-sonarr", "Sonarr", "sonarr"), radarr = provider("m-radarr", "Radarr", "radarr")
        var torrentio = provider("s-torrentio", "Torrentio", "torrentio")
        return {
            preferences: {
                moviesDefaultManagerProviderId: null, tvDefaultManagerProviderId: tvManager ? tvManager : null,
                animeDefaultManagerProviderId: null,
                moviesDefaultSourceProviderId: empty ? null : "s-torrentio",
                tvDefaultSourceProviderId: tvManager || empty ? null : "s-torrentio",
                animeDefaultSourceProviderId: empty ? null : "s-torrentio",
                languagePreference: {}, streamHttpEgressPolicy: "auto_http_only"
            },
            moviesManagerCandidates: empty ? [] : [radarr], tvManagerCandidates: empty ? [] : [sonarr],
            animeManagerCandidates: empty ? [] : [sonarr],
            moviesSourceCandidates: empty ? [] : [torrentio], tvSourceCandidates: empty ? [] : [torrentio],
            animeSourceCandidates: empty ? [] : [torrentio], sourceSuiteProviders: []
        }
    }
    function loadFind(record) {
        find.load()
        client.preferencesArrive(record)
        client.catalogArrives({ installed: [], available: [], core_extensions: [] })
        client.turn()
        verify(find.loaded)
    }
    // An acquisition answer, as the server gives it, for a subscription.
    function acquired(id, title, mediaType) {
        return { created: true, existing: false, expandedTargetCount: 1,
                 targetCounts: { pending: 1, searching: 0, submitted: 0, blocked: 0, imported: 0, excluded: 0, total: 1 },
                 blockers: [], detail: { subscription: { subscriptionId: id, title: title, mediaType: mediaType || "series",
                                                         requestMode: "monitored" }, targets: [] } }
    }

    // ---- small helpers ----

    function rowOf(title) {
        for (var i = 0; i < store.rows.count; ++i) {
            if (store.rows.get(i).title === title) {
                return store.rows.get(i)
            }
        }
        return null
    }
    function titles() {
        var out = []
        for (var i = 0; i < store.rows.count; ++i) {
            out.push(store.rows.get(i).title)
        }
        return out
    }
    function buttons(title) {
        var row = rowOf(title)
        return row === null ? [] : row.buttons.map(function(one) {
            return one.id + "|" + one.text + "|" + (one.primary ? "blue" : "quiet") + (one.enabled ? "" : "|off")
        })
    }
    function finds() { return client.sent("findMedia") }
    function lastFind() { return client.last("findMedia").args }
    // The page in sight, the look for add-ons answered for the kind shown.
    function shown(targets) {
        store.active = true
        compare(finds(), 1)
        compare(lastFind()[0], "")
        client.targetsArrive(targets || movieTargets(), "")
        client.turn()
    }
    // A search for `words` of `kind`, answered whole, its end let through.
    // A change of kind with words typed searches at once; else Return does.
    function searched(kind, words, targets, answer) {
        var before = finds()
        store.setQuery(words)
        if (store.kind !== kind) {
            store.setKind(kind)
        } else {
            store.searchNow()
        }
        compare(finds(), before + 1)
        verify(client.searchAnswers(targets, answer, words) !== 0)
        client.turn()
    }
    function tvShown() {
        store.active = true
        client.targetsArrive(movieTargets(), "")
        client.turn()
        searched("series", "lantern", tvTargets(), tvAnswer("lantern", [lanternBay(), lanternmaker(), lamplight()]))
        compare(store.searchState, "results")
    }
    function runAdd(ask, title) {
        var key = rowOf(title).key
        verify(ask.run(function() { store.add(key, ask.ticket) }))
        return key
    }

    // ---- what is asked, and when ----

    function test_a_new_store_shows_nothing_the_client_held() {
        client.mediaFindResult = tvAnswer("lantern", [lanternBay()])
        client.mediaAddResult = { intentId: "old", title: "Lantern Bay" }
        store.active = true
        compare(store.rows.count, 0)
        compare(store.searchState, "empty")
        compare(store.stateWords, "Find a movie, show or anime by name, then add it. Elixir gets it for you, and you can follow it in Downloads.")
        // One look for which add-ons can search movies, under a ticket, and nothing else.
        compare(finds(), 1)
        compare(lastFind()[0], "")
        compare(lastFind()[1], "movie")
        verify(client.calls[0].ticket !== 0)
        compare(client.requests.length, 1)
        compare(client.requests[0].path, "/api/v1/find/targets?media_type=movies")
        client.targetsArrive(movieTargets(), "")
        compare(store.searchInOptions.length, 0)   // nothing taken before its own ticket ends
        client.turn()
        compare(store.rows.count, 0)
        compare(store.searchInOptions.length, 2)
    }

    // An add-on installed meanwhile, or a change made elsewhere, is seen when the page comes back.
    function test_coming_back_into_sight_looks_again_for_the_add_ons() {
        shown()
        compare(store.searchInOptions.length, 2)
        store.active = false
        store.active = true
        compare(finds(), 2)
        compare(lastFind()[0], "")
        compare(lastFind()[1], "movie")
        // Once per showing: while that look is out, showing again asks nothing more.
        store.active = false
        store.active = true
        compare(finds(), 2)
        client.targetsArrive(tvTargets(), "")
        client.turn()
        compare(store.searchInOptions.length, 3)
        // With words typed, or a search out, the rows answer the words: no look.
        store.setQuery("lantern")
        store.searchNow()
        compare(finds(), 3)
        store.active = false
        store.active = true
        compare(finds(), 3)
        client.searchAnswers(tvTargets(), tvAnswer("lantern", [lanternBay()]), "lantern")
        client.turn()
        store.active = false
        store.active = true
        compare(finds(), 3)
    }

    // What a row shows is the store's own copy: a later answer to the client does not reach it.
    function test_the_rows_keep_their_own_answer_when_the_client_answers_another() {
        tvShown()
        var key = rowOf("Lantern Bay").key
        client.findMedia("harbour", "tv", [])
        client.searchAnswers(movieTargets(), tvAnswer("harbour", [lanternWatch()]), "harbour")
        client.turn()
        client.setDownloads({ items: [] })          // the rows are made again
        compare(titles(), ["Lantern Bay", "The Lanternmaker", "Lamplight Lane"])
        compare(store.itemOf(key).title, "Lantern Bay")
        compare(store.searchInOptions.length, 3)
    }

    function test_nothing_is_asked_while_hidden_and_what_was_asked_is_owed() {
        store.setQuery("lantern")
        store.setKind("series")
        store.searchNow()
        wait(120)
        compare(finds(), 0)
        compare(client.requests.length, 0)
        store.active = true
        // The owed search goes, once, for the words and kind chosen; no look is needed.
        compare(finds(), 1)
        compare(lastFind()[0], "lantern")
        compare(lastFind()[1], "series")
        compare(lastFind()[2], [])
        wait(120)
        compare(finds(), 1)
        // A search that is out when the page is hidden is still taken.
        store.active = false
        client.searchAnswers(tvTargets(), tvAnswer("lantern", [lanternBay()]), "lantern")
        client.turn()
        compare(titles(), ["Lantern Bay"])
    }

    function test_typing_waits_one_letter_searches_nothing_and_return_searches() {
        shown()
        store.setQuery("l")
        compare(store.searchState, "short")
        compare(store.stateWords, "Keep typing, or press Return to search.")
        wait(120)
        compare(finds(), 1)
        // Two letters and a pause; letters typed in the pause make one search of the last words.
        store.setQuery("la")
        store.setQuery("lan")
        store.setQuery("lantern")
        compare(finds(), 1)
        compare(store.searchState, "first")
        tryVerify(function() { return finds() === 2 })
        compare(lastFind()[0], "lantern")
        compare(lastFind()[1], "movie")
        verify(client.last("findMedia").ticket !== 0)
        wait(120)
        compare(finds(), 2)
        // Return searches at once, even one letter.
        store.setQuery("l")
        store.searchNow()
        compare(finds(), 3)
        compare(lastFind()[0], "l")
        // Return on nothing does nothing.
        store.setQuery("   ")
        verify(!store.searchNow())
        compare(finds(), 3)
    }

    function test_clearing_asks_nothing_and_lets_the_search_go() {
        tvShown()
        var before = finds()
        store.setQuery("lanterns")
        store.searchNow()
        compare(finds(), before + 1)
        store.setQuery("")
        compare(finds(), before + 1)
        compare(store.searchState, "empty")
        compare(store.rows.count, 0)
        verify(!store.searching)
        // The search let go of answers: nothing comes back.
        client.searchAnswers(tvTargets(), tvAnswer("lanterns", [lanternBay()]), "lanterns")
        client.turn()
        compare(store.rows.count, 0)
        compare(store.searchState, "empty")
        wait(120)
        compare(finds(), before + 1)
    }

    function test_the_same_answer_twice_still_ends_the_search() {
        tvShown()
        removedSpy.clear()
        resetSpy.clear()
        var before = resultSpy.count
        store.searchNow()
        verify(store.searching)
        compare(store.searchState, "again")
        client.searchAnswers(tvTargets(), tvAnswer("lantern", [lanternBay(), lanternmaker(), lamplight()]), "lantern")
        compare(resultSpy.count, before)          // the client says nothing of the same answer
        verify(store.searching)                   // nor has the ticket ended yet
        client.turn()
        verify(!store.searching)
        compare(store.searchState, "results")
        compare(store.countWords, "3 results for “lantern”")
        compare(removedSpy.count, 0)
        compare(resetSpy.count, 0)
    }

    function test_rows_stay_dimmed_while_searching_again_and_are_kept_in_place() {
        tvShown()
        resetSpy.clear()
        var key = rowOf("Lantern Bay").key
        var before = finds()
        verify(!store.dimmed)
        store.setQuery("lanterns")
        tryVerify(function() { return finds() === before + 1 })
        compare(store.searchState, "again")
        verify(store.dimmed)
        compare(store.rows.count, 3)
        compare(store.countWords, "Searching for “lanterns”…")
        client.searchAnswers(tvTargets(), tvAnswer("lanterns", [lanternBay(), lanternWatch()]), "lanterns")
        client.turn()
        compare(store.searchState, "results")
        verify(!store.dimmed)
        compare(titles(), ["Lantern Bay", "Lantern Watch"])
        compare(rowOf("Lantern Bay").key, key)
        compare(resetSpy.count, 0)
        compare(store.countWords, "2 results for “lanterns”")
    }

    function test_an_older_search_failing_after_a_newer_one_is_not_this_search() {
        tvShown()
        // The first half of the older search went well: its own search is out.
        store.setQuery("lanterns")
        store.searchNow()
        client.targetsArrive(tvTargets(), "lanterns")
        store.setQuery("lanternss")
        store.searchNow()
        var older = client.findFails("Connection refused", "lanterns")
        verify(older !== 0)
        client.turn()
        verify(store.searching)
        compare(store.searchState, "again")
        compare(store.stateWords, "")
        // And the older one failing in its first half.
        store.setQuery("lant")
        store.searchNow()
        client.findFails("Connection refused", "lanternss")
        client.turn()
        verify(store.searching)
        client.searchAnswers(tvTargets(), tvAnswer("lant", [lanternWatch()]), "lant")
        client.turn()
        compare(store.searchState, "results")
        compare(titles(), ["Lantern Watch"])
    }

    function test_a_failure_of_the_search_half_is_a_failure() {
        tvShown()
        store.setQuery("lanterns")
        store.searchNow()
        client.targetsArrive(tvTargets(), "lanterns")
        client.findFails("Connection refused", "lanterns", { status: 0 })
        client.turn()
        compare(store.searchState, "failed")
        compare(store.stateWords, "Could not search.")
        compare(store.stateDetailWords, "The server did not answer.")
        compare(store.stateServerWords, "")
        verify(store.canRetrySearch)
        verify(store.dimmed)                      // the rows shown stay under it
        compare(store.rows.count, 3)
        // The server's own words go under "Details".
        var before = finds()
        store.retrySearch()
        compare(finds(), before + 1)
        client.findFails("Search provider id is not valid", "lanterns", { status: 400 })
        client.turn()
        compare(store.stateDetailWords, "")
        compare(store.stateServerWords, "“Search provider id is not valid”")
    }

    function test_a_newer_answer_is_not_overwritten_by_an_older_one() {
        tvShown()
        store.setQuery("lanterns")
        store.searchNow()
        store.setQuery("lamp")
        store.searchNow()
        client.searchAnswers(tvTargets(), tvAnswer("lamp", [lamplight()]), "lamp")
        client.turn()
        compare(titles(), ["Lamplight Lane"])
        // The older one's first half comes late; its ticket ends ok and is dropped.
        client.targetsArrive(tvTargets(), "lanterns")
        client.turn()
        compare(titles(), ["Lamplight Lane"])
        compare(store.searchState, "results")
        compare(store.shownQuery, "lamp")
    }

    function test_an_answer_replaced_in_the_same_turn_is_not_taken() {
        tvShown()
        store.setQuery("lamp")
        store.searchNow()
        client.searchAnswers(tvTargets(), tvAnswer("lamp", [lamplight()]), "lamp")
        // Something else empties the shared result before this search's ticket ends.
        client.findMedia("", "tv", [])
        client.targetsArrive(tvTargets(), "")
        client.turn()
        compare(titles(), ["Lantern Bay", "The Lanternmaker", "Lamplight Lane"])
        compare(store.searchState, "failed")
        compare(store.stateWords, "Could not search.")
        verify(store.canRetrySearch)
    }

    function test_a_slow_search_says_so_and_gives_up() {
        tvShown()
        store.setQuery("lanterns")
        store.searchNow()
        compare(store.slowWords, "")
        tryCompare(store, "searchSlow", true, 2000)
        compare(store.slowWords, "This can take a while when an add-on is slow.")
        verify(store.searching)
        tryCompare(store, "searchState", "tooLong", 2000)
        compare(store.stateWords, "Search took too long.")
        verify(store.canRetrySearch)
        verify(!store.searching)
        compare(store.slowWords, "")
        // An answer after the give-up is not taken.
        client.searchAnswers(tvTargets(), tvAnswer("lanterns", [lanternWatch()]), "lanterns")
        client.turn()
        compare(store.searchState, "tooLong")
        compare(store.rows.count, 3)
        var before = finds()
        store.retrySearch()
        compare(finds(), before + 1)
        compare(lastFind()[0], "lanterns")
    }

    function test_nothing_found_says_where_else_to_look() {
        store.active = true
        searched("movie", "lanturn", movieTargets(), { query: "lanturn", mediaType: "movies", results: [], providerErrors: [] })
        compare(store.searchState, "nothing")
        compare(store.stateWords, "Nothing found for “lanturn”.")
        compare(store.stateDetailWords, "Check the spelling, or look under TV shows or Anime.")
        searched("series", "lanturn", tvTargets(), tvAnswer("lanturn", []))
        compare(store.stateDetailWords, "Check the spelling, or look under Movies or Anime.")
        verify(!store.canRetrySearch)
    }

    // An add-on that could not search is not a spelling mistake.
    function test_add_ons_that_could_not_search_are_not_a_wrong_spelling() {
        tvShown()
        // The only add-on asked failed, and nothing came back: the search was not done.
        store.setPicked("p-sonarr", true)
        verify(client.searchAnswers(tvTargets(), tvAnswer("lantern", [], [{ providerId: "p-sonarr", message: "Timed out." }]), "lantern") !== 0)
        client.turn()
        compare(store.searchState, "failed")
        compare(store.stateWords, "Could not search.")
        compare(store.stateDetailWords, "Sonarr could not search.")
        compare(store.stateServerWords, "“Timed out”")
        verify(store.canRetrySearch)
        compare(store.rows.count, 0)
        var before = finds()
        store.retrySearch()
        compare(finds(), before + 1)
        compare(lastFind()[2], ["p-sonarr"])
        // Every add-on asked failed.
        store.setPicked("", true)
        client.searchAnswers(tvTargets(), tvAnswer("lantern", [], [{ providerId: "p-sonarr", message: "Timed out." },
                                                               { providerId: "p-sonarr4k", message: "Refused." }]), "lantern")
        client.turn()
        compare(store.searchState, "failed")
        compare(store.stateDetailWords, "The add-ons could not search.")
        compare(store.stateServerWords, "Sonarr: “Timed out”\nSonarr 4K: “Refused”")
        verify(store.canRetrySearch)
        // One of two failed and the other found nothing: no spelling line, the note, and "Try again".
        searched("series", "lantern", tvTargets(), tvAnswer("lantern", [], [{ providerId: "p-sonarr4k", message: "Refused." }]))
        compare(store.searchState, "nothing")
        compare(store.stateWords, "Nothing found for “lantern”.")
        compare(store.stateDetailWords, "")
        compare(store.noteWords, "Sonarr 4K could not search.")
        verify(store.canRetrySearch)
        before = finds()
        verify(store.retrySearch())
        compare(finds(), before + 1)
    }

    // ---- the kind and "Search in" ----

    function test_changing_the_kind_searches_once_and_picks_are_kept_per_kind() {
        tvShown()
        var before = finds()
        store.setPicked("p-sonarr4k", true)
        compare(finds(), before + 1)
        compare(lastFind()[2], ["p-sonarr4k"])
        client.searchAnswers(tvTargets(), tvAnswer("lantern", [lanternmaker()]), "lantern")
        client.turn()
        store.setKind("anime")
        compare(finds(), before + 2)
        compare(lastFind()[0], "lantern")
        compare(lastFind()[1], "anime")
        compare(lastFind()[2], [])
        wait(120)
        compare(finds(), before + 2)
        compare(store.placeholderWords, "Search for an anime")
        store.setKind("series")
        compare(finds(), before + 3)
        compare(lastFind()[2], ["p-sonarr4k"])
        verify(store.isPicked("p-sonarr4k"))
        verify(!store.isPicked(""))
        // With nothing typed a change of kind looks for its add-ons; with one letter, nothing.
        store.setQuery("")
        store.setKind("movie")
        compare(finds(), before + 4)
        compare(lastFind()[0], "")
        compare(lastFind()[1], "movie")
        store.setQuery("l")
        store.setKind("anime")
        compare(finds(), before + 4)
    }

    function test_search_in_lists_only_add_ons_that_can_search() {
        store.active = true
        client.targetsArrive(movieTargets(), "")
        client.turn()
        verify(!store.searchInShown)              // Radarr alone
        compare(store.searchInWords, "Search in: everywhere")
        searched("series", "lantern", tvTargets(), tvAnswer("lantern", [lanternBay()]))
        verify(store.searchInShown)
        compare(store.searchInOptions.map(function(one) { return one.id + "|" + one.text + "|" + one.picked }),
                ["|Everywhere|true", "p-sonarr|Sonarr|false", "p-sonarr4k|Sonarr 4K|false"])
        store.setPicked("p-sonarr", true)
        compare(lastFind()[2], ["p-sonarr"])
        compare(store.searchInWords, "Search in: Sonarr")
        store.setPicked("p-sonarr4k", true)
        compare(lastFind()[2], ["p-sonarr", "p-sonarr4k"])
        compare(store.searchInWords, "Search in: 2 add-ons")
        store.setPicked("", true)
        compare(lastFind()[2], [])
        compare(store.searchInWords, "Search in: everywhere")
        // Anime: the server asks no add-on unless one is named.
        searched("anime", "moon", animeTargets(), { query: "moon", mediaType: "anime", results: [], providerErrors: [] })
        verify(store.searchInShown)
        compare(store.searchInOptions[0].text, "Elixir's own lookup")
        compare(store.searchInWords, "Search in: Elixir's own lookup")
    }

    // ---- the rows ----

    function test_a_row_says_what_it_is_and_who_found_it() {
        tvShown()
        var bay = rowOf("Lantern Bay")
        compare(bay.yearWords, "2020")
        compare(bay.kindWords, "TV show")
        compare(bay.foundWords, "found by Sonarr")
        compare(bay.subWords, "TV show · found by Sonarr")
        compare(bay.about, "When the keeper of the harbour light goes missing on the night of the storm.")
        compare(bay.posterUrl, "https://img.example/11.jpg")
        compare(bay.key, "series::imdb:tt1000001")
        compare(rowOf("The Lanternmaker").foundWords, "found by Sonarr 4K")
        compare(rowOf("Lamplight Lane").posterUrl, "")
        compare(rowOf("Lamplight Lane").letter, "L")
        compare(rowOf("Lamplight Lane").key, "series::lamplight lane::2021")
        // Found by two; by a label alone; by Elixir's own lookup.
        var both = lanternWatch()
        both.sourceProviderIds = ["p-sonarr", "p-sonarr4k"]
        var labelled = show("Harbour Fair", 2019, { tmdb: "88" }, [], ["Sonarr 4K (sonarr)"])
        var own = show("Night Ferry", 2018, { tmdb: "89" }, [], ["Elixir Metadata"])
        var none = show("Salt Lines", 2015, { tmdb: "90" }, [], [])
        searched("series", "lanterns", tvTargets(), tvAnswer("lanterns", [both, labelled, own, none]))
        compare(rowOf("Lantern Watch").foundWords, "found by Sonarr and Sonarr 4K")
        compare(rowOf("Harbour Fair").foundWords, "found by Sonarr 4K")
        compare(rowOf("Night Ferry").foundWords, "found by Elixir's own lookup")
        compare(rowOf("Salt Lines").foundWords, "found by Elixir's own lookup")
        // The raw result is kept for the sheet.
        compare(store.itemOf(rowOf("Night Ferry").key).externalIds.tmdb, "89")
    }

    function test_one_add_on_that_could_not_search_is_said_once() {
        store.active = true
        var lookup = film("Lantern Hill", 2022, [], ["Elixir Metadata"])
        searched("movie", "lantern", movieTargets(), { query: "lantern", mediaType: "movies", results: [lookup],
            providerErrors: [{ providerId: "p-radarr", message: "the stack extension failed this request" }] })
        compare(store.noteWords, "Radarr could not search. The results below come from Elixir's own lookup.")
        compare(store.noteDetailWords, "“the stack extension failed this request”")
        compare(rowOf("Lantern Hill").subWords, "Movie · found by Elixir's own lookup")
        searched("series", "lantern", tvTargets(), tvAnswer("lantern", [lanternBay()],
            [{ providerId: "p-sonarr4k", message: "Timed out." }]))
        compare(store.noteWords, "Sonarr 4K could not search. The results below come from the others.")
        searched("series", "lamp", tvTargets(), tvAnswer("lamp", []))
        compare(store.noteWords, "")
    }

    function test_the_buttons_of_each_kind_of_result() {
        loadFind(preferences())
        tvShown()
        compare(buttons("Lantern Bay"), ["choose|Choose episodes…|quiet", "add|Add show|blue"])
        searched("anime", "moon", animeTargets(), { query: "moon", mediaType: "anime", providerErrors: [],
            results: [Object.assign(show("Moonlit Relay", 2023, { anilist: "77" }, [], ["Elixir Metadata"]), { type: "anime" })] })
        compare(buttons("Moonlit Relay"), ["choose|Choose episodes…|quiet", "add|Add anime|blue"])
        searched("movie", "hill", movieTargets(), { query: "hill", mediaType: "movies", results: [film("Lantern Hill", 2022)], providerErrors: [] })
        compare(buttons("Lantern Hill"), ["add|Add|blue"])
    }

    // ---- where an add goes, and what it sends ----

    function test_the_where_line() {
        verify(!store.whereShown)                 // not before the record is in
        loadFind(preferences())
        verify(store.whereShown)
        compare(store.whereWords, "New movies come through Elixir's own sources.")
        compare(store.whereAction, "change")
        compare(store.whereActionWords, "Change…")
        compare(store.whereTone, "")
        store.setKind("series")
        compare(store.whereWords, "New TV shows come through Elixir's own sources. “Add show” also gets new episodes as they come out; “Choose episodes…” gets only what you tick.")
        compare(store.changeValue, "suite")
        compare(store.changeOptions.map(function(one) { return one.value }), ["auto", "suite", "manager:m-sonarr"])
        store.setKind("anime")
        compare(store.whereWords, "New anime come through Elixir's own sources. “Add anime” also gets new episodes as they come out; “Choose episodes…” gets only what you tick.")
        // Someone who may not change it sees no "Change…".
        client.capabilities = ["settings_view"]
        compare(store.whereAction, "")
        verify(!store.canChange)
        // Through a manager, and letting Elixir choose.
        client.capabilities = ["settings_manage"]
        find.load()
        client.preferencesArrive(preferences("m-sonarr"))
        client.turn()
        store.setKind("series")
        compare(store.whereWords, "New TV shows come through Sonarr. “Add show” hands the show to Sonarr, and cannot be taken back from here.")
        var auto = preferences(null, false)
        auto.preferences.tvDefaultSourceProviderId = null
        find.load()
        client.preferencesArrive(auto)
        client.turn()
        compare(store.whereWords, "Elixir chooses where new TV shows come from.")
    }

    function test_an_add_through_elixirs_own_sources_sends_the_chosen_source_and_route() {
        loadFind(preferences())
        tvShown()
        var key = runAdd(askA, "Lantern Bay")
        compare(client.sent("addMediaToAcquisition"), 1)
        compare(client.sent("addMediaToManager"), 0)
        var call = client.last("addMediaToAcquisition")
        compare(call.ticket, askA.ticket)
        compare(call.args[0], "series")
        compare(call.args[1], lanternBay())
        compare(call.args[2], { sourceSelectionRoute: "suite:default", sourceSelectionMode: "suite", sourceSuiteId: "default",
                                sourceProviderId: "s-torrentio" })
        compare(client.lastRequest("addToAcquisition").body, {
            mediaType: "series", title: "Lantern Bay", year: 2020, externalIds: ids({ imdb: "tt1000001", tmdb: "5001", tvdbSeries: "81189" }),
            sourceProviderId: "s-torrentio", sourceSelectionRoute: "suite:default", sourceSelectionMode: "suite", sourceSuiteId: "default" })
        verify(rowOf("Lantern Bay").adding)
        compare(buttons("Lantern Bay"), ["choose|Choose episodes…|quiet|off", "add|Adding|blue|off"])
        // Other rows stay usable, and a second press of the same row sends nothing.
        compare(buttons("The Lanternmaker"), ["choose|Choose episodes…|quiet", "add|Add show|blue"])
        verify(!store.add(key, 999))
        compare(client.sent("addMediaToAcquisition"), 1)
        client.addAnswers(acquired("sub-1", "Lantern Bay"), "Lantern Bay")
        verify(rowOf("Lantern Bay").adding)       // the end comes a turn later
        client.turn()
        verify(!askA.busy)
        var row = rowOf("Lantern Bay")
        verify(!row.adding)
        compare(row.addedId, "sub-1")
        verify(row.asked)
        compare(row.pillWords, "Asked for")
        compare(row.standingWords, "Added. See Downloads for how it goes.")
        compare(row.downloadId, "sub-1")
        compare(buttons("Lantern Bay"), ["choose|Choose episodes…|quiet", "downloads|See in Downloads|quiet"])
        compare(addedSpy.count, 1)
        compare(addedSpy.signalArguments[0][0], key)
        compare(addedSpy.signalArguments[0][1], "sub-1")
        compare(addedSpy.signalArguments[0][2], "Lantern Bay")
    }

    function test_an_add_through_a_manager_sends_the_item_to_that_manager() {
        loadFind(preferences("m-sonarr"))
        tvShown()
        runAdd(askA, "Lantern Bay")
        compare(client.sent("addMediaToAcquisition"), 0)
        var call = client.last("addMediaToManager")
        compare(call.args[0], "series")
        compare(call.args[1], lanternBay())
        compare(call.args[2], "m-sonarr")
        compare(call.args[3], ({}))
        compare(client.lastRequest("addToManager").body, { mediaType: "tv", item: lanternBay(), managerProviderId: "m-sonarr" })
        client.addAnswers({ operationId: "op-1", intentId: "int-7", managerProviderId: "m-sonarr", managerLabel: "Sonarr (sonarr)",
                            mediaType: "tv", title: "Lantern Bay", managerItemId: "42" }, "Lantern Bay")
        client.turn()
        compare(rowOf("Lantern Bay").addedId, "int-7")
    }

    function test_two_adds_answered_in_one_turn_each_keep_their_own_id() {
        loadFind(preferences())
        tvShown()
        runAdd(askA, "Lantern Bay")
        runAdd(askB, "The Lanternmaker")
        client.addAnswers(acquired("sub-bay", "Lantern Bay"), "Lantern Bay")
        client.addAnswers(acquired("sub-maker", "The Lanternmaker"), "The Lanternmaker")
        client.turn()
        // The first add's ticket ended with the second's answer held: it is not the first's.
        compare(rowOf("Lantern Bay").addedId, "")
        verify(rowOf("Lantern Bay").asked)
        compare(rowOf("The Lanternmaker").addedId, "sub-maker")
        compare(addedSpy.count, 2)
    }

    // Two films of one title out together: the shared answer cannot tell whose it is.
    function test_two_adds_of_the_same_title_take_no_id_from_the_shared_answer() {
        loadFind(preferences())
        store.active = true
        searched("movie", "dune", movieTargets(), { query: "dune", mediaType: "movies", providerErrors: [],
                                                    results: [film("Dune", 1984), film("Dune", 2021)] })
        var old = "movie::imdb:tt201984", late = "movie::imdb:tt202021"
        verify(askA.run(function() { store.add(old, askA.ticket) }))
        var first = client.requests[client.requests.length - 1].id
        verify(askB.run(function() { store.add(late, askB.ticket) }))
        verify(client.addAnswers(acquired("sub-1984", "Dune", "movie"), first) !== 0)
        verify(client.addAnswers(acquired("sub-2021", "Dune", "movie"), "Dune") !== 0)
        client.turn()
        compare(store.rowOf(old).addedId, "")
        compare(store.rowOf(late).addedId, "")
        compare(store.rowOf(old).pillWords, "Asked for")
        compare(addedSpy.count, 2)
        // The list tells them apart by their ids.
        client.setDownloads({ items: [
            { intentId: "sub-2021", title: "Dune", year: 2021, mediaType: "movie", phase: "downloading", progressPercent: 10,
              externalIds: { imdb: "tt202021" } } ] })
        compare(store.rowOf(old).pillWords, "Asked for")
        verify(store.rowOf(old).downloadId !== "sub-2021")
        compare(store.rowOf(late).downloadId, "sub-2021")
        compare(store.rowOf(late).pillWords, "Downloading")
    }

    // Twins one after the other: each answer is held when its own ticket ends.
    function test_an_add_that_ends_before_its_twin_starts_keeps_its_id() {
        loadFind(preferences())
        store.active = true
        searched("movie", "dune", movieTargets(), { query: "dune", mediaType: "movies", providerErrors: [],
                                                    results: [film("Dune", 1984), film("Dune", 2021)] })
        var old = "movie::imdb:tt201984", late = "movie::imdb:tt202021"
        verify(askA.run(function() { store.add(old, askA.ticket) }))
        verify(client.addAnswers(acquired("sub-1984", "Dune", "movie"), "Dune") !== 0)
        client.turn()
        compare(store.rowOf(old).addedId, "sub-1984")
        verify(askB.run(function() { store.add(late, askB.ticket) }))
        verify(client.addAnswers(acquired("sub-2021", "Dune", "movie"), "Dune") !== 0)
        client.turn()
        compare(store.rowOf(old).addedId, "sub-1984")
        compare(store.rowOf(late).addedId, "sub-2021")
        compare(addedSpy.count, 2)
        compare(addedSpy.signalArguments[0][1], "sub-1984")
        compare(addedSpy.signalArguments[1][1], "sub-2021")
    }

    // "Choose episodes…" on another show of the same title sends the sheet's add, which writes
    // the same shared answer with the same title and kind; a row's own add is never that one.
    function test_a_rows_add_takes_no_id_from_the_sheets_add() {
        loadFind(preferences())
        tvShown()
        var key = runAdd(askA, "Lantern Bay")
        var own = client.requests[client.requests.length - 1].id
        // Under the sheet's own Ask, as ScopeStore sends it.
        verify(askB.run(function() {
            client.addScopedMediaFromFind("series", show("Lantern Bay", 1998, { tvdbSeries: "70998" }), "s-torrentio",
                                          { kind: "season", seasonNumber: 1 }, "", {})
        }))
        var sheets = client.requests[client.requests.length - 1].id
        verify(client.addAnswers(acquired("sub-2020", "Lantern Bay"), own) !== 0)
        verify(client.addAnswers({ subscriptionId: "sub-sheet", requestMode: "one_shot",
                                   requestScope: "selected_targets" }, sheets) !== 0)
        compare(client.mediaAddResult.intentId, "sub-sheet")
        client.turn()
        compare(store.rowOf(key).addedId, "")
        verify(store.rowOf(key).asked)
        compare(addedSpy.count, 1)
        compare(addedSpy.signalArguments[0][1], "")
    }

    // Elixir's own words for the same cause in Downloads.
    function test_a_debrid_account_not_set_up_is_said_as_downloads_says_it() {
        loadFind(preferences())
        tvShown()
        runAdd(askA, "Lantern Bay")
        client.addFails("Real-Debrid API token is not configured", "Lantern Bay", { status: 500 })
        client.turn()
        compare(rowOf("Lantern Bay").errorWords, "Could not add it.")
        compare(rowOf("Lantern Bay").reasonWords, "Add debrid account.")
        compare(rowOf("Lantern Bay").detailWords, "")
        // Inside a longer sentence, and with a code it does not know.
        verify(askA.retry())
        client.addFails("Could not start: Real Debrid API token is not configured.", "Lantern Bay",
                        { status: 409, code: "debrid_unavailable" })
        client.turn()
        compare(rowOf("Lantern Bay").reasonWords, "Add debrid account.")
        compare(rowOf("Lantern Bay").detailWords, "")
    }

    function test_the_same_add_answer_twice_still_ends_the_add() {
        loadFind(preferences())
        tvShown()
        // Another page's add brought the very answer this one will get.
        client.addMediaToAcquisition("series", lanternBay(), {})
        client.addAnswers(acquired("sub-1", "Lantern Bay"), "Lantern Bay")
        var told = addResultSpy.count
        runAdd(askA, "Lantern Bay")
        client.addAnswers(acquired("sub-1", "Lantern Bay"), "Lantern Bay")
        compare(addResultSpy.count, told)
        client.turn()
        compare(rowOf("Lantern Bay").addedId, "sub-1")
        verify(!rowOf("Lantern Bay").adding)
        compare(addedSpy.count, 1)
    }

    function test_what_an_add_failure_means() {
        loadFind(preferences("m-sonarr"))
        tvShown()
        runAdd(askA, "Lantern Bay")
        client.addFails("Multiple managers match this media type.", "Lantern Bay",
                        { status: 409, code: "manager_selection_required", details: { candidates: [] } })
        client.turn()
        var row = rowOf("Lantern Bay")
        compare(row.errorWords, "Could not add it.")
        compare(row.reasonWords, "Choose how new TV shows are added before adding one.")
        compare(store.whereTone, "attention")
        compare(store.whereWords, "Choose how new TV shows are added before adding one.")
        compare(store.whereAction, "choose")
        verify(!row.adding)
        compare(buttons("Lantern Bay"), ["choose|Choose episodes…|quiet", "add|Add show|blue"])
        client.capabilities = ["settings_view"]
        compare(store.whereWords, "The owner has to choose how new TV shows are added first.")
        compare(store.whereAction, "")
        // It works the second time: the row and the line are plain again.
        client.capabilities = ["settings_manage"]
        verify(askA.retry())
        client.addAnswers({ intentId: "int-9", title: "Lantern Bay", mediaType: "tv" }, "Lantern Bay")
        client.turn()
        compare(rowOf("Lantern Bay").errorWords, "")
        compare(store.whereTone, "")
        // The other two codes, for movies.
        searched("movie", "hill", movieTargets(), { query: "hill", mediaType: "movies", providerErrors: [],
            results: [film("Lantern Hill", 2022), film("Hollow Pine", 2021)] })
        runAdd(askA, "Lantern Hill")
        client.addFails("No compatible manager.", "Lantern Hill", { status: 409, code: "missing_manager" })
        client.turn()
        compare(rowOf("Lantern Hill").reasonWords, "Nothing can add movies yet.")
        compare(store.whereWords, "Nothing can add movies yet.")
        compare(store.whereAction, "addons")
        compare(store.whereActionWords, "Open Add-ons")
        runAdd(askB, "Hollow Pine")
        client.addFails("Manager is missing secrets.", "Hollow Pine", { status: 409, code: "missing_required_secrets" })
        client.turn()
        compare(rowOf("Hollow Pine").reasonWords, "The add-on that adds movies needs its account details.")
        compare(store.whereWords, "The add-on that adds movies needs its account details.")
        // A code it does not know: no reason of its own, the server's words under "Details".
        verify(askA.retry())
        client.addFails("Quota reached.", "Lantern Hill", { status: 409, code: "quota_exceeded" })
        client.turn()
        compare(rowOf("Lantern Hill").reasonWords, "")
        compare(rowOf("Lantern Hill").detailWords, "“Quota reached”")
        // No answer at all.
        verify(askA.retry())
        client.addFails("Connection refused", "Lantern Hill", { status: 0 })
        client.turn()
        compare(rowOf("Lantern Hill").reasonWords, "The server did not answer.")
        compare(rowOf("Lantern Hill").detailWords, "")
    }

    function test_an_add_given_up_on_is_said_modestly() {
        loadFind(preferences())
        tvShown()
        askA.limit = 60
        var key = runAdd(askA, "Lantern Bay")
        askA.finished.connect(function(ok, result) { store.addEnded(key, ok, result) })
        tryVerify(function() { return !askA.busy }, 2000)
        verify(!rowOf("Lantern Bay").adding)
        compare(rowOf("Lantern Bay").errorWords, "No answer came. Check Downloads before you try again.")
    }

    function test_nothing_can_add_this_kind() {
        loadFind(preferences(null, true))
        store.active = true
        searched("movie", "hill", { searchProviders: [provider("p-radarr", "Radarr", "radarr")], managerCandidates: [],
                                    sourceCandidates: [], defaultManagerProviderId: null, defaultSourceProviderId: null },
                 { query: "hill", mediaType: "movies", results: [film("Lantern Hill", 2022)], providerErrors: [] })
        compare(store.whereTone, "attention")
        compare(store.whereWords, "Nothing can add movies yet.")
        compare(store.whereAction, "addons")
        compare(buttons("Lantern Hill"), ["add|Add|blue|off"])
        verify(!store.add(rowOf("Lantern Hill").key, 77))
        compare(client.sent("addMediaToManager") + client.sent("addMediaToAcquisition"), 0)
    }

    // ---- where a result stands ----

    function test_where_a_result_stands_comes_from_the_downloads_list() {
        loadFind(preferences())
        store.active = true
        searched("series", "lantern", tvTargets(), tvAnswer("lantern", [lanternBay(), lanternWatch(), lamplight(), lanternmaker()]))
        client.setDownloads({ items: [
            // The server's snake_case spelling of the result's tvdbSeries.
            { intentId: "sub-lw", title: "Lantern Watch", year: 2016, mediaType: "series", phase: "downloading",
              progressPercent: 46, etaSeconds: 360, external_ids: { tvdb_series: "81300" }, actions: [] },
            // Same title, another year: not this result.
            { intentId: "sub-ll", title: "Lamplight Lane", year: 2009, mediaType: "series", phase: "requested" },
            // Same title and year, no ids.
            { intentId: "sub-lm", title: "The Lanternmaker", year: 2017, mediaType: "series", phase: "review_required",
              headline: "Elixir could not tell which episode this is.",
              actions: [{ id: "open_review", label: "Review", releaseId: "rel-1", subscriptionId: "sub-lm" }] }
        ] })
        var watch = rowOf("Lantern Watch")
        verify(watch.asked)
        compare(watch.pill, "downloading")
        compare(watch.pillWords, "Downloading")
        compare(watch.standingWords, "46% · 6 min left")
        compare(watch.downloadId, "sub-lw")
        compare(buttons("Lantern Watch"), ["choose|Choose episodes…|quiet", "downloads|See in Downloads|quiet"])
        verify(!rowOf("Lamplight Lane").asked)
        var maker = rowOf("The Lanternmaker")
        compare(maker.pillWords, "Needs you")
        compare(maker.sentenceTone, "attention")
        compare(maker.releaseId, "rel-1")
        compare(buttons("The Lanternmaker"), ["choose|Choose episodes…|quiet", "downloads|See in Downloads|quiet", "review|Review…|blue"])
        // Done and in the library: "Open".
        client.setDownloads({ items: [
            { intentId: "sub-lw", title: "Lantern Watch", year: 2016, mediaType: "series", phase: "completed", mediaItemId: "media-9",
              externalIds: { tvdbSeries: "81300" } } ] })
        compare(rowOf("Lantern Watch").pillWords, "Done")
        compare(rowOf("Lantern Watch").mediaItemId, "media-9")
        compare(buttons("Lantern Watch"), ["choose|Choose episodes…|quiet", "downloads|See in Downloads|quiet", "open|Open|quiet"])
        // Gone from the list: a plain result again.
        verify(!rowOf("The Lanternmaker").asked)
        client.setDownloads({ items: [] })
        verify(!rowOf("Lantern Watch").asked)
        compare(buttons("Lantern Watch"), ["choose|Choose episodes…|quiet", "add|Add show|blue"])
        compare(rowOf("Lantern Watch").standingWords, "")
    }

    function test_the_adds_own_id_wins_and_the_row_follows_the_list() {
        loadFind(preferences())
        tvShown()
        runAdd(askA, "Lantern Bay")
        client.addAnswers(acquired("sub-1", "Lantern Bay"), "Lantern Bay")
        client.turn()
        compare(rowOf("Lantern Bay").standingWords, "Added. See Downloads for how it goes.")
        client.setDownloads({ items: [
            { intentId: "sub-old", title: "Lantern Bay", year: 2020, mediaType: "series", phase: "failed",
              externalIds: { imdb: "tt1000001" }, headline: "Nothing could be found." },
            { intentId: "sub-1", title: "Lantern Bay", year: 2020, mediaType: "series", phase: "searching" } ] })
        compare(rowOf("Lantern Bay").downloadId, "sub-1")
        compare(rowOf("Lantern Bay").pillWords, "Searching")
        // Once the list has held it, its leaving makes the row a plain result: nothing is kept.
        client.setDownloads({ items: [] })
        verify(!rowOf("Lantern Bay").asked)
        compare(buttons("Lantern Bay"), ["choose|Choose episodes…|quiet", "add|Add show|blue"])
        // The sheet's add hands its id over.
        store.noteAdded(rowOf("The Lanternmaker").key, "sub-sheet")
        compare(rowOf("The Lanternmaker").addedId, "sub-sheet")
        compare(rowOf("The Lanternmaker").pillWords, "Asked for")
    }

    // Until the list holds the row's own download, an older one of the same title is not it.
    function test_a_fresh_add_matches_no_older_download() {
        loadFind(preferences())
        tvShown()
        runAdd(askA, "Lantern Bay")
        client.addAnswers(acquired("sub-1", "Lantern Bay"), "Lantern Bay")
        client.turn()
        client.setDownloads({ items: [
            { intentId: "sub-old", title: "Lantern Bay", year: 2020, mediaType: "series", phase: "failed",
              externalIds: { imdb: "tt1000001" }, headline: "Nothing could be found." } ] })
        compare(rowOf("Lantern Bay").pillWords, "Asked for")
        compare(rowOf("Lantern Bay").downloadId, "sub-1")
        client.setDownloads({ items: [
            { intentId: "sub-old", title: "Lantern Bay", year: 2020, mediaType: "series", phase: "failed",
              externalIds: { imdb: "tt1000001" }, headline: "Nothing could be found." },
            { intentId: "sub-1", title: "Lantern Bay", year: 2020, mediaType: "series", phase: "searching" } ] })
        compare(rowOf("Lantern Bay").pillWords, "Searching")
        compare(rowOf("Lantern Bay").downloadId, "sub-1")
    }

    // TMDB and TVDB number films and shows apart: the same number is not the same title.
    function test_a_result_matches_only_a_download_of_its_own_family() {
        loadFind(preferences())
        store.active = true
        searched("movie", "hill", movieTargets(), { query: "hill", mediaType: "movies", providerErrors: [],
                                                    results: [film("Lantern Hill", 2022)] })
        client.setDownloads({ items: [
            { intentId: "sub-tv", title: "Harbour Lights", year: 2010, mediaType: "series", phase: "downloading",
              externalIds: { tmdb: "702022" } } ] })
        verify(!rowOf("Lantern Hill").asked)
        client.setDownloads({ items: [
            { intentId: "sub-tv2", title: "Lantern Hill", year: 2022, mediaType: "tv", phase: "searching" } ] })
        verify(!rowOf("Lantern Hill").asked)
        // A film of the same number is.
        client.setDownloads({ items: [
            { intentId: "sub-film", title: "Hill", year: 2001, mediaType: "movie", phase: "searching",
              externalIds: { tmdb: "702022" } } ] })
        compare(rowOf("Lantern Hill").downloadId, "sub-film")
        // A show and an anime are one family.
        searched("anime", "lantern", animeTargets(), { query: "lantern", mediaType: "anime", providerErrors: [],
            results: [Object.assign(lanternWatch(), { type: "anime" })] })
        client.setDownloads({ items: [
            { intentId: "sub-lw", title: "Lantern Watch", year: 2016, mediaType: "series", phase: "searching",
              externalIds: { tvdbSeries: "81300" } } ] })
        compare(rowOf("Lantern Watch").downloadId, "sub-lw")
    }

    // ---- sign-out, a sign-in that runs out, another server ----

    function test_a_sign_out_mid_request_drops_everything() {
        loadFind(preferences())
        tvShown()
        runAdd(askA, "Lantern Bay")
        store.setQuery("lanterns")
        store.searchNow()
        client.signOut()
        compare(store.rows.count, 0)
        compare(store.query, "")
        compare(store.searchState, "empty")
        verify(!store.searching)
        compare(store.searchInOptions.length, 0)
        verify(client.mediaFindLoading)           // the shared flags stay up; the store reads none
        verify(client.mediaAddLoading)
        client.turn()
        compare(store.rows.count, 0)
        // The answers that come after find nothing.
        compare(client.searchAnswers(tvTargets(), tvAnswer("lanterns", [lanternBay()]), "lanterns"), 0)
        compare(client.addAnswers(acquired("sub-1", "Lantern Bay"), "Lantern Bay"), 0)
        client.turn()
        compare(store.rows.count, 0)
        compare(addedSpy.count, 0)
        // Nothing is asked while signed out; signing in looks once.
        var before = finds()
        store.setQuery("lamp")
        store.searchNow()
        compare(finds(), before)
        client.authToken = "token-2"
        compare(finds(), before + 1)
        compare(lastFind()[0], "lamp")
    }

    function test_a_sign_in_that_runs_out_mid_search() {
        tvShown()
        store.setQuery("lanterns")
        store.searchNow()
        client.findFails("Invalid or expired token.", "lanterns", { status: 401 })
        compare(client.authToken, "")
        compare(store.rows.count, 0)
        client.turn()
        compare(store.searchState, "empty")
        compare(store.stateDetailWords, "")
    }

    function test_another_server_drops_everything() {
        tvShown()
        store.setQuery("lanterns")
        store.searchNow()
        client.changeServer("http://192.168.1.21:44301")
        compare(store.rows.count, 0)
        compare(store.searchInOptions.length, 0)
        client.turn()
        compare(client.searchAnswers(tvTargets(), tvAnswer("lanterns", [lanternBay()]), "lanterns"), 0)
        compare(store.rows.count, 0)
    }
}
