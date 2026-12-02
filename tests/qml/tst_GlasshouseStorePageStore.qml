import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse/addons" as Addons
import "support" as Support

// The store behind the add-on store's page, alone, on the stand-in client: what it asks the
// server and when (the store's settings first, a search only once the store can be searched,
// one request of a kind at a time, only in sight, nothing after a refusal), how it judges the
// store's settings, the search with its pause, its reads and its pages, the three keyed lists of
// rows it keeps in place, the install states it takes from the install's store, the developer's
// file, and what it does when the client empties its slots or the person changes. The install's
// store is a small recording stand-in with the names the page uses. Every timer is triggered by
// hand.
TestCase {
    id: testCase
    name: "GlasshouseStorePageStore"
    when: windowShown

    // A fresh stand-in for each test; the store finds it by this name, as it finds the app's.
    property var apiClient: null
    property var store: null
    property var installs: null
    property var words: null
    property int rowsGone: 0
    property double clock: Date.parse("2026-11-30T12:00:00Z")

    Component { id: clientMaker; Support.AddonsClient {} }
    Component { id: storeMaker; Addons.StorePageStore {} }
    Component { id: textMaker; Addons.StoreText {} }
    // Words whose count of minutes is noted and always says seven.
    Component {
        id: countingTextMaker
        Addons.StoreText {
            property int minutesAsked: 0
            function retryMinutes(runtimeStatus, startup) {
                minutesAsked += 1
                return 7
            }
        }
    }
    // The install's store, as the page reads it: its names only, and a note of what it is asked.
    Component {
        id: installsMaker
        QtObject {
            property int revision: 0
            property string state: "idle"
            property bool sheetOpen: false
            property bool lineShown: false
            property string lineTone: ""
            property bool unfinished: false
            property bool endUnseen: false
            property string name: ""
            property string kind: ""
            property var states: ({})
            property var asked: []
            signal refused(string kind)
            function rowStateOf(id) {
                return states[id] !== undefined ? states[id] : ""
            }
            function lookOnce() {
                asked = asked.concat(["lookOnce"])
                return true
            }
            function checkAgain() {
                asked = asked.concat(["checkAgain"])
                return true
            }
            function times(name) {
                return asked.filter(function(one) { return one === name }).length
            }
            function setRow(id, value) {
                var next = {}
                for (var key in states) {
                    next[key] = states[key]
                }
                next[id] = value
                states = next
                revision += 1
            }
        }
    }
    // The rows on screen, to see that an answer keeps them.
    Component {
        id: viewMaker
        Repeater {
            delegate: Item {
                width: 10; height: 10
                Component.onDestruction: testCase.rowsGone += 1
            }
        }
    }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    SignalSpy { id: anewSpy; signalName: "startedAnew" }

    function init() {
        apiClient = createTemporaryObject(clientMaker, testCase)
        words = createTemporaryObject(textMaker, testCase)
        installs = null
        rowsGone = 0
        clock = Date.parse("2026-11-30T12:00:00Z")
    }
    function cleanup() {
        store = null
        installs = null
    }

    // ---- helpers ----

    function make(withInstalls) {
        store = createTemporaryObject(storeMaker, host, { text: words })
        store.now = function() { return testCase.clock }
        if (withInstalls !== false) {
            installs = createTemporaryObject(installsMaker, testCase)
            store.installs = installs
        }
        anewSpy.target = store
        anewSpy.clear()
        return store
    }
    // The page comes into sight: the store starts by itself.
    function open(withInstalls) {
        make(withInstalls)
        store.active = true
        return store
    }
    // A turn passes: the client's posted ends, then whatever the store left for later.
    function pass() {
        apiClient.turn()
        wait(0)
        apiClient.turn()
        wait(0)
    }
    function ids() { return apiClient.ids }
    function count(kind) {
        return apiClient.requests.filter(function(one) { return one.kind === kind }).length
    }
    function kinds() {
        return apiClient.requests.map(function(one) { return one.kind })
    }
    function calls(name) {
        return apiClient.calls.filter(function(one) { return one.name === name }).length
    }
    function timer(name) {
        var found = findChild(store, name)
        verify(found !== null, name)
        return found
    }
    function keysOf(model) {
        var out = []
        for (var i = 0; i < model.count; ++i) {
            out.push(model.keyAt(i))
        }
        return out
    }
    function namesOf(model) {
        var out = []
        for (var i = 0; i < model.count; ++i) {
            out.push(model.get(i).name)
        }
        return out
    }
    function rowIn(model, id) {
        var at = model.indexOfKey(id)
        return at < 0 ? null : model.get(at)
    }
    // The client holds a list of installed add-ons before the page opens.
    function holdCatalog(catalog) {
        apiClient.fetchExtensionsCatalog()
        verify(apiClient.catalogArrives(catalog) === 0)
        apiClient.turn()
    }
    // The six sample rows of the search, or the first `n`.
    function cards(n) {
        var all = apiClient.sampleStoreSearch().results
        return n === undefined ? all : all.slice(0, n)
    }
    function card(index) {
        return apiClient.sampleStoreSearch().results[index]
    }
    // A view of the store's own search: its phase, rows, words, tag and next page.
    function searchView(phase, results, words_, tag, cursor) {
        var view = apiClient.sampleStoreSearch()
        view.phase = phase
        view.results = results === undefined ? cards(3) : results
        view.query.text = words_ === undefined ? "" : words_
        view.query.tags = tag === undefined || tag === "" ? [] : [tag]
        view.next_cursor = cursor === undefined ? null : cursor
        view.checked = view.results.length
        return view
    }
    // The newest start is answered, and its first read with `view`.
    function searchAnswers(view) {
        apiClient.storeSearchStarted()
        verify(apiClient.storeSearchArrives(view) !== 0)
        pass()
    }
    // The store's settings are judged: the store opens on them.
    function judged(settings) {
        open()
        verify(apiClient.storeSettingsArrive(settings) !== 0)
        pass()
        return store
    }
    // The store is ready, with the catalogue held, and its first search answered with `view`.
    function ready(view, catalogHeld) {
        if (catalogHeld !== true) {
            holdCatalog(apiClient.sampleCatalog())
        }
        judged(apiClient.sampleStoreSettings())
        compare(store.state, "ready")
        compare(count("storeSearch"), 1)
        searchAnswers(view === undefined ? searchView("ready") : view)
        return store
    }
    function settingsFor(key) {
        var s
        if (key === "fresh") {
            return apiClient.sampleStoreSettingsFresh()
        }
        if (key === "notSetUp") {
            return apiClient.sampleStoreSettingsNotSetUp()
        }
        s = apiClient.sampleStoreSettings()
        if (key === "connectionOff") {
            s.provider_setup = { schema_version: 1, revision: 3, enabled: false, consent_current: false,
                                 consent_version: "elixir-marketplace-warp-v1" }
            s.runtime_status = "starting"
            s.runtime.phase = "starting"
            s.runtime.participation = null
            s.participation_applied = false
        } else if (key === "failedNobody" || key === "failedRetry") {
            s.runtime_status = "failed"
            s.runtime.phase = "failed"
            s.runtime.participation = null
            s.participation_applied = false
            s.startup = key === "failedNobody"
                    ? { configured: true, retry_owner_present: false, retry_after_seconds: null }
                    : { configured: true, retry_owner_present: true, retry_after_seconds: 90 }
        } else if (key === "starting") {
            s.runtime_status = "starting"
            s.runtime.phase = "starting"
            s.runtime.participation = null
            s.participation_applied = false
        }
        return s
    }
    function publication() {
        return JSON.stringify(apiClient.sampleImportPublication())
    }

    // ---- opening and the settings ----

    function test_opening_reads_the_settings_alone() {
        open()
        compare(kinds(), ["storeSettings"])
        compare(apiClient.lastRequest("storeSettings").polling, true)
        compare(store.state, "loading")
        pass()
        compare(kinds(), ["storeSettings"])
        compare(calls("startMarketplaceSearch"), 0)
        compare(calls("fetchExtensionsCatalog"), 0)
    }

    function test_a_person_the_client_calls_not_the_owner_is_asked_once_and_refused() {
        apiClient.homeRole = "viewer"
        open()
        compare(store.guess, "notOwner")
        compare(calls("fetchMarketplaceSettings"), 1)
        compare(calls("pollMarketplaceSettings"), 0)
        compare(count("storeSettings"), 1)
        compare(apiClient.lastRequest("storeSettings").polling, false)
        verify(apiClient.refuseNotOwner("storeSettings") !== 0)
        pass()
        compare(store.state, "notOwner")
        var clock_ = timer("storeSettingsClock")
        verify(!clock_.running)
        clock_.triggered()
        store.active = false
        store.active = true
        store.checkAgain()
        pass()
        compare(count("storeSettings"), 1)
        compare(apiClient.requests.length, 1)
    }

    function test_the_judgement_of_each_settings_answer_data() {
        return [
            { tag: "a fresh server", key: "fresh", state: "notConnected", minutes: -1 },
            { tag: "a server not set up to run the store", key: "notSetUp", state: "notSetUp", minutes: -1 },
            { tag: "the safe connection off", key: "connectionOff", state: "notConnected", minutes: -1 },
            { tag: "failed with nobody to try again", key: "failedNobody", state: "couldNotConnect", minutes: -1 },
            { tag: "failed and tried again in 90 seconds", key: "failedRetry", state: "connecting", minutes: 2 },
            { tag: "starting", key: "starting", state: "connecting", minutes: -1 },
            { tag: "running and applied", key: "running", state: "ready", minutes: -1 }
        ]
    }
    function test_the_judgement_of_each_settings_answer(data) {
        judged(settingsFor(data.key))
        compare(store.state, data.state)
        compare(store.retryMinutes, data.minutes)
    }

    function test_an_unknown_runtime_changes_nothing() {
        judged(apiClient.sampleStoreSettings())
        compare(store.state, "ready")
        verify(apiClient.settingsRunOut())
        compare(apiClient.marketplaceSettings.runtime_fresh, false)
        compare(store.state, "ready")
        // An answer that runs out before its end is not judged either.
        timer("storeSettingsClock").triggered()
        verify(apiClient.storeSettingsArrive(settingsFor("fresh")) !== 0)
        verify(apiClient.settingsRunOut())
        pass()
        compare(store.state, "ready")
        timer("storeSettingsClock").triggered()
        verify(apiClient.storeSettingsArrive(settingsFor("fresh")) !== 0)
        pass()
        compare(store.state, "notConnected")
    }

    function test_settings_clock_five_seconds_while_connecting_else_twenty_only_in_sight() {
        open()
        var clock_ = timer("storeSettingsClock")
        compare(clock_.interval, 5000)
        verify(clock_.running)
        verify(clock_.repeat)
        verify(apiClient.storeSettingsArrive(settingsFor("starting")) !== 0)
        pass()
        compare(store.state, "connecting")
        compare(clock_.interval, 5000)
        clock_.triggered()
        compare(count("storeSettings"), 2)
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.state, "ready")
        compare(clock_.interval, 20000)
        verify(clock_.running)
        store.active = false
        verify(!clock_.running)
        var before = apiClient.requests.length
        clock_.triggered()
        pass()
        compare(apiClient.requests.length, before)
    }

    function test_one_settings_read_at_a_time_and_the_clock_restarts_at_its_end() {
        open()
        var clock_ = timer("storeSettingsClock")
        clock_.triggered()
        clock_.triggered()
        compare(count("storeSettings"), 1)
        verify(apiClient.storeSettingsArrive(settingsFor("starting")) !== 0)
        pass()
        verify(clock_.running)
        compare(store.settingsTicket, 0)
        clock_.triggered()
        compare(count("storeSettings"), 2)
        verify(store.settingsTicket !== 0)
        compare(store.settingsKind, "clock")
    }

    function test_a_read_dropped_by_the_client_is_tried_by_the_clock() {
        apiClient.pollMarketplaceSettings()
        compare(count("storeSettings"), 1)
        open()
        compare(count("storeSettings"), 1)
        pass()
        compare(store.state, "loading")
        compare(store.failure, "")
        verify(timer("storeSettingsClock").running)
        compare(timer("storeSettingsClock").interval, 5000)
        apiClient.storeSettingsArrive(apiClient.sampleStoreSettings())
        pass()
        compare(store.state, "loading")
        timer("storeSettingsClock").triggered()
        compare(count("storeSettings"), 2)
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.state, "ready")
    }

    function test_store_refusals_from_settings_and_from_search_data() {
        var c = "current server owner authorization is required"
        var s = "marketplace owner setup is ambiguous; trusted local setup is required"
        var plainOwner = "Only the person who runs this server can do that."
        var plainSetUp = "This server needs setting up on its own computer before this can be changed. Ask the person who runs it."
        return [
            { tag: "settings, the owner, in the store's words", from: "settings", words: c, status: 403, code: "forbidden", state: "notOwner" },
            { tag: "settings, set-up, in the store's words", from: "settings", words: s, status: 409, code: "conflict", state: "ownerNotTold" },
            { tag: "settings, the owner, in plain words", from: "settings", words: plainOwner, status: 403, code: "owner_only", state: "notOwner" },
            { tag: "settings, set-up, in plain words", from: "settings", words: plainSetUp, status: 409, code: "conflict", state: "ownerNotTold" },
            { tag: "search, the owner, in the store's words", from: "search", words: c, status: 403, code: "forbidden", state: "notOwner" },
            { tag: "search, set-up, in the store's words", from: "search", words: s, status: 409, code: "conflict", state: "ownerNotTold" },
            { tag: "a missing right is no refusal", from: "settings", words: "principal lacks the required capability", status: 403, code: "forbidden", state: "failed" }
        ]
    }
    function test_store_refusals_from_settings_and_from_search(data) {
        holdCatalog(apiClient.sampleCatalog())
        open()
        if (data.from === "search") {
            verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
            pass()
            compare(store.state, "ready")
            verify(store.elixirCount > 0)
            verify(apiClient.storeRequestFails(["storeSearch"], data.words, undefined, { status: data.status, code: data.code }) !== 0)
        } else {
            verify(apiClient.storeRequestFails(["storeSettings"], data.words, undefined, { status: data.status, code: data.code }) !== 0)
        }
        pass()
        compare(store.state, data.state)
        compare(store.elixirCount, 0)
        compare(store.listCount, 0)
        compare(store.otherCount, 0)
        compare(store.settingsTicket, 0)
        compare(store.searchTicket, 0)
        if (data.state === "failed") {
            return
        }
        var before = apiClient.requests.length
        timer("storeSettingsClock").triggered()
        timer("storeSearchClock").triggered()
        store.active = false
        store.active = true
        pass()
        compare(apiClient.requests.length, before)
        if (data.state === "notOwner") {
            store.checkAgain()
            pass()
            compare(apiClient.requests.length, before)
        }
    }

    function test_owner_not_told_and_check_again_asks_once() {
        open()
        verify(apiClient.refuseOwnerNotTold("storeSettings") !== 0)
        pass()
        compare(store.state, "ownerNotTold")
        timer("storeSettingsClock").triggered()
        compare(count("storeSettings"), 1)
        store.checkAgain()
        store.checkAgain()
        compare(count("storeSettings"), 2)
        verify(store.checking)
        verify(apiClient.storeRequestFails(["storeSettings"], "Something broke.", undefined, { status: 500 }) !== 0)
        pass()
        compare(store.state, "ownerNotTold")
        verify(!store.checking)
        compare(store.checkWords, words.addons.checkFailed("Something broke."))
        verify(store.checkWords.indexOf("Could not check.") === 0)
        store.checkAgain()
        compare(store.checkWords, "")
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.state, "ready")
    }

    function test_the_first_failure_without_refusal_is_failed_with_try_again() {
        open()
        verify(apiClient.storeRequestFails(["storeSettings"], "Something broke.", undefined, { status: 500 }) !== 0)
        pass()
        compare(store.state, "failed")
        compare(store.failure, "Something broke.")
        store.checkAgain()
        compare(count("storeSettings"), 2)
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.state, "ready")
        compare(store.failure, "")
    }

    function test_connected_starts_one_search_then_the_install_look_and_the_catalogue_only_when_none_is_held() {
        open()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        apiClient.turn()
        compare(store.state, "ready")
        compare(count("storeSearch"), 1)
        compare(count("catalog"), 1)
        // A turn after the judgement, never from inside it.
        compare(installs.times("lookOnce"), 0)
        wait(0)
        compare(installs.times("lookOnce"), 1)
        pass()
        compare(count("storeSearch"), 1)
        compare(installs.times("lookOnce"), 1)
        // Again at each coming back into sight, in a judged state.
        store.active = false
        store.active = true
        wait(0)
        compare(installs.times("lookOnce"), 2)
        compare(count("catalog"), 1)

        // With a catalogue held, none is read.
        store.active = false
        apiClient = createTemporaryObject(clientMaker, testCase)
        holdCatalog(apiClient.sampleCatalog())
        open()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.state, "ready")
        compare(count("catalog"), 1)
        compare(count("storeSearch"), 1)

        // A person the client's check refuses is never looked for.
        store.active = false
        apiClient = createTemporaryObject(clientMaker, testCase)
        apiClient.setCapabilities(["settings_view"])
        open()
        compare(calls("fetchMarketplaceSettings"), 1)
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.state, "ready")
        store.active = false
        store.active = true
        pass()
        compare(installs.times("lookOnce"), 0)
    }

    // ---- the search ----

    function test_search_reads_at_a_quarter_second_then_every_second_then_every_twenty_five() {
        holdCatalog(apiClient.sampleCatalog())
        judged(apiClient.sampleStoreSettings())
        searchAnswers(searchView("checking", []))
        var clock_ = timer("storeSearchClock")
        verify(!clock_.repeat)
        verify(clock_.running)
        compare(clock_.interval, 250)
        compare(store.searchState, "searching")
        clock_.triggered()
        compare(count("storeSearchRead"), 2)
        clock_.triggered()
        compare(count("storeSearchRead"), 2)
        verify(apiClient.storeSearchArrives(searchView("checking", cards(1))) !== 0)
        pass()
        compare(clock_.interval, 1000)
        verify(clock_.running)
        clock_.triggered()
        compare(count("storeSearchRead"), 3)
        verify(apiClient.storeSearchArrives(searchView("ready", cards(2))) !== 0)
        pass()
        compare(clock_.interval, 25000)
        verify(clock_.running)
        compare(store.searchState, "shown")
        compare(count("storeSearch"), 1)
    }

    function test_typing_waits_then_searches_once_and_an_owed_search_goes_after_the_answer() {
        ready()
        var pause = timer("storeTypingPause")
        store.typed("sub")
        compare(store.query, "sub")
        compare(count("storeSearch"), 1)
        verify(pause.running)
        compare(pause.interval, 150)
        pause.triggered()
        compare(count("storeSearch"), 2)
        compare(apiClient.lastRequest("storeSearch").body.query.text, "sub")
        store.typed("subt")
        compare(pause.interval, 400)
        pause.triggered()
        compare(count("storeSearch"), 2)
        verify(store.searchOwed)
        searchAnswers(searchView("ready", cards(1), "sub"))
        compare(count("storeSearch"), 3)
        compare(apiClient.lastRequest("storeSearch").body.query.text, "subt")
        searchAnswers(searchView("ready", cards(1), "subt"))
        compare(count("storeSearch"), 3)
        compare(store.searchState, "shown")
    }

    function test_the_same_words_and_tag_search_nothing_again() {
        ready()
        var pause = timer("storeTypingPause")
        store.typed("  ")
        pause.triggered()
        store.pickTag(0)
        store.searchNow()
        store.typed("x")
        store.typed("")
        pause.triggered()
        pass()
        compare(count("storeSearch"), 1)
    }

    function test_one_tag_is_sent_as_a_list_of_one_and_all_as_none() {
        ready()
        compare(JSON.stringify(apiClient.requests.filter(function(one) { return one.kind === "storeSearch" })[0].body.query.tags), "[]")
        store.pickTag(3)
        compare(count("storeSearch"), 2)
        compare(JSON.stringify(apiClient.lastRequest("storeSearch").body.query.tags), "[\"anime\"]")
        searchAnswers(searchView("ready", cards(2), "", "anime"))
        store.pickTag(4)
        compare(JSON.stringify(apiClient.lastRequest("storeSearch").body.query.tags), "[\"live\"]")
        searchAnswers(searchView("ready", [card(3)], "", "live"))
        store.pickTag(0)
        compare(count("storeSearch"), 4)
        compare(JSON.stringify(apiClient.lastRequest("storeSearch").body.query.tags), "[]")
    }

    function test_too_long_words_send_nothing() {
        ready()
        var long_ = ""
        for (var i = 0; i < 86; ++i) {
            long_ += "語"
        }
        compare(long_.length, 86)
        store.typed(long_)
        verify(store.tooLong)
        compare(store.searchState, "tooLong")
        timer("storeTypingPause").triggered()
        store.searchNow()
        pass()
        compare(count("storeSearch"), 1)
        store.typed(long_.slice(1))
        verify(!store.tooLong)
        timer("storeTypingPause").triggered()
        compare(count("storeSearch"), 2)
    }

    function test_a_new_search_keeps_the_rows_dimmed_until_its_first_answer() {
        ready()
        var view = createTemporaryObject(viewMaker, host, { model: store.otherRows })
        compare(view.count, 3)
        var before = keysOf(store.otherRows)
        for (var i = 0; i < 3; ++i) {
            compare(store.otherRows.get(i).canInstall, true)
        }
        store.typed("s")
        timer("storeTypingPause").triggered()
        compare(count("storeSearch"), 2)
        verify(store.dimmed)
        compare(store.otherCount, 3)
        compare(keysOf(store.otherRows), before)
        for (var j = 0; j < 3; ++j) {
            compare(store.otherRows.get(j).canInstall, false)
        }
        searchAnswers(searchView("ready", cards(3), "s"))
        verify(!store.dimmed)
        compare(keysOf(store.otherRows), before)
        compare(rowsGone, 0)
        for (var k = 0; k < 3; ++k) {
            compare(store.otherRows.get(k).canInstall, true)
        }
    }

    function test_an_answer_changes_rows_in_place_and_in_the_clients_order() {
        ready(searchView("ready", [card(2), card(0), card(1)]))
        compare(namesOf(store.otherRows), ["Watch Sync", "Subtitle Finder", "Anime Sources"])
        var view = createTemporaryObject(viewMaker, host, { model: store.otherRows })
        timer("storeSearchClock").triggered()
        verify(apiClient.storeSearchArrives(searchView("ready", [card(4), card(0), card(2), card(1)])) !== 0)
        pass()
        compare(namesOf(store.otherRows), ["Watch Sync", "Subtitle Finder", "Anime Sources", "Comic Shelf"])
        compare(rowsGone, 0)
        compare(store.otherRows.get(0).letter, "W")
        compare(store.otherRows.get(0).by, "by Northgate Tools")
        compare(store.otherRows.get(0).source, "store")
    }

    function test_the_store_order_link_only_after_a_row_was_added() {
        ready(searchView("ready", [card(0), card(1)]))
        verify(!store.orderLink)
        timer("storeSearchClock").triggered()
        verify(apiClient.storeSearchArrives(searchView("ready", [card(0), card(1)])) !== 0)
        pass()
        verify(!store.orderLink)
        timer("storeSearchClock").triggered()
        verify(apiClient.storeSearchArrives(searchView("ready", [card(2), card(0), card(1)])) !== 0)
        pass()
        verify(store.orderLink)
        compare(namesOf(store.otherRows), ["Subtitle Finder", "Anime Sources", "Watch Sync"])
        var before = apiClient.requests.length
        store.showStoreOrder()
        compare(calls("acceptMarketplaceSearchResults"), 1)
        verify(!store.orderLink)
        compare(apiClient.requests.length, before)
        compare(namesOf(store.otherRows), ["Watch Sync", "Subtitle Finder", "Anime Sources"])
    }

    function test_more_results_asks_the_next_page_of_the_same_search() {
        ready(searchView("ready", cards(3), "", "", "page2"))
        verify(store.moreResultsShown)
        compare(store.nextCursor, "page2")
        store.moreResults()
        compare(count("storeSearch"), 2)
        compare(apiClient.lastRequest("storeSearch").body.cursor, "page2")
        verify(store.dimmed)
        verify(!store.moreResultsShown)
        searchAnswers(searchView("ready", [card(3), card(4)], "", "", null))
        verify(!store.dimmed)
        compare(namesOf(store.otherRows), ["Sports Streams", "Comic Shelf"])
        verify(!store.moreResultsShown)
        store.pickTag(1)
        searchAnswers(searchView("ready", cards(2), "", "movies", "next"))
        verify(store.moreResultsShown)
        store.typed("x")
        verify(!store.moreResultsShown)
    }

    function test_an_expired_search_is_searched_again_only_in_sight() {
        ready()
        later(1000)
        verify(apiClient.searchRunsOut())
        compare(count("storeSearch"), 1)
        verify(store.dimmed)
        compare(store.otherCount, 3)
        compare(store.searchState, "searching")
        pass()
        compare(count("storeSearch"), 2)
        var start = apiClient.lastRequest("storeSearch")
        compare(start.followUp, false)
        compare(start.ticket, store.searchTicket)
        searchAnswers(searchView("ready"))
        verify(!store.dimmed)
        store.active = false
        verify(apiClient.searchRunsOut())
        pass()
        compare(count("storeSearch"), 2)
        later(1000)
        store.active = true
        pass()
        compare(count("storeSearch"), 3)
    }

    function test_coming_back_to_someone_elses_search_searches_again() {
        ready()
        store.active = false
        apiClient.clearMarketplaceSearch()
        pass()
        compare(count("storeSearch"), 1)
        verify(store.dimmed)
        compare(store.otherCount, 3)
        later(1000)
        store.active = true
        pass()
        compare(count("storeSearch"), 2)
        verify(store.dimmed)
        searchAnswers(searchView("ready"))
        verify(!store.dimmed)

        // Replaced by another page's search while out of sight.
        store.active = false
        apiClient.startMarketplaceSearch("radio", [], "")
        apiClient.storeSearchStarted("5b2f0f3c-1111-4b6e-9d2a-0a1b2c3d4e5f")
        var other = searchView("ready", [card(5)], "radio")
        other.query_id = "5b2f0f3c-1111-4b6e-9d2a-0a1b2c3d4e5f"
        apiClient.storeSearchArrives(other)
        pass()
        verify(store.dimmed)
        later(1000)
        store.active = true
        pass()
        compare(count("storeSearch"), 4)
    }

    function test_a_search_replaced_once_is_searched_again_silently_twice_says_so() {
        var replaced = "Marketplace search was replaced, expired, stopped or is busy. Retry the search."
        ready()
        later(1000)
        timer("storeSearchClock").triggered()
        compare(count("storeSearchRead"), 2)
        verify(apiClient.storeRequestFails(["storeSearchRead"], replaced, undefined, { status: 409, code: "conflict" }) !== 0)
        pass()
        compare(count("storeSearch"), 2)
        compare(store.searchWords, "")
        verify(store.searchState !== "failed")
        apiClient.storeSearchStarted()
        verify(apiClient.storeRequestFails(["storeSearchRead"], replaced, undefined, { status: 409, code: "conflict" }) !== 0)
        pass()
        compare(count("storeSearch"), 2)
        compare(store.searchState, "failed")
        compare(store.searchWords, words.searchFailed({ failures: [{ message: replaced, followUp: true }] }))
        compare(store.searchWords, "Could not search. The search ran out.")
        verify(store.dimmed)
        timer("storeSearchClock").triggered()
        pass()
        compare(count("storeSearch"), 2)
        store.tryAgain()
        compare(count("storeSearch"), 3)
    }

    function test_a_search_that_says_not_connected_reads_the_settings_once() {
        holdCatalog(apiClient.sampleCatalog())
        judged(apiClient.sampleStoreSettings())
        compare(count("storeSettings"), 1)
        verify(apiClient.storeRequestFails(["storeSearch"], "Protected marketplace search is not connected.", undefined,
                                           { status: 503, code: "marketplace_unavailable" }) !== 0)
        pass()
        compare(store.searchState, "failed")
        compare(store.searchWords, "Could not search. The add-on store is not connected right now.")
        compare(count("storeSettings"), 2)
        compare(store.settingsKind, "afterSearch")
        verify(apiClient.storeSettingsArrive(settingsFor("starting")) !== 0)
        pass()
        compare(store.state, "connecting")
        compare(count("storeSettings"), 2)
    }

    function test_a_dropped_start_is_owed() {
        apiClient.startMarketplaceSearch("other", [], "")
        holdCatalog(apiClient.sampleCatalog())
        judged(apiClient.sampleStoreSettings())
        compare(count("storeSearch"), 1)
        verify(store.searchOwed)
        var clock_ = timer("storeSearchClock")
        verify(clock_.running)
        compare(clock_.interval, 1000)
        apiClient.storeSearchStarted()
        var other = searchView("ready", [card(5)], "other")
        apiClient.storeSearchArrives(other)
        pass()
        compare(count("storeSearch"), 1)
        later(1000)
        clock_.triggered()
        compare(count("storeSearch"), 2)
        compare(apiClient.lastRequest("storeSearch").body.query.text, "")
        verify(!store.searchOwed)
    }

    function test_no_new_search_while_the_install_sheet_is_open_but_reads_go_on() {
        ready()
        installs.sheetOpen = true
        verify(store.holdSearch)
        store.typed("x")
        timer("storeTypingPause").triggered()
        compare(count("storeSearch"), 1)
        timer("storeSearchClock").triggered()
        compare(count("storeSearchRead"), 2)
        verify(apiClient.storeSearchArrives(searchView("ready")) !== 0)
        pass()
        compare(count("storeSearch"), 1)
        installs.sheetOpen = false
        pass()
        compare(count("storeSearch"), 2)
        compare(apiClient.lastRequest("storeSearch").body.query.text, "x")
        searchAnswers(searchView("ready", cards(2), "x"))

        installs.state = "choosing"
        verify(store.holdSearch)
        store.typed("y")
        timer("storeTypingPause").triggered()
        store.pickTag(2)
        pass()
        compare(count("storeSearch"), 2)
        installs.state = "working"
        pass()
        compare(count("storeSearch"), 3)
    }

    // ---- the rows ----

    function test_from_elixir_by_the_came_from_rule_never_by_trust_or_publisher() {
        var catalog = apiClient.sampleCatalog()
        catalog.installed.push({ extension_id: ids().localChannels.replace("m3u-xmltv-live", "elixir-tools"), name: "Elixir Tools",
                                 version: "1.0.0", kind: "module", publisher_name: "Elixir", trust_level: "verified",
                                 enabled: true, installed_at: "2026-10-30T10:00:00Z", manifest_json: { description: "Tools" } })
        holdCatalog(catalog)
        judged(apiClient.sampleStoreSettings())
        compare(keysOf(store.elixirRows), [ids().debrid, ids().qbittorrent, ids().nzbget])
        compare(namesOf(store.elixirRows), ["Debrid", "Torrent downloader", "Usenet downloader"])
        for (var i = 0; i < store.elixirCount; ++i) {
            var row = store.elixirRows.get(i)
            compare(row.state, "installed")
            compare(row.canOpen, true)
            compare(row.canInstall, false)
            compare(row.source, "elixir")
        }
        compare(rowIn(store.elixirRows, ids().debrid).line, "Add an account for instant downloads")
        compare(rowIn(store.elixirRows, ids().debrid).icon, "globe")
        compare(rowIn(store.elixirRows, ids().debrid).by, "by Elixir")
        compare(store.listCount, 0)
    }

    function test_from_your_lists_keyed_by_id_and_absent_on_a_server_without_lists() {
        var catalog = apiClient.sampleCatalog()
        catalog.available = [
            { id: "standin.registry.trailers", version: "1.0.0", download_url: "https://lists.example/trailers.tgz",
              package_path: null, sha256: "aa", signature: "bb", publisher_key_id: "k", trust: "community" },
            { id: "standin.blueprints.movie_night", version: "2.0.0", download_url: "", package_path: "/srv/movie_night.tgz",
              sha256: "aa", signature: "bb", publisher_key_id: "k", trust: "community" },
            { id: ids().qbittorrent, version: "1.0.0", download_url: "", package_path: "/srv/qbittorrent.tgz",
              sha256: "aa", signature: "bb", publisher_key_id: "k", trust: "verified" }
        ]
        holdCatalog(catalog)
        judged(apiClient.sampleStoreSettings())
        compare(store.elixirCount, 3)
        compare(keysOf(store.listRows), ["standin.blueprints.movie_night", "standin.registry.trailers"])
        var trailers = rowIn(store.listRows, "standin.registry.trailers")
        compare(trailers.name, "Trailers")
        compare(trailers.state, "install")
        compare(trailers.canInstall, true)
        compare(trailers.line, "Version 1.0.0")
        compare(trailers.source, "list")
        var set = rowIn(store.listRows, "standin.blueprints.movie_night")
        compare(set.isSet, true)
        compare(set.icon, "grid")
        compare(set.line, words.setOfAddons)

        // A server whose lists hold only Elixir's own: no group.
        var bare = apiClient.sampleCatalog()
        bare.available = [catalog.available[2]]
        apiClient.fetchExtensionsCatalog()
        apiClient.catalogArrives(bare)
        pass()
        compare(store.listCount, 0)
        compare(store.elixirCount, 3)
    }

    function test_installed_marks_by_the_whole_id() {
        var catalog = apiClient.sampleCatalog()
        catalog.installed.push({ extension_id: ids().subtitleFinder, name: "Subtitle Finder", version: "2.3.1", kind: "module",
                                 publisher_name: "Harbour Labs", trust_level: "community", enabled: true,
                                 installed_at: "2026-10-30T10:00:00Z", manifest_json: { description: "Finds subtitles" } })
        holdCatalog(catalog)
        var pro = card(0)
        pro.extension_id = ids().subtitleFinder + "-pro"
        pro.name = "Subtitle Finder Pro"
        ready(searchView("ready", [card(0), pro]), true)
        var installed = rowIn(store.otherRows, ids().subtitleFinder)
        compare(installed.state, "installed")
        compare(installed.canOpen, true)
        compare(installed.canInstall, false)
        var other = rowIn(store.otherRows, ids().subtitleFinder + "-pro")
        compare(other.state, "install")
        compare(other.canOpen, false)
        compare(other.canInstall, true)
    }

    function test_a_filter_shows_only_matching_list_rows_and_show_all_clears_it() {
        var catalog = apiClient.sampleCatalog()
        function entry(id) {
            return { id: id, version: "1.0.0", download_url: "https://lists.example/x.tgz", package_path: null,
                     sha256: "aa", signature: "bb", publisher_key_id: "k", trust: "community" }
        }
        catalog.available = [entry("elixir.connectors.prowlarr_public_indexers"), entry("standin.connectors.trailers_sync"),
                             entry("standin.registry.trailers"), entry("standin.extras.indexer_mirror")]
        holdCatalog(catalog)
        make()
        store.filter = { kind: "connector", capability: "", label: "Connectors" }
        verify(store.filterActive)
        store.active = true
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(keysOf(store.listRows), ["elixir.connectors.prowlarr_public_indexers", "standin.connectors.trailers_sync"])
        compare(store.elixirCount, 0)
        verify(!store.filterNothing)
        searchAnswers(searchView("ready", cards(3)))
        compare(store.otherCount, 3)
        store.showAll()
        verify(!store.filterActive)
        compare(store.listCount, 4)
        compare(store.elixirCount, 3)
        compare(store.otherCount, 3)

        store.filter = { kind: "", capability: "indexer.registry", label: "Indexers" }
        compare(keysOf(store.listRows), ["standin.extras.indexer_mirror", "elixir.connectors.prowlarr_public_indexers"])
        store.filter = { kind: "blueprint", capability: "", label: "Sets" }
        compare(store.listCount, 0)
        compare(store.elixirCount, 0)
        verify(store.filterNothing)
    }

    function test_install_states_come_from_the_install_store_and_change_rows_in_place() {
        ready()
        var view = createTemporaryObject(viewMaker, host, { model: store.otherRows })
        var id = card(1).extension_id
        var before = keysOf(store.otherRows)
        installs.setRow(id, "waiting")
        compare(rowIn(store.otherRows, id).state, "install")
        wait(0)
        compare(rowIn(store.otherRows, id).state, "waiting")
        compare(rowIn(store.otherRows, id).canInstall, false)
        compare(keysOf(store.otherRows), before)
        compare(rowsGone, 0)
        installs.setRow(id, "installing")
        wait(0)
        compare(rowIn(store.otherRows, id).state, "installing")
        // Ended installed, but not in the catalogue yet: the catalogue decides.
        installs.setRow(id, "installed")
        wait(0)
        compare(rowIn(store.otherRows, id).state, "install")
        compare(rowIn(store.otherRows, id).canInstall, true)
        compare(rowsGone, 0)
    }

    function test_a_rows_request_is_a_plain_copy_for_each_kind() {
        var catalog = apiClient.sampleCatalog()
        catalog.available = [
            { id: "standin.registry.trailers", version: "1.0.0", download_url: "https://lists.example/trailers.tgz",
              package_path: null, sha256: "aa", signature: "bb", publisher_key_id: "k", trust: "community" },
            { id: "standin.blueprints.movie_night", version: "2.0.0", download_url: "", package_path: "/srv/movie_night.tgz",
              sha256: "aa", signature: "bb", publisher_key_id: "k", trust: "community" }
        ]
        holdCatalog(catalog)
        ready(undefined, true)
        var first = card(0)
        compare(JSON.stringify(store.requestOf(first.extension_id)), JSON.stringify({
            kind: "store", extensionId: first.extension_id, releaseId: first.release_id, name: "Subtitle Finder",
            publisher: "Harbour Labs", version: "2.3.1", downloadUrl: "", packagePath: "", previewId: "" }))
        compare(JSON.stringify(store.requestOf("standin.registry.trailers")), JSON.stringify({
            kind: "list", extensionId: "standin.registry.trailers", releaseId: "", name: "Trailers", publisher: "",
            version: "1.0.0", downloadUrl: "https://lists.example/trailers.tgz", packagePath: "", previewId: "" }))
        compare(store.requestOf("standin.blueprints.movie_night").kind, "listSet")
        compare(store.requestOf("standin.blueprints.movie_night").packagePath, "/srv/movie_night.tgz")
        compare(store.requestOf(ids().debrid), null)
        compare(store.aboutOf(first.extension_id).title, "Subtitle Finder")
        compare(store.aboutOf(first.extension_id).buttonEnabled, true)
        store.typed("s")
        timer("storeTypingPause").triggered()
        compare(store.requestOf(first.extension_id), null)
        compare(store.aboutOf(first.extension_id).buttonEnabled, false)
        verify(store.aboutOf(first.extension_id).lines.indexOf(words.aboutNotNowWords) >= 0)
    }

    // ---- a change of person, emptied slots, a sign-out ----

    function test_a_change_of_person_starts_anew_and_reads_a_turn_later() {
        ready()
        compare(store.otherCount, 3)
        var before = count("storeSettings")
        apiClient.selectProfile("profile-2", "")
        compare(store.state, "loading")
        compare(store.elixirCount, 0)
        compare(store.otherCount, 0)
        verify(anewSpy.count >= 1)
        apiClient.profileSelectAnswers("token-2", "owner")
        compare(count("storeSettings"), before)
        compare(apiClient.refused.filter(function(one) { return one.reason === "Profile changed." }).length, 0)
        pass()
        compare(count("storeSettings"), before + 1)
        compare(apiClient.lastRequest("storeSettings").followUp, false)
        pass()
        compare(count("storeSettings"), before + 1)
    }

    function test_emptied_slots_are_never_taken_as_an_answer() {
        ready()
        var seen = []
        store.searchStateChanged.connect(function() { seen.push(store.searchState) })
        store.stateChanged.connect(function() { seen.push(store.state) })
        apiClient.emptyStoreSlots("", false)
        compare(store.state, "loading")
        compare(store.otherCount, 0)
        compare(store.elixirCount, 0)
        verify(seen.indexOf("nothing") < 0)
        verify(seen.indexOf("notConnected") < 0)
        compare(apiClient.refused.length, 0)
        pass()
        compare(count("storeSettings"), 2)
    }

    function test_emptied_out_of_sight_does_nothing_until_it_comes_back() {
        ready()
        var before = apiClient.requests.length
        var elixir = keysOf(store.elixirRows)
        store.active = false
        apiClient.emptyStoreSlots("", false)
        pass()
        verify(store.stale)
        compare(store.state, "ready")
        compare(keysOf(store.elixirRows), elixir)
        compare(store.otherCount, 3)
        compare(apiClient.requests.length, before)
        compare(anewSpy.count, 0)
        store.active = true
        compare(store.state, "loading")
        verify(!store.stale)
        compare(store.otherCount, 0)
        compare(store.elixirCount, 0)
        compare(anewSpy.count, 1)
        compare(apiClient.requests.length, before)
        pass()
        compare(apiClient.requests.length, before + 1)
        compare(apiClient.lastRequest("storeSettings").id, apiClient.requests[apiClient.requests.length - 1].id)
    }

    function test_a_refusal_of_the_install_turns_the_page_to_its_panel_data() {
        return [ { tag: "not the owner", kind: "owner", state: "notOwner" },
                 { tag: "a server not told its owner", kind: "setUp", state: "ownerNotTold" } ]
    }
    function test_a_refusal_of_the_install_turns_the_page_to_its_panel(data) {
        ready()
        installs.refused(data.kind)
        compare(store.state, data.state)
        compare(store.otherCount, 0)
        var before = apiClient.requests.length
        timer("storeSettingsClock").triggered()
        timer("storeSearchClock").triggered()
        store.active = false
        store.active = true
        pass()
        compare(apiClient.requests.length, before)
    }

    function test_sign_out_stops_everything_and_a_sign_in_that_comes_back_starts_anew() {
        ready()
        timer("storeSearchClock").triggered()
        verify(store.searchTicket !== 0)
        apiClient.signOut()
        compare(store.state, "signedOut")
        compare(store.searchTicket, 0)
        compare(store.settingsTicket, 0)
        compare(store.otherCount, 0)
        compare(store.elixirCount, 0)
        verify(!timer("storeSettingsClock").running)
        verify(!timer("storeSearchClock").running)
        verify(anewSpy.count >= 1)
        var before = apiClient.requests.length
        pass()
        compare(apiClient.requests.length, before)
        apiClient.homeRole = "owner"
        apiClient.activeProfileType = "account"
        apiClient.setCapabilities(["settings_view", "settings_manage", "extensions_manage", "server_admin"])
        pass()
        compare(store.state, "signedOut")
        compare(apiClient.requests.length, before)
        apiClient.authToken = "token-2"
        compare(store.state, "loading")
        pass()
        compare(apiClient.requests.length, before + 1)
        compare(apiClient.lastRequest("storeSettings").polling, true)
    }

    function test_a_read_gives_up_at_its_limit_and_a_late_good_answer_is_taken() {
        open()
        compare(timer("storeSettingsWatch").limit, 30000)
        timer("storeSettingsWatch").triggered()
        compare(store.state, "failed")
        compare(store.failure, "The request timed out.")
        compare(store.settingsTicket, 0)
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.state, "ready")
    }

    function test_never_writes_into_what_the_client_gave_and_keeps_copies() {
        ready()
        var id = card(0).extension_id
        var kept = store.rowOf(id)
        compare(kept.name, "Subtitle Finder")
        kept.name = "Changed here"
        compare(store.rowOf(id).name, "Subtitle Finder")
        var renamed = card(0)
        renamed.name = "Subtitle Finder Two"
        timer("storeSearchClock").triggered()
        verify(apiClient.storeSearchArrives(searchView("ready", [renamed, card(1), card(2)])) !== 0)
        pass()
        compare(kept.name, "Changed here")
        compare(store.rowOf(id).name, "Subtitle Finder Two")
        compare(apiClient.marketplaceSearchResults[0].name, "Subtitle Finder Two")
        var asked = store.requestOf(id)
        asked.name = "x"
        compare(store.requestOf(id).name, "Subtitle Finder Two")
        compare(apiClient.marketplaceSearchResults[0].name, "Subtitle Finder Two")
    }

    // ---- the developer's file ----

    function test_the_developers_file_is_checked_before_it_is_sent_data() {
        var big = "{\"a\":\"" + "x".repeat(65536) + "\"}"
        return [
            { tag: "empty", file: "   ", words: "fileEmptyWords" },
            { tag: "more than 64 KB", file: big, words: "fileTooBigWords" },
            { tag: "a list, not an object", file: "[1, 2]", words: "fileNotFileWords" },
            { tag: "not a file at all", file: "https://example.invalid/publication.json", words: "fileNotFileWords" },
            { tag: "a word", file: "\"publication\"", words: "fileNotFileWords" }
        ]
    }
    function test_the_developers_file_is_checked_before_it_is_sent(data) {
        ready()
        verify(!store.checkFile(data.file))
        compare(store.fileState, "failed")
        compare(store.fileWords, words[data.words])
        compare(count("storeImport"), 0)
        compare(calls("previewMarketplaceDirectReference"), 0)
        compare(store.fileTicket, 0)
    }

    function test_a_file_pressed_during_the_install_check_goes_when_it_ends() {
        ready()
        apiClient.fetchCurrentMarketplaceInstallation()
        verify(apiClient.marketplaceInstallationLoading)
        verify(store.checkFile(publication()))
        compare(store.fileState, "waiting")
        compare(calls("previewMarketplaceDirectReference"), 0)
        apiClient.storeNoInstallation()
        compare(calls("previewMarketplaceDirectReference"), 0)
        wait(0)
        compare(calls("previewMarketplaceDirectReference"), 1)
        compare(count("storeImport"), 1)
        compare(store.fileState, "checking")
        verify(store.fileTicket !== 0)
        verify(apiClient.storeImportArrives(apiClient.sampleImportPreview()) !== 0)
        pass()
        compare(store.fileState, "shown")
        compare(store.filePreview.name, apiClient.sampleImportPreview().name)

        // Never ends: the press gives up with its words.
        store.dropFile()
        apiClient.fetchCurrentMarketplaceInstallation()
        verify(store.checkFile(publication()))
        compare(store.fileState, "waiting")
        timer("storeFileWait").triggered()
        compare(store.fileState, "failed")
        compare(store.fileWords, words.fileNotStartedWords)
        apiClient.storeNoInstallation()
        pass()
        compare(count("storeImport"), 1)
    }

    function test_a_file_answered_in_a_shape_not_supported_says_so() {
        ready()
        verify(store.checkFile(publication()))
        compare(store.fileState, "checking")
        verify(apiClient.storeImportArrives({ schema_version: 9 }) !== 0)
        pass()
        compare(store.fileState, "failed")
        compare(store.fileWords, words.fileUnreadableWords)
        compare(JSON.stringify(store.filePreview), "{}")
    }

    function test_a_file_that_fails_says_why_and_one_that_waits_long_says_so() {
        ready()
        verify(store.checkFile(publication()))
        verify(!store.fileSlow)
        timer("storeFileSlow").triggered()
        verify(store.fileSlow)
        verify(apiClient.storeRequestFails(["storeImport"], "invalid signed direct reference", undefined, { status: 400, code: "bad_request" }) !== 0)
        pass()
        compare(store.fileState, "failed")
        verify(!store.fileSlow)
        compare(store.fileWords, words.fileFailed({ failures: [{ message: "invalid signed direct reference", followUp: false }] }))
        verify(store.checkFile(publication()))
        timer("storeFileWatch").triggered()
        compare(store.fileState, "failed")
        compare(store.fileTicket, 0)
        compare(store.fileWords, "Could not check it. The server did not answer.")
    }

    function test_an_edit_drops_the_preview_and_closing_clears_it() {
        ready()
        verify(store.checkFile(publication()))
        verify(apiClient.storeImportArrives(apiClient.sampleImportPreview()) !== 0)
        pass()
        compare(store.fileState, "shown")
        store.fileEdited()
        compare(calls("clearMarketplaceDirectReference"), 1)
        compare(store.fileState, "")
        compare(JSON.stringify(apiClient.marketplaceDirectReference), "{}")

        verify(store.checkFile(publication()))
        verify(apiClient.storeImportArrives(apiClient.sampleImportPreview()) !== 0)
        pass()
        compare(store.fileState, "shown")
        verify(apiClient.directRunsOut())
        compare(store.fileState, "expired")
        store.fileEdited()
        compare(store.fileState, "")

        verify(store.checkFile(publication()))
        verify(apiClient.storeImportArrives(apiClient.sampleImportPreview()) !== 0)
        pass()
        var cleared = calls("clearMarketplaceDirectReference")
        store.dropFile()
        compare(calls("clearMarketplaceDirectReference"), cleared + 1)
        compare(store.fileState, "")
        compare(store.fileWords, "")
        compare(JSON.stringify(store.filePreview), "{}")
    }

    function test_leaving_lets_go_of_its_own_search_only() {
        ready()
        store.letGo()
        compare(calls("clearMarketplaceSearch"), 1)
        verify(!timer("storeSettingsClock").running)
        var before = apiClient.requests.length
        timer("storeSettingsClock").triggered()
        timer("storeSearchClock").triggered()
        pass()
        compare(apiClient.requests.length, before)

        // Another page's search is not this page's to let go.
        apiClient = createTemporaryObject(clientMaker, testCase)
        ready()
        store.active = false
        apiClient.startMarketplaceSearch("radio", [], "")
        apiClient.storeSearchStarted("5b2f0f3c-1111-4b6e-9d2a-0a1b2c3d4e5f")
        var other = searchView("ready", [card(5)], "radio")
        other.query_id = "5b2f0f3c-1111-4b6e-9d2a-0a1b2c3d4e5f"
        apiClient.storeSearchArrives(other)
        pass()
        store.letGo()
        compare(calls("clearMarketplaceSearch"), 0)
    }

    // ---- coming back to ready, the list of installed add-ons, a start turned away ----

    function test_a_search_that_ran_out_while_not_ready_is_searched_again_when_ready() {
        ready()
        later(1000)
        var settingsClock = timer("storeSettingsClock")
        var clock_ = timer("storeSearchClock")
        settingsClock.triggered()
        verify(apiClient.storeSettingsArrive(settingsFor("starting")) !== 0)
        pass()
        compare(store.state, "connecting")
        // The search's clock fires while the store is not ready: nothing is read, and it stops.
        clock_.triggered()
        clock_.stop()
        verify(apiClient.searchRunsOut())
        pass()
        compare(count("storeSearch"), 1)
        settingsClock.triggered()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.state, "ready")
        compare(count("storeSearch"), 2)
        verify(store.dimmed)
        searchAnswers(searchView("ready"))
        verify(!store.dimmed)
        for (var i = 0; i < store.otherCount; ++i) {
            compare(store.otherRows.get(i).canInstall, true)
        }
        cleanup()

        // Still fresh when the store is ready again: its reads go on.
        apiClient = createTemporaryObject(clientMaker, testCase)
        ready()
        settingsClock = timer("storeSettingsClock")
        clock_ = timer("storeSearchClock")
        settingsClock.triggered()
        verify(apiClient.storeSettingsArrive(settingsFor("starting")) !== 0)
        pass()
        clock_.triggered()
        clock_.stop()
        settingsClock.triggered()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.state, "ready")
        verify(clock_.running)
        compare(count("storeSearch"), 1)
        verify(!store.dimmed)
    }

    function test_a_search_replaced_again_after_a_good_answer_says_so() {
        var replaced = "Marketplace search was replaced, expired, stopped or is busy. Retry the search."
        ready()
        later(1000)
        timer("storeSearchClock").triggered()
        verify(apiClient.storeRequestFails(["storeSearchRead"], replaced, undefined, { status: 409, code: "conflict" }) !== 0)
        pass()
        compare(count("storeSearch"), 2)
        searchAnswers(searchView("ready"))
        compare(store.searchState, "shown")
        timer("storeSearchClock").triggered()
        verify(apiClient.storeRequestFails(["storeSearchRead"], replaced, undefined, { status: 409, code: "conflict" }) !== 0)
        pass()
        compare(count("storeSearch"), 2)
        compare(store.searchState, "failed")
        compare(store.searchWords, "Could not search. The search ran out.")
    }

    function test_the_catalogue_is_read_when_the_first_judgement_came_out_of_sight_or_its_read_failed() {
        open()
        store.active = false
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(calls("fetchExtensionsCatalog"), 0)
        store.active = true
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(calls("fetchExtensionsCatalog"), 1)
        // Its read fails: the next answer asks again.
        verify(apiClient.requestFails(["catalog"], "Something broke.", undefined, { status: 500 }) !== 0)
        pass()
        timer("storeSettingsClock").triggered()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(calls("fetchExtensionsCatalog"), 2)
        apiClient.catalogArrives(apiClient.sampleCatalog())
        pass()
        verify(store.elixirCount > 0)
        // Read once: never again.
        timer("storeSettingsClock").triggered()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(calls("fetchExtensionsCatalog"), 2)
    }

    function test_a_start_turned_away_by_a_change_under_way_is_tried_again_by_the_clock() {
        ready()
        store.typed("subtitles")
        timer("storeTypingPause").triggered()
        compare(count("storeSearch"), 2)
        verify(apiClient.storeRequestFails(["storeSearch"], "Profile selection is in progress.") !== 0)
        pass()
        compare(store.searchState, "searching")
        var clock_ = timer("storeSearchClock")
        verify(clock_.running)
        compare(clock_.interval, 1000)
        later(1000)
        clock_.triggered()
        compare(count("storeSearch"), 3)
    }

    // ---- a search the store owes itself ----

    // The test's clock moves on.
    function later(ms) {
        testCase.clock += ms
    }
    // A server that answers the newest start out, and its first read, with a view naming other
    // words and another tag than were asked, as a server may that trims or drops what it is sent.
    // Reads of the held search are answered with the same view. Returns whether a start was out.
    function answerWithOtherWords() {
        var odd = searchView("ready", cards(2), "something else", "movies")
        var started = apiClient.pick(["storeSearch"]) !== null
        if (started) {
            apiClient.storeSearchStarted()
        }
        if (apiClient.pick(["storeSearchRead"]) !== null) {
            verify(apiClient.storeSearchArrives(odd) !== 0)
        }
        pass()
        return started
    }
    // The newest start out is answered well, and its first read says the search ran out: the
    // client holds no search of the store's own at the start's end.
    function answerRunOut() {
        apiClient.storeSearchStarted()
        verify(apiClient.storeSearchArrives(searchView("stale", [])) !== 0)
        pass()
    }

    // Five seconds of the test's clock, a tenth of a second at a time, on the server above; the
    // search's clock is let run once each second.
    function fiveSecondsOfOtherWords() {
        for (var step = 0; step < 50; ++step) {
            answerWithOtherWords()
            later(100)
            if (step % 10 === 9 && timer("storeSearchClock").running) {
                timer("storeSearchClock").triggered()
            }
        }
    }
    function test_a_starts_own_answer_is_its_own_whatever_words_it_echoes() {
        ready()
        compare(count("storeSearch"), 1)
        store.pickTag(3)
        compare(count("storeSearch"), 2)
        fiveSecondsOfOtherWords()
        compare(count("storeSearch"), 2, "starts in five seconds after a tag")
        compare(store.ownQueryId, ids().queryId)
        compare(store.searchState, "shown")
        verify(!store.dimmed)
        compare(store.otherCount, 2)
        for (var i = 0; i < store.otherCount; ++i) {
            compare(store.otherRows.get(i).canInstall, true)
        }
        // Held for what was asked, not for what was echoed.
        compare(store.shownFor.text, "")
        compare(store.shownFor.tag, 3)
        // Its later reads are compared by the search's id only.
        verify(count("storeSearchRead") > 2)

        // The read out is answered first: a person's start waits for a request out to end.
        answerWithOtherWords()
        store.typed("nothing here")
        timer("storeTypingPause").triggered()
        compare(count("storeSearch"), 3)
        fiveSecondsOfOtherWords()
        compare(count("storeSearch"), 3, "starts in five seconds after typing")
        compare(store.searchState, "shown")
        compare(store.shownFor.text, "nothing here")
        verify(store.moreResultsShown === false)
    }

    function test_a_search_owed_by_itself_waits_a_second_and_stops_after_three() {
        holdCatalog(apiClient.sampleCatalog())
        judged(apiClient.sampleStoreSettings())
        compare(count("storeSearch"), 1)
        var clock_ = timer("storeSearchClock")
        answerRunOut()
        // No search of its own: one is owed, and goes no sooner than a second after the last.
        compare(count("storeSearch"), 1)
        verify(store.searchOwed)
        compare(store.searchState, "searching")
        verify(clock_.running)
        verify(clock_.interval > 0 && clock_.interval <= 1000, "waits " + clock_.interval)
        later(500)
        clock_.triggered()
        compare(count("storeSearch"), 1, "half a second after the last start")
        verify(clock_.running)
        later(500)
        clock_.triggered()
        compare(count("storeSearch"), 2)
        answerRunOut()
        compare(count("storeSearch"), 2)
        later(1000)
        clock_.triggered()
        compare(count("storeSearch"), 3)
        answerRunOut()
        // Three in a row gave none: the store stops and says so, with Try again.
        compare(count("storeSearch"), 3)
        verify(!store.searchOwed)
        verify(!clock_.running)
        compare(store.searchState, "failed")
        compare(store.searchWords, "Could not search.")
        later(5000)
        clock_.triggered()
        pass()
        compare(count("storeSearch"), 3)

        // "Try again" starts at once, and the count begins anew after it.
        store.tryAgain()
        compare(count("storeSearch"), 4)
        answerRunOut()
        compare(count("storeSearch"), 4)
        verify(clock_.running)
        later(1000)
        clock_.triggered()
        compare(count("storeSearch"), 5)
        answerRunOut()
        later(1000)
        clock_.triggered()
        compare(count("storeSearch"), 6)
        answerRunOut()
        later(1000)
        clock_.triggered()
        compare(count("storeSearch"), 7)
        answerRunOut()
        compare(store.searchState, "failed")
        compare(count("storeSearch"), 7)

        // A search of its own resets the count.
        store.tryAgain()
        compare(count("storeSearch"), 8)
        searchAnswers(searchView("ready"))
        compare(store.searchState, "shown")
        verify(apiClient.searchRunsOut())
        pass()
        later(1000)
        clock_.triggered()
        compare(count("storeSearch"), 9)
        answerRunOut()
        later(1000)
        clock_.triggered()
        answerRunOut()
        later(1000)
        clock_.triggered()
        compare(count("storeSearch"), 11)
        answerRunOut()
        compare(store.searchState, "failed")
    }

    function test_a_persons_own_act_starts_at_once_however_soon() {
        ready()
        var pause = timer("storeTypingPause")
        // Typed words, at once after the store's own start.
        store.typed("sub")
        pause.triggered()
        compare(count("storeSearch"), 2)
        searchAnswers(searchView("ready", cards(1), "sub"))
        // Enter with new words.
        store.typed("subt")
        store.searchNow()
        compare(count("storeSearch"), 3)
        // A tag picked while a start is out goes the moment that start ends.
        store.pickTag(1)
        compare(count("storeSearch"), 3)
        searchAnswers(searchView("ready", cards(1), "subt", "", "page2"))
        compare(count("storeSearch"), 4)
        compare(JSON.stringify(apiClient.lastRequest("storeSearch").body.query.tags), "[\"movies\"]")
        searchAnswers(searchView("ready", cards(2), "subt", "movies", "page2"))
        // More results.
        verify(store.moreResults())
        compare(count("storeSearch"), 5)
        compare(apiClient.lastRequest("storeSearch").body.cursor, "page2")
        // A search the store owes itself after a person's start does wait.
        answerRunOut()
        compare(count("storeSearch"), 5)
        verify(timer("storeSearchClock").running)
        // Try again, at once.
        store.tryAgain()
        compare(count("storeSearch"), 6)
    }

    // ---- a set from a list that is got and not set up yet ----

    // The client holds a status answer with these items, as its own read would leave it.
    function holdStatus(items) {
        apiClient.fetchExtensionStatusSummary()
        apiClient.statusArrives({ needsAttentionCount: 0, items: items })
        apiClient.turn()
        compare(apiClient.extensionsStatusItems.length, items.length)
    }
    // A set's status item as the server gives it: preparing until its plan is confirmed.
    function setItem(id, code) {
        return { extensionId: id, name: "Media kit", version: "1.0.0", kind: "blueprint", trustLevel: "community",
                 enabled: true, severity: code === "stack_setup_preparing" ? "progress" : "ready", statusCode: code,
                 label: code === "stack_setup_preparing" ? "Starting up" : "Ready",
                 description: code === "stack_setup_preparing" ? "Elixir is preparing this stack's setup." : "Ready.",
                 primaryAction: "open", primaryActionLabel: "Open", canUninstall: true }
    }
    // A server whose list offers a set (an id that does not say it is one) and a plain add-on,
    // both got: only the installed rows' kinds say which is the set.
    function gotFromLists() {
        var catalog = apiClient.sampleCatalogAfterListInstall("standin.registry.media_kit", "Media kit", true)
        catalog.installed.push({ extension_id: "standin.registry.trailers", name: "Trailers", version: "1.0.0", kind: "module",
                                 publisher_name: "Elixir Community", trust_level: "community", enabled: true,
                                 installed_at: "2026-11-30T10:00:00Z", manifest_json: { description: "", provides: [] } })
        catalog.available = [
            { id: "standin.registry.media_kit", version: "1.0.0", download_url: "https://lists.example/media_kit.tgz",
              package_path: null, sha256: "aa", signature: "bb", publisher_key_id: "k", trust: "community" },
            { id: "standin.registry.trailers", version: "1.0.0", download_url: "https://lists.example/trailers.tgz",
              package_path: null, sha256: "aa", signature: "bb", publisher_key_id: "k", trust: "community" },
            { id: "standin.registry.music", version: "1.0.0", download_url: "https://lists.example/music.tgz",
              package_path: null, sha256: "aa", signature: "bb", publisher_key_id: "k", trust: "community" }
        ]
        return catalog
    }

    function test_a_got_set_not_set_up_offers_set_it_up_from_what_the_client_holds() {
        holdCatalog(gotFromLists())
        holdStatus([setItem("standin.registry.media_kit", "stack_setup_preparing"),
                    setItem("standin.registry.trailers", "stack_setup_preparing"),
                    setItem("standin.registry.music", "stack_setup_preparing")])
        judged(apiClient.sampleStoreSettings())
        var set = rowIn(store.listRows, "standin.registry.media_kit")
        compare(set.isSet, true)
        compare(set.state, "setUp")
        compare(set.canOpen, false)
        compare(set.canInstall, false)
        // A plain add-on that is got says Installed whatever its status; one not got installs.
        compare(rowIn(store.listRows, "standin.registry.trailers").state, "installed")
        compare(rowIn(store.listRows, "standin.registry.music").state, "install")

        // Its request opens the sheet as a set that is already got, and About offers the same.
        compare(JSON.stringify(store.requestOf("standin.registry.media_kit")), JSON.stringify({
            kind: "listSet", extensionId: "standin.registry.media_kit", name: "Media kit", alreadyGot: true }))
        var about = store.aboutOf("standin.registry.media_kit")
        compare(about.button, words.setUpRowWords)
        verify(about.buttonEnabled)
        verify(about.lines.indexOf(words.notSetUpLine) >= 0)
    }

    function test_a_got_sets_row_follows_the_status_the_client_holds_and_sends_nothing_for_it() {
        holdCatalog(gotFromLists())
        judged(apiClient.sampleStoreSettings())
        var id = "standin.registry.media_kit"
        // No status held: Installed, as before.
        compare(rowIn(store.listRows, id).state, "installed")
        compare(store.requestOf(id), null)
        var view = createTemporaryObject(viewMaker, host, { model: store.listRows })
        var sent = apiClient.requests.length

        holdStatus([setItem(id, "stack_setup_preparing")])
        wait(0)
        compare(rowIn(store.listRows, id).state, "setUp")
        // Its plan is shown in the sheet: the row follows the install, never offers a second one.
        installs.setRow(id, "waiting")
        wait(0)
        compare(rowIn(store.listRows, id).state, "waiting")
        installs.setRow(id, "")
        wait(0)
        compare(rowIn(store.listRows, id).state, "setUp")
        // Its run starts: set up, Installed again.
        holdStatus([setItem(id, "stack_setup_running")])
        wait(0)
        compare(rowIn(store.listRows, id).state, "installed")
        compare(rowIn(store.listRows, id).canOpen, true)
        holdStatus([setItem(id, "stack_setup_preparing")])
        wait(0)
        compare(rowIn(store.listRows, id).state, "setUp")
        // A status that no longer holds it: what the client does not hold says Installed.
        holdStatus([])
        wait(0)
        compare(apiClient.extensionsStatusItems.length, 0)
        compare(rowIn(store.listRows, id).state, "installed")
        // Every row was changed in place, and the store asked the server nothing for any of it:
        // the only status reads are the test's own.
        compare(rowsGone, 0)
        var own = apiClient.requests.slice(sent).filter(function(one) { return one.kind !== "status" })
        compare(JSON.stringify(own.map(function(one) { return one.kind })), "[]")
    }

    function test_the_minutes_are_counted_by_the_words_files_one_function() {
        words = createTemporaryObject(countingTextMaker, testCase)
        judged(settingsFor("failedRetry"))
        compare(store.state, "connecting")
        verify(words.minutesAsked > 0)
        compare(store.retryMinutes, 7)
        verify(store.runtimeDown)
    }
}
