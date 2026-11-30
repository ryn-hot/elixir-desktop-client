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
}
