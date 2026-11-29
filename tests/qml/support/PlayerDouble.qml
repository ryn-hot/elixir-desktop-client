import QtQuick

// A stand-in for playerController in the tests of the rebuilt player, written from
// src/backend/PlayerController.h/.cpp line by line, AS CORRECTED for the rebuilt player (the
// C++ corrections: playbackSessionGone, seekFailed with its target, the clock
// put back after a refused newest seek, an older seek's success kept with its address, a
// playback found gone ending its seeks). Give it the client: `client: apiClient`.
//
// What it imitates (PlayerController.cpp lines):
//   - The 33 properties, read-only to a page (a write from outside fails, as on the C++ face).
//     position is seekOffset + localPosition (487-489).
//   - A property tells of a change only when its value differs (1015-1256); doubles are
//     compared as qFuzzyCompare does, so 0 against anything else always differs. The shared
//     signals: delivery, mediaFileId, selectedAudioTrack, selectedSubtitleTrack, planSummary,
//     jobState and ffmpegLogTail send diagnosticsChanged; qualityLabel and activeRung
//     qualityChanged; playbackState, playbackPreferences and mediaSegments
//     mediaInteractionsChanged; sessionState and lastStructuredError recoveryChanged; the
//     preferences also activeSkipSegmentChanged (1200-1209); upNext, upNextPromptVisible and
//     upNextCountdownRemaining all send upNextChanged.
//   - Lists and maps are handed out as the C++ hands them out (measured in the real app on Qt 6.9):
//     mediaSegments and every list inside a map fail Array.isArray, an item read twice is two
//     objects, a write into one is lost, and a map kept from a property reads the newest value
//     (a window, not a copy). The maps are stored redacted (1156-1190), texts as texts.
//   - beginPlayback (594-650) sets things in the C++'s order, each telling only when it
//     differs: streamUrl FIRST (so streamUrlChanged comes before sessionId, seekOffset,
//     serverSeekRequired and delivery are set), then sessionId, mode, sessionState "active",
//     sessionError "", lastStructuredError {}, duration, seekOffset, serverSeekRequired,
//     playbackState, playbackPreferences, upNext, mediaSegments, the diagnostics, localPosition
//     0, paused false, active true, the skip segment. The autoplay count goes up only for a
//     start the countdown made.
//   - updateLocalPosition (745-771) does nothing while not active, while a server seek is out,
//     or for a value that is not finite; else it sets the place, the skip segment (with the
//     logic's own automatic skip for "auto", 1289-1291), the next episode, and may report.
//   - setPaused (774-786) takes its argument's truth, as QML's call into a bool parameter does,
//     and reports at once ("pause", "resume"); a plain report goes at most every
//     10 s and after 15 s of movement (1346-1371). `nowMs`, when a test sets it, is the clock.
//   - seek (788-826): on a stream the server restarts it stores the target and a cache-busted
//     address, keeps it in the run (beginServerSeek), asks the client (seekPlayback), and moves
//     the clock at once (seekOffset = target,
//     localPosition 0); else seekOffset 0 and localPosition the target, no request. Corrected: when
//     the client refused the seek inside seekPlayback (its seekFailed came before the call
//     returned), seek returns there and the clock is not moved.
//   - beginServerSeek (1706-1715): the first seek of a run keeps the clock as it was and
//     forgets the kept address and the seeks of an earlier run; every seek of the run is kept
//     with the address its success loads.
//   - handleSeekCompleted (1637-1652): only while a seek is out, for this playback; the newest
//     target's success ends the run and streamUrl becomes its address; an older target's
//     success is kept (keepOlderSeekSuccess 1737-1747) as the place to go back to, with its
//     address.
//   - handleSeekFailed, corrected (1654-1677): only while a seek is out and for this playback;
//     a failure of an older target changes nothing; a failure of the newest ends the seek, puts
//     the clock back (before the run, or an older seek's kept success), sets streamUrl to the
//     kept address when there is one (a reload), sets sessionError (when the text is not empty
//     and the playback is not already in "error"), and sends one forced progress report (not
//     when the server has already said "ended" or "error").
//   - handlePlaybackSessionGone, new (1719-1732): for this playback only; while a seek is out it
//     first puts the clock back where the picture is (the place kept for a refused seek: before
//     the run, or an older seek's kept success), with no address loaded and no report; then sets
//     sessionState "ended" (a playback in "error" stays in "error") and active false, ends the
//     run of seeks (nothing in flight, nothing kept, so a later answer changes nothing and loads
//     nothing), writes session_gone, and keeps sessionId so Back still tells the server.
//   - applySessionPoll (702-743): ignored with no playback or another id; sets sessionState
//     from state, and sessionError from error ALWAYS (a null error empties it), mode,
//     serverSeekRequired, duration only while it is 0, and the diagnostics (whose shape the
//     first poll changes). It never changes active: "ended" and "error" leave active true.
//   - applyPlaybackFailure (652-700): heard from the client before any QML handler (the client
//     stand-in calls it first). The main reason falls back to "Playback failed." only when the
//     error has no message and no rawText (the letters correction).
//   - The three retries (823-860, 1526-1537): /end "stopped" for the playback, active false,
//     sessionId "", streamUrl "" (a page's handler of sessionIdChanged runs here, BEFORE the
//     new request is built), lastStructuredError {}, sessionError "", sessionState
//     "retrying", then the client's retry call. The lower one does nothing when no lower
//     quality is offered.
//   - Skip segments: activeSkipSegment, activeSkipLabel ("Skip Intro"…; "" for "disabled" and
//     "auto"), skipActiveSegment (862-901: seek to the end, then a second report
//     "segment_skip").
//   - The next episode (1299-1344, 1373-1410, 1543-1631): the prompt at the trigger, the
//     countdown from the preferences or the server, tickUpNextCountdown, playUpNextNow and
//     cancelUpNextAutoplay. Play now (or the countdown's end) sends /end ("play_next" or
//     "autoplay_next"), then reset() BEFORE the next play is answered, then
//     startEpisodePlayback. Cancel sends a report "autoplay_cancelled".
//   - endSession (946-960): /end "ended" while a playback is held, then reset(); with no
//     playback it only resets. reset (976-1013) empties everything in the C++'s order:
//     active false first, then sessionId, mode, sessionState, sessionError, streamUrl …
//   - recordAutomationEvent (962-974) and the C++'s own events: kept in `events`
//     ({ event, fields }), in order, always (the real one writes them only when the log's
//     environment variable is set).
// What it does NOT imitate:
//   - A property read twice gives the same object here (a QML property cannot hand out a new
//     one at each read); the real one gives a fresh one each time. Never find a value again by
//     identity.
//   - Each property here also has its own change signal (deliveryChanged, planSummaryChanged…)
//     that the real one does not have: a page that listens to one of those works here and is
//     never told in the app. Listen to the C++'s signals named above.
//   - upNextChanged: the C++ sets upNext first and then tells three times; here the prompt and
//     the countdown are reset first and upNext is told last.
//   - qInfo and qWarning lines, the automation log file, the time stamps of the events.
//   - What the private members are can be read with privateState(), and endSessionCalls
//     counts the calls of endSession(), for tests only: a page must never read them (they are
//     not on the C++ face).
Item {
    id: root
    property var client: null
    property double nowMs: -1                    // the clock of the progress reports, when set

    // ---- the 33 properties of the C++ face, read-only ----
    readonly property string streamUrl: d.streamUrl
    readonly property string sessionId: d.sessionId
    readonly property string mode: d.mode
    readonly property string delivery: d.delivery
    readonly property string mediaFileId: d.mediaFileId
    readonly property string sessionState: d.sessionState
    readonly property string sessionError: d.sessionError
    readonly property double duration: d.duration
    readonly property double position: d.seekOffset + d.localPosition
    readonly property double localPosition: d.localPosition
    readonly property double seekOffset: d.seekOffset
    readonly property bool paused: d.paused
    readonly property bool active: d.active
    readonly property bool serverSeekRequired: d.serverSeekRequired
    readonly property string qualityLabel: d.qualityLabel
    readonly property var activeRung: d.activeRung
    readonly property string decisionReason: d.decisionReason
    readonly property string selectedAudioTrack: d.selectedAudioTrack
    readonly property string selectedSubtitleTrack: d.selectedSubtitleTrack
    readonly property var planSummary: d.planSummary
    readonly property var jobState: d.jobState
    readonly property string ffmpegLogTail: d.ffmpegLogTail
    readonly property var lastStructuredError: d.lastStructuredError
    readonly property bool retryAvailable: d.sessionState === "error" || Object.keys(d.lastStructuredError || ({})).length > 0
    readonly property bool lowerQualityRetryAvailable: { d.lastStructuredError; return root.lowerQualityRetryBitrate() > 0 }
    readonly property var mediaSegments: d.mediaSegments
    readonly property var playbackState: d.playbackState
    readonly property var playbackPreferences: d.playbackPreferences
    readonly property var activeSkipSegment: d.activeSkipSegment
    readonly property string activeSkipLabel: { d.activeSkipSegment; d.playbackPreferences; return root.skipLabelNow() }
    readonly property var upNext: d.upNext
    readonly property bool upNextPromptVisible: d.upNextPromptVisible
    readonly property int upNextCountdownRemaining: d.upNextCountdownRemaining

    // ---- the C++'s shared signals ----
    signal diagnosticsChanged()
    signal qualityChanged()
    signal recoveryChanged()
    signal mediaInteractionsChanged()

    // Every automation event, the C++'s own and recordAutomationEvent's: { event, fields }.
    property var events: []
    // For tests only, not on the C++ face: how often endSession() was called, also when it only
    // reset (the C++ writes no event then).
    property int endSessionCalls: 0
    function eventsNamed(name) { return events.filter(function(e) { return e.event === name }) }

    QtObject {
        id: d
        property string streamUrl: ""
        property string sessionId: ""
        property string mode: ""
        property string delivery: ""
        property string mediaFileId: ""
        property string sessionState: ""
        property string sessionError: ""
        property double duration: 0
        property double localPosition: 0
        property double seekOffset: 0
        property bool paused: false
        property bool active: false
        property bool serverSeekRequired: false
        property string qualityLabel: ""
        property var activeRung: root.emptyView("activeRung")
        property string decisionReason: ""
        property string selectedAudioTrack: ""
        property string selectedSubtitleTrack: ""
        property var planSummary: root.emptyView("planSummary")
        property var jobState: root.emptyView("jobState")
        property string ffmpegLogTail: ""
        property var lastStructuredError: root.emptyView("lastStructuredError")
        property var mediaSegments: root.emptyView("mediaSegments")
        property var playbackState: root.emptyView("playbackState")
        property var playbackPreferences: root.emptyView("playbackPreferences")
        property var activeSkipSegment: root.emptyView("activeSkipSegment")
        property var upNext: root.emptyView("upNext")
        property bool upNextPromptVisible: false
        property int upNextCountdownRemaining: -1

        // the C++'s own copies, plain
        property var raw: ({ activeRung: {}, planSummary: {}, jobState: {}, lastStructuredError: {}, mediaSegments: [],
                             playbackState: {}, playbackPreferences: {}, activeSkipSegment: {}, upNext: {} })
        // the private members
        property bool seekInFlight: false
        property double pendingSeekSeconds: 0
        property string pendingStreamUrl: ""
        property double restoreSeekOffset: 0
        property double restoreLocalPosition: 0
        property string restoreStreamUrl: ""     // the address loaded with that clock; "" for the one open
        property var seeksOut: []                // { seconds, streamUrl } of the run
        property var skippedSegmentIds: ({})
        property double lastAutomationPositionEvent: -1
        property double lastProgressReportPosition: -1
        property double lastProgressReportMs: -1
        property bool upNextAutoplayCancelled: false
        property bool pendingAutomaticUpNextPlayback: false
        property int autoplayConsecutiveCount: 0
        property int cacheBust: 0
    }

    // For tests only: the private members the C++ keeps.
    function privateState() {
        return { seekInFlight: d.seekInFlight, pendingSeekSeconds: d.pendingSeekSeconds, pendingStreamUrl: d.pendingStreamUrl,
                 seeksOut: d.seeksOut.length, restoreStreamUrl: d.restoreStreamUrl,
                 autoplayConsecutiveCount: d.autoplayConsecutiveCount, upNextAutoplayCancelled: d.upNextAutoplayCancelled,
                 pendingAutomaticUpNextPlayback: d.pendingAutomaticUpNextPlayback }
    }

    // ---- the invokables ----
    function beginPlayback(info) {
        var automaticUpNextStart = d.pendingAutomaticUpNextPlayback
        d.pendingAutomaticUpNextPlayback = false
        if (automaticUpNextStart) {
            d.autoplayConsecutiveCount += 1
        } else {
            d.autoplayConsecutiveCount = 0
        }
        var baseUrl = client ? String(client.baseUrl || "") : ""
        var path = text(info.stream_url)
        setStreamUrl(buildStreamUrl(baseUrl, path))
        setSessionId(text(info.session_id))
        setMode(text(info.mode))
        setSessionState("active")
        setSessionError("")
        setLastStructuredError({})
        setDuration(toDouble(info.duration_seconds))
        setSeekOffsetInternal(toDouble(info.logical_start_seconds))
        setServerSeekRequired(toBool(info.server_seek_required))
        setPlaybackState(mapFromKeys(info, ["playback_state", "playbackState"]))
        setPlaybackPreferences(mapFromKeys(info, ["playback_preferences", "playbackPreferences"]))
        setUpNext(mapFromKeys(info, ["up_next", "upNext"]))
        setMediaSegments(listValue(valueFromKeys(info, ["segments", "media_segments", "mediaSegments"])))
        updatePlaybackDiagnostics(info)
        setLocalPositionInternal(0)
        setPaused(false)
        setActive(true)
        updateActiveSkipSegment()
        d.seekInFlight = false
        d.pendingSeekSeconds = 0
        d.pendingStreamUrl = ""
        d.lastAutomationPositionEvent = -1
        d.lastProgressReportPosition = -1
        d.lastProgressReportMs = -1
        appendAutomationEvent("playback_started", {
            session_id: d.sessionId, mode: d.mode, delivery: d.delivery, media_file_id: d.mediaFileId,
            stream_url: d.streamUrl, server_seek_required: d.serverSeekRequired, decision_reason: d.decisionReason,
            quality_label: d.qualityLabel, selected_audio_track: d.selectedAudioTrack,
            selected_subtitle_track: d.selectedSubtitleTrack, duration_seconds: d.duration,
            segment_count: d.raw.mediaSegments.length, automatic_up_next_start: automaticUpNextStart,
            autoplay_consecutive_count: d.autoplayConsecutiveCount
        })
    }

    function applyPlaybackFailure(error) {
        var safeError = redactValue(copy(error) || ({}))
        var details = mapValue(safeError.details)
        var message = text(safeError.message).trim()
        if (message === "") message = text(safeError.rawText).trim()
        if (message === "") message = "Playback failed."
        setLastStructuredError(safeError)
        setSessionState("error")
        setSessionError(message)
        setActive(false)
        var reason = text(safeError.reason).trim()
        if (reason === "") reason = text(details.reason).trim()
        if (reason === "") reason = firstReason(details.reasons)
        if (reason !== "") setDecisionReason(reason)
        var summary = mapFromKeys(details, ["plan_summary", "planSummary"])
        if (!isEmptyMap(summary)) setPlanSummary(summary)
        var jobSnapshot = mapFromKeys(details, ["job_snapshot", "jobSnapshot"])
        if (!isEmptyMap(jobSnapshot)) setJobState(jobSnapshot)
        var logTail = text(valueFromKeys(details, ["ffmpeg_log_tail", "ffmpegLogTail"])).trim()
        if (logTail !== "") setFfmpegLogTail(redactText(logTail))
        appendAutomationEvent("playback_failed", { session_id: d.sessionId, message: message, mode: d.mode,
                                                   delivery: d.delivery, decision_reason: d.decisionReason })
    }

    function applySessionPoll(info) {
        if (d.sessionId === "") return
        var id = text(info.id)
        if (id !== "" && id !== d.sessionId) return
        var state = text(info.state)
        if (state !== "") setSessionState(state)
        var error = text(info.error)
        if (error !== d.sessionError) setSessionError(error)
        var polledMode = text(info.mode)
        if (polledMode !== "") setMode(polledMode)
        if (has(info, "server_seek_required")) setServerSeekRequired(toBool(info.server_seek_required))
        if (d.duration <= 0) {
            var polledDuration = toDouble(info.duration_seconds)
            if (polledDuration > 0) setDuration(polledDuration)
        }
        updatePlaybackDiagnostics(info)
    }

    function updateLocalPosition(seconds) {
        if (!d.active) return
        if (d.seekInFlight) return
        if (typeof seconds !== "number" || !isFinite(seconds)) return
        setLocalPositionInternal(seconds)
        updateActiveSkipSegment()
        updateUpNextState()
        maybeReportProgress("", false)
        var absoluteSeconds = position
        if (d.lastAutomationPositionEvent < 0 || Math.abs(absoluteSeconds - d.lastAutomationPositionEvent) >= 2.0) {
            d.lastAutomationPositionEvent = absoluteSeconds
            appendAutomationEvent("position", { session_id: d.sessionId, position_seconds: absoluteSeconds,
                                                local_position_seconds: d.localPosition, seek_offset_seconds: d.seekOffset,
                                                paused: d.paused })
        }
    }

    function setPaused(value) {
        // A bool parameter of an invokable takes the argument's truth, as a call from QML into
        // the C++ does: an object (mpv's error value) is true, undefined is false.
        var next = !!value
        if (d.paused === next) return
        d.paused = next
        appendAutomationEvent(next ? "paused" : "resumed", { session_id: d.sessionId, position_seconds: position })
        updateUpNextState()
        maybeReportProgress(next ? "pause" : "resume", true)
    }

    function seek(seconds) {
        if (!d.active || d.sessionId === "") return
        if (d.serverSeekRequired) {
            if (client) {
                d.pendingSeekSeconds = seconds
                d.pendingStreamUrl = cacheBustUrl(d.streamUrl)
                beginServerSeek()
                appendAutomationEvent("seek_requested", { session_id: d.sessionId, position_seconds: seconds, server_seek_required: true })
                client.seekPlayback(d.sessionId, seconds)
                // Corrected: refused before it was sent (the failure came inside that call), the
                // clock stays where it is.
                if (!d.seekInFlight) return
            }
            setSeekOffsetInternal(seconds)
            setLocalPositionInternal(0)
            updateActiveSkipSegment()
            updateUpNextState()
            maybeReportProgress("seek", true)
            return
        }
        setSeekOffsetInternal(0)
        setLocalPositionInternal(seconds)
        updateActiveSkipSegment()
        updateUpNextState()
        maybeReportProgress("seek", true)
        appendAutomationEvent("seek_applied", { session_id: d.sessionId, position_seconds: seconds, server_seek_required: false })
    }

    function retrySamePlan() {
        if (!client) return
        releaseSessionBeforeRetry()
        setLastStructuredError({})
        setSessionError("")
        setSessionState("retrying")
        client.retryLastPlayback()
    }
    function retryFromCurrentPosition() {
        if (!client) return
        var retryPosition = position
        releaseSessionBeforeRetry()
        setLastStructuredError({})
        setSessionError("")
        setSessionState("retrying")
        client.retryLastPlaybackFrom(retryPosition)
    }
    function retryWithLowerQuality() {
        if (!client) return
        var bitrateBps = lowerQualityRetryBitrate()
        if (bitrateBps <= 0) return
        var retryPosition = position
        releaseSessionBeforeRetry()
        setLastStructuredError({})
        setSessionError("")
        setSessionState("retrying")
        client.retryLastPlaybackWithLowerQuality(retryPosition, bitrateBps)
    }

    function skipActiveSegment() {
        var segment = d.raw.activeSkipSegment
        if (!d.active || isEmptyMap(segment)) return
        var target = numberFromKeys(segment, ["end_seconds", "endSeconds"], -1)
        if (!isFinite(target) || target <= position) {
            setActiveSkipSegment({})
            return
        }
        var segmentId = segmentIdentity(segment)
        if (segmentId !== "") {
            var skipped = Object.assign({}, d.skippedSegmentIds)
            skipped[segmentId] = true
            d.skippedSegmentIds = skipped
        }
        var type = segmentType(segment)
        var behavior = skipBehaviorForSegment(segment, d.raw.playbackPreferences)
        appendAutomationEvent("segment_skip_requested", { session_id: d.sessionId, segment_id: segmentId, segment_type: type,
                                                          segment_behavior: behavior, position_seconds: position, target_seconds: target })
        seek(target)
        if (client) {
            client.reportPlaybackProgress(d.sessionId, position, d.duration, d.paused, "segment_skip",
                                          { segmentType: type, segmentBehavior: behavior })
            d.lastProgressReportPosition = position
            d.lastProgressReportMs = now()
        }
        updateActiveSkipSegment()
    }

    function cancelUpNextAutoplay() {
        if (!d.upNextPromptVisible && d.upNextAutoplayCancelled) return
        d.upNextAutoplayCancelled = true
        if (client && d.sessionId !== "") {
            client.reportPlaybackProgress(d.sessionId, position, d.duration, d.paused, "autoplay_cancelled")
        }
        appendAutomationEvent("up_next_cancelled", { session_id: d.sessionId, position_seconds: position,
                                                     autoplay_consecutive_count: d.autoplayConsecutiveCount })
        setUpNextPromptVisible(false)
        setUpNextCountdownRemaining(-1)
    }
    function playUpNextNow() { playUpNextInternal(false) }
    function tickUpNextCountdown() {
        if (!d.active || !d.upNextPromptVisible || d.paused || !canAutoplayUpNext()) return
        if (d.upNextCountdownRemaining < 0) return
        if (d.upNextCountdownRemaining <= 0) {
            playUpNextInternal(true)
            return
        }
        setUpNextCountdownRemaining(d.upNextCountdownRemaining - 1)
        if (d.upNextCountdownRemaining <= 0) {
            playUpNextInternal(true)
        }
    }

    function endSession() {
        endSessionCalls += 1
        if (d.sessionId !== "") {
            appendAutomationEvent("session_end_requested", { session_id: d.sessionId, position_seconds: position,
                                                             mode: d.mode, delivery: d.delivery })
        }
        if (client && d.sessionId !== "") {
            client.endSession(d.sessionId, position, d.duration, "ended")
        }
        reset()
    }

    function recordAutomationEvent(event, fields) {
        if (String(event || "").trim() === "") return
        var payload = copy(fields || ({}))
        if (d.sessionId !== "" && payload.session_id === undefined) payload.session_id = d.sessionId
        if (payload.position_seconds === undefined) payload.position_seconds = position
        appendAutomationEvent(event, payload)
    }

    function reset() {
        setActive(false)
        setSessionId("")
        setMode("")
        setSessionState("")
        setSessionError("")
        setStreamUrl("")
        setDuration(0)
        setSeekOffsetInternal(0)
        setLocalPositionInternal(0)
        setServerSeekRequired(false)
        setQualityLabel("")
        setActiveRung({})
        setDecisionReason("")
        setDelivery("")
        setMediaFileId("")
        setSelectedAudioTrack("")
        setSelectedSubtitleTrack("")
        setPlanSummary({})
        setJobState({})
        setFfmpegLogTail("")
        setLastStructuredError({})
        setPlaybackState({})
        setPlaybackPreferences({})
        setUpNext({})
        setMediaSegments([])
        setActiveSkipSegment({})
        setPaused(false)
        d.seekInFlight = false
        d.pendingSeekSeconds = 0
        d.pendingStreamUrl = ""
        d.lastAutomationPositionEvent = -1
        d.lastProgressReportPosition = -1
        d.lastProgressReportMs = -1
        d.upNextAutoplayCancelled = false
        d.pendingAutomaticUpNextPlayback = false
        d.autoplayConsecutiveCount = 0
    }

    // ---- what the client tells the C++ (connected in setApiClient, before any QML) ----
    function handleSeekCompleted(sessionId, seconds) {
        if (!d.seekInFlight || sessionId !== d.sessionId) return
        if (!fuzzyEqual(seconds + 1, d.pendingSeekSeconds + 1)) {
            keepOlderSeekSuccess(seconds)        // a newer seek is still out
            return
        }
        d.seekInFlight = false
        setStreamUrl(d.pendingStreamUrl)
        appendAutomationEvent("seek_completed", { session_id: sessionId, position_seconds: seconds, stream_url: d.streamUrl })
    }
    function handleSeekFailed(sessionId, error, seconds) {
        if (!d.seekInFlight || sessionId !== d.sessionId) return
        // Corrected: a failure of an older seek changes nothing while a newer one is out.
        if (!fuzzyEqual(Number(seconds) + 1, d.pendingSeekSeconds + 1)) return
        d.seekInFlight = false
        // Back to the last place the server really moved to: before the run, or an older seek's.
        setSeekOffsetInternal(d.restoreSeekOffset)
        setLocalPositionInternal(d.restoreLocalPosition)
        setStreamUrl(d.restoreStreamUrl === "" ? d.streamUrl : d.restoreStreamUrl)
        updateActiveSkipSegment()
        updateUpNextState()
        // cpp-n6: the reason of a playback already told as failed stays.
        if (String(error || "") !== "" && d.sessionState !== "error") setSessionError(String(error))
        appendAutomationEvent("seek_failed", { session_id: sessionId, message: String(error || "") })
        // cpp-n7: no report once the server has said the playback ended or failed.
        if (d.sessionState !== "ended" && d.sessionState !== "error") maybeReportProgress("", true)
    }
    function handlePlaybackSessionGone(sessionId) {
        if (sessionId === "" || sessionId !== d.sessionId) return
        // C1: the seek out never reached the picture, so the clock goes back where the picture
        // is before the run ends (its seekFailed comes after this and finds no run).
        if (d.seekInFlight) {
            setSeekOffsetInternal(d.restoreSeekOffset)
            setLocalPositionInternal(d.restoreLocalPosition)
        }
        // cpp-n3: the run of seeks ends; a later answer for this playback changes nothing.
        d.seekInFlight = false
        d.pendingSeekSeconds = 0
        d.pendingStreamUrl = ""
        d.seeksOut = []
        d.restoreStreamUrl = ""
        // cpp-2: a failed playback stays failed, so that it can still be tried again.
        if (d.sessionState !== "error") setSessionState("ended")
        setActive(false)
        appendAutomationEvent("session_gone", { session_id: sessionId })
    }
    // The clock is kept only at a run's first seek; each seek of the run is kept with its address.
    function beginServerSeek() {
        if (!d.seekInFlight) {
            d.restoreSeekOffset = d.seekOffset
            d.restoreLocalPosition = d.localPosition
            d.restoreStreamUrl = ""
            d.seeksOut = []
        }
        d.seeksOut = d.seeksOut.concat([{ seconds: d.pendingSeekSeconds, streamUrl: d.pendingStreamUrl }])
        d.seekInFlight = true
    }
    // An older seek's success while a newer one is out: a refused newer seek goes back there.
    function keepOlderSeekSuccess(seconds) {
        for (var i = 0; i < d.seeksOut.length; ++i) {
            if (fuzzyEqual(d.seeksOut[i].seconds + 1, seconds + 1)) {
                d.restoreSeekOffset = seconds
                d.restoreLocalPosition = 0
                d.restoreStreamUrl = d.seeksOut[i].streamUrl
                return
            }
        }
    }

    // ---- setters: each tells only when the value differs ----
    function setStreamUrl(value) { if (d.streamUrl !== value) d.streamUrl = value }
    function setSessionId(value) { if (d.sessionId !== value) d.sessionId = value }
    function setMode(value) { if (d.mode !== value) d.mode = value }
    function setDelivery(value) { if (d.delivery !== value) { d.delivery = value; diagnosticsChanged() } }
    function setMediaFileId(value) { if (d.mediaFileId !== value) { d.mediaFileId = value; diagnosticsChanged() } }
    function setSessionState(value) { if (d.sessionState !== value) { d.sessionState = value; recoveryChanged() } }
    function setSessionError(value) { if (d.sessionError !== value) d.sessionError = value }
    function setDuration(value) { if (!fuzzyEqual(d.duration, value)) d.duration = value }
    function setLocalPositionInternal(value) { if (!fuzzyEqual(d.localPosition, value)) d.localPosition = value }
    function setSeekOffsetInternal(value) { if (!fuzzyEqual(d.seekOffset, value)) d.seekOffset = value }
    function setActive(value) {
        if (d.active === value) return
        d.active = value
        updateUpNextState()
    }
    function setServerSeekRequired(value) { if (d.serverSeekRequired !== value) d.serverSeekRequired = value }
    function setQualityLabel(value) { if (d.qualityLabel !== value) { d.qualityLabel = value; qualityChanged() } }
    function setActiveRung(value) { if (keep("activeRung", value)) qualityChanged() }
    function setDecisionReason(value) { if (d.decisionReason !== value) d.decisionReason = value }
    function setSelectedAudioTrack(value) { if (d.selectedAudioTrack !== value) { d.selectedAudioTrack = value; diagnosticsChanged() } }
    function setSelectedSubtitleTrack(value) { if (d.selectedSubtitleTrack !== value) { d.selectedSubtitleTrack = value; diagnosticsChanged() } }
    function setPlanSummary(value) { if (keep("planSummary", redactValue(value))) diagnosticsChanged() }
    function setJobState(value) { if (keep("jobState", redactValue(value))) diagnosticsChanged() }
    function setFfmpegLogTail(value) {
        var safeValue = redactText(value)
        if (d.ffmpegLogTail !== safeValue) { d.ffmpegLogTail = safeValue; diagnosticsChanged() }
    }
    function setLastStructuredError(value) { if (keep("lastStructuredError", redactValue(value))) recoveryChanged() }
    function setPlaybackState(value) { if (keep("playbackState", value)) mediaInteractionsChanged() }
    function setPlaybackPreferences(value) {
        if (!keep("playbackPreferences", value)) return
        mediaInteractionsChanged()
        activeSkipSegmentChanged()
        updateActiveSkipSegment()
        updateUpNextState()
    }
    function setMediaSegments(value) {
        if (!keep("mediaSegments", value)) return
        d.skippedSegmentIds = ({})
        mediaInteractionsChanged()
        updateActiveSkipSegment()
        updateUpNextState()
    }
    function setActiveSkipSegment(value) { keep("activeSkipSegment", value) }
    function setUpNext(value) {
        if (same(value, d.raw.upNext)) return
        d.upNextAutoplayCancelled = false
        setUpNextPromptVisible(false)
        setUpNextCountdownRemaining(-1)
        keep("upNext", value)
        updateUpNextState()
    }
    function setUpNextPromptVisible(value) {
        if (d.upNextPromptVisible === value) return
        d.upNextPromptVisible = value
        upNextChanged()
    }
    function setUpNextCountdownRemaining(value) {
        if (d.upNextCountdownRemaining === value) return
        d.upNextCountdownRemaining = value
        upNextChanged()
    }

    // ---- the logic's own work ----
    function updateActiveSkipSegment() {
        var segments = d.raw.mediaSegments
        if (!d.active || segments.length === 0) {
            setActiveSkipSegment({})
            return
        }
        var current = position
        if (!isFinite(current)) {
            setActiveSkipSegment({})
            return
        }
        for (var i = 0; i < segments.length; ++i) {
            var segment = mapValue(segments[i])
            if (isEmptyMap(segment) || !segmentStatusAllowsSkip(segment)) continue
            var start = numberFromKeys(segment, ["start_seconds", "startSeconds"], -1)
            var end = numberFromKeys(segment, ["end_seconds", "endSeconds"], -1)
            if (!isFinite(start) || !isFinite(end) || end <= start) continue
            var id = segmentIdentity(segment)
            if (id !== "" && d.skippedSegmentIds[id] === true) continue
            if (current >= start && current < end) {
                var behavior = skipBehaviorForSegment(segment, d.raw.playbackPreferences)
                if (behavior === "disabled") continue
                setActiveSkipSegment(segment)
                if (behavior === "auto") {
                    skipActiveSegment()
                }
                return
            }
        }
        setActiveSkipSegment({})
    }

    function updateUpNextState() {
        if (!d.active || !upNextAvailable() || d.upNextAutoplayCancelled) {
            setUpNextPromptVisible(false)
            setUpNextCountdownRemaining(-1)
            return
        }
        var current = position
        var trigger = upNextTriggerSeconds()
        if (!isFinite(current) || current < trigger) {
            setUpNextPromptVisible(false)
            setUpNextCountdownRemaining(-1)
            return
        }
        var wasVisible = d.upNextPromptVisible
        setUpNextPromptVisible(true)
        if (!canAutoplayUpNext()) {
            if (!wasVisible && boolFromKeys(d.raw.playbackPreferences, ["autoplay_enabled", "autoplayEnabled"], true)) {
                appendAutomationEvent("up_next_autoplay_blocked", { session_id: d.sessionId, position_seconds: current,
                    autoplay_consecutive_count: d.autoplayConsecutiveCount,
                    autoplay_max_consecutive: intFromKeys(d.raw.playbackPreferences, ["autoplay_max_consecutive", "autoplayMaxConsecutive"], 3) })
            }
            setUpNextCountdownRemaining(-1)
            return
        }
        if (!wasVisible || d.upNextCountdownRemaining < 0) {
            var countdown = configuredUpNextCountdownSeconds()
            setUpNextCountdownRemaining(countdown)
            appendAutomationEvent("up_next_countdown_started", { session_id: d.sessionId, position_seconds: current,
                countdown_seconds: countdown, episode_id: stringFromKeys(d.raw.upNext, ["episode_id", "episodeId"]),
                media_item_id: stringFromKeys(d.raw.upNext, ["media_item_id", "mediaItemId"]),
                autoplay_consecutive_count: d.autoplayConsecutiveCount })
            if (countdown <= 0) {
                playUpNextInternal(true)
            }
        }
    }

    function maybeReportProgress(eventType, force) {
        if (!client || !d.active || d.sessionId === "") return
        var current = position
        if (!isFinite(current) || current < 0) return
        var event = String(eventType || "").trim()
        if (event === "") event = "progress"
        var milestone = event !== "progress"
        var nowMs = now()
        var elapsed = d.lastProgressReportMs < 0 || nowMs - d.lastProgressReportMs >= 10000
        var moved = d.lastProgressReportPosition < 0 || Math.abs(current - d.lastProgressReportPosition) >= 15
        if (!force && !milestone && (!elapsed || !moved)) return
        client.reportPlaybackProgress(d.sessionId, current, d.duration, d.paused, event)
        d.lastProgressReportPosition = current
        d.lastProgressReportMs = nowMs
    }

    function playUpNextInternal(automatic) {
        if (!client || !d.active || !upNextAvailable()) return
        if (automatic && !canAutoplayUpNext()) {
            updateUpNextState()
            return
        }
        var mediaItemId = stringFromKeys(d.raw.upNext, ["media_item_id", "mediaItemId", "series_id", "seriesId"])
        var episodeId = stringFromKeys(d.raw.upNext, ["episode_id", "episodeId"])
        if (mediaItemId === "" || episodeId === "") return
        var previousSessionId = d.sessionId
        var previousPosition = position
        var previousDuration = d.duration
        var eventType = automatic ? "autoplay_next" : "play_next"
        var consecutiveBefore = d.autoplayConsecutiveCount
        appendAutomationEvent(automatic ? "up_next_autoplay_starting" : "up_next_play_now", {
            session_id: previousSessionId, position_seconds: previousPosition, episode_id: episodeId,
            media_item_id: mediaItemId, autoplay_consecutive_count: consecutiveBefore })
        if (previousSessionId !== "") {
            client.endSession(previousSessionId, previousPosition, previousDuration, eventType)
        }
        reset()
        d.autoplayConsecutiveCount = automatic ? consecutiveBefore : 0
        d.pendingAutomaticUpNextPlayback = automatic
        client.startEpisodePlayback(mediaItemId, episodeId)
    }

    function updatePlaybackDiagnostics(info) {
        var givenMode = text(info.mode)
        if (givenMode === "") givenMode = d.mode
        var plan = mapFromKeys(info, ["playback_plan", "playbackPlan"])
        var summary = mapFromKeys(info, ["plan_summary", "planSummary"])
        var job = mapFromKeys(info, ["job_snapshot", "jobSnapshot", "job_state", "jobState"])
        if (isEmptyMap(summary)) summary = plan
        var rung = mapValue(info.active_rung)
        if (isEmptyMap(rung)) rung = mapValue(job.active_rung)
        if (isEmptyMap(rung)) rung = mapValue(summary.active_rung)
        if (isEmptyMap(rung)) rung = activeRungFromInfo(info)
        var quality = formatRungLabel(rung)
        if (quality === "") {
            var adaptive = toBool(info.adaptive) || givenMode === "adaptive_transcode" || toBool(summary.adaptive)
                || !isEmptyMap(mapValue(plan.adaptive_ladder))
            if (adaptive) quality = "Automatic"
            else if (givenMode === "direct_play") quality = "Original"
            else if (givenMode === "direct_stream") quality = "Original remux"
            else if (givenMode !== "") quality = "Transcode"
        }
        var reason = text(info.decision_reason).trim()
        if (reason === "") reason = firstReason(info.decision_reasons)
        if (reason === "") reason = text(summary.decision_reason).trim()
        if (reason === "") reason = firstReason(summary.decision_reasons)
        if (reason === "") reason = firstReason(plan.reasons)
        var givenDelivery = text(valueFromKeys(info, ["delivery"])).trim()
        if (givenDelivery === "") givenDelivery = text(summary.delivery).trim()
        if (givenDelivery === "") givenDelivery = text(plan.delivery).trim()
        if (givenDelivery === "") givenDelivery = text(job.delivery).trim()
        var fileId = text(valueFromKeys(info, ["media_file_id", "mediaFileId"])).trim()
        if (fileId === "") fileId = text(summary.media_file_id).trim()
        if (fileId === "") fileId = text(plan.media_file_id).trim()
        var selectedAudio = valueFromKeys(summary, ["selected_audio_track", "selectedAudioTrack"])
        var selectedSubtitle = valueFromKeys(summary, ["selected_subtitle_track", "selectedSubtitleTrack"])
        var audioTrack = formatTrackSelection(selectedAudio !== undefined ? selectedAudio
                                              : valueFromKeys(plan, ["selected_audio_track", "selectedAudioTrack"]), "Default")
        var subtitleTrack = formatTrackSelection(selectedSubtitle !== undefined ? selectedSubtitle
                                                 : valueFromKeys(plan, ["selected_subtitle_track", "selectedSubtitleTrack"]), "None")
        var logTail = text(valueFromKeys(info, ["ffmpeg_log_tail", "ffmpegLogTail"])).trim()
        if (logTail === "") logTail = text(valueFromKeys(job, ["ffmpeg_log_tail", "ffmpegLogTail", "log_tail", "logTail"])).trim()
        if (givenMode !== "") setMode(givenMode)
        setDelivery(givenDelivery)
        setMediaFileId(fileId)
        setSelectedAudioTrack(audioTrack)
        setSelectedSubtitleTrack(subtitleTrack)
        setPlanSummary(summary)
        setJobState(job)
        setFfmpegLogTail(logTail)
        setActiveRung(rung)
        setQualityLabel(quality)
        setDecisionReason(reason)
    }

    function releaseSessionBeforeRetry() {
        if (client && d.sessionId !== "") {
            client.endSession(d.sessionId, position, d.duration, "stopped")
        }
        setActive(false)
        setSessionId("")
        setStreamUrl("")
        d.seekInFlight = false
        d.pendingSeekSeconds = 0
        d.pendingStreamUrl = ""
    }

    function lowerQualityRetryBitrate() { return retryBitrateFromMap(d.raw.lastStructuredError) }
    function retryBitrateFromMap(map) {
        var retry = mapFromKeys(map, ["retry", "retryPolicy"])
        var lowerQuality = mapFromKeys(retry, ["lower_quality", "lowerQuality"])
        var bitrate = toInt(valueFromKeys(lowerQuality, ["max_bitrate_bps", "maxBitrateBps"]))
        if (bitrate > 0) return bitrate
        var details = mapValue(map.details)
        if (!isEmptyMap(details)) return retryBitrateFromMap(details)
        return 0
    }
    function upNextAvailable() {
        var next = d.raw.upNext
        if (isEmptyMap(next)) return false
        if (!boolFromKeys(next, ["available"], false)) return false
        return stringFromKeys(next, ["episode_id", "episodeId"]) !== ""
            && stringFromKeys(next, ["media_item_id", "mediaItemId", "series_id", "seriesId"]) !== ""
    }
    function canAutoplayUpNext() {
        if (!upNextAvailable()) return false
        var serverAutoplay = mapFromKeys(d.raw.upNext, ["autoplay"])
        if (!isEmptyMap(serverAutoplay)) {
            if (!boolFromKeys(serverAutoplay, ["enabled"], true)) return false
            if (!boolFromKeys(serverAutoplay, ["allowed"], true)) return false
        }
        if (!boolFromKeys(d.raw.upNext, ["autoplay_allowed", "autoplayAllowed"], true)) return false
        if (!boolFromKeys(d.raw.playbackPreferences, ["autoplay_enabled", "autoplayEnabled"], true)) return false
        var preferenceMax = intFromKeys(d.raw.playbackPreferences, ["autoplay_max_consecutive", "autoplayMaxConsecutive"], 3)
        var maxConsecutive = intFromKeys(serverAutoplay, ["max_consecutive", "maxConsecutive"], preferenceMax)
        if (maxConsecutive <= 0) return false
        var serverConsecutive = intFromKeys(serverAutoplay, ["consecutive_count", "consecutiveCount"], d.autoplayConsecutiveCount)
        return Math.max(d.autoplayConsecutiveCount, serverConsecutive) < maxConsecutive
    }
    function upNextTriggerSeconds() {
        var trigger = numberFromKeys(d.raw.upNext, ["start_after_seconds", "startAfterSeconds"], -1)
        if (!isFinite(trigger) || trigger < 0) {
            trigger = d.duration > 0 ? Math.max(0, d.duration - 30) : 0
        }
        var segments = d.raw.mediaSegments
        for (var i = 0; i < segments.length; ++i) {
            var segment = mapValue(segments[i])
            if (isEmptyMap(segment) || !segmentStatusAllowsSkip(segment)) continue
            if (!segmentCanTriggerUpNext(segment, d.duration)) continue
            var start = numberFromKeys(segment, ["start_seconds", "startSeconds"], -1)
            if (isFinite(start) && start >= 0) trigger = Math.min(trigger, start)
        }
        return Math.max(0, trigger)
    }
    function configuredUpNextCountdownSeconds() {
        var serverAutoplay = mapFromKeys(d.raw.upNext, ["autoplay"])
        var preference = intFromKeys(d.raw.playbackPreferences, ["autoplay_countdown_seconds", "autoplayCountdownSeconds"], -1)
        var serverCountdown = intFromKeys(serverAutoplay, ["countdown_seconds", "countdownSeconds"], -1)
        var raw = preference >= 0 ? preference
                : serverCountdown >= 0 ? serverCountdown
                : intFromKeys(d.raw.upNext, ["countdown_seconds", "countdownSeconds"], 10)
        return Math.max(0, Math.min(120, raw))
    }
    function skipLabelNow() {
        var segment = d.raw.activeSkipSegment
        if (isEmptyMap(segment)) return ""
        var behavior = skipBehaviorForSegment(segment, d.raw.playbackPreferences)
        if (behavior === "disabled" || behavior === "auto") return ""
        return skipLabelForSegment(segment)
    }

    function buildStreamUrl(baseUrl, path) {
        if (path.indexOf("http://") === 0 || path.indexOf("https://") === 0) return path
        if (baseUrl === "") return path
        return baseUrl.replace(/\/+$/, "") + (path.indexOf("/") === 0 ? path : "/" + path)
    }
    function cacheBustUrl(url) {
        if (url === "") return url
        d.cacheBust += 1
        var cleaned = url.replace(/([?&])ts=[^&]*(&|$)/, function(all, before, after) { return after === "&" ? before : "" })
        return cleaned + (cleaned.indexOf("?") >= 0 ? "&" : "?") + "ts=" + (now() + d.cacheBust)
    }

    // ---- the namespace helpers of PlayerController.cpp (21-423) ----
    function segmentType(segment) { return stringFromKeys(segment, ["segment_type", "segmentType", "type"]).toLowerCase() }
    function segmentIdentity(segment) {
        var id = stringFromKeys(segment, ["id", "segment_id", "segmentId"])
        if (id !== "") return id
        return segmentType(segment) + ":" + numberFromKeys(segment, ["start_seconds", "startSeconds"], 0).toFixed(3)
            + ":" + numberFromKeys(segment, ["end_seconds", "endSeconds"], 0).toFixed(3)
    }
    function skipLabelForSegment(segment) {
        var type = segmentType(segment)
        if (type === "intro") return "Skip Intro"
        if (type === "recap") return "Skip Recap"
        if (type === "preview") return "Skip Preview"
        if (type === "credits") return "Skip Credits"
        if (type === "outro") return "Skip Outro"
        return "Skip"
    }
    function segmentStatusAllowsSkip(segment) {
        var status = stringFromKeys(segment, ["status"]).toLowerCase()
        return status === "" || status === "active"
    }
    function skipBehaviorForSegment(segment, preferences) {
        var type = segmentType(segment)
        var keys
        if (type === "intro") keys = ["skip_intro_behavior", "skipIntroBehavior"]
        else if (type === "recap") keys = ["skip_recap_behavior", "skipRecapBehavior"]
        else if (type === "preview") keys = ["skip_preview_behavior", "skipPreviewBehavior"]
        else if (type === "credits") keys = ["skip_credits_behavior", "skipCreditsBehavior"]
        else if (type === "outro") keys = ["skip_outro_behavior", "skipOutroBehavior"]
        else return "prompt"
        var value = stringFromKeys(preferences, keys).toLowerCase().replace(/-/g, "_")
        if (value === "disabled" || value === "prompt" || value === "auto" || value === "ask_each_time") return value
        return "prompt"
    }
    function segmentCanTriggerUpNext(segment, duration) {
        var type = segmentType(segment)
        if (type !== "credits" && type !== "outro") return false
        var start = numberFromKeys(segment, ["start_seconds", "startSeconds"], -1)
        if (!isFinite(start) || start < 0) return false
        if (duration <= 0) return true
        return start >= duration * 0.5 || start >= duration - 600
    }
    function formatBitrate(bitrateBps) {
        if (bitrateBps <= 0) return ""
        if (bitrateBps >= 1000000) {
            var mbps = bitrateBps / 1000000
            return mbps.toFixed(mbps >= 10 ? 0 : 1) + " Mbps"
        }
        return Math.max(1, Math.floor(bitrateBps / 1000)) + " kbps"
    }
    function formatRungLabel(rung) {
        var label = text(rung.label).trim()
        if (label !== "") return label
        var parts = []
        var height = toInt(rung.height)
        if (height > 0) parts.push(height + "p")
        var bitrateLabel = formatBitrate(toInt(rung.bandwidth_bps))
        if (bitrateLabel !== "") parts.push(bitrateLabel)
        return parts.join(" ")
    }
    function rungFromLadder(ladder, id) {
        if (String(id).trim() === "") return {}
        var rungs = listValue(ladder.rungs)
        for (var i = 0; i < rungs.length; ++i) {
            var rung = mapValue(rungs[i])
            if (text(rung.id) === id) return rung
        }
        return {}
    }
    function activeRungFromInfo(info) {
        var active = mapValue(info.active_rung)
        if (!isEmptyMap(active)) return active
        active = mapValue(mapValue(info.job_state).active_rung)
        if (!isEmptyMap(active)) return active
        var plan = mapValue(info.playback_plan)
        var ladder = mapValue(plan.adaptive_ladder)
        var activeId = text(ladder.active_rung_id)
        if (activeId === "") activeId = text(ladder.starting_rung_id)
        active = rungFromLadder(ladder, activeId)
        if (!isEmptyMap(active)) return active
        return rungFromLadder(ladder, text(ladder.starting_rung_id))
    }
    function formatTrackSelection(value, emptyLabel) {
        if (value === undefined || value === null) return emptyLabel
        if (isMap(value)) {
            var parts = []
            var label = text(value.label).trim()
            var language = text(has(value, "language") ? value.language : value.lang).trim()
            var title = text(value.title).trim()
            var codec = text(value.codec).trim()
            if (label !== "") parts.push(label)
            if (language !== "") parts.push(language.toUpperCase())
            if (title !== "") parts.push(title)
            if (codec !== "") parts.push(codec)
            if (parts.length > 0) return parts.join(" • ")
            var id = text(has(value, "id") ? value.id : value.index).trim()
            if (id !== "") return "Stream " + id
            return emptyLabel
        }
        var number = intOk(value)
        if (number !== null) return "Stream " + number
        var said = text(value).trim()
        return said === "" ? emptyLabel : said
    }
    function firstReason(value) {
        var reasons = listValue(value)
        for (var i = 0; i < reasons.length; ++i) {
            var said = text(reasons[i]).trim()
            if (said !== "") return said
        }
        return ""
    }
    function redactText(value) {
        return String(value)
            .replace(/((?:[?&;]|\b)(?:session|sid|token|access_token|x-plex-token)=)([^\s&;"']+)/gi, "$1[redacted]")
            .replace(/(Bearer\s+)([^\s"']+)/gi, "$1[redacted]")
    }
    // Corrected (the letters): a text is a text; only a real list is a list.
    function redactValue(value) {
        if (typeof value === "string") return redactText(value)
        if (value instanceof Array) return value.map(function(entry) { return root.redactValue(entry) })
        if (isMap(value)) {
            var out = {}
            for (var key in value) out[key] = redactValue(value[key])
            return out
        }
        return value
    }

    // ---- QVariant's ways ----
    function text(value) {                       // QVariant::toString
        if (value === undefined || value === null || typeof value === "object") return ""
        return String(value)
    }
    function number(value) {                     // QVariant::toDouble(&ok); NaN when not ok
        if (typeof value === "number") return value
        if (typeof value === "boolean") return value ? 1 : 0
        if (typeof value === "string" && value.trim() !== "") return Number(value.trim())
        return NaN
    }
    function toDouble(value) { var n = number(value); return isNaN(n) ? 0 : n }
    function toBool(value) {
        if (typeof value === "boolean") return value
        if (typeof value === "number") return value !== 0
        if (typeof value === "string") { var s = value.trim().toLowerCase(); return s !== "" && s !== "0" && s !== "false" }
        return false
    }
    function intOk(value) {                      // QVariant::toInt(&ok); null when not ok
        if (typeof value === "number") return isFinite(value) ? Math.round(value) : null
        if (typeof value === "boolean") return value ? 1 : 0
        if (typeof value === "string" && /^\s*[+-]?\d+\s*$/.test(value)) return parseInt(value, 10)
        return null
    }
    function toInt(value) { var n = intOk(value); return n === null ? 0 : n }
    function isMap(value) { return value !== null && typeof value === "object" && !(value instanceof Array) }
    function mapValue(value) { return isMap(value) ? value : ({}) }
    function listValue(value) { return value instanceof Array ? value : [] }
    function isEmptyMap(value) { return !value || Object.keys(value).length === 0 }
    function has(from, name) { return from !== null && typeof from === "object" && Object.prototype.hasOwnProperty.call(from, name) }
    function mapFromKeys(source, keys) {
        for (var i = 0; i < keys.length; ++i) {
            var value = mapValue(source[keys[i]])
            if (!isEmptyMap(value)) return value
        }
        return {}
    }
    function valueFromKeys(source, keys) {
        for (var i = 0; i < keys.length; ++i) {
            var value = source[keys[i]]
            if (value !== undefined && value !== null) return value
        }
        return undefined
    }
    function stringFromKeys(source, keys) {
        for (var i = 0; i < keys.length; ++i) {
            var value = text(source[keys[i]]).trim()
            if (value !== "") return value
        }
        return ""
    }
    function numberFromKeys(source, keys, fallback) {
        for (var i = 0; i < keys.length; ++i) {
            var value = source[keys[i]]
            if (value === undefined || value === null) continue
            var n = number(value)
            if (!isNaN(n) && isFinite(n)) return n
        }
        return fallback
    }
    function boolFromKeys(source, keys, fallback) {
        for (var i = 0; i < keys.length; ++i) {
            var value = source[keys[i]]
            if (value === undefined || value === null) continue
            return toBool(value)
        }
        return fallback
    }
    function intFromKeys(source, keys, fallback) {
        for (var i = 0; i < keys.length; ++i) {
            var value = source[keys[i]]
            if (value === undefined || value === null) continue
            var n = intOk(value)
            if (n !== null) return n
        }
        return fallback
    }
    // qFuzzyCompare for doubles: 0 is never equal to anything else.
    function fuzzyEqual(a, b) { return Math.abs(a - b) * 1000000000000 <= Math.min(Math.abs(a), Math.abs(b)) }
    function now() { return nowMs >= 0 ? nowMs : Date.now() }
    function appendAutomationEvent(event, fields) { events = events.concat([{ event: event, fields: copy(fields) }]) }

    // ---- handing data out as the C++ does ----
    // The C++'s own copy is replaced and the property is given a new view of it, which tells.
    // Returns false when the value equals the one held (nothing is told).
    function keep(name, value) {
        var plain = copy(value)
        if (plain === undefined) plain = name === "mediaSegments" ? [] : {}
        if (same(plain, d.raw[name])) return false
        d.raw[name] = plain
        d[name] = view(function() { return d.raw[name] }, [])
        return true
    }
    function emptyView(name) { return view(function() { return name === "mediaSegments" ? [] : ({}) }, []) }
    function copy(value) { return value === undefined ? undefined : JSON.parse(JSON.stringify(value)) }
    function same(a, b) { return canonical(a) === canonical(b) }
    function canonical(value) {
        if (value instanceof Array) return "[" + value.map(canonical).join(",") + "]"
        if (isMap(value)) {
            var keys = Object.keys(value).filter(function(key) { return value[key] !== undefined }).sort()
            return "{" + keys.map(function(key) { return JSON.stringify(key) + ":" + root.canonical(value[key]) }).join(",") + "}"
        }
        return value === undefined ? "null" : JSON.stringify(value)
    }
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
            if (!has(value, path[i])) return undefined
            value = value[path[i]]
        }
        return value
    }
}
