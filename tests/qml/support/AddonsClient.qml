import QtQuick

// A stand-in for apiClient in the tests of the add-on pages: Add-ons, one add-on's page (and a
// set's), and the key sheet. It IS FindClient, so it hands out what the real client hands out
// (lists that Array.isArray refuses, a fresh object at every read, writes lost, a value kept from
// a property that reads the next answer), ends a ticket a turn after its last request, and has
// the catalogue of add-ons. To it are added the client's add-on calls, properties and signals,
// written from the real client (src/backend/ApiClient.cpp, ApiClientTickets.cpp) call by call,
// as unkind as it is. Each way is named with the C++ function it copies. A store that falls for
// one of them must fail its tests:
//   - the status (fetchExtensionStatusSummary) is kept whole and told with ONE
//     extensionsStatusSummaryChanged, only when the items, the count or the block about the
//     add-on engine differ. An answer to an older status request than one whose answer was kept
//     is thrown away whole, without a word, and its ticket still ends well (the newest kept is
//     statusShownId). A failure moves nothing, so an older answer after a newer failure is kept.
//     The read the client sends by itself after a press counts as newer, like any other.
//   - an add-on's page is ONE slot (extensionControlSurface) for every add-on and every page,
//     with ONE counter for its reads, saves and actions (controlRequestId) and ONE shared flag
//     (extensionControlLoading). Only the newest of them stores its answer and lowers the flag;
//     an older one is thrown away and its ticket still ends well. A save's
//     extensionControlSettingsUpdated and an action's extensionControlActionCompleted are told
//     even when their answer was thrown away. The newest action's answer without a page empties
//     the slot. Nothing is read again after a save or an action.
//   - the address of an add-on's page, of its actions and of an account's set-up carries the id
//     percent-encoded (elx:pub/name goes as elx%3Apub%2Fname), and a failure's endpoint is that
//     address; turning on and off, a removal and a first copy put the id in the address as it is.
//   - the client reads by itself, under the press's ticket, as followUp: after turning on or
//     off and a removal that worked (catalogue, copies, status); after a first copy (copies,
//     status, that add-on's page); after set-up tried again, worked or not (status); after the
//     store's removal failed (status); after resetting the engine (runs, copies, desired
//     blueprints, status, latest reconcile run, with extensionsRuntimeResetCompleted told
//     first); after reconcile now (runs, copies, desired blueprints); after a key added,
//     replaced or removed (the whole list of keys, unfiltered).
//   - a removal marks its id (extensionUninstallingIds) before it is sent; a second removal of
//     an id still marked sends and says nothing (a ticket around it ends "not sent"). Removed:
//     the add-on leaves extensionsInstalled, the mark goes, extensionUninstalled(id, name), then
//     the reads. Failed: the mark goes (and the store's removal reads the status).
//   - the store's removal has its own limit of 5 minutes: run out, it ends as nothing answered,
//     with the client's own words "No answer in time." (code timed_out, no status), its own
//     failure handler first, then the two failure signals.
//   - a call's own check before sending (an empty id, a value of spaces) says so on
//     requestFailed and sends nothing: under a ticket, no request and one failure.
//   - a sign-out, a forgotten sign-in, a change of server and a change of profile empty every
//     add-on slot first and only then tell each change once, in the client's order, only where
//     the slot held something, so that at the first signal every slot already reads empty; all
//     of it BEFORE the sign-in goes (clearExtensionsState). A request asked for from inside those signals is
//     turned away inside the send with "Signed out.", "Server changed." or "Profile changed."
//     (code auth_context_transition): under a ticket it counts one request and one failure, and
//     nothing is sent. The cancel itself (cancelOutstandingRequests) first lowers the page's
//     flag and clears the removal marks, with the sign-in still held and before the emptying: a
//     request asked for from there IS sent, and is cut off with the rest ("Operation canceled",
//     no status, an ordinary failure, not a cancel).
//   - while a sign-out waits for the server's answer (beginLogout) and while a profile is
//     chosen (selectProfile), every other call is turned away inside the send ("Sign-out is in
//     progress.", "Profile selection is in progress."), counted the same way, nothing sent.
//     Choosing a profile keeps the sign-in until the answer.
//   - the server's two refusals of what only its owner may do: 403 owner_only with its own sentence, and
//     409 conflict, whose words the client rewrites on the add-on routes and on set-up tried
//     again (never on the store's own removal, which also has a 403 of its own words).
//   - a key's value is never kept here: the notes of a request hold "<hidden>" in its place,
//     and only a fingerprint of it, for timesSent(value).
//
// Every call notes itself in `calls`; every request sent is in `requests` (kind, method, path,
// body, id, ticket, followUp), oldest first; a request turned away before it went is in
// `refused` ({ id, kind, path, reason }) and NOT in `requests`. The kinds: status, catalog,
// catalogRefresh, enable, disable, createInstance, retry, uninstall, storeUninstall, reset,
// instances, runs, desired, reconcile (the latest run), reconcileNow, controlSurface,
// saveSettings, action, accountSetup, accountSetupCheck, secrets, createSecret, updateSecret,
// deleteSecret, logout, selectProfile.
//
// The answers are the test's to give, as FindClient's are: each helper answers the newest
// request of its kind still out, or the one `which` names (a request's own id, or its key: the
// add-on's id, the key's id, the set-up's id, "status", "reset"), runs the client's handler
// inside the request's ticket (what it starts joins as followUp), settles it, and returns the
// ticket whose end it POSTED (0 when none, or when the ticket still waits for a request). The
// end arrives when a turn passes (turn(), wait(0), tryVerify). Not answering is a delay; answering
// an older request after a newer one, by its id, is the other order.
//     statusArrives(answer, which)           the server's camelCase body
//     catalogArrives(catalog, which)         FindClient's: { installed, available, core_extensions }
//     enableAnswers(which) / disableAnswers(which) / instanceCreated(which)
//     retryAnswers(which)                    { setup_id, status: "started" }
//     uninstallAnswers(which) / storeUninstallAnswers(which) / storeUninstallTimedOut(which)
//     resetAnswers(answer, which)            { status, message, run, ... }
//     instancesArrive(list, which) / runsArrive(list, which) / desiredArrive(list, which)
//     reconcileArrives(answer, which)        the latest run: { run }
//     reconcileNowAnswers(answer, which)     { run }
//     surfaceArrives(surface, which)         a read of an add-on's page
//     settingsSaved(surface, which)          a save's answer: the page made anew
//     actionAnswers(answer, which)           { success, message, controlSurface }
//     accountSetupStarts(answer, which)      { setupId, configureUrl, ... }
//     accountSetupChecked(answer, which)     { status: "pending" | "completed", completed }
//     accountSetupGone(which) / accountSetupExpired(which)   404 / 410
//     secretsArrive(list, which)             { secretId, scope, scopeId, key, createdAt, rotatable }
//     secretCreated(which, record)           refused 409 "secret already exists" when the client
//                                            already lists that scope, copy and key
//     secretUpdated(which, record) / secretDeleted(which)
//     ...Fails(words, which, detail)         for each: statusFails, enableFails, disableFails,
//                                            instanceFails, retryFails, uninstallFails,
//                                            storeUninstallFails, resetFails, instancesFail,
//                                            runsFail, desiredFail, reconcileFails, surfaceFails,
//                                            saveFails, actionFails, accountSetupFails,
//                                            secretsFail, secretFails; and
//                                            requestFails(kinds, words, which, detail) for any.
//                                            detail { status, code, details } is what
//                                            requestFailedDetailed carries; status 0 is no answer.
//     refuseNotOwner(kind, which)            403 owner_only "Only the person who runs this server
//                                            can do that." (the store's removal: 403 forbidden
//                                            "current server owner authorization is required")
//     refuseOwnerNotTold(kind, which)        409 conflict, in the client's words where it rewrites
//                                            them, the server's own on the store's removal
// The roads of a sign-in, in the client's order:
//     signOut(options)                       sign out, telling the server on the side
//     beginLogout(options) / logoutAnswered(which) / logoutFails(words, which)
//                                            sign out waiting for the server's answer
//     changeServer(url, options)             another server's address
//     selectProfile(id, pin) / profileSelectAnswers(token, role, which) / profileSelectFails(...)
//     forgetSignIn()                         the sign-in forgotten without a cancel
// And for a test that needs slots held before it starts: setAddOns({ name: value, ... }), each
// group told once as the client tells it. Samples: ids, sampleStatus(), sampleDegradedStatus(),
// sampleCatalog(), sampleInstances(), sampleSecrets(), sampleSurface(id), sampleReset().
//
// Where this stand-in still differs from the real client, and so proves nothing:
//   - FindClient's list: a property read twice gives the same object here; the order of
//     listeners on requestFailed; no silent hold for a renewal near expiry.
//   - Every property here has its own change signal as well (extensionsStatusItemsChanged,
//     extensionUninstallingIdsChanged, extensionsPlanConflictsChanged, ...): the real client
//     has none of them. A store must listen to the client's own: extensionsStatusSummaryChanged,
//     extensionUninstallingChanged, extensionsCatalogChanged, extensionsPlanChanged,
//     extensionsRunChanged, and the role through sessionStateChanged.
//   - A request's query is encoded here as its path is; the real client's query encodes a
//     little less (only an instance's id goes there, and its characters need no encoding).
//   - The server's own checks are not played (a built-in refused removal, an id from the store
//     refused turning on): the test answers what the server would.
//   - During the emptying, between the slots emptied and a slot's own turn to tell: a map handed
//     out before (the plan, a run, the latest reconcile run, the add-on's page) still lists its
//     old keys, each reading undefined, where the client's read gives an empty map; and the
//     page's flag still reads raised until its turn, where the client's reads lowered.
FindClient {
    id: root

    // ---- what the add-on pages read (ApiClient.h) ----
    property var extensionsStatusItems: []
    property int extensionsNeedsAttentionCount: 0
    property var extensionsRuntimeStatus: ({})
    property var extensionUninstallingIds: []
    property var extensionsInstances: []
    property var extensionsSecrets: []
    property var extensionsPlan: ({})
    property var extensionsPlanConflicts: []
    property string extensionsPlanId: ""
    property var extensionsRun: ({})
    property var extensionsRunSteps: []
    property string extensionsRunId: ""
    property var extensionsRuns: []
    property var extensionsReconcileRun: ({})
    property var extensionsDesiredBlueprints: []
    property var extensionControlSurface: ({})
    property bool extensionControlLoading: false
    // extensionsCatalogChanged and extensionsInstancesChanged come from FindClient; the change
    // signals of extensionsInstances, extensionsSecrets, extensionsPlan, extensionsRun,
    // extensionsRuns, extensionsReconcileRun, extensionsDesiredBlueprints, extensionControlSurface
    // and extensionControlLoading are their properties' own, told once per change.
    signal extensionsStatusSummaryChanged()
    signal extensionUninstallingChanged()
    signal extensionUninstalled(string extensionId, string name)
    signal extensionsRuntimeResetCompleted(string status, string message)
    signal extensionControlSettingsUpdated(string extensionId, string instanceId, var fieldIds)
    signal extensionControlActionCompleted(string extensionId, string actionId, string message)
    signal extensionAccountSetupStarted(string extensionId, string instanceId, string setupId, string configureUrl)
    signal extensionAccountSetupStatusReceived(string extensionId, string instanceId, string setupId, bool completed)
    signal extensionAccountSetupCompleted(string extensionId, string instanceId, string setupId)
    signal profileSelected(string profileId)

    // ---- the client's own state ----
    property double statusRequestId: 0         // raised at each status request sent
    property double statusShownId: 0           // the newest status request whose answer was kept
    property double controlRequestId: 0        // the one counter of an add-on's page
    property bool signingOut: false            // a sign-out waits for the server's answer
    property bool profileSwitching: false      // a profile is being chosen
    property bool emptying: false              // the add-on slots are being emptied
    property string emptyingReason: ""
    property bool cutting: false               // the cancel's first step, before it cuts off what is out
    property var cutOff: []
    property var refused: []                   // requests turned away before they went
    readonly property int removalTimeLimitMs: 300000
    function marketplaceRemovalTimeLimitMs() { return removalTimeLimitMs }

    readonly property string ownerOnlySentence: "Only the person who runs this server can do that."
    readonly property string shopSetUpNeeded: "marketplace owner setup is ambiguous; trusted local setup is required"
    readonly property string setUpSentence: "This server needs setting up on its own computer before this can be changed. Ask the person who runs it."

    readonly property var addOnViewed: ["extensionsStatusItems", "extensionsRuntimeStatus", "extensionUninstallingIds",
                                        "extensionsInstances", "extensionsSecrets", "extensionsPlan",
                                        "extensionsPlanConflicts", "extensionsRun", "extensionsRunSteps", "extensionsRuns",
                                        "extensionsReconcileRun", "extensionsDesiredBlueprints", "extensionControlSurface"]
    Component.onCompleted: addOnViewed.forEach(function(name) { root.keep(name, root[name]) })
    onExtensionsStatusItemsChanged: adopt("extensionsStatusItems")
    onExtensionsRuntimeStatusChanged: adopt("extensionsRuntimeStatus")
    onExtensionUninstallingIdsChanged: adopt("extensionUninstallingIds")
    onExtensionsSecretsChanged: adopt("extensionsSecrets")
    onExtensionsPlanChanged: adopt("extensionsPlan")
    onExtensionsPlanConflictsChanged: adopt("extensionsPlanConflicts")
    onExtensionsRunChanged: adopt("extensionsRun")
    onExtensionsRunStepsChanged: adopt("extensionsRunSteps")
    onExtensionsRunsChanged: adopt("extensionsRuns")
    onExtensionsReconcileRunChanged: adopt("extensionsReconcileRun")
    onExtensionsDesiredBlueprintsChanged: adopt("extensionsDesiredBlueprints")
    onExtensionControlSurfaceChanged: adopt("extensionControlSurface")

    // ---- sending: sendRequest and submitRequest ----
    // The request takes the ticket in force; then, before anything goes: the emptying of the
    // add-on slots, a profile being chosen or a sign-out under way turn it away with their words,
    // as does a missing server address. A request turned away counts under its ticket, its own
    // failure handler runs, and it is not noted as sent. A request that goes notes, as the real
    // client does at each sending, whether it carried a sign-in (sentWithSignIn): FindClient's
    // renewed() notes it again when it is sent again.
    function send(kind, method, path, body, extra) {
        lastRequestId += 1
        var request = { id: lastRequestId, kind: kind, method: method, path: path, body: body,
                        ticket: 0, followUp: false, done: false, key: "", renewing: false, retried: false, hidden: [],
                        sentWithSignIn: authToken !== "" }
        for (var name in extra) {
            request[name] = extra[name]
        }
        var scope = scopes.length > 0 ? scopes[scopes.length - 1] : null
        if (scope !== null && scope.ticket !== 0 && tickets[scope.ticket] !== undefined) {
            request.ticket = scope.ticket
            request.followUp = scope.handler
            tickets[scope.ticket].outstanding += 1
            tickets[scope.ticket].requests += 1
        }
        var reason = turnedAway(path)
        if (reason !== "") {
            refused = refused.concat([{ id: request.id, kind: kind, path: path, reason: reason }])
            failWith(request, reason, { endpoint: path, code: "auth_context_transition", message: reason })
            return request
        }
        requests = requests.concat([request])
        out = out.concat([request.id])
        if (cutting) {
            cutOff = cutOff.concat([request])
        }
        if (String(baseUrl).trim() === "") {
            failWith(request, "Base URL is not set.", { endpoint: path, code: "base_url_missing", message: "Base URL is not set." })
        }
        return request
    }
    function turnedAway(path) {
        if (emptying) {
            return emptyingReason
        }
        var choosing = path.indexOf("/api/v1/profiles/") === 0 && /\/select$/.test(path)
        if ((profileSwitching && !choosing) || (signingOut && path !== "/api/v1/auth/logout")) {
            return signingOut ? "Sign-out is in progress." : "Profile selection is in progress."
        }
        return ""
    }

    // ---- the status: fetchExtensionStatusSummary, updateExtensionStatusSummary ----
    function fetchExtensionStatusSummary() {
        record("fetchExtensionStatusSummary", [])
        statusRequestId += 1
        send("status", "GET", "/api/v1/extensions/status-summary", ({}), { key: "status", statusId: statusRequestId })
    }
    function statusAnswer(request, body) {
        // An answer to an older request than one already kept is thrown away, before anything.
        if (request.statusId < statusShownId) {
            return
        }
        if (!isObject(body)) {
            requestFailed("/api/v1/extensions/status-summary", "Extension status response was not an object.")
            return
        }
        statusShownId = request.statusId
        holdStatus((body.items instanceof Array) ? body.items : [], jsonInt(body.needsAttentionCount),
                   isObject(body.dockerRuntime) ? body.dockerRuntime : ({}))
    }
    function holdStatus(items, count, block) {
        var changed = false
        if (!same(items, raw.extensionsStatusItems)) {
            keep("extensionsStatusItems", items)
            changed = true
        }
        if (count !== extensionsNeedsAttentionCount) {
            extensionsNeedsAttentionCount = count
            changed = true
        }
        if (!same(block, raw.extensionsRuntimeStatus)) {
            keep("extensionsRuntimeStatus", block)
            changed = true
        }
        if (changed) {
            extensionsStatusSummaryChanged()
        }
    }
    function statusArrives(answer, which) { return succeed(pick(["status"], which), answer) }
    function statusFails(words, which, detail) { return fail(pick(["status"], which), words, detail) }

    // ---- turning on and off, a first copy, set-up tried again ----
    // The id goes into the address as it is (enableExtension, disableExtension).
    function enableExtension(extensionId) { toggle("enable", extensionId) }
    function disableExtension(extensionId) { toggle("disable", extensionId) }
    function toggle(kind, extensionId) {
        record(kind + "Extension", [extensionId])
        var trimmed = text(extensionId).trim()
        if (trimmed === "") {
            requestFailed("/api/v1/extensions/:id/" + kind, "Extension id is required.")
            return
        }
        send(kind, "POST", "/api/v1/extensions/" + trimmed + "/" + kind, ({}), { key: trimmed, extensionId: trimmed })
    }
    function toggleAnswer(request, body) {
        if (!isObject(body)) {
            requestFailed("/api/v1/extensions/:id/" + request.kind,
                          (request.kind === "enable" ? "Enable" : "Disable") + " response was not an object.")
            return
        }
        fetchExtensionsCatalog()
        fetchExtensionInstances()
        fetchExtensionStatusSummary()
    }
    function enableAnswers(which) { return succeed(pick(["enable"], which), { status: "enabled" }) }
    function enableFails(words, which, detail) { return fail(pick(["enable"], which), words, detail) }
    function disableAnswers(which) { return succeed(pick(["disable"], which), { status: "disabled" }) }
    function disableFails(words, which, detail) { return fail(pick(["disable"], which), words, detail) }

    // createExtensionInstance: a name and a config only when given; a config that cannot be read
    // is refused before sending.
    function createExtensionInstance(extensionId, instanceName, configJson) {
        record("createExtensionInstance", [extensionId, instanceName, configJson])
        var trimmed = text(extensionId).trim()
        if (trimmed === "") {
            requestFailed("/api/v1/extensions/:id/instances", "Extension id is required.")
            return
        }
        var body = {}
        if (text(instanceName).trim() !== "") {
            body.instanceName = text(instanceName).trim()
        }
        if (text(configJson).trim() !== "") {
            var parsed
            try {
                parsed = JSON.parse(text(configJson))
            } catch (unreadable) {
                requestFailed("/api/v1/extensions/:id/instances", "Config JSON is invalid.")
                return
            }
            if (parsed !== null) {
                body.config = parsed
            }
        }
        send("createInstance", "POST", "/api/v1/extensions/" + trimmed + "/instances", body, { key: trimmed, extensionId: trimmed })
    }
    function instanceAnswer(request, body) {
        if (!isObject(body)) {
            requestFailed("/api/v1/extensions/:id/instances", "Create instance response was not an object.")
            return
        }
        fetchExtensionInstances()
        fetchExtensionStatusSummary()
        fetchExtensionControlSurface(request.extensionId)
    }
    function instanceCreated(which) {
        var request = pick(["createInstance"], which)
        return succeed(request, { instance_id: "new-instance", extension_id: request !== null ? request.extensionId : "",
                                  instance_name: "default", enabled: true })
    }
    function instanceFails(words, which, detail) { return fail(pick(["createInstance"], which), words, detail) }

    // retryExtensionSetup: the status is read after success and after failure alike.
    function retryExtensionSetup(extensionId) {
        record("retryExtensionSetup", [extensionId])
        var trimmed = text(extensionId).trim()
        if (trimmed === "") {
            requestFailed("/api/v1/extension-setup/retry", "Extension id is required.")
            return
        }
        send("retry", "POST", "/api/v1/extension-setup/retry", { extension_id: trimmed }, { key: trimmed, extensionId: trimmed })
    }
    function retryAnswers(which) { return succeed(pick(["retry"], which), { setup_id: "setup-1", status: "started" }) }
    function retryFails(words, which, detail) { return fail(pick(["retry"], which), words, detail) }

    // ---- removing: uninstallExtension, uninstallMarketplaceExtension ----
    function uninstallExtension(extensionId) {
        record("uninstallExtension", [extensionId])
        var trimmed = text(extensionId).trim()
        if (trimmed === "") {
            requestFailed("/api/v1/extensions/:id/uninstall", "Extension id is required.")
            return
        }
        if (raw.extensionUninstallingIds.indexOf(trimmed) >= 0) {
            return
        }
        var name = displayName(trimmed)
        setUninstalling(trimmed, true)
        send("uninstall", "POST", "/api/v1/extensions/" + trimmed + "/uninstall", ({}), { key: trimmed, extensionId: trimmed, name: name })
    }
    // The id goes in the body; the answer's shape is not looked at.
    function uninstallMarketplaceExtension(extensionId) {
        record("uninstallMarketplaceExtension", [extensionId])
        var trimmed = text(extensionId).trim()
        var endpoint = "/api/v1/marketplace/installations/uninstall"
        if (trimmed === "") {
            requestFailed(endpoint, "Extension id is required.")
            return
        }
        if (raw.extensionUninstallingIds.indexOf(trimmed) >= 0) {
            return
        }
        var name = displayName(trimmed)
        setUninstalling(trimmed, true)
        send("storeUninstall", "POST", endpoint, { extension_id: trimmed }, { key: trimmed, extensionId: trimmed, name: name })
    }
    function uninstallAnswer(request, body) {
        if (request.kind === "uninstall" && !isObject(body)) {
            setUninstalling(request.extensionId, false)
            requestFailed("/api/v1/extensions/:id/uninstall", "Uninstall response was not an object.")
            return
        }
        removeInstalled(request.extensionId)
        setUninstalling(request.extensionId, false)
        extensionUninstalled(request.extensionId, request.name)
        fetchExtensionsCatalog()
        fetchExtensionInstances()
        fetchExtensionStatusSummary()
    }
    // The name the catalogue gives it, else its id (installedExtensionDisplayName).
    function displayName(extensionId) {
        var installed = raw.extensionsInstalled || []
        for (var i = 0; i < installed.length; ++i) {
            if (text(installed[i].extension_id) === extensionId) {
                var name = text(installed[i].name).trim()
                return name !== "" ? name : extensionId
            }
        }
        return extensionId
    }
    function setUninstalling(extensionId, on) {
        var held = raw.extensionUninstallingIds.slice()
        var at = held.indexOf(extensionId)
        if ((at >= 0) === on) {
            return
        }
        if (on) {
            held.push(extensionId)
        } else {
            held = held.filter(function(one) { return one !== extensionId })
        }
        keep("extensionUninstallingIds", held)
        extensionUninstallingChanged()
    }
    function removeInstalled(extensionId) {
        var left = (raw.extensionsInstalled || []).filter(function(one) { return text(one.extension_id) !== extensionId })
        if (same(left, raw.extensionsInstalled)) {
            return
        }
        keep("extensionsInstalled", left)
        extensionsCatalogChanged()
    }
    function uninstallAnswers(which) { return succeed(pick(["uninstall"], which), { status: "uninstalled" }) }
    function uninstallFails(words, which, detail) { return fail(pick(["uninstall"], which), words, detail) }
    function storeUninstallAnswers(which) { return succeed(pick(["storeUninstall"], which), { status: "uninstalled" }) }
    function storeUninstallFails(words, which, detail) { return fail(pick(["storeUninstall"], which), words, detail) }
    // The removal's own limit ran out: nothing answered, in the client's own words.
    function storeUninstallTimedOut(which) {
        var request = pick(["storeUninstall"], which)
        if (request === null) {
            return 0
        }
        var words = "No answer in time."
        return failWith(request, words, { endpoint: request.path, code: "timed_out", status: 0, message: words })
    }

    // ---- the add-on engine: resetExtensionsRuntime ----
    function resetExtensionsRuntime() {
        record("resetExtensionsRuntime", [])
        send("reset", "POST", "/api/v1/extensions/runtime/reset", ({}), { key: "reset" })
    }
    function resetAnswer(request, body) {
        if (!isObject(body)) {
            requestFailed("/api/v1/extensions/runtime/reset", "Runtime reset response was not an object.")
            return
        }
        var run = isObject(body.run) ? body.run : ({})
        if (Object.keys(run).length > 0 && !same(run, raw.extensionsReconcileRun)) {
            keep("extensionsReconcileRun", run)
        }
        extensionsRuntimeResetCompleted(jsonText(body.status), jsonText(body.message))
        fetchExtensionRuns()
        fetchExtensionInstances()
        fetchDesiredBlueprints()
        fetchExtensionStatusSummary()
        fetchLatestReconcileRun()
    }
    function resetAnswers(answer, which) { return succeed(pick(["reset"], which), answer) }
    function resetFails(words, which, detail) { return fail(pick(["reset"], which), words, detail) }

    // ---- the lists the client reads by itself ----
    // fetchExtensionInstances: a filtered read replaces the whole shared list; no guard.
    function fetchExtensionInstances(extensionId) {
        record("fetchExtensionInstances", [extensionId === undefined ? "" : extensionId])
        var path = "/api/v1/extensions/instances"
        if (text(extensionId).trim() !== "") {
            path += "?extension_id=" + encoded(text(extensionId))
        }
        send("instances", "GET", path, ({}), { key: "instances" })
    }
    function fetchExtensionRuns(limit) {
        record("fetchExtensionRuns", [limit === undefined ? 20 : limit])
        var wanted = limit === undefined ? 20 : whole(limit)
        send("runs", "GET", "/api/v1/extensions/runs?limit=" + (wanted > 0 ? wanted : 50), ({}), { key: "runs" })
    }
    function fetchDesiredBlueprints(applied) {
        record("fetchDesiredBlueprints", [applied === undefined ? "" : applied])
        var path = "/api/v1/extensions/desired-blueprints"
        var wanted = text(applied).trim().toLowerCase()
        if (wanted === "true" || wanted === "false") {
            path += "?applied=" + wanted
        }
        send("desired", "GET", path, ({}), { key: "desired" })
    }
    function fetchLatestReconcileRun() {
        record("fetchLatestReconcileRun", [])
        send("reconcile", "GET", "/api/v1/extensions/reconcile/latest", ({}), { key: "reconcile" })
    }
    function reconcileNow() {
        record("reconcileNow", [])
        send("reconcileNow", "POST", "/api/v1/extensions/reconcile/now", ({}), { key: "reconcileNow" })
    }
    function listAnswer(request, body) {
        var names = { instances: ["extensionsInstances", "/api/v1/extensions/instances", "Instances response was not a list."],
                      runs: ["extensionsRuns", "/api/v1/extensions/runs", "Runs response was not a list."],
                      desired: ["extensionsDesiredBlueprints", "/api/v1/extensions/desired-blueprints", "Desired blueprints response was not a list."],
                      secrets: ["extensionsSecrets", "/api/v1/extensions/secrets", "Secrets response was not a list."] }
        var which = names[request.kind]
        if (!(body instanceof Array)) {
            requestFailed(which[1], which[2])
            return
        }
        hold(which[0], body)
    }
    function reconcileAnswer(request, body) {
        var endpoint = request.kind === "reconcile" ? "/api/v1/extensions/reconcile/latest" : "/api/v1/extensions/reconcile/now"
        if (!isObject(body)) {
            requestFailed(endpoint, "Reconcile response was not an object.")
            return
        }
        hold("extensionsReconcileRun", isObject(body.run) ? body.run : ({}))
        if (request.kind === "reconcileNow") {
            fetchExtensionRuns()
            fetchExtensionInstances()
            fetchDesiredBlueprints()
        }
    }
    function instancesArrive(list, which) { return succeed(pick(["instances"], which), list) }
    function instancesFail(words, which, detail) { return fail(pick(["instances"], which), words, detail) }
    function runsArrive(list, which) { return succeed(pick(["runs"], which), list) }
    function runsFail(words, which, detail) { return fail(pick(["runs"], which), words, detail) }
    function desiredArrive(list, which) { return succeed(pick(["desired"], which), list) }
    function desiredFail(words, which, detail) { return fail(pick(["desired"], which), words, detail) }
    function reconcileArrives(answer, which) { return succeed(pick(["reconcile"], which), answer) }
    function reconcileNowAnswers(answer, which) { return succeed(pick(["reconcileNow"], which), answer) }
    function reconcileFails(words, which, detail) { return fail(pick(["reconcile", "reconcileNow"], which), words, detail) }

    // ---- one add-on's page: the control surface ----
    // extensionControlPath: the id and the action percent-encoded, the copy as a query.
    function controlPath(extensionId, instanceId, actionId) {
        var path = "/api/v1/extensions/" + encoded(extensionId) + "/control-surface"
        if (text(actionId).trim() !== "") {
            path += "/actions/" + encoded(text(actionId).trim())
        }
        if (text(instanceId).trim() !== "") {
            path += "?instanceId=" + encoded(text(instanceId).trim())
        }
        return path
    }
    function raiseControl() {
        if (!extensionControlLoading) {
            extensionControlLoading = true
        }
    }
    function lowerControl() {
        if (extensionControlLoading) {
            extensionControlLoading = false
        }
    }
    function fetchExtensionControlSurface(extensionId) {
        fetchExtensionControlSurfaceForInstance(extensionId, "")
    }
    function fetchExtensionControlSurfaceForInstance(extensionId, instanceId) {
        record("fetchExtensionControlSurfaceForInstance", [extensionId, instanceId])
        var trimmed = text(extensionId).trim()
        if (trimmed === "") {
            requestFailed("/api/v1/extensions/:id/control-surface", "Extension id is required.")
            return
        }
        controlRequestId += 1
        raiseControl()
        send("controlSurface", "GET", controlPath(trimmed, instanceId, ""), ({}),
             { key: trimmed, extensionId: trimmed, instanceId: text(instanceId).trim(), controlId: controlRequestId })
    }
    function updateExtensionControlSurfaceSettings(extensionId, values) {
        updateExtensionControlSurfaceSettingsForInstance(extensionId, "", values)
    }
    // The values as handed, in { values }; a key's value is not kept (see hideValues()).
    function updateExtensionControlSurfaceSettingsForInstance(extensionId, instanceId, values) {
        var given = isObject(values) ? values : ({})
        var hidden = hideValues(given)
        record("updateExtensionControlSurfaceSettingsForInstance", [extensionId, instanceId, hidden.values])
        var trimmed = text(extensionId).trim()
        if (trimmed === "") {
            requestFailed("/api/v1/extensions/:id/control-surface", "Extension id is required.")
            return
        }
        controlRequestId += 1
        raiseControl()
        var fieldIds = Object.keys(given).sort()
        send("saveSettings", "PUT", controlPath(trimmed, instanceId, ""), { values: hidden.values },
             { key: trimmed, extensionId: trimmed, instanceId: text(instanceId).trim(), controlId: controlRequestId,
               fieldIds: fieldIds, hidden: hidden.prints })
    }
    function invokeExtensionControlAction(extensionId, actionId, params) {
        invokeExtensionControlActionForInstance(extensionId, "", actionId, params)
    }
    // The params only when there are some, in { params }.
    function invokeExtensionControlActionForInstance(extensionId, instanceId, actionId, params) {
        var given = isObject(params) ? params : ({})
        var hidden = hideValues(given)
        record("invokeExtensionControlActionForInstance", [extensionId, instanceId, actionId, hidden.values])
        var trimmed = text(extensionId).trim()
        var action = text(actionId).trim()
        if (trimmed === "" || action === "") {
            requestFailed("/api/v1/extensions/:id/control-surface/actions/:action_id", "Extension id and action id are required.")
            return
        }
        controlRequestId += 1
        raiseControl()
        send("action", "POST", controlPath(trimmed, instanceId, action),
             Object.keys(given).length > 0 ? { params: hidden.values } : ({}),
             { key: trimmed, extensionId: trimmed, instanceId: text(instanceId).trim(), actionId: action,
               controlId: controlRequestId, hidden: hidden.prints })
    }
    function surfaceAnswer(request, body) {
        var newest = request.controlId === controlRequestId
        if (request.kind === "controlSurface") {
            if (!newest) {
                return
            }
            if (!isObject(body)) {
                lowerControl()
                requestFailed("/api/v1/extensions/:id/control-surface", "Control surface response was not an object.")
                return
            }
            hold("extensionControlSurface", body)
            lowerControl()
            return
        }
        if (!isObject(body)) {
            if (newest) {
                lowerControl()
                if (request.kind === "saveSettings") {
                    requestFailed("/api/v1/extensions/:id/control-surface", "Control surface update response was not an object.")
                } else {
                    requestFailed("/api/v1/extensions/:id/control-surface/actions/:action_id", "Control action response was not an object.")
                }
            }
            return
        }
        if (request.kind === "saveSettings") {
            if (newest) {
                hold("extensionControlSurface", body)
                lowerControl()
            }
            extensionControlSettingsUpdated(request.extensionId, request.instanceId, foreign(request.fieldIds))
            return
        }
        if (newest) {
            hold("extensionControlSurface", isObject(body.controlSurface) ? body.controlSurface : ({}))
            lowerControl()
        }
        extensionControlActionCompleted(request.extensionId, request.actionId, jsonText(body.message))
    }
    function surfaceArrives(surface, which) { return succeed(pick(["controlSurface"], which), surface) }
    function surfaceFails(words, which, detail) { return fail(pick(["controlSurface"], which), words, detail) }
    function settingsSaved(surface, which) { return succeed(pick(["saveSettings"], which), surface) }
    function saveFails(words, which, detail) { return fail(pick(["saveSettings"], which), words, detail) }
    function actionAnswers(answer, which) { return succeed(pick(["action"], which), answer) }
    function actionFails(words, which, detail) { return fail(pick(["action"], which), words, detail) }

    // ---- an account connected in the browser: start and check its set-up ----
    function accountSetupPath(extensionId, instanceId, setupId) {
        var path = "/api/v1/extensions/" + encoded(extensionId) + "/instances/" + encoded(instanceId) + "/account-setup"
        if (text(setupId).trim() !== "") {
            path += "/" + encoded(text(setupId).trim())
        }
        return path
    }
    function startExtensionAccountSetup(extensionId, instanceId) {
        record("startExtensionAccountSetup", [extensionId, instanceId])
        var id = text(extensionId).trim(), instance = text(instanceId).trim()
        var endpoint = accountSetupPath(id, instance, "")
        if (id === "" || instance === "") {
            requestFailed(endpoint, "Extension and instance ids are required.")
            return
        }
        send("accountSetup", "POST", endpoint, ({}), { key: id, extensionId: id, instanceId: instance })
    }
    function checkExtensionAccountSetup(extensionId, instanceId, setupId) {
        record("checkExtensionAccountSetup", [extensionId, instanceId, setupId])
        var id = text(extensionId).trim(), instance = text(instanceId).trim(), setup = text(setupId).trim()
        var endpoint = accountSetupPath(id, instance, setup)
        if (id === "" || instance === "" || setup === "") {
            requestFailed(endpoint, "Extension, instance, and setup ids are required.")
            return
        }
        send("accountSetupCheck", "GET", endpoint, ({}), { key: setup, extensionId: id, instanceId: instance, setupId: setup })
    }
    function accountSetupAnswer(request, body) {
        if (request.kind === "accountSetup") {
            if (!isObject(body)) {
                requestFailed(request.path, "Account setup response was not an object.")
                return
            }
            var setupId = jsonText(body.setupId).trim()
            var configureUrl = jsonText(body.configureUrl).trim()
            if (setupId === "" || configureUrl === "") {
                requestFailed(request.path, "Account setup response was incomplete.")
                return
            }
            extensionAccountSetupStarted(request.extensionId, request.instanceId, setupId, configureUrl)
            return
        }
        if (!isObject(body)) {
            requestFailed(request.path, "Account setup status was not an object.")
            return
        }
        var completed = body.completed === true
        extensionAccountSetupStatusReceived(request.extensionId, request.instanceId, request.setupId, completed)
        if (completed) {
            extensionAccountSetupCompleted(request.extensionId, request.instanceId, request.setupId)
        }
    }
    function accountSetupStarts(answer, which) { return succeed(pick(["accountSetup"], which), answer) }
    function accountSetupChecked(answer, which) { return succeed(pick(["accountSetupCheck"], which), answer) }
    function accountSetupFails(words, which, detail) { return fail(pick(["accountSetup", "accountSetupCheck"], which), words, detail) }
    function accountSetupGone(which) {
        return fail(pick(["accountSetupCheck"], which), "account setup session not found", { status: 404, code: "not_found" })
    }
    function accountSetupExpired(which) {
        return fail(pick(["accountSetupCheck"], which), "account setup session expired", { status: 410, code: "account_setup_expired" })
    }

    // ---- saved keys: fetchInstanceSecrets, createSecret, updateSecret, deleteSecret ----
    // Only the names come back; a value goes out once and is never kept here.
    function fetchInstanceSecrets(instanceId) {
        record("fetchInstanceSecrets", [instanceId === undefined ? "" : instanceId])
        var trimmed = text(instanceId).trim()
        var path = trimmed === "" ? "/api/v1/extensions/secrets"
                                  : "/api/v1/extensions/secrets?scope=instance&scopeId=" + encoded(trimmed)
        send("secrets", "GET", path, ({}), { key: "secrets" })
    }
    // The scope, key and copy trimmed; the value sent as given.
    function createSecret(scope, scopeId, key, value, rotatable) {
        record("createSecret", [scope, scopeId, key, "<hidden>", rotatable === true])
        var trimmedScope = text(scope).trim(), trimmedKey = text(key).trim(), trimmedId = text(scopeId).trim()
        if (trimmedScope === "" || trimmedKey === "") {
            requestFailed("/api/v1/extensions/secrets", "Scope and key are required.")
            return
        }
        if ((trimmedScope === "instance" || trimmedScope === "provider") && trimmedId === "") {
            requestFailed("/api/v1/extensions/secrets", "Scope id is required for instance/provider secrets.")
            return
        }
        var body = { scope: trimmedScope, key: trimmedKey, value: "<hidden>" }
        if (trimmedId !== "") {
            body.scopeId = trimmedId
        }
        if (rotatable === true) {
            body.rotatable = true
        }
        send("createSecret", "POST", "/api/v1/extensions/secrets", body,
             { key: trimmedKey, scope: trimmedScope, scopeId: trimmedId, secretKey: trimmedKey, rotatable: rotatable === true,
               hidden: [fingerprint(text(value))] })
    }
    function createInstanceSecret(instanceId, key, value, rotatable) {
        createSecret("instance", instanceId, key, value, rotatable)
    }
    function updateSecret(secretId, value) {
        record("updateSecret", [secretId, "<hidden>"])
        var trimmed = text(secretId).trim()
        if (trimmed === "") {
            requestFailed("/api/v1/extensions/secrets/:id", "Secret id is required.")
            return
        }
        if (text(value).trim() === "") {
            requestFailed("/api/v1/extensions/secrets/:id", "Secret value is required.")
            return
        }
        send("updateSecret", "PATCH", "/api/v1/extensions/secrets/" + encoded(trimmed), { value: "<hidden>" },
             { key: trimmed, secretId: trimmed, hidden: [fingerprint(text(value))] })
    }
    function deleteSecret(secretId) {
        record("deleteSecret", [secretId])
        var trimmed = text(secretId).trim()
        if (trimmed === "") {
            requestFailed("/api/v1/extensions/secrets/:id", "Secret id is required.")
            return
        }
        send("deleteSecret", "DELETE", "/api/v1/extensions/secrets/" + encoded(trimmed), ({}), { key: trimmed, secretId: trimmed })
    }
    function secretChangeAnswer(request, body) {
        var words = { createSecret: ["/api/v1/extensions/secrets", "Create secret response was not an object."],
                      updateSecret: ["/api/v1/extensions/secrets/:id", "Update secret response was not an object."],
                      deleteSecret: ["/api/v1/extensions/secrets/:id", "Delete secret response was not an object."] }
        if (!isObject(body)) {
            requestFailed(words[request.kind][0], words[request.kind][1])
            return
        }
        fetchInstanceSecrets()
    }
    function secretsArrive(list, which) { return succeed(pick(["secrets"], which), list) }
    function secretsFail(words, which, detail) { return fail(pick(["secrets"], which), words, detail) }
    // The server refuses a key it already holds for that scope, copy and key; the client's own
    // list stands in for what the server holds.
    function secretCreated(which, record) {
        var request = pick(["createSecret"], which)
        if (request === null) {
            return 0
        }
        var held = raw.extensionsSecrets || []
        for (var i = 0; i < held.length; ++i) {
            if (text(held[i].scope) === request.scope && text(held[i].scopeId) === request.scopeId
                    && text(held[i].key) === request.secretKey) {
                return fail(request, "secret already exists", { status: 409, code: "conflict" })
            }
        }
        return succeed(request, record || { secretId: "created-" + request.id, scope: request.scope,
                                            scopeId: request.scopeId === "" ? null : request.scopeId,
                                            key: request.secretKey, createdAt: "2026-11-30T12:00:00Z",
                                            rotatable: request.rotatable })
    }
    function secretUpdated(which, record) {
        var request = pick(["updateSecret"], which)
        return succeed(request, record || { secretId: request !== null ? request.secretId : "", scope: "instance",
                                            scopeId: null, key: "", createdAt: "2026-11-30T12:00:00Z", rotatable: true })
    }
    function secretDeleted(which) { return succeed(pick(["deleteSecret"], which), { status: "deleted" }) }
    function secretFails(words, which, detail) {
        return fail(pick(["createSecret", "updateSecret", "deleteSecret"], which), words, detail)
    }
    // How many requests carried this value. Only a fingerprint of each is kept.
    function timesSent(value) {
        var print = fingerprint(text(value))
        return requests.filter(function(one) { return one.hidden.indexOf(print) >= 0 }).length
    }
    function fingerprint(value) {
        var hash = 5381
        for (var i = 0; i < value.length; ++i) {
            hash = ((hash * 33) ^ value.charCodeAt(i)) >>> 0
        }
        return value.length + ":" + hash
    }
    // A value of a key, a password or a secret field of the page held now, or of a name that
    // says it is one, is noted as "<hidden>".
    function hideValues(values) {
        var shown = {}, prints = []
        for (var name in values) {
            if (secretField(name)) {
                shown[name] = "<hidden>"
                prints.push(fingerprint(text(values[name])))
            } else {
                shown[name] = copy(values[name])
            }
        }
        return { values: shown, prints: prints }
    }
    function secretField(name) {
        if (/pass|secret|token|api_?key/i.test(name)) {
            return true
        }
        var sections = (raw.extensionControlSurface || ({})).sections || []
        for (var s = 0; s < sections.length; ++s) {
            var fields = sections[s].fields || []
            for (var f = 0; f < fields.length; ++f) {
                if (fields[f].id === name && (fields[f].secret === true || fields[f].fieldType === "password")) {
                    return true
                }
            }
        }
        return false
    }

    // ---- how a request ends ----
    function answerOf(request, body) {
        switch (request.kind) {
        case "status": return statusAnswer(request, body)
        case "enable": case "disable": return toggleAnswer(request, body)
        case "createInstance": return instanceAnswer(request, body)
        case "retry": return fetchExtensionStatusSummary()
        case "uninstall": case "storeUninstall": return uninstallAnswer(request, body)
        case "reset": return resetAnswer(request, body)
        case "instances": case "runs": case "desired": case "secrets": return listAnswer(request, body)
        case "reconcile": case "reconcileNow": return reconcileAnswer(request, body)
        case "controlSurface": case "saveSettings": case "action": return surfaceAnswer(request, body)
        case "accountSetup": case "accountSetupCheck": return accountSetupAnswer(request, body)
        case "createSecret": case "updateSecret": case "deleteSecret": return secretChangeAnswer(request, body)
        case "logout": return logoutAnswer()
        case "selectProfile": return selectAnswer(request, body)
        // FindClient's own
        case "targets": return targetsAnswer(request, body)
        case "search": return searchAnswer(request, body)
        case "preferences": case "savePreferences": case "saveStreams": return preferencesAnswer(request, body)
        case "addToManager": case "addToAcquisition": case "addScoped": return addAnswer(request, body)
        case "preview": return previewAnswer(request, body)
        case "catalog": case "catalogRefresh": return catalogAnswer(request, body)
        default: return reviewAnswer(request, body)
        }
    }
    // Each request's own failure handler, which runs before the two failure signals
    // (emitRequestError).
    function failureOf(request) {
        switch (request.kind) {
        case "uninstall":
            setUninstalling(request.extensionId, false)
            return
        case "storeUninstall":
            setUninstalling(request.extensionId, false)
            fetchExtensionStatusSummary()
            return
        case "retry":
            fetchExtensionStatusSummary()
            return
        case "controlSurface": case "saveSettings": case "action":
            if (request.controlId === controlRequestId) {
                lowerControl()
            }
            return
        case "selectProfile":
            profileSwitching = false
            return
        case "logout":
            logoutAnswer()
            return
        case "targets": case "search":
            if (request.findId === findRequestId) {
                lowerFind()
            }
            return
        case "preview":
            if (request.previewId === previewRequestId) {
                lowerPreview()
            }
            return
        case "addToManager": case "addToAcquisition": case "addScoped":
            lowerAdd()
            return
        }
    }
    // FindClient's, with the client's own words for the server's set-up refusal on the routes
    // where it rewrites them (addAnswerWords, saysSetUpNeededPlainly). A 401 as FindClient takes
    // it: a request that went out carrying a sign-in signs out (the slots emptied, the sign-in
    // forgotten, then authExpired); one that went out with none only fails, as any other would.
    function fail(request, words, detail) {
        if (request === null) {
            return 0
        }
        var message = text(words).trim() === "" ? "Request failed." : text(words).trim()
        var given = isObject(detail) ? detail : ({})
        var status = has(given, "status") ? whole(given.status) : 500
        if (status === 401 && !request.retried && hasRefreshToken) {
            request.retried = true
            request.renewing = true
            refreshInFlight = true
            return 0
        }
        var error = { endpoint: request.path, message: message }
        if (status > 0) {
            error.status = status
        }
        if (text(given.code).trim() !== "") {
            error.code = text(given.code).trim()
        }
        if (isObject(given.details)) {
            error.details = copy(given.details)
            if (has(given.details, "retry")) {
                error.retry = copy(given.details.retry)
            }
            if (has(given.details, "fallback")) {
                error.fallback = copy(given.details.fallback)
            }
        }
        if (status === 409 && error.code === "conflict" && message === shopSetUpNeeded
                && saysSetUpNeededPlainly(request.method, request.path)) {
            message = setUpSentence
            error.message = message
        }
        if (status === 401 && request.sentWithSignIn && !refreshInFlight) {
            forgetSignIn()
            authExpired(message)
        }
        return failWith(request, message, error)
    }
    function saysSetUpNeededPlainly(method, path) {
        var route = String(path).split("?")[0]
        if (route.indexOf("/api/v1/extensions/") === 0 || route.indexOf("/api/v1/network/protection/") === 0) {
            return true
        }
        if (method === "POST") {
            return route === "/api/v1/extension-setup/retry"
                || /^\/api\/v1\/library\/(items\/[^\/]+\/restore-blocked-episodes|episodes\/[^\/]+\/restore)$/.test(route)
        }
        if (method === "DELETE") {
            return /^\/api\/v1\/library\/(items|episodes)\/[^\/]+$/.test(route)
        }
        return false
    }
    function requestFails(kinds, words, which, detail) {
        return fail(pick((kinds instanceof Array) ? kinds : [kinds], which), words, detail)
    }
    // The server's two refusals of what only its owner may do: a person who is not its owner,
    // and a server that cannot tell yet who its owner is.
    function refuseNotOwner(kind, which) {
        var request = pick([kind], which)
        if (request !== null && request.kind === "storeUninstall") {
            return fail(request, "current server owner authorization is required", { status: 403, code: "forbidden" })
        }
        return fail(request, ownerOnlySentence, { status: 403, code: "owner_only" })
    }
    function refuseOwnerNotTold(kind, which) {
        return fail(pick([kind], which), shopSetUpNeeded, { status: 409, code: "conflict" })
    }

    // ---- a sign-out, a change of server, a change of profile ----
    // cancelOutstandingRequests: the page's flag lowered and the marks cleared first, with the
    // sign-in still held (what is asked for there goes, and is cut off with the rest: Qt's
    // "Operation canceled", no status); then everything out is dropped (FindClient's
    // dropEverything); then the add-on slots are emptied. Returns the tickets to end.
    function cancelOutstanding(reason, options) {
        catalogRequestId += 1
        controlRequestId += 1
        signingOut = false
        profileSwitching = false
        cutting = true
        cutOff = []
        lowerControl()
        if (raw.extensionUninstallingIds.length > 0) {
            keep("extensionUninstallingIds", [])
            extensionUninstallingChanged()
        }
        cutting = false
        var cut = cutOff
        cutOff = []
        for (var i = 0; i < cut.length; ++i) {
            if (out.indexOf(cut[i].id) >= 0) {
                fail(cut[i], "Operation canceled", { status: 0 })
            }
        }
        var ending = dropEverything(reason, options)
        emptyAddOnSlots(reason)
        return ending
    }
    // clearExtensionsState: every add-on slot emptied FIRST, so that a page that hears one
    // signal and reads another slot already reads it empty; only then is each change told, once,
    // only where the slot held something, in the client's order (catalogue, copies, keys, plan,
    // run, runs, latest reconcile run, desired blueprints, status, add-on's page, the page's flag,
    // removal marks). What is asked for from inside the signals is turned away.
    //
    // A slot whose change the client tells with a signal of its own (the catalogue, the status,
    // the marks, and the plan's and run's companions) is given its empty value at once: its
    // property's own change signal is this stand-in's, not the client's. A slot the client tells
    // through its property's change signal (copies, keys, plan, run, runs, reconcile run, desired
    // blueprints, the add-on's page) has only the client's copy emptied at once; the views handed
    // out before read that copy, so they read empty from then on, and the property is given its
    // new empty view at its turn, which is the telling.
    function emptyAddOnSlots(reason) {
        var catalog = raw.extensionsInstalled.length > 0 || raw.extensionsAvailable.length > 0 || raw.extensionsCore.length > 0
        var instances = raw.extensionsInstances.length > 0
        var secrets = raw.extensionsSecrets.length > 0
        var plan = filled(raw.extensionsPlan) || raw.extensionsPlanConflicts.length > 0 || extensionsPlanId !== ""
        var run = filled(raw.extensionsRun) || raw.extensionsRunSteps.length > 0 || extensionsRunId !== ""
        var runs = raw.extensionsRuns.length > 0
        var reconcile = filled(raw.extensionsReconcileRun)
        var desired = raw.extensionsDesiredBlueprints.length > 0
        var status = raw.extensionsStatusItems.length > 0 || extensionsNeedsAttentionCount !== 0
                || filled(raw.extensionsRuntimeStatus)
        var surface = filled(raw.extensionControlSurface)
        var loading = extensionControlLoading
        var uninstalling = raw.extensionUninstallingIds.length > 0
        if (!catalog && !instances && !secrets && !plan && !run && !runs && !reconcile && !desired
                && !status && !surface && !loading && !uninstalling) {
            return
        }

        // Every slot emptied, nothing of the client's told yet.
        keep("extensionsInstalled", [])
        keep("extensionsAvailable", [])
        keep("extensionsCore", [])
        raw.extensionsInstances = []
        raw.extensionsSecrets = []
        raw.extensionsPlan = ({})
        keep("extensionsPlanConflicts", [])
        extensionsPlanId = ""
        raw.extensionsRun = ({})
        keep("extensionsRunSteps", [])
        extensionsRunId = ""
        raw.extensionsRuns = []
        raw.extensionsReconcileRun = ({})
        raw.extensionsDesiredBlueprints = []
        keep("extensionsStatusItems", [])
        extensionsNeedsAttentionCount = 0
        keep("extensionsRuntimeStatus", ({}))
        raw.extensionControlSurface = ({})
        keep("extensionUninstallingIds", [])

        // Then the changes told, in the client's order, with the reason kept around them.
        var was = emptying, wasReason = emptyingReason
        emptying = true
        emptyingReason = reason
        if (catalog) {
            extensionsCatalogChanged()
        }
        if (instances) {
            keep("extensionsInstances", [])
        }
        if (secrets) {
            keep("extensionsSecrets", [])
        }
        if (plan) {
            keep("extensionsPlan", ({}))
        }
        if (run) {
            keep("extensionsRun", ({}))
        }
        if (runs) {
            keep("extensionsRuns", [])
        }
        if (reconcile) {
            keep("extensionsReconcileRun", ({}))
        }
        if (desired) {
            keep("extensionsDesiredBlueprints", [])
        }
        if (status) {
            extensionsStatusSummaryChanged()
        }
        if (surface) {
            keep("extensionControlSurface", ({}))
        }
        if (loading) {
            lowerControl()
        }
        if (uninstalling) {
            extensionUninstallingChanged()
        }
        emptying = was
        emptyingReason = wasReason
    }
    // clearAuthenticationState and setAuthToken(""): the slots are emptied while the sign-in is
    // still held, then it goes.
    function forgetSignIn() {
        signingOut = false
        profileSwitching = false
        if (authToken !== "") {
            emptyAddOnSlots("Signed out.")
        }
        authToken = ""
        hasRefreshToken = false
        keep("capabilities", [])
        homeRole = ""
        activeProfileName = ""
    }
    // signOutTellingServer (and logout with no sign-in).
    function signOut(options) {
        var ending = cancelOutstanding("Signed out.", options)
        endDropped(ending)
        forgetSignIn()
        logoutCompleted()
    }
    // logout with a sign-in: the cancel, then the sign-in KEPT until the server answers; every
    // other call is turned away meanwhile.
    function beginLogout(options) {
        record("logout", [])
        var ending = cancelOutstanding("Signed out.", options)
        endDropped(ending)
        if (authToken === "") {
            forgetSignIn()
            logoutCompleted()
            return
        }
        signingOut = true
        send("logout", "POST", "/api/v1/auth/logout", ({}), { key: "logout" })
    }
    function logoutAnswer() {
        signingOut = false
        forgetSignIn()
        logoutCompleted()
    }
    function logoutAnswered(which) { return succeed(pick(["logout"], which), ({})) }
    function logoutFails(words, which, detail) { return fail(pick(["logout"], which), words, detail) }
    // setBaseUrl to another address.
    function changeServer(url, options) {
        var next = serverAddress(url)
        if (next === baseUrl) {
            return
        }
        if (baseUrl !== "") {
            var ending = cancelOutstanding("Server changed.", options)
            endDropped(ending)
            forgetSignIn()
        }
        baseUrl = next
    }
    // selectProfile: the cancel, then the profile's request; the sign-in stays as it is until
    // the answer.
    function selectProfile(profileId, pin) {
        record("selectProfile", [profileId, text(pin) === "" ? "" : "<hidden>"])
        var trimmed = text(profileId).trim()
        if (trimmed === "") {
            requestFailed("/api/v1/profiles", "Profile id is required.")
            return
        }
        var ending = cancelOutstanding("Profile changed.")
        endDropped(ending)
        profileSwitching = true
        var body = {}, prints = []
        if (text(pin) !== "") {
            body.pin = "<hidden>"
            prints.push(fingerprint(text(pin)))
        }
        send("selectProfile", "POST", "/api/v1/profiles/" + encoded(trimmed) + "/select", body,
             { key: trimmed, profileId: trimmed, hidden: prints })
    }
    function selectAnswer(request, body) {
        if (!isObject(body)) {
            profileSwitching = false
            requestFailed("/api/v1/profiles", "Unexpected profile-selection response.")
            return
        }
        if (text(body.token) !== "" && text(body.token) !== authToken) {
            authToken = text(body.token)
        }
        if (has(body, "role")) {
            homeRole = text(body.role)
        }
        profileSwitching = false
        profileSelected(request.profileId)
    }
    function profileSelectAnswers(token, role, which) {
        return succeed(pick(["selectProfile"], which), { token: text(token), role: text(role) })
    }
    function profileSelectFails(words, which, detail) { return fail(pick(["selectProfile"], which), words, detail) }

    // ---- the sign-in's end, as one add-on's page asks about it before opening its own page ----
    // accessTokenExpired: no sign-in counts as run out; an end not known, or one that cannot be
    // read, counts as not run out; else the end is compared with now plus the margin asked for.
    property string accessTokenExpiresAt: ""
    function accessTokenExpired(skewSeconds) {
        if (text(authToken).trim() === "") {
            return true
        }
        var said = text(accessTokenExpiresAt).trim()
        if (said === "") {
            return false
        }
        var ends = new Date(said)
        if (isNaN(ends.getTime())) {
            return false
        }
        return ends.getTime() <= Date.now() + Math.max(0, whole(skewSeconds)) * 1000
    }
    // expireAuth: with a renewal kept it only renews, and says nothing; without one the sign-in
    // is forgotten (the add-on slots emptied first, as clearAuthenticationState does) and
    // authExpired is told with the message, or the client's own words when it is empty.
    function expireAuth(message) {
        record("expireAuth", [])
        if (hasRefreshToken) {
            refreshInFlight = true
            return
        }
        var detail = text(message).trim() === "" ? "Session expired. Please sign in again." : text(message).trim()
        forgetSignIn()
        authExpired(detail)
    }

    // ---- installExtensionSource: an extra that is not installed but can be ----
    // Refused before sending with neither an address nor a file. The answer is not looked at
    // beyond its shape; the client then reads the catalogue, the copies and the status.
    function installExtensionSource(downloadUrl, packagePath) {
        record("installExtensionSource", [downloadUrl, packagePath === undefined ? "" : packagePath])
        var url = text(downloadUrl).trim(), path = text(packagePath).trim()
        if (url === "" && path === "") {
            requestFailed("/api/v1/extensions/install", "Download URL or package path is required.")
            return
        }
        var body = {}
        if (url !== "") {
            body.downloadUrl = url
        }
        if (path !== "") {
            body.packagePath = path
        }
        send("install", "POST", "/api/v1/extensions/install", body, { key: url !== "" ? url : path })
    }
    function installAnswers(which) {
        var request = pick(["install"], which)
        if (request === null) {
            return 0
        }
        runAnswer(request, function() {
            root.fetchExtensionsCatalog()
            root.fetchExtensionInstances()
            root.fetchExtensionStatusSummary()
        })
        return settle(request, false)
    }
    function installFails(words, which, detail) { return fail(pick(["install"], which), words, detail) }

    // ---- for a test that needs the slots held before it starts ----
    // Each value is taken as the client would hold it, and each group tells once, as the client
    // tells it, only where it differs.
    function setAddOns(values) {
        var given = values || ({})
        function put(name) {
            if (has(given, name) && !same(given[name], raw[name])) {
                keep(name, given[name])
                return true
            }
            return false
        }
        var catalog = put("extensionsInstalled")
        catalog = put("extensionsAvailable") || catalog
        catalog = put("extensionsCore") || catalog
        if (catalog) {
            extensionsCatalogChanged()
        }
        put("extensionsInstances")
        put("extensionsSecrets")
        var plan = put("extensionsPlanConflicts")
        if (has(given, "extensionsPlanId") && text(given.extensionsPlanId) !== extensionsPlanId) {
            extensionsPlanId = text(given.extensionsPlanId)
            plan = true
        }
        if (!put("extensionsPlan") && plan) {
            keep("extensionsPlan", raw.extensionsPlan)
        }
        var run = put("extensionsRunSteps")
        if (has(given, "extensionsRunId") && text(given.extensionsRunId) !== extensionsRunId) {
            extensionsRunId = text(given.extensionsRunId)
            run = true
        }
        if (!put("extensionsRun") && run) {
            keep("extensionsRun", raw.extensionsRun)
        }
        put("extensionsRuns")
        put("extensionsReconcileRun")
        put("extensionsDesiredBlueprints")
        var status = put("extensionsStatusItems")
        if (has(given, "extensionsNeedsAttentionCount") && whole(given.extensionsNeedsAttentionCount) !== extensionsNeedsAttentionCount) {
            extensionsNeedsAttentionCount = whole(given.extensionsNeedsAttentionCount)
            status = true
        }
        status = put("extensionsRuntimeStatus") || status
        if (status) {
            extensionsStatusSummaryChanged()
        }
        put("extensionControlSurface")
        if (has(given, "extensionControlLoading")) {
            extensionControlLoading = given.extensionControlLoading === true
        }
        if (put("extensionUninstallingIds")) {
            extensionUninstallingChanged()
        }
    }

    // ---- the client's own conversions ----
    // QUrl::toPercentEncoding: everything but letters, digits and - . _ ~ is encoded.
    function encoded(value) {
        return encodeURIComponent(String(value)).replace(/[!'()*]/g, function(c) {
            return "%" + c.charCodeAt(0).toString(16).toUpperCase()
        })
    }
    // QJsonValue::toInt and toString: a whole number, a string; anything else gives nothing.
    function jsonInt(value) {
        return typeof value === "number" && isFinite(value) && Math.floor(value) === value ? value : 0
    }
    function jsonText(value) {
        return typeof value === "string" ? value : ""
    }
    function filled(map) {
        return isObject(map) && Object.keys(map).length > 0
    }

    // ---- the sample add-ons (the sample server's answers, trimmed) ----
    readonly property var ids: ({
        debrid: "elixir.modules.debrid",
        qbittorrent: "elixir.modules.qbittorrent",
        nzbget: "elixir.modules.nzbget",
        arrStack: "elx:standinpublisheraaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/arr-stack",
        setupPart: "stack.98a1d7b3.setup",
        prowlarr: "stack.98a1d7b3.prowlarr",
        radarr: "stack.98a1d7b3.radarr",
        sonarr: "stack.98a1d7b3.sonarr",
        nzbgeek: "stack.98a1d7b3.nzbgeek",
        localChannels: "elx:standinpublisheraaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/m3u-xmltv-live",
        torrentio: "elx:standinpublisheraaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/torrentio-source"
    })
    function readyItem(id, name, version, trust, description, extra) {
        var item = { extensionId: id, name: name, version: version, kind: "module", trustLevel: trust, enabled: true,
                     severity: "ready", statusCode: "ready", label: "Ready", description: description,
                     primaryAction: "open", primaryActionLabel: "Open", canUninstall: false }
        for (var key in extra) {
            item[key] = extra[key]
        }
        return item
    }
    function nzbgeekExtra() {
        return { extensionId: ids.nzbgeek, title: "NZBGeek",
                 description: "Add your NZBGeek account to Prowlarr for more Usenet search results.",
                 severity: "available", statusCode: "optional_not_set_up", label: "Not set up", action: "activate",
                 actionLabel: "Add API key", requiredFields: ["api_key"], secretKeys: ["indexer.nzbgeek.api_key"],
                 secretScopeInstanceId: "dc3eaad6-0ec7-57cb-9180-87b3498f4bbb" }
    }
    // Six cards once a set is folded: Arr Stack (a set of four parts, one of them its own set-up,
    // with the extra NZBGeek), Debrid (not started), Local Channels, Torrent downloader,
    // Torrentio, Usenet downloader (not set up).
    function sampleStatus() {
        var one = "1 instance configured and working normally."
        return { needsAttentionCount: 1, items: [
            { extensionId: ids.debrid, name: "Debrid", version: "1.0.0", kind: "module", trustLevel: "verified", enabled: true,
              severity: "attention", statusCode: "missing_instance", label: "Not started",
              description: "Start this extension to use it.", primaryAction: "finish_setup", primaryActionLabel: "Start",
              canUninstall: false },
            readyItem(ids.setupPart, "Arr Stack", "1.2.0", "community", "This stack is installed and ready to use.",
                      { kind: "blueprint", optionalAddons: [nzbgeekExtra()], bundleId: ids.arrStack }),
            readyItem(ids.arrStack, "Arr Stack", "1.2.0", "community", "This stack is set up and ready to use.",
                      { optionalAddons: [nzbgeekExtra()], bundleMemberCount: 4, canUninstall: true }),
            readyItem(ids.localChannels, "Local Channels", "1.1.0", "community", one, { canUninstall: true }),
            readyItem(ids.prowlarr, "Prowlarr", "1.2.0", "community", one, { bundleId: ids.arrStack }),
            readyItem(ids.radarr, "Radarr", "1.2.0", "community", one, { bundleId: ids.arrStack }),
            readyItem(ids.sonarr, "Sonarr", "1.2.0", "community", one, { bundleId: ids.arrStack }),
            readyItem(ids.qbittorrent, "Torrent downloader", "1.0.0", "community", one, ({})),
            readyItem(ids.torrentio, "Torrentio", "1.4.0", "community", one, { canUninstall: true }),
            { extensionId: ids.nzbget, name: "Usenet downloader", version: "1.0.0", kind: "module", trustLevel: "community",
              enabled: true, severity: "available", statusCode: "provider_setup_required", label: "Not configured",
              description: "Optional. Add a Usenet provider to download from Usenet.", primaryAction: "open",
              primaryActionLabel: "Add provider", canUninstall: false }
        ] }
    }
    // The add-on engine unwell: every running add-on's state is out of date, with the block.
    function sampleDegradedStatus() {
        var reason = "Docker daemon is unavailable from Elixir. Docker may still be starting, stopped, or unreachable "
                   + "from the current host session. docker daemon unavailable after waiting 90s: Cannot connect to the "
                   + "Docker daemon. Is the docker daemon running?"
        var answer = sampleStatus()
        answer.needsAttentionCount = 6
        for (var i = 0; i < answer.items.length; ++i) {
            var item = answer.items[i]
            if (item.extensionId === ids.debrid || item.extensionId === ids.setupPart) {
                continue
            }
            item.severity = "attention"
            item.statusCode = "runtime_status_stale"
            item.label = "Status stale"
            item.description = reason
            item.primaryAction = "open"
            item.primaryActionLabel = "Open"
        }
        function subsystem(id, label, detail) { return { id: id, label: label, status: "blocked", detail: detail } }
        answer.dockerRuntime = {
            state: "degraded", severity: "attention", code: "docker_runtime_unavailable", label: "Docker runtime unhealthy",
            description: reason, rebootRecommended: false, until: "2026-11-30T12:01:30Z",
            lastFailure: { code: "docker_runtime_unavailable", reason: reason, at: "2026-11-30T11:59:30Z" },
            lastFailureCode: "docker_runtime_unavailable", lastFailureReason: reason, lastFailureAt: "2026-11-30T11:59:30Z",
            dependencyActionsDeferredUntil: "2026-11-30T12:00:15Z",
            autoResetBudget: { attemptsUsed: 0, attemptsAllowed: 1, windowSeconds: 3600, cooldownSeconds: 600 },
            autoResetAttemptsInWindow: 0,
            affectedSubsystems: [
                subsystem("extensions", "Extensions", "Container-backed extension runtimes are paused while Docker is degraded."),
                subsystem("qbittorrent", "qBittorrent", "qBittorrent runtime operations fail closed while Docker is degraded."),
                subsystem("nzbget", "NZBGet", "NZBGet runtime operations fail closed while Docker is degraded."),
                subsystem("arr_stack", "Arr stack", "Arr connector and binding work is paused so downstream state is not rewritten while Docker is degraded."),
                subsystem("protected_downloader_networking", "Protected downloader networking", "Protected downloader gateway and rehome operations are paused while Docker is degraded.")
            ]
        }
        return answer
    }
    function sampleCatalog() {
        function entry(id, name, version, kind, publisher, trust, description, provides, extra) {
            var manifest = { description: description, provides: provides.map(function(one) { return { capability: one } }) }
            for (var key in extra) {
                manifest[key] = extra[key]
            }
            return { extension_id: id, name: name, version: version, kind: kind, publisher_name: publisher, trust_level: trust,
                     enabled: true, installed_at: "2026-10-30T10:00:00Z", manifest_json: manifest }
        }
        var community = "Elixir Community"
        return {
            installed: [
                entry(ids.setupPart, "Arr Stack", "1.2.0", "blueprint", community, "community",
                      "Sonarr + Radarr + Prowlarr + qBittorrent + NZBGet stack with public indexers and explicit phased execution.", [], ({})),
                entry(ids.prowlarr, "Prowlarr", "1.2.0", "module", community, "community", "Indexer manager", ["indexer.registry"], ({})),
                entry(ids.radarr, "Radarr", "1.2.0", "module", community, "community", "Manages movies", ["media.manager.movies"], ({})),
                entry(ids.sonarr, "Sonarr", "1.2.0", "module", community, "community", "Manages TV shows and anime", ["media.manager.tv"], ({})),
                entry(ids.arrStack, "Arr Stack", "1.2.0", "module", community, "community", "Sonarr, Radarr and Prowlarr · 3 apps", [],
                      { stack: { modules: [{ id: "sonarr" }, { id: "radarr" }, { id: "prowlarr" }] } }),
                entry(ids.localChannels, "Local Channels", "1.1.0", "module", community, "community", "Live TV from a channel list",
                      ["live.catalog_provider"], ({})),
                entry(ids.torrentio, "Torrentio", "1.4.0", "module", community, "community", "Finds copies of movies and shows",
                      ["acquisition.candidate_provider"], ({})),
                entry(ids.qbittorrent, "Torrent downloader", "1.0.0", "module", "Elixir", "community", "qBittorrent, behind the VPN",
                      ["downloader.torrent"], ({})),
                entry(ids.nzbget, "Usenet downloader", "1.0.0", "module", "Elixir", "community", "Add a Usenet account to use it",
                      ["downloader.nzb"], ({})),
                entry(ids.debrid, "Debrid", "1.0.0", "module", "Elixir", "verified", "Add an account for instant downloads",
                      ["debrid.resolver"], ({}))
            ],
            available: [],
            core_extensions: [ids.qbittorrent, ids.nzbget]
        }
    }
    function sampleInstances() {
        function copyOf(id, extensionId) {
            return { instance_id: id, extension_id: extensionId, instance_name: "default", config_json: null,
                     runtime_version: "1.0.0", rollback_version: null, created_at: "2026-10-30T10:07:00Z",
                     updated_at: "2026-11-20T17:45:00Z", enabled: true }
        }
        return [copyOf("dc3eaad6-0ec7-57cb-9180-87b3498f4bbb", ids.prowlarr),
                copyOf("8805ef37-64bc-50cd-88e5-1f8f09ca7e5a", ids.radarr),
                copyOf("afa99d00-b3fc-5a87-994c-fe5558ee77d7", ids.sonarr),
                copyOf("8c88b24e-5c29-55e9-9bce-ce7a0a6a5c63", ids.localChannels),
                copyOf("d98c6e9c-0fd3-54d7-80d2-1d1719911a70", ids.torrentio),
                copyOf("25dc0b1c-74ca-5e3b-aaf0-8bfd3984ce0b", ids.qbittorrent),
                copyOf("85c34e30-3706-5dbf-a02c-006a77768752", ids.nzbget)]
    }
    // The names of the saved keys, never a value.
    function sampleSecrets() {
        function key(id, scopeId, name, at, rotatable) {
            return { secretId: id, scope: scopeId === null ? "global" : "instance", scopeId: scopeId, key: name,
                     createdAt: at, rotatable: rotatable }
        }
        return [key("68a8e5b1-6134-554e-a2de-9148c2716035", "afa99d00-b3fc-5a87-994c-fe5558ee77d7", "api_key", "2026-10-30T10:03:10Z", true),
                key("1c75b65e-06d9-5cf9-b5a6-d81e8c185447", "8805ef37-64bc-50cd-88e5-1f8f09ca7e5a", "api_key", "2026-10-30T10:03:25Z", true),
                key("e91f36d5-bf1f-585a-b6af-a56c9babe26c", "dc3eaad6-0ec7-57cb-9180-87b3498f4bbb", "api_key", "2026-10-30T10:03:40Z", true),
                key("976eef9f-76b0-5da5-858d-52233f54f3e3", "25dc0b1c-74ca-5e3b-aaf0-8bfd3984ce0b", "qbittorrent_username", "2026-05-04T12:03:50Z", false),
                key("7a33ede5-ca9e-5aa3-b803-1802d2ef34e1", "25dc0b1c-74ca-5e3b-aaf0-8bfd3984ce0b", "qbittorrent_password", "2026-05-04T12:03:50Z", true),
                key("6e768e93-7112-52ef-ab34-63a5048d51a2", "85c34e30-3706-5dbf-a02c-006a77768752", "nzbget_username", "2026-05-04T12:04:05Z", false),
                key("78a005da-95cd-528b-bf43-c28317e4fb7c", "85c34e30-3706-5dbf-a02c-006a77768752", "nzbget_password", "2026-05-04T12:04:05Z", true),
                key("5e688a5c-c4d4-51cb-93ac-2984a249d5df", null, "wireguard_config", "2026-11-02T19:20:00Z", false)]
    }
    // An add-on's page: Debrid not started, Local Channels with its account block; any other id
    // gets a plain page with nothing in it.
    function sampleSurface(extensionId) {
        function field(id, label, type, value, extra) {
            var made = { id: id, label: label, description: "", fieldType: type, value: value, required: false,
                         readonly: false, secret: false, options: [] }
            for (var key in extra) {
                made[key] = extra[key]
            }
            return made
        }
        function shown(id, label, value) { return field(id, label, "text", value, { readonly: true }) }
        if (extensionId === ids.debrid) {
            return { extensionId: ids.debrid, name: "Debrid", version: "1.0.0", kind: "module", trustLevel: "verified", enabled: true,
                     status: { health: "attention", summary: "Not started",
                               details: ["Start this extension to use it.", "Create or enable a default instance to manage this extension here."] },
                     sections: [
                         { id: "debridAccounts", title: "Debrid accounts", description: "Create a default instance before adding debrid service accounts.",
                           policy: { mode: "managed", label: "Managed", description: "Debrid account credentials are encrypted instance secrets owned by Elixir." },
                           notices: [{ severity: "warning", code: "instance_required", title: "Create an instance",
                                       message: "The Debrid module stores service accounts on its default instance." }],
                           fields: [], entities: [], actions: [] },
                         { id: "overview", title: "Overview", description: "High-level status for this extension.",
                           fields: [shown("version", "Version", "1.0.0"), shown("trustLevel", "Trust", "verified"),
                                    shown("instanceCount", "Instances", "0"), shown("providerCount", "Providers", "0"),
                                    shown("capabilities", "Capabilities", "Not available yet")],
                           entities: [], actions: [] }],
                     actions: [{ id: "create_default_instance", label: "Create default instance",
                                 description: "Create the default runtime instance Elixir uses to manage this extension.", kind: "primary" }] }
        }
        if (extensionId === ids.localChannels) {
            var instance = "8c88b24e-5c29-55e9-9bce-ce7a0a6a5c63"
            return { extensionId: ids.localChannels, name: "Local Channels", version: "1.1.0", kind: "module", trustLevel: "community",
                     enabled: true, instanceId: instance, instanceName: "default",
                     status: { health: "healthy", summary: "Ready", details: ["1 instance configured and working normally."] },
                     sections: [
                         { id: "liveAccount", title: "Account",
                           description: "This extension instance has the account details required by its Live provider.",
                           policy: { mode: "managed", label: "Managed", description: "Elixir stores these extension-declared account fields for this instance." },
                           fields: [field("accountEmail", "Account email", "text", "sam@example.test",
                                          { description: "The email address of your Local Channels account.", required: true }),
                                    field("accountToken", "Account token", "password", "saved",
                                          { description: "Issued by Local Channels when you connect.", required: true, secret: true })],
                           entities: [],
                           actions: [{ id: "start_live_account_setup", label: "Reconnect account",
                                       description: "Open the provider's account setup page and return the configured account to this extension instance.",
                                       kind: "primary", params: { accountSetup: "external", instanceId: instance } },
                                     { id: "disconnect_live_account", label: "Disconnect account",
                                       description: "Remove this instance's provider account details from Elixir.", kind: "danger",
                                       confirmText: "Disconnect this provider account? This does not cancel the upstream subscription." }] },
                         { id: "ownedSettingsSeeded", title: "Seeded settings",
                           description: "Elixir can seed these defaults for the extension, but downstream overrides are allowed and can become the new live value.",
                           policy: { mode: "seeded", label: "Seeded", description: "These are extension-defined seeded defaults." },
                           fields: [field("guideDays", "Guide days", "select", 3,
                                          { description: "How many days of listings to load.",
                                            options: [{ value: 1, label: "1 day" }, { value: 3, label: "3 days" }, { value: 7, label: "7 days" }] }),
                                    field("showEndedEvents", "Show ended events", "toggle", false,
                                          { description: "Keep events that already ended in the guide." })],
                           entities: [], actions: [] },
                         { id: "overview", title: "Overview", description: "High-level status for this extension.",
                           fields: [shown("version", "Version", "1.1.0"), shown("trustLevel", "Trust", "community"),
                                    shown("instanceName", "Selected instance", "default"), shown("instanceCount", "Instances", "1")],
                           entities: [], actions: [] }],
                     actions: [] }
        }
        return { extensionId: text(extensionId), name: text(extensionId), version: "1.0.0", kind: "module", trustLevel: "community",
                 enabled: true, status: { health: "healthy", summary: "Ready", details: [] }, sections: [], actions: [] }
    }
    function sampleReset() {
        return { status: "recovered",
                 message: "Elixir removed 5 managed container(s) and recreated 1 managed network(s). Docker runtime health is back.",
                 dockerRestarted: false, rebootRecommended: false,
                 removedContainers: ["elx-afa99d", "elx-8805ef", "elx-dc3eaa", "elx-25dc0b", "elx-85c34e"],
                 recreatedNetworks: ["elixir_net"],
                 run: { run_id: "30aa05a5-5577-5173-9ad6-9a87b25bdee6", source: "reconcile", status: "completed", phase: "reconcile",
                        plan_json: null, error: null, created_at: "2026-11-30T11:59:56Z", started_at: "2026-11-30T11:59:56Z",
                        finished_at: "2026-11-30T12:00:00Z" } }
    }
}
