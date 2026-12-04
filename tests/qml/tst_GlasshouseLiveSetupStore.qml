import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse/live" as Live
import "support" as Support

// The store behind Live TV set-up, alone, on its stand-in: the Live client's administration calls
// and apiClient's VPN rule, profiles and add-on switch, both as unkind as the real ones (answers
// only on their own number or ticket, failures a turn later, lists that are not arrays, a world
// whose changes have their effects on the next read). What it asks and when, the rows it keeps in
// place, every change said where it was asked, the numbers it sends, Live switched off, and the
// sign-in, the server, the profile and the rights changing under it. No timer exists to drive; the
// store's clock is swapped.
TestCase {
    id: testCase
    name: "GlasshouseLiveSetupStore"
    when: windowShown

    // Fresh stand-ins for each test; the store finds them by these names, as it finds the app's.
    property var apiClient: null
    property var liveApiClient: null
    property var store: null
    property var keeper: null
    property var refused: []
    property int rowsTakenDown: 0
    property var drawn: []
    property int invalidRule: 0
    readonly property double epoch: Date.parse("2026-12-02T18:00:00Z")
    property double clock: epoch

    Component { id: standInMaker; Support.LiveSetupStandIn {} }
    Component { id: storeMaker; Live.LiveSetupStore {} }
    Component { id: keeperMaker; Live.LiveSetupKeeper {} }

    // Every row a list draws, as the page draws them: one delegate per row, which notes the
    // title it was first drawn with and when it is taken down.
    Component {
        id: rowDelegate
        Item {
            property bool foldOpen: false
            Component.onCompleted: testCase.drawn.push(String(model.title !== undefined ? model.title : model.name))
            Component.onDestruction: testCase.rowsTakenDown += 1
        }
    }
    Window {
        width: 400; height: 300
        visible: true
        Item {
            anchors.fill: parent
            Repeater { id: sourceRows; model: testCase.store ? testCase.store.sources : 0; delegate: rowDelegate }
            Repeater { id: peopleRows; model: testCase.store ? testCase.store.people : 0; delegate: rowDelegate }
            Repeater { id: watchingRows; model: testCase.store ? testCase.store.watching : 0; delegate: rowDelegate }
            Repeater { id: faultRows; model: testCase.store ? testCase.store.faults : 0; delegate: rowDelegate }
            Repeater { id: addressRows; model: testCase.store ? testCase.store.addresses : 0; delegate: rowDelegate }
            Repeater { id: keyRows; model: testCase.store ? testCase.store.keys : 0; delegate: rowDelegate }
        }
    }
    SignalSpy { id: sourcesReset; target: testCase.store ? testCase.store.sources : null; signalName: "modelReset" }
    SignalSpy { id: watchingReset; target: testCase.store ? testCase.store.watching : null; signalName: "modelReset" }
    SignalSpy { id: sourcesChanged; target: testCase.store ? testCase.store.sources : null; signalName: "dataChanged" }
    SignalSpy { id: watchingChanged; target: testCase.store ? testCase.store.watching : null; signalName: "dataChanged" }
    SignalSpy { id: startedSpy; target: testCase.store; signalName: "startedAnew" }
    SignalSpy { id: sheetSpy; target: testCase.store; signalName: "sheetSucceeded" }

    function init() {
        if (store !== null) {
            store.destroy()
            store = null
        }
        refused = []
        invalidRule = 0
        clock = epoch
        keeper = null
        apiClient = createTemporaryObject(standInMaker, testCase)
        liveApiClient = apiClient.live
        liveApiClient.now = epoch
        liveApiClient.failWith = function(message) { testCase.refused.push(message) }
        apiClient.world = apiClient.sampleWorld({})
        apiClient.requestFailed.connect(function(endpoint, words) {
            if (words === "Live egress policy selection is invalid.") {
                testCase.invalidRule += 1
            }
        })
    }
    function cleanup() {
        compare(refused.length, 0, "no call the stand-in refuses: " + refused.join("; "))
        compare(invalidRule, 0, "the store never calls the VPN rule's change with a shape the client refuses")
        if (store !== null) {
            store.active = false
            store.destroy()
            store = null
        }
        wait(0)
    }

    // ---- helpers ----

    function ids() { return liveApiClient.ids }
    function people() { return apiClient.setupIds }
    function local() { return liveApiClient.ids.localChannels }
    function kids() { return apiClient.setupIds.kidsProfile }

    // A store on the stand-in. options: world (sampleWorld's options), person (made before the
    // store), keeper (a keeper of its own), active (false to make it out of sight).
    function make(options) {
        var o = options || ({})
        if (o.world !== undefined) {
            apiClient.world = apiClient.sampleWorld(o.world)
        }
        if (o.person !== undefined && o.person !== "owner") {
            verify(apiClient.person(o.person), "the person " + o.person)
        }
        if (o.keeper === true) {
            keeper = createTemporaryObject(keeperMaker, testCase)
        }
        return remake(o.active !== false)
    }
    // Another store for the same stand-in and keeper, as the page makes one each time it opens.
    function remake(active) {
        store = createTemporaryObject(storeMaker, testCase, { keeper: keeper })
        store.now = function() { return testCase.clock }
        rowsTakenDown = 0
        drawn = []
        startedSpy.clear()
        sheetSpy.clear()
        if (active !== false) {
            store.active = true
        }
        return store
    }
    // A turn passes: the clients' posted failures and ticket ends, and whatever the store left
    // for later.
    function pass() {
        for (var i = 0; i < 3; ++i) {
            liveApiClient.turn()
            apiClient.turn()
            wait(0)
        }
    }
    function nameOf(sent) {
        return sent.kind === "admin" ? sent.operation : sent.kind === "providers" ? "browse" : sent.kind
    }
    function sentWith(id) {
        for (var i = 0; i < liveApiClient.sent.length; ++i) {
            if (liveApiClient.sent[i].id === id) {
                return liveApiClient.sent[i]
            }
        }
        return null
    }
    // The newest request of a kind still out: "browse", or an administration operation.
    function liveOut(name) {
        for (var i = liveApiClient.sent.length - 1; i >= 0; --i) {
            var one = liveApiClient.sent[i]
            if (nameOf(one) === name && one.wire && liveApiClient.isOut(one.id)) {
                return one.id
            }
        }
        return 0
    }
    function apiOut(kind) {
        return apiClient.newestOut(function(one) { return one.kind === kind })
    }
    // Every read out answered from the world. Returns how many.
    function answerReads() {
        var reads = ["browse", "adminProviders", "adminSessions", "keyState", "destinationRules"]
        var n = 0
        var out = liveApiClient.outIds().slice().sort(function(a, b) { return a - b })
        for (var i = 0; i < out.length; ++i) {
            var one = sentWith(out[i])
            if (one !== null && reads.indexOf(nameOf(one)) >= 0 && liveApiClient.answerWorld(out[i])) {
                n += 1
            }
        }
        while (apiOut("profileList") !== null) {
            apiClient.profileListArrives()
            n += 1
        }
        while (apiOut("egress") !== null) {
            apiClient.egressAnswer()
            n += 1
        }
        return n
    }
    // Every read answered, and the reads that follow, until nothing more is asked.
    function settle() {
        for (var round = 0; round < 8; ++round) {
            pass()
            if (answerReads() === 0) {
                pass()
                return
            }
        }
    }
    function opened(options) {
        make(options)
        settle()
        compare(store.state, "shown", "the page is shown")
        return store
    }
    // The change out answered from the world (or with data), and a turn passed.
    function answerOp(name, data) {
        var id = liveOut(name)
        verify(id > 0, name + " was sent")
        if (data === undefined) {
            liveApiClient.answerAdmin(id)
        } else {
            verify(liveApiClient.answerAdmin(id, data), name + " answered")
        }
        pass()
    }
    function failOp(name, error) {
        var id = liveOut(name)
        verify(id > 0, name + " was sent")
        verify(liveApiClient.failAdmin(id, error))
        pass()
    }
    function mark() {
        return { live: liveApiClient.sent.length, api: apiClient.calls.length }
    }
    // Every request asked since the mark, by name, sorted.
    function asked(since) {
        var m = since || ({ live: 0, api: 0 })
        var out = liveApiClient.sent.slice(m.live).map(function(one) { return testCase.nameOf(one) })
        var calls = apiClient.calls.slice(m.api).map(function(call) {
            return call.name === "fetchProfiles" ? "profiles" : call.name === "fetchLiveEgressStatus" ? "egress" : call.name
        }).filter(function(name) { return name !== "selectProfile" && name !== "logout" })
        return out.concat(calls).sort()
    }
    function count(list, name) {
        return list.filter(function(one) { return one === name }).length
    }
    function lastBody(name) {
        for (var i = liveApiClient.sent.length - 1; i >= 0; --i) {
            if (nameOf(liveApiClient.sent[i]) === name) {
                return liveApiClient.sent[i].body
            }
        }
        return null
    }
    function row(model, key) {
        var at = model.indexOfKey(key)
        return at < 0 ? null : model.get(at)
    }
    function foldValue(list, label) {
        for (var i = 0; i < list.length; ++i) {
            if (list[i].label === label) {
                return list[i].value
            }
        }
        return undefined
    }
    function sessionOf(sessionId) {
        var list = apiClient.world.sessions
        for (var i = 0; i < list.length; ++i) {
            if (list[i].sessionId === sessionId) {
                return list[i]
            }
        }
        return null
    }
    function ruleArgs() {
        var call = apiClient.last("updateLiveEgressPolicy")
        return call === null ? null : call.args
    }
    function answerRule() {
        apiClient.egressPolicyAnswer()
        apiClient.egressAnswer()
        pass()
    }
    function footKeys() {
        return store.footLines.map(function(one) { return one.key })
    }

    // ---------------- what is asked, and when ----------------

    function test_opening_asks_what_the_groups_shown_need() {
        make()
        compare(asked(), ["adminProviders", "adminSessions", "browse", "egress", "profiles"])
        verify(apiClient.ticketOf("fetchProfiles") > 0, "the profiles are read under a ticket")
        verify(apiClient.ticketOf("fetchLiveEgressStatus") > 0, "the VPN rule is read under a ticket")
        compare(store.state, "loading")
        compare(store.addressesState, "folded")
        compare(store.keysState, "folded")
        compare(store.sourcesState, "loading")
        settle()
        compare(store.state, "shown")
        compare(store.sourcesState, "shown")
        compare(store.whoState, "shown")
        compare(store.watchingState, "empty")
        compare(store.protectState, "shown")
        compare(store.addressesState, "folded")
        compare(store.keysState, "folded")
        compare(asked(), ["adminProviders", "adminSessions", "browse", "egress", "profiles"], "nothing more is asked")
        compare(store.footLines.length, 0, "the owner may use everything")
    }

    function test_an_admin_with_the_live_right_asks_no_owner_routes() {
        make({ person: "liveAdmin" })
        compare(asked(), ["adminProviders", "adminSessions", "browse", "profiles"])
        compare(store.protectState, "hidden")
        compare(store.addressesState, "hidden")
        compare(store.keysState, "hidden")
        compare(footKeys(), ["protect", "keys"])
        settle()
        compare(store.state, "shown")
        compare(asked(), ["adminProviders", "adminSessions", "browse", "profiles"])
    }

    function test_a_person_with_only_the_right_for_secrets_finds_the_keys_open_and_read() {
        make({ person: "secretsOnly", active: false })
        var trail = []
        store.keysStateChanged.connect(function() { trail.push(store.keysState) })
        store.active = true
        verify(store.keysAlone)
        compare(asked(), ["keyState"])
        compare(store.sourcesState, "hidden")
        compare(store.whoState, "hidden")
        compare(store.watchingState, "hidden")
        compare(store.protectState, "hidden")
        compare(store.addressesState, "hidden")
        compare(store.keysState, "loading")
        compare(footKeys(), ["sources", "protect"])
        settle()
        compare(store.keysState, "shown")
        compare(store.keys.count, 3)
        compare(trail.indexOf("folded"), -1, "never folded: " + trail.join(", "))
        compare(asked(), ["keyState"])
    }

    function test_nobody_gets_the_calm_panel_and_nothing_is_asked_data() {
        return [{ tag: "an admin with neither right", person: "admin" }, { tag: "a viewer", person: "viewer" }]
    }
    function test_nobody_gets_the_calm_panel_and_nothing_is_asked(data) {
        make({ person: data.person })
        pass()
        compare(store.state, "none")
        verify(!store.mayUseAny)
        compare(asked(), [])
    }

    function test_nothing_is_asked_out_of_sight() {
        make({ active: false })
        pass()
        compare(asked(), [], "nothing before the page is in sight")
        store.active = true
        compare(asked().length, 5)
        settle()
        store.changeWho(kids(), local(), "browse")
        var m = mark()
        store.active = false
        answerOp("grantSet")
        compare(asked(m), [], "the read after the change waits for sight")
        store.active = true
        compare(asked(m), ["adminProviders", "adminSessions"], "sent once in sight")
        settle()
        store.active = false
        store.active = true
        pass()
        compare(asked(m), ["adminProviders", "adminSessions"], "coming back reads nothing else")
    }

    function test_a_folded_group_asks_only_when_first_opened() {
        opened()
        var m = mark()
        compare(asked(m), [])
        store.openGroup("addresses")
        compare(asked(m), ["destinationRules"])
        compare(store.addressesState, "loading")
        store.openGroup("addresses")
        compare(asked(m), ["destinationRules"], "opening again reads nothing")
        settle()
        compare(store.addressesState, "empty")
        store.openGroup("keys")
        compare(asked(m), ["destinationRules", "keyState"])
        settle()
        compare(store.keysState, "shown")
        var r = mark()
        store.refresh()
        compare(asked(r), ["adminProviders", "adminSessions", "browse", "destinationRules", "egress", "keyState", "profiles"])
        verify(store.refreshBusy)
        settle()
        verify(!store.refreshBusy)
    }

    function test_one_read_of_a_kind_at_a_time() {
        opened({ world: { watching: 1 } })
        var m = mark()
        store.refresh()
        store.refresh()
        compare(asked(m), ["adminProviders", "adminSessions", "browse", "egress", "profiles"], "each once")
        compare(store.again, {}, "a second Refresh while they are out marks nothing due")
        settle()
        compare(asked(m), ["adminProviders", "adminSessions", "browse", "egress", "profiles"], "still each once")
        // A change whose answer comes while the playbacks' read is out: that read was sent before
        // the change took effect, so one more follows it.
        m = mark()
        store.refresh()
        store.changeWho(kids(), local(), "none")
        answerOp("grantRevoke")
        compare(count(asked(m), "adminSessions"), 1)
        verify(store.again.sessions === true)
        liveApiClient.answerAdmin(liveOut("adminSessions"))
        pass()
        compare(count(asked(m), "adminSessions"), 2)
        settle()
        compare(count(asked(m), "adminSessions"), 2)
    }

    function test_a_change_reads_what_it_changed_data() {
        return [
            { tag: "turned off", kind: "turnOff", expect: ["adminProviders", "adminSessions", "browse", "providerDisable"] },
            { tag: "turned on", kind: "turnOn", expect: ["adminProviders", "browse", "fetchExtensionInstances", "fetchManagerPreferences", "setExtensionInstanceEnabled"] },
            { tag: "who can watch: can watch", kind: "whoWatch", expect: ["grantSet"] },
            { tag: "who can watch: can only browse", kind: "whoBrowse", expect: ["adminProviders", "adminSessions", "grantSet"] },
            { tag: "who can watch: can't see", kind: "whoNone", expect: ["adminProviders", "adminSessions", "grantRevoke"] },
            { tag: "stopped", kind: "stop", expect: ["adminProviders", "adminSessions", "sessionTerminate"] },
            { tag: "an address added", kind: "addressAdded", expect: ["adminProviders", "destinationRuleCreate", "destinationRules"] },
            { tag: "an address changed", kind: "addressChanged", expect: ["adminProviders", "adminSessions", "destinationRuleUpdate", "destinationRules"] },
            { tag: "an address removed", kind: "addressRemoved", expect: ["adminProviders", "adminSessions", "destinationRuleDelete", "destinationRules"] },
            { tag: "the stream addresses' key", kind: "keyEnvelope", expect: ["keyRotate:envelope"] },
            { tag: "the sign-in links' key, with stops", kind: "keyTokenHash", expect: ["adminProviders", "adminSessions", "keyRotate:token_hash"] },
            { tag: "the VPN rule", kind: "vpn", expect: ["egress", "updateLiveEgressPolicy"] }
        ]
    }
    function test_a_change_reads_what_it_changed(data) {
        var world = { watching: 2 }
        if (data.kind === "turnOn") {
            world = { copyOff: true }
        } else if (data.kind === "keyTokenHash") {
            world = { watching: 2, relayed: true }
        } else if (data.kind === "addressChanged" || data.kind === "addressRemoved") {
            world = { watching: 2, rules: 1 }
        }
        opened({ world: world })
        if (data.kind.indexOf("address") === 0) {
            store.openGroup("addresses")
            settle()
        }
        if (data.kind.indexOf("key") === 0) {
            store.openGroup("keys")
            settle()
        }
        var m = mark()
        switch (data.kind) {
        case "turnOff":
            store.turnOff(local())
            answerOp("providerDisable")
            break
        case "turnOn":
            store.turnOn(local())
            apiClient.instanceEnabledAnswers()
            apiClient.instancesArrive([])
            apiClient.preferencesArrive({})
            pass()
            break
        case "whoWatch":
            store.changeWho(kids(), local(), "watch")
            answerOp("grantSet")
            break
        case "whoBrowse":
            store.changeWho(kids(), local(), "browse")
            answerOp("grantSet")
            break
        case "whoNone":
            store.changeWho(kids(), local(), "none")
            answerOp("grantRevoke")
            break
        case "stop":
            store.stop(people().sessionTwo)
            answerOp("sessionTerminate")
            break
        case "addressAdded":
            store.beginAddress("")
            store.setDraft("host", "cdn.example.net")
            store.saveAddress()
            answerOp("destinationRuleCreate")
            break
        case "addressChanged":
            store.beginAddress(people().ruleOne)
            store.setDraft("path", "/hls2")
            store.saveAddress()
            answerOp("destinationRuleUpdate")
            break
        case "addressRemoved":
            store.removeAddress(people().ruleOne)
            answerOp("destinationRuleDelete")
            break
        case "keyEnvelope":
            store.beginKey("envelope")
            store.setKeyName("env-2")
            store.useKey()
            answerOp("keyRotate:envelope")
            break
        case "keyTokenHash":
            store.beginKey("token_hash")
            store.setKeyName("tok-2")
            store.useKey()
            answerOp("keyRotate:token_hash")
            break
        case "vpn":
            store.setMode("require_protected")
            answerRule()
            break
        }
        compare(asked(m), data.expect)
        var reads = data.expect.length > 1 && data.kind !== "vpn"
        compare(store.changing !== "", reads, "a change is over only when the reads it asked for have ended")
        settle()
        compare(store.changing, "", "the change ended")
        compare(asked(m), data.expect, "nothing more once the reads answered")
    }

    // ---------------- the rows, kept in place ----------------

    function test_a_read_rebuilds_no_row() {
        opened({ world: { watching: 2, faults: 2, rules: 1 } })
        store.openGroup("addresses")
        store.openGroup("keys")
        settle()
        verify(sourceRows.count > 0 && watchingRows.count === 2 && faultRows.count === 2 && addressRows.count === 1 && keyRows.count === 3)
        rowsTakenDown = 0
        var first = sourceRows.itemAt(0)
        var playing = watchingRows.itemAt(0)
        first.foldOpen = true
        playing.foldOpen = true
        sourcesReset.clear()
        watchingReset.clear()
        sourcesChanged.clear()
        watchingChanged.clear()
        store.refresh()
        settle()
        compare(rowsTakenDown, 0, "fresh objects of the same rows rebuild nothing")
        compare(sourcesReset.count, 0)
        compare(watchingReset.count, 0)
        compare(sourcesChanged.count, 0, "nothing differs, nothing is told")
        compare(watchingChanged.count, 0)
        // A heartbeat moves each playback's number: only those rows are told, and only that.
        liveApiClient.beat()
        store.refresh()
        settle()
        compare(rowsTakenDown, 0)
        compare(sourcesReset.count, 0)
        compare(watchingReset.count, 0)
        compare(sourcesChanged.count, 0)
        verify(watchingChanged.count > 0, "the playbacks' rows were patched")
        verify(sourceRows.itemAt(0) === first, "the same delegate")
        verify(sourceRows.itemAt(0).foldOpen, "a fold open in a row stays open")
        verify(watchingRows.itemAt(0).foldOpen)
    }

    function test_a_row_is_drawn_first_with_everything_the_opening_reads() {
        make({ world: { watching: 1 } })
        liveApiClient.answerAdmin(liveOut("adminProviders"))
        pass()
        compare(store.sourcesState, "loading", "the names are still out")
        compare(store.sources.count, 0)
        liveApiClient.answerWorld(liveOut("browse"))
        pass()
        compare(store.sourcesState, "shown")
        compare(row(store.sources, local()).name, "Local Channels")
        liveApiClient.answerAdmin(liveOut("adminSessions"))
        pass()
        compare(store.watchingState, "loading", "the people's names are still out")
        compare(store.watching.count, 0)
        apiClient.profileListArrives()
        pass()
        compare(store.watchingState, "shown")
        compare(store.watching.get(0).title, "Kids")
        compare(drawn.indexOf("Add-on"), -1, "no row was first drawn nameless: " + drawn.join(", "))
        compare(drawn.indexOf("Someone on another account"), -1)
    }

    function test_the_half_typed_address_survives_a_read() {
        opened()
        store.openGroup("addresses")
        settle()
        store.beginAddress("")
        store.setDraft("host", "cdn.")
        store.refresh()
        settle()
        store.changeWho(kids(), local(), "watch")
        answerOp("grantSet")
        settle()
        compare(store.draft.host, "cdn.")
        compare(store.draft.ruleId, "")
    }

    // ---------------- every change ----------------

    function test_the_stop_is_sent_once_more_by_itself_and_only_once() {
        opened({ world: { watching: 2 } })
        var one = people().sessionOne
        liveApiClient.beat()
        var m = mark()
        store.stop(one)
        compare(lastBody("sessionTerminate").expectedRevision, 7, "the number the last read gave")
        verify(row(store.watching, one).busy)
        answerOp("sessionTerminate")
        compare(asked(m), ["adminSessions", "sessionTerminate"], "refused: the playbacks are read")
        verify(row(store.watching, one).busy, "still busy")
        compare(row(store.watching, one).note, "")
        liveApiClient.answerAdmin(liveOut("adminSessions"))
        pass()
        compare(asked(m), ["adminSessions", "sessionTerminate", "sessionTerminate"], "sent once more by itself")
        compare(lastBody("sessionTerminate").expectedRevision, 8, "with the new number")
        liveApiClient.beat()
        answerOp("sessionTerminate")
        compare(asked(m), ["adminSessions", "sessionTerminate", "sessionTerminate"], "never a third time")
        compare(row(store.watching, one).note, store.words.stopRefusedTwice)
        compare(row(store.watching, one).noteTone, "calm")
        verify(!row(store.watching, one).busy)
        compare(store.changing, "")
        // Gone after the read: nothing said, nothing sent again.
        var two = people().sessionTwo
        var n = mark()
        liveApiClient.beat()
        store.stop(two)
        answerOp("sessionTerminate")
        sessionOf(two).state = "ended"
        liveApiClient.answerAdmin(liveOut("adminSessions"))
        pass()
        compare(asked(n), ["adminSessions", "sessionTerminate"])
        compare(store.watching.indexOfKey(two), -1)
        compare(store.changing, "")
    }

    // A stop refused because the playback moved on, whose own read of the playbacks then fails:
    // never silent. Its row says it changed meanwhile, calmly, with the refusal's code in its fold,
    // and the group shows its failed read as any failed read. Nothing is sent again.
    function test_a_stop_whose_own_read_fails_says_so() {
        opened({ world: { watching: 2 } })
        var one = people().sessionOne
        liveApiClient.beat()
        var m = mark()
        store.stop(one)
        answerOp("sessionTerminate")
        compare(asked(m), ["adminSessions", "sessionTerminate"], "refused: the playbacks are read")
        verify(liveApiClient.failAdmin(liveOut("adminSessions"), liveApiClient.unavailable()))
        pass()
        compare(asked(m), ["adminSessions", "sessionTerminate"], "nothing sent again")
        compare(store.changing, "")
        compare(store.watchingState, "failed")
        var f = store.groupFailure("watching")
        compare(f.words, store.words.readFailed)
        compare(f.line, "Live TV set-up isn't working on the server right now.")
        compare(f.code, "LIVE_PROVIDER_UNAVAILABLE")
        var held = row(store.watching, one)
        verify(held !== null, "the row is still held")
        compare(held.note, "This changed meanwhile. Look and try once more.")
        compare(held.note, store.text.setupChangedWords)
        compare(held.noteTone, "calm")
        compare(held.noteCode, "LIVE_REVISION_CONFLICT")
        verify(!held.busy)
        // The person's own Try again reads the group once more.
        store.retry("watching")
        settle()
        compare(store.watchingState, "shown")
        compare(count(asked(m), "sessionTerminate"), 1, "never sent again by itself")
    }

    function test_a_number_is_never_guessed() {
        make()
        liveApiClient.failAdmin(liveOut("adminProviders"), liveApiClient.unavailable())
        settle()
        compare(store.sourcesState, "failed")
        var m = mark()
        verify(!store.turnOff(local()))
        store.changeWho(kids(), local(), "watch")
        compare(store.sheetNote.words, store.words.addonUnread)
        store.openGroup("addresses")
        store.beginAddress("")
        store.setDraft("host", "cdn.example.net")
        store.saveAddress()
        compare(store.sheetNote.words, store.words.addonUnread)
        compare(asked(m), [], "nothing is sent without its number")
        store.dropSheet()
        store.retry("sources")
        settle()
        compare(store.sourcesState, "shown")
        store.changeWho(kids(), local(), "watch")
        compare(lastBody("grantSet").expectedRevision, 2)
        answerOp("grantSet")
        store.changeWho(kids(), local(), "browse")
        compare(lastBody("grantSet").expectedRevision, 3, "the first answer's number")
        answerOp("grantSet")
        settle()
        store.turnOff(local())
        compare(lastBody("providerDisable").expectedRevision, 3)
        answerOp("providerDisable")
        settle()
        store.setMode("require_protected")
        compare(ruleArgs()[5], 0, "no row for everyone yet")
        answerRule()
        store.setMode("prefer_protected")
        compare(ruleArgs()[5], 1, "the row's own number")
        answerRule()
    }

    function test_each_refusal_is_said_in_the_apps_words_where_it_was_asked_data() {
        return [
            { tag: "turning off, too many requests", road: "turnOff", fail: "rate", place: "row",
              words: "Too many requests at once. Try again in a moment.", reads: [] },
            { tag: "turning off, changed meanwhile", road: "turnOff", fail: "conflict", place: "row",
              words: "This changed meanwhile. Look and try once more.", reads: ["adminProviders"] },
            { tag: "turning on, the owner's only", road: "turnOn", fail: "ownerOnly", place: "row",
              words: "Only the owner of the server can turn it on.", reads: [] },
            { tag: "who can watch, not allowed", road: "who", fail: "capability", place: "sheet",
              words: "You can't make this change on this server.", reads: [] },
            { tag: "who can watch, changed meanwhile", road: "who", fail: "conflict", place: "sheet",
              words: "This changed meanwhile. Look and try once more.", reads: ["adminProviders"], reading: true },
            { tag: "who can watch, no answer", road: "who", fail: "none", place: "sheet",
              words: "Elixir didn't get an answer, so it can't tell whether this was saved.", reads: ["adminProviders"], reading: true },
            { tag: "a stop, not working", road: "stop", fail: "unavailable", place: "row",
              words: "Live TV set-up isn't working on the server right now.", reads: [] },
            { tag: "a stop, already ended", road: "stop", fail: "sessionGone", place: "nowhere", words: "", reads: ["adminSessions"] },
            { tag: "an address added, one like it", road: "addressAdd", fail: "ruleConflict", place: "sheet",
              words: "There's already an address like this, or the server can't take any more.", reads: [] },
            { tag: "an address removed, changed meanwhile", road: "addressRemove", fail: "conflict", place: "row",
              words: "This changed meanwhile. Look and try once more.", reads: ["adminProviders", "destinationRules"] },
            { tag: "a key, no such key", road: "key", fail: "keyMissing", place: "field",
              words: "The server has no key by that name.", reads: [] },
            { tag: "a key, changed meanwhile", road: "key", fail: "conflict", place: "sheet",
              words: "This changed meanwhile. Look and try once more.", reads: ["keyState"], reading: true },
            { tag: "the VPN rule, not taken", road: "protect", fail: "invalid", place: "protect",
              words: "The server didn't take this change.", reads: [] },
            { tag: "the VPN rule, changed meanwhile", road: "protect", fail: "ruleConflict", place: "protect",
              words: "This changed meanwhile. Look and try once more.", reads: ["egress"] }
        ]
    }
    function test_each_refusal_is_said_in_the_apps_words_where_it_was_asked(data) {
        var serverWords = "The server's own sentence, which nobody reads on the page."
        opened({ world: data.road === "turnOn" ? { copyOff: true } : { watching: 2, rules: 1 } })
        store.openGroup("addresses")
        store.openGroup("keys")
        settle()
        var codes = { rate: ["LIVE_RATE_LIMITED", 429, true], conflict: ["LIVE_REVISION_CONFLICT", 409, false],
                      capability: ["LIVE_CAPABILITY_REQUIRED", 403, false], unavailable: ["LIVE_PROVIDER_UNAVAILABLE", 503, true],
                      sessionGone: ["LIVE_SESSION_NOT_FOUND", 404, false],
                      ruleConflict: ["LIVE_DESTINATION_RULE_CONFLICT", 409, false], keyMissing: ["LIVE_KEY_NOT_CONFIGURED", 404, false] }
        function liveError() {
            if (data.fail === "none") {
                return liveApiClient.noAnswer()
            }
            var c = codes[data.fail]
            return liveApiClient.serverError(c[0], serverWords, c[2], { status: c[1] })
        }
        var m = mark()
        var change = ""
        var rowModel = null, rowKey = ""
        switch (data.road) {
        case "turnOff":
            store.turnOff(local())
            change = "providerDisable"
            rowModel = store.sources
            rowKey = local()
            failOp(change, liveError())
            break
        case "turnOn":
            store.turnOn(local())
            change = "setExtensionInstanceEnabled"
            rowModel = store.sources
            rowKey = local()
            apiClient.instanceEnabledFails("owner_only", serverWords, 403)
            pass()
            break
        case "who":
            store.changeWho(kids(), local(), "watch")
            change = "grantSet"
            failOp(change, liveError())
            break
        case "stop":
            store.stop(people().sessionTwo)
            change = "sessionTerminate"
            rowModel = store.watching
            rowKey = people().sessionTwo
            failOp(change, liveError())
            break
        case "addressAdd":
            store.beginAddress("")
            store.setDraft("host", "cdn.example.net")
            store.saveAddress()
            change = "destinationRuleCreate"
            failOp(change, liveError())
            break
        case "addressRemove":
            store.removeAddress(people().ruleOne)
            change = "destinationRuleDelete"
            rowModel = store.addresses
            rowKey = people().ruleOne
            failOp(change, liveError())
            break
        case "key":
            store.beginKey("envelope")
            store.setKeyName("env-2")
            store.useKey()
            change = "keyRotate:envelope"
            failOp(change, liveError())
            break
        case "protect":
            store.setMode("require_protected")
            change = "updateLiveEgressPolicy"
            apiClient.egressPolicyFail(serverWords, undefined, data.fail === "invalid"
                                       ? { status: 400, code: "LIVE_INVALID_REQUEST", retryable: false }
                                       : { status: 409, code: "LIVE_SESSION_CONFLICT", retryable: true })
            pass()
            break
        }
        compare(store.changing !== "", data.reads.length > 0, "held while the reads it asked for are out")
        var said = ""
        if (data.place === "row") {
            said = row(rowModel, rowKey).note
            compare(store.sheetNote.words, undefined, "not in a sheet")
        } else if (data.place === "sheet") {
            said = store.sheetNote.words
            compare(store.sheetNote.field, "")
        } else if (data.place === "field") {
            said = store.sheetNote.words
            compare(store.sheetNote.field, "name", "under the key's name")
        } else if (data.place === "protect") {
            said = store.protectNote.words
        } else {
            compare(row(rowModel, rowKey).note, "", "nothing said")
        }
        compare(said, data.words)
        verify(String(said).indexOf("own sentence") < 0, "never the server's English")
        compare(store.sheetReading, data.reading === true)
        var reads = asked(m).filter(function(one) { return one !== change })
        compare(reads, data.reads, "only the part it touched is read again, and nothing is sent again")
        settle()
        verify(!store.sheetReading)
        compare(store.changing, "")
        compare(count(asked(m), change), 1, "never sent again by itself")
    }

    function test_every_failure_keeps_the_servers_code_and_words_for_its_fold() {
        make({ world: { watching: 1 } })
        liveApiClient.failAdmin(liveOut("adminSessions"), liveApiClient.unavailable())
        settle()
        compare(store.watchingState, "failed")
        var f = store.groupFailure("watching")
        compare(f.words, store.words.readFailed)
        compare(f.line, "Live TV set-up isn't working on the server right now.")
        compare(f.code, "LIVE_PROVIDER_UNAVAILABLE")
        compare(f.said, "The Live provider service is unavailable.")
        compare(f.foldRows, [{ label: "Code", value: "LIVE_PROVIDER_UNAVAILABLE" },
                             { label: "The server said", value: "The Live provider service is unavailable." }])
        // An answer the app cannot read keeps the server's own code and words beside it.
        store.retry("watching")
        failOp("adminSessions", liveApiClient.unknownTo(500))
        f = store.groupFailure("watching")
        compare(f.line, store.text.unknownAnswerWords)
        compare(f.code, "LIVE_SOMETHING_NEW")
        compare(f.said, "Something new.")
        store.retry("watching")
        settle()
        compare(store.watchingState, "shown")
        // A row's change.
        store.turnOff(local())
        failOp("providerDisable", liveApiClient.unknownTo(409))
        var r = row(store.sources, local())
        compare(r.note, store.text.unknownAnswerWords)
        compare(r.noteCode, "LIVE_SOMETHING_NEW")
        compare(r.noteSaid, "Something new.")
        compare(r.noteTone, "bad")
        // A sheet's change.
        store.changeWho(kids(), local(), "watch")
        failOp("grantSet", liveApiClient.serverError("LIVE_CAPABILITY_REQUIRED", "The active profile cannot manage Live provider sharing.",
                                                     false, { status: 403 }))
        compare(store.sheetNote.code, "LIVE_CAPABILITY_REQUIRED")
        compare(store.sheetNote.said, "The active profile cannot manage Live provider sharing.")
        compare(store.sheetNote.foldRows.length, 2)
        // The VPN rule, through apiClient: the code from the detailed failure.
        store.setMode("require_protected")
        apiClient.egressPolicyFail("Brand new words.", undefined, { status: 409, code: "LIVE_BRAND_NEW", retryable: false })
        pass()
        compare(store.protectNote.code, "LIVE_BRAND_NEW")
        compare(store.protectNote.said, "Brand new words.")
        compare(store.protectNote.foldRows, [{ label: "Code", value: "LIVE_BRAND_NEW" }, { label: "The server said", value: "Brand new words." }])
    }

    function test_an_answer_elixir_cannot_read_is_never_tried_again_by_itself() {
        make()
        failOp("adminProviders", liveApiClient.unknownTo(503))
        settle()
        compare(store.sourcesState, "failed")
        compare(store.groupFailure("sources").line, store.text.unknownAnswerWords)
        var m = mark()
        wait(50)
        pass()
        compare(asked(m), [], "nothing tried by itself")
        store.retry("sources")
        compare(asked(m), ["adminProviders"], "the person's own Try again sends one")
        settle()
        compare(store.sourcesState, "shown")
        var c = mark()
        store.turnOff(local())
        failOp("providerDisable", liveApiClient.unknownTo(409))
        settle()
        compare(row(store.sources, local()).note, store.text.unknownAnswerWords)
        compare(asked(c), ["providerDisable"], "nothing read or sent again")
        var v = mark()
        store.setMode("require_protected")
        apiClient.egressPolicyFail("Something new.", undefined, { status: 500, code: "LIVE_BRAND_NEW", retryable: true })
        settle()
        compare(store.protectNote.words, store.text.unknownAnswerWords)
        compare(asked(v), ["updateLiveEgressPolicy"])
    }

    function test_an_answer_of_another_generation_is_ignored() {
        make()
        var before = store.generation
        verify(before >= liveApiClient.browseGenerationStart)
        liveApiClient.changeContext()
        pass()
        verify(store.generation > before)
        var id = liveOut("adminProviders")
        verify(id > 0, "read again after starting anew")
        liveApiClient.adminResponseReceived(id, before, "adminProviders", [apiClient.adminProviderSample()])
        liveApiClient.requestFailed(id, before, "/api/v1/live/admin/providers",
                                    { code: "LIVE_PROVIDER_NOT_FOUND", message: "The Live resource was not found.", retryable: false })
        compare(store.state, "loading")
        compare(store.sources.count, 0)
        settle()
        compare(store.state, "shown")
        compare(store.sources.count, 1)
    }

    function test_live_switched_off_found_by_one_group_wins() {
        make({ keeper: true })
        var admin = liveOut("adminProviders")
        failOp("adminSessions", liveApiClient.switchedOff())
        compare(store.state, "off")
        verify(!liveApiClient.isOut(admin), "the other reads were cancelled")
        verify(keeper.liveOff, "the keeper is told")
        compare(store.sources.count, 0)
        settle()
        compare(store.state, "off")
        // Started anew: a change's own 404 names the add-on, never Live switched off.
        liveApiClient.changeContext()
        settle()
        compare(store.state, "shown")
        verify(!keeper.liveOff)
        store.turnOff(local())
        failOp("providerDisable", liveApiClient.serverError("LIVE_PROVIDER_NOT_FOUND", "The Live provider was not found.", false, { status: 404 }))
        compare(store.state, "shown")
        compare(row(store.sources, local()).note, "", "nothing said until the add-ons' read tells which")
        settle()
        compare(store.state, "shown")
        compare(row(store.sources, local()).note, "This add-on isn't there any more.")
    }

    function test_refresh_from_the_off_panel_sends_one_read() {
        apiClient.liveOff = true
        make()
        settle()
        compare(store.state, "off")
        var m = mark()
        store.refresh()
        compare(asked(m), ["adminProviders"])
        verify(store.refreshBusy)
        store.refresh()
        compare(asked(m), ["adminProviders"], "one read at a time")
        settle()
        compare(store.state, "off", "the same refusal leaves the panel")
        verify(!store.refreshBusy)
        var u = mark()
        store.refresh()
        failOp("adminProviders", liveApiClient.unavailable())
        settle()
        compare(store.state, "off", "any other failure leaves it too")
        compare(asked(u), ["adminProviders"])
        apiClient.liveOff = false
        var n = mark()
        store.refresh()
        settle()
        compare(store.state, "shown")
        compare(asked(n), ["adminProviders", "adminProviders", "adminSessions", "browse", "egress", "profiles"])
    }

    function test_lists_off_shows_nameless_rows() {
        apiClient.listsOff = true
        opened({ world: { copyOff: true } })
        compare(store.sourcesState, "listsOff")
        compare(store.groupHelp("sources"), store.words.listsOffLine)
        var r = row(store.sources, local())
        compare(r.title, "Add-on")
        compare(r.name, "")
        compare(r.line, store.words.nameUnknown)
        verify(!r.canOpen)
        verify(!r.canTurnOn, "no copy to turn on")
        compare(store.whoState, "shown")
        compare(store.protectState, "shown")
    }

    function test_the_rows_join_names_copies_and_status_words() {
        opened({ world: { twoAddOns: true, watching: 1 } })
        var lc = local(), ns = ids().nightSports
        var r = row(store.sources, lc)
        compare([r.word, r.tone, r.line], ["Ready", "good", "1 watching now"])
        verify(r.canOpen)
        verify(r.canTurnOff)
        verify(!r.canTurnOn)
        r = row(store.sources, ns)
        compare([r.word, r.tone, r.line], ["Needs you", "attention", ""])
        apiClient.world.providers[0].health = "degraded"
        store.refresh()
        settle()
        r = row(store.sources, lc)
        compare([r.word, r.tone], ["Not working", "bad"])
        apiClient.world.providers[0].health = "healthy"
        apiClient.world.providers[0].instanceOn = false
        apiClient.world.providers[1].extensionOn = false
        store.refresh()
        settle()
        r = row(store.sources, lc)
        compare([r.word, r.tone, r.line, r.lineTone], ["Off", "quiet", "Turned off for everyone", "text2"])
        verify(r.canTurnOn, "the owner may turn the copy on")
        verify(!r.canTurnOff)
        r = row(store.sources, ns)
        compare([r.word, r.line, r.lineTone], ["Off", "Turned off in Add-ons", "text3"])
        verify(r.canOpen)
        verify(!r.canTurnOn, "turned off in Add-ons: only Open add-on")
        store.turnOn(lc)
        r = row(store.sources, lc)
        compare([r.word, r.tone], ["Turning on…", "busy"])
        verify(r.busy)
        apiClient.instanceEnabledAnswers()
        apiClient.instancesArrive([])
        apiClient.preferencesArrive({})
        settle()
        r = row(store.sources, lc)
        compare([r.word, r.note, r.noteTone], ["Ready", "Turned on just now.", "good"])
        store.turnOff(lc)
        compare(row(store.sources, lc).word, "Turning off…")
        compare(row(store.sources, lc).tone, "busy")
        answerOp("providerDisable")
        compare(row(store.sources, lc).word, "Turning off…", "busy until the reads it asked for have ended")
        settle()
        compare(row(store.sources, lc).word, "Off")
        compare(foldValue(store.sourcesFold, "Local Channels: add-on's number"), lc)
        compare(foldValue(store.groupFold("sources"), "Night Sports: why it's off"), "extension_disabled")
        // Turning a copy on is the owner's alone.
        verify(apiClient.person("liveAdmin"))
        settle()
        verify(!row(store.sources, lc).canTurnOn)
    }

    function test_turning_on_takes_the_patch_refusal_not_a_follow_up() {
        opened({ world: { copyOff: true, missingKey: true } })
        store.turnOn(local())
        apiClient.instanceEnabledAnswers()
        pass()
        var r = row(store.sources, local())
        compare(r.note, "This add-on can't be turned on yet. Open it to see why.")
        compare(r.noteTone, "attention")
        compare(r.noteAction, "open")
        compare(r.noteCode, "bad_request")
        compare(r.noteSaid, "missing required secrets: account_token")
        apiClient.world.providers[0].missingKey = false
        store.turnOn(local())
        apiClient.instanceEnabledAnswers()
        apiClient.instancesFail("The add-ons could not be read.")
        apiClient.preferencesArrive({})
        pass()
        r = row(store.sources, local())
        compare(r.note, "Turned on just now.", "the change worked; a read after it failed")
        compare(r.noteTone, "good")
    }

    function test_the_rights_give_each_control_its_own_right() {
        opened({ person: "liveOnly" })
        var r = row(store.sources, local())
        verify(!r.canTurnOff)
        verify(!row(store.people, kids()).canChange)
        verify(footKeys().indexOf("who") >= 0)
        verify(footKeys().indexOf("turnOff") >= 0)
        var own = row(store.people, people().adminProfile)
        verify(own.own)
        verify(own.always)
        compare(own.line, "Admin · can always watch")
        compare(store.people.get(0).profileId, people().adminProfile, "the caller's own row first")
        verify(apiClient.person("owner"))
        settle()
        own = row(store.people, people().ownerProfile)
        verify(own.always)
        compare(own.line, "Owner · can always watch")
        verify(row(store.people, kids()).canChange)
        compare(row(store.people, kids()).line, "Elixir can't show what is set.")
        verify(row(store.sources, local()).canTurnOff)
    }

    function test_who_can_watch_is_said_in_the_open_sheet() {
        opened({ world: { twoAddOns: true } })
        store.changeWho(kids(), local(), "browse")
        verify(store.sheetBusy)
        failOp("grantSet", liveApiClient.unavailable())
        compare(store.sheetNote.words, "Live TV set-up isn't working on the server right now.")
        verify(!store.sheetBusy)
        compare(sheetSpy.count, 0)
        compare(row(store.people, kids()).line, "Elixir can't show what is set.", "never on the row")
        // Changed meanwhile: the add-ons are read again and Save waits for it.
        apiClient.world.providers[0].grantRevision += 1
        store.changeWho(kids(), local(), "browse")
        answerOp("grantSet")
        compare(store.sheetNote.words, store.words.changedMeanwhile)
        verify(store.sheetReading)
        var m = mark()
        verify(!store.changeWho(kids(), local(), "browse"), "Save waits for the read")
        compare(asked(m), [])
        liveApiClient.answerAdmin(liveOut("adminProviders"))
        pass()
        verify(!store.sheetReading)
        compare(sheetSpy.count, 0)
        store.changeWho(kids(), local(), "watch")
        answerOp("grantSet")
        compare(sheetSpy.count, 1)
        compare(sheetSpy.signalArguments[0][0], "who")
        compare(row(store.people, kids()).line, "Set just now on Local Channels: can watch")
        store.changeWho(kids(), ids().nightSports, "browse")
        answerOp("grantSet")
        compare(row(store.people, kids()).line,
                "Set just now on Local Channels: can watch · Set just now on Night Sports: can only browse")
        compare(row(store.people, kids()).lineTone, "text2")
    }

    function test_a_change_whose_page_closed_before_its_answer_leaves_no_note() {
        make({ keeper: true })
        settle()
        store.changeWho(kids(), local(), "watch")
        var id = liveOut("grantSet")
        store.destroy()
        store = null
        wait(0)
        liveApiClient.answerAdmin(id)
        pass()
        compare(keeper.noteOf(local(), kids()), "", "nobody took the answer")
        remake()
        settle()
        compare(row(store.people, kids()).line, "Elixir can't show what is set.")
        store.changeWho(kids(), local(), "browse")
        answerOp("grantSet")
        compare(keeper.noteOf(local(), kids()), "browse")
        store.destroy()
        store = null
        wait(0)
        remake()
        settle()
        compare(row(store.people, kids()).line, "Set just now: can only browse", "a new page shows the keeper's note")
    }

    // ---------------- the VPN rule ----------------

    function test_the_vpn_rule_shows_the_saved_row_or_what_stands_in_for_it() {
        opened()
        compare(store.rule, { mode: "prefer_protected", policyId: "warp", allowFallback: true, revision: 0, saved: false },
                "everyone with no row: the server's own default")
        compare(store.protectWord, "Use the VPN when it works")
        compare(store.protectTone, "good")
        compare(store.groupStatus("protect"), { text: "Use the VPN when it works", tone: "good" })
        compare(store.whomOptions.map(function(one) { return one.label }), ["Everyone", "Sam", "Kids"])
        compare(store.modeTitle, "When to use the VPN")
        compare(store.vpns, [{ value: "warp", label: "Cloudflare WARP" }])
        verify(!store.noVpn)
        compare(store.vpnLine, "0 in use, 4 free")
        compare(store.vpnLineTone, "quiet")
        compare(store.protectLine, store.words.strictest)
        store.chooseWhom(kids())
        compare(store.rule, { mode: "off", policyId: "", allowFallback: false, revision: 0, saved: false }, "a profile with no row: Off")
        compare(store.whomIndex, 2)
        compare(store.modeTitle, "When Kids uses the VPN")
        compare(store.protectLine, store.words.forEveryone("prefer_protected"))
        compare(store.groupHelp("protect"), "")
        apiClient.world.egress.assignments.push({ id: "e1f2a3b4-c5d6-4e7f-8091-a2b3c4d5e6f7", scopeType: "provider", scopeKey: local(),
                                                  mode: "require_protected", policyId: "warp", allowFallback: false, revision: 1 })
        store.refresh()
        settle()
        compare(store.addonRuleLine, store.words.addonRule)
        compare(store.groupHelp("protect"), store.words.addonRule)
        compare(store.protectWord, "Use the VPN when it works", "a rule for one add-on never moves the word")
        apiClient.world = apiClient.sampleWorld({ noVpn: true })
        store.refresh()
        settle()
        verify(store.noVpn)
        compare(store.vpns.length, 0)
        compare(store.vpnLine, store.words.vpnNotReady)
        compare(store.vpnLineTone, "attention")
        compare(store.addonRuleLine, "")
    }

    function test_the_vpn_rule_saves_as_it_is_changed_and_asks_before_weakening() {
        opened()
        verify(!store.weakens("mode", "off"), "weaker than the server's own default: greyed, so never asked")
        verify(store.weakens("fallback", true))
        verify(!store.weakens("fallback", false))
        verify(!store.weakens("mode", "require_protected"))
        store.setMode("require_protected")
        compare(ruleArgs(), ["server_default", "", "require_protected", "warp", false, 0])
        compare(store.protectBusy, "mode")
        answerRule()
        compare(store.protectBusy, "")
        compare(store.rule.mode, "require_protected")
        compare(store.rule.revision, 1)
        verify(store.rule.saved)
        compare(store.protectNote.words, "Saved")
        compare(store.protectNote.tone, "good")
        verify(!store.weakens("mode", "prefer_protected"), "from Always to When it works asks nothing")
        store.setMode("prefer_protected")
        compare(ruleArgs(), ["server_default", "", "prefer_protected", "warp", false, 1])
        answerRule()
        store.setFallback(true)
        compare(store.protectBusy, "fallback")
        compare(ruleArgs(), ["server_default", "", "prefer_protected", "warp", true, 2])
        answerRule()
        store.setVpn("warp")
        compare(store.protectBusy, "vpn")
        compare(ruleArgs(), ["server_default", "", "prefer_protected", "warp", true, 3])
        answerRule()
        verify(!store.setMode("off"), "weaker than the server's own default: never sent")
        compare(ruleArgs(), ["server_default", "", "prefer_protected", "warp", true, 3])
        compare(store.protectWord, "Use the VPN when it works")
        store.chooseWhom(kids())
        store.setMode("require_protected")
        compare(ruleArgs(), ["profile", kids(), "require_protected", "warp", false, 0])
        answerRule()
        compare(store.rule.mode, "require_protected")
    }

    function test_the_vpn_rules_code_is_taken_from_the_detailed_failure_until_its_ticket_ends() {
        opened()
        store.setMode("require_protected")
        // Another page reads the status meanwhile, outside any ticket, and is refused otherwise.
        apiClient.fetchLiveEgressStatus()
        apiClient.egressFail("The Live egress service is unavailable.", apiClient.lastRequest("egress").id,
                             { status: 503, code: "LIVE_PROVIDER_UNAVAILABLE", retryable: true })
        apiClient.egressPolicyFail("The Live egress policy changed. Refresh and retry.", undefined,
                                   { status: 409, code: "LIVE_SESSION_CONFLICT", retryable: true })
        var m = mark()
        pass()
        compare(store.protectNote.words, store.words.changedMeanwhile)
        compare(store.protectNote.code, "LIVE_SESSION_CONFLICT")
        compare(store.protectNote.tone, "calm")
        compare(asked(m), ["egress"], "read again, nothing sent again")
        settle()
        store.setMode("require_protected")
        apiClient.egressPolicyFail("Something else.", undefined, { status: 409, code: "LIVE_EGRESS_SOMETHING", retryable: false })
        pass()
        compare(store.protectNote.words, store.text.unknownAnswerWords)
        compare(store.protectNote.code, "LIVE_EGRESS_SOMETHING")
    }

    function test_the_orange_line_names_whom_the_vpn_is_demanded_for_data() {
        return [
            { tag: "everyone: always", def: "require_protected", expect: "everyone" },
            { tag: "everyone: when it works, playing without it off", def: "prefer_protected", fallback: false, expect: "everyone" },
            { tag: "everyone: when it works, playing without it on", def: "prefer_protected", fallback: true, expect: "everyone" },
            { tag: "everyone: a saved row of always over a default of off", def: "off", server: "require_protected", expect: "everyone" },
            { tag: "everyone off, a managed profile always", def: "off", kids: "require_protected", expect: ["Kids"] },
            { tag: "everyone off, a managed profile when it works, on", def: "off", kids: "prefer_protected", kidsFallback: true, expect: ["Kids"] },
            { tag: "everyone off, a managed profile when it works, off", def: "off", kids: "prefer_protected", kidsFallback: false, expect: ["Kids"] },
            { tag: "everyone off, two profiles", def: "off", kids: "require_protected", sam: "prefer_protected", expect: ["Sam", "Kids"] },
            { tag: "everyone off, a saved row of off, no profile row", def: "off", server: "off", expect: "" },
            { tag: "everyone off, no row", def: "off", expect: "" },
            { tag: "a VPN that is ready", def: "require_protected", ready: true, expect: "" }
        ]
    }
    function test_the_orange_line_names_whom_the_vpn_is_demanded_for(data) {
        var assignments = []
        function rowOf(scopeType, scopeKey, mode, fallback, n) {
            return { id: "e1f2a3b4-c5d6-4e7f-8091-a2b3c4d5e6f" + n, scopeType: scopeType, scopeKey: scopeKey, mode: mode,
                     policyId: mode === "off" ? null : "warp", allowFallback: mode === "prefer_protected" && fallback === true, revision: 1 }
        }
        if (data.server !== undefined) {
            assignments.push(rowOf("server_default", "server", data.server, false, 1))
        }
        if (data.kids !== undefined) {
            assignments.push(rowOf("profile", kids(), data.kids, data.kidsFallback, 2))
        }
        if (data.sam !== undefined) {
            assignments.push(rowOf("profile", people().ownerProfile, data.sam, true, 3))
        }
        apiClient.world.egress = { enabled: true, ready: data.ready === true, activeBindings: 0, availableCapacity: 0,
                                   defaultPolicy: { mode: data.def, policyId: data.def === "off" ? null : "warp",
                                                    allowFallback: data.def === "prefer_protected" && data.fallback === true },
                                   profiles: data.ready === true ? [{ id: "warp", name: "Cloudflare WARP", kind: "warp", selectableByProfiles: true }] : [],
                                   assignments: assignments }
        opened()
        var expected = data.expect === "everyone" ? store.text.vpnWords
                     : data.expect === "" ? "" : store.words.vpnLineFor(data.expect)
        compare(store.orangeLine, expected)
    }

    // Under "Everyone", each person's own rule, and the sentence about the strictest rule said once
    // after them all; under one person, the rule for everyone and that sentence.
    function test_the_line_under_everyone_says_the_strictest_rule_once() {
        function rowOf(scopeType, scopeKey, mode, n) {
            return { id: "e1f2a3b4-c5d6-4e7f-8091-a2b3c4d5e6f" + n, scopeType: scopeType, scopeKey: scopeKey, mode: mode,
                     policyId: mode === "off" ? null : "warp", allowFallback: false, revision: 1 }
        }
        apiClient.world.egress.assignments.push(rowOf("profile", people().ownerProfile, "require_protected", 2))
        apiClient.world.egress.assignments.push(rowOf("profile", kids(), "off", 3))
        opened()
        compare(store.protectLine,
                "Sam has its own rule: Always use the VPN. Kids has its own rule: Off. The strictest rule that applies always wins.")
        compare(store.protectLine.split(store.words.strictest).length, 2, "said once")
        store.chooseWhom(kids())
        compare(store.protectLine, "For everyone: Use the VPN when it works. The strictest rule that applies always wins.")
        store.chooseWhom("")
        compare(store.protectLine.split(store.words.strictest).length, 2)
    }
    // One person's own rule: said once, as it was before; under that person, the rule for
    // everyone, the sentence once.
    function test_the_line_under_everyone_with_one_persons_own_rule() {
        apiClient.world.egress.assignments.push({ id: "e1f2a3b4-c5d6-4e7f-8091-a2b3c4d5e6f3", scopeType: "profile",
                                                  scopeKey: kids(), mode: "require_protected", policyId: "warp",
                                                  allowFallback: false, revision: 1 })
        opened()
        compare(store.protectLine, "Kids has its own rule: Always use the VPN. The strictest rule that applies always wins.")
        store.chooseWhom(kids())
        compare(store.protectLine, "For everyone: Use the VPN when it works. The strictest rule that applies always wins.")
        store.chooseWhom(people().ownerProfile)
        compare(store.protectLine, "For everyone: Use the VPN when it works. The strictest rule that applies always wins.",
                "under a person with no rule of its own")
        store.chooseWhom("")
        compare(store.protectLine.split(store.words.strictest).length, 2)
    }

    // The server takes the stronger of its own settings' default and the row saved for everyone;
    // equally strong, the saved row. The word, the checked choice and the line under a person all
    // show that rule; the number sent is the saved row's.
    function test_the_rule_for_everyone_is_the_rule_in_force() {
        opened({ world: { serverAsks: "require_protected", everyone: "off" } })
        compare(store.rule, { mode: "require_protected", policyId: "warp", allowFallback: false, revision: 1, saved: true },
                "the server's own default stands over a weaker saved row")
        verify(store.everyoneFromServer)
        compare(store.protectWord, "Always use the VPN")
        compare(store.protectTone, "good")
        compare(store.groupStatus("protect"), { text: "Always use the VPN", tone: "good" })
        store.chooseWhom(kids())
        compare(store.rule.mode, "off", "a person's own rule as saved")
        compare(store.protectLine, store.words.forEveryone("require_protected"))
        store.chooseWhom("")
        apiClient.world.egress.profiles.push({ id: "home-wg", name: "Home WireGuard", kind: "wireguard", selectableByProfiles: true })
        apiClient.world.egress.assignments[0].mode = "require_protected"
        apiClient.world.egress.assignments[0].policyId = "home-wg"
        apiClient.world.egress.assignments[0].revision = 2
        store.refresh()
        settle()
        compare(store.rule, { mode: "require_protected", policyId: "home-wg", allowFallback: false, revision: 2, saved: true },
                "equally strong: the saved row stands, with its own VPN")
        verify(!store.everyoneFromServer)
    }

    // The fall-back switch and "VPN to use" show the values of the rule in force; a change of
    // either is saved for everyone with the mode in force, and then stands among equals.
    function test_the_fall_back_shows_the_rule_in_force_and_is_saved_for_everyone() {
        opened({ world: { serverAsks: "prefer_protected", everyone: "off" } })
        compare(store.rule, { mode: "prefer_protected", policyId: "warp", allowFallback: true, revision: 1, saved: true })
        verify(store.setFallback(false))
        compare(ruleArgs(), ["server_default", "", "prefer_protected", "warp", false, 1])
        answerRule()
        compare(store.rule, { mode: "prefer_protected", policyId: "warp", allowFallback: false, revision: 2, saved: true })
        verify(!store.everyoneFromServer, "saved for everyone, it stands among equals")
        verify(store.setVpn("warp"))
        compare(ruleArgs(), ["server_default", "", "prefer_protected", "warp", false, 2])
        answerRule()
    }

    // A choice for everyone weaker than the server's own default cannot take effect: it is named,
    // with one grey line, and never sent. A person's choices are never greyed.
    function test_a_choice_weaker_than_the_servers_own_is_greyed_and_never_sent() {
        opened({ world: { serverAsks: "require_protected" } })
        compare(store.weakerModes, ["off", "prefer_protected"])
        compare(store.serverAsksLine, store.words.serverAsksLineFor("require_protected"))
        verify(store.serverAsksLine !== "")
        verify(store.weakerThanServer("off"))
        verify(store.weakerThanServer("prefer_protected"))
        verify(!store.weakerThanServer("require_protected"))
        verify(!store.weakens("mode", "off"), "no question for a choice that cannot be made")
        var m = mark()
        verify(!store.setMode("off"))
        verify(!store.setMode("prefer_protected"))
        compare(asked(m), [], "never sent")
        compare(store.changing, "")
        compare(store.protectBusy, "")
        compare(store.protectNote, {})
        store.chooseWhom(kids())
        compare(store.weakerModes, [])
        compare(store.serverAsksLine, "")
        verify(!store.weakerThanServer("off"))
        verify(store.setMode("prefer_protected"), "a person's choice is sent")
        answerRule()
        verify(store.weakens("mode", "off"))
        store.chooseWhom("")
        apiClient.world.egress.defaultPolicy = { mode: "prefer_protected", policyId: "warp", allowFallback: true }
        store.refresh()
        settle()
        compare(store.weakerModes, ["off"])
        compare(store.serverAsksLine, store.words.serverAsksLineFor("prefer_protected"))
        verify(!store.weakens("mode", "off"))
        apiClient.world.egress.defaultPolicy = { mode: "off", policyId: null, allowFallback: false }
        store.refresh()
        settle()
        compare(store.weakerModes, [])
        compare(store.serverAsksLine, "")
        compare(store.rule.mode, "off")
        verify(store.setMode("require_protected"))
        answerRule()
        verify(store.weakens("mode", "off"), "asked where it is true")
        verify(store.setMode("off"))
        compare(ruleArgs(), ["server_default", "", "off", "", false, 1])
        answerRule()
        compare(store.protectWord, "Off")
    }

    // "Saved" and a refusal belong to the "For whom" they were said for.
    function test_a_vpn_rule_note_shows_only_under_whom_it_was_said_for() {
        opened()
        verify(store.setMode("require_protected"))
        answerRule()
        compare(store.protectNote.words, "Saved")
        store.chooseWhom(kids())
        compare(store.protectNote, {}, "nobody changed Kids' rule")
        store.chooseWhom("")
        compare(store.protectNote.words, "Saved")
        store.chooseWhom(kids())
        verify(store.setMode("require_protected"))
        store.chooseWhom("")
        apiClient.egressPolicyFail("The Live egress policy changed. Refresh and retry.", undefined,
                                   { status: 409, code: "LIVE_SESSION_CONFLICT", retryable: true })
        pass()
        compare(store.protectNote, {}, "the refusal was for Kids")
        settle()
        store.chooseWhom(kids())
        compare(store.protectNote.words, store.words.changedMeanwhile)
    }

    // The server's own words for an add-on's state: one it holds as not trusted is off and offers
    // no "Turn on"; one still starting is not "Not working".
    function test_an_add_on_not_trusted_or_still_starting_data() {
        return [{ tag: "not trusted", world: { untrusted: true }, word: "Off", line: "not trusted" },
                { tag: "still starting", world: { starting: true }, word: "Starting", line: "" }]
    }
    function test_an_add_on_not_trusted_or_still_starting(data) {
        opened({ world: data.world })
        var r = row(store.sources, local())
        compare([r.word, r.tone], [data.word, "quiet"])
        if (data.line === "not trusted") {
            compare([r.line, r.lineTone], [store.words.notTrustedLine, "text3"])
            verify(!r.canTurnOn, "no Turn on for an add-on the server does not trust")
            // So its turn-off question does not promise "Turn on" here.
            verify(!r.turnOnHere, "no Turn on here once it is off, either")
        }
    }

    // Whether "Turn on" will be offered on this row once the add-on is off: the owner, and the
    // add-on's copy known.
    function test_a_row_says_whether_turn_on_will_be_offered_here() {
        opened()
        verify(row(store.sources, local()).turnOnHere)
        verify(apiClient.person("liveAdmin"))
        settle()
        verify(!row(store.sources, local()).turnOnHere, "only the owner turns an add-on on")
        verify(apiClient.person("owner"))
        apiClient.listsOff = true
        store.refresh()
        settle()
        verify(!row(store.sources, local()).turnOnHere, "the copy is not known")
    }

    // Nameless add-ons, two or more: numbered in the server's order, in the rows and the choices.
    function test_add_ons_with_no_name_are_numbered_in_the_servers_order() {
        apiClient.listsOff = true
        opened({ world: { twoAddOns: true } })
        compare(store.sources.get(0).providerId, local())
        compare(store.sources.get(0).title, "Add-on 1")
        compare(store.sources.get(1).title, "Add-on 2")
        compare(store.sources.get(0).name, "")
        compare(store.addonChoices.map(function(one) { return one.label }), ["Add-on 1", "Add-on 2"])
        compare(foldValue(store.sourcesFold, store.words.foldAddonId("Add-on 2")), ids().nightSports)
    }

    // An address on the home network is refused, on a server that does not take them, in words
    // that say so, whatever its kind: the server checks the home network first.
    function test_an_address_on_the_home_network_is_refused_in_its_own_words_data() {
        return [{ tag: "secure web", kind: "https" }, { tag: "RTMP", kind: "rtmp" }]
    }
    function test_an_address_on_the_home_network_is_refused_in_its_own_words(data) {
        opened()
        store.openGroup("addresses")
        settle()
        store.beginAddress("")
        store.setDraft("kind", data.kind)
        store.setDraft("place", "private_lan")
        store.setDraft("host", "tv.home.arpa")
        verify(store.draftReady)
        verify(store.saveAddress())
        failOp("destinationRuleCreate", liveApiClient.serverError("LIVE_CAPABILITY_REQUIRED",
               "Private-network Live destinations are disabled.", false, { status: 403 }))
        compare(store.sheetNote.words, "This server isn't set up to take addresses on your home network.")
    }

    // With no add-on bringing Live TV, the addresses say so and nothing can be added.
    function test_with_no_add_on_the_addresses_say_so() {
        apiClient.world.providers = []
        make()
        settle()
        store.openGroup("addresses")
        settle()
        compare(store.addressesState, "empty")
        verify(store.addressesNoAddon)
        compare(store.addressesEmptyWords, store.words.sourcesEmpty)
        compare(store.groupEmptyWords("addresses"), store.words.sourcesEmpty)
        store.beginAddress("")
        store.setDraft("host", "cdn.example.net")
        var m = mark()
        verify(!store.saveAddress())
        compare(store.sheetNote.words, store.words.sourcesEmpty)
        compare(asked(m), [])
        store.dropSheet()
        apiClient.world = apiClient.sampleWorld({})
        store.refresh()
        settle()
        compare(store.addressesState, "empty")
        verify(!store.addressesNoAddon)
        compare(store.addressesEmptyWords, store.words.addressesEmpty)
        compare(store.groupEmptyWords("watching"), store.words.watchingEmpty)
    }

    function test_one_change_at_a_time() {
        opened({ world: { watching: 2 } })
        store.turnOff(local())
        var m = mark()
        store.stop(people().sessionTwo)
        compare(row(store.watching, people().sessionTwo).note, store.words.waitOther)
        compare(row(store.watching, people().sessionTwo).noteTone, "calm")
        store.changeWho(kids(), local(), "watch")
        compare(store.sheetNote.words, store.words.waitOther)
        store.setMode("require_protected")
        compare(store.protectNote.words, store.words.waitOther)
        store.turnOff(local())
        compare(row(store.sources, local()).note, "", "the same row again does nothing")
        compare(asked(m), [], "nothing sent")
        answerOp("providerDisable")
        settle()
        compare(store.changing, "")
    }

    function test_a_change_under_way_survives_a_refresh() {
        opened()
        store.changeWho(kids(), local(), "watch")
        var m = mark()
        store.refresh()
        var older = liveOut("adminProviders")
        answerOp("grantSet")
        compare(foldValue(store.sourcesFold, "Local Channels: change number of who can watch"), "3")
        // The read sent before the change took effect answers with what it read then.
        verify(liveApiClient.answerAdmin(older, [apiClient.adminProviderSample()]))
        pass()
        compare(foldValue(store.sourcesFold, "Local Channels: change number of who can watch"), "3", "the older read undoes nothing")
        compare(count(asked(m), "adminProviders"), 2, "one more read of the add-ons")
        settle()
        store.changeWho(kids(), local(), "browse")
        compare(lastBody("grantSet").expectedRevision, 3)
    }

    function test_a_row_that_goes_while_its_change_is_out() {
        opened({ world: { watching: 2 } })
        var two = people().sessionTwo
        store.stop(two)
        var stopping = liveOut("sessionTerminate")
        sessionOf(two).state = "ended"
        store.refresh()
        settle()
        compare(store.watching.indexOfKey(two), -1)
        verify(liveApiClient.answerAdmin(stopping, { status: "completed", revision: 9, sessionId: two, state: "ended",
                                                     audit: apiClient.auditSample() }))
        pass()
        settle()
        compare(store.changing, "")
        for (var i = 0; i < store.watching.count; ++i) {
            compare(store.watching.get(i).note, "")
        }
        compare(store.watching.indexOfKey(two), -1)
    }

    function test_a_change_cut_off_by_a_change_of_context_says_nothing_data() {
        return [{ tag: "another profile", how: "profile", after: "loading" },
                { tag: "another server", how: "server", after: "signedOut" },
                { tag: "a sign-out", how: "signOut", after: "signedOut" }]
    }
    function test_a_change_cut_off_by_a_change_of_context_says_nothing(data) {
        opened({ world: { watching: 2 } })
        store.turnOff(local())
        store.refresh()
        startedSpy.clear()
        var m = mark()
        if (data.how === "profile") {
            verify(apiClient.changeProfile(people().ownerProfile))
        } else if (data.how === "server") {
            apiClient.changeServer("http://192.168.1.30:44301")
        } else {
            apiClient.signOut()
        }
        pass()
        compare(startedSpy.count, 1, "told once")
        compare(store.changing, "")
        compare(store.state, data.after)
        compare(store.sheetNote, {})
        compare(store.protectNote, {})
        if (data.after === "loading") {
            compare(asked(m), ["adminProviders", "adminSessions", "browse", "egress", "profiles"])
            settle()
            compare(store.state, "shown")
            compare(row(store.sources, local()).note, "")
            compare(row(store.sources, local()).word, "Ready")
        } else {
            compare(asked(m), [])
            compare(store.sources.count, 0)
        }
    }

    function test_starting_anew_with_no_sign_in_asks_and_shows_nothing() {
        opened()
        apiClient.signOut()
        pass()
        var m = mark()
        liveApiClient.authContextInvalidated()
        pass()
        compare(store.state, "signedOut")
        compare(asked(m), [])
        compare(store.sources.count, 0)
        compare(store.people.count, 0)
    }

    function test_rights_changing_under_the_page() {
        opened()
        apiClient.changeRights([])
        pass()
        compare(store.state, "none")
        var m = mark()
        apiClient.changeRights(["secrets_manage"])
        pass()
        verify(store.keysAlone)
        compare(asked(m), ["keyState"])
        compare(store.keysState, "loading")
        settle()
        compare(store.keysState, "shown")
        compare(store.state, "shown")
    }

    function test_faults_show_the_newest_five_and_all_on_request() {
        opened({ world: { faults: 8 } })
        compare(store.faults.count, 5)
        compare(store.faultCount, 8)
        verify(!store.faultsAll)
        compare(store.watchingState, "empty")
        var first = store.faults.get(0)
        verify(!first.canStop, "a playback that stopped with a fault has no Stop")
        compare(first.word, "")
        compare(first.foldCode, "LIVE_UPSTREAM_STALLED")
        compare(first.foldFailovers, 2)
        store.showAllFaults()
        compare(store.faults.count, 8)
        verify(store.faultsAll)
        compare(typeof store.showFewerFaults, "undefined", "no way back")
        store.refresh()
        settle()
        compare(store.faults.count, 8)
    }

    function test_the_key_sheet_checks_before_sending() {
        opened({ world: { watching: 2, relayed: true } })
        store.openGroup("keys")
        settle()
        compare([store.keys.get(0).domain, store.keys.get(1).domain, store.keys.get(2).domain], ["envelope", "token_hash", "audit"])
        compare(row(store.keys, "envelope").line, "Key in use: env-1")
        compare(store.keysRevision, 4)
        store.beginKey("envelope")
        compare(store.keyDraft.problem, "Give the name of a key.")
        store.setKeyName("not a key!")
        compare(store.keyDraft.problem, "A key's name has at most 32 letters, numbers, dots, dashes, tildes or underscores.")
        store.setKeyName("env-1")
        compare(store.keyDraft.problem, "That key is already in use.")
        var m = mark()
        store.useKey()
        compare(asked(m), [], "the button waits")
        store.setKeyName(" env-2 ")
        compare(store.keyDraft.problem, "")
        store.useKey()
        compare(lastBody("keyRotate:envelope").keyId, "env-2")
        compare(lastBody("keyRotate:envelope").expectedRevision, 4)
        verify(store.sheetBusy)
        answerOp("keyRotate:envelope")
        compare(sheetSpy.count, 1)
        compare(row(store.keys, "envelope").name, "env-2")
        compare(row(store.keys, "envelope").note, "Key changed just now.")
        compare(row(store.keys, "envelope").noteTone, "good")
        compare(store.keysRevision, 5)
        compare(store.keysFold, [{ label: "Change number of the keys", value: "5" }])
        store.dropSheet()
        store.beginKey("audit")
        store.setKeyName("aud-2")
        store.useKey()
        answerOp("keyRotate:audit", { status: "completed", revision: 5, keyDomain: "audit", primaryKeyId: "aud-2",
                                      previousPrimaryKeyId: "aud-2", reencryptedSessions: 0, reencryptedReplays: 0,
                                      terminatedSessions: 0, invalidatedCacheEntries: 0, audit: apiClient.auditSample() })
        compare(row(store.keys, "audit").note, "Nothing changed.")
        compare(row(store.keys, "audit").noteTone, "calm")
        store.dropSheet()
        store.beginKey("token_hash")
        store.setKeyName("tok-2")
        store.useKey()
        answerOp("keyRotate:token_hash")
        compare(row(store.keys, "token_hash").note, "Key changed just now. 2 playbacks were stopped.")
        settle()
        store.dropSheet()
        store.beginKey("token_hash")
        store.setKeyName("tok-9")
        store.useKey()
        answerOp("keyRotate:token_hash")
        compare(store.sheetNote.field, "name")
        compare(store.sheetNote.words, "The server has no key by that name.")
    }

    function test_the_address_sheet_says_every_rule_data() {
        var longHost = new Array(255).join("a")
        var longPath = "/" + new Array(2049).join("a")
        return [
            { tag: "the empty address, untouched", set: {}, field: "host", expect: undefined },
            { tag: "the empty address, touched", set: {}, touch: true, field: "host", expect: "Give the address." },
            { tag: "an address with a slash", set: { host: "cdn.example.net/live" }, field: "host",
              expect: "Give only the address, without /, ?, # or @." },
            { tag: "an address too long", set: { host: longHost }, field: "host", expect: "This address is too long." },
            { tag: "a port that is not a number", set: { host: "cdn.example.net", port: "44x" }, field: "port",
              expect: "Give a port from 1 to 65535." },
            { tag: "a port too big", set: { host: "cdn.example.net", port: "65536" }, field: "port", expect: "Give a port from 1 to 65535." },
            { tag: "a path without its slash", set: { host: "cdn.example.net", path: "live" }, field: "path",
              expect: "The path must start with /." },
            { tag: "a path with a question mark", set: { host: "cdn.example.net", path: "/live?x" }, field: "path",
              expect: "The path can't have ? or #." },
            { tag: "a path too long", set: { host: "cdn.example.net", path: longPath }, field: "path", expect: "This path is too long." },
            { tag: "RTMP not fetched", set: { kind: "rtmp", host: "cdn.example.net", fetch: false }, field: "fetch",
              expect: "RTMP and SRT addresses can only be fetched by the server." },
            { tag: "the sign-in to plain web", set: { kind: "http", host: "cdn.example.net", signIn: true }, field: "signIn",
              expect: "Sending the sign-in needs a secure web address the server may fetch from." },
            { tag: "apps playing from the home network", set: { place: "private_lan", host: "cdn.example.net", direct: true },
              field: "direct", expect: "An address on your home network can't be played from directly." },
            { tag: "apps playing from plain web", set: { kind: "http", host: "cdn.example.net", direct: true }, field: "direct",
              expect: "Playing straight from here needs a secure web address the server may fetch from." },
            { tag: "a valid draft is sent trimmed", valid: true },
            { tag: "editing waits until something changed", edit: true }
        ]
    }
    function test_the_address_sheet_says_every_rule(data) {
        opened({ world: { rules: 1 } })
        store.openGroup("addresses")
        settle()
        var m = mark()
        if (data.edit === true) {
            store.beginAddress(people().ruleOne)
            compare(store.draft.host, "streams.example.org")
            compare(store.draft.port, "443")
            verify(!store.draftChanged)
            verify(!store.draftReady, "nothing changed yet")
            store.setDraft("path", " /hls ")
            verify(!store.draftChanged, "compared trimmed")
            store.setDraft("path", "/hls2")
            verify(store.draftChanged)
            verify(store.draftReady)
            return
        }
        store.beginAddress("")
        compare(store.draft.kind, "https")
        compare(store.draft.port, "443")
        if (data.valid === true) {
            store.setDraft("host", "  cdn.example.net ")
            store.setDraft("port", " 8443 ")
            store.setDraft("path", " /live ")
            verify(store.draftReady)
            store.saveAddress()
            var body = lastBody("destinationRuleCreate")
            compare(Object.keys(body).sort(), ["allowClientDisclosure", "allowCredentials", "allowFetch", "expectedProviderRevision",
                                               "host", "networkScope", "path", "port", "scheme"])
            compare(body.host, "cdn.example.net")
            compare(body.port, 8443)
            compare(typeof body.port, "number")
            compare(body.path, "/live")
            compare(body.scheme, "https")
            return
        }
        var set = data.set
        if (set.kind !== undefined) {
            store.setDraft("kind", set.kind)
        }
        for (var name in set) {
            if (name !== "kind") {
                store.setDraft(name, set[name])
            }
        }
        if (data.touch === true) {
            store.touchDraft("host")
        }
        compare(store.draftProblems[data.field], data.expect)
        verify(!store.draftReady, "the button waits")
        store.saveAddress()
        compare(asked(m), [], "nothing sent")
    }

    function test_the_store_never_calls_array_is_array_and_copies_what_it_keeps() {
        opened()
        var kept = store.egress
        apiClient.raw.liveEgressStatus.defaultPolicy.mode = "require_protected"
        compare(apiClient.liveEgressStatus.defaultPolicy.mode, "require_protected", "the client's own value changed under the store")
        compare(store.egress.defaultPolicy.mode, "prefer_protected")
        compare(kept.defaultPolicy.mode, "prefer_protected")
        compare(store.rule.mode, "prefer_protected")
        verify(Array.isArray(store.addonChoices))
        verify(Array.isArray(store.whomOptions))
        verify(Array.isArray(store.vpns))
        verify(Array.isArray(store.footLines))
        verify(Array.isArray(store.sourcesFold))
        compare(store.addonChoices, [{ value: local(), label: "Local Channels" }])
    }

    function test_the_calm_panel_comes_only_when_every_group_not_hidden_was_refused_data() {
        return [{ tag: "the keys refused too", keys: "refused", after: "none" },
                { tag: "the keys answered", keys: "answered", after: "shown" }]
    }
    function test_the_calm_panel_comes_only_when_every_group_not_hidden_was_refused(data) {
        var refusal = function(words) {
            return liveApiClient.serverError("LIVE_CAPABILITY_REQUIRED", words, false, { status: 403 })
        }
        make()
        liveApiClient.failAdmin(liveOut("adminProviders"), refusal("The active profile cannot administer Live providers."))
        liveApiClient.failAdmin(liveOut("adminSessions"), refusal("The active profile cannot administer Live providers."))
        apiClient.egressFail("Only an authorized home owner may manage Live destination rules.", undefined,
                             { status: 403, code: "LIVE_CAPABILITY_REQUIRED", retryable: false })
        settle()
        compare(store.sourcesState, "notAllowed")
        compare(store.whoState, "notAllowed")
        compare(store.watchingState, "notAllowed")
        compare(store.protectState, "notAllowed")
        compare(store.addressesState, "folded")
        compare(store.keysState, "folded")
        compare(store.state, "shown", "a folded group never read was not refused")
        compare(store.groupFailure("sources").words, store.words.notAllowedLine)
        store.openGroup("addresses")
        pass()
        compare(store.addressesState, "notAllowed")
        compare(store.state, "shown")
        store.openGroup("keys")
        if (data.keys === "refused") {
            failOp("keyState", refusal("The active profile cannot rotate Live cryptographic keys."))
        } else {
            answerOp("keyState")
        }
        compare(store.state, data.after)
    }

    // ---------------- more corners: sight, Refresh, the sign-in, numbers ----------------

    // The VPN rule's change carries the saved row's number, or 0 when the read said there is
    // none. With the rule never read, neither is known: nothing is sent.
    function test_the_vpn_rule_is_never_changed_without_its_number() {
        make()
        apiClient.egressFail("The Live provider service is unavailable.", undefined,
                             { status: 503, code: "LIVE_PROVIDER_UNAVAILABLE", retryable: true })
        settle()
        compare(store.protectState, "failed")
        var m = mark()
        verify(!store.setMode("off"), "refused: the rule's number is not known")
        verify(!store.setMode("require_protected"))
        compare(asked(m), [], "nothing sent with a number the store made up")
        compare(store.changing, "")
        compare(store.protectBusy, "")
    }

    // A change answered while the page is out of sight: taken at once; what it reads after waits
    // for sight and is sent once.
    function test_an_answer_after_the_page_left_sight_is_taken_and_its_reads_wait() {
        opened({ world: { watching: 2 } })
        store.turnOff(local())
        store.active = false
        var m = mark()
        answerOp("providerDisable")
        compare(store.changing, "sources:" + local(), "the change stays out while its reads wait for sight")
        compare(row(store.sources, local()).readiness, "disabled", "taken out of sight")
        compare(row(store.sources, local()).providerRevision, 4)
        compare(asked(m), [], "the reads after it wait for sight")
        store.active = true
        compare(asked(m), ["adminProviders", "adminSessions", "browse"], "sent once in sight")
        settle()
        compare(store.changing, "")
        store.active = false
        store.active = true
        pass()
        compare(asked(m), ["adminProviders", "adminSessions", "browse"], "and only once")
        compare(store.watching.count, 0)
        compare(store.faultCount, 2, "the server ended its playbacks with a fault")
    }

    // Two changes pressed quickly on two rows of one group: the second sends nothing and says so
    // on its own row; the first goes on.
    function test_two_removals_pressed_quickly_on_two_rows() {
        opened({ world: { rules: 2 } })
        store.openGroup("addresses")
        settle()
        compare(store.addresses.count, 2)
        var first = store.addresses.get(0).ruleId, second = store.addresses.get(1).ruleId
        var m = mark()
        verify(store.removeAddress(first))
        verify(!store.removeAddress(second))
        compare(asked(m), ["destinationRuleDelete"], "one request")
        compare(row(store.addresses, second).note, store.words.waitOther)
        verify(!row(store.addresses, second).busy)
        verify(row(store.addresses, first).busy)
        answerOp("destinationRuleDelete")
        settle()
        compare(store.addresses.indexOfKey(first), -1)
        compare(row(store.addresses, second).note, store.words.waitOther, "the wait stays until the row's next change")
    }

    // Refresh while an add-on is being turned off: the reads sent before the change took effect
    // never undo it, and each kind is read once more after it.
    function test_refresh_while_turning_off_never_undoes_it() {
        opened({ world: { watching: 2 } })
        store.turnOff(local())
        var m = mark()
        store.refresh()
        var olderAdmin = liveOut("adminProviders")
        answerOp("providerDisable")
        compare(row(store.sources, local()).readiness, "disabled")
        verify(liveApiClient.answerAdmin(olderAdmin, [apiClient.adminProviderSample()]))
        pass()
        compare(row(store.sources, local()).readiness, "disabled", "the older read undoes nothing")
        compare(row(store.sources, local()).providerRevision, 4)
        settle()
        compare(row(store.sources, local()).readiness, "disabled")
        compare(count(asked(m), "adminProviders"), 2)
        compare(count(asked(m), "adminSessions"), 2)
        compare(count(asked(m), "browse"), 2)
        compare(count(asked(m), "providerDisable"), 0, "the change is never sent again")
    }

    // Another profile chosen while the VPN rule is being saved: the client drops the change's
    // ticket before the new profile's sign-in arrives. Nothing is said, nothing stays busy, and
    // the page starts anew once the new sign-in is in force.
    function test_another_profile_chosen_while_the_vpn_rule_is_saving() {
        opened()
        verify(store.setMode("require_protected"))
        verify(store.protectBusy !== "")
        startedSpy.clear()
        apiClient.selectProfile(people().ownerProfile)
        pass()
        compare(store.protectBusy, "", "the dropped change is not busy")
        compare(store.protectNote, {}, "and says nothing")
        compare(store.changing, "")
        apiClient.profileSelectAnswers(apiClient.authToken, "owner", undefined, {
            session_id: apiClient.sessionId, home_id: apiClient.homeId, active_profile_id: people().ownerProfile,
            active_profile_name: "Sam", active_profile_type: "account", role: "owner",
            capabilities: apiClient.rightsOf("owner"), capability_revision: apiClient.capabilityRevision + 1 })
        pass()
        compare(startedSpy.count, 1)
        settle()
        compare(store.state, "shown")
        compare(store.protectNote, {})
        compare(store.rule.mode, "prefer_protected", "nothing was saved")
    }

    // Live TV switched off found first by the VPN rule's read, on apiClient's road: the Live
    // reads still out are let go and nothing more is asked.
    function test_live_switched_off_found_first_by_the_vpn_rules_read() {
        make({ keeper: true })
        var admin = liveOut("adminProviders")
        apiClient.egressFail("The Live resource was not found.")
        pass()
        compare(store.state, "off")
        verify(!liveApiClient.isOut(admin), "the Live reads were cancelled")
        verify(keeper.liveOff, "the keeper is told")
        var m = mark()
        settle()
        compare(store.state, "off")
        compare(asked(m), [], "nothing more asked")
        compare(store.sources.count, 0)
        compare(store.people.count, 0)
    }

    // A stop refused because the playback moved on, with the page out of sight: the stop's own
    // read and its second send go on; the reads after it wait for sight.
    function test_the_stop_goes_on_by_itself_out_of_sight() {
        opened({ world: { watching: 2 } })
        var one = people().sessionOne
        liveApiClient.beat()
        store.stop(one)
        store.active = false
        var m = mark()
        answerOp("sessionTerminate")
        compare(asked(m), ["adminSessions"], "the playbacks are read out of sight")
        verify(liveApiClient.answerAdmin(liveOut("adminSessions")))
        pass()
        compare(asked(m), ["adminSessions", "sessionTerminate"], "sent once more")
        compare(lastBody("sessionTerminate").expectedRevision, 8)
        answerOp("sessionTerminate")
        verify(store.changing !== "", "the stop stays out while its reads wait for sight")
        compare(asked(m), ["adminSessions", "sessionTerminate"], "its reads after wait for sight")
        store.active = true
        compare(asked(m), ["adminProviders", "adminSessions", "adminSessions", "sessionTerminate"])
        settle()
        compare(store.changing, "")
    }

    // A stop refused while Refresh's read of the playbacks is out: that read was sent before the
    // refusal, so the stop waits for one sent after it.
    function test_the_stop_waits_for_a_read_sent_after_its_refusal() {
        opened({ world: { watching: 2 } })
        var one = people().sessionOne
        liveApiClient.beat()
        store.stop(one)
        store.refresh()
        var older = liveOut("adminSessions")
        settleExcept(older)
        var m = mark()
        answerOp("sessionTerminate")
        compare(asked(m), [], "the read already out finishes first")
        verify(liveApiClient.answerAdmin(older))
        pass()
        compare(asked(m), ["adminSessions"], "one read sent after the refusal")
        compare(count(asked(m), "sessionTerminate"), 0, "not sent again on the older read")
        verify(liveApiClient.answerAdmin(liveOut("adminSessions")))
        pass()
        compare(asked(m), ["adminSessions", "sessionTerminate"])
        answerOp("sessionTerminate")
        settle()
        compare(store.changing, "")
        compare(store.watching.indexOfKey(one), -1)
    }
    // Every read out answered, except one.
    function settleExcept(keep) {
        var out = liveApiClient.outIds().slice()
        for (var i = 0; i < out.length; ++i) {
            var one = sentWith(out[i])
            if (out[i] !== keep && one !== null && one.operation !== "sessionTerminate") {
                liveApiClient.answerWorld(out[i])
            }
        }
        while (apiOut("profileList") !== null) {
            apiClient.profileListArrives()
        }
        while (apiOut("egress") !== null) {
            apiClient.egressAnswer()
        }
        pass()
    }

    // An address edited while a read takes it away: the draft stays, and saving says so in the
    // sheet with nothing sent.
    function test_an_address_that_goes_while_it_is_edited() {
        opened({ world: { rules: 1 } })
        store.openGroup("addresses")
        settle()
        store.beginAddress(people().ruleOne)
        store.setDraft("path", "/hls2")
        apiClient.world.rules[local()].splice(0, 1)
        store.refresh()
        settle()
        compare(store.addresses.count, 0)
        compare(store.draft.path, "/hls2", "the draft stays")
        var m = mark()
        verify(!store.saveAddress())
        compare(store.sheetNote.words, store.words.addressGone)
        compare(asked(m), [])
    }

    // The person with only the right for secrets: one request at the opening, the keys group
    // alone, and a key change that reads nothing else.
    function test_the_right_for_secrets_alone_changes_a_key_and_reads_nothing_else() {
        make({ person: "secretsOnly" })
        compare(asked(), ["keyState"])
        settle()
        compare(store.state, "shown")
        compare(store.sourcesState, "hidden")
        compare(store.protectState, "hidden")
        compare(store.keysState, "shown")
        var m = mark()
        store.refresh()
        compare(asked(m), ["keyState"], "Refresh reads the keys alone")
        settle()
        var n = mark()
        store.beginKey("token_hash")
        store.setKeyName("tok-2")
        verify(store.useKey())
        answerOp("keyRotate:token_hash")
        settle()
        compare(asked(n), ["keyRotate:token_hash"], "nothing it may not read")
        compare(row(store.keys, "token_hash").name, "tok-2")
    }

    // Turning on (apiClient's ticket) cut off by another server: nothing said, nothing busy, and
    // the ticket's late end is let go.
    function test_turning_on_cut_off_by_another_server_says_nothing() {
        opened({ world: { copyOff: true } })
        verify(store.turnOn(local()))
        apiClient.changeServer("http://192.168.1.30:44301")
        pass()
        compare(store.state, "signedOut")
        compare(store.changing, "")
        compare(store.sources.count, 0)
        var m = mark()
        settle()
        compare(asked(m), [], "nothing asked after")
    }

    // Refresh's one read from the switched-off panel, cut off by another profile: the page
    // starts anew under the new profile and the old read's end changes nothing.
    function test_the_off_panels_read_cut_off_by_another_profile() {
        apiClient.liveOff = true
        make()
        settle()
        compare(store.state, "off")
        store.refresh()
        verify(store.refreshBusy)
        apiClient.liveOff = false
        verify(apiClient.changeProfile(people().ownerProfile))
        pass()
        compare(store.state, "loading")
        settle()
        compare(store.state, "shown")
        verify(!store.refreshBusy)
    }

    // "If the VPN is down, play without it" changes only that switch: the saved rule's own VPN is
    // sent as it is, never swapped for another one the app picks.
    function test_the_fall_back_switch_keeps_the_rules_own_vpn() {
        apiClient.world = apiClient.sampleWorld({})
        apiClient.world.egress.profiles.push({ id: "home-wg", name: "Home WireGuard", kind: "wireguard", selectableByProfiles: true })
        apiClient.world.egress.assignments.push({ id: "e1f2a3b4-c5d6-4e7f-8091-a2b3c4d5e6f7", scopeType: "server_default",
                                                  scopeKey: "server", mode: "prefer_protected", policyId: "home-wg",
                                                  allowFallback: false, revision: 2 })
        opened()
        compare(store.rule.policyId, "home-wg")
        // The VPN of the saved rule is taken off the server meanwhile; the copy still names it.
        apiClient.world.egress.profiles.splice(1, 1)
        var held = store.deep(store.egress)
        held.profiles.splice(1, 1)
        store.egress = held
        store.present()
        compare(store.rule.policyId, "home-wg")
        // A VPN the server no longer lists is never sent: the switch waits for a VPN to be chosen.
        var m = mark()
        verify(!store.setFallback(true))
        compare(asked(m), [], "nothing names a VPN the server does not list")
        // With the rule's own VPN listed, the switch sends it as it is.
        var back = { id: "home-wg", name: "Home WireGuard", kind: "wireguard", selectableByProfiles: true }
        apiClient.world.egress.profiles.push(back)
        held = store.deep(store.egress)
        held.profiles.push(back)
        store.egress = held
        store.present()
        verify(store.setFallback(true))
        compare(ruleArgs(), ["server_default", "", "prefer_protected", "home-wg", true, 2], "the rule's own VPN")
        answerRule()
    }

    // ---------------- an end told inside the call ----------------

    // The Live client can refuse a request inside the call that sends it, before the number is
    // returned: a read so refused ends as a failed read, which can be tried again.
    function test_a_read_refused_inside_its_call_ends_as_a_failed_read() {
        opened()
        var m = mark()
        liveApiClient.refuseInsideCall(undefined, ["keyState"], 1)
        store.openGroup("keys")
        pass()
        compare(store.keysState, "failed")
        compare(store.groupFailure("keys").words, store.words.readFailed)
        compare(store.groupFailure("keys").code, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        compare(store.reading.keys, undefined, "the read is not held as out")
        store.retry("keys")
        compare(count(asked(m), "keyState"), 2, "Try again reads once more")
        settle()
        compare(store.keysState, "shown")
    }

    function test_a_change_refused_inside_its_call_ends_as_a_refused_change_data() {
        return [
            { tag: "turning off", road: "turnOff", op: "providerDisable", place: "row" },
            { tag: "who can watch", road: "who", op: "grantSet", place: "sheet" },
            { tag: "a stop", road: "stop", op: "sessionTerminate", place: "row" },
            { tag: "an address added", road: "addressAdd", op: "destinationRuleCreate", place: "sheet" },
            { tag: "an address changed", road: "addressEdit", op: "destinationRuleUpdate", place: "sheet" },
            { tag: "an address removed", road: "addressRemove", op: "destinationRuleDelete", place: "row" },
            { tag: "a key", road: "key", op: "keyRotate:envelope", place: "sheet" },
            { tag: "turning off, cancelled", road: "turnOff", op: "providerDisable", place: "row", cancel: true },
            { tag: "who can watch, cancelled", road: "who", op: "grantSet", place: "sheet", cancel: true }
        ]
    }
    function test_a_change_refused_inside_its_call_ends_as_a_refused_change(data) {
        opened({ world: { watching: 2, rules: 1 } })
        store.openGroup("addresses")
        store.openGroup("keys")
        settle()
        var rowModel = data.road === "stop" ? store.watching : data.road === "addressRemove" ? store.addresses : store.sources
        var rowKey = data.road === "stop" ? people().sessionTwo : data.road === "addressRemove" ? people().ruleOne : local()
        function press() {
            switch (data.road) {
            case "turnOff": return store.turnOff(local())
            case "who": return store.changeWho(kids(), local(), "browse")
            case "stop": return store.stop(people().sessionTwo)
            case "addressAdd":
                store.beginAddress("")
                store.setDraft("host", "cdn.example.net")
                return store.saveAddress()
            case "addressEdit":
                store.beginAddress(people().ruleOne)
                store.setDraft("path", "/hls2")
                return store.saveAddress()
            case "addressRemove": return store.removeAddress(people().ruleOne)
            case "key":
                store.beginKey("envelope")
                store.setKeyName("env-2")
                return store.useKey()
            }
            return false
        }
        if (data.cancel === true) {
            liveApiClient.cancelInsideCall([data.op], 1)
        } else {
            liveApiClient.refuseInsideCall(undefined, [data.op], 1)
        }
        var m = mark()
        verify(press(), "pressed")
        pass()
        compare(store.changing, "", "the change is over")
        verify(!store.sheetBusy, "the sheet is no longer busy, so it can be closed")
        if (data.cancel === true) {
            compare(store.sheetNote, {}, "a cancel says nothing")
            compare(row(rowModel, rowKey).note, "")
        } else if (data.place === "sheet") {
            compare(store.sheetNote.words, "Elixir is busy renewing your sign-in. Try again in a moment.")
            compare(store.sheetNote.code, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        } else {
            compare(row(rowModel, rowKey).note, "Elixir is busy renewing your sign-in. Try again in a moment.")
            compare(row(rowModel, rowKey).noteCode, "LIVE_CLIENT_AUTH_QUEUE_FULL")
            verify(!row(rowModel, rowKey).busy)
        }
        compare(count(asked(m), data.op), 1)
        verify(press(), "the next press works")
        compare(count(asked(m), data.op), 2, "and sends")
        verify(liveOut(data.op) > 0)
        answerOp(data.op)
        settle()
        compare(store.changing, "")
    }

    // ---------------- a change is over when its reads have ended ----------------

    // An address added moves the add-on's number, and no answer carries it: a second change
    // pressed before the add-ons are read again waits, and is then sent with the new number.
    function test_a_second_change_waits_for_the_first_ones_reads() {
        opened()
        store.openGroup("addresses")
        settle()
        store.beginAddress("")
        store.setDraft("host", "cdn.example.net")
        verify(store.saveAddress())
        compare(lastBody("destinationRuleCreate").expectedProviderRevision, 3)
        answerOp("destinationRuleCreate")
        verify(liveOut("adminProviders") > 0, "the add-ons are being read again")
        compare(store.changing, "addresses:new", "the busy mark stays")
        var m = mark()
        store.beginAddress("")
        store.setDraft("host", "cdn2.example.net")
        verify(!store.saveAddress())
        compare(store.sheetNote.words, store.words.waitOther)
        verify(!store.turnOff(local()))
        compare(row(store.sources, local()).note, store.words.waitOther)
        compare(asked(m), [], "nothing sent with the old number")
        settle()
        compare(store.changing, "")
        verify(store.saveAddress())
        compare(lastBody("destinationRuleCreate").expectedProviderRevision, 4, "the new number")
        answerOp("destinationRuleCreate")
        compare(store.sheetNote.words, undefined, "no refusal")
        settle()
        compare(store.addresses.count, 2)
    }

    // A narrowing reads what a stop reads: "N watching now" follows "Watching now".
    function test_a_narrowing_reads_the_add_ons_too() {
        opened({ world: { watching: 1 } })
        compare(row(store.sources, local()).activeSessions, 1)
        store.changeWho(kids(), local(), "browse")
        answerOp("grantSet")
        settle()
        compare(store.watching.count, 0)
        compare(row(store.sources, local()).activeSessions, 0)
        compare(row(store.sources, local()).line, store.words.watchingWords(0))
    }

    // A good read of the keys tells the keeper Live TV is on.
    function test_a_good_read_of_the_keys_tells_the_keeper_live_is_on() {
        apiClient.liveOff = true
        make({ person: "secretsOnly", keeper: true })
        settle()
        compare(store.state, "off")
        verify(keeper.liveOff)
        store.active = false
        store.destroy()
        store = null
        apiClient.liveOff = false
        remake(true)
        settle()
        compare(store.keysState, "shown")
        verify(!keeper.liveOff, "the keeper heard Live TV is on")
    }

    // A change refused because Live TV was switched off meanwhile: the add-ons are read once,
    // and that read finding it too turns the page to its switched-off panel. Nothing says the
    // thing "isn't there any more".
    function test_a_change_refused_because_live_was_switched_off_data() {
        return [
            { tag: "turning off", road: "turnOff", op: "providerDisable" },
            { tag: "who can watch", road: "who", op: "grantSet" },
            { tag: "a stop", road: "stop", op: "sessionTerminate" },
            { tag: "an address removed", road: "addressRemove", op: "destinationRuleDelete" },
            { tag: "an address changed", road: "addressEdit", op: "destinationRuleUpdate" }
        ]
    }
    function test_a_change_refused_because_live_was_switched_off(data) {
        opened({ world: { watching: 2, rules: 1 }, keeper: true })
        store.openGroup("addresses")
        settle()
        var said = []
        store.sheetNoteChanged.connect(function() { if (store.sheetNote.words !== undefined) said.push(store.sheetNote.words) })
        apiClient.liveOff = true
        switch (data.road) {
        case "turnOff": store.turnOff(local()); break
        case "who": store.changeWho(kids(), local(), "browse"); break
        case "stop": store.stop(people().sessionTwo); break
        case "addressRemove": store.removeAddress(people().ruleOne); break
        case "addressEdit":
            store.beginAddress(people().ruleOne)
            store.setDraft("path", "/hls2")
            store.saveAddress()
            break
        }
        var m = mark()
        liveApiClient.answerAdmin(liveOut(data.op))
        pass()
        compare(asked(m), ["adminProviders"], "the add-ons are read once")
        for (var i = 0; i < store.sources.count; ++i) {
            compare(store.sources.get(i).note, "")
        }
        for (var w = 0; w < store.watching.count; ++w) {
            compare(store.watching.get(w).note, "")
        }
        for (var a = 0; a < store.addresses.count; ++a) {
            compare(store.addresses.get(a).note, "")
        }
        settle()
        compare(store.state, "off", "the switched-off panel")
        verify(keeper.liveOff)
        compare(said, [], "nothing said in the sheet")
        compare(store.changing, "")
        verify(!store.sheetBusy && !store.sheetReading)
    }

    // A change the server made, whose answer the app could not read: said as a change with no
    // answer, and its part read once.
    function test_an_answer_the_app_cannot_read_after_a_change_data() {
        return [
            { tag: "turning off, a shape the app refuses", road: "turnOff", place: "row", reads: ["adminProviders"],
              code: "LIVE_CLIENT_CONTRACT_INVALID" },
            { tag: "who can watch, too large", road: "who", place: "sheet", reads: ["adminProviders"],
              code: "LIVE_CLIENT_RESPONSE_TOO_LARGE" },
            { tag: "turning on, not an object", road: "turnOn", place: "row", reads: ["adminProviders", "browse"], code: "" },
            { tag: "the VPN rule, not an object", road: "protect", place: "protect", reads: ["egress"], code: "" }
        ]
    }
    function test_an_answer_the_app_cannot_read_after_a_change(data) {
        opened({ world: data.road === "turnOn" ? { copyOff: true } : {} })
        var m = mark()
        var op = ""
        switch (data.road) {
        case "turnOff":
            store.turnOff(local())
            op = "providerDisable"
            verify(!liveApiClient.answerAdmin(liveOut(op), { operationId: apiClient.newUuid(), status: "queued", revision: 4,
                                                             providerId: local(), audit: apiClient.auditSample() }))
            pass()
            break
        case "who":
            store.changeWho(kids(), local(), "browse")
            op = "grantSet"
            failOp(op, { code: "LIVE_CLIENT_RESPONSE_TOO_LARGE", message: "The Live response is too large.", retryable: false })
            break
        case "turnOn":
            store.turnOn(local())
            op = "setExtensionInstanceEnabled"
            apiClient.instanceEnabledAnswers(undefined, "not an object")
            pass()
            break
        case "protect":
            store.setMode("require_protected")
            op = "updateLiveEgressPolicy"
            apiClient.egressPolicyAnswer("not an object")
            pass()
            break
        }
        var note = data.place === "row" ? row(store.sources, local()) : null
        var words = data.place === "row" ? note.note : data.place === "sheet" ? store.sheetNote.words : store.protectNote.words
        var tone = data.place === "row" ? note.noteTone : data.place === "sheet" ? store.sheetNote.tone : store.protectNote.tone
        var code = data.place === "row" ? note.noteCode : store[data.place === "sheet" ? "sheetNote" : "protectNote"].code
        compare(words, store.words.noAnswerSaved)
        compare(tone, store.words.noteToneOf(store.words.noAnswerSaved, null))
        compare(code, data.code)
        compare(asked(m).filter(function(one) { return one !== op }), data.reads, "its part is read once")
        settle()
        compare(store.changing, "")
        compare(count(asked(m), op), 1, "never sent again by itself")
    }

    // The change of profile as the C++ plays it: apiClient's requests are cancelled and the VPN
    // rule's status emptied at once; the new session, and with it the Live client's change, comes
    // later. In the window nothing is said, nothing stays busy, and nothing fails.
    function test_the_window_of_a_change_of_profile() {
        opened({ world: { watching: 1 } })
        verify(store.setMode("require_protected"))
        store.refresh()
        verify(apiOut("profileList") !== null && apiOut("egressPolicy") !== null, "a profiles read and a rule change are out")
        startedSpy.clear()
        verify(apiClient.beginProfileChange(people().ownerProfile))
        pass()
        pass()
        compare(startedSpy.count, 0, "not started anew yet")
        compare(store.protectBusy, "")
        compare(store.changing, "")
        compare(store.protectNote, {}, "nothing said of the dropped change")
        verify(liveOut("adminProviders") > 0, "the Live reads go on in the window")
        liveApiClient.answerAdmin(liveOut("adminProviders"))
        liveApiClient.answerWorld(liveOut("browse"))
        liveApiClient.answerAdmin(liveOut("adminSessions"))
        pass()
        for (var g = 0; g < store.groupKeys.length; ++g) {
            compare(store.groupFailure(store.groupKeys[g]), {}, store.groupKeys[g] + " says no failure")
        }
        compare(store.state, "shown")
        verify(apiClient.profileChangeArrives())
        pass()
        compare(startedSpy.count, 1)
        settle()
        compare(store.state, "shown")
        compare(store.protectNote, {})
        compare(store.rule.mode, "prefer_protected", "nothing was saved")
        for (var h = 0; h < store.groupKeys.length; ++h) {
            compare(store.groupFailure(store.groupKeys[h]), {})
        }
    }

    // ---------------- the rule for everyone, every pair, everywhere it is shown ----------------

    // For every pair of the server's own default and the row saved for everyone (or none): the
    // checked choice, the Settings row's rule and word, the status word and the line under a
    // person all show the rule in force; every weaker choice is greyed and never sent.
    function test_every_pair_of_the_servers_default_and_the_saved_row_data() {
        var out = []
        var modes = ["off", "prefer_protected", "require_protected"]
        for (var a = 0; a < 3; ++a) {
            out.push({ tag: modes[a] + ", nothing saved", server: modes[a], saved: undefined })
            for (var b = 0; b < 3; ++b) {
                out.push({ tag: modes[a] + ", saved " + modes[b], server: modes[a], saved: modes[b] })
            }
        }
        return out
    }
    function test_every_pair_of_the_servers_default_and_the_saved_row(data) {
        var w = { serverAsks: data.server }
        if (data.saved !== undefined) {
            w.everyone = data.saved
        }
        opened({ world: w, keeper: true })
        keeper.read()
        settle()
        function strengthOf(m) { return m === "require_protected" ? 2 : m === "prefer_protected" ? 1 : 0 }
        var inForce = data.saved !== undefined && strengthOf(data.saved) >= strengthOf(data.server) ? data.saved : data.server
        compare(store.rule.mode, inForce, "the checked choice")
        compare(store.rule.revision, data.saved !== undefined ? 1 : 0, "a change is sent with the saved row's number")
        compare(keeper.everyoneMode, inForce, "the Settings row's rule")
        compare(keeper.protectWord, store.protectWord, "the Settings row's word is the status word")
        compare(store.protectWord, store.words.rowWord("protect", inForce).word)
        store.chooseWhom(kids())
        compare(store.protectLine, store.words.forEveryone(inForce), "the line under a person")
        compare(store.weakerModes, [], "a person's choices are never greyed")
        store.chooseWhom("")
        var modes = ["off", "prefer_protected", "require_protected"]
        for (var i = 0; i < modes.length; ++i) {
            var weaker = strengthOf(modes[i]) < strengthOf(data.server)
            compare(store.weakerModes.indexOf(modes[i]) >= 0, weaker, modes[i] + " greyed")
            if (weaker) {
                var m = mark()
                verify(!store.setMode(modes[i]), "never sent")
                compare(asked(m), [])
            }
        }
        compare(store.serverAsksLine === "", data.server === "off", "the grey line only while something is greyed")
    }

    // ---------------- a change held for its reads is never held for ever ----------------

    function test_a_change_held_for_its_reads_ends_however_they_end_data() {
        return [{ tag: "the read fails", how: "fail" },
                { tag: "the read is refused inside its call", how: "inside" },
                { tag: "the read is cancelled inside its call", how: "cancel" }]
    }
    function test_a_change_held_for_its_reads_ends_however_they_end(data) {
        opened()
        store.openGroup("addresses")
        settle()
        store.beginAddress("")
        store.setDraft("host", "cdn.example.net")
        verify(store.saveAddress())
        if (data.how === "inside") {
            liveApiClient.refuseInsideCall(undefined, ["adminProviders"], 0)
        } else if (data.how === "cancel") {
            liveApiClient.cancelInsideCall(["adminProviders"], 0)
        }
        answerOp("destinationRuleCreate")
        if (data.how === "fail") {
            compare(store.changing, "addresses:new", "held while the add-ons are read")
            failOp("adminProviders", { code: "LIVE_INTERNAL_ERROR", message: "Internal error.", retryable: false, status: 500 })
        }
        settle()
        liveApiClient.insideCallOff()
        compare(store.changing, "", "the change is over")
        verify(!store.sheetBusy)
        compare(store.changeWaits, {})
    }

    // ---------------- after the runs in the app ----------------

    // A read that gets no answer never makes the page forget a name it had read: the add-on's row
    // and the playback's line keep it. Only a good answer, the lists found switched off by an
    // answer, or a new start replace it.
    function test_a_failed_read_keeps_the_names_last_read() {
        opened({ world: { watching: 1 } })
        compare(row(store.sources, local()).title, "Local Channels")
        compare(store.watching.get(0).addonName, "Local Channels")
        apiClient.unreachable = true
        store.refresh()
        settle()
        compare(store.sourcesState, "failed", "the add-ons' list got no answer")
        var r = row(store.sources, local())
        compare([r.title, r.name], ["Local Channels", "Local Channels"], "the name last read is kept")
        verify(r.line !== store.words.nameUnknown, "never 'couldn't read its name'")
        compare(store.watching.get(0).addonName, "Local Channels", "the playback's line keeps it")
        verify(String(store.watching.get(0).line).indexOf("Local Channels") >= 0)
        compare(store.addonChoices[0].label, "Local Channels")
        // Only the browse list fails; the rest answers.
        apiClient.unreachable = false
        store.refresh()
        verify(liveApiClient.fail(liveOut("browse"), liveApiClient.noAnswer()))
        settle()
        compare(store.sourcesState, "shown")
        compare(row(store.sources, local()).title, "Local Channels", "kept through a failed read of the names alone")
        // A good answer replaces them.
        apiClient.world.providers[0].name = "Harbor Channels"
        store.refresh()
        settle()
        compare(row(store.sources, local()).title, "Harbor Channels", "a good answer replaces the name")
        // The lists found switched off by the server's answer: no name is known any more.
        apiClient.listsOff = true
        store.refresh()
        settle()
        compare(store.sourcesState, "listsOff")
        compare(row(store.sources, local()).title, "Add-on")
        apiClient.listsOff = false
        store.refresh()
        settle()
        compare(row(store.sources, local()).title, "Harbor Channels")
        // A new start forgets them.
        apiClient.unreachable = true
        store.startAnew()
        settle()
        compare(row(store.sources, local()), null, "a new start keeps nothing it read before")
    }

    // Another profile starts anew: a name read for the profile before is not kept through a failed
    // read of the names for the new one.
    function test_a_name_read_before_another_profile_is_not_kept_through_a_failed_read() {
        opened({ world: { watching: 1 } })
        compare(row(store.sources, local()).title, "Local Channels")
        verify(apiClient.changeProfile(people().ownerProfile))
        pass()
        verify(liveApiClient.fail(liveOut("browse"), liveApiClient.noAnswer()))
        settle()
        var r = row(store.sources, local())
        verify(r !== null)
        compare(r.title, "Add-on", "nothing read for this profile names it")
        compare(r.name, "")
        compare(r.line, store.words.nameUnknownLine(r.activeSessions))
    }

    // An add-on that reads "Off", for whatever reason, offers no "Turn off for everyone".
    function test_a_row_that_reads_off_cannot_be_turned_off_data() {
        return [{ tag: "not trusted", world: { untrusted: true } },
                { tag: "turned off for everyone", world: { copyOff: true } },
                { tag: "turned off in Add-ons", world: { offInAddOns: true }, addon: "nightSports" }]
    }
    function test_a_row_that_reads_off_cannot_be_turned_off(data) {
        opened({ world: data.world })
        var r = row(store.sources, data.addon === undefined ? local() : ids()[data.addon])
        compare(r.word, "Off")
        verify(!r.canTurnOff, "nothing left to turn off")
    }

    // With no VPN set up on the server, no change of the VPN or of playing without it is sent,
    // and the store says so for the part to grey them. "Off" is sent with no VPN named at all.
    function test_with_no_vpn_set_up_nothing_names_a_vpn() {
        opened({ world: { noVpn: true, everyone: "prefer_protected" } })
        verify(store.noVpn)
        compare(store.rule.mode, "prefer_protected")
        compare(store.rule.policyId, "warp", "the saved row names a VPN the server no longer lists")
        verify(!store.fallbackChoosable, "the switch is greyed")
        verify(!store.vpnChoosable, "the VPN's choice is greyed")
        var m = mark()
        verify(!store.setFallback(false), "playing without it: not sent")
        verify(!store.setFallback(true))
        verify(!store.setVpn("warp"), "a VPN the server does not list: not sent")
        verify(!store.setMode("require_protected"), "no VPN to name: not sent")
        compare(asked(m), [], "nothing sent")
        compare(store.protectBusy, "")
        verify(store.setMode("off"), "Off can always be chosen")
        compare(ruleArgs(), ["server_default", "", "off", "", false, 1], "Off names no VPN")
        answerRule()
        compare(store.rule.mode, "off")
    }

    // A rule never names a VPN the status does not list, even with others listed.
    function test_no_rule_names_a_vpn_the_server_does_not_list() {
        apiClient.world.egress.profiles.push({ id: "home-wg", name: "Home WireGuard", kind: "wireguard", selectableByProfiles: true })
        apiClient.world.egress.assignments.push({ id: "e1f2a3b4-c5d6-4e7f-8091-a2b3c4d5e6f7", scopeType: "server_default",
                                                  scopeKey: "server", mode: "prefer_protected", policyId: "home-wg",
                                                  allowFallback: false, revision: 2 })
        opened()
        verify(store.fallbackChoosable)
        verify(store.vpnChoosable)
        var held = store.deep(store.egress)
        held.profiles.splice(1, 1)
        store.egress = held
        store.present()
        compare(store.rule.policyId, "home-wg")
        verify(!store.fallbackChoosable, "the rule's own VPN is gone: the switch waits for a VPN to be chosen")
        verify(store.vpnChoosable, "another VPN can be chosen")
        var m = mark()
        verify(!store.setFallback(true))
        verify(!store.setVpn("home-wg"))
        verify(!store.setVpn("somewhere-else"))
        compare(asked(m), [])
        verify(store.setVpn("warp"))
        compare(ruleArgs(), ["server_default", "", "prefer_protected", "warp", false, 2])
        answerRule()
    }

    // While the orange line shows, the status word takes the "needs you" tone.
    function test_the_status_word_needs_you_while_the_orange_line_shows_data() {
        return [{ tag: "always, not ready", def: "require_protected", ready: false, word: "Always use the VPN", tone: "attention" },
                { tag: "off, a person always, not ready", def: "off", kids: true, ready: false, word: "Off", tone: "attention" },
                { tag: "always, ready", def: "require_protected", ready: true, word: "Always use the VPN", tone: "good" },
                { tag: "off, not ready, nobody needs it", def: "off", ready: false, word: "Off", tone: "quiet" }]
    }
    function test_the_status_word_needs_you_while_the_orange_line_shows(data) {
        apiClient.world.egress = { enabled: true, ready: data.ready, activeBindings: 0, availableCapacity: 0,
                                   defaultPolicy: { mode: data.def, policyId: data.def === "off" ? null : "warp", allowFallback: false },
                                   profiles: [{ id: "warp", name: "Cloudflare WARP", kind: "warp", selectableByProfiles: true }],
                                   assignments: data.kids === true
                                       ? [{ id: "e1f2a3b4-c5d6-4e7f-8091-a2b3c4d5e6f2", scopeType: "profile", scopeKey: kids(),
                                            mode: "require_protected", policyId: "warp", allowFallback: false, revision: 1 }]
                                       : [] }
        opened()
        compare(store.orangeLine !== "", data.tone === "attention")
        compare(store.groupStatus("protect"), { text: data.word, tone: data.tone })
        compare(store.protectTone, data.tone)
    }

    // The Settings row and the page's status word never disagree, in word or tone: for every rule
    // for everyone, with or without a person's own stronger rule, whatever the server says of its
    // VPN.
    function test_the_settings_row_and_the_status_word_agree_in_tone_data() {
        var out = []
        var modes = ["off", "prefer_protected", "require_protected"]
        var readies = [true, false, undefined]
        for (var a = 0; a < 3; ++a) {
            for (var r = 0; r < 3; ++r) {
                for (var k = 0; k < 2; ++k) {
                    out.push({ tag: modes[a] + ", ready " + readies[r] + (k === 1 ? ", a person always" : ""),
                               def: modes[a], ready: readies[r], kids: k === 1 })
                }
            }
        }
        return out
    }
    function test_the_settings_row_and_the_status_word_agree_in_tone(data) {
        var egress = { enabled: true, activeBindings: 0, availableCapacity: 0,
                       defaultPolicy: { mode: data.def, policyId: data.def === "off" ? null : "warp", allowFallback: false },
                       profiles: [{ id: "warp", name: "Cloudflare WARP", kind: "warp", selectableByProfiles: true }],
                       assignments: data.kids === true
                           ? [{ id: "e1f2a3b4-c5d6-4e7f-8091-a2b3c4d5e6f2", scopeType: "profile", scopeKey: kids(),
                                mode: "require_protected", policyId: "warp", allowFallback: false, revision: 1 }]
                           : [] }
        if (data.ready !== undefined) {
            egress.ready = data.ready
        }
        apiClient.world.egress = egress
        opened({ keeper: true })
        keeper.read()
        settle()
        var status = store.groupStatus("protect")
        compare(keeper.protectWord, status.text, "the same word")
        compare(keeper.protectTone, status.tone, "the same tone")
        compare(status.tone === "attention", store.orangeLine !== "", "the needs-you tone exactly while the orange line shows")
    }

    // The rule's status word only while its group is shown. Under a refusal nothing of the rule is
    // drawn; under a failed read after a good one, what was read is kept, with no word.
    function test_the_rules_status_word_only_while_its_group_is_shown() {
        opened()
        verify(store.ruleDrawn)
        compare(store.groupStatus("protect").text, "Use the VPN when it works")
        store.refresh()
        apiClient.egressFail("The Live provider service is unavailable.", undefined,
                             { status: 503, code: "LIVE_PROVIDER_UNAVAILABLE", retryable: true })
        settle()
        compare(store.protectState, "failed")
        compare(store.groupStatus("protect"), { text: "", tone: "" }, "no word over a rule that could not be read again")
        verify(store.ruleDrawn, "what was read is kept")
        compare(store.rule.mode, "prefer_protected")
        store.refresh()
        apiClient.egressFail("Only an authorized home owner may manage Live destination rules.", undefined,
                             { status: 403, code: "LIVE_CAPABILITY_REQUIRED", retryable: false })
        settle()
        compare(store.protectState, "notAllowed")
        compare(store.groupStatus("protect"), { text: "", tone: "" })
        verify(!store.ruleDrawn, "nothing of the rule under a refusal")
        compare(store.vpns, [])
        compare(store.orangeLine, "")
        var m = mark()
        verify(!store.setMode("require_protected"))
        compare(asked(m), [])
        store.refresh()
        settle()
        compare(store.protectState, "shown")
        verify(store.ruleDrawn)
        compare(store.groupStatus("protect").text, "Use the VPN when it works")
    }

    // An add-on whose name cannot be read still says how many watch it.
    function test_a_nameless_add_on_still_says_how_many_watch() {
        apiClient.listsOff = true
        opened({ world: { watching: 2 } })
        var r = row(store.sources, local())
        compare(r.line, store.words.nameUnknownLine(2))
        verify(r.line.indexOf("2 watching now") >= 0)
        compare(r.lineTone, "text3")
    }
}
