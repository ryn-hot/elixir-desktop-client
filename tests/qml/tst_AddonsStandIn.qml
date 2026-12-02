import QtQuick
import QtTest
import "support" as Support

// The stand-in client of the add-on pages' tests (support/AddonsClient.qml), held to the ways of
// the real C++ its head lists: each test pins one, so that the stand-in made kinder later fails
// here by itself. No key's value is ever printed: the stand-in keeps only that one was sent.
TestCase {
    id: testCase
    name: "AddonsStandIn"

    Component { id: clientMaker; Support.AddonsClient {} }

    property var client: null
    property var log: []
    property var finished: []
    readonly property var addOnSignals: ["extensionControlLoadingChanged", "extensionUninstallingChanged",
                                         "extensionsCatalogChanged", "extensionsInstancesChanged",
                                         "extensionsSecretsChanged", "extensionsPlanChanged", "extensionsRunChanged",
                                         "extensionsRunsChanged", "extensionsReconcileRunChanged",
                                         "extensionsDesiredBlueprintsChanged", "extensionsStatusSummaryChanged",
                                         "extensionControlSurfaceChanged"]

    function make() {
        client = createTemporaryObject(clientMaker, testCase)
        log = []
        finished = []
        var names = addOnSignals.concat(["authTokenChanged", "logoutCompleted"])
        names.forEach(function(name) { client[name].connect(function() { testCase.log.push(name) }) })
        client.extensionUninstalled.connect(function(id, name) { testCase.log.push("uninstalled " + id + " " + name) })
        client.extensionsRuntimeResetCompleted.connect(function(status, message) { testCase.log.push("resetCompleted " + status) })
        client.requestFailedDetailed.connect(function(endpoint, error) {
            testCase.log.push("detailed " + endpoint + " " + (error.code || "") + " " + (error.status === undefined ? "-" : error.status))
        })
        client.requestFailed.connect(function(endpoint, words) { testCase.log.push("failed " + endpoint + " " + words) })
        client.extensionControlSettingsUpdated.connect(function(id, instanceId, fieldIds) {
            testCase.log.push("settingsUpdated " + id + " " + fieldIds.join(","))
        })
        client.extensionControlActionCompleted.connect(function(id, actionId, message) {
            testCase.log.push("actionCompleted " + id + " " + actionId + " " + message)
        })
        client.extensionAccountSetupStarted.connect(function(id, instanceId, setupId, url) {
            testCase.log.push("setupStarted " + setupId)
        })
        client.extensionAccountSetupStatusReceived.connect(function(id, instanceId, setupId, completed) {
            testCase.log.push("setupStatus " + setupId + " " + completed)
        })
        client.extensionAccountSetupCompleted.connect(function(id, instanceId, setupId) { testCase.log.push("setupCompleted " + setupId) })
        client.profileSelected.connect(function(id) { testCase.log.push("profileSelected " + id) })
        client.requestFinished.connect(function(ticket, ok, result) {
            testCase.log.push("finished " + ticket)
            testCase.finished.push(JSON.parse(JSON.stringify(result)))
        })
    }
    function cleanup() {
        client = null
    }
    function only(names) {
        return log.filter(function(one) { return names.indexOf(one) >= 0 })
    }
    function addOnLog() {
        return only(addOnSignals)
    }
    function since(entry) {
        var at = log.indexOf(entry)
        return at < 0 ? [] : log.slice(at)
    }
    function resultOf(ticket) {
        for (var i = 0; i < finished.length; ++i) {
            if (finished[i].ticket === ticket) {
                return finished[i]
            }
        }
        return null
    }
    function under(calling) {
        var ticket = client.beginRequestTicket()
        calling()
        client.endRequestTicket(ticket)
        return ticket
    }
    function kindsSent() {
        return client.requests.map(function(one) { return one.kind })
    }
    function statusWith(changes) {
        var answer = client.sampleStatus()
        for (var i = 0; i < answer.items.length; ++i) {
            if (changes[answer.items[i].extensionId] !== undefined) {
                var change = changes[answer.items[i].extensionId]
                for (var key in change) {
                    answer.items[i][key] = change[key]
                }
            }
        }
        return answer
    }
    // Every slot holding something, through the client's own answers.
    function fillEverySlot() {
        client.setAddOns({
            extensionsInstalled: client.sampleCatalog().installed,
            extensionsCore: client.sampleCatalog().core_extensions,
            extensionsInstances: [{ instance_id: "i-1", extension_id: client.ids.qbittorrent }],
            extensionsSecrets: client.sampleSecrets(),
            extensionsPlan: { plan_id: "plan-1" }, extensionsPlanId: "plan-1",
            extensionsRun: { run_id: "run-1" }, extensionsRunId: "run-1",
            extensionsRuns: [{ run_id: "run-1" }],
            extensionsReconcileRun: { run_id: "run-1" },
            extensionsDesiredBlueprints: [{ blueprint_id: "b-1" }],
            extensionsStatusItems: client.sampleDegradedStatus().items,
            extensionsNeedsAttentionCount: 6,
            extensionsRuntimeStatus: client.sampleDegradedStatus().dockerRuntime,
            extensionControlSurface: client.sampleSurface(client.ids.debrid),
            extensionControlLoading: true,
            extensionUninstallingIds: [client.ids.torrentio]
        })
        log = []
    }
    function compareEveryEmpty() {
        compare(client.extensionsInstalled.length, 0)
        compare(client.extensionsCore.length, 0)
        compare(client.extensionsInstances.length, 0)
        compare(client.extensionsSecrets.length, 0)
        compare(Object.keys(client.extensionsPlan).length, 0)
        compare(client.extensionsPlanId, "")
        compare(Object.keys(client.extensionsRun).length, 0)
        compare(client.extensionsRunId, "")
        compare(client.extensionsRuns.length, 0)
        compare(Object.keys(client.extensionsReconcileRun).length, 0)
        compare(client.extensionsDesiredBlueprints.length, 0)
        compare(client.extensionsStatusItems.length, 0)
        compare(client.extensionsNeedsAttentionCount, 0)
        compare(Object.keys(client.extensionsRuntimeStatus).length, 0)
        compare(Object.keys(client.extensionControlSurface).length, 0)
        compare(client.extensionControlLoading, false)
        compare(client.extensionUninstallingIds.length, 0)
    }

    // ---------------- the samples ----------------

    function test_the_sample_add_ons() {
        make()
        var items = client.sampleStatus().items
        compare(items.length, 10)
        var byId = {}
        items.forEach(function(one) { byId[one.extensionId] = one })
        compare(byId[client.ids.debrid].statusCode, "missing_instance")
        compare(byId[client.ids.arrStack].bundleMemberCount, 4)
        compare(byId[client.ids.arrStack].optionalAddons[0].extensionId, client.ids.nzbgeek)
        compare(byId[client.ids.setupPart].kind, "blueprint")
        compare(byId[client.ids.setupPart].bundleId, client.ids.arrStack)
        compare(byId[client.ids.prowlarr].bundleId, client.ids.arrStack)
        compare(byId[client.ids.nzbget].statusCode, "provider_setup_required")
        compare(byId[client.ids.localChannels].canUninstall, true)
        compare(byId[client.ids.qbittorrent].canUninstall, false)
        compare(client.ids.localChannels.indexOf("elx:"), 0)
        // The engine unwell: every running add-on stale, and the block about the engine.
        var degraded = client.sampleDegradedStatus()
        compare(degraded.dockerRuntime.state, "degraded")
        compare(degraded.needsAttentionCount, 6)
        compare(degraded.items.filter(function(one) { return one.statusCode === "runtime_status_stale" }).length, 8)
        // The catalogue's installed add-ons, with their lines and what they provide.
        var installed = client.sampleCatalog().installed
        compare(installed.length, 10)
        var live = installed.filter(function(one) { return one.extension_id === client.ids.localChannels })[0]
        compare(live.manifest_json.provides[0].capability, "live.catalog_provider")
        compare(live.manifest_json.description, "Live TV from a channel list")
        // Each call gives fresh plain data a test may change.
        var mine = client.sampleStatus()
        mine.items.push({})
        compare(client.sampleStatus().items.length, 10)
        verify(Array.isArray(mine.items))
    }

    // ---------------- the four measured facts ----------------

    function test_status_items_are_not_an_array() {
        make()
        client.fetchExtensionStatusSummary()
        client.statusArrives(client.sampleStatus())
        var items = client.extensionsStatusItems
        verify(!Array.isArray(items), "a list in a property is not a JavaScript array")
        verify(items instanceof Array)
        compare(items.length, 10)
        verify(!Array.isArray(items[2].optionalAddons), "nor a list inside an item")
        verify(Array.isArray(items.slice()))
        verify(Array.isArray(items.filter(function() { return true })))
        compare([].concat(items).length, 10)
        client.uninstallMarketplaceExtension(client.ids.torrentio)
        verify(!Array.isArray(client.extensionUninstallingIds))
        compare(client.extensionUninstallingIds.indexOf(client.ids.torrentio), 0)
        client.fetchInstanceSecrets()
        client.secretsArrive(client.sampleSecrets())
        verify(!Array.isArray(client.extensionsSecrets))
        client.fetchExtensionControlSurface(client.ids.debrid)
        client.surfaceArrives(client.sampleSurface(client.ids.debrid))
        verify(!Array.isArray(client.extensionControlSurface.sections))
        // A signal's argument is made the same way.
        var fields = null
        client.extensionControlSettingsUpdated.connect(function(id, instanceId, fieldIds) { fields = fieldIds })
        client.updateExtensionControlSurfaceSettings(client.ids.debrid, { b: 1, a: 2 })
        client.settingsSaved(client.sampleSurface(client.ids.debrid))
        verify(!Array.isArray(fields))
        compare(fields.join(","), "a,b")
    }

    function test_each_read_gives_a_fresh_item() {
        make()
        client.fetchExtensionStatusSummary()
        client.statusArrives(client.sampleDegradedStatus())
        var items = client.extensionsStatusItems
        verify(items[0] !== items[0], "an item cannot be found again by identity")
        compare(items[0].extensionId, items[0].extensionId)
        verify(client.extensionsRuntimeStatus.affectedSubsystems[0] !== client.extensionsRuntimeStatus.affectedSubsystems[0])
        client.fetchExtensionControlSurface(client.ids.debrid)
        client.surfaceArrives(client.sampleSurface(client.ids.debrid))
        verify(client.extensionControlSurface.sections[0] !== client.extensionControlSurface.sections[0])
    }

    function test_a_write_is_lost() {
        make()
        client.fetchExtensionStatusSummary()
        client.statusArrives(client.sampleStatus())
        var item = client.extensionsStatusItems[0]
        try { item.name = "Changed" } catch (refused) {}
        compare(item.name, "Debrid", "a write into an item is lost")
        try { item.mine = true } catch (refusedToo) {}
        verify(item.mine === undefined)
        var list = client.extensionsStatusItems
        try { list.push({ extensionId: "more" }) } catch (refusedAgain) {}
        compare(list.length, 10, "a push does not make the list longer")
        compare(client.extensionsStatusItems.length, 10)
        try { client.extensionsRuntimeStatus.state = "degraded" } catch (refusedOnceMore) {}
        verify(client.extensionsRuntimeStatus.state === undefined)
    }

    function test_a_kept_item_reads_the_next_answer() {
        make()
        client.fetchExtensionStatusSummary()
        client.statusArrives(client.sampleStatus())
        var kept = client.extensionsStatusItems
        var keptItem = kept[0]
        var copied = JSON.parse(JSON.stringify(kept[0]))
        compare(keptItem.statusCode, "missing_instance")
        client.fetchExtensionStatusSummary()
        client.statusArrives(statusWith({ "elixir.modules.debrid": { statusCode: "ready", label: "Ready" } }))
        compare(keptItem.statusCode, "ready", "a kept item reads the next answer")
        compare(copied.statusCode, "missing_instance", "a copy keeps what it was")
        client.fetchExtensionStatusSummary()
        client.statusArrives({ needsAttentionCount: 0, items: [{ extensionId: "only", name: "Only" }] })
        compare(kept.length, 1, "the kept list's length is the new list's")
        compare(keptItem.extensionId, "only")
        verify(keptItem.statusCode === undefined, "nothing where the new answer has nothing")
        // So with a kept page of an add-on and a kept list of keys.
        client.fetchExtensionControlSurface(client.ids.debrid)
        client.surfaceArrives(client.sampleSurface(client.ids.debrid))
        var page = client.extensionControlSurface
        client.fetchExtensionControlSurface(client.ids.localChannels)
        client.surfaceArrives(client.sampleSurface(client.ids.localChannels))
        compare(page.name, "Local Channels")
        client.fetchInstanceSecrets()
        client.secretsArrive(client.sampleSecrets())
        var keys = client.extensionsSecrets
        client.fetchInstanceSecrets()
        client.secretsArrive([])
        compare(keys.length, 0)
    }

    // ---------------- the C++'s ways ----------------

    function test_the_same_answer_twice_tells_once() {
        make()
        client.fetchExtensionStatusSummary()
        client.statusArrives(client.sampleStatus())
        client.fetchExtensionStatusSummary()
        client.statusArrives(client.sampleStatus())
        compare(only(["extensionsStatusSummaryChanged"]).length, 1)
        // The block about the engine left out is an empty map, not a change.
        var same = client.sampleStatus()
        same.dockerRuntime = undefined
        client.fetchExtensionStatusSummary()
        client.statusArrives(same)
        compare(only(["extensionsStatusSummaryChanged"]).length, 1)
        // Only the count differs: one signal.
        var counted = client.sampleStatus()
        counted.needsAttentionCount = 2
        client.fetchExtensionStatusSummary()
        client.statusArrives(counted)
        compare(only(["extensionsStatusSummaryChanged"]).length, 2)
        compare(client.extensionsNeedsAttentionCount, 2)
        client.fetchExtensionControlSurface(client.ids.debrid)
        client.surfaceArrives(client.sampleSurface(client.ids.debrid))
        client.fetchExtensionControlSurface(client.ids.debrid)
        client.surfaceArrives(client.sampleSurface(client.ids.debrid))
        compare(only(["extensionControlSurfaceChanged"]).length, 1)
        compare(only(["extensionControlLoadingChanged"]).length, 4, "up and down for each read")
        client.fetchInstanceSecrets()
        client.secretsArrive(client.sampleSecrets())
        client.fetchInstanceSecrets()
        client.secretsArrive(client.sampleSecrets())
        compare(only(["extensionsSecretsChanged"]).length, 1)
        client.fetchExtensionInstances()
        client.instancesArrive([{ instance_id: "i-1" }])
        client.fetchExtensionInstances()
        client.instancesArrive([{ instance_id: "i-1" }])
        compare(only(["extensionsInstancesChanged"]).length, 1)
    }

    function test_an_older_status_answer_is_thrown_away() {
        // Two reads out; the newer answers first, the older after it: the older is thrown away
        // whole, says nothing, and its ticket still ends well.
        make()
        var first = under(function() { client.fetchExtensionStatusSummary() })
        var older = client.lastRequest("status").id
        var second = under(function() { client.fetchExtensionStatusSummary() })
        var newer = client.lastRequest("status").id
        client.statusArrives(statusWith({ "elixir.modules.debrid": { statusCode: "ready" } }), newer)
        client.statusArrives(client.sampleStatus(), older)
        compare(only(["extensionsStatusSummaryChanged"]).length, 1)
        compare(client.extensionsStatusItems[0].statusCode, "ready")
        compare(client.statusShownId, 2)
        client.turn()
        compare(resultOf(first).ok, true)
        compare(resultOf(second).ok, true)
        // An older answer that is not even an object is thrown away without a word too.
        client.fetchExtensionStatusSummary()
        var third = client.lastRequest("status").id
        client.fetchExtensionStatusSummary()
        client.statusArrives(client.sampleStatus())
        client.statusArrives([], third)
        compare(log.filter(function(one) { return one.indexOf("failed ") === 0 }).length, 0)

        // The older answers first: both are kept, in turn.
        make()
        client.fetchExtensionStatusSummary()
        older = client.lastRequest("status").id
        client.fetchExtensionStatusSummary()
        client.statusArrives(client.sampleStatus(), older)
        client.statusArrives(statusWith({ "elixir.modules.debrid": { statusCode: "ready" } }))
        compare(only(["extensionsStatusSummaryChanged"]).length, 2)
        compare(client.extensionsStatusItems[0].statusCode, "ready")

        // The newer one fails: the older that comes after it is kept.
        make()
        client.fetchExtensionStatusSummary()
        older = client.lastRequest("status").id
        client.fetchExtensionStatusSummary()
        client.statusFails("Internal error.")
        client.statusArrives(client.sampleStatus(), older)
        compare(only(["extensionsStatusSummaryChanged"]).length, 1)
        compare(client.extensionsStatusItems.length, 10)

        // The read the C++ sends by itself after a press is newer than a slow read of the page.
        make()
        client.fetchExtensionStatusSummary()
        var slow = client.lastRequest("status").id
        client.enableExtension(client.ids.nzbget)
        client.enableAnswers()
        client.statusArrives(statusWith({ "elixir.modules.nzbget": { statusCode: "ready" } }))
        client.statusArrives(client.sampleStatus(), slow)
        compare(client.extensionsStatusItems[9].statusCode, "ready")
    }

    function test_follow_ups_join_the_press_ticket_as_follow_up() {
        make()
        var ticket = under(function() { client.enableExtension(client.ids.nzbget) })
        compare(client.lastRequest("enable").path, "/api/v1/extensions/elixir.modules.nzbget/enable")
        compare(client.enableAnswers(), 0, "the ticket waits for what the answer started")
        compare(kindsSent(), ["enable", "catalog", "instances", "status"])
        compare(client.requests.slice(1).map(function(one) { return one.followUp }), [true, true, true])
        client.catalogArrives(client.sampleCatalog())
        client.instancesArrive([])
        compare(client.statusFails("Internal error."), ticket)
        client.turn()
        var result = resultOf(ticket)
        compare(result.ok, false)
        compare(result.requests, 4)
        compare(result.failures.length, 1)
        compare(result.failures[0].followUp, true)
        compare(result.failures[0].endpoint, "/api/v1/extensions/status-summary")

        // Turning off: the same three.
        make()
        ticket = under(function() { client.disableExtension(client.ids.qbittorrent) })
        client.disableAnswers()
        compare(kindsSent(), ["disable", "catalog", "instances", "status"])
        // Making the first copy: instances, status and that add-on's page.
        make()
        ticket = under(function() { client.createExtensionInstance(client.ids.debrid, "default", "") })
        compare(client.lastRequest("createInstance").body, { instanceName: "default" })
        client.instanceCreated()
        compare(kindsSent(), ["createInstance", "instances", "status", "controlSurface"])
        compare(client.lastRequest("controlSurface").path, "/api/v1/extensions/elixir.modules.debrid/control-surface")
        compare(client.extensionControlLoading, true)
        // Set-up tried again: the status after success and after failure alike.
        make()
        ticket = under(function() { client.retryExtensionSetup(client.ids.arrStack) })
        compare(client.lastRequest("retry").body, { extension_id: client.ids.arrStack })
        client.retryAnswers()
        compare(kindsSent(), ["retry", "status"])
        make()
        ticket = under(function() { client.retryExtensionSetup(client.ids.arrStack) })
        compare(client.retryFails("this stack's setup is already running", undefined, { status: 409, code: "conflict" }), 0)
        compare(kindsSent(), ["retry", "status"])
        compare(client.statusArrives(client.sampleStatus()), ticket)
        client.turn()
        compare(resultOf(ticket).requests, 2)
        compare(resultOf(ticket).failures[0].followUp, false)
        // Reconcile now: runs, instances, desired blueprints.
        make()
        ticket = under(function() { client.reconcileNow() })
        client.reconcileNowAnswers({ run: { run_id: "r-1" } })
        compare(kindsSent(), ["reconcileNow", "runs", "instances", "desired"])
        compare(client.lastRequest("runs").path, "/api/v1/extensions/runs?limit=20")
    }

    function test_no_follow_up_reads_after_a_save_or_an_action() {
        make()
        client.updateExtensionControlSurfaceSettings(client.ids.localChannels, { guideDays: 7 })
        client.settingsSaved(client.sampleSurface(client.ids.localChannels))
        client.invokeExtensionControlAction(client.ids.localChannels, "disconnect_live_account", ({}))
        client.actionAnswers({ success: true, message: "Disconnected.", controlSurface: client.sampleSurface(client.ids.localChannels) })
        compare(kindsSent(), ["saveSettings", "action"])
        compare(client.out.length, 0)
        compare(client.lastRequest("action").body, ({}), "no params, no body")
        client.invokeExtensionControlAction(client.ids.localChannels, "add", { name: "x" })
        compare(client.lastRequest("action").body, { params: { name: "x" } })
    }

    function test_ticket_ends_a_turn_after_its_last_answer() {
        make()
        var ticket = under(function() { client.fetchExtensionStatusSummary() })
        compare(client.statusArrives(client.sampleStatus()), ticket)
        compare(resultOf(ticket), null, "not in the same turn as the answer")
        client.turn()
        compare(resultOf(ticket).ok, true)
        compare(resultOf(ticket).requests, 1)
        // Posted, so a wait lets it through too.
        ticket = under(function() { client.fetchExtensionStatusSummary() })
        client.statusArrives(client.sampleStatus())
        tryVerify(function() { return testCase.resultOf(ticket) !== null })
    }

    function test_one_shared_slot_and_its_counter() {
        make()
        var ticket = under(function() { client.fetchExtensionControlSurface(client.ids.debrid) })
        var older = client.lastRequest("controlSurface").id
        client.fetchExtensionControlSurface(client.ids.localChannels)
        compare(client.controlRequestId, 2)
        compare(client.surfaceArrives(client.sampleSurface(client.ids.debrid), older), ticket)
        compare(only(["extensionControlSurfaceChanged"]).length, 0, "an older read's answer is thrown away")
        compare(client.extensionControlLoading, true, "and does not lower the shared flag")
        client.turn()
        compare(resultOf(ticket).ok, true, "its ticket still ends well")
        client.surfaceArrives(client.sampleSurface(client.ids.localChannels))
        compare(client.extensionControlSurface.extensionId, client.ids.localChannels)
        compare(client.extensionControlLoading, false)

        // A save whose answer is not the newest still says it was saved; the slot stays.
        log = []
        client.updateExtensionControlSurfaceSettings(client.ids.localChannels, { showEndedEvents: true, guideDays: 7 })
        var save = client.lastRequest("saveSettings").id
        compare(client.lastRequest("saveSettings").method, "PUT")
        compare(client.lastRequest("saveSettings").body, { values: { showEndedEvents: true, guideDays: 7 } })
        client.fetchExtensionControlSurface(client.ids.debrid)
        var changed = client.sampleSurface(client.ids.localChannels)
        changed.sections[1].fields[0].value = 7
        client.settingsSaved(changed, save)
        compare(only(["extensionControlSurfaceChanged"]).length, 0)
        compare(since("settingsUpdated " + client.ids.localChannels + " guideDays,showEndedEvents").length > 0, true)
        // An action whose answer is not the newest still tells its sentence.
        client.invokeExtensionControlAction(client.ids.debrid, "create_default_instance", ({}))
        var action = client.lastRequest("action").id
        client.fetchExtensionControlSurface(client.ids.localChannels)
        client.actionAnswers({ success: true, message: "Created.", controlSurface: client.sampleSurface(client.ids.debrid) }, action)
        verify(log.indexOf("actionCompleted " + client.ids.debrid + " create_default_instance Created.") >= 0)
        compare(client.extensionControlSurface.extensionId, client.ids.localChannels)
        compare(client.controlRequestId, 6)
        // The newest action's answer without a page empties the slot, as the C++ does.
        client.surfaceArrives(client.sampleSurface(client.ids.localChannels))
        client.invokeExtensionControlAction(client.ids.debrid, "create_default_instance", ({}))
        client.actionAnswers({ success: true, message: "" })
        compare(Object.keys(client.extensionControlSurface).length, 0)
    }

    function test_a_store_add_on_failure_endpoint_is_percent_encoded() {
        make()
        var id = client.ids.localChannels
        var encoded = "/api/v1/extensions/elx%3Astandinpublisheraaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa%2Fm3u-xmltv-live/control-surface"
        var ticket = under(function() { client.updateExtensionControlSurfaceSettings(id, { guideDays: 7 }) })
        compare(client.lastRequest("saveSettings").path, encoded)
        client.saveFails("Nope.")
        verify(log.indexOf("failed " + encoded + " Nope.") >= 0)
        client.turn()
        compare(resultOf(ticket).failures[0].endpoint, encoded)
        // With a copy and an action, both in the address, encoded.
        client.invokeExtensionControlActionForInstance(id, "8c88b24e-5c29-55e9-9bce-ce7a0a6a5c63", "start_live_account_setup", ({}))
        compare(client.lastRequest("action").path,
                encoded + "/actions/start_live_account_setup?instanceId=8c88b24e-5c29-55e9-9bce-ce7a0a6a5c63")
        client.startExtensionAccountSetup(id, "8c88b24e")
        compare(client.lastRequest("accountSetup").path,
                "/api/v1/extensions/elx%3Astandinpublisheraaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa%2Fm3u-xmltv-live/instances/8c88b24e/account-setup")
        // Turning on and off put the id in the address as it is (the store's add-ons never get there).
        client.enableExtension(id)
        compare(client.lastRequest("enable").path, "/api/v1/extensions/" + id + "/enable")
        // The store's removal sends the id in the body.
        client.uninstallMarketplaceExtension(id)
        compare(client.lastRequest("storeUninstall").path, "/api/v1/marketplace/installations/uninstall")
        compare(client.lastRequest("storeUninstall").body, { extension_id: id })
        // A refusal before sending names the C++'s label.
        client.fetchExtensionControlSurface("  ")
        verify(log.indexOf("failed /api/v1/extensions/:id/control-surface Extension id is required.") >= 0)
    }

    function test_uninstall_order_of_signals() {
        make()
        client.fetchExtensionsCatalog()
        client.catalogArrives(client.sampleCatalog())
        log = []
        var ticket = under(function() { client.uninstallExtension(client.ids.qbittorrent) })
        compare(log, ["extensionUninstallingChanged"], "marked before it is sent")
        compare(client.extensionUninstallingIds.indexOf(client.ids.qbittorrent), 0)
        compare(client.lastRequest("uninstall").path, "/api/v1/extensions/elixir.modules.qbittorrent/uninstall")
        compare(client.uninstallAnswers(), 0)
        compare(log, ["extensionUninstallingChanged", "extensionsCatalogChanged", "extensionUninstallingChanged",
                      "uninstalled elixir.modules.qbittorrent Torrent downloader"])
        compare(client.extensionsInstalled.filter(function(one) { return one.extension_id === "elixir.modules.qbittorrent" }).length, 0)
        compare(client.extensionUninstallingIds.length, 0)
        compare(kindsSent(), ["catalog", "uninstall", "catalog", "instances", "status"])
        // The store's removal: the same order, through its own route; its name from the catalogue.
        client.uninstallMarketplaceExtension(client.ids.torrentio)
        log = []
        client.storeUninstallAnswers()
        compare(log, ["extensionsCatalogChanged", "extensionUninstallingChanged", "uninstalled " + client.ids.torrentio + " Torrentio"])
        // A removal that failed clears the mark only; the store's also reads the status.
        make()
        client.uninstallExtension("x.unknown")
        log = []
        client.uninstallFails("extension not found", undefined, { status: 404, code: "not_found" })
        compare(log[0], "extensionUninstallingChanged")
        compare(kindsSent(), ["uninstall"])
        client.uninstallMarketplaceExtension(client.ids.torrentio)
        client.storeUninstallFails("The extension cannot be uninstalled right now: busy. Nothing was removed; try again shortly.",
                                   undefined, { status: 409, code: "marketplace_uninstall_busy" })
        compare(kindsSent(), ["uninstall", "storeUninstall", "status"])
        // A name the catalogue does not know is the id.
        make()
        client.uninstallExtension("x.unknown")
        client.uninstallAnswers()
        verify(log.indexOf("uninstalled x.unknown x.unknown") >= 0)
    }

    function test_uninstall_twice_sends_nothing() {
        make()
        client.uninstallMarketplaceExtension(client.ids.torrentio)
        log = []
        var ticket = under(function() { client.uninstallMarketplaceExtension(client.ids.torrentio) })
        var other = under(function() { client.uninstallExtension(client.ids.torrentio) })
        compare(kindsSent(), ["storeUninstall"])
        compare(log, [])
        client.turn()
        compare(resultOf(ticket).notSent, true)
        compare(resultOf(ticket).requests, 0)
        compare(resultOf(other).notSent, true)
    }

    function test_reset_completed_comes_before_follow_ups() {
        make()
        var ticket = under(function() { client.resetExtensionsRuntime() })
        compare(client.lastRequest("reset").path, "/api/v1/extensions/runtime/reset")
        compare(client.resetAnswers(client.sampleReset()), 0)
        compare(log, ["extensionsReconcileRunChanged", "resetCompleted recovered"])
        compare(kindsSent(), ["reset", "runs", "instances", "desired", "status", "reconcile"])
        compare(client.extensionsReconcileRun.run_id, "30aa05a5-5577-5173-9ad6-9a87b25bdee6")
        client.runsArrive([])
        client.instancesArrive([])
        client.desiredArrive([])
        client.statusArrives(client.sampleStatus())
        compare(client.reconcileArrives({ run: { run_id: "30aa05a5-5577-5173-9ad6-9a87b25bdee6" } }), ticket)
        client.turn()
        compare(resultOf(ticket).ok, true)
        compare(resultOf(ticket).requests, 6)
        // An answer with no run keeps the one held.
        client.resetExtensionsRuntime()
        client.resetAnswers({ status: "recovering", message: "" })
        compare(client.extensionsReconcileRun.run_id, "30aa05a5-5577-5173-9ad6-9a87b25bdee6")
        verify(log.indexOf("resetCompleted recovering") >= 0)
    }

    function test_sign_out_empties_the_add_on_slots() {
        make()
        fillEverySlot()
        client.signOut()
        compareEveryEmpty()
        // Each signal once; the cancel itself lowers the flag and clears the marks first.
        compare(addOnLog(), ["extensionControlLoadingChanged", "extensionUninstallingChanged",
                             "extensionsCatalogChanged", "extensionsInstancesChanged", "extensionsSecretsChanged",
                             "extensionsPlanChanged", "extensionsRunChanged", "extensionsRunsChanged",
                             "extensionsReconcileRunChanged", "extensionsDesiredBlueprintsChanged",
                             "extensionsStatusSummaryChanged", "extensionControlSurfaceChanged"])
    }

    // On an answer the client tells its own changes first, then sends its follow-up reads under
    // the same ticket, and the ticket ends a turn after the last of them. An add-on's page: the
    // page, then the flag lowered, then the save's or the action's own signal.
    function test_an_answer_tells_then_reads_then_ends_a_turn_later() {
        make()
        var sentAt = function() { return "sent " + kindsSent().slice(1).join(",") }
        client.extensionsReconcileRunChanged.connect(function() { testCase.log.push(sentAt()) })
        var ticket = under(function() { client.reconcileNow() })
        client.reconcileNowAnswers({ run: { run_id: "r-1" } })
        compare(only(["extensionsReconcileRunChanged", "sent "]), ["extensionsReconcileRunChanged", "sent "],
                "the run is told before any follow-up read is sent")
        compare(kindsSent(), ["reconcileNow", "runs", "instances", "desired"])
        client.runsArrive([])
        client.instancesArrive([{ instance_id: "i-1" }])
        compare(client.desiredArrive([]), ticket)
        compare(resultOf(ticket), null, "not in the turn of the last answer")
        client.turn()
        compare(resultOf(ticket).requests, 4)

        // A removal: the catalogue, the mark, the word, and only then the three reads.
        make()
        client.fetchExtensionsCatalog()
        client.catalogArrives(client.sampleCatalog())
        client.extensionUninstalled.connect(function() { testCase.log.push(sentAt()) })
        ticket = under(function() { client.uninstallExtension(client.ids.qbittorrent) })
        log = []
        compare(client.uninstallAnswers(), 0)
        compare(log.slice(0, 4), ["extensionsCatalogChanged", "extensionUninstallingChanged",
                                  "uninstalled " + client.ids.qbittorrent + " Torrent downloader", "sent uninstall"])
        compare(kindsSent(), ["catalog", "uninstall", "catalog", "instances", "status"])

        // An add-on's page: a save and an action, each answered as the newest.
        make()
        client.updateExtensionControlSurfaceSettings(client.ids.localChannels, { guideDays: 7 })
        log = []
        client.settingsSaved(client.sampleSurface(client.ids.localChannels))
        compare(log, ["extensionControlSurfaceChanged", "extensionControlLoadingChanged",
                      "settingsUpdated " + client.ids.localChannels + " guideDays"])
        client.invokeExtensionControlAction(client.ids.debrid, "create_default_instance", ({}))
        log = []
        client.actionAnswers({ success: true, message: "Created.", controlSurface: client.sampleSurface(client.ids.debrid) })
        compare(log, ["extensionControlSurfaceChanged", "extensionControlLoadingChanged",
                      "actionCompleted " + client.ids.debrid + " create_default_instance Created."])
        // A read of the page that fails: the flag lowered by its own handler, before the two signals.
        client.fetchExtensionControlSurface(client.ids.debrid)
        log = []
        client.surfaceFails("Nope.")
        compare(log[0], "extensionControlLoadingChanged")
        compare(log.length, 3)
    }

    // What each add-on slot still holds, read through the client as a page reads it: a list by
    // its length, a map by any value it still gives, the count, the two ids. The page's flag is
    // left out: here it can only be lowered by telling it (see the stand-in's head).
    function stillHeld() {
        function list(name) { return client[name].length > 0 }
        function map(name) {
            var value = client[name]
            return Object.keys(value).some(function(key) { return value[key] !== undefined && value[key] !== null })
        }
        var held = []
        var lists = ["extensionsInstalled", "extensionsAvailable", "extensionsCore", "extensionsInstances", "extensionsSecrets",
                     "extensionsPlanConflicts", "extensionsRunSteps", "extensionsRuns", "extensionsDesiredBlueprints",
                     "extensionsStatusItems", "extensionUninstallingIds"]
        var maps = ["extensionsPlan", "extensionsRun", "extensionsReconcileRun", "extensionsRuntimeStatus",
                    "extensionControlSurface"]
        lists.forEach(function(name) { if (list(name)) held.push(name) })
        maps.forEach(function(name) { if (map(name)) held.push(name) })
        if (client.extensionsNeedsAttentionCount !== 0) held.push("extensionsNeedsAttentionCount")
        if (client.extensionsPlanId !== "") held.push("extensionsPlanId")
        if (client.extensionsRunId !== "") held.push("extensionsRunId")
        return held
    }

    // clearExtensionsState empties every slot first and only then tells, in its order, so a page
    // that hears the first signal and reads any other slot already reads it empty. Held on every
    // road that empties.
    function test_every_slot_is_empty_before_the_first_signal_of_the_emptying() {
        var roads = [
            ["sign-out", function() { client.signOut() }],
            ["change of server", function() { client.changeServer("198.51.100.7:44301") }],
            ["change of profile", function() { client.selectProfile("profile-2", "") }],
            ["sign-out waiting for the server", function() { client.beginLogout() }],
            ["sign-in forgotten", function() { client.forgetSignIn() }]
        ]
        var emptyingSignals = ["extensionsCatalogChanged", "extensionsInstancesChanged", "extensionsSecretsChanged",
                               "extensionsPlanChanged", "extensionsRunChanged", "extensionsRunsChanged",
                               "extensionsReconcileRunChanged", "extensionsDesiredBlueprintsChanged",
                               "extensionsStatusSummaryChanged", "extensionControlSurfaceChanged"]
        for (var r = 0; r < roads.length; ++r) {
            make()
            fillEverySlot()
            var heard = []
            emptyingSignals.forEach(function(name) {
                client[name].connect(function() { heard.push({ name: name, held: testCase.stillHeld() }) })
            })
            roads[r][1]()
            compare(heard.map(function(one) { return one.name }), emptyingSignals, roads[r][0] + ": each told once, in the C++'s order")
            for (var h = 0; h < heard.length; ++h) {
                compare(heard[h].held, [], roads[r][0] + ": at " + heard[h].name + " every other slot already reads empty")
            }
            compareEveryEmpty()
        }
    }

    function test_empty_slots_tell_nothing() {
        make()
        client.signOut()
        compare(addOnLog(), [])
        make()
        client.setAddOns({ extensionsSecrets: client.sampleSecrets() })
        log = []
        client.signOut()
        compare(addOnLog(), ["extensionsSecretsChanged"])
    }

    function test_slots_are_emptied_before_the_token_goes() {
        var roads = [
            function() { client.signOut() },
            function() { client.changeServer("198.51.100.7:44301") },
            function() { client.forgetSignIn() }
        ]
        for (var r = 0; r < roads.length; ++r) {
            make()
            fillEverySlot()
            roads[r]()
            var order = only(addOnSignals.concat(["authTokenChanged"]))
            compare(order.length, 13, "road " + r)
            compare(order[12], "authTokenChanged", "road " + r + ": every add-on slot told before the sign-in goes")
            compare(client.authToken, "")
            compareEveryEmpty()
        }
        // The sign-in forgotten alone empties in the table's order, the flag and marks last.
        compare(order.slice(10, 12), ["extensionControlLoadingChanged", "extensionUninstallingChanged"])
        compare(client.baseUrl, "http://192.168.1.20:44301")
        // A server's address set for the first time drops nothing and empties nothing.
        make()
        client.baseUrl = ""
        fillEverySlot()
        client.changeServer("198.51.100.7:44301")
        compare(addOnLog(), [])
        compare(client.baseUrl, "http://198.51.100.7:44301")
    }

    function test_a_call_from_inside_the_emptying_is_refused_and_not_sent() {
        var roads = [
            ["Signed out.", function() { client.signOut() }],
            ["Server changed.", function() { client.changeServer("198.51.100.7:44301") }],
            ["Profile changed.", function() { client.selectProfile("profile-2", "") }],
            ["Signed out.", function() { client.forgetSignIn() }]
        ]
        for (var r = 0; r < roads.length; ++r) {
            make()
            fillEverySlot()
            var asked = []
            client.extensionsStatusSummaryChanged.connect(function() {
                asked.push(under(function() { client.fetchExtensionStatusSummary() }))
            })
            client.extensionsInstancesChanged.connect(function() { client.fetchExtensionsCatalog() })
            var before = client.requests.length
            roads[r][1]()
            compare(asked.length, 1, roads[r][0])
            compare(client.requests.filter(function(one) { return one.kind === "status" || one.kind === "catalog" }).length, 0,
                    roads[r][0] + ": nothing recorded as sent")
            compare(client.refused.length, 2)
            compare(client.refused[0].reason, roads[r][0])
            verify(log.indexOf("detailed /api/v1/extensions/status-summary auth_context_transition -") >= 0)
            verify(log.indexOf("failed /api/v1/extensions/status-summary " + roads[r][0]) >= 0)
            client.turn()
            var result = resultOf(asked[0])
            compare(result.requests, 1, "a refusal inside the send counts one request")
            compare(result.failed, 1)
            compare(result.failures[0].message, roads[r][0])
            compare(result.notSent, false)
            compare(result.ok, false)
        }
    }

    function test_a_sign_out_clears_the_marks_first_and_a_call_from_there_is_cut_off() {
        // The cancel lowers the page's flag and clears the marks with the sign-in still held and
        // before the emptying; a request sent from there goes, and is cut off with the rest.
        make()
        client.uninstallMarketplaceExtension(client.ids.torrentio)
        var asked = 0
        client.extensionUninstallingChanged.connect(function() {
            if (client.extensionUninstallingIds.length === 0 && asked === 0) {
                asked = under(function() { client.fetchExtensionStatusSummary() })
            }
        })
        client.signOut()
        compare(client.requests.filter(function(one) { return one.kind === "status" }).length, 1, "it went")
        verify(log.indexOf("failed /api/v1/extensions/status-summary Operation canceled") >= 0)
        client.turn()
        compare(resultOf(asked).cancelled, false)
        compare(resultOf(asked).failures[0].message, "Operation canceled")
    }

    function test_select_profile_empties_and_keeps_the_sign_in() {
        make()
        fillEverySlot()
        var reading = under(function() { client.fetchExtensionStatusSummary() })
        client.selectProfile("", "")
        verify(log.indexOf("failed /api/v1/profiles Profile id is required.") >= 0)
        compare(addOnLog(), [])
        client.selectProfile("profile 2", "1234")
        compareEveryEmpty()
        compare(log.indexOf("authTokenChanged"), -1, "the sign-in is left as it is")
        compare(client.authToken, "token")
        compare(client.profileSwitching, true)
        var select = client.lastRequest("selectProfile")
        compare(select.path, "/api/v1/profiles/profile%202/select")
        compare(select.body.pin, "<hidden>")
        client.turn()
        compare(resultOf(reading).cancelled, true)
        // While it is out every other call is turned away, counted, not sent.
        var refused = under(function() { client.fetchExtensionStatusSummary() })
        compare(client.requests.filter(function(one) { return one.kind === "status" }).length, 1)
        client.turn()
        compare(resultOf(refused).failures[0].message, "Profile selection is in progress.")
        compare(resultOf(refused).requests, 1)
        log = []
        client.profileSelectAnswers("token-2", "viewer")
        compare(only(["authTokenChanged", "profileSelected profile 2"]), ["authTokenChanged", "profileSelected profile 2"])
        compare(client.homeRole, "viewer")
        compare(client.profileSwitching, false)
        client.fetchExtensionStatusSummary()
        compare(client.requests.filter(function(one) { return one.kind === "status" }).length, 2)
        // A selection the server refuses ends it too.
        client.selectProfile("profile-3", "")
        client.profileSelectFails("wrong pin", undefined, { status: 403, code: "forbidden" })
        compare(client.profileSwitching, false)
    }

    function test_logout_with_a_sign_in_empties_then_waits() {
        make()
        fillEverySlot()
        client.beginLogout()
        compareEveryEmpty()
        compare(log.indexOf("authTokenChanged"), -1)
        compare(client.authToken, "token")
        compare(client.signingOut, true)
        compare(client.lastRequest("logout").path, "/api/v1/auth/logout")
        var refused = under(function() { client.fetchExtensionStatusSummary() })
        client.turn()
        compare(resultOf(refused).failures[0].message, "Sign-out is in progress.")
        compare(client.requests.filter(function(one) { return one.kind === "status" }).length, 0)
        log = []
        client.logoutAnswered()
        compare(log, ["authTokenChanged", "logoutCompleted"], "the end empties nothing more: nothing filled them")
        compare(client.signingOut, false)
        // With no sign-in it ends at once.
        make()
        client.authToken = ""
        client.beginLogout()
        compare(client.lastRequest("logout"), null)
        verify(log.indexOf("logoutCompleted") >= 0)
    }

    function test_a_request_out_at_a_sign_out_is_dropped_and_its_answer_never_comes() {
        make()
        var ticket = under(function() { client.fetchExtensionStatusSummary() })
        client.signOut()
        compare(client.statusArrives(client.sampleStatus()), 0)
        compare(client.extensionsStatusItems.length, 0)
        client.turn()
        compare(resultOf(ticket).cancelled, true)
        compare(resultOf(ticket).failed, 0)
    }

    function test_a_pre_check_counts_no_request() {
        make()
        var checks = [
            [function() { client.enableExtension(" ") }, "/api/v1/extensions/:id/enable", "Extension id is required."],
            [function() { client.disableExtension("") }, "/api/v1/extensions/:id/disable", "Extension id is required."],
            [function() { client.uninstallExtension("") }, "/api/v1/extensions/:id/uninstall", "Extension id is required."],
            [function() { client.uninstallMarketplaceExtension("") }, "/api/v1/marketplace/installations/uninstall", "Extension id is required."],
            [function() { client.retryExtensionSetup("") }, "/api/v1/extension-setup/retry", "Extension id is required."],
            [function() { client.createExtensionInstance("", "default", "") }, "/api/v1/extensions/:id/instances", "Extension id is required."],
            [function() { client.createExtensionInstance(client.ids.debrid, "default", "{not json") }, "/api/v1/extensions/:id/instances", "Config JSON is invalid."],
            [function() { client.updateSecret("", "value") }, "/api/v1/extensions/secrets/:id", "Secret id is required."],
            [function() { client.updateSecret("7a33", "   ") }, "/api/v1/extensions/secrets/:id", "Secret value is required."],
            [function() { client.deleteSecret(" ") }, "/api/v1/extensions/secrets/:id", "Secret id is required."],
            [function() { client.createInstanceSecret("", "api_key", "value") }, "/api/v1/extensions/secrets", "Scope id is required for instance/provider secrets."],
            [function() { client.invokeExtensionControlAction(client.ids.debrid, "", ({})) },
             "/api/v1/extensions/:id/control-surface/actions/:action_id", "Extension id and action id are required."],
            [function() { client.startExtensionAccountSetup(client.ids.debrid, "") },
             "/api/v1/extensions/elixir.modules.debrid/instances//account-setup", "Extension and instance ids are required."]
        ]
        for (var i = 0; i < checks.length; ++i) {
            log = []
            var ticket = under(checks[i][0])
            compare(log, ["failed " + checks[i][1] + " " + checks[i][2]], "check " + i)
            client.turn()
            var result = resultOf(ticket)
            compare(result.requests, 0, "check " + i)
            compare(result.failed, 1)
            compare(result.notSent, false)
            compare(result.ok, false)
        }
        compare(client.requests.length, 0)
        compare(client.extensionUninstallingIds.length, 0)
    }

    function test_the_store_removal_times_out_with_the_clients_own_words() {
        make()
        var ticket = under(function() { client.uninstallMarketplaceExtension(client.ids.torrentio) })
        log = []
        compare(client.storeUninstallTimedOut(), 0, "the ticket waits for the status read")
        // The call's own handler runs first (the mark, the read), then the two signals.
        compare(log, ["extensionUninstallingChanged",
                      "detailed /api/v1/marketplace/installations/uninstall timed_out 0",
                      "failed /api/v1/marketplace/installations/uninstall No answer in time."])
        compare(kindsSent(), ["storeUninstall", "status"])
        compare(client.lastRequest("status").followUp, true)
        compare(client.statusArrives(client.sampleStatus()), ticket)
        client.turn()
        var result = resultOf(ticket)
        compare(result.ok, false)
        compare(result.failures, [{ endpoint: "/api/v1/marketplace/installations/uninstall", message: "No answer in time.", followUp: false }])
        compare(client.marketplaceRemovalTimeLimitMs(), 300000)
    }

    function test_refusals_carry_the_cpp_sentences() {
        make()
        var owner = "Only the person who runs this server can do that."
        var setUp = "This server needs setting up on its own computer before this can be changed. Ask the person who runs it."
        var shop = "marketplace owner setup is ambiguous; trusted local setup is required"
        client.fetchExtensionStatusSummary()
        client.refuseNotOwner("status")
        compare(log, ["detailed /api/v1/extensions/status-summary owner_only 403",
                      "failed /api/v1/extensions/status-summary " + owner])
        log = []
        client.enableExtension(client.ids.nzbget)
        client.refuseOwnerNotTold("enable")
        compare(log, ["detailed /api/v1/extensions/elixir.modules.nzbget/enable conflict 409",
                      "failed /api/v1/extensions/elixir.modules.nzbget/enable " + setUp])
        log = []
        client.retryExtensionSetup(client.ids.arrStack)
        client.refuseOwnerNotTold("retry")
        verify(log.indexOf("failed /api/v1/extension-setup/retry " + setUp) >= 0)
        // The store's own removal is not rewritten, and its 403 is the store's own.
        log = []
        client.uninstallMarketplaceExtension(client.ids.torrentio)
        client.refuseOwnerNotTold("storeUninstall")
        verify(log.indexOf("failed /api/v1/marketplace/installations/uninstall " + shop) >= 0)
        log = []
        client.uninstallMarketplaceExtension(client.ids.torrentio)
        client.refuseNotOwner("storeUninstall")
        verify(log.indexOf("detailed /api/v1/marketplace/installations/uninstall forbidden 403") >= 0)
        verify(log.indexOf("failed /api/v1/marketplace/installations/uninstall current server owner authorization is required") >= 0)
        // Any request out, picked by its key: an add-on's page.
        log = []
        client.fetchExtensionControlSurface(client.ids.localChannels)
        client.refuseOwnerNotTold("controlSurface", client.ids.localChannels)
        verify(log.indexOf("failed " + client.lastRequest("controlSurface").path + " " + setUp) >= 0)
        compare(client.extensionControlLoading, false, "its own failure handler ran")
        // The catalogue too.
        log = []
        client.fetchExtensionsCatalog()
        client.refuseNotOwner("catalog")
        verify(log.indexOf("failed /api/v1/extensions/catalog " + owner) >= 0)
    }

    function test_a_key_is_never_kept_and_its_calls_read_the_whole_list() {
        make()
        var typed = "sk-test-not-a-real-key-31337"
        var ticket = under(function() { client.createInstanceSecret("dc3eaad6-0ec7-57cb-9180-87b3498f4bbb", "indexer.nzbgeek.api_key", typed) })
        var sent = client.lastRequest("createSecret")
        compare(sent.path, "/api/v1/extensions/secrets")
        compare(sent.body, { scope: "instance", key: "indexer.nzbgeek.api_key", value: "<hidden>", scopeId: "dc3eaad6-0ec7-57cb-9180-87b3498f4bbb" })
        compare(client.timesSent(typed), 1)
        compare(client.timesSent("another"), 0)
        verify(JSON.stringify(client.requests).indexOf(typed) < 0, "the value is nowhere in the notes")
        compare(client.secretCreated(), 0)
        compare(client.lastRequest("secrets").path, "/api/v1/extensions/secrets", "the whole list, unfiltered")
        compare(client.lastRequest("secrets").followUp, true)
        client.secretsArrive(client.sampleSecrets())
        client.turn()
        compare(resultOf(ticket).requests, 2)
        // A key already in the list is refused as the server refuses it.
        log = []
        client.createInstanceSecret("25dc0b1c-74ca-5e3b-aaf0-8bfd3984ce0b", "qbittorrent_password", typed)
        client.secretCreated()
        verify(log.indexOf("failed /api/v1/extensions/secrets secret already exists") >= 0)
        verify(log.indexOf("detailed /api/v1/extensions/secrets conflict 409") >= 0)
        // Replaced and removed: the id encoded in the address, then the whole list.
        ticket = under(function() { client.updateSecret("7a33ede5-ca9e-5aa3-b803-1802d2ef34e1", " " + typed + " ") })
        sent = client.lastRequest("updateSecret")
        compare(sent.method, "PATCH")
        compare(sent.path, "/api/v1/extensions/secrets/7a33ede5-ca9e-5aa3-b803-1802d2ef34e1")
        compare(sent.body, { value: "<hidden>" })
        compare(client.timesSent(" " + typed + " "), 1, "the value goes untrimmed")
        client.secretUpdated()
        compare(client.lastRequest("secrets").path, "/api/v1/extensions/secrets")
        client.secretsArrive(client.sampleSecrets())
        client.updateSecret("a/b c", "x")
        compare(client.lastRequest("updateSecret").path, "/api/v1/extensions/secrets/a%2Fb%20c")
        client.secretFails("secret not found", undefined, { status: 404, code: "not_found" })
        verify(log.indexOf("failed /api/v1/extensions/secrets/a%2Fb%20c secret not found") >= 0)
        client.deleteSecret("7a33ede5-ca9e-5aa3-b803-1802d2ef34e1")
        compare(client.lastRequest("deleteSecret").method, "DELETE")
        client.secretDeleted()
        compare(kindsSent().filter(function(one) { return one === "secrets" }).length, 3, "a refused key reads nothing")
        // A filtered read replaces the whole shared list.
        client.fetchInstanceSecrets("25dc0b1c-74ca-5e3b-aaf0-8bfd3984ce0b")
        compare(client.lastRequest("secrets").path, "/api/v1/extensions/secrets?scope=instance&scopeId=25dc0b1c-74ca-5e3b-aaf0-8bfd3984ce0b")
        client.secretsArrive(client.sampleSecrets().filter(function(one) { return one.scopeId === "25dc0b1c-74ca-5e3b-aaf0-8bfd3984ce0b" }))
        compare(client.extensionsSecrets.length, 2)
        verify(JSON.stringify(client.requests).indexOf(typed) < 0)
    }

    function test_account_setup_in_the_cpps_order() {
        make()
        var id = client.ids.localChannels
        var instance = "8c88b24e-5c29-55e9-9bce-ce7a0a6a5c63"
        client.startExtensionAccountSetup(id, instance)
        client.accountSetupStarts({ setupId: "s-1" })
        verify(log.indexOf("failed " + client.lastRequest("accountSetup").path + " Account setup response was incomplete.") >= 0)
        client.startExtensionAccountSetup(id, instance)
        client.accountSetupStarts({ setupId: "s-1", configureUrl: "https://accounts.example.test/connect" })
        verify(log.indexOf("setupStarted s-1") >= 0)
        client.checkExtensionAccountSetup(id, instance, "s-1")
        compare(client.lastRequest("accountSetupCheck").path, client.lastRequest("accountSetup").path + "/s-1")
        client.accountSetupChecked({ status: "pending", completed: false })
        client.checkExtensionAccountSetup(id, instance, "s-1")
        client.accountSetupChecked({ status: "completed", completed: true })
        compare(since("setupStatus s-1 false").filter(function(one) { return one.indexOf("setup") === 0 }),
                ["setupStatus s-1 false", "setupStatus s-1 true", "setupCompleted s-1"])
        log = []
        client.checkExtensionAccountSetup(id, instance, "s-1")
        client.accountSetupExpired()
        verify(log.indexOf("detailed " + client.lastRequest("accountSetupCheck").path + " account_setup_expired 410") >= 0)
        verify(log.indexOf("failed " + client.lastRequest("accountSetupCheck").path + " account setup session expired") >= 0)
        log = []
        client.checkExtensionAccountSetup(id, instance, "s-1")
        client.accountSetupGone()
        verify(log.indexOf("failed " + client.lastRequest("accountSetupCheck").path + " account setup session not found") >= 0)
    }

    // Whether the sign-in has run out, as the real client tells it: no sign-in has; no known end
    // has not; else its end against now and the margin asked for.
    function test_access_token_expired_as_the_client_tells_it() {
        make()
        verify(!client.accessTokenExpired(30), "no end known: not run out")
        client.accessTokenExpiresAt = new Date(Date.now() + 10 * 1000).toISOString()
        verify(client.accessTokenExpired(30), "ends within the margin")
        verify(!client.accessTokenExpired(0))
        client.accessTokenExpiresAt = new Date(Date.now() + 120 * 1000).toISOString()
        verify(!client.accessTokenExpired(30))
        client.accessTokenExpiresAt = "not a time"
        verify(!client.accessTokenExpired(30), "an end it cannot read counts as none")
        client.authToken = ""
        verify(client.accessTokenExpired(30), "no sign-in counts as run out")
    }

    // expireAuth: with a renewal kept it only renews, and nothing is said; without one the
    // sign-in is forgotten (the add-on slots emptied first) and authExpired is told.
    function test_expire_auth_renews_or_forgets() {
        make()
        var expired = []
        client.authExpired.connect(function(message) { expired.push(message) })
        client.hasRefreshToken = true
        client.expireAuth("Session expired. Please sign in again.")
        compare(client.authToken, "token", "the sign-in is kept while it is renewed")
        verify(client.refreshInFlight)
        compare(expired.length, 0)
        compare(client.sent("expireAuth"), 1)
        client.refreshInFlight = false
        client.hasRefreshToken = false
        client.setAddOns({ extensionsStatusItems: client.sampleStatus().items })
        log = []
        client.expireAuth("")
        compare(client.authToken, "")
        compare(expired, ["Session expired. Please sign in again."])
        verify(log.indexOf("extensionsStatusSummaryChanged") >= 0 && log.indexOf("extensionsStatusSummaryChanged") < log.indexOf("authTokenChanged"),
               "the slots are emptied before the sign-in goes")
    }

    // A 401 to a request that went out with no sign-in is that request's own failure: nothing is
    // forgotten, no add-on slot is emptied, nobody is told the sign-in ended. What counts is the
    // sign-in when the request was sent, so a sign-in that came before the answer is kept.
    function test_a_401_to_a_request_sent_with_no_sign_in_is_an_ordinary_failure() {
        make()
        var expired = []
        client.authExpired.connect(function(message) { expired.push(message) })
        client.forgetSignIn()
        var asking = under(function() { client.fetchExtensionStatusSummary() })
        log = []
        client.statusFails("missing bearer token", undefined, { status: 401, code: "unauthorized" })
        compare(log, ["detailed /api/v1/extensions/status-summary unauthorized 401",
                      "failed /api/v1/extensions/status-summary missing bearer token"])
        compare(expired, [])
        client.turn()
        compare(resultOf(asking).ok, false)

        client.fetchExtensionStatusSummary()
        client.authToken = "token-2"
        client.setAddOns({ extensionsStatusItems: client.sampleStatus().items })
        log = []
        client.statusFails("missing bearer token", undefined, { status: 401, code: "unauthorized" })
        compare(log, ["detailed /api/v1/extensions/status-summary unauthorized 401",
                      "failed /api/v1/extensions/status-summary missing bearer token"])
        compare(expired, [])
        compare(client.authToken, "token-2", "the new sign-in is kept")
        verify(client.extensionsStatusItems.length > 0, "no slot is emptied")
    }

    // A request that carried a sign-in, refused 401 with no way to renew: the server ended that
    // sign-in. The slots are emptied, then the sign-in goes, then authExpired, then the failure.
    function test_a_401_to_a_request_sent_signed_in_still_signs_out() {
        make()
        var expired = []
        client.authExpired.connect(function(message) { expired.push(message); testCase.log.push("expired") })
        client.setAddOns({ extensionsStatusItems: client.sampleStatus().items })
        client.fetchExtensionStatusSummary()
        log = []
        client.statusFails("revoked", undefined, { status: 401, code: "unauthorized" })
        compare(client.authToken, "")
        compare(expired, ["revoked"])
        compare(since("extensionsStatusSummaryChanged"), ["extensionsStatusSummaryChanged", "authTokenChanged", "expired",
                                                          "detailed /api/v1/extensions/status-summary unauthorized 401",
                                                          "failed /api/v1/extensions/status-summary revoked"])
    }

    // installExtensionSource: refused before sending with neither an address nor a file; else a
    // POST with what was given, and on its answer the catalogue, the copies and the status, read
    // by the client under the same ticket.
    function test_install_extension_source() {
        make()
        var refused = under(function() { client.installExtensionSource("  ", "") })
        client.turn()
        verify(log.indexOf("failed /api/v1/extensions/install Download URL or package path is required.") >= 0)
        compare(resultOf(refused).requests, 0)
        compare(resultOf(refused).failed, 1)
        var ticket = under(function() { client.installExtensionSource(" https://store.example.test/nzbgeek.tar ", "") })
        var request = client.lastRequest("install")
        compare(request.method, "POST")
        compare(request.path, "/api/v1/extensions/install")
        compare(JSON.stringify(request.body), JSON.stringify({ downloadUrl: "https://store.example.test/nzbgeek.tar" }))
        compare(client.installAnswers(), 0, "the ticket waits for the reads that follow")
        compare(kindsSent(), ["install", "catalog", "instances", "status"])
        compare(client.requests.filter(function(one) { return one.followUp }).length, 3)
        client.catalogArrives(client.sampleCatalog())
        client.instancesArrive(client.sampleInstances())
        client.statusArrives(client.sampleStatus())
        client.turn()
        compare(resultOf(ticket).ok, true)
        under(function() { client.installExtensionSource("", "/srv/packages/nzbgeek") })
        compare(JSON.stringify(client.lastRequest("install").body), JSON.stringify({ packagePath: "/srv/packages/nzbgeek" }))
        client.installFails("install failed", undefined, { status: 500 })
        verify(log.indexOf("failed /api/v1/extensions/install install failed") >= 0)
    }

    // An add-on from one of the server's lists got: under the press's ticket, as follow-ups and in
    // the client's order, the catalogue, the copies and the status; the catalogue's installed row
    // carries the add-on's kind, a set's as the sample catalogue's own set ("blueprint"), a plain
    // add-on's "module". The ticket ends a turn after the last of them.
    function test_a_list_install_that_works_is_followed_by_the_catalogue_with_its_kind_data() {
        return [{ tag: "a set", asSet: true, kind: "blueprint" }, { tag: "a plain add-on", asSet: false, kind: "module" }]
    }
    function test_a_list_install_that_works_is_followed_by_the_catalogue_with_its_kind(data) {
        make()
        var id = "standin.registry.media-starter"
        var sample = client.sampleCatalogAfterListInstall(id, "Media starter", data.asSet)
        var rows = sample.installed.filter(function(row) { return row.extension_id === id })
        compare(rows.length, 1)
        compare(rows[0].kind, data.kind)
        compare(rows[0].name, "Media starter")
        compare(sample.available.filter(function(row) { return row.extension_id === id }).length, 0)
        compare(sample.installed.length, client.sampleCatalog().installed.length + 1)
        var ticket = under(function() { client.installExtensionSource("https://lists.example.test/media-starter.tar", "") })
        var first = client.requests.length - 1
        compare(client.listInstallWorks(id, "Media starter", data.asSet), ticket, "the last answer posts the end")
        var sent = client.requests.slice(first)
        compare(sent.map(function(one) { return one.kind }), ["install", "catalog", "instances", "status"])
        sent.forEach(function(one) { compare(one.ticket, ticket, one.kind) })
        compare(sent.map(function(one) { return one.followUp }), [false, true, true, true])
        compare(addOnLog(), ["extensionsCatalogChanged", "extensionsInstancesChanged", "extensionsStatusSummaryChanged"])
        var found = null
        for (var i = 0; i < client.extensionsInstalled.length; ++i) {
            if (client.extensionsInstalled[i].extension_id === id) {
                found = client.extensionsInstalled[i]
            }
        }
        verify(found !== null, "the installed row is in the catalogue")
        compare(found.kind, data.kind)
        verify(log.indexOf("finished " + ticket) < 0, "not ended in the answer's own turn")
        client.turn()
        compare(resultOf(ticket).ok, true)
        compare(resultOf(ticket).requests, 4)
    }

    // ---------------- the add-on store ----------------

    // The store's signals, by short names in the log.
    readonly property var storeSignals: ({
        marketplaceSettingsChanged: "settings", marketplaceSettingsLoadingChanged: "settingsLoading",
        marketplaceSettingsSaved: "saved", marketplaceConnectionChanged: "connection",
        marketplaceSearchChanged: "search", marketplaceSearchResultsChanged: "results",
        marketplaceInstallationChanged: "install", marketplaceInstallationViewChanged: "view",
        networkProtectionChanged: "profiles", sessionStateChanged: "session"
    })
    readonly property var storeShort: ["settings", "settingsLoading", "saved", "connection", "search", "results",
                                       "install", "view"]
    readonly property string uuidPattern: "^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$"
    readonly property string retryWords: "Retry requested. Existing cleanup and protection checks must finish first."

    function makeStore() {
        make()
        for (var name in storeSignals) {
            var said = storeSignals[name]
            client[name].connect((function(word) { return function() { testCase.log.push(word) } })(said))
        }
    }
    function slog() {
        return only(storeShort)
    }
    function keysOf(map) {
        return Object.keys(map).filter(function(key) { return map[key] !== undefined })
    }
    function settingsHeld() {
        client.fetchMarketplaceSettings()
        client.storeSettingsArrive(client.sampleStoreSettings())
    }
    function searchWithCards() {
        client.startMarketplaceSearch("", [])
        client.storeSearchStarted(client.ids.queryId)
        client.storeSearchArrives(client.sampleStoreSearch(client.ids.queryId))
    }
    function targetsHeld() {
        searchWithCards()
        client.fetchMarketplaceInstallTargets(client.ids.subtitleFinder)
        client.storeTargetsArrive(client.sampleStoreTargets())
    }
    function startSubtitles() {
        client.startMarketplaceInstallation(client.ids.subtitleFinder, client.ids.subtitleRelease, "Subtitle Finder", "")
    }
    function installTo(phase, fields) {
        targetsHeld()
        startSubtitles()
        client.storeStartAnswers(client.ids.operationId)
        client.storeInstallationArrives(client.sampleInstallation(phase, fields))
    }
    function prefs() {
        var chosen = client.sampleStoreSettings().settings.preferences
        chosen.contribution = "off"
        return chosen
    }
    function cardNames() {
        var names = []
        for (var i = 0; i < client.marketplaceSearchResults.length; ++i) {
            names.push(client.marketplaceSearchResults[i].name)
        }
        return names
    }
    // Every store slot held: settings with a poll out, a connection press out, a search with cards,
    // targets, an install view and a page's check out.
    function fillStore() {
        installTo("awaiting_approval")
        settingsHeld()
        client.retryMarketplaceConnection()
        client.pollMarketplaceSettings()
        client.pollMarketplaceInstallation()
        log = []
    }
    // The store's slots that still read as held, as a page reads them. The settings' busy flag is
    // left out: its change signal is the client's own, so here it can only be lowered by telling it.
    function storeStillHeld() {
        var held = []
        if (keysOf(client.marketplaceSettings).length > 0) held.push("marketplaceSettings")
        if (client.marketplaceSettingsPolling) held.push("marketplaceSettingsPolling")
        if (client.marketplaceConnectionSaving) held.push("marketplaceConnectionSaving")
        if (client.marketplaceConnectionNotice !== "") held.push("marketplaceConnectionNotice")
        if (keysOf(client.marketplaceSearch).length > 0) held.push("marketplaceSearch")
        if (client.marketplaceSearchResults.length > 0) held.push("marketplaceSearchResults")
        if (client.marketplaceSearchLoading) held.push("marketplaceSearchLoading")
        if (client.marketplaceSearchAvailableCount !== 0) held.push("marketplaceSearchAvailableCount")
        if (keysOf(client.marketplaceInstallTargets).length > 0) held.push("marketplaceInstallTargets")
        if (keysOf(client.marketplaceDirectReference).length > 0) held.push("marketplaceDirectReference")
        if (client.marketplaceDirectReferenceLoading) held.push("marketplaceDirectReferenceLoading")
        if (keysOf(client.marketplaceInstallation).length > 0) held.push("marketplaceInstallation")
        if (client.marketplaceInstallationLoading) held.push("marketplaceInstallationLoading")
        if (client.marketplaceInstallationPolling) held.push("marketplaceInstallationPolling")
        if (client.marketplaceInstallationNotice !== "") held.push("marketplaceInstallationNotice")
        if (client.marketplaceInstallationHasOriginalStart) held.push("marketplaceInstallationHasOriginalStart")
        if (client.marketplaceInstallationHasOriginalAction) held.push("marketplaceInstallationHasOriginalAction")
        if (keysOf(client.marketplaceInstallationLastGood).length > 0) held.push("marketplaceInstallationLastGood")
        if (client.marketplaceInstallationLastGoodAt !== 0) held.push("marketplaceInstallationLastGoodAt")
        return held
    }
    // Brings the client to the point where one store request of a kind is about to go, and gives
    // the call that sends it.
    function prepare(kind) {
        switch (kind) {
        case "storeSettings": return function() { client.fetchMarketplaceSettings() }
        case "storeSave": settingsHeld(); return function() { client.saveMarketplaceSettings(testCase.prefs()) }
        case "storeProvider": settingsHeld(); return function() { client.saveMarketplaceProviderSetup(false, "") }
        case "storeRetry": return function() { client.retryMarketplaceConnection() }
        case "storeWireguard": return function() { client.saveMarketplaceWireguard("[Interface]\nPrivateKey = x") }
        case "storeSearch": return function() { client.startMarketplaceSearch("", []) }
        case "storeSearchRead":
            client.startMarketplaceSearch("", [])
            client.storeSearchStarted(client.ids.queryId)
            client.storeSearchArrives(client.sampleStoreSearch(client.ids.queryId))
            return function() { client.pollMarketplaceSearch() }
        case "storeTargets":
            searchWithCards()
            return function() { client.fetchMarketplaceInstallTargets(client.ids.subtitleFinder) }
        case "storeImport":
            return function() { client.previewMarketplaceDirectReference(JSON.stringify(client.sampleImportPublication())) }
        case "storeStart": targetsHeld(); return function() { testCase.startSubtitles() }
        case "storeCurrent": return function() { client.fetchCurrentMarketplaceInstallation() }
        case "storeStatus": installTo("awaiting_approval"); return function() { client.pollMarketplaceInstallation() }
        case "storeAction": installTo("awaiting_approval"); return function() { client.approveMarketplaceInstallation(false) }
        case "profiles": return function() { client.fetchNetworkProtectionProfiles() }
        case "plan": return function() { client.applyBlueprintPlan(client.ids.setupPart, "") }
        case "planConfirm": return function() { client.confirmExtensionsPlan("plan-1") }
        case "runDetail": return function() { client.fetchExtensionRunDetail("run-1") }
        }
        return null
    }
    readonly property var pathOf: ({
        storeSettings: "/api/v1/marketplace/settings", storeSave: "/api/v1/marketplace/settings",
        storeProvider: "/api/v1/marketplace/connection/provider", storeRetry: "/api/v1/marketplace/connection/retry",
        storeWireguard: "/api/v1/network/protection/import/wireguard", storeSearch: "/api/v1/marketplace/search",
        storeSearchRead: "/api/v1/marketplace/search/947c76cb-6c68-5db8-bb12-c9b5b1e6f95a",
        storeTargets: "/api/v1/marketplace/install/targets", storeImport: "/api/v1/marketplace/import",
        storeStart: "/api/v1/marketplace/installations", storeCurrent: "/api/v1/marketplace/installations/current",
        storeStatus: "/api/v1/marketplace/installations/3d9a9c4b-bab1-5d2d-84d5-75e8a9c612cc",
        storeAction: "/api/v1/marketplace/installations/3d9a9c4b-bab1-5d2d-84d5-75e8a9c612cc/actions",
        profiles: "/api/v1/network/protection/profiles", plan: "/api/v1/extensions/blueprints/apply",
        planConfirm: "/api/v1/extensions/plan/plan-1/confirm", runDetail: "/api/v1/extensions/runs/run-1"
    })
    readonly property var storeKinds: ["storeSettings", "storeSave", "storeProvider", "storeRetry", "storeWireguard",
                                       "storeSearch", "storeSearchRead", "storeTargets", "storeImport", "storeStart",
                                       "storeCurrent", "storeStatus", "storeAction"]

    // ---- the settings ----

    function test_store_settings_fetch_empties_then_reads() {
        makeStore()
        settingsHeld()
        log = []
        var seen = []
        client.marketplaceSettingsChanged.connect(function() {
            seen.push([testCase.keysOf(client.marketplaceSettings).length, client.requests.length, client.marketplaceSettingsLoading])
        })
        var before = client.requests.length
        var ticket = under(function() { client.fetchMarketplaceSettings() })
        compare(seen[0], [0, before, false], "emptied and told before the request is noted")
        compare(slog(), ["settings", "settingsLoading"])
        var request = client.lastRequest("storeSettings")
        compare(request.method, "GET")
        compare(request.path, "/api/v1/marketplace/settings")
        compare(request.polling, false)
        var again = under(function() { client.fetchMarketplaceSettings() })
        compare(client.requests.length, before + 1, "a fetch while one is out sends nothing")
        log = []
        client.storeSettingsArrive(client.sampleStoreSettings())
        compare(slog(), ["settingsLoading", "settings"])
        compare(client.marketplaceSettings.runtime_fresh, true)
        compare(client.marketplaceSettings.settings.revision, 7)
        compare(client.marketplaceSettingsLoading, false)
        client.turn()
        compare(resultOf(ticket).ok, true)
        compare(resultOf(ticket).requests, 1)
        compare(resultOf(again).notSent, true)
        // An answer the client does not take: its own words, and nothing held.
        var odd = client.sampleStoreSettings()
        odd.runtime_status = ""
        var refused = under(function() { client.fetchMarketplaceSettings() })
        log = []
        client.storeSettingsArrive(odd)
        compare(slog(), ["settingsLoading"], "the emptied settings lose nothing more")
        verify(log.indexOf("failed /api/v1/marketplace/settings Marketplace settings were not a supported response. Reload before editing.") >= 0)
        client.turn()
        compare(resultOf(refused).failed, 1)
        compare(keysOf(client.marketplaceSettings).length, 0)
    }

    function test_store_settings_poll_keeps_what_it_holds_and_needs_the_owner() {
        makeStore()
        settingsHeld()
        log = []
        var ticket = under(function() { client.pollMarketplaceSettings() })
        compare(slog(), ["settingsLoading"], "a poll empties nothing")
        compare(client.marketplaceSettingsPolling, true)
        compare(client.marketplaceSettings.settings.revision, 7)
        compare(client.lastRequest("storeSettings").polling, true)
        var count = client.requests.length
        client.pollMarketplaceSettings()
        compare(client.requests.length, count, "a poll while one is out sends nothing")
        client.storeSettingsArrive(client.sampleStoreSettingsFresh())
        compare(client.marketplaceSettings.settings.revision, 0)
        compare(client.marketplaceSettingsPolling, false)
        client.turn()
        compare(resultOf(ticket).ok, true)
        // Someone the client does not take for the owner, or no sign-in: nothing at all.
        client.homeRole = "viewer"
        var viewer = under(function() { client.pollMarketplaceSettings() })
        client.homeRole = "owner"
        client.authToken = ""
        var nobody = under(function() { client.pollMarketplaceSettings() })
        client.turn()
        compare(resultOf(viewer).notSent, true)
        compare(resultOf(nobody).notSent, true)
        compare(client.requests.length, count)
        // A fetch while a poll is out supersedes it: the poll's late answer is thrown away.
        client.authToken = "token"
        client.pollMarketplaceSettings()
        var poll = client.lastRequest("storeSettings")
        client.fetchMarketplaceSettings()
        var fetch = client.lastRequest("storeSettings")
        verify(poll.id !== fetch.id)
        client.storeSettingsArrive(client.sampleStoreSettings(), poll.id)
        compare(keysOf(client.marketplaceSettings).length, 0, "the poll's answer is thrown away")
        compare(client.marketplaceSettingsLoading, true)
        client.storeSettingsArrive(client.sampleStoreSettings(), fetch.id)
        compare(client.marketplaceSettings.settings.revision, 7)
    }

    function test_store_settings_lose_their_live_part_after_thirty_seconds() {
        makeStore()
        settingsHeld()
        var kept = client.marketplaceSettings
        log = []
        verify(client.settingsRunOut())
        compare(slog(), ["settings"])
        var now = client.marketplaceSettings
        compare(now.runtime_fresh, false)
        compare(now.runtime_status, "unknown")
        verify(now.runtime === undefined)
        verify(now.startup === undefined)
        verify(now.provider_setup === undefined)
        compare(now.participation_applied, false)
        compare(now.settings.revision, 7, "the saved choices stay")
        compare(kept.runtime_fresh, false, "a value kept from before reads the new answer")
        log = []
        verify(!client.settingsRunOut(), "the timer runs out once")
        compare(slog(), [])
        // A failed read loses the live part too, then lowers the flag, then the two signals.
        settingsHeld()
        client.pollMarketplaceSettings()
        log = []
        client.storeRequestFails(["storeSettings"], "Busy.", undefined, { status: 503, code: "unavailable" })
        compare(log, ["settings", "settingsLoading", "detailed /api/v1/marketplace/settings unavailable 503",
                      "failed /api/v1/marketplace/settings Busy."])
        compare(client.marketplaceSettings.runtime_fresh, false)
    }

    function test_store_settings_save_in_the_clients_order() {
        makeStore()
        settingsHeld()
        log = []
        var ticket = under(function() { client.saveMarketplaceSettings(testCase.prefs()) })
        var request = client.lastRequest("storeSave")
        compare(request.method, "PATCH")
        compare(request.path, "/api/v1/marketplace/settings")
        compare(request.body.expected_revision, 7)
        verify(new RegExp(uuidPattern).test(request.body.mutation_id))
        compare(request.body.preferences.contribution, "off")
        compare(slog(), ["settingsLoading"])
        compare(client.marketplaceSettingsPolling, false)
        var answer = client.sampleStoreSettings()
        answer.settings.revision = 8
        answer.settings.preferences = prefs()
        log = []
        client.storeSaved(answer)
        compare(slog(), ["settingsLoading", "settings", "saved"])
        client.turn()
        compare(resultOf(ticket).ok, true)
        compare(resultOf(ticket).requests, 1)
        // A save supersedes a poll that is out; the poll's answer is then thrown away.
        client.pollMarketplaceSettings()
        var poll = client.lastRequest("storeSettings")
        client.saveMarketplaceSettings(prefs())
        compare(client.lastRequest("storeSave").body.expected_revision, 8)
        client.storeSettingsArrive(client.sampleStoreSettings(), poll.id)
        compare(client.marketplaceSettings.settings.revision, 8)
        client.storeSaved(answer)
        // A save while a fetch is out sends nothing.
        client.fetchMarketplaceSettings()
        var count = client.requests.length
        client.saveMarketplaceSettings(prefs())
        compare(client.requests.length, count)
    }

    function test_a_failed_save_empties_the_settings() {
        makeStore()
        settingsHeld()
        var ticket = under(function() { client.saveMarketplaceSettings(testCase.prefs()) })
        log = []
        client.storeSaveFails("settings revision changed", undefined, { status: 409, code: "conflict" })
        compare(log, ["settingsLoading", "settings", "detailed /api/v1/marketplace/settings conflict 409",
                      "failed /api/v1/marketplace/settings settings revision changed"])
        compare(keysOf(client.marketplaceSettings).length, 0)
        client.turn()
        compare(resultOf(ticket).failed, 1)
        // An answer it does not take empties them too, in its own words.
        settingsHeld()
        client.saveMarketplaceSettings(prefs())
        var odd = client.sampleStoreSettings()
        delete odd.settings
        log = []
        client.storeSaved(odd)
        compare(slog(), ["settingsLoading", "settings"])
        verify(log.indexOf("failed /api/v1/marketplace/settings Save was not confirmed. Reload before retrying.") >= 0)
        compare(keysOf(client.marketplaceSettings).length, 0)
    }

    function test_store_save_with_the_wrong_shape_is_one_failure_and_no_request() {
        makeStore()
        var nothingHeld = under(function() { client.saveMarketplaceSettings(testCase.prefs()) })
        settingsHeld()
        var odd = prefs()
        odd.contribution = "sometimes"
        var wrong = under(function() { client.saveMarketplaceSettings(odd) })
        var paid = prefs()
        paid.paid_support_consent = true
        paid.issuer_disclosure_version = null
        var unexplained = under(function() { client.saveMarketplaceSettings(paid) })
        client.turn()
        var tickets = [nothingHeld, wrong, unexplained]
        for (var i = 0; i < tickets.length; ++i) {
            compare(resultOf(tickets[i]).requests, 0)
            compare(resultOf(tickets[i]).failed, 1)
            compare(resultOf(tickets[i]).failures[0].message,
                    "Reload valid marketplace settings and review the disclosures before saving.")
        }
        compare(client.requests.filter(function(one) { return one.kind === "storeSave" }).length, 0)
    }

    function test_store_provider_needs_fresh_settings_and_follows_with_a_poll() {
        makeStore()
        var none = under(function() { client.saveMarketplaceProviderSetup(false, "") })
        settingsHeld()
        log = []
        var shape = under(function() { client.saveMarketplaceProviderSetup(true, "another-consent") })
        compare(slog(), ["connection"])
        compare(client.marketplaceConnectionNotice, "Save marketplace choices and review current VPN consent before continuing.")
        log = []
        var ticket = under(function() { client.saveMarketplaceProviderSetup(false, "") })
        compare(slog(), ["connection"])
        compare(client.marketplaceConnectionSaving, true)
        compare(client.marketplaceConnectionNotice, "Saving VPN choice; protection is not confirmed.")
        var request = client.lastRequest("storeProvider")
        compare(request.method, "PATCH")
        compare(request.path, "/api/v1/marketplace/connection/provider")
        compare(request.body.schema_version, 1)
        compare(request.body.expected_revision, 3)
        compare(request.body.enabled, false)
        compare(request.body.consent_version, null)
        verify(new RegExp(uuidPattern).test(request.body.mutation_id))
        var answer = client.sampleStoreSettings()
        answer.provider_setup = { schema_version: 1, revision: 4, enabled: false, consent_current: false,
                                  consent_version: "elixir-marketplace-warp-v1" }
        log = []
        client.storeProviderSaved(answer)
        compare(slog(), ["settings", "connection", "settingsLoading"])
        compare(client.marketplaceConnectionSaving, false)
        compare(client.marketplaceConnectionNotice,
                "Disconnect requested. The marketplace identity is retained for reconnecting; stopped is not confirmed yet.")
        var poll = client.lastRequest("storeSettings")
        compare(poll.polling, true)
        compare(poll.followUp, true)
        compare(poll.ticket, ticket)
        client.storeSettingsArrive(client.sampleStoreSettings())
        client.turn()
        compare(resultOf(ticket).requests, 2)
        compare(resultOf(ticket).ok, true)
        compare(resultOf(none).notSent, true)
        compare(resultOf(shape).notSent, true)
        // A failure: the live part goes, the words say so, and a poll follows.
        under(function() { client.saveMarketplaceProviderSetup(true, "elixir-marketplace-warp-v1") })
        log = []
        client.storeRequestFails(["storeProvider"], "conflict", undefined, { status: 409, code: "conflict" })
        compare(slog(), ["settings", "connection", "settingsLoading"])
        compare(client.marketplaceConnectionNotice,
                "VPN choice outcome is unconfirmed. Reload before retrying; no alternate network was selected.")
        compare(client.lastRequest("storeSettings").followUp, true)
        client.storeSettingsArrive(client.sampleStoreSettings())
        // Once the live part ran out, or without the right to keys: nothing.
        client.settingsRunOut()
        var count = client.requests.length
        client.saveMarketplaceProviderSetup(false, "")
        client.storeSettingsArrive(client.sampleStoreSettings(), client.lastRequest("storeSettings").id)
        compare(client.requests.length, count)
    }

    function test_store_retry_and_the_vpn_file_follow_with_a_poll_and_keep_no_file() {
        makeStore()
        settingsHeld()
        var ticket = under(function() { client.retryMarketplaceConnection() })
        var request = client.lastRequest("storeRetry")
        compare(request.path, "/api/v1/marketplace/connection/retry")
        compare(JSON.stringify(request.body), JSON.stringify({ schema_version: 1 }))
        compare(client.marketplaceConnectionSaving, true)
        compare(client.marketplaceConnectionNotice, "Requesting a connection retry; protection is not confirmed.")
        log = []
        client.storeRetryAnswers(true)
        compare(slog(), ["connection", "settingsLoading"])
        compare(client.marketplaceConnectionNotice, retryWords)
        compare(client.lastRequest("storeSettings").followUp, true)
        client.storeSettingsArrive(client.sampleStoreSettings())
        client.turn()
        compare(resultOf(ticket).requests, 2)
        client.retryMarketplaceConnection()
        client.storeRetryAnswers(false)
        compare(client.marketplaceConnectionNotice,
                "No configured connection recovery task is running. Check the server's startup configuration.")
        client.storeSettingsArrive(client.sampleStoreSettings())
        client.retryMarketplaceConnection()
        var reads = client.requests.filter(function(one) { return one.kind === "storeSettings" }).length
        client.storeRequestFails(["storeRetry"], "x", undefined, { status: 503 })
        compare(client.marketplaceConnectionNotice, "Retry outcome is unconfirmed. No alternate network was selected.")
        compare(client.requests.filter(function(one) { return one.kind === "storeSettings" }).length, reads, "no poll follows a failure")
        // The store's own VPN file: never kept, only that it was sent.
        var file = "[Interface]\nPrivateKey = kept-out-of-notes\n"
        var vpn = under(function() { client.saveMarketplaceWireguard(file) })
        var saving = client.lastRequest("storeWireguard")
        compare(saving.method, "POST")
        compare(saving.path, "/api/v1/network/protection/import/wireguard")
        compare(saving.body.config, "<hidden>")
        compare(saving.body.profileId, "marketplace-network")
        compare(saving.body.name, "Marketplace connection")
        compare(saving.body.purpose, "marketplace_network")
        compare(saving.body.strict, true)
        compare(client.timesSent(file.trim()), 1)
        verify(JSON.stringify(client.requests).indexOf("kept-out-of-notes") < 0)
        verify(JSON.stringify(client.calls).indexOf("kept-out-of-notes") < 0)
        compare(client.marketplaceConnectionNotice, "Saving connection configuration; protection is not confirmed.")
        log = []
        client.storeWireguardSaved()
        compare(slog(), ["connection", "settingsLoading"])
        verify(client.marketplaceConnectionNotice.indexOf("Configuration saved.") === 0)
        client.storeSettingsArrive(client.sampleStoreSettings())
        client.turn()
        compare(resultOf(vpn).requests, 2)
        log = []
        var empty = under(function() { client.saveMarketplaceWireguard("   ") })
        compare(slog(), ["connection"])
        compare(client.marketplaceConnectionNotice, "Paste a bounded, dedicated WireGuard configuration.")
        client.turn()
        compare(resultOf(empty).notSent, true)
        // Without the right to keys neither goes.
        client.setCapabilities(["settings_view", "settings_manage", "extensions_manage", "server_admin"])
        var count = client.requests.length
        client.retryMarketplaceConnection()
        client.saveMarketplaceWireguard(file)
        compare(client.requests.length, count)
    }

    // ---- searching ----

    function test_a_search_clears_first_and_reads_at_once_as_a_follow_up() {
        makeStore()
        searchWithCards()
        log = []
        var seen = []
        client.marketplaceSearchChanged.connect(function() {
            seen.push(client.marketplaceSearch.phase === undefined ? "" : client.marketplaceSearch.phase)
        })
        var ticket = under(function() { client.startMarketplaceSearch("subtitle", ["movies"]) })
        compare(slog(), ["install", "results", "search", "search"])
        compare(seen, ["", "checking"])
        var request = client.lastRequest("storeSearch")
        compare(request.method, "POST")
        compare(request.path, "/api/v1/marketplace/search")
        compare(JSON.stringify(request.body), JSON.stringify({ query: { text: "subtitle", tags: ["movies"], limit: 20 } }))
        compare(client.marketplaceSearchLoading, true)
        log = []
        client.storeSearchStarted(client.ids.queryId)
        compare(slog(), ["search", "search"])
        var read = client.lastRequest("storeSearchRead")
        compare(read.path, "/api/v1/marketplace/search/" + client.ids.queryId)
        compare(read.followUp, true)
        compare(read.ticket, ticket)
        log = []
        client.storeSearchArrives(client.sampleStoreSearch(client.ids.queryId))
        compare(slog(), ["install", "results", "search"])
        compare(client.marketplaceSearchResults.length, 6)
        verify(!Array.isArray(client.marketplaceSearchResults))
        compare(client.marketplaceSearchAvailableCount, 6)
        compare(client.marketplaceSearch.phase, "ready")
        client.turn()
        compare(resultOf(ticket).ok, true)
        compare(resultOf(ticket).requests, 2)
        // A cursor and a preparation go in the body.
        makeStore()
        client.startMarketplaceSearch("", [], "page-2")
        compare(client.lastRequest("storeSearch").body.cursor, "page-2")
        makeStore()
        client.startMarketplaceSearch("", [], "", true)
        compare(client.lastRequest("storeSearch").body.prepare_catalog, true)
    }

    function test_a_search_while_one_is_out_sends_and_says_nothing() {
        makeStore()
        client.startMarketplaceSearch("", [])
        var count = client.requests.length
        log = []
        var starting = under(function() { client.startMarketplaceSearch("other", []) })
        compare(slog(), [], "not even the clearing")
        client.storeSearchStarted(client.ids.queryId)
        count = client.requests.length
        log = []
        var reading = under(function() {
            client.pollMarketplaceSearch()
            client.startMarketplaceSearch("other", [])
        })
        compare(slog(), [])
        compare(client.requests.length, count)
        client.turn()
        compare(resultOf(starting).notSent, true)
        compare(resultOf(reading).notSent, true)
    }

    function test_a_bad_search_input_fails_with_no_request_and_no_failure_signal() {
        var wordy = ""
        for (var c = 0; c < 129; ++c) wordy += "é"
        var rows = [["live with another", "", ["live", "tv"], "", false],
                    ["a tag twice", "", ["tv", "tv"], "", false],
                    ["a tag not known", "", ["music"], "", false],
                    ["four tags", "", ["anime", "movies", "tv", "live"], "", false],
                    ["text over 256 bytes", wordy, [], "", false],
                    ["a cursor of other letters", "", [], "page 2", false],
                    ["a preparation with words", "x", [], "", true]]
        for (var r = 0; r < rows.length; ++r) {
            makeStore()
            searchWithCards()
            var count = client.requests.length
            log = []
            var row = rows[r]
            var ticket = under(function() { client.startMarketplaceSearch(row[1], row[2], row[3], row[4]) })
            compare(slog(), ["install", "results", "search", "install", "search"], row[0])
            compare(client.marketplaceSearch.phase, "unavailable", row[0])
            compare(client.requests.length, count, row[0])
            compare(log.filter(function(one) { return one.indexOf("failed ") === 0 }).length, 0, row[0])
            client.turn()
            compare(resultOf(ticket).notSent, true, row[0])
        }
    }

    function test_every_search_answer_tells_the_install_signal_but_never_the_view() {
        makeStore()
        client.startMarketplaceSearch("", [])
        client.storeSearchStarted(client.ids.queryId)
        var checking = client.sampleStoreSearch(client.ids.queryId)
        checking.phase = "checking"
        client.storeSearchArrives(checking)
        client.pollMarketplaceSearch()
        client.storeSearchArrives(checking)
        client.pollMarketplaceSearch()
        client.storeSearchArrives(client.sampleStoreSearch(client.ids.queryId))
        verify(slog().filter(function(one) { return one === "install" }).length >= 4)
        compare(slog().filter(function(one) { return one === "view" }).length, 0)
    }

    function test_search_cards_keep_their_places_until_the_stores_order_is_asked_for() {
        makeStore()
        searchWithCards()
        var first = cardNames()
        var next = client.sampleStoreSearch(client.ids.queryId)
        next.results = next.results.slice(1).reverse()
        client.pollMarketplaceSearch()
        log = []
        client.storeSearchArrives(next)
        compare(slog(), ["install", "results", "search"])
        compare(cardNames(), first.slice(1), "kept cards in their places, the gone one taken out")
        compare(client.marketplaceSearchAvailableCount, 5)
        client.pollMarketplaceSearch()
        log = []
        client.storeSearchArrives(next)
        compare(slog(), ["install", "search"], "the same rows tell no change of the cards")
        log = []
        client.acceptMarketplaceSearchResults()
        compare(slog(), ["results", "search"])
        compare(cardNames(), first.slice(1).reverse())
        log = []
        client.acceptMarketplaceSearchResults()
        compare(slog(), ["search"])
        // A new card goes to the foot.
        var more = client.sampleStoreSearch(client.ids.queryId)
        more.results = [more.results[0]].concat(next.results)
        client.pollMarketplaceSearch()
        client.storeSearchArrives(more)
        compare(cardNames(), first.slice(1).reverse().concat([first[0]]))
    }

    function test_a_search_that_runs_out_is_stale_and_says_so() {
        makeStore()
        verify(!client.searchRunsOut(), "nothing to run out")
        targetsHeld()
        var kept = client.marketplaceSearchResults
        compare(client.marketplaceInstallTargets.extension_id, client.ids.subtitleFinder)
        log = []
        verify(client.searchRunsOut())
        compare(slog(), ["install", "results", "search"])
        compare(client.marketplaceSearch.phase, "stale")
        compare(client.marketplaceSearchResults.length, 0)
        compare(kept.length, 0, "a kept list reads the new answer")
        compare(client.marketplaceSearchAvailableCount, 0)
        compare(keysOf(client.marketplaceInstallTargets).length, 0)
        log = []
        client.acceptMarketplaceSearchResults()
        compare(slog(), ["results", "search"])
        // A refused search lives too, and runs out the same way.
        client.startMarketplaceSearch("", ["tv", "tv"])
        compare(client.marketplaceSearch.phase, "unavailable")
        verify(client.searchRunsOut())
        compare(client.marketplaceSearch.phase, "stale")
    }

    // ---- installing ----

    function test_targets_need_a_fresh_card_and_a_failed_one_empties_the_view() {
        makeStore()
        log = []
        var refused = under(function() { client.fetchMarketplaceInstallTargets(client.ids.subtitleFinder) })
        compare(slog(), ["install", "view"])
        compare(client.marketplaceInstallationNotice, "Search again and choose a checked listing before inspecting installation targets.")
        client.turn()
        compare(resultOf(refused).notSent, true)
        searchWithCards()
        log = []
        var ticket = under(function() { client.fetchMarketplaceInstallTargets(client.ids.subtitleFinder) })
        compare(slog(), ["install", "view"])
        var request = client.lastRequest("storeTargets")
        compare(request.path, "/api/v1/marketplace/install/targets")
        compare(JSON.stringify(request.body), JSON.stringify({ schema_version: 1, extension_id: client.ids.subtitleFinder }))
        compare(client.marketplaceInstallationLoading, true)
        compare(client.marketplaceInstallationPolling, false, "a targets read is never the app's own check")
        compare(client.marketplaceInstallationNotice, "")
        log = []
        client.storeTargetsArrive(client.sampleStoreTargets())
        compare(slog(), ["install", "view"])
        compare(client.marketplaceInstallTargets.review_available, true)
        client.turn()
        compare(resultOf(ticket).ok, true)
        // A cursor of the wrong shape, an answer it does not take.
        client.fetchMarketplaceInstallTargets(client.ids.subtitleFinder, { after: 1 })
        compare(client.marketplaceInstallationNotice, "Search again and choose a checked listing before inspecting installation targets.")
        client.fetchMarketplaceInstallTargets(client.ids.subtitleFinder)
        client.storeTargetsArrive({ schema_version: 1 })
        compare(client.marketplaceInstallationNotice, "Installation targets were not supported. Refresh before choosing a target.")
        // A failed one empties the view and keeps the last good one.
        makeStore()
        installTo("awaiting_approval")
        client.fetchMarketplaceInstallTargets(client.ids.subtitleFinder)
        client.storeRequestFails(["storeTargets"], "nope", undefined, { status: 500 })
        compare(keysOf(client.marketplaceInstallation).length, 0)
        compare(client.marketplaceInstallationNotice, "Target checks were not confirmed. No installation was requested.")
        compare(client.marketplaceInstallationLastGood.operation_id, client.ids.operationId)
    }

    function test_an_install_start_empties_the_last_good_view_and_follows_with_a_read() {
        makeStore()
        installTo("activated")
        compare(client.marketplaceInstallationLastGood.phase, "activated")
        var seen = []
        client.marketplaceInstallationChanged.connect(function() {
            seen.push(testCase.keysOf(client.marketplaceInstallationLastGood).length + "/" + client.marketplaceInstallationLastGoodAt)
        })
        var ticket = under(function() { testCase.startSubtitles() })
        compare(seen[0], "0/0")
        var start = client.lastRequest("storeStart")
        compare(start.method, "POST")
        compare(start.path, "/api/v1/marketplace/installations")
        compare(start.body.schema_version, 1)
        compare(start.body.query_id, client.ids.queryId)
        compare(start.body.extension_id, client.ids.subtitleFinder)
        compare(start.body.release_id, client.ids.subtitleRelease)
        compare(JSON.stringify(start.body.target), JSON.stringify({ kind: "new", name: "Subtitle Finder" }))
        compare(start.body.expected_revision, 0)
        compare(JSON.stringify(start.body.controls), JSON.stringify({ kind: "absent" }))
        verify(new RegExp(uuidPattern).test(start.body.mutation_id))
        compare(client.marketplaceInstallationHasOriginalStart, true)
        client.storeStartAnswers(client.ids.operationId)
        var read = client.lastRequest("storeStatus")
        compare(read.path, "/api/v1/marketplace/installations/" + client.ids.operationId)
        compare(read.followUp, true)
        compare(read.ticket, ticket)
        compare(client.marketplaceInstallationPolling, false)
        client.storeInstallationArrives(client.sampleInstallation("awaiting_approval"))
        client.turn()
        compare(resultOf(ticket).ok, true)
        compare(resultOf(ticket).requests, 2)
        startSubtitles()
        compare(client.marketplaceInstallationNotice, "Check or retry the original installation before starting another request.")
        client.homeRole = "viewer"
        startSubtitles()
        compare(client.marketplaceInstallationNotice, "Only the current server owner can manage an installation.")
        // An acknowledgement it does not take.
        makeStore()
        targetsHeld()
        startSubtitles()
        client.storeStartAnswers("not-an-id")
        compare(client.marketplaceInstallationNotice, "Start acknowledgement was not supported. Check the original operation before retrying.")
    }

    function test_an_install_read_tells_the_view_twice() {
        makeStore()
        installTo("awaiting_approval")
        log = []
        client.pollMarketplaceInstallation()
        compare(slog(), ["install", "view"])
        client.storeInstallationArrives(client.sampleInstallation("awaiting_approval"))
        compare(slog(), ["install", "view", "install", "view"])
        // The same words twice tell the view once.
        log = []
        startSubtitles()
        startSubtitles()
        compare(slog(), ["install", "view", "install"])
    }

    function test_a_failed_check_keeps_the_last_good_view_with_its_time() {
        makeStore()
        compare(client.marketplaceInstallationLastGoodAt, 0)
        compare(keysOf(client.marketplaceInstallationLastGood).length, 0)
        var before = Date.now()
        installTo("awaiting_approval")
        var after = Date.now()
        var at = client.marketplaceInstallationLastGoodAt
        verify(at >= before && at <= after)
        compare(at, Math.floor(at), "a whole number of milliseconds")
        client.pollMarketplaceInstallation()
        log = []
        client.storeRequestFails(["storeStatus"], "boom", undefined, { status: 500 })
        compare(log, ["install", "view", "detailed " + pathOf.storeStatus + "  500", "failed " + pathOf.storeStatus + " boom"])
        compare(keysOf(client.marketplaceInstallation).length, 0)
        compare(client.marketplaceInstallationNotice, "Installation status was not confirmed. The server operation may still be running.")
        compare(client.marketplaceInstallationLastGood.phase, "awaiting_approval")
        compare(client.marketplaceInstallationLastGoodAt, at)
        client.pollMarketplaceInstallation()
        var odd = client.sampleInstallation("awaiting_setup")
        odd.extra = true
        client.storeInstallationArrives(odd)
        compare(client.marketplaceInstallationNotice, "Installation status was not supported. Retry the original operation.")
        compare(client.marketplaceInstallationLastGood.phase, "awaiting_approval")
        client.pollMarketplaceInstallation()
        client.storeInstallationArrives(client.sampleInstallation("awaiting_setup"))
        compare(client.marketplaceInstallationLastGood.phase, "awaiting_setup")
        verify(client.marketplaceInstallationLastGoodAt >= at)
    }

    function test_current_with_no_install_empties_the_last_good_view() {
        makeStore()
        installTo("awaiting_approval")
        client.fetchCurrentMarketplaceInstallation()
        compare(client.lastRequest("storeCurrent").path, "/api/v1/marketplace/installations/current")
        log = []
        client.storeNoInstallation()
        compare(slog(), ["install", "view"])
        compare(keysOf(client.marketplaceInstallation).length, 0)
        compare(keysOf(client.marketplaceInstallationLastGood).length, 0)
        compare(client.marketplaceInstallationLastGoodAt, 0)
        client.fetchCurrentMarketplaceInstallation()
        client.storeInstallationArrives(client.sampleInstallation("awaiting_setup"))
        compare(client.marketplaceInstallation.phase, "awaiting_setup")
        compare(client.marketplaceInstallationLastGood.phase, "awaiting_setup")
        compare(client.marketplaceInstallationHasOriginalStart, true, "the start the server tells is taken")
        client.fetchCurrentMarketplaceInstallation()
        client.succeed(client.lastRequest("storeCurrent"), { operation: null })
        compare(client.marketplaceInstallationNotice, "Current installation response was not supported.")
        compare(client.marketplaceInstallationLastGood.phase, "awaiting_setup")
    }

    function test_an_action_echoes_its_number_and_kind_or_is_not_taken() {
        makeStore()
        installTo("awaiting_approval")
        var ticket = under(function() { client.approveMarketplaceInstallation(true) })
        var action = client.lastRequest("storeAction")
        compare(action.path, pathOf.storeAction)
        compare(action.body.schema_version, 1)
        compare(action.body.request.action, "approve")
        compare(action.body.request.review_id, client.sampleInstallation("awaiting_approval").review_id)
        compare(action.body.request.expected_revision, 0)
        compare(action.body.request.automatic_updates, true)
        verify(new RegExp(uuidPattern).test(action.body.request.mutation_id))
        compare(action.action, "approve")
        compare(action.mutationId, action.body.request.mutation_id)
        compare(client.marketplaceInstallation.available_actions.length, 0, "the offered actions emptied before it goes")
        compare(client.marketplaceInstallationHasOriginalAction, true)
        log = []
        client.storeActionAnswers()
        compare(slog(), ["install", "view", "install", "view"])
        var read = client.lastRequest("storeStatus")
        compare(read.followUp, true)
        compare(read.ticket, ticket)
        client.storeInstallationArrives(client.sampleInstallation("awaiting_setup", { cancellation_request_id: "5b7f0b1a-9f2c-4c55-8a51-0a4ec1f0c001" }))
        client.turn()
        compare(resultOf(ticket).ok, true)
        compare(resultOf(ticket).requests, 2)
        client.cancelMarketplaceInstallation()
        compare(client.lastRequest("storeAction").mutationId, "5b7f0b1a-9f2c-4c55-8a51-0a4ec1f0c001", "the server's own number")
        client.storeActionAnswersWith({ schema_version: 1, operation_id: client.ids.operationId,
                                        receipt: { request_id: "5b7f0b1a-9f2c-4c55-8a51-0a4ec1f0c002", kind: "cancel", status: "queued" } })
        compare(client.marketplaceInstallationNotice, "Action acknowledgement was not supported. Check the original operation before retrying.")
        compare(keysOf(client.marketplaceInstallation).length, 0)
        client.pollMarketplaceInstallation()
        client.storeInstallationArrives(client.sampleInstallation("awaiting_setup"))
        client.cancelMarketplaceInstallation()
        client.storeRequestFails(["storeAction"], "x", undefined, { status: 503 })
        compare(client.marketplaceInstallationNotice, "Action was not confirmed. Check status or retry the original request; it may already have been handled.")
        compare(client.marketplaceInstallation.available_actions.length, 0, "they stay emptied until a read")
        // An action not offered.
        client.activateMarketplaceInstallation()
        compare(client.marketplaceInstallationNotice, "This action is not currently available. Poll the original operation.")
    }

    function rejectedSetUp(number) {
        return client.sampleInstallation("awaiting_setup", { latest_action: { request_id: number, kind: "setup", status: "rejected" } })
    }
    function setUpOnce(value) {
        client.submitMarketplaceInstallationSetup({ subtitle_service_key: value })
        return client.lastRequest("storeAction").mutationId
    }
    function test_a_set_up_with_other_values_gets_a_new_number_and_the_same_values_keep_it() {
        makeStore()
        installTo("awaiting_setup")
        // The first answered, the status says it was refused.
        var n1 = setUpOnce("one")
        client.storeActionAnswers()
        client.storeInstallationArrives(rejectedSetUp(n1))
        var n2 = setUpOnce("one")
        compare(n2, n1, "the very same values keep their number")
        client.storeActionAnswers()
        client.storeInstallationArrives(rejectedSetUp(n2))
        var n3 = setUpOnce("two")
        verify(n3 !== n1, "other values go under a new number")
        client.storeActionAnswers()
        client.storeInstallationArrives(rejectedSetUp(n3))
        var n4 = setUpOnce("one")
        verify(n4 !== n1 && n4 !== n3, "compared with the last set-up sent")
        client.storeActionAnswers()
        client.storeInstallationArrives(rejectedSetUp(n4))
        // The first's answer lost; the status still offers the set-up.
        var n5 = setUpOnce("three")
        client.storeRequestFails(["storeAction"], "unavailable", undefined, { status: 503 })
        client.pollMarketplaceInstallation()
        client.storeInstallationArrives(client.sampleInstallation("awaiting_setup"))
        var n6 = setUpOnce("three")
        compare(n6, n5)
        client.storeRequestFails(["storeAction"], "unavailable", undefined, { status: 503 })
        client.pollMarketplaceInstallation()
        client.storeInstallationArrives(client.sampleInstallation("awaiting_setup"))
        var n7 = setUpOnce("four")
        verify(n7 !== n5)
        compare(client.requests.filter(function(one) { return one.kind === "storeAction" }).length, 7)
        client.storeActionAnswers()
        client.storeInstallationArrives(rejectedSetUp(n7))
        client.retryMarketplaceInstallationAction()
        compare(client.marketplaceInstallationNotice,
                "Check status, or re-enter the exact original setup values to retry. Secret values are not cached.")
    }

    function test_a_set_up_value_is_never_kept() {
        makeStore()
        installTo("awaiting_setup")
        var secret = "do-not-keep-this-key-123"
        client.submitMarketplaceInstallationSetup({ subtitle_service_key: secret })
        compare(client.timesSent(secret), 1)
        var request = client.lastRequest("storeAction")
        compare(JSON.stringify(request.body.request.credentials),
                JSON.stringify([{ operation: "set", key: "subtitle_service_key", value: "<hidden>", rotatable: false }]))
        var everything = JSON.stringify([client.requests, client.calls, client.marketplaceInstallation,
                                         client.marketplaceInstallationLastGood, client.marketplaceHeld])
        verify(everything.indexOf(secret) < 0)
        client.storeActionAnswers()
        client.storeInstallationArrives(client.sampleInstallation("awaiting_setup"))
        client.submitMarketplaceInstallationSetup({ subtitle_service_key: null })
        compare(JSON.stringify(client.lastRequest("storeAction").body.request.credentials),
                JSON.stringify([{ operation: "remove", key: "subtitle_service_key" }]))
        client.storeActionAnswers()
        client.storeInstallationArrives(client.sampleInstallation("awaiting_setup"))
        var count = client.requests.length
        client.submitMarketplaceInstallationSetup({ another_key: "x" })
        compare(client.marketplaceInstallationNotice, "A setup key is outside the original permission review.")
        compare(client.requests.length, count)
    }

    function test_a_read_a_page_asks_for_raises_polling_and_a_follow_up_does_not() {
        makeStore()
        var at = []
        client.marketplaceInstallationViewChanged.connect(function() {
            at.push(client.marketplaceInstallationLoading + "/" + client.marketplaceInstallationPolling)
        })
        targetsHeld()
        at = []
        startSubtitles()
        client.storeStartAnswers(client.ids.operationId)
        client.storeInstallationArrives(client.sampleInstallation("awaiting_approval"))
        compare(at, ["true/false", "false/false", "true/false", "false/false"], "a start and its follow-up read")
        at = []
        client.pollMarketplaceInstallation()
        client.storeInstallationArrives(client.sampleInstallation("awaiting_approval"))
        compare(at, ["true/true", "false/false"], "a poll")
        at = []
        client.fetchCurrentMarketplaceInstallation()
        client.storeInstallationArrives(client.sampleInstallation("awaiting_approval"))
        compare(at, ["true/true", "false/false"], "a read of the current install")
        at = []
        client.approveMarketplaceInstallation(false)
        client.storeActionAnswers()
        client.storeInstallationArrives(client.sampleInstallation("awaiting_setup"))
        compare(at, ["true/false", "false/false", "true/false", "false/false"], "a decision and its follow-up read")
    }

    function test_polling_goes_down_before_the_failure_signals() {
        makeStore()
        installTo("awaiting_approval")
        var at = []
        client.requestFailedDetailed.connect(function() {
            at.push(client.marketplaceInstallationLoading + "/" + client.marketplaceInstallationPolling)
        })
        client.pollMarketplaceInstallation()
        client.storeRequestFails(["storeStatus"], "boom", undefined, { status: 500 })
        client.pollMarketplaceInstallation()
        client.storeTimedOut("storeStatus")
        compare(at, ["false/false", "false/false"])
        // An answer it does not take: no failure signal, and the view told with the flag down.
        var view = []
        client.marketplaceInstallationViewChanged.connect(function() { view.push(client.marketplaceInstallationPolling) })
        client.pollMarketplaceInstallation()
        var odd = client.sampleInstallation("awaiting_approval")
        odd.extra = 1
        client.storeInstallationArrives(odd)
        compare(view, [true, false])
        compare(at.length, 2)
    }

    function test_a_press_during_a_check_is_dropped_by_the_client_as_today() {
        makeStore()
        installTo("awaiting_approval")
        client.pollMarketplaceInstallation()
        var count = client.requests.length
        var presses = [function() { client.approveMarketplaceInstallation(false) },
                       function() { client.cancelMarketplaceInstallation() },
                       function() { client.activateMarketplaceInstallation() },
                       function() { client.retryMarketplaceInstallationStage() },
                       function() { client.retryMarketplaceInstallationAction() },
                       function() { client.retryMarketplaceInstallationStart() },
                       function() { client.fetchMarketplaceInstallTargets(client.ids.subtitleFinder) },
                       function() { client.pollMarketplaceInstallation() },
                       function() { client.fetchCurrentMarketplaceInstallation() }]
        var tickets = presses.map(function(press) { return testCase.under(press) })
        compare(client.requests.length, count)
        compare(client.marketplaceInstallationPolling, true)
        compare(client.marketplaceInstallationNotice, "")
        var setUp = under(function() { client.submitMarketplaceInstallationSetup({ subtitle_service_key: "x" }) })
        compare(client.marketplaceInstallationNotice, "Setup is not available. Poll the original operation.")
        compare(client.timesSent("x"), 0)
        client.turn()
        tickets.concat([setUp]).forEach(function(ticket) { compare(testCase.resultOf(ticket).notSent, true) })
        client.storeInstallationArrives(client.sampleInstallation("awaiting_approval"))
        client.approveMarketplaceInstallation(false)
        compare(client.requests.length, count + 1, "once the check is over the press goes")
    }

    function test_polling_goes_down_in_the_emptying() {
        makeStore()
        installTo("awaiting_approval")
        client.pollMarketplaceInstallation()
        var at = []
        client.marketplaceInstallationChanged.connect(function() {
            at.push(client.marketplaceInstallationLoading + "/" + client.marketplaceInstallationPolling)
        })
        client.signOut()
        compare(at[0], "false/false")
        compare(client.storeInstallationArrives(client.sampleInstallation("awaiting_approval")), 0, "the late answer never comes")
        compare(keysOf(client.marketplaceInstallation).length, 0)
    }

    // A read of the install that the client gives up on at its own limit, or that fails with an
    // error of the server: the request's own failure handler first (the view and the targets
    // emptied, the install's id kept, both flags down, the notice), told as one install change
    // and one view change; then the two failure signals; then, a turn later and only then, the end
    // of its ticket. A press made during the read was turned away by the client and sends nothing.
    function test_an_install_check_that_ends_without_a_view_in_the_clients_order_data() {
        return [{ tag: "a page's check, given up at the limit", read: "poll", how: "givesUp" },
                { tag: "a page's check, a server error", read: "poll", how: "fails" },
                { tag: "a check of the current install, given up at the limit", read: "current", how: "givesUp" },
                { tag: "a check of the current install, a server error", read: "current", how: "fails" },
                { tag: "the read after a decision, given up at the limit", read: "afterDecision", how: "givesUp" },
                { tag: "the read after a decision, a server error", read: "afterDecision", how: "fails" }]
    }
    function test_an_install_check_that_ends_without_a_view_in_the_clients_order(data) {
        makeStore()
        installTo("awaiting_approval")
        var state = function(name) {
            return name + " view " + testCase.keysOf(client.marketplaceInstallation).length
                 + " targets " + testCase.keysOf(client.marketplaceInstallTargets).length
                 + " loading " + client.marketplaceInstallationLoading + " polling " + client.marketplaceInstallationPolling
                 + " notice " + client.marketplaceInstallationNotice
        }
        var seen = []
        client.marketplaceInstallationChanged.connect(function() { seen.push(state("install")) })
        client.marketplaceInstallationViewChanged.connect(function() { seen.push(state("view")) })
        client.requestFailedDetailed.connect(function(endpoint, error) {
            seen.push("detailed " + endpoint + " " + (error.code || "") + " " + (error.status === undefined ? "-" : error.status))
        })
        client.requestFailed.connect(function(endpoint, words) { seen.push("failed " + endpoint + " " + words) })
        client.requestFinished.connect(function(ticket) { seen.push("finished " + ticket) })
        var ticket = 0
        if (data.read === "poll") {
            ticket = under(function() { client.pollMarketplaceInstallation() })
        } else if (data.read === "current") {
            ticket = under(function() { client.fetchCurrentMarketplaceInstallation() })
        } else {
            ticket = under(function() { client.approveMarketplaceInstallation(false) })
            client.storeActionAnswers()
        }
        var read = client.lastRequest(data.read === "current" ? "storeCurrent" : "storeStatus")
        compare(read.ticket, ticket)
        compare(read.followUp, data.read === "afterDecision")
        // A press during the read: the client sends nothing and says nothing.
        var count = client.requests.length
        var pressed = under(function() { client.activateMarketplaceInstallation(); client.cancelMarketplaceInstallation() })
        compare(client.requests.length, count)
        client.turn()
        compare(resultOf(pressed).notSent, true)
        seen = []
        var words = data.how === "givesUp" ? "Operation canceled" : "Internal Server Error"
        var ended = data.how === "givesUp" ? client.installCheckGivesUp() : client.installCheckFails()
        compare(ended, ticket, "the end of its ticket is posted, not sent")
        var notice = "Installation status was not confirmed. The server operation may still be running."
        var after = "view 0 targets 0 loading false polling false notice " + notice
        compare(seen, ["install " + after, "view " + after,
                       "detailed " + read.path + "  " + (data.how === "givesUp" ? "-" : "500"),
                       "failed " + read.path + " " + words])
        // The install's id is kept, with the start the client holds and the last good view.
        compare(client.marketplaceInstallationHasOriginalStart, true)
        compare(client.marketplaceInstallationLastGood.phase, "awaiting_approval")
        client.turn()
        compare(seen[seen.length - 1], "finished " + ticket, "the end comes a turn later")
        compare(seen.filter(function(one) { return one.indexOf("finished ") === 0 }).length, 1)
        compare(resultOf(ticket).ok, false)
        compare(resultOf(ticket).failed, 1)
        compare(resultOf(ticket).failures[0].message, words)
        compare(resultOf(ticket).failures[0].followUp, data.read === "afterDecision")
        // The late answer never comes; the next read goes to the same install.
        compare(client.storeInstallationArrives(client.sampleInstallation("awaiting_approval"), read.id), 0)
        client.pollMarketplaceInstallation()
        compare(client.lastRequest("storeStatus").path, "/api/v1/marketplace/installations/" + client.ids.operationId)
        compare(client.lastRequest("storeStatus").id > read.id, true)
    }

    // A read of the install asked for from inside the emptying of a sign-out: the client turns it
    // away inside the send with the sign-out's words, raises no flag, leaves no notice and tells
    // nothing, so a page that asks from a change signal leaves nothing behind.
    function test_an_install_check_asked_for_inside_the_emptying_leaves_nothing_behind() {
        makeStore()
        installTo("awaiting_approval")
        var asked = 0
        client.marketplaceInstallationChanged.connect(function() {
            if (asked === 0) {
                asked = testCase.under(function() { client.fetchCurrentMarketplaceInstallation() })
            }
        })
        log = []
        client.signOut()
        verify(asked !== 0)
        compare(slog(), ["install", "view", "results", "search"], "told once each, by the emptying alone")
        compare(client.marketplaceInstallationNotice, "")
        compare(client.marketplaceInstallationLoading, false)
        compare(client.marketplaceInstallationPolling, false)
        compare(client.refused.filter(function(one) { return one.kind === "storeCurrent" && one.reason === "Signed out." }).length, 1)
        verify(log.indexOf("detailed /api/v1/marketplace/installations/current auth_context_transition -") >= 0)
        client.turn()
        compare(resultOf(asked).requests, 1)
        compare(resultOf(asked).failed, 1)
        compare(resultOf(asked).failures[0].message, "Signed out.")
    }

    function test_the_developers_file_is_checked_and_runs_out() {
        makeStore()
        var publication = JSON.stringify(client.sampleImportPublication())
        client.previewMarketplaceDirectReference("not a file")
        compare(client.marketplaceInstallationNotice, "Paste the signed publication.json object, not a URL, package or verification claim.")
        var ticket = under(function() { client.previewMarketplaceDirectReference(publication) })
        var request = client.lastRequest("storeImport")
        compare(request.path, "/api/v1/marketplace/import")
        compare(request.body.schema_version, 1)
        compare(client.marketplaceDirectReferenceLoading, true)
        client.storeImportArrives(client.sampleImportPreview())
        compare(client.marketplaceDirectReferenceLoading, false)
        compare(client.marketplaceDirectReference.extension_id, client.ids.subtitleFinder)
        client.turn()
        compare(resultOf(ticket).ok, true)
        client.fetchMarketplaceDirectInstallTargets()
        compare(client.lastRequest("storeTargets").direct, true)
        client.storeTargetsArrive(client.sampleStoreTargets())
        compare(client.marketplaceInstallTargets.extension_id, client.ids.subtitleFinder)
        client.startMarketplaceDirectInstallation("Subtitle Finder", "", false)
        compare(client.marketplaceInstallationNotice,
                "Review the exact developer reference and explicitly accept its unqualified adoption before installing.")
        client.startMarketplaceDirectInstallation("Subtitle Finder", "", true)
        var start = client.lastRequest("storeStart")
        compare(start.path, "/api/v1/marketplace/installations/direct")
        compare(start.body.accept_unqualified, true)
        compare(start.body.accepted_reference, client.sampleImportPreview().reference_id)
        client.storeRequestFails(["storeStart"], "x", undefined, { status: 503 })
        log = []
        verify(client.directRunsOut())
        compare(slog(), ["install", "view"])
        compare(keysOf(client.marketplaceDirectReference).length, 0)
        compare(keysOf(client.marketplaceInstallTargets).length, 0)
        // A preview it does not take, and a cleared one.
        client.previewMarketplaceDirectReference(publication)
        var odd = client.sampleImportPreview()
        odd.metadata_only = false
        client.storeImportArrives(odd)
        compare(client.marketplaceInstallationNotice, "The signed reference preview was not supported. Nothing was installed.")
        client.previewMarketplaceDirectReference(publication)
        client.storeImportArrives(client.sampleImportPreview())
        client.clearMarketplaceDirectReference()
        compare(keysOf(client.marketplaceDirectReference).length, 0)
        client.homeRole = "viewer"
        client.previewMarketplaceDirectReference(publication)
        compare(client.marketplaceInstallationNotice, "A current owner and a signed developer reference of at most 64 KiB are required.")
    }

    function test_the_other_decisions_and_the_retries_in_the_clients_order() {
        makeStore()
        installTo("awaiting_commit")
        client.activateMarketplaceInstallation()
        compare(client.lastRequest("storeAction").action, "activate")
        var first = client.lastRequest("storeAction").mutationId
        client.storeRequestFails(["storeAction"], "x", undefined, { status: 503 })
        // The kept decision sent again under its own number.
        var ticket = under(function() { client.retryMarketplaceInstallationAction() })
        compare(client.lastRequest("storeAction").mutationId, first)
        client.storeActionAnswers()
        client.storeInstallationArrives(client.sampleInstallation("activated"))
        client.turn()
        compare(resultOf(ticket).requests, 2)
        installTo("recovery_required", { available_actions: ["cancel", "retry_stage"], preparation: null })
        client.retryMarketplaceInstallationStage()
        compare(client.lastRequest("storeAction").body.request.action, "retry_stage")
        // The kept start sent again byte for byte.
        makeStore()
        client.retryMarketplaceInstallationStart()
        compare(client.marketplaceInstallationNotice, "Reconnect to the original operation before retrying.")
        targetsHeld()
        startSubtitles()
        var sent = JSON.stringify(client.lastRequest("storeStart").body)
        client.storeRequestFails(["storeStart"], "x", undefined, { status: 0 })
        compare(client.marketplaceInstallationNotice, "Start was not confirmed. Check current status or retry the original request; it may already be running.")
        client.retryMarketplaceInstallationStart()
        compare(JSON.stringify(client.lastRequest("storeStart").body), sent)
        // Nothing kept: a decision cannot be sent again.
        makeStore()
        client.retryMarketplaceInstallationAction()
        compare(client.marketplaceInstallationNotice, "Reconnect to the original operation before retrying an action.")
    }

    // ---- a set from a list ----

    function test_a_plan_is_applied_in_the_clients_order() {
        makeStore()
        var ticket = under(function() { client.applyBlueprintPlan(client.ids.setupPart, "") })
        var request = client.lastRequest("plan")
        compare(request.method, "POST")
        compare(request.path, "/api/v1/extensions/blueprints/apply")
        compare(JSON.stringify(request.body), JSON.stringify({ blueprint_id: client.ids.setupPart }))
        log = []
        client.storePlanArrives(client.samplePlan())
        compare(addOnLog(), ["extensionsPlanChanged"])
        compare(client.extensionsPlanId, client.samplePlan().plan_id)
        compare(client.extensionsPlanConflicts.length, 0)
        var desired = client.lastRequest("desired")
        compare(desired.followUp, true)
        compare(desired.ticket, ticket)
        client.desiredArrive([])
        client.turn()
        compare(resultOf(ticket).ok, true)
        compare(resultOf(ticket).requests, 2)
        client.applyBlueprintPlan(client.ids.setupPart, "")
        log = []
        client.storePlanArrives(client.samplePlan())
        compare(addOnLog(), [], "the same plan tells nothing")
        client.applyBlueprintPlan(client.ids.setupPart, "")
        client.storePlanArrives(client.samplePlanWithConflict())
        compare(client.extensionsPlanConflicts.length, 1)
        compare(client.extensionsPlanConflicts[0].code, "missing_required_secrets")
        var empty = under(function() { client.applyBlueprintPlan("  ", "") })
        var unreadable = under(function() { client.applyBlueprintPlan("x", "{bad") })
        client.turn()
        compare(resultOf(empty).requests, 0)
        compare(resultOf(empty).failures[0].message, "Blueprint id is required.")
        compare(resultOf(unreadable).requests, 0)
        compare(resultOf(unreadable).failures[0].message, "Params JSON is invalid.")
        client.applyBlueprintPlan("x", "{\"a\": 1}")
        compare(client.lastRequest("plan").body.params.a, 1)
        client.storePlanArrives([])
        verify(log.indexOf("failed /api/v1/extensions/blueprints/apply Plan response was not an object.") >= 0)
    }

    function test_a_plan_confirm_sets_the_run_and_follows_in_the_clients_order() {
        makeStore()
        var ticket = under(function() { client.confirmExtensionsPlan("plan-1") })
        compare(client.lastRequest("planConfirm").path, "/api/v1/extensions/plan/plan-1/confirm")
        var before = client.requests.length
        log = []
        client.storePlanConfirmed("run-1")
        compare(addOnLog(), ["extensionsRunChanged", "extensionsPlanChanged"], "the plan's signal last, though nothing of it changed")
        compare(kindsSent().slice(before), ["runDetail", "runs", "desired"])
        verify(client.requests.slice(before).every(function(one) { return one.followUp && one.ticket === ticket }))
        compare(client.extensionsRunId, "run-1")
        compare(client.extensionsRun.status, "pending")
        client.confirmExtensionsPlan("plan-2")
        before = client.requests.length
        log = []
        client.storePlanConfirmed("run-1", "completed")
        compare(addOnLog(), ["extensionsRunChanged", "extensionsPlanChanged"])
        compare(kindsSent().slice(before), ["runDetail", "runs", "instances", "secrets", "desired", "preferences"])
        var empty = under(function() { client.confirmExtensionsPlan(" ") })
        client.turn()
        compare(resultOf(empty).requests, 0)
        compare(resultOf(empty).failures[0].message, "Plan id is required.")
    }

    function test_a_run_detail_carries_its_stages_and_follows_only_when_it_ends() {
        makeStore()
        var run = client.sampleSetRun(3)
        client.fetchExtensionRunDetail(run.run.run_id)
        compare(client.lastRequest("runDetail").path, "/api/v1/extensions/runs/" + run.run.run_id)
        var before = client.requests.length
        log = []
        client.storeRunDetailArrives(run)
        compare(addOnLog(), ["extensionsRunChanged"])
        compare(client.extensionsRunId, run.run.run_id)
        compare(client.extensionsRun.stageSummary.stages.length, 8)
        compare(client.extensionsRun.stageSummary.stages[2].status, "running")
        compare(client.extensionsRun.stageSummary.stages[1].status, "completed")
        compare(client.extensionsRun.stageSummary.stages[3].status, "pending")
        compare(client.requests.length, before)
        client.fetchExtensionRunDetail(run.run.run_id)
        log = []
        client.storeRunDetailArrives(client.sampleSetRun(3))
        compare(addOnLog(), [])
        client.fetchExtensionRunDetail(run.run.run_id)
        before = client.requests.length
        client.storeRunDetailArrives(client.sampleSetRun(9))
        compare(client.extensionsRun.status, "completed")
        compare(kindsSent().slice(before), ["instances", "secrets", "desired", "preferences"])
        client.fetchExtensionRunDetail(run.run.run_id)
        before = client.requests.length
        client.storeRunDetailArrives(client.sampleSetRun(9))
        compare(client.requests.length, before, "only when it has just ended")
        var empty = under(function() { client.fetchExtensionRunDetail("") })
        client.turn()
        compare(resultOf(empty).failures[0].message, "Run id is required.")
    }

    // ---- the server's refusals, the limits, the failures ----

    function test_the_lacking_right_refusal_is_only_on_the_connection_routes() {
        makeStore()
        settingsHeld()
        client.retryMarketplaceConnection()
        log = []
        verify(client.refuseLacksRight("storeRetry") !== undefined)
        compare(log.filter(function(one) { return one.indexOf("detailed") === 0 || one.indexOf("failed") === 0 }),
                ["detailed /api/v1/marketplace/connection/retry forbidden 403",
                 "failed /api/v1/marketplace/connection/retry principal lacks the required capability"])
        client.saveMarketplaceProviderSetup(false, "")
        log = []
        client.refuseLacksRight("storeProvider")
        verify(log.indexOf("failed /api/v1/marketplace/connection/provider principal lacks the required capability") >= 0)
        client.storeSettingsArrive(client.sampleStoreSettings())
        client.fetchMarketplaceSettings()
        var out = client.lastRequest("storeSettings")
        compare(client.refuseLacksRight("storeSettings"), 0)
        verify(client.isOut(out.id))
    }

    function test_the_store_is_emptied_before_the_add_on_slots_at_a_sign_out() {
        makeStore()
        fillEverySlot()
        fillStore()
        var heard = []
        for (var name in storeSignals) {
            if (name === "networkProtectionChanged" || name === "sessionStateChanged") continue
            client[name].connect((function(said) { return function() {
                heard.push({ name: said, held: testCase.storeStillHeld() }) } })(storeSignals[name]))
        }
        client.signOut()
        compare(heard.map(function(one) { return one.name }),
                ["connection", "install", "view", "results", "search", "settings", "settingsLoading"])
        for (var h = 0; h < heard.length; ++h) {
            compare(heard[h].held, [], "at " + heard[h].name + " every store slot already reads empty")
        }
        var order = log
        var lastStore = Math.max(order.lastIndexOf("settingsLoading"), order.lastIndexOf("settings"))
        var firstAddOn = order.indexOf("extensionControlLoadingChanged")
        verify(lastStore >= 0 && firstAddOn > lastStore, "the store's signals before the add-on slots'")
        verify(order.indexOf("authTokenChanged") > order.lastIndexOf("extensionControlSurfaceChanged"))
        compare(storeStillHeld(), [])
        compare(client.marketplaceSettingsLoading, false)
    }

    function test_a_store_call_from_inside_the_emptying_is_turned_away() {
        var roads = [["Signed out.", function() { client.signOut() }],
                     ["Server changed.", function() { client.changeServer("198.51.100.7:44301") }],
                     ["Profile changed.", function() { client.selectProfile("profile-2", "") }],
                     ["Signed out.", function() { client.forgetSignIn() }],
                     ["Signed out.", function() { client.beginLogout() }]]
        for (var r = 0; r < roads.length; ++r) {
            makeStore()
            fillStore()
            // Each asks once: a refused read's own handler tells the install signal again from
            // inside the call, so a store that reads again on every such signal never stops.
            var asked = []
            var askedInstall = false, askedSettings = false
            client.marketplaceInstallationChanged.connect(function() {
                if (!askedInstall) {
                    askedInstall = true
                    asked.push(testCase.under(function() { client.fetchCurrentMarketplaceInstallation() }))
                }
            })
            client.marketplaceSettingsChanged.connect(function() {
                if (!askedSettings) {
                    askedSettings = true
                    asked.push(testCase.under(function() { client.fetchMarketplaceSettings() }))
                }
            })
            var before = client.requests.length
            roads[r][1]()
            compare(asked.length, 2, roads[r][0])
            compare(client.requests.slice(before).filter(function(one) { return one.kind.indexOf("store") === 0 }).length, 0,
                    roads[r][0] + ": nothing sent")
            verify(log.indexOf("detailed /api/v1/marketplace/installations/current auth_context_transition -") >= 0, roads[r][0])
            client.turn()
            for (var a = 0; a < asked.length; ++a) {
                compare(resultOf(asked[a]).requests, 1, roads[r][0])
                compare(resultOf(asked[a]).failed, 1, roads[r][0])
                compare(resultOf(asked[a]).failures[0].message, roads[r][0])
            }
        }
    }

    // A page that hears one of the store's busy flags go down and asks for the install again. In
    // the real client that flag is told only through the store's own signals, inside the emptying,
    // so the read it asks for there is turned away.
    function test_a_request_from_a_bound_property_during_a_sign_out_is_turned_away() {
        makeStore()
        fillStore()
        compare(client.marketplaceInstallationLoading, true, "a check is out")
        // It asks once: the refused read's own handler tells the flag again from inside the call.
        var asked = [], asking = false
        client.marketplaceInstallationLoadingChanged.connect(function() {
            if (!client.marketplaceInstallationLoading && !asking) {
                asking = true
                asked.push(testCase.under(function() { client.fetchCurrentMarketplaceInstallation() }))
            }
        })
        var before = client.requests.length
        client.signOut()
        compare(asked.length, 1, "the page asked once")
        compare(client.requests.slice(before).filter(function(one) { return one.kind === "storeCurrent" }).length, 0,
                "the read never went")
        compare(client.refused.filter(function(one) {
            return one.kind === "storeCurrent" && one.reason === "Signed out."
        }).length, 1, "it was turned away with the sign-out's words")
    }

    function test_empty_store_slots_tell_nothing() {
        makeStore()
        client.signOut()
        compare(slog(), [])
        makeStore()
        client.forgetSignIn()
        compare(slog(), [])
        makeStore()
        settingsHeld()
        log = []
        client.signOut()
        compare(slog(), ["settings"], "only what was held")
    }

    function person(changes) {
        var state = { session_id: "s-1", home_id: "home-1", active_profile_id: "profile-1", active_profile_name: "Sam",
                      active_profile_type: "account", role: "owner",
                      capabilities: ["settings_view", "settings_manage", "extensions_manage", "server_admin", "library_scan",
                                     "live_manage", "secrets_manage"],
                      capability_revision: 1 }
        for (var key in changes) {
            state[key] = changes[key]
        }
        return state
    }
    function test_a_session_change_empties_the_store_without_turning_away_and_keeps_the_same_persons_last_good_view() {
        makeStore()
        client.changeSession(person({}))
        compare(client.homeId, "home-1")
        compare(client.activeProfileId, "profile-1")
        installTo("awaiting_approval")
        settingsHeld()
        log = []
        var asked = 0
        client.marketplaceSettingsChanged.connect(function() {
            if (asked === 0) {
                asked = testCase.under(function() { client.pollMarketplaceSettings() })
            }
        })
        var before = client.requests.length
        client.changeSession(person({ session_id: "s-2", capability_revision: 2 }))
        compare(slog().slice(0, 2), ["install", "view"])
        verify(slog().indexOf("settings") > 0)
        verify(log.indexOf("session") > log.indexOf("settings"))
        compare(client.requests.slice(before).filter(function(one) { return one.kind === "storeSettings" }).length, 1, "it goes")
        compare(client.refused.length, 0)
        compare(keysOf(client.marketplaceInstallation).length, 0)
        compare(client.marketplaceInstallationLastGood.phase, "awaiting_approval", "the same person keeps it")
        client.changeSession(person({ session_id: "s-2", capability_revision: 2, active_profile_id: "profile-2" }))
        compare(keysOf(client.marketplaceInstallationLastGood).length, 0, "another person loses it")
        compare(client.marketplaceInstallationLastGoodAt, 0)
    }

    function test_store_refusals_carry_the_servers_words() {
        for (var k = 0; k < storeKinds.length; ++k) {
            var kind = storeKinds[k]
            makeStore()
            var calling = prepare(kind)
            calling()
            log = []
            verify(client.refuseNotOwner(kind) !== undefined, kind)
            verify(log.indexOf("detailed " + pathOf[kind] + " forbidden 403") >= 0, kind + ": " + log.join(" | "))
            verify(log.indexOf("failed " + pathOf[kind] + " current server owner authorization is required") >= 0, kind)
            makeStore()
            calling = prepare(kind)
            calling()
            log = []
            client.refuseOwnerNotTold(kind)
            var words = kind === "storeWireguard" ? client.setUpSentence : client.shopSetUpNeeded
            verify(log.indexOf("failed " + pathOf[kind] + " " + words) >= 0, kind + ": " + log.join(" | "))
        }
    }

    function test_a_store_request_cut_by_its_limit_is_a_plain_failure_with_no_status() {
        for (var k = 0; k < storeKinds.length; ++k) {
            var kind = storeKinds[k]
            makeStore()
            var calling = prepare(kind)
            calling()
            log = []
            client.storeTimedOut(kind)
            verify(log.indexOf("detailed " + pathOf[kind] + "  -") >= 0, kind + ": " + log.join(" | "))
            verify(log.indexOf("failed " + pathOf[kind] + " Operation canceled") >= 0, kind)
        }
        compare(client.storeTimeLimitMs, 15000)
        compare(client.storeImportTimeLimitMs, 150000)
        makeStore()
        client.uninstallMarketplaceExtension(client.ids.torrentio)
        log = []
        client.storeTimedOut("storeUninstall")
        verify(log.indexOf("detailed /api/v1/marketplace/installations/uninstall timed_out 0") >= 0)
        verify(log.indexOf("failed /api/v1/marketplace/installations/uninstall No answer in time.") >= 0)
    }

    function test_the_store_signals_the_real_client_does_not_have_are_listed() {
        makeStore()
        var properties = ["marketplaceSettings", "marketplaceSettingsLoading", "marketplaceSettingsPolling",
                          "marketplaceConnectionSaving", "marketplaceConnectionNotice", "marketplaceSearch",
                          "marketplaceSearchResults", "marketplaceSearchLoading", "marketplaceSearchAvailableCount",
                          "marketplaceInstallTargets", "marketplaceDirectReference", "marketplaceDirectReferenceLoading",
                          "marketplaceInstallation", "marketplaceInstallationLoading", "marketplaceInstallationNotice",
                          "marketplaceInstallationHasOriginalStart", "marketplaceInstallationHasOriginalAction",
                          "marketplaceInstallationPolling", "marketplaceInstallationLastGood",
                          "marketplaceInstallationLastGoodAt", "networkProtectionProfiles", "activeProfileType",
                          "homeId", "activeProfileId"]
        var theClients = ["marketplaceSettingsChanged", "marketplaceSettingsLoadingChanged", "marketplaceSearchChanged",
                          "marketplaceSearchResultsChanged", "marketplaceInstallationChanged"]
        var expected = properties.map(function(name) { return name + "Changed" })
                                 .filter(function(name) { return theClients.indexOf(name) < 0 })
        compare(client.storeSignalsNotOnClient.slice().sort(), expected.sort())
        expected.forEach(function(name) { compare(typeof client[name], "function", name) })
    }

    function test_every_store_failure_but_a_save_goes_through_one_helper_data() {
        return storeKinds.filter(function(kind) { return kind !== "storeSave" })
                         .concat(["profiles", "plan", "planConfirm", "runDetail"])
                         .map(function(kind) { return { tag: kind, kind: kind } })
    }
    function test_every_store_failure_but_a_save_goes_through_one_helper(data) {
        makeStore()
        var calling = prepare(data.kind)
        var ticket = under(calling)
        log = []
        verify(client.storeRequestFails([data.kind], "Nope.", undefined, { status: 503, code: "unavailable" }) !== undefined)
        var signals = log.filter(function(one) { return one.indexOf("detailed ") === 0 || one.indexOf("failed ") === 0 })
        compare(signals, ["detailed " + pathOf[data.kind] + " unavailable 503", "failed " + pathOf[data.kind] + " Nope."])
        if (data.kind === "storeProvider") {
            client.storeSettingsArrive(client.sampleStoreSettings())
        }
        client.turn()
        compare(resultOf(ticket).failed, 1)
        compare(resultOf(ticket).failures[0].message, "Nope.")
        var helpers = []
        for (var key in client) {
            if (/^store.*Fail/.test(key) && typeof client[key] === "function") helpers.push(key)
        }
        compare(helpers.sort(), ["storeRequestFails", "storeSaveFails", "storeUninstallFails"])
    }

    // ---- the protection profiles ----

    function test_the_profiles_list_is_read_and_told_only_when_it_differs() {
        makeStore()
        compare(keysOf(client.networkProtectionProfiles).length, 0)
        var ticket = under(function() { client.fetchNetworkProtectionProfiles() })
        var request = client.lastRequest("profiles")
        compare(request.method, "GET")
        compare(request.path, "/api/v1/network/protection/profiles")
        log = []
        client.profilesArrive(client.sampleProtectionProfiles())
        compare(only(["profiles"]), ["profiles"])
        var rows = client.networkProtectionProfiles.profiles
        verify(!Array.isArray(rows))
        compare(rows.length, 2)
        client.turn()
        compare(resultOf(ticket).ok, true)
        client.fetchNetworkProtectionProfiles()
        log = []
        client.profilesArrive(client.sampleProtectionProfiles())
        compare(only(["profiles"]), [], "the same list tells nothing")
        var fewer = client.sampleProtectionProfiles()
        fewer.profiles.pop()
        client.fetchNetworkProtectionProfiles()
        client.profilesArrive(fewer)
        compare(only(["profiles"]), ["profiles"])
        compare(client.networkProtectionProfiles.profiles.length, 1)
        client.fetchNetworkProtectionProfiles()
        client.profilesArrive(client.sampleProtectionProfiles())
        client.fetchNetworkProtectionProfiles()
        log = []
        client.profilesArrive([])
        compare(log.filter(function(one) { return one.indexOf("failed") === 0 }),
                ["failed /api/v1/network/protection/profiles Network protection profiles response was not an object."])
        compare(client.networkProtectionProfiles.profiles.length, 2, "left as it was")
        var failing = under(function() { client.fetchNetworkProtectionProfiles() })
        client.storeRequestFails(["profiles"], "Nope.", undefined, { status: 500 })
        client.turn()
        compare(resultOf(failing).failed, 1)
        // A sign-out leaves the list alone.
        client.signOut()
        compare(client.networkProtectionProfiles.profiles.length, 2)
    }

    // The server's list leaves the add-on store's own profiles out, so no sample holds its VPN file,
    // and a saved one does not join it.
    function test_the_profiles_list_never_holds_the_stores_own_vpn_file() {
        makeStore()
        compare(typeof client.sampleProtectionProfilesWithStore, "undefined")
        var rows = client.sampleProtectionProfiles().profiles
        compare(rows.some(function(one) { return one.id === "marketplace-network" || one.scope === "marketplace_network" }),
                false)
        client.fetchNetworkProtectionProfiles()
        client.profilesArrive(client.sampleProtectionProfiles())
        client.turn()
        var saving = under(function() { client.saveMarketplaceWireguard("[Interface]\nPrivateKey = sample\n") })
        compare(client.lastRequest("storeWireguard").body.purpose, "marketplace_network")
        client.storeWireguardSaved()
        verify(client.marketplaceConnectionNotice.indexOf("Configuration saved.") === 0)
        client.storeSettingsArrive(client.sampleStoreSettings())
        client.turn()
        compare(resultOf(saving).ok, true)
        rows = client.networkProtectionProfiles.profiles
        for (var i = 0; i < rows.length; ++i) verify(rows[i].id !== "marketplace-network")
    }

    // ---- the person ----

    function test_the_default_person_is_the_owner() {
        makeStore()
        compare(client.activeProfileType, "account")
        var rights = ["settings_manage", "extensions_manage", "server_admin", "secrets_manage"]
        rights.forEach(function(right) {
            verify(client.capabilities.indexOf(right) >= 0, right)
        })
        verify(!Array.isArray(client.capabilities), "the rights are handed out as the client hands them")
        compare(client.marketplaceOwner(), true)
        var ticket = under(function() { client.pollMarketplaceSettings() })
        compare(client.lastRequest("storeSettings").polling, true, "an owner's poll is sent")
        client.storeSettingsArrive(client.sampleStoreSettings())
        client.turn()
        compare(resultOf(ticket).ok, true)
    }

    // A page's own copy of the client's rule.
    function pagesOwnerCheck() {
        var rights = client.capabilities
        return String(client.homeRole) === "owner" && String(client.activeProfileType) === "account"
            && rights.indexOf("settings_manage") >= 0 && rights.indexOf("extensions_manage") >= 0
            && rights.indexOf("server_admin") >= 0
    }
    function test_the_stand_ins_owner_check_is_the_clients_rule_data() {
        function without(right) {
            return ["settings_view", "settings_manage", "extensions_manage", "server_admin", "library_scan", "live_manage",
                    "secrets_manage"].filter(function(one) { return one !== right })
        }
        return [{ tag: "the default person", role: "owner", type: "account", rights: null, owner: true },
                { tag: "an admin", role: "admin", type: "account", rights: null, owner: false },
                { tag: "a managed profile", role: "owner", type: "managed", rights: null, owner: false },
                { tag: "no settings_manage", role: "owner", type: "account", rights: without("settings_manage"), owner: false },
                { tag: "no extensions_manage", role: "owner", type: "account", rights: without("extensions_manage"), owner: false },
                { tag: "no server_admin", role: "owner", type: "account", rights: without("server_admin"), owner: false },
                { tag: "no secrets_manage", role: "owner", type: "account", rights: without("secrets_manage"), owner: true }]
    }
    function test_the_stand_ins_owner_check_is_the_clients_rule(data) {
        make()
        client.homeRole = data.role
        client.activeProfileType = data.type
        if (data.rights !== null) {
            client.setCapabilities(data.rights)
        }
        compare(client.marketplaceOwner(), data.owner)
        compare(pagesOwnerCheck(), data.owner)
    }

    function test_a_change_of_session_or_of_person_sets_the_persons_kind_and_rights() {
        makeStore()
        log = []
        client.changeSession(person({ active_profile_type: "managed", capabilities: ["settings_view"] }))
        compare(client.activeProfileType, "managed")
        compare(client.capabilities.length, 1)
        verify(!Array.isArray(client.capabilities))
        verify(only(["session"]).length >= 1)
        compare(client.marketplaceOwner(), false)
        log = []
        client.changeSession(person({ active_profile_type: "managed", capabilities: ["settings_view"] }))
        compare(only(["session"]), [], "nothing different, nothing told")
        // Only the profile's id differs: told once all the same.
        client.changeSession(person({ active_profile_type: "managed", capabilities: ["settings_view"], active_profile_id: "p-9" }))
        compare(only(["session"]), ["session"])
        compare(client.activeProfileId, "p-9")
        // A change of person through the profile's answer.
        client.selectProfile("profile-2", "")
        client.profileSelectAnswers("token-2", "owner", undefined, person({ active_profile_id: "profile-2" }))
        compare(client.activeProfileType, "account")
        compare(client.activeProfileId, "profile-2")
        compare(client.marketplaceOwner(), true)
        client.forgetSignIn()
        compare(client.activeProfileType, "")
        compare(client.capabilities.length, 0)
        compare(client.homeId, "")
    }

    // ---- the samples and the slots set before a test ----

    function test_the_store_samples_are_taken_by_the_client() {
        makeStore()
        client.fetchMarketplaceSettings()
        client.storeSettingsArrive(client.sampleStoreSettingsFresh())
        compare(client.marketplaceSettings.runtime_status, "not_connected")
        client.fetchMarketplaceSettings()
        client.storeSettingsArrive(client.sampleStoreSettingsNotSetUp())
        compare(client.marketplaceSettings.startup.configured, false)
        verify(client.marketplaceSettings.provider_setup === undefined)
        var phases = ["preparing", "awaiting_approval", "awaiting_setup", "awaiting_commit", "activated",
                      "recovery_required", "cancelling", "cancelled", "stopped"]
        for (var p = 0; p < phases.length; ++p) {
            client.fetchCurrentMarketplaceInstallation()
            client.storeInstallationArrives(client.sampleInstallation(phases[p]))
            compare(client.marketplaceInstallation.phase, phases[p], phases[p] + ": " + client.marketplaceInstallationNotice)
        }
        var setPhases = ["awaiting_approval", "awaiting_setup", "awaiting_commit", "activated"]
        for (var s = 0; s < setPhases.length; ++s) {
            client.fetchCurrentMarketplaceInstallation()
            client.storeInstallationArrives(client.sampleSetInstallation(setPhases[s]))
            compare(client.marketplaceInstallation.phase, setPhases[s], "set " + setPhases[s] + ": " + client.marketplaceInstallationNotice)
            compare(client.marketplaceInstallation.review.stack.length, 3)
        }
        compare(client.sampleInstallation("recovery_required", { available_actions: ["activate", "cancel"] }).available_actions[0], "activate")
        compare(client.sampleSetRun(1).stageSummary.stages[0].status, "running")
        compare(client.sampleSetRun(9).run.status, "completed")
        // Slots held before a test, each group told once.
        makeStore()
        client.setStore({ marketplaceSettings: client.sampleStoreSettings(),
                          marketplaceInstallation: client.sampleInstallation("awaiting_setup"),
                          marketplaceSearch: client.sampleStoreSearch(client.ids.queryId) })
        compare(slog(), ["settings", "install", "view", "results", "search"])
        compare(client.marketplaceSettings.runtime_fresh, true)
        compare(client.marketplaceInstallationLastGood.phase, "awaiting_setup")
        compare(client.marketplaceSearchResults.length, 6)
        client.submitMarketplaceInstallationSetup({ subtitle_service_key: "x" })
        compare(client.lastRequest("storeAction").action, "setup")
    }
}
