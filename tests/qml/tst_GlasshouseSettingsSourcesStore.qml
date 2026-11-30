import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The store behind "Add-ons & sources", on its own, on a stand-in client: what it asks the
// server for and when, the words it works out for every state a source can be in, what a switch
// and a look for new add-ons send, and that a failed refresh takes nothing away.
TestCase {
    id: testCase
    name: "GlasshouseSettingsSourcesStore"
    when: windowShown

    Support.TicketClient {
        id: apiClient
        property var mediaManagerPreferences: ({})
        property string extensionsLastRefreshedAt: ""
        property string extensionsLastRefreshSuccessAt: ""
        property string extensionsLastRefreshError: ""
        property var extensionsInstalled: []
        signal extensionsCatalogChanged()
        function fetchManagerPreferences() { note("fetchManagerPreferences", []) }
        function fetchExtensionsCatalog() { note("fetchExtensionsCatalog", []) }
        function refreshExtensionsCatalog() { note("refreshExtensionsCatalog", []) }
        function setExtensionInstanceEnabled(instanceId, enabled) { note("setExtensionInstanceEnabled", [instanceId, enabled]) }
        function updateManagerPreferences(a, b, c, d, e, f, g) { note("updateManagerPreferences", [a, b, c, d, e, f, g]) }
        // The server's answer: its sources as they now are, then the ticket's own answer.
        function sourcesAre(list) {
            mediaManagerPreferences = { preferences: {}, sourceSuiteProviders: list }
            return answer()
        }
        // A catalogue answer: its three times, as the client keeps them, then the ticket's answer.
        function catalogueSays(tried, worked, error) {
            extensionsLastRefreshedAt = tried
            extensionsLastRefreshSuccessAt = worked
            extensionsLastRefreshError = error || ""
            return answer()
        }
    }

    Window {
        id: testWindow
        width: 640; height: 480
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: storeComponent; Settings.SourcesStore {} }
    Component { id: findComponent; Settings.FindStore {} }
    Component { id: askComponent; Glasshouse.Ask {} }

    // Fixed "now" for the time words: 2026-11-20 18:00 UTC.
    readonly property double now: Date.parse("2026-11-20T18:00:00Z")

    // The one source in the stand-in's find/preferences answer (fixtures S15/preferences.json).
    function torrentio(change) {
        return Object.assign({
            providerId: "5e52fad5-8e15-533d-941c-b93f880adb32",
            extensionId: "elx:standinpublisheraaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/torrentio-source",
            extensionName: "Torrentio",
            instanceId: "d98c6e9c-0fd3-54d7-80d2-1d1719911a70",
            instanceName: "Torrentio",
            capability: "acquisition.candidate_provider",
            implementation: "torrentio_stremio",
            healthState: "healthy",
            enabled: true, extensionEnabled: true, instanceEnabled: true,
            mediaTypes: ["movie", "series", "anime"],
            actions: ["search"],
            label: "Torrentio (torrentio_stremio)",
            lastHealthcheckAt: "2026-11-20T17:45:00Z",
            readinessPhase: "driver_ready", readinessDetail: null, lastReadinessCheckedAt: "2026-11-20T17:45:00Z",
            lastError: null,
            sourceModules: []
        }, change || ({}))
    }
    // Another source, of a streams add-on with parts.
    function streams(change) {
        return Object.assign(torrentio({
            providerId: "11111111-2222-3333-4444-555555555555",
            extensionId: "elixir.cloudstream", extensionName: "CloudStream",
            instanceId: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee", instanceName: "default",
            capability: "acquisition.stream_candidate_provider",
            mediaTypes: ["movie", "series"], label: "default (cloudstream)"
        }), change || ({}))
    }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.mediaManagerPreferences = ({})
        apiClient.extensionsLastRefreshedAt = ""
        apiClient.extensionsLastRefreshSuccessAt = ""
        apiClient.extensionsLastRefreshError = ""
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }
    function makeStore() {
        var store = createTemporaryObject(storeComponent, host, { clock: function() { return testCase.now } })
        verify(store !== null)
        return store
    }
    // A store whose first load is in, with these sources.
    function loadedStore(list) {
        var store = makeStore()
        store.load()
        apiClient.sourcesAre(list)
        verify(store.loaded)
        return store
    }
    function row(store, index) { return store.sources.get(index) }

    function test_it_asks_for_nothing_until_told_and_nothing_when_signed_out() {
        apiClient.authToken = ""
        var store = makeStore()
        wait(20)
        compare(apiClient.calls.length, 0)
        store.load()
        store.loadLastLook()
        compare(apiClient.calls.length, 0)                   // signed out: nothing
        verify(!store.loading)
        apiClient.authToken = "token"
        compare(apiClient.calls.length, 0)                   // signing in alone asks for nothing
        store.load()
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        compare(apiClient.calls.length, 1)                   // the group's line needs one request
        compare(apiClient.outsideTickets, 0)
        verify(store.loading)
    }

    function test_one_load_of_a_kind_at_a_time() {
        var store = makeStore()
        store.load(); store.load()
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        store.loadLastLook(); store.loadLastLook()
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)  // its own kind, its own ticket
        verify(apiClient.ticketOf("fetchManagerPreferences") !== apiClient.ticketOf("fetchExtensionsCatalog"))
        apiClient.sourcesAre([torrentio()])
        store.load()
        compare(apiClient.sent("fetchManagerPreferences"), 2) // the first is in: it may ask again
        compare(apiClient.outsideTickets, 0)
    }

    function test_a_working_source_in_words() {
        var store = loadedStore([torrentio()])
        compare(store.count, 1)
        var one = row(store, 0)
        compare(one.id, "5e52fad5-8e15-533d-941c-b93f880adb32")
        compare(one.instanceId, "d98c6e9c-0fd3-54d7-80d2-1d1719911a70")
        compare(one.name, "Torrentio")
        compare(one.addOn, "")                               // same as its name: not said twice
        compare(one.finds, "Finds downloads of movies, TV shows and anime")
        compare(one.parts, "")
        verify(one.isOn); verify(one.working); verify(one.canSwitch)
        compare(one.condition, "working")
        compare(one.tone, "good")
        compare(one.stateWords, "Working")
        compare(one.problem, ""); compare(one.detail, ""); compare(one.switchWhy, "")
        compare(store.summaryWords, "1 source working")
        compare(store.status.word, "")
        verify(!store.loading); verify(!store.failed)
    }

    function test_a_source_named_default_takes_its_add_ons_name() {
        var store = loadedStore([streams()])
        compare(row(store, 0).name, "CloudStream")
        compare(row(store, 0).finds, "Finds streams of movies and TV shows")
        compare(row(store, 0).addOn, "")
        var named = loadedStore([streams({ instanceName: "Second copy" })])
        compare(row(named, 0).name, "Second copy")
        compare(row(named, 0).addOn, "CloudStream")          // so the person can tell which add-on
        var bare = loadedStore([torrentio({ mediaTypes: [] })])
        compare(row(bare, 0).finds, "Finds downloads")
    }

    // Every message and health the server can send for a source (discovery.rs:8555).
    function test_every_problem_the_server_can_report_has_plain_words_data() {
        return [
            { tag: "add-on off", change: { enabled: false, extensionEnabled: false, lastError: "Extension disabled." },
              state: "off", tone: "quiet", words: "Off", problem: "Its add-on is turned off.", detail: "", canSwitch: false },
            { tag: "source off", change: { enabled: false, instanceEnabled: false, lastError: "Instance disabled." },
              state: "off", tone: "quiet", words: "Off", problem: "", detail: "", canSwitch: true },
            { tag: "cannot search", change: { lastError: "Provider does not expose the search action." },
              state: "problem", tone: "attention", words: "Cannot search", problem: "This source cannot search for titles.", detail: "", canSwitch: true },
            { tag: "not set up", change: { lastError: "Provider endpoint is not configured." },
              state: "problem", tone: "attention", words: "Not set up", problem: "It is not set up yet.", detail: "", canSwitch: true },
            { tag: "needs an account", change: { lastError: "Missing required secrets: instance:d98c6e9c:api_key." },
              state: "problem", tone: "attention", words: "Needs an account", problem: "It needs an account or a key before it can look for anything.", detail: "", canSwitch: true },
            { tag: "unhealthy", change: { healthState: "unhealthy", lastError: "Provider health is unhealthy." },
              state: "problem", tone: "attention", words: "Not working", problem: "It is not working right now.", detail: "", canSwitch: true },
            { tag: "unhealthy, with the server's reason", change: { healthState: "unhealthy", lastError: "addon manifest timed out" },
              state: "problem", tone: "attention", words: "Not working", problem: "It is not working right now.", detail: "addon manifest timed out", canSwitch: true },
            { tag: "degraded", change: { healthState: "degraded", lastError: "Provider health is degraded." },
              state: "problem", tone: "attention", words: "Having trouble", problem: "It is having trouble finding titles.", detail: "", canSwitch: true },
            { tag: "not checked", change: { healthState: "unknown", lastError: null },
              state: "unchecked", tone: "quiet", words: "Not checked yet", problem: "Elixir has not checked it yet.", detail: "", canSwitch: true },
            { tag: "not checked, with the server's reason", change: { healthState: "unknown", lastError: "waiting for bootstrap" },
              state: "unchecked", tone: "quiet", words: "Not checked yet", problem: "Elixir has not checked it yet.", detail: "", canSwitch: true },
            { tag: "a health this app does not know", change: { healthState: "sleepy", lastError: null },
              state: "problem", tone: "attention", words: "Not known", problem: "Elixir cannot tell whether it is working.", detail: "", canSwitch: true },
            { tag: "snake_case keys", change: { healthState: undefined, health_state: "unhealthy", lastError: undefined, last_error: "Provider health is unhealthy." },
              state: "problem", tone: "attention", words: "Not working", problem: "It is not working right now.", detail: "", canSwitch: true }
        ]
    }
    function test_every_problem_the_server_can_report_has_plain_words(data) {
        var store = loadedStore([torrentio(data.change)])
        var one = row(store, 0)
        compare(one.condition, data.state)
        compare(one.tone, data.tone)
        compare(one.stateWords, data.words)
        compare(one.problem, data.problem)
        compare(one.detail, data.detail)
        compare(one.canSwitch, data.canSwitch)
        compare(one.working, false)
        verify(String(one.problem + one.stateWords).indexOf("_") < 0)   // no server code shows
        if (!data.canSwitch) {
            compare(one.switchWhy, "Turn its add-on on in Manage add-ons first.")
        }
    }

    function test_a_source_with_no_instance_cannot_be_switched() {
        var store = loadedStore([torrentio({ instanceId: "" })])
        verify(!row(store, 0).canSwitch)
        compare(row(store, 0).switchWhy, "This source cannot be turned off here.")
        compare(row(store, 0).id, "5e52fad5-8e15-533d-941c-b93f880adb32")
    }

    // A part's state codes (discovery.rs:8503): healthy, degraded, missing_account, unsupported,
    // unhealthy, unknown, disabled.
    function test_parts_are_counted_and_their_trouble_said() {
        function part(id, enabled, health) { return { id: id, name: id, moduleType: "cloudstream", enabled: enabled, healthState: health, requiresAccount: false, unsupportedReason: null, lastError: null } }
        var store = loadedStore([streams({ sourceModules: [part("a", true, "healthy"), part("b", true, "healthy"), part("c", false, "disabled")] })])
        compare(row(store, 0).parts, "All 2 parts working")  // a part that is off is left out
        store = loadedStore([streams({ sourceModules: [part("a", true, "healthy")] })])
        compare(row(store, 0).parts, "1 part, working")
        store = loadedStore([streams({ sourceModules: [part("a", true, "healthy"), part("b", true, "missing_account"), part("c", true, "missing_account")] })])
        compare(row(store, 0).parts, "1 of 3 parts working; the others: needs an account")
        store = loadedStore([streams({ sourceModules: [part("a", true, "unsupported"), part("b", true, "degraded"), part("c", true, "unhealthy"), part("d", true, "unknown")] })])
        compare(row(store, 0).parts, "0 of 4 parts working")  // mixed trouble: only the count
        compare(store.partState({ healthState: "unsupported" }), "Not supported")
        compare(store.partState({ healthState: "degraded" }), "Having trouble")
        compare(store.partState({ healthState: "unhealthy" }), "Not working")
        compare(store.partState({ healthState: "unknown" }), "Not checked yet")
        compare(store.partState({ healthState: "disabled" }), "Off")
        compare(store.partState({ healthState: "missing_account" }), "Needs an account")
        compare(store.partState({ healthState: "something_new" }), "Not known")
        store = loadedStore([streams({ sourceModules: [part("a", false, "missing_account")] })])
        compare(row(store, 0).parts, "")                     // only parts that are off: nothing to count
    }

    function test_the_groups_line_follows_the_facts() {
        var store = makeStore()
        compare(store.summaryWords, "")                      // nothing known yet: the page's own words
        store.load()
        apiClient.sourcesAre([])
        compare(store.summaryWords, "No sources yet")
        compare(store.status.word, "")
        verify(store.isEmpty)
        store.load()
        apiClient.sourcesAre([torrentio(), streams(), torrentio({ providerId: "p3", instanceName: "Third" })])
        compare(store.summaryWords, "3 sources working")
        compare(store.workingCount, 3)
        store.load()
        apiClient.sourcesAre([torrentio(), streams({ lastError: "Missing required secrets: x." })])
        compare(store.summaryWords, "1 source working")
        compare(JSON.stringify(store.status), JSON.stringify({ word: "Needs you", tone: "attention" }))
        compare(store.problemCount, 1)
        store.load()
        apiClient.sourcesAre([torrentio({ healthState: "unhealthy", lastError: "Provider health is unhealthy." })])
        compare(store.summaryWords, "No sources working")
        compare(store.status.word, "Needs you")
        store.load()
        apiClient.sourcesAre([torrentio({ healthState: "unknown" })])
        compare(store.summaryWords, "No sources working")
        compare(store.status.word, "")                       // not checked yet is not the person's to fix
        store.load()
        apiClient.sourcesAre([torrentio({ enabled: false, instanceEnabled: false, lastError: "Instance disabled." })])
        compare(store.summaryWords, "Your source is off")
        compare(JSON.stringify(store.status), JSON.stringify({ word: "Off", tone: "quiet" }))
        store.load()
        apiClient.sourcesAre([torrentio({ enabled: false }), streams({ enabled: false })])
        compare(store.summaryWords, "All sources are off")
        compare(store.switchedOnCount, 0)
    }

    function test_sources_are_listed_by_name_and_kept_in_place() {
        var store = loadedStore([torrentio(), streams()])
        compare(row(store, 0).name, "CloudStream")
        compare(row(store, 1).name, "Torrentio")
        var spy = createTemporaryQmlObject("import QtQuick; import QtTest; SignalSpy { signalName: \"modelReset\" }", testCase)
        spy.target = store.sources
        apiClient.mediaManagerPreferences = { sourceSuiteProviders: [streams(), torrentio({ enabled: false, instanceEnabled: false, lastError: "Instance disabled." })] }
        compare(spy.count, 0)                                // changed in place, not rebuilt
        compare(row(store, 1).name, "Torrentio")             // the server puts sources that are on first; the list does not jump
        verify(!row(store, 1).isOn)
    }

    function test_switching_sends_only_that_and_the_answer_brings_the_truth() {
        var store = loadedStore([torrentio()])
        var ask = createTemporaryObject(askComponent, host, { failWords: store.switchOffFailWords })
        verify(ask.run(function() { store.setSourceOn(row(store, 0).instanceId, false) }))
        compare(apiClient.sent("setExtensionInstanceEnabled"), 1)
        compare(JSON.stringify(apiClient.last("setExtensionInstanceEnabled").args), JSON.stringify(["d98c6e9c-0fd3-54d7-80d2-1d1719911a70", false]))
        compare(apiClient.ticketOf("setExtensionInstanceEnabled"), ask.ticket)   // the row's ticket, not the store's
        compare(apiClient.calls.length, 2)                   // the first load and the switch, nothing else
        compare(store.loadTicket, 0)
        verify(row(store, 0).isOn)                             // nothing pretends before the server says
        // The client asks for the sources again under the same ticket; then the ticket is done.
        apiClient.sourcesAre([torrentio({ enabled: false, instanceEnabled: false, lastError: "Instance disabled." })])
        verify(ask.done)
        verify(!row(store, 0).isOn)
        compare(store.summaryWords, "Your source is off")
        verify(ask.run(function() { store.setSourceOn(row(store, 0).instanceId, true) }))
        compare(JSON.stringify(apiClient.last("setExtensionInstanceEnabled").args), JSON.stringify(["d98c6e9c-0fd3-54d7-80d2-1d1719911a70", true]))
        compare(apiClient.outsideTickets, 0)
    }

    function test_a_refused_switch_changes_nothing_and_gets_plain_words() {
        var store = loadedStore([torrentio({ enabled: false, instanceEnabled: false, lastError: "Instance disabled." })])
        var ask = createTemporaryObject(askComponent, host, { failWords: store.switchOnFailWords })
        var results = []
        ask.finished.connect(function(ok, result) { results.push(result) })
        ask.run(function() { store.setSourceOn(row(store, 0).instanceId, true) })
        apiClient.answer("missing required secrets: instance:d98c6e9c-0fd3-54d7-80d2-1d1719911a70:api_key")
        verify(!row(store, 0).isOn)
        compare(results.length, 1)
        compare(store.plainRefusal(results[0]), "It needs an account or a key first. Add it in Manage add-ons.")
        compare(store.plainRefusal({ failures: [{ message: "instance not found" }] }), "This source is no longer there.")
        compare(store.plainRefusal({ failures: [{ message: "database is locked" }] }), "")   // the Ask's own words stand
        compare(store.plainRefusal({ failures: [] }), "")
        compare(store.plainRefusal(undefined), "")
    }

    function test_a_failed_first_load_says_so_and_a_failed_refresh_changes_nothing() {
        var store = makeStore()
        store.load()
        apiClient.answer("The server did not answer")
        verify(store.failed)
        verify(!store.loaded); verify(!store.loading)
        compare(store.failure, "The server did not answer")
        compare(store.count, 0)
        compare(store.summaryWords, "")                      // no made-up count
        store.load()
        verify(store.loading)
        apiClient.sourcesAre([torrentio()])
        verify(store.loaded); verify(!store.failed)
        compare(store.failure, "")
        // a later refresh that fails takes nothing away
        store.load()
        verify(!store.loading)                               // still showing what it has
        apiClient.answer("Gone again")
        verify(store.loaded); verify(!store.failed)
        compare(store.failure, "")
        compare(store.count, 1)
        compare(store.summaryWords, "1 source working")
        // a load dropped by signing out is no failure either
        var fresh = makeStore()
        fresh.load()
        apiClient.requestFinished(apiClient.ticketOf("fetchManagerPreferences"), false, { cancelled: true, failures: [] })
        verify(!fresh.failed)
    }

    function test_the_last_look_in_words() {
        var store = makeStore()
        compare(store.lastLookWords, "")
        store.loadLastLook()
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
        compare(apiClient.sent("refreshExtensionsCatalog"), 0)   // asking when it looked does not look
        verify(store.lookLoading)
        // catalog.json: the lists were reached; an older failure of a mirror is kept, but is past
        apiClient.catalogueSays("2026-11-20T17:55:00Z", "2026-11-20T17:55:00Z",
                                "https://mirror.example.test/elixir/index.json - fetching registry index (2026-11-18T03:15:00Z)")
        verify(store.lookLoaded)
        compare(store.lastLookWords, "Last looked 5 minutes ago")
        verify(!store.lastLookFailed)
        compare(store.lastLookProblem, ""); compare(store.lastLookDetail, "")
        verify(store.hasLists)
        // catalog.registry-failed.json: the last try failed, an earlier one worked
        apiClient.extensionsLastRefreshedAt = "2026-11-20T17:59:30Z"
        apiClient.extensionsLastRefreshError = "https://mirror.example.test/elixir/index.json - fetching registry index (2026-11-20T17:59:30Z)"
        apiClient.extensionsLastRefreshSuccessAt = "2026-11-20T15:00:00Z"
        compare(store.lastLookWords, "Last looked 3 hours ago")
        verify(store.lastLookFailed)
        compare(store.lastLookProblem, "The last look just now could not reach the add-on list.")
        compare(store.lastLookDetail, "https://mirror.example.test/elixir/index.json - fetching registry index (2026-11-20T17:59:30Z)")
        // never reached a list at all
        apiClient.extensionsLastRefreshSuccessAt = ""
        compare(store.lastLookWords, "Never looked")
        verify(store.lastLookFailed)
        // catalog.empty.json: no lists are set up, so the server never looks
        apiClient.extensionsLastRefreshedAt = ""
        apiClient.extensionsLastRefreshError = ""
        compare(store.lastLookWords, "This server has no add-on lists to look in.")
        verify(!store.hasLists)
        verify(!store.lastLookFailed)
    }

    function test_the_time_words() {
        var store = makeStore()
        compare(store.agoWords("2026-11-20T17:59:31Z"), "just now")
        compare(store.agoWords("2026-11-20T17:59:00Z"), "1 minute ago")
        compare(store.agoWords("2026-11-20T17:01:00Z"), "59 minutes ago")
        compare(store.agoWords("2026-11-20T17:00:00Z"), "1 hour ago")
        compare(store.agoWords("2026-11-19T18:00:00Z"), "yesterday")
        compare(store.agoWords("2026-11-15T18:00:00Z"), "5 days ago")
        compare(store.agoWords("2026-11-21T18:00:00Z"), "just now")   // a server clock ahead of ours
        verify(store.agoWords("2026-09-01T12:00:00Z").indexOf("on 1 September 2026") === 0)
        compare(store.agoWords("not a time"), "")
    }

    function test_the_time_words_are_fresh_when_the_group_comes_back_into_sight() {
        var store = makeStore()
        var at = testCase.now
        store.clock = function() { return at }
        store.loadLastLook()
        apiClient.catalogueSays("2026-11-20T17:55:00Z", "2026-11-20T17:55:00Z", "")
        compare(store.lastLookWords, "Last looked 5 minutes ago")
        at = testCase.now + 60 * 60 * 1000
        compare(store.lastLookWords, "Last looked 5 minutes ago")   // no timer runs meanwhile
        store.active = true
        compare(store.lastLookWords, "Last looked 1 hour ago")
    }

    function test_looking_for_new_add_ons_is_one_request_in_the_rows_ticket() {
        var store = makeStore()
        store.loadLastLook()
        apiClient.catalogueSays("2026-11-20T15:00:00Z", "2026-11-20T15:00:00Z", "")
        var ask = createTemporaryObject(askComponent, host, { failWords: store.lookFailWords, patience: store.lookPatience, stillGoing: store.lookStillGoing })
        verify(ask.run(function() { store.lookForAddOns() }))
        verify(!ask.run(function() { store.lookForAddOns() }))   // busy: a second press sends nothing
        compare(apiClient.sent("refreshExtensionsCatalog"), 1)
        compare(JSON.stringify(apiClient.last("refreshExtensionsCatalog").args), JSON.stringify([]))
        compare(apiClient.ticketOf("refreshExtensionsCatalog"), ask.ticket)
        compare(store.lookTicket, 0)
        apiClient.catalogueSays("2026-11-20T18:00:00Z", "2026-11-20T18:00:00Z", "")
        verify(ask.done)
        compare(store.lastLookWords, "Last looked just now")
        // a look that reached no list is still a good answer: the store says what happened
        ask.run(function() { store.lookForAddOns() })
        apiClient.extensionsLastRefreshedAt = "2026-11-20T18:00:30Z"
        apiClient.extensionsLastRefreshError = "https://registry.example.test/index.json - timed out (2026-11-20T18:00:30Z)"
        apiClient.answer()
        verify(ask.done)
        verify(store.lastLookFailed)
        compare(store.lastLookProblem, "The last look just now could not reach the add-on list.")
        // and one the server refused says so through the row's Ask
        ask.run(function() { store.lookForAddOns() })
        apiClient.answer("cache file unreadable")
        compare(ask.error, "Could not look for new add-ons. The server said: \u201Ccache file unreadable\u201D.")
        compare(apiClient.outsideTickets, 0)
    }

    function test_a_look_pressed_before_the_times_were_asked_for_still_shows_them() {
        var store = makeStore()
        var ask = createTemporaryObject(askComponent, host)
        ask.run(function() { store.lookForAddOns() })
        apiClient.catalogueSays("2026-11-20T17:58:00Z", "2026-11-20T17:58:00Z", "")
        verify(store.lookLoaded)
        compare(store.lastLookWords, "Last looked 2 minutes ago")
    }

    // When the server refuses to say when Elixir last looked, the line says the refusal: the
    // person is not the one who runs the server, or the server needs setting up. Any other
    // failure keeps its "Could not" line.
    function test_a_refused_ask_for_the_last_look_says_the_refusal_data() {
        return [
            { tag: "not the one who runs it", said: "Only the person who runs this server can do that.",
              line: "Only the person who runs this server can do that.", refused: true },
            { tag: "needs setting up", said: "This server needs setting up on its own computer before this can be changed. Ask the person who runs it.",
              line: "This server needs setting up on its own computer before this can be changed. Ask the person who runs it.", refused: true },
            { tag: "any other failure", said: "No answer", line: "Could not find out when Elixir last looked.", refused: false }
        ]
    }
    function test_a_refused_ask_for_the_last_look_says_the_refusal(data) {
        var store = makeStore()
        compare(store.lookFailedLine, "")
        store.loadLastLook()
        apiClient.answer(data.said)
        verify(store.lookFailed)
        compare(store.lookFailedLine, data.line)
        compare(store.lookRefused, data.refused)
        store.loadLastLook()
        apiClient.catalogueSays("2026-11-20T17:55:00Z", "2026-11-20T17:55:00Z", "")
        compare(store.lookFailedLine, "")
        verify(!store.lookRefused)
    }

    function test_a_failed_first_look_load_against_a_failed_refresh() {
        var store = makeStore()
        store.loadLastLook()
        apiClient.answer("No answer")
        verify(store.lookFailed); verify(!store.lookLoaded)
        compare(store.lookFailure, "No answer")
        compare(store.lastLookWords, "")
        store.loadLastLook()
        apiClient.catalogueSays("2026-11-20T17:55:00Z", "2026-11-20T17:55:00Z", "")
        verify(!store.lookFailed)
        store.loadLastLook()
        apiClient.answer("No answer again")
        verify(!store.lookFailed)
        compare(store.lookFailure, "")
        compare(store.lastLookWords, "Last looked 5 minutes ago")
    }

    // On the page the record and the list of add-ons are asked for through the find store: one
    // request of each, whoever asks.
    function test_with_the_find_store_it_asks_through_it() {
        var find = createTemporaryObject(findComponent, host)
        var store = createTemporaryObject(storeComponent, host, { find: find, clock: function() { return testCase.now } })
        store.load()
        find.load()
        store.load()
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        compare(apiClient.ticketOf("fetchManagerPreferences"), find.loadTicket)
        compare(store.loadTicket, 0)
        verify(store.loading)
        store.loadLastLook()
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)   // the find store's own, shared
        compare(store.lookTicket, find.catalogTicket)
        compare(apiClient.outsideTickets, 0)
        apiClient.extensionsLastRefreshedAt = "2026-11-20T17:55:00Z"
        apiClient.extensionsLastRefreshSuccessAt = "2026-11-20T17:55:00Z"
        apiClient.answer(undefined, find.catalogTicket)
        verify(store.lookLoaded)
        compare(store.lookTicket, 0)
        compare(store.lastLookWords, "Last looked 5 minutes ago")
        // a failed first record is the store's failed first load
        apiClient.answer("Connection refused", find.loadTicket)
        verify(store.failed)
        compare(store.failure, "Connection refused")
        verify(!store.loaded)
        store.load()
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        apiClient.mediaManagerPreferences = { preferences: {}, sourceSuiteProviders: [torrentio()] }
        apiClient.answer(undefined, find.loadTicket)
        verify(store.loaded)
        verify(!store.failed)
        compare(store.count, 1)
        compare(store.summaryWords, "1 source working")
        // no list of add-ons is asked for while a look is out
        find.lookBusy = true
        store.loadLastLook()
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
        compare(store.lookTicket, 0)
        find.lookBusy = false
        store.loadLastLook()
        compare(apiClient.sent("fetchExtensionsCatalog"), 2)
    }

    function test_the_groups_line_says_nothing_before_this_visits_own_answer() {
        // the client still holds sources from before (another server, or before a sign-out)
        apiClient.mediaManagerPreferences = { preferences: {}, sourceSuiteProviders: [torrentio({ lastError: "Missing required secrets: x." })] }
        var store = makeStore()
        compare(store.summaryWords, "")
        compare(JSON.stringify(store.status), JSON.stringify({ word: "", tone: "good" }))
        store.load()
        apiClient.answer("Connection refused")
        verify(store.failed)
        compare(store.summaryWords, "")
        compare(store.status.word, "")
        store.load()
        apiClient.sourcesAre([torrentio()])
        compare(store.summaryWords, "1 source working")
    }

    // A switch's answer is followed by a fresh copy of the record, fetched by the client itself.
    // So a switch and a save of the record take turns.
    function test_a_switch_and_a_save_of_the_record_take_turns() {
        var find = createTemporaryObject(findComponent, host)
        var store = createTemporaryObject(storeComponent, host, { find: find, clock: function() { return testCase.now } })
        store.load()
        apiClient.mediaManagerPreferences = { preferences: {}, sourceSuiteProviders: [torrentio()] }
        apiClient.answer(undefined, find.loadTicket)
        verify(find.loaded)
        var ask = createTemporaryObject(askComponent, host, { failWords: store.switchOffFailWords })
        verify(ask.run(function() { store.setSourceOn(row(store, 0).instanceId, false, ask.ticket) }))
        compare(find.switching, 1)
        verify(find.recordBusy)                              // no save of the record meanwhile
        verify(!find.setRoute("movie", "manager:x"))
        compare(apiClient.sent("updateManagerPreferences"), 0)
        find.load()                                          // a load that goes out during the switch
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        apiClient.sourcesAre([torrentio({ enabled: false, instanceEnabled: false })])   // the switch's ticket, with its own fresh copy
        verify(ask.done)
        compare(find.switching, 0)
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        apiClient.answer(undefined, find.loadTicket)         // that load may be older than the switch
        compare(apiClient.sent("fetchManagerPreferences"), 3) // so the record is asked for again
        apiClient.answer(undefined, find.loadTicket)
        verify(!find.recordBusy)
        // while a save of the record is out, no switch is sent
        verify(find.setRoute("movie", "manager:x"))
        verify(store.switchHeld)
        verify(!store.setSourceOn(row(store, 0).instanceId, true, 0))
        compare(apiClient.sent("setExtensionInstanceEnabled"), 1)
        apiClient.answer(undefined, apiClient.ticketOf("updateManagerPreferences"))
        verify(!store.switchHeld)
        // a switch that fails still lets the record's saves go again
        verify(ask.run(function() { store.setSourceOn(row(store, 0).instanceId, true, ask.ticket) }))
        compare(find.switching, 1)
        apiClient.answer("database is locked", ask.ticket)
        compare(find.switching, 0)
        verify(!find.recordBusy)
    }

    // ---- requests that never answer ----

    function test_a_load_and_a_look_that_never_answer_are_let_go() {
        var store = makeStore()
        store.loadLimit = 50
        store.load()
        var lost = store.loadTicket
        tryCompare(store, "loadTicket", 0)
        verify(store.failed)
        verify(!store.loading)
        compare(store.failure, "The request timed out.")
        store.load()                                          // "Try again" asks again
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        apiClient.mediaManagerPreferences = { preferences: {}, sourceSuiteProviders: [torrentio()] }
        apiClient.answer(undefined, lost)                     // the first answer comes after all
        verify(store.loaded)
        verify(!store.failed)
        compare(store.summaryWords, "1 source working")
        // the times of the last look: a first ask that never answers says so and can go again
        store.loadLastLook()
        tryCompare(store, "lookTicket", 0)
        verify(store.lookFailed)
        compare(store.lookFailure, "The request timed out.")
        store.loadLastLook()
        compare(apiClient.sent("fetchExtensionsCatalog"), 2)
        apiClient.extensionsLastRefreshedAt = "2026-11-20T17:55:00Z"
        apiClient.extensionsLastRefreshSuccessAt = "2026-11-20T17:55:00Z"
        apiClient.answer(undefined, store.lookTicket)
        verify(!store.lookFailed)
        compare(store.lookTicket, 0)
        // a later one that never answers changes nothing shown
        store.loadLastLook()
        tryCompare(store, "lookTicket", 0)
        verify(!store.lookFailed)
        compare(store.lastLookWords, "Last looked 5 minutes ago")
    }

    function test_with_the_find_store_a_list_of_add_ons_that_never_answers_lets_the_look_go() {
        var find = createTemporaryObject(findComponent, host, { loadLimit: 50 })
        var store = createTemporaryObject(storeComponent, host, { find: find, clock: function() { return testCase.now } })
        store.loadLastLook()
        verify(store.lookTicket !== 0)
        compare(store.lookTicket, find.catalogTicket)
        tryCompare(store, "lookTicket", 0)
        compare(find.catalogTicket, 0)
        verify(store.lookFailed)
        verify(!store.lookLoaded)
        compare(store.lookFailure, "The request timed out.")
        store.loadLastLook()                                  // asked for again
        compare(apiClient.sent("fetchExtensionsCatalog"), 2)
    }

    // A look with no add-on lists changes none of the times the client holds; its answer still
    // counts.
    function test_a_looks_own_answer_counts_even_when_no_time_changed() {
        var store = makeStore()
        store.loadLastLook()
        apiClient.answer("Connection refused")
        verify(store.lookFailed)
        verify(store.hasLists)                                // not known yet
        store.lookAnswered()
        verify(store.lookLoaded)
        verify(!store.lookFailed)
        verify(!store.hasLists)
        compare(store.lastLookWords, "This server has no add-on lists to look in.")
    }

    // The switch's Ask gives up; the row tells the store, and the switch is counted down once.
    function test_a_switch_that_never_answers_is_counted_down_and_the_record_asked_for_again() {
        var find = createTemporaryObject(findComponent, host)
        var store = createTemporaryObject(storeComponent, host, { find: find, clock: function() { return testCase.now } })
        store.load()
        apiClient.mediaManagerPreferences = { preferences: {}, sourceSuiteProviders: [torrentio()] }
        apiClient.answer(undefined, find.loadTicket)
        verify(find.loaded)
        var ask = createTemporaryObject(askComponent, host, { limit: 50 })
        var sentUnder = 0
        ask.finished.connect(function(ok, result) { store.switchFinished(sentUnder, result.gaveUp === true) })
        verify(ask.run(function() { store.setSourceOn(row(store, 0).instanceId, false, ask.ticket) }))
        sentUnder = ask.ticket
        compare(find.switching, 1)
        tryCompare(ask, "busy", false)
        compare(find.switching, 0)
        verify(find.behind)                                   // the switch's own copy may still come
        verify(find.recordBusy)
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        apiClient.answer(undefined, find.loadTicket)
        verify(!find.recordBusy)
        verify(find.setRoute("movie", "manager:x"))          // a save of the record goes again
        apiClient.answer(undefined, apiClient.ticketOf("updateManagerPreferences"))
        // the switch answers at last, with its copy, after a save: counted once, the record held,
        // and nothing asked by the late answer itself
        apiClient.mediaManagerPreferences = { preferences: {}, sourceSuiteProviders: [torrentio({ enabled: false })] }
        apiClient.answer(undefined, sentUnder)
        compare(find.switching, 0)
        verify(find.behind)
        verify(find.checkFailed)                              // changes are on hold, with "Try again"
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        find.refresh()
        compare(apiClient.sent("fetchManagerPreferences"), 3)
        apiClient.answer(undefined, find.loadTicket)
        verify(!find.recordBusy)
        verify(!store.switchFinished(sentUnder, true))        // never counted twice
        compare(find.switching, 0)
    }
}
