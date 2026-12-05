import QtQuick

// The scripted test runner of the player. Not visual. scripts/playback_client_automation.py
// starts the app with a list of actions and reads the events this file writes through
// playerController.recordAutomationEvent, so every action name, event name, field name and
// value, the frame-capture file name, the 0.9 s default and the start rule are kept as they are.
//
// It reads the context names playerController, sessionManager, playbackAutomationActions and
// playbackAutomationCaptureDir as views/PlayerView.qml did (with the same typeof guards), and
// takes the page's PlayerCore as `core`, the surface as `mpv` and the page's `stackView` (kept for
// the page; stop no longer pops it).
//
// views/PlayerView.qml was retired; its line numbers here are of client commit 9f9c81c.
//
// Carried over from views/PlayerView.qml under their own names and with their own bodies,
// changed only where said here. The two drop-downs are gone: the runner reads and sets the
// core's audioTracks, subtitleTracks, audioIndex and subtitleIndex, and calls the core's
// carried helpers (refreshTracks, applySubtitleSid, requestSubtitleReload) instead of the page's.
//
//   name                            lines in PlayerView.qml   what changed
//   automationActionsText …         24-33                     as it was
//     automationFrameCaptureRequested
//   parseAutomationActions          256-267                   as it was
//   automationActionName            269-279                   as it was
//   automationActionDelayMs         281-295                   as it was
//   maybeStartAutomation            297-327                   as it was; the core's positionRead
//                                                             runs it where the 500 ms timer did
//   finishAutomation                329-333                   as it was
//   automationFileSafe              335-342                   as it was
//   trackCounts                     344-368                   as it was (the core has none)
//   hasObjectData                   370-383                   PlayerText's, called, not copied
//   maybeCaptureAutomationFrame     385-404                   as it was
//   recordAutomationObservation     406-452                   as it was; the core's positionRead
//                                                             runs it where the 500 ms timer did
//   automationSeekTarget            454-467                   as it was
//   requestSeek                     469-478                   the core's seekTo, so that the page's
//                                                             busy state follows a server seek; its
//                                                             guards follow the core's: once a poll
//                                                             said "ended" (active stays true),
//                                                             seek_forward and seek_backward write
//                                                             only automation_action, with no
//                                                             seek_applied or seek_requested.
//                                                             S1: on a stream the server restarts,
//                                                             while a seek is out and unanswered a
//                                                             new seek writes only automation_action;
//                                                             the place is kept (the newest replaces
//                                                             it) and sent when the seek out is
//                                                             answered, so its seek_requested comes
//                                                             then; the next step counts from the
//                                                             logic's clock, not from the kept place.
//                                                             O1: while the film opens (the page
//                                                             "starting", "again", "lower", "next"
//                                                             or "subtitles"), a seek or a skip asks
//                                                             nothing of mpv, the logic or the
//                                                             server; the place is kept and goes
//                                                             once the picture moves, as an ordinary
//                                                             seek or skip, so its seek_applied,
//                                                             paused, seek_requested and
//                                                             segment_skip_requested come then. The
//                                                             start rule waits for the logic's clock
//                                                             to pass one second; a resumed film's
//                                                             clock is at the saved place from the
//                                                             first read, so a run on a resumed film
//                                                             can start while it still opens: then
//                                                             the action's seek or skip is kept and
//                                                             applied once the picture is there, and
//                                                             its events come then
//   runAutomationAction             480-628                   pause, resume, lower_quality, wait,
//                                                             play_next, cancel_up_next, retry and
//                                                             unknown as they were; then:
//     audio_next                    504-530                   the core's lists and audioIndex;
//                                                             core.chooseAudio, whose body is what
//                                                             the runner did after setting the index
//                                                             (the drop-down's onActivated did not
//                                                             run then, and does not run now)
//     subtitle_next                 531-563                   the core's lists, subtitleIndex and
//                                                             helpers; the runner's own body is kept
//                                                             (core.chooseSubtitle would log "user"
//                                                             where this logs "automation")
//     skip_active_segment           583-587                   core.skipActiveSegment, so that the
//                                                             picture moves as it does for the button;
//                                                             on a stream the server restarts that is
//                                                             a seek, which the classic skip was not: the
//                                                             core pauses mpv and the logic first (the
//                                                             logic writes "paused" and sends a forced
//                                                             "pause" report, then "resumed" once the
//                                                             new picture moves; the harness takes that
//                                                             "paused" for a later pause action's),
//                                                             the page is busy "seeking", and while
//                                                             a seek is out and
//                                                             unanswered the skip is kept and sent when
//                                                             that seek is answered (S1), so its
//                                                             segment_skip_requested comes then;
//                                                             after a poll said "ended" it writes only
//                                                             automation_skip_active_segment, with no
//                                                             segment_skip_requested
//     stop                          618-623                   core.stopHere(): the classic page's two calls
//                                                             (endSession, stop the surface), no pop;
//                                                             the core is told the page asked to stop,
//                                                             so the reset is not the next episode
//   automationActionTimer           1817-1836                 as it was
//   the 500 ms timer's lines        1771-1772                 onPositionRead of the core: the core
//                                                             sends it where a time was read, after
//                                                             the time was given to the logic; it
//                                                             reads nothing once the server ended
//                                                             the playback
//   onSessionIdChanged's lines      1909-1914                 as they were
Item {
    id: root
    visible: false

    // ---- what the page gives ----
    property var core: null
    property var mpv: core ? core.mpv : null
    property var stackView: null
    // hasObjectData is PlayerText's; the core is given the same PlayerText for its words.
    property var playerText: core ? core.playerText : null

    // ---- carried (PlayerView.qml 24-33) ----
    property string automationActionsText: (typeof playbackAutomationActions === "string") ? playbackAutomationActions : ""
    property var automationActions: []
    property int automationActionIndex: 0
    property int automationDefaultActionIntervalMs: 900
    property bool automationStarted: false
    property bool automationRetryIssued: false
    property int automationResumeActionIndex: -1
    property string automationCaptureDir: (typeof playbackAutomationCaptureDir === "string") ? playbackAutomationCaptureDir : ""
    property real lastAutomationObservationPosition: -1
    property bool automationFrameCaptureRequested: false

    function parseAutomationActions() {
        var raw = automationActionsText || ""
        var parts = raw.split(/[\s,;]+/)
        var actions = []
        for (var i = 0; i < parts.length; i++) {
            var action = String(parts[i] || "").trim().toLowerCase()
            if (action !== "") {
                actions.push(action)
            }
        }
        return actions
    }

    function automationActionName(action) {
        var text = String(action || "").trim().toLowerCase()
        var separator = text.indexOf(":")
        if (separator < 0) {
            separator = text.indexOf("=")
        }
        if (separator > 0) {
            text = text.substring(0, separator)
        }
        return text
    }

    function automationActionDelayMs(action) {
        var text = String(action || "").trim().toLowerCase()
        var separator = text.indexOf(":")
        if (separator < 0) {
            separator = text.indexOf("=")
        }
        if (separator < 0) {
            return automationDefaultActionIntervalMs
        }
        var seconds = Number(text.substring(separator + 1))
        if (!isFinite(seconds) || seconds <= 0) {
            return automationDefaultActionIntervalMs
        }
        return Math.max(automationDefaultActionIntervalMs, Math.min(120000, Math.round(seconds * 1000)))
    }

    function maybeStartAutomation() {
        if (automationStarted || automationActionsText === "" || !playerController.active) {
            return
        }
        automationActions = parseAutomationActions()
        if (automationActions.length === 0) {
            return
        }
        var startIndex = automationResumeActionIndex >= 0
            ? Math.min(automationResumeActionIndex, automationActions.length)
            : 0
        if (startIndex >= automationActions.length) {
            automationResumeActionIndex = -1
            return
        }
        var firstAction = automationActions[startIndex]
        var startsWithRecoveryRetry = firstAction === "retry_same" || firstAction === "retry_from_current"
        if (!startsWithRecoveryRetry && playerController.position < 1.0 && playerController.duration > 3.0) {
            return
        }
        var resumed = automationResumeActionIndex >= 0
        automationStarted = true
        automationActionIndex = startIndex
        automationResumeActionIndex = -1
        playerController.recordAutomationEvent("automation_started", {
            actions: automationActions.join(","),
            start_index: automationActionIndex,
            resumed: resumed
        })
        automationActionTimer.restart()
    }

    function finishAutomation() {
        playerController.recordAutomationEvent("automation_finished", {
            action_count: automationActionIndex
        })
    }

    function automationFileSafe(value) {
        var text = String(value || "unknown")
        text = text.replace(/[^A-Za-z0-9_.-]/g, "_")
        if (text === "" || text === "_") {
            return "unknown"
        }
        return text
    }

    function trackCounts() {
        var counts = {
            audio: 0,
            subtitle: 0,
            video: 0
        }
        var trackList = mpv.getProperty("track-list")
        if (!trackList || trackList.length === undefined) {
            return counts
        }
        for (var i = 0; i < trackList.length; i++) {
            var track = trackList[i]
            if (!track || !track.type) {
                continue
            }
            if (track.type === "audio") {
                counts.audio += 1
            } else if (track.type === "sub") {
                counts.subtitle += 1
            } else if (track.type === "video") {
                counts.video += 1
            }
        }
        return counts
    }

    // PlayerText carries this helper; it is called here, not copied a third time.
    function hasObjectData(value) {
        return playerText.hasObjectData(value)
    }

    function maybeCaptureAutomationFrame(videoReady) {
        if (automationFrameCaptureRequested || automationCaptureDir === "" || !videoReady) {
            return
        }
        if (playerController.position < 1.0 && playerController.duration > 3.0) {
            return
        }
        automationFrameCaptureRequested = true
        var path = automationCaptureDir + "/frame-" +
            automationFileSafe(playerController.sessionId) + "-" +
            automationFileSafe(playerController.mode) + "-" +
            Math.max(0, Math.round(playerController.position * 1000)) + ".png"
        mpv.captureVideoFrame(path)
        playerController.recordAutomationEvent("video_frame_capture_requested", {
            capture_path: path,
            mode: playerController.mode,
            delivery: playerController.delivery,
            position_seconds: playerController.position
        })
    }

    function recordAutomationObservation(force) {
        if (!playerController.active) {
            return
        }
        if (!force && automationActionsText === "" && automationCaptureDir === "") {
            return
        }
        var current = playerController.position
        if (!force && lastAutomationObservationPosition >= 0 &&
                Math.abs(current - lastAutomationObservationPosition) < 1.5) {
            return
        }
        lastAutomationObservationPosition = current

        var counts = trackCounts()
        var videoParams = mpv.getProperty("video-params") || ({})
        var audioParams = mpv.getProperty("audio-params") || ({})
        var videoReady = (mpv.getProperty("vo-configured") === true) ||
            hasObjectData(videoParams) || counts.video > 0
        var audioReady = hasObjectData(audioParams) || counts.audio > 0
        var subtitleVisible = mpv.getProperty("sub-visibility") === true
        var subtitleSid = mpv.getProperty("sid")
        var audioAid = mpv.getProperty("aid")
        var videoVid = mpv.getProperty("vid")
        playerController.recordAutomationEvent("player_observation", {
            session_id: playerController.sessionId,
            mode: playerController.mode,
            delivery: playerController.delivery,
            position_seconds: current,
            video_ready: videoReady,
            audio_ready: audioReady,
            audio_track_count: counts.audio,
            video_track_count: counts.video,
            subtitle_track_count: counts.subtitle,
            selected_audio_id: String(audioAid),
            selected_video_id: String(videoVid),
            selected_subtitle_id: String(subtitleSid),
            subtitle_visible: subtitleVisible,
            server_seek_required: playerController.serverSeekRequired,
            paused: playerController.paused,
            decision_reason: playerController.decisionReason,
            quality_label: playerController.qualityLabel,
            video_params: videoParams,
            audio_params: audioParams
        })
        maybeCaptureAutomationFrame(videoReady)
    }

    function automationSeekTarget(direction) {
        var current = playerController.position
        if (!isFinite(current)) {
            current = 0
        }
        var duration = playerController.duration
        if (!isFinite(duration) || duration <= 0) {
            duration = current + 12
        }
        if (direction < 0) {
            return Math.max(0, current - 2.0)
        }
        return Math.min(Math.max(0, duration - 1.0), current + 4.0)
    }

    // The core's seekTo holds the classic page's two branches (pause before a server seek) and makes the
    // page busy while a server seek is out.
    function requestSeek(target) {
        core.seekTo(target)
    }

    function runAutomationAction(action) {
        var actionName = automationActionName(action)
        playerController.recordAutomationEvent("automation_action", {
            action: actionName,
            raw_action: action
        })
        if (actionName === "pause") {
            mpv.setPropertyAsync("pause", true)
            playerController.setPaused(true)
            return
        }
        if (actionName === "resume") {
            mpv.setPropertyAsync("pause", false)
            playerController.setPaused(false)
            return
        }
        if (actionName === "seek_forward") {
            requestSeek(automationSeekTarget(1))
            return
        }
        if (actionName === "seek_backward") {
            requestSeek(automationSeekTarget(-1))
            return
        }
        if (actionName === "audio_next") {
            core.refreshTracks()
            if (core.audioTracks.count <= 1) {
                playerController.recordAutomationEvent("audio_track_switch_unavailable", {
                    reason: "no_alternate_audio_tracks"
                })
                return
            }
            var nextAudioIndex = core.audioIndex + 1
            if (nextAudioIndex >= core.audioTracks.count) {
                nextAudioIndex = 0
            }
            var audioEntry = core.audioTracks.get(nextAudioIndex)
            // The same effect as the classic page's lines after the index was set: the chosen row,
            // preferredAudioLabel and mpv's aid.
            core.chooseAudio(nextAudioIndex)
            playerController.recordAutomationEvent("audio_track_switch_requested", {
                label: audioEntry.label,
                track_id: String(audioEntry.trackId)
            })
            return
        }
        if (actionName === "subtitle_next") {
            core.refreshTracks()
            if (core.subtitleTracks.count <= 1) {
                playerController.recordAutomationEvent("subtitle_track_switch_unavailable", {
                    reason: "no_subtitle_tracks"
                })
                return
            }
            var nextSubtitleIndex = core.subtitleIndex + 1
            if (nextSubtitleIndex >= core.subtitleTracks.count) {
                nextSubtitleIndex = 0
            }
            var subtitleEntry = core.subtitleTracks.get(nextSubtitleIndex)
            core.subtitleIndex = nextSubtitleIndex
            if (subtitleEntry.trackId === "no") {
                sessionManager.subtitleMode = "off"
                sessionManager.subtitleLang = ""
                sessionManager.subtitleTitle = ""
                core.applySubtitleSid("no", "automation=off")
            } else {
                sessionManager.subtitleMode = "track"
                sessionManager.subtitleLang = subtitleEntry.lang || ""
                sessionManager.subtitleTitle = subtitleEntry.title || subtitleEntry.label || ""
                core.applySubtitleSid(Number(subtitleEntry.trackId), "automation=track")
                core.requestSubtitleReload("automation-switch")
            }
            core.userSelectedSubtitle = true
            playerController.recordAutomationEvent("subtitle_track_switch_requested", {
                label: subtitleEntry.label,
                track_id: String(subtitleEntry.trackId)
            })
            return
        }
        if (actionName === "lower_quality") {
            if (!playerController.lowerQualityRetryAvailable) {
                playerController.recordAutomationEvent("lower_quality_unavailable", {
                    reason: "no_lower_quality_retry"
                })
                return
            }
            playerController.recordAutomationEvent("lower_quality_requested", {})
            playerController.retryWithLowerQuality()
            return
        }
        if (actionName === "wait") {
            automationActionTimer.interval = automationActionDelayMs(action)
            playerController.recordAutomationEvent("automation_wait", {
                position_seconds: playerController.position,
                delay_ms: automationActionTimer.interval
            })
            return
        }
        if (actionName === "skip_active_segment" || actionName === "skip_segment") {
            playerController.recordAutomationEvent("automation_skip_active_segment", {})
            // The core's skip also moves the picture on a film the player seeks itself.
            core.skipActiveSegment()
            return
        }
        if (actionName === "up_next_play_now" || actionName === "play_next") {
            playerController.recordAutomationEvent("automation_up_next_play_now", {})
            playerController.playUpNextNow()
            return
        }
        if (actionName === "up_next_cancel" || actionName === "cancel_up_next") {
            playerController.recordAutomationEvent("automation_up_next_cancel", {})
            playerController.cancelUpNextAutoplay()
            return
        }
        if (actionName === "retry_same" || actionName === "retry_from_current") {
            if (automationRetryIssued) {
                playerController.recordAutomationEvent("retry_recovery_already_requested", {
                    action: actionName
                })
                return
            }
            automationRetryIssued = true
            automationResumeActionIndex = automationActionIndex
            playerController.recordAutomationEvent("retry_recovery_requested", {
                action: actionName,
                position_seconds: playerController.position
            })
            if (actionName === "retry_from_current") {
                playerController.retryFromCurrentPosition()
            } else {
                playerController.retrySamePlan()
            }
            return
        }
        if (actionName === "stop") {
            playerController.recordAutomationEvent("stop_requested", {})
            // The classic page's two calls, endSession and stop the surface, with no pop. Through the core,
            // so that the logic's reset is not taken for the next episode starting.
            core.stopHere()
            return
        }
        playerController.recordAutomationEvent("automation_action_unknown", {
            action: actionName,
            raw_action: action
        })
    }

    // ---- the automation timer (PlayerView.qml 1817-1836), as it was ----
    readonly property Timer automationActionTimer: Timer {
        interval: automationDefaultActionIntervalMs
        repeat: false
        onTriggered: {
            if (!automationStarted || automationActionIndex >= automationActions.length) {
                finishAutomation()
                return
            }
            var action = automationActions[automationActionIndex]
            automationActionIndex += 1
            interval = automationDefaultActionIntervalMs
            runAutomationAction(action)
            if (automationActionIndex < automationActions.length && playerController.active) {
                restart()
            } else {
                finishAutomation()
            }
        }
    }

    // Where the 500 ms timer read a time (PlayerView.qml 1771-1772).
    Connections {
        target: root.core
        function onPositionRead() {
            root.recordAutomationObservation(false)
            root.maybeStartAutomation()
        }
    }

    // The runner's lines of onSessionIdChanged (PlayerView.qml 1909-1914).
    Connections {
        target: playerController
        function onSessionIdChanged() {
            root.automationStarted = false
            if (root.automationResumeActionIndex < 0) {
                root.automationActionIndex = 0
            }
            root.lastAutomationObservationPosition = -1
            root.automationFrameCaptureRequested = false
        }
    }
}
