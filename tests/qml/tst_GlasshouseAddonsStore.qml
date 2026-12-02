import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse/addons" as Addons
import "support" as Support

// The store behind Add-ons, alone, on the stand-in client of the add-on pages: what it asks the
// server and when (one read at a time, only in sight, the list of add-ons only after a read that
// worked), the cards it keeps in place, a press with its own end and failure, the refusals that
// stop the asking, the client emptying its lists under the cards, and the add-on engine's reset
// with its follow on a clock of its own. Every timer is triggered by hand.
TestCase {
    id: testCase
    name: "GlasshouseAddonsStore"
    when: windowShown

    // A fresh stand-in for each test; the store finds it by this name, as it finds the app's.
    property var apiClient: null
    property var store: null
    property int cardsGone: 0
    property double clock: Date.parse("2026-11-30T12:00:00Z")

    Component { id: clientMaker; Support.AddonsClient {} }
    Component { id: storeMaker; Addons.AddonsStore {} }
    Component { id: textMaker; Addons.AddonsText {} }
    // The cards on screen, to see that an answer keeps them.
    Component {
        id: viewMaker
        Repeater {
            delegate: Item {
                width: 10; height: 10
                Component.onDestruction: testCase.cardsGone += 1
            }
        }
    }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    SignalSpy { id: changedSpy; signalName: "dataChanged" }
    SignalSpy { id: insertedSpy; signalName: "rowsInserted" }
    SignalSpy { id: removedSpy; signalName: "rowsRemoved" }

    function init() {
        apiClient = createTemporaryObject(clientMaker, testCase)
        cardsGone = 0
        clock = Date.parse("2026-11-30T12:00:00Z")
    }
    function cleanup() {
        store = null
    }

    // ---- helpers ----

    function make() {
        store = createTemporaryObject(storeMaker, host)
        store.now = function() { return testCase.clock }
        return store
    }
    // The page comes into sight: the store starts by itself.
    function open() {
        make()
        store.active = true
        return store
    }
    // A turn passes: the client's posted ends, then whatever the store left for later.
    function pass() {
        apiClient.turn()
        wait(0)
        apiClient.turn()
    }
    function ids() { return apiClient.ids }
    function shown(status) {
        open()
        verify(apiClient.statusArrives(status === undefined ? apiClient.sampleStatus() : status) !== 0)
        pass()
        compare(store.state, "shown")
        verify(apiClient.catalogArrives(apiClient.sampleCatalog()) !== 0)
        pass()
        return store
    }
    function timer(name) {
        var found = findChild(store, name)
        verify(found !== null, name)
        return found
    }
    function row(id) {
        var at = store.cards.indexOfKey(id)
        return at < 0 ? null : store.cards.get(at)
    }
    function keys() {
        var out = []
        for (var i = 0; i < store.cards.count; ++i) {
            out.push(store.cards.keyAt(i))
        }
        return out
    }
    function names() {
        var out = []
        for (var i = 0; i < store.cards.count; ++i) {
            out.push(store.cards.get(i).name)
        }
        return out
    }
    function kinds() {
        return apiClient.requests.map(function(one) { return one.kind })
    }
    function count(kind) {
        return apiClient.requests.filter(function(one) { return one.kind === kind }).length
    }
    function errors() {
        var out = []
        for (var i = 0; i < store.cards.count; ++i) {
            var one = store.cards.get(i)
            if (one.error !== "") {
                out.push(one.id)
            }
        }
        return out
    }
    // The sample answer with one item changed.
    function statusWith(id, change) {
        var answer = apiClient.sampleStatus()
        for (var i = 0; i < answer.items.length; ++i) {
            if (answer.items[i].extensionId === id) {
                for (var key in change) {
                    answer.items[i][key] = change[key]
                }
            }
        }
        return answer
    }
    function statusWithout(id) {
        var answer = apiClient.sampleStatus()
        answer.items = answer.items.filter(function(one) { return one.extensionId !== id })
        return answer
    }
    function item(id, name, extra) {
        var made = { extensionId: id, name: name, version: "1.0.0", kind: "module", trustLevel: "community", enabled: true,
                     severity: "ready", statusCode: "ready", label: "Ready", description: "1 instance configured and working normally.",
                     primaryAction: "open", primaryActionLabel: "Open", canUninstall: true }
        for (var key in extra) {
            made[key] = extra[key]
        }
        return made
    }
    // Answers the reads the client sends by itself after a press, each as given.
    function answerFollowUps(status) {
        while (apiClient.lastRequest("instances") !== null && apiClient.isOut(apiClient.lastRequest("instances").id)) {
            apiClient.instancesArrive(apiClient.sampleInstances())
        }
        while (apiClient.lastRequest("catalog") !== null && apiClient.isOut(apiClient.lastRequest("catalog").id)) {
            apiClient.catalogArrives(apiClient.sampleCatalog())
        }
        while (apiClient.lastRequest("controlSurface") !== null && apiClient.isOut(apiClient.lastRequest("controlSurface").id)) {
            apiClient.surfaceArrives(apiClient.sampleSurface(apiClient.lastRequest("controlSurface").extensionId))
        }
        while (apiClient.lastRequest("status") !== null && apiClient.isOut(apiClient.lastRequest("status").id)) {
            apiClient.statusArrives(status)
        }
    }
    function engineFollowUps(status) {
        apiClient.runsArrive([])
        apiClient.instancesArrive(apiClient.sampleInstances())
        apiClient.desiredArrive([])
        apiClient.statusArrives(status)
        apiClient.reconcileArrives({ run: {} })
    }

    // ---- asking ----

    function test_opening_reads_the_status_alone_then_the_catalogue() {
        open()
        compare(kinds(), ["status"])
        compare(store.state, "loading")
        compare(store.readKind, "first")
        apiClient.statusArrives(apiClient.sampleStatus())
        compare(kinds(), ["status"])                    // nothing before the read has ended
        pass()
        compare(store.state, "shown")
        compare(kinds(), ["status", "catalog"])
        apiClient.catalogArrives(apiClient.sampleCatalog())
        pass()
        compare(kinds(), ["status", "catalog"])
        compare(row(ids().localChannels).line, "Live TV from a channel list")
        compare(row(ids().localChannels).icon, "live")
    }

    function test_a_refused_first_read_sends_no_catalogue() {
        open()
        apiClient.refuseNotOwner("status")
        pass()
        compare(store.state, "notOwner")
        compare(kinds(), ["status"])                    // one request in all
        wait(0)
        compare(apiClient.requests.length, 1)
    }

    function test_nothing_held_before_is_shown() {
        var sample = apiClient.sampleStatus()
        apiClient.setAddOns({ extensionsStatusItems: sample.items, extensionsInstalled: apiClient.sampleCatalog().installed })
        open()
        compare(store.count, 0)
        // News from the client before the store's own answer is not shown either.
        apiClient.setAddOns({ extensionsStatusItems: statusWithout(ids().debrid).items })
        compare(store.count, 0)
        compare(store.cards.count, 0)
        // The answer equals what the client held, so it says nothing; the read's end is enough.
        apiClient.statusArrives({ needsAttentionCount: 0, items: statusWithout(ids().debrid).items })
        pass()
        compare(store.count, 5)
        compare(row(ids().localChannels).line, "")      // the catalogue is not this store's yet
        compare(row(ids().localChannels).icon, "sliders")
    }

    function test_clock_reads_every_five_seconds_only_in_sight() {
        shown()
        var clockTimer = timer("addonsClock")
        compare(clockTimer.interval, 5000)
        verify(clockTimer.running)
        verify(clockTimer.repeat)
        var before = apiClient.requests.length
        clockTimer.triggered()
        compare(apiClient.requests.length, before + 1)
        compare(apiClient.lastRequest("status").kind, "status")
        compare(store.readKind, "clock")
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        store.active = false
        verify(!clockTimer.running)
        before = apiClient.requests.length
        clockTimer.triggered()
        clockTimer.triggered()
        compare(apiClient.requests.length, before)
    }

    function test_one_read_at_a_time() {
        shown()
        var clockTimer = timer("addonsClock")
        clockTimer.triggered()
        clockTimer.triggered()
        clockTimer.triggered()
        compare(count("status"), 2)
        store.checkAgain()
        compare(count("status"), 2)
        apiClient.statusArrives(apiClient.sampleStatus())
        clockTimer.triggered()
        compare(count("status"), 2)                     // the end has not come yet
        pass()
        clockTimer.triggered()
        compare(count("status"), 3)
    }

    function test_coming_back_into_sight_reads_once() {
        shown()
        var before = count("status")
        store.active = false
        compare(count("status"), before)
        store.active = true
        compare(count("status"), before + 1)
        compare(store.readKind, "sight")
        store.active = false
        store.active = true
        compare(count("status"), before + 1)            // one still out
        compare(count("catalog"), 1)
    }

    function test_an_answer_after_leaving_sight_is_taken_and_nothing_more_is_asked() {
        shown()
        timer("addonsClock").triggered()
        store.active = false
        var before = apiClient.requests.length
        apiClient.statusArrives(statusWith(ids().debrid, { severity: "progress", statusCode: "provider_not_ready" }))
        pass()
        compare(row(ids().debrid).statusWords, "Starting")
        compare(apiClient.requests.length, before)
        wait(20)
        compare(apiClient.requests.length, before)
    }

    function test_the_catalogue_waits_for_sight_too() {
        open()
        store.active = false
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(store.state, "shown")
        compare(kinds(), ["status"])                    // nothing asked out of sight
        store.active = true
        compare(kinds(), ["status", "status"])
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(kinds(), ["status", "status", "catalog"])
    }

    function test_failed_read_keeps_cards_and_says_out_of_date_once() {
        shown()
        var clockTimer = timer("addonsClock")
        clockTimer.triggered()
        apiClient.statusFails("Connection refused", null, { status: 0 })
        pass()
        compare(store.state, "stale")
        compare(store.count, 6)
        compare(store.staleWords, "May be out of date. Could not reach your server.")
        clockTimer.triggered()
        apiClient.statusFails("Internal server error", null, { status: 500 })
        pass()
        compare(store.state, "stale")
        compare(store.staleWords, "May be out of date. Could not reach your server.")   // said once
        clockTimer.triggered()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(store.state, "shown")
        compare(store.staleWords, "")
    }

    function test_read_gives_up_at_its_limit_and_a_late_answer_is_taken() {
        shown()
        timer("addonsClock").triggered()
        var lost = apiClient.lastRequest("status")
        var watch = timer("addonsReadWatch")
        compare(watch.interval, 30000)
        watch.triggered()
        compare(store.readTicket, 0)
        compare(store.state, "stale")
        verify(store.staleWords !== "")
        apiClient.statusArrives(statusWith(ids().debrid, { severity: "progress", statusCode: "provider_not_ready" }), lost.id)
        pass()
        compare(store.state, "shown")
        compare(store.staleWords, "")
        compare(row(ids().debrid).statusWords, "Starting")
    }

    function test_first_read_failure_without_refusal_is_failed_with_try_again() {
        open()
        apiClient.statusFails("Internal server error", null, { status: 500 })
        pass()
        compare(store.state, "failed")
        compare(store.failure, "Internal server error")
        compare(store.count, 0)
        compare(kinds(), ["status"])
        store.checkAgain()
        compare(kinds(), ["status", "status"])          // the catalogue still waits for a read that worked
        compare(store.readKind, "check")
        verify(store.checking)
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(store.state, "shown")
        compare(store.failure, "")
        compare(kinds(), ["status", "status", "catalog"])
    }

    function test_a_failed_catalogue_is_asked_again_after_the_next_good_read() {
        open()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(count("catalog"), 1)
        apiClient.requestFails(["catalog"], "Server error.")
        pass()
        compare(row(ids().debrid).line, "")
        // The clock's reads ask again only 30 seconds after the ask that failed.
        timer("addonsClock").triggered()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(count("catalog"), 1)
        clock += 29000
        timer("addonsClock").triggered()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(count("catalog"), 1)
        clock += 2000
        timer("addonsClock").triggered()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(count("catalog"), 2)
        apiClient.catalogArrives(apiClient.sampleCatalog())
        pass()
        verify(row(ids().debrid).line !== "")
        // Once taken, a good read asks nothing more.
        timer("addonsClock").triggered()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(count("catalog"), 2)
    }

    function test_a_catalogue_given_up_on_is_asked_again_by_the_next_read_in_sight() {
        open()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(count("catalog"), 1)
        timer("addonsCatalogWatch").triggered()
        compare(store.catalogTicket, 0)
        // Coming back into sight asks at once, with no wait.
        store.active = false
        store.active = true
        compare(store.readKind, "sight")
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(count("catalog"), 2)
        // A failure, then "Check again", asks at once too.
        apiClient.requestFails(["catalog"], "Server error.")
        pass()
        timer("addonsClock").triggered()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(count("catalog"), 2)
        store.active = false
        store.active = true
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(count("catalog"), 3)
    }

    function test_check_again_while_a_read_is_out_shows_busy_on_that_read() {
        shown()
        timer("addonsClock").triggered()
        var n = count("status")
        verify(!store.checking)
        store.checkAgain()
        verify(store.checking)
        compare(count("status"), n)
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        verify(!store.checking)
    }

    function test_the_clock_starts_again_when_a_read_ends() {
        shown()
        var clockTimer = timer("addonsClock")
        store.clockInterval = 600
        clockTimer.restart()
        wait(400)
        var n = count("status")
        store.checkAgain()
        compare(count("status"), n + 1)
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        // 750 ms since the clock began, 350 since the read ended: no clock read yet.
        wait(350)
        compare(count("status"), n + 1)
        tryVerify(function() { return count("status") === n + 2 }, 2000, "the clock reads once its time has passed")
        compare(store.readKind, "clock")
    }

    function test_not_owner_refusal_empties_and_never_asks_again() {
        shown()
        var clockTimer = timer("addonsClock")
        clockTimer.triggered()
        apiClient.refuseNotOwner("status")
        pass()
        compare(store.state, "notOwner")
        compare(store.count, 0)
        compare(store.cards.count, 0)
        verify(!clockTimer.running)
        var before = apiClient.requests.length
        clockTimer.triggered()
        store.checkAgain()
        store.active = false
        store.active = true
        wait(0)
        compare(apiClient.requests.length, before)
    }

    function test_owner_not_told_refusal_and_check_again_asks_once() {
        open()
        apiClient.refuseOwnerNotTold("status")
        pass()
        compare(store.state, "ownerNotTold")
        compare(kinds(), ["status"])
        var clockTimer = timer("addonsClock")
        verify(!clockTimer.running)
        clockTimer.triggered()
        store.active = false
        store.active = true
        compare(kinds(), ["status"])
        store.checkAgain()
        store.checkAgain()
        compare(kinds(), ["status", "status"])
        verify(store.checking)
        apiClient.statusFails("Internal server error", null, { status: 500 })
        pass()
        compare(store.state, "ownerNotTold")
        verify(!store.checking)
        compare(store.checkWords, "Could not check. Something went wrong on the server.")
        store.checkAgain()
        compare(store.checkWords, "")
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(store.state, "shown")
        compare(store.count, 6)
        compare(kinds(), ["status", "status", "status", "catalog"])
    }

    function test_home_role_guess_only_before_the_first_answer() {
        apiClient.homeRole = "viewer"
        open()
        compare(store.state, "loading")
        compare(store.guess, "notOwner")
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(store.state, "shown")
        compare(store.count, 6)
        apiClient.homeRole = "owner"
        compare(store.guess, "")
    }

    function test_refusal_for_the_clock_read_while_a_press_is_out() {
        shown()
        verify(store.press(ids().debrid))
        timer("addonsClock").triggered()
        apiClient.refuseNotOwner("status")
        pass()
        compare(store.state, "notOwner")
        apiClient.instanceFails("Internal server error", null, { status: 500 })
        pass()
        compare(store.state, "notOwner")
        compare(store.count, 0)
        compare(Object.keys(store.presses).length, 0)
    }

    // ---- the cards ----

    function test_a_set_is_one_card_and_an_orphan_part_is_its_own() {
        shown()
        compare(names(), ["Arr Stack", "Debrid", "Local Channels", "Torrent downloader", "Torrentio", "Usenet downloader"])
        compare(row(ids().arrStack).isSet, true)
        verify(row(ids().prowlarr) === null)
        verify(row(ids().setupPart) === null)
        timer("addonsClock").triggered()
        apiClient.statusArrives(statusWithout(ids().arrStack))
        pass()
        verify(row(ids().prowlarr) !== null)
        verify(row(ids().radarr) !== null)
        verify(row(ids().setupPart) !== null)
        compare(store.count, 9)
    }

    function test_cards_are_ordered_by_name_case_ignored_never_by_status() {
        open()
        apiClient.statusArrives({ needsAttentionCount: 1, items: [
            item("x.one", "beta", ({})),
            item("x.two", "Alpha", { severity: "attention", statusCode: "missing_instance", primaryActionLabel: "Start" }),
            item("x.four", "alpha", ({})),
            item("x.three", "Gamma", { severity: "progress", statusCode: "runtime_starting" })
        ] })
        pass()
        compare(keys(), ["x.four", "x.two", "x.one", "x.three"])
    }

    function test_a_status_answer_rebuilds_no_card() {
        shown()
        var view = createTemporaryObject(viewMaker, host, { model: store.cards })
        compare(view.count, 6)
        var before = []
        for (var i = 0; i < view.count; ++i) {
            before.push(view.itemAt(i))
        }
        insertedSpy.target = store.cards
        removedSpy.target = store.cards
        insertedSpy.clear()
        removedSpy.clear()
        var answer = statusWith(ids().debrid, { severity: "progress", statusCode: "provider_not_ready",
                                               description: "Elixir is starting the Live provider and checking its connection." })
        for (var k = 0; k < answer.items.length; ++k) {
            if (answer.items[k].extensionId === ids().qbittorrent) {
                answer.items[k].severity = "attention"
                answer.items[k].statusCode = "connection_issue"
                answer.items[k].description = "This extension is not responding normally right now."
            }
        }
        answer.dockerRuntime = { state: "recovering", description: "Coming back" }
        timer("addonsClock").triggered()
        apiClient.statusArrives(answer)
        pass()
        compare(view.count, 6)
        for (var j = 0; j < view.count; ++j) {
            verify(view.itemAt(j) === before[j], "card " + j + " was rebuilt")
        }
        compare(cardsGone, 0)
        compare(insertedSpy.count, 0)
        compare(removedSpy.count, 0)
        compare(row(ids().debrid).statusWords, "Starting")
        compare(row(ids().qbittorrent).statusWords, "Not working")
        compare(row(ids().qbittorrent).sentence, "It is not responding normally.")
        verify(store.engineWords.shown)
    }

    function test_an_answer_changes_rows_in_place() {
        shown()
        var keysBefore = keys()
        changedSpy.target = store.cards
        changedSpy.clear()
        // The same answer again changes no field.
        timer("addonsClock").triggered()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(changedSpy.count, 0)
        timer("addonsClock").triggered()
        apiClient.statusArrives(statusWith(ids().nzbget, { severity: "ready", statusCode: "ready", label: "Ready",
                                                           description: "1 instance configured and working normally." }))
        pass()
        compare(changedSpy.count, 1)
        compare(keys(), keysBefore)
        compare(row(ids().nzbget).statusWords, "Ready")
    }

    function test_a_store_add_on_that_is_off_offers_only_remove() {
        shown(statusWith(ids().torrentio, { enabled: false, severity: "disabled", statusCode: "disabled", label: "Disabled",
                                            description: "This extension is installed but turned off.",
                                            primaryAction: "enable", primaryActionLabel: "Enable" }))
        var off = row(ids().torrentio)
        compare(off.statusWords, "Off")
        compare(off.sentence, "Turned off. It cannot be turned on from here yet.")
        compare(off.action, "")
        compare(off.canTurnOn, false)
        compare(off.canTurnOff, false)
        compare(off.canRemove, true)
        verify(!store.turnOn(ids().torrentio))
        compare(count("enable"), 0)
    }

    // ---- a press ----

    function test_start_is_busy_then_done() {
        shown()
        compare(row(ids().debrid).action, "start")
        compare(row(ids().debrid).actionWords, "Start")
        verify(store.press(ids().debrid))
        compare(count("createInstance"), 1)
        compare(apiClient.lastRequest("createInstance").path, "/api/v1/extensions/elixir.modules.debrid/instances")
        compare(row(ids().debrid).actionBusy, true)
        verify(!store.press(ids().debrid))              // one press per card at a time
        compare(count("createInstance"), 1)
        apiClient.instanceCreated()
        answerFollowUps(statusWith(ids().debrid, { severity: "progress", statusCode: "instance_creation_pending",
                                                   description: "Elixir is creating the default extension instance automatically." }))
        pass()
        var started = row(ids().debrid)
        compare(started.actionBusy, false)
        compare(started.actionDone, true)
        compare(started.statusWords, "Installing")
        compare(started.actionWords, "Start")           // the word it had stays, greyed
        compare(started.action, "")
        compare(started.actionEnabled, false)
        compare(started.error, "")
        var done = timer("addonsDoneClock")
        compare(done.interval, 1200)
        done.triggered()
        compare(row(ids().debrid).actionDone, false)
    }

    function test_start_failure_says_the_reason_on_that_card_alone() {
        shown()
        verify(store.press(ids().debrid))
        apiClient.instanceFails("instance already exists", null, { status: 409, code: "conflict" })
        pass()
        compare(row(ids().debrid).error, "Could not start it. It was started already.")
        compare(row(ids().debrid).actionBusy, false)
        compare(errors(), [ids().debrid])
        // The next answer with the same code keeps the line; a new code takes it away.
        timer("addonsClock").triggered()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(errors(), [ids().debrid])
        timer("addonsClock").triggered()
        apiClient.statusArrives(statusWith(ids().debrid, { severity: "progress", statusCode: "instance_creation_pending" }))
        pass()
        compare(errors(), [])
    }

    function test_two_presses_each_end_on_their_own_card() {
        open()
        apiClient.statusArrives({ needsAttentionCount: 0, items: [
            item("x.one", "One", { enabled: false, severity: "disabled", statusCode: "disabled",
                                 primaryAction: "enable", primaryActionLabel: "Enable" }),
            item("x.two", "Two", ({}))] })
        pass()
        verify(store.press("x.one"))                    // the card's own "Turn on"
        verify(store.turnOff("x.two"))
        // The later press fails first; its line goes on its own card, and the other stays busy.
        apiClient.disableFails("Internal server error", null, { status: 500 })
        pass()
        compare(row("x.two").error, "Could not turn it off. Something went wrong on the server.")
        compare(row("x.two").actionBusy, false)
        compare(row("x.one").actionBusy, true)
        compare(row("x.one").error, "")
        apiClient.enableAnswers()
        answerFollowUps({ needsAttentionCount: 0, items: [item("x.one", "One", ({})), item("x.two", "Two", ({}))] })
        pass()
        compare(row("x.one").actionBusy, false)
        compare(row("x.one").actionDone, true)
        compare(row("x.one").error, "")
        compare(row("x.two").actionDone, false)
        compare(row("x.two").error, "Could not turn it off. Something went wrong on the server.")
    }

    function test_turning_off_from_more_shows_busy_and_no_tick() {
        shown()
        compare(row(ids().qbittorrent).statusWords, "Ready")
        verify(store.turnOff(ids().qbittorrent))
        var out = row(ids().qbittorrent)
        compare(out.statusWords, "Turning off")
        compare(out.statusTone, "busy")
        compare(out.group, "ready")                     // the summary does not jump
        compare(out.canTurnOff, false)
        compare(out.actionDone, false)
        apiClient.disableAnswers()
        var off = statusWith(ids().qbittorrent, { enabled: false, severity: "disabled", statusCode: "disabled", label: "Disabled",
                                                 description: "This extension is installed but turned off.",
                                                 primaryAction: "enable", primaryActionLabel: "Enable" })
        answerFollowUps(off)
        pass()
        compare(row(ids().qbittorrent).statusWords, "Off")
        compare(row(ids().qbittorrent).actionWords, "Turn on")
        compare(row(ids().qbittorrent).actionDone, false)
        // Turned on again from More: "Turning on", then no tick either.
        verify(store.turnOn(ids().qbittorrent))
        compare(row(ids().qbittorrent).statusWords, "Turning on")
        compare(row(ids().qbittorrent).statusTone, "busy")
        compare(row(ids().qbittorrent).actionBusy, false)
        apiClient.enableAnswers()
        answerFollowUps(apiClient.sampleStatus())
        pass()
        compare(row(ids().qbittorrent).statusWords, "Ready")
        compare(row(ids().qbittorrent).actionDone, false)
    }

    function test_the_cards_own_turn_on_is_busy_then_ticked() {
        shown(statusWith(ids().qbittorrent, { enabled: false, severity: "disabled", statusCode: "disabled", label: "Disabled",
                                             description: "This extension is installed but turned off.",
                                             primaryAction: "enable", primaryActionLabel: "Enable" }))
        compare(row(ids().qbittorrent).action, "turnOn")
        verify(store.press(ids().qbittorrent))
        compare(row(ids().qbittorrent).actionBusy, true)
        compare(row(ids().qbittorrent).statusWords, "Off")
        apiClient.enableAnswers()
        answerFollowUps(statusWith(ids().qbittorrent, { enabled: false, severity: "disabled", statusCode: "disabled", label: "Disabled",
                                                       description: "This extension is installed but turned off.",
                                                       primaryAction: "enable", primaryActionLabel: "Enable" }))
        pass()
        compare(row(ids().qbittorrent).actionBusy, false)
        compare(row(ids().qbittorrent).actionDone, true)
    }

    function test_pressing_the_action_again_clears_its_line() {
        shown()
        verify(store.press(ids().debrid))
        apiClient.instanceFails("Internal server error", null, { status: 500 })
        pass()
        verify(row(ids().debrid).error !== "")
        verify(store.press(ids().debrid))
        compare(row(ids().debrid).error, "")
    }

    function test_follow_up_failure_still_counts_as_done_and_marks_out_of_date() {
        shown()
        verify(store.press(ids().debrid))
        apiClient.instanceCreated()
        apiClient.instancesFail("Connection refused", null, { status: 0 })
        answerFollowUps(apiClient.sampleStatus())
        pass()
        compare(row(ids().debrid).actionDone, true)
        compare(row(ids().debrid).error, "")
        compare(store.state, "stale")
        compare(store.staleWords, "May be out of date. Could not reach your server.")
    }

    function test_a_press_cut_off_by_sign_out_says_nothing() {
        shown()
        verify(store.press(ids().debrid))
        apiClient.signOut()
        pass()
        compare(store.state, "signedOut")
        compare(store.count, 0)
        compare(Object.keys(store.presses).length, 0)
    }

    function test_a_press_cut_off_by_a_change_of_profile_says_nothing() {
        shown()
        verify(store.press(ids().debrid))
        apiClient.selectProfile("kid", "")
        pass()
        apiClient.profileSelectAnswers("token-2", "owner")
        pass()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(store.state, "shown")
        compare(errors(), [])
        compare(row(ids().debrid).actionBusy, false)
    }

    function test_a_press_gives_up_at_its_limit() {
        shown()
        verify(store.press(ids().debrid))
        var watch = timer("addonsPressWatch")
        verify(watch.running)
        clock += 119000
        watch.triggered()
        compare(row(ids().debrid).actionBusy, true)
        clock += 2000
        watch.triggered()
        compare(row(ids().debrid).actionBusy, false)
        compare(row(ids().debrid).error, "No answer came. Check whether it happened before you try again.")
        verify(!watch.running)
        // A late end is not this press's any more.
        apiClient.instanceFails("Internal server error", null, { status: 500 })
        pass()
        compare(row(ids().debrid).error, "No answer came. Check whether it happened before you try again.")
    }

    function test_turn_on_and_off_follow_the_server_rules() {
        open()
        apiClient.statusArrives({ needsAttentionCount: 0, items: [
            item("elx:pub/on", "Store on", ({})),
            item("x.untrusted-on", "Untrusted on", { trustLevel: "untrusted" }),
            item("x.untrusted-off", "Untrusted off", { trustLevel: "untrusted", enabled: false, severity: "disabled",
                                                     statusCode: "disabled", primaryAction: "enable", primaryActionLabel: "Enable" }),
            item("x.plain-off", "Plain off", { enabled: false, severity: "disabled", statusCode: "disabled",
                                             primaryAction: "enable", primaryActionLabel: "Enable" }),
            item("x.plain-on", "Plain on", ({})),
            item("elx:pub/set", "A set", { bundleMemberCount: 1 }),
            item("stack.1.part", "A part", { bundleId: "elx:pub/set" })
        ] })
        pass()
        compare(store.count, 6)                         // the part is no card
        compare(row("elx:pub/on").canTurnOff, false)
        compare(row("elx:pub/on").canTurnOn, false)
        compare(row("x.untrusted-on").canTurnOff, true)
        compare(row("x.untrusted-off").canTurnOn, false)
        compare(row("x.untrusted-off").action, "")
        compare(row("x.plain-off").canTurnOn, true)
        compare(row("x.plain-off").action, "turnOn")
        compare(row("x.plain-on").canTurnOn, false)
        verify(!store.turnOff("elx:pub/on"))
        verify(!store.turnOn("x.untrusted-off"))
        verify(!store.turnOn("stack.1.part"))
        compare(count("disable") + count("enable"), 0)
        verify(store.turnOff("x.untrusted-on"))         // at once, no question
        compare(apiClient.lastRequest("disable").path, "/api/v1/extensions/x.untrusted-on/disable")
        verify(store.turnOn("x.plain-off"))
        compare(apiClient.lastRequest("enable").path, "/api/v1/extensions/x.plain-off/enable")
        verify(store.press("x.plain-on") === false)
    }

    function test_turn_on_refused_for_a_missing_key_says_so() {
        open()
        apiClient.statusArrives({ needsAttentionCount: 0, items: [
            item("x.plain-off", "Plain off", { enabled: false, severity: "disabled", statusCode: "disabled",
                                             primaryAction: "enable", primaryActionLabel: "Enable" })] })
        pass()
        verify(store.press("x.plain-off"))
        compare(count("enable"), 1)
        apiClient.enableFails("missing required secrets: instance:abc:api_key", null, { status: 400, code: "bad_request" })
        pass()
        compare(row("x.plain-off").error, "Could not turn it on. It needs a key first. Open it to add one.")
    }

    // ---- removing ----

    function test_remove_uses_the_store_route_for_store_add_ons() {
        open()
        apiClient.statusArrives({ needsAttentionCount: 0, items: apiClient.sampleStatus().items.concat([item("x.plain", "Plain", ({}))]) })
        pass()
        verify(!store.remove(ids().debrid))             // a built-in
        compare(count("uninstall") + count("storeUninstall"), 0)
        verify(store.remove(ids().torrentio))
        compare(count("storeUninstall"), 1)
        compare(apiClient.lastRequest("storeUninstall").body.extension_id, ids().torrentio)
        verify(store.remove("x.plain"))
        compare(count("uninstall"), 1)
        compare(apiClient.lastRequest("uninstall").path, "/api/v1/extensions/x.plain/uninstall")
    }

    function test_removing_word_follows_the_cpp_marks() {
        shown()
        verify(store.remove(ids().torrentio))
        var removing = row(ids().torrentio)
        compare(removing.removing, true)
        compare(removing.statusWords, "Removing")
        compare(removing.statusTone, "busy")
        compare(removing.canRemove, false)
        compare(removing.canOpen, false)
        compare(removing.action, "")
        compare(store.counts.removing, 1)
        verify(!store.remove(ids().torrentio))
        compare(count("storeUninstall"), 1)
    }

    function test_a_removal_that_worked_keeps_the_card_away_when_its_follow_up_failed() {
        shown()
        verify(store.remove(ids().torrentio))
        apiClient.storeUninstallAnswers()
        apiClient.catalogArrives(apiClient.sampleCatalog())
        apiClient.instancesArrive(apiClient.sampleInstances())
        apiClient.statusFails("Connection refused", null, { status: 0 })
        pass()
        verify(row(ids().torrentio) === null)
        compare(store.count, 5)
        compare(store.state, "stale")
        compare(errors(), [])
        // The next answer is the server's word on it.
        timer("addonsClock").triggered()
        apiClient.statusArrives(statusWithout(ids().torrentio))
        pass()
        verify(row(ids().torrentio) === null)
        compare(store.state, "shown")
    }

    function test_a_removal_that_worked_hides_the_card_at_the_clients_word() {
        shown()
        verify(store.remove(ids().torrentio))
        apiClient.storeUninstallAnswers()
        wait(0)
        // The follow-up reads are still out; the client has said the add-on is gone.
        verify(apiClient.isOut(apiClient.lastRequest("status").id))
        verify(apiClient.isOut(apiClient.lastRequest("catalog").id))
        verify(row(ids().torrentio) === null)
        compare(store.count, 5)
        answerFollowUps(statusWithout(ids().torrentio))
        pass()
        verify(row(ids().torrentio) === null)
        compare(store.count, 5)
    }

    function test_a_removal_made_elsewhere_hides_the_card_too() {
        shown()
        // Removed from another page while this one is in the stack: the client's word is enough.
        apiClient.uninstallMarketplaceExtension(ids().torrentio)
        compare(row(ids().torrentio).statusWords, "Removing")
        apiClient.storeUninstallAnswers()
        verify(row(ids().torrentio) === null)
    }

    function test_a_failed_removal_stays_removing_until_its_end_then_says_why() {
        shown()
        verify(store.remove(ids().torrentio))
        apiClient.storeUninstallFails("The extension cannot be uninstalled right now: busy. Nothing was removed; try again shortly.",
                                      null, { status: 409, code: "marketplace_uninstall_busy" })
        // The client has dropped its mark and reads the status, under the press's ticket.
        compare(apiClient.raw.extensionUninstallingIds.length, 0)
        compare(row(ids().torrentio).statusWords, "Removing")
        compare(row(ids().torrentio).error, "")
        apiClient.statusArrives(apiClient.sampleStatus())
        compare(row(ids().torrentio).statusWords, "Removing")
        compare(row(ids().torrentio).error, "")
        compare(row(ids().torrentio).canOpen, false)
        pass()
        compare(row(ids().torrentio).statusWords, "Ready")
        compare(row(ids().torrentio).error, "Could not remove it. It is busy. Nothing was removed; try again in a moment.")
    }

    function test_a_status_answer_that_still_lists_a_removed_add_on_does_not_bring_it_back() {
        shown()
        verify(store.remove(ids().torrentio))
        apiClient.storeUninstallAnswers()
        // The follow-ups answer what the client already held: an old list, still with it.
        answerFollowUps(apiClient.sampleStatus())
        pass()
        verify(row(ids().torrentio) === null)
        // Two of the store's own reads still list it: still hidden.
        timer("addonsClock").triggered()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        verify(row(ids().torrentio) === null)
        timer("addonsClock").triggered()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        verify(row(ids().torrentio) === null)
        compare(store.count, 5)
        // The third: it is there again (installed again), and shown.
        timer("addonsClock").triggered()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        verify(row(ids().torrentio) !== null)
        compare(row(ids().torrentio).statusWords, "Ready")
        compare(store.count, 6)
    }

    function test_a_status_answer_without_a_removed_add_on_forgets_it() {
        shown()
        verify(store.remove(ids().torrentio))
        apiClient.storeUninstallAnswers()
        answerFollowUps(statusWithout(ids().torrentio))
        pass()
        timer("addonsClock").triggered()
        apiClient.statusArrives(statusWithout(ids().torrentio))
        pass()
        // Installed again at once: the next answer that lists it shows it.
        timer("addonsClock").triggered()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        verify(row(ids().torrentio) !== null)
    }

    function test_a_removal_that_failed_brings_the_card_back_with_its_reason() {
        shown()
        verify(store.remove(ids().torrentio))
        apiClient.storeUninstallFails("The extension cannot be uninstalled right now: busy. Nothing was removed; try again shortly.",
                                      null, { status: 409, code: "marketplace_uninstall_busy" })
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        var back = row(ids().torrentio)
        verify(back !== null)
        compare(back.removing, false)
        compare(back.statusWords, "Ready")
        compare(back.error, "Could not remove it. It is busy. Nothing was removed; try again in a moment.")
    }

    function test_a_store_removal_that_ran_out_of_time_says_so_plainly() {
        shown()
        verify(store.remove(ids().torrentio))
        apiClient.storeUninstallTimedOut()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        var line = row(ids().torrentio).error
        compare(line, "No answer came in time. It may still be removing it; the list will show.")
        verify(line.indexOf("“") < 0)
        verify(line.indexOf("The server said") < 0)
    }

    function test_a_card_removed_while_its_button_is_busy() {
        shown()
        verify(store.press(ids().debrid))
        timer("addonsClock").triggered()
        apiClient.statusArrives(statusWithout(ids().debrid))
        pass()
        verify(row(ids().debrid) === null)
        apiClient.instanceFails("Internal server error", null, { status: 500 })
        pass()
        verify(row(ids().debrid) === null)
        compare(errors(), [])
        compare(Object.keys(store.presses).length, 0)
    }

    function test_a_press_refusal_reads_once() {
        shown()
        var before = count("status")
        verify(store.press(ids().debrid))
        apiClient.refuseNotOwner("createInstance")
        pass()
        compare(row(ids().debrid).error, "Could not start it. Only the person who runs this server can do that.")
        compare(count("status"), before + 1)
        compare(store.readKind, "afterRefusal")
        apiClient.refuseNotOwner("status")
        pass()
        compare(store.state, "notOwner")
        compare(count("status"), before + 1)
    }
    // The store's own removal answers the two refusals in its own words: the card says them
    // plainly and the store reads once, as for any other refusal.
    function test_a_store_removal_refused_in_its_own_words_says_so_and_reads_once_data() {
        return [
            { tag: "not the owner", refuse: "refuseNotOwner", state: "notOwner",
              words: "Could not remove it. Only the person who runs this server can do that." },
            { tag: "the server not set up", refuse: "refuseOwnerNotTold", state: "ownerNotTold",
              words: "Could not remove it. This server needs setting up on its own computer before this can be changed. Ask the person who runs it." }
        ]
    }
    function test_a_store_removal_refused_in_its_own_words_says_so_and_reads_once(data) {
        shown()
        verify(store.remove(ids().torrentio))
        apiClient[data.refuse]("storeUninstall")
        // The client reads the status under the press's ticket.
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(row(ids().torrentio).error, data.words)
        compare(store.readKind, "afterRefusal")
        var before = count("status")
        apiClient[data.refuse]("status")
        pass()
        compare(store.state, data.state)
        compare(count("status"), before)
    }

    // ---- the summary ----

    function test_summary_forms() {
        shown()
        compare(store.headline, "6 add-ons · 1 needs you")
        compare(store.detail, "4 ready  ·  1 not set up")
        compare(store.onlyBuiltIns, false)
        compare(store.counts.ready, 4)
        compare(store.counts.needs, 1)
        compare(store.counts.notSet, 1)

        timer("addonsClock").triggered()
        apiClient.statusArrives(apiClient.sampleDegradedStatus())
        pass()
        compare(store.headline, "6 add-ons · 5 paused")
        compare(store.detail, "1 needs you")
        verify(store.engineWords.shown)
        compare(store.engineWords.tone, "orange")

        // Paused while the engine is well goes to the line under it.
        var calm = apiClient.sampleDegradedStatus()
        delete calm.dockerRuntime
        timer("addonsClock").triggered()
        apiClient.statusArrives(calm)
        pass()
        compare(store.headline, "6 add-ons · 1 needs you")
        compare(store.detail, "5 paused")
        compare(store.engineWords.shown, false)

        // Only what comes with Elixir.
        var builtIns = { needsAttentionCount: 1, items: apiClient.sampleStatus().items.filter(function(one) {
            return one.extensionId === ids().debrid || one.extensionId === ids().qbittorrent || one.extensionId === ids().nzbget
        }) }
        timer("addonsClock").triggered()
        apiClient.statusArrives(builtIns)
        pass()
        compare(store.onlyBuiltIns, true)
        compare(store.headline, "3 add-ons · 1 needs you")
        compare(store.detail, "These come with Elixir.  1 ready  ·  1 not set up")

        // Nothing at all, from the store's own read.
        timer("addonsClock").triggered()
        apiClient.statusArrives({ needsAttentionCount: 0, items: [] })
        pass()
        compare(store.state, "shown")
        compare(store.count, 0)
        compare(store.headline, "No add-ons yet.")
        compare(store.onlyBuiltIns, false)
    }

    // ---- the add-on engine ----

    function degradedAndReset(resetAnswer) {
        shown(apiClient.sampleDegradedStatus())
        verify(store.resetEngine())
        compare(store.follow.state, "resetting")
        compare(count("reset"), 1)
        verify(!store.resetEngine())
        compare(count("reset"), 1)
        apiClient.resetAnswers(resetAnswer)
        engineFollowUps(apiClient.sampleDegradedStatus())
        pass()
    }

    function test_engine_reset_is_followed_every_two_seconds_even_when_answers_do_not_differ() {
        degradedAndReset({ status: "recovering", message: "Docker is coming back." })
        compare(store.follow.state, "following")
        compare(store.follow.serverSaid, "Docker is coming back.")
        compare(store.engineWords.note, "Elixir is checking it again.")
        var follow = timer("addonsEngineFollow")
        compare(follow.interval, 2000)
        verify(follow.running)
        var before = count("status")
        follow.triggered()
        compare(count("status"), before + 1)
        compare(store.readKind, "follow")
        apiClient.statusArrives(apiClient.sampleDegradedStatus())   // the same answer: the client says nothing
        pass()
        compare(store.follow.state, "following")
        follow.triggered()
        compare(count("status"), before + 2)
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(store.follow.state, "back")
        verify(!follow.running)
        compare(store.engineWords.shown, false)
        compare(store.engineSheet.result, "The add-on engine is working again.")
    }

    function test_engine_follow_gives_up_after_ninety_seconds_with_what_the_server_said() {
        degradedAndReset({ status: "recovering", message: "Docker is coming back." })
        var follow = timer("addonsEngineFollow")
        clock += 91000
        follow.triggered()
        compare(store.follow.state, "gaveUp")
        compare(store.follow.serverSaid, apiClient.sampleDegradedStatus().dockerRuntime.description)
        verify(!follow.running)
        verify(store.engineSheet.result.indexOf("The add-on engine is not back yet.") === 0)
        verify(timer("addonsClock").running)
    }

    function test_engine_follow_is_not_asked_out_of_sight() {
        degradedAndReset({ status: "recovering", message: "" })
        var follow = timer("addonsEngineFollow")
        store.active = false
        verify(!follow.running)
        var before = apiClient.requests.length
        follow.triggered()
        compare(apiClient.requests.length, before)
    }

    function test_engine_reset_reboot_recommended_ends_at_once() {
        degradedAndReset({ status: "reboot_recommended", message: "Restart the host." })
        compare(store.follow.state, "reboot")
        verify(!timer("addonsEngineFollow").running)
        compare(store.engineSheet.result, "Restart the server's computer, then open Elixir again.")
    }

    function test_engine_reset_failure_says_why() {
        shown(apiClient.sampleDegradedStatus())
        verify(store.resetEngine())
        apiClient.resetFails("Internal server error", null, { status: 500 })
        pass()
        compare(store.follow.state, "failed")
        compare(store.follow.words, "Could not reset the add-on engine. Something went wrong on the server.")
        compare(store.engineSheet.resultBad, true)
    }

    function test_engine_follow_ends_when_the_engine_says_healthy() {
        degradedAndReset({ status: "recovering", message: "" })
        timer("addonsEngineFollow").triggered()
        var healthy = apiClient.sampleStatus()
        healthy.dockerRuntime = { state: "healthy", severity: "attention", label: "Docker host warning",
                                  description: "", hostWarning: "Disk is nearly full." }
        apiClient.statusArrives(healthy)
        pass()
        compare(store.follow.state, "back")
        compare(store.engineWords.shown, true)
        compare(store.engineWords.tone, "calm")
    }

    function test_engine_reset_unanswered_gives_up_at_its_own_limit() {
        shown(apiClient.sampleDegradedStatus())
        verify(store.resetEngine())
        var watch = timer("addonsResetWatch")
        compare(watch.interval, 180000)
        watch.triggered()
        compare(store.follow.state, "failed")
        compare(store.follow.words, "Could not reset the add-on engine. No answer came. Check whether it happened before you try again.")
        compare(store.resetTicket, 0)
        apiClient.resetAnswers({ status: "recovered", message: "Back." })
        engineFollowUps(apiClient.sampleDegradedStatus())
        pass()
        compare(store.follow.state, "failed")
        verify(timer("addonsClock").running)
    }

    // ---- signed out, emptied, another person ----

    function test_sign_out_stops_everything() {
        shown(apiClient.sampleDegradedStatus())
        verify(store.press(ids().debrid))
        verify(store.resetEngine())
        timer("addonsClock").triggered()
        apiClient.signOut()
        pass()
        compare(store.state, "signedOut")
        compare(store.count, 0)
        compare(store.readTicket, 0)
        compare(store.resetTicket, 0)
        compare(store.headline, "")
        compare(store.follow.state === undefined || store.follow.state === "", true)
        verify(!timer("addonsClock").running)
        verify(!timer("addonsPressWatch").running)
        var before = apiClient.requests.length
        timer("addonsClock").triggered()
        store.checkAgain()
        store.active = false
        store.active = true
        wait(0)
        compare(apiClient.requests.length, before)
    }

    function test_a_sign_in_that_comes_back_starts_the_store_anew() {
        shown()
        apiClient.forgetSignIn()
        pass()
        compare(store.state, "signedOut")
        var before = count("status")
        // The sign-in comes back while the page is still there (the frame keeps its pages).
        apiClient.authToken = "token-2"
        compare(store.state, "loading")
        compare(count("status"), before + 1)
        compare(store.readKind, "first")
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(store.state, "shown")
        compare(store.count, 6)
        compare(count("catalog"), 2)                    // the list of add-ons is asked for again
        verify(timer("addonsClock").running)
    }

    function test_a_sign_in_that_comes_back_out_of_sight_reads_when_in_sight() {
        shown()
        store.active = false
        apiClient.forgetSignIn()
        pass()
        compare(store.state, "signedOut")
        var before = count("status")
        apiClient.authToken = "token-2"
        compare(store.state, "loading")
        compare(count("status"), before)                // nothing asked out of sight
        store.active = true
        compare(count("status"), before + 1)
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(store.state, "shown")
    }

    function test_a_late_older_status_answer_does_not_replace_a_newer() {
        shown()
        timer("addonsClock").triggered()
        var older = apiClient.lastRequest("status")
        timer("addonsReadWatch").triggered()
        timer("addonsClock").triggered()
        apiClient.statusArrives(statusWith(ids().debrid, { severity: "progress", statusCode: "provider_not_ready" }))
        pass()
        compare(row(ids().debrid).statusWords, "Starting")
        apiClient.statusArrives(apiClient.sampleStatus(), older.id)
        pass()
        compare(row(ids().debrid).statusWords, "Starting")
    }

    function test_never_writes_into_what_the_client_gave() {
        shown()
        var given = JSON.stringify(apiClient.raw.extensionsStatusItems)
        var catalogue = JSON.stringify(apiClient.raw.extensionsInstalled)
        var held = store.cards.get(store.cards.indexOfKey(ids().debrid))
        verify(store.press(ids().debrid))
        timer("addonsClock").triggered()
        apiClient.statusArrives(statusWith(ids().debrid, { severity: "progress", statusCode: "provider_not_ready" }))
        pass()
        compare(held.statusWords, "Needs you")          // a row kept from before reads its own copy
        compare(row(ids().debrid).statusWords, "Starting")
        verify(JSON.stringify(apiClient.raw.extensionsStatusItems) !== given)   // the client moved on by itself
        compare(JSON.stringify(apiClient.raw.extensionsInstalled), catalogue)
        // The kept engine block is a copy, not a window onto the client.
        timer("addonsClock").triggered()
        apiClient.statusArrives(apiClient.sampleDegradedStatus())
        pass()
        var engine = store.engine
        timer("addonsClock").triggered()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(engine.state, "degraded")
        compare(Object.keys(store.engine).length, 0)
    }

    function test_slots_emptied_before_sign_out_draw_no_empty_page() {
        shown()
        apiClient.beginLogout()
        compare(store.state, "loading")
        compare(store.count, 0)
        compare(store.headline, "")
        compare(store.detail, "")
        pass()
        timer("addonsClock").triggered()
        compare(apiClient.refused.length, 1)
        compare(apiClient.refused[0].reason, "Sign-out is in progress.")
        pass()
        compare(store.state, "loading")
        compare(store.headline, "")
        apiClient.logoutAnswered()
        pass()
        compare(store.state, "signedOut")
    }

    function test_an_emptied_list_is_not_taken() {
        shown()
        apiClient.emptyAddOnSlots("Server changed.")
        compare(store.state, "loading")
        compare(store.count, 0)
        compare(store.headline, "")
        compare(store.staleWords, "")
        compare(Object.keys(store.engine).length, 0)
        pass()
        timer("addonsClock").triggered()
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(store.state, "shown")
        compare(store.count, 6)
        compare(kinds().filter(function(one) { return one === "catalog" }).length, 2)   // asked again
    }

    function test_profile_change_empties_without_no_add_ons_yet() {
        shown()
        timer("addonsClock").triggered()
        var before = count("status")
        apiClient.selectProfile("kid", "")
        compare(store.state, "loading")
        compare(store.headline, "")
        compare(store.count, 0)
        pass()
        // The cancelled read's end asks again, and the client turns it away while the profile is chosen.
        compare(apiClient.refused.filter(function(one) { return one.kind === "status" }).length, 1)
        compare(apiClient.refused[apiClient.refused.length - 1].reason, "Profile selection is in progress.")
        compare(store.state, "loading")
        apiClient.profileSelectAnswers("token-2", "owner")
        pass()
        compare(count("status"), before + 1)            // the store starts anew
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(store.state, "shown")
        compare(store.count, 6)
        compare(apiClient.lastRequest("catalog").id > apiClient.lastRequest("status").id, true)
    }

    function test_a_change_of_profile_from_a_refused_one_starts_anew() {
        apiClient.homeRole = "viewer"
        open()
        apiClient.refuseNotOwner("status")
        pass()
        compare(store.state, "notOwner")
        apiClient.selectProfile("owner-profile", "")
        pass()
        compare(store.state, "notOwner")                // the emptying alone changes nothing here
        apiClient.profileSelectAnswers("token-2", "owner")
        pass()
        compare(store.state, "loading")
        compare(store.guess, "")
        compare(count("status"), 2)
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(store.state, "shown")
        compare(store.count, 6)
        verify(timer("addonsClock").running)
    }
}
