import QtQuick
import Elixir 1.0

// What the Live player shows, and the person's acts on it. Not visual; nothing here draws. It
// stands on livePlayerController as it is (the context name), the player item the page made
// (`surface`), apiClient for the person's role and an add-on's account set-up, sessionManager
// for the volume this computer keeps, and liveApiClient only for a refusal of the start that the
// controller cannot hear (told inside its own call, before it keeps the create's number).
//
// The controller outlives any page: before this store's own start, whatever it holds (a state,
// a code, a reason) belongs to an earlier playback and nothing of it is shown. After it, `view`
// is the one thing the page shows, worked out from the controller's state and its other values
// by the table below, and never from its `recovering` (a binding on it goes stale after a
// reconnect) or its `statusText`.
//
//   signInChanged    the controller closed it because the sign-in changed (wins over the rest)
//   failed           the surface was refused, or a failure; "Try again" where trying can help
//   starting         before the first picture, and before this store's own start
//   account          the add-on needs its account
//   ended            the programme ended (the controller's own end, or the server's)
//   stopped          one panel for a stream that stopped: trying ran out, "Stop trying", an end
//                    the app cannot explain; its heading reads "This programme has ended" once
//                    the listed end has passed (never for a replay, begun after that end), and
//                    its line says why (`stopReason`)
//   connecting       "Connecting again…" with its seconds, "Try now" and "Stop trying"; the first
//                    try of a reconnect reads as watching (a stall) for its first `quietMs`, so a
//                    short drop shows no card and closes nothing: see quietReconnect
//   pickingUp, anotherPicture, changingPicture   the disc with what is being tried
//   watching         the picture; `stallShown` after a stall of `stallMs`
//
// The controller passes through "idle" inside a failure's own call (the failure is told, then
// the close, then "failed" or "unavailable"): the view holds still through that idle, so it never
// reads "stopped" for a moment on the way to a panel. A handler that acts on a change of `view`
// still looks again in Qt.callLater, as the page does.
//
// The controller also closes whatever it finds when the sign-in's rights change, a failure on
// show included: an "idle" that follows "failed" or "unavailable", with no act of the person,
// keeps the panel that was showing (the failure's values outlive the close), so the account's
// road goes on working. After leave() the view stays the one shown when it ran, so nothing on the
// page changes while it goes.
//
// A failure counts only with its message: the controller leaves the code of a refused choice of
// track or picture behind with an empty message, and that is never shown. The failure's values
// outlive the close, and so does the store's own copy of what played (`held`), taken at each
// sessionChanged and egressChanged while the controller still holds a playback number; a close
// empties the controller's values before it tells, so "Technical details" keep the last picture,
// its way to the person and its number after a failure.
//
// The page calls:
//     store.begin()          once, when the page is complete and the surface is made
//     store.cannotStart(code) instead, once, when a start cannot be made (ids missing, no surface)
//     store.active = <shown> the minute's clock runs only while the page is shown
//     store.returned()       each time the player is on top of its stack again
//     store.leave()          Back, a panel's Back, "Open the programme"; also run at destruction
//     store.menuClosed()     whenever "Audio, subtitles and picture" closes
// and, for the person: tryAgain, tryNow, stopTrying, togglePause, goLive, seekToWindow, stepBy,
// setVolume, setMuted, toggleMute, chooseAudio, chooseSubtitle, choosePicture, connectAccount.
// It tells the page accountPageWanted(extensionId, instanceId) to push the add-on's page over
// the player, and accountConnected() when that page should close again.
Item {
    id: root
    objectName: "livePlayerStore"
    visible: false

    // ---- handed in ----

    property var controller: livePlayerController
    property var client: apiClient
    // The app's Live client, heard only for a refusal of the start told inside the controller's
    // own call (see startOwn).
    property var liveClient: typeof liveApiClient !== "undefined" ? liveApiClient : null
    property var settings: sessionManager
    // The words. The page hands in its own; a store on its own makes one.
    property LivePlayerText text: LivePlayerText {}

    property var surface: null
    property string providerId: ""
    property string itemKey: ""
    property string streamOptionKey: ""
    property string programmeTitle: ""
    // The programme's listed end: milliseconds, or null. A Date or a text is read too.
    property var listedEnd: null
    // A plain copy { providerId, name, extensionId, instanceId, accountState }, or null.
    property var provider: null
    // The programme's copy as the list or the programme's page handed it, or null.
    property var programme: null
    // The page is shown.
    property bool active: false
    // The clock, for tests: -1 is the computer's.
    property double clockMs: -1

    property int stallMs: 600
    property int sampleMs: 500
    property int accountRetryMs: 1500
    property int targetMs: 3000
    // How long the first try of a reconnect shows as a stall before the card shows.
    property int quietMs: 2000

    signal accountPageWanted(string extensionId, string instanceId)
    signal accountConnected()

    // ---- kept ----

    property bool ownStart: false
    property bool started: false
    property bool inStart: false
    property bool hasLeft: false
    property bool pictureSeen: false
    // "" or the recovery under way: connecting, pickingUp, anotherPicture, changingPicture.
    property string step: ""
    property bool manualSwitch: false
    property string pictureNote: ""
    property bool stoppedByYou: false
    property bool accountAsked: false
    property string retriedSetupId: ""
    property string localFailure: ""
    // The start's refusal the Live client told inside the controller's own call, which the
    // controller does not hear: { code, message, retryable, serverWords }, or null.
    property var startFailure: null
    // What the Live client told of a create inside that call, until the call returns.
    property var insideRefusal: null
    property bool stallShown: false
    // The first try of the reconnect under way has lasted `quietMs`: the card shows from then on.
    property bool quietOver: false
    // The picture playing now has been seen, with no recovery under way: only a break of such a
    // playback starts quiet. Off from the start, from a pick-up and from a change of picture (the
    // person's or another picture taking over: the controller counts its tries from 1 again then)
    // until a sample shows the picture with the step "".
    property bool quietAllowed: false
    property double scrubTarget: -1
    property double now: 0
    property string lastState: ""
    // The state the controller left for "idle", while it is idle; "" otherwise.
    property string idleAfter: ""
    // A failure was told within the controller's call under way and no state but "idle" has
    // followed it yet: an "idle" now is the passing one inside that failure.
    property bool failureFresh: false
    // The view as last shown, which the passing idle keeps.
    property string heldView: "starting"
    // The view and the panel shown when leave() ran.
    property string leftView: "starting"
    property var leftPanel: null
    // The place the picture was sampled at when the newest move was asked for.
    property double scrubFrom: -1
    property bool audioApplied: false
    property bool subtitleApplied: false
    // The store's copy of what played: { sessionId, deliveryMode, egressMode, sourceLabel,
    // sourceQuality }.
    property var held: emptyHeld()
    // "Technical details": { label, value, code } rows, replaced only when they differ.
    property var techRows: []

    // The programme was listed as ended: what plays is a replay, and the bar says "Replay"
    // where it would say "Live". Only the listed state counts, never the listed end: a match
    // that runs past its end is still live.
    readonly property bool listedEnded: programme !== null && typeof programme === "object"
                                        && programme.status === "ended"
    readonly property string edgeWords: text.edgeWords(listedEnded ? "ended" : "")

    readonly property string controllerState: controller ? String(controller.state || "") : ""

    // The controller's failure as a copy: { code, message, retryable, serverWords }.
    readonly property var failure: {
        var c = controller
        var message = c ? String(c.failureMessage || "") : ""
        var code = c && message !== "" ? String(c.errorCode || "") : ""
        return { code: code, message: message, retryable: c ? c.failureRetryable === true : false,
                 serverWords: text.serverWords(code, message) }
    }
    readonly property var shownFailure: localFailure !== ""
        ? { code: localFailure, message: "", retryable: true, serverWords: "" }
        : startFailure !== null ? startFailure : failure

    readonly property string view: viewOf()
    onViewChanged: heldView = view
    // The first try of a reconnect, within its first `quietMs`: the view stays watching and the
    // stall's disc comes after `stallMs`, as for any stall.
    readonly property bool quietReconnect: quietNow()

    readonly property bool isOwner: client ? String(client.homeRole || "") === "owner" : false
    readonly property string providerName: provider ? String(provider.name || "") : ""
    readonly property string extensionId: provider ? String(provider.extensionId || "") : ""
    readonly property string instanceId: provider ? String(provider.instanceId || "") : ""
    readonly property bool canConnect: isOwner && extensionId !== ""

    readonly property var panel: {
        if (hasLeft && leftPanel !== null) {
            return leftPanel
        }
        var p = text.panelOf(view, shownFailure, {
            endPassed: endPassed, isOwner: isOwner, canConnect: canConnect, name: providerName,
            accountState: provider ? String(provider.accountState || "") : "",
            seconds: controller ? Number(controller.reconnectSecondsRemaining) : 0,
            tryNowLive: controllerState === "reconnecting",
            stopReason: view === "stopped" ? stopReasonOf() : ""
        })
        p.details = view === "failed" || view === "account" ? techRows : []
        return p
    }
    readonly property string busyWords: text.busyWords(view)
    // The views of the person's own change of picture: the menu stays open through them, so a
    // refusal's note is seen.
    readonly property bool ownChangeShown: manualSwitch && (view === "changingPicture" || view === "pickingUp")

    // ---- times ----

    readonly property double listedEndMs: msOf(listedEnd)
    // The listed end had already passed when the playback first began (a replay): it plays no
    // part in this playback, neither as the controller's end nor in the stopped panel's heading.
    property bool replay: false
    readonly property bool endPassed: !replay && listedEndMs >= 0 && now >= listedEndMs
    readonly property string endLine: text.endLine(listedEndMs, now)
    // Besides the minute's timer, the clock is read at the listed end itself (endTimer), so the
    // top line and the stopped panel's heading turn at that second.
    onListedEndMsChanged: armEnd()
    onClockMsChanged: armEnd()
    readonly property string titleWords: text.titleWords(programmeTitle)

    // ---- the bar ----

    readonly property bool pausable: controller ? controller.seekable === true : false
    readonly property bool paused: controllerState === "paused"
    readonly property bool rewind: pausable && windowSeconds >= 1
    readonly property double windowSeconds: controller ? Math.max(0, Number(controller.windowSeconds) || 0) : 0
    readonly property double behind: controller ? Math.max(0, Number(controller.distanceFromLiveEdge) || 0) : 0
    readonly property bool atLive: !pausable || behind <= 5
    readonly property double scrubPosition: windowSeconds - Math.min(behind, windowSeconds)
    readonly property string behindWords: text.behindWords(atLive ? 0 : behind)
    readonly property int volume: settings && settings.playbackVolume !== undefined && settings.playbackVolume !== null
                                   ? Math.max(0, Math.min(100, Math.round(Number(settings.playbackVolume)))) : 100
    readonly property bool muted: settings ? settings.playbackMuted === true : false

    // ---- the menu ----

    // The track lists are keyed by place too ("0", "1"…; the subtitles' "Off" is place 0), with
    // mpv's own id in `track`: when the tracks are read again (a reload of the stream at every
    // reconnect), a row stays while its place still holds a track and only its words and tick
    // change; a row is made or taken away only when the number of tracks changes.
    KeyedListModel {
        id: audioList
        keyFields: ["id"]
        fields: ["id", "track", "words", "chosen"]
    }
    KeyedListModel {
        id: subtitleList
        keyFields: ["id"]
        fields: ["id", "track", "words", "chosen"]
    }
    // Keyed by place ("0", "1"…): the server seals each picture's key anew at every answer, so the
    // sealed key is read fresh at the press and never kept in a row.
    KeyedListModel {
        id: pictureList
        keyFields: ["id"]
        fields: ["id", "words", "chosen"]
    }
    readonly property alias audioRows: audioList
    readonly property alias subtitleRows: subtitleList
    readonly property alias pictureRows: pictureList
    readonly property bool showAudio: audioList.count > 1
    readonly property bool showSubtitles: subtitleList.count > 1
    readonly property bool showPictures: pictureList.count > 1
    readonly property bool hasChoice: showAudio || showSubtitles || showPictures

    readonly property var techWanted: text.technicalRows(held, shownFailure, view)
    onTechWantedChanged: {
        if (JSON.stringify(techWanted) !== JSON.stringify(techRows)) {
            techRows = techWanted
        }
    }

    readonly property bool stalling: view === "watching" && (controllerState === "loading" || controllerState === "buffering"
                                                             || controllerState === "reconnecting")
    onStallingChanged: {
        if (stalling) {
            stallTimer.restart()
        } else {
            stallTimer.stop()
            stallShown = false
        }
    }

    readonly property alias sampleTimer: sampleTimer
    readonly property alias stallTimer: stallTimer
    readonly property alias quietTimer: quietTimer
    readonly property alias accountRetryTimer: accountRetryTimer
    readonly property alias targetTimer: targetTimer
    readonly property alias minuteTimer: minuteTimer
    readonly property alias endTimer: endTimer

    Component.onCompleted: now = clock()
    Component.onDestruction: leave()

    // ---- the view ----

    // The controller's state as the view reads it: an "idle" that follows a failure or a stream
    // that stopped, with its code still held and no act of the person, reads as that state.
    // The state before the idle is read from lastState until heardState has run for the idle, and
    // from idleAfter once it has, so the view is right at once whichever is heard first.
    function shownStateOf() {
        var st = controllerState
        if (st !== "idle" || hasLeft) {
            return st
        }
        var before = lastState !== "idle" ? lastState : idleAfter
        if (!stoppedByYou && failure.code !== "" && (before === "failed" || before === "unavailable")) {
            return before
        }
        return st
    }
    // The passing "idle" inside a failure's own call: the failure was told and its "failed" or
    // "unavailable" follows within the same call.
    function passingIdle() {
        return controllerState === "idle" && failureFresh && !hasLeft
    }
    function viewOf() {
        if (hasLeft) {
            return leftView
        }
        if (passingIdle()) {
            return heldView
        }
        var c = controller
        var st = shownStateOf()
        var reason = c ? String(c.closedReason || "") : ""
        var code = failure.code
        if (started && reason === "signInChanged") {
            return "signInChanged"
        }
        if (localFailure !== "") {
            return "failed"
        }
        // Read as the controller's own failure of a create would be.
        if (startFailure !== null) {
            return startFailure.code === "LIVE_ACCOUNT_REQUIRED" ? "account" : "failed"
        }
        if (inStart || !ownStart) {
            return "starting"
        }
        if ((st === "failed" || st === "unavailable") && code === "LIVE_ACCOUNT_REQUIRED") {
            return "account"
        }
        if (started && (reason === "programmeEnded" || reason === "serverEnded")) {
            return "ended"
        }
        if (started && reason !== "") {
            return "stopped"
        }
        if (st === "ended") {
            return "ended"
        }
        if (st === "unavailable" && (stoppedByYou || stoppedCodes.indexOf(code) >= 0)) {
            return "stopped"
        }
        if (st === "failed" || st === "unavailable") {
            return "failed"
        }
        if (st === "idle") {
            return hasLeft ? "starting" : "stopped"
        }
        if (quietNow()) {
            return pictureSeen ? "watching" : "starting"
        }
        if (st === "reconnecting") {
            return "connecting"
        }
        if (st === "refreshing") {
            return "pickingUp"
        }
        if (st === "switching_source") {
            return manualSwitch ? "changingPicture" : "anotherPicture"
        }
        if (st === "loading" || st === "buffering") {
            if (step !== "") {
                return step
            }
            return pictureSeen ? "watching" : "starting"
        }
        if (st === "playing" || st === "paused") {
            return "watching"
        }
        return "starting"
    }
    // The controller's first try of a reconnect, from its wait ("reconnecting") through the reload
    // that follows ("loading", "buffering" with the step still "connecting"), until it has lasted
    // `quietMs`. The try's number is read here, not kept: the controller counts it up before it
    // turns "reconnecting", and counts from 1 again after a playback that ran steady and after a
    // change of picture; only the first is a playback that was playing (`quietAllowed`). A second
    // try is never quiet, so the card shows at once.
    function quietNow() {
        var c = controller
        if (quietOver || !quietAllowed || !c || Number(c.reconnectAttempt) !== 1) {
            return false
        }
        var st = controllerState
        return st === "reconnecting" || ((st === "loading" || st === "buffering") && step === "connecting")
    }
    // An end the controller reached after trying, or a stream that is gone: the stopped panel.
    readonly property var stoppedCodes: ["", "LIVE_FAILOVER_EXHAUSTED", "LIVE_SESSION_EXPIRED", "LIVE_SESSION_NOT_FOUND",
                                         "LIVE_STREAM_UNAVAILABLE", "LIVE_STREAM_EXPIRED"]
    // Why the stopped panel shows, for its line: "byYou" after the person's own "Stop trying";
    // "ranOut" when trying ran out or the stream is gone (a stopped code the controller gave);
    // "unexplained" for an end the app cannot explain (a reason it does not know, an idle after a
    // playback held).
    function stopReasonOf() {
        if (stoppedByYou) {
            return "byYou"
        }
        var reason = controller ? String(controller.closedReason || "") : ""
        var code = failure.code
        if (reason === "" && shownStateOf() === "unavailable" && code !== "" && stoppedCodes.indexOf(code) >= 0) {
            return "ranOut"
        }
        return "unexplained"
    }

    // ---- starting ----

    function begin() {
        if (ownStart || hasLeft || !surface || !controller) {
            return
        }
        applyVolume()
        if (!controller.attachPlayer(surface)) {
            cannotStart("LIVE_CLIENT_PLAYER_UNAVAILABLE")
            return
        }
        startOwn()
    }
    // A start that cannot be made: the failure panel says so, once, and nothing is asked of the
    // controller. Nothing tries it again: the same ids or the same surface would fail the same way.
    function cannotStart(code) {
        if (ownStart || hasLeft) {
            return
        }
        localFailure = String(code || "") !== "" ? String(code) : "LIVE_CLIENT_PLAYER_UNAVAILABLE"
        ownStart = true
    }
    function startOwn() {
        if (hasLeft || !controller) {
            return
        }
        held = emptyHeld()
        techRows = []
        step = ""
        manualSwitch = false
        stoppedByYou = false
        accountAsked = false
        pictureSeen = false
        stallShown = false
        quietOver = false
        quietAllowed = false
        quietTimer.stop()
        scrubTarget = -1
        scrubFrom = -1
        pictureNote = ""
        localFailure = ""
        startFailure = null
        insideRefusal = null
        audioApplied = false
        subtitleApplied = false
        audioList.clear()
        subtitleList.clear()
        pictureList.clear()
        if (!started) {
            // Decided once, at the first start: a playback begun before its listed end keeps
            // that end when it is tried again later, also past the end.
            var listed = msOf(listedEnd)
            replay = listed >= 0 && clock() >= listed
        }
        inStart = true
        ownStart = true
        started = true
        controller.start(providerId, itemKey, streamOptionKey, programmeTitle, endGiven())
        inStart = false
        // The Live client can refuse the create inside the controller's call, before the
        // controller keeps its number; the controller then never hears it and would wait for
        // ever. Such a refusal ends here as the controller's own would: its panel, and nothing
        // held (no playback was made, so no end is sent).
        var refusal = insideRefusal
        insideRefusal = null
        if (refusal !== null && controllerState === "creating_session") {
            startFailure = refusal
            controller.routeExited()
        }
        now = clock()
        armEnd()
    }
    // A failure the Live client told while the controller's start was under way: only a create's
    // (the endpoint of a create, never an end's) is kept, copied, for startOwn.
    function heardInsideStart(endpoint, error) {
        if (!inStart || String(endpoint || "") !== "/api/v1/live/sessions") {
            return
        }
        var given = error !== null && error !== undefined && typeof error === "object" ? error : ({})
        var message = String(given.message || "")
        // As `failure` reads the controller's: a code counts only with its message.
        var code = message !== "" ? String(given.code || "") : ""
        insideRefusal = { code: code, message: message, retryable: given.retryable === true,
                          serverWords: text.serverWords(code, message) }
    }
    // A one-shot timer for the time left until the listed end, while a playback with a listed end
    // still to come is under way (never for a replay). A Timer's interval is an int of
    // milliseconds, so an end more than about 24 days away waits for none: the minute's timer is
    // there long before it.
    function armEnd() {
        endTimer.stop()
        if (!started || hasLeft || replay || listedEndMs < 0) {
            return
        }
        var left = listedEndMs - clock()
        if (!(left > 0) || left > 2147483000) {
            return
        }
        endTimer.interval = Math.ceil(left)
        endTimer.start()
    }
    // The end the controller is given: the listed end plus three hours, so a match that runs
    // late plays on; null when the programme has no end, or for a replay (a break then is tried
    // again, never taken for the programme's end).
    function endGiven() {
        var ms = msOf(listedEnd)
        return ms < 0 || replay ? null : new Date(ms + 3 * 3600 * 1000)
    }
    function msOf(value) {
        var ms = -1
        if (typeof value === "number") {
            ms = value
        } else if (value !== null && value !== undefined && typeof value === "object" && typeof value.getTime === "function") {
            ms = value.getTime()
        } else if (typeof value === "string" && value.trim() !== "") {
            ms = Date.parse(value)
        }
        return typeof ms === "number" && isFinite(ms) && ms >= 0 ? ms : -1
    }
    function clock() {
        return clockMs >= 0 ? clockMs : Date.now()
    }
    function emptyHeld() {
        return { sessionId: "", deliveryMode: "", egressMode: "", sourceLabel: "", sourceQuality: "" }
    }
    function applyVolume() {
        if (surface && typeof surface.setPropertyAsync === "function") {
            surface.setPropertyAsync("volume", volume)
            surface.setPropertyAsync("mute", muted)
        }
    }

    // ---- what the controller tells ----

    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onStateChanged() { root.heardState() }
        function onSessionChanged() { root.heardSession() }
        function onEgressChanged() { root.heardSession() }
        function onPlaybackLoadRequested() { root.heardLoad() }
        function onErrorChanged() { root.heardError() }
    }
    Connections {
        target: root.liveClient
        ignoreUnknownSignals: true
        function onRequestFailed(requestId, generation, endpoint, error) {
            root.heardInsideStart(endpoint, error)
        }
    }
    Connections {
        target: root.client
        ignoreUnknownSignals: true
        function onExtensionAccountSetupCompleted(extensionId, instanceId, setupId) {
            root.heardAccountSetUp(extensionId, instanceId, setupId)
        }
    }

    // Writes only the step, the person's change of picture and its note; it decides nothing
    // shown by itself, so the passing "idle" inside a failure does no harm.
    function heardState() {
        var st = controllerState
        now = clock()
        if (st === "reconnecting") {
            // The first try's 2 s are counted from its start; a second try ends them.
            if (Number(controller.reconnectAttempt) === 1 && quietAllowed) {
                if (step !== "connecting" && !quietOver) {
                    quietTimer.restart()
                }
            } else {
                quietTimer.stop()
            }
            step = "connecting"
        } else if (st === "refreshing") {
            if (manualSwitch && lastState === "switching_source") {
                pictureNote = text.pictureRefused
            }
            step = "pickingUp"
            quietAllowed = false
        } else if (st === "switching_source") {
            step = manualSwitch ? "changingPicture" : "anotherPicture"
            quietAllowed = false
        } else if (st !== "loading" && st !== "buffering" && st !== "creating_session") {
            step = ""
            manualSwitch = false
        }
        // The reconnect is over (played again, or another road taken): the next one starts quiet.
        if (step !== "connecting") {
            quietTimer.stop()
            quietOver = false
        }
        if (st !== lastState) {
            idleAfter = st === "idle" ? lastState : ""
        }
        lastState = st
        if (st !== "idle") {
            failureFresh = false
        }
    }
    // A failure told (with its message: a refused choice leaves only a code). The idle that
    // follows within the same call is the passing one; the mark goes with the call, at the latest.
    function heardError() {
        if (controller && String(controller.failureMessage || "") !== "") {
            failureFresh = true
            Qt.callLater(root.failureHeard)
        }
    }
    function failureHeard() {
        failureFresh = false
    }
    // A copy of what plays, taken only while the controller holds a playback number: a close
    // empties everything before it tells, and that leaves the copy as it was.
    function heardSession() {
        var c = controller
        if (!ownStart || !c) {
            return
        }
        var id = String(c.sessionId || "")
        if (id === "") {
            return
        }
        var next = { sessionId: id, deliveryMode: String(c.deliveryMode || ""), egressMode: String(c.egressMode || ""),
                     sourceLabel: String(c.selectedSourceLabel || ""), sourceQuality: String(c.selectedSourceQuality || "") }
        if (JSON.stringify(next) !== JSON.stringify(held)) {
            held = next
        }
        var sources = c.availableSources
        var count = sources && typeof sources.length === "number" ? sources.length : 0
        var selected = String(c.selectedSourceKey || "")
        var rows = []
        for (var i = 0; i < count; ++i) {
            var source = sources[i] || {}
            rows.push({ id: String(i), words: text.pictureWords(source.label, source.quality, i),
                        chosen: selected !== "" && String(source.sourceKey || "") === selected })
        }
        pictureList.setItems(rows)
    }
    // A new load: the remembered tracks are applied once more, and the kept volume set again.
    function heardLoad() {
        audioApplied = false
        subtitleApplied = false
        applyVolume()
    }
    function heardAccountSetUp(extensionId, instanceId, setupId) {
        if (hasLeft || view !== "account" || extensionId === "" || String(extensionId || "") !== root.extensionId) {
            return
        }
        if (root.instanceId !== "" && String(instanceId || "") !== root.instanceId) {
            return
        }
        var id = String(setupId || "")
        if (id === retriedSetupId) {
            return
        }
        retriedSetupId = id
        accountConnected()
        accountRetryTimer.restart()
    }

    // ---- the feed: what mpv shows, told to the controller every half second ----

    function read(name, fallback) {
        if (!surface || typeof surface.getProperty !== "function") {
            return fallback
        }
        var value = surface.getProperty(name)
        return value === undefined || value === null ? fallback : value
    }
    function finiteNumber(value) {
        return typeof value === "number" && isFinite(value) ? value : null
    }
    // mpv's track id or choice as text; anything that is not a text or a number (an answer mpv
    // could not give) is "".
    function plainText(value) {
        return typeof value === "string" ? value : typeof value === "number" ? String(value) : ""
    }
    function trackLabel(track) {
        var parts = []
        var language = track.lang || (track.metadata ? track.metadata.language : "")
        var title = track.title || (track.metadata ? (track.metadata.title || track.metadata.comment) : "")
        if (language) {
            parts.push(String(language).toUpperCase())
        }
        if (title) {
            parts.push(String(title))
        }
        return parts.length > 0 ? parts.join(" / ") : "Track " + String(track.id)
    }
    function tracksOfType(trackList, type) {
        var result = []
        if (!trackList || typeof trackList !== "object" || typeof trackList.length !== "number") {
            return result
        }
        for (var i = 0; i < trackList.length; ++i) {
            var track = trackList[i]
            if (!track || String(track.type || "") !== type) {
                continue
            }
            result.push({ id: String(track.id), label: trackLabel(track), language: String(track.lang || ""),
                          title: String(track.title || ""), selected: track.selected === true })
        }
        return result
    }
    // The tracks as the menu words them: the language and the title mpv gives, else the stream's
    // own (its metadata), as the film player reads them. Only for the menu's words; the controller
    // is told mpv's own values (tracksOfType).
    function namedTracksOf(trackList, type) {
        var result = []
        if (!trackList || typeof trackList !== "object" || typeof trackList.length !== "number") {
            return result
        }
        for (var i = 0; i < trackList.length; ++i) {
            var track = trackList[i]
            if (!track || String(track.type || "") !== type) {
                continue
            }
            var meta = track.metadata || {}
            result.push({ id: String(track.id), language: String(track.lang || meta.language || ""),
                          title: String(track.title || meta.comment || meta.title || ""),
                          selected: track.selected === true })
        }
        return result
    }
    function sample() {
        var c = controller
        if (!surface || !c || hasLeft) {
            return
        }
        var position = finiteNumber(read("time-pos", null))
        var duration = finiteNumber(read("duration", null))
        var cacheTime = finiteNumber(read("demuxer-cache-time", null))
        var distance = 0
        if (position !== null && cacheTime !== null && cacheTime >= position) {
            distance = cacheTime - position
        } else if (position !== null && duration !== null && duration >= position) {
            distance = duration - position
        }
        var tracks = read("track-list", [])
        var audio = tracksOfType(tracks, "audio")
        var subtitles = tracksOfType(tracks, "sub")
        if (read("vo-configured", false) === true || (position !== null && position > 0)) {
            pictureSeen = true
            if (step === "") {
                quietAllowed = true
            }
        }
        c.observeMpv({
            "coreIdle": read("core-idle", false) === true,
            "pausedForCache": read("paused-for-cache", false) === true,
            "paused": read("pause", false) === true,
            "playbackPositionSeconds": position,
            "distanceFromLiveEdgeSeconds": Math.max(0, distance),
            "audioTracks": audio,
            "subtitleTracks": subtitles,
            "audioTrackId": plainText(read("aid", "")),
            "subtitleTrackId": plainText(read("sid", ""))
        })
        applyTrackPreferences(audio, subtitles)
        // While mpv opens the file again it holds no track at all (not even the picture's): the
        // menu keeps its rows until the tracks are read again.
        var trackCount = tracks && typeof tracks === "object" && typeof tracks.length === "number" ? tracks.length : 0
        if (trackCount > 0) {
            feedTracks(namedTracksOf(tracks, "audio"), namedTracksOf(tracks, "sub"))
        }
        // The handle is let go once a sample shows the picture at the place asked for: within 2 s
        // of it, and nearer to it than to the place the move started from, so that a small move
        // is not taken as done by a picture that has not moved yet.
        var off = Math.abs(scrubPosition - scrubTarget)
        if (scrubTarget >= 0 && off <= 2 && (scrubFrom < 0 || off < Math.abs(scrubPosition - scrubFrom))) {
            scrubTarget = -1
            scrubFrom = -1
            targetTimer.stop()
        }
    }
    function feedTracks(audio, subtitles) {
        var audioRowsWanted = []
        for (var i = 0; i < audio.length; ++i) {
            audioRowsWanted.push({ id: String(i), track: audio[i].id, words: text.trackWords(audio[i], audio),
                                   chosen: audio[i].selected })
        }
        audioList.setItems(audioRowsWanted)
        var anyChosen = false
        var subtitleRowsWanted = []
        for (var j = 0; j < subtitles.length; ++j) {
            anyChosen = anyChosen || subtitles[j].selected
            subtitleRowsWanted.push({ id: String(j + 1), track: subtitles[j].id,
                                      words: text.trackWords(subtitles[j], subtitles), chosen: subtitles[j].selected })
        }
        subtitleList.setItems([{ id: "0", track: "no", words: text.offWords, chosen: !anyChosen }].concat(subtitleRowsWanted))
    }
    function matchingTrack(preference, tracks) {
        if (!preference || !preference.trackId || !tracks) {
            return null
        }
        var language = String(preference.language || "").toLowerCase().replace(/_/g, "-")
        var title = String(preference.title || "").toLowerCase()
        var semanticMatches = []
        for (var i = 0; i < tracks.length; ++i) {
            var track = tracks[i]
            var trackLanguage = String(track.language || "").toLowerCase().replace(/_/g, "-")
            var trackTitle = String(track.title || "").toLowerCase()
            if (language && trackLanguage !== language) {
                continue
            }
            if (title && trackTitle !== title) {
                continue
            }
            if (language || title) {
                semanticMatches.push(track)
            }
        }
        if (semanticMatches.length === 1) {
            return semanticMatches[0]
        }
        if (semanticMatches.length > 1) {
            for (var m = 0; m < semanticMatches.length; ++m) {
                if (String(semanticMatches[m].id) === String(preference.trackId)) {
                    return semanticMatches[m]
                }
            }
            return null
        }
        if (language || title) {
            return null
        }
        for (var j = 0; j < tracks.length; ++j) {
            if (String(tracks[j].id) === String(preference.trackId)) {
                return tracks[j]
            }
        }
        return null
    }
    // The tracks the server remembers for this person and add-on, once per load.
    function applyTrackPreferences(audio, subtitles) {
        var c = controller
        if (!audioApplied && audio.length > 0) {
            var preferredAudio = matchingTrack(c.preferredAudioTrack, audio)
            audioApplied = true
            if (preferredAudio) {
                selectTrack("audio", "aid", preferredAudio.id)
            }
        }
        if (!subtitleApplied) {
            var preference = c.preferredSubtitleTrack
            if (preference && String(preference.trackId) === "no") {
                subtitleApplied = true
                selectTrack("subtitle", "sid", "no")
            } else if (subtitles.length > 0) {
                var preferredSubtitle = matchingTrack(preference, subtitles)
                subtitleApplied = true
                if (preferredSubtitle) {
                    selectTrack("subtitle", "sid", preferredSubtitle.id)
                }
            }
        }
    }
    function selectTrack(type, propertyName, trackId) {
        if (!surface || typeof surface.setPropertyAsync !== "function" || !controller) {
            return
        }
        surface.setPropertyAsync(propertyName, String(trackId))
        controller.selectTrack(type, String(trackId))
    }

    // ---- the person's acts ----

    // A start that could not be made has no "Try again" (cannotStart): it is never tried again.
    function tryAgain() {
        if (hasLeft || view !== "failed" || !controller || localFailure !== "") {
            return
        }
        if (!text.liveText.reasonOf(shownFailure, "play").canRetry) {
            return
        }
        startOwn()
    }
    function tryNow() {
        if (view === "connecting" && controllerState === "reconnecting") {
            controller.retryRecoveryNow()
        }
    }
    // The controller's own cancel works only while it recovers; in the reload that follows a
    // reconnect it does nothing, so there the playback is ended as a leave would.
    function stopTrying() {
        if (hasLeft || ["connecting", "pickingUp", "anotherPicture", "changingPicture"].indexOf(view) < 0) {
            return
        }
        stoppedByYou = true
        var st = controllerState
        if (st === "reconnecting" || st === "refreshing" || st === "switching_source") {
            controller.cancelRecovery()
        } else {
            controller.routeExited()
        }
    }
    // Ends the playback once, never with stop(): the server is told the person left.
    function leave() {
        if (hasLeft) {
            return
        }
        leftView = view
        leftPanel = panel
        hasLeft = true
        sampleTimer.stop()
        stallTimer.stop()
        quietTimer.stop()
        accountRetryTimer.stop()
        targetTimer.stop()
        endTimer.stop()
        // At the page's destruction the controller may be going too (a test's own); the app's
        // lives as long as the app.
        if (controller && typeof controller.routeExited === "function") {
            controller.routeExited()
        }
    }
    function togglePause() {
        if (!pausable || view !== "watching" || !surface) {
            return
        }
        surface.setPropertyAsync("pause", !paused)
    }
    function goLive() {
        if (!pausable || !surface) {
            return
        }
        surface.commandAsync(["seek", 100, "absolute-percent", "exact"])
        surface.setPropertyAsync("pause", false)
        scrubTarget = -1
        scrubFrom = -1
        targetTimer.stop()
    }
    // One move for one let-go of the handle. mpv adds a move to one still on its way, so every
    // move is reckoned from the place last asked for while one is on its way (the handle's
    // target), else from where the picture is at this moment, which the controller works out. A
    // move of nothing sends nothing and keeps the handle at the place asked for.
    function seekToWindow(seconds) {
        if (!rewind || !surface || !controller) {
            return
        }
        var wanted = Number(controller.clampWindowPosition(seconds))
        if (!isFinite(wanted)) {
            return
        }
        var delta = scrubTarget >= 0 ? wanted - scrubTarget : Number(controller.seekDeltaForWindowPosition(seconds))
        if (!isFinite(delta)) {
            return
        }
        scrubTarget = wanted
        scrubFrom = scrubPosition
        targetTimer.restart()
        if (delta !== 0) {
            surface.commandAsync(["seek", delta, "relative", "exact"])
        }
    }
    // Left and Right: from where the handle was let go when a move is still on its way.
    function stepBy(seconds) {
        if (!rewind) {
            return
        }
        seekToWindow((scrubTarget >= 0 ? scrubTarget : scrubPosition) + Number(seconds))
    }
    function setVolume(value) {
        var level = Math.round(Number(value))
        if (isNaN(level) || !settings) {
            return
        }
        level = Math.max(0, Math.min(100, level))
        settings.playbackVolume = level
        if (surface) {
            surface.setPropertyAsync("volume", level)
        }
        // Moving the volume while muted means the person wants to hear it.
        if (muted) {
            setMuted(false)
        }
    }
    function setMuted(on) {
        if (!settings) {
            return
        }
        settings.playbackMuted = on === true
        if (surface) {
            surface.setPropertyAsync("mute", on === true)
        }
    }
    function toggleMute() {
        setMuted(!muted)
    }
    // The row's track is mpv's id of the track in that place now.
    function chooseAudio(index) {
        var row = audioList.get(index)
        if (row && row.track !== undefined && String(row.track) !== "") {
            selectTrack("audio", "aid", String(row.track))
        }
    }
    function chooseSubtitle(index) {
        var row = subtitleList.get(index)
        if (row && row.track !== undefined && String(row.track) !== "") {
            selectTrack("subtitle", "sid", String(row.track))
        }
    }
    // The picture's key is read at the press: the one in a row would be an older seal.
    function choosePicture(index) {
        if (hasLeft || view !== "watching" || !controller) {
            return
        }
        var sources = controller.availableSources
        var count = sources && typeof sources.length === "number" ? sources.length : 0
        if (!(index >= 0 && index < count)) {
            return
        }
        var source = sources[index]
        var key = source ? String(source.sourceKey || "") : ""
        if (key === "" || key === String(controller.selectedSourceKey || "")) {
            return
        }
        manualSwitch = true
        pictureNote = ""
        controller.switchSource(key)
    }
    function menuClosed() {
        pictureNote = ""
    }
    function connectAccount() {
        if (hasLeft || view !== "account" || !canConnect) {
            return
        }
        accountAsked = true
        accountPageWanted(extensionId, instanceId)
    }
    // The player is on top again. After the add-on's page, which can connect the account without
    // telling (its fields typed by hand), the player tries once; this is also the try for an
    // account connected while the player lay under other pages.
    function returned() {
        if (!hasLeft && accountAsked && view === "account") {
            accountRetryTimer.restart()
        }
    }
    function technicalText() {
        return text.technicalText(techRows)
    }

    // ---- timers ----

    Timer {
        id: sampleTimer
        objectName: "liveObservationTimer"
        interval: root.sampleMs
        repeat: true
        running: !root.hasLeft && root.surface !== null && root.surface !== undefined
                 && ["creating_session", "loading", "playing", "buffering", "paused", "reconnecting", "refreshing",
                     "switching_source"].indexOf(root.controllerState) >= 0
        onTriggered: root.sample()
    }
    Timer {
        id: stallTimer
        objectName: "liveStallTimer"
        interval: root.stallMs
        onTriggered: root.stallShown = root.stalling
    }
    Timer {
        id: quietTimer
        objectName: "liveReconnectQuietTimer"
        interval: root.quietMs
        onTriggered: root.quietOver = true
    }
    Timer {
        id: accountRetryTimer
        objectName: "liveAccountRetryTimer"
        interval: root.accountRetryMs
        // Only while the player is on top (active): under other pages the stream would start
        // unseen; returned() tries once it is on top again.
        onTriggered: {
            if (!root.hasLeft && root.active && root.view === "account") {
                root.startOwn()
            }
        }
    }
    Timer {
        id: targetTimer
        objectName: "liveSeekTargetTimer"
        interval: root.targetMs
        onTriggered: root.scrubTarget = -1
    }
    Timer {
        id: minuteTimer
        objectName: "liveMinuteTimer"
        interval: 60000
        repeat: true
        running: root.active && !root.hasLeft
        onTriggered: root.now = root.clock()
    }
    // Reads the clock at the listed end; fired a moment early, it waits for the rest.
    Timer {
        id: endTimer
        objectName: "liveEndTimer"
        repeat: false
        onTriggered: {
            root.now = root.clock()
            root.armEnd()
        }
    }
}
