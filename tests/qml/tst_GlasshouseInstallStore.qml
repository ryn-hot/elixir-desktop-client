import QtQuick
import QtQuick.Window
import QtTest
import "../../src/qml/glasshouse/addons" as Addons
import "support" as Support

// The store of the one install at a time, alone, on the stand-in client: the walk from the press
// to the end, the press heard by its own ticket and let go at its limit, a press made during the
// app's own check that waits and then goes (or says why it cannot), set-ups typed again, a check
// that fails over the last good view, the pace of the checks, starting anew, refusals, the
// choosing, a set from a list and a set from the store with their limits, and the end that stays
// until the person has seen it. Every timer is triggered by hand.
TestCase {
    id: testCase
    name: "GlasshouseInstallStore"
    when: windowShown

    // A fresh stand-in for each test; the store finds it by this name, as it finds the app's.
    property var apiClient: null
    property var store: null
    property double clock: Date.parse("2026-11-30T12:00:00Z")

    Component { id: clientMaker; Support.AddonsClient {} }
    Component { id: storeMaker; Addons.InstallStore {} }
    Component { id: wordsMaker; Addons.StoreText {} }
    Component { id: fieldMaker; Addons.KeyField { width: 300 } }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    SignalSpy { id: refusedSpy; signalName: "refused" }
    SignalSpy { id: endedSpy; signalName: "ended" }
    SignalSpy { id: openSpy; signalName: "openAddonAsked" }
    SignalSpy { id: replacedSpy; signalName: "reviewReplaced" }

    property var words: null

    function init() {
        apiClient = createTemporaryObject(clientMaker, testCase)
        clock = Date.parse("2026-11-30T12:00:00Z")
        store = createTemporaryObject(storeMaker, host)
        store.now = function() { return testCase.clock }
        words = createTemporaryObject(wordsMaker, testCase)
        refusedSpy.target = store
        refusedSpy.clear()
        endedSpy.target = store
        endedSpy.clear()
        openSpy.target = store
        openSpy.clear()
        replacedSpy.target = store
        replacedSpy.clear()
    }
    function cleanup() {
        store = null
    }

    // ---- helpers ----

    function ids() { return apiClient.ids }
    // Turns pass: the client's posted ends, then whatever the store left for a turn later.
    function pass() {
        for (var i = 0; i < 6; ++i) {
            apiClient.turn()
            wait(0)
        }
    }
    function count(kind) {
        return apiClient.requests.filter(function(one) { return one.kind === kind }).length
    }
    function kinds() {
        return apiClient.requests.map(function(one) { return one.kind })
    }
    function reads() {
        return count("storeStatus") + count("storeCurrent")
    }
    function timer(name) {
        var found = findChild(store, name)
        verify(found !== null, name)
        return found
    }
    function fire(name) {
        timer(name).triggered()
        pass()
    }
    function view(phase, fields) {
        return apiClient.sampleInstallation(phase, fields)
    }
    function request(extra) {
        var made = { kind: "store", extensionId: ids().subtitleFinder, releaseId: ids().subtitleRelease,
                     name: "Subtitle Finder", publisher: "Harbour Labs", version: "2.3.1",
                     downloadUrl: "", packagePath: "", previewId: "" }
        for (var key in extra) {
            made[key] = extra[key]
        }
        return made
    }
    // A fresh search that lists Subtitle Finder, as the store's page leaves it.
    function searched() {
        apiClient.startMarketplaceSearch("", [])
        apiClient.storeSearchStarted(ids().queryId)
        apiClient.storeSearchArrives(apiClient.sampleStoreSearch(ids().queryId))
        pass()
    }
    function copyTargets(withCopy) {
        var answer = apiClient.sampleStoreTargets()
        if (withCopy) {
            answer.new_instance = { expected_revision: 0, controls: { kind: "new_instance", extension_revision: 1 } }
            answer.instances = [{ instance_id: copyId, name: "Subtitles at home", enabled: true, expected_revision: 1,
                                  controls: { kind: "existing", extension_revision: 1, instance_revision: 1 }, pending: false }]
        }
        return answer
    }
    readonly property string copyId: "a1b2c3d4-e5f6-5a7b-8c9d-0e1f2a3b4c5d"
    readonly property string otherOperation: "5f1e2d3c-4b5a-5968-8776-655443322110"
    // Install pressed with the sheet open, and the targets answered.
    function opened(targets) {
        searched()
        store.sheetOpen = true
        verify(store.begin(request()))
        compare(store.state, "opening")
        verify(apiClient.storeTargetsArrive(targets === undefined ? apiClient.sampleStoreTargets() : targets) !== 0)
        pass()
    }
    // The install started, and the start's own read answered with `phase`.
    function at(phase, fields) {
        opened()
        compare(count("storeStart"), 1)
        apiClient.storeStartAnswers(ids().operationId)
        verify(apiClient.storeInstallationArrives(view(phase, fields)) !== 0)
        pass()
    }
    function answer(phase, fields) {
        verify(apiClient.storeInstallationArrives(view(phase, fields)) !== 0)
        pass()
    }
    function answerWith(given) {
        verify(apiClient.storeInstallationArrives(given) !== 0)
        pass()
    }
    function keysOf(value) {
        return function() {
            var values = {}
            values.subtitle_service_key = value
            return values
        }
    }
    function lastAction() {
        return apiClient.lastRequest("storeAction")
    }
    function ownerSession(profile, revision) {
        apiClient.changeSession({ session_id: "s1", home_id: "home-1", active_profile_id: profile, active_profile_name: "Sam",
                                  active_profile_type: "account", role: "owner",
                                  capabilities: ["settings_view", "settings_manage", "extensions_manage", "server_admin",
                                                 "library_scan", "live_manage", "secrets_manage"],
                                  capability_revision: revision })
    }
    function statusWith(id, severity) {
        var answer = apiClient.sampleStatus()
        for (var i = 0; i < answer.items.length; ++i) {
            if (answer.items[i].extensionId === id) {
                answer.items[i].severity = severity
            }
        }
        return answer
    }
    // A set from one of the server's lists, pressed, its package got and its plan shown.
    function listSetAtPlan(plan) {
        store.sheetOpen = true
        verify(store.begin({ kind: "listSet", extensionId: plan.blueprint_id, releaseId: "", name: "Arr Stack",
                             publisher: "", version: "", downloadUrl: "https://lists.example.test/arr-stack.zip",
                             packagePath: "", previewId: "" }))
        compare(count("install"), 1)
        apiClient.installAnswers()
        apiClient.catalogArrives(apiClient.sampleCatalog())
        apiClient.instancesArrive(apiClient.sampleInstances())
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(count("plan"), 1)
        apiClient.storePlanArrives(plan)
        apiClient.desiredArrive([])
        pass()
    }
    readonly property string setRunId: "73705517-cd00-523e-b1ab-67da8e26b5a3"
    // A set from the store found at its last step, turned on, and its set-up run found.
    function storeSetRunning() {
        verify(store.lookOnce())
        answerWith(apiClient.sampleSetInstallation("awaiting_commit"))
        compare(store.state, "waiting")
        compare(store.step, 4)
        verify(store.isSet)
        store.sheetOpen = true
        verify(store.turnOn())
        apiClient.storeActionAnswers("activate")
        answerWith(apiClient.sampleSetInstallation("activated"))
        compare(store.state, "setRun")
        compare(count("status"), 1)
        verify(apiClient.statusArrives(apiClient.sampleStatus()) !== 0)
        pass()
        fire("installSetTimer")
        compare(count("runs"), 1)
        apiClient.runsArrive([{ run_id: setRunId, source: "blueprint", status: "running",
                                plan_json: { blueprint_id: ids().setupPart }, created_at: "2026-11-30T12:00:30Z" }])
        pass()
        fire("installSetTimer")
        compare(count("runDetail"), 1)
        apiClient.storeRunDetailArrives(apiClient.sampleSetRun(3))
        pass()
    }

    // ---- 1. the walk ----

    function test_store_install_walks_from_press_to_installed() {
        at("awaiting_approval", { phase: "queued", available_actions: ["cancel"] })
        compare(store.kind, "store")
        compare(store.state, "working")
        compare(store.step, 1)
        compare(store.name, "Subtitle Finder")
        compare(store.publisher, "Harbour Labs")
        fire("installCheckTimer")
        answer("awaiting_approval")
        compare(store.state, "waiting")
        compare(store.step, 2)
        compare(store.marks, ["done", "wait", "todo", "todo"])
        compare(store.review.abilities.length, 1)
        compare(store.review.abilities[0].words, "Reach the internet")
        compare(store.review.keys.length, 1)
        compare(store.review.keys[0].label, "Subtitle service key")
        verify(store.allow())
        apiClient.storeActionAnswers("approve")
        answer("awaiting_setup")
        compare(store.state, "waiting")
        compare(store.step, 3)
        verify(store.submitKeys(keysOf("k-1")))
        apiClient.storeActionAnswers("setup")
        answer("awaiting_commit")
        compare(store.state, "waiting")
        compare(store.step, 4)
        verify(store.turnOn())
        apiClient.storeActionAnswers("activate")
        answer("activated")
        compare(store.state, "installed")
        compare(store.step, 5)
        compare(store.marks, ["done", "done", "done", "done"])
        compare(store.doneLines, ["Checked against its public source", "Allowed to reach the internet", "Key saved", "On"])
        compare(count("storeTargets"), 1)
        compare(count("storeStart"), 1)
        compare(count("storeAction"), 3)
        compare(count("storeStatus"), 5)
        compare(store.blockTitle, "Subtitle Finder is installed.")
        compare(endedSpy.count, 1)
        compare(endedSpy.signalArguments[0][0], "installed")
    }

    function test_press_whose_answer_removes_its_step_ends() {
        at("awaiting_approval")
        verify(store.allow())
        verify(store.pressing)
        compare(store.pressKind, "approve")
        var receipt = lastAction()
        apiClient.storeActionAnswers("approve")
        answer("awaiting_approval", { phase: "staging", available_actions: ["cancel"], preparation: null,
                                      latest_action: { request_id: receipt.mutationId, kind: "approve", status: "acknowledged" } })
        verify(!store.pressing)
        compare(store.state, "working")
        compare(store.step, 3)
        compare(store.marks[2], "busy")
        verify(timer("installCheckTimer").running)
        compare(timer("installCheckTimer").interval, 1000)
    }

    function test_press_never_answered_ends_at_its_limit() {
        at("awaiting_approval")
        store.pressLimit = 60
        verify(store.allow())
        verify(store.pressing)
        tryVerify(function() { return !store.pressing }, 2000)
        pass()
        compare(store.problem, "No answer came. Check whether it happened before you try again.")
        var before = reads()
        // The client gives the request up at its own limit; then the store looks once.
        apiClient.storeTimedOut("storeAction")
        pass()
        compare(reads(), before + 1)
    }

    // ---- presses during the app's own check ----

    function test_press_during_the_apps_own_check_is_owed_then_sent() {
        at("awaiting_commit")
        compare(store.step, 4)
        verify(store.reopen())
        verify(apiClient.marketplaceInstallationPolling)
        verify(store.turnOn())
        compare(count("storeAction"), 0)
        verify(store.owed)
        compare(store.pressKind, "activate")
        answer("awaiting_commit")
        compare(count("storeAction"), 1)
        compare(lastAction().action, "activate")
        verify(!store.owed)
        verify(store.pressing)
    }

    function test_owed_press_that_no_longer_fits_says_why() {
        at("awaiting_commit")
        verify(store.reopen())
        verify(store.turnOn())
        verify(store.owed)
        answer("awaiting_commit", { phase: "activating", available_actions: [] })
        compare(count("storeAction"), 0)
        verify(!store.owed)
        compare(store.pressKind, "")
        compare(store.state, "working")
        compare(store.problem, "That step has moved on.")
    }

    function test_owed_setup_reads_the_fields_when_it_goes() {
        at("awaiting_setup")
        var field = createTemporaryObject(fieldMaker, host, { key: "subtitle_service_key" })
        field.text = "abc123"
        verify(store.reopen())
        verify(store.submitKeys(function() {
            var values = {}
            if (field.holdsSomething) {
                values[field.key] = field.text
            }
            field.empty()
            return values
        }))
        verify(store.owed)
        compare(field.text, "abc123")
        answer("awaiting_setup")
        compare(count("storeAction"), 1)
        compare(lastAction().action, "setup")
        compare(lastAction().body.request.credentials[0].value, "<hidden>")
        compare(apiClient.timesSent("abc123"), 1)
        compare(field.text, "")
        compare(store.keysTyped, 1)
    }

    function test_setup_sent_again_status_then_press() {
        at("awaiting_setup")
        verify(store.submitKeys(keysOf("first-key")))
        var first = lastAction().mutationId
        apiClient.storeActionAnswers("setup")
        answer("awaiting_setup", { latest_action: { request_id: first, kind: "setup", status: "rejected" } })
        compare(store.state, "waiting")
        compare(store.step, 3)
        compare(store.problem, "Your server turned that down. Type the key again, then press Continue.")
        verify(store.submitKeys(keysOf("second-key")))
        compare(count("storeAction"), 2)
        verify(lastAction().mutationId !== first)
        apiClient.storeActionAnswers("setup")
        answer("awaiting_commit")
        compare(store.state, "waiting")
        compare(store.step, 4)
    }

    function test_setup_sent_again_press_before_status() {
        at("awaiting_setup")
        verify(store.submitKeys(keysOf("same-key")))
        var first = lastAction().mutationId
        apiClient.storeActionAnswers("setup")
        answer("awaiting_setup", { latest_action: { request_id: first, kind: "setup", status: "rejected" } })
        // The very same key again, pressed while the app's own check is out: it waits, then goes
        // under the first number, so a lost answer can be asked for again.
        verify(store.reopen())
        verify(store.submitKeys(keysOf("same-key")))
        verify(store.owed)
        answer("awaiting_setup", { latest_action: { request_id: first, kind: "setup", status: "rejected" } })
        compare(count("storeAction"), 2)
        compare(lastAction().mutationId, first)
        apiClient.storeActionAnswers("setup")
        answer("awaiting_setup", { latest_action: { request_id: first, kind: "setup", status: "rejected" } })
        // Another key, pressed during a check: a new number.
        verify(store.reopen())
        verify(store.submitKeys(keysOf("other-key")))
        verify(store.owed)
        answer("awaiting_setup", { latest_action: { request_id: first, kind: "setup", status: "rejected" } })
        compare(count("storeAction"), 3)
        verify(lastAction().mutationId !== first)
    }

    // A reader as the sheet gives it: reads the field, empties it, gives what it held.
    function readerOf(field) {
        return function() {
            var values = {}
            if (field.holdsSomething) {
                values[field.key] = field.text
            }
            field.empty()
            return values
        }
    }

    // A key over 64 KiB of UTF-8 is refused before sending: nothing goes, then or later, and the
    // words stay the key's own.
    function test_a_key_too_long_sends_nothing_and_says_so() {
        at("awaiting_setup")
        var field = createTemporaryObject(fieldMaker, host, { key: "subtitle_service_key" })
        var typed = ""
        for (var i = 0; i < 22000; ++i) {
            typed += "€"
        }
        field.text = typed
        compare(field.text.length, 22000)
        verify(store.submitKeys(readerOf(field)))
        pass()
        compare(count("storeAction"), 0)
        verify(!store.owed)
        verify(!store.pressing)
        compare(store.problem, "A key is too long. Paste it again.")
        compare(store.keysTyped, 0)
        compare(field.text, "")
        verify(store.reopen())
        answer("awaiting_setup")
        compare(count("storeAction"), 0)
        compare(store.problem, "A key is too long. Paste it again.")
        fire("installOwedTimer")
        compare(count("storeAction"), 0)
        verify(!store.owed)
        verify(!store.pressing)
        compare(store.problem, "A key is too long. Paste it again.")
        // The next Continue, with a key that fits, goes.
        field.text = "fits"
        verify(store.submitKeys(readerOf(field)))
        compare(count("storeAction"), 1)
        compare(store.keysTyped, 1)
    }

    // A key longer than its field holds was cut by the field: it counts as too long.
    function test_a_key_cut_by_its_field_is_refused() {
        at("awaiting_setup")
        var field = createTemporaryObject(fieldMaker, host, { key: "subtitle_service_key" })
        var typed = ""
        for (var i = 0; i < 70000; ++i) {
            typed += "x"
        }
        field.text = typed
        verify(field.text.length < 70000)
        verify(store.submitKeys(readerOf(field)))
        pass()
        compare(count("storeAction"), 0)
        verify(!store.owed)
        compare(store.problem, "A key is too long. Paste it again.")
    }

    // ---- checks ----

    function test_check_that_fails_while_a_step_runs_keeps_the_view() {
        at("preparing")
        compare(store.state, "working")
        compare(store.step, 1)
        compare(timer("installCheckTimer").interval, 1000)
        fire("installCheckTimer")
        apiClient.storeRequestFails(["storeStatus"], "Internal Server Error", undefined, { status: 500 })
        pass()
        verify(store.view !== null)
        compare(store.view.operation_id, ids().operationId)
        compare(store.state, "working")
        compare(store.step, 1)
        compare(store.marks[0], "busy")
        verify(store.checkFailing)
        compare(store.notice, "Could not check. Trying again.")
        verify(timer("installCheckTimer").running)
        compare(timer("installCheckTimer").interval, 5000)
        compare(store.offers.secondary, "cancel")
        fire("installCheckTimer")
        answer("preparing")
        verify(!store.checkFailing)
        compare(store.notice, "")
        compare(timer("installCheckTimer").interval, 1000)
    }

    function test_twelve_failed_checks_stop_with_check_again() {
        at("preparing")
        for (var i = 0; i < 12; ++i) {
            fire("installCheckTimer")
            verify(apiClient.storeRequestFails(["storeStatus"], "Internal Server Error", undefined, { status: 500 }) !== 0)
            pass()
        }
        compare(store.notice, "Could not check.")
        verify(store.checksStopped)
        verify(!timer("installCheckTimer").running)
        var before = reads()
        fire("installCheckTimer")
        compare(reads(), before)
        verify(store.checkAgain())
        compare(reads(), before + 1)
        compare(store.notice, "Could not check. Trying again.")
    }

    function test_a_check_never_answered_is_let_go() {
        at("preparing")
        store.checkLimit = 50
        fire("installCheckTimer")
        tryVerify(function() { return store.checkFailing }, 2000)
        compare(store.notice, "Could not check. Trying again.")
        compare(store.view.operation_id, ids().operationId)
        compare(timer("installCheckTimer").interval, 5000)
    }

    // ---- failed steps ----

    function test_failed_download_try_again_sends_cancel_targets_start() {
        at("recovery_required")
        compare(store.state, "failed")
        compare(store.step, 1)
        compare(store.problem, "Could not get it.")
        compare(store.problemLine, words.downloadFailedLine)
        compare(store.offers.secondary, "cancel")
        compare(store.offers.primary, "tryAgain")
        apiClient.forget()
        verify(store.tryAgain())
        compare(lastAction().action, "cancel")
        apiClient.storeActionAnswers("cancel")
        answer("cancelling")
        compare(store.state, "stopping")
        fire("installCheckTimer")
        answer("cancelled")
        compare(count("storeTargets"), 1)
        apiClient.storeTargetsArrive(apiClient.sampleStoreTargets())
        pass()
        compare(kinds(), ["storeAction", "storeStatus", "storeStatus", "storeTargets", "storeStart"])
        var start = apiClient.lastRequest("storeStart")
        compare(start.body.target.name, "Subtitle Finder")
        compare(start.body.extension_id, ids().subtitleFinder)
        compare(endedSpy.count, 0)
    }

    function test_failure_is_on_the_step_last_shown() {
        at("awaiting_setup", { available_actions: ["cancel"] })
        compare(store.state, "working")
        compare(store.step, 3)
        fire("installCheckTimer")
        answer("awaiting_setup", { phase: "recovery_required", available_actions: ["cancel"], configured_instance: null,
                                   latest_action: null })
        compare(store.state, "failed")
        compare(store.step, 3)
        compare(store.marks, ["done", "done", "fail", "todo"])
        compare(store.problem, "Could not set it up.")
    }

    function test_recovery_with_activate_offers_turn_on_with_its_sentence() {
        at("awaiting_commit", { phase: "recovery_required", available_actions: ["activate", "cancel"] })
        compare(store.state, "failed")
        compare(store.step, 4)
        compare(store.problemLine, "It may still work. Turn it on, or stop the install.")
        compare(store.offers.secondary, "cancel")
        compare(store.offers.primary, "activate")
        verify(store.act("activate"))
        compare(lastAction().action, "activate")
    }

    function test_retry_stage_only_where_offered() {
        at("awaiting_commit", { phase: "recovery_required", available_actions: ["cancel"] })
        compare(store.state, "failed")
        compare(store.offers.primary, "cancel")
        compare(store.offers.secondary, "")
        compare(store.problemLine, words.stopThenRetry)
        verify(!store.retryStage())
        compare(count("storeAction"), 0)
        verify(store.reopen())
        answer("awaiting_commit", { phase: "recovery_required", available_actions: ["retry_stage", "cancel"] })
        compare(store.offers.primary, "retryStage")
        compare(store.offers.secondary, "cancel")
        verify(store.act("retryStage"))
        compare(lastAction().action, "retry_stage")
    }

    function test_lost_send_of_approve_tries_again_with_the_same_number() {
        at("awaiting_approval")
        verify(store.allow())
        var first = lastAction().mutationId
        var before = reads()
        verify(apiClient.storeRequestFails(["storeAction"], "Service Unavailable", undefined, { status: 503 }) !== 0)
        pass()
        compare(store.state, "waiting")
        compare(store.step, 2)
        compare(store.problem, "Could not allow it.")
        compare(store.problemLine, "Something went wrong on the server.")
        compare(reads(), before + 1)
        answer("awaiting_approval")
        compare(store.problem, "Could not allow it.")
        compare(store.offers.primary, "retryAction")
        verify(store.act("retryAction"))
        compare(count("storeAction"), 2)
        compare(lastAction().mutationId, first)
    }

    function test_start_refused_as_busy_finds_the_running_install() {
        opened()
        compare(count("storeStart"), 1)
        apiClient.storeRequestFails(["storeStart"],
                                    "Installation is not admitted, already owned or stopped. Poll an existing operation before retrying.",
                                    undefined, { status: 503, code: "marketplace_install_unavailable" })
        pass()
        compare(count("storeCurrent"), 1)
        var other = view("awaiting_setup", { operation_id: otherOperation })
        answerWith(other)
        compare(store.operationId, otherOperation)
        compare(store.state, "waiting")
        compare(store.step, 3)
        compare(store.notice, "One install at a time. This one is still going.")
    }

    function test_start_refused_as_busy_with_nothing_running_says_so() {
        opened()
        apiClient.storeRequestFails(["storeStart"],
                                    "Installation is not admitted, already owned or stopped. Poll an existing operation before retrying.",
                                    undefined, { status: 503, code: "marketplace_install_unavailable" })
        pass()
        apiClient.storeNoInstallation()
        pass()
        compare(store.state, "failed")
        compare(store.problem, "Your server is not taking installs right now.")
        // The client still holds the start it sent and turns a new one away: the same start goes
        // again, under the same number.
        compare(store.offers.primary, "retryStart")
        var first = apiClient.lastRequest("storeStart").body.mutation_id
        verify(store.act(store.offers.primary))
        compare(count("storeStart"), 2)
        compare(apiClient.lastRequest("storeStart").body.mutation_id, first)
    }

    function test_one_install_at_a_time() {
        at("awaiting_approval")
        var before = apiClient.requests.length
        verify(!store.begin(request({ extensionId: apiClient.sampleStoreSearch().results[1].extension_id, name: "Anime Sources" })))
        compare(apiClient.requests.length, before)
        compare(store.notice, "One install at a time. This one is still going.")
        compare(store.name, "Subtitle Finder")
        verify(store.unfinished)
    }

    // ---- the pace of the checks ----

    function test_cadence_open_closed_and_out_of_sight() {
        at("preparing")
        verify(timer("installCheckTimer").running)
        compare(timer("installCheckTimer").interval, 1000)
        fire("installCheckTimer")
        answer("preparing")
        verify(timer("installCheckTimer").running)
        compare(timer("installCheckTimer").interval, 1000)
        verify(store.close())
        verify(!store.sheetOpen)
        compare(store.state, "working")
        verify(!timer("installCheckTimer").running)
        store.storeInSight = true
        verify(timer("installCheckTimer").running)
        compare(timer("installCheckTimer").interval, 5000)
        fire("installCheckTimer")
        answer("preparing")
        verify(timer("installCheckTimer").running)
        compare(timer("installCheckTimer").interval, 5000)
        store.storeInSight = false
        verify(!timer("installCheckTimer").running)
        var before = reads()
        fire("installCheckTimer")
        compare(reads(), before)
    }

    function test_reopen_sends_exactly_one_read() {
        at("awaiting_approval")
        verify(store.close())
        var before = reads()
        verify(store.reopen())
        compare(reads(), before + 1)
        verify(store.reopen())
        compare(reads(), before + 1)
        answer("awaiting_approval")
        compare(reads(), before + 1)
    }

    function test_waiting_for_the_person_sends_no_check() {
        at("awaiting_approval")
        compare(store.state, "waiting")
        verify(!timer("installCheckTimer").running)
        var before = reads()
        fire("installCheckTimer")
        compare(reads(), before)
    }

    function test_lost_after_server_restart() {
        at("preparing")
        fire("installCheckTimer")
        apiClient.storeRequestFails(["storeStatus"], "Installation is unavailable or belongs to a different owner.", undefined,
                                    { status: 409, code: "conflict" })
        pass()
        compare(count("storeCurrent"), 1)
        apiClient.storeNoInstallation()
        pass()
        compare(store.state, "lost")
        compare(store.blockTitle, "Your server no longer has this install.")
        verify(!store.unfinished)
    }

    // ---- sessions, people, refusals ----

    function test_session_change_keeps_the_view_and_reads_current_once() {
        ownerSession("profile-1", 1)
        at("preparing")
        compare(count("storeCurrent"), 0)
        ownerSession("profile-1", 2)
        pass()
        compare(apiClient.marketplaceInstallation.operation_id, undefined)
        compare(apiClient.marketplaceInstallationLastGood.operation_id, ids().operationId)
        compare(store.view.operation_id, ids().operationId)
        compare(store.state, "working")
        compare(store.notice, "")
        compare(count("storeCurrent"), 1)
        answer("preparing")
        compare(store.state, "working")
        compare(count("storeCurrent"), 1)
    }

    function test_sign_out_starts_anew_and_forgets_typed_keys() {
        at("awaiting_setup")
        var field = createTemporaryObject(fieldMaker, host, { key: "subtitle_service_key" })
        field.text = "typed-key"
        store.forgetTyped.connect(function() { field.empty() })
        var before = apiClient.requests.length
        apiClient.signOut()
        pass()
        compare(field.text, "")
        compare(store.state, "idle")
        compare(store.kind, "")
        verify(!store.sheetOpen)
        verify(store.view === null)
        compare(apiClient.requests.length, before)
        fire("installCheckTimer")
        compare(apiClient.requests.length, before)
    }

    function test_change_of_person_starts_anew() {
        ownerSession("profile-1", 1)
        at("preparing")
        ownerSession("profile-2", 1)
        pass()
        compare(store.state, "idle")
        compare(store.kind, "")
        verify(!store.lineShown)
    }

    function test_refusal_in_the_middle_is_told_once() {
        at("preparing")
        fire("installCheckTimer")
        apiClient.refuseNotOwner("storeStatus")
        pass()
        compare(store.state, "refused")
        compare(store.refusedKind, "owner")
        compare(refusedSpy.count, 1)
        compare(refusedSpy.signalArguments[0][0], "owner")
        verify(!timer("installCheckTimer").running)
        var before = apiClient.requests.length
        fire("installCheckTimer")
        verify(!store.reopen())
        verify(!store.lookOnce())
        compare(apiClient.requests.length, before)
        compare(refusedSpy.count, 1)
        // "Check again" starts anew and looks once; a server that cannot tell who runs it.
        verify(store.checkAgain())
        compare(count("storeCurrent"), 1)
        store.sheetOpen = true
        answer("preparing")
        compare(store.state, "working")
        fire("installCheckTimer")
        apiClient.refuseOwnerNotTold("storeStatus")
        pass()
        compare(store.state, "refused")
        compare(store.refusedKind, "setUp")
        compare(refusedSpy.count, 2)
        compare(store.blockTitle, words.refusedWords("setUp").text)
    }

    // ---- getting ready, choosing ----

    function test_readying_asks_every_2s_at_most_30_then_not_ready() {
        var notYet = apiClient.sampleStoreTargets()
        notYet.review_available = false
        opened(notYet)
        compare(store.state, "readying")
        compare(store.marks[0], "busy")
        compare(timer("installReadyTimer").interval, 2000)
        for (var i = 0; i < 30; ++i) {
            verify(timer("installReadyTimer").running)
            fire("installReadyTimer")
            verify(apiClient.storeTargetsArrive(notYet) !== 0)
            pass()
        }
        compare(count("storeTargets"), 31)
        compare(store.state, "notReady")
        compare(store.marks[0], "fail")
        compare(store.blockTitle, "Your server is not ready to install this.")
        compare(store.offers.primary, "checkAgain")
        verify(!timer("installReadyTimer").running)
        fire("installReadyTimer")
        compare(count("storeTargets"), 31)
    }

    function test_choosing_only_when_a_copy_or_a_developers_file() {
        opened()
        compare(count("storeStart"), 1)
        compare(store.state, "starting")
        apiClient.storeStartAnswers(ids().operationId)
        answer("cancelled")
        store.startAnew()
        apiClient.forget()
        store.sheetOpen = true
        verify(store.begin(request()))
        apiClient.storeTargetsArrive(copyTargets(true))
        pass()
        compare(store.state, "choosing")
        compare(count("storeStart"), 0)
        compare(store.targets.copies.length, 1)
        compare(store.targets.copies[0].instanceId, copyId)
        verify(store.choose(copyId))
        compare(store.choice.instanceId, copyId)
        verify(store.firstCopies())
        apiClient.storeTargetsArrive(copyTargets(true))
        pass()
        compare(store.state, "choosing")
        compare(store.choice.instanceId, copyId)
        verify(store.firstCopies())
        apiClient.storeTargetsArrive(copyTargets(false))
        pass()
        compare(store.state, "choosing")
        compare(store.choice.instanceId, "")
        compare(count("storeStart"), 0)
    }

    function test_name_checked_before_the_press() {
        searched()
        store.sheetOpen = true
        var longName = ""
        for (var i = 0; i < 64; ++i) {
            longName += "é"
        }
        longName += "a"
        verify(store.begin(request({ name: longName })))
        apiClient.storeTargetsArrive(apiClient.sampleStoreTargets())
        pass()
        compare(store.state, "choosing")
        compare(store.nameError, "Use a shorter name.")
        compare(count("storeStart"), 0)
        verify(!store.install())
        compare(count("storeStart"), 0)
        store.setName("Subtitles")
        compare(store.nameError, "")
        verify(store.install())
        compare(count("storeStart"), 1)
        compare(apiClient.lastRequest("storeStart").body.target.name, "Subtitles")
    }

    function test_search_changed_while_choosing_is_unavailable() {
        opened(copyTargets(true))
        compare(store.state, "choosing")
        verify(apiClient.searchRunsOut())
        pass()
        compare(store.state, "unavailable")
        compare(store.blockTitle, "The store's list has changed since.")
        compare(store.blockLine, "Search again, then press Install.")
    }

    // ---- sets ----

    function test_list_set_shows_its_plan_and_confirms_on_one_press_only() {
        listSetAtPlan(apiClient.samplePlan())
        compare(store.kind, "listSet")
        compare(store.state, "waiting")
        compare(store.step, 2)
        compare(store.marks, ["done", "wait", "todo", "todo"])
        compare(store.plan.planId, "444a1320-4e5f-5aee-a133-6e27d3c99d4b")
        compare(store.plan.stageCount, 8)
        compare(store.offers.primary, "confirmPlan")
        wait(30)
        pass()
        compare(count("planConfirm"), 0)
        // Another set's plan in the client's one slot is not taken.
        apiClient.setAddOns({ extensionsPlan: apiClient.samplePlanWithConflict(), extensionsPlanId: "e3088b15-c01f-52d0-ab74-5b29592f71ff" })
        pass()
        compare(store.plan.planId, "444a1320-4e5f-5aee-a133-6e27d3c99d4b")
        verify(store.act("confirmPlan"))
        verify(!store.act("confirmPlan"))
        compare(count("planConfirm"), 1)
        compare(apiClient.lastRequest("planConfirm").path, "/api/v1/extensions/plan/444a1320-4e5f-5aee-a133-6e27d3c99d4b/confirm")
    }

    function test_list_set_with_a_conflict_offers_no_allow() {
        var plan = apiClient.samplePlanWithConflict()
        listSetAtPlan(plan)
        compare(store.state, "waiting")
        compare(store.step, 2)
        compare(store.plan.needs.length, 1)
        compare(store.plan.needs[0].words, "A key for Prowlarr")
        compare(store.offers.secondary, "openItsPage")
        compare(store.offers.primary, "applyPlan")
        verify(!store.confirmPlan())
        compare(count("planConfirm"), 0)
    }

    function test_store_set_count_after_turning_on() {
        storeSetRunning()
        compare(store.state, "setRun")
        compare(store.stage.at, 3)
        compare(store.stage.of, 8)
        compare(store.stage.stageId, "start_runtimes")
        compare(store.blockLine, "3 of 8: starting its apps")
        // Another run in the client's one slot moves nothing.
        apiClient.setAddOns({ extensionsRun: { run_id: "other-run", status: "completed",
                                               stageSummary: { currentStageId: "apply_wiring", stages: [] } },
                              extensionsRunId: "other-run" })
        pass()
        compare(store.stage.at, 3)
        fire("installSetTimer")
        var other = apiClient.sampleSetRun(9)
        other.run.run_id = "6c0ffee0-0000-5000-8000-000000000001"
        apiClient.storeRunDetailArrives(other)
        pass()
        compare(store.state, "setRun")
        compare(store.stage.at, 3)
        fire("installSetTimer")
        apiClient.storeRunDetailArrives(apiClient.sampleSetRun(9))
        pass()
        compare(store.state, "installed")
    }

    function test_list_addon_install_then_status_until_ready() {
        store.sheetOpen = true
        verify(store.begin({ kind: "list", extensionId: ids().torrentio, releaseId: "", name: "Torrentio", publisher: "",
                             version: "", downloadUrl: "https://lists.example.test/torrentio.zip", packagePath: "",
                             previewId: "" }))
        compare(store.shownSteps, [1, 4])
        compare(store.marks[0], "busy")
        compare(count("install"), 1)
        apiClient.installAnswers()
        apiClient.catalogArrives(apiClient.sampleCatalog())
        apiClient.instancesArrive(apiClient.sampleInstances())
        apiClient.statusArrives(statusWith(ids().torrentio, "progress"))
        pass()
        compare(store.state, "working")
        compare(store.step, 4)
        compare(store.marks[0], "done")
        compare(store.marks[3], "busy")
        compare(timer("installCheckTimer").interval, 2000)
        fire("installCheckTimer")
        compare(count("status"), 2)
        apiClient.statusArrives(statusWith(ids().torrentio, "progress"))
        pass()
        compare(store.state, "working")
        fire("installCheckTimer")
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        compare(store.state, "installed")
        compare(store.marks[0], "done")
        compare(store.marks[3], "done")
        compare(store.blockLine, "It shows with your other add-ons.")
    }

    // An add-on from a list that still needs setting up ends with its card's sentence, or with
    // the words for it when its card gives none.
    function test_list_addon_that_needs_setting_up_says_so_data() {
        return [
            { tag: "its card gives no sentence", code: "missing_required_secrets", severity: "attention", description: "",
              line: "It needs setting up. Open it to finish." },
            { tag: "not set up, no sentence", code: "optional_not_set_up", severity: "available", description: "",
              line: "It needs setting up. Open it to finish." },
            { tag: "ready", code: "ready", severity: "ready", description: "",
              line: "It shows with your other add-ons." }
        ]
    }
    function test_list_addon_that_needs_setting_up_says_so(data) {
        store.sheetOpen = true
        verify(store.begin({ kind: "list", extensionId: ids().torrentio, releaseId: "", name: "Torrentio", publisher: "",
                             version: "", downloadUrl: "https://lists.example.test/torrentio.zip", packagePath: "",
                             previewId: "" }))
        apiClient.installAnswers()
        apiClient.catalogArrives(apiClient.sampleCatalog())
        apiClient.instancesArrive(apiClient.sampleInstances())
        var answer = apiClient.sampleStatus()
        for (var i = 0; i < answer.items.length; ++i) {
            if (answer.items[i].extensionId === ids().torrentio) {
                answer.items[i].severity = data.severity
                answer.items[i].statusCode = data.code
                answer.items[i].description = data.description
            }
        }
        apiClient.statusArrives(answer)
        pass()
        compare(store.state, "installed")
        compare(store.blockLine, data.line)
    }

    function test_list_addon_status_reads_stop_at_forty_five() {
        store.sheetOpen = true
        verify(store.begin({ kind: "list", extensionId: ids().torrentio, releaseId: "", name: "Torrentio", publisher: "",
                             version: "", downloadUrl: "https://lists.example.test/torrentio.zip", packagePath: "",
                             previewId: "" }))
        apiClient.installAnswers()
        apiClient.catalogArrives(apiClient.sampleCatalog())
        apiClient.instancesArrive(apiClient.sampleInstances())
        apiClient.statusArrives(statusWith(ids().torrentio, "progress"))
        pass()
        for (var i = 0; i < 45; ++i) {
            fire("installCheckTimer")
            verify(apiClient.statusArrives(statusWith(ids().torrentio, "progress")) !== 0)
            pass()
        }
        compare(store.state, "installed")
        var before = count("status")
        fire("installCheckTimer")
        compare(count("status"), before)
    }

    // ---- the end ----

    function test_end_stays_until_the_person_moves_on() {
        at("awaiting_commit", { phase: "activating", available_actions: [] })
        compare(store.state, "working")
        verify(store.close())
        store.storeInSight = true
        fire("installCheckTimer")
        answer("activated")
        compare(store.state, "installed")
        verify(store.endUnseen)
        verify(store.lineShown)
        compare(store.lineWords, "Subtitle Finder is installed")
        compare(store.lineTone, "good")
        compare(store.rowStateOf(ids().subtitleFinder), "installed")
        verify(store.reopen())
        verify(!store.endUnseen)
        compare(store.state, "installed")
        verify(store.close())
        compare(store.state, "idle")
        compare(store.kind, "")
        verify(!store.lineShown)
    }

    function test_installed_reads_status_and_catalogue_once() {
        at("awaiting_commit")
        verify(store.turnOn())
        apiClient.storeActionAnswers("activate")
        answer("activated")
        compare(store.state, "installed")
        compare(count("status"), 1)
        compare(count("catalog"), 1)
        apiClient.statusArrives(apiClient.sampleStatus())
        apiClient.catalogArrives(apiClient.sampleCatalog())
        pass()
        verify(store.reopen())
        answer("activated")
        compare(count("status"), 1)
        compare(count("catalog"), 1)
    }

    function test_unreadable_receipt_is_a_failure_not_a_tick() {
        at("awaiting_commit")
        verify(store.turnOn())
        var before = reads()
        apiClient.storeActionAnswersWith({ request_id: "0f0e0d0c-0b0a-4909-8807-060504030201", kind: "activate", status: "queued" })
        pass()
        compare(store.problem, "The server's answer could not be read.")
        compare(reads(), before + 1)
        verify(!store.pressing)
    }

    function test_try_again_chain_stops_after_thirty_checks() {
        at("recovery_required")
        verify(store.tryAgain())
        apiClient.storeActionAnswers("cancel")
        answer("cancelling")
        var before = reads()
        for (var i = 0; i < 30; ++i) {
            verify(timer("installCheckTimer").running)
            fire("installCheckTimer")
            answer("cancelling")
        }
        compare(reads(), before + 30)
        verify(!timer("installCheckTimer").running)
        fire("installCheckTimer")
        compare(reads(), before + 30)
        compare(count("storeTargets"), 1)
        compare(count("storeStart"), 1)
        compare(store.problem, "Could not send that. Try again.")
        compare(store.offers.primary, "checkAgain")
    }

    function test_list_set_run_stops_reading_after_ninety() {
        listSetAtPlan(apiClient.samplePlan())
        verify(store.confirmPlan())
        apiClient.storePlanConfirmed(setRunId, "running")
        apiClient.storeRunDetailArrives(apiClient.sampleSetRun(2))
        apiClient.runsArrive([])
        apiClient.desiredArrive([])
        pass()
        compare(store.state, "working")
        compare(store.step, 3)
        compare(timer("installSetTimer").interval, 2000)
        var before = count("runDetail")
        for (var i = 0; i < 90; ++i) {
            verify(timer("installSetTimer").running)
            fire("installSetTimer")
            verify(apiClient.storeRunDetailArrives(apiClient.sampleSetRun(4)) !== 0)
            pass()
        }
        compare(count("runDetail"), before + 90)
        verify(!timer("installSetTimer").running)
        fire("installSetTimer")
        compare(count("runDetail"), before + 90)
        verify(store.setByItself)
        compare(store.state, "setRun")
        compare(store.marks, ["done", "done", "busy", "todo"])
        compare(store.doneLines[2], "")
        compare(store.doneLines[3], "")
        compare(store.blockTitle, "Arr Stack is setting up its apps.")
        compare(store.blockLine, "Arr Stack sets up its apps by itself. Its card on Add-ons shows how it goes.")
        compare(store.offers.secondary, "openItsPage")
        compare(store.offers.primary, "done")
        verify(store.act("done"))
        compare(store.kind, "")
        compare(store.state, "idle")
    }

    // A set from a list confirmed, its run going.
    function listSetRunning(stageAt) {
        listSetAtPlan(apiClient.samplePlan())
        verify(store.confirmPlan())
        apiClient.storePlanConfirmed(setRunId, "running")
        apiClient.storeRunDetailArrives(apiClient.sampleSetRun(stageAt))
        apiClient.runsArrive([])
        apiClient.desiredArrive([])
        pass()
        compare(store.state, "working")
        compare(store.step, 3)
    }

    // Left to set itself up, its run not ended: never told as installed, never "On", and it holds
    // no later install back.
    function test_a_set_from_a_list_left_to_itself_is_never_installed() {
        listSetRunning(3)
        verify(store.close())
        compare(store.state, "setRun")
        compare(store.marks, ["done", "done", "busy", "todo"])
        compare(store.doneLines[2], "")
        compare(store.doneLines[3], "")
        verify(!store.unfinished)
        verify(!store.lineShown)
        verify(!store.endUnseen)
        compare(endedSpy.count, 0)
        compare(store.rowStateOf(ids().setupPart), "")
        compare(store.blockTitle, "Arr Stack is setting up its apps.")
        compare(store.blockLine, "Arr Stack sets up its apps by itself. Its card on Add-ons shows how it goes.")
        verify(store.begin({ kind: "list", extensionId: ids().torrentio, releaseId: "", name: "Torrentio", publisher: "",
                             version: "", downloadUrl: "https://lists.example.test/torrentio.zip", packagePath: "",
                             previewId: "" }))
        compare(store.kind, "list")
        compare(store.name, "Torrentio")
    }

    // A run that stopped names the stage the server says it was blocked at, and the reason only
    // in the app's own words; the server's detail is never shown.
    function failedRun(blocked) {
        var summary = { currentStageId: "start_runtimes", stages: [] }
        if (blocked !== null) {
            summary.blockedStage = blocked
        }
        return { run: { run_id: setRunId, status: "failed" }, steps: [], stageSummary: summary }
    }
    // The run's read answers that it failed, with the reads the client makes after a run ends.
    function runFails(blocked) {
        compare(count("runDetail") > 0, true)
        apiClient.storeRunDetailArrives(failedRun(blocked))
        apiClient.instancesArrive(apiClient.sampleInstances())
        apiClient.secretsArrive([])
        apiClient.desiredArrive([])
        apiClient.preferencesArrive({})
        pass()
    }
    function test_a_failed_set_run_names_where_it_stopped_data() {
        var detail = "instance:dc3eaad6-0ec7-57cb-9180-87b3498f4bbb:indexer.standin-private.api_key"
        return [
            { tag: "a code with words", blocked: { stageId: "create_instances", code: "missing_required_secrets", detail: detail },
              line: "It stopped at making its apps. A key it needs is missing." },
            { tag: "a code without words", blocked: { stageId: "plan_validation", code: "x", detail: "Port 8989 is taken." },
              line: "It stopped at checking what it needs." },
            { tag: "no blocked stage", blocked: null, line: "It stopped at starting its apps." }
        ]
    }
    function test_a_failed_set_run_names_where_it_stopped(data) {
        listSetRunning(3)
        fire("installSetTimer")
        runFails(data.blocked)
        compare(store.state, "failed")
        compare(store.step, 3)
        compare(store.problem, "Could not set up its apps.")
        compare(store.problemLine, data.line)
        verify(store.problemLine.indexOf("instance:") < 0)
        verify(store.problemLine.indexOf("8989") < 0)
        // A failed set from a list, closed, holds no later install back.
        verify(store.close())
        compare(store.kind, "")
        verify(!store.lineShown)
    }
    function test_a_failed_store_set_run_names_where_it_stopped() {
        storeSetRunning()
        fire("installSetTimer")
        runFails({ stageId: "create_instances", code: "missing_required_secrets", detail: "instance:abc:indexer.api_key" })
        compare(store.state, "setRun")
        compare(store.blockTitle, "Could not set up its apps.")
        compare(store.blockLine, "It stopped at making its apps. A key it needs is missing.")
    }

    // A step that failed: the one line says the add-on could not be installed, in red; the row
    // waits for the person. Closing the sheet keeps both.
    function test_a_failed_download_line_says_could_not_install_and_the_row_waits() {
        at("recovery_required")
        compare(store.state, "failed")
        verify(store.lineShown)
        compare(store.lineTone, "bad")
        compare(store.lineWords, "Could not install Subtitle Finder")
        compare(store.line.text, words.lineOf(store).text)
        compare(store.rowStateOf(ids().subtitleFinder), "waiting")
        store.sheetOpen = false
        wait(0)
        verify(store.lineShown)
        compare(store.lineTone, "bad")
        compare(store.lineWords, "Could not install Subtitle Finder")
        compare(store.rowStateOf(ids().subtitleFinder), "waiting")
    }
    // A set from the store whose run stopped keeps its state, but its line is red and says it
    // could not be set up, and its row waits for the person instead of turning.
    function test_a_stopped_store_set_run_line_is_red_and_the_row_waits() {
        storeSetRunning()
        compare(store.lineTone, "busy")
        compare(store.lineWords, "Installing " + store.name)
        compare(store.rowStateOf(store.extensionId), "installing")
        fire("installSetTimer")
        runFails({ stageId: "create_instances", code: "missing_required_secrets", detail: "instance:abc:indexer.api_key" })
        compare(store.state, "setRun")
        verify(store.setFailed)
        verify(store.lineShown)
        compare(store.lineTone, "bad")
        compare(store.lineWords, "Could not set up " + store.name)
        compare(store.line.text, words.lineOf(store).text)
        compare(store.rowStateOf(store.extensionId), "waiting")
        compare(store.mayStillGo, false, "the run did stop")
    }

    // Brings a store install to a "failed" state by one road, and gives the red words its sheet
    // shows.
    function failBy(road) {
        switch (road) {
        case "turn on offered again":
            at("awaiting_commit", { phase: "recovery_required", available_actions: ["activate", "cancel"] })
            return ""
        case "not sure it is still you":
            var lost = view("awaiting_approval")
            lost.preparation.authorization_lost = true
            opened()
            apiClient.storeStartAnswers(ids().operationId)
            answerWith(lost)
            return "Your server could not confirm it is still you."
        case "a check that did not come back":
            opened()
            refusedAsBusy()
            pass()
            verify(apiClient.storeRequestFails(["storeCurrent"], "Internal Server Error", undefined, { status: 500 }) !== 0)
            pass()
            return "Could not check."
        case "a failed download":
            at("recovery_required")
            return "Could not get it."
        case "a failed allow":
            at("awaiting_approval")
            compare(store.step, 2)
            verify(store.reopen())
            answer("awaiting_approval", { phase: "recovery_required", available_actions: ["cancel"] })
            return "Could not allow it."
        case "a start the server refused":
            opened()
            verify(apiClient.storeRequestFails(["storeStart"], "Internal Server Error", undefined, { status: 500 }) !== 0)
            pass()
            return "Could not start the install."
        case "a start not taken":
            opened()
            refusedAsBusy()
            pass()
            apiClient.storeNoInstallation()
            pass()
            return "Your server is not taking installs right now."
        }
        fail("no road " + road)
        return ""
    }
    // Failed, but no step is known to have failed: the server offers "Turn on" again, it could not
    // confirm it is still the same person, or a check did not come back. The install may still be
    // going on, so the line keeps saying it is being installed, in red; the row waits for the
    // person. Closing the sheet keeps both.
    function test_a_fail_that_may_still_go_keeps_installing_in_red_data() {
        return [{ tag: "turn on offered again" }, { tag: "not sure it is still you" },
                { tag: "a check that did not come back" }]
    }
    function test_a_fail_that_may_still_go_keeps_installing_in_red(data) {
        var problem = failBy(data.tag)
        compare(store.state, "failed")
        compare(store.problem, problem)
        verify(store.lineShown)
        compare(store.lineTone, "bad")
        compare(store.lineWords, "Installing Subtitle Finder")
        compare(store.line.text, words.lineOf(store).text)
        compare(store.rowStateOf(ids().subtitleFinder), "waiting")
        verify(store.mayStillGo)
        verify(store.close())
        verify(store.unfinished)
        verify(store.mayStillGo)
        compare(store.lineTone, "bad")
        compare(store.lineWords, "Installing Subtitle Finder")
    }
    // A step that did fail says the add-on could not be installed, in red.
    function test_a_step_that_did_fail_says_could_not_install_data() {
        return [{ tag: "a failed download" }, { tag: "a failed allow" }, { tag: "a start the server refused" },
                { tag: "a start not taken" }]
    }
    function test_a_step_that_did_fail_says_could_not_install(data) {
        var problem = failBy(data.tag)
        compare(store.state, "failed")
        compare(store.problem, problem)
        verify(store.lineShown)
        compare(store.lineTone, "bad")
        compare(store.lineWords, "Could not install Subtitle Finder")
        compare(store.line.text, words.lineOf(store).text)
        compare(store.mayStillGo, false)
    }
    // Nothing failed: nothing may still go.
    function test_may_still_go_is_only_for_a_fail() {
        compare(store.mayStillGo, false)
        at("awaiting_commit")
        compare(store.state, "waiting")
        compare(store.problem, "")
        verify(!store.mayStillGo)
        compare(store.lineWords, "Installing Subtitle Finder")
        compare(store.lineTone, "needs")
    }

    // The plan keeps the ids of its stages, in order, for the sheet's Details.
    function test_a_set_from_a_list_keeps_its_stage_ids() {
        listSetAtPlan(apiClient.samplePlan())
        compare(store.plan.stageCount, 8)
        compare(store.plan.stageIds.length, 8)
        compare(store.plan.stageIds[0], "install_packages")
        compare(store.plan.stageIds[2], "start_runtimes")
        compare(store.plan.stageIds[7], "apply_wiring")
    }

    // A list's press given up ends as a failed step, reads nothing of the store's installs, and
    // lets go on closing.
    function test_a_list_install_given_up_fails_and_lets_go() {
        store.listInstallLimit = 60
        store.sheetOpen = true
        verify(store.begin({ kind: "list", extensionId: ids().torrentio, releaseId: "", name: "Torrentio", publisher: "",
                             version: "", downloadUrl: "https://lists.example.test/torrentio.zip", packagePath: "",
                             previewId: "" }))
        verify(store.pressing)
        tryVerify(function() { return !store.pressing }, 2000)
        pass()
        compare(store.state, "failed")
        compare(store.marks[0], "fail")
        compare(store.offers.secondary, "close")
        compare(store.offers.primary, "tryAgain")
        compare(store.problem, "No answer came. Check whether it happened before you try again.")
        compare(count("storeCurrent"), 0)
        compare(count("storeStatus"), 0)
        verify(store.close())
        compare(store.kind, "")
        verify(!store.lineShown)
        verify(store.begin({ kind: "list", extensionId: ids().prowlarr, releaseId: "", name: "Prowlarr", publisher: "",
                             version: "", downloadUrl: "https://lists.example.test/prowlarr.zip", packagePath: "",
                             previewId: "" }))
        compare(store.name, "Prowlarr")
    }
    function test_a_set_from_a_list_given_up_fails_and_lets_go() {
        store.listInstallLimit = 60
        store.sheetOpen = true
        verify(store.begin({ kind: "listSet", extensionId: apiClient.samplePlan().blueprint_id, releaseId: "", name: "Arr Stack",
                             publisher: "", version: "", downloadUrl: "https://lists.example.test/arr-stack.zip",
                             packagePath: "", previewId: "" }))
        tryVerify(function() { return !store.pressing }, 2000)
        pass()
        compare(store.state, "failed")
        compare(store.step, 1)
        compare(store.offers.primary, "tryAgain")
        compare(count("storeCurrent"), 0)
        verify(store.close())
        compare(store.kind, "")
        verify(!store.unfinished)
    }
    function test_a_confirm_given_up_never_offers_the_same_confirm() {
        listSetAtPlan(apiClient.samplePlan())
        store.pressLimit = 60
        verify(store.confirmPlan())
        tryVerify(function() { return !store.pressing }, 2000)
        pass()
        compare(store.state, "failed")
        compare(store.step, 2)
        compare(store.marks[1], "fail")
        compare(store.offers.primary, "applyPlan")
        compare(store.problem, "No answer came. Check whether it happened before you try again.")
        compare(count("storeCurrent"), 0)
        verify(!store.confirmPlan())
        verify(store.act(store.offers.primary))
        compare(count("plan"), 2)
        compare(count("planConfirm"), 1)
    }
    function test_a_failed_set_from_a_list_lets_go_on_closing() {
        listSetAtPlan(apiClient.samplePlan())
        store.pressLimit = 60
        verify(store.applyPlan())
        tryVerify(function() { return !store.pressing }, 2000)
        pass()
        compare(store.state, "failed")
        compare(store.step, 2)
        verify(store.close())
        compare(store.kind, "")
        verify(!store.lineShown)
    }

    function test_stopped_and_cancelled_say_the_same_words() {
        at("preparing")
        fire("installCheckTimer")
        answer("cancelled")
        compare(store.state, "stopped")
        compare(store.blockTitle, "This install was stopped.")
        compare(store.blockLine, "Nothing new was turned on.")
        store.startAnew()
        verify(store.lookOnce())
        answer("stopped")
        compare(store.state, "ended")
        compare(store.blockTitle, "This install was stopped.")
        compare(store.blockLine, "Nothing new was turned on.")
    }

    function test_revision_moves_when_a_row_state_changes() {
        at("preparing")
        compare(store.rowStateOf(ids().subtitleFinder), "installing")
        compare(store.rowStateOf(ids().torrentio), "")
        var first = store.revision
        fire("installCheckTimer")
        answer("preparing")
        compare(store.revision, first)
        fire("installCheckTimer")
        answer("awaiting_approval")
        compare(store.rowStateOf(ids().subtitleFinder), "waiting")
        verify(store.revision > first)
        var second = store.revision
        verify(store.reopen())
        answer("awaiting_approval")
        compare(store.revision, second)
        verify(store.allow())
        apiClient.storeActionAnswers("approve")
        answer("activated")
        compare(store.rowStateOf(ids().subtitleFinder), "installed")
        verify(store.revision > second)
    }

    function test_store_set_run_stops_reading_after_thirty_six() {
        storeSetRunning()
        var before = count("runDetail")
        for (var i = 1; i < 36; ++i) {
            verify(timer("installSetTimer").running)
            fire("installSetTimer")
            verify(apiClient.storeRunDetailArrives(apiClient.sampleSetRun(4)) !== 0)
            pass()
        }
        compare(count("runDetail"), before + 35)
        verify(!timer("installSetTimer").running)
        fire("installSetTimer")
        compare(count("runDetail"), before + 35)
        verify(store.state !== "setRun")
        verify(store.setByItself)
        compare(store.blockLine, "Arr Stack sets up its apps by itself. Its card on Add-ons shows how it goes.")
        compare(store.offers.secondary, "openIt")
        compare(store.offers.primary, "done")
    }

    // ---- beyond the section's list ----

    function test_owed_press_is_let_go_after_twenty_seconds() {
        at("awaiting_commit")
        verify(store.reopen())
        verify(store.turnOn())
        verify(store.owed)
        compare(timer("installOwedTimer").interval, 20000)
        verify(timer("installOwedTimer").running)
        fire("installOwedTimer")
        verify(!store.owed)
        compare(store.pressKind, "")
        compare(store.problem, "Could not send that. Try again.")
        answer("awaiting_commit")
        compare(count("storeAction"), 0)
    }

    function test_look_once_only_for_the_owner_and_only_once() {
        apiClient.homeRole = "member"
        verify(!store.ownerGuess)
        verify(!store.lookOnce())
        compare(reads(), 0)
        apiClient.homeRole = "owner"
        verify(store.ownerGuess)
        verify(store.lookOnce())
        verify(!store.lookOnce())
        compare(count("storeCurrent"), 1)
        apiClient.storeNoInstallation()
        pass()
        compare(store.kind, "")
        verify(!store.lineShown)
        verify(store.lookOnce())
        answer("awaiting_approval")
        compare(store.kind, "store")
        compare(store.state, "waiting")
        compare(store.name, "Subtitle Finder")
        verify(store.lineShown)
        compare(store.lineTone, "needs")
        verify(!store.endUnseen)
    }

    // A new store (the app started again) whose first look fails while the client still holds
    // the last view the server sent: that view is shown, never "nothing installing".
    function test_a_first_look_that_fails_shows_the_last_good_view() {
        apiClient.setStore({ marketplaceInstallationLastGood: view("preparing") })
        compare(apiClient.marketplaceInstallation.operation_id, undefined)
        store.sheetOpen = true
        verify(store.lookOnce())
        verify(apiClient.storeRequestFails(["storeCurrent"], "Internal Server Error", undefined, { status: 500 }) !== 0)
        pass()
        compare(store.kind, "store")
        verify(store.view !== null)
        compare(store.view.operation_id, ids().operationId)
        compare(store.state, "working")
        compare(store.step, 1)
        verify(store.checkFailing)
        compare(store.notice, "Could not check. Trying again.")
        compare(timer("installCheckTimer").interval, 5000)
    }

    function test_a_person_not_taken_for_the_owner_gets_no_sheet() {
        searched()
        apiClient.forget()
        apiClient.homeRole = "member"
        verify(!store.begin(request()))
        compare(refusedSpy.count, 1)
        compare(refusedSpy.signalArguments[0][0], "owner")
        compare(apiClient.requests.length, 0)
        compare(store.kind, "")
    }

    function test_open_it_asks_the_frame_and_closes() {
        at("awaiting_commit")
        verify(store.turnOn())
        apiClient.storeActionAnswers("activate")
        answer("activated")
        compare(store.offers.secondary, "openIt")
        compare(store.offers.primary, "done")
        verify(store.act("openIt"))
        compare(openSpy.count, 1)
        compare(openSpy.signalArguments[0][0], ids().subtitleFinder)
        compare(store.state, "idle")
    }

    // ---- a failed stop, a failed set-up, the server's own sentences ----

    // The start refused because the server already runs an install.
    function refusedAsBusy() {
        verify(apiClient.storeRequestFails(["storeStart"],
                                           "Installation is not admitted, already owned or stopped. Poll an existing operation before retrying.",
                                           undefined, { status: 503, code: "marketplace_install_unavailable" }) !== 0)
    }
    // An install of Anime Sources, another add-on of the sample search, at `phase`.
    function animeCard() {
        return apiClient.sampleStoreSearch().results[1]
    }
    function animeView(phase, fields) {
        var card = animeCard()
        var made = view(phase, fields)
        made.operation_id = otherOperation
        made.release_id = card.release_id
        made.initial_request.extension_id = card.extension_id
        made.initial_request.release_id = card.release_id
        made.initial_request.target = { kind: "new", name: "Anime Sources" }
        if (made.review !== null) {
            made.review.release_id = card.release_id
            made.review.scope.extension_id = card.extension_id
        }
        if (made.preparation !== null) {
            made.preparation.release_id = card.release_id
            if (made.preparation.review !== null) {
                made.preparation.review.release_id = card.release_id
                made.preparation.review.scope.extension_id = card.extension_id
            }
        }
        return made
    }

    // A stop that fails says so in its own words; the step keeps its own button, and the stop is
    // tried again only through "Cancel install" (and its question), under the same number.
    function test_failed_cancel_keeps_the_step_and_asks_again() {
        at("awaiting_approval")
        verify(store.stop())
        compare(lastAction().action, "cancel")
        var first = lastAction().mutationId
        verify(apiClient.storeRequestFails(["storeAction"], "Service Unavailable", undefined, { status: 503 }) !== 0)
        pass()
        answer("awaiting_approval")
        compare(store.state, "waiting")
        compare(store.step, 2)
        compare(store.problem, "Could not stop the install.")
        compare(store.problemLine, "Something went wrong on the server.")
        compare(store.offers.secondary, "cancel")
        compare(store.offers.primary, "allow")
        verify(!store.act("retryAction"))
        compare(count("storeAction"), 1)
        verify(store.stop())
        compare(count("storeAction"), 2)
        compare(lastAction().action, "cancel")
        compare(lastAction().mutationId, first)
    }

    // The stop that begins "Try again" of a failed download, failed: the try ends at once.
    function test_failed_cancel_of_a_try_again_ends_the_try() {
        at("recovery_required")
        verify(store.tryAgain())
        compare(lastAction().action, "cancel")
        verify(apiClient.storeRequestFails(["storeAction"], "Service Unavailable", undefined, { status: 503 }) !== 0)
        pass()
        answer("recovery_required")
        compare(store.chain, "")
        compare(store.state, "failed")
        compare(store.problem, "Could not get it.")
        compare(store.offers.primary, "tryAgain")
        verify(!timer("installCheckTimer").running)
    }

    // A set-up that failed: its keys were emptied when it went, so the step asks for them again.
    function test_failed_setup_asks_for_the_key_again() {
        at("awaiting_setup")
        verify(store.submitKeys(keysOf("k-1")))
        verify(apiClient.storeRequestFails(["storeAction"], "Internal Server Error", undefined, { status: 500 }) !== 0)
        pass()
        answer("awaiting_setup")
        compare(store.problem, "Could not set it up.")
        compare(store.problemLine, "Something went wrong on the server. Type the key again, then press Continue.")
        compare(store.offers.primary, "continue")
    }

    // A stopped install with nothing to try again closes from the main button.
    function test_stopped_without_try_again_closes_from_the_primary() {
        verify(store.lookOnce())
        answer("cancelled")
        compare(store.state, "stopped")
        compare(store.offers.secondary, "")
        compare(store.offers.primary, "close")
        store.startAnew()
        at("preparing")
        fire("installCheckTimer")
        answer("cancelled")
        compare(store.state, "stopped")
        compare(store.offers.secondary, "close")
        compare(store.offers.primary, "tryAgain")
    }

    // An install the sheet did not start takes its publisher and version from the search's card,
    // only when the card is the same add-on at the same release.
    function test_adopted_install_takes_publisher_and_version_from_the_search() {
        searched()
        verify(store.lookOnce())
        answer("awaiting_approval")
        compare(store.name, "Subtitle Finder")
        compare(store.publisher, "Harbour Labs")
        compare(store.review.version, "2.3.1")
        compare(store.review.details[0].id, "version")
        compare(store.review.details[0].value, "2.3.1")
        store.startAnew()
        var other = apiClient.sampleStoreSearch().results[2].release_id
        verify(store.lookOnce())
        var made = view("awaiting_approval")
        made.release_id = other
        made.initial_request.release_id = other
        made.preparation.release_id = other
        made.review.release_id = other
        made.preparation.review.release_id = other
        answerWith(made)
        compare(store.state, "waiting")
        compare(store.publisher, "")
        compare(store.review.version, "")
    }

    // Another install taken over is shown by its own name, and every row and "Open it" follow it.
    function test_start_refused_as_busy_shows_the_other_install_by_its_own_name() {
        opened()
        refusedAsBusy()
        pass()
        compare(count("storeCurrent"), 1)
        answerWith(animeView("awaiting_approval"))
        var anime = animeCard().extension_id
        compare(store.state, "waiting")
        compare(store.operationId, otherOperation)
        compare(store.name, "Anime Sources")
        compare(store.extensionId, anime)
        compare(store.publisher, "Skyline Collective")
        compare(store.review.version, "1.8.0")
        compare(store.rowStateOf(ids().subtitleFinder), "")
        compare(store.rowStateOf(anime), "waiting")
        compare(store.notice, "One install at a time. This one is still going.")
        verify(store.reopen())
        answerWith(animeView("activated"))
        compare(store.state, "installed")
        compare(store.blockTitle, "Anime Sources is installed.")
        verify(store.act("openIt"))
        compare(openSpy.count, 1)
        compare(openSpy.signalArguments[0][0], anime)
    }

    // The read after a start refused as busy, failed: a way on, never "starting" for good. The
    // client still holds the start it sent, so closing keeps the install with its way on.
    function test_busy_read_that_fails_gives_a_way_on() {
        opened()
        refusedAsBusy()
        pass()
        compare(count("storeCurrent"), 1)
        verify(apiClient.storeRequestFails(["storeCurrent"], "Internal Server Error", undefined, { status: 500 }) !== 0)
        pass()
        compare(store.state, "failed")
        compare(store.problem, "Could not check.")
        compare(store.offers.primary, "checkAgain")
        verify(apiClient.marketplaceInstallationHasOriginalStart)
        verify(store.close())
        verify(store.unfinished)
        compare(store.offers.primary, "checkAgain")
        // "Check again": the client turns a new start away, the store reads what runs, and finds
        // nothing; its "Try again" sends the same start again.
        store.sheetOpen = true
        verify(store.act("checkAgain"))
        verify(apiClient.storeTargetsArrive(apiClient.sampleStoreTargets()) !== 0)
        pass()
        compare(count("storeStart"), 1)
        compare(count("storeCurrent"), 2)
        apiClient.storeNoInstallation()
        pass()
        compare(store.state, "failed")
        compare(store.problem, "Your server is not taking installs right now.")
        compare(store.offers.primary, "retryStart")
        var first = apiClient.lastRequest("storeStart").body.mutation_id
        verify(store.act("retryStart"))
        compare(count("storeStart"), 2)
        compare(apiClient.lastRequest("storeStart").body.mutation_id, first)
    }

    // A look of the store's page that takes the read the busy start waited for still decides.
    function test_busy_read_taken_by_a_look_still_decides() {
        opened()
        refusedAsBusy()
        for (var i = 0; i < 6 && store.own !== "starting"; ++i) {
            apiClient.turn()
        }
        compare(store.own, "starting")
        compare(count("storeCurrent"), 0)
        verify(store.lookOnce())
        compare(count("storeCurrent"), 1)
        pass()
        compare(count("storeCurrent"), 1)
        answerWith(animeView("awaiting_approval"))
        compare(store.state, "waiting")
        compare(store.operationId, otherOperation)
        compare(store.notice, "One install at a time. This one is still going.")
    }

    // A start tried again that fails says the start failed, with its "Try again".
    function test_retry_start_that_fails_says_could_not_start() {
        opened()
        verify(apiClient.storeRequestFails(["storeStart"], "Internal Server Error", undefined, { status: 500 }) !== 0)
        pass()
        compare(store.problem, "Could not start the install.")
        compare(store.offers.primary, "retryStart")
        verify(store.act("retryStart"))
        compare(count("storeStart"), 2)
        verify(apiClient.storeRequestFails(["storeStart"], "Internal Server Error", undefined, { status: 500 }) !== 0)
        pass()
        compare(store.state, "failed")
        compare(store.problem, "Could not start the install.")
        compare(store.problemLine, "Something went wrong on the server.")
        compare(store.offers.secondary, "close")
        compare(store.offers.primary, "retryStart")
        verify(store.close())
        verify(store.unfinished)
    }

    // A check that works after the checks stopped clears the notice and starts the checks again.
    function test_checks_stopped_end_at_a_good_check() {
        at("preparing")
        for (var i = 0; i < 12; ++i) {
            fire("installCheckTimer")
            verify(apiClient.storeRequestFails(["storeStatus"], "Internal Server Error", undefined, { status: 500 }) !== 0)
            pass()
        }
        verify(store.checksStopped)
        compare(store.notice, "Could not check.")
        verify(store.reopen())
        answer("preparing")
        verify(!store.checksStopped)
        compare(store.notice, "")
        verify(timer("installCheckTimer").running)
        compare(timer("installCheckTimer").interval, 1000)
    }

    // The server's conflicts on the install's routes are said in plain words; nothing was started
    // by a refused targets read, so closing lets it go.
    function test_targets_conflict_says_plain_words() {
        searched()
        store.sheetOpen = true
        verify(store.begin(request()))
        verify(apiClient.storeRequestFails(["storeTargets"],
                                           "Target choices are busy, unmanaged, changed or need recovery. Refresh before installing.",
                                           undefined, { status: 409, code: "conflict" }) !== 0)
        pass()
        compare(store.state, "failed")
        compare(store.problem, "Could not check.")
        compare(store.problemLine, "Your server is busy with another install, or the copy to install over changed. Check again in a moment.")
        verify(!apiClient.marketplaceInstallationHasOriginalStart)
        verify(store.close())
        verify(!store.unfinished)
        compare(store.kind, "")
    }
    function test_action_conflict_says_plain_words() {
        at("awaiting_approval")
        verify(store.allow())
        verify(apiClient.storeRequestFails(["storeAction"],
                                           "Action input, owner, original mutation or current operation changed. Poll the original operation before retrying.",
                                           undefined, { status: 409, code: "conflict" }) !== 0)
        pass()
        compare(store.problem, "Could not allow it.")
        compare(store.problemLine, "It changed on your server meanwhile.")
    }

    // A set's stage holds only what is shown: where it is, and where it stopped in plain words.
    function test_a_stage_holds_only_what_is_shown() {
        storeSetRunning()
        compare(Object.keys(store.stage).sort(), ["at", "of", "stageId", "stoppedLine"])
    }

    // ---- the real client's roads: a check that ends without a view, a set got from a list ----

    // A press made while the app's own check is out waits for it. When that check ends without a
    // view (the client gave up on it after its limit, or the server answered with an error), the
    // client has emptied its view: the press is let go at once with words on its own step, and
    // nothing is sent on the view that is no longer fresh.
    function test_a_press_held_through_a_check_that_ends_without_a_view_is_let_go_data() {
        return [
            { tag: "the client gave up on the check", gaveUp: true },
            { tag: "the check failed", gaveUp: false }
        ]
    }
    function test_a_press_held_through_a_check_that_ends_without_a_view_is_let_go(data) {
        at("awaiting_commit")
        compare(store.step, 4)
        verify(store.reopen())
        verify(store.turnOn())
        verify(store.owed)
        compare(store.pressKind, "activate")
        verify((data.gaveUp ? apiClient.installCheckGivesUp() : apiClient.installCheckFails()) !== 0)
        pass()
        compare(count("storeAction"), 0)
        verify(!store.owed)
        verify(!store.pressing)
        compare(store.pressKind, "")
        compare(store.state, "waiting")
        compare(store.step, 4)
        compare(store.problem, "Could not send that. Try again.")
        compare(store.offers.primary, "turnOn")
        verify(!timer("installOwedTimer").running)
    }

    // The same for a set-up held through the check: its fields are never read, so the keys stay
    // typed for the next press.
    function test_a_setup_held_through_a_check_given_up_keeps_its_keys() {
        at("awaiting_setup")
        var field = createTemporaryObject(fieldMaker, host, { key: "subtitle_service_key" })
        field.text = "k-1"
        verify(store.reopen())
        verify(store.submitKeys(function() { var values = {}; values[field.key] = field.text; field.text = ""; return values }))
        verify(store.owed)
        verify(apiClient.installCheckGivesUp() !== 0)
        pass()
        compare(count("storeAction"), 0)
        verify(!store.owed)
        compare(store.problem, "Could not send that. Try again.")
        compare(field.text, "k-1")
    }

    // A press made after a check that ended without a view, before the next one: the client
    // turns it away unsent (its view is empty). The store checks once; when the step has not
    // moved the press is said not sent, never dropped without a word.
    function test_a_press_on_the_last_good_view_after_a_failed_check_is_never_silent() {
        at("awaiting_commit")
        verify(store.reopen())
        verify(apiClient.installCheckGivesUp() !== 0)
        pass()
        verify(store.checkFailing)
        verify(store.turnOn())
        pass()
        compare(count("storeAction"), 0)
        verify(!store.pressing)
        answer("awaiting_commit")
        compare(count("storeAction"), 0)
        compare(store.state, "waiting")
        compare(store.step, 4)
        compare(store.problem, "Could not send that. Try again.")
        compare(store.offers.primary, "turnOn")
    }

    // After a check that failed, while the sheet is open, the next check goes five seconds later
    // whatever the step, a step that waits for the person too, until one works.
    function test_after_a_check_given_up_a_waiting_step_checks_again_in_five_seconds() {
        at("awaiting_approval")
        compare(store.state, "waiting")
        verify(store.reopen())
        verify(apiClient.installCheckGivesUp() !== 0)
        pass()
        verify(store.checkFailing)
        compare(store.state, "waiting")
        compare(store.step, 2)
        compare(store.notice, "Could not check. Trying again.")
        verify(timer("installCheckTimer").running)
        compare(timer("installCheckTimer").interval, 5000)
        var before = reads()
        fire("installCheckTimer")
        compare(reads(), before + 1)
        answer("awaiting_approval")
        verify(!store.checkFailing)
        compare(store.notice, "")
        verify(!timer("installCheckTimer").running)
    }

    // The checks of a waiting step stop after twelve that failed: "Could not check." with
    // "Check again".
    function test_a_waiting_step_stops_checking_after_twelve_failed_checks() {
        at("awaiting_approval")
        verify(store.reopen())
        verify(apiClient.installCheckGivesUp() !== 0)
        pass()
        for (var i = 1; i < 12; ++i) {
            verify(timer("installCheckTimer").running, "check " + i)
            fire("installCheckTimer")
            verify(apiClient.installCheckFails() !== 0)
            pass()
        }
        verify(store.checksStopped)
        compare(store.notice, "Could not check.")
        verify(!timer("installCheckTimer").running)
        var before = reads()
        fire("installCheckTimer")
        compare(reads(), before)
    }

    // Out of sight nothing is sent, and the notice does not say it is trying again; the sheet
    // opened again checks at once and says so again.
    function test_a_failed_check_out_of_sight_sends_nothing_and_says_so() {
        at("awaiting_approval")
        verify(store.reopen())
        verify(apiClient.installCheckGivesUp() !== 0)
        pass()
        verify(store.close())
        compare(store.state, "waiting")
        verify(store.checkFailing)
        compare(store.notice, "Could not check.")
        verify(!timer("installCheckTimer").running)
        store.storeInSight = true
        verify(!timer("installCheckTimer").running)
        var before = reads()
        fire("installCheckTimer")
        compare(reads(), before)
        store.sheetOpen = true
        verify(store.reopen())
        compare(reads(), before + 1)
        compare(store.notice, "Could not check. Trying again.")
    }

    // An add-on from a list that turns out, once got, to be a set (the catalogue the client read
    // after it lists it among the installed with a set's kind) carries on in the same sheet as a
    // set: its plan is asked for and shown, and one press confirms. It is never told as installed.
    function test_an_addon_from_a_list_that_is_a_set_carries_on_as_a_set() {
        var id = "standin.registry.media-starter"
        var seen = []
        store.stateChanged.connect(function() { seen.push(store.state) })
        store.sheetOpen = true
        verify(store.begin({ kind: "list", extensionId: id, releaseId: "", name: "Media starter", publisher: "",
                             version: "", downloadUrl: "https://lists.example.test/media-starter.zip", packagePath: "",
                             previewId: "" }))
        compare(store.kind, "list")
        compare(store.shownSteps, [1, 4])
        verify(apiClient.listInstallWorks(id, "Media Starter", true) !== 0)
        pass()
        compare(store.kind, "listSet")
        verify(store.isSet)
        compare(store.shownSteps, [1, 2, 3, 4])
        compare(count("plan"), 1)
        compare(endedSpy.count, 0)
        compare(seen.indexOf("installed"), -1)
        var plan = apiClient.samplePlan()
        plan.blueprint_id = id
        apiClient.storePlanArrives(plan)
        apiClient.desiredArrive([])
        pass()
        compare(store.state, "waiting")
        compare(store.step, 2)
        compare(store.marks, ["done", "wait", "todo", "todo"])
        compare(store.plan.planId, plan.plan_id)
        compare(store.offers.primary, "confirmPlan")
        verify(store.act("confirmPlan"))
        verify(!store.act("confirmPlan"))
        compare(count("planConfirm"), 1)
        compare(endedSpy.count, 0)
        compare(seen.indexOf("installed"), -1)
    }

    // A plain add-on from a list ends as before, with no plan.
    function test_a_plain_addon_from_a_list_still_ends_installed() {
        store.sheetOpen = true
        verify(store.begin({ kind: "list", extensionId: ids().torrentio, releaseId: "", name: "Torrentio", publisher: "",
                             version: "", downloadUrl: "https://lists.example.test/torrentio.zip", packagePath: "",
                             previewId: "" }))
        verify(apiClient.listInstallWorks(ids().torrentio, "Torrentio", false) !== 0)
        pass()
        compare(store.kind, "list")
        compare(store.state, "installed")
        compare(count("plan"), 0)
        compare(endedSpy.count, 1)
    }

    // An id that names a set starts as a set at once.
    function test_a_list_entry_named_as_a_set_starts_as_a_set() {
        listSetAtPlan(apiClient.samplePlan())
        compare(store.kind, "listSet")
        compare(count("plan"), 1)
        compare(endedSpy.count, 0)
    }

    // Once an install is lost, no step is marked waiting or busy.
    function test_a_lost_install_marks_no_step_waiting_or_busy_data() {
        return [
            { tag: "lost while waiting for the person", phase: "awaiting_approval", marks: ["done", "todo", "todo", "todo"] },
            { tag: "lost while a step runs", phase: "preparing", marks: ["todo", "todo", "todo", "todo"] }
        ]
    }
    function test_a_lost_install_marks_no_step_waiting_or_busy(data) {
        at(data.phase)
        if (store.state === "waiting") {
            verify(store.reopen())
        } else {
            fire("installCheckTimer")
        }
        apiClient.storeRequestFails(["storeStatus"], "Installation is unavailable or belongs to a different owner.", undefined,
                                    { status: 409, code: "conflict" })
        pass()
        apiClient.storeNoInstallation()
        pass()
        compare(store.state, "lost")
        compare(store.marks, data.marks)
    }

    // A set from a list at its plan offers "Close" beside the confirm; closing lets the plan go,
    // as closing the sheet does, so no line stays and a later install is taken.
    function test_a_set_from_a_list_at_its_plan_offers_close_and_lets_go_data() {
        return [
            { tag: "its Close", how: "close" },
            { tag: "the sheet closed", how: "sheet" }
        ]
    }
    function test_a_set_from_a_list_at_its_plan_offers_close_and_lets_go(data) {
        listSetAtPlan(apiClient.samplePlan())
        compare(store.state, "waiting")
        compare(store.offers.secondary, "close")
        compare(store.offers.primary, "confirmPlan")
        verify(data.how === "close" ? store.act("close") : store.close())
        compare(store.kind, "")
        verify(!store.unfinished)
        verify(!store.lineShown)
        compare(count("planConfirm"), 0)
        store.sheetOpen = true
        verify(store.begin({ kind: "list", extensionId: ids().torrentio, releaseId: "", name: "Torrentio", publisher: "",
                             version: "", downloadUrl: "https://lists.example.test/torrentio.zip", packagePath: "",
                             previewId: "" }))
        compare(store.kind, "list")
    }

    // Its "Open its page" at a plan that needs something closes the sheet the same way.
    function test_a_set_from_a_list_opened_on_its_page_lets_the_plan_go() {
        listSetAtPlan(apiClient.samplePlanWithConflict())
        compare(store.offers.secondary, "openItsPage")
        verify(store.act("openItsPage"))
        compare(openSpy.count, 1)
        compare(store.kind, "")
        verify(!store.lineShown)
    }

    // ---- a review that changes under the person ----

    readonly property string otherReview: "sha256:dad5000000000000000000000000000000000000000000000000000000000002"
    // The tick and the typed keys were given for what the person was shown: when the install or
    // its review changes, the tick goes off and the sheet is told to empty the key fields. A view
    // that only comes again unchanged, or the client's view emptied by a check it gave up on and
    // then sent again, changes nothing.
    function test_a_changed_review_unticks_and_asks_the_keys_emptied() {
        at("awaiting_approval")
        replacedSpy.clear()
        store.autoUpdates = true
        verify(store.reopen())
        answer("awaiting_approval")
        verify(store.autoUpdates, "the same review again keeps the tick")
        compare(replacedSpy.count, 0)
        verify(store.reopen())
        verify(apiClient.installCheckGivesUp() !== 0)
        pass()
        verify(store.autoUpdates, "a check given up on keeps the tick")
        compare(replacedSpy.count, 0)
        fire("installCheckTimer")
        answer("awaiting_approval")
        verify(store.autoUpdates, "the same review after the emptying keeps the tick")
        compare(replacedSpy.count, 0)
        verify(store.reopen())
        answer("awaiting_approval", { review_id: otherReview })
        verify(!store.autoUpdates, "a new review unticks")
        compare(replacedSpy.count, 1)
        store.autoUpdates = true
        verify(store.reopen())
        answer("awaiting_approval", { review_id: otherReview })
        verify(store.autoUpdates, "the new review again keeps the tick given for it")
        compare(replacedSpy.count, 1)
        verify(store.allow())
        compare(lastAction().body.request.automatic_updates, true)
    }

    // The session renewed: the client empties its view and the store reads the current install.
    // The same install found again changes nothing; another install found unticks and asks.
    function test_a_new_install_shown_unticks_and_asks_the_keys_emptied() {
        ownerSession("profile-1", 1)
        at("awaiting_setup")
        replacedSpy.clear()
        store.autoUpdates = true
        ownerSession("profile-1", 2)
        pass()
        compare(count("storeCurrent"), 1)
        answer("awaiting_setup")
        compare(replacedSpy.count, 0)
        verify(store.autoUpdates)
        ownerSession("profile-1", 3)
        pass()
        compare(count("storeCurrent"), 2)
        answer("awaiting_setup", { operation_id: otherOperation })
        compare(store.operationId, otherOperation)
        compare(replacedSpy.count, 1)
        verify(!store.autoUpdates)
    }

    // A press owed during a check is let go with words when that check shows a changed review: it
    // was given for what the person saw, and the tick it would send is gone.
    function test_an_owed_allow_is_let_go_when_the_review_changes() {
        at("awaiting_approval")
        store.autoUpdates = true
        verify(store.reopen())
        verify(store.allow())
        verify(store.owed)
        answer("awaiting_approval", { review_id: otherReview })
        compare(count("storeAction"), 0)
        verify(!store.owed)
        compare(store.pressKind, "")
        verify(!store.autoUpdates)
        compare(store.state, "waiting")
        compare(store.step, 2)
        compare(store.problem, "That step has moved on.")
        verify(store.allow())
        compare(count("storeAction"), 1)
        compare(lastAction().body.request.automatic_updates, false)
    }

    // ---- a set from a list that is already on the server ----

    // Opened from the store's row of a set that is got and not set up: the first step is done,
    // no package is got again, and the plan is asked for at once; then as any set from a list.
    function test_a_set_already_got_starts_at_its_plan() {
        var plan = apiClient.samplePlan()
        store.sheetOpen = true
        verify(store.begin({ kind: "listSet", extensionId: plan.blueprint_id, name: "Arr Stack", alreadyGot: true }))
        compare(store.kind, "listSet")
        compare(count("install"), 0)
        compare(count("plan"), 1)
        compare(kinds(), ["plan"])
        compare(store.state, "working")
        compare(store.step, 2)
        compare(store.marks, ["done", "busy", "todo", "todo"])
        compare(store.name, "Arr Stack")
        apiClient.storePlanArrives(plan)
        apiClient.desiredArrive([])
        pass()
        compare(store.state, "waiting")
        compare(store.step, 2)
        compare(store.marks, ["done", "wait", "todo", "todo"])
        compare(store.offers.primary, "confirmPlan")
        compare(store.offers.secondary, "close")
        verify(store.act("confirmPlan"))
        compare(count("planConfirm"), 1)
        compare(count("install"), 0)
    }

    // Its plan that fails is asked for again by "Try again", still with nothing got again.
    function test_a_set_already_got_whose_plan_fails_asks_the_plan_again() {
        var plan = apiClient.samplePlan()
        store.sheetOpen = true
        verify(store.begin({ kind: "listSet", extensionId: plan.blueprint_id, name: "Arr Stack", alreadyGot: true }))
        verify(apiClient.storeRequestFails(["plan"], "Internal Server Error", undefined, { status: 500 }) !== 0)
        pass()
        compare(store.state, "failed")
        compare(store.step, 2)
        compare(store.offers.primary, "applyPlan")
        verify(store.act("applyPlan"))
        compare(count("plan"), 2)
        compare(count("install"), 0)
    }

    // ---- the "Set it up" road and the name of an add-on from a list ----

    // The set already got, then its plan, its run and its end.
    function setAlreadyGotToTheEnd() {
        var plan = apiClient.samplePlan()
        store.sheetOpen = true
        verify(store.begin({ kind: "listSet", extensionId: plan.blueprint_id, name: "Arr Stack", alreadyGot: true }))
        verify(store.setUpOnly)
        compare(store.state, "working")
        compare(store.lineTone, "busy")
        compare(store.lineWords, "Setting up Arr Stack")
        apiClient.storePlanArrives(plan)
        apiClient.desiredArrive([])
        pass()
        compare(store.state, "waiting")
        compare(store.lineTone, "needs")
        compare(store.lineWords, "Setting up Arr Stack")
        verify(store.confirmPlan())
        apiClient.storePlanConfirmed(setRunId, "running")
        apiClient.storeRunDetailArrives(apiClient.sampleSetRun(3))
        apiClient.runsArrive([])
        apiClient.desiredArrive([])
        pass()
        compare(store.state, "working")
        compare(store.step, 3)
        compare(store.lineWords, "Setting up Arr Stack")
        fire("installSetTimer")
        // A run that ended: the four reads the client makes after it, answered.
        apiClient.storeRunDetailArrives(apiClient.sampleSetRun(9))
        apiClient.instancesArrive(apiClient.sampleInstances())
        apiClient.secretsArrive([])
        apiClient.desiredArrive([])
        apiClient.preferencesArrive({})
        pass()
        compare(store.state, "installed")
    }
    // Opened by "Set it up": nothing is installed, so the line says "Setting up" and the end says
    // it is set up. Its steps and buttons are as on every set from a list.
    function test_a_set_already_got_says_set_up_from_start_to_end() {
        setAlreadyGotToTheEnd()
        verify(store.setUpOnly)
        compare(store.blockTitle, "Arr Stack is set up.")
        compare(store.blockLine, "It shows with your other add-ons.")
        compare(store.name, "Arr Stack")
    }
    // Its plan that fails: the line says it could not be set up, in red; the row waits.
    function test_a_set_already_got_whose_plan_fails_says_could_not_set_up() {
        var plan = apiClient.samplePlan()
        store.sheetOpen = true
        verify(store.begin({ kind: "listSet", extensionId: plan.blueprint_id, name: "Arr Stack", alreadyGot: true }))
        verify(apiClient.storeRequestFails(["plan"], "Internal Server Error", undefined, { status: 500 }) !== 0)
        pass()
        compare(store.state, "failed")
        compare(store.lineTone, "bad")
        compare(store.lineWords, "Could not set up Arr Stack")
        compare(store.rowStateOf(plan.blueprint_id), "waiting")
        // Asked again, it is still the same road.
        verify(store.act("applyPlan"))
        verify(store.setUpOnly)
        compare(store.lineWords, "Setting up Arr Stack")
    }
    // The road is forgotten when the store lets the install go, and a later install from a list
    // is an install again.
    function test_the_set_up_road_does_not_stick_to_the_next_install() {
        var plan = apiClient.samplePlan()
        store.sheetOpen = true
        verify(store.begin({ kind: "listSet", extensionId: plan.blueprint_id, name: "Arr Stack", alreadyGot: true }))
        verify(store.setUpOnly)
        compare(store.lineWords, "Setting up Arr Stack")
        apiClient.storePlanArrives(plan)
        apiClient.desiredArrive([])
        pass()
        verify(store.close())
        compare(store.kind, "")
        verify(!store.setUpOnly)
        store.sheetOpen = true
        verify(store.begin({ kind: "list", extensionId: ids().torrentio, releaseId: "", name: "Torrentio", publisher: "",
                             version: "", downloadUrl: "https://lists.example.test/torrentio.zip", packagePath: "",
                             previewId: "" }))
        verify(!store.setUpOnly)
        compare(store.lineWords, "Installing Torrentio")
    }
    // An install ended and not let go, then a set already got: the road is taken from each start.
    function test_each_start_says_its_own_road() {
        setAlreadyGotToTheEnd()
        verify(store.setUpOnly)
        var plan = apiClient.samplePlan()
        verify(store.begin({ kind: "listSet", extensionId: plan.blueprint_id, releaseId: "", name: "Arr Stack",
                             publisher: "", version: "", downloadUrl: "https://lists.example.test/arr-stack.zip",
                             packagePath: "", previewId: "" }))
        verify(!store.setUpOnly)
        compare(store.lineWords, "Installing Arr Stack")
    }
    // An add-on from one of the server's lists carries only a name made from its id; once the
    // server has got it, the install takes the server's own name, as its row does.
    function test_an_addon_from_a_list_takes_the_servers_name_once_got() {
        var id = "standin.registry.media-starter"
        store.sheetOpen = true
        verify(store.begin({ kind: "list", extensionId: id, releaseId: "", name: "Media starter", publisher: "",
                             version: "", downloadUrl: "https://lists.example.test/media-starter.zip", packagePath: "",
                             previewId: "" }))
        compare(store.name, "Media starter")
        compare(store.lineWords, "Installing Media starter")
        verify(apiClient.listInstallWorks(id, "Media Starter", true) !== 0)
        pass()
        compare(store.kind, "listSet")
        compare(store.name, "Media Starter")
        compare(store.lineWords, "Installing Media Starter")
        verify(!store.setUpOnly)
    }
    function test_a_plain_addon_from_a_list_takes_the_servers_name_once_got() {
        var id = "standin.registry.subtitle-tools"
        store.sheetOpen = true
        verify(store.begin({ kind: "list", extensionId: id, releaseId: "", name: "subtitle tools", publisher: "",
                             version: "", downloadUrl: "https://lists.example.test/subtitle-tools.zip", packagePath: "",
                             previewId: "" }))
        compare(store.name, "subtitle tools")
        verify(apiClient.listInstallWorks(id, "Subtitle Tools", false) !== 0)
        pass()
        compare(store.kind, "list")
        compare(store.state, "installed")
        compare(store.name, "Subtitle Tools")
        compare(store.blockTitle, "Subtitle Tools is installed.")
        verify(!store.setUpOnly)
    }
    // An install from the store keeps the name it was pressed with.
    function test_a_store_install_keeps_the_name_it_was_pressed_with() {
        searched()
        apiClient.catalogArrives(apiClient.sampleCatalogAfterListInstall(ids().subtitleFinder, "Another name", false))
        pass()
        store.sheetOpen = true
        verify(store.begin(request()))
        compare(store.name, "Subtitle Finder")
        verify(!store.setUpOnly)
    }
}
