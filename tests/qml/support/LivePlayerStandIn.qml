import QtQuick

// A stand-in for livePlayerController in the tests of the rebuilt Live player, written from
// src/backend/LivePlayerController.h/.cpp line by line, as that controller is with its one
// addition: closedReason, the word for a playback the controller closed by itself. The surface
// it drives is the test's support/MpvDouble.qml (any object with getProperty, setPropertyAsync
// and commandAsync). Each answer of the server is the test's, given with the helpers below.
//
// What it imitates, by the C++ function each part follows:
//   - The face: the 26 properties, read-only to a page (a write from outside fails, as on the
//     C++ face; the values live in the inner object). The C++'s signals, every one with no
//     argument but playbackLoadRequested(url): stateChanged (only when the state differs,
//     setState), sessionChanged, liveWindowChanged, observationChanged, recoveryChanged,
//     egressChanged, errorChanged, playbackCleared and closedReasonChanged (only when the word
//     differs). Every one of the others is told wherever the C++ tells it, changed or not:
//     sessionChanged after every heartbeat answer (applied as handleDetail does) and at every
//     close; observationChanged at every observeMpv while a playback is held and at every close.
//   - errorCode, failureMessage and failureRetryable share errorChanged, as on the C++: the three
//     take their new values together, only when it is told, and a binding that reads any one of
//     them is evaluated again at every errorChanged, also when only the code changed (a refused
//     choice) or nothing did.
//   - Lists and maps (availableSources, preferredAudioTrack, preferredSubtitleTrack,
//     audioTracks, subtitleTracks) come out as the C++ hands them to QML on Qt 6.9: a list fails
//     Array.isArray, an item read twice is two objects, a write into one is lost, and a value
//     kept from the property reads the newest answer (a window onto the controller's own copy,
//     not a snapshot). The face holds a new list at each signal that tells of it, so after a
//     heartbeat availableSources is a new list, with keys the server sealed anew (unless the
//     test says sameKeys).
//   - recovering is worked out as recovering() does (the recovery and reconcile actions, the
//     reconnect timer, the three recovery states), but only when recoveryChanged is told: a
//     binding on it goes stale exactly where the C++'s does (after a reconnect's reload it still
//     reads true while the state is "loading"). recoveringNow() is the fresh value, for tests.
//   - statusText is there, as statusText() words it, read only when the state changes. Never to
//     be used by a page.
//   - start: closedReason emptied, then closeSession(false), a new generation, the title cut to
//     256, the expected end read as QVariant::toDateTime reads it (a Date, or an ISO text; a
//     number, null, "" or any other text is no end), the ids and a fresh idempotency key kept,
//     code, message and retryable emptied with errorChanged, no surface: fail
//     LIVE_CLIENT_PLAYER_UNAVAILABLE; else the kept ends sent, "creating_session", the create.
//   - stop (closeSession(true), "ended"), routeExited (closeSession(false), "idle"), both
//     emptying closedReason first. cancelRecovery only while recoveringNow(): closedReason
//     emptied, closeSession(false), "unavailable"; code and message untouched.
//     retryRecoveryNow only while the reconnect timer runs.
//   - observeMpv: the C++'s reading of every key (coreIdle, pausedForCache, paused,
//     playbackPositionSeconds, distanceFromLiveEdgeSeconds, the two track lists bounded as
//     boundedTrackList does, the two track ids, error, eofReached), the stall flag, the stall and
//     stable timers, and the state; nothing at all while no playback is held.
//   - selectTrack and switchSource: a choice not in the controller's list as held now (a key of
//     an older answer, the picture playing, a key that is not 16 to 2048 safe characters) is
//     refused: errorCode LIVE_CLIENT_INVALID_REQUEST, errorChanged, the message untouched, and
//     nothing but the next start clears it. A good track choice sends a heartbeat; a good change
//     of picture is a manual failover ("switching_source").
//   - clampWindowPosition and seekDeltaForWindowPosition: the C++'s arithmetic.
//   - The orders of the closes: fail = setFailure (errorChanged while every value is still
//     held), closeSession (the end sent, then clearPlaybackSecrets: recoveryChanged, the
//     requests out cancelled, mpv told "stop", every value emptied, then playbackCleared,
//     egressChanged, sessionChanged, liveWindowChanged, observationChanged), "idle", then
//     "failed". finishRecoveryFailure the same with one more recoveryChanged and "unavailable".
//     A terminal heartbeat answer: closedReason "serverEnded", the values cleared without an end,
//     then "ended" or "unavailable".
//   - closedReason, set before the state changes: "programmeEnded" for an end of file or a stall
//     within 30 s of the expected end; "serverEnded" for a heartbeat answer that says the
//     playback is over; "signInChanged" when the sign-in, the server, the profile or the
//     person's rights change while a playback is held (contextChanged), told before anything of
//     that change is cancelled, and set by a request the client's cancelAll cancels before its
//     failure is told; a recovery or a reading again so cancelled ends as finishRecoveryFailure
//     (LIVE_CLIENT_CANCELLED, "unavailable") and asks nothing more, any other request takes the
//     road of handleFailure. The handler of signInEnding does nothing at all when no playback is held
//     (a failure or an end on show stays); the handler of authContextInvalidated closes whatever
//     it finds, so a failure on show goes to "idle" at a full change, with no reason of its own.
//     The roads of contextChanged are the orders the C++ tests record: a sign-out's answer or a
//     forgotten sign-in (signInEnding, cancelAll, signInEnding, cancelAll,
//     authContextInvalidated), a change of rights or profile (signInEnding, cancelAll,
//     authContextInvalidated), and a sign-out asked for (signInEnding alone).
//   - The surface, as MpvItem: prepareLivePlayback (clearLivePlayback first, the delivery, the
//     pass as an Authorization header, the cache settings), loadLiveUrl (["loadfile", url,
//     "replace"]) and clearLivePlayback (["stop"] when the live profile was on, the header
//     emptied). mpv's file events reach the controller only while the live profile is on.
//   - The recovery: reconnects with the waits of reconnectDelaysMs (attempts 1 to 5), then one
//     refresh per picture, then at most two failovers by itself; a refused refresh reads the
//     playback again and fails over; a network fault of a refresh replays the create; a refused
//     manual change of picture replays the create ("refreshing") and the old picture comes back;
//     LIVE_ACCOUNT_REQUIRED, LIVE_FAILOVER_EXHAUSTED, LIVE_SESSION_EXPIRED and
//     LIVE_SESSION_NOT_FOUND end it. LIVE_CLEANUP_INCOMPLETE ("still clearing up") and
//     LIVE_CLIENT_UNKNOWN_ANSWER (an answer the client does not understand) take the roads of
//     LIVE_CLIENT_NETWORK at all three places; only their codes and words are their own.
//   - The codes it hears: only those of the client's closed list (LiveTypes) and the client's
//     own LIVE_CLIENT_ codes. A code the server sends that the client does not know reaches the
//     controller as LIVE_CLIENT_UNKNOWN_ANSWER, marked worth trying again; give that. A failure
//     given with any other code is refused: its helper returns false and nothing is told.
//   - Ends: every end is sent at once and kept until its own answer (at most eight kept); a
//     second end is never dropped while a first is out; the kept ends go at the next start.
//   - A refusal told inside the call that sends a request (refuseInside, off by default): the
//     Live client can refuse a request before the call returns its number (a full line of
//     requests waiting for a renewed sign-in, or a server address it cannot use). While it is
//     set, every one of the player's own requests (a start, a heartbeat, a renewal, a move to
//     another picture, a read of the playback, a replayed start; never an end) is refused so: it
//     is told first on liveClient.requestFailed with its number, generation and endpoint, as the
//     app's Live client tells it to everyone who listens; the controller keeps the refusal for
//     that number and, at the very end of the sending function (after its own last lines: for a
//     replayed start after "refreshing" and recoveryChanged), handles it exactly as the same
//     refusal told later. So a start, a track choice, a change of picture, "Try now" and the
//     player's own look at the stream end before their call returns, with the signals, their
//     order and their values of a refusal told one turn later. No answer or later failure ever
//     comes for such a number.
// What it does NOT imitate:
//   - The server: every answer is the test's. A request is noted in `requests` ({ id, kind,
//     generation, status, ... }); kinds "create", "heartbeat", "refresh", "failover", "session",
//     "end".
//   - Real time: no timer runs by itself. The test fires them: heartbeatFires, stallFires,
//     reconnectFires, countdownTick, stableFires. The wait before a reconnect is the test's
//     (reconnectDelaysMs), not drawn from the playback's number. nowMs, when set, is the clock.
//   - The network's time limits, and the kept ends on disk beyond the list keptEnds().
//   - The server and the account sign-in an end belongs to: the C++ sends an end only to the
//     server and under the account sign-in the playback was opened with (else it is only kept),
//     and sends kept ends again only to those; here every end goes.
//   - An end refused inside the call that sends it: every end goes here, also while refuseInside
//     is set. The C++ keeps such an end on its own road, telling nothing, and sends it again at
//     the next start.
//   - The Live client's own cancellations of the player's numbers (requestCancelled for a number
//     the player already let go of) are not told; the player ignores them in the C++ too.
//   - A property read twice gives the same object here; the real one gives a fresh one each
//     time. Never find a value again by identity.
//   - Each property here also has its own change signal (sessionIdChanged,
//     availableSourcesChanged…) that the real one does not have. Outside the failure's three, a
//     plain value tells of its change at once, where the C++ tells it with its group's signal a
//     moment later (sessionId, revision, playbackUrl, deliveryMode and the picture's at
//     sessionChanged; egressMode at egressChanged; seekable and windowSeconds at
//     liveWindowChanged; distanceFromLiveEdge and buffering at observationChanged;
//     reconnectAttempt and reconnectSecondsRemaining at recoveryChanged). Listen to the C++'s
//     signals named above.
//   - While the failure's three take their new values at one telling, they do so one after
//     another: a binding that reads two of them may be evaluated once with one still old, and is
//     then evaluated again with all three new, before errorChanged is told.
//   - `calls`, `requests` and the functions under "for tests" are not on the C++ face: a page
//     must never read or call them.
QtObject {
    id: root

    // ---- what a test sets ----
    property bool refuseSurface: false          // attachPlayer says no, as for an item that is not an MpvItem
    property double nowMs: -1                    // the clock, when set
    property string serverBaseUrl: "https://server.example"
    property var reconnectDelaysMs: [1000, 2000, 4000, 8000, 15000]
    // null (off), or the error map with which every one of the player's own requests (not an
    // end) is refused inside the call that sends it, as by a full line of requests waiting for a
    // renewed sign-in or a server address the client cannot use.
    property var refuseInside: null
    // The Live client's one signal the refusal above is told on.
    readonly property QtObject liveClient: QtObject {
        signal requestFailed(double requestId, double generation, string endpoint, var error)
    }

    // ---- the C++ face, read-only ----
    readonly property string state: d.state
    readonly property string sessionId: d.sessionId
    readonly property double revision: d.revision
    readonly property string playbackUrl: d.playbackUrl
    readonly property string deliveryMode: d.deliveryMode
    readonly property string egressMode: d.egressMode
    readonly property bool seekable: d.seekable
    readonly property int windowSeconds: d.windowSeconds
    readonly property double distanceFromLiveEdge: d.distance
    readonly property bool buffering: d.buffering
    readonly property bool recovering: d.recoveringTold
    readonly property int reconnectAttempt: d.reconnectAttempt
    readonly property int reconnectSecondsRemaining: d.reconnectSeconds
    readonly property string selectedSourceLabel: d.sourceLabel
    readonly property string selectedSourceKey: d.sourceKey
    readonly property string selectedSourceQuality: d.sourceQuality
    readonly property var availableSources: { d.sessionTold; return root.windowOn("availableSources") }
    readonly property var preferredAudioTrack: { d.sessionTold; return root.windowOn("preferredAudioTrack") }
    readonly property var preferredSubtitleTrack: { d.sessionTold; return root.windowOn("preferredSubtitleTrack") }
    readonly property var audioTracks: { d.observationTold; return root.windowOn("audioTracks") }
    readonly property var subtitleTracks: { d.observationTold; return root.windowOn("subtitleTracks") }
    // The three of the failure change together, only when errorChanged is told (tellError).
    readonly property string errorCode: { d.errorTold; return d.m.errorCode }
    readonly property string failureMessage: { d.errorTold; return d.m.failureMessage }
    readonly property bool failureRetryable: { d.errorTold; return d.m.failureRetryable }
    readonly property string statusText: d.statusTold
    readonly property string closedReason: d.closedReason

    // ---- the C++'s signals (stateChanged and closedReasonChanged come with their properties) ----
    signal sessionChanged()
    signal liveWindowChanged()
    signal observationChanged()
    signal recoveryChanged()
    signal egressChanged()
    signal errorChanged()
    signal playbackLoadRequested(url url)
    signal playbackCleared()

    // For tests only: every call of the face, { name, args }, and every request to the server.
    property var calls: []
    property var requests: []

    // The controller's own values. Never touched from outside.
    readonly property QtObject inner: QtObject {
        id: d
        property string state: "idle"
        property string statusTold: ""
        property string sessionId: ""
        property double revision: 0
        property string playbackUrl: ""
        property string deliveryMode: ""
        property string egressMode: ""
        property bool seekable: false
        property int windowSeconds: 0
        property double distance: 0
        property bool buffering: false
        property bool recoveringTold: false
        property int reconnectAttempt: 0
        property int reconnectSeconds: 0
        property string sourceKey: ""
        property string sourceLabel: ""
        property string sourceQuality: ""
        property int errorTold: 0
        property string closedReason: ""
        property int sessionTold: 0
        property int observationTold: 0
        property var target: null
        // The lists and maps, plain; the face lends windows onto them.
        property var raw: ({ availableSources: [], preferredAudioTrack: {}, preferredSubtitleTrack: {},
                             audioTracks: [], subtitleTracks: [] })
        // The private members, plain: nothing is told when they change.
        property var m: ({
            generation: 0, lastRequest: 100, createRequest: 0, controlRequest: 0, recoveryRequest: 0,
            reconcileRequest: 0, endRequests: ({}), keptEnds: [], recoveryAction: "none", reconcileAction: "none",
            title: "", expectedEndMs: -1, providerId: "", itemKey: "", streamOptionKey: "", idempotencyKey: "",
            pendingRecoveryReason: "", failoverAttempts: 0, refreshAttemptedForSource: false, lowLatency: false,
            mpvFileLoaded: false, playbackPositionValid: false, lastPlaybackPosition: 0, sessionToken: "",
            heartbeatRunning: false, heartbeatIntervalMs: 0, stallRunning: false, reconnectRunning: false,
            countdownRunning: false, stableRunning: false, activeTarget: null,
            audioTrackId: "", audioTrackLanguage: "", audioTrackTitle: "",
            subtitleTrackId: "", subtitleTrackLanguage: "", subtitleTrackTitle: "",
            trackSelectionVersion: 0, sentTrackSelectionVersion: 0,
            pictures: [], seal: 0, sessions: 0, requestedSourceIndex: -1, toldInCall: ({}),
            errorCode: "", failureMessage: "", failureRetryable: false
        })
    }

    // ================= the C++ face's calls =================

    function attachPlayer(item) {
        note("attachPlayer", [])
        if (refuseSurface || !isSurface(item)) {
            return false
        }
        var current = d.target
        if (current && current !== item) {
            clearLive(current)
        }
        d.target = item
        return true
    }

    function start(providerId, itemKey, streamOptionKey, title, expectedEndUtc) {
        note("start", [text(providerId), text(itemKey), text(streamOptionKey), text(title), plainArgument(expectedEndUtc)])
        setClosedReason("")
        closeSession(false)
        d.m.generation += 1
        d.m.title = text(title).slice(0, 256)
        d.m.expectedEndMs = dateOf(expectedEndUtc)
        d.m.providerId = text(providerId)
        d.m.itemKey = text(itemKey)
        d.m.streamOptionKey = text(streamOptionKey)
        d.m.sessions += 1
        d.m.idempotencyKey = "live-" + d.m.generation + "-" + d.m.sessions
        d.m.errorCode = ""
        d.m.failureMessage = ""
        d.m.failureRetryable = false
        tellError()
        if (!d.target) {
            fail("LIVE_CLIENT_PLAYER_UNAVAILABLE")
            return
        }
        retryPendingEnd()
        setState("creating_session")
        var created = sendOwn("create", { providerId: d.m.providerId, itemKey: d.m.itemKey,
                                          streamOptionKey: d.m.streamOptionKey, idempotencyKey: d.m.idempotencyKey,
                                          replay: false })
        d.m.createRequest = created
        hearToldInCall(created)
    }

    function stop() {
        note("stop", [])
        setClosedReason("")
        closeSession(true)
    }

    function routeExited() {
        note("routeExited", [])
        setClosedReason("")
        closeSession(false)
    }

    function sendHeartbeatNow() {
        note("sendHeartbeatNow", [])
        heartbeatNow()
    }

    function observeMpv(observation) {
        note("observeMpv", [plainArgument(observation)])
        if (d.sessionId === "") {
            return
        }
        var o = observation || ({})
        var coreIdle = toBool(o.coreIdle)
        var pausedForCache = toBool(o.pausedForCache)
        var paused = toBool(o.paused)
        var position = toNumber(o.playbackPositionSeconds)
        var positionValid = position.ok && isFinite(position.value) && position.value >= 0
        var positionAdvanced = positionValid && (!d.m.playbackPositionValid
                                                 || Math.abs(position.value - d.m.lastPlaybackPosition) >= 0.05)
        if (positionValid) {
            d.m.lastPlaybackPosition = position.value
            d.m.playbackPositionValid = true
        }
        var nextBuffering = !paused && !positionAdvanced && (pausedForCache || (d.m.mpvFileLoaded && coreIdle))
        var distance = toNumber(o.distanceFromLiveEdgeSeconds).value
        if (isFinite(distance) && distance >= 0) {
            d.distance = distance
        }
        d.buffering = nextBuffering
        d.raw.audioTracks = boundedTrackList(o.audioTracks)
        d.raw.subtitleTracks = boundedTrackList(o.subtitleTracks)
        updateObservedTrackSelection("audio", boundedTrackText(o.audioTrackId, 256), d.raw.audioTracks)
        updateObservedTrackSelection("subtitle", boundedTrackText(o.subtitleTrackId, 256), d.raw.subtitleTracks)
        tellObservation()

        var playerError = text(o.error).slice(0, 512)
        if (playerError !== "") {
            var reason = classifyMpvError(playerError)
            if (reason === "upstream_unauthorized" || reason === "upstream_forbidden" || reason === "upstream_gone") {
                requestRefresh(reason)
            } else {
                beginTransportRecovery(reason)
            }
            return
        }
        if (toBool(o.eofReached)) {
            if (expectedEndNear()) {
                setClosedReason("programmeEnded")
                closeSession(true)
            } else {
                beginTransportRecovery("transport")
            }
            return
        }
        if (recoveringNow()) {
            return
        }
        var playbackReady = d.m.mpvFileLoaded || positionValid || (!coreIdle && !pausedForCache)
        if (!playbackReady && !paused && !nextBuffering) {
            d.m.stallRunning = false
            d.m.stableRunning = false
            setState("loading")
            return
        }
        if (nextBuffering) {
            d.m.stableRunning = false
            d.m.stallRunning = true
        } else {
            d.m.stallRunning = false
            if (!paused) {
                d.m.stableRunning = true
            }
        }
        setState(nextBuffering ? "buffering" : (paused ? "paused" : "playing"))
    }

    function selectTrack(type, trackId) {
        note("selectTrack", [text(type), text(trackId)])
        var kind = text(type)
        var id = text(trackId)
        var subtitleOff = kind === "subtitle" && id === "no"
        var tracks = kind === "audio" ? d.raw.audioTracks : kind === "subtitle" ? d.raw.subtitleTracks : null
        if (!tracks || id === "" || id.length > 256
                || (!subtitleOff && !tracks.some(function(track) { return text(track.id) === id }))) {
            refuse()
            return
        }
        updateObservedTrackSelection(kind, id, tracks)
        d.m.trackSelectionVersion += 1
        heartbeatNow()
    }

    function switchSource(sourceKey) {
        note("switchSource", [text(sourceKey)])
        var key = text(sourceKey)
        var index = -1
        for (var i = 0; i < d.raw.availableSources.length; ++i) {
            if (d.raw.availableSources[i].sourceKey === key) {
                index = i
                break
            }
        }
        if (!/^[A-Za-z0-9._~-]{16,2048}$/.test(key) || key === d.sourceKey || index < 0) {
            refuse()
            return
        }
        d.m.requestedSourceIndex = index
        requestFailover("manual_source_switch", key)
    }

    function clampWindowPosition(seconds) {
        note("clampWindowPosition", [plainArgument(seconds)])
        return clampOf(Number(seconds))
    }

    function seekDeltaForWindowPosition(seconds) {
        note("seekDeltaForWindowPosition", [plainArgument(seconds)])
        if (!d.seekable || d.windowSeconds < 1) {
            return 0
        }
        var position = clampOf(Number(seconds))
        var currentDistance = Math.min(Math.max(d.distance, 0), d.windowSeconds)
        return currentDistance - (d.windowSeconds - position)
    }

    function cancelRecovery() {
        note("cancelRecovery", [])
        if (!recoveringNow()) {
            return
        }
        setClosedReason("")
        closeSession(false)
        setState("unavailable")
    }

    function retryRecoveryNow() {
        note("retryRecoveryNow", [])
        if (!d.m.reconnectRunning) {
            return
        }
        d.m.reconnectRunning = false
        d.m.countdownRunning = false
        d.reconnectSeconds = 0
        tellRecovery()
        performTransportReconnect()
    }

    // The C++'s is drawn from the playback's number; here it is the test's table.
    function reconnectDelayMs(sessionId, zeroBasedAttempt) {
        if (zeroBasedAttempt < 0 || zeroBasedAttempt >= 5) {
            return -1
        }
        var table = reconnectDelaysMs || []
        var value = Number(table[zeroBasedAttempt])
        return isFinite(value) && value >= 0 ? Math.floor(value) : 0
    }

    // ================= for tests: the server, mpv and the timers =================

    // The create (or the create replayed during a recovery) answered. opts: sessionId,
    // revision, deliveryMode, egressMode, playbackUrl, sessionToken, seekable, windowSeconds,
    // pictures [{ label, quality }], selectedIndex, trackPreferences { audio, subtitle },
    // heartbeatIntervalSeconds, targetLatencySeconds. Returns false when no create is out.
    function answerCreate(opts) {
        var id = d.m.createRequest
        var kind = "create"
        if (id === 0 && d.m.reconcileAction === "replayCreate" && d.m.reconcileRequest !== 0) {
            id = d.m.reconcileRequest
            kind = "replay"
        }
        if (id === 0 || refusedInside(id)) {
            return false
        }
        var request = settle(id, "answered")
        handleCreated(id, request.generation, sessionAnswer(opts, kind))
        return true
    }
    function failCreate(code, message, retryable) {
        var id = d.m.createRequest
        if (id === 0 && d.m.reconcileAction === "replayCreate") {
            id = d.m.reconcileRequest
        }
        if (refusedInside(id)) {
            return false
        }
        return failRequest(id, code, message, retryable)
    }
    // A number refused inside its call: nothing more ever comes for it.
    function refusedInside(id) {
        for (var i = 0; i < requests.length; ++i) {
            if (requests[i].id === id) {
                return requests[i].inside === true
            }
        }
        return false
    }
    // The heartbeat timer fires (sendHeartbeatNow's own rules decide whether one goes).
    function heartbeatFires() {
        if (!d.m.heartbeatRunning) {
            return false
        }
        var before = d.m.controlRequest
        heartbeatNow()
        return d.m.controlRequest !== 0 && d.m.controlRequest !== before
    }
    // The answer to the heartbeat out (the timer fires first when none is out). opts: revision,
    // state ("active", or "ended", "expired", "failed" to end it), pictures, selectedIndex,
    // sameKeys, trackPreferences, errorCode.
    function heartbeatAnswer(opts) {
        if (!requestOut(d.m.controlRequest, "heartbeat")) {
            heartbeatFires()
        }
        var id = d.m.controlRequest
        if (!requestOut(id, "heartbeat")) {
            return false
        }
        var request = settle(id, "answered")
        handleDetail(id, request.generation, detailAnswer(opts))
        return true
    }
    function failHeartbeat(code, message, retryable) {
        if (!requestOut(d.m.controlRequest, "heartbeat") && !requestOut(d.m.controlRequest, "session")) {
            heartbeatFires()
        }
        return failRequest(d.m.controlRequest, code, message, retryable)
    }
    // The answer to a read of the playback: the one a recovery asked for, or the one a refused
    // heartbeat (a conflict) asked for. opts as heartbeatAnswer's.
    function answerSessionRead(opts) {
        var id = requestOut(d.m.reconcileRequest, "session") ? d.m.reconcileRequest
                 : requestOut(d.m.controlRequest, "session") ? d.m.controlRequest : 0
        if (id === 0) {
            return false
        }
        var request = settle(id, "answered")
        handleDetail(id, request.generation, detailAnswer(opts))
        return true
    }
    function answerRefresh(opts) { return answerRecovery("refresh", opts) }
    function answerFailover(opts) { return answerRecovery("failover", opts) }
    function failRecovery(code, message, retryable) {
        var id = d.m.recoveryRequest !== 0 ? d.m.recoveryRequest : d.m.reconcileRequest
        return failRequest(id, code, message, retryable)
    }
    // The oldest end out answered; failEnd refuses it.
    function answerEnd() {
        var id = oldestEnd()
        if (id === 0) {
            return false
        }
        settle(id, "answered")
        var sessionId = d.m.endRequests[id]
        delete d.m.endRequests[id]
        dropKeptEnd(sessionId)
        return true
    }
    function failEnd(code) {
        return failRequest(oldestEnd(), code, "", false)
    }

    // mpv's file events (only while the live profile is on, as MpvItem sends them).
    function fileStarted() {
        if (!profileOn()) return false
        if (d.sessionId !== "") resetPlaybackObservation()
        return true
    }
    function fileLoaded() {
        if (!profileOn()) return false
        if (d.sessionId === "" || isTerminal(d.state)) return true
        d.m.mpvFileLoaded = true
        d.m.stallRunning = false
        if (!recoveringNow()) {
            setState("playing")
            d.m.stableRunning = true
        }
        return true
    }
    function fileEnded(reason) {
        if (!profileOn()) return false
        if (d.sessionId === "") return true
        var normalized = text(reason).trim().toLowerCase()
        if (normalized === "stop" || normalized === "quit" || normalized === "redirect") {
            return true
        }
        resetPlaybackObservation()
        if (normalized === "eof" && expectedEndNear()) {
            setClosedReason("programmeEnded")
            closeSession(true)
            return true
        }
        beginTransportRecovery("transport")
        return true
    }

    // The controller's timers, fired by hand. Each does nothing (false) when it does not run.
    function stallFires() {
        if (!d.m.stallRunning) return false
        d.m.stallRunning = false
        if (d.buffering) beginTransportRecovery("stalled")
        return true
    }
    function reconnectFires() {
        if (!d.m.reconnectRunning) return false
        d.m.reconnectRunning = false
        performTransportReconnect()
        return true
    }
    function countdownTick() {
        if (!d.m.countdownRunning) return false
        if (d.reconnectSeconds > 0) {
            d.reconnectSeconds -= 1
            tellRecovery()
        }
        if (d.reconnectSeconds <= 0) d.m.countdownRunning = false
        return true
    }
    function stableFires() {
        if (!d.m.stableRunning) return false
        d.m.stableRunning = false
        resetStableRecoveryState()
        return true
    }

    // A change of sign-in, server, profile or rights, as the controller hears it. opts.road:
    //   "signInEnding" (the default: a sign-out answered, a forgotten sign-in, another server):
    //       the app's client tells signInEnding while the sign-in holds, the Live client cancels
    //       everything when it is gone (authTokenChanged), then the account's state is emptied and
    //       the Live client tells signInEnding again, cancels everything and tells
    //       authContextInvalidated (authContextChanged);
    //   "authContextInvalidated" (the rights changed at a renewal, another profile answered): the
    //       Live client's signInEnding, its cancelAll, then authContextInvalidated;
    //   "signOutAsked" (logout() and selectProfile() before the server answers): signInEnding
    //       alone; the rest comes with the answer, as one of the two roads above.
    // opts.cancelledFirst: the client's cancelAll comes first, as when that early telling was
    // missed.
    function contextChanged(opts) {
        var o = opts || ({})
        var road = text(o.road || "signInEnding")
        note("contextChanged", [road])
        if (o.cancelledFirst === true) {
            cancelAllOfTheClient()
        }
        heardSignInEnding()
        if (road === "signOutAsked") {
            return
        }
        cancelAllOfTheClient()
        if (road === "signInEnding") {
            heardSignInEnding()
            cancelAllOfTheClient()
        }
        heardAuthContextInvalidated()
    }
    // A refused choice of track or picture, as the C++ leaves it.
    function refuseTrack() { refuse() }

    // A few steps at once, each through the helpers above.
    function playNow(opts) { return answerCreate(opts) && fileLoaded() }
    function breakDown() { return fileEnded("error") }
    // Reconnects until none is left, then the break that asks for a refresh ("refreshing").
    function runOutOfReconnects() {
        for (var i = 0; i < 6 && d.state !== "refreshing"; ++i) {
            if (!breakDown()) return false
            if (d.state === "reconnecting") {
                reconnectFires()
                fileLoaded()
            }
        }
        return d.state === "refreshing"
    }
    // From "refreshing": the refresh refused, the playback read again, a failover asked for.
    function toAnotherPicture() {
        return failRecovery("LIVE_STREAM_UNAVAILABLE", "", false) && answerSessionRead({}) && d.state === "switching_source"
    }

    // ---- what a test reads ----
    function callsOf(name) { return calls.filter(function(call) { return call.name === name }) }
    function requestsOf(kind, status) {
        return requests.filter(function(request) {
            return request.kind === kind && (status === undefined || request.status === status)
        })
    }
    function keptEnds() { return copy(d.m.keptEnds) }
    function recoveringNow() {
        return d.m.recoveryAction !== "none" || d.m.reconcileAction !== "none" || d.m.reconnectRunning
               || d.state === "reconnecting" || d.state === "refreshing" || d.state === "switching_source"
    }
    function privateState() {
        return { generation: d.m.generation, expectedEndMs: d.m.expectedEndMs, title: d.m.title,
                 createRequest: d.m.createRequest, controlRequest: d.m.controlRequest,
                 recoveryRequest: d.m.recoveryRequest, reconcileRequest: d.m.reconcileRequest,
                 recoveryAction: d.m.recoveryAction, reconcileAction: d.m.reconcileAction,
                 failoverAttempts: d.m.failoverAttempts, refreshAttemptedForSource: d.m.refreshAttemptedForSource,
                 heartbeatRunning: d.m.heartbeatRunning, heartbeatIntervalMs: d.m.heartbeatIntervalMs,
                 stallRunning: d.m.stallRunning, reconnectRunning: d.m.reconnectRunning,
                 countdownRunning: d.m.countdownRunning, stableRunning: d.m.stableRunning,
                 mpvFileLoaded: d.m.mpvFileLoaded, endsOut: Object.keys(d.m.endRequests).length,
                 liveProfileOn: profileOn() }
    }

    // ================= inside: the C++'s private functions =================

    // Nothing at all when no playback is held: a failure or an end on show stays as it is.
    function heardSignInEnding() {
        if (!holdsPlayback()) return
        setClosedReason("signInChanged")
        closeSession(false)
    }
    function heardAuthContextInvalidated() {
        if (holdsPlayback()) setClosedReason("signInChanged")
        closeSession(false)
        Qt.callLater(root.retryPendingEnd)
    }
    // The client's cancelAll: every request out is cancelled and told, but an end on its way.
    function cancelAllOfTheClient() {
        var out = requests.filter(function(request) { return request.status === "out" && request.kind !== "end" })
        for (var i = 0; i < out.length; ++i) {
            settle(out[i].id, "cancelled")
            heardRequestCancelled(out[i].id, out[i].generation)
        }
    }
    function heardRequestCancelled(requestId, generation) {
        if (d.m.endRequests[requestId] !== undefined) {
            delete d.m.endRequests[requestId]
            return
        }
        if (requestIsCurrent(requestId, generation)) {
            setClosedReason("signInChanged")
            // A recovery or a reading again on its way does not go on to another: it ends here.
            if (requestId === d.m.recoveryRequest || requestId === d.m.reconcileRequest) {
                finishRecoveryFailure("LIVE_CLIENT_CANCELLED", true)
            } else {
                handleFailure(requestId, generation, { code: "LIVE_CLIENT_CANCELLED" })
            }
        }
    }

    function heartbeatNow() {
        var states = ["loading", "playing", "buffering", "paused"]
        if (d.sessionId === "" || d.revision < 1 || states.indexOf(d.state) < 0 || d.m.controlRequest !== 0
                || d.m.recoveryRequest !== 0 || d.m.reconcileRequest !== 0 || d.m.reconnectRunning) {
            return
        }
        var observation = { playerState: playerState(), observedAt: new Date(now()).toISOString(),
                            distanceFromLiveEdgeSeconds: Math.max(0, d.distance), sourceKey: d.sourceKey }
        if (d.m.trackSelectionVersion > d.m.sentTrackSelectionVersion) {
            addTrack(observation, "audioTrack", d.m.audioTrackId, d.m.audioTrackLanguage, d.m.audioTrackTitle)
            addTrack(observation, "subtitleTrack", d.m.subtitleTrackId, d.m.subtitleTrackLanguage, d.m.subtitleTrackTitle)
        }
        var sent = sendOwn("heartbeat", { sessionId: d.sessionId, revision: d.revision, observation: observation })
        d.m.controlRequest = sent
        d.m.sentTrackSelectionVersion = d.m.trackSelectionVersion
        hearToldInCall(sent)
    }
    function addTrack(observation, prefix, trackId, language, title) {
        if (trackId === "") return
        observation[prefix + "Id"] = trackId
        if (language !== "") observation[prefix + "Language"] = language
        if (title !== "") observation[prefix + "Title"] = title
    }

    function updateObservedTrackSelection(type, trackId, tracks) {
        var language = ""
        var title = ""
        for (var i = 0; i < tracks.length; ++i) {
            if (text(tracks[i].id) === trackId) {
                language = text(tracks[i].language).toLowerCase().replace(/_/g, "-")
                title = text(tracks[i].title)
                break
            }
        }
        if (type === "audio") {
            d.m.audioTrackId = trackId
            d.m.audioTrackLanguage = language
            d.m.audioTrackTitle = title
        } else if (type === "subtitle") {
            d.m.subtitleTrackId = trackId
            d.m.subtitleTrackLanguage = language
            d.m.subtitleTrackTitle = title
        }
    }

    function handleCreated(requestId, generation, session) {
        if (requestId === d.m.reconcileRequest && generation === d.m.generation && d.m.reconcileAction === "replayCreate") {
            d.m.reconcileRequest = 0
            d.m.reconcileAction = "none"
            if (!applySession(session, false)) {
                finishRecoveryFailure("LIVE_CLIENT_RECOVERY_INVALID", true)
            }
            return
        }
        if (requestId !== d.m.createRequest || generation !== d.m.generation) {
            return
        }
        d.m.createRequest = 0
        if (!applySession(session, true)) {
            fail("LIVE_CLIENT_PLAYBACK_URL_REJECTED")
        }
    }

    function handleDetail(requestId, generation, data) {
        if (requestId === d.m.reconcileRequest && generation === d.m.generation && data.sessionId === d.sessionId) {
            d.m.reconcileRequest = 0
            if (data.revision < d.revision) {
                finishRecoveryFailure("LIVE_CLIENT_REVISION_REGRESSION", true)
                return
            }
            d.revision = data.revision
            applySourceAndTrackState(data.selectedSource, data.availableSources, data.trackPreferences)
            tellSession()
            if (isTerminal(data.state)) {
                d.m.reconcileAction = "none"
                finishRecoveryFailure(data.errorCode === "" ? "LIVE_FAILOVER_EXHAUSTED" : data.errorCode, true)
                return
            }
            var action = d.m.reconcileAction
            var reason = d.m.pendingRecoveryReason
            d.m.reconcileAction = "none"
            if (action === "failover") {
                requestFailover(reason === "" ? "transport" : reason)
            }
            return
        }
        if (requestId !== d.m.controlRequest || generation !== d.m.generation || data.sessionId !== d.sessionId) {
            return
        }
        d.m.controlRequest = 0
        if (data.revision < d.revision) {
            return
        }
        d.revision = data.revision
        applySourceAndTrackState(data.selectedSource, data.availableSources, data.trackPreferences)
        tellSession()
        if (d.m.trackSelectionVersion > d.m.sentTrackSelectionVersion) {
            Qt.callLater(root.heartbeatNow)
        }
        if (isTerminal(data.state)) {
            setClosedReason("serverEnded")
            clearPlaybackSecrets()
            setState(data.state === "ended" ? "ended" : "unavailable")
        }
    }

    function handleRecovered(requestId, generation, session) {
        if (requestId !== d.m.recoveryRequest || generation !== d.m.generation) {
            return
        }
        var expectedRevision = d.revision + (d.m.recoveryAction === "refresh" ? 2 : 3)
        d.m.recoveryRequest = 0
        if (session.revision !== expectedRevision || !applySession(session, false)) {
            finishRecoveryFailure("LIVE_CLIENT_RECOVERY_INVALID", true)
        }
    }

    function applySession(session, initial) {
        if (!d.target || session.revision < 1
                || (!initial && (session.sessionId !== d.sessionId || session.revision < d.revision))) {
            return false
        }
        var url = validatedPlaybackUrl(session)
        if (url === "") {
            return false
        }
        var previousDeliveryMode = d.deliveryMode
        if (initial) {
            d.sessionId = session.sessionId
        }
        d.revision = session.revision
        d.playbackUrl = url
        d.deliveryMode = session.deliveryMode
        d.egressMode = session.egressMode
        d.m.sessionToken = session.sessionToken
        d.seekable = session.seekable === true
        d.windowSeconds = session.windowSeconds === undefined || session.windowSeconds === null ? 0 : session.windowSeconds
        applySourceAndTrackState(session.selectedSource, session.availableSources, session.trackPreferences)
        d.m.lowLatency = session.targetLatencySeconds !== undefined && session.targetLatencySeconds !== null
        if (!initial && (d.m.recoveryAction === "failover" || previousDeliveryMode !== d.deliveryMode)) {
            d.m.refreshAttemptedForSource = false
            d.reconnectAttempt = 0
        }
        d.m.recoveryAction = "none"
        d.m.reconcileAction = "none"
        d.m.pendingRecoveryReason = ""
        d.m.reconnectRunning = false
        d.m.countdownRunning = false
        d.m.stallRunning = false
        d.m.stableRunning = false
        d.reconnectSeconds = 0
        tellRecovery()
        tellSession()
        liveWindowChanged()
        d.m.heartbeatRunning = true
        d.m.heartbeatIntervalMs = session.heartbeatIntervalSeconds * 1000
        egressChanged()
        beginPlaybackLoad(url)
        heartbeatNow()
        return true
    }

    function beginPlaybackLoad(url) {
        var target = d.target
        if (!target || url === "") {
            fail("LIVE_CLIENT_PLAYBACK_URL_REJECTED")
            return
        }
        resetPlaybackObservation()
        prepareLive(target)
        loadLive(target, url)
        playbackLoadRequested(url)
        setState("loading")
    }

    function resetPlaybackObservation() {
        d.m.stallRunning = false
        d.m.stableRunning = false
        d.m.mpvFileLoaded = false
        d.m.playbackPositionValid = false
        d.m.lastPlaybackPosition = 0
    }

    function applySourceAndTrackState(selectedSource, sources, preferences) {
        var selected = selectedSource || ({})
        d.sourceKey = text(selected.sourceKey)
        d.sourceLabel = text(selected.label)
        d.sourceQuality = text(selected.quality)
        var list = []
        for (var i = 0; i < (sources || []).length; ++i) {
            list.push({ sourceKey: text(sources[i].sourceKey), label: text(sources[i].label), quality: text(sources[i].quality) })
        }
        d.raw.availableSources = list
        var prefs = preferences || ({})
        d.raw.preferredAudioTrack = trackSelectionMap(prefs.audio)
        d.raw.preferredSubtitleTrack = trackSelectionMap(prefs.subtitle)
    }
    function trackSelectionMap(selection) {
        if (!selection) return ({})
        return { trackId: text(selection.trackId), language: text(selection.language), title: text(selection.title) }
    }

    function beginTransportRecovery(reason) {
        if (!d.target || d.sessionId === "" || d.revision < 1 || isTerminal(d.state) || d.m.recoveryRequest !== 0
                || d.m.reconcileRequest !== 0 || d.m.reconnectRunning) {
            return
        }
        if (expectedEndNear()) {
            setClosedReason("programmeEnded")
            closeSession(true)
            return
        }
        var delay = reconnectDelayMs(d.sessionId, d.reconnectAttempt)
        if (delay < 0) {
            requestRefresh(reason === "stalled" ? "stalled" : "transport")
            return
        }
        d.reconnectAttempt += 1
        d.m.pendingRecoveryReason = reason === "stalled" ? reason : "transport"
        d.m.stallRunning = false
        d.m.stableRunning = false
        d.reconnectSeconds = Math.floor((delay + 999) / 1000)
        if (d.reconnectSeconds > 0) {
            d.m.countdownRunning = true
        }
        d.m.reconnectRunning = true
        setState("reconnecting")
        tellRecovery()
    }

    function performTransportReconnect() {
        var target = d.target
        if (!target || d.sessionId === "" || d.playbackUrl === "" || d.m.recoveryRequest !== 0 || d.m.reconcileRequest !== 0) {
            return
        }
        d.m.countdownRunning = false
        d.reconnectSeconds = 0
        tellRecovery()
        resetPlaybackObservation()
        prepareLive(target)
        loadLive(target, d.playbackUrl)
        playbackLoadRequested(d.playbackUrl)
        setState("loading")
        heartbeatNow()
    }

    function requestRefresh(reason) {
        if (d.sessionId === "" || d.revision < 1 || isTerminal(d.state) || d.m.recoveryRequest !== 0 || d.m.reconcileRequest !== 0) {
            return
        }
        if (d.m.refreshAttemptedForSource) {
            requestFailover(reason === "stalled" ? "stalled" : "transport")
            return
        }
        cancelControlRequest()
        d.m.reconnectRunning = false
        d.m.countdownRunning = false
        d.m.stallRunning = false
        d.m.stableRunning = false
        d.reconnectSeconds = 0
        d.m.refreshAttemptedForSource = true
        d.m.pendingRecoveryReason = reason
        d.m.recoveryAction = "refresh"
        setState("refreshing")
        tellRecovery()
        var sent = sendOwn("refresh", { sessionId: d.sessionId, revision: d.revision, reason: reason })
        d.m.recoveryRequest = sent
        hearToldInCall(sent)
    }

    function requestFailover(reason, requestedSourceKey) {
        if (d.sessionId === "" || d.revision < 1 || isTerminal(d.state) || d.m.recoveryRequest !== 0 || d.m.reconcileRequest !== 0) {
            return
        }
        var manual = reason === "manual_source_switch"
        if (!manual && d.m.failoverAttempts >= 2) {
            finishRecoveryFailure("LIVE_FAILOVER_EXHAUSTED", true)
            return
        }
        if (!manual) {
            d.m.requestedSourceIndex = -1
        }
        cancelControlRequest()
        d.m.reconnectRunning = false
        d.m.countdownRunning = false
        d.m.stallRunning = false
        d.m.stableRunning = false
        d.reconnectSeconds = 0
        if (!manual) {
            d.m.failoverAttempts += 1
        }
        d.m.pendingRecoveryReason = reason
        d.m.recoveryAction = "failover"
        setState("switching_source")
        tellRecovery()
        var sent = sendOwn("failover", { sessionId: d.sessionId, revision: d.revision, reason: reason,
                                         requestedSourceKey: text(requestedSourceKey) })
        d.m.recoveryRequest = sent
        hearToldInCall(sent)
    }

    function resyncThen(action, reason) {
        if (d.sessionId === "" || d.m.reconcileRequest !== 0) {
            finishRecoveryFailure("LIVE_CLIENT_RECOVERY_FAILED", true)
            return
        }
        cancelControlRequest()
        d.m.recoveryAction = "none"
        d.m.reconcileAction = action
        d.m.pendingRecoveryReason = reason
        var sent = sendOwn("session", { sessionId: d.sessionId })
        d.m.reconcileRequest = sent
        tellRecovery()
        hearToldInCall(sent)
    }

    function replayCreateForRecovery() {
        if (d.m.providerId === "" || d.m.itemKey === "" || d.m.streamOptionKey === "" || d.m.idempotencyKey === ""
                || d.m.reconcileRequest !== 0) {
            finishRecoveryFailure("LIVE_CLIENT_RECOVERY_FAILED", true)
            return
        }
        d.m.recoveryAction = "none"
        d.m.reconcileAction = "replayCreate"
        var sent = sendOwn("create", { providerId: d.m.providerId, itemKey: d.m.itemKey,
                                       streamOptionKey: d.m.streamOptionKey,
                                       idempotencyKey: d.m.idempotencyKey, replay: true })
        d.m.reconcileRequest = sent
        setState("refreshing")
        tellRecovery()
        hearToldInCall(sent)
    }

    function finishRecoveryFailure(code, terminalFailure, message, retryable) {
        setFailure(code === "" ? "LIVE_CLIENT_RECOVERY_FAILED" : code, message, retryable)
        cancelRecoveryWork()
        if (terminalFailure) {
            closeSession(false)
            setState("unavailable")
        } else {
            setState(d.buffering ? "buffering" : "playing")
        }
    }

    function cancelRecoveryWork() {
        d.m.stallRunning = false
        d.m.reconnectRunning = false
        d.m.countdownRunning = false
        d.m.stableRunning = false
        var recoveryRequest = d.m.recoveryRequest
        var reconcileRequest = d.m.reconcileRequest
        d.m.recoveryRequest = 0
        d.m.reconcileRequest = 0
        d.m.recoveryAction = "none"
        d.m.reconcileAction = "none"
        d.reconnectSeconds = 0
        if (recoveryRequest !== 0) cancelOwn(recoveryRequest)
        if (reconcileRequest !== 0) cancelOwn(reconcileRequest)
        tellRecovery()
    }

    function resetStableRecoveryState() {
        if (d.state !== "playing" || d.buffering) {
            return
        }
        d.reconnectAttempt = 0
        d.m.pendingRecoveryReason = ""
        tellRecovery()
    }

    function classifyMpvError(error) {
        var normalized = error.toLowerCase()
        if (normalized.indexOf("401") >= 0 || normalized.indexOf("unauthorized") >= 0) return "upstream_unauthorized"
        if (normalized.indexOf("403") >= 0 || normalized.indexOf("forbidden") >= 0) return "upstream_forbidden"
        if (normalized.indexOf("410") >= 0 || normalized.indexOf("gone") >= 0) return "upstream_gone"
        return "transport"
    }

    function handleFailure(requestId, generation, error) {
        var e = error || ({})
        var code = text(e.code).slice(0, 128)
        var message = text(e.message).slice(0, 512)
        var retryable = toBool(e.retryable)
        // "Still clearing up" and an answer the client does not understand take the roads of a
        // network fault; only their codes and words differ.
        var networkLike = code === "LIVE_CLIENT_NETWORK" || code === "LIVE_CLEANUP_INCOMPLETE"
                          || code === "LIVE_CLIENT_UNKNOWN_ANSWER"
        if (d.m.endRequests[requestId] !== undefined) {
            var ended = d.m.endRequests[requestId]
            delete d.m.endRequests[requestId]
            if (code === "LIVE_SESSION_NOT_FOUND" || code === "LIVE_SESSION_EXPIRED") {
                dropKeptEnd(ended)
            }
            return
        }
        if (generation !== d.m.generation) {
            return
        }
        if (requestId === d.m.recoveryRequest) {
            var action = d.m.recoveryAction
            var manual = d.m.pendingRecoveryReason === "manual_source_switch"
            d.m.recoveryRequest = 0
            if (code === "LIVE_ACCOUNT_REQUIRED") {
                finishRecoveryFailure(code, true, message, false)
            } else if (code === "LIVE_FAILOVER_EXHAUSTED" || code === "LIVE_SESSION_EXPIRED" || code === "LIVE_SESSION_NOT_FOUND") {
                finishRecoveryFailure(code, true, message, retryable)
            } else if (networkLike) {
                replayCreateForRecovery()
            } else if (action === "refresh") {
                resyncThen("failover", d.m.pendingRecoveryReason)
            } else if (manual) {
                replayCreateForRecovery()
            } else if (d.m.failoverAttempts < 2) {
                resyncThen("failover", d.m.pendingRecoveryReason)
            } else {
                finishRecoveryFailure("LIVE_FAILOVER_EXHAUSTED", true)
            }
            return
        }
        if (requestId === d.m.reconcileRequest) {
            var reconcile = d.m.reconcileAction
            d.m.reconcileRequest = 0
            d.m.reconcileAction = "none"
            if (code === "LIVE_ACCOUNT_REQUIRED") {
                finishRecoveryFailure(code, true, message, false)
            } else if (code === "LIVE_SESSION_EXPIRED" || code === "LIVE_SESSION_NOT_FOUND" || code === "LIVE_FAILOVER_EXHAUSTED") {
                finishRecoveryFailure(code, true, message, retryable)
            } else if (networkLike && reconcile !== "replayCreate") {
                replayCreateForRecovery()
            } else {
                finishRecoveryFailure(code, true, message, retryable)
            }
            return
        }
        if (requestId === d.m.controlRequest) {
            d.m.controlRequest = 0
            if (code === "LIVE_ACCOUNT_REQUIRED") {
                fail(code, message, false)
            } else if (networkLike) {
                beginTransportRecovery("transport")
            } else if (code === "LIVE_SESSION_CONFLICT" && d.sessionId !== "") {
                var read = sendOwn("session", { sessionId: d.sessionId })
                d.m.controlRequest = read
                hearToldInCall(read)
            } else if (code === "LIVE_SESSION_EXPIRED" || code === "LIVE_SESSION_NOT_FOUND") {
                finishRecoveryFailure(code, true, message, retryable)
            } else {
                fail(code, message, retryable)
            }
            return
        }
        if (requestId !== d.m.createRequest) {
            return
        }
        d.m.createRequest = 0
        fail(code, message, retryable)
    }

    // An end is sent and kept whenever a playback is held; it goes at once even while another
    // is out, and is kept until its own answer.
    function closeSession(terminalState) {
        if (d.sessionId !== "" && d.revision > 0) {
            keepEnd(d.sessionId, d.revision)
            sendEnd(d.sessionId, d.revision)
        }
        clearPlaybackSecrets()
        setState(terminalState ? "ended" : "idle")
    }

    function clearPlaybackSecrets() {
        d.m.heartbeatRunning = false
        cancelRecoveryWork()
        var createRequest = d.m.createRequest
        var controlRequest = d.m.controlRequest
        d.m.createRequest = 0
        d.m.controlRequest = 0
        if (createRequest !== 0) cancelOwn(createRequest)
        if (controlRequest !== 0) cancelOwn(controlRequest)
        if (d.target) clearLive(d.target)
        d.m.sessionToken = ""
        d.playbackUrl = ""
        d.deliveryMode = ""
        d.egressMode = ""
        d.sourceKey = ""
        d.sourceLabel = ""
        d.sourceQuality = ""
        d.raw.availableSources = []
        d.raw.preferredAudioTrack = {}
        d.raw.preferredSubtitleTrack = {}
        d.sessionId = ""
        d.revision = 0
        d.m.providerId = ""
        d.m.itemKey = ""
        d.m.streamOptionKey = ""
        d.m.idempotencyKey = ""
        d.m.pendingRecoveryReason = ""
        d.reconnectAttempt = 0
        d.m.failoverAttempts = 0
        d.m.refreshAttemptedForSource = false
        d.m.lowLatency = false
        resetPlaybackObservation()
        d.seekable = false
        d.windowSeconds = 0
        d.distance = 0
        d.buffering = false
        d.raw.audioTracks = []
        d.raw.subtitleTracks = []
        d.m.audioTrackId = ""
        d.m.audioTrackLanguage = ""
        d.m.audioTrackTitle = ""
        d.m.subtitleTrackId = ""
        d.m.subtitleTrackLanguage = ""
        d.m.subtitleTrackTitle = ""
        d.m.trackSelectionVersion = 0
        d.m.sentTrackSelectionVersion = 0
        playbackCleared()
        egressChanged()
        tellSession()
        liveWindowChanged()
        tellObservation()
    }

    // statusText is worked out with the state, so it tells with it and only with it.
    function setState(next) {
        if (d.state === next) {
            return
        }
        d.statusTold = statusOf(next, d.distance)
        d.state = next
    }
    function setClosedReason(reason) {
        d.closedReason = reason
    }
    function setFailure(code, message, retryable) {
        d.m.errorCode = code === "" ? "LIVE_CLIENT_FAILED" : code.slice(0, 128)
        var words = text(message).trim().slice(0, 512)
        d.m.failureMessage = words === "" ? fallbackFailureMessage(d.m.errorCode) : words
        d.m.failureRetryable = retryable === true
        tellError()
    }
    function fail(code, message, retryable) {
        setFailure(code, message, retryable)
        closeSession(false)
        setState("failed")
    }
    function refuse() {
        d.m.errorCode = "LIVE_CLIENT_INVALID_REQUEST"
        tellError()
    }
    // The C++'s errorCode, failureMessage and failureRetryable share one change signal,
    // errorChanged: the three take their new values together, and a binding that reads any one of
    // them is evaluated again at every telling, also when only the code changed or nothing did.
    function tellError() {
        d.errorTold += 1
        errorCodeChanged()
        failureMessageChanged()
        failureRetryableChanged()
        errorChanged()
    }
    function fallbackFailureMessage(code) {
        if (code === "LIVE_STREAM_UNAVAILABLE" || code === "LIVE_STREAM_EXPIRED") {
            return "This stream is no longer available. Reload the event to see current options."
        }
        if (code === "LIVE_PROTOCOL_UNSUPPORTED") return "This stream is not compatible with this client."
        if (code === "LIVE_FAILOVER_EXHAUSTED") return "Playback could not recover using the available sources."
        if (code === "LIVE_SESSION_EXPIRED" || code === "LIVE_SESSION_NOT_FOUND") {
            return "This Live session has ended. Reload the event to try again."
        }
        return "Playback could not be completed."
    }
    function statusOf(state, distance) {
        if (state === "playing") return distance > 5 ? "Behind live" : "Live"
        if (state === "buffering") return "Buffering"
        if (state === "reconnecting") return "Reconnecting"
        if (state === "refreshing") return "Refreshing stream"
        if (state === "switching_source") return "Switching source"
        if (state === "creating_session" || state === "loading") return "Starting"
        if (state === "ended") return "Event ended"
        if (state === "unavailable") return "Unavailable"
        return ""
    }

    function validatedPlaybackUrl(session) {
        var supplied = text(session.playbackUrl)
        if (supplied === "" || supplied.indexOf("#") >= 0 || /^[A-Za-z][A-Za-z0-9+.-]*:\/\/[^\/]*@/.test(supplied)) {
            return ""
        }
        if (session.deliveryMode === "client_direct") {
            return /^https:\/\/[^\/?#]+/.test(supplied) && supplied.indexOf("?") < 0 ? supplied : ""
        }
        if (/^[A-Za-z][A-Za-z0-9+.-]*:/.test(supplied) || supplied.indexOf("//") === 0 || supplied.indexOf("?") >= 0) {
            return ""
        }
        var uuid = /^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$/.test(text(session.sessionId))
                   ? text(session.sessionId).toLowerCase() : "00000000-0000-0000-0000-000000000000"
        var deliveryRoot = "/api/v1/live/sessions/" + uuid + "/delivery/"
        var hls = supplied === deliveryRoot + "hls/manifest.m3u8"
        var progressive = supplied === deliveryRoot + "stream"
        if ((!hls && !progressive) || (session.deliveryMode === "server_remux" && !hls)) {
            return ""
        }
        var base = /^(https?:\/\/[^\/?#]+)/.exec(text(serverBaseUrl))
        return base ? base[1] + supplied : ""
    }

    function requestIsCurrent(requestId, generation) {
        return generation === d.m.generation
               && (requestId === d.m.createRequest || requestId === d.m.controlRequest
                   || requestId === d.m.recoveryRequest || requestId === d.m.reconcileRequest)
    }
    function playerState() {
        return d.state === "buffering" || d.state === "playing" || d.state === "paused" ? d.state : "loading"
    }
    function holdsPlayback() {
        return ["idle", "ended", "failed", "unavailable"].indexOf(d.state) < 0
    }
    function isTerminal(state) { return state === "ended" || state === "expired" || state === "failed" }
    function expectedEndNear() {
        return d.m.expectedEndMs >= 0 && now() >= d.m.expectedEndMs - 30000
    }
    function clampOf(seconds) {
        if (!d.seekable || d.windowSeconds < 1 || !isFinite(seconds)) {
            return 0
        }
        return Math.min(Math.max(seconds, 0), d.windowSeconds)
    }

    // ---- the kept ends ----
    function keepEnd(sessionId, revision) {
        var at = d.m.keptEnds.findIndex(function(end) { return end.sessionId === sessionId })
        if (at >= 0) {
            d.m.keptEnds[at].revision = revision
            return
        }
        var kept = d.m.keptEnds.concat([{ sessionId: sessionId, revision: revision }])
        d.m.keptEnds = kept.slice(Math.max(0, kept.length - 8))
    }
    function dropKeptEnd(sessionId) {
        d.m.keptEnds = d.m.keptEnds.filter(function(end) { return end.sessionId !== sessionId })
    }
    function sendEnd(sessionId, revision) {
        for (var id in d.m.endRequests) {
            if (d.m.endRequests[id] === sessionId) return
        }
        var request = send("end", { sessionId: sessionId, revision: revision })
        d.m.endRequests[request] = sessionId
    }
    function retryPendingEnd() {
        var kept = d.m.keptEnds.slice()
        for (var i = 0; i < kept.length; ++i) {
            sendEnd(kept[i].sessionId, kept[i].revision)
        }
    }
    function oldestEnd() {
        var ids = Object.keys(d.m.endRequests).map(Number).sort(function(a, b) { return a - b })
        return ids.length > 0 ? ids[0] : 0
    }

    // ---- the surface, as MpvItem ----
    function isSurface(item) {
        return item !== null && item !== undefined && typeof item === "object" && typeof item.getProperty === "function"
               && typeof item.setPropertyAsync === "function" && typeof item.commandAsync === "function"
    }
    function profileOn() { return d.target !== null && d.m.activeTarget === d.target }
    function prepareLive(target) {
        clearLive(target)
        if ("delivery" in target) target.delivery = d.deliveryMode
        var pass = text(d.m.sessionToken).trim()
        setHeader(target, pass.length >= 16 && pass.length <= 2048 && /^[\x21-\x7e]+$/.test(pass) ? pass : "")
        target.setPropertyAsync("cache", "yes")
        target.setPropertyAsync("cache-secs", d.m.lowLatency ? 8 : 20)
        target.setPropertyAsync("demuxer-readahead-secs", d.m.lowLatency ? 3 : 10)
        target.setPropertyAsync("demuxer-max-bytes", 64 * 1024 * 1024)
        target.setPropertyAsync("demuxer-max-back-bytes", 8 * 1024 * 1024)
        d.m.activeTarget = target
    }
    function loadLive(target, url) {
        if (d.m.activeTarget !== target || url === "") return
        target.commandAsync(["loadfile", url, "replace"])
    }
    function clearLive(target) {
        var wasActive = d.m.activeTarget === target
        if (wasActive) d.m.activeTarget = null
        setHeader(target, "")
        if (wasActive) {
            target.commandAsync(["stop"])
            target.setPropertyAsync("cache-secs", 20)
            target.setPropertyAsync("demuxer-readahead-secs", 10)
        }
        if ("delivery" in target) target.delivery = ""
    }
    function setHeader(target, pass) {
        if (typeof target.setAuthorizationHeader === "function") target.setAuthorizationHeader(pass)
    }

    // ---- the requests ----
    function send(kind, fields) {
        d.m.lastRequest += 1
        var request = Object.assign({ id: d.m.lastRequest, kind: kind, generation: d.m.generation, status: "out" }, copy(fields || {}))
        requests = requests.concat([request])
        return request.id
    }
    function settle(id, status) {
        var found = null
        requests = requests.map(function(request) {
            if (request.id !== id) return request
            found = Object.assign({}, request, { status: status })
            return found
        })
        return found
    }
    // One of the player's own requests (never an end) handed to the Live client. While
    // refuseInside is set, the client refuses it inside this call, before its number is
    // returned: it is told first on liveClient.requestFailed, to everyone who listens, and the
    // controller keeps the refusal whole, by number, for its sender (hearToldInCall).
    function sendOwn(kind, fields) {
        var id = send(kind, fields)
        if (refuseInside === null || refuseInside === undefined) {
            return id
        }
        var refusal = copy(refuseInside)
        requests = requests.map(function(request) {
            return request.id === id ? Object.assign({}, request, { status: "failed", inside: true }) : request
        })
        liveClient.requestFailed(id, d.m.generation, endpointOf(kind), refusal)
        d.m.toldInCall[id] = { generation: d.m.generation, error: refusal }
        return id
    }
    // At the very end of a sender, after its own last lines: the refusal kept for its number is
    // taken out of the record (whatever else is left there is dropped, no call being open) and
    // handled by the very code that handles one told later.
    function hearToldInCall(id) {
        var kept = d.m.toldInCall[id]
        d.m.toldInCall = ({})
        if (kept !== undefined) {
            handleFailure(id, kept.generation, kept.error)
        }
    }
    function endpointOf(kind) {
        var session = "/api/v1/live/sessions/" + text(d.sessionId).toLowerCase()
        if (kind === "create") return "/api/v1/live/sessions"
        if (kind === "heartbeat") return session + "/heartbeat"
        if (kind === "refresh" || kind === "failover") return session + "/" + kind
        return session
    }
    // The controller's own cancel: it has already let go of the number, so it hears nothing.
    function cancelOwn(id) { settle(id, "cancelled") }
    function cancelControlRequest() {
        if (d.m.controlRequest !== 0) {
            var request = d.m.controlRequest
            d.m.controlRequest = 0
            cancelOwn(request)
        }
    }
    function requestOut(id, kind) {
        if (!id) return false
        for (var i = 0; i < requests.length; ++i) {
            if (requests[i].id === id) return requests[i].status === "out" && requests[i].kind === kind
        }
        return false
    }
    // The server's codes the client knows (the closed list of LiveTypes' parseErrors). Any
    // other code from the server reaches the controller as LIVE_CLIENT_UNKNOWN_ANSWER.
    readonly property var clientCodes: [
        "LIVE_INVALID_REQUEST", "LIVE_CONTRACT_INVALID", "LIVE_AUTH_REQUIRED", "LIVE_CSRF_REQUIRED",
        "LIVE_CAPABILITY_REQUIRED", "LIVE_PROVIDER_FORBIDDEN", "LIVE_PROVIDER_NOT_FOUND", "LIVE_ACCOUNT_REQUIRED",
        "LIVE_PROVIDER_UNAVAILABLE", "LIVE_PROVIDER_TIMEOUT", "LIVE_ITEM_NOT_FOUND", "LIVE_STREAM_UNAVAILABLE",
        "LIVE_STREAM_EXPIRED", "LIVE_PROTOCOL_UNSUPPORTED", "LIVE_EGRESS_REQUIRED", "LIVE_EGRESS_UNAVAILABLE",
        "LIVE_RELAY_CAPACITY", "LIVE_REMUX_CAPACITY", "LIVE_RATE_LIMITED", "LIVE_SESSION_NOT_FOUND",
        "LIVE_SESSION_EXPIRED", "LIVE_SESSION_FORBIDDEN", "LIVE_SESSION_CONFLICT", "LIVE_REVISION_CONFLICT",
        "LIVE_DESTINATION_RULE_CONFLICT", "LIVE_IDEMPOTENCY_CONFLICT", "LIVE_UPSTREAM_REJECTED",
        "LIVE_UPSTREAM_AUTH_FAILED", "LIVE_UPSTREAM_STALLED", "LIVE_FAILOVER_EXHAUSTED",
        "LIVE_CONTROL_LEASE_UNAVAILABLE", "LIVE_INTERNAL_ERROR",
        "LIVE_CLEANUP_INCOMPLETE", "LIVE_KEY_NOT_CONFIGURED", "LIVE_KEY_ROTATION_INCOMPLETE"
    ]
    function codeTheClientHands(code) {
        var given = text(code)
        return given.indexOf("LIVE_CLIENT_") === 0 || clientCodes.indexOf(given) >= 0
    }
    function failRequest(id, code, message, retryable) {
        if (!id) return false
        if (!codeTheClientHands(code)) return false
        var request = settle(id, "failed")
        if (!request) return false
        handleFailure(id, request.generation, { code: text(code), message: text(message), retryable: retryable === true })
        return true
    }
    function answerRecovery(kind, opts) {
        var id = d.m.recoveryRequest
        if (!requestOut(id, kind)) return false
        var request = settle(id, "answered")
        handleRecovered(id, request.generation, sessionAnswer(opts, kind))
        return true
    }

    // ---- the server's answers, as a test asks for them ----
    function sessionAnswer(opts, kind) {
        var o = opts || ({})
        var fresh = kind === "create"
        var sessionId = has(o, "sessionId") ? text(o.sessionId) : fresh ? newSessionId() : d.sessionId
        var revision = has(o, "revision") ? o.revision
                       : fresh ? 1 : kind === "refresh" ? d.revision + 2 : kind === "failover" ? d.revision + 3 : d.revision
        var deliveryMode = has(o, "deliveryMode") ? text(o.deliveryMode) : (!fresh && d.deliveryMode !== "") ? d.deliveryMode : "server_relay"
        var pictures = picturesFor(o, fresh)
        var current = currentPictureIndex()
        var selectedIndex = has(o, "selectedIndex") ? o.selectedIndex
                            : fresh ? 0
                            : kind === "failover" ? (d.m.requestedSourceIndex >= 0 ? d.m.requestedSourceIndex
                                                                                    : (current + 1) % Math.max(1, pictures.length))
                            : Math.max(0, current)
        var sources = seal(pictures)
        return {
            sessionId: sessionId, revision: revision, deliveryMode: deliveryMode,
            egressMode: has(o, "egressMode") ? text(o.egressMode) : (!fresh && d.egressMode !== "") ? d.egressMode : "server_default",
            playbackUrl: has(o, "playbackUrl") ? text(o.playbackUrl) : defaultUrl(sessionId, deliveryMode),
            sessionToken: has(o, "sessionToken") ? text(o.sessionToken) : "test-pass-0000000000000001",
            seekable: has(o, "seekable") ? o.seekable === true : (!fresh && d.seekable),
            windowSeconds: has(o, "windowSeconds") ? o.windowSeconds : (!fresh ? d.windowSeconds : 0),
            targetLatencySeconds: o.targetLatencySeconds,
            heartbeatIntervalSeconds: has(o, "heartbeatIntervalSeconds") ? o.heartbeatIntervalSeconds : 30,
            selectedSource: sources[selectedIndex] || ({}),
            availableSources: sources,
            trackPreferences: has(o, "trackPreferences") ? copy(o.trackPreferences) : (fresh ? ({}) : heldPreferences())
        }
    }
    function detailAnswer(opts) {
        var o = opts || ({})
        var pictures = picturesFor(o, false)
        var selectedIndex = has(o, "selectedIndex") ? o.selectedIndex : Math.max(0, currentPictureIndex())
        var sources = o.sameKeys === true ? copy(d.raw.availableSources) : seal(pictures)
        return {
            sessionId: has(o, "sessionId") ? text(o.sessionId) : d.sessionId,
            revision: has(o, "revision") ? o.revision : d.revision,
            state: has(o, "state") ? text(o.state) : "active",
            errorCode: has(o, "errorCode") ? text(o.errorCode) : "",
            selectedSource: sources[selectedIndex] || ({}),
            availableSources: sources,
            trackPreferences: has(o, "trackPreferences") ? copy(o.trackPreferences) : heldPreferences()
        }
    }
    function picturesFor(o, fresh) {
        var pictures = has(o, "pictures") ? copy(o.pictures)
                       : (!fresh && d.m.pictures.length > 0) ? copy(d.m.pictures)
                       : [{ label: "Main feed", quality: "1080p" }, { label: "Backup feed", quality: "720p" }]
        d.m.pictures = copy(pictures)
        return pictures
    }
    function currentPictureIndex() {
        for (var i = 0; i < d.raw.availableSources.length; ++i) {
            if (d.raw.availableSources[i].sourceKey === d.sourceKey) return i
        }
        return -1
    }
    // The server seals every key anew at every answer.
    function seal(pictures) {
        d.m.seal += 1
        var stamp = String(100000000 + d.m.seal).slice(1)
        return pictures.map(function(picture, index) {
            return { sourceKey: "picture" + index + "-seal" + stamp, label: text(picture.label), quality: text(picture.quality) }
        })
    }
    function heldPreferences() {
        var prefs = {}
        if (Object.keys(d.raw.preferredAudioTrack).length > 0) prefs.audio = copy(d.raw.preferredAudioTrack)
        if (Object.keys(d.raw.preferredSubtitleTrack).length > 0) prefs.subtitle = copy(d.raw.preferredSubtitleTrack)
        return prefs
    }
    function newSessionId() {
        var n = String(1000000000000 + d.m.sessions).slice(1)
        return "3bf16e45-1784-54d4-b341-" + n
    }
    function defaultUrl(sessionId, deliveryMode) {
        if (deliveryMode === "client_direct") return "https://media.example/live/feed.m3u8"
        return "/api/v1/live/sessions/" + text(sessionId).toLowerCase() + "/delivery/hls/manifest.m3u8"
    }

    // ---- the face's windows, and the values as QVariant reads them ----
    function tellSession() {
        d.sessionTold += 1
        sessionChanged()
    }
    function tellObservation() {
        d.observationTold += 1
        observationChanged()
    }
    function tellRecovery() {
        d.recoveringTold = recoveringNow()
        recoveryChanged()
    }
    function windowOn(name) {
        return view(function() { return d.raw[name] }, [])
    }
    function now() { return nowMs >= 0 ? nowMs : Date.now() }
    function note(name, args) { calls = calls.concat([{ name: name, args: args }]) }
    function has(o, key) { return Object.prototype.hasOwnProperty.call(o, key) && o[key] !== undefined }
    // QVariant::toString: a text, a number or a truth as text; nothing else.
    function text(value) {
        if (value === undefined || value === null) return ""
        if (typeof value === "string") return value
        if (typeof value === "number" || typeof value === "boolean") return String(value)
        return ""
    }
    // QVariant::toBool.
    function toBool(value) {
        if (typeof value === "boolean") return value
        if (typeof value === "number") return value !== 0 && !isNaN(value)
        if (typeof value === "string") {
            var lowered = value.toLowerCase()
            return lowered !== "" && lowered !== "0" && lowered !== "false"
        }
        return false
    }
    // QVariant::toDouble(&ok).
    function toNumber(value) {
        if (typeof value === "number") return { ok: true, value: value }
        if (typeof value === "boolean") return { ok: true, value: value ? 1 : 0 }
        if (typeof value === "string" && value.trim() !== "" && !isNaN(Number(value))) return { ok: true, value: Number(value) }
        return { ok: false, value: 0 }
    }
    // QVariant::toDateTime: a Date, or a text in the ISO form; anything else is no end.
    function dateOf(value) {
        if (value instanceof Date) {
            var ms = value.getTime()
            return isFinite(ms) ? ms : -1
        }
        if (typeof value === "string" && /^\d{4}-\d{2}-\d{2}([T ]\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}(:?\d{2})?)?)?$/.test(value)) {
            var parsed = Date.parse(value.length === 10 ? value + "T00:00:00" : value.replace(" ", "T"))
            return isFinite(parsed) ? parsed : -1
        }
        return -1
    }
    function boundedTrackText(value, maximum) {
        var words = text(value)
        if (words === "" || words.length > maximum || words.trim() !== words
                || /[\u0000-\u001f\u007f-\u009f\ud800-\udfff]/.test(words)) {
            return ""
        }
        return words
    }
    function boundedTrackList(value) {
        var out = []
        if (value === null || value === undefined || typeof value !== "object" || typeof value.length !== "number") {
            return out
        }
        for (var i = 0; i < value.length && out.length < 64; ++i) {
            var track = value[i] || ({})
            var id = boundedTrackText(track.id, 256)
            if (id === "") continue
            var row = { id: id }
            var label = boundedTrackText(track.label, 256)
            if (label !== "") row.label = label
            var language = boundedTrackText(track.language, 64)
            if (language !== "") row.language = language
            var title = boundedTrackText(track.title, 256)
            if (title !== "") row.title = title
            row.selected = toBool(track.selected)
            out.push(row)
        }
        return out
    }
    function plainArgument(value) {
        if (value instanceof Date) return isFinite(value.getTime()) ? value.toISOString() : "Invalid Date"
        if (value === null || value === undefined || typeof value !== "object") return value
        try {
            return JSON.parse(JSON.stringify(value))
        } catch (error) {
            return String(value)
        }
    }
    function copy(value) {
        return value === undefined ? undefined : JSON.parse(JSON.stringify(value))
    }

    // A window onto what `source()` holds at `path`, read at every read, as the C++'s lists and
    // maps reach QML: not an array to Array.isArray, a fresh object at every read of an item,
    // no write kept, and a kept one reading what is there now. Written as
    // tests/qml/support/FindClient.qml's view().
    function view(source, path) {
        var now = reach(source, path)
        var out
        if (now instanceof Array) {
            out = Object.create(Array.prototype)
            for (var i = 0; i < now.length; ++i) {
                lend(out, source, path, String(i))
            }
            Object.defineProperty(out, "length", { enumerable: false, get: function() {
                var list = root.reach(source, path)
                return list instanceof Array ? list.length : undefined
            } })
            Object.defineProperty(out, "toJSON", { enumerable: false, value: function() { return root.copy(root.reach(source, path)) } })
            Object.defineProperty(out, Symbol.isConcatSpreadable, { value: true })
        } else {
            out = ({})
            for (var key in now) {
                lend(out, source, path, key)
            }
        }
        return Object.preventExtensions(out)
    }
    function lend(to, source, path, name) {
        var where = path.concat([name])
        Object.defineProperty(to, name, { enumerable: true, configurable: false, get: function() {
            var value = root.reach(source, where)
            return value !== null && typeof value === "object" ? root.view(source, where) : value
        } })
    }
    function reach(source, path) {
        var value = source()
        for (var i = 0; i < path.length; ++i) {
            if (value === null || typeof value !== "object" || !Object.prototype.hasOwnProperty.call(value, path[i])) {
                return undefined
            }
            value = value[path[i]]
        }
        return value
    }
}
