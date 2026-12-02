import QtQuick
import ".."
import "../settings"
import "../Plain.js" as Plain

// The one install of an add-on at a time, for the whole window: what the install sheet shows,
// the line on the add-on store's page and on Add-ons, the store's rows, and every press of the
// sheet. Not visual. The frame owns the only one, so an install outlives the page it was started
// from and every page that shows it reads the same thing.
//
// The server keeps one install at a time, and the client keeps one view of it with ONE busy flag
// for every install request. While any install request is out the client sends nothing more and
// says nothing: a press made then would be lost. So a press made while the app's own check is
// out (or any other install request) waits here, busy on its own button, and goes out when the
// check ends, if it still makes sense. It is let go with words when that check ends without a
// view (the client then holds none to send it on), or after 20 seconds.
//
// Everything is read from the client as a copy, at the moment it is read, and lists are read by
// length and index. The end of a request of this store is learned from its own ticket, never from
// something an answer can destroy, and every ticket waited for has a limit. The view shown is the
// client's view of the install, else the last view the server sent, so one failed check never
// takes the steps away: the sheet says "Could not check. Trying again." over what it knew.
//
// Checks: one read of the install at a time, only while something is going on and somebody can
// see it: every second while the sheet is open, every five seconds while only the add-on store's
// page is in sight, never otherwise. None while a step waits for the person, unless the last
// check failed: then, with the sheet open, one every five seconds whatever the step, at most
// twelve in a row that fail; out of sight none.
//
// A typed key is never kept here: the sheet hands submitKeys() a function that reads its fields
// and empties them at the moment the press really goes out, and the values go straight to the
// client in that same turn.
Item {
    id: root
    visible: false

    // ---- handed in ----
    property var words: ownWords                // the frame's StoreText
    property bool sheetOpen: false              // the sheet sets it
    property bool storeInSight: false           // the frame binds it: the add-on store's page is in sight
    property var now: null                      // a function giving the time in milliseconds, for tests
    // How long a check, a press and an add-on got from a list are waited for. The client gives up
    // an install request after 15 seconds; a press waits for its own read after it as well.
    property int checkLimit: 20000
    property int pressLimit: 60000
    property int listInstallLimit: 300000
    property int owedLimit: 20000

    StoreText { id: ownWords }

    // ---- what the sheet, the lines and the store's rows show ----
    // "" | store (a row from other people) | direct (a developer's file) | list (one add-on of a
    // list) | listSet (a set from a list)
    property string kind: ""
    // idle, opening, readying, notReady, choosing, starting, working, waiting, failed, stopping,
    // setRun, installed, stopped, ended, lost, refused, unavailable
    property string state: "idle"
    property int step: 0                        // 1 to 4; 5 when all four are done
    property var marks: ["todo", "todo", "todo", "todo"]     // todo | done | busy | wait | fail
    property var doneLines: ["", "", "", ""]
    property var shownSteps: [1, 2, 3, 4]       // an add-on from a list has two steps: 1 and 4
    property var listing: emptyListing()
    property string name: ""
    property string publisher: ""
    property string extensionId: ""
    // Opened by "Set it up": a set from a list already got, only set up here. Its title, line and
    // end say "set up" instead of "install". Taken at each start; forgotten only once the name is.
    property bool setUpOnly: false
    property var view: null                     // this store's own copy of the install, or null
    property string operationId: ""
    property bool isSet: false
    property var review: ({ abilities: [], keys: [], details: [], version: "" })
    property var plan: null                     // a set from a list: { planId, apps, stepCount, stageCount, stageIds, needs }
    property var stage: null                    // a set's run: { at, of, stageId, stoppedLine }
    property var targets: ({ copies: [], nextCursor: null, onFirstPage: true })
    property var choice: ({ instanceId: "", name: "", consent: false })
    property string nameError: ""
    property bool autoUpdates: false            // the sheet's tick, sent with "Allow and continue"
    // The press out or owed: start, approve, setup, activate, cancel, retryStage, retryAction,
    // retryStart, tryAgain, install, applyPlan, confirmPlan, retrySetup
    property string pressKind: ""
    readonly property bool pressing: pressAsk.busy
    property bool owed: false                   // a press waits for the app's own check to end
    property string problem: ""                 // the red words of the step, "" when none
    property string failWords: ""               // the red words a failed step gives, before any press's own
    // Failed, but no step is known to have failed: the server offers "Turn on" again, could not
    // confirm it is still the same person, or a check did not come back. The install may still be
    // going on, so its line does not say it could not be installed.
    readonly property bool mayStillGo: state === "failed"
                                       && (failWords === "" || failWords === words.stillYou
                                           || failWords === words.installCouldNotCheck)
    property string problemLine: ""             // the plain line under them
    property string notice: ""                  // the one quiet line above the steps
    property bool checkFailing: false           // the last check failed; the view is the last good one
    property bool checksStopped: false          // checks failed a minute long; "Check again"
    property bool slow: false                   // the busy step has been busy a minute
    property string sentence: ""                // the busy step's sentence
    // A set from a list left to set itself up is not followed here any more: it holds no later
    // install back and shows no line; its card on Add-ons tells how it goes.
    readonly property bool unfinished: kind !== "" && ["opening", "readying", "choosing", "starting", "working", "waiting",
                                                       "failed", "stopping", "setRun"].indexOf(state) >= 0
                                       && !(kind === "listSet" && own === "lsByItself")
    property bool endUnseen: false
    readonly property bool lineShown: unfinished || endUnseen
    readonly property var line: words.lineOf({ unfinished: root.unfinished, endUnseen: root.endUnseen,
                                               state: root.state, name: root.name,
                                               setUpOnly: root.setUpOnly, setFailed: root.setFailed,
                                               mayStillGo: root.mayStillGo })
    readonly property string lineWords: line.text
    readonly property string lineTone: line.tone
    property int revision: 0
    readonly property bool ownerGuess: ownerNow()
    property string refusedKind: ""             // owner | setUp, while refused
    // The footer's buttons, by what they do: close, install, cancel, allow, continue, turnOn,
    // activate, tryAgain, retryAction, retryStart, retryStage, checkAgain, openIt, openItsPage,
    // applyPlan, confirmPlan, retrySetup, done; "" for none. act(kind) does each but "continue".
    property var offers: ({ secondary: "", primary: "" })
    property string blockTitle: ""              // the block under the steps: an end, a set, a refusal
    property string blockLine: ""
    property bool setByItself: false            // a set's run is no longer followed here
    property bool setFailed: false              // a set's run stopped
    property int keysTyped: 0                   // how many keys the last set-up sent; never what
    property bool keysRefused: false            // the set-up just sent refused a key as too long, sending nothing
    readonly property int fieldHolds: 32767     // the most a text field keeps; a key that long was cut

    signal refused(string kind)                 // owner | setUp, once per refusal
    signal ended(string how)                    // installed | stopped | ended
    signal openAddonAsked(string extensionId)
    signal forgetTyped()                        // empty every key field and close the sheet
    // The install or its review shown changed: the tick went off here, and the sheet empties
    // every key field. The tick and the keys were given for what the person was shown.
    signal reviewReplaced()

    // ---- the store's own facts ----
    property string own: "idle"                 // what the store knows when the view does not decide
    property double checkTicket: 0
    property string checkKind: ""
    property bool checkFailed: false
    property int failedChecks: 0
    property bool readWanted: false             // a check is wanted once the client's read is over
    property bool recoverAsked: false           // one current read after the client emptied its view
    property bool endWanted: false
    property bool endRead: false
    property int lastStep: 0
    property var lastMarks: ["todo", "todo", "todo", "todo"]
    property var held: null                     // the step as shown when a press went out
    property bool holdUntilCheck: false         // a press failed: keep the step until a check answers
    property var owedSend: null
    property string shownReview: ""             // the install and the review shown: "operation|review"
    property string owedReview: ""              // the same, when a press was owed
    property var sentSend: null
    property string pressPart: ""               // targets | start, for the press "start"
    property int readyTries: 0
    property string chain: ""                   // tryAgain while a failed download is tried again
    property int chainChecks: 0
    property bool chainStopped: false
    property string eventProblem: ""
    property string eventLine: ""
    property string eventAt: ""
    property string moveKey: ""                 // a press refused as moved on: the step it was on
    property bool otherInstall: false
    property bool oneAtATimeAsked: false
    property bool startFailed: false
    property string startReason: ""
    property bool notTakingNow: false
    property bool busyAsked: false              // a start was refused as busy: the install found is another's
    property bool targetsAfter: false           // the targets read asked for a page after the first
    property string setFollow: ""               // status | runs | detail | done | stopped | failed
    property double activatedAt: 0
    property string setupId: ""
    property string runId: ""
    property int setTries: 0
    property int setReads: 0
    property int listReads: 0
    property var listItem: null
    property string who: ""
    property bool refusalTold: false
    property string rowKey: ""
    property string slowKey: ""
    property string lastState: "idle"

    readonly property var decisions: ["approve", "setup", "activate", "cancel", "retryStage", "retryAction"]
    readonly property var storeKinds: ["start", "approve", "setup", "activate", "cancel", "retryStage", "retryAction", "retryStart"]

    // ---- small helpers ----
    function emptyListing() {
        return { extensionId: "", releaseId: "", name: "", publisher: "", version: "", downloadUrl: "", packagePath: "",
                 previewId: "" }
    }
    function said(value) {
        return value === undefined || value === null || typeof value === "object" ? "" : String(value)
    }
    function listOf(value) {
        return value !== null && value !== undefined && typeof value === "object" && typeof value.length === "number" ? value : []
    }
    function holds(list, wanted) {
        var given = listOf(list)
        for (var i = 0; i < given.length; ++i) {
            if (said(given[i]) === wanted) {
                return true
            }
        }
        return false
    }
    // A plain copy of what the client hands out: never a window onto its next answer.
    function copied(value) {
        if (value === undefined || value === null) {
            return null
        }
        return JSON.parse(JSON.stringify(value))
    }
    function isMap(value) {
        return value !== null && value !== undefined && typeof value === "object" && typeof value.length !== "number"
    }
    function clock() {
        return typeof now === "function" ? Number(now()) : Date.now()
    }
    function signedIn() {
        return !!apiClient && said(apiClient.authToken) !== ""
    }
    function personNow() {
        return said(apiClient.activeProfileId) + "|" + said(apiClient.homeRole)
    }
    // The client's own test of the server's owner, copied.
    function ownerNow() {
        if (!apiClient) {
            return false
        }
        var rights = apiClient.capabilities
        return said(apiClient.homeRole) === "owner" && said(apiClient.activeProfileType) === "account"
            && holds(rights, "settings_manage") && holds(rights, "extensions_manage") && holds(rights, "server_admin")
    }
    function loading() {
        return apiClient.marketplaceInstallationLoading === true
    }
    function clientNotice() {
        return said(apiClient.marketplaceInstallationNotice).trim()
    }
    function storeKind() {
        return kind === "store" || kind === "direct"
    }
    function todo4() {
        return ["todo", "todo", "todo", "todo"]
    }
    function marksAt(at, mark) {
        var out = []
        for (var i = 1; i <= 4; ++i) {
            out.push(i < at ? "done" : i === at ? mark : "todo")
        }
        return out
    }
    // The words' length in bytes of UTF-8, as the client and the server count it.
    function bytes(text) {
        try {
            return encodeURIComponent(said(text)).replace(/%[0-9A-F]{2}/g, "x").length
        } catch (unencodable) {
            return Number.MAX_VALUE
        }
    }
    // A name the server takes: something, at most 128 bytes, no control character.
    function nameProblem(text) {
        var given = said(text)
        if (given.trim() === "") {
            return words.nameEmpty
        }
        if (bytes(given) > 128) {
            return words.nameLong
        }
        return /[\u0000-\u001f\u007f-\u009f]/.test(given) ? words.nameOdd : ""
    }
    // The fresh search still lists the add-on pressed, at its release.
    function stillListed() {
        var cards = listOf(apiClient.marketplaceSearchResults)
        for (var i = 0; i < cards.length; ++i) {
            var card = cards[i]
            if (card && said(card.extension_id) === listing.extensionId
                    && (listing.releaseId === "" || said(card.release_id) === listing.releaseId)) {
                return true
            }
        }
        return false
    }
    // The fresh search's card of this add-on at this release, copied; null when it holds none.
    function searchCardOf(id, releaseId) {
        if (said(id) === "" || said(releaseId) === "") {
            return null
        }
        var cards = listOf(apiClient.marketplaceSearchResults)
        for (var i = 0; i < cards.length; ++i) {
            var card = cards[i]
            if (card && said(card.extension_id) === said(id) && said(card.release_id) === said(releaseId)) {
                return copied(card)
            }
        }
        return null
    }
    // The card of the install shown, for an install the sheet did not start.
    function viewCard() {
        if (view === null || !isMap(view.initial_request)) {
            return null
        }
        return searchCardOf(view.initial_request.extension_id, view.initial_request.release_id)
    }
    function catalogueRow(id) {
        var rows = listOf(apiClient.extensionsInstalled)
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i] && said(rows[i].extension_id) === id) {
                return copied(rows[i])
            }
        }
        return null
    }
    function statusItem(id) {
        var items = listOf(apiClient.extensionsStatusItems)
        for (var i = 0; i < items.length; ++i) {
            if (items[i] && said(items[i].extensionId) === id) {
                return copied(items[i])
            }
        }
        return null
    }
    // The client holds a start of its own that no read has confirmed: it keeps the start, and
    // holds no install. It then turns every new start away until that start is sent again.
    function startUnconfirmed() {
        if (apiClient.marketplaceInstallationHasOriginalStart !== true) {
            return false
        }
        var held1 = copied(apiClient.marketplaceInstallation)
        return held1 === null || said(held1.operation_id) === ""
    }
    function actionsOf(given) {
        return isMap(given) ? listOf(given.available_actions) : []
    }
    function offered(given, action) {
        return holds(actionsOf(given), action)
    }
    function actionOf(kindOfPress) {
        return kindOfPress === "retryStage" ? "retry_stage" : kindOfPress
    }

    // ---- what is shown ----

    // The state, the step and its marks, from the store's own facts and its copy of the view.
    function compute() {
        if (own === "refused") {
            return { state: "refused", step: 0, marks: todo4() }
        }
        if (kind === "" || own === "idle") {
            return { state: "idle", step: 0, marks: todo4() }
        }
        if (held !== null && (holdUntilCheck || (pressing && decisions.indexOf(pressKind) >= 0 && pressKind !== "cancel"))) {
            return { state: held.state, step: held.step, marks: held.marks.slice() }
        }
        if (kind === "list") {
            return computeList()
        }
        if (kind === "listSet") {
            return computeListSet()
        }
        switch (own) {
        case "opening": case "readying": case "starting":
            return { state: own, step: 1, marks: marksAt(1, "busy") }
        case "notReady": case "unavailable":
            return { state: own, step: 1, marks: marksAt(1, "fail") }
        case "choosing":
            return { state: "choosing", step: 1, marks: todo4() }
        case "failed":
            return { state: "failed", step: 1, marks: marksAt(1, "fail") }
        case "lost":
            // Nothing waits for the person and nothing runs any more: no step stays marked so.
            return { state: "lost", step: lastStep > 0 ? lastStep : 1, marks: lastMarks.map(function(mark) {
                return mark === "wait" || mark === "busy" ? "todo" : mark
            }) }
        }
        if (view === null) {
            return { state: "working", step: 1, marks: marksAt(1, "busy") }
        }
        return fromView(view)
    }
    function fromView(v) {
        var phase = said(v.phase)
        var preparation = isMap(v.preparation) ? v.preparation : null
        var latest = isMap(v.latest_action) ? v.latest_action : null
        var latestKind = latest !== null ? said(latest.kind) : ""
        var latestStatus = latest !== null ? said(latest.status) : ""
        var shown = lastStep > 0 ? lastStep : 1
        if (phase === "activated") {
            if (isSetView(v) && storeKind() && ["", "status", "runs", "detail", "failed"].indexOf(setFollow) >= 0) {
                return { state: "setRun", step: 5, marks: ["done", "done", "done", "done"] }
            }
            return { state: "installed", step: 5, marks: ["done", "done", "done", "done"] }
        }
        if (phase === "cancelled") {
            var again = lastMarks.slice()
            again[shown - 1] = "todo"
            return { state: "stopped", step: shown, marks: again }
        }
        if (phase === "stopped") {
            return { state: "ended", step: shown, marks: lastMarks.slice() }
        }
        if (phase === "cancelling" || (pressKind === "cancel" && pressing)) {
            return { state: "stopping", step: shown, marks: lastMarks.slice() }
        }
        if (phase === "recovery_required") {
            var failedAt = failedStep(v)
            return { state: "failed", step: failedAt, marks: marksAt(failedAt, "fail") }
        }
        if (preparation !== null && preparation.authorization_lost === true) {
            return { state: "failed", step: 1, marks: marksAt(1, "fail") }
        }
        if (offered(v, "approve")) {
            return { state: "waiting", step: 2, marks: marksAt(2, "wait") }
        }
        if (latestKind === "approve" && (latestStatus === "queued" || latestStatus === "running"
                || (latestStatus === "acknowledged" && ["preparing", "awaiting_approval", "staging"].indexOf(phase) >= 0))) {
            return { state: "working", step: 3, marks: marksAt(3, "busy") }
        }
        if (phase === "staging") {
            return { state: "working", step: 3, marks: marksAt(3, "busy") }
        }
        if (offered(v, "setup")) {
            return { state: "waiting", step: 3, marks: marksAt(3, "wait") }
        }
        if (phase === "awaiting_setup" || phase === "installing") {
            return { state: "working", step: 3, marks: marksAt(3, "busy") }
        }
        if (offered(v, "activate")) {
            return { state: "waiting", step: 4, marks: marksAt(4, "wait") }
        }
        if (phase === "awaiting_commit" || phase === "activating") {
            return { state: "working", step: 4, marks: marksAt(4, "busy") }
        }
        return { state: "working", step: 1, marks: marksAt(1, "busy") }
    }
    // The step a failure is on: the one shown last, else what the view tells.
    function failedStep(v) {
        if (offered(v, "activate")) {
            return 4
        }
        if (lastStep > 0 && lastStep <= 4) {
            return lastStep
        }
        var preparation = isMap(v.preparation) ? v.preparation : null
        var prepared = preparation !== null ? said(preparation.phase) : ""
        if (prepared === "failed" || prepared === "cleanup_failed") {
            return 1
        }
        if (said(v.activation_request_id) !== "") {
            return 4
        }
        var latest = isMap(v.latest_action) ? said(v.latest_action.kind) : ""
        return said(v.configured_instance) !== "" || latest === "setup" ? 3 : 2
    }
    function isSetView(v) {
        return isMap(v) && isMap(v.review) && listOf(v.review.stack).length > 0
    }
    function failedDownload(v) {
        var preparation = isMap(v.preparation) ? v.preparation : null
        return said(v.phase) === "recovery_required" && preparation !== null && said(preparation.phase) === "failed"
            && said(v.configured_instance) === "" && said(v.activation_request_id) === "" && offered(v, "cancel")
    }

    function computeList() {
        switch (own) {
        case "listGet":
            return { state: "working", step: 1, marks: ["busy", "todo", "todo", "todo"] }
        case "listStatus":
            return { state: "working", step: 4, marks: ["done", "todo", "todo", "busy"] }
        case "listInstalled":
            return { state: "installed", step: 5, marks: ["done", "todo", "todo", "done"] }
        default:
            return { state: "failed", step: 1, marks: ["fail", "todo", "todo", "todo"] }
        }
    }
    function computeListSet() {
        switch (own) {
        case "lsGet":
            return { state: "working", step: 1, marks: marksAt(1, "busy") }
        case "lsPlan": case "lsConfirm":
            return { state: "working", step: 2, marks: marksAt(2, "busy") }
        case "lsReview":
            return { state: "waiting", step: 2, marks: marksAt(2, "wait") }
        case "lsRun":
            return { state: "working", step: 3, marks: marksAt(3, "busy") }
        case "lsRunFailed":
            return { state: "failed", step: 3, marks: marksAt(3, "fail") }
        case "lsPlanFailed":
            return { state: "failed", step: 2, marks: marksAt(2, "fail") }
        case "lsByItself":
            // Its run is step 3 and has not ended: never told as set up or on.
            return { state: "setRun", step: 3, marks: ["done", "done", "busy", "todo"] }
        case "lsDone":
            return { state: "installed", step: 5, marks: ["done", "done", "done", "done"] }
        default:
            return { state: "failed", step: 1, marks: marksAt(1, "fail") }
        }
    }

    // What a failed step says, and its buttons.
    function failInfo(out) {
        var none = { problem: "", line: "", offers: { secondary: "close", primary: "" } }
        if (kind === "list") {
            return own === "noSource" ? { problem: words.noSource, line: words.noSourceLine, offers: none.offers }
                : { problem: words.failWordsOf(1), line: "", offers: { secondary: "close", primary: "tryAgain" } }
        }
        if (kind === "listSet") {
            if (own === "lsRunFailed") {
                return { problem: words.setFailed, line: stage !== null ? stage.stoppedLine : words.setStopped(""),
                         offers: { secondary: "openItsPage", primary: "applyPlan" } }
            }
            if (own === "noSource") {
                return { problem: words.noSource, line: words.noSourceLine, offers: none.offers }
            }
            return { problem: words.failWordsOf(out.step), line: "",
                     offers: { secondary: "close", primary: own === "lsPlanFailed" ? "applyPlan" : "tryAgain" } }
        }
        if (own === "failed") {
            // While the client holds a start it sent that was never confirmed, it turns every new
            // start away: "Try again" sends that same start again.
            if (notTakingNow) {
                return { problem: words.notTaking, line: words.notTakingLine,
                         offers: { secondary: "close", primary: startUnconfirmed() ? "retryStart" : "tryAgain" } }
            }
            if (startFailed) {
                return { problem: words.startFailed, line: startReason,
                         offers: { secondary: "close", primary: startUnconfirmed() ? "retryStart" : "" } }
            }
            return { problem: words.installCouldNotCheck, line: startReason, offers: { secondary: "close", primary: "checkAgain" } }
        }
        var v = view
        if (v === null) {
            return none
        }
        var cancel = offered(v, "cancel") ? "cancel" : ""
        var preparation = isMap(v.preparation) ? v.preparation : null
        if (said(v.phase) !== "recovery_required" && preparation !== null && preparation.authorization_lost === true) {
            return { problem: words.stillYou, line: words.stillYouLine, offers: { secondary: cancel, primary: "checkAgain" } }
        }
        if (failedDownload(v)) {
            var listed = storeKind() && kind === "store" && stillListed()
            return { problem: words.failWordsOf(1),
                     line: listed ? words.downloadFailedLine : words.downloadFailedLine + " " + words.listChangedLine,
                     offers: { secondary: "cancel", primary: listed ? "tryAgain" : "" } }
        }
        if (offered(v, "retry_stage")) {
            return { problem: words.failWordsOf(out.step), line: words.serverWentWrong,
                     offers: { secondary: cancel, primary: "retryStage" } }
        }
        if (offered(v, "activate")) {
            return { problem: "", line: words.mayStillWork, offers: { secondary: cancel, primary: "activate" } }
        }
        if (cancel !== "") {
            return { problem: words.failWordsOf(out.step), line: words.stopThenRetry, offers: { secondary: "", primary: "cancel" } }
        }
        return { problem: words.failWordsOf(out.step), line: words.serverWentWrong,
                 offers: { secondary: "close", primary: "checkAgain" } }
    }
    // The buttons of every other state.
    function offersOf(out) {
        var v = view
        var cancel = v !== null && offered(v, "cancel") ? "cancel" : ""
        switch (out.state) {
        case "opening": case "readying": case "starting":
            return { secondary: "close", primary: "" }
        case "choosing":
            return { secondary: "close", primary: "install" }
        case "working":
            return { secondary: kind === "list" || kind === "listSet" ? "" : cancel, primary: "" }
        case "waiting":
            if (kind === "listSet") {
                // Its plan is shown: "Close" lets it go, as closing the sheet does.
                return plan !== null && plan.needs.length > 0 ? { secondary: "openItsPage", primary: "applyPlan" }
                                                              : { secondary: "close", primary: "confirmPlan" }
            }
            return { secondary: cancel, primary: out.step === 2 ? "allow" : out.step === 3 ? "continue" : "turnOn" }
        case "stopping":
            return { secondary: "cancel", primary: "" }
        case "setRun":
            if (kind === "listSet") {
                return { secondary: "openItsPage", primary: "done" }
            }
            return setFailed ? { secondary: "openIt", primary: "retrySetup" } : { secondary: "openIt", primary: "done" }
        case "installed":
            return { secondary: "openIt", primary: "done" }
        case "stopped": case "ended":
            // "Close" is the main button unless the same listing can be tried again.
            return kind === "store" && stillListed() ? { secondary: "close", primary: "tryAgain" }
                                                     : { secondary: "", primary: "close" }
        case "notReady":
            return { secondary: "close", primary: "checkAgain" }
        case "lost": case "unavailable": case "refused":
            return { secondary: "", primary: "close" }
        }
        return { secondary: "", primary: "" }
    }
    // A step that waits again because the server turned the person's answer down.
    function turnedDownOf(out) {
        if (out.state !== "waiting" || view === null || !isMap(view.latest_action)) {
            return ""
        }
        var latest = view.latest_action
        var wanted = out.step === 2 ? "approve" : out.step === 3 ? "setup" : out.step === 4 ? "activate" : ""
        return said(latest.kind) === wanted && said(latest.status) === "rejected" ? words.turnedDown(out.step) : ""
    }
    function sentenceOf(out) {
        if (out.state === "opening" || out.state === "readying" || out.state === "starting") {
            return words.openingWords
        }
        if (kind === "list" || kind === "listSet") {
            if (own === "listGet" || own === "lsGet") {
                return words.gettingItWords
            }
            if (own === "lsRun") {
                return stage !== null ? words.stageLine(stage.at, stage.of, stage.stageId) : words.stageLine(0, 0, "")
            }
            return ""
        }
        if (out.state === "stopping") {
            return words.stoppingWords
        }
        return out.state === "working" && view !== null ? words.phaseWords(view) : out.state === "working" ? words.openingWords : ""
    }
    function blockOf(out) {
        switch (out.state) {
        case "installed":
            if (setByItself) {
                return { title: words.installedTitle(name), line: words.setByItself(name) }
            }
            if (kind === "list") {
                return { title: words.installedTitle(name), line: listInstalledLine() }
            }
            if (setUpOnly) {
                return { title: words.setUpTitle(name), line: words.installedLine }
            }
            return { title: words.installedTitle(name), line: words.installedLine }
        case "setRun":
            if (kind === "listSet") {
                return { title: words.setSettingUp(name), line: words.setByItself(name) }
            }
            if (setFailed) {
                return { title: words.setFailed, line: stage !== null ? stage.stoppedLine : words.setStopped("") }
            }
            return { title: words.setSettingUp(name),
                     line: stage !== null ? words.stageLine(stage.at, stage.of, stage.stageId) : words.stageLine(0, 0, "") }
        case "stopped": case "ended":
            return { title: words.stoppedWords, line: words.stoppedLine }
        case "lost":
            return { title: words.lostWords, line: words.lostLine }
        case "notReady":
            return { title: words.notReady, line: words.notReadyLine }
        case "unavailable":
            return { title: words.listChanged, line: words.listChangedLine }
        case "refused":
            var panel = words.refusedWords(refusedKind)
            return { title: panel.text, line: panel.line }
        }
        return { title: "", line: "" }
    }
    // An add-on from a list, once got: its card's sentence when it still needs something, or the
    // words for that when its card gives none.
    function listInstalledLine() {
        if (listItem !== null) {
            var group = words.addons.statusOf(listItem, ({})).group
            if (group === "needs" || group === "notSet") {
                var sentence = words.addons.sentenceOf(listItem)
                return sentence !== "" ? sentence : words.needsSetUpLine
            }
        }
        return words.installedLine
    }
    function reviewOf(v) {
        var version = listing.version
        if (version === "") {
            var card = viewCard()
            version = card !== null ? said(card.version) : ""
        }
        var out = { abilities: [], keys: [], details: [], version: version }
        if (v === null) {
            return out
        }
        out.details = words.detailsOf(v, { version: version, previewId: listing.previewId })
        var scope = isMap(v.review) && isMap(v.review.scope) ? v.review.scope : null
        if (scope === null) {
            return out
        }
        var permissions = listOf(scope.permissions)
        for (var i = 0; i < permissions.length; ++i) {
            var permission = said(permissions[i])
            var plain = words.permissionWords(permission)
            out.abilities.push({ name: permission, words: plain.words, icon: plain.icon })
        }
        var keys = listOf(scope.secret_keys)
        for (var k = 0; k < keys.length; ++k) {
            out.keys.push({ key: said(keys[k]), label: words.keyLabel(said(keys[k])) })
        }
        return out
    }
    // The title's name: what was pressed, else what the install says, else the catalogue's. An
    // add-on from one of the server's lists takes the catalogue's name first, once the server has
    // got it: the list carries no names, so what was pressed is only a name made from its id.
    function nameNow() {
        if (kind === "list" || kind === "listSet") {
            var got = catalogueRow(extensionId)
            if (got !== null && said(got.name) !== "") {
                return said(got.name)
            }
        }
        if (listing.name !== "") {
            return listing.name
        }
        var first = view !== null && isMap(view.initial_request) ? view.initial_request : null
        if (first !== null && isMap(first.target) && said(first.target.name) !== "") {
            return said(first.target.name)
        }
        var row = catalogueRow(extensionId)
        if (row !== null && said(row.name) !== "") {
            return said(row.name)
        }
        var id = extensionId
        return id.slice(id.lastIndexOf("/") + 1)
    }
    function publisherNow() {
        if (listing.publisher !== "") {
            return listing.publisher
        }
        var row = catalogueRow(extensionId)
        if (row !== null && said(row.publisher_name) !== "") {
            return said(row.publisher_name)
        }
        var card = viewCard()
        return card !== null ? said(card.publisher) : ""
    }

    // Works out everything shown from the store's copy and its own facts. Nothing else sets the
    // state, the step and the marks.
    function derive() {
        var before = state
        var out = compute()
        if (out.state === "working" || out.state === "waiting") {
            lastStep = out.step
            lastMarks = out.marks.slice()
        }
        if (view !== null && extensionId === "" && isMap(view.initial_request)) {
            extensionId = said(view.initial_request.extension_id)
        }
        name = nameNow()
        publisher = publisherNow()
        isSet = kind === "listSet" || isSetView(view)
        review = reviewOf(view)
        shownSteps = kind === "list" ? [1, 4] : [1, 2, 3, 4]
        var lines = []
        for (var i = 1; i <= 4; ++i) {
            lines.push(out.marks[i - 1] === "done"
                       ? words.doneLineOf(i, { kind: kind, abilities: review.abilities, keysAsked: review.keys.length,
                                               keysTyped: keysTyped })
                       : "")
        }
        // The red words: what a press or a check said, while its step is still shown; else what
        // a failed step or a turned-down answer says.
        var key = out.state + ":" + out.step
        if (eventProblem !== "" && key !== eventAt) {
            eventProblem = ""
            eventLine = ""
        }
        var fail = out.state === "failed" ? failInfo(out) : null
        var down = turnedDownOf(out)
        var offersNow = fail !== null ? fail.offers : offersOf(out)
        if (chainStopped && (out.state === "stopping" || out.state === "failed")) {
            offersNow = { secondary: "", primary: "checkAgain" }
        }
        if (eventProblem !== "" && eventAt === key && fail === null && out.state === "waiting" && pressKindFailed !== ""
                && pressKindFailed !== "setup") {
            offersNow = { secondary: offersNow.secondary, primary: "retryAction" }
        }
        var block = blockOf(out)

        failWords = fail !== null ? fail.problem : ""
        state = out.state
        step = out.step
        marks = out.marks
        doneLines = lines
        problem = eventProblem !== "" ? eventProblem : fail !== null ? fail.problem : down
        problemLine = eventProblem !== "" ? eventLine : fail !== null ? fail.line : ""
        offers = offersNow
        blockTitle = block.title
        blockLine = block.line
        sentence = sentenceOf(out)
        // "Trying again" only while a check will really go again: with the sheet open. Out of
        // sight none goes, so the notice says only that the check failed.
        notice = checksStopped ? words.installCouldNotCheck
            : checkFailing ? (sheetOpen ? words.trying : words.installCouldNotCheck)
            : (otherInstall || oneAtATimeAsked) && unfinished ? words.oneAtATime
            : ""
        if (slowKey !== key) {
            slowKey = key
            slow = false
            installSlowTimer.restart()
        }
        var rowNow = kind + "|" + extensionId + "|" + rowStateOf(extensionId)
        if (rowNow !== rowKey) {
            rowKey = rowNow
            revision += 1
        }
        endsSeen(before)
        lastState = state
        // A wait that is over leaves no timer running.
        if (own !== "readying") {
            installReadyTimer.stop()
        }
        if (own !== "lsRun" && ["status", "runs", "detail"].indexOf(setFollow) < 0) {
            installSetTimer.stop()
        }
        schedule(false)
    }
    property string pressKindFailed: ""
    // An end reached: said once; unseen when the sheet was closed; read once more when installed.
    function endsSeen(before) {
        var ends = ["installed", "stopped", "ended"]
        if (ends.indexOf(state) < 0 || ends.indexOf(before) >= 0 || chain !== "") {
            return
        }
        var wasGoing = ["opening", "readying", "choosing", "starting", "working", "waiting", "failed", "stopping",
                        "setRun"].indexOf(before) >= 0
        if (!wasGoing) {
            return
        }
        oneAtATimeAsked = false
        otherInstall = false
        if (!sheetOpen) {
            endUnseen = true
        }
        if (state === "installed" && kind !== "list" && !endRead) {
            endRead = true
            endWanted = true
            Qt.callLater(root.readAfterEnd)
        }
        ended(state)
    }
    // Once installed: the status and the catalogue, so its card and its page know the add-on.
    function readAfterEnd() {
        if (!endWanted || !signedIn() || kind === "") {
            return
        }
        if (checkTicket !== 0) {
            return
        }
        endWanted = false
        var opened = apiClient.beginRequestTicket()
        checkTicket = opened
        checkKind = "end"
        apiClient.fetchExtensionStatusSummary()
        apiClient.fetchExtensionsCatalog()
        apiClient.endRequestTicket(opened)
    }
    function say(words1, line1) {
        eventProblem = said(words1)
        eventLine = said(line1)
        eventAt = state + ":" + step
        derive()
    }

    // ---- the rows of the add-on store's page ----

    // installing | waiting | installed | "" (the row decides from the catalogue)
    function rowStateOf(id) {
        if (kind === "" || said(id) === "" || said(id) !== extensionId) {
            return ""
        }
        if (state === "installed") {
            return "installed"
        }
        if (!unfinished) {
            return ""
        }
        // A set's run that stopped waits for the person, as a failed step does.
        return state === "waiting" || state === "failed" || state === "choosing" || (state === "setRun" && setFailed)
            ? "waiting" : "installing"
    }

    // ---- checks ----

    // When the next check is due, in milliseconds; 0 when none is.
    function dueIn() {
        if (!signedIn() || own === "refused" || kind === "" || checkTicket !== 0 || pressing || owed || checksStopped
                || chainStopped) {
            return 0
        }
        if (kind === "list") {
            return own === "listStatus" && sheetOpen ? 2000 : 0
        }
        if (kind === "listSet") {
            return 0
        }
        if (chain === "tryAgain") {
            return sheetOpen && !chainStopped ? 1000 : 0
        }
        // After a check that failed the view shown is only the last good one, so while the sheet
        // is open the next check goes five seconds later whatever the step, also one that waits
        // for the person, until one works or they stop. Out of sight none goes.
        if (checkFailed && own === "view" && ["working", "stopping", "waiting", "failed"].indexOf(state) >= 0) {
            return sheetOpen ? 5000 : 0
        }
        if (state !== "working" && state !== "stopping") {
            return 0
        }
        return sheetOpen ? 1000 : storeInSight ? 5000 : 0
    }
    // `afresh` at the end of a read or a press: the wait starts again from then.
    function schedule(afresh) {
        var interval = dueIn()
        if (interval === 0) {
            installCheckTimer.stop()
            return
        }
        if (afresh || !installCheckTimer.running || installCheckTimer.interval !== interval) {
            installCheckTimer.interval = interval
            installCheckTimer.restart()
        }
    }
    function tick() {
        if (dueIn() === 0) {
            return
        }
        if (kind === "list") {
            listRead()
        } else {
            check()
        }
    }
    // One read of the install: by its id when known, else the person's current one.
    function check() {
        if (!signedIn() || own === "refused" || kind === "" || checkTicket !== 0) {
            return false
        }
        if (loading()) {
            readWanted = true
            return false
        }
        readWanted = false
        return read(operationId !== "" ? "poll" : "current")
    }
    function read(what) {
        var opened = apiClient.beginRequestTicket()
        checkTicket = opened
        checkKind = what
        if (what === "poll") {
            apiClient.pollMarketplaceInstallation()
        } else {
            apiClient.fetchCurrentMarketplaceInstallation()
        }
        apiClient.endRequestTicket(opened)
        installCheckTimer.stop()
        return true
    }
    // One read of the person's current install, after the client emptied its view by itself, or
    // after the server no longer knew the install's id.
    function recover(what) {
        if (!signedIn() || own === "refused" || kind === "" || checkTicket !== 0 || pressing) {
            return false
        }
        if (loading()) {
            readWanted = true
            return false
        }
        return read(what)
    }
    function checkEnded(ok, result) {
        var what = checkKind
        checkTicket = 0
        checkKind = ""
        if (result && result.cancelled === true) {
            return
        }
        var message = Plain.firstMessage(result)
        var refusal = ok ? "" : Plain.storeRefusal(message)
        if (refusal !== "" && what !== "end") {
            refuse(refusal === "owner" ? "owner" : "setUp")
            return
        }
        if (what === "end") {
            take()
            return afterRead()
        }
        if (what === "set") {
            return followEnded(ok)
        }
        if (what === "ls") {
            return listSetRunEnded(ok)
        }
        if (what === "listStatus") {
            return listReadEnded(ok)
        }
        var noticeNow = clientNotice()
        var unreadable = ok && noticeNow !== "" && words.installNotice(noticeNow).kind === "unreadable"
        if (what === "look") {
            if (ok && !unreadable) {
                adopt(copied(apiClient.marketplaceInstallation), false)
            } else if (result && result.notSent !== true) {
                // The look failed: the last view the server sent is shown, as a check that failed.
                adopt(copied(apiClient.marketplaceInstallationLastGood), true)
            }
            return afterRead()
        }
        if (own === "starting" && ["poll", "current", "probe", "recover", "busy"].indexOf(what) >= 0 && !pressing && !owed) {
            return startingEnded(ok && !unreadable && !(result && result.notSent === true), message)
        }
        if (result && result.notSent === true) {
            // The client no longer holds the install's id: ask for the person's current one.
            if (noticeNow === "" && what === "poll") {
                Qt.callLater(function() { root.recover("recover") })
            }
            take()
            return afterRead()
        }
        holdUntilCheck = false
        if (!ok && what === "poll" && /unavailable or belongs to a different owner/i.test(message)) {
            Qt.callLater(function() { root.recover("probe") })
            take()
            return afterRead()
        }
        if (!ok || unreadable) {
            checkFailed = true
            failedChecks += 1
            if (failedChecks >= 12) {
                checksStopped = true
            }
        } else {
            // A check that works ends a stop of the checks too: the notice clears and the usual
            // pace starts again.
            checkFailed = false
            failedChecks = 0
            checksStopped = false
        }
        if (ok && !unreadable && (what === "probe" || what === "recover" || what === "busy")) {
            var fresh = copied(apiClient.marketplaceInstallation)
            var freshId = fresh !== null ? said(fresh.operation_id) : ""
            if (what === "busy") {
                if (freshId !== "" && ["activated", "cancelled", "stopped"].indexOf(said(fresh.phase)) < 0) {
                    own = "view"
                    otherInstall = true
                } else {
                    notTakingNow = true
                    own = "failed"
                }
            } else if (freshId === "" || (what === "probe" && freshId !== operationId)) {
                own = "lost"
                recoverAsked = false
                derive()
                return afterRead()
            } else if (freshId !== operationId && operationId !== "") {
                otherInstall = true
            }
        }
        take()
        if (chain === "tryAgain") {
            chainChecks += 1
            chainStep()
        }
        if (moveKey !== "") {
            var wasOn = moveKey
            moveKey = ""
            // The press was turned away unsent: the step moved on, or it is where it was and the
            // press can be made again. Either way it is said, never dropped without a word.
            say(state + ":" + step !== wasOn ? words.movedOn : words.notSentWords, "")
        }
        afterRead()
    }
    // Any read that ends while a start waits for its answer decides it, whoever asked for the
    // read: an install that runs is shown; none is "not taking installs"; a read that failed is
    // "Could not check." with "Check again". So "starting" never stays for good.
    function startingEnded(worked, message) {
        holdUntilCheck = false
        var fresh = worked ? copied(apiClient.marketplaceInstallation) : null
        var freshId = fresh !== null ? said(fresh.operation_id) : ""
        if (!worked) {
            own = "failed"
            startReason = words.storeReason(message)
        } else if (freshId !== "" && ["activated", "cancelled", "stopped"].indexOf(said(fresh.phase)) < 0) {
            own = "view"
            otherInstall = busyAsked
        } else {
            notTakingNow = true
            own = "failed"
        }
        busyAsked = false
        take()
        afterRead()
    }
    // After any read of this store: what waited for it goes.
    function afterRead() {
        if (endWanted) {
            Qt.callLater(root.readAfterEnd)
        }
        if (owed) {
            Qt.callLater(root.sendOwed)
        }
        schedule(true)
    }
    // The client's view now, as this store takes it.
    function take() {
        if (own !== "view" || kind === "list" || kind === "listSet") {
            derive()
            return
        }
        var fresh = copied(apiClient.marketplaceInstallation)
        var kept = copied(apiClient.marketplaceInstallationLastGood)
        var freshId = fresh !== null ? said(fresh.operation_id) : ""
        var keptId = kept !== null ? said(kept.operation_id) : ""
        if (freshId !== "") {
            if (operationId !== "" && freshId !== operationId && unfinished) {
                otherInstall = true
            }
            setView(fresh)
            // A check given up on while the client's read is still out leaves the client's
            // view as it was: still a check that failed.
            checkFailing = checkFailed && loading()
            recoverAsked = false
        } else if (keptId !== "" && (operationId === "" || keptId === operationId)) {
            setView(kept)
            if (checkFailed) {
                checkFailing = true
            } else if (!recoverAsked && !pressing && checkTicket === 0) {
                recoverAsked = true
                Qt.callLater(function() { root.recover("recover") })
            }
        } else if (view !== null) {
            if (checkFailed) {
                checkFailing = true
            } else if (!recoverAsked && !pressing && checkTicket === 0) {
                recoverAsked = true
                Qt.callLater(function() { root.recover("recover") })
            }
        }
        derive()
    }
    function setView(v) {
        // Another add-on's install taken over (the server runs one at a time): the pressed
        // listing is not this install's, so the name, the rows and "Open it" follow the install
        // shown. Only the add-on ids are compared; a release that differs keeps the listing.
        var id = isMap(v.initial_request) ? said(v.initial_request.extension_id) : ""
        if (storeKind() && id !== "" && extensionId !== "" && id !== extensionId) {
            listing = emptyListing()
            extensionId = id
            kind = words.isDirectView(v) ? "direct" : "store"
            otherInstall = true
        }
        view = v
        operationId = said(v.operation_id)
        // A new install or a new review is told once; the same one arriving again is not.
        var shownNow = said(v.operation_id) + "|" + said(v.review_id)
        if (shownNow !== shownReview) {
            shownReview = shownNow
            autoUpdates = false
            reviewReplaced()
        }
        if (extensionId === "" && isMap(v.initial_request)) {
            extensionId = id
        }
    }
    // An install found by the store's first look, while it holds none: the client's view, or the
    // last view the server sent when the look failed.
    function adopt(fresh, failed) {
        if (kind !== "" || fresh === null || said(fresh.operation_id) === "") {
            derive()
            return
        }
        if (failed) {
            checkFailed = true
            failedChecks = 1
            checkFailing = true
        }
        kind = words.isDirectView(fresh) ? "direct" : "store"
        listing = emptyListing()
        extensionId = ""
        own = "view"
        who = personNow()
        lastStep = 0
        lastState = "idle"
        setView(fresh)
        state = "idle"
        derive()
    }
    // What the client tells of the install's own view.
    function heard() {
        if (own === "view" && storeKind()) {
            take()
        }
        if (!loading()) {
            if (owed) {
                Qt.callLater(root.sendOwed)
            }
            if (readWanted && checkTicket === 0) {
                Qt.callLater(root.check)
            }
        }
    }

    // ---- presses ----

    // A press of the sheet. Sent now, or owed while an install request is out.
    function press(what, send) {
        if (pressing || owed || typeof send !== "function" || own === "refused" || !signedIn()) {
            return false
        }
        eventProblem = ""
        eventLine = ""
        pressKindFailed = ""
        chainStopped = false
        if (storeKinds.indexOf(what) >= 0 && loading()) {
            owe(what, send)
            return true
        }
        return sendNow(what, send)
    }
    function owe(what, send) {
        owed = true
        pressKind = what
        owedSend = send
        owedReview = shownReview
        installOwedTimer.restart()
        derive()
    }
    // An owed press goes when no install request is out, if it still makes sense.
    function sendOwed() {
        if (!owed || loading() || pressing) {
            return
        }
        var what = pressKind
        var send = owedSend
        owed = false
        owedSend = null
        installOwedTimer.stop()
        if (!freshFor(what)) {
            // The read waited for ended without a view (the client gave up on it, or it failed):
            // the client has emptied its view, so nothing is sent on the one shown. The press is
            // let go now, with words on its own step, and its button is live again.
            pressKind = ""
            derive()
            say(words.notSentWords, "")
            return
        }
        // An allow or a set-up was given for the review shown at the press: when another one came
        // in the meantime, it is not sent on that one (its tick and keys are gone).
        if (!fits(what) || ((what === "approve" || what === "setup") && owedReview !== shownReview)) {
            pressKind = ""
            derive()
            say(words.movedOn, "")
            return
        }
        sendNow(what, send)
    }
    // A decision goes only on a view the client holds now: one with this install's id.
    function freshFor(what) {
        if (["approve", "setup", "activate", "cancel", "retryStage", "retryAction"].indexOf(what) < 0) {
            return true
        }
        var fresh = copied(apiClient.marketplaceInstallation)
        var freshId = fresh !== null ? said(fresh.operation_id) : ""
        return freshId !== "" && (operationId === "" || freshId === operationId)
    }
    function fits(what) {
        if (what === "start") {
            if (pressPart === "targets") {
                return true
            }
            var given = copied(apiClient.marketplaceInstallTargets)
            return given !== null && given.review_available === true
        }
        if (["approve", "setup", "activate", "cancel", "retryStage"].indexOf(what) >= 0) {
            return view !== null && offered(view, actionOf(what))
        }
        return true
    }
    function sendNow(what, send) {
        held = { state: state, step: step, marks: marks.slice() }
        pressKind = what
        sentSend = send
        pressAsk.limit = what === "install" ? listInstallLimit : pressLimit
        pressAsk.failWords = words.failWordsOf(step >= 1 && step <= 4 ? step : 1)
        keysRefused = false
        var ran = pressAsk.run(send)
        pressAsk.again = null
        if (!ran) {
            pressKind = ""
            sentSend = null
            held = null
        }
        derive()
        return ran
    }
    // How a press ended, heard by its own ticket.
    function pressEnded(worked, result) {
        var what = pressKind
        var part = pressPart
        var send = sentSend
        sentSend = null
        var refusedHere = keysRefused
        keysRefused = false
        if (result && result.cancelled === true) {
            pressKind = ""
            held = null
            derive()
            return
        }
        if (what === "setup" && refusedHere) {
            // A key refused here before anything was sent: the step waits for it again.
            pressKind = ""
            held = null
            derive()
            return say(words.keyTooLong, "")
        }
        var noticeNow = clientNotice()
        var message = Plain.firstMessage(result)
        if (!worked && result && result.ok !== true && result.notSent !== true && result.gaveUp !== true) {
            var refusal = Plain.storeRefusal(message)
            if (refusal !== "") {
                pressKind = ""
                held = null
                refuse(refusal === "owner" ? "owner" : "setUp")
                return
            }
        }
        pressKind = ""
        if (result && result.gaveUp === true && ["install", "applyPlan", "confirmPlan"].indexOf(what) >= 0) {
            // A list's press given up on: a failed step with "Try again", and no read of the
            // add-on store's install, which is not this one. A confirm given up on is never
            // offered again as it was: "Try again" makes a new plan to look at.
            held = null
            holdUntilCheck = false
            own = what === "install" ? (kind === "listSet" ? "lsFailed" : "listFailed") : "lsPlanFailed"
            derive()
            say(words.addons.gaveUpWords, "")
            return schedule(true)
        }
        if (result && result.gaveUp === true) {
            holdUntilCheck = held !== null
            derive()
            say(words.addons.gaveUpWords, "")
            readWanted = true
            check()
            return schedule(true)
        }
        if (result && result.notSent === true) {
            if (noticeNow === "" && send !== null && storeKinds.indexOf(what) >= 0 && what !== "setup") {
                // Nothing was sent and nothing said: an install request went out between the
                // press and the send. The press waits for it. Never a set-up: its send has read
                // and emptied the fields, so it could only go out empty.
                held = null
                owe(what, send)
                return
            }
            held = null
            return refusedBeforeSending(what, part, noticeNow, message)
        }
        if (result && result.ok === true && !worked) {
            // The answer could not be read: a failure, never a tick.
            held = null
            if (what === "start" && part === "targets") {
                own = "failed"
                startReason = words.unreadableWords
                derive()
                return schedule(true)
            }
            if (what === "start") {
                own = "view"
            }
            take()
            say(words.unreadableWords, "")
            readWanted = true
            check()
            return schedule(true)
        }
        if (!worked) {
            return pressFailed(what, part, message)
        }
        held = null
        succeeded(what, part, result)
        schedule(true)
    }
    function refusedBeforeSending(what, part, noticeNow, message) {
        var said1 = noticeNow !== "" ? noticeNow : message
        var known = words.installNotice(said1)
        if (known.kind === "owner") {
            refuse("owner")
            return
        }
        if (what === "start") {
            if (known.kind === "listChanged" || (known.kind === "notReady" && !targetsStand())) {
                own = "unavailable"
                return derive()
            }
            if (known.kind === "notReady") {
                own = "notReady"
                return derive()
            }
            if (known.kind === "name") {
                own = "choosing"
                nameError = words.chooseAgainWords
                return derive()
            }
            if (known.kind === "oneAtATime") {
                own = "starting"
                busyAsked = true
                derive()
                return Qt.callLater(function() { root.recover("busy") })
            }
            if (known.kind === "consent") {
                own = "choosing"
                derive()
                return say(known.words, "")
            }
        }
        if (what === "retryStart") {
            // The same start, not sent: the start stays failed, with what the client said.
            own = "failed"
            startFailed = true
            startReason = known.words !== "" ? known.words : words.storeReason(said1)
            return derive()
        }
        if (known.kind === "moved") {
            // The step may have moved on: one check, and the words only if it really did.
            moveKey = state + ":" + step
            derive()
            readWanted = true
            check()
            return
        }
        derive()
        say(known.words !== "" ? known.words : words.failWordsOf(step >= 1 && step <= 4 ? step : 1),
            known.words !== "" ? "" : words.storeReason(said1))
    }
    function targetsStand() {
        var given = copied(apiClient.marketplaceInstallTargets)
        return given !== null && said(given.extension_id) !== ""
    }
    function pressFailed(what, part, message) {
        var reason = words.storeReason(message)
        if (what === "start" && part === "targets") {
            held = null
            own = "failed"
            startReason = reason
            return derive()
        }
        // A start, or the same start sent again: refused as busy, the store reads what runs;
        // otherwise the start failed, with "Try again" while the client still holds it.
        if (what === "start" || what === "retryStart") {
            held = null
            if (/not admitted/i.test(message)) {
                own = "starting"
                busyAsked = true
                derive()
                return Qt.callLater(function() { root.recover("busy") })
            }
            own = "failed"
            startFailed = true
            startReason = reason
            return derive()
        }
        if (what === "cancel") {
            // A stop that failed says so in its own words. The step keeps its own button, and the
            // stop is tried again only through "Cancel install" and its question, which the
            // client sends under the same number as the stop that failed.
            holdUntilCheck = held !== null
            pressKindFailed = ""
            if (chain === "tryAgain") {
                // The stop that began "Try again" of a failed download: the try ends here.
                chain = ""
                derive()
                say(words.failWordsOf(1), reason)
            } else {
                derive()
                say(words.stopFailed, reason)
            }
            readWanted = true
            check()
            return schedule(true)
        }
        if (decisions.indexOf(what) >= 0) {
            // The client emptied the step's buttons before sending: the step keeps what it showed
            // until a check brings them back.
            holdUntilCheck = held !== null
            pressKindFailed = what === "retryAction" ? "retryAction" : what
            derive()
            var at = step >= 1 && step <= 4 ? step : 1
            // A set-up's keys were emptied when it went: the person types them again.
            var line = what === "setup" ? [reason, words.typeAgain].filter(function(part1) { return part1 !== "" }).join(" ")
                                        : reason
            say(words.failWordsOf(at), line)
            readWanted = true
            check()
            return schedule(true)
        }
        held = null
        if (what === "install") {
            own = kind === "listSet" ? "lsFailed" : "listFailed"
            derive()
            return say(words.failWordsOf(1), reason)
        }
        if (what === "applyPlan") {
            own = "lsPlanFailed"
            derive()
            return say(words.failWordsOf(2), reason)
        }
        if (what === "confirmPlan") {
            own = "lsReview"
            derive()
            return say(words.failWordsOf(2), reason)
        }
        if (what === "retrySetup") {
            derive()
            return say(words.setFailed, reason)
        }
        derive()
    }
    function succeeded(what, part, result) {
        if (what === "start" && part === "targets") {
            return afterTargets()
        }
        if (what === "start" || what === "retryStart") {
            own = "view"
            startFailed = false
            take()
            return
        }
        if (what === "install") {
            return kind === "listSet" ? afterSetGot() : afterListGot()
        }
        if (what === "applyPlan") {
            return takePlan()
        }
        if (what === "confirmPlan") {
            return takeRunStart()
        }
        if (what === "retrySetup") {
            setFailed = false
            setFollow = "runs"
            runId = ""
            setTries = 0
            setReads = 0
            derive()
            return Qt.callLater(root.followRead)
        }
        // A decision: the read the client made after it brought the view now shown. A read that
        // failed there leaves the last good view, said as a failed check.
        if (result && result.ok !== true) {
            checkFailed = true
        }
        take()
        if (what === "cancel" && chain === "tryAgain") {
            chainChecks = 0
            chainStep()
        }
    }
    // Allow and continue, Continue, Turn on, Cancel install (after its question), and the tries
    // again. Each returns true when it sent or owed the press.
    function allow() {
        if (view === null || !offered(view, "approve")) {
            return false
        }
        var updates = autoUpdates
        return press("approve", function() { apiClient.approveMarketplaceInstallation(updates) })
    }
    // `takeKeys` is the sheet's: it reads every key field, empties them, and gives
    // { key: value } for the fields that hold something. It runs when the press really goes.
    // The send runs once at most: once it has read the fields they are empty, so it is never held
    // and sent again. A key over 64 KiB, or one as long as a field holds (the field has cut it),
    // is refused here: nothing goes, and the press ends with the key's own words.
    function submitKeys(takeKeys) {
        if (typeof takeKeys !== "function" || view === null || !offered(view, "setup")) {
            return false
        }
        var spent = false
        return press("setup", function() {
            if (spent) {
                return
            }
            spent = true
            var values = takeKeys()
            var count = 0
            var tooLong = false
            for (var key in values) {
                count += 1
                if (typeof values[key] === "string" && (values[key].length >= root.fieldHolds || root.bytes(values[key]) > 65536)) {
                    tooLong = true
                }
            }
            if (tooLong) {
                values = null
                root.keysTyped = 0
                root.keysRefused = true
                return
            }
            root.keysTyped = count
            apiClient.submitMarketplaceInstallationSetup(values)
            values = null
        })
    }
    function turnOn() {
        if (view === null || !offered(view, "activate")) {
            return false
        }
        return press("activate", function() { apiClient.activateMarketplaceInstallation() })
    }
    // "Stop install", after the question.
    function stop() {
        if (view === null || !offered(view, "cancel")) {
            return false
        }
        return press("cancel", function() { apiClient.cancelMarketplaceInstallation() })
    }
    function retryStage() {
        if (view === null || !offered(view, "retry_stage")) {
            return false
        }
        return press("retryStage", function() { apiClient.retryMarketplaceInstallationStage() })
    }
    // The same request, under the same number, as the press that could not be sent.
    function retryAction() {
        if (pressKindFailed === "" || pressKindFailed === "setup") {
            return false
        }
        return press("retryAction", function() { apiClient.retryMarketplaceInstallationAction() })
    }
    function retryStart() {
        if (apiClient.marketplaceInstallationHasOriginalStart !== true) {
            return false
        }
        startFailed = false
        notTakingNow = false
        startReason = ""
        own = "starting"
        return press("retryStart", function() { apiClient.retryMarketplaceInstallationStart() })
    }
    // "Try again" where the failed step offers it: a failed download is cancelled, waited for and
    // started anew; a stopped install, or one the server would not take, is started anew.
    function tryAgain() {
        if (kind === "list") {
            if (own !== "listFailed") {
                return false
            }
            own = "listGet"
            return press("install", installSend())
        }
        if (kind === "listSet") {
            return own === "lsFailed" ? beginListSet() : own === "lsPlanFailed" || own === "lsRunFailed" ? applyPlan() : false
        }
        if (state === "failed" && view !== null && failedDownload(view)) {
            if (kind !== "store" || !stillListed()) {
                return false
            }
            chain = "tryAgain"
            chainChecks = 0
            chainStopped = false
            return press("cancel", function() { apiClient.cancelMarketplaceInstallation() })
        }
        if (state === "stopped" || state === "ended" || (state === "failed" && notTakingNow)) {
            return startOver()
        }
        return false
    }
    // The failed download's second half: once cancelled, the same listing again.
    function chainStep() {
        if (chain !== "tryAgain") {
            return
        }
        if (!sheetOpen) {
            chain = ""
            return
        }
        if (view !== null && said(view.phase) === "cancelled") {
            chain = ""
            startOver()
            return
        }
        if (chainChecks >= 30) {
            chain = ""
            chainStopped = true
            derive()
            say(words.notSentWords, "")
            return
        }
        schedule(true)
    }
    function startOver() {
        if (kind !== "store" && kind !== "direct") {
            return false
        }
        view = null
        operationId = ""
        shownReview = ""
        lastStep = 0
        lastMarks = todo4()
        startFailed = false
        notTakingNow = false
        readyTries = 0
        otherInstall = false
        own = "opening"
        return sendTargets(null)
    }

    // ---- starting: the targets, the choosing, the start ----

    function begin(request) {
        var given = request || ({})
        var asked = emptyListing()
        for (var field in asked) {
            asked[field] = said(given[field])
        }
        var what = said(given.kind)
        if (["store", "direct", "list", "listSet"].indexOf(what) < 0) {
            return false
        }
        if ((what === "store" || what === "direct") && (!signedIn() || !ownerGuess)) {
            refused("owner")
            return false
        }
        if (unfinished) {
            oneAtATimeAsked = true
            derive()
            return false
        }
        resetInstall()
        kind = what
        setUpOnly = what === "listSet" && given.alreadyGot === true
        listing = asked
        extensionId = asked.extensionId
        choice = { instanceId: "", name: asked.name, consent: false }
        who = personNow()
        if (what === "list") {
            if (asked.downloadUrl === "" && asked.packagePath === "") {
                own = "noSource"
                derive()
                return true
            }
            own = "listGet"
            derive()
            press("install", installSend())
            return true
        }
        if (what === "listSet") {
            // A set already on the server that is not set up yet: nothing is got again; its
            // first step is done and its plan is asked for at once.
            if (given.alreadyGot === true) {
                return afterSetGot()
            }
            return beginListSet()
        }
        own = "opening"
        sendTargets(null)
        return true
    }
    function resetInstall() {
        view = null
        operationId = ""
        shownReview = ""
        owedReview = ""
        plan = null
        stage = null
        lastStep = 0
        lastMarks = todo4()
        held = null
        holdUntilCheck = false
        eventProblem = ""
        eventLine = ""
        eventAt = ""
        pressKindFailed = ""
        moveKey = ""
        endUnseen = false
        endRead = false
        endWanted = false
        otherInstall = false
        oneAtATimeAsked = false
        startFailed = false
        startReason = ""
        notTakingNow = false
        busyAsked = false
        readyTries = 0
        chain = ""
        chainStopped = false
        checkFailed = false
        failedChecks = 0
        checksStopped = false
        checkFailing = false
        recoverAsked = false
        setFollow = ""
        setupId = ""
        runId = ""
        setTries = 0
        setReads = 0
        setByItself = false
        setFailed = false
        listReads = 0
        listItem = null
        keysTyped = 0
        keysRefused = false
        nameError = ""
        autoUpdates = false
        targets = { copies: [], nextCursor: null, onFirstPage: true }
        refusalTold = false
        installReadyTimer.stop()
        installSetTimer.stop()
    }
    function sendTargets(cursor) {
        var after = cursor === null || cursor === undefined ? null : copied(cursor)
        targetsAfter = after !== null
        pressPart = "targets"
        var direct = kind === "direct"
        var id = listing.extensionId
        return press("start", function() {
            if (direct) {
                apiClient.fetchMarketplaceDirectInstallTargets(after === null ? ({}) : after)
            } else {
                apiClient.fetchMarketplaceInstallTargets(id, after === null ? ({}) : after)
            }
        })
    }
    function afterTargets() {
        var given = copied(apiClient.marketplaceInstallTargets)
        if (given === null || said(given.extension_id) === "") {
            own = stillListed() || kind === "direct" ? "failed" : "unavailable"
            return derive()
        }
        if (given.review_available === true) {
            var copies = []
            var rows = listOf(given.instances)
            for (var i = 0; i < rows.length; ++i) {
                var row = rows[i]
                if (row && row.pending === false && row.controls !== null && row.controls !== undefined) {
                    copies.push({ instanceId: said(row.instance_id), name: said(row.name) })
                }
            }
            targets = { copies: copies, nextCursor: isMap(given.next_cursor) ? given.next_cursor : null,
                        onFirstPage: !targetsAfter }
            var kept = choice.instanceId
            var stays = false
            for (var c = 0; c < copies.length; ++c) {
                stays = stays || copies[c].instanceId === kept
            }
            if (kept !== "" && !stays) {
                choice = { instanceId: "", name: choice.name, consent: choice.consent }
            }
            var nameSays = nameProblem(choice.name)
            if (copies.length > 0 || kind === "direct" || nameSays !== "" || own === "choosing") {
                own = "choosing"
                nameError = choice.instanceId === "" ? nameSays : ""
                return derive()
            }
            return start()
        }
        if (readyTries >= 30) {
            own = "notReady"
            return derive()
        }
        own = "readying"
        derive()
        if (sheetOpen) {
            installReadyTimer.restart()
        }
    }
    function readyAgain() {
        if (own !== "readying" || !sheetOpen || pressing || owed) {
            return
        }
        readyTries += 1
        sendTargets(null)
    }
    // Install from the choosing, or at once for the common case.
    function start() {
        var chosen = choice
        if (chosen.instanceId === "") {
            var problemNow = nameProblem(chosen.name)
            if (problemNow !== "") {
                own = "choosing"
                nameError = problemNow
                derive()
                return false
            }
        }
        if (kind === "direct" && chosen.consent !== true) {
            own = "choosing"
            derive()
            return false
        }
        own = "starting"
        pressPart = "start"
        var direct = kind === "direct"
        var given = listing
        var sent = press("start", function() {
            if (direct) {
                apiClient.startMarketplaceDirectInstallation(chosen.name, chosen.instanceId, chosen.consent === true)
            } else {
                apiClient.startMarketplaceInstallation(given.extensionId, given.releaseId, chosen.name, chosen.instanceId)
            }
        })
        if (!sent) {
            own = "choosing"
            derive()
        }
        return sent
    }
    function install() {
        if (own !== "choosing") {
            return false
        }
        return start()
    }
    // The choosing: a copy to install over, or "" for a new one.
    function choose(instanceId) {
        if (own !== "choosing") {
            return false
        }
        choice = { instanceId: said(instanceId), name: choice.name, consent: choice.consent }
        nameError = choice.instanceId === "" ? nameProblem(choice.name) : ""
        derive()
        return true
    }
    function setName(text) {
        choice = { instanceId: choice.instanceId, name: said(text), consent: choice.consent }
        nameError = choice.instanceId === "" ? nameProblem(choice.name) : ""
        derive()
        return nameError === ""
    }
    function setConsent(on) {
        choice = { instanceId: choice.instanceId, name: choice.name, consent: on === true }
        derive()
        return true
    }
    function moreCopies() {
        if (own !== "choosing" || targets.nextCursor === null) {
            return false
        }
        return sendTargets(targets.nextCursor)
    }
    function firstCopies() {
        if (own !== "choosing") {
            return false
        }
        return sendTargets(null)
    }
    // While choosing, a search that changed or ran out empties the targets: the listing is gone.
    function checkChoosing() {
        if (own !== "choosing" || pressing || owed) {
            return
        }
        if (!targetsStand()) {
            own = "unavailable"
            derive()
        }
    }

    // ---- one add-on from a list ----

    function installSend() {
        var url = listing.downloadUrl
        var path = listing.packagePath
        return function() { apiClient.installExtensionSource(url, path) }
    }
    function afterListGot() {
        // A list says nothing of an entry's kind: only the installed add-on has one. The client
        // read the catalogue after the install, under the same ticket; when that lists the add-on
        // as a set, it carries on in this sheet as a set: its plan is asked for, shown and
        // confirmed. It is never told as installed before that.
        var row = catalogueRow(extensionId)
        if (row !== null && said(row.kind).trim().toLowerCase() === "blueprint") {
            kind = "listSet"
            listItem = null
            return beginListSet()
        }
        listItem = statusItem(extensionId)
        listReads = 0
        if (listItem !== null && said(listItem.severity) === "progress" && sheetOpen) {
            own = "listStatus"
        } else {
            own = "listInstalled"
        }
        derive()
    }
    function listRead() {
        if (checkTicket !== 0 || !signedIn()) {
            return
        }
        var opened = apiClient.beginRequestTicket()
        checkTicket = opened
        checkKind = "listStatus"
        apiClient.fetchExtensionStatusSummary()
        apiClient.endRequestTicket(opened)
        installCheckTimer.stop()
    }
    function listReadEnded(ok) {
        listReads += 1
        var item = statusItem(extensionId)
        if (ok && item !== null) {
            listItem = item
        }
        if (!sheetOpen || listReads >= 45 || (ok && (item === null || said(item.severity) !== "progress"))) {
            own = "listInstalled"
        }
        derive()
        schedule(true)
    }

    // ---- a set from a list: got, its plan shown, one press confirms, its run followed ----

    function beginListSet() {
        var row = catalogueRow(extensionId)
        own = "lsGet"
        if (row === null) {
            if (listing.downloadUrl === "" && listing.packagePath === "") {
                own = "noSource"
                derive()
                return true
            }
            derive()
            press("install", installSend())
            return true
        }
        if (row.enabled === false) {
            derive()
            var id = extensionId
            press("install", function() { apiClient.enableExtension(id) })
            return true
        }
        derive()
        return afterSetGot()
    }
    function afterSetGot() {
        return applyPlan()
    }
    function applyPlan() {
        if (kind !== "listSet") {
            return false
        }
        own = "lsPlan"
        plan = null
        stage = null
        var id = extensionId
        derive()
        return press("applyPlan", function() { apiClient.applyBlueprintPlan(id, "") })
    }
    // The plan is taken only when it is this set's: the client keeps one plan for every page.
    function takePlan() {
        var given = copied(apiClient.extensionsPlan)
        if (given === null || said(given.blueprint_id) !== extensionId) {
            own = "lsPlanFailed"
            return derive()
        }
        var apps = []
        var actions = listOf(given.actions)
        for (var i = 0; i < actions.length; ++i) {
            var action = actions[i]
            if (action && said(action.type) === "ensure_instance_installed" && isMap(action.instance)) {
                var appId = said(action.instance.extension_id)
                apps.push({ id: appId, name: appName(appId) })
            }
        }
        var needs = []
        var conflicts = listOf(given.conflicts)
        for (var c = 0; c < conflicts.length; ++c) {
            var conflict = conflicts[c]
            needs.push({ words: conflict && said(conflict.code) === "missing_required_secrets"
                                ? words.planNeedKey(appName(said(conflict.extension_id))) : words.planNeedOther })
        }
        // The ids of its stages, in order, for the sheet's Details to say in plain words.
        var stageIds = []
        var stages = listOf(given.stages)
        for (var s = 0; s < stages.length; ++s) {
            stageIds.push(stages[s] ? said(stages[s].stageId) : "")
        }
        plan = { planId: said(given.plan_id), apps: apps, stepCount: actions.length,
                 stageCount: stages.length, stageIds: stageIds, needs: needs }
        own = "lsReview"
        derive()
    }
    function appName(id) {
        var row = catalogueRow(id)
        if (row !== null && said(row.name) !== "") {
            return said(row.name)
        }
        return words.addons.readName(id.slice(id.lastIndexOf(".") + 1))
    }
    function confirmPlan() {
        if (own !== "lsReview" || plan === null || plan.needs.length > 0 || plan.planId === "") {
            return false
        }
        own = "lsConfirm"
        var id = plan.planId
        var sent = press("confirmPlan", function() { apiClient.confirmExtensionsPlan(id) })
        if (!sent) {
            own = "lsReview"
        }
        derive()
        return sent
    }
    function takeRunStart() {
        runId = said(apiClient.extensionsRunId)
        setReads = 0
        own = "lsRun"
        takeRun()
        if (own === "lsRun") {
            if (sheetOpen) {
                installSetTimer.interval = 2000
                installSetTimer.restart()
            } else {
                own = "lsByItself"
                setByItself = true
            }
        }
        derive()
    }
    // The run is taken only when it is this set's: the client keeps one run for every page.
    function takeRun() {
        var run = copied(apiClient.extensionsRun)
        if (run === null || runId === "" || said(run.run_id) !== runId) {
            return
        }
        stage = stageOf(run)
        var status = said(run.status)
        if (status === "completed") {
            if (kind === "listSet") {
                own = "lsDone"
            } else {
                setFollow = "done"
            }
        } else if (status === "failed" || status === "canceled") {
            if (kind === "listSet") {
                own = "lsRunFailed"
            } else {
                setFollow = "failed"
                setFailed = true
            }
        }
    }
    function stageOf(run) {
        var summary = isMap(run.stageSummary) ? run.stageSummary : null
        if (summary === null) {
            return { at: 0, of: 0, stageId: "", stoppedLine: words.setStopped("") }
        }
        var stages = listOf(summary.stages)
        var current = said(summary.currentStageId)
        var at = 0
        for (var i = 0; i < stages.length; ++i) {
            if (stages[i] && said(stages[i].stageId) === current) {
                at = i + 1
            }
        }
        // Where a run stopped: the stage the server says it is blocked at, else the current one.
        // The reason is said only from the blocked stage's code, in the app's words; its detail
        // is an inside reference, never a sentence for a person, and is never shown.
        var blocked = isMap(summary.blockedStage) ? summary.blockedStage : null
        var stopped = blocked !== null && said(blocked.stageId) !== "" ? said(blocked.stageId) : current
        var reason = blocked !== null ? words.blockedReason(said(blocked.code)) : ""
        return { at: at, of: stages.length, stageId: current,
                 stoppedLine: words.setStopped(stopped) + (reason !== "" ? " " + reason : "") }
    }
    function listSetRunEnded(ok) {
        setReads += 1
        if (ok) {
            takeRun()
        }
        if (own === "lsRun" && (setReads >= 90 || !sheetOpen)) {
            own = "lsByItself"
            setByItself = true
        }
        derive()
        if (own === "lsRun") {
            installSetTimer.interval = 2000
            installSetTimer.restart()
        }
    }

    // ---- a set from the store, after it is turned on ----

    function enterFollow() {
        if (state !== "setRun" || setFollow !== "" || !storeKind()) {
            return
        }
        activatedAt = clock()
        setFollow = "status"
        setTries = 0
        setReads = 0
        if (!sheetOpen) {
            stopFollow()
            return
        }
        if (findSetup()) {
            setFollow = "runs"
        }
        Qt.callLater(root.followRead)
    }
    function stopFollow() {
        if (["status", "runs", "detail"].indexOf(setFollow) < 0) {
            return
        }
        setFollow = "stopped"
        setByItself = true
        installSetTimer.stop()
        derive()
    }
    function findSetup() {
        var items = listOf(apiClient.extensionsStatusItems)
        for (var i = 0; i < items.length; ++i) {
            var item = items[i]
            if (item && said(item.bundleId) === extensionId && said(item.kind) === "blueprint") {
                setupId = said(item.extensionId)
                return true
            }
        }
        return false
    }
    function findRun() {
        var rows = listOf(apiClient.extensionsRuns)
        var best = null
        var bestAt = -1
        for (var i = 0; i < rows.length; ++i) {
            var row = copied(rows[i])
            if (row === null) {
                continue
            }
            var made = row.plan_json
            if (typeof made === "string") {
                try {
                    made = JSON.parse(made)
                } catch (unreadable) {
                    made = null
                }
            }
            var at = Date.parse(said(row.created_at))
            if (!isMap(made) || said(made.blueprint_id) !== setupId || isNaN(at) || at < activatedAt - 60000) {
                continue
            }
            if (at > bestAt) {
                best = row
                bestAt = at
            }
        }
        if (best !== null) {
            runId = said(best.run_id)
            return true
        }
        return false
    }
    function followRead() {
        if (["status", "runs", "detail"].indexOf(setFollow) < 0 || !signedIn() || checkTicket !== 0) {
            return
        }
        if (!sheetOpen) {
            stopFollow()
            return
        }
        var opened = apiClient.beginRequestTicket()
        checkTicket = opened
        checkKind = "set"
        if (setFollow === "status") {
            apiClient.fetchExtensionStatusSummary()
        } else if (setFollow === "runs") {
            apiClient.fetchExtensionRuns(20)
        } else {
            apiClient.fetchExtensionRunDetail(runId)
        }
        apiClient.endRequestTicket(opened)
    }
    function followEnded(ok) {
        if (setFollow === "status" || setFollow === "runs") {
            setTries += 1
            if (ok && setFollow === "status" && findSetup()) {
                setFollow = "runs"
            } else if (ok && setFollow === "runs" && findRun()) {
                setFollow = "detail"
            }
            if ((setFollow === "status" || setFollow === "runs") && setTries >= 24) {
                stopFollow()
            }
        } else if (setFollow === "detail") {
            setReads += 1
            if (ok) {
                takeRun()
            }
            if (setFollow === "detail" && setReads >= 36) {
                stopFollow()
            }
        }
        derive()
        if (["status", "runs", "detail"].indexOf(setFollow) >= 0) {
            installSetTimer.interval = 5000
            installSetTimer.restart()
        } else {
            installSetTimer.stop()
        }
        afterRead()
    }
    function setTick() {
        if (kind === "listSet") {
            if (own !== "lsRun" || checkTicket !== 0 || !signedIn()) {
                return
            }
            if (!sheetOpen) {
                own = "lsByItself"
                setByItself = true
                derive()
                return
            }
            var opened = apiClient.beginRequestTicket()
            checkTicket = opened
            checkKind = "ls"
            apiClient.fetchExtensionRunDetail(runId)
            apiClient.endRequestTicket(opened)
            return
        }
        followRead()
    }
    function retrySetup() {
        if (!setFailed || extensionId === "") {
            return false
        }
        var id = extensionId
        return press("retrySetup", function() { apiClient.retryExtensionSetup(id) })
    }

    // ---- for the frame, the store's page and the sheet ----

    // The sheet opened again ("See steps"): one read now.
    function reopen() {
        if (kind === "") {
            return false
        }
        endUnseen = false
        if (own === "refused") {
            derive()
            return false
        }
        if (kind === "list" || kind === "listSet") {
            derive()
            return true
        }
        if (["status", "runs", "detail"].indexOf(setFollow) >= 0) {
            Qt.callLater(root.followRead)
            return true
        }
        if (checkTicket === 0 && !pressing) {
            if (!check()) {
                readWanted = true
            }
        }
        derive()
        return true
    }
    // The store's page, once in sight: the person's install when none is known; one check of
    // one that is going.
    function lookOnce() {
        if (!signedIn() || !ownerGuess || own === "refused") {
            return false
        }
        if (kind === "") {
            if (checkTicket !== 0 || loading()) {
                return false
            }
            return read("look")
        }
        if (unfinished && storeKind()) {
            return check()
        }
        return false
    }
    function close() {
        if (pressing) {
            return false
        }
        forgetTyped()
        sheetOpen = false
        installReadyTimer.stop()
        if (owed) {
            owed = false
            owedSend = null
            pressKind = ""
            installOwedTimer.stop()
        }
        oneAtATimeAsked = false
        otherInstall = false
        chain = ""
        // A list's install that failed, a set from a list whose plan is shown but not confirmed, or
        // one left to set itself up, is let go too: nothing of it is still out, and an unconfirmed
        // plan runs nothing. A start that waits or failed is let go only when the client
        // holds no start of its own that was never confirmed: while it holds one it turns every
        // new start away, so the install stays, with its line and its "Try again".
        if (["choosing", "opening", "readying", "notReady", "unavailable", "installed", "stopped", "ended", "lost",
             "refused", "idle"].indexOf(state) >= 0
                || ["noSource", "listFailed", "lsFailed", "lsReview", "lsPlanFailed", "lsRunFailed", "lsByItself"].indexOf(own) >= 0
                || ((own === "starting" || own === "failed") && storeKind() && !startUnconfirmed())) {
            goIdle()
            return true
        }
        if (kind === "listSet" && own === "lsRun") {
            own = "lsByItself"
            setByItself = true
            installSetTimer.stop()
        }
        stopFollow()
        derive()
        return true
    }
    function goIdle() {
        resetInstall()
        kind = ""
        own = "idle"
        listing = emptyListing()
        extensionId = ""
        choice = { instanceId: "", name: "", consent: false }
        name = ""
        // After the name, so a sheet fading out keeps the title it had.
        setUpOnly = false
        publisher = ""
        refusedKind = ""
        checkTicket = 0
        checkKind = ""
        readWanted = false
        installCheckTimer.stop()
        derive()
    }
    // Another person, a sign-out: everything goes, what was typed first.
    function startAnew() {
        forgetTyped()
        sheetOpen = false
        installCheckTimer.stop()
        installSlowTimer.stop()
        installOwedTimer.stop()
        installSetTimer.stop()
        installReadyTimer.stop()
        if (pressAsk.busy) {
            pressAsk.ticket = 0
        }
        pressAsk.clear()
        owed = false
        owedSend = null
        sentSend = null
        pressKind = ""
        pressPart = ""
        who = ""
        goIdle()
    }
    function checkAgain() {
        if (own === "refused" || kind === "") {
            startAnew()
            if (!signedIn() || loading()) {
                return false
            }
            return read("look")
        }
        if (own === "notReady" || (own === "failed" && !startFailed && !notTakingNow)) {
            readyTries = 0
            own = "opening"
            return sendTargets(null)
        }
        checksStopped = false
        failedChecks = 0
        chainStopped = false
        eventProblem = ""
        derive()
        if (check()) {
            return true
        }
        readWanted = true
        return true
    }
    function refuse(which) {
        own = "refused"
        refusedKind = which
        owed = false
        owedSend = null
        chain = ""
        held = null
        holdUntilCheck = false
        checkTicket = 0
        checkKind = ""
        readWanted = false
        installCheckTimer.stop()
        installOwedTimer.stop()
        installSetTimer.stop()
        installReadyTimer.stop()
        if (kind === "") {
            kind = "store"
        }
        derive()
        if (!refusalTold) {
            refusalTold = true
            refused(which)
        }
    }
    // One function for every button of the footer but "Continue".
    function act(what) {
        switch (what) {
        case "close": case "done":
            return close()
        case "install":
            return install()
        case "allow":
            return allow()
        case "turnOn": case "activate":
            return turnOn()
        case "cancel":
            return stop()
        case "tryAgain":
            return tryAgain()
        case "retryAction":
            return retryAction()
        case "retryStart":
            return retryStart()
        case "retryStage":
            return retryStage()
        case "checkAgain":
            return checkAgain()
        case "openIt": case "openItsPage":
            var id = extensionId
            if (id === "" || pressing) {
                return false
            }
            openAddonAsked(id)
            close()
            return true
        case "applyPlan":
            return applyPlan()
        case "confirmPlan":
            return confirmPlan()
        case "retrySetup":
            return retrySetup()
        }
        return false
    }

    // A set from the store is followed from the turn after it is seen on, never from inside
    // derive().
    onStateChanged: {
        if (state === "setRun") {
            Qt.callLater(root.enterFollow)
        }
    }
    onStoreInSightChanged: schedule(false)
    onSheetOpenChanged: {
        if (sheetOpen && own === "readying" && !pressing && !owed) {
            installReadyTimer.restart()
        }
        // The notice's words depend on whether the sheet is open.
        if (kind !== "") {
            derive()
        }
        schedule(false)
    }
    onOwnerGuessChanged: {
        if (!ownerGuess && storeKind() && own !== "refused" && signedIn() && said(apiClient.homeRole) !== "") {
            startAnew()
            refused("owner")
        }
    }

    // The one press of the sheet at a time, heard by its own ticket. The sheet's buttons change
    // from step to step, so the press belongs to this store and outlives the button it came from.
    Ask {
        id: pressAsk
        objectName: "installPressAsk"
        canRetry: false
        patience: 15000
        stillGoing: root.words.addons.actionStillGoing
        limit: root.pressLimit
        gaveUpWords: root.words.addons.gaveUpWords
        // A good answer the client could not read is a failure, never a tick.
        judge: function(result) {
            if (!result || result.ok !== true || root.storeKinds.indexOf(root.pressKind) < 0) {
                return ""
            }
            var noticeNow = root.clientNotice()
            if (noticeNow === "") {
                return ""
            }
            var known = root.words.installNotice(noticeNow)
            return known.words !== "" ? known.words : root.words.unreadableWords
        }
        onFinished: function(worked, result) { root.pressEnded(worked, result) }
    }
    Connections {
        target: apiClient
        function onMarketplaceInstallationViewChanged() { root.heard() }
        // The search's changes come only here: while choosing, a search that changed empties the
        // targets.
        function onMarketplaceInstallationChanged() {
            if (root.own === "choosing") {
                Qt.callLater(root.checkChoosing)
            }
        }
        function onRequestFinished(ticket, ok, result) {
            if (ticket !== 0 && ticket === root.checkTicket) {
                root.checkEnded(ok, result)
            }
        }
        function onAuthTokenChanged() {
            if (!root.signedIn()) {
                root.startAnew()
            }
        }
        function onSessionStateChanged() {
            if (root.who !== "" && root.kind !== "" && root.said(apiClient.homeRole) !== "" && root.personNow() !== root.who) {
                root.startAnew()
            }
        }
        function onProfileSelected(profileId) { root.startAnew() }
    }
    // A check that never ends is let go, as a check that failed.
    LoadWatch {
        id: checkWatch
        objectName: "installCheckWatch"
        ticket: root.checkTicket
        limit: root.checkLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.checkTicket) {
                return
            }
            root.checkEnded(false, ({ ticket: 0, ok: false, failures: [{ endpoint: "", message: checkWatch.said, followUp: false }] }))
        }
    }
    Timer { id: installCheckTimer; objectName: "installCheckTimer"; interval: 1000; repeat: false; onTriggered: root.tick() }
    Timer {
        id: installSlowTimer
        objectName: "installSlowTimer"
        interval: 60000
        repeat: false
        onTriggered: {
            if (root.step >= 1 && root.step <= 4 && root.marks[root.step - 1] === "busy") {
                root.slow = true
            }
        }
    }
    Timer {
        id: installOwedTimer
        objectName: "installOwedTimer"
        interval: root.owedLimit
        repeat: false
        onTriggered: {
            if (!root.owed) {
                return
            }
            root.owed = false
            root.owedSend = null
            root.pressKind = ""
            root.derive()
            root.say(root.words.notSentWords, "")
        }
    }
    Timer { id: installSetTimer; objectName: "installSetTimer"; interval: 5000; repeat: false; onTriggered: root.setTick() }
    Timer { id: installReadyTimer; objectName: "installReadyTimer"; interval: 2000; repeat: false; onTriggered: root.readyAgain() }
}
