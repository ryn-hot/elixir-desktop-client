import QtQuick
import QtTest
import "../../src/qml/glasshouse/player" as Player
import "support" as Support

// The scripted test runner of the Glasshouse player (glasshouse/player/PlayerAutomation.qml).
// scripts/playback_client_automation.py starts the app with a list of actions and reads the
// events the runner writes; a name that went missing would fail with no error at build time.
// So the names are written out here by hand, from views/PlayerView.qml (at client commit 9f9c81c) 256-630, 1817-1836 and
// 1909-1914, and the runner is held to them with the real PlayerCore and PlayerText and the
// stand-ins of the controller, the client, the surface and the session manager.
//
// Every timer of the core is held (an hour) and moved by hand. The runner's own timer is moved
// by hand too (step), except in the tests of its spacing, which let it run.
TestCase {
    id: testCase
    name: "GlasshousePlayerAutomation"
    when: windowShown

    // The context names main.cpp gives (ELIXIR_PLAYBACK_AUTOMATION_ACTIONS and _CAPTURE_DIR).
    // They are var here so that a test can also give none at all (undefined) or a non-text.
    property var playbackAutomationActions: undefined
    property var playbackAutomationCaptureDir: undefined

    Support.PlaybackSession { id: sessionManager }
    Support.PlaybackClient { id: apiClient; controller: playerController; session: sessionManager }
    Support.PlayerDouble { id: playerController; client: apiClient }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: mpvComponent; Support.MpvDouble {} }
    Component { id: textComponent; Player.PlayerText {} }
    Component { id: coreComponent; Player.PlayerCore {} }
    Component { id: automationComponent; Player.PlayerAutomation {} }
    // The page's stackView: only pop() is used.
    Component { id: stackComponent; QtObject { property int pops: 0; function pop() { pops += 1 } } }

    readonly property int hour: 3600000

    // =====================================================================================
    // The names, written out by hand from views/PlayerView.qml (at client commit 9f9c81c).
    // =====================================================================================

    // Every event the runner itself writes through recordAutomationEvent, with its fields
    // (PlayerView.qml lines). The controller adds session_id and position_seconds to a payload
    // that has none (PlayerController.cpp 962-974); nothing else may be added.
    readonly property var runnerEvents: ({
        automation_started: ["actions", "start_index", "resumed"],                      // 321-325
        automation_finished: ["action_count"],                                          // 330-332
        automation_action: ["action", "raw_action"],                                    // 482-485
        audio_track_switch_unavailable: ["reason"],                                     // 507-509
        audio_track_switch_requested: ["label", "track_id"],                            // 525-528
        subtitle_track_switch_unavailable: ["reason"],                                  // 534-536
        subtitle_track_switch_requested: ["label", "track_id"],                         // 558-561
        lower_quality_unavailable: ["reason"],                                          // 566-568
        lower_quality_requested: [],                                                    // 571
        automation_wait: ["position_seconds", "delay_ms"],                              // 577-580
        automation_skip_active_segment: [],                                             // 584
        automation_up_next_play_now: [],                                                // 589
        automation_up_next_cancel: [],                                                  // 594
        retry_recovery_already_requested: ["action"],                                   // 600-602
        retry_recovery_requested: ["action", "position_seconds"],                       // 607-610
        stop_requested: [],                                                             // 619
        automation_action_unknown: ["action", "raw_action"],                            // 624-627
        player_observation: ["session_id", "mode", "delivery", "position_seconds",      // 430-450
                             "video_ready", "audio_ready", "audio_track_count", "video_track_count",
                             "subtitle_track_count", "selected_audio_id", "selected_video_id",
                             "selected_subtitle_id", "subtitle_visible", "server_seek_required",
                             "paused", "decision_reason", "quality_label", "video_params", "audio_params"],
        video_frame_capture_requested: ["capture_path", "mode", "delivery", "position_seconds"] // 398-403
    })

    // Every action name with its other names (PlayerView.qml 486-623), the runner's own events
    // after automation_action (one list per outcome), and the logic's events it must lead to.
    readonly property var runnerActions: [
        { names: ["pause"], outcomes: [[]], logic: ["paused"] },
        { names: ["resume"], outcomes: [[]], logic: ["resumed"] },
        { names: ["seek_forward"], outcomes: [[]], logic: ["seek_applied|seek_requested"] },
        { names: ["seek_backward"], outcomes: [[]], logic: ["seek_applied|seek_requested"] },
        { names: ["audio_next"], outcomes: [["audio_track_switch_requested"], ["audio_track_switch_unavailable"]], logic: [] },
        { names: ["subtitle_next"], outcomes: [["subtitle_track_switch_requested"], ["subtitle_track_switch_unavailable"]], logic: [] },
        { names: ["lower_quality"], outcomes: [["lower_quality_requested"], ["lower_quality_unavailable"]], logic: [] },
        { names: ["wait"], outcomes: [["automation_wait"]], logic: [] },
        { names: ["skip_active_segment", "skip_segment"], outcomes: [["automation_skip_active_segment"]],
          logic: ["segment_skip_requested", "seek_applied|seek_completed"] },
        { names: ["up_next_play_now", "play_next"], outcomes: [["automation_up_next_play_now"]], logic: ["up_next_play_now"] },
        { names: ["up_next_cancel", "cancel_up_next"], outcomes: [["automation_up_next_cancel"]], logic: ["up_next_cancelled"] },
        { names: ["retry_same"], outcomes: [["retry_recovery_requested"], ["retry_recovery_already_requested"]], logic: [] },
        { names: ["retry_from_current"], outcomes: [["retry_recovery_requested"], ["retry_recovery_already_requested"]], logic: [] },
        { names: ["stop"], outcomes: [["stop_requested"]], logic: ["session_end_requested"] }
    ]
    // Any other name (624-627).
    readonly property var unknownOutcome: ["automation_action_unknown"]

    // What the harness waits for (scripts/playback_client_automation.py expected_events_for_actions,
    // copied by hand). A run passes when each entry is met by one event; "a|b" is either.
    function harnessEvents(actions) {
        var expected = []
        var parts = actions.replace(/;/g, ",").replace(/ /g, ",").split(",")
        for (var i = 0; i < parts.length; ++i) {
            var action = harnessActionName(parts[i])
            if (action === "pause") expected.push("paused")
            else if (action === "resume") expected.push("resumed")
            else if (action === "seek_forward" || action === "seek_backward") expected.push("seek_applied|seek_completed")
            else if (action === "audio_next") expected.push("audio_track_switch_requested")
            else if (action === "subtitle_next") expected.push("subtitle_track_switch_requested")
            else if (action === "lower_quality") expected.push("lower_quality_requested|lower_quality_unavailable")
            else if (action === "retry_same" || action === "retry_from_current") expected.push("retry_recovery_requested")
            else if (action === "wait") expected.push("automation_wait")
            else if (action === "skip_active_segment" || action === "skip_segment") {
                expected.push("automation_skip_active_segment")
                expected.push("segment_skip_requested")
                expected.push("seek_applied|seek_completed")
            } else if (action === "up_next_play_now" || action === "play_next") {
                expected.push("automation_up_next_play_now")
                expected.push("up_next_play_now")
            } else if (action === "up_next_cancel" || action === "cancel_up_next") {
                expected.push("automation_up_next_cancel")
                expected.push("up_next_cancelled")
            } else if (action === "stop") expected.push("session_end_requested")
        }
        if (actions.trim() !== "") expected.push("automation_finished")
        return expected
    }
    function harnessActionName(raw) {
        var action = raw.trim().toLowerCase()
        var separator = action.indexOf(":")
        var equals = action.indexOf("=")
        if (separator < 0 || (equals >= 0 && equals < separator)) separator = equals
        if (separator > 0) action = action.substring(0, separator)
        return action
    }
    // What is still pending after the events, as the harness marks them (mark_expected_events).
    function harnessPending(actions) {
        var pending = harnessEvents(actions)
        var events = playerController.events
        for (var i = 0; i < events.length; ++i) {
            for (var j = 0; j < pending.length; ++j) {
                if (pending[j].split("|").indexOf(events[i].event) >= 0) {
                    pending.splice(j, 1)
                    break
                }
            }
        }
        return pending
    }

    // ---- what the server answers ----
    function directFilm(extra) {
        return Object.assign({ session_id: "s1", mode: "direct_play", delivery: "direct_file",
                               stream_url: "/stream/direct/f1?sid=s1&session=tok1", duration_seconds: 7080,
                               logical_start_seconds: 0, server_seek_required: false }, extra || {})
    }
    function convertedFilm(extra) {
        return Object.assign({ session_id: "s1", mode: "video_transcode", delivery: "hls_fmp4",
                               stream_url: "/sessions/s1/master.m3u8?session=tok1", duration_seconds: 7080,
                               logical_start_seconds: 0, server_seek_required: true }, extra || {})
    }
    function episode(extra) {
        return Object.assign({ session_id: "s1", mode: "direct_play", delivery: "direct_file",
                               stream_url: "/stream/direct/f9?sid=s1&session=tok1", duration_seconds: 30,
                               logical_start_seconds: 0, server_seek_required: false,
                               segments: [{ id: "i1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                               up_next: { available: true, media_item_id: "show1", episode_id: "e5", title: "Rain Week",
                                          season_number: 2, episode_number: 5, start_after_seconds: 22 },
                               playback_preferences: {} }, extra || {})
    }
    readonly property var filmTracks: [
        { id: 1, type: "video", selected: true },
        { id: 1, type: "audio", lang: "eng", "demux-channel-count": 6, selected: true, "default": true },
        { id: 2, type: "audio", lang: "eng", title: "Commentary", "demux-channel-count": 2 },
        { id: 1, type: "sub", lang: "eng" },
        { id: 2, type: "sub", lang: "spa" }
    ]

    // ---- helpers ----
    function init() {
        playbackAutomationActions = undefined
        playbackAutomationCaptureDir = undefined
        playerController.reset()
        playerController.events = []
        playerController.endSessionCalls = 0
        playerController.nowMs = -1
        apiClient.clearCalls()
        apiClient.lastPlaybackBody = ({})
        apiClient.actsAsFrame = true
        sessionManager.subtitleMode = "default"
        sessionManager.subtitleLang = ""
        sessionManager.subtitleTitle = ""
        sessionManager.playbackVolume = 100
        sessionManager.playbackMuted = false
        sessionManager.writes = []
    }
    function cleanup() {
        settle()
    }
    function settle() {
        wait(0)
        wait(0)
        wait(0)
    }
    // A first start: the play answer, then the frame's beginPlayback a turn later, then the page.
    function begin(info) {
        apiClient.startPlayback("m1", "")
        apiClient.answerPlay(info)
        settle()
        compare(playerController.sessionId, info.session_id)
    }
    // The page's three non-visual parts, wired as the page wires them.
    function make(props) {
        var mpv = createTemporaryObject(mpvComponent, host)
        var words = createTemporaryObject(textComponent, host)
        var core = createTemporaryObject(coreComponent, host, {
            mpv: mpv, playerText: words, readMs: hour, askMs: hour, countdownMs: hour, rereadMs: hour,
            verifyMs: hour, reloadMs: hour, limitMs: hour, resumeWaitMs: hour, seekNoticeMs: hour,
            firstTracksMs: hour, firstTracksHlsMs: hour, watchMs: hour })
        verify(core !== null)
        var stack = createTemporaryObject(stackComponent, testCase)
        var auto = createTemporaryObject(automationComponent, host,
                                         Object.assign({ core: core, mpv: mpv, stackView: stack }, props || {}))
        verify(auto !== null)
        return { mpv: mpv, core: core, auto: auto, stack: stack, text: words }
    }
    function opened(info, actions, captureDir, props) {
        playbackAutomationActions = actions
        playbackAutomationCaptureDir = captureDir
        begin(info)
        var page = make(props)
        settle()
        firstRead(page)
        return page
    }
    function tick(page) { page.core.positionTimer.triggered() }
    // The first read after a load is thrown away by the core (mpv may still answer for the file
    // it is leaving). Here mpv has no time yet, so the read feeds nothing and writes nothing.
    function firstRead(page) {
        verify(page.core.freshLoad, "a load was watched")
        tick(page)
        verify(!page.core.freshLoad)
    }
    function playTo(page, seconds) {
        page.mpv.play(seconds)
        tick(page)
    }
    // The start rule waits for a second of playing, so in the app the picture has moved before
    // an action runs and the page is no longer "starting": two reads with an advancing time.
    function playingAt(page, seconds) {
        playTo(page, seconds - 0.5)
        playTo(page, seconds)
        compare(page.core.busy, "", "the picture moved: the page is no longer starting")
    }
    // One step of the runner's timer, moved by hand; it says whether the timer was started again.
    function step(page) {
        page.auto.automationActionTimer.stop()
        page.auto.automationActionTimer.triggered()
        var again = page.auto.automationActionTimer.running
        page.auto.automationActionTimer.stop()
        return again
    }
    function runnerNamed(name) { return playerController.eventsNamed(name) }
    // The runner's own events in order, without the observations and the capture.
    function runnerSequence() {
        return playerController.events.filter(function(e) {
            return testCase.runnerEvents[e.event] !== undefined
                && e.event !== "player_observation" && e.event !== "video_frame_capture_requested"
        })
    }
    function indexOfEvent(name, from) {
        var events = playerController.events
        for (var i = from || 0; i < events.length; ++i) {
            if (events[i].event === name) return i
        }
        return -1
    }
    // The fields of one of the runner's events: every field it writes, nothing else but what
    // the controller adds, and the values given (a value of undefined is only looked for).
    function checkFields(event, values, what) {
        var expected = runnerEvents[event.event]
        verify(expected !== undefined, what + ": " + event.event + " is one of the runner's events")
        var keys = Object.keys(event.fields)
        for (var i = 0; i < expected.length; ++i) {
            verify(keys.indexOf(expected[i]) >= 0, what + ": " + event.event + " writes " + expected[i])
        }
        for (var j = 0; j < keys.length; ++j) {
            verify(expected.indexOf(keys[j]) >= 0 || keys[j] === "session_id" || keys[j] === "position_seconds",
                   what + ": " + event.event + " writes no field " + keys[j])
        }
        var given = values || ({})
        for (var name in given) {
            verify(expected.indexOf(name) >= 0, what + ": " + name + " is a field of " + event.event)
            if (given[name] !== undefined) {
                compare(event.fields[name], given[name], what + ": " + event.event + "." + name)
            }
        }
    }

    // =====================================================================================
    // Every action writes its events, with their fields.
    // =====================================================================================

    // One row per name and outcome. setup: what plays when the runner starts; at: where.
    // finishedCount: automation_finished's action_count. An action that ends the playback with
    // no retry (lower quality, play next, stop) writes 0, as today: the controller's reset
    // empties sessionId inside the action, and onSessionIdChanged sets the index back to 0.
    function test_each_action_writes_its_events_data() {
        return [
            { tag: "pause", action: "pause", setup: "film", at: 10, own: [], logic: ["paused"] },
            { tag: "resume", action: "resume", setup: "paused", at: 10, own: [], logic: ["resumed"] },
            { tag: "seek_forward", action: "seek_forward", setup: "film", at: 10, own: [], logic: ["seek_applied"] },
            { tag: "seek_backward", action: "seek_backward", setup: "film", at: 10, own: [], logic: ["seek_applied"] },
            // The harness also waits for the server's answer (seek_completed), which no row gives.
            { tag: "seek_forward on a converted stream", action: "seek_forward", setup: "converted", at: 10, own: [],
              logic: ["paused", "seek_requested"], harnessFails: true },
            { tag: "audio_next", action: "audio_next", setup: "tracks", at: 10,
              own: [{ event: "audio_track_switch_requested", values: { label: "ENG • Commentary", track_id: "2" } }], logic: [] },
            { tag: "audio_next with no tracks", action: "audio_next", setup: "film", at: 10, harnessFails: true,
              own: [{ event: "audio_track_switch_unavailable", values: { reason: "no_alternate_audio_tracks" } }], logic: [] },
            { tag: "subtitle_next", action: "subtitle_next", setup: "tracks", at: 10,
              own: [{ event: "subtitle_track_switch_requested", values: { label: "SPA", track_id: "2" } }], logic: [] },
            { tag: "subtitle_next with no tracks", action: "subtitle_next", setup: "film", at: 10, harnessFails: true,
              own: [{ event: "subtitle_track_switch_unavailable", values: { reason: "no_subtitle_tracks" } }], logic: [] },
            { tag: "lower_quality", action: "lower_quality", setup: "lowerOffered", at: 10,
              own: [{ event: "lower_quality_requested", values: {} }], logic: [], finishedCount: 0 },
            { tag: "lower_quality not offered", action: "lower_quality", setup: "film", at: 10,
              own: [{ event: "lower_quality_unavailable", values: { reason: "no_lower_quality_retry" } }], logic: [] },
            { tag: "wait", action: "wait", setup: "film", at: 10,
              own: [{ event: "automation_wait", values: { position_seconds: 10, delay_ms: 900 } }], logic: [] },
            { tag: "skip_active_segment", action: "skip_active_segment", setup: "episode", at: 4,
              own: [{ event: "automation_skip_active_segment", values: {} }], logic: ["segment_skip_requested", "seek_applied"] },
            { tag: "skip_segment", action: "skip_segment", setup: "episode", at: 4,
              own: [{ event: "automation_skip_active_segment", values: {} }], logic: ["segment_skip_requested", "seek_applied"] },
            { tag: "up_next_play_now", action: "up_next_play_now", setup: "episode", at: 23,
              own: [{ event: "automation_up_next_play_now", values: {} }], logic: ["up_next_play_now"], finishedCount: 0 },
            { tag: "play_next", action: "play_next", setup: "episode", at: 23,
              own: [{ event: "automation_up_next_play_now", values: {} }], logic: ["up_next_play_now"], finishedCount: 0 },
            { tag: "up_next_cancel", action: "up_next_cancel", setup: "episode", at: 23,
              own: [{ event: "automation_up_next_cancel", values: {} }], logic: ["up_next_cancelled"] },
            { tag: "cancel_up_next", action: "cancel_up_next", setup: "episode", at: 23,
              own: [{ event: "automation_up_next_cancel", values: {} }], logic: ["up_next_cancelled"] },
            { tag: "retry_same", action: "retry_same", setup: "film", at: 10,
              own: [{ event: "retry_recovery_requested", values: { action: "retry_same", position_seconds: 10 } }], logic: [] },
            { tag: "retry_from_current", action: "retry_from_current", setup: "film", at: 10,
              own: [{ event: "retry_recovery_requested", values: { action: "retry_from_current", position_seconds: 10 } }], logic: [] },
            { tag: "stop", action: "stop", setup: "film", at: 10,
              own: [{ event: "stop_requested", values: {} }], logic: ["session_end_requested"], finishedCount: 0 },
            { tag: "an unknown name", action: "dance", setup: "film", at: 10,
              own: [{ event: "automation_action_unknown", values: { action: "dance", raw_action: "dance" } }], logic: [] }
        ]
    }
    function test_each_action_writes_its_events(data) {
        var info = data.setup === "converted" ? convertedFilm() : data.setup === "episode" ? episode() : directFilm()
        var page = opened(info, data.action)
        if (data.setup === "tracks") {
            page.mpv.set("track-list", filmTracks)
        }
        playingAt(page, data.at)
        compare(runnerNamed("automation_started").length, 1, "the run started")
        verify(page.auto.automationActionTimer.running, "and its timer runs")
        page.auto.automationActionTimer.stop()
        if (data.setup === "paused") {
            page.mpv.setPropertyAsync("pause", true)
            playerController.setPaused(true)
        }
        if (data.setup === "lowerOffered") {
            apiClient.failPlay({ code: "transcode_failed", message: "The conversion stopped.",
                                 retry: { lower_quality: { max_bitrate_bps: 4000000 } } })
            verify(playerController.lowerQualityRetryAvailable)
        }
        var before = playerController.events.length
        var again = step(page)
        verify(!again, "one action: nothing more is timed")

        var seq = runnerSequence()
        var names = seq.map(function(e) { return e.event })
        var expected = ["automation_started", "automation_action"]
            .concat(data.own.map(function(o) { return o.event }))
            .concat(["automation_finished"])
        compare(names, expected, "the runner's own events, in order")
        checkFields(seq[0], { actions: data.action, start_index: 0, resumed: false }, data.tag)
        checkFields(seq[1], { action: data.action, raw_action: data.action }, data.tag)
        for (var i = 0; i < data.own.length; ++i) {
            checkFields(seq[2 + i], data.own[i].values, data.tag)
        }
        checkFields(seq[seq.length - 1], { action_count: data.finishedCount === undefined ? 1 : data.finishedCount }, data.tag)

        var from = indexOfEvent("automation_action", before)
        verify(from >= 0)
        for (var j = 0; j < data.logic.length; ++j) {
            var at = indexOfEvent(data.logic[j], from)
            verify(at > from, data.tag + ": the logic writes " + data.logic[j] + " after the action")
            from = at
        }
        if (data.harnessFails !== true) {
            compare(harnessPending(data.action), [], "the harness finds every event it waits for")
        }
    }

    // The rows above and the hand-written list agree: every name, other name and outcome of
    // the list is run by a row.
    function test_the_rows_run_every_name_and_outcome() {
        var rows = test_each_action_writes_its_events_data()
        var ran = {}
        for (var i = 0; i < rows.length; ++i) {
            ran[rows[i].action + ">" + rows[i].own.map(function(o) { return o.event }).join(",")] = true
        }
        for (var a = 0; a < runnerActions.length; ++a) {
            var entry = runnerActions[a]
            for (var n = 0; n < entry.names.length; ++n) {
                for (var o = 0; o < entry.outcomes.length; ++o) {
                    var key = entry.names[n] + ">" + entry.outcomes[o].join(",")
                    // The second retry is run by its own test below.
                    if (entry.outcomes[o][0] === "retry_recovery_already_requested") continue
                    verify(ran[key] === true, "a row runs " + key)
                }
            }
        }
        verify(ran["dance>" + unknownOutcome.join(",")] === true, "a row runs an unknown name")
    }

    // =====================================================================================
    // What each action does, beyond its events.
    // =====================================================================================

    function test_pause_and_resume_tell_mpv_first() {
        var page = opened(directFilm(), "pause,resume")
        playTo(page, 10)
        page.mpv.clearLog()
        apiClient.clearCalls()
        verify(step(page))
        compare(page.mpv.lastSet("pause"), true)
        compare(playerController.paused, true)
        compare(apiClient.last("reportPlaybackProgress").args[4], "pause")
        verify(!step(page))
        compare(page.mpv.sets("pause"), [true, false])
        compare(playerController.paused, false)
        compare(runnerNamed("automation_finished")[0].fields.action_count, 2)
        compare(harnessPending("pause,resume"), [])
    }

    function test_the_seek_targets_are_as_today() {
        var page = opened(directFilm({ duration_seconds: 30 }), "seek_forward,seek_backward,seek_forward,seek_backward")
        playingAt(page, 10)
        step(page)
        compare(page.mpv.lastSet("time-pos"), 14, "four seconds on")
        compare(playerController.position, 14)
        step(page)
        compare(page.mpv.lastSet("time-pos"), 12, "two seconds back")
        playerController.updateLocalPosition(27.5)
        step(page)
        compare(page.mpv.lastSet("time-pos"), 29, "never past a second before the end")
        playerController.updateLocalPosition(1)
        step(page)
        compare(page.mpv.lastSet("time-pos"), 0, "never before the start")
        compare(runnerNamed("automation_action").length, 4)
        compare(playerController.eventsNamed("seek_applied").map(function(e) { return e.fields.position_seconds }),
                [14, 12, 29, 0])
    }

    function test_a_seek_on_a_converted_stream_makes_the_page_busy() {
        var page = opened(convertedFilm(), "seek_forward")
        playingAt(page, 10)
        page.mpv.clearLog()
        step(page)
        compare(page.mpv.sets("pause"), [true], "the picture is paused first, as today")
        verify(page.mpv.lastSet("time-pos") === undefined, "mpv is not sought: the server restarts the stream")
        compare(apiClient.last("seekPlayback").args, ["s1", 14])
        compare(page.core.busy, "seeking", "the page's busy state follows the runner's seek")
        compare(page.core.busyTarget, 14)
    }

    function test_audio_next_goes_round_the_tracks() {
        var page = opened(directFilm(), "audio_next,audio_next")
        page.mpv.set("track-list", filmTracks)
        playTo(page, 10)
        step(page)
        compare(page.core.audioIndex, 2)
        compare(page.core.preferredAudioLabel, "ENG • Commentary")
        compare(page.mpv.lastSet("aid"), 2)
        verify(!step(page))
        compare(page.core.audioIndex, 0, "after the last track, Automatic")
        compare(page.core.preferredAudioLabel, "")
        compare(page.mpv.lastSet("aid"), "auto")
        compare(runnerNamed("audio_track_switch_requested").map(function(e) { return [e.fields.label, e.fields.track_id] }),
                [["ENG • Commentary", "2"], ["Auto", "auto"]])
        compare(harnessPending("audio_next,audio_next"), [])
    }

    function test_subtitle_next_writes_the_choice_as_today() {
        var page = opened(directFilm(), "subtitle_next,subtitle_next,subtitle_next")
        page.mpv.set("track-list", filmTracks)
        playTo(page, 10)
        step(page)
        compare(page.core.subtitleIndex, 2)
        compare(sessionManager.subtitleMode, "track")
        compare(sessionManager.subtitleLang, "spa")
        compare(sessionManager.subtitleTitle, "SPA", "the label when the track has no title")
        compare(page.mpv.lastSet("sid"), 2)
        compare(page.mpv.lastSet("sub-visibility"), true)
        verify(page.core.userSelectedSubtitle)
        verify(!page.core.subtitleReloadPending, "a film the player seeks itself is not restarted")
        step(page)
        compare(page.core.subtitleIndex, 0, "after the last track, Off")
        compare(sessionManager.subtitleMode, "off")
        compare(sessionManager.subtitleLang, "")
        compare(sessionManager.subtitleTitle, "")
        compare(page.mpv.lastSet("sid"), "no")
        compare(page.mpv.lastSet("sub-visibility"), false)
        step(page)
        compare(page.core.subtitleIndex, 1)
        compare(page.mpv.lastSet("sid"), 1)
        compare(runnerNamed("subtitle_track_switch_requested").map(function(e) { return [e.fields.label, e.fields.track_id] }),
                [["SPA", "2"], ["Off", "no"], ["ENG", "1"]])
    }

    function test_subtitle_next_on_a_converted_stream_asks_for_the_restart() {
        var page = opened(convertedFilm(), "subtitle_next")
        page.mpv.set("track-list", filmTracks)
        playTo(page, 10)
        step(page)
        verify(page.core.subtitleReloadPending, "the core's 250 ms restart is asked for")
        page.core.subtitleReloadTimer.triggered()
        compare(playerController.eventsNamed("subtitle_replan_requested").length, 1)
        compare(apiClient.sent("retryLastPlaybackFrom"), 1)
        compare(apiClient.last("retryLastPlaybackFrom").subtitles.preferred_subtitle_language, "spa")
    }

    function test_lower_quality_asks_for_it() {
        var page = opened(directFilm(), "lower_quality")
        playTo(page, 10)
        apiClient.failPlay({ code: "transcode_failed", message: "The conversion stopped.",
                             retry: { lower_quality: { max_bitrate_bps: 4000000 } } })
        step(page)
        compare(apiClient.sent("retryLastPlaybackWithLowerQuality"), 1)
        // As ApiClient builds it: the limit goes inside the capabilities, not at the top.
        var body = apiClient.last("retryLastPlaybackWithLowerQuality").body
        compare(body.client_capabilities.max_bitrate_bps, 4000000)
        compare(body.client_capabilities.quality_mode, "fixed")
        compare(body.max_bitrate_bps, undefined)
        compare(body.quality_mode, undefined)
        // A later plain retry writes the current capabilities over it, which undoes the limit.
        sessionManager.subtitleLang = "spa"
        apiClient.retryLastPlayback()
        var plain = apiClient.last("retryLastPlayback").body
        compare(plain.client_capabilities.max_bitrate_bps, undefined)
        compare(plain.client_capabilities.quality_mode, undefined)
        compare(plain.client_capabilities.preferred_subtitle_language, "spa")
        apiClient.retryLastPlaybackFrom(12)
        compare(apiClient.last("retryLastPlaybackFrom").body.client_capabilities.max_bitrate_bps, undefined)
    }

    function test_skip_moves_the_picture_as_the_button_does() {
        var page = opened(episode(), "skip_segment")
        playingAt(page, 4)
        compare(playerController.activeSkipLabel, "Skip Intro")
        page.mpv.clearLog()
        step(page)
        compare(playerController.position, 8)
        compare(page.mpv.lastSet("time-pos"), 8, "the core moves the picture to the end of the intro")
        compare(harnessPending("skip_segment"), [])
    }

    function convertedEpisode(extra) {
        return episode(Object.assign({ mode: "video_transcode", delivery: "hls_fmp4", server_seek_required: true,
                                       stream_url: "/sessions/s1/master.m3u8?session=tok1" }, extra || {}))
    }
    function eventsFrom(from) {
        return playerController.events.slice(from).map(function(e) { return e.event })
            .filter(function(name) { return name !== "player_observation" && name !== "position" })
    }

    // On a stream the server restarts the runner's skip is a seek like the
    // button's. The core pauses the picture and the logic first (the logic writes "paused" and
    // sends a forced "pause" report, which the old player's runner did not), the page is "seeking", and
    // the logic writes "resumed" once the new picture moves.
    function test_a_skip_on_a_stream_the_server_restarts_pauses_and_waits() {
        var page = opened(convertedEpisode(), "skip_segment,pause,resume")
        playingAt(page, 4)
        compare(playerController.activeSkipLabel, "Skip Intro")
        page.auto.automationActionTimer.stop()
        apiClient.clearCalls()
        page.mpv.clearLog()
        var before = playerController.events.length
        verify(step(page))
        compare(eventsFrom(before), ["automation_action", "automation_skip_active_segment", "paused",
                                     "segment_skip_requested", "seek_requested"])
        compare(page.mpv.sets("pause"), [true], "the picture is paused first")
        verify(page.mpv.lastSet("time-pos") === undefined, "mpv is not sought: the server restarts the stream")
        compare(apiClient.calls[0].name, "reportPlaybackProgress")
        compare(apiClient.calls[0].args[4], "pause", "the forced report of the page's own pause")
        compare(apiClient.last("seekPlayback").args, ["s1", 8])
        compare(page.core.busy, "seeking")
        compare(page.core.busyTarget, 8)

        before = playerController.events.length
        apiClient.answerSeek()
        settle()
        firstRead(page)
        playTo(page, 8)
        playTo(page, 8.5)
        compare(eventsFrom(before), ["seek_completed", "resumed"], "resumed once the new picture moves")
        compare(page.core.busy, "")
        compare(playerController.paused, false)

        // The harness takes the first "paused" for the pause action: the skip's own pause meets
        // it, so the action's own "paused" below is not what passes the run.
        verify(step(page))
        verify(!step(page))
        var pauses = playerController.events.map(function(e, k) { return e.event === "paused" ? k : -1 })
            .filter(function(k) { return k >= 0 })
        compare(pauses.length, 2)
        verify(pauses[0] < indexOfEvent("seek_completed"), "the first is the skip's")
        compare(harnessPending("skip_segment,pause,resume"), [])
    }

    // S1, through the runner: while the runner's server seek is out and unanswered, a skip or a
    // seek asks the server nothing. The runner writes its own events at once, and the logic's
    // (segment_skip_requested, seek_requested) come when the seek out is answered.
    function test_a_skip_or_seek_while_a_server_seek_is_out_waits_for_its_answer() {
        var page = opened(convertedEpisode({ segments: [{ id: "i1", segment_type: "intro", start_seconds: 10, end_seconds: 20 }] }),
                          "seek_backward,skip_segment,seek_forward")
        playTo(page, 12)
        playTo(page, 12.5)
        page.auto.automationActionTimer.stop()
        compare(playerController.activeSkipLabel, "Skip Intro")
        var before = playerController.events.length
        verify(step(page))
        compare(apiClient.last("seekPlayback").args, ["s1", 10.5])
        verify(step(page))
        compare(eventsFrom(before), ["automation_action", "paused", "seek_requested",
                                     "automation_action", "automation_skip_active_segment"],
                "the skip is kept: no segment_skip_requested yet")
        compare(apiClient.sent("seekPlayback"), 1, "one seek out at a time")
        compare(page.core.wantedTarget, 20)
        compare(page.core.busyTarget, 20)

        before = playerController.events.length
        apiClient.answerSeek()
        settle()
        compare(eventsFrom(before), ["seek_completed", "segment_skip_requested", "seek_requested"],
                "the kept skip goes as a skip once the seek out is answered")
        compare(apiClient.sent("seekPlayback"), 2)
        compare(apiClient.last("seekPlayback").args, ["s1", 20])
        compare(page.core.busy, "seeking")

        before = playerController.events.length
        verify(!step(page))
        compare(eventsFrom(before), ["automation_action", "automation_finished"], "kept again: nothing asked")
        compare(page.core.wantedTarget, 24, "four seconds on from the logic's clock")
        compare(apiClient.sent("seekPlayback"), 2)
        apiClient.answerSeek()
        settle()
        compare(apiClient.sent("seekPlayback"), 3)
        compare(apiClient.last("seekPlayback").args, ["s1", 24])
    }

    // The same, all three before the answer: the kept skip has not moved the logic's clock, so
    // seek_forward goes four seconds on from 10.5, where the old player's runner, whose skip the C++ took
    // at once, went from 20. The newest place wanted replaces the kept skip.
    function test_a_step_after_a_kept_skip_counts_from_the_logics_clock() {
        var page = opened(convertedEpisode({ segments: [{ id: "i1", segment_type: "intro", start_seconds: 10, end_seconds: 20 }] }),
                          "seek_backward,skip_segment,seek_forward")
        playTo(page, 12)
        playTo(page, 12.5)
        page.auto.automationActionTimer.stop()
        step(page)
        step(page)
        var before = playerController.events.length
        verify(!step(page))
        compare(eventsFrom(before), ["automation_action", "automation_finished"])
        compare(page.core.wantedTarget, 14.5)
        apiClient.answerSeek()
        settle()
        compare(playerController.eventsNamed("segment_skip_requested").length, 0, "the skip was replaced")
        compare(apiClient.sent("seekPlayback"), 2)
        compare(apiClient.last("seekPlayback").args, ["s1", 14.5])
    }

    // S1: two seeks 0.9 s apart on a stream the server restarts. The second writes only
    // automation_action while the first is out; its target counts from the logic's clock, and its
    // seek_requested comes when the first is answered.
    function test_a_second_seek_while_one_is_out_waits_for_its_answer() {
        var page = opened(convertedFilm(), "seek_forward,seek_backward")
        playingAt(page, 10)
        page.auto.automationActionTimer.stop()
        verify(step(page))
        compare(apiClient.last("seekPlayback").args, ["s1", 14])
        var before = playerController.events.length
        verify(!step(page))
        compare(eventsFrom(before), ["automation_action", "automation_finished"], "the seek is kept: nothing asked")
        compare(apiClient.sent("seekPlayback"), 1, "one seek out at a time")
        compare(page.core.wantedTarget, 12)
        before = playerController.events.length
        apiClient.answerSeek()
        settle()
        compare(eventsFrom(before), ["seek_completed", "seek_requested"], "the kept seek goes once the first is answered")
        compare(apiClient.sent("seekPlayback"), 2)
        compare(apiClient.last("seekPlayback").args, ["s1", 12])
    }

    // O1: while the film opens (the page "starting"), the runner's seek asks nothing of mpv,
    // the logic or the server. The place is kept, and the newest replaces it; it goes as an
    // ordinary seek once the picture moves, so one seek_applied stands for both actions.
    function test_a_seek_while_the_film_opens_goes_when_the_picture_moves() {
        var page = opened(directFilm(), "seek_forward,seek_backward")
        playTo(page, 10)
        compare(page.core.busy, "starting", "one read: the picture has not moved yet")
        page.auto.automationActionTimer.stop()
        page.mpv.clearLog()
        var before = playerController.events.length
        verify(step(page))
        compare(eventsFrom(before), ["automation_action"], "no seek_applied yet")
        verify(page.mpv.lastSet("time-pos") === undefined, "mpv is not sought")
        compare(page.core.wantedTarget, 14)
        compare(page.core.busyTarget, 14)
        verify(!step(page))
        compare(page.core.wantedTarget, 8, "two seconds back from the logic's clock, not from the kept place")
        compare(playerController.eventsNamed("seek_applied").length, 0)

        before = playerController.events.length
        playTo(page, 10.5)
        compare(page.core.busy, "")
        compare(eventsFrom(before).filter(function(n) { return n === "seek_applied" }), ["seek_applied"])
        compare(playerController.eventsNamed("seek_applied")[0].fields.position_seconds, 8)
        compare(page.mpv.lastSet("time-pos"), 8, "the picture goes to the kept place")
        compare(harnessPending("seek_forward,seek_backward"), ["seek_applied|seek_completed"],
                "the replaced seek writes nothing of its own")
    }

    function test_a_seek_while_a_converted_stream_opens_goes_to_the_server_when_the_picture_moves() {
        var page = opened(convertedFilm(), "seek_forward")
        playTo(page, 10)
        compare(page.core.busy, "starting")
        page.auto.automationActionTimer.stop()
        page.mpv.clearLog()
        var before = playerController.events.length
        verify(!step(page))
        compare(eventsFrom(before), ["automation_action", "automation_finished"])
        compare(apiClient.sent("seekPlayback"), 0, "the server is asked nothing")
        compare(page.mpv.sets("pause"), [], "the picture is not paused")
        compare(page.core.busyTarget, 14)

        before = playerController.events.length
        playTo(page, 10.5)
        compare(eventsFrom(before).filter(function(n) { return n === "paused" || n === "seek_requested" }),
                ["paused", "seek_requested"])
        compare(apiClient.last("seekPlayback").args, ["s1", 14])
        compare(page.mpv.sets("pause"), [true])
        compare(page.core.busy, "seeking")
    }

    function test_a_skip_while_the_film_opens_goes_as_a_skip_when_the_picture_moves() {
        var page = opened(episode(), "skip_segment")
        playTo(page, 4)
        compare(page.core.busy, "starting")
        compare(playerController.activeSkipLabel, "Skip Intro")
        page.auto.automationActionTimer.stop()
        page.mpv.clearLog()
        var before = playerController.events.length
        verify(!step(page))
        compare(eventsFrom(before), ["automation_action", "automation_skip_active_segment", "automation_finished"],
                "no segment_skip_requested yet")
        verify(page.mpv.lastSet("time-pos") === undefined)
        compare(page.core.wantedTarget, 8)

        before = playerController.events.length
        playTo(page, 4.5)
        compare(eventsFrom(before).filter(function(n) { return n === "segment_skip_requested" || n === "seek_applied" }),
                ["segment_skip_requested", "seek_applied"])
        compare(page.mpv.lastSet("time-pos"), 8)
        compare(playerController.position, 8)
        compare(harnessPending("skip_segment"), [])
    }

    function test_play_next_and_cancel_reach_the_logic() {
        var page = opened(episode(), "play_next")
        playTo(page, 23)
        verify(playerController.upNextPromptVisible)
        step(page)
        compare(apiClient.last("endSession").args[3], "play_next")
        compare(apiClient.last("startEpisodePlayback").args, ["show1", "e5"])
        // As today: the reset of the playback inside the action sets the count back to 0 first.
        compare(runnerNamed("automation_finished")[0].fields.action_count, 0, "the playback is gone: the run ends")
    }

    function test_cancel_hides_the_next_episode() {
        var page = opened(episode(), "cancel_up_next,pause")
        playTo(page, 23)
        verify(playerController.upNextPromptVisible)
        verify(step(page), "the playback goes on: the next action is timed")
        verify(!playerController.upNextPromptVisible)
        compare(apiClient.last("reportPlaybackProgress").args[4], "autoplay_cancelled")
    }

    // The old player's two calls, and the page stays open (the harness ends the app itself).
    function test_stop_is_todays_two_calls() {
        var page = opened(directFilm(), "stop,pause")
        playTo(page, 10)
        page.mpv.clearLog()
        verify(!step(page), "the playback ended: nothing more is timed")
        compare(playerController.endSessionCalls, 1)
        compare(apiClient.last("endSession").args, ["s1", 10, 7080, "ended"])
        // Twice, as today: the end of the playback stops mpv (onActiveChanged), and so does stop.
        compare(page.mpv.commands("stop").length, 2)
        compare(page.stack.pops, 0, "the page is not popped")
        verify(page.core.leaving)
        verify(indexOfEvent("stop_requested") < indexOfEvent("session_end_requested"))
        compare(runnerNamed("automation_finished")[0].fields.action_count, 0, "as today: the end of the playback reset the count")
        compare(runnerNamed("automation_action").length, 1, "pause is never run")
    }

    // The logic's reset empties sessionId before it clears upNext. Without the core
    // told that the page asked to stop, that reset reads as the next episode starting.
    function test_stop_of_an_episode_with_a_next_one_starts_nothing() {
        var page = opened(episode(), "stop")
        playTo(page, 10)
        verify(page.core.upNextOffered(), "a next episode is offered")
        page.mpv.clearLog()
        verify(!step(page), "the playback ended: nothing more is timed")
        settle()
        compare(playerController.endSessionCalls, 1)
        compare(page.mpv.commands("stop").length, 2)
        compare(page.stack.pops, 0, "the page is not popped")
        compare(page.core.busy, "", "the page does not say it is starting the next episode")
        verify(page.core.leaving, "the core was told the page asked to stop")
        compare(apiClient.sent("startEpisodePlayback"), 0, "nothing new is asked for")
    }

    // Seeks and skips go through the core's guards, so after a poll said "ended"
    // (active stays true) they reach the logic no more; only the runner's own events are written.
    function test_after_the_server_ended_the_playback_a_seek_or_skip_reaches_nothing() {
        var page = opened(convertedFilm({ segments: [{ id: "i1", segment_type: "intro", start_seconds: 3, end_seconds: 40 }] }),
                          "seek_forward,seek_backward,skip_segment")
        playTo(page, 10)
        page.core.sessionTimer.triggered()
        apiClient.answerPoll({ state: "ended" })
        verify(playerController.active, "the logic leaves active true")
        playerController.events = []
        apiClient.clearCalls()
        step(page)
        step(page)
        step(page)
        compare(runnerNamed("automation_action").length, 3)
        compare(runnerNamed("automation_skip_active_segment").length, 1)
        compare(playerController.eventsNamed("seek_requested").length, 0)
        compare(playerController.eventsNamed("seek_applied").length, 0)
        compare(playerController.eventsNamed("segment_skip_requested").length, 0)
        compare(apiClient.sent("seekPlayback"), 0)
    }

    function test_an_unknown_name_is_written_as_it_came() {
        var page = opened(directFilm(), "Dance:3")
        playTo(page, 10)
        step(page)
        var unknown = runnerNamed("automation_action_unknown")
        compare(unknown.length, 1)
        checkFields(unknown[0], { action: "dance", raw_action: "dance:3" }, "unknown")
        checkFields(runnerNamed("automation_action")[0], { action: "dance", raw_action: "dance:3" }, "unknown")
    }

    // =====================================================================================
    // The list of actions.
    // =====================================================================================

    function test_the_list_is_parsed_as_today() {
        var page = opened(directFilm(), " PAUSE;resume  seek_forward,,wait=2 ;")
        compare(page.auto.parseAutomationActions(), ["pause", "resume", "seek_forward", "wait=2"])
        compare(page.auto.automationActionName("Seek_Forward:3"), "seek_forward")
        compare(page.auto.automationActionName("wait=2"), "wait")
        compare(page.auto.automationActionName("wait:2=3"), "wait")
        compare(page.auto.automationActionName(":3"), ":3", "a separator first cuts nothing")
        compare(page.auto.automationFileSafe("a/b c"), "a_b_c")
        compare(page.auto.automationFileSafe(""), "unknown")
        compare(page.auto.automationFileSafe("é"), "unknown")
        playTo(page, 10)
        page.auto.automationActionTimer.stop()
        checkFields(runnerNamed("automation_started")[0], { actions: "pause,resume,seek_forward,wait=2" }, "parse")
    }

    function test_the_delays_are_as_today() {
        var page = opened(directFilm(), "wait")
        compare(page.auto.automationDefaultActionIntervalMs, 900)
        compare(page.auto.automationActionDelayMs("wait"), 900)
        compare(page.auto.automationActionDelayMs("wait:2"), 2000)
        compare(page.auto.automationActionDelayMs("wait=2.5"), 2500)
        compare(page.auto.automationActionDelayMs("wait:0.2"), 900, "never under the default")
        compare(page.auto.automationActionDelayMs("wait:500"), 120000, "never over two minutes")
        compare(page.auto.automationActionDelayMs("wait:-1"), 900)
        compare(page.auto.automationActionDelayMs("wait:soon"), 900)
        compare(page.auto.automationActionDelayMs("pause:3"), 3000, "any name may carry one; only wait uses it")
    }

    // =====================================================================================
    // The timing: the 0.9 s default and a delay, with the runner's own timer running.
    // =====================================================================================

    function test_the_actions_are_spaced_by_the_default() {
        var page = opened(directFilm(), "pause,resume")
        playTo(page, 10)
        compare(page.auto.automationActionTimer.interval, 900)
        verify(page.auto.automationActionTimer.running)
        var started = Date.now()
        wait(600)
        compare(runnerNamed("automation_action").length, 0, "nothing before 0.9 s")
        tryVerify(function() { return testCase.runnerNamed("automation_action").length === 1 }, 2000)
        verify(Date.now() - started >= 850)
        tryVerify(function() { return testCase.runnerNamed("automation_finished").length === 1 }, 2500)
        compare(runnerNamed("automation_action").map(function(e) { return e.fields.action }), ["pause", "resume"])
        compare(runnerNamed("automation_finished")[0].fields.action_count, 2)
    }

    function test_a_wait_holds_the_next_action() {
        var page = opened(directFilm(), "wait=1.6,pause,resume")
        playTo(page, 10)
        tryVerify(function() { return testCase.runnerNamed("automation_wait").length === 1 }, 2000)
        var waited = Date.now()
        compare(runnerNamed("automation_wait")[0].fields.delay_ms, 1600)
        compare(page.auto.automationActionTimer.interval, 1600)
        wait(1200)
        compare(runnerNamed("automation_action").length, 1, "the pause waits out the delay")
        tryVerify(function() { return testCase.runnerNamed("automation_action").length === 2 }, 2000)
        verify(Date.now() - waited >= 1400)
        compare(page.auto.automationActionTimer.interval, 900, "the delay holds for one action only")
        tryVerify(function() { return testCase.runnerNamed("automation_finished").length === 1 }, 2500)
        compare(harnessPending("wait=1.6,pause,resume"), [])
    }

    // =====================================================================================
    // The start rule (PlayerView.qml 297-327).
    // =====================================================================================

    function test_a_long_film_starts_the_run_after_a_second() {
        var page = opened(directFilm(), "pause")
        playTo(page, 0)
        playTo(page, 0.5)
        playTo(page, 0.99)
        compare(runnerNamed("automation_started").length, 0, "not before one second")
        verify(!page.auto.automationActionTimer.running)
        playTo(page, 1.0)
        compare(runnerNamed("automation_started").length, 1)
        verify(page.auto.automationActionTimer.running)
        page.auto.automationActionTimer.stop()
        playTo(page, 5)
        compare(runnerNamed("automation_started").length, 1, "once")
    }

    function test_a_short_film_starts_the_run_at_once() {
        var page = opened(directFilm({ duration_seconds: 3 }), "pause")
        playTo(page, 0.2)
        compare(runnerNamed("automation_started").length, 1, "three seconds or less: at once")
        page.auto.automationActionTimer.stop()
    }

    function test_a_film_just_over_three_seconds_waits() {
        var page = opened(directFilm({ duration_seconds: 3.5 }), "pause")
        playTo(page, 0.5)
        compare(runnerNamed("automation_started").length, 0)
    }

    function test_a_first_retry_starts_at_once() {
        var page = opened(directFilm(), "retry_same,pause")
        playTo(page, 0.2)
        compare(runnerNamed("automation_started").length, 1)
        page.auto.automationActionTimer.stop()
        step(page)
        compare(runnerNamed("retry_recovery_requested").length, 1)
        compare(apiClient.sent("retryLastPlayback"), 1)
    }

    function test_a_first_retry_from_current_starts_at_once() {
        var page = opened(directFilm(), "retry_from_current")
        playTo(page, 0.2)
        compare(runnerNamed("automation_started").length, 1)
        page.auto.automationActionTimer.stop()
    }

    function test_a_retry_with_a_delay_is_not_a_first_retry() {
        // The rule compares the whole action, as today.
        var page = opened(directFilm(), "retry_same:2")
        playTo(page, 0.2)
        compare(runnerNamed("automation_started").length, 0)
    }

    function test_the_run_waits_for_a_time_read_from_mpv() {
        var page = opened(directFilm({ duration_seconds: 3 }), "pause")
        tick(page)
        tick(page)
        compare(runnerNamed("automation_started").length, 0, "no time from mpv: nothing starts")
        compare(runnerNamed("player_observation").length, 0)
        playTo(page, 0.5)
        compare(runnerNamed("automation_started").length, 1)
        page.auto.automationActionTimer.stop()
    }

    function test_an_inactive_playback_starts_nothing() {
        var page = opened(directFilm({ duration_seconds: 3 }), "pause")
        page.auto.maybeStartAutomation()
        compare(runnerNamed("automation_started").length, 1, "active: it starts")
        page.auto.automationActionTimer.stop()
        playerController.reset()
        verify(!page.auto.automationStarted, "the end of the playback cleared the start")
        page.auto.maybeStartAutomation()
        page.auto.recordAutomationObservation(false)
        compare(runnerNamed("automation_started").length, 1, "not active: nothing")
        verify(!page.auto.automationActionTimer.running)
    }

    // =====================================================================================
    // After a retry the run goes on with the new playback (PlayerView.qml 598-617, 1909-1914).
    // =====================================================================================

    function test_a_retry_resumes_the_actions_on_the_new_playback() {
        var page = opened(directFilm(), "seek_forward,retry_same,pause,retry_from_current")
        page.mpv.set("vo-configured", true)
        playingAt(page, 10)
        compare(runnerNamed("player_observation").length, 1)
        verify(step(page))
        verify(!step(page), "the retry ends the playback: nothing more is timed")
        compare(apiClient.sent("retryLastPlayback"), 1)
        checkFields(runnerNamed("retry_recovery_requested")[0], { action: "retry_same", position_seconds: 14 }, "retry")
        compare(runnerNamed("automation_finished").length, 1)
        compare(runnerNamed("automation_finished")[0].fields.action_count, 2)
        compare(page.auto.automationResumeActionIndex, 2)
        verify(!page.auto.automationStarted, "the change of playback clears the start")
        compare(page.auto.automationActionIndex, 2, "and keeps the place to resume from")

        apiClient.answerPlay(directFilm({ session_id: "s2", stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        firstRead(page)
        compare(playerController.sessionId, "s2")
        playTo(page, 0.5)
        compare(runnerNamed("automation_started").length, 1, "the resumed run keeps the start rule")
        compare(runnerNamed("player_observation").length, 2, "the new playback is observed at once")
        playTo(page, 1.5)
        var started = runnerNamed("automation_started")
        compare(started.length, 2)
        checkFields(started[1], { actions: "seek_forward,retry_same,pause,retry_from_current", start_index: 2, resumed: true }, "resume")
        compare(started[1].fields.session_id, "s2")
        compare(page.auto.automationResumeActionIndex, -1)
        page.auto.automationActionTimer.stop()
        verify(step(page))
        compare(playerController.paused, true)
        verify(!step(page))
        var already = runnerNamed("retry_recovery_already_requested")
        compare(already.length, 1, "one retry per page, as today")
        checkFields(already[0], { action: "retry_from_current" }, "second retry")
        compare(apiClient.sent("retryLastPlaybackFrom"), 0)
        var finished = runnerNamed("automation_finished")
        compare(finished.length, 2)
        compare(finished[1].fields.action_count, 4)
    }

    function test_a_retry_as_the_last_action_ends_the_run_on_the_new_playback() {
        var page = opened(directFilm(), "pause,retry_same")
        playTo(page, 10)
        step(page)
        step(page)
        compare(page.auto.automationResumeActionIndex, 2)
        apiClient.answerPlay(directFilm({ session_id: "s2", stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        firstRead(page)
        playTo(page, 3)
        compare(runnerNamed("automation_started").length, 1, "nothing is left to run")
        compare(page.auto.automationResumeActionIndex, -1)
        verify(!page.auto.automationActionTimer.running)
    }

    // =====================================================================================
    // The observation and the frame capture (PlayerView.qml 385-452).
    // =====================================================================================

    function test_the_observation_writes_every_field() {
        var page = opened(directFilm({ decision_reason: "direct_play_supported" }), "pause")
        page.mpv.set("track-list", filmTracks)
        page.mpv.set("video-params", { w: 1920, h: 1080, pixelformat: "yuv420p" })
        page.mpv.set("audio-params", { samplerate: 48000, channels: "5.1" })
        page.mpv.set("sub-visibility", true)
        page.mpv.set("sid", 1)
        page.mpv.set("aid", 1)
        page.mpv.set("vid", 1)
        playTo(page, 0.5)
        var seen = runnerNamed("player_observation")
        compare(seen.length, 1)
        checkFields(seen[0], {
            session_id: "s1", mode: "direct_play", delivery: "direct_file", position_seconds: 0.5,
            video_ready: true, audio_ready: true, audio_track_count: 2, video_track_count: 1, subtitle_track_count: 2,
            selected_audio_id: "1", selected_video_id: "1", selected_subtitle_id: "1", subtitle_visible: true,
            server_seek_required: false, paused: false, decision_reason: "direct_play_supported", quality_label: "Original",
            video_params: undefined, audio_params: undefined }, "observation")
        compare(seen[0].fields.video_params.w, 1920)
        compare(seen[0].fields.audio_params.samplerate, 48000)
        playTo(page, 1.9)
        compare(runnerNamed("player_observation").length, 1, "under 1.5 s of change: no new one")
        playTo(page, 2.0)
        compare(runnerNamed("player_observation").length, 2)
        page.auto.automationActionTimer.stop()
    }

    // As the app writes it while a film opens. mpv answers its options with no file
    // (aid, sid and vid "auto", sub-visibility true) and an empty track list; only what it cannot
    // say without a file (video-params here) is MpvQt's error value, which is no picture.
    function test_the_observation_says_what_mpv_lacks() {
        var page = opened(directFilm(), "pause")
        playTo(page, 0.5)
        var seen = runnerNamed("player_observation")[0]
        checkFields(seen, {
            video_ready: false, audio_ready: false, audio_track_count: 0, video_track_count: 0, subtitle_track_count: 0,
            selected_audio_id: "auto", selected_video_id: "auto", selected_subtitle_id: "auto",
            subtitle_visible: true, paused: false }, "nothing known")
        verify(seen.fields.selected_audio_id !== String(page.mpv.errorValue), "never the error's text")
        verify(seen.fields.selected_subtitle_id !== String(page.mpv.errorValue), "never the error's text")
        page.auto.automationActionTimer.stop()
    }

    function test_a_frame_is_captured_once_under_its_name() {
        var page = opened(directFilm({ session_id: "sess 1/a" }), undefined, "captures/run1")
        page.mpv.set("vo-configured", true)
        playTo(page, 0.5)
        compare(runnerNamed("player_observation").length, 1, "a capture folder alone asks for observations")
        compare(page.mpv.commands("screenshot-to-file").length, 0, "not before one second of a long film")
        playTo(page, 2.1)
        var path = "captures/run1/frame-sess_1_a-direct_play-2100.png"
        compare(page.mpv.commands("screenshot-to-file"), [["screenshot-to-file", path, "video"]])
        var asked = runnerNamed("video_frame_capture_requested")
        compare(asked.length, 1)
        checkFields(asked[0], { capture_path: path, mode: "direct_play", delivery: "direct_file", position_seconds: 2.1 }, "capture")
        playTo(page, 4)
        compare(page.mpv.commands("screenshot-to-file").length, 1, "once per playback")
        compare(runnerNamed("automation_started").length, 0, "no actions: no run")
    }

    function test_no_frame_without_a_picture() {
        var page = opened(directFilm(), undefined, "captures/run1")
        playTo(page, 2)
        compare(runnerNamed("player_observation").length, 1)
        compare(page.mpv.commands("screenshot-to-file").length, 0, "mpv shows no picture yet")
        compare(runnerNamed("video_frame_capture_requested").length, 0)
    }

    function test_a_new_playback_is_captured_again() {
        var page = opened(directFilm(), "retry_same", "captures")
        page.mpv.set("vo-configured", true)
        playTo(page, 0.2)
        compare(page.mpv.commands("screenshot-to-file").length, 0)
        playTo(page, 1.8)
        compare(page.mpv.commands("screenshot-to-file").length, 1)
        page.auto.automationActionTimer.stop()
        step(page)
        apiClient.answerPlay(directFilm({ session_id: "s2", stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        firstRead(page)
        page.mpv.set("vo-configured", true)
        playTo(page, 1.2)
        var shots = page.mpv.commands("screenshot-to-file")
        compare(shots.length, 2)
        compare(shots[1][1], "captures/frame-s2-direct_play-1200.png")
    }

    // =====================================================================================
    // With no actions given, nothing at all is written or timed.
    // =====================================================================================

    function test_nothing_given_writes_and_times_nothing_data() {
        return [
            { tag: "no names at all", actions: undefined, dir: undefined },
            { tag: "empty texts", actions: "", dir: "" },
            { tag: "names that are not texts", actions: 42, dir: true }
        ]
    }
    function test_nothing_given_writes_and_times_nothing(data) {
        var page = opened(directFilm({ duration_seconds: 3 }), data.actions, data.dir)
        compare(page.auto.automationActionsText, "")
        compare(page.auto.automationCaptureDir, "")
        page.mpv.set("track-list", filmTracks)
        page.mpv.set("vo-configured", true)
        playTo(page, 0.5)
        playTo(page, 2.5)
        playTo(page, 5)
        var written = playerController.events.filter(function(e) { return testCase.runnerEvents[e.event] !== undefined })
        compare(written.length, 0, "no event of the runner")
        verify(!page.auto.automationActionTimer.running, "nothing timed")
        verify(!page.auto.automationStarted)
        compare(page.mpv.commands("screenshot-to-file").length, 0, "no frame")
        verify(playerController.eventsNamed("position").length > 0, "while the logic writes its own as always")
    }
}
