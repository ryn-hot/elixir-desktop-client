import QtQuick
import QtTest
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The store behind This server and the two sign-in lines of People, alone, on stand-ins for the
// client, the session, the online account and server discovery. What it asks for and when,
// every word it can say, that each change goes where it should and nowhere else, and that
// whether the server answers comes from what the app last heard.
TestCase {
    id: testCase
    name: "GlasshouseSettingsServerStore"
    when: windowShown

    Support.TicketClient {
        id: apiClient
        signal requestFailedDetailed(string endpoint, var error)
        // As the real client: with a sign-in, log-out is a request to the server; with the sign-in
        // already forgotten it sends nothing and drops every request that is under way, a renewal
        // of the sign-in among them.
        property int dropped: 0
        function logout() {
            if (authToken !== "") {
                note("logout", [])
                return
            }
            dropped += 1
            refreshInFlight = false
        }
        // Signing out the new way: forgotten at once, everything under way dropped, the server
        // told in the background.
        signal serverToldOfSignOut(bool told, string problem)
        function signOutTellingServer(timeoutMs) {
            if (authToken === "") {
                logout()
                return
            }
            note("signOutTellingServer", [timeoutMs])
            dropped += 1
            refreshInFlight = false
            authToken = ""
        }
    }
    QtObject {
        id: sessionManager
        property string baseUrl: "http://192.168.1.20:44301"
        property string networkType: "auto"
        property string registryUrl: "https://control.example.test"
        property string controlPlaneEmail: ""
        property int onlineCleared: 0
        property int authCleared: 0
        // as the app does: the online account's sign-in goes with it
        function clearControlPlaneAuth() { onlineCleared += 1; controlPlaneClient.authToken = "" }
        // as the app does: this computer forgets the sign-in to the server, and nothing is sent
        function clearAuth() { authCleared += 1; apiClient.authToken = "" }
    }
    QtObject {
        id: controlPlaneClient
        property string authToken: ""
    }
    ListModel { id: homeModel }
    ListModel { id: accountModel }
    QtObject {
        id: serverDiscovery
        property var mdnsModel: homeModel
        property var registryModel: accountModel
        property bool browsing: false
        property string statusMessage: ""
        property string registryBaseUrl: "https://control.example.test"
        property var calls: []
        function noteCall(name) { var all = calls.slice(); all.push(name); calls = all }
        function refreshMdns() { noteCall("refreshMdns") }
        function refreshRegistry() { noteCall("refreshRegistry") }
        function probeAll() { noteCall("probeAll") }
        function count(name) { return calls.filter(function(one) { return one === name }).length }
    }

    Component { id: storeComponent; Settings.ServerStore {} }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        sessionManager.baseUrl = "http://192.168.1.20:44301"
        sessionManager.networkType = "auto"
        sessionManager.registryUrl = "https://control.example.test"
        sessionManager.controlPlaneEmail = ""
        sessionManager.onlineCleared = 0
        sessionManager.authCleared = 0
        controlPlaneClient.authToken = ""
        homeModel.clear()
        accountModel.clear()
        serverDiscovery.browsing = false
        serverDiscovery.statusMessage = ""
        serverDiscovery.registryBaseUrl = "https://control.example.test"
        serverDiscovery.calls = []
    }
    function makeStore() {
        var store = createTemporaryObject(storeComponent, testCase)
        verify(store !== null)
        return store
    }
    // A server as serverDiscovery lists it. `detail` is "" until it has been checked.
    function server(model, name, endpoint, network, reachable, detail, wan) {
        model.append({ key: "k:" + name, name: name, selectedEndpoint: endpoint, selectedNetwork: network,
                       selectedReachable: reachable, selectedDetail: detail, wanEndpoint: wan || "" })
        return model.get(model.count - 1)
    }

    // ---- what it asks for, and when ----

    function test_it_asks_for_nothing_until_told() {
        var store = makeStore()
        wait(20)
        compare(serverDiscovery.calls.length, 0)
        compare(apiClient.calls.length, 0)
        verify(!store.looked)
    }

    function test_nothing_is_asked_while_signed_out() {
        controlPlaneClient.authToken = "online"
        apiClient.authToken = ""
        var store = makeStore()
        store.load()
        store.lookAgain()
        store.check()
        compare(serverDiscovery.calls.length, 0)
        compare(apiClient.calls.length, 0)
    }

    function test_opening_the_group_looks_at_home_and_on_the_online_account() {
        controlPlaneClient.authToken = "online"
        var store = makeStore()
        store.load()
        compare(JSON.stringify(serverDiscovery.calls), JSON.stringify(["refreshMdns", "refreshRegistry"]))
        compare(apiClient.calls.length, 0)                   // nothing goes to this app's server
        verify(store.looked)
        verify(store.homeLooking)
        verify(store.accountAsking)
        compare(store.homeEmptyWords, "Looking for servers at home…")
        compare(store.accountEmptyWords, "Getting the servers on your online account…")
    }

    function test_the_online_account_is_not_asked_while_signed_out_of_it() {
        var store = makeStore()
        store.load()
        compare(JSON.stringify(serverDiscovery.calls), JSON.stringify(["refreshMdns"]))
        verify(!store.accountAsking)
        compare(store.accountEmptyWords, "You are not signed in to your online account.")
        // and it says only that, even with servers left over from before the sign-out
        server(accountModel, "Cabin", "203.0.113.4:44301", "wan", true, "OK")
        compare(store.accountEmptyWords, "You are not signed in to your online account.")
        verify(!store.accountShowsServers)
    }

    function test_looking_again_while_looking_at_home_goes_on_only_checks_and_keeps_the_list() {
        controlPlaneClient.authToken = "online"
        var store = makeStore()
        store.load()
        serverDiscovery.browsing = true
        serverDiscovery.statusMessage = "mDNS browsing started."
        server(homeModel, "Den", "192.168.1.30:44301", "lan", true, "OK")
        serverDiscovery.statusMessage = "Found 0 registry server(s)."
        verify(!store.accountAsking)
        serverDiscovery.calls = []
        store.lookAgain()
        // the home list is not emptied and looked for again: its servers are checked
        compare(JSON.stringify(serverDiscovery.calls), JSON.stringify(["probeAll", "refreshRegistry"]))
        compare(homeModel.count, 1)
        compare(store.homeEmptyWords, "")
    }

    function test_one_ask_of_a_kind_at_a_time() {
        controlPlaneClient.authToken = "online"
        var store = makeStore()
        store.load()
        store.load()
        compare(serverDiscovery.count("refreshRegistry"), 1)  // the first is still on its way
        serverDiscovery.statusMessage = "Found 1 registry server(s)."
        store.load()
        compare(serverDiscovery.count("refreshRegistry"), 2)
        // checks: at most one in each quiet time (two seconds in the app)
        compare(store.quietFor, 2000)
        store.quietFor = 100
        serverDiscovery.browsing = true
        serverDiscovery.calls = []
        store.check()
        store.check()
        store.lookAgain()
        compare(serverDiscovery.count("probeAll"), 1)
        wait(150)
        store.check()
        compare(serverDiscovery.count("probeAll"), 2)
    }

    function test_the_servers_are_checked_by_themselves_only_while_in_sight() {
        var store = makeStore()
        var timer = findChild(store, "checkTimer")
        verify(timer !== null)
        server(homeModel, "Den", "192.168.1.30:44301", "lan", false, "")
        store.load()
        verify(!timer.running)                               // not in sight
        store.active = true
        verify(timer.running)
        compare(timer.interval, 30000)
        apiClient.authToken = ""
        verify(!timer.running)                               // signed out
        apiClient.authToken = "token"
        homeModel.clear()
        verify(!timer.running)                               // nothing to check
        server(homeModel, "Den", "192.168.1.30:44301", "lan", false, "")
        verify(timer.running)
        store.active = false
        verify(!timer.running)
    }

    function test_a_home_list_that_finds_nothing_says_so_after_a_while() {
        var store = makeStore()
        compare(store.lookingFor, 4000)
        store.lookingFor = 50
        store.load()
        compare(store.homeEmptyWords, "Looking for servers at home…")
        tryCompare(store, "homeEmptyWords", "No servers found at home.")
        verify(!store.homeLooking)
    }

    function test_an_online_account_list_that_never_comes_says_so_after_a_while() {
        controlPlaneClient.authToken = "online"
        var store = makeStore()
        compare(store.accountFor, 15000)
        store.accountFor = 50
        store.load()
        verify(store.accountAsking)
        tryCompare(store, "accountEmptyWords", "Could not get the servers on your online account.")
        verify(!store.accountAsking)
    }

    // Neither list waits for ever: after the wait is given up "Look again" can be pressed and
    // asks again, and an answer that still comes is taken as news.
    function test_look_again_comes_back_when_neither_list_ever_answers() {
        controlPlaneClient.authToken = "online"
        var store = makeStore()
        store.lookingFor = 50
        store.accountFor = 80
        store.load()
        verify(store.homeLooking)
        verify(store.accountAsking)
        tryVerify(function() { return !store.homeLooking && !store.accountAsking }, 2000)
        compare(store.homeEmptyWords, "No servers found at home.")
        serverDiscovery.calls = []
        store.lookAgain()
        compare(JSON.stringify(serverDiscovery.calls), JSON.stringify(["refreshMdns", "refreshRegistry"]))
        tryVerify(function() { return !store.homeLooking && !store.accountAsking }, 2000)
        // the first answer, late: the list it brings is shown
        server(accountModel, "Living Room Server", "192.0.2.10:44301", "lan", false, "")
        serverDiscovery.statusMessage = "Found 1 registry server(s)."
        compare(store.accountEmptyWords, "")
        verify(store.accountShowsServers)
        // a later look that never answers keeps the list on show
        store.lookAgain()
        tryVerify(function() { return !store.accountAsking }, 2000)
        verify(store.accountShowsServers)
        compare(store.accountEmptyWords, "")
    }

    // ---- the words for what discovery reports ----

    function test_every_thing_discovery_says_becomes_plain_words() {
        controlPlaneClient.authToken = "online"
        var store = makeStore()
        store.load()
        serverDiscovery.statusMessage = "mDNS browse failed: -65537"
        compare(store.homeEmptyWords, "Could not look for servers at home.")
        serverDiscovery.statusMessage = "mDNS browsing started."
        compare(store.homeProblem, "")
        serverDiscovery.statusMessage = "mDNS browse socket unavailable."
        compare(store.homeEmptyWords, "Could not look for servers at home.")
        serverDiscovery.statusMessage = "mDNS resolve error: -65540"   // one server: the list says nothing of it
        compare(store.homeEmptyWords, "Could not look for servers at home.")

        serverDiscovery.statusMessage = "Registry fetch failed: {\"code\":\"unauthorized\",\"message\":\"invalid or expired token\"}"
        verify(!store.accountAsking)
        compare(store.accountEmptyWords, "Your sign-in to the online account has run out. Sign in to it again on the sign-in page, under More options.")
        store.lookAgain()
        compare(store.accountEmptyWords, "Getting the servers on your online account…")   // the old problem goes while it asks
        serverDiscovery.statusMessage = "Registry fetch failed: Connection refused"
        compare(store.accountEmptyWords, "Could not get the servers on your online account.")
        store.lookAgain()
        serverDiscovery.statusMessage = "Registry JSON error: illegal value"
        compare(store.accountEmptyWords, "The online account sent an answer this app could not read.")
        store.lookAgain()
        serverDiscovery.statusMessage = "Registry response was not a list."
        compare(store.accountEmptyWords, "The online account sent an answer this app could not read.")
        store.lookAgain()
        serverDiscovery.statusMessage = "Found 0 registry server(s)."
        compare(store.accountEmptyWords, "No servers are saved to your online account.")
        server(accountModel, "Living Room Server", "192.0.2.10:44301", "lan", false, "")
        compare(store.accountEmptyWords, "")
        verify(store.accountShowsServers)
    }

    function test_a_computer_that_cannot_look_at_home_says_so_even_the_second_time() {
        serverDiscovery.statusMessage = "mDNS discovery requires a Bonjour/Avahi DNS-SD runtime."   // said before, and not again
        var store = makeStore()
        store.load()
        compare(store.homeEmptyWords, "This computer cannot look for servers at home.")
        verify(!store.homeLooking)
    }

    function test_an_online_account_with_no_address_is_not_asked() {
        controlPlaneClient.authToken = "online"
        serverDiscovery.registryBaseUrl = ""
        var store = makeStore()
        store.load()
        compare(serverDiscovery.count("refreshRegistry"), 0)
        compare(store.accountEmptyWords, "The online account's address is not set. It is in Advanced.")
    }

    function test_an_old_message_about_the_online_account_is_not_taken_for_a_new_answer() {
        controlPlaneClient.authToken = "online"
        serverDiscovery.statusMessage = "Found 2 registry server(s)."
        var store = makeStore()
        store.load()
        verify(store.accountAsking)                          // still waiting for this answer
    }

    // ---- one server in a list, as words ----

    function test_each_server_says_whether_it_answers() {
        var store = makeStore()
        var checking = server(homeModel, "Den", "192.168.1.30:44301", "lan", false, "")
        var answers = server(homeModel, "Office", "192.168.1.31:44301", "lan", true, "OK")
        var silent = server(homeModel, "Attic", "192.168.1.32:44301", "lan", false, "Timeout")
        var refused = server(homeModel, "Garage", "198.51.100.7:44301", "wan", false, "HTTP 502")
        var nowhere = server(homeModel, "", "", "", false, "")
        compare(JSON.stringify(store.answerOf(checking)), JSON.stringify({ words: "Checking…", tone: "busy" }))
        compare(JSON.stringify(store.answerOf(answers)), JSON.stringify({ words: "Answers", tone: "good" }))
        compare(JSON.stringify(store.answerOf(silent)), JSON.stringify({ words: "Not answering", tone: "bad" }))
        compare(JSON.stringify(store.answerOf(refused)), JSON.stringify({ words: "Not answering", tone: "bad" }))
        compare(JSON.stringify(store.answerOf(nowhere)), JSON.stringify({ words: "No address to reach it", tone: "quiet" }))
        compare(store.whereOf(checking), "At home")
        compare(store.whereOf(refused), "Over the internet")
        compare(store.whereOf(nowhere), "")
        compare(store.nameOf(answers), "Office")
        compare(store.nameOf(nowhere), "Elixir server")
        compare(store.addressOf(answers), "192.168.1.31")
        compare(store.addressOf(nowhere), "")
        // a check that comes in changes the words of that row
        homeModel.setProperty(0, "selectedReachable", true)
        homeModel.setProperty(0, "selectedDetail", "OK")
        compare(store.answerOf(homeModel.get(0)).words, "Answers")
    }

    function test_use_is_offered_for_another_server_and_switches_to_it() {
        sessionManager.networkType = "auto"
        var store = makeStore()
        var current = server(homeModel, "This one", "192.168.1.20:44301", "lan", true, "OK")
        var byOutside = server(accountModel, "This one too", "198.51.100.7:44301", "wan", true, "OK", "192.168.1.20:44301")
        var other = server(homeModel, "Den", "192.168.1.30:44301", "lan", true, "OK")
        var nowhere = server(homeModel, "Nowhere", "", "", false, "")
        verify(store.isCurrent(current))
        verify(store.isCurrent(byOutside))                   // the same server by another of its addresses
        verify(!store.canUse(current))
        verify(!store.canUse(byOutside))
        verify(!store.canUse(nowhere))
        verify(!store.useServer(nowhere))
        verify(store.canUse(other))
        verify(store.useServer(other))
        compare(sessionManager.baseUrl, "http://192.168.1.30:44301")
        compare(sessionManager.networkType, "auto")          // how to reach a server stays as the person set it
        compare(apiClient.calls.length, 0)
        verify(store.isCurrent(homeModel.get(1)))   // the server switched to is now the one in use
        verify(!store.isCurrent(homeModel.get(0)))
    }

    // ---- the server's address ----

    function test_a_typed_address_is_checked_in_plain_words() {
        var store = makeStore()
        var good = {
            "192.168.1.20:44301": "http://192.168.1.20:44301",
            "  http://192.168.1.20:44301/  ": "http://192.168.1.20:44301",
            "HTTPS://Media.Example.TEST:8443/web/index.html?x=1": "https://media.example.test:8443",
            "localhost": "http://localhost",
            "http://[::1]:44301": "http://[::1]:44301",
            "http://user:secret@nas.local:44301": "http://nas.local:44301"
        }
        for (var typed in good) {
            var checked = store.checkAddress(typed)
            verify(checked.ok, typed)
            compare(checked.address, good[typed], typed)
            compare(checked.problem, "")
        }
        var bad = {
            "": "Type the server's address.",
            "   ": "Type the server's address.",
            "ftp://nas.local": "Use http:// or https:// at the start.",
            "http:/nas.local": "Use http:// or https:// at the start.",
            "mailto:me": "Use http:// or https:// at the start.",
            "/media": "Use http:// or https:// at the start.",
            "http://": "After http:// comes the server's name or number.",
            "http://192.168.1.20 :44301": "An address has no spaces in it.",
            "http://nas_box!:44301": "That is not a server's name or number.",
            "http://nas.local:0": "The number after the colon must be from 1 to 65535.",
            "http://nas.local:70000": "The number after the colon must be from 1 to 65535.",
            "http://nas.local:44a": "The number after the colon must be from 1 to 65535."
        }
        for (var wrong in bad) {
            var refused = store.checkAddress(wrong)
            verify(!refused.ok, wrong)
            compare(refused.address, "")
            compare(refused.problem, bad[wrong], wrong)
        }
    }

    function test_connecting_sets_the_tidy_address_once_and_nothing_else() {
        var store = makeStore()
        compare(store.address, "http://192.168.1.20:44301")
        compare(store.addressWords, "192.168.1.20")
        verify(!store.connectTo("ftp://elsewhere"))
        compare(sessionManager.baseUrl, "http://192.168.1.20:44301")
        verify(!store.connectTo("192.168.1.20:44301"))      // the one in use: nothing changes, nobody is signed out
        compare(sessionManager.baseUrl, "http://192.168.1.20:44301")
        verify(store.connectTo(" NAS.local:8080/ "))
        compare(sessionManager.baseUrl, "http://nas.local:8080")
        compare(store.addressWords, "nas.local:8080")       // a port other than the usual one is shown
        compare(apiClient.calls.length, 0)
        compare(serverDiscovery.calls.length, 0)
    }

    // ---- whether it answers, and the group's line ----

    function test_the_groups_line_says_what_the_app_last_heard() {
        var store = makeStore()
        compare(store.summary, "192.168.1.20")               // not known yet: just the address
        // a request from any screen that worked
        var ticket = apiClient.beginRequestTicket()
        apiClient.note("fetchSomething", [])
        apiClient.endRequestTicket(ticket)
        apiClient.answer()
        compare(store.summary, "192.168.1.20 · connected")
        // no answer at all
        apiClient.requestFailedDetailed("/api/v1/media/acquisition", { endpoint: "/api/v1/media/acquisition", message: "Connection refused" })
        compare(store.summary, "192.168.1.20 · not answering")
        // a refusal is an answer
        apiClient.requestFailedDetailed("/api/v1/settings", { endpoint: "/api/v1/settings", status: 403, code: "forbidden", message: "principal lacks the required capability" })
        compare(store.summary, "192.168.1.20 · connected")
        // a proxy in front of a server that is down answers for it: that is no answer
        var proxy = [502, 503, 504]
        for (var p = 0; p < proxy.length; ++p) {
            apiClient.requestFailedDetailed("/api/v1/thing", { endpoint: "/api/v1/thing", status: proxy[p], message: "Bad Gateway" })
            compare(store.summary, "192.168.1.20 · not answering", String(proxy[p]))
            apiClient.requestFailedDetailed("/api/v1/settings", { endpoint: "/api/v1/settings", status: 403, code: "forbidden", message: "no" })
            compare(store.summary, "192.168.1.20 · connected")
        }
        // an answer the app could not read (a web page put in the way, say) says nothing either way
        apiClient.requestFailedDetailed("/api/v1/thing", { endpoint: "/api/v1/thing", code: "invalid_json", message: "Invalid JSON" })
        compare(store.summary, "192.168.1.20 · connected")
        apiClient.requestFailedDetailed("/x", { message: "Connection refused" })
        apiClient.requestFailedDetailed("/api/v1/thing", { endpoint: "/api/v1/thing", code: "invalid_json", message: "Invalid JSON" })
        compare(store.summary, "192.168.1.20 · not answering")
        apiClient.requestFailedDetailed("/api/v1/settings", { endpoint: "/api/v1/settings", status: 403, code: "forbidden", message: "no" })
        // the app's own failures with no code: nothing was sent, or the server did answer
        apiClient.requestFailedDetailed("/api/v1/play", { endpoint: "/api/v1/play", message: "No playback request is available to retry." })
        compare(store.summary, "192.168.1.20 · connected")
        apiClient.requestFailedDetailed("/api/v1/play", { endpoint: "/api/v1/play", message: "Playback response was not an object." })
        compare(store.summary, "192.168.1.20 · connected")
        // but a play request that got no answer is no answer
        apiClient.requestFailedDetailed("/api/v1/play", { endpoint: "/api/v1/play", message: "Connection refused" })
        compare(store.summary, "192.168.1.20 · not answering")
        apiClient.requestFailedDetailed("/api/v1/settings", { endpoint: "/api/v1/settings", status: 403, code: "forbidden", message: "no" })
        compare(store.summary, "192.168.1.20 · connected")
        // the app's own reasons for not sending say nothing about the server
        var own = ["base_url_missing", "auth_context_transition", "auth_queue_full", "auth_refresh_failed"]
        for (var i = 0; i < own.length; ++i) {
            apiClient.requestFailedDetailed("/api/v1/thing", { endpoint: "/api/v1/thing", code: own[i], message: "Not sent." })
            compare(store.summary, "192.168.1.20 · connected", own[i])
        }
        // the add-on store's calls are cut off by the app after a while: no answer there is not news
        apiClient.requestFailedDetailed("/api/v1/marketplace/catalog", { endpoint: "/api/v1/marketplace/catalog", message: "Operation canceled" })
        compare(store.summary, "192.168.1.20 · connected")
        // a ticket under which nothing went out says nothing either
        apiClient.requestFailedDetailed("/x", { message: "Connection refused" })
        var empty = apiClient.beginRequestTicket()
        apiClient.endRequestTicket(empty)
        wait(20)
        compare(store.summary, "192.168.1.20 · not answering")
        // another server: not known again
        sessionManager.baseUrl = "https://media.example.test"
        compare(store.summary, "media.example.test")
        compare(store.answers, "")
    }

    function test_the_groups_line_takes_discoverys_check_of_this_server() {
        var store = makeStore()
        server(homeModel, "Den", "192.168.1.30:44301", "lan", false, "Timeout")   // another server: says nothing of this one
        compare(store.answers, "")
        server(homeModel, "This one", "192.168.1.20:44301", "lan", false, "")
        compare(store.answers, "")                           // not checked yet
        homeModel.setProperty(1, "selectedDetail", "Timeout")
        compare(store.summary, "192.168.1.20 · not answering")
        homeModel.setProperty(1, "selectedReachable", true)
        homeModel.setProperty(1, "selectedDetail", "OK")
        compare(store.summary, "192.168.1.20 · connected")
        server(accountModel, "This one", "http://192.168.1.20:44301", "lan", false, "HTTP 503")
        compare(store.summary, "192.168.1.20 · not answering")
    }

    function test_an_empty_address_gives_an_empty_line() {
        sessionManager.baseUrl = ""
        var store = makeStore()
        compare(store.summary, "")
        compare(store.addressWords, "")
    }

    // ---- how to reach it ----

    function test_how_to_reach_the_server_is_saved_at_once_on_this_computer() {
        var store = makeStore()
        compare(store.reach, "auto")
        compare(JSON.stringify(store.reachOptions), JSON.stringify([
            { value: "auto", label: "Automatic (recommended)" },
            { value: "lan", label: "Only at home" },
            { value: "wan", label: "Over the internet" }
        ]))
        store.setReach("lan")
        compare(sessionManager.networkType, "lan")
        compare(store.reach, "lan")
        compare(apiClient.calls.length, 0)
        sessionManager.networkType = "overlay"               // saved some other way: kept and shown
        compare(store.reach, "overlay")
        compare(store.reachOptions.length, 4)
        compare(store.reachOptions[3].label, "Set some other way")
        compare(sessionManager.networkType, "overlay")
        sessionManager.networkType = ""
        compare(store.reach, "auto")
    }

    // ---- the online account ----

    function test_the_online_account_line() {
        // the email box of the Connect screen is not the account signed in: it is never named
        sessionManager.controlPlaneEmail = "sam@example.test"
        var store = makeStore()
        compare(store.onlineWords, "Not signed in")
        controlPlaneClient.authToken = "online"
        compare(store.onlineWords, "Signed in")
        sessionManager.controlPlaneEmail = "someone.else@example.test"
        compare(store.onlineWords, "Signed in")
        verify(store.onlineEmail === undefined)
    }

    function test_the_online_accounts_address_is_checked_then_set() {
        controlPlaneClient.authToken = "online"
        var store = makeStore()
        compare(store.onlineAddress, "https://control.example.test")
        compare(store.checkOnlineAddress("gopher://x").problem, "Use http:// or https:// at the start.")
        verify(!store.setOnlineAddress("gopher://x"))
        verify(!store.setOnlineAddress("HTTPS://control.example.test/"))   // the same: nothing changes
        compare(sessionManager.registryUrl, "https://control.example.test")
        verify(store.setOnlineAddress(" https://Accounts.Example.TEST/ "))
        compare(sessionManager.registryUrl, "https://accounts.example.test")
        verify(store.onlineSignedIn)                         // the sign-in is kept
        compare(sessionManager.baseUrl, "http://192.168.1.20:44301")
        compare(apiClient.calls.length, 0)
    }

    function test_the_online_accounts_address_is_only_a_name_and_port_with_its_own_words() {
        var store = makeStore()
        var good = {
            "https://Control.Example.TEST/": "https://control.example.test",
            "control.example.test:8443": "http://control.example.test:8443",
            "http://127.0.0.1:44391": "http://127.0.0.1:44391",
            "https://control.example.test///": "https://control.example.test"
        }
        for (var typed in good) {
            var checked = store.checkOnlineAddress(typed)
            verify(checked.ok, typed)
            compare(checked.address, good[typed], typed)
        }
        // the app reaches the online account at fixed places from its name and port, so anything
        // after them would be saved and never used: it is refused
        var refused = ["https://Control.Example.TEST/elixir/", "https://control.example.test/a/b?x=1",
                       "control.example.test:8443/elixir", "https://control.example.test?x=1",
                       "https://control.example.test/#top"]
        for (var i = 0; i < refused.length; ++i) {
            var no = store.checkOnlineAddress(refused[i])
            verify(!no.ok, refused[i])
            compare(no.problem, "Elixir uses only the computer's name and port here. Leave out what comes after them.", refused[i])
            verify(!store.setOnlineAddress(refused[i]), refused[i])
        }
        compare(sessionManager.registryUrl, "https://control.example.test")
        compare(store.checkOnlineAddress("").problem, "Type the online account's address.")
        compare(store.checkOnlineAddress("http://").problem, "After http:// comes the online account's name or number.")
        compare(store.checkOnlineAddress("http://bad_name!").problem, "That is not a computer's name or number.")
        // the server's own address still drops its path
        compare(store.checkAddress("https://control.example.test/elixir").address, "https://control.example.test")
    }

    // ---- signing out ----

    function test_signing_out_of_this_server_forgets_the_sign_in_at_once_and_tells_the_server() {
        var store = makeStore()
        apiClient.dropped = 0
        store.signOut()
        compare(apiClient.authToken, "")                     // at once: nothing is waited for
        compare(sessionManager.authCleared, 1)               // and what this computer stored is gone too
        compare(apiClient.sent("signOutTellingServer"), 1)   // the server is told in the background
        compare(apiClient.last("signOutTellingServer").args[0], 5000)
        compare(apiClient.last("signOutTellingServer").ticket, 0)   // not inside a ticket: nothing waits for it
        compare(apiClient.sent("logout"), 0)                 // never the log-out that holds other requests back
        compare(apiClient.dropped, 1)                        // what was under way is dropped
        compare(sessionManager.onlineCleared, 0)             // the online account is left alone
    }

    // A renewal of the sign-in that is out when the person signs out would sign them in again
    // when its answer came. Signing out stops it.
    function test_signing_out_stops_a_renewal_of_the_sign_in_that_is_under_way() {
        var store = makeStore()
        apiClient.dropped = 0
        apiClient.refreshInFlight = true
        store.signOut()
        compare(apiClient.authToken, "")
        compare(apiClient.dropped, 1)
        verify(!apiClient.refreshInFlight)
    }

    function test_signing_out_of_the_online_account_sends_nothing_and_keeps_this_server() {
        controlPlaneClient.authToken = "online"
        sessionManager.controlPlaneEmail = "sam@example.test"
        var store = makeStore()
        store.signOutOnline()
        compare(sessionManager.onlineCleared, 1)
        compare(store.onlineWords, "Not signed in")
        compare(store.accountEmptyWords, "You are not signed in to your online account.")
        compare(apiClient.calls.length, 0)
        compare(apiClient.authToken, "token")
        compare(sessionManager.baseUrl, "http://192.168.1.20:44301")
    }
}
