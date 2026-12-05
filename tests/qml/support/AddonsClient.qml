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
//     status, that add-on's page); after one copy switched on or off (copies, find
//     preferences); after set-up tried again, worked or not (status); after the store's removal
//     failed (status); after resetting the engine (runs, copies, desired blueprints, status,
//     latest reconcile run, with extensionsRuntimeResetCompleted told first); after reconcile
//     now (runs, copies, desired blueprints); after a key added, replaced or removed (the whole
//     list of keys, unfiltered).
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
// And the add-on store's half, written from the client's store calls the same way:
//   - the store's settings are ONE answer (marketplaceSettings), emptied whole by
//     fetchMarketplaceSettings before it reads, and by a failed save; a poll never empties; 30 s
//     after a good answer (settingsRunOut()) the live part goes: runtime_fresh false,
//     runtime_status "unknown", runtime, startup and provider_setup removed,
//     participation_applied false. A poll is for the owner only; a read or a save supersedes a
//     poll that is out, whose late answer is then thrown away.
//   - the search is ONE slot: a new search clears the cards and the targets first and tells
//     marketplaceInstallationChanged; every search answer tells it too; a start or read while one
//     is out sends and says nothing; a bad search input fails with no request and no failure
//     signal; cards keep their places and new ones go to the foot; the latest page's order comes
//     only by acceptMarketplaceSearchResults; an answer lives valid_for_seconds (searchRunsOut()).
//   - the install is ONE view with ONE busy flag for every install request; a press during any
//     install request, a page's check included, sends and says nothing (a set-up says "Setup is
//     not available..."), so a page must hold it itself; marketplaceInstallationPolling is up
//     only while a read a page asked for is out, never for a start's or a decision's follow-up
//     read; a failed read empties the view and keeps the last good one
//     (marketplaceInstallationLastGood, with when it was read) and the install's id, telling its
//     two signals before the two failure signals and the ticket's end a turn later; a read asked
//     for inside the emptying is turned away with no flag raised, no notice and nothing told;
//     every install step tells
//     marketplaceInstallationChanged and, only when the view changed,
//     marketplaceInstallationViewChanged.
//   - a set-up sent again with the very same values keeps its request number; other values get
//     a new one (compared with the last set-up sent). Every other decision keeps its first number
//     and refuses changed input.
//   - an answer the client would not take is not taken, with the client's words.
//   - the store's refusals keep the server's words on its routes (403 forbidden "current server
//     owner authorization is required"; 409 conflict on set-up; on the two connection routes 403
//     forbidden "principal lacks the required capability").
//   - at a sign-out, a forgotten sign-in, a change of server or of profile the store's slots are
//     emptied first and each change told once, only where held, inside the turning-away window,
//     before the add-on slots; at a change of the session, without the window, and the same
//     person (the same home and profile) keeps the last good view.
//   - a set-up's values and the store's VPN file are never kept: the notes hold "<hidden>" and a
//     fingerprint.
//   - the person is the owner by default, as the client's own owner check sees it (homeRole
//     "owner", activeProfileType "account", the rights settings_manage, extensions_manage and
//     server_admin, with secrets_manage for keys); changeSession(state) and a change of person
//     set all of them.
//   - the protection profiles list is ONE map, networkProtectionProfiles, replaced whole by each
//     answer; networkProtectionChanged is told only when the map differs.
//
// Every call notes itself in `calls`; every request sent is in `requests` (kind, method, path,
// body, id, ticket, followUp), oldest first; a request turned away before it went is in
// `refused` ({ id, kind, path, reason }) and NOT in `requests`. The kinds: status, catalog,
// catalogRefresh, enable, disable, createInstance, instanceEnabled, retry, uninstall,
// storeUninstall, reset, instances, runs, desired, reconcile (the latest run), reconcileNow,
// controlSurface, saveSettings, action, accountSetup, accountSetupCheck, secrets, createSecret,
// updateSecret, deleteSecret, logout, selectProfile; and the store's: storeSettings (with polling),
// storeSave, storeProvider, storeRetry, storeWireguard, storeSearch, storeSearchRead,
// storeTargets (with direct), storeImport, storeStart (with direct), storeCurrent, storeStatus,
// storeAction (with action and mutationId), profiles, plan, planConfirm, runDetail.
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
//     instanceEnabledAnswers(which)          one copy switched: { instance_id, enabled }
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
//                                            instanceFails, instanceEnabledFails, retryFails,
//                                            uninstallFails, storeUninstallFails, resetFails,
//                                            instancesFail, runsFail, desiredFail,
//                                            reconcileFails, surfaceFails, saveFails,
//                                            actionFails, accountSetupFails, secretsFail,
//                                            secretFails; and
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
//     changeSession(state)                   the session's keys as the server gives them
//                                            (setSessionState); profileSelectAnswers takes them
//                                            as a fourth argument
// And for a test that needs slots held before it starts: setAddOns({ name: value, ... }), each
// group told once as the client tells it. Samples: ids, sampleStatus(), sampleDegradedStatus(),
// sampleCatalog(), sampleInstances(), sampleSecrets(), sampleSurface(id), sampleReset().
//
// The store's helpers, each answering the newest request of its kind still out, or the one
// `which` names (its id, or its key: the query id, the install id, the action's kind):
//     storeSettingsArrive(answer, which)     a settings read (fetch or poll)
//     storeSaved(answer, which) / storeSaveFails(words, which, detail)   a save of the settings
//     storeProviderSaved(answer, which)      the safe connection's save (a whole settings answer)
//     storeRetryAnswers(requested, which)    { schema_version 1, requested }
//     storeWireguardSaved(answer, which)     the VPN file's import (profile, checks, blocker)
//     storeSearchStarted(queryId, which) / storeSearchArrives(view, which)
//     storeTargetsArrive(answer, which) / storeImportArrives(preview, which)
//     storeStartAnswers(operationId, which)
//     storeInstallationArrives(view, which)  by id, or current (wrapped by the helper)
//     storeNoInstallation(which)             current with no install
//     storeActionAnswers(which, status)      a receipt echoing the request's number and kind;
//     storeActionAnswersWith(answer, which)  one that does not
//     storeTimedOut(kind, which)             nothing answered within the store's limit
//     storeRequestFails(kinds, words, which, detail)   any store request but a save fails
//     installCheckGivesUp(which)             a read of the install (by id or current) given up
//                                            at the client's limit: "Operation canceled", no status
//     installCheckFails(words, which, detail)   the same read failed with the server's error
//                                            (by default "Internal Server Error", 500)
//     listInstallWorks(id, name, asSet, which)   an add-on from a list got, and the three reads
//                                            that follow it answered (the catalogue with its row)
//     profilesArrive(answer, which)          the protection profiles
//     refuseLacksRight(kind, which)          only storeRetry and storeProvider
//     storePlanArrives(plan, which) / storePlanConfirmed(runId, status, which) /
//     storeRunDetailArrives(detail, which)   a set from a list
//     settingsRunOut() / searchRunsOut() / directRunsOut()   the client's three timers, each
//                                            only when armed; true when it ran
//     setStore({ name: value, ... })         store slots held before a test starts
// Store samples: sampleStoreSettings(), sampleStoreSettingsFresh(), sampleStoreSettingsNotSetUp(),
// sampleStoreSearch(queryId), sampleStoreTargets(extensionId), sampleInstallation(phase, fields),
// sampleSetInstallation(phase), sampleImportPreview(), sampleImportPublication(), samplePlan(),
// sampleCatalogAfterListInstall(id, name, asSet) (the installed row's kind "blueprint" or "module"),
// samplePlanWithConflict(), sampleSetRun(stage), sampleProtectionProfiles() (the server's list
// leaves the add-on store's own VPN file out, so no sample holds it).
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
//     page's flag still reads raised until its turn, where the client's reads lowered. So with
//     the store's settings' busy flag (marketplaceSettingsLoading): its change signal is the
//     client's own, so it reads raised until its turn.
//   - The store's properties have their own change signals here too, listed in
//     storeSignalsNotOnClient; the real client tells them only through the store's eight
//     signals (marketplaceSettingsChanged, marketplaceSettingsLoadingChanged,
//     marketplaceSettingsSaved, marketplaceConnectionChanged, marketplaceSearchChanged,
//     marketplaceSearchResultsChanged, marketplaceInstallationChanged,
//     marketplaceInstallationViewChanged), the profiles through networkProtectionChanged and
//     the person through sessionStateChanged.
//   - The store's answers are checked for the keys and kinds the client checks, not for every
//     rule of a review, a developer's file or a card's support; a test hands only answers the
//     client takes, unless it means to test a refusal. Time does not pass: the three timers run
//     out only when a test says so, and a request's size limits are not played.
//   - changeSession(state) empties the store first and then sets the person, telling
//     sessionStateChanged once for each of the role, the profile's kind, the profile's name and
//     the rights that changed; the real client sets the person first and tells it once for the
//     whole change. A store that reads the person on that signal must give the same answer when
//     told twice.
FindClient {
    id: root

    // ---- the person, as the client's own owner check reads it ----
    capabilities: ["settings_view", "settings_manage", "extensions_manage", "server_admin", "library_scan",
                   "live_manage", "secrets_manage"]
    property string activeProfileType: "account"
    property string homeId: ""
    property string activeProfileId: ""
    property string sessionId: ""
    property double capabilityRevision: 0
    property int sessionTold: 0
    onActiveProfileTypeChanged: sessionStateChanged()
    onSessionStateChanged: sessionTold += 1

    // ---- what the add-on store's pages read (ApiClient.h) ----
    // The change signals of marketplaceSettings, marketplaceSettingsLoading, marketplaceSearch,
    // marketplaceSearchResults and marketplaceInstallation are the client's own signals of the
    // same names; every other property's change signal is this stand-in's alone.
    property var marketplaceSettings: ({})
    property bool marketplaceSettingsLoading: false
    property bool marketplaceSettingsPolling: false
    property bool marketplaceConnectionSaving: false
    property string marketplaceConnectionNotice: ""
    property var marketplaceSearch: ({})
    property var marketplaceSearchResults: []
    property bool marketplaceSearchLoading: false
    property int marketplaceSearchAvailableCount: 0
    property var marketplaceInstallTargets: ({})
    property var marketplaceDirectReference: ({})
    property bool marketplaceDirectReferenceLoading: false
    property var marketplaceInstallation: ({})
    property bool marketplaceInstallationLoading: false
    property string marketplaceInstallationNotice: ""
    property bool marketplaceInstallationHasOriginalStart: false
    property bool marketplaceInstallationHasOriginalAction: false
    property bool marketplaceInstallationPolling: false
    property var marketplaceInstallationLastGood: ({})
    property double marketplaceInstallationLastGoodAt: 0
    property var networkProtectionProfiles: ({})
    signal marketplaceSettingsSaved()
    signal marketplaceConnectionChanged()
    signal marketplaceInstallationViewChanged()
    readonly property var storeSignalsNotOnClient: [
        "marketplaceSettingsPollingChanged", "marketplaceConnectionSavingChanged", "marketplaceConnectionNoticeChanged",
        "marketplaceSearchLoadingChanged", "marketplaceSearchAvailableCountChanged", "marketplaceInstallTargetsChanged",
        "marketplaceDirectReferenceChanged", "marketplaceDirectReferenceLoadingChanged",
        "marketplaceInstallationLoadingChanged", "marketplaceInstallationNoticeChanged",
        "marketplaceInstallationHasOriginalStartChanged", "marketplaceInstallationHasOriginalActionChanged",
        "marketplaceInstallationPollingChanged", "marketplaceInstallationLastGoodChanged",
        "marketplaceInstallationLastGoodAtChanged", "networkProtectionProfilesChanged", "activeProfileTypeChanged",
        "homeIdChanged", "activeProfileIdChanged"]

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
                                        "extensionsReconcileRun", "extensionsDesiredBlueprints", "extensionControlSurface",
                                        "marketplaceSettings", "marketplaceSearch", "marketplaceSearchResults",
                                        "marketplaceInstallTargets", "marketplaceDirectReference", "marketplaceInstallation",
                                        "marketplaceInstallationLastGood", "networkProtectionProfiles"]
    Component.onCompleted: {
        addOnViewed.forEach(function(name) { root.keep(name, root[name]) })
        toldView = viewNow()
    }
    onMarketplaceSettingsChanged: adopt("marketplaceSettings")
    onMarketplaceSearchChanged: adopt("marketplaceSearch")
    onMarketplaceSearchResultsChanged: adopt("marketplaceSearchResults")
    onMarketplaceInstallTargetsChanged: adopt("marketplaceInstallTargets")
    onMarketplaceDirectReferenceChanged: adopt("marketplaceDirectReference")
    onMarketplaceInstallationChanged: adopt("marketplaceInstallation")
    onMarketplaceInstallationLastGoodChanged: adopt("marketplaceInstallationLastGood")
    onNetworkProtectionProfilesChanged: adopt("networkProtectionProfiles")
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

    // setExtensionInstanceEnabled: one copy's switch. The copy's id goes into the address as it
    // is; an empty id is refused before sending. Its answer reads the copies and the find
    // preferences under the same ticket, and nothing else: not the status.
    function setExtensionInstanceEnabled(instanceId, enabled) {
        record("setExtensionInstanceEnabled", [instanceId, enabled])
        var trimmed = text(instanceId).trim()
        if (trimmed === "") {
            requestFailed("/api/v1/extensions/instances/:id", "Instance id is required.")
            return
        }
        send("instanceEnabled", "PATCH", "/api/v1/extensions/instances/" + trimmed, { enabled: enabled === true },
             { key: trimmed, instanceId: trimmed, enabled: enabled === true })
    }
    function instanceEnabledAnswer(request, body) {
        if (!isObject(body)) {
            requestFailed("/api/v1/extensions/instances/:id", "Update instance response was not an object.")
            return
        }
        fetchExtensionInstances()
        fetchManagerPreferences()
    }
    function instanceEnabledAnswers(which) {
        var request = pick(["instanceEnabled"], which)
        return succeed(request, request === null ? ({}) : { instance_id: request.instanceId, enabled: request.enabled })
    }
    function instanceEnabledFails(words, which, detail) { return fail(pick(["instanceEnabled"], which), words, detail) }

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
        case "storeSettings": case "storeSave": return storeSettingsAnswer(request, body)
        case "storeProvider": return storeProviderAnswer(request, body)
        case "storeRetry": return storeRetryAnswer(request, body)
        case "storeWireguard": return storeWireguardAnswer(request, body)
        case "storeSearch": return storeSearchAnswer(request, body)
        case "storeSearchRead": return storeSearchReadAnswer(request, body)
        case "storeTargets": return storeTargetsAnswer(request, body)
        case "storeImport": return storeImportAnswer(request, body)
        case "storeStart": return storeStartAnswer(request, body)
        case "storeCurrent": case "storeStatus": return storeInstallationAnswer(request, body)
        case "storeAction": return storeActionAnswer(request, body)
        case "profiles": return profilesAnswer(request, body)
        case "plan": return planAnswer(request, body)
        case "planConfirm": return planConfirmAnswer(request, body)
        case "runDetail": return runDetailAnswer(request, body)
        case "status": return statusAnswer(request, body)
        case "enable": case "disable": return toggleAnswer(request, body)
        case "createInstance": return instanceAnswer(request, body)
        case "instanceEnabled": return instanceEnabledAnswer(request, body)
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
        if (request.kind.indexOf("store") === 0 && request.kind !== "storeUninstall") {
            return failedStoreRequest(request)
        }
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
        if (request !== null && request.kind.indexOf("store") === 0) {
            return fail(request, "current server owner authorization is required", { status: 403, code: "forbidden" })
        }
        return fail(request, ownerOnlySentence, { status: 403, code: "owner_only" })
    }
    function refuseOwnerNotTold(kind, which) {
        return fail(pick([kind], which), shopSetUpNeeded, { status: 409, code: "conflict" })
    }

    // ---- a sign-out, a change of server, a change of profile ----
    // cancelOutstandingRequests: the store's slots emptied inside the window first; then the
    // page's flag lowered and the marks cleared, with the sign-in still held (what is asked for there goes, and is cut off with the rest: Qt's
    // "Operation canceled", no status); then everything out is dropped (FindClient's
    // dropEverything); then the add-on slots are emptied. Returns the tickets to end.
    function cancelOutstanding(reason, options) {
        catalogRequestId += 1
        controlRequestId += 1
        emptyStoreSlots(reason, false)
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
    // The store is emptied first, whatever is held (it tells nothing when nothing is), then the
    // add-on slots; at the end the person goes as setSessionState with nothing leaves it.
    function forgetSignIn() {
        signingOut = false
        profileSwitching = false
        emptyStoreSlots("Signed out.", false)
        if (authToken !== "") {
            emptyAddOnSlots("Signed out.")
        }
        authToken = ""
        hasRefreshToken = false
        keep("capabilities", [])
        homeRole = ""
        activeProfileName = ""
        activeProfileType = ""
        homeId = ""
        activeProfileId = ""
        sessionId = ""
        capabilityRevision = 0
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
        if (isObject(request.sessionState)) {
            changeSession(request.sessionState)
        }
        profileSwitching = false
        profileSelected(request.profileId)
    }
    // With `state`, the session's keys the answer brings are taken after the sign-in and the role.
    function profileSelectAnswers(token, role, which, state) {
        var request = pick(["selectProfile"], which)
        if (request !== null && isObject(state)) {
            request.sessionState = copy(state)
        }
        return succeed(request, { token: text(token), role: text(role) })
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

    // ======================== the add-on store ========================
    // The client's own members, read by every check and published to the properties above before
    // any signal (mirror()). Nothing here ever holds a set-up value or a VPN file.
    property var marketplaceHeld: ({
        settings: {}, settingsLoading: false, settingsPolling: false, runtimeArmed: false,
        connectionSaving: false, connectionNotice: "",
        searchId: "", search: {}, results: [], latest: [], searchLoading: false, prepareCatalog: false,
        searchFresh: false, searchArmed: false,
        targets: {}, targetsQuery: "",
        installation: {}, installationId: "", installNotice: "", installLoading: false, installPolling: false,
        originalStart: {}, originalAction: {}, actionOperation: "", setupPrint: "",
        direct: {}, directPublication: {}, directFresh: false, directLoading: false,
        lastGood: {}, lastGoodAt: 0
    })
    // The client's counters and epochs: an answer to an older request is thrown away by these.
    property double storeSettingsRequestId: 0
    property double storeConnectionRequestId: 0
    property double storeSearchRequestId: 0
    property double storeInstallEpoch: 0
    property double storeDirectEpoch: 0
    property double storeDirectRequestEpoch: 0
    property var toldView: null
    // The store's limits: every request 15 seconds, the developer's file 150 seconds (the removal
    // keeps its own 5 minutes). Time does not pass here: storeTimedOut plays a limit running out.
    readonly property int storeTimeLimitMs: 15000
    readonly property int storeImportTimeLimitMs: 150000

    readonly property var actionKinds: ["approve", "retry_stage", "setup", "activate", "cancel"]
    readonly property var installPhases: ["queued", "capturing_target", "selecting_source", "preparing", "awaiting_approval",
                                          "staging", "awaiting_setup", "installing", "awaiting_commit", "activating",
                                          "cancelling", "activated", "cancelled", "stopped", "recovery_required"]
    readonly property string settingsPath: "/api/v1/marketplace/settings"
    readonly property string installationsPath: "/api/v1/marketplace/installations/"

    // ---- the person: marketplaceOwner, word for word ----
    function marketplaceOwner() {
        var rights = capabilities || []
        return text(homeRole) === "owner" && text(activeProfileType) === "account"
            && rights.indexOf("settings_manage") >= 0 && rights.indexOf("extensions_manage") >= 0
            && rights.indexOf("server_admin") >= 0
    }
    function hasRight(name) {
        return (capabilities || []).indexOf(name) >= 0
    }
    // setSessionState: the server's keys; nothing different, nothing done. Else the store is
    // emptied (without the window: the person is still signed in), keeping the last good view of
    // the same person (the same home and profile), then the person is set and told.
    function changeSession(state) {
        var given = isObject(state) ? state : ({})
        var next = { session: text(given.session_id), home: text(given.home_id), profile: text(given.active_profile_id),
                     name: text(given.active_profile_name), type: text(given.active_profile_type), role: text(given.role),
                     rights: (given.capabilities instanceof Array) ? copy(given.capabilities) : [],
                     revision: whole(given.capability_revision) }
        if (next.session === sessionId && next.home === homeId && next.profile === activeProfileId
                && next.name === activeProfileName && next.type === activeProfileType && next.role === homeRole
                && same(next.rights, raw.capabilities) && next.revision === capabilityRevision) {
            return
        }
        var samePerson = homeId !== "" && homeId === next.home && activeProfileId === next.profile
        emptyStoreSlots("", samePerson)
        var told = sessionTold
        sessionId = next.session
        capabilityRevision = next.revision
        homeId = next.home
        activeProfileId = next.profile
        homeRole = next.role
        activeProfileType = next.type
        activeProfileName = next.name
        if (!same(next.rights, raw.capabilities)) {
            setCapabilities(next.rights)
        }
        if (sessionTold === told) {
            sessionStateChanged()
        }
    }

    // ---- what the client's getters give, from its members ----
    function searchNow() {
        var held = marketplaceHeld
        return filled(held.search) && !held.searchFresh ? { phase: "stale" } : held.search
    }
    function resultsNow() {
        return marketplaceHeld.searchFresh ? marketplaceHeld.results : []
    }
    function directFreshNow() {
        var held = marketplaceHeld
        return marketplaceOwner() && filled(held.direct) && filled(held.directPublication) && held.directFresh
    }
    function directNow() {
        return directFreshNow() ? marketplaceHeld.direct : ({})
    }
    function targetsNow() {
        var held = marketplaceHeld
        if (held.targetsQuery.indexOf("direct:") === 0) {
            return directFreshNow() && held.targetsQuery === "direct:" + text(held.direct.reference_id)
                   && text(held.targets.extension_id) === text(held.direct.extension_id) ? held.targets : ({})
        }
        if (!held.searchFresh || held.targetsQuery !== held.searchId) {
            return ({})
        }
        var cards = resultsNow()
        for (var i = 0; i < cards.length; ++i) {
            if (text(cards[i].extension_id) === text(held.targets.extension_id)) {
                return held.targets
            }
        }
        return ({})
    }
    function hasOriginalStartNow() {
        var start = marketplaceHeld.originalStart
        return filled(start) && (has(start, "publication") || !has(start, "direct_reference"))
    }
    // The install's own view: the values whose change tells marketplaceInstallationViewChanged.
    function viewNow() {
        var held = marketplaceHeld
        return { view: copy(held.installation), id: held.installationId, loading: held.installLoading,
                 polling: held.installPolling, notice: held.installNotice, start: hasOriginalStartNow(),
                 action: filled(held.originalAction), direct: copy(directNow()), directLoading: held.directLoading,
                 lastGood: copy(held.lastGood), lastGoodAt: held.lastGoodAt }
    }
    // Every property but the five whose change signal is the client's own is set to what its
    // getter gives now; those five get only the client's copy (raw), which every value handed out
    // reads, and are told by retell() at the client's signal. The settings' busy flag is set
    // where the client sets it (setSettingsLoading).
    function mirror() {
        var held = marketplaceHeld
        raw.marketplaceSettings = copy(held.settings)
        raw.marketplaceSearch = copy(searchNow())
        raw.marketplaceSearchResults = copy(resultsNow())
        raw.marketplaceInstallation = copy(held.installation)
        hold("marketplaceInstallTargets", targetsNow())
        hold("marketplaceDirectReference", directNow())
        hold("marketplaceInstallationLastGood", held.lastGood)
        marketplaceConnectionSaving = held.connectionSaving
        marketplaceConnectionNotice = held.connectionNotice
        marketplaceSearchLoading = held.searchLoading
        marketplaceSearchAvailableCount = held.searchFresh ? held.latest.length : 0
        marketplaceDirectReferenceLoading = held.directLoading
        marketplaceInstallationLoading = held.installLoading
        marketplaceInstallationPolling = held.installPolling
        marketplaceInstallationNotice = held.installNotice
        marketplaceInstallationHasOriginalStart = hasOriginalStartNow()
        marketplaceInstallationHasOriginalAction = filled(held.originalAction)
        marketplaceInstallationLastGoodAt = held.lastGoodAt
        marketplaceSettingsPolling = held.settingsPolling
    }
    // A fresh view of the client's copy: the property changes, which is the client's signal.
    function retell(name) {
        var fresh = view(function() { return root.raw[name] }, [])
        shown[name] = fresh
        root[name] = fresh
    }
    function tellSettings() { mirror(); retell("marketplaceSettings") }
    function tellSearch() { mirror(); retell("marketplaceSearch") }
    function tellResults() { mirror(); retell("marketplaceSearchResults") }
    function tellConnection() { mirror(); marketplaceConnectionChanged() }
    // marketplaceInstallationChanged alone: what the search tells.
    function tellInstallOnly() { mirror(); retell("marketplaceInstallation") }
    // An install step: the old signal, then the view's own only when the view changed.
    function tellInstall() {
        tellInstallOnly()
        tellView()
    }
    function tellView() {
        var now = viewNow()
        if (toldView !== null && same(now, toldView)) {
            return
        }
        toldView = now
        marketplaceInstallationViewChanged()
    }
    // setMarketplaceSettingsLoading: told once when either flag changed.
    function setSettingsLoading(loading, polling) {
        var held = marketplaceHeld
        var poll = loading && polling === true
        if (held.settingsLoading === loading && held.settingsPolling === poll) {
            return
        }
        held.settingsLoading = loading
        held.settingsPolling = poll
        mirror()
        if (marketplaceSettingsLoading !== loading) {
            marketplaceSettingsLoading = loading
        } else {
            marketplaceSettingsLoadingChanged()
        }
    }
    function supersedeSettingsPoll() {
        if (!marketplaceHeld.settingsPolling) {
            return
        }
        storeSettingsRequestId += 1
        setSettingsLoading(false)
    }

    // ---- the client's checks of an answer ----
    function isUuid(value) {
        return typeof value === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(value)
    }
    function isDigest(value) {
        return typeof value === "string" && /^sha256:[0-9a-f]{64}$/.test(value)
    }
    function isRevision(value, minimum) {
        return typeof value === "number" && isFinite(value) && Math.floor(value) === value
            && value >= (minimum || 0) && value <= 9007199254740991
    }
    function keysAre(object, expected) {
        return isObject(object) && JSON.stringify(Object.keys(object).sort()) === JSON.stringify(expected.slice().sort())
    }
    // The length in UTF-8 bytes, as the client counts a limit.
    function bytes(value) {
        var count = 0
        var given = String(value)
        for (var i = 0; i < given.length; ++i) {
            var code = given.charCodeAt(i)
            if (code < 0x80) {
                count += 1
            } else if (code < 0x800) {
                count += 2
            } else if (code >= 0xd800 && code <= 0xdbff) {
                count += 4
                i += 1
            } else {
                count += 3
            }
        }
        return count
    }
    function preferencesOk(preferences) {
        function disclosure(value) { return value === null || value === 1 }
        return keysAre(preferences, ["schema_version", "contribution", "metering", "contribution_disclosure_version",
                                     "paid_support_consent", "issuer_disclosure_version"])
            && preferences.schema_version === 1
            && ["auto", "on", "off"].indexOf(preferences.contribution) >= 0
            && ["unknown", "metered", "unmetered"].indexOf(preferences.metering) >= 0
            && disclosure(preferences.contribution_disclosure_version) && disclosure(preferences.issuer_disclosure_version)
            && typeof preferences.paid_support_consent === "boolean"
            && (!preferences.paid_support_consent || preferences.issuer_disclosure_version === 1)
    }
    // validMarketplaceRuntime's phase list and participation_applied.
    function runtimeOk(object) {
        var phase = object.runtime_status
        if (!has(object, "runtime")) {
            return phase === "not_connected" && !has(object, "participation_applied")
        }
        var runtime = isObject(object.runtime) ? object.runtime : ({})
        if (["not_connected", "starting", "running", "applying", "waiting_for_protection", "stopping", "stopped", "failed"]
                .indexOf(phase) < 0 || runtime.phase !== phase || typeof object.participation_applied !== "boolean") {
            return false
        }
        if (runtime.participation === null || runtime.participation === undefined) {
            return !object.participation_applied
        }
        return isObject(runtime.participation) && phase !== "not_connected"
    }
    // updateMarketplaceSettings' checks.
    function settingsOk(object) {
        if (!isObject(object)) {
            return false
        }
        if (has(object, "provider_setup")) {
            var setup = object.provider_setup
            if (!keysAre(setup, ["consent_current", "consent_version", "enabled", "revision", "schema_version"])
                    || setup.schema_version !== 1 || !isRevision(setup.revision)
                    || typeof setup.enabled !== "boolean" || typeof setup.consent_current !== "boolean"
                    || setup.consent_version !== "elixir-marketplace-warp-v1"
                    || (setup.consent_current && (!setup.enabled || setup.revision === 0))
                    || (setup.revision === 0 && setup.enabled)) {
                return false
            }
        }
        if (has(object, "startup")) {
            var startup = object.startup
            var delay = isObject(startup) ? startup.retry_after_seconds : undefined
            if (!keysAre(startup, ["configured", "retry_after_seconds", "retry_owner_present"])
                    || typeof startup.configured !== "boolean" || typeof startup.retry_owner_present !== "boolean"
                    || (delay !== null && (!isRevision(delay) || delay > 300))
                    || (!startup.configured && startup.retry_owner_present)
                    || (!startup.retry_owner_present && delay !== null)) {
                return false
            }
        }
        var settings = isObject(object.settings) ? object.settings : ({})
        if (!isRevision(settings.revision) || !preferencesOk(settings.preferences)
                || object.contribution_disclosure_version !== 1 || object.issuer_disclosure_version !== 1
                || typeof object.runtime_status !== "string" || object.runtime_status === ""
                || object.runtime_status.length > 64 || !runtimeOk(object)) {
            return false
        }
        var texts = ["contribution_disclosure", "issuer_disclosure"]
        for (var i = 0; i < texts.length; ++i) {
            var words = object[texts[i]]
            if (typeof words !== "string" || words === "" || words.length > 4096) {
                return false
            }
        }
        return true
    }
    function controlsOk(object, kind) {
        if (!isObject(object) || object.kind !== kind) {
            return false
        }
        if (kind === "absent") {
            return keysAre(object, ["kind"])
        }
        if (!isRevision(object.extension_revision, 1)) {
            return false
        }
        if (kind === "new_instance") {
            return keysAre(object, ["kind", "extension_revision"])
        }
        return keysAre(object, ["kind", "extension_revision", "instance_revision"]) && isRevision(object.instance_revision, 1)
    }
    function identityOk(value) {
        return typeof value === "string" && value.length <= 121 && /^elx:[a-z2-7]{52}\/[a-z0-9]+(?:-[a-z0-9]+)*$/.test(value)
    }
    // originalRequest: the start a view carries and the one the client sends.
    function originalRequestOk(object) {
        if (!isObject(object)) {
            return false
        }
        var base = copy(object)
        if (has(base, "direct_reference")) {
            if (!isDigest(base.direct_reference)) {
                return false
            }
            delete base.direct_reference
        }
        if (has(base, "upload_source")) {
            if (!has(object, "direct_reference") || base.upload_source !== true) {
                return false
            }
            delete base.upload_source
        }
        if (!keysAre(base, ["schema_version", "query_id", "extension_id", "release_id", "target", "expected_revision",
                            "mutation_id", "controls"])
                || object.schema_version !== 1 || !isUuid(object.query_id) || !isUuid(object.mutation_id)
                || !isDigest(object.release_id) || !identityOk(object.extension_id) || !isRevision(object.expected_revision)) {
            return false
        }
        var target = object.target
        if (isObject(target) && target.kind === "existing") {
            return keysAre(target, ["kind", "instance_id"]) && isUuid(target.instance_id) && object.expected_revision > 0
                && controlsOk(object.controls, "existing")
        }
        return keysAre(target, ["kind", "name"]) && target.kind === "new" && typeof target.name === "string"
            && target.name !== "" && bytes(target.name) <= 128 && !/[\u0000-\u001f\u007f-\u009f]/.test(target.name)
            && object.expected_revision === 0
            && (controlsOk(object.controls, "absent") || controlsOk(object.controls, "new_instance"))
    }
    function publicationOk(object) {
        return keysAre(object, ["schema_version", "publisher", "release", "head"]) && object.schema_version === 1
            && isObject(object.publisher) && isObject(object.release) && isObject(object.head)
    }
    // directRequest and outboundStart.
    function startOk(object) {
        if (!has(object, "publication")) {
            return !has(object, "direct_reference") && originalRequestOk(object)
        }
        if (!keysAre(object, ["schema_version", "request_id", "publication", "accepted_reference", "accept_unqualified",
                              "target", "expected_revision", "mutation_id", "controls"])
                || !publicationOk(object.publication) || !isDigest(object.accepted_reference)
                || object.accept_unqualified !== true) {
            return false
        }
        var payload = isObject(object.publication.release.payload) ? object.publication.release.payload : ({})
        return originalRequestOk({ schema_version: object.schema_version, query_id: object.request_id,
                                   extension_id: payload.extension_id, release_id: object.accepted_reference,
                                   target: object.target, expected_revision: object.expected_revision,
                                   mutation_id: object.mutation_id, controls: object.controls })
    }
    function directPreviewOk(object, input) {
        var payload = isObject(input.release) && isObject(input.release.payload) ? input.release.payload : ({})
        if (!keysAre(object, ["schema_version", "reference_id", "extension_id", "release_id", "publisher_id", "name",
                              "publisher", "version", "description", "media_tags", "runtime_profile", "stable",
                              "signatures_verified", "security_tracked", "metadata_only", "discovery_qualified",
                              "source_verified", "install_available", "valid_for_seconds", "warning"])
                || object.schema_version !== 1 || !isDigest(object.reference_id) || !isDigest(object.release_id)
                || object.extension_id !== payload.extension_id || object.name !== payload.display_name
                || object.publisher !== payload.publisher_name || object.version !== payload.version
                || object.description !== payload.description || !same(object.media_tags, payload.media_tags)
                || object.runtime_profile !== payload.runtime_profile || object.signatures_verified !== true
                || object.metadata_only !== true || typeof object.stable !== "boolean"
                || typeof object.security_tracked !== "boolean" || !isRevision(object.valid_for_seconds, 1)
                || object.valid_for_seconds > 300) {
            return false
        }
        return object.discovery_qualified === false && object.source_verified === false && object.install_available === false
    }
    function targetsOk(object, extensionId) {
        var fields = ["schema_version", "extension_id", "new_instance", "instances", "next_cursor", "installation_ready"]
        if (has(object, "review_available")) {
            fields.push("review_available")
        }
        if (!keysAre(object, fields) || object.schema_version !== 1 || object.extension_id !== extensionId
                || object.installation_ready !== false
                || (has(object, "review_available") && typeof object.review_available !== "boolean")
                || !(object.instances instanceof Array) || object.instances.length > 20) {
            return false
        }
        var fresh = object.new_instance
        var absent = isObject(fresh) && controlsOk(fresh.controls, "absent")
        if (!keysAre(fresh, ["expected_revision", "controls"]) || fresh.expected_revision !== 0
                || (!absent && !controlsOk(fresh.controls, "new_instance"))) {
            return false
        }
        var seen = []
        for (var i = 0; i < object.instances.length; ++i) {
            var row = object.instances[i]
            if (!keysAre(row, ["instance_id", "name", "enabled", "expected_revision", "controls", "pending"])
                    || !isUuid(row.instance_id) || seen.indexOf(row.instance_id) >= 0
                    || typeof row.name !== "string" || row.name === "" || bytes(row.name) > 128
                    || typeof row.enabled !== "boolean" || typeof row.pending !== "boolean"
                    || !isRevision(row.expected_revision, 1)
                    || (row.controls !== null && (row.pending || !controlsOk(row.controls, "existing")))) {
                return false
            }
            seen.push(row.instance_id)
        }
        if (object.next_cursor !== null && (!isObject(object.next_cursor) || object.instances.length !== 20)) {
            return false
        }
        return !absent || (seen.length === 0 && object.next_cursor === null)
    }
    function receiptOk(value) {
        if (value === null) {
            return true
        }
        return keysAre(value, ["request_id", "kind", "status"]) && isUuid(value.request_id)
            && actionKinds.indexOf(value.kind) >= 0
            && ["queued", "running", "acknowledged", "rejected", "recovery_required", "unconfirmed"].indexOf(value.status) >= 0
    }
    // view: the exact sixteen keys and their kinds; a review's own rules are not played.
    function installViewOk(object, expectedId) {
        if (!keysAre(object, ["schema_version", "review_id", "approval_revision", "operation_id", "release_id", "phase",
                              "preparation", "review", "configured_instance", "revision", "available_actions",
                              "latest_action", "activation_request_id", "cancellation_request_id",
                              "installation_ready", "initial_request"])
                || object.schema_version !== 1 || !isUuid(object.operation_id)
                || (expectedId !== "" && object.operation_id !== expectedId) || !isDigest(object.release_id)
                || typeof object.installation_ready !== "boolean" || installPhases.indexOf(object.phase) < 0
                || !(object.available_actions instanceof Array) || object.available_actions.length > 5
                || !receiptOk(object.latest_action)) {
            return false
        }
        if (!originalRequestOk(object.initial_request) || object.initial_request.release_id !== object.release_id) {
            return false
        }
        var ids = ["configured_instance", "activation_request_id", "cancellation_request_id"]
        for (var i = 0; i < ids.length; ++i) {
            if (object[ids[i]] !== null && !isUuid(object[ids[i]])) {
                return false
            }
        }
        if ((object.revision !== null && !isRevision(object.revision))
                || (object.approval_revision !== null && !isRevision(object.approval_revision))) {
            return false
        }
        var actions = []
        for (var a = 0; a < object.available_actions.length; ++a) {
            var action = object.available_actions[a]
            if (actionKinds.indexOf(action) < 0 || actions.indexOf(action) >= 0) {
                return false
            }
            actions.push(action)
        }
        var latest = isObject(object.latest_action) ? object.latest_action.status : ""
        if (actions.length > 0 && (latest === "queued" || latest === "running"
                                   || ["activated", "cancelled", "stopped"].indexOf(object.phase) >= 0)) {
            return false
        }
        if (object.review === null) {
            if (object.review_id !== null || actions.indexOf("approve") >= 0) {
                return false
            }
        } else if (!isObject(object.review) || !isDigest(object.review_id)) {
            return false
        }
        if (actions.indexOf("approve") >= 0 && !isRevision(object.approval_revision)) {
            return false
        }
        var preparation = object.preparation
        return preparation === null || (isObject(preparation) && isUuid(preparation.preparation_id)
                                        && preparation.release_id === object.release_id)
    }
    function cardOk(card) {
        if (!isObject(card) || !identityOk(card.extension_id) || !isDigest(card.release_id)
                || card.metadata_only !== true || card.ranking_partial !== true) {
            return false
        }
        var limits = { name: 128, publisher: 128, version: 64, description: 1024 }
        for (var field in limits) {
            if (typeof card[field] !== "string" || card[field] === "" || bytes(card[field]) > limits[field]) {
                return false
            }
        }
        var support = isObject(card.support) ? card.support : ({})
        var count = support.verified_supporters
        if (!isRevision(count) || count < 5 || count > 4096 || !isRevision(support.weighted_score)
                || support.weighted_score < count || support.weighted_score > 4 * count
                || typeof support.capped !== "boolean" || support.capped !== (count === 4096)
                || support.discovery_qualified !== true || support.is_global_total !== false) {
            return false
        }
        return tagsOk(card.media_tags)
    }
    function tagsOk(tags) {
        if (!(tags instanceof Array) || tags.length > 3) {
            return false
        }
        var seen = []
        for (var i = 0; i < tags.length; ++i) {
            if (["anime", "movies", "tv", "live"].indexOf(tags[i]) < 0 || seen.indexOf(tags[i]) >= 0) {
                return false
            }
            seen.push(tags[i])
        }
        return seen.indexOf("live") < 0 || seen.length === 1
    }
    function newUuid() {
        return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, function(c) {
            var r = Math.floor(Math.random() * 16)
            return (c === "x" ? r : (r & 0x3) | 0x8).toString(16)
        })
    }

    // ---- the settings: fetchMarketplaceSettings, pollMarketplaceSettings, saveMarketplaceSettings ----
    function fetchMarketplaceSettings() {
        record("fetchMarketplaceSettings", [])
        readSettings(false)
    }
    function pollMarketplaceSettings() {
        record("pollMarketplaceSettings", [])
        if (authToken === "" || !marketplaceOwner()) {
            return
        }
        readSettings(true)
    }
    function readSettings(polling) {
        var held = marketplaceHeld
        if (held.settingsLoading && (polling || !held.settingsPolling)) {
            return
        }
        supersedeSettingsPoll()
        if (!polling) {
            held.settings = {}
            tellSettings()
        }
        setSettingsLoading(true, polling)
        storeSettingsRequestId += 1
        send("storeSettings", "GET", settingsPath, ({}), { key: "settings", polling: polling, settingsId: storeSettingsRequestId })
    }
    // The answer taken whole, with runtime_fresh, and its 30-second timer armed; a catalogue
    // progress that is refreshing or waiting and older than 30 seconds reads unavailable.
    function takeSettings(object) {
        if (!settingsOk(object)) {
            return false
        }
        var settings = copy(object)
        var catalog = isObject(settings.runtime) && isObject(settings.runtime.participation)
                      && isObject(settings.runtime.participation.catalog) ? settings.runtime.participation.catalog : null
        if (catalog !== null && (catalog.phase === "refreshing" || catalog.phase === "waiting")
                && (catalog.observed_seconds === null || catalog.observed_seconds > 30)) {
            catalog.phase = "unavailable"
        }
        settings.runtime_fresh = true
        marketplaceHeld.settings = settings
        marketplaceHeld.runtimeArmed = true
        tellSettings()
        return true
    }
    // invalidateMarketplaceRuntime.
    function invalidateRuntime() {
        var held = marketplaceHeld
        held.runtimeArmed = false
        if (!filled(held.settings)) {
            return
        }
        held.settings.runtime_fresh = false
        held.settings.runtime_status = "unknown"
        delete held.settings.runtime
        delete held.settings.startup
        delete held.settings.provider_setup
        held.settings.participation_applied = false
        tellSettings()
    }
    function storeSettingsAnswer(request, body) {
        if (request.settingsId !== storeSettingsRequestId) {
            return
        }
        setSettingsLoading(false)
        if (request.kind === "storeSettings") {
            if (!takeSettings(body)) {
                invalidateRuntime()
                requestFailed(settingsPath, "Marketplace settings were not a supported response. Reload before editing.")
            }
            return
        }
        if (!takeSettings(body)) {
            marketplaceHeld.settings = {}
            tellSettings()
            requestFailed(settingsPath, "Save was not confirmed. Reload before retrying.")
            return
        }
        marketplaceSettingsSaved()
    }
    function saveMarketplaceSettings(preferences) {
        record("saveMarketplaceSettings", [copy(preferences)])
        var held = marketplaceHeld
        if (held.settingsLoading && !held.settingsPolling) {
            return
        }
        var snapshot = isObject(held.settings.settings) ? held.settings.settings : ({})
        var chosen = isObject(preferences) ? copy(preferences) : null
        if (!isRevision(snapshot.revision) || snapshot.revision >= 9007199254740991 || !preferencesOk(chosen)) {
            requestFailed(settingsPath, "Reload valid marketplace settings and review the disclosures before saving.")
            return
        }
        var body = { expected_revision: snapshot.revision, mutation_id: newUuid(), preferences: chosen }
        supersedeSettingsPoll()
        setSettingsLoading(true)
        storeSettingsRequestId += 1
        send("storeSave", "PATCH", settingsPath, body, { key: "save", settingsId: storeSettingsRequestId })
    }

    // ---- the connection: saveMarketplaceProviderSetup, retryMarketplaceConnection, saveMarketplaceWireguard ----
    function saveMarketplaceProviderSetup(enabled, consentVersion) {
        record("saveMarketplaceProviderSetup", [enabled === true, text(consentVersion)])
        var held = marketplaceHeld
        if (held.connectionSaving || (held.settingsLoading && !held.settingsPolling) || authToken === ""
                || !marketplaceOwner() || !hasRight("secrets_manage") || held.settings.runtime_fresh !== true) {
            return
        }
        var on = enabled === true
        var setup = held.settings.provider_setup
        var settingsRevision = isObject(held.settings.settings) ? held.settings.settings.revision : 0
        if (!keysAre(setup, ["schema_version", "revision", "enabled", "consent_current", "consent_version"])
                || !isRevision(setup.revision) || !(settingsRevision >= 1)
                || (on ? text(consentVersion) !== "elixir-marketplace-warp-v1" : text(consentVersion) !== "")) {
            held.connectionNotice = "Save marketplace choices and review current VPN consent before continuing."
            tellConnection()
            return
        }
        storeConnectionRequestId += 1
        var expected = setup.revision
        var body = { schema_version: 1, expected_revision: expected, mutation_id: newUuid(), enabled: on,
                     consent_version: on ? text(consentVersion) : null }
        supersedeSettingsPoll()
        held.connectionSaving = true
        held.connectionNotice = "Saving VPN choice; protection is not confirmed."
        tellConnection()
        send("storeProvider", "PATCH", "/api/v1/marketplace/connection/provider", body,
             { key: "provider", connectionId: storeConnectionRequestId, expected: expected, enabled: on })
    }
    function storeProviderAnswer(request, body) {
        var held = marketplaceHeld
        if (request.connectionId !== storeConnectionRequestId) {
            return
        }
        held.connectionSaving = false
        var setup = isObject(body) && isObject(body.provider_setup) ? copy(body.provider_setup) : ({})
        var supported = marketplaceOwner() && isObject(body) && takeSettings(body)
        if (request.connectionId !== storeConnectionRequestId) {
            return
        }
        if (!supported || setup.revision !== request.expected + 1 || setup.enabled !== request.enabled
                || (request.enabled && setup.consent_current !== true)) {
            invalidateRuntime()
            held.connectionNotice = "VPN choice was not confirmed. Reload status before retrying."
        } else {
            held.connectionNotice = request.enabled
                ? "VPN consent saved. The server will connect using its retained marketplace identity; wait for protected status."
                : "Disconnect requested. The marketplace identity is retained for reconnecting; stopped is not confirmed yet."
        }
        tellConnection()
        pollMarketplaceSettings()
    }
    function retryMarketplaceConnection() {
        record("retryMarketplaceConnection", [])
        var held = marketplaceHeld
        if (held.connectionSaving || authToken === "" || !marketplaceOwner() || !hasRight("secrets_manage")) {
            return
        }
        held.connectionSaving = true
        held.connectionNotice = "Requesting a connection retry; protection is not confirmed."
        storeConnectionRequestId += 1
        tellConnection()
        send("storeRetry", "POST", "/api/v1/marketplace/connection/retry", { schema_version: 1 },
             { key: "retry", connectionId: storeConnectionRequestId })
    }
    function storeRetryAnswer(request, body) {
        var held = marketplaceHeld
        if (request.connectionId !== storeConnectionRequestId) {
            return
        }
        held.connectionSaving = false
        if (!marketplaceOwner() || !keysAre(body, ["schema_version", "requested"]) || body.schema_version !== 1
                || typeof body.requested !== "boolean") {
            held.connectionNotice = "Connection retry was not confirmed. Check live status."
        } else {
            held.connectionNotice = body.requested
                ? "Retry requested. Existing cleanup and protection checks must finish first."
                : "No configured connection recovery task is running. Check the server's startup configuration."
        }
        tellConnection()
        pollMarketplaceSettings()
    }
    // The file goes out once and is never kept: the notes hold "<hidden>" and its fingerprint.
    function saveMarketplaceWireguard(config) {
        record("saveMarketplaceWireguard", ["<hidden>"])
        var held = marketplaceHeld
        if (held.connectionSaving || authToken === "" || !marketplaceOwner() || !hasRight("secrets_manage")) {
            return
        }
        var material = text(config).trim()
        if (material === "" || bytes(material) > 256 * 1024 || material.indexOf("\u0000") >= 0) {
            held.connectionNotice = "Paste a bounded, dedicated WireGuard configuration."
            tellConnection()
            return
        }
        held.connectionSaving = true
        held.connectionNotice = "Saving connection configuration; protection is not confirmed."
        storeConnectionRequestId += 1
        tellConnection()
        send("storeWireguard", "POST", "/api/v1/network/protection/import/wireguard",
             { profileId: "marketplace-network", name: "Marketplace connection", purpose: "marketplace_network",
               strict: true, config: "<hidden>" },
             { key: "wireguard", connectionId: storeConnectionRequestId, hidden: [fingerprint(material)] })
    }
    function storeWireguardAnswer(request, body) {
        var held = marketplaceHeld
        if (request.connectionId !== storeConnectionRequestId) {
            return
        }
        held.connectionSaving = false
        var profile = isObject(body) && isObject(body.profile) ? body.profile : ({})
        if (!marketplaceOwner() || !isObject(body) || profile.id !== "marketplace-network"
                || profile.scope !== "marketplace_network" || profile.kind !== "wireguard_config"
                || profile.strict !== true || profile.enabled !== true || body.blocker !== null) {
            held.connectionNotice = "Connection configuration was not confirmed. Check the server before retrying."
        } else {
            held.connectionNotice = "Configuration saved. Connection readiness is shown above; the server must select this "
                                  + "saved marketplace profile. Downloader and extension-HTTP profiles are unchanged."
        }
        tellConnection()
        pollMarketplaceSettings()
    }

    // ---- searching: startMarketplaceSearch, pollMarketplaceSearch, acceptMarketplaceSearchResults ----
    function setSearchLifetime(milliseconds) {
        marketplaceHeld.searchFresh = milliseconds > 0
        marketplaceHeld.searchArmed = true
    }
    function clearSearch() {
        var held = marketplaceHeld
        var hadResults = held.results.length > 0
        held.targets = {}
        held.targetsQuery = ""
        tellInstallOnly()
        storeSearchRequestId += 1
        held.searchId = ""
        held.search = {}
        held.results = []
        held.latest = []
        held.searchLoading = false
        held.searchArmed = false
        held.prepareCatalog = false
        held.searchFresh = false
        if (hadResults) {
            tellResults()
        }
        tellSearch()
    }
    function failSearch() {
        var held = marketplaceHeld
        var hadResults = held.results.length > 0
        held.targets = {}
        held.targetsQuery = ""
        tellInstallOnly()
        held.searchLoading = false
        held.results = []
        held.latest = []
        held.search = { phase: "unavailable" }
        setSearchLifetime(300000)
        if (hadResults) {
            tellResults()
        }
        tellSearch()
    }
    function clearMarketplaceSearch() {
        record("clearMarketplaceSearch", [])
        clearSearch()
    }
    function startMarketplaceSearch(words, tags, cursor, prepareCatalog) {
        var chosen = []
        var given = tags || []
        for (var t = 0; t < given.length; ++t) {
            chosen.push(text(given[t]))
        }
        var after = text(cursor)
        var prepare = prepareCatalog === true
        record("startMarketplaceSearch", [text(words), chosen, after, prepare])
        var held = marketplaceHeld
        if (held.searchLoading) {
            return
        }
        clearSearch()
        held.prepareCatalog = prepare
        var phrase = text(words)
        if ((prepare && (phrase !== "" || chosen.length > 0 || after !== ""))
                || bytes(phrase) > 256 || chosen.length > 3 || after.length > 128
                || (after !== "" && !/^[A-Za-z0-9_-]+$/.test(after)) || !tagsOk(chosen)) {
            failSearch()
            return
        }
        var body = { query: { text: phrase, tags: chosen, limit: 20 } }
        if (after !== "") {
            body.cursor = after
        }
        if (prepare) {
            body.prepare_catalog = true
        }
        held.searchLoading = true
        held.search = { phase: "checking" }
        setSearchLifetime(60000)
        tellSearch()
        send("storeSearch", "POST", "/api/v1/marketplace/search", body, { key: "search", searchId: storeSearchRequestId })
    }
    function storeSearchAnswer(request, body) {
        var held = marketplaceHeld
        if (request.searchId !== storeSearchRequestId) {
            return
        }
        if (!isObject(body) || body.schema_version !== 1 || !isUuid(text(body.query_id).toLowerCase())) {
            failSearch()
            return
        }
        held.searchId = text(body.query_id)
        held.searchLoading = false
        tellSearch()
        pollMarketplaceSearch()
    }
    function pollMarketplaceSearch() {
        record("pollMarketplaceSearch", [])
        var held = marketplaceHeld
        if (held.searchLoading || held.searchId === "") {
            return
        }
        held.searchLoading = true
        if (!held.searchFresh && held.results.length > 0) {
            tellResults()
        }
        tellSearch()
        send("storeSearchRead", "GET", "/api/v1/marketplace/search/" + encoded(held.searchId), ({}),
             { key: held.searchId, searchId: storeSearchRequestId, queryId: held.searchId })
    }
    function storeSearchReadAnswer(request, body) {
        var held = marketplaceHeld
        if (request.searchId !== storeSearchRequestId || request.queryId !== held.searchId) {
            return
        }
        held.searchLoading = false
        if (!isObject(body) || !updateSearch(body)) {
            failSearch()
        }
    }
    // updateMarketplaceSearch, without the preparation block's deeper rules.
    function updateSearch(object) {
        var held = marketplaceHeld
        if (held.prepareCatalog !== isObject(object.preparation)) {
            return false
        }
        if (object.schema_version !== 1 || object.query_id !== held.searchId
                || ["checking", "ready", "unavailable", "stale"].indexOf(object.phase) < 0
                || object.metadata_only !== true || object.ranking_partial !== true || object.network_complete !== false
                || !(object.results instanceof Array) || object.results.length > 20
                || !isRevision(object.valid_for_seconds) || object.valid_for_seconds > 300
                || (has(object, "local_page_complete") && typeof object.local_page_complete !== "boolean")
                || (has(object, "searching_peers") && (typeof object.searching_peers !== "boolean"
                                                      || (object.searching_peers && object.phase !== "checking")))) {
            return false
        }
        var counts = ["checked", "omitted", "pending"]
        for (var c = 0; c < counts.length; ++c) {
            if (!isRevision(object[counts[c]]) || object[counts[c]] > 20) {
                return false
            }
        }
        var next = object.next_cursor
        if (next !== null && (typeof next !== "string" || next.length > 128 || !/^[A-Za-z0-9_-]+$/.test(next))) {
            return false
        }
        var latest = [], ids = []
        for (var i = 0; i < object.results.length; ++i) {
            var card = object.results[i]
            if (!cardOk(card) || ids.indexOf(card.extension_id) >= 0) {
                return false
            }
            ids.push(card.extension_id)
            latest.push(copy(card))
        }
        var stable = []
        if (held.results.length === 0) {
            stable = latest
        } else {
            var shown = []
            for (var o = 0; o < held.results.length; ++o) {
                for (var l = 0; l < latest.length; ++l) {
                    if (held.results[o].extension_id === latest[l].extension_id) {
                        stable.push(latest[l])
                        shown.push(latest[l].extension_id)
                        break
                    }
                }
            }
            for (var n = 0; n < latest.length; ++n) {
                if (shown.indexOf(latest[n].extension_id) < 0) {
                    stable.push(latest[n])
                }
            }
        }
        var resultsChanged = !same(held.results, stable) || !held.searchFresh
        held.search = copy(object)
        held.results = stable
        held.latest = latest
        setSearchLifetime(object.valid_for_seconds * 1000)
        if (!filled(targetsNow())) {
            held.targets = {}
            held.targetsQuery = ""
        }
        tellInstallOnly()
        if (resultsChanged || !held.searchFresh) {
            tellResults()
        }
        tellSearch()
        return true
    }
    function acceptMarketplaceSearchResults() {
        record("acceptMarketplaceSearchResults", [])
        var held = marketplaceHeld
        if (!held.searchFresh) {
            tellResults()
            tellSearch()
            return
        }
        if (!same(held.results, held.latest)) {
            held.results = copy(held.latest)
            tellResults()
        }
        tellSearch()
    }

    // ---- installing: the targets, the developer's file, the start, the reads, the decisions ----
    // failMarketplaceInstallationRead: the view and the targets emptied, the last good view kept.
    function failInstallRead(message) {
        var held = marketplaceHeld
        held.targets = {}
        held.targetsQuery = ""
        held.installation = {}
        held.installLoading = false
        held.installPolling = false
        held.installNotice = message
        tellInstall()
    }
    function installMessage(message) {
        marketplaceHeld.installNotice = message
        tellInstall()
    }
    function fetchMarketplaceInstallTargets(extensionId, after) {
        record("fetchMarketplaceInstallTargets", [text(extensionId), copy(after || ({}))])
        fetchTargets(text(extensionId), after, false)
    }
    function fetchMarketplaceDirectInstallTargets(after) {
        record("fetchMarketplaceDirectInstallTargets", [copy(after || ({}))])
        fetchTargets(text(directNow().extension_id), after, true)
    }
    function fetchTargets(extensionId, after, direct) {
        var held = marketplaceHeld
        if (held.installLoading) {
            return
        }
        var listed = false
        var cards = resultsNow()
        for (var i = 0; i < cards.length; ++i) {
            listed = listed || text(cards[i].extension_id) === extensionId
        }
        var page = isObject(after) ? copy(after) : ({})
        if (direct) {
            listed = directFreshNow() && text(held.direct.extension_id) === extensionId
        }
        var pageOk = keysAre(page, ["instance_id", "extension_revision"]) && isUuid(page.instance_id)
                     && isRevision(page.extension_revision, 1)
        if ((direct && !marketplaceOwner()) || !listed || (filled(page) && !pageOk)) {
            failInstallRead("Search again and choose a checked listing before inspecting installation targets.")
            return
        }
        var query = direct ? "direct:" + text(held.direct.reference_id) : held.searchId
        held.targets = {}
        held.targetsQuery = ""
        held.installLoading = true
        held.installNotice = ""
        tellInstall()
        var body = { schema_version: 1, extension_id: extensionId }
        if (filled(page)) {
            body.after = page
        }
        send("storeTargets", "POST", "/api/v1/marketplace/install/targets", body,
             { key: extensionId, epoch: storeInstallEpoch, query: query, extensionId: extensionId, direct: direct })
    }
    function storeTargetsAnswer(request, body) {
        var held = marketplaceHeld
        if (request.epoch !== storeInstallEpoch) {
            return
        }
        held.installLoading = false
        if (request.direct ? (!directFreshNow() || request.query !== "direct:" + text(held.direct.reference_id))
                           : (request.query !== held.searchId || !held.searchFresh)) {
            tellInstall()
            return
        }
        if (!isObject(body) || !targetsOk(body, request.extensionId)) {
            failInstallRead("Installation targets were not supported. Refresh before choosing a target.")
            return
        }
        held.targets = copy(body)
        held.targetsQuery = request.query
        tellInstall()
    }
    function clearDirect() {
        var held = marketplaceHeld
        storeDirectEpoch += 1
        held.direct = {}
        held.directPublication = {}
        held.directFresh = false
        if (held.targetsQuery.indexOf("direct:") === 0) {
            held.targetsQuery = ""
            held.targets = {}
        }
        tellInstall()
    }
    function clearMarketplaceDirectReference() {
        record("clearMarketplaceDirectReference", [])
        clearDirect()
    }
    function previewMarketplaceDirectReference(pasted) {
        record("previewMarketplaceDirectReference", [text(pasted)])
        var held = marketplaceHeld
        if (held.directLoading || held.installLoading) {
            return
        }
        clearDirect()
        if (!marketplaceOwner() || bytes(text(pasted)) > 65536) {
            installMessage("A current owner and a signed developer reference of at most 64 KiB are required.")
            return
        }
        var input = null
        try {
            input = JSON.parse(text(pasted))
        } catch (unreadable) {
            input = null
        }
        if (!isObject(input) || !publicationOk(input)) {
            installMessage("Paste the signed publication.json object, not a URL, package or verification claim.")
            return
        }
        storeDirectRequestEpoch = storeDirectEpoch
        held.directLoading = true
        held.installNotice = ""
        tellInstall()
        send("storeImport", "POST", "/api/v1/marketplace/import", input,
             { key: "import", epoch: storeDirectEpoch, input: copy(input) })
    }
    function storeImportAnswer(request, body) {
        var held = marketplaceHeld
        if (storeDirectRequestEpoch !== request.epoch) {
            return
        }
        held.directLoading = false
        if (request.epoch !== storeDirectEpoch) {
            tellInstall()
            return
        }
        if (!marketplaceOwner() || !isObject(body) || !directPreviewOk(body, request.input)) {
            installMessage("The signed reference preview was not supported. Nothing was installed.")
            return
        }
        held.directPublication = copy(request.input)
        held.direct = copy(body)
        held.directFresh = true
        tellInstall()
    }
    function directRunsOut() {
        if (!marketplaceHeld.directFresh) {
            return false
        }
        clearDirect()
        return true
    }
    function startMarketplaceInstallation(extensionId, releaseId, name, instanceId) {
        record("startMarketplaceInstallation", [text(extensionId), text(releaseId), text(name), text(instanceId)])
        startSource(text(extensionId), text(releaseId), text(name), text(instanceId), false)
    }
    function startMarketplaceDirectInstallation(name, instanceId, accepted) {
        record("startMarketplaceDirectInstallation", [text(name), text(instanceId), accepted === true])
        if (accepted !== true || !directFreshNow()) {
            installMessage("Review the exact developer reference and explicitly accept its unqualified adoption before installing.")
            return
        }
        var direct = marketplaceHeld.direct
        startSource(text(direct.extension_id), text(direct.release_id), text(name), text(instanceId), true)
    }
    function startSource(extensionId, releaseId, name, instanceId, direct) {
        var held = marketplaceHeld
        if (held.installLoading) {
            return
        }
        if (!marketplaceOwner()) {
            installMessage("Only the current server owner can manage an installation.")
            return
        }
        var selected = targetsNow()
        var listed = false
        var cards = resultsNow()
        for (var i = 0; i < cards.length; ++i) {
            listed = listed || (text(cards[i].extension_id) === extensionId && text(cards[i].release_id) === releaseId)
        }
        if (direct) {
            listed = directFreshNow() && held.targetsQuery === "direct:" + text(held.direct.reference_id)
                     && extensionId === text(held.direct.extension_id) && releaseId === text(held.direct.release_id)
        }
        if (!listed || text(selected.extension_id) !== extensionId || selected.review_available !== true
                || selected.installation_ready !== false) {
            installMessage("Installation review is not enabled for this checked listing on this server.")
            return
        }
        var terminal = ["activated", "cancelled", "stopped"].indexOf(text(held.installation.phase)) >= 0
        if ((held.installationId !== "" && !terminal) || (filled(held.originalStart) && held.installationId === "")) {
            installMessage("Check or retry the original installation before starting another request.")
            return
        }
        var target = {}, observed = {}, expected = undefined
        if (instanceId === "") {
            target = { kind: "new", name: name }
            observed = isObject(selected.new_instance) ? copy(selected.new_instance.controls) : ({})
            expected = isObject(selected.new_instance) ? selected.new_instance.expected_revision : undefined
        } else {
            var rows = selected.instances || []
            for (var r = 0; r < rows.length; ++r) {
                if (rows[r].instance_id === instanceId && !rows[r].pending && isObject(rows[r].controls)) {
                    target = { kind: "existing", instance_id: instanceId }
                    observed = copy(rows[r].controls)
                    expected = rows[r].expected_revision
                    break
                }
            }
        }
        var request = { schema_version: 1, query_id: held.targetsQuery, extension_id: extensionId, release_id: releaseId,
                        target: target, expected_revision: expected === undefined ? null : expected,
                        controls: observed, mutation_id: newUuid() }
        if (direct) {
            delete request.query_id
            delete request.extension_id
            delete request.release_id
            request.request_id = newUuid()
            request.publication = copy(held.directPublication)
            request.accepted_reference = text(held.direct.reference_id)
            request.accept_unqualified = true
        }
        if (!startOk(request)) {
            installMessage("Refresh and choose an available target with a name of at most 128 UTF-8 bytes.")
            return
        }
        held.originalStart = request
        held.originalAction = {}
        held.actionOperation = ""
        held.setupPrint = ""
        held.installation = {}
        held.installationId = ""
        held.lastGood = {}
        held.lastGoodAt = 0
        sendOriginalStart()
    }
    function retryMarketplaceInstallationStart() {
        record("retryMarketplaceInstallationStart", [])
        if (marketplaceHeld.installLoading) {
            return
        }
        if (!marketplaceOwner() || !startOk(marketplaceHeld.originalStart)) {
            installMessage("Reconnect to the original operation before retrying.")
            return
        }
        sendOriginalStart()
    }
    function sendOriginalStart() {
        var held = marketplaceHeld
        held.installLoading = true
        held.installNotice = ""
        tellInstall()
        var direct = has(held.originalStart, "publication")
        send("storeStart", "POST", direct ? installationsPath + "direct" : installationsPath.slice(0, -1),
             copy(held.originalStart), { key: "start", epoch: storeInstallEpoch, direct: direct })
    }
    function storeStartAnswer(request, body) {
        var held = marketplaceHeld
        if (request.epoch !== storeInstallEpoch) {
            return
        }
        held.installLoading = false
        if (!keysAre(body, ["schema_version", "operation_id"]) || body.schema_version !== 1 || !isUuid(body.operation_id)) {
            failInstallRead("Start acknowledgement was not supported. Check the original operation before retrying.")
            return
        }
        held.installationId = body.operation_id
        tellInstall()
        readInstallation(false, true)
    }
    function fetchCurrentMarketplaceInstallation() {
        record("fetchCurrentMarketplaceInstallation", [])
        readInstallation(true, false)
    }
    function pollMarketplaceInstallation() {
        record("pollMarketplaceInstallation", [])
        readInstallation(false, false)
    }
    // readMarketplaceInstallation(current, followUp): a read a page asks for raises the polling
    // flag with loading; the read the client sends by itself after a start or a decision does not.
    function readInstallation(current, followUp) {
        var held = marketplaceHeld
        if (held.installLoading || (!current && held.installationId === "")) {
            return
        }
        if (emptying) {
            // Asked for inside the emptying: turned away inside the send with its reason, heard by
            // its ticket and the two failure signals, with no flag raised, no notice left and
            // nothing told (the request carries no handler of its own).
            send(current ? "storeCurrent" : "storeStatus", "GET", installationsPath + (current ? "current" : held.installationId),
                 ({}), { key: current ? "current" : held.installationId, epoch: storeInstallEpoch,
                         operationId: held.installationId, followUpRead: followUp === true, noHandler: true })
            return
        }
        var id = held.installationId
        held.installLoading = true
        held.installPolling = !followUp
        held.installNotice = ""
        tellInstall()
        send(current ? "storeCurrent" : "storeStatus", "GET", installationsPath + (current ? "current" : id), ({}),
             { key: current ? "current" : id, epoch: storeInstallEpoch, operationId: id, followUpRead: followUp === true })
    }
    function storeInstallationAnswer(request, body) {
        var held = marketplaceHeld
        if (request.epoch !== storeInstallEpoch) {
            return
        }
        held.installLoading = false
        held.installPolling = false
        var result = body
        if (request.kind === "storeCurrent") {
            if (!keysAre(body, ["schema_version", "operation"]) || body.schema_version !== 1) {
                failInstallRead("Current installation response was not supported.")
                return
            }
            if (body.operation === null) {
                held.installation = {}
                held.installationId = ""
                held.lastGood = {}
                held.lastGoodAt = 0
                tellInstall()
                return
            }
            result = body.operation
        }
        if (!isObject(result) || !installViewOk(result, request.kind === "storeCurrent" ? "" : request.operationId)) {
            failInstallRead("Installation status was not supported. Retry the original operation.")
            return
        }
        if (held.actionOperation !== result.operation_id) {
            held.originalAction = {}
            held.actionOperation = ""
            held.setupPrint = ""
        }
        var initial = result.initial_request
        var start = held.originalStart
        var sameDirect = has(start, "publication") && initial.direct_reference === start.accepted_reference
                         && initial.query_id === start.request_id && !has(initial, "upload_source")
                         && initial.mutation_id === start.mutation_id && same(initial.target, start.target)
                         && same(initial.controls, start.controls) && initial.expected_revision === start.expected_revision
        if (!sameDirect) {
            held.originalStart = copy(initial)
        }
        held.installation = copy(result)
        held.installationId = result.operation_id
        held.lastGood = copy(result)
        held.lastGoodAt = Date.now()
        tellInstall()
    }
    function actionAvailable(kind) {
        var held = marketplaceHeld
        var offered = held.installation.available_actions || []
        return !held.installLoading && marketplaceOwner() && held.installationId !== ""
            && text(held.installation.operation_id) === held.installationId && offered.indexOf(kind) >= 0
    }
    function approveMarketplaceInstallation(automaticUpdates) {
        record("approveMarketplaceInstallation", [automaticUpdates === true])
        var value = marketplaceHeld.installation
        if (!isDigest(value.review_id) || !isRevision(value.approval_revision) || value.approval_revision >= 9007199254740991) {
            installMessage("Poll the original permission review before approving.")
            return
        }
        var keys = isObject(value.review) && isObject(value.review.scope) && (value.review.scope.secret_keys instanceof Array)
                   ? value.review.scope.secret_keys : []
        if (keys.length > 0 && !hasRight("secrets_manage")) {
            installMessage("Secret-management permission is required to approve this extension.")
            return
        }
        sendAction({ action: "approve", review_id: value.review_id, expected_revision: value.approval_revision,
                     automatic_updates: automaticUpdates === true }, false, null)
    }
    // A key's value goes out once and is never kept: the request holds "<hidden>", and only a
    // fingerprint of the install and the values together decides whether the number is kept.
    function submitMarketplaceInstallationSetup(values) {
        var given = isObject(values) ? values : ({})
        var noted = {}
        for (var key in given) {
            noted[key] = given[key] === null ? null : "<hidden>"
        }
        record("submitMarketplaceInstallationSetup", [noted])
        if (!actionAvailable("setup")) {
            installMessage("Setup is not available. Poll the original operation.")
            return
        }
        var scope = isObject(marketplaceHeld.installation.review) && isObject(marketplaceHeld.installation.review.scope)
                    ? marketplaceHeld.installation.review.scope : ({})
        var names = (scope.secret_keys instanceof Array) ? scope.secret_keys : []
        var keys = Object.keys(given).sort()
        if (keys.length > 64 || names.length > 64 || (names.length > 0 && !hasRight("secrets_manage"))) {
            installMessage("Setup needs bounded inputs and current secret-management permission.")
            return
        }
        var shown = [], real = [], prints = []
        for (var i = 0; i < keys.length; ++i) {
            var name = keys[i]
            if (names.indexOf(name) < 0 || !/^[A-Za-z0-9_.-]{1,64}$/.test(name)) {
                installMessage("A setup key is outside the original permission review.")
                return
            }
            var value = given[name]
            if (value === null) {
                shown.push({ operation: "remove", key: name })
                real.push({ operation: "remove", key: name })
            } else if (typeof value === "string" && bytes(value) <= 65536) {
                shown.push({ operation: "set", key: name, value: "<hidden>", rotatable: false })
                real.push({ operation: "set", key: name, value: value, rotatable: false })
                prints.push(fingerprint(value))
            } else {
                installMessage("Each setup value must be a string of at most 64 KiB.")
                return
            }
        }
        var print = fingerprint(canonical({ operation: marketplaceHeld.installationId, credentials: real }))
        real = null
        sendAction({ action: "setup", credentials: shown }, false, { print: print, prints: prints })
    }
    function activateMarketplaceInstallation() {
        record("activateMarketplaceInstallation", [])
        sendAction({ action: "activate" }, false, null)
    }
    function cancelMarketplaceInstallation() {
        record("cancelMarketplaceInstallation", [])
        sendAction({ action: "cancel" }, false, null)
    }
    function retryMarketplaceInstallationStage() {
        record("retryMarketplaceInstallationStage", [])
        sendAction({ action: "retry_stage" }, false, null)
    }
    function retryMarketplaceInstallationAction() {
        record("retryMarketplaceInstallationAction", [])
        var held = marketplaceHeld
        if (held.installLoading) {
            return
        }
        if (held.originalAction.action === "setup") {
            installMessage("Check status, or re-enter the exact original setup values to retry. Secret values are not cached.")
            return
        }
        if (!filled(held.originalAction) || held.actionOperation !== held.installationId) {
            installMessage("Reconnect to the original operation before retrying an action.")
            return
        }
        sendAction(copy(held.originalAction), true, null)
    }
    // sendMarketplaceInstallationAction: a set-up with the very same values as the last set-up
    // sent keeps its number, other values get a new one; any other kind keeps its first number
    // and refuses changed input.
    function sendAction(request, retry, setUp) {
        var held = marketplaceHeld
        if (held.installLoading) {
            return
        }
        var kind = text(request.action)
        if (!marketplaceOwner() || !isUuid(held.installationId) || actionKinds.indexOf(kind) < 0
                || (!retry && !actionAvailable(kind))) {
            installMessage("This action is not currently available. Poll the original operation.")
            return
        }
        var setupInput = kind === "setup" && setUp !== null ? setUp.print : ""
        if (!retry) {
            var mutation = undefined
            if (held.actionOperation === held.installationId && held.originalAction.action === kind) {
                var prior = copy(held.originalAction)
                mutation = prior.mutation_id
                delete prior.mutation_id
                if (kind === "setup") {
                    if (setupInput !== held.setupPrint) {
                        mutation = undefined
                    }
                } else if (!same(prior, request)) {
                    installMessage("Retry the original decision or cancel before changing its input.")
                    return
                }
            } else if (kind === "activate") {
                mutation = held.installation.activation_request_id
            } else if (kind === "cancel") {
                mutation = held.installation.cancellation_request_id
            }
            if (!isUuid(mutation)) {
                mutation = newUuid()
            }
            request.mutation_id = mutation
        }
        if (kind === "setup") {
            held.originalAction = { action: "setup", mutation_id: request.mutation_id }
            held.setupPrint = setupInput
        } else {
            held.originalAction = copy(request)
            held.setupPrint = ""
        }
        held.actionOperation = held.installationId
        var id = held.installationId
        held.installLoading = true
        held.installNotice = ""
        held.installation.available_actions = []
        tellInstall()
        send("storeAction", "POST", installationsPath + id + "/actions", { schema_version: 1, request: copy(request) },
             { key: kind, epoch: storeInstallEpoch, operationId: id, action: kind, mutationId: request.mutation_id,
               hidden: setUp !== null ? setUp.prints : [] })
    }
    function storeActionAnswer(request, body) {
        var held = marketplaceHeld
        if (request.epoch !== storeInstallEpoch) {
            return
        }
        held.installLoading = false
        var receipt = isObject(body) ? body.receipt : undefined
        if (!keysAre(body, ["schema_version", "operation_id", "receipt"]) || body.schema_version !== 1
                || body.operation_id !== request.operationId || !isObject(receipt) || !receiptOk(receipt)
                || receipt.request_id !== request.mutationId || receipt.kind !== request.action) {
            failInstallRead("Action acknowledgement was not supported. Check the original operation before retrying.")
            return
        }
        tellInstall()
        readInstallation(false, true)
    }

    // ---- each store request's own failure handler, before the two failure signals ----
    function failedStoreRequest(request) {
        var held = marketplaceHeld
        if (request.noHandler === true) {
            return
        }
        switch (request.kind) {
        case "storeSettings":
            if (request.settingsId === storeSettingsRequestId) {
                invalidateRuntime()
                setSettingsLoading(false)
            }
            return
        case "storeSave":
            if (request.settingsId === storeSettingsRequestId) {
                setSettingsLoading(false)
                held.settings = {}
                tellSettings()
            }
            return
        case "storeProvider":
            if (request.connectionId === storeConnectionRequestId) {
                held.connectionSaving = false
                invalidateRuntime()
                held.connectionNotice = "VPN choice outcome is unconfirmed. Reload before retrying; no alternate network was selected."
                tellConnection()
                pollMarketplaceSettings()
            }
            return
        case "storeRetry":
            if (request.connectionId === storeConnectionRequestId) {
                held.connectionSaving = false
                held.connectionNotice = "Retry outcome is unconfirmed. No alternate network was selected."
                tellConnection()
            }
            return
        case "storeWireguard":
            if (request.connectionId === storeConnectionRequestId) {
                held.connectionSaving = false
                held.connectionNotice = "Save outcome is unconfirmed. Check the connection before retrying; no alternate network was selected."
                tellConnection()
            }
            return
        case "storeSearch": case "storeSearchRead":
            if (request.searchId === storeSearchRequestId) {
                failSearch()
            }
            return
        case "storeTargets":
            if (request.epoch === storeInstallEpoch) {
                failInstallRead("Target checks were not confirmed. No installation was requested.")
            }
            return
        case "storeImport":
            if (storeDirectRequestEpoch !== request.epoch) {
                return
            }
            held.directLoading = false
            if (request.epoch === storeDirectEpoch) {
                installMessage("Reference checks were not confirmed. Nothing was installed or made searchable.")
            } else {
                tellInstall()
            }
            return
        case "storeStart":
            if (request.epoch === storeInstallEpoch) {
                failInstallRead("Start was not confirmed. Check current status or retry the original request; it may already be running.")
            }
            return
        case "storeCurrent": case "storeStatus":
            if (request.epoch === storeInstallEpoch) {
                failInstallRead("Installation status was not confirmed. The server operation may still be running.")
            }
            return
        case "storeAction":
            if (request.epoch === storeInstallEpoch) {
                held.installLoading = false
                installMessage("Action was not confirmed. Check status or retry the original request; it may already have been handled.")
            }
            return
        }
    }

    // ---- the protection profiles: fetchNetworkProtectionProfiles, updateNetworkProtectionProfiles ----
    function fetchNetworkProtectionProfiles() {
        record("fetchNetworkProtectionProfiles", [])
        send("profiles", "GET", "/api/v1/network/protection/profiles", ({}), { key: "profiles" })
    }
    function profilesAnswer(request, body) {
        if (!isObject(body)) {
            requestFailed("/api/v1/network/protection/profiles", "Network protection profiles response was not an object.")
            return
        }
        if (hold("networkProtectionProfiles", body)) {
            networkProtectionChanged()
        }
    }

    // ---- a set from a list: applyBlueprintPlan, confirmExtensionsPlan, fetchExtensionRunDetail ----
    // The ids go into the address as they are.
    function applyBlueprintPlan(blueprintId, paramsJson) {
        record("applyBlueprintPlan", [text(blueprintId), text(paramsJson)])
        var path = "/api/v1/extensions/blueprints/apply"
        var trimmed = text(blueprintId).trim()
        if (trimmed === "") {
            requestFailed(path, "Blueprint id is required.")
            return
        }
        var body = { blueprint_id: trimmed }
        if (text(paramsJson).trim() !== "") {
            var parsed
            try {
                parsed = JSON.parse(text(paramsJson))
            } catch (unreadable) {
                requestFailed(path, "Params JSON is invalid.")
                return
            }
            if (parsed !== null) {
                body.params = parsed
            }
        }
        send("plan", "POST", path, body, { key: trimmed })
    }
    function planAnswer(request, body) {
        if (!isObject(body)) {
            requestFailed("/api/v1/extensions/blueprints/apply", "Plan response was not an object.")
            return
        }
        // updateExtensionsPlan: the plan, its conflicts and its id; told once if any differs.
        var conflicts = (body.conflicts instanceof Array) ? copy(body.conflicts) : []
        var planId = has(body, "plan_id") ? jsonText(body.plan_id) : jsonText(body.planId)
        var changed = false
        if (!same(conflicts, raw.extensionsPlanConflicts)) {
            keep("extensionsPlanConflicts", conflicts)
            changed = true
        }
        if (planId !== extensionsPlanId) {
            extensionsPlanId = planId
            changed = true
        }
        if (!same(body, raw.extensionsPlan) || changed) {
            keep("extensionsPlan", body)
        }
        fetchDesiredBlueprints()
    }
    function confirmExtensionsPlan(planId) {
        record("confirmExtensionsPlan", [text(planId)])
        var trimmed = text(planId).trim()
        if (trimmed === "") {
            requestFailed("/api/v1/extensions/plan/:id/confirm", "Plan id is required.")
            return
        }
        send("planConfirm", "POST", "/api/v1/extensions/plan/" + trimmed + "/confirm", ({}), { key: trimmed })
    }
    function terminalRun(status) {
        return status === "completed" || status === "failed" || status === "canceled"
    }
    function planConfirmAnswer(request, body) {
        if (!isObject(body)) {
            requestFailed("/api/v1/extensions/plan/:id/confirm", "Plan confirm response was not an object.")
            return
        }
        var runId = jsonText(body.run_id)
        var status = jsonText(body.status)
        var changed = false
        if (runId !== "" && extensionsRunId !== runId) {
            extensionsRunId = runId
            if (raw.extensionsRunSteps.length > 0) {
                keep("extensionsRunSteps", [])
            }
            changed = true
        }
        if (runId !== "") {
            var summary = copy(raw.extensionsRun) || ({})
            summary.run_id = runId
            if (status !== "") {
                summary.status = status
            }
            if (!same(summary, raw.extensionsRun)) {
                raw.extensionsRun = summary
                changed = true
            }
            if (changed) {
                keep("extensionsRun", raw.extensionsRun)
            }
            fetchExtensionRunDetail(runId)
            fetchExtensionRuns()
        }
        if (terminalRun(status)) {
            fetchExtensionInstances()
            fetchInstanceSecrets()
            fetchDesiredBlueprints()
            fetchManagerPreferences()
        } else {
            fetchDesiredBlueprints()
        }
        keep("extensionsPlan", raw.extensionsPlan)
    }
    function fetchExtensionRunDetail(runId) {
        record("fetchExtensionRunDetail", [text(runId)])
        var trimmed = text(runId).trim()
        if (trimmed === "") {
            requestFailed("/api/v1/extensions/runs/:id", "Run id is required.")
            return
        }
        send("runDetail", "GET", "/api/v1/extensions/runs/" + trimmed, ({}), { key: trimmed })
    }
    // updateExtensionsRun: the run with its stages, its steps and its id, told once; the four
    // reads only when the run has just ended.
    function runDetailAnswer(request, body) {
        if (!isObject(body)) {
            requestFailed("/api/v1/extensions/runs/:id", "Run detail response was not an object.")
            return
        }
        var run = isObject(body.run) ? copy(body.run) : ({})
        if (has(body, "stageSummary")) {
            run.stageSummary = isObject(body.stageSummary) ? copy(body.stageSummary) : ({})
        } else if (has(body, "stage_summary")) {
            run.stageSummary = isObject(body.stage_summary) ? copy(body.stage_summary) : ({})
        }
        var steps = (body.steps instanceof Array) ? copy(body.steps) : []
        var runId = isObject(body.run) ? jsonText(body.run.run_id) : ""
        var before = jsonText((raw.extensionsRun || ({})).status)
        var after = isObject(body.run) ? jsonText(body.run.status) : ""
        var changed = !same(run, raw.extensionsRun)
        if (!same(steps, raw.extensionsRunSteps)) {
            keep("extensionsRunSteps", steps)
            changed = true
        }
        if (runId !== "" && extensionsRunId !== runId) {
            extensionsRunId = runId
            changed = true
        }
        if (changed) {
            keep("extensionsRun", run)
        }
        if (terminalRun(after) && !terminalRun(before)) {
            fetchExtensionInstances()
            fetchInstanceSecrets()
            fetchDesiredBlueprints()
            fetchManagerPreferences()
        }
    }

    // ---- the emptying: clearMarketplaceState ----
    // Every store slot emptied first, then each change told once, only where something was held,
    // in the client's order; with a reason inside the window that turns a request away. The last
    // good view of an install is kept only when asked (the same person).
    function emptyStoreSlots(reason, keepLastGood) {
        var held = marketplaceHeld
        storeConnectionRequestId += 1
        storeSettingsRequestId += 1
        storeSearchRequestId += 1
        storeInstallEpoch += 1
        storeDirectEpoch += 1
        storeDirectRequestEpoch = storeDirectEpoch
        var keepGood = keepLastGood === true
        var connection = held.connectionSaving || held.connectionNotice !== ""
        var lastGood = !keepGood && (filled(held.lastGood) || held.lastGoodAt !== 0)
        var installation = filled(held.targets) || held.targetsQuery !== "" || filled(held.installation)
                || held.installationId !== "" || held.installNotice !== "" || held.installLoading || held.installPolling
                || filled(held.originalStart) || filled(held.originalAction) || held.actionOperation !== ""
                || filled(held.direct) || filled(held.directPublication) || held.directLoading || lastGood
        var results = held.results.length > 0
        var search = results || filled(held.search) || held.searchId !== "" || held.searchLoading
                || held.latest.length > 0 || held.prepareCatalog || held.searchArmed
        var settings = filled(held.settings)
        var settingsLoading = held.settingsLoading || held.settingsPolling

        held.connectionSaving = false
        held.connectionNotice = ""
        held.targets = {}
        held.targetsQuery = ""
        held.installation = {}
        held.installationId = ""
        held.installNotice = ""
        held.installLoading = false
        held.installPolling = false
        held.originalStart = {}
        held.originalAction = {}
        held.setupPrint = ""
        held.actionOperation = ""
        held.direct = {}
        held.directPublication = {}
        held.directFresh = false
        held.directLoading = false
        if (!keepGood) {
            held.lastGood = {}
            held.lastGoodAt = 0
        }
        held.searchId = ""
        held.search = {}
        held.results = []
        held.latest = []
        held.searchLoading = false
        held.prepareCatalog = false
        held.searchFresh = false
        held.searchArmed = false
        held.settings = {}
        held.settingsLoading = false
        held.settingsPolling = false
        held.runtimeArmed = false

        // The window that turns a request away opens before the plain flags are set: in the client
        // those flags are told only through the store's own signals, inside the window, so a page
        // that asks for something from a flag's change must be turned away here too.
        var was = emptying, wasReason = emptyingReason
        if (text(reason) !== "") {
            emptying = true
            emptyingReason = reason
        }
        mirror()
        if (connection) {
            marketplaceConnectionChanged()
        }
        if (installation) {
            retell("marketplaceInstallation")
        }
        tellView()
        if (results) {
            retell("marketplaceSearchResults")
        }
        if (search) {
            retell("marketplaceSearch")
        }
        if (settings) {
            retell("marketplaceSettings")
        }
        if (settingsLoading) {
            if (marketplaceSettingsLoading !== held.settingsLoading) {
                marketplaceSettingsLoading = held.settingsLoading
            } else {
                marketplaceSettingsLoadingChanged()
            }
        }
        emptying = was
        emptyingReason = wasReason
    }

    // ---- the store's helpers ----
    function settingsRunOut() {
        if (!marketplaceHeld.runtimeArmed) {
            return false
        }
        invalidateRuntime()
        return true
    }
    // The search's lifetime ran out: always told, as the client's timer tells it.
    function searchRunsOut() {
        var held = marketplaceHeld
        if (!held.searchArmed) {
            return false
        }
        held.searchArmed = false
        held.searchFresh = false
        held.results = []
        held.latest = []
        held.search.phase = "stale"
        held.targets = {}
        held.targetsQuery = ""
        tellInstallOnly()
        tellResults()
        tellSearch()
        return true
    }
    function storeSettingsArrive(answer, which) { return succeed(pick(["storeSettings"], which), answer) }
    function storeSaved(answer, which) { return succeed(pick(["storeSave"], which), answer) }
    function storeSaveFails(words, which, detail) { return fail(pick(["storeSave"], which), words, detail) }
    function storeProviderSaved(answer, which) { return succeed(pick(["storeProvider"], which), answer) }
    function storeRetryAnswers(requested, which) {
        return succeed(pick(["storeRetry"], which), { schema_version: 1, requested: requested !== false })
    }
    function storeWireguardSaved(answer, which) {
        return succeed(pick(["storeWireguard"], which), answer !== undefined ? answer : {
            profile: { id: "marketplace-network", name: "Marketplace connection", kind: "wireguard_config", enabled: true,
                       strict: true, scope: "marketplace_network", provider: null, gateway_runtime: "gluetun_wireguard",
                       status: "unknown" },
            checks: [{ code: "wireguard_interface_section", status: "pass", severity: "info",
                       detail: "WireGuard config includes an [Interface] section." }],
            blocker: null })
    }
    function storeSearchStarted(queryId, which) {
        return succeed(pick(["storeSearch"], which), { schema_version: 1, query_id: text(queryId) !== "" ? text(queryId) : ids.queryId })
    }
    function storeSearchArrives(answer, which) { return succeed(pick(["storeSearchRead"], which), answer) }
    function storeTargetsArrive(answer, which) { return succeed(pick(["storeTargets"], which), answer) }
    function storeImportArrives(preview, which) { return succeed(pick(["storeImport"], which), preview) }
    function storeStartAnswers(operationId, which) {
        return succeed(pick(["storeStart"], which), { schema_version: 1, operation_id: text(operationId) })
    }
    function storeInstallationArrives(answer, which) {
        var request = pick(["storeStatus", "storeCurrent"], which)
        if (request === null) {
            return 0
        }
        return succeed(request, request.kind === "storeCurrent" ? { schema_version: 1, operation: answer } : answer)
    }
    function storeNoInstallation(which) {
        return succeed(pick(["storeCurrent"], which), { schema_version: 1, operation: null })
    }
    function storeActionAnswers(which, status) {
        var request = pick(["storeAction"], which)
        if (request === null) {
            return 0
        }
        return succeed(request, { schema_version: 1, operation_id: request.operationId,
                                  receipt: { request_id: request.mutationId, kind: request.action,
                                             status: status !== undefined ? status : "queued" } })
    }
    // A whole answer, or a receipt only (wrapped with the request's install).
    function storeActionAnswersWith(answer, which) {
        var request = pick(["storeAction"], which)
        if (request === null) {
            return 0
        }
        var body = isObject(answer) && has(answer, "receipt") ? answer
                 : { schema_version: 1, operation_id: request.operationId, receipt: answer }
        return succeed(request, body)
    }
    function storeTimedOut(kind, which) {
        if (kind === "storeUninstall") {
            return storeUninstallTimedOut(which)
        }
        return fail(pick([kind], which), "Operation canceled", { status: 0 })
    }
    // A check of the install (a read by id or of the current one, a page's own or the read that
    // follows a start or a decision) that ends without a view, as readMarketplaceInstallation's
    // failure handler takes it: the view and the targets emptied, the id, the start and the last
    // good view kept, both flags down, the notice "Installation status was not confirmed. The
    // server operation may still be running.", told as one install change and, when it differs,
    // one view change; then requestFailedDetailed and requestFailed; the ticket's end is posted
    // and comes a turn later. Each returns the ticket whose end it posted (0 when none).
    //   installCheckGivesUp(which)   the client's own limit on the read ran out (15 s): Qt's
    //                                "Operation canceled", with no status and no code
    //   installCheckFails(words, which, detail)   the server answered with an error; by default
    //                                "Internal Server Error" with status 500
    function installCheckGivesUp(which) {
        return fail(pick(["storeStatus", "storeCurrent"], which), "Operation canceled", { status: 0 })
    }
    function installCheckFails(words, which, detail) {
        return fail(pick(["storeStatus", "storeCurrent"], which), words === undefined ? "Internal Server Error" : words,
                    detail === undefined ? { status: 500 } : detail)
    }
    // An add-on from one of the server's lists got (installExtensionSource): the install's answer,
    // then the three reads the client sends from it under the same ticket, in its order, each
    // answered: the catalogue (sampleCatalogAfterListInstall), the copies (sampleInstances()) and
    // the status (sampleStatus()). Returns the ticket whose end the last answer posted.
    function listInstallWorks(extensionId, name, asSet, which) {
        var request = pick(["install"], which)
        if (request === null) {
            return 0
        }
        var first = requests.length
        installAnswers(request.id)
        var reads = requests.slice(first).filter(function(one) { return one.ticket === request.ticket })
        var ended = 0
        for (var i = 0; i < reads.length; ++i) {
            if (reads[i].kind === "catalog") {
                ended = catalogArrives(sampleCatalogAfterListInstall(extensionId, name, asSet), reads[i].id)
            } else if (reads[i].kind === "instances") {
                ended = instancesArrive(sampleInstances(), reads[i].id)
            } else if (reads[i].kind === "status") {
                ended = statusArrives(sampleStatus(), reads[i].id)
            }
        }
        return ended
    }
    // Every failure of a store request but a save's, of every kind: one helper, none per kind.
    function storeRequestFails(kinds, words, which, detail) {
        var given = (kinds instanceof Array) ? kinds : [kinds]
        var allowed = ["storeSettings", "storeProvider", "storeRetry", "storeWireguard", "storeSearch", "storeSearchRead",
                       "storeTargets", "storeImport", "storeStart", "storeCurrent", "storeStatus", "storeAction",
                       "profiles", "plan", "planConfirm", "runDetail"]
        return fail(pick(given.filter(function(kind) { return allowed.indexOf(kind) >= 0 }), which), words, detail)
    }
    function profilesArrive(answer, which) { return succeed(pick(["profiles"], which), answer) }
    // Only the two connection routes answer this one.
    function refuseLacksRight(kind, which) {
        if (kind !== "storeRetry" && kind !== "storeProvider") {
            return 0
        }
        return fail(pick([kind], which), "principal lacks the required capability", { status: 403, code: "forbidden" })
    }
    function storePlanArrives(plan, which) { return succeed(pick(["plan"], which), plan) }
    function storePlanConfirmed(runId, status, which) {
        return succeed(pick(["planConfirm"], which), { run_id: text(runId), status: status !== undefined ? status : "pending" })
    }
    function storeRunDetailArrives(detail, which) { return succeed(pick(["runDetail"], which), detail) }
    // Store slots held before a test starts, each group told once as the client tells it.
    function setStore(values) {
        var given = values || ({})
        var held = marketplaceHeld
        if (has(given, "marketplaceSettings")) {
            var settings = copy(given.marketplaceSettings)
            if (!has(settings, "runtime_fresh")) {
                settings.runtime_fresh = true
                held.runtimeArmed = true
            }
            held.settings = settings
            tellSettings()
        }
        if (has(given, "marketplaceConnectionSaving") || has(given, "marketplaceConnectionNotice")) {
            held.connectionSaving = given.marketplaceConnectionSaving === true
            held.connectionNotice = text(given.marketplaceConnectionNotice)
            tellConnection()
        }
        if (has(given, "marketplaceInstallation") || has(given, "marketplaceInstallationNotice")
                || has(given, "marketplaceInstallationLastGood")) {
            if (has(given, "marketplaceInstallation")) {
                held.installation = copy(given.marketplaceInstallation)
                held.installationId = text(held.installation.operation_id)
                held.lastGood = copy(held.installation)
                held.lastGoodAt = Date.now()
            }
            if (has(given, "marketplaceInstallationLastGood")) {
                held.lastGood = copy(given.marketplaceInstallationLastGood)
                held.lastGoodAt = has(given, "marketplaceInstallationLastGoodAt") ? whole(given.marketplaceInstallationLastGoodAt) : Date.now()
            }
            if (has(given, "marketplaceInstallationNotice")) {
                held.installNotice = text(given.marketplaceInstallationNotice)
            }
            tellInstall()
        }
        if (has(given, "marketplaceSearch")) {
            var search = copy(given.marketplaceSearch)
            held.search = search
            held.searchId = text(search.query_id)
            held.latest = (search.results instanceof Array) ? copy(search.results) : []
            held.results = has(given, "marketplaceSearchResults") ? copy(given.marketplaceSearchResults) : copy(held.latest)
            setSearchLifetime(1)
            tellResults()
            tellSearch()
        }
    }

    // ---- the store's samples (the sample server's answers, trimmed) ----
    readonly property string subtitleReleaseId: "sha256:c0ffee0000000000000000000000000000000000000000000000000000000001"
    readonly property string setReleaseId: "sha256:c0ffee00000000000000000000000000000000000000000000000000000000a5"
    function disclosureWords() {
        return {
            contribution: "Help power the extension marketplace: eligible servers may share verified installed extensions and "
                + "bounded catalog/routing data through protected networking. Contribution is optional; off preserves "
                + "owner-requested searches and downloads. Background limits: 256 MiB memory, 0.1 CPU core, 512 MiB automatic "
                + "state, 32 KiB/s upload, 128 KiB/s download and 1 GiB combined monthly transfer. Unknown or metered "
                + "connections do not contribute automatically. Availability and safe code are not guaranteed by popularity.",
            issuer: "Optional public paid support is separate from network contribution. Elixir's paid-account service learns "
                + "which account requests a credential for which extension. Public peers receive an extension-specific "
                + "support subject, tenure weight and timing, not account credentials or identifiers. Requests are not proof "
                + "of a download, installation or execution. Search queries, installation reports and execution telemetry "
                + "are not required for issuance. Published signed support may remain with other peers until expiry even "
                + "after consent is withdrawn."
        }
    }
    // The store running, its choices saved, the safe connection on.
    function sampleStoreSettings() {
        var words = disclosureWords()
        return {
            settings: { revision: 7, preferences: { schema_version: 1, contribution: "auto", metering: "unmetered",
                                                     contribution_disclosure_version: 1, paid_support_consent: false,
                                                     issuer_disclosure_version: null } },
            contribution_disclosure_version: 1, contribution_disclosure: words.contribution,
            issuer_disclosure_version: 1, issuer_disclosure: words.issuer,
            runtime_status: "running",
            runtime: { phase: "running", participation: {
                phase: "running", preferences_revision: 7,
                desired_roles: { consumer: true, catalog: true, routing: false },
                applied_roles: { consumer: true, catalog: true, routing: false },
                blockers: [], host_sample_current: true, recovery_seconds: null, package_sharing_active: false,
                routing_qualified: false,
                catalog: { phase: "waiting", observed_seconds: 4, last_peer_page_seconds: 95, last_peer_scan_seconds: 640,
                           last_page_examined: 20 } } },
            participation_applied: true,
            startup: { configured: true, retry_owner_present: true, retry_after_seconds: null },
            provider_setup: { schema_version: 1, revision: 3, enabled: true, consent_current: true,
                              consent_version: "elixir-marketplace-warp-v1" }
        }
    }
    // A server whose store is set up and has never been chosen for.
    function sampleStoreSettingsFresh() {
        var words = disclosureWords()
        return {
            settings: { revision: 0, preferences: { schema_version: 1, contribution: "auto", metering: "unknown",
                                                     contribution_disclosure_version: null, paid_support_consent: false,
                                                     issuer_disclosure_version: null } },
            contribution_disclosure_version: 1, contribution_disclosure: words.contribution,
            issuer_disclosure_version: 1, issuer_disclosure: words.issuer,
            runtime_status: "not_connected", runtime: { phase: "not_connected", participation: null },
            participation_applied: false,
            startup: { configured: true, retry_owner_present: true, retry_after_seconds: 12 },
            provider_setup: { schema_version: 1, revision: 0, enabled: false, consent_current: false,
                              consent_version: "elixir-marketplace-warp-v1" }
        }
    }
    // A server not set up to run the store: no safe connection part at all.
    function sampleStoreSettingsNotSetUp() {
        var answer = sampleStoreSettingsFresh()
        answer.startup = { configured: false, retry_owner_present: false, retry_after_seconds: null }
        delete answer.provider_setup
        return answer
    }
    function sampleStoreSearch(queryId) {
        function card(slug, publisher, number, name, by, version, description, tags, supporters, score) {
            var padded = publisher
            while (padded.length < 52) padded += "a"
            return { extension_id: "elx:" + padded + "/" + slug,
                     release_id: "sha256:c0ffee" + "0000000000000000000000000000000000000000000000000000000000".slice(0, 57) + number,
                     name: name, publisher: by, version: version, description: description, media_tags: tags,
                     support: { verified_supporters: supporters, weighted_score: score, discovery_qualified: true,
                                capped: false, is_global_total: false, valid_until: 1795716000 },
                     ranking_partial: true, metadata_only: true }
        }
        return {
            schema_version: 1, query_id: text(queryId) !== "" ? text(queryId) : ids.queryId,
            query: { text: "", tags: [], limit: 20 }, phase: "ready", checked: 6, omitted: 0, pending: 0,
            searching_peers: false, local_page_complete: true, next_cursor: null, network_complete: false,
            ranking_partial: true, metadata_only: true, valid_for_seconds: 299,
            results: [
                card("subtitle-finder", "standinharbourlabs", "1", "Subtitle Finder", "Harbour Labs", "2.3.1",
                     "Finds subtitles for what you watch", ["movies", "tv", "anime"], 412, 980),
                card("anime-sources", "standinskylinecollective", "2", "Anime Sources", "Skyline Collective", "1.8.0",
                     "Extra sources for anime", ["anime"], 187, 402),
                card("trakt-sync", "standinnorthgatetools", "3", "Watch Sync", "Northgate Tools", "0.9.4",
                     "Keeps watched state in step across apps", ["movies", "tv"], 96, 233),
                card("sports-streams", "standinstadiumworks", "4", "Sports Streams", "Stadium Works", "3.0.2",
                     "Live sports listings", ["live"], 58, 120),
                card("comic-reader", "standinpaperboat", "5", "Comic Shelf", "Paper Boat", "1.1.0",
                     "Adds a comics shelf to the library", [], 23, 41),
                card("radio", "standinlongwave", "6", "Radio Tuner", "Longwave", "0.6.7",
                     "Internet radio stations as live channels", ["live"], 9, 12)
            ]
        }
    }
    // Where an add-on can go: a new copy only, its review ready to begin.
    function sampleStoreTargets(extensionId) {
        return { schema_version: 1, extension_id: text(extensionId) !== "" ? text(extensionId) : ids.subtitleFinder,
                 new_instance: { expected_revision: 0, controls: { kind: "absent" } }, instances: [], next_cursor: null,
                 installation_ready: false, review_available: true }
    }
    function subtitleReview() {
        return { release_id: subtitleReleaseId,
                 manifest_sha256: "sha256:f00d000000000000000000000000000000000000000000000000000000000001",
                 scope: { policy_version: 1, extension_id: ids.subtitleFinder, runtime_profile: "source-js-v1",
                          permissions: ["network.egress"], secret_keys: ["subtitle_service_key"],
                          runtime: { memory_bytes: 268435456, cpu_millicores: 250, pids: 64,
                                     temporary_mounts: [{ path: "/tmp", bytes: 67108864 }], state_bytes: 8388608 },
                          authority_contract: "sha256:ac1d000000000000000000000000000000000000000000000000000000000001" } }
    }
    // One install of Subtitle Finder at a phase, with `fields` laid over the view.
    function sampleInstallation(phase, fields) {
        var configured = "62e88ded-3577-5f79-becc-5b0e101502ea"
        var view = {
            schema_version: 1,
            review_id: "sha256:dad5000000000000000000000000000000000000000000000000000000000001",
            approval_revision: 0, operation_id: ids.operationId, release_id: subtitleReleaseId,
            initial_request: { schema_version: 1, query_id: ids.queryId, extension_id: ids.subtitleFinder,
                               release_id: subtitleReleaseId, target: { kind: "new", name: "Subtitle Finder" },
                               expected_revision: 0, mutation_id: "94a502b4-055b-543a-8a4f-44674897a068",
                               controls: { kind: "absent" } },
            phase: "awaiting_approval",
            preparation: { schema_version: 1, preparation_id: "9f5f2455-8a4d-5323-a1d3-63ae707d9739",
                           release_id: subtitleReleaseId, phase: "awaiting_approval", review: subtitleReview(),
                           installation_ready: false },
            review: subtitleReview(), configured_instance: null, revision: null,
            available_actions: ["cancel", "approve"], latest_action: null, activation_request_id: null,
            cancellation_request_id: null, installation_ready: false
        }
        function acknowledged(id, kind) { return { request_id: id, kind: kind, status: "acknowledged" } }
        var name = text(phase) !== "" ? text(phase) : "awaiting_approval"
        if (name === "preparing" || name === "recovery_required") {
            view.phase = name
            view.preparation.phase = name === "preparing" ? "waiting_for_resources" : "failed"
            view.preparation.review = null
            view.review = null
            view.review_id = null
            view.approval_revision = null
            view.available_actions = ["cancel"]
        } else if (name !== "awaiting_approval") {
            view.phase = name
            view.approval_revision = null
            view.preparation = null
            view.configured_instance = configured
            view.revision = 1
            if (name === "awaiting_setup") {
                view.available_actions = ["cancel", "setup"]
                view.latest_action = acknowledged("11f8e9d8-733b-58d4-9bbe-6ea7196508bd", "approve")
            } else if (name === "awaiting_commit") {
                view.available_actions = ["cancel", "activate"]
                view.latest_action = acknowledged("93ff4a64-d5cf-535a-87e5-dc6446fb0a51", "setup")
            } else if (name === "activated") {
                view.available_actions = []
                view.activation_request_id = "00c65e4c-19f8-5559-923f-3606e0029600"
                view.latest_action = acknowledged("00c65e4c-19f8-5559-923f-3606e0029600", "activate")
                view.revision = 4
            } else if (name === "cancelling" || name === "cancelled") {
                view.available_actions = []
                view.cancellation_request_id = "6b1f7c3e-2d4a-5e8b-9c0d-1e2f3a4b5c6d"
                view.latest_action = acknowledged("6b1f7c3e-2d4a-5e8b-9c0d-1e2f3a4b5c6d", "cancel")
            } else {
                view.available_actions = []
            }
        }
        for (var key in fields) {
            view[key] = copy(fields[key])
        }
        return view
    }
    // The Arr Stack installed from the store: three apps, no keys asked for.
    function sampleSetInstallation(phase) {
        var view = sampleInstallation(phase)
        var stack = [
            { member: "prowlarr", name: "Prowlarr",
              image: "lscr.io/linuxserver/prowlarr@sha256:" + "1111111111111111111111111111111111111111111111111111111111111111",
              folders: [], web_port: 9696 },
            { member: "radarr", name: "Radarr",
              image: "lscr.io/linuxserver/radarr@sha256:" + "2222222222222222222222222222222222222222222222222222222222222222",
              folders: ["{downloads}:/downloads", "{media}/movies:/movies"], web_port: 7878 },
            { member: "sonarr", name: "Sonarr",
              image: "lscr.io/linuxserver/sonarr@sha256:" + "3333333333333333333333333333333333333333333333333333333333333333",
              folders: ["{downloads}:/downloads", "{media}/tv:/tv"], web_port: 8989 }]
        var review = { release_id: setReleaseId,
                       manifest_sha256: "sha256:f00d0000000000000000000000000000000000000000000000000000000000a5",
                       scope: { policy_version: 1, extension_id: ids.arrStack, runtime_profile: "source-js-v1",
                                permissions: ["drivers.configure.downloader.nzb", "drivers.configure.downloader.torrent",
                                              "drivers.configure.indexer.registry", "drivers.configure.media.manager.movies",
                                              "drivers.configure.media.manager.tv", "network.egress",
                                              "runtime.manage_containers"],
                                secret_keys: [],
                                runtime: { memory_bytes: 268435456, cpu_millicores: 250, pids: 64,
                                           temporary_mounts: [{ path: "/tmp", bytes: 67108864 }] },
                                authority_contract: "sha256:ac1d0000000000000000000000000000000000000000000000000000000000a5" },
                       stack: stack }
        view.release_id = setReleaseId
        view.initial_request.extension_id = ids.arrStack
        view.initial_request.release_id = setReleaseId
        view.initial_request.target = { kind: "new", name: "Arr Stack" }
        if (view.review !== null) {
            view.review = review
        }
        if (view.preparation !== null) {
            view.preparation.release_id = setReleaseId
            view.preparation.review = view.preparation.review === null ? null : review
        }
        return view
    }
    // The developer's file a test pastes, and the server's check of it.
    function sampleImportPublication() {
        return { schema_version: 1, publisher: { publisher_id: "standinharbourlabsaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" },
                 release: { payload: { extension_id: ids.subtitleFinder, display_name: "Subtitle Finder",
                                       publisher_name: "Harbour Labs", version: "2.4.0-beta.1",
                                       description: "Finds subtitles for what you watch",
                                       media_tags: ["movies", "tv", "anime"], runtime_profile: "source-js-v1" } },
                 head: { sequence: 1 } }
    }
    function sampleImportPreview() {
        return { schema_version: 1,
                 reference_id: "sha256:bead000000000000000000000000000000000000000000000000000000000001",
                 extension_id: ids.subtitleFinder,
                 release_id: "sha256:c0ffee0000000000000000000000000000000000000000000000000000000064",
                 publisher_id: "standinharbourlabsaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
                 name: "Subtitle Finder", publisher: "Harbour Labs", version: "2.4.0-beta.1",
                 description: "Finds subtitles for what you watch", media_tags: ["movies", "tv", "anime"],
                 runtime_profile: "source-js-v1", stable: false, signatures_verified: true, security_tracked: true,
                 metadata_only: true, discovery_qualified: false, source_verified: false, install_available: false,
                 valid_for_seconds: 240,
                 warning: "Direct developer reference: paid adoption is unqualified. Signatures do not prove safe code. "
                        + "Public source, package, executable and permission checks remain required. Nothing has been "
                        + "installed or made searchable." }
    }
    readonly property var setStages: [["install_packages", 0], ["create_instances", 5], ["start_runtimes", 5],
                                      ["register_providers", 8], ["wait_transport", 5], ["bootstrap_managed_providers", 5],
                                      ["wait_runtime_health", 5], ["apply_wiring", 21]]
    // A set's plan (its actions trimmed).
    function samplePlan() {
        var stages = [], start = 0
        for (var i = 0; i < setStages.length; ++i) {
            stages.push({ stageId: setStages[i][0], barrier: true, actionStartIndex: start,
                          actionEndIndex: start + setStages[i][1] })
            start += setStages[i][1]
        }
        return { plan_id: "444a1320-4e5f-5aee-a133-6e27d3c99d4b", blueprint_id: ids.setupPart, params: null,
                 stages: stages, actions: [], conflicts: [], blocked_stage: null }
    }
    // A plan that needs a key first: one conflict (its actions trimmed).
    function samplePlanWithConflict() {
        return { plan_id: "e3088b15-c01f-52d0-ab74-5b29592f71ff",
                 blueprint_id: "elx:standinpublisheraaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/private-indexer-setup",
                 params: null, stages: [{ stageId: "wire_indexer", barrier: true, actionStartIndex: 0, actionEndIndex: 4 }],
                 actions: [],
                 conflicts: [{ code: "missing_required_secrets", extension_id: ids.prowlarr,
                               instance_id: "dc3eaad6-0ec7-57cb-9180-87b3498f4bbb", instance_name: "default",
                               missing: ["instance:dc3eaad6-0ec7-57cb-9180-87b3498f4bbb:indexer.standin-private.api_key"] }],
                 blocked_stage: { stageId: "plan_validation", code: "missing_required_secrets",
                                  detail: "instance:dc3eaad6-0ec7-57cb-9180-87b3498f4bbb:indexer.standin-private.api_key" } }
    }
    // A set's run at stage `stage` of 8 (the ones before it done); 9 or more: the run completed.
    function sampleSetRun(stage) {
        var done = stage > setStages.length
        var stages = []
        for (var i = 0; i < setStages.length; ++i) {
            var count = setStages[i][1]
            var status = done || i + 1 < stage ? (count === 0 ? "empty" : "completed") : i + 1 === stage ? "running" : "pending"
            stages.push({ stageId: setStages[i][0], status: status, stepCount: count,
                          completedStepCount: status === "completed" ? count : 0 })
        }
        var current = done ? setStages.length - 1 : stage - 1
        return { run: { run_id: "73705517-cd00-523e-b1ab-67da8e26b5a3", source: "blueprint",
                        status: done ? "completed" : "running", phase: done ? "completed" : setStages[current][0],
                        plan_json: null, error: null, created_at: "2026-11-30T12:00:00Z", started_at: "2026-11-30T12:00:05Z",
                        finished_at: done ? "2026-11-30T12:07:00Z" : null },
                 steps: [],
                 stageSummary: { currentStageId: setStages[current][0], currentStageStatus: done ? "completed" : "running",
                                 stages: stages } }
    }
    function sampleProtectionProfiles() {
        return { profiles: [
            { id: "cloudflare-warp", name: "Cloudflare WARP", kind: "cloudflare_warp", enabled: true, strict: true,
              scope: "managed_downloaders", provider: "cloudflare", gateway_runtime: "warp_gateway", status: "protected" },
            { id: "imported-wireguard-3502fc367d5d593bb063479d28684653", name: "My own VPN file", kind: "wireguard_config",
              enabled: true, strict: true, scope: "managed_downloaders", provider: "custom",
              gateway_runtime: "gluetun_wireguard", status: "unknown" }] }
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
        torrentio: "elx:standinpublisheraaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/torrentio-source",
        // the add-on store's samples: a listing, its release, a search and an install
        subtitleFinder: "elx:standinharbourlabsaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/subtitle-finder",
        subtitleRelease: "sha256:c0ffee0000000000000000000000000000000000000000000000000000000001",
        queryId: "947c76cb-6c68-5db8-bb12-c9b5b1e6f95a",
        operationId: "3d9a9c4b-bab1-5d2d-84d5-75e8a9c612cc"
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
    // The catalogue once an add-on from one of the server's lists is installed: the sample
    // catalogue with that add-on's installed row added (and gone from what is available). Only an
    // installed row says what kind an add-on is: a set's kind is "blueprint", as the sample's own
    // set has it, a plain add-on's "module".
    function sampleCatalogAfterListInstall(extensionId, name, asSet) {
        var catalog = sampleCatalog()
        var id = text(extensionId)
        catalog.available = catalog.available.filter(function(row) { return row.extension_id !== id })
        catalog.installed.push({ extension_id: id, name: text(name), version: "1.0.0", kind: asSet === true ? "blueprint" : "module",
                                 publisher_name: "Elixir Community", trust_level: "community", enabled: true,
                                 installed_at: "2026-11-30T10:00:00Z", manifest_json: { description: "", provides: [] } })
        return catalog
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
