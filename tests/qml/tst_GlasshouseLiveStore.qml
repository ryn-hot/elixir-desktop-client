import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse/live" as Live
import "support" as Support

// The store behind Live TV, alone, on the two stand-ins: the Live client (as unkind as the real
// one: answers only on their own number, failures a turn later, keys sealed anew at every answer,
// lists that are not arrays) and the account client (the person, the sign-in and the one read of
// Live's network settings). What it asks and when (only in sight, one read at a time, the clock,
// the first read's four endings and its retries), the cards it keeps in place by their likeness,
// the add-ons, lists and filters it remembers, "Show more", the play button and the sign-in
// changing. Every timer is triggered by hand and the store's clock is swapped.
TestCase {
    id: testCase
    name: "GlasshouseLiveStore"
    when: windowShown

    // Fresh stand-ins for each test; the store finds them by these names, as it finds the app's.
    property var apiClient: null
    property var liveApiClient: null
    property var store: null
    property var opens: []
    property var refused: []
    readonly property double start: 1099511627776
    readonly property double epoch: Date.parse("2026-12-02T18:00:00Z")
    property double clock: epoch

    Component { id: accountMaker; Support.LiveAccountClient {} }
    Component { id: liveMaker; Support.LiveBrowseStandIn {} }
    Component { id: storeMaker; Live.LiveStore {} }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    SignalSpy { id: resetSpy; signalName: "modelReset" }
    SignalSpy { id: changedSpy; signalName: "dataChanged" }
    SignalSpy { id: insertedSpy; signalName: "rowsInserted" }
    SignalSpy { id: removedSpy; signalName: "rowsRemoved" }
    SignalSpy { id: clockSpy; signalName: "runningChanged" }
    // Every value the store's state takes, in turn, while it is followed.
    Connections {
        id: stateTrail
        target: null
        ignoreUnknownSignals: true
        property var seen: []
        function onStateChanged() { stateTrail.seen.push(String(stateTrail.target.state)) }
    }

    function init() {
        // A test that starts over makes its earlier store inert: the stand-ins it found by name
        // are about to be replaced, and their numbers start again from one.
        if (store !== null) {
            store.forget()
            store.destroy()
            store = null
        }
        clock = epoch
        opens = []
        refused = []
        apiClient = createTemporaryObject(accountMaker, testCase)
        liveApiClient = createTemporaryObject(liveMaker, testCase)
        liveApiClient.now = epoch
        liveApiClient.failWith = function(message) { testCase.refused.push(message) }
        liveApiClient.account = apiClient
    }
    function cleanup() {
        compare(refused.length, 0, "no call below browseGenerationStart: " + refused.join("; "))
        clockSpy.target = null
        stateTrail.target = null
        store = null
    }

    // ---- helpers ----

    function make() {
        store = createTemporaryObject(storeMaker, host)
        store.now = function() { return testCase.clock }
        store.opened.connect(function(kind, what) { testCase.opens.push({ kind: kind, what: what }) })
        resetSpy.target = store.cards
        changedSpy.target = store.cards
        insertedSpy.target = store.cards
        removedSpy.target = store.cards
        spiesClear()
        return store
    }
    function open() {
        make()
        store.active = true
        return store
    }
    function spiesClear() {
        resetSpy.clear()
        changedSpy.clear()
        insertedSpy.clear()
        removedSpy.clear()
    }
    // A turn passes: the client's posted failures, then whatever the store left for later.
    function pass() {
        liveApiClient.turn()
        wait(0)
        liveApiClient.turn()
        wait(0)
    }
    function ids() { return liveApiClient.ids }
    function index(providers, catalogs) {
        verify(liveApiClient.answerLatest("providers", providers === undefined ? liveApiClient.sampleProviders() : providers),
               "the add-ons were asked for")
        verify(liveApiClient.answerLatest("catalogs", catalogs === undefined ? liveApiClient.sampleCatalogs() : catalogs),
               "the lists were asked for")
    }
    // The newest page asked for answers with these programmes, as a page of the list it asked.
    function page(data) {
        var asked = liveApiClient.lastSent("page")
        verify(asked !== null, "a page was asked for")
        data.catalogId = asked.catalogId
        verify(liveApiClient.answerLatest("page", data), "a page was asked for")
    }
    function shown(data) {
        open()
        index()
        page(data === undefined ? liveApiClient.samplePage("sports") : data)
        compare(store.state, "shown")
        return store
    }
    function timer(name) {
        var found = findChild(store, name)
        verify(found !== null, name)
        return found
    }
    function kinds() {
        return liveApiClient.sent.map(function(one) { return one.kind })
    }
    function sentCount() {
        return liveApiClient.sent.length
    }
    function keys() {
        var out = []
        for (var i = 0; i < store.cards.count; ++i) {
            out.push(store.cards.keyAt(i))
        }
        return out
    }
    function titles() {
        var out = []
        for (var i = 0; i < store.cards.count; ++i) {
            out.push(store.cards.get(i).title)
        }
        return out
    }
    function rowTitled(title) {
        for (var i = 0; i < store.cards.count; ++i) {
            if (store.cards.get(i).title === title) {
                return store.cards.get(i)
            }
        }
        return null
    }
    function egressAsks() {
        return apiClient.requests.filter(function(one) { return one.kind === "egress" }).length
    }
    function someoneElse() {
        apiClient.homeRole = "member"
        apiClient.capabilities = ["settings_view"]
    }
    // The page's items, changed by a function given each item.
    function sportsWith(change) {
        var data = liveApiClient.samplePage("sports")
        change(data)
        return data
    }
    function itemOf(data, title) {
        for (var i = 0; i < data.items.length; ++i) {
            if (data.items[i].title === title) {
                return data.items[i]
            }
        }
        return null
    }
    // Two add-ons that can both be chosen, each with its lists.
    function twoReady() {
        var providers = liveApiClient.sampleTwoProviders()
        providers.providers[1].readiness = "ready"
        providers.providers[1].disabledReason = ""
        providers.providers[1].accountState = "not_required"
        return providers
    }
    function twoReadyCatalogs() {
        var catalogs = liveApiClient.sampleCatalogs()
        catalogs.catalogs.push({ providerId: ids().nightSports, catalogId: "games", name: "Games", filters: [] })
        catalogs.catalogs.push({ providerId: ids().nightSports, catalogId: "replays", name: "Replays", filters: [] })
        return catalogs
    }
    function nightPage(catalogId) {
        return { providerId: ids().nightSports, catalogId: catalogId === undefined ? "games" : catalogId, items: [
            { providerId: ids().nightSports, itemKey: "standin-item-night-one", itemType: "event", title: "Night Final",
              subtitle: "Cup", status: "live", startsAt: liveApiClient.now - 600000, endsAt: liveApiClient.now + 3000000,
              poster: null, background: null, logo: null, categories: [], badges: [], facts: [] }],
            cursor: "" }
    }
    // Sports with a search field as well as its single choice and its on/off filter.
    function catalogsWithSearch() {
        var catalogs = liveApiClient.sampleCatalogs()
        catalogs.catalogs[0].filters.push({ id: "q", label: "Search sports", type: "search", required: false,
                                            "default": null, options: [] })
        catalogs.catalogs[0].filters.push({ id: "teams", label: "Teams", type: "multi_select", required: false,
                                            "default": null, options: [{ value: "harbor", label: "Harbor" },
                                                                       { value: "north", label: "Northgate" }] })
        return catalogs
    }
    function mustAsk(kind) {
        var last = liveApiClient.lastSent(kind)
        verify(last !== null, kind + " was asked")
        return last
    }

    // 1
    function test_opening_reads_the_index_then_the_first_page() {
        open()
        compare(kinds(), ["providers", "catalogs"], "the add-ons and their lists together, first")
        compare(store.state, "loading")
        compare(egressAsks(), 1, "the owner's one read of the network settings")
        verify(liveApiClient.answerLatest("providers", liveApiClient.sampleProviders()))
        compare(sentCount(), 2, "no page before both have answered")
        verify(liveApiClient.answerLatest("catalogs", liveApiClient.sampleCatalogs()))
        compare(kinds(), ["providers", "catalogs", "page"])
        var asked = liveApiClient.lastSent("page")
        compare(asked.providerId, ids().localChannels)
        compare(asked.catalogId, "sports", "the first list of the first add-on")
        compare(asked.limit, 40)
        compare(asked.cursor, "")
        compare(Object.keys(asked.filters).length, 0, "no filter, no default sent")
        page(liveApiClient.samplePage("sports"))
        compare(store.state, "shown")
        compare(store.count, 4)
        compare(store.addonId, ids().localChannels)
        compare(store.listId, "sports")
        compare(store.pagesShown, 1)
        compare(sentCount(), 3, "nothing else")
        pass()
        compare(sentCount(), 3)
        compare(egressAsks(), 1)

        init()
        someoneElse()
        open()
        compare(egressAsks(), 0, "nobody else reads the network settings")
        compare(kinds(), ["providers", "catalogs"])
    }

    // 1a
    function test_reads_use_generations_from_the_start() {
        shown()
        var first = liveApiClient.sent[0].generation
        compare(first, start, "the first read is at browseGenerationStart")
        liveApiClient.sent.forEach(function(one) { verify(one.generation >= testCase.start) })
        verify(store.chooseList("news"))
        compare(mustAsk("page").generation, first + 1, "a new list raises it by one")
        page(liveApiClient.samplePage("news"))
        verify(store.chooseList("sports"))
        compare(mustAsk("page").generation, first + 2)
        page(liveApiClient.samplePage("sports"))
        verify(store.setFilter("sport", "football"))
        compare(mustAsk("page").generation, first + 3, "a filter raises it by one")
        liveApiClient.changeContext()
        pass()
        compare(mustAsk("providers").generation, first + 4, "a new context raises it by one, never back to the start")
    }

    // 1b
    function test_the_vpn_line_follows_the_value_taken_at_the_call_and_each_change() {
        apiClient.liveEgressStatus = apiClient.sampleEgress({ ready: false, mode: "require_protected" })
        shown()
        compare(store.notice.kind, "vpn", "the status held when it asked is taken at the call")
        compare(store.notice.tone, "orange")
        compare(store.notice.action, "setUp")
        verify(apiClient.egressAnswer(apiClient.sampleEgress({ ready: false, mode: "require_protected" })) >= 0)
        compare(store.notice.kind, "vpn", "an equal answer tells nothing and the line stays")
        apiClient.clearLiveEgress("Profile changed.")
        compare(store.notice.kind, "", "an emptied status takes the line away")

        init()
        shown()
        compare(store.notice.kind, "")
        apiClient.egressFail("The Live resource was not found.", "/api/v1/live/admin/egress",
                             { status: 404, code: "LIVE_PROVIDER_NOT_FOUND" })
        compare(store.notice.kind, "", "a failure of that read says nothing")

        init()
        shown()
        verify(apiClient.egressAnswer(apiClient.sampleEgress({ ready: false, mode: "require_protected" })) >= 0)
        compare(store.notice.kind, "vpn", "a status that comes later is taken at its change")

        init()
        var ownRule = apiClient.sampleEgress({ ready: false, mode: "require_protected" })
        apiClient.activeProfileId = "p-owner"
        ownRule.assignments = [{ id: "a1", scopeType: "profile", scopeKey: "p-owner", mode: "prefer_protected",
                                 policyId: null, allowFallback: true, revision: 1 }]
        apiClient.liveEgressStatus = ownRule
        shown()
        compare(store.notice.kind, "vpn", "a weaker rule of this person's own does not loosen the default")

        init()
        someoneElse()
        apiClient.liveEgressStatus = apiClient.sampleEgress({ ready: false, mode: "require_protected" })
        shown()
        compare(store.notice.kind, "", "the VPN line is the owner's alone")
    }

    // 1c
    // The rule that stands is the strictest of three: the server's built-in default, the row the
    // owner saves as "Server default" and this person's own row; a weaker row never loosens it.
    function test_the_vpn_line_reads_the_strictest_of_the_three_rules() {
        function serverRow(mode) {
            return { id: "s1", scopeType: "server_default", scopeKey: "server", mode: mode,
                     policyId: null, allowFallback: true, revision: 1 }
        }
        function ownRow(mode, key) {
            return { id: "a1", scopeType: "profile", scopeKey: key === undefined ? "p-owner" : key, mode: mode,
                     policyId: null, allowFallback: true, revision: 1 }
        }
        var cases = [
            { name: "the built-in default alone is the strictest", mode: "require_protected",
              rows: [serverRow("off"), ownRow("prefer_protected")], vpn: true },
            { name: "the saved server default is the strictest", mode: "off",
              rows: [serverRow("require_protected"), ownRow("off")], vpn: true },
            { name: "a weaker own row under a stricter server row still asks for the VPN", mode: "off",
              rows: [ownRow("prefer_protected"), serverRow("require_protected")], vpn: true },
            { name: "this person's own row is the strictest", mode: "prefer_protected",
              rows: [serverRow("off"), ownRow("require_protected")], vpn: true },
            { name: "another person's row does not count", mode: "off",
              rows: [serverRow("off"), ownRow("require_protected", "p-other")], vpn: false },
            { name: "a row of another kind does not count", mode: "off",
              rows: [{ id: "x1", scopeType: "provider", scopeKey: "any", mode: "require_protected" }], vpn: false },
            { name: "none of the three asks for it", mode: "off",
              rows: [serverRow("off"), ownRow("off")], vpn: false }
        ]
        for (var i = 0; i < cases.length; ++i) {
            init()
            apiClient.activeProfileId = "p-owner"
            apiClient.liveEgressStatus = apiClient.sampleEgress({ ready: false, mode: cases[i].mode,
                                                                  assignments: cases[i].rows })
            shown()
            compare(store.vpnNeeded(), cases[i].vpn, cases[i].name)
            compare(store.notice.kind, cases[i].vpn ? "vpn" : "", cases[i].name)
        }

        init()
        apiClient.activeProfileId = "p-owner"
        apiClient.liveEgressStatus = apiClient.sampleEgress({ ready: true, mode: "off",
                                                              assignments: [serverRow("require_protected")] })
        shown()
        compare(store.notice.kind, "", "a VPN that is ready needs no line")
    }

    // 1d
    // While the server says its VPN is not ready it refuses a programme from the internet under
    // every rule but "Off", whether or not "play without it" is switched on. So the line shows
    // exactly when the rule in force (the strictest of the three) is not "Off", and the switch
    // makes no difference.
    function test_the_vpn_line_shows_whenever_the_rule_in_force_is_not_off_data() {
        var modes = ["off", "prefer_protected", "require_protected"]
        var rows = []
        var fallbacks = [true, false]
        for (var f = 0; f < fallbacks.length; ++f) {
            for (var b = 0; b < modes.length; ++b) {
                for (var s = -1; s < modes.length; ++s) {
                    for (var o = -1; o < modes.length; ++o) {
                        var strictest = Math.max(b, s, o)
                        rows.push({ tag: "default " + modes[b] + ", server row " + (s < 0 ? "none" : modes[s])
                                         + ", own row " + (o < 0 ? "none" : modes[o])
                                         + ", play without it " + (fallbacks[f] ? "on" : "off"),
                                    builtIn: modes[b], server: s < 0 ? "" : modes[s], own: o < 0 ? "" : modes[o],
                                    ownKey: "p-owner", fallback: fallbacks[f], ready: false, vpn: strictest > 0 })
                    }
                }
            }
        }
        rows.push({ tag: "another person's row does not count", builtIn: "off", server: "off",
                    own: "require_protected", ownKey: "p-other", fallback: true, ready: false, vpn: false })
        rows.push({ tag: "a VPN that is ready needs no line", builtIn: "prefer_protected", server: "",
                    own: "", ownKey: "p-owner", fallback: false, ready: true, vpn: false })
        return rows
    }
    function test_the_vpn_line_shows_whenever_the_rule_in_force_is_not_off(data) {
        var rows = []
        if (data.server !== "") {
            rows.push({ id: "s1", scopeType: "server_default", scopeKey: "server", mode: data.server,
                        policyId: null, allowFallback: data.fallback, revision: 1 })
        }
        if (data.own !== "") {
            rows.push({ id: "a1", scopeType: "profile", scopeKey: data.ownKey, mode: data.own,
                        policyId: null, allowFallback: data.fallback, revision: 1 })
        }
        apiClient.activeProfileId = "p-owner"
        apiClient.liveEgressStatus = apiClient.sampleEgress({ ready: data.ready, mode: data.builtIn,
                                                              allowFallback: data.fallback, assignments: rows })
        shown()
        compare(store.vpnNeeded(), data.vpn)
        compare(store.notice.kind, data.vpn ? "vpn" : "")
    }

    // 1e
    // The server also uses a rule saved for one add-on. While the VPN is not ready, such a rule
    // other than "Off" for an add-on Live TV shows refuses that add-on's programmes, so the line
    // shows; the same rule for an add-on Live TV does not show says nothing here.
    function test_the_vpn_line_counts_a_rule_of_an_addon_shown() {
        function addonRow(providerId, mode) {
            return { id: "p1", scopeType: "provider", scopeKey: providerId, mode: mode,
                     policyId: null, allowFallback: true, revision: 1 }
        }
        var cases = [
            { name: "a rule for the add-on shown asks for the VPN", key: ids().localChannels, mode: "require_protected", vpn: true },
            { name: "so does a rule to use it when it works", key: ids().localChannels, mode: "prefer_protected", vpn: true },
            { name: "an add-on's rule of Off asks for nothing", key: ids().localChannels, mode: "off", vpn: false },
            { name: "the rule of an add-on Live TV does not show does not count", key: ids().nightSports,
              mode: "require_protected", vpn: false }
        ]
        for (var i = 0; i < cases.length; ++i) {
            init()
            apiClient.activeProfileId = "p-owner"
            apiClient.liveEgressStatus = apiClient.sampleEgress({ ready: false, mode: "off",
                assignments: [{ id: "s1", scopeType: "server_default", scopeKey: "server", mode: "off", policyId: null,
                                allowFallback: true, revision: 1 },
                              { id: "a1", scopeType: "profile", scopeKey: "p-owner", mode: "off", policyId: null,
                                allowFallback: true, revision: 1 },
                              addonRow(cases[i].key, cases[i].mode)] })
            shown()
            compare(store.vpnNeeded(), cases[i].vpn, cases[i].name)
            compare(store.notice.kind, cases[i].vpn ? "vpn" : "", cases[i].name)
        }

        // The second add-on's rule counts once Live TV shows it too.
        init()
        apiClient.activeProfileId = "p-owner"
        apiClient.liveEgressStatus = apiClient.sampleEgress({ ready: false, mode: "off",
                                                              assignments: [addonRow(ids().nightSports, "require_protected")] })
        open()
        index(twoReady(), twoReadyCatalogs())
        page(liveApiClient.samplePage("sports"))
        compare(store.state, "shown")
        compare(store.notice.kind, "vpn", "a rule for any add-on shown")

        init()
        apiClient.activeProfileId = "p-owner"
        apiClient.liveEgressStatus = apiClient.sampleEgress({ ready: true, mode: "off",
                                                              assignments: [addonRow(ids().localChannels, "require_protected")] })
        shown()
        compare(store.notice.kind, "", "a VPN that is ready needs no line")
    }

    // Brings a fresh store to one of the endings of the first read.
    function ending(name) {
        if (name === "shown") {
            shown()
        } else if (name === "off") {
            open()
            liveApiClient.failLatest("providers", liveApiClient.switchedOff())
            pass()
        } else if (name === "noLive") {
            open()
            index({ providers: [] }, { catalogs: [] })
        } else if (name === "nothingReady") {
            open()
            index(liveApiClient.sampleTwoProviders(), { catalogs: [] })
        } else if (name === "notAllowed") {
            open()
            liveApiClient.failLatest("providers", liveApiClient.notAllowed())
            pass()
        } else if (name === "unreachable") {
            open()
            liveApiClient.failLatest("providers", liveApiClient.noAnswer())
            pass()
        } else if (name === "loading") {
            open()
        }
        compare(store.state, name)
    }

    // 2
    function test_nothing_is_asked_out_of_sight() {
        shown()
        var before = sentCount()
        store.active = false
        verify(!timer("liveClock").running, "no timer runs out of sight")
        verify(!timer("liveMinute").running)
        timer("liveClock").triggered()
        compare(sentCount(), before, "a clock trigger out of sight sends nothing")
        clock += 4 * 60000
        store.active = true
        compare(sentCount(), before, "back within five minutes of the last ask: nothing")
        store.active = false
        clock += 2 * 60000
        store.active = true
        compare(kinds().slice(before), ["providers", "catalogs"], "back after more than five: one read")

        var cases = ["off", "noLive", "nothingReady"]
        for (var i = 0; i < cases.length; ++i) {
            init()
            ending(cases[i])
            var at = sentCount()
            store.active = false
            clock += 6 * 60000
            store.active = true
            compare(kinds().slice(at), ["providers", "catalogs"], cases[i] + " reads again on coming back")
        }

        var quiet = ["notAllowed", "loading"]
        for (var q = 0; q < quiet.length; ++q) {
            init()
            ending(quiet[q])
            var held = sentCount()
            store.active = false
            clock += 6 * 60000
            store.active = true
            pass()
            compare(sentCount(), held, quiet[q] + " asks nothing on coming back")
        }

        init()
        ending("unreachable")
        for (var t = 0; t < 8; ++t) {
            clock += 15000
            timer("liveFirstRetry").triggered()
            liveApiClient.failLatest("providers", liveApiClient.noAnswer())
            pass()
        }
        verify(!timer("liveFirstRetry").running, "the two minutes of retries are over")
        var after = sentCount()
        store.active = false
        clock += 6 * 60000
        store.active = true
        pass()
        compare(sentCount(), after, "unreachable after its two minutes asks nothing on coming back")
    }

    // 2b
    // With nothing to show, coming back reads again at once, however short the absence: an add-on
    // put in elsewhere shows without waiting. With cards shown it still waits for the five minutes.
    function test_back_in_sight_with_nothing_to_show_reads_at_once() {
        var cases = ["off", "noLive", "nothingReady"]
        for (var i = 0; i < cases.length; ++i) {
            init()
            ending(cases[i])
            var at = sentCount()
            store.active = false
            clock += 10000
            store.active = true
            compare(kinds().slice(at), ["providers", "catalogs"], cases[i] + " reads again after ten seconds away")
            store.active = false
            store.active = true
            compare(kinds().slice(at), ["providers", "catalogs"], cases[i] + ": never a second read while one is out")
        }

        init()
        shown()
        var before = sentCount()
        store.active = false
        clock += 10000
        store.active = true
        compare(sentCount(), before, "shown waits for the five minutes")
    }

    // A read that ends where it began shows no other state on the way: everything bound to the
    // state (the panel, the keyboard) would otherwise run twice. A read that brings a list passes
    // straight to "shown".
    function follow() {
        stateTrail.seen = []
        stateTrail.target = store
    }
    function test_a_read_that_ends_where_it_began_passes_through_no_other_state() {
        var answers = {
            noLive: function() { index({ providers: [] }, { catalogs: [] }) },
            off: function() { liveApiClient.failLatest("providers", liveApiClient.switchedOff()); pass() },
            nothingReady: function() { index(liveApiClient.sampleTwoProviders(), { catalogs: [] }) },
            notAllowed: function() { liveApiClient.failLatest("providers", liveApiClient.notAllowed()); pass() },
            unreachable: function() { liveApiClient.failLatest("providers", liveApiClient.noAnswer()); pass() }
        }
        for (var name in answers) {
            init()
            ending(name)
            follow()
            verify(store.refresh(), name + ": the Refresh reads")
            answers[name]()
            compare(store.state, name)
            compare(stateTrail.seen, [], name + ": a Refresh answered the same leaves the state alone")
        }

        // Coming back into sight in noLive reads at once; answered the same, the state stays.
        init()
        ending("noLive")
        follow()
        store.active = false
        clock += 10000
        store.active = true
        answers.noLive()
        compare(stateTrail.seen, [], "noLive read on coming back")

        // A read in noLive that now brings a list: straight to "shown".
        init()
        ending("noLive")
        follow()
        verify(store.refresh())
        index()
        page(liveApiClient.samplePage("sports"))
        compare(store.state, "shown")
        compare(stateTrail.seen, ["shown"], "noLive to a list")
    }

    // 2a
    function test_the_five_minute_clock_runs_in_no_live_and_nothing_ready() {
        var runs = { shown: true, off: true, noLive: true, nothingReady: true, notAllowed: false, unreachable: false, loading: false }
        for (var name in runs) {
            init()
            ending(name)
            compare(timer("liveClock").running, runs[name], name)
            compare(timer("liveClock").interval, 300000)
        }
    }

    // 3
    function test_one_read_at_a_time() {
        shown()
        var before = sentCount()
        timer("liveClock").triggered()
        compare(sentCount(), before + 2, "the clock reads")
        timer("liveClock").triggered()
        verify(!store.refresh(), "a refresh while a read is out does nothing")
        timer("liveMinute").triggered()
        compare(sentCount(), before + 2, "nothing more while the read is out")
        verify(store.reading)
        verify(store.refreshBusy, "the toolbar's refresh shows busy")
        compare(store.readKind, "clock")
    }

    // 4
    function test_a_read_by_the_clock_asks_for_every_page_shown_in_turn() {
        open()
        index()
        page(liveApiClient.sampleLongPage("sports", 0, 40, "c1"))
        verify(store.showMore())
        compare(mustAsk("page").cursor, "c1")
        page(liveApiClient.sampleLongPage("sports", 40, 40, "c2"))
        verify(store.showMore())
        page(liveApiClient.sampleLongPage("sports", 80, 40, "c3"))
        compare(store.pagesShown, 3)
        compare(store.count, 120)
        var before = keys()
        spiesClear()
        var at = sentCount()
        timer("liveClock").triggered()
        index()
        compare(kinds().slice(at), ["providers", "catalogs", "page"])
        compare(mustAsk("page").cursor, "", "page one has no cursor")
        page(liveApiClient.sampleLongPage("sports", 0, 40, "n1"))
        compare(mustAsk("page").cursor, "n1", "page two with page one's new cursor")
        compare(changedSpy.count + insertedSpy.count + removedSpy.count, 0, "nothing changes before the last page answers")
        page(liveApiClient.sampleLongPage("sports", 40, 40, "n2"))
        compare(mustAsk("page").cursor, "n2")
        compare(changedSpy.count + insertedSpy.count + removedSpy.count, 0)
        page(liveApiClient.sampleLongPage("sports", 80, 40, "n3"))
        compare(kinds().slice(at), ["providers", "catalogs", "page", "page", "page"])
        compare(keys(), before, "the same cards, by their likeness, though every key was sealed anew")
        verify(changedSpy.count > 0, "the newest sealed keys were taken in place")
        compare(resetSpy.count, 0)
        compare(store.cursor, "n3")
        compare(store.pagesShown, 3)
        verify(!store.reading)
    }

    // 5
    function test_beyond_four_pages_the_rest_is_kept() {
        open()
        index()
        page(liveApiClient.sampleLongPage("sports", 0, 40, "c1"))
        for (var p = 1; p < 6; ++p) {
            verify(store.showMore())
            page(liveApiClient.sampleLongPage("sports", p * 40, 40, "c" + (p + 1)))
        }
        compare(store.pagesShown, 6)
        compare(store.count, 240)
        spiesClear()
        timer("liveClock").triggered()
        index()
        page(liveApiClient.sampleLongPage("sports", 0, 40, "n1"))
        page(liveApiClient.sampleLongPage("sports", 40, 40, "n2"))
        page(liveApiClient.sampleLongPage("sports", 80, 40, "n3"))
        // The fourth page now skips "Match 121" and reaches "Match 161", which was held from page five.
        var fourth = liveApiClient.sampleLongPage("sports", 121, 40, "n4")
        var asked = sentCount()
        page(fourth)
        compare(sentCount(), asked, "no fifth page is asked")
        compare(store.count, 239, "160 new rows, then the 79 held from page five on that the new pages do not hold")
        compare(store.cards.get(159).title, "Match 161")
        compare(store.cards.get(160).title, "Match 162")
        compare(store.cards.get(238).title, "Match 240")
        compare(rowTitled("Match 121"), null, "gone from the new pages")
        compare(store.cursor, "c6", "the place for more stays the last page's")
        compare(store.pagesShown, 6)
        compare(resetSpy.count, 0)
    }

    // 6
    function test_a_read_changes_rows_in_place() {
        shown()
        var before = keys()
        var harborKey = rowTitled("Harbor City FC vs Northgate United").itemKey
        spiesClear()
        timer("liveClock").triggered()
        index()
        var bulletin = liveApiClient.samplePage("news").items[0]
        page(sportsWith(function(data) {
            itemOf(data, "Evening Open, Quarter-finals").status = "live"
            data.items.splice(3, 1)
            data.items.splice(1, 0, bulletin)
        }))
        compare(titles(), ["Harbor City FC vs Northgate United", "Evening Bulletin", "Coast Road Rally, Stage 6",
                           "Evening Open, Quarter-finals"], "the new one where the add-on puts it, the gone one taken away")
        compare(keys()[0], before[0])
        compare(keys()[2], before[1])
        compare(keys()[3], before[2])
        compare(resetSpy.count, 0, "never a reset")
        compare(insertedSpy.count, 1)
        compare(removedSpy.count, 1)
        var open_ = rowTitled("Evening Open, Quarter-finals")
        compare(open_.status, "live")
        compare(open_.stateWord, "On now", "the state word is the server's")
        verify(open_.canPlay)
        verify(rowTitled("Harbor City FC vs Northgate United").itemKey !== harborKey, "the newest sealed key is the row's")

        // A row without times compares equal to itself: -1, never NaN.
        init()
        liveApiClient.freshKeys = false
        var channel = liveApiClient.samplePage("news")
        channel.items[0].itemType = "channel"
        channel.items[0].startsAt = null
        channel.items[0].endsAt = null
        shown(channel)
        var row = rowTitled("Evening Bulletin")
        compare(row.startsAt, -1)
        compare(row.endsAt, -1)
        spiesClear()
        timer("liveClock").triggered()
        index()
        var again = liveApiClient.samplePage("news")
        again.items[0].itemType = "channel"
        again.items[0].startsAt = null
        again.items[0].endsAt = null
        page(again)
        compare(changedSpy.count, 0, "a read that brings what is held changes no field")
        compare(resetSpy.count + insertedSpy.count + removedSpy.count, 0)

        // Two of the same likeness: #2 counted in the list as held, across pages and after "Show more".
        init()
        var twice = liveApiClient.samplePage("news")
        twice.cursor = "more-1"
        twice.items.push(JSON.parse(JSON.stringify(twice.items[0])))
        shown(twice)
        var first = keys()
        compare(first.length, 3)
        compare(first[2], first[0] + "#2")
        verify(store.showMore())
        var more = liveApiClient.samplePage("news")
        more.items = [JSON.parse(JSON.stringify(more.items[0]))]
        page(more)
        compare(keys()[3], first[0] + "#3", "counted on from the rows held")
        spiesClear()
        timer("liveClock").triggered()
        index()
        var p1 = liveApiClient.samplePage("news")
        p1.cursor = "more-2"
        p1.items.push(JSON.parse(JSON.stringify(p1.items[0])))
        page(p1)
        var p2 = liveApiClient.samplePage("news")
        p2.items = [JSON.parse(JSON.stringify(p2.items[0]))]
        page(p2)
        compare(keys(), first.concat([first[0] + "#3"]), "the same keys across the pages of a read")
        compare(resetSpy.count + insertedSpy.count + removedSpy.count, 0)
    }

    // 7
    function test_a_read_keeps_a_cards_picture() {
        shown()
        var picture = rowTitled("Harbor City FC vs Northgate United").picture
        verify(picture.indexOf("http://192.168.1.20:44301/api/v1/live/artwork/") === 0, picture)
        clock += 6 * 60000
        timer("liveClock").triggered()
        index()
        page(liveApiClient.samplePage("sports"))
        var handed = liveApiClient.handed(liveApiClient.lastSent("page").id)
        verify(handed.items[0].background.url !== picture.replace("http://192.168.1.20:44301", ""), "the id was sealed anew")
        compare(rowTitled("Harbor City FC vs Northgate United").picture, picture, "the card keeps its picture")
        clock += 21 * 3600000
        timer("liveClock").triggered()
        index()
        page(liveApiClient.samplePage("sports"))
        var renewed = rowTitled("Harbor City FC vs Northgate United")
        verify(renewed.picture !== picture, "taken anew after twenty hours")
        compare(renewed.pictureAt, clock)
    }

    // 8
    function test_first_read_switched_off() {
        open()
        var catalogsId = liveApiClient.lastSent("catalogs").id
        liveApiClient.failLatest("providers", liveApiClient.switchedOff())
        pass()
        compare(store.state, "off")
        verify(!liveApiClient.isOut(catalogsId), "the rest of the read is let go")
        compare(store.panel.text, "Live TV is switched off on this server.")
        compare(store.panel.line, "It is switched on in the server's own settings, not from the app.")
        verify(!timer("liveFirstRetry").running, "no retry by itself")
        verify(timer("liveClock").running, "only the five-minute clock")
        var before = sentCount()
        timer("liveClock").triggered()
        compare(kinds().slice(before), ["providers", "catalogs"])
        liveApiClient.failLatest("catalogs", liveApiClient.switchedOff())
        pass()
        compare(store.state, "off")
    }

    // 9
    function test_first_read_no_live() {
        open()
        index({ providers: [] }, { catalogs: [] })
        compare(store.state, "noLive")
        compare(store.panel.text, "No Live TV yet")
        compare(store.panel.action, "openStore")
        compare(sentCount(), 2, "no page")

        init()
        someoneElse()
        open()
        index({ providers: [] }, { catalogs: [] })
        compare(store.panel.text, "There's no Live TV for you here yet.")
        compare(store.panel.button, "")
    }

    // 10
    function test_first_read_not_allowed() {
        open()
        liveApiClient.failLatest("catalogs", liveApiClient.notAllowed())
        pass()
        compare(store.state, "notAllowed")
        compare(store.panel.text, "You can't see Live TV on this server.")
        verify(!timer("liveFirstRetry").running)
        verify(!timer("liveClock").running)
        var before = sentCount()
        timer("liveClock").triggered()
        store.active = false
        clock += 10 * 60000
        store.active = true
        pass()
        compare(sentCount(), before, "nothing more is asked by itself")
    }

    // 10a
    // Where the person may not see Live TV, their own Refresh still reads once, and its answer
    // leads where a first read's answer leads. Nothing else reads there; signed out, nothing does.
    function test_a_refresh_where_live_tv_is_not_allowed_reads_once() {
        ending("notAllowed")
        var before = sentCount()
        verify(store.refresh(), "the person's own Refresh goes through")
        compare(kinds().slice(before), ["providers", "catalogs"], "one read of the add-ons and their lists")
        verify(!store.refresh(), "never a second read while one is out")
        compare(kinds().slice(before), ["providers", "catalogs"])
        liveApiClient.failLatest("providers", liveApiClient.notAllowed())
        pass()
        compare(store.state, "notAllowed", "still refused keeps its panel")
        compare(store.panel.text, "You can't see Live TV on this server.")
        verify(!timer("liveFirstRetry").running)
        var after = sentCount()
        timer("liveClock").triggered()
        store.active = false
        clock += 10 * 60000
        store.active = true
        pass()
        compare(sentCount(), after, "neither the clock nor coming back into sight reads")

        before = sentCount()
        verify(store.refresh())
        index()
        page(liveApiClient.samplePage("sports"))
        compare(store.state, "shown", "an answer with lists shows them")
        compare(store.count, 4)

        init()
        ending("notAllowed")
        apiClient.forgetSignIn()
        wait(0)
        compare(store.state, "signedOut")
        before = sentCount()
        verify(!store.refresh(), "signed out, Refresh is refused")
        compare(sentCount(), before)
    }

    // 10b
    // A person's own Refresh that gets no answer where only a panel stands ends where a failed
    // first read ends; a read by the clock or by coming back into sight that fails stays quiet.
    function test_a_failed_refresh_where_only_a_panel_stands_cannot_reach_live_tv() {
        var cases = ["off", "noLive", "notAllowed"]
        for (var i = 0; i < cases.length; ++i) {
            init()
            ending(cases[i])
            verify(store.refresh(), cases[i] + ": Refresh reads")
            liveApiClient.failLatest("providers", liveApiClient.noAnswer())
            pass()
            compare(store.state, "unreachable", cases[i] + ": a failed Refresh could not reach Live TV")
            compare(store.panel.text, "Could not reach Live TV.", cases[i])
            compare(store.panel.line, "Elixir keeps trying by itself.", cases[i])
            verify(timer("liveFirstRetry").running, cases[i] + ": it tries again by itself as a first read does")
            var at = sentCount()
            clock += 15000
            timer("liveFirstRetry").triggered()
            compare(kinds().slice(at), ["providers", "catalogs"], cases[i] + ": its own try")
            compare(store.firstTries, 1, cases[i])
        }

        var quiet = ["off", "noLive"]
        for (var q = 0; q < quiet.length; ++q) {
            init()
            ending(quiet[q])
            timer("liveClock").triggered()
            liveApiClient.failLatest("providers", liveApiClient.noAnswer())
            pass()
            compare(store.state, quiet[q], quiet[q] + ": a failed read by the clock stays quiet")
            verify(!timer("liveFirstRetry").running)
            store.active = false
            store.active = true
            liveApiClient.failLatest("providers", liveApiClient.noAnswer())
            pass()
            compare(store.state, quiet[q], quiet[q] + ": a failed read on coming back stays quiet")
            verify(!timer("liveFirstRetry").running)
        }
    }

    // 11
    function test_first_read_unreachable_retries_every_15_seconds_for_two_minutes() {
        open()
        liveApiClient.failLatest("providers", liveApiClient.noAnswer())
        pass()
        compare(store.state, "unreachable")
        compare(store.panel.text, "Could not reach Live TV.")
        compare(store.panel.line, "Elixir keeps trying by itself.")
        var retry = timer("liveFirstRetry")
        verify(retry.running)
        compare(retry.interval, 15000)
        for (var t = 0; t < 8; ++t) {
            clock += 15000
            var at = sentCount()
            retry.triggered()
            compare(kinds().slice(at), ["providers", "catalogs"], "try " + (t + 1))
            compare(store.state, "unreachable", "the panel stays while it tries")
            liveApiClient.failLatest("providers", liveApiClient.noAnswer())
            pass()
        }
        compare(store.firstTries, 8)
        verify(!retry.running, "after two minutes it waits for the press")
        compare(store.panel.button, "Try again")
        compare(store.panel.line, "", "no answer is not said twice")
        var before = sentCount()
        verify(store.refresh(), "Try again")
        compare(kinds().slice(before), ["providers", "catalogs"])
        liveApiClient.failLatest("providers", liveApiClient.noAnswer())
        pass()
        verify(retry.running, "Try again starts the two minutes anew")
        clock += 15000
        retry.triggered()
        index()
        page(liveApiClient.samplePage("sports"))
        compare(store.state, "shown")
        verify(!retry.running)

        init()
        open()
        liveApiClient.failLatest("providers", liveApiClient.serverError("LIVE_AUTH_REQUIRED", "Sign in.", false))
        pass()
        compare(store.state, "unreachable")
        verify(!timer("liveFirstRetry").running, "a failure trying cannot help is never tried by itself")
        compare(store.panel.button, "")
    }

    // 11b
    // An answer in Live's form that the app cannot read: the server was reached, so the panel
    // says what was read and nothing is tried again by itself, though the failure is marked worth
    // trying again. The person's own "Try again" asks once.
    function test_an_unknown_answer_is_not_tried_by_itself() {
        open()
        var unknown = liveApiClient.unknownTo(503)
        verify(liveApiClient.failLatest("providers", unknown))
        pass()
        compare(store.state, "unreachable")
        compare(store.failure.code, "LIVE_CLIENT_UNKNOWN_ANSWER")
        compare(store.panel.text, "The server answered in a way Elixir doesn't understand.")
        compare(store.panel.line, "")
        compare(store.panel.button, "Try again")
        verify(!store.autoRetry, "never by itself after an answer Elixir could not read")
        verify(!timer("liveFirstRetry").running)
        var before = sentCount()
        clock += 130000
        store.active = false
        store.active = true
        wait(0)
        compare(sentCount(), before, "nothing is asked in the two minutes, nor on coming back")
        compare(store.state, "unreachable")
        verify(store.refresh(), "Try again")
        compare(kinds().slice(before), ["providers", "catalogs"], "one read")
        verify(liveApiClient.failLatest("providers", liveApiClient.unknownTo(503)))
        pass()
        compare(store.state, "unreachable")
        verify(!timer("liveFirstRetry").running, "the person's try is not followed by tries of its own")
        compare(sentCount(), before + 2)
        verify(store.refresh())
        index()
        page(liveApiClient.samplePage("sports"))
        compare(store.state, "shown")
    }

    // 11c
    // A refusal not in Live's form (a proxy's page) may mean the server was not reached: it is
    // tried again by itself as before.
    function test_a_proxy_page_is_still_tried_by_itself() {
        open()
        verify(liveApiClient.failLatest("providers", liveApiClient.refusedWithStatus(502)))
        pass()
        compare(store.state, "unreachable")
        compare(store.panel.text, "Could not reach Live TV.")
        compare(store.panel.line, "Elixir keeps trying by itself.")
        verify(store.autoRetry)
        var retry = timer("liveFirstRetry")
        verify(retry.running)
        compare(retry.interval, 15000)
        clock += 15000
        var at = sentCount()
        retry.triggered()
        compare(kinds().slice(at), ["providers", "catalogs"], "tried again by itself")
    }

    // 11a
    function test_first_read_page_one_account_or_gone_list() {
        open()
        index(twoReady(), twoReadyCatalogs())
        compare(mustAsk("page").providerId, ids().localChannels)
        liveApiClient.failLatest("page", liveApiClient.accountRequired(ids().localChannels))
        pass()
        var next = mustAsk("page")
        compare(next.providerId, ids().nightSports, "another add-on is chosen in the same read")
        compare(next.catalogId, "games")
        compare(store.state, "loading")
        page(nightPage())
        compare(store.state, "shown")
        compare(store.addonId, ids().nightSports)
        verify(store.addons[0].greyed, "the add-on that needs its account is greyed")
        verify(store.addons[0].needsAccount)
        compare(store.notice.kind, "account")
        compare(store.notice.addonId, ids().localChannels)

        init()
        open()
        index()
        liveApiClient.failLatest("page", liveApiClient.accountRequired(ids().localChannels))
        pass()
        compare(store.state, "nothingReady", "no other add-on")
        compare(store.notice.kind, "account", "with the account line")
        compare(store.notice.text, "Local Channels needs its account.")

        init()
        open()
        index()
        liveApiClient.failLatest("page", liveApiClient.switchedOff())
        pass()
        var news = mustAsk("page")
        compare(news.catalogId, "news", "the next list is read in the same read")
        page(liveApiClient.samplePage("news"))
        compare(store.state, "shown")
        compare(store.listId, "news")
        compare(store.lists.map(function(one) { return one.catalogId }), ["news", "movies"])
    }

    // 12
    function test_rate_limited_waits_as_told() {
        open()
        liveApiClient.failLatest("providers", liveApiClient.rateLimited(40))
        pass()
        compare(store.state, "unreachable")
        verify(timer("liveFirstRetry").running)
        compare(timer("liveFirstRetry").interval, 40000)

        init()
        open()
        liveApiClient.failLatest("providers", liveApiClient.rateLimited(3))
        pass()
        compare(timer("liveFirstRetry").interval, 15000, "never sooner than every fifteen seconds")
    }

    // 13
    function test_an_answer_of_another_generation_is_ignored() {
        shown()
        verify(store.chooseList("news"))
        var news = mustAsk("page")
        verify(store.chooseList("movies"))
        var movies = mustAsk("page")
        verify(!liveApiClient.isOut(news.id), "the first choice's read was cancelled")
        verify(!liveApiClient.answer(news.id, liveApiClient.samplePage("news")), "its late answer is swallowed")
        liveApiClient.browseAnswered(movies.id, news.generation, "page", liveApiClient.samplePage("news"))
        compare(store.readKind, "choose", "an answer with the old generation is ignored though its number is known")
        compare(titles()[0], "Harbor City FC vs Northgate United")
        page(liveApiClient.samplePage("movies"))
        compare(titles(), ["Classic Cinema: The Paper Boat", "Late Feature: Harbour Lights"])
        compare(store.listId, "movies")
    }

    // 14
    function test_a_failed_read_by_the_clock_says_nothing_until_fifteen_minutes() {
        shown()
        var count = store.count
        clock += 5 * 60000
        timer("liveClock").triggered()
        liveApiClient.failLatest("providers", liveApiClient.noAnswer())
        pass()
        compare(store.state, "shown")
        compare(store.count, count)
        compare(store.notice.kind, "", "says nothing")
        verify(!store.reading)
        clock += 11 * 60000
        timer("liveClock").triggered()
        liveApiClient.failLatest("catalogs", liveApiClient.unavailable())
        pass()
        compare(store.notice.kind, "stale", "older than fifteen minutes")
        compare(store.notice.text, "This list may be out of date.")
        compare(store.notice.button, "Refresh")
        compare(store.count, count)
        timer("liveClock").triggered()
        index()
        page(liveApiClient.samplePage("sports"))
        compare(store.notice.kind, "", "a read that works takes it away")
    }

    // A list that could not be read at all shows its panel alone: "This list may be out of date."
    // speaks only of cards on the page. Its "Try again" failing again, in a code the client does
    // not know and in one it knows, leaves the panel with no notice over it.
    function listFailsTwice(error) {
        shown()
        verify(store.chooseList("news"))
        verify(liveApiClient.failLatest("page", error))
        pass()
        compare(store.state, "shown")
        compare(store.count, 0)
        compare(store.panel.text, "Couldn't read this list.")
        compare(store.panel.action, "retry")
        compare(store.notice.kind, "", "the first failure: the panel alone")
        verify(store.refresh(), "the panel's Try again reads again")
        index()
        compare(mustAsk("page").catalogId, "news", "the list chosen is read again")
        verify(liveApiClient.failLatest("page", error))
        pass()
        verify(!store.reading)
        compare(store.count, 0)
        compare(store.panel.text, "Couldn't read this list.")
        compare(store.notice.kind, "", "the second failure: still the panel alone")
    }
    function test_a_list_failing_twice_in_an_unknown_code_shows_its_panel_alone() {
        listFailsTwice(liveApiClient.unknownTo(500))
        compare(store.listFailure.code, "LIVE_CLIENT_UNKNOWN_ANSWER")
    }
    function test_a_list_failing_twice_in_a_known_code_shows_its_panel_alone() {
        listFailsTwice(liveApiClient.unavailable())
        compare(store.listFailure.code, "LIVE_PROVIDER_UNAVAILABLE")
        // The five-minute read failing past fifteen minutes says nothing over the panel either.
        clock += 16 * 60000
        timer("liveClock").triggered()
        liveApiClient.failLatest("providers", liveApiClient.unavailable())
        pass()
        compare(store.notice.kind, "", "the clock: still the panel alone")
        // A read that works brings the cards back, with no notice.
        timer("liveClock").triggered()
        index()
        page(liveApiClient.samplePage("news"))
        verify(store.count > 0)
        compare(store.notice.kind, "")
        compare(store.panel.text, "")
    }
    // An older copy of the list shown, then another list that could not be read: the older
    // copy's line goes with its cards.
    function test_an_older_copy_line_goes_with_its_cards() {
        open()
        index()
        var older = liveApiClient.samplePage("sports")
        older.stale = true
        page(older)
        compare(store.notice.kind, "stale")
        verify(store.chooseList("news"))
        verify(liveApiClient.failLatest("page", liveApiClient.unavailable()))
        pass()
        compare(store.count, 0)
        compare(store.panel.text, "Couldn't read this list.")
        compare(store.notice.kind, "", "no cards: no older copy to speak of")
    }
    // A list that failed twice, then another list chosen that reads well: its fresh cards carry
    // no line from the list before.
    function test_a_list_read_well_after_another_failed_has_no_notice_data() {
        return [
            { tag: "another list", list: "movies" },
            { tag: "the first list again", list: "sports" }
        ]
    }
    function test_a_list_read_well_after_another_failed_has_no_notice(data) {
        listFailsTwice(liveApiClient.unknownTo(500))
        verify(store.chooseList(data.list))
        page(liveApiClient.samplePage(data.list))
        verify(store.count > 0)
        compare(store.panel.text, "")
        compare(store.notice.kind, "", "a list read well: nothing left over")
    }
    // The person's own Refresh failing over cards: the line shows over them, in any failure. A
    // choice of another list that reads well then takes it away, and so does one that fails.
    function test_a_failed_refresh_over_cards_shows_the_line_until_another_list_data() {
        return [
            { tag: "unknown code", error: "unknown", role: "page" },
            { tag: "known code", error: "unavailable", role: "providers" },
            { tag: "no answer", error: "none", role: "catalogs" }
        ]
    }
    function test_a_failed_refresh_over_cards_shows_the_line_until_another_list(data) {
        var error = data.error === "unknown" ? liveApiClient.unknownTo(500)
                  : data.error === "unavailable" ? liveApiClient.unavailable() : liveApiClient.noAnswer()
        shown()
        var count = store.count
        verify(store.refresh())
        if (data.role === "page") {
            index()
        }
        verify(liveApiClient.failLatest(data.role, error))
        pass()
        verify(!store.reading)
        compare(store.count, count, "the cards stay")
        compare(store.notice.kind, "stale", "over the cards")
        compare(store.notice.text, "This list may be out of date.")
        compare(store.panel.text, "")
        verify(store.chooseList("news"))
        verify(liveApiClient.failLatest("page", error))
        pass()
        compare(store.count, 0)
        compare(store.notice.kind, "", "a list that could not be read: its panel alone")
        verify(store.chooseList("movies"))
        page(liveApiClient.samplePage("movies"))
        verify(store.count > 0)
        compare(store.notice.kind, "", "a list read well since")
    }
    // "Show more" failing says so on its own row, never in the line.
    function test_show_more_failing_leaves_no_line() {
        open()
        index()
        page(liveApiClient.sampleLongPage("sports", 0, 40, "c1"))
        verify(store.showMore())
        liveApiClient.failLatest("page", liveApiClient.unknownTo(500))
        pass()
        verify(store.moreFailure.words !== undefined)
        compare(store.count, 40)
        compare(store.notice.kind, "")
    }
    // Two add-ons: a list of one failing twice, then the other add-on chosen and read well.
    function test_another_addon_read_well_after_a_list_failed_has_no_notice() {
        open()
        index(twoReady(), twoReadyCatalogs())
        page(liveApiClient.samplePage("sports"))
        verify(store.chooseList("news"))
        verify(liveApiClient.failLatest("page", liveApiClient.unavailable()))
        pass()
        verify(store.refresh())
        index(twoReady(), twoReadyCatalogs())
        verify(liveApiClient.failLatest("page", liveApiClient.unavailable()))
        pass()
        compare(store.count, 0)
        compare(store.notice.kind, "")
        verify(store.chooseAddon(ids().nightSports))
        page(nightPage("games"))
        compare(store.count, 1)
        compare(store.notice.kind, "", "the other add-on's list was read well")
    }
    // Live TV's own first read failing: its panel, never the line.
    function test_a_failed_first_read_shows_no_line_data() {
        return [
            { tag: "unknown code", error: "unknown" },
            { tag: "known code", error: "unavailable" },
            { tag: "no answer", error: "none" }
        ]
    }
    function test_a_failed_first_read_shows_no_line(data) {
        open()
        var error = data.error === "unknown" ? liveApiClient.unknownTo(500)
                  : data.error === "unavailable" ? liveApiClient.unavailable() : liveApiClient.noAnswer()
        liveApiClient.failLatest("providers", error)
        pass()
        compare(store.state, "unreachable")
        compare(store.notice.kind, "")
        verify(store.panel.text !== "")
        verify(store.refresh())
        liveApiClient.failLatest("providers", error)
        pass()
        compare(store.state, "unreachable")
        compare(store.notice.kind, "", "a Try again failing too")
    }

    // 15
    function test_notice_order_and_words() {
        apiClient.liveEgressStatus = apiClient.sampleEgress({ ready: false, mode: "require_protected" })
        open()
        index(liveApiClient.sampleTwoProviders(), liveApiClient.sampleCatalogsNeedingAccount())
        page(liveApiClient.samplePage("sports"))
        compare(store.notice.kind, "vpn", "the VPN line first")
        compare(store.notice.text, "Live TV must use the VPN, and the VPN isn't ready.")
        apiClient.clearLiveEgress("Profile changed.")
        compare(store.notice.kind, "account")
        compare(store.notice.tone, "orange")
        compare(store.notice.text, "Night Sports needs its account.")
        compare(store.notice.button, "Connect Night Sports…")
        compare(store.notice.action, "connect")
        compare(store.notice.addonId, ids().nightSports)

        init()
        someoneElse()
        open()
        index(liveApiClient.sampleTwoProviders(), liveApiClient.sampleCatalogsNeedingAccount())
        page(liveApiClient.samplePage("sports"))
        compare(store.notice.kind, "account")
        compare(store.notice.tone, "calm")
        compare(store.notice.note, "Ask the owner of the server.")
        compare(store.notice.button, "")

        init()
        open()
        var catalogs = twoReadyCatalogs()
        catalogs.catalogs = catalogs.catalogs.filter(function(one) { return one.providerId === testCase.ids().localChannels })
        catalogs.partial = true
        catalogs.errors = [liveApiClient.timedOut(ids().nightSports)]
        index(twoReady(), catalogs)
        var stalePage = liveApiClient.samplePage("sports")
        stalePage.stale = true
        page(stalePage)
        compare(store.notice.kind, "unreached", "couldn't reach before an older copy")
        compare(store.notice.tone, "calm")
        compare(store.notice.text, "Couldn't reach Night Sports.")
        compare(store.notice.button, "")

        init()
        open()
        index()
        var older = liveApiClient.samplePage("sports")
        older.stale = true
        page(older)
        compare(store.notice.kind, "stale")
        compare(store.notice.action, "refresh")
    }

    // 16
    function test_the_list_last_chosen_in_each_addon_is_remembered() {
        open()
        index(twoReady(), twoReadyCatalogs())
        page(liveApiClient.samplePage("sports"))
        verify(store.chooseList("news"))
        page(liveApiClient.samplePage("news"))
        verify(store.chooseAddon(ids().nightSports))
        compare(mustAsk("page").catalogId, "games")
        page(nightPage("games"))
        verify(store.chooseList("replays"))
        page(nightPage("replays"))
        verify(store.chooseAddon(ids().localChannels))
        compare(mustAsk("page").catalogId, "news", "the list last chosen in that add-on")
        compare(store.listId, "news")
        page(liveApiClient.samplePage("news"))
        verify(store.chooseAddon(ids().nightSports))
        compare(mustAsk("page").catalogId, "replays")
        page(nightPage("replays"))
        timer("liveClock").triggered()
        index(twoReady(), twoReadyCatalogs())
        compare(mustAsk("page").providerId, ids().nightSports, "a read keeps the add-on chosen")
        compare(mustAsk("page").catalogId, "replays")
    }

    // 17
    function test_filters_belong_to_their_list() {
        open()
        index(undefined, catalogsWithSearch())
        page(liveApiClient.samplePage("sports"))
        verify(store.setFilter("sport", "football"))
        compare(mustAsk("page").filters, { sport: "football" })
        page(liveApiClient.samplePage("sports"))
        compare(store.filterCount, 1)
        verify(store.anyFilterSet)
        verify(store.chooseList("news"))
        compare(mustAsk("page").filters, {}, "values set on Sports are not sent on News")
        compare(store.filterCount, 0)
        verify(!store.anyFilterSet)
        page(liveApiClient.samplePage("news"))
        verify(store.chooseList("sports"))
        compare(mustAsk("page").filters, { sport: "football" }, "coming back sends Sports' own")
        compare(store.filters, { sport: "football" })
        page(liveApiClient.samplePage("sports"))
        verify(store.setFilter("live_now", false) === false, "the default is not a change")
        verify(store.setFilter("live_now", true))
        verify(store.setFilter("q", "  harbor  "))
        compare(mustAsk("page").filters, { live_now: true, q: "harbor", sport: "football" })
        page(liveApiClient.samplePage("sports"))
        compare(store.filterCount, 1, "the search and the on/off filter of the top row are not counted")
        verify(store.setFilter("teams", ["harbor", "nowhere"]))
        compare(mustAsk("page").filters.teams, ["harbor"], "only values the list offers")
        page(liveApiClient.samplePage("sports"))
        compare(store.filterCount, 2)
        verify(store.setFilter("sport", undefined))
        verify(store.setFilter("teams", []))
        page(liveApiClient.samplePage("sports"))
        compare(store.filterCount, 0)
        verify(store.anyFilterSet, "the top row's two still count for anything set")
        verify(store.setFilter("live_now", false))
        compare(mustAsk("page").filters, { q: "harbor" }, "back to the default is not sent")
        page(liveApiClient.samplePage("sports"))
        verify(store.setFilter("sport", "tennis"))
        page(liveApiClient.samplePage("sports"))
        verify(!store.setFilter("unknown", "x"), "a filter the list does not define")
        // The list's new definition drops the single choice: its value goes at the next read.
        timer("liveClock").triggered()
        var changed = catalogsWithSearch()
        changed.catalogs[0].filters.shift()
        index(undefined, changed)
        compare(mustAsk("page").filters, { q: "harbor" })
        page(liveApiClient.samplePage("sports"))
        compare(store.filters, { q: "harbor" })
    }

    // 18
    function test_a_filter_change_reads_from_the_start_and_dims() {
        open()
        index()
        page(liveApiClient.sampleLongPage("sports", 0, 40, "c1"))
        verify(store.showMore())
        page(liveApiClient.sampleLongPage("sports", 40, 40, ""))
        compare(store.pagesShown, 2)
        verify(store.setFilter("sport", "football"))
        var first = mustAsk("page")
        compare(first.cursor, "", "from the start")
        verify(store.dimmed, "the cards stay, dimmed, until the answer")
        compare(store.count, 80)
        verify(!store.refreshBusy)
        verify(store.setFilter("live_now", true))
        var second = mustAsk("page")
        verify(!liveApiClient.isOut(first.id), "a second change cancels the first's request")
        verify(liveApiClient.isOut(second.id))
        page(liveApiClient.samplePage("sports", { liveNow: true }))
        verify(!store.dimmed)
        compare(store.count, 2)
        compare(store.pagesShown, 1)
    }

    // 19
    function test_show_more_appends_and_skips_held_keys() {
        open()
        index()
        page(liveApiClient.sampleLongPage("sports", 0, 40, "c1"))
        verify(store.hasMore)
        var before = keys()
        spiesClear()
        verify(store.showMore())
        verify(store.moreBusy)
        compare(mustAsk("page").cursor, "c1")
        verify(!store.showMore(), "one at a time")
        var next = liveApiClient.sampleLongPage("sports", 40, 40, "")
        next.items.unshift(liveApiClient.sampleLongPage("sports", 39, 1, "").items[0])
        page(next)
        compare(store.count, 81)
        compare(keys().slice(0, 40), before, "the held rows stay as they are")
        compare(keys()[40], before[39] + "#2", "a repeat of a held programme gets the next number")
        compare(changedSpy.count + removedSpy.count + resetSpy.count, 0)
        compare(insertedSpy.count, 1)
        compare(store.pagesShown, 2)
        verify(!store.hasMore)
        verify(!store.moreBusy)
        verify(!store.showMore(), "no more to show")
    }

    // 20
    function test_show_more_failure_is_said_on_its_row() {
        open()
        index()
        page(liveApiClient.sampleLongPage("sports", 0, 40, "c1"))
        verify(store.showMore())
        liveApiClient.failLatest("page", liveApiClient.timedOut(ids().localChannels))
        pass()
        compare(store.moreFailure.words, "The add-on didn't answer in time.")
        verify(store.moreFailure.canRetry)
        verify(!store.moreBusy)
        compare(store.count, 40, "the cards stay")
        compare(store.state, "shown")
        verify(store.showMore(), "Try again")
        compare(store.moreFailure.words, undefined)
        page(liveApiClient.sampleLongPage("sports", 40, 40, ""))
        compare(store.count, 80)
    }

    // 21
    function test_show_more_run_out_reads_again_and_asks_once_more() {
        open()
        index()
        page(liveApiClient.sampleLongPage("sports", 0, 40, "old"))
        verify(store.showMore())
        liveApiClient.failLatest("page", liveApiClient.runOut())
        pass()
        compare(store.readKind, "again", "the list is read again")
        verify(store.moreBusy, "the button stays busy")
        var at = sentCount()
        index()
        compare(mustAsk("page").cursor, "")
        page(liveApiClient.sampleLongPage("sports", 0, 40, "fresh"))
        compare(mustAsk("page").cursor, "fresh", "then one more by itself with the fresh place")
        verify(store.moreBusy)
        page(liveApiClient.sampleLongPage("sports", 40, 40, ""))
        compare(store.count, 80)
        verify(!store.moreBusy)
        compare(store.moreFailure.words, undefined)

        init()
        open()
        index()
        page(liveApiClient.sampleLongPage("sports", 0, 40, "old"))
        verify(store.showMore())
        liveApiClient.failLatest("page", liveApiClient.runOut())
        pass()
        index()
        page(liveApiClient.sampleLongPage("sports", 0, 40, "fresh"))
        var count = sentCount()
        liveApiClient.failLatest("page", liveApiClient.runOut())
        pass()
        compare(sentCount(), count, "asked once more, no third time")
        compare(store.moreFailure.words, "This list has changed. Refresh to see the latest.")
        verify(!store.moreBusy)
    }

    // Past four pages, the place for "more" that ran out is renewed by reading every page on show
    // again, so the "Show more" asked by itself goes out with a fresh place.
    function test_show_more_run_out_past_four_pages_reads_every_page_again() {
        open()
        index()
        page(liveApiClient.sampleLongPage("sports", 0, 40, "c1"))
        for (var p = 1; p < 6; ++p) {
            verify(store.showMore())
            page(liveApiClient.sampleLongPage("sports", p * 40, 40, "c" + (p + 1)))
        }
        compare(store.pagesShown, 6)
        compare(store.cursor, "c6")
        clock += 16 * 60000
        verify(store.showMore())
        compare(mustAsk("page").cursor, "c6")
        liveApiClient.failLatest("page", liveApiClient.runOut())
        pass()
        compare(store.readKind, "again")
        index()
        compare(mustAsk("page").cursor, "", "page one has no cursor")
        for (var n = 0; n < 6; ++n) {
            page(liveApiClient.sampleLongPage("sports", n * 40, 40, "n" + (n + 1)))
            compare(mustAsk("page").cursor, "n" + (n + 1), "after page " + (n + 1))
        }
        verify(store.moreBusy, "then one more by itself with the fresh place")
        compare(store.pagesShown, 6)
        page(liveApiClient.sampleLongPage("sports", 240, 40, ""))
        compare(store.count, 280)
        compare(store.pagesShown, 7)
        verify(!store.moreBusy)
        compare(store.moreFailure.words, undefined)

        // A read by the clock still reads four pages, and keeps the rest.
        var at = sentCount()
        timer("liveClock").triggered()
        index()
        for (var c = 0; c < 4; ++c) {
            page(liveApiClient.sampleLongPage("sports", c * 40, 40, "k" + (c + 1)))
        }
        compare(kinds().slice(at), ["providers", "catalogs", "page", "page", "page", "page"])
        compare(store.count, 280)
        compare(store.pagesShown, 7)
    }

    // A mark that an add-on needs its account lasts until the next whole read.
    function test_an_account_mark_lasts_until_the_next_whole_read() {
        someoneElse()
        shown()
        verify(store.play(rowTitled("Harbor City FC vs Northgate United").key))
        liveApiClient.failLatest("item", liveApiClient.accountRequired(ids().localChannels))
        pass()
        compare(store.notice.kind, "account", "marked at once")
        clock += 5 * 60000
        var at = sentCount()
        timer("liveClock").triggered()
        index()
        compare(kinds().slice(at), ["providers", "catalogs", "page"], "the add-on's page is asked again")
        page(liveApiClient.samplePage("sports"))
        compare(store.state, "shown")
        compare(store.notice.kind, "")
        verify(!store.addons[0].needsAccount)
        verify(!store.addons[0].greyed)

        // Still needing it: its page says so again in that read, and it is marked again.
        init()
        shown()
        verify(store.play(rowTitled("Harbor City FC vs Northgate United").key))
        liveApiClient.failLatest("item", liveApiClient.accountRequired(ids().localChannels))
        pass()
        timer("liveClock").triggered()
        index()
        liveApiClient.failLatest("page", liveApiClient.accountRequired(ids().localChannels))
        pass()
        compare(store.state, "nothingReady")
        compare(store.notice.kind, "account")
    }

    // The five-minute clock starts anew when a whole read ends.
    function test_the_five_minute_clock_starts_anew_after_a_whole_read() {
        var data = liveApiClient.samplePage("news")
        data.items[1].startsAt = liveApiClient.now + 100000
        shown(data)
        clockSpy.target = timer("liveClock")
        clockSpy.clear()
        verify(store.refresh())
        index()
        compare(clockSpy.count, 0, "not while the read is out")
        page(data)
        verify(clockSpy.count >= 2, "a Refresh that ended starts the clock anew")
        verify(timer("liveClock").running)

        clockSpy.clear()
        clock += 2 * 60000
        timer("liveMinute").triggered()
        compare(store.readKind, "clock", "the clock passed a listed start")
        index()
        page(data)
        verify(clockSpy.count >= 2, "the minute's read that ended starts it anew")
        verify(timer("liveClock").running)

        clockSpy.clear()
        verify(store.refresh())
        liveApiClient.failLatest("providers", liveApiClient.noAnswer())
        pass()
        verify(clockSpy.count >= 2, "a read that failed ended too")
        verify(timer("liveClock").running)
        store.active = false
        verify(!timer("liveClock").running, "it still stops out of sight")
        store.active = true
        verify(timer("liveClock").running)
    }

    // A retry that fell due out of sight goes out on return only within the two minutes.
    function test_a_waiting_retry_fires_on_return_only_within_two_minutes() {
        open()
        liveApiClient.failLatest("providers", liveApiClient.noAnswer())
        pass()
        store.active = false
        timer("liveFirstRetry").triggered()
        clock += 10 * 60000
        var at = sentCount()
        store.active = true
        pass()
        compare(sentCount(), at, "after the two minutes nothing is asked on return")
        compare(store.state, "unreachable")
        verify(!timer("liveFirstRetry").running)
        compare(store.panel.button, "Try again", "the panel waits for the press")
        compare(store.panel.line, "")

        init()
        open()
        liveApiClient.failLatest("providers", liveApiClient.noAnswer())
        pass()
        store.active = false
        clock += 15000
        timer("liveFirstRetry").triggered()
        clock += 30000
        at = sentCount()
        store.active = true
        compare(kinds().slice(at), ["providers", "catalogs"], "within the two minutes it goes out on return")
    }

    // A person's own Refresh that fails in nothingReady says so on the notice line.
    function test_a_failed_refresh_in_nothing_ready_is_said() {
        open()
        index(liveApiClient.sampleProviders(), { catalogs: [] })
        compare(store.state, "nothingReady")
        compare(store.notice.kind, "")
        verify(store.refresh())
        verify(store.refreshBusy)
        liveApiClient.failLatest("providers", liveApiClient.noAnswer())
        pass()
        compare(store.state, "nothingReady")
        verify(!store.refreshBusy)
        compare(store.notice.kind, "stale")
        compare(store.notice.text, "This list may be out of date.")
        compare(store.notice.button, "Refresh")
        verify(store.refresh())
        index(liveApiClient.sampleProviders(), { catalogs: [] })
        compare(store.notice.kind, "", "a read that works takes it away")

        // A read by the clock that fails still says nothing.
        timer("liveClock").triggered()
        liveApiClient.failLatest("providers", liveApiClient.noAnswer())
        pass()
        compare(store.notice.kind, "")
    }

    // A person's own Refresh that fails while an add-on's account line stands: the line and its
    // button stay, and its note says the app couldn't check again, until the next read ends.
    function test_a_failed_refresh_under_the_account_line_is_said_on_its_note() {
        open()
        index(liveApiClient.sampleTwoProviders(), { catalogs: [] })
        compare(store.state, "nothingReady")
        compare(store.notice.kind, "account")
        compare(store.notice.note, "")
        verify(store.refresh())
        liveApiClient.failLatest("providers", liveApiClient.noAnswer())
        pass()
        compare(store.state, "nothingReady")
        compare(store.notice.kind, "account", "the account line stays")
        compare(store.notice.button, "Connect Night Sports…")
        compare(store.notice.action, "connect")
        compare(store.notice.note, "Couldn't check again just now.")

        // The next read that ends takes the note away, even one by the clock that fails.
        timer("liveClock").triggered()
        liveApiClient.failLatest("providers", liveApiClient.noAnswer())
        pass()
        compare(store.notice.kind, "account")
        compare(store.notice.note, "")

        // A read that works takes it away too.
        verify(store.refresh())
        liveApiClient.failLatest("providers", liveApiClient.noAnswer())
        pass()
        compare(store.notice.note, "Couldn't check again just now.")
        verify(store.refresh())
        index(liveApiClient.sampleTwoProviders(), { catalogs: [] })
        compare(store.notice.note, "")

        // On a list that is shown, the same.
        init()
        open()
        index(liveApiClient.sampleTwoProviders(), liveApiClient.sampleCatalogsNeedingAccount())
        page(liveApiClient.samplePage("sports"))
        compare(store.state, "shown")
        compare(store.notice.kind, "account")
        verify(store.refresh())
        liveApiClient.failLatest("providers", liveApiClient.noAnswer())
        pass()
        compare(store.notice.kind, "account")
        compare(store.notice.note, "Couldn't check again just now.")

        // Someone who is not the owner: the new sentence comes before "Ask the owner".
        init()
        someoneElse()
        open()
        index(liveApiClient.sampleTwoProviders(), { catalogs: [] })
        compare(store.notice.note, "Ask the owner of the server.")
        verify(store.refresh())
        liveApiClient.failLatest("providers", liveApiClient.noAnswer())
        pass()
        compare(store.notice.kind, "account")
        compare(store.notice.button, "")
        compare(store.notice.note, "Couldn't check again just now. Ask the owner of the server.")
    }

    // In nothingReady with one add-on that needs its account the line says it alone.
    function test_nothing_ready_with_one_addon_needing_its_account_shows_the_line_alone() {
        open()
        index()
        liveApiClient.failLatest("page", liveApiClient.accountRequired(ids().localChannels))
        pass()
        compare(store.state, "nothingReady")
        compare(store.notice.kind, "account")
        compare(store.notice.button, "Connect Local Channels…")
        compare(store.panel.text, "", "no panel under the line")
        compare(store.panel.button, "")

        init()
        someoneElse()
        open()
        index()
        liveApiClient.failLatest("page", liveApiClient.accountRequired(ids().localChannels))
        pass()
        compare(store.notice.kind, "account")
        compare(store.notice.note, "Ask the owner of the server.")
        compare(store.panel.text, "")

        // Two add-ons: the panel stays, with no button of its own.
        init()
        open()
        index(liveApiClient.sampleTwoProviders(), { catalogs: [] })
        compare(store.state, "nothingReady")
        compare(store.notice.button, "Connect Night Sports…")
        compare(store.panel.text, "Live TV can't be shown right now.")
        compare(store.panel.button, "")

        // The VPN's line holds the notice: the panel says why, with its own Connect.
        init()
        apiClient.liveEgressStatus = apiClient.sampleEgress({ ready: false, mode: "require_protected" })
        open()
        index()
        liveApiClient.failLatest("page", liveApiClient.accountRequired(ids().localChannels))
        pass()
        compare(store.notice.kind, "vpn")
        compare(store.panel.text, "Live TV can't be shown right now.")
        compare(store.panel.button, "Connect Local Channels…")

        // One add-on with no list: the panel says why.
        init()
        open()
        index(liveApiClient.sampleProviders(), { catalogs: [] })
        compare(store.notice.kind, "")
        compare(store.panel.text, "Live TV can't be shown right now.")
    }

    // Live switched off between the index and the pages of the first read.
    function test_first_read_two_gone_lists_mean_switched_off() {
        open()
        index()
        liveApiClient.failLatest("page", liveApiClient.switchedOff())
        pass()
        compare(mustAsk("page").catalogId, "news", "the next list, once")
        liveApiClient.failLatest("page", liveApiClient.switchedOff())
        pass()
        compare(store.state, "off")
        compare(store.panel.text, "Live TV is switched off on this server.")
        compare(store.panel.button, "")
        verify(!timer("liveFirstRetry").running)
        verify(timer("liveClock").running)
    }

    // 22
    function test_the_play_button_reads_then_opens_the_player() {
        shown()
        var row = rowTitled("Harbor City FC vs Northgate United")
        verify(store.play(row.key))
        var asked = mustAsk("item")
        compare(asked.itemKey, row.itemKey, "the row's newest key, read at the press")
        compare(store.playing, row.key)
        verify(rowTitled("Harbor City FC vs Northgate United").playBusy)
        verify(!store.play(rowTitled("Coast Road Rally, Stage 6").key), "one at a time")
        verify(liveApiClient.answer(asked.id, liveApiClient.sampleItem("Harbor City FC vs Northgate United")))
        var handed = liveApiClient.handed(asked.id)
        compare(opens.length, 1)
        compare(opens[0].kind, "player")
        var h = opens[0].what
        compare(Object.keys(h).sort(), ["itemKey", "listedEnd", "programme", "provider", "providerId", "streamOptionKey", "title"],
                "exactly the player's names but its stack, which the page adds")
        compare(h.providerId, ids().localChannels)
        compare(h.itemKey, handed.item.itemKey, "the newest key, from the answer")
        compare(h.streamOptionKey, handed.streams[0].streamOptionKey, "the first picture")
        compare(h.title, "Harbor City FC vs Northgate United")
        compare(typeof h.listedEnd, "number")
        compare(h.listedEnd, handed.item.endsAt.getTime())
        compare(Object.keys(h.provider).sort(), ["accountState", "extensionId", "instanceId", "name", "providerId"])
        compare(h.provider.instanceId, ids().localChannelsInstance)
        compare(h.programme.key, row.key, "the card's copy")
        compare(h.programme.playBusy, false, "taken as the card was before the press")
        compare(store.playing, "")
        verify(!rowTitled("Harbor City FC vs Northgate United").playBusy)

        // A programme on now without an end: null, never NaN.
        var rally = rowTitled("Coast Road Rally, Stage 6")
        verify(store.play(rally.key))
        var noEnd = liveApiClient.sampleItem("Coast Road Rally, Stage 6")
        noEnd.item.endsAt = null
        verify(liveApiClient.answerLatest("item", noEnd))
        compare(opens.length, 2)
        compare(opens[1].kind, "player")
        compare(opens[1].what.listedEnd, null)
    }

    // 23
    function test_the_play_button_opens_the_programme_when_it_cannot_play() {
        shown()
        var key = rowTitled("Harbor City FC vs Northgate United").key
        verify(!store.play(rowTitled("Evening Open, Quarter-finals").key), "a card that is not on now has no play button")

        verify(store.play(key))
        var nothing = liveApiClient.sampleItem("Harbor City FC vs Northgate United")
        nothing.streams = []
        liveApiClient.answerLatest("item", nothing)
        compare(opens[0].kind, "programme", "nothing to play")
        compare(opens[0].what.given.data.streams.length, 0)
        compare(opens[0].what.card.key, key)
        compare(opens[0].what.providerId, ids().localChannels)
        compare(opens[0].what.addon.extensionId, ids().localChannelsExtension)

        verify(store.play(key))
        var ended = liveApiClient.sampleItem("Harbor City FC vs Northgate United")
        ended.item.status = "ended"
        liveApiClient.answerLatest("item", ended)
        compare(opens[1].kind, "programme", "no longer on now")
        compare(opens[1].what.given.data.item.status, "ended")

        verify(store.play(key))
        liveApiClient.failLatest("item", liveApiClient.unavailable())
        pass()
        compare(opens[2].kind, "programme", "a failure")
        compare(opens[2].what.given.error.code, "LIVE_PROVIDER_UNAVAILABLE")

        verify(store.play(key))
        liveApiClient.failLatest("item", liveApiClient.accountRequired(ids().localChannels))
        pass()
        compare(opens[3].kind, "programme")
        compare(opens[3].what.given.error.code, "LIVE_ACCOUNT_REQUIRED")
        compare(store.notice.kind, "account", "the add-on is marked as needing its account")

        verify(store.play(key))
        liveApiClient.answerLatest("item", liveApiClient.sampleItem("Harbor City FC vs Northgate United"))
        compare(opens[4].kind, "programme", "needs its account: the programme's page says so")
        compare(store.playing, "")
    }

    // 24
    function test_a_card_going_while_its_play_button_is_busy() {
        shown()
        var row = rowTitled("Harbor City FC vs Northgate United")
        verify(store.play(row.key))
        var item = mustAsk("item")
        timer("liveClock").triggered()
        index()
        page(sportsWith(function(data) { data.items.shift() }))
        compare(rowTitled("Harbor City FC vs Northgate United"), null, "the card went")
        verify(liveApiClient.answer(item.id, liveApiClient.sampleItem("Harbor City FC vs Northgate United")))
        compare(opens.length, 1, "its end still opens")
        compare(opens[0].kind, "player")
        compare(opens[0].what.programme.title, "Harbor City FC vs Northgate United", "from the copy")
        compare(store.playing, "")

        init()
        shown()
        verify(store.play(rowTitled("Harbor City FC vs Northgate United").key))
        var lost = mustAsk("item")
        liveApiClient.changeContext()
        pass()
        liveApiClient.answer(lost.id, liveApiClient.sampleItem("Harbor City FC vs Northgate United"))
        compare(opens.length, 0, "the store started anew: nothing opens")
        compare(store.playing, "")

        init()
        shown()
        verify(store.play(rowTitled("Harbor City FC vs Northgate United").key))
        store.active = false
        liveApiClient.answerLatest("item", liveApiClient.sampleItem("Harbor City FC vs Northgate United"))
        compare(opens.length, 0, "the person left: nothing opens")
        compare(store.playing, "")
    }

    // 25
    function test_the_chosen_list_vanishing_chooses_anew() {
        shown()
        timer("liveClock").triggered()
        var catalogs = liveApiClient.sampleCatalogs()
        catalogs.catalogs.shift()
        index(undefined, catalogs)
        compare(mustAsk("page").catalogId, "news", "the list now chosen")
        page(liveApiClient.samplePage("news"))
        compare(store.listId, "news")
        compare(titles(), ["Evening Bulletin", "The Weather Hour"])
    }
    function test_a_partial_answer_keeps_the_choice() {
        shown()
        timer("liveClock").triggered()
        index(undefined, liveApiClient.sampleCatalogsPartial())
        var asked = mustAsk("page")
        compare(asked.catalogId, "sports", "the choice is kept and its pages read")
        page(liveApiClient.samplePage("sports"))
        compare(store.state, "shown")
        compare(store.listId, "sports")
        compare(store.addonId, ids().localChannels)
        compare(store.lists.length, 3, "the lists held stay")
        compare(store.count, 4)
    }

    // 26
    function test_context_change_starts_anew() {
        shown()
        var generation = store.generation
        liveApiClient.changeContext()
        compare(store.count, 0, "rows cleared")
        compare(store.state, "loading")
        compare(store.addons.length, 0)
        compare(store.generation, generation + 1)
        var at = sentCount()
        pass()
        compare(kinds().slice(at), ["providers", "catalogs"], "one first read on the next turn")
        pass()
        compare(kinds().slice(at), ["providers", "catalogs"])
        index()
        page(liveApiClient.samplePage("sports"))
        compare(store.state, "shown")

        init()
        shown()
        var before = sentCount()
        apiClient.forgetSignIn()
        pass()
        compare(store.state, "signedOut")
        compare(store.count, 0)
        compare(sentCount(), before, "nothing sent")
        verify(!timer("liveClock").running)
        timer("liveClock").triggered()
        compare(sentCount(), before)
    }

    // 27
    function test_account_set_up_of_its_addon_reads_again() {
        open()
        index(liveApiClient.sampleTwoProviders(), liveApiClient.sampleCatalogsNeedingAccount())
        page(liveApiClient.samplePage("sports"))
        var before = sentCount()
        apiClient.extensionAccountSetupCompleted("elx:somebody/other-live", "0d1e2f3a-4b5c-4d6e-8f70-81a2b3c4d5e6", "setup-1")
        compare(sentCount(), before, "another add-on's set-up does nothing")
        apiClient.extensionAccountSetupCompleted(ids().nightSportsExtension, "0d1e2f3a-4b5c-4d6e-8f70-81a2b3c4d5e6", "setup-2")
        compare(sentCount(), before, "the same add-on with another copy does nothing")
        apiClient.extensionAccountSetupCompleted(ids().nightSportsExtension, liveApiClient.ids.nightSportsInstance, "setup-3")
        compare(kinds().slice(before), ["providers", "catalogs"])
        compare(store.readKind, "account")
        index(liveApiClient.sampleTwoProviders(), liveApiClient.sampleCatalogsNeedingAccount())
        page(liveApiClient.samplePage("sports"))

        store.active = false
        clock += 60000
        var out = sentCount()
        apiClient.extensionAccountSetupCompleted(ids().nightSportsExtension, liveApiClient.ids.nightSportsInstance, "setup-4")
        compare(sentCount(), out, "out of sight: nothing asked now")
        store.active = true
        compare(kinds().slice(out), ["providers", "catalogs"], "but on coming back")
    }

    // 28
    function test_the_minute_moves_the_words_without_asking() {
        shown()
        var before = rowTitled("Harbor City FC vs Northgate United")
        var at = sentCount()
        spiesClear()
        clock += 10 * 60000
        timer("liveMinute").triggered()
        var after = rowTitled("Harbor City FC vs Northgate United")
        verify(after.progress > before.progress, "the line of progress follows the clock")
        compare(after.stateWord, "On now", "the state word is not guessed from the clock")
        compare(sentCount(), at, "no request")
        verify(changedSpy.count > 0)
        compare(resetSpy.count + insertedSpy.count + removedSpy.count, 0)
        compare(timer("liveMinute").interval, 60000)
    }
    function test_the_clock_passing_a_start_reads_at_most_once_a_minute() {
        var data = liveApiClient.samplePage("news")
        data.items[1].startsAt = liveApiClient.now + 100000
        data.items[0].endsAt = liveApiClient.now + 130000
        shown(data)
        var at = sentCount()
        clock += 60000
        timer("liveMinute").triggered()
        compare(sentCount(), at, "nothing passed yet")
        clock += 50000
        timer("liveMinute").triggered()
        compare(kinds().slice(at), ["providers", "catalogs"], "a listed start passed: a read by the clock")
        compare(store.readKind, "clock")
        index()
        var same = liveApiClient.samplePage("news")
        same.items[1].startsAt = liveApiClient.now + 100000
        same.items[0].endsAt = liveApiClient.now + 130000
        page(same)
        at = sentCount()
        clock += 30000
        timer("liveMinute").triggered()
        compare(sentCount(), at, "an end passed, but the clock read only 30 seconds ago")
        clock += 35000
        timer("liveMinute").triggered()
        compare(kinds().slice(at), ["providers", "catalogs"], "the passing is kept until a minute has gone")
    }

    // 29
    function test_never_writes_into_what_the_client_gave() {
        var writes = []
        function guarded(value, path) {
            if (value === null || typeof value !== "object" || value instanceof Date) {
                return value
            }
            var target = value instanceof Array ? [] : ({})
            for (var key in value) {
                target[key] = guarded(value[key], path + "." + key)
            }
            return new Proxy(target, {
                set: function(t, name, v) { writes.push(path + "." + String(name)); return true },
                deleteProperty: function(t, name) { writes.push("delete " + path + "." + String(name)); return true },
                defineProperty: function(t, name, d) { writes.push("define " + path + "." + String(name)); return true }
            })
        }
        open()
        var providers = liveApiClient.lastSent("providers")
        var catalogs = liveApiClient.lastSent("catalogs")
        liveApiClient.browseAnswered(providers.id, providers.generation, "providers", guarded(liveApiClient.sampleTwoProviders(), "providers"))
        liveApiClient.browseAnswered(catalogs.id, catalogs.generation, "catalogs",
                                     guarded(liveApiClient.sampleCatalogsNeedingAccount(), "catalogs"))
        var asked = mustAsk("page")
        liveApiClient.browseAnswered(asked.id, asked.generation, "page", guarded(liveApiClient.samplePage("sports"), "page"))
        compare(store.state, "shown")
        compare(store.count, 4)
        verify(store.setFilter("sport", "football"))
        verify(store.play(rowTitled("Harbor City FC vs Northgate United").key))
        var item = mustAsk("item")
        liveApiClient.browseAnswered(item.id, item.generation, "item",
                                     guarded(liveApiClient.sampleItem("Harbor City FC vs Northgate United"), "item"))
        compare(opens.length, 1)
        compare(writes, [], "nothing written into what the client gave")
        // What it keeps is its own copy.
        verify(Array.isArray(store.addons))
        verify(Array.isArray(store.lists))
        verify(Array.isArray(store.lists[0].filters))
        verify(Array.isArray(opens[0].what.programme.badges))
    }

    function test_rows_and_hand_overs_are_plain_copies() {
        shown()
        var key = rowTitled("Harbor City FC vs Northgate United").key
        var copy = store.rowOf(key)
        compare(copy.title, "Harbor City FC vs Northgate United")
        copy.title = "changed"
        compare(store.rowOf(key).title, "Harbor City FC vs Northgate United", "a copy, not the row")
        compare(store.rowOf("nothing"), null)
        var fresh = store.freshKeyOf(key)
        compare(fresh.itemKey, rowTitled("Harbor City FC vs Northgate United").itemKey)
        compare(fresh.providerId, ids().localChannels)
        compare(store.freshKeyOf("nothing"), null)
        compare(store.providerOf(ids().localChannels), { providerId: ids().localChannels, name: "Local Channels",
                extensionId: ids().localChannelsExtension, instanceId: ids().localChannelsInstance, accountState: "not_required" })
        compare(store.providerOf("nothing"), null)
        compare(store.addonOf(ids().localChannels).instanceId, ids().localChannelsInstance)
    }

    // The Live client can refuse a request inside the call that sends it, before the call returns
    // its number. Each read and the play button end exactly as when the refusal comes later.
    function test_a_refusal_inside_the_call_ends_as_one_told_later() {
        // The first read's add-ons.
        liveApiClient.refuseInside = liveApiClient.authQueueFull()
        liveApiClient.refuseInsideKinds = ["providers"]
        open()
        pass()
        compare(store.state, "unreachable", "the first read's add-ons")
        compare(store.failure.code, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        verify(!store.reading)
        compare(liveApiClient.outIds().length, 0, "the rest of the read is let go")

        // The first read's lists.
        init()
        liveApiClient.refuseInside = liveApiClient.baseUrlInvalid()
        liveApiClient.refuseInsideKinds = ["catalogs"]
        open()
        pass()
        compare(store.state, "unreachable", "the first read's lists")
        compare(store.failure.code, "LIVE_CLIENT_BASE_URL_INVALID")
        verify(!store.reading)
        liveApiClient.refuseInside = null
        verify(store.refresh(), "Try again reads again")
        index()
        page(liveApiClient.samplePage("sports"))
        compare(store.state, "shown")

        // The first read's page.
        init()
        liveApiClient.refuseInside = liveApiClient.authQueueFull()
        liveApiClient.refuseInsideKinds = ["page"]
        open()
        index()
        pass()
        compare(store.state, "unreachable", "the first read's page")
        verify(!store.reading)

        // The person's own Refresh.
        init()
        shown()
        liveApiClient.refuseInside = liveApiClient.authQueueFull()
        liveApiClient.refuseInsideKinds = ["providers"]
        verify(store.refresh())
        pass()
        verify(!store.reading, "a Refresh")
        compare(store.state, "shown")
        compare(store.notice.kind, "stale", "the Refresh is told it failed")
        liveApiClient.refuseInside = null
        verify(store.refresh(), "and can be pressed again")

        // A choice of list.
        init()
        shown()
        liveApiClient.refuseInside = liveApiClient.authQueueFull()
        liveApiClient.refuseInsideKinds = ["page"]
        verify(store.chooseList("news"))
        pass()
        verify(!store.reading, "a choice of list")
        compare(store.listFailure.code, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        compare(store.panel.action !== undefined, true)
        liveApiClient.refuseInside = null
        verify(store.chooseList("movies"), "another choice is taken")

        // "Show more".
        init()
        open()
        index()
        page(liveApiClient.sampleLongPage("sports", 0, 40, "c1"))
        liveApiClient.refuseInside = liveApiClient.authQueueFull()
        liveApiClient.refuseInsideKinds = ["page"]
        verify(store.showMore())
        pass()
        verify(!store.moreBusy, "Show more")
        compare(store.moreFailure.code, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        verify(store.moreFailure.canRetry)
        compare(store.count, 40)

        // The play button.
        init()
        shown()
        liveApiClient.refuseInside = liveApiClient.authQueueFull()
        liveApiClient.refuseInsideKinds = ["item"]
        var row = rowTitled("Harbor City FC vs Northgate United")
        verify(store.play(row.key))
        pass()
        compare(store.playing, "", "the play button")
        verify(!rowTitled("Harbor City FC vs Northgate United").playBusy)
        compare(opens.length, 1)
        compare(opens[0].kind, "programme")
        compare(opens[0].what.given.error.code, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        liveApiClient.refuseInside = null
        verify(store.play(rowTitled("Coast Road Rally, Stage 6").key), "pressed again")
    }

    // A cancellation told inside the call ends the read as one told later: nothing taken, and a
    // first read is asked for again.
    function test_a_cancellation_inside_the_call_ends_the_read() {
        liveApiClient.refuseInside = "cancel"
        liveApiClient.refuseInsideKinds = ["providers"]
        open()
        liveApiClient.refuseInside = null
        pass()
        verify(liveApiClient.sentOf("providers").length >= 2, "the first read is asked for again")
        index()
        page(liveApiClient.samplePage("sports"))
        compare(store.state, "shown")
        verify(!store.reading)
    }
}
