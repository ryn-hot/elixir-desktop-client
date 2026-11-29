import QtQuick
import QtTest
import "../../src/qml/glasshouse/player" as Player

// The player's words (glasshouse/player/PlayerText.qml). What matters: the helpers carried over
// from the classic player give what they gave, from data shaped as the server's answers are and
// handed out as the C++ hands them out; the new words are the ones drawn and ruled; no line a
// person sees outside "Technical details" holds a word of the server's; and "Technical details"
// drops nothing the classic player showed.
TestCase {
    id: testCase
    name: "GlasshousePlayerText"
    when: windowShown

    // A stand-in for the context name playerController, with the properties the words read.
    //
    // It hands out its maps and lists as the real controller does (measured in the real app on
    // Qt 6.9, see support/FindClient.qml): a list inside a map has a length, its items by number
    // and the methods of an array, but the engine's own "is this an array" says false; each read
    // of an item is a fresh object; a write into what it handed out is lost; a kept map reads
    // what the controller holds now.
    //
    // Where it differs, and so proves nothing: a property read twice gives the same object here
    // (a QML property cannot hand out a fresh one on each read); the real one gives a fresh one.
    QtObject {
        id: playerController

        property string mode: ""
        property string delivery: ""
        property string mediaFileId: ""
        property string sessionState: ""
        property string sessionError: ""
        property string qualityLabel: ""
        property string decisionReason: ""
        property string selectedAudioTrack: ""
        property string selectedSubtitleTrack: ""
        property string ffmpegLogTail: ""
        property string activeSkipLabel: ""
        property bool paused: false
        property real position: 0
        property bool upNextPromptVisible: false
        property int upNextCountdownRemaining: -1
        property var planSummary: ({})
        property var jobState: ({})
        property var lastStructuredError: ({})
        property var upNext: ({})
        property var playbackPreferences: ({})

        // The controller's own plain copy of each map, which every view reads.
        property var raw: ({})

        // A map as the controller keeps it and hands it out.
        function give(name, value) {
            raw[name] = (value === undefined || value === null) ? ({}) : JSON.parse(JSON.stringify(value))
            playerController[name] = view(function() { return playerController.raw[name] }, [])
        }
        function clear() {
            mode = ""; delivery = ""; mediaFileId = ""; sessionState = ""; sessionError = ""
            qualityLabel = ""; decisionReason = ""; selectedAudioTrack = ""; selectedSubtitleTrack = ""
            ffmpegLogTail = ""; activeSkipLabel = ""; paused = false; position = 0
            upNextPromptVisible = false; upNextCountdownRemaining = -1
            give("planSummary", {}); give("jobState", {}); give("lastStructuredError", {})
            give("upNext", {}); give("playbackPreferences", {})
        }
        function reach(source, path) {
            var value = source()
            for (var i = 0; i < path.length; ++i) {
                if (value === null || value === undefined || typeof value !== "object"
                        || !Object.prototype.hasOwnProperty.call(value, path[i])) {
                    return undefined
                }
                value = value[path[i]]
            }
            return value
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
                    var list = playerController.reach(source, path)
                    return list instanceof Array ? list.length : undefined
                } })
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
                var value = playerController.reach(source, where)
                return value !== null && typeof value === "object" ? playerController.view(source, where) : value
            } })
        }
    }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: textComponent; Player.PlayerText {} }

    // ---- data shaped as the sample server's answers (docs/client-contract/standin/fixtures/S13) ----

    // The Long Tide: the play answer's whole plan (planSummary before the first poll).
    readonly property var longTidePlan: ({
        plan_version: 1, mode: "direct_play", delivery: "direct_file",
        media_file_id: "ac14c10a-d756-5316-86fb-0d83e6f61173",
        selected_video_track: 0, video_action: "passthrough", audio_action: "passthrough",
        subtitle_action: "disabled", seek_behavior: "client_range", adaptive: false,
        selected_audio_track: 1, selected_subtitle_track: null, hdr_action: "direct",
        hardware_acceleration: { enabled: false, api: null, decoder: null, encoder: null, fallback: "software" },
        audio_output: null, video_output: null, adaptive_ladder: null, video_transcode_reason: null,
        workload_class: { schema_version: 1, pipeline_stages: ["video_copy"], cost_labels: ["4k", "hdr10"] },
        feasibility: { action: "allow_direct", reason: "server_transcode_not_required",
                       support_decision: "supported", performance_decision: "realtime_safe",
                       confidence: "static_inferred", realtime_required_millis: 1000,
                       reasons: ["server_transcode_not_required"], background_probe_queued: false },
        reasons: ["direct_play_all_capabilities_satisfied", "server_transcode_not_required"],
        warnings: [], expected_outputs: [{ name: "direct_file", kind: "direct_file" }], playable: true
    })
    // A stream the server converts: the poll's smaller plan_summary (the shape after the first poll).
    readonly property var convertedPollPlan: ({
        mode: "video_transcode", delivery: "hls_fmp4",
        media_file_id: "8deab8bb-e5cf-5907-aefe-ab1d2b261eee", server_seek_required: true,
        seek_behavior: "server_hls_restart", selected_video_track: 0, selected_audio_track: 1,
        selected_subtitle_track: null, video_action: "transcode", audio_action: "transcode",
        subtitle_action: "disabled", hdr_action: "none", adaptive: false, active_rung: null,
        decision_reason: "source_bitrate_exceeds_policy",
        decision_reasons: ["source_bitrate_exceeds_policy", "source_bitrate_exceeds_bandwidth_policy",
                           "video_transcode_required", "remote_policy_applied"],
        video_transcode_reason: "source_bitrate_exceeds_policy", tone_map: null,
        hardware_acceleration: { enabled: true, api: "vaapi", decoder: "vaapi", encoder: "h264_vaapi", fallback: "software" },
        workload_class: { schema_version: 1, pipeline_stages: ["hardware_decode", "hardware_encode", "audio_transcode"],
                          cost_labels: ["1080p", "audio_transcode"] },
        feasibility: { action: "allow_transcode", reason: "allow_transcode", support_decision: "supported",
                       performance_decision: "realtime_safe", confidence: "live_observed",
                       selected_envelope_failure_count: 0, selected_envelope_sample_count: 14,
                       reasons: ["remote_policy_applied"], background_probe_queued: false },
        warnings: []
    })
    readonly property var convertedJob: ({
        state: "running", mode: "video_transcode", delivery: "hls_fmp4", logical_start_seconds: 0.0,
        error: null, error_code: null, error_kind: null,
        ffmpeg_command: ["ffmpeg", "-y", "-hide_banner"],
        artifacts: ["init.mp4", "master.m3u8"], active_rung: null
    })
    // Paper Lanterns: the play answer's up_next and playback_preferences.
    readonly property var rainWeek: ({
        available: true, episode_id: "934ff20f-9e69-58ac-9ae4-0dcd08158bc0",
        media_item_id: "fb864c18-73c3-5388-b8ad-a7b93696924f", title: "Rain Week",
        season_number: 2, episode_number: 5, absolute_episode_number: null,
        start_after_seconds: 2850, countdown_seconds: 10, autoplay_allowed: true,
        autoplay: { enabled: true, allowed: true, block_reason: null, consecutive_count: 0,
                    max_consecutive: 3, elapsed_autoplay_seconds: 0, max_elapsed_minutes: 180,
                    countdown_seconds: 10, session_id: null, last_episode_id: null },
        reason: "next_unwatched_episode"
    })
    readonly property var preferences: ({
        skip_intro_behavior: "prompt", skip_credits_behavior: "prompt",
        autoplay_enabled: true, autoplay_countdown_seconds: 10,
        autoplay_max_consecutive: 3, autoplay_max_elapsed_minutes: 180
    })
    // _error.play_capacity.json as the client keeps it: the server's body, with the endpoint,
    // the status and the retry and fallback the client lifts out of the details.
    readonly property var capacityError: ({
        endpoint: "/api/v1/play", status: 503,
        code: "transcode_capacity_exhausted",
        message: "transcode_capacity_exhausted: source_bitrate_exceeds_policy",
        details: {
            reason: "source_bitrate_exceeds_policy", error_taxonomy: "capacity_exhausted",
            reasons: ["source_bitrate_exceeds_policy", "transcode_capacity_exhausted"],
            workload_class: null,
            feasibility: { action: "reject", reason: "source_bitrate_exceeds_policy",
                           support_decision: "unknown", performance_decision: "unknown",
                           confidence: "unknown", realtime_required_millis: 1000,
                           reasons: ["source_bitrate_exceeds_policy"], background_probe_queued: false },
            remediation: {
                user_message: "This server cannot play this item with the requested settings.",
                admin_message: "Playback planning returned no feasible direct, remux, transcode, fallback, or downgrade path.",
                reason: "source_bitrate_exceeds_policy", remediation_codes: [],
                suggested_actions: ["try_original_quality", "lower_quality", "check_server_playback_settings"]
            },
            plan_summary: {
                mode: "video_transcode", delivery: "hls_mpegts",
                media_file_id: "8deab8bb-e5cf-5907-aefe-ab1d2b261eee",
                video_action: "disabled", audio_action: "disabled", subtitle_action: "disabled",
                hdr_action: "none", decision_reason: "source_bitrate_exceeds_policy",
                workload_class: null,
                feasibility: { action: "reject", reason: "source_bitrate_exceeds_policy",
                               support_decision: "unknown", performance_decision: "unknown",
                               confidence: "unknown", background_probe_queued: false },
                feasibility_remediation: {
                    user_message: "This server cannot play this item with the requested settings.",
                    admin_message: "Playback planning returned no feasible direct, remux, transcode, fallback, or downgrade path.",
                    suggested_actions: ["try_original_quality", "lower_quality", "check_server_playback_settings"]
                },
                warnings: []
            },
            retry: { allowed: true, after_seconds: 30, strategy: "retry_same_request" },
            fallback: { server_recovery_required: true, automatic_client_retry: false }
        },
        retry: { allowed: true, after_seconds: 30, strategy: "retry_same_request" },
        fallback: { server_recovery_required: true, automatic_client_retry: false }
    })
    // _error.readiness_probe_failed.json and _error.invalid_session.json, as the client keeps them.
    readonly property var readinessError: ({
        endpoint: "/api/v1/play", status: 500, code: "internal_error",
        message: "generate h264 playback readiness source failed: Unknown encoder 'libx264'"
    })
    readonly property var invalidSessionError: ({
        endpoint: "/api/v1/play", status: 401, code: "unauthorized", message: "invalid session"
    })

    // The words a person sees outside "Technical details" must hold none of these.
    readonly property var serverWords: /transcode|remux|bitrate|codec|session|stream|mpv/i

    function init() {
        playerController.clear()
    }

    function make() {
        var words = createTemporaryObject(textComponent, host)
        verify(words !== null)
        return words
    }

    // The Long Tide playing as the play answer leaves the controller (PlayerController.cpp
    // beginPlayback and updatePlaybackDiagnostics).
    function playLongTide() {
        playerController.mode = "direct_play"
        playerController.delivery = "direct_file"
        playerController.mediaFileId = "ac14c10a-d756-5316-86fb-0d83e6f61173"
        playerController.sessionState = "active"
        playerController.qualityLabel = "Original"
        playerController.decisionReason = "direct_play_all_capabilities_satisfied"
        playerController.selectedAudioTrack = "Stream 1"
        playerController.selectedSubtitleTrack = "None"
        playerController.give("planSummary", longTidePlan)
        playerController.give("playbackPreferences", preferences)
    }
    // A start that failed on the capacity error: the controller was reset, then
    // applyPlaybackFailure kept the error (PlayerController.cpp 653-667).
    function failCapacity() {
        playerController.give("lastStructuredError", capacityError)
        playerController.sessionState = "error"
        playerController.sessionError = capacityError.message
    }
    function labels(rows) {
        return rows.map(function(row) { return row.label })
    }
    function row(rows, label) {
        for (var i = 0; i < rows.length; i++) {
            if (rows[i].label === label) {
                return rows[i]
            }
        }
        return null
    }

    // ---- the stand-in is not kind ----

    function test_standin_hands_out_lists_as_the_controller_does() {
        playLongTide()
        var reasons = playerController.planSummary.reasons
        verify(reasons instanceof Array)
        verify(!Array.isArray(reasons), "a list from the controller is not one of the engine's own")
        compare(reasons.length, 2)
        var plan = playerController.planSummary
        try {
            plan.mode = "changed"
        } catch (error) {
            // The engine may say so out loud; the controller's copy is what matters.
        }
        compare(playerController.planSummary.mode, "direct_play", "a write into a handed-out map is lost")
        verify(plan.workload_class !== plan.workload_class, "each read of a map inside is a fresh object")
    }

    // ---- the helpers carried over, each once ----

    function test_carried_mapValue_joinParts_hasObjectData() {
        var words = make()
        playLongTide()
        compare(words.mapValue(playerController.planSummary, "mode"), "direct_play")
        compare(words.mapValue(playerController.planSummary, "selected_subtitle_track"), "")
        compare(words.mapValue(null, "mode"), "")
        compare(words.joinParts(["direct_play", "", "direct_file"]), "direct_play · direct_file")
        verify(words.hasObjectData(playerController.planSummary))
        verify(!words.hasObjectData(playerController.jobState))
        verify(!words.hasObjectData(null))
        verify(words.hasObjectData("text"))
    }

    function test_carried_diagnosticJobState() {
        var words = make()
        compare(words.diagnosticJobState(), "")
        playerController.give("jobState", convertedJob)
        compare(words.diagnosticJobState(), "running")
        var failed = JSON.parse(JSON.stringify(convertedJob))
        failed.state = "failed"; failed.error_kind = "ffmpeg_exit"
        playerController.give("jobState", failed)
        compare(words.diagnosticJobState(), "failed (ffmpeg_exit)")
        failed.state = null
        playerController.give("jobState", failed)
        compare(words.diagnosticJobState(), "ffmpeg_exit")
    }

    function test_carried_diagnostic_labels_on_both_shapes_of_the_plan() {
        var words = make()
        playLongTide()
        compare(words.playbackDiagnosticLabels(), ["Original quality"])
        compare(words.playbackDiagnosticsText(), "Original quality")
        verify(words.planReasonIncludes(playerController.planSummary, "capabilities"))
        verify(!words.planReasonIncludes(playerController.planSummary, "bandwidth"))

        // After the first poll the plan is the server's smaller summary.
        playerController.mode = "video_transcode"
        playerController.give("planSummary", convertedPollPlan)
        compare(words.playbackDiagnosticLabels(),
                ["Converting audio", "Converting video", "Reducing quality for bandwidth"])
        compare(words.playbackDiagnosticsText(),
                "Converting audio · Converting video · Reducing quality for bandwidth")

        var list = ["Burning subtitles"]
        words.addDiagnosticLabel(list, "Burning subtitles")
        words.addDiagnosticLabel(list, "Tone mapping HDR to SDR")
        compare(list, ["Burning subtitles", "Tone mapping HDR to SDR"])
    }

    function test_carried_map_readers() {
        var words = make()
        playLongTide()
        var plan = playerController.planSummary
        compare(words.objectValue(plan, "feasibility").reason, "server_transcode_not_required")
        compare(Object.keys(words.objectValue(plan, "audio_output")).length, 0)
        compare(words.arrayValue(plan, "reasons").length, 2)
        compare(words.arrayValue(plan, "missing").length, 0)
        compare(words.firstMapValue(plan, ["planVersion", "plan_version"]), 1)
        compare(words.firstMapValue(plan, ["selected_subtitle_track"]), "")
        compare(words.joinArrayValues(plan.reasons),
                "direct_play_all_capabilities_satisfied, server_transcode_not_required")
        compare(words.joinArrayValues(undefined), "")
        compare(words.titleCaseFromId("next_unwatched_episode"), "Next Unwatched Episode")
        compare(words.preferredPlanSummary({}).mode, "direct_play")
    }

    function test_carried_up_next_words() {
        var words = make()
        compare(words.upNextTitle(), "Next episode")
        playerController.give("upNext", rainWeek)
        playerController.upNextPromptVisible = true
        playerController.upNextCountdownRemaining = 8
        compare(words.upNextTitle(), "Rain Week")
        compare(words.upNextSubtitle(), "S2 E5 · Next Unwatched Episode")
        compare(words.upNextStatusText(), "Playing in 8s")
        playerController.upNextCountdownRemaining = -1
        compare(words.upNextStatusText(), "Autoplay paused")
        playerController.upNextPromptVisible = false
        compare(words.upNextStatusText(), "")
    }

    function test_carried_failure_words() {
        var words = make()
        failCapacity()
        compare(words.sessionMessage, capacityError.message)
        compare(words.structuredErrorSummary(),
                "transcode_capacity_exhausted · 503 · transcode_capacity_exhausted: source_bitrate_exceeds_policy")
        compare(words.preferredRemediation().user_message,
                "This server cannot play this item with the requested settings.")
        compare(words.actionLabel("lower_quality"), "Retry at a lower quality.")
        compare(words.actionLabel("something_new"), "Something New")
        compare(words.remediationDetailsText(),
                "This server cannot play this item with the requested settings.\n"
                + "Actions: Try Original Quality on this client. Retry at a lower quality. Check server playback settings.\n"
                + "Admin: Playback planning returned no feasible direct, remux, transcode, fallback, or downgrade path.")
        compare(words.feasibilityDiagnosticsText(),
                "Reason: source_bitrate_exceeds_policy\n"
                + "Envelope: support unknown · performance unknown · confidence unknown")
        playerController.ffmpegLogTail = "[hls] Opening 'seg_00001.ts' for writing"
        compare(words.errorDetailsText(),
                words.structuredErrorSummary() + "\n\n" + words.remediationDetailsText() + "\n\n"
                + words.feasibilityDiagnosticsText() + "\n\n" + playerController.ffmpegLogTail)
    }

    function test_carried_session_message() {
        var words = make()
        compare(words.sessionMessage, "")
        playerController.sessionState = "ended"
        compare(words.sessionMessage, "Session ended")
        playerController.sessionState = "error"
        compare(words.sessionMessage, "Playback session error")
        playerController.sessionState = "active"
        playerController.sessionError = "Seek failed"
        compare(words.sessionMessage, "Seek failed")
    }

    // ---- the new words ----

    function test_clock() {
        var words = make()
        compare(words.clock(0), "0:00")
        compare(words.clock(5), "0:05")
        compare(words.clock(59.9), "0:59")
        compare(words.clock(1100), "18:20")
        compare(words.clock(2880), "48:00")
        compare(words.clock(3540), "59:00")
        compare(words.clock(3600), "1:00:00")
        compare(words.clock(4360), "1:12:40")
        compare(words.clock(7680), "2:08:00")
        compare(words.clock(undefined), "0:00")
        compare(words.clock(NaN), "0:00")
        compare(words.clock(Infinity), "0:00")
        compare(words.clock(-3), "0:00")
    }

    function test_busy_words_and_the_seek_notice() {
        var words = make()
        compare(words.busyWords("", 0), "")
        compare(words.busyWords("starting", 0), "Starting…")
        compare(words.busyWords("seeking", 3540), "Moving to 59:00…")
        compare(words.busyWords("seeking", 3720), "Moving to 1:02:00…")
        compare(words.busyWords("subtitles", 0), "Changing subtitles…")
        compare(words.busyWords("again", 0), "Starting again…")
        compare(words.busyWords("lower", 0), "Trying a lower quality…")
        compare(words.busyWords("next", 0), "Starting the next episode…")
        compare(words.seekNoticeWords(3540), "Couldn't move to 59:00.")
    }

    function test_track_words() {
        var words = make()
        compare(words.trackWords({ label: "Auto", trackId: "auto" }), "Automatic")
        compare(words.trackWords({ label: "Off", trackId: "no" }), "Off")
        compare(words.trackWords({ label: "ENG", trackId: "1", lang: "eng", title: "" }, 6), "English · 5.1")
        compare(words.trackWords({ label: "ENG • Commentary", trackId: "2", lang: "eng", title: "Commentary" }, 2),
                "English · Commentary · Stereo")
        compare(words.trackWords({ label: "ENG • Commentary", trackId: "2", lang: "eng", title: "Commentary" }),
                "English · Commentary")
        compare(words.trackWords({ label: "EN • English", trackId: "3", lang: "en", title: "English" }), "English")
        compare(words.trackWords({ label: "ENG • English 5.1", trackId: "3", lang: "eng", title: "English 5.1" }, 6),
                "English · 5.1")
        compare(words.trackWords({ label: "SPA", trackId: "4", lang: "spa", title: "" }), "Spanish")
        compare(words.trackWords({ label: "PT-BR", trackId: "5", lang: "pt-BR", title: "" }), "Portuguese (Brazil)")
        compare(words.trackWords({ label: "UND", trackId: "6", lang: "und", title: "" }), "Unknown")
        compare(words.trackWords({ label: "XQZ", trackId: "7", lang: "xqz", title: "" }), "XQZ")
        compare(words.trackWords({ label: "Director", trackId: "8", lang: "", title: "Director" }, 1), "Director · Mono")
        compare(words.trackWords({ label: "Track 9", trackId: "9", lang: "", title: "" }), "Track 9")
        compare(words.trackWords({ label: "JPN", trackId: "10", lang: "jpn", title: "", channels: 2 }), "Japanese · Stereo")
        compare(words.trackWords(null), "")
        compare(words.languageName("en"), "English")
        compare(words.languageName("English"), "English")
    }

    // The rows as the core keeps them, in a list model, read back with get().
    ListModel { id: trackRows }
    function test_track_words_from_a_list_model() {
        var words = make()
        trackRows.clear()
        trackRows.append({ label: "Auto", trackId: "auto" })
        trackRows.append({ label: "ENG", trackId: "1", lang: "eng", title: "" })
        trackRows.append({ label: "ENG • Commentary", trackId: "2", lang: "eng", title: "Commentary" })
        compare(words.trackWords(trackRows.get(0)), "Automatic")
        compare(words.trackWords(trackRows.get(1), 6), "English · 5.1")
        compare(words.trackWords(trackRows.get(2)), "English · Commentary")
    }

    function test_failure_sentence() {
        var words = make()
        // With nothing at all.
        compare(words.failureSentence(), "Something went wrong while starting this.")

        // The server's sentence for people, as drawn.
        failCapacity()
        compare(words.failureSentence(), "This server cannot play this item with the requested settings.")

        // The same code without its advice: a code the app knows.
        playerController.give("lastStructuredError", {
            endpoint: "/api/v1/play", status: 503, code: "transcode_capacity_exhausted",
            message: "transcode_capacity_exhausted: source_bitrate_exceeds_policy" })
        compare(words.failureSentence(), "The server is busy right now. Try again in a few minutes.")

        // A code only.
        playerController.sessionError = ""
        playerController.give("lastStructuredError", { code: "transcode_capacity_exhausted" })
        compare(words.failureSentence(), "The server is busy right now. Try again in a few minutes.")
        playerController.give("lastStructuredError", { code: "weird_new_failure" })
        compare(words.failureSentence(), "Something went wrong while starting this.")

        // The server's message is not a sentence for people: its code is.
        playerController.give("lastStructuredError", readinessError)
        playerController.sessionError = readinessError.message
        compare(words.failureSentence(), "Something went wrong on the server.")
        playerController.give("lastStructuredError", invalidSessionError)
        playerController.sessionError = invalidSessionError.message
        compare(words.failureSentence(), "The server ended this playback.")

        // A sentence of the client's own.
        playerController.give("lastStructuredError", {
            endpoint: "/api/v1/play", message: "No playback request is available to retry." })
        playerController.sessionError = "No playback request is available to retry."
        compare(words.failureSentence(), "No playback request is available to retry.")
        playerController.give("lastStructuredError", {
            endpoint: "/api/v1/play", code: "base_url_missing", message: "Base URL is not set." })
        compare(words.failureSentence(), "The app has no server address.")

        // A poll's error, with no structured error kept.
        playerController.give("lastStructuredError", {})
        playerController.sessionError = "ffmpeg exited with status 1"
        compare(words.failureSentence(), "Something went wrong while starting this.")
        // W5: a failure with state "error" and no structured error is the poll's answer: the
        // server did answer, whatever its text says.
        playerController.sessionError = "Connection refused"
        compare(words.failureSentence(), "Something went wrong while starting this.")
    }

    function test_next_words() {
        var words = make()
        compare(words.nextWords(), "")
        playerController.give("upNext", rainWeek)
        playerController.give("playbackPreferences", preferences)
        playerController.upNextPromptVisible = true
        playerController.upNextCountdownRemaining = 8
        compare(words.nextWords(), "Plays in 8 seconds")
        playerController.upNextCountdownRemaining = 1
        compare(words.nextWords(), "Plays in 1 second")
        playerController.paused = true
        compare(words.nextWords(), "Paused")
        playerController.paused = false

        playerController.upNextCountdownRemaining = -1
        compare(words.nextWords(), "Autoplay is paused")

        var blocked = JSON.parse(JSON.stringify(rainWeek))
        blocked.autoplay.block_reason = "max_consecutive_reached"
        playerController.give("upNext", blocked)
        compare(words.nextWords(), "Stopped after 3 episodes in a row")
        blocked.autoplay.block_reason = "max_elapsed_reached"
        playerController.give("upNext", blocked)
        compare(words.nextWords(), "Stopped after 3 hours")
        blocked.autoplay.max_elapsed_minutes = 90
        playerController.give("upNext", blocked)
        compare(words.nextWords(), "Stopped after 90 minutes")
        blocked.autoplay.block_reason = "disabled"
        playerController.give("upNext", blocked)
        compare(words.nextWords(), "Autoplay is off")
        blocked.autoplay.block_reason = "max_consecutive_zero"
        playerController.give("upNext", blocked)
        compare(words.nextWords(), "Autoplay is off")

        playerController.give("upNext", rainWeek)
        var off = JSON.parse(JSON.stringify(preferences))
        off.autoplay_enabled = false
        playerController.give("playbackPreferences", off)
        compare(words.nextWords(), "Autoplay is off")
    }

    // ---- the rulings of the second wave ----

    // Ruling 1: the card's words from a map that is given, and from the logic with no arguments.
    function test_next_title_and_line_from_the_logic() {
        var words = make()
        compare(words.nextTitle(), "")
        compare(words.nextLine(), "")
        playerController.give("upNext", rainWeek)
        compare(words.nextTitle(), "Rain Week")
        compare(words.nextLine(), "S2 · E5")
        verify(!serverWords.test(words.nextLine()))
    }

    function test_next_line_as_this_look_writes_an_episode() {
        var words = make()
        compare(words.nextLine({ season_number: 2, episode_number: 5 }), "S2 · E5")
        compare(words.nextLine({ seasonNumber: 2, episodeNumber: 5 }), "S2 · E5")
        compare(words.nextLine({ season_number: 0, episode_number: 2 }), "Special · E2")
        compare(words.nextLine({ season_number: 3, episode_number: null, absolute_episode_number: 25 }), "E25")
        compare(words.nextLine({ season_number: 3, episode_number: 0, absolute_episode_number: 25 }), "E25")
        compare(words.nextLine({ season_number: null, episode_number: 7 }), "E7")
        compare(words.nextLine({ season_number: 3, episode_number: null, absolute_episode_number: null }), "")
        compare(words.nextLine({ title: "Rain Week" }), "")
        compare(words.nextLine({}), "")
        compare(words.nextLine(null), "")
        compare(words.nextTitle({ title: "Rain Week" }), "Rain Week")
        compare(words.nextTitle({ name: "Rain Week" }), "Rain Week")
        compare(words.nextTitle({}), "")
        compare(words.nextTitle(null), "")
    }

    function test_next_words_from_the_copies_kept_at_the_end() {
        var words = make()
        // The end of a film: endSession emptied the logic's next episode; the core kept plain
        // copies. The card reads the copies, and the empty logic changes nothing.
        playerController.give("upNext", {})
        playerController.upNextPromptVisible = false
        playerController.upNextCountdownRemaining = 8
        playerController.paused = true
        var kept = JSON.parse(JSON.stringify(rainWeek))
        var keptPreferences = JSON.parse(JSON.stringify(preferences))
        compare(words.nextTitle(kept), "Rain Week")
        compare(words.nextLine(kept), "S2 · E5")
        compare(words.nextWords(kept, keptPreferences), "Autoplay is paused")
        compare(words.nextWords(kept, keptPreferences, true, -1, false), "Autoplay is paused")
        keptPreferences.autoplay_enabled = false
        compare(words.nextWords(kept, keptPreferences, true, -1, false), "Autoplay is off")
        kept.autoplay.block_reason = "max_consecutive_reached"
        compare(words.nextWords(kept, keptPreferences, true, -1, false), "Stopped after 3 episodes in a row")
        compare(words.nextWords(kept, keptPreferences, false, -1, false), "")

        // Every field given, as the page could while the logic still runs the countdown.
        compare(words.nextWords(rainWeek, preferences, true, 8, false), "Plays in 8 seconds")
        compare(words.nextWords(rainWeek, preferences, true, 1, false), "Plays in 1 second")
        compare(words.nextWords(rainWeek, preferences, true, 8, true), "Paused")

        // With no arguments it still reads the logic as built.
        compare(words.nextWords(), "")
        playerController.upNextPromptVisible = true
        compare(words.nextWords(), "Paused")
        playerController.paused = false
        compare(words.nextWords(), "Plays in 8 seconds")
    }

    function test_next_words_from_a_view_the_controller_handed_out() {
        var words = make()
        playerController.give("upNext", rainWeek)
        playerController.give("playbackPreferences", preferences)
        var next = playerController.upNext
        var prefs = playerController.playbackPreferences
        compare(words.nextTitle(next), "Rain Week")
        compare(words.nextLine(next), "S2 · E5")
        compare(words.nextWords(next, prefs, true, -1, false), "Autoplay is paused")
    }

    // Ruling 2: the words of the states, the failure panel and the clock, in one place.
    function test_state_words() {
        var words = make()
        compare(words.stateWords("finished"), { title: "Finished", sentence: "", again: "", back: "Back" })
        compare(words.stateWords("stopped"),
                { title: "Playback stopped", sentence: "The server ended this playback.", again: "", back: "Back" })
        compare(words.stateWords("noAnswer"),
                { title: "No answer came from the server.", sentence: "", again: "Try again", back: "Back" })
        compare(words.stateWords(""), { title: "", sentence: "", again: "", back: "" })
        compare(words.stateWords("failed"), { title: "", sentence: "", again: "", back: "" })
        compare(words.stateWords(undefined), { title: "", sentence: "", again: "", back: "" })
    }

    function test_failure_panel_words() {
        var words = make()
        compare(words.failureTitle, "This can't play right now")
        compare(words.retryWords, "Try again")
        compare(words.lowerWords, "Try a lower quality")
        compare(words.closeWords, "Close")
        compare(words.retryFromWords(4360), "Try again from 1:12:40")
        compare(words.retryFromWords(4318), "Try again from 1:11:58")
        compare(words.retryFromWords(1), "Try again from 0:01")
        // At a start that failed there is nothing to go back to.
        compare(words.retryFromWords(0), "")
        compare(words.retryFromWords(0.6), "")
        compare(words.retryFromWords(-5), "")
        compare(words.retryFromWords(NaN), "")
        compare(words.retryFromWords(undefined), "")
    }

    function test_clock_words() {
        var words = make()
        compare(words.clockWords(1100, 2880), "18:20 / 48:00")
        compare(words.clockWords(4360, 7680), "1:12:40 / 2:08:00")
        compare(words.clockWords(0, 2880), "0:00 / 48:00")
        compare(words.clockWords(1100, 0), "18:20")
        compare(words.clockWords(1100, NaN), "18:20")
        compare(words.clockWords(1100, undefined), "18:20")
        compare(words.clockWords(1100, -1), "18:20")
    }

    // Ruling 3: an "invalid session" in the player is the playback, not the sign-in.
    function test_invalid_session_is_the_playback_not_the_sign_in() {
        var words = make()
        playerController.sessionState = "error"
        playerController.give("lastStructuredError", invalidSessionError)
        playerController.sessionError = invalidSessionError.message
        compare(words.failureSentence(), "The server ended this playback.")
        // Only the error text, as a poll or a seek leaves it.
        playerController.give("lastStructuredError", {})
        compare(words.failureSentence(), "The server ended this playback.")
        // Only the structured message.
        playerController.sessionError = ""
        playerController.give("lastStructuredError", { status: 401, code: "unauthorized", message: "Invalid session" })
        compare(words.failureSentence(), "The server ended this playback.")
        verify(words.failureSentence() !== "You are signed out.")
        // The server's own sentence for people still comes first.
        playerController.give("lastStructuredError", {
            code: "unauthorized", message: "invalid session",
            details: { remediation: { user_message: "This playback was stopped from another device." } } })
        compare(words.failureSentence(), "This playback was stopped from another device.")
    }

    // Ruling 4: the rows keep their four parts, and "Copy" is the one text of them.
    function test_technical_rows_keep_value_and_code_apart() {
        var words = make()
        playLongTide()
        var rows = words.technicalRows()
        for (var i = 0; i < rows.length; i++) {
            compare(Object.keys(rows[i]).sort(), ["code", "group", "label", "value"], rows[i].label)
        }
        var howItPlays = row(rows, "How it plays")
        compare(howItPlays.value, "Original quality")
        compare(howItPlays.code, "direct_play · direct_file")
        verify(words.technicalText().indexOf("How it plays: Original quality · direct_play · direct_file") === 0)
    }

    function test_skip_words() {
        var words = make()
        compare(words.skipWords(), "")
        playerController.activeSkipLabel = "Skip Intro"
        compare(words.skipWords(), "Skip intro")
        playerController.activeSkipLabel = "Skip Recap"
        compare(words.skipWords(), "Skip recap")
        playerController.activeSkipLabel = "Skip Credits"
        compare(words.skipWords(), "Skip credits")
        playerController.activeSkipLabel = "Skip Outro"
        compare(words.skipWords(), "Skip outro")
        playerController.activeSkipLabel = "Skip"
        compare(words.skipWords(), "Skip")
    }

    // ---- "Technical details" ----

    function test_technical_rows_while_playing_as_drawn() {
        var words = make()
        compare(words.technicalRows(), [])
        playLongTide()
        var rows = words.technicalRows()
        compare(labels(rows), ["How it plays", "Picture quality", "Audio the server planned",
                               "Subtitles the server planned", "File", "Why the server chose this",
                               "Playback state"])
        compare(row(rows, "How it plays").value, "Original quality")
        compare(row(rows, "How it plays").code, "direct_play · direct_file")
        compare(row(rows, "Picture quality").value, "Original")
        compare(row(rows, "Audio the server planned").value, "Stream 1")
        compare(row(rows, "Subtitles the server planned").value, "None")
        compare(row(rows, "File").code, "ac14c10a-d756-5316-86fb-0d83e6f61173")
        compare(row(rows, "Why the server chose this").code, "direct_play_all_capabilities_satisfied")
        compare(row(rows, "Playback state").code, "active")
        for (var i = 0; i < rows.length; i++) {
            compare(rows[i].group, "", rows[i].label)
        }
        // While nothing went wrong the server's checks are not among the rows, as today's notice
        // does not show; the plan does carry them.
        verify(words.feasibilityDiagnosticsText() !== "")
        compare(row(rows, "The server's checks"), null)
    }

    function test_technical_rows_after_the_first_poll_with_a_next_episode() {
        var words = make()
        playLongTide()
        playerController.mode = "video_transcode"
        playerController.delivery = "hls_fmp4"
        playerController.give("planSummary", convertedPollPlan)
        playerController.give("jobState", convertedJob)
        playerController.give("upNext", rainWeek)
        var rows = words.technicalRows()
        compare(row(rows, "How it plays").value, "Converting audio · Converting video · Reducing quality for bandwidth")
        compare(row(rows, "How it plays").code, "video_transcode · hls_fmp4")
        compare(row(rows, "Server's work").code, "running")
        compare(row(rows, "Why this episode is next").code, "next_unwatched_episode")
    }

    function test_technical_rows_after_a_failure_hold_the_whole_notice() {
        var words = make()
        failCapacity()
        playerController.ffmpegLogTail = "[hls] Opening 'seg_00001.ts' for writing"
        var rows = words.technicalRows()
        compare(labels(rows), ["Playback state", "The server's answer", "Advice for the server's owner",
                               "The server's checks", "Server log"])
        compare(row(rows, "Server log").group, "What went wrong")
        compare(row(rows, "The server's answer").code, words.structuredErrorSummary())

        // Everything today's notice showed is in the text "Copy" gives.
        var copied = words.technicalText()
        var sections = words.errorDetailsText().split("\n\n")
        compare(sections.length, 4)
        for (var i = 0; i < sections.length; i++) {
            verify(copied.indexOf(sections[i]) >= 0, sections[i])
        }
        verify(copied.indexOf("Playback state: error") >= 0)
        verify(copied.indexOf("\nWhat went wrong\n") >= 0)

        // An error text that is not the structured message is kept too.
        playerController.sessionState = "active"
        playerController.give("lastStructuredError", {})
        playerController.ffmpegLogTail = ""
        playerController.sessionError = "seek_failed: ffmpeg restart timed out"
        rows = words.technicalRows()
        compare(row(rows, "What the server said").code, "seek_failed: ffmpeg restart timed out")
    }

    function test_technical_text_while_playing() {
        var words = make()
        playLongTide()
        compare(words.technicalText(),
                "How it plays: Original quality · direct_play · direct_file\n"
                + "Picture quality: Original\n"
                + "Audio the server planned: Stream 1\n"
                + "Subtitles the server planned: None\n"
                + "File: ac14c10a-d756-5316-86fb-0d83e6f61173\n"
                + "Why the server chose this: direct_play_all_capabilities_satisfied\n"
                + "Playback state: active")
    }

    // ---- no word of the server's outside "Technical details" ----

    function test_no_server_words_outside_the_technical_rows() {
        var words = make()
        var said = []
        var busy = ["", "starting", "seeking", "subtitles", "again", "lower", "next"]
        for (var b = 0; b < busy.length; b++) {
            said.push(words.busyWords(busy[b], 4360))
        }
        said.push(words.seekNoticeWords(3540), words.clock(7680))
        said.push(words.trackWords({ trackId: "auto" }), words.trackWords({ trackId: "no" }),
                  words.trackWords({ label: "UND", trackId: "1", lang: "und", title: "" }, 6),
                  words.trackWords({ label: "ENG", trackId: "2", lang: "eng", title: "Commentary" }, 2))

        var failures = [{}, capacityError, readinessError, invalidSessionError,
                        { code: "transcode_capacity_exhausted" }, { code: "unsupported_codec" },
                        { code: "ffmpeg_startup_failed" }, { code: "hls_artifact_missing" },
                        { message: "Stream session expired before transcode began" },
                        { message: "transcode_capacity_exhausted: source_bitrate_exceeds_policy",
                          details: { remediation: { user_message: "The transcode queue is full." } } }]
        playerController.sessionState = "error"
        for (var f = 0; f < failures.length; f++) {
            playerController.give("lastStructuredError", failures[f])
            playerController.sessionError = failures[f].message || ""
            said.push(words.failureSentence())
        }
        var codes = Object.keys(words.codeSentences)
        for (var c = 0; c < codes.length; c++) {
            said.push(words.codeSentences[codes[c]])
        }

        playerController.give("upNext", rainWeek)
        playerController.upNextPromptVisible = true
        playerController.upNextCountdownRemaining = 8
        said.push(words.nextWords())
        var reasons = ["max_consecutive_reached", "max_elapsed_reached", "disabled", "max_consecutive_zero"]
        for (var r = 0; r < reasons.length; r++) {
            var blocked = JSON.parse(JSON.stringify(rainWeek))
            blocked.autoplay.block_reason = reasons[r]
            playerController.give("upNext", blocked)
            playerController.upNextCountdownRemaining = -1
            said.push(words.nextWords())
        }
        var skips = ["Skip Intro", "Skip Recap", "Skip Preview", "Skip Credits", "Skip Outro", "Skip"]
        for (var s = 0; s < skips.length; s++) {
            playerController.activeSkipLabel = skips[s]
            said.push(words.skipWords())
        }

        for (var i = 0; i < said.length; i++) {
            verify(!serverWords.test(said[i]), "a server's word in: " + said[i])
        }
        // The labels of the technical rows are the person's words too; only their values are
        // the server's.
        failCapacity()
        playLongTide()
        playerController.sessionState = "error"
        var rows = words.technicalRows()
        for (var k = 0; k < rows.length; k++) {
            verify(!serverWords.test(rows[k].label), "a server's word in the label: " + rows[k].label)
            verify(!serverWords.test(rows[k].group), "a server's word in the group: " + rows[k].group)
        }
    }

    // ---- the first fix round ----

    // K5: whatever reads as signed out is, in the player, the playback the server ended.
    function test_k5_the_player_never_says_signed_out() {
        var words = make()
        playerController.sessionState = "error"
        var messages = ["Missing authorization header", "invalid or expired token", "Unauthorized",
                        "Session has expired", "Session is no longer valid", "Not signed in",
                        "Refresh token rejected", "Membership is no longer active"]
        for (var i = 0; i < messages.length; i++) {
            playerController.give("lastStructuredError", { status: 401, message: messages[i] })
            playerController.sessionError = messages[i]
            compare(words.failureSentence(), "The server ended this playback.", messages[i])
            // Only the error text, as a poll leaves it.
            playerController.give("lastStructuredError", {})
            compare(words.failureSentence(), "The server ended this playback.", messages[i])
        }
        // A code alone, with no message.
        playerController.sessionError = ""
        var codes = ["unauthorized", "session_expired"]
        for (var c = 0; c < codes.length; c++) {
            playerController.give("lastStructuredError", { code: codes[c] })
            compare(words.failureSentence(), "The server ended this playback.", codes[c])
        }
        playerController.give("lastStructuredError", { details: { error_taxonomy: "unauthorized" } })
        compare(words.failureSentence(), "The server ended this playback.")
        // None of the app's sentences for a code says it either.
        var known = Object.keys(words.codeSentences)
        for (var k = 0; k < known.length; k++) {
            verify(words.codeSentences[known[k]] !== "You are signed out.", known[k])
        }
    }

    // words-1: two tracks that today's player told apart are told apart.
    function test_words1_regions_scripts_and_norwegian_are_kept() {
        var words = make()
        compare(words.trackWords({ label: "PT-BR", trackId: "3", lang: "pt-BR", title: "" }), "Portuguese (Brazil)")
        compare(words.trackWords({ label: "PT-PT", trackId: "4", lang: "pt-PT", title: "" }), "Portuguese (Portugal)")
        compare(words.trackWords({ label: "ES-419", trackId: "5", lang: "es-419", title: "" }), "Spanish (Latin America)")
        compare(words.trackWords({ label: "ES-ES", trackId: "6", lang: "es-ES", title: "" }), "Spanish (Spain)")
        compare(words.trackWords({ label: "ZH-HANS", trackId: "7", lang: "zh-Hans", title: "" }), "Chinese (Simplified)")
        compare(words.trackWords({ label: "ZH-HANT", trackId: "8", lang: "zh-Hant", title: "" }), "Chinese (Traditional)")
        compare(words.languageName("zh-Hant-TW"), "Chinese (Traditional, Taiwan)")
        compare(words.languageName("pt_br"), "Portuguese (Brazil)")
        // A region the app has no name for keeps its code.
        compare(words.languageName("pt-XQ"), "Portuguese (XQ)")
        compare(words.trackWords({ label: "NOB", trackId: "9", lang: "nob", title: "" }), "Norwegian Bokmål")
        compare(words.trackWords({ label: "NNO", trackId: "10", lang: "nno", title: "" }), "Norwegian Nynorsk")
        compare(words.languageName("nb"), "Norwegian Bokmål")
        compare(words.languageName("nn"), "Norwegian Nynorsk")
        compare(words.languageName("no"), "Norwegian")
        compare(words.languageName("en"), "English")
        compare(words.languageName("xqz"), "XQZ")
    }

    function test_words1_a_title_that_names_channels_when_none_are_known() {
        var words = make()
        compare(words.trackWords({ label: "ENG • English 5.1", trackId: "1", lang: "eng", title: "English 5.1" }, 0),
                "English · 5.1")
        compare(words.trackWords({ label: "ENG • English 2.0", trackId: "2", lang: "eng", title: "English 2.0" }, 0),
                "English · Stereo")
        compare(words.trackWords({ label: "ENG • English 7.1", trackId: "3", lang: "eng", title: "English 7.1" }),
                "English · 7.1")
        compare(words.trackWords({ label: "ENG • Mono", trackId: "4", lang: "eng", title: "Mono" }), "English · Mono")
        // A known count still wins over the title.
        compare(words.trackWords({ label: "ENG • English 5.1", trackId: "1", lang: "eng", title: "English 5.1" }, 2),
                "English · Stereo")
    }

    // The last guard: two rows of one list never read the same.
    function test_words1_two_rows_of_one_list_never_read_the_same() {
        var words = make()
        var rows = [{ label: "Auto", trackId: "auto" },
                    { label: "ENG", trackId: "1", lang: "eng", title: "" },
                    { label: "ENG", trackId: "2", lang: "eng", title: "" },
                    { label: "SPA", trackId: "3", lang: "spa", title: "" }]
        var said = rows.map(function(row) { return words.trackWords(row, row.channels, rows) })
        compare(said, ["Automatic", "English · Track 1", "English · Track 2", "Spanish"])

        // The same, with titles that say nothing more and with channels.
        rows = [{ label: "ENG • English", trackId: "1", lang: "eng", title: "English", channels: 6 },
                { label: "ENG", trackId: "2", lang: "eng", title: "", channels: 6 },
                { label: "ENG", trackId: "3", lang: "eng", title: "", channels: 2 }]
        said = rows.map(function(row) { return words.trackWords(row, row.channels, rows) })
        compare(said, ["English · 5.1 · Track 1", "English · 5.1 · Track 2", "English · Stereo"])

        // From a list model, as the core keeps the rows.
        trackRows.clear()
        trackRows.append({ label: "Off", trackId: "no" })
        trackRows.append({ label: "ENG", trackId: "4", lang: "eng", title: "" })
        trackRows.append({ label: "ENG", trackId: "5", lang: "eng", title: "" })
        compare(words.trackWords(trackRows.get(1), undefined, trackRows), "English · Track 4")
        compare(words.trackWords(trackRows.get(2), undefined, trackRows), "English · Track 5")
        compare(words.trackWords(trackRows.get(0), undefined, trackRows), "Off")
        // Without the list the words are as they were.
        compare(words.trackWords(trackRows.get(1)), "English")
    }

    // words-2: the language is not said twice.
    function test_words2_the_language_is_not_said_twice() {
        var words = make()
        compare(words.trackWords({ label: "ENG • English Commentary", trackId: "2", lang: "eng",
                                   title: "English Commentary" }, 2), "English · Commentary · Stereo")
        compare(words.trackWords({ label: "ENG • English SDH", trackId: "3", lang: "eng", title: "English SDH" }),
                "English · SDH")
        compare(words.trackWords({ label: "ENG • Commentary (English)", trackId: "4", lang: "eng",
                                   title: "Commentary (English)" }), "English · Commentary")
        compare(words.trackWords({ label: "ENG • SDH [eng]", trackId: "5", lang: "eng", title: "SDH [eng]" }),
                "English · SDH")
        compare(words.trackWords({ label: "ENG • English - Director's Commentary", trackId: "6", lang: "eng",
                                   title: "English - Director's Commentary" }), "English · Director's Commentary")
        compare(words.trackWords({ label: "PT-BR • Portuguese (Brazil) Forced", trackId: "7", lang: "pt-BR",
                                   title: "Portuguese (Brazil) Forced" }), "Portuguese (Brazil) · Forced")
        compare(words.trackWords({ label: "ENG • Commentary (Director)", trackId: "8", lang: "eng",
                                   title: "Commentary (Director)" }), "English · Commentary (Director)")
    }

    // words-3: a playback that fails part-way through did not fail to start.
    function test_words3_a_failure_part_way_through() {
        var words = make()
        playerController.sessionState = "error"
        playerController.sessionError = "startup_failed: ffmpeg exited before playlist was ready: exit status: 1"
        playerController.position = 4318
        compare(words.failureSentence(), "Something went wrong while playing this.")
        compare(words.retryFromWords(playerController.position), "Try again from 1:11:58")
        playerController.position = 0
        compare(words.failureSentence(), "Something went wrong while starting this.")
        // The same test as the place to go back to: under one second there is none.
        playerController.position = 0.6
        compare(words.failureSentence(), "Something went wrong while starting this.")
        playerController.position = 1
        compare(words.failureSentence(), "Something went wrong while playing this.")
        playerController.position = NaN
        compare(words.failureSentence(), "Something went wrong while starting this.")
    }

    // words-4: the server's tool names are not the main line either.
    function test_words4_tool_names_are_not_the_main_line() {
        var words = make()
        playerController.sessionState = "error"
        var said = ["FFmpeg exited before the playlist was ready", "The HLS segments were not written",
                    "VAAPI could not open the device", "NVENC ran out of sessions",
                    "The encoder stopped", "The decoder could not open the file",
                    "Libx264 was not found", "Ffprobe could not read the file"]
        for (var i = 0; i < said.length; i++) {
            playerController.give("lastStructuredError", { message: said[i] })
            playerController.sessionError = said[i]
            compare(words.failureSentence(), "Something went wrong while starting this.", said[i])
            verify(!words.readableSentence(said[i]), said[i])
        }
        // A sentence for people still is.
        verify(words.readableSentence("This file is not on the server any more."))
    }

    // lost-2: after the end, the kept next episode still says why it is next.
    function test_lost2_why_the_next_episode_is_next_after_the_end() {
        var words = make()
        playLongTide()
        playerController.give("upNext", {})
        var kept = JSON.parse(JSON.stringify(rainWeek))
        compare(row(words.technicalRows(), "Why this episode is next"), null)
        compare(row(words.technicalRows(kept), "Why this episode is next").code, "next_unwatched_episode")
        verify(words.technicalText(kept).indexOf("Why this episode is next: next_unwatched_episode") >= 0)
        verify(words.technicalText().indexOf("Why this episode is next") < 0)
        // While the logic has its own next episode, its own is read.
        var other = JSON.parse(JSON.stringify(rainWeek))
        other.reason = "season_continuation"
        playerController.give("upNext", rainWeek)
        compare(row(words.technicalRows(other), "Why this episode is next").code, "next_unwatched_episode")
        // With nothing given and nothing in the logic, as before.
        playerController.give("upNext", {})
        compare(row(words.technicalRows(undefined), "Why this episode is next"), null)
        compare(row(words.technicalRows(null), "Why this episode is next"), null)
    }

    // ---- the second fix round ----

    // pw-4 and words-2: every row of the readers' matrix, as a person should read it. Columns:
    // the code, the title, then the words with no channel count (and with 0 or 3, which have no
    // everyday name), with 1, 2, 6 and 8 channels.
    function test_pw4_every_row_of_the_matrix_data() {
        var rows = [
            ["eng", "EN", "English", "English · Mono", "English · Stereo", "English · 5.1", "English · 7.1"],
            ["en", "ENG", "English", "English · Mono", "English · Stereo", "English · 5.1", "English · 7.1"],
            ["en", "Eng SDH", "English · SDH", "English · SDH · Mono", "English · SDH · Stereo", "English · SDH · 5.1", "English · SDH · 7.1"],
            ["eng", "EN SDH", "English · SDH", "English · SDH · Mono", "English · SDH · Stereo", "English · SDH · 5.1", "English · SDH · 7.1"],
            ["en-US", "English (US)", "English (United States)", "English (United States) · Mono", "English (United States) · Stereo", "English (United States) · 5.1", "English (United States) · 7.1"],
            ["pt-BR", "Brazilian Portuguese", "Portuguese (Brazil) · Brazilian", "Portuguese (Brazil) · Brazilian · Mono", "Portuguese (Brazil) · Brazilian · Stereo", "Portuguese (Brazil) · Brazilian · 5.1", "Portuguese (Brazil) · Brazilian · 7.1"],
            ["pt-BR", "Brazilian", "Portuguese (Brazil) · Brazilian", "Portuguese (Brazil) · Brazilian · Mono", "Portuguese (Brazil) · Brazilian · Stereo", "Portuguese (Brazil) · Brazilian · 5.1", "Portuguese (Brazil) · Brazilian · 7.1"],
            ["es-419", "Latin American Spanish", "Spanish (Latin America) · Latin American", "Spanish (Latin America) · Latin American · Mono", "Spanish (Latin America) · Latin American · Stereo", "Spanish (Latin America) · Latin American · 5.1", "Spanish (Latin America) · Latin American · 7.1"],
            ["es-419", "Latin American", "Spanish (Latin America) · Latin American", "Spanish (Latin America) · Latin American · Mono", "Spanish (Latin America) · Latin American · Stereo", "Spanish (Latin America) · Latin American · 5.1", "Spanish (Latin America) · Latin American · 7.1"],
            ["es-ES", "Castilian", "Spanish (Spain) · Castilian", "Spanish (Spain) · Castilian · Mono", "Spanish (Spain) · Castilian · Stereo", "Spanish (Spain) · Castilian · 5.1", "Spanish (Spain) · Castilian · 7.1"],
            ["es-ES", "European Spanish", "Spanish (Spain) · European", "Spanish (Spain) · European · Mono", "Spanish (Spain) · European · Stereo", "Spanish (Spain) · European · 5.1", "Spanish (Spain) · European · 7.1"],
            ["fr-CA", "French Canadian", "French (Canada) · Canadian", "French (Canada) · Canadian · Mono", "French (Canada) · Canadian · Stereo", "French (Canada) · Canadian · 5.1", "French (Canada) · Canadian · 7.1"],
            ["zh-Hans", "Simplified Chinese", "Chinese (Simplified)", "Chinese (Simplified) · Mono", "Chinese (Simplified) · Stereo", "Chinese (Simplified) · 5.1", "Chinese (Simplified) · 7.1"],
            ["chi", "Simplified Chinese", "Chinese · Simplified", "Chinese · Simplified · Mono", "Chinese · Simplified · Stereo", "Chinese · Simplified · 5.1", "Chinese · Simplified · 7.1"],
            ["chi", "Traditional Chinese", "Chinese · Traditional", "Chinese · Traditional · Mono", "Chinese · Traditional · Stereo", "Chinese · Traditional · 5.1", "Chinese · Traditional · 7.1"],
            ["spa", "Español", "Spanish", "Spanish · Mono", "Spanish · Stereo", "Spanish · 5.1", "Spanish · 7.1"],
            ["fre", "Français", "French", "French · Mono", "French · Stereo", "French · 5.1", "French · 7.1"],
            ["jpn", "日本語", "Japanese", "Japanese · Mono", "Japanese · Stereo", "Japanese · 5.1", "Japanese · 7.1"],
            ["ger", "Deutsch", "German", "German · Mono", "German · Stereo", "German · 5.1", "German · 7.1"],
            ["und", "English", "English", "English · Mono", "English · Stereo", "English · 5.1", "English · 7.1"],
            ["und", "", "Unknown", "Unknown · Mono", "Unknown · Stereo", "Unknown · 5.1", "Unknown · 7.1"],
            ["", "English", "English", "English · Mono", "English · Stereo", "English · 5.1", "English · 7.1"],
            ["", "", "L", "L · Mono", "L · Stereo", "L · 5.1", "L · 7.1"],
            ["", "Commentary", "Commentary", "Commentary · Mono", "Commentary · Stereo", "Commentary · 5.1", "Commentary · 7.1"],
            ["und", "Commentary", "Commentary", "Commentary · Mono", "Commentary · Stereo", "Commentary · 5.1", "Commentary · 7.1"],
            ["eng", "English", "English", "English · Mono", "English · Stereo", "English · 5.1", "English · 7.1"],
            ["eng", "English 5.1", "English · 5.1", "English · Mono", "English · Stereo", "English · 5.1", "English · 7.1"],
            ["eng", "English [Forced]", "English · Forced", "English · Forced · Mono", "English · Forced · Stereo", "English · Forced · 5.1", "English · Forced · 7.1"],
            ["eng", "Forced", "English · Forced", "English · Forced · Mono", "English · Forced · Stereo", "English · Forced · 5.1", "English · Forced · 7.1"],
            ["eng", "Full Subtitles [SubsPlease]", "English · Full Subtitles [SubsPlease]", "English · Full Subtitles [SubsPlease] · Mono", "English · Full Subtitles [SubsPlease] · Stereo", "English · Full Subtitles [SubsPlease] · 5.1", "English · Full Subtitles [SubsPlease] · 7.1"],
            ["eng", "Signs & Songs", "English · Signs & Songs", "English · Signs & Songs · Mono", "English · Signs & Songs · Stereo", "English · Signs & Songs · 5.1", "English · Signs & Songs · 7.1"],
            ["eng", "English (Signs & Songs)", "English · Signs & Songs", "English · Signs & Songs · Mono", "English · Signs & Songs · Stereo", "English · Signs & Songs · 5.1", "English · Signs & Songs · 7.1"],
            ["eng", "Signs/Songs", "English · Signs/Songs", "English · Signs/Songs · Mono", "English · Signs/Songs · Stereo", "English · Signs/Songs · 5.1", "English · Signs/Songs · 7.1"],
            ["jpn", "Japanese 2.0", "Japanese · Stereo", "Japanese · Mono", "Japanese · Stereo", "Japanese · 5.1", "Japanese · 7.1"],
            ["jpn", "Stereo", "Japanese · Stereo", "Japanese · Mono", "Japanese · Stereo", "Japanese · 5.1", "Japanese · 7.1"],
            ["eng", "Dolby Atmos", "English · Dolby Atmos", "English · Dolby Atmos · Mono", "English · Dolby Atmos · Stereo", "English · Dolby Atmos · 5.1", "English · Dolby Atmos · 7.1"],
            ["eng", "English - AC3 5.1", "English · AC3 5.1", "English · AC3 5.1 · Mono", "English · AC3 5.1 · Stereo", "English · AC3 5.1", "English · AC3 5.1 · 7.1"],
            ["eng", "English DTS-HD MA 5.1", "English · DTS-HD MA 5.1", "English · DTS-HD MA 5.1 · Mono", "English · DTS-HD MA 5.1 · Stereo", "English · DTS-HD MA 5.1", "English · DTS-HD MA 5.1 · 7.1"],
            ["eng", "English AAC 2.0", "English · AAC 2.0", "English · AAC 2.0 · Mono", "English · AAC 2.0 · Stereo", "English · AAC 2.0 · 5.1", "English · AAC 2.0 · 7.1"],
            ["eng", "English (USA)", "English · USA", "English · USA · Mono", "English · USA · Stereo", "English · USA · 5.1", "English · USA · 7.1"],
            ["en-GB", "English (UK)", "English (United Kingdom)", "English (United Kingdom) · Mono", "English (United Kingdom) · Stereo", "English (United Kingdom) · 5.1", "English (United Kingdom) · 7.1"],
            ["eng", "English (CC)", "English · CC", "English · CC · Mono", "English · CC · Stereo", "English · CC · 5.1", "English · CC · 7.1"],
            ["eng", "SDH", "English · SDH", "English · SDH · Mono", "English · SDH · Stereo", "English · SDH · 5.1", "English · SDH · 7.1"],
            ["eng", "Track 1", "English · Track 1", "English · Track 1 · Mono", "English · Track 1 · Stereo", "English · Track 1 · 5.1", "English · Track 1 · 7.1"],
            ["mul", "", "Several languages", "Several languages · Mono", "Several languages · Stereo", "Several languages · 5.1", "Several languages · 7.1"],
            ["zxx", "", "No language", "No language · Mono", "No language · Stereo", "No language · 5.1", "No language · 7.1"],
            ["xx", "", "XX", "XX · Mono", "XX · Stereo", "XX · 5.1", "XX · 7.1"],
            ["xyz", "Commentary", "XYZ · Commentary", "XYZ · Commentary · Mono", "XYZ · Commentary · Stereo", "XYZ · Commentary · 5.1", "XYZ · Commentary · 7.1"],
            ["eng", "eng", "English", "English · Mono", "English · Stereo", "English · 5.1", "English · 7.1"],
            ["en", "en", "English", "English · Mono", "English · Stereo", "English · 5.1", "English · 7.1"],
            ["pt-BR", "pt-BR", "Portuguese (Brazil)", "Portuguese (Brazil) · Mono", "Portuguese (Brazil) · Stereo", "Portuguese (Brazil) · 5.1", "Portuguese (Brazil) · 7.1"],
            ["pt-BR", "PT-BR Forced", "Portuguese (Brazil) · Forced", "Portuguese (Brazil) · Forced · Mono", "Portuguese (Brazil) · Forced · Stereo", "Portuguese (Brazil) · Forced · 5.1", "Portuguese (Brazil) · Forced · 7.1"],
            ["pt-BR", "Portuguese", "Portuguese (Brazil)", "Portuguese (Brazil) · Mono", "Portuguese (Brazil) · Stereo", "Portuguese (Brazil) · 5.1", "Portuguese (Brazil) · 7.1"],
            ["por", "Portuguese (Brazil)", "Portuguese · Brazil", "Portuguese · Brazil · Mono", "Portuguese · Brazil · Stereo", "Portuguese · Brazil · 5.1", "Portuguese · Brazil · 7.1"],
            ["nob", "Norwegian", "Norwegian Bokmål", "Norwegian Bokmål · Mono", "Norwegian Bokmål · Stereo", "Norwegian Bokmål · 5.1", "Norwegian Bokmål · 7.1"],
            ["nor", "Bokmål", "Norwegian · Bokmål", "Norwegian · Bokmål · Mono", "Norwegian · Bokmål · Stereo", "Norwegian · Bokmål · 5.1", "Norwegian · Bokmål · 7.1"],
            ["eng", "English Commentary with Director", "English · Commentary with Director", "English · Commentary with Director · Mono", "English · Commentary with Director · Stereo", "English · Commentary with Director · 5.1", "English · Commentary with Director · 7.1"],
            ["eng", "Commentary by English cast", "English · Commentary by English cast", "English · Commentary by English cast · Mono", "English · Commentary by English cast · Stereo", "English · Commentary by English cast · 5.1", "English · Commentary by English cast · 7.1"],
        ]
        return rows.map(function(row) {
            return { tag: (row[0] === "" ? "(none)" : row[0]) + " + " + (row[1] === "" ? "(none)" : row[1]),
                     lang: row[0], title: row[1], none: row[2], mono: row[3], stereo: row[4], six: row[5], eight: row[6] }
        })
    }
    function test_pw4_every_row_of_the_matrix(data) {
        var words = make()
        var row = { label: "L", trackId: "1", lang: data.lang, title: data.title }
        compare(words.rowWords(row), data.none, "no count")
        compare(words.trackWords(row), data.none, "no count")
        compare(words.rowWords(row, 0), data.none, "0")
        compare(words.rowWords(row, 3), data.none, "3")
        compare(words.rowWords(row, 1), data.mono, "1")
        compare(words.rowWords(row, 2), data.stereo, "2")
        compare(words.rowWords(row, 6), data.six, "6")
        compare(words.rowWords(row, 8), data.eight, "8")
    }

    // pw-4: what is dropped is dropped whole, and only where it is certainly a repeat.
    function test_pw4_only_whole_runs_are_dropped_data() {
        return [
            { tag: "a region's whole name", lang: "en-GB", title: "English (United Kingdom) SDH", words: "English (United Kingdom) · SDH" },
            { tag: "a region's code beside its name", lang: "en-US", title: "United States (US)", words: "English (United States)" },
            { tag: "a region's code beside the language", lang: "en-US", title: "US English", words: "English (United States)" },
            { tag: "a region's code alone is not the language's", lang: "eng", title: "English (US)", words: "English · US" },
            { tag: "half a region's name stays", lang: "es-419", title: "Latin Commentary", words: "Spanish (Latin America) · Latin Commentary" },
            { tag: "the language inside a sentence stays", lang: "eng", title: "Commentary by English cast", words: "English · Commentary by English cast" },
            { tag: "a compound with the language stays", lang: "eng", title: "English-speaking Commentary", words: "English · English-speaking Commentary" },
            { tag: "a code that is a word stays", lang: "it", title: "Commentary on it", words: "Italian · Commentary on it" },
            { tag: "a code that is a word stays, three letters", lang: "dan", title: "Commentary with Dan", words: "Danish · Commentary with Dan" },
            { tag: "a code in capitals goes", lang: "ita", title: "IT Commentary", words: "Italian · Commentary" },
            { tag: "a code alone in brackets goes", lang: "en", title: "Commentary (eng)", words: "English · Commentary" },
            { tag: "the language's own name", lang: "fre", title: "Français (Canada)", words: "French · Canada" },
            { tag: "the language's own name in a sentence stays", lang: "spa", title: "Comentarios en español del director", words: "Spanish · Comentarios en español del director" },
            { tag: "the wider name of the language", lang: "nob", title: "Norwegian Forced", words: "Norwegian Bokmål · Forced" },
            { tag: "a bracket around a dropped word goes with it", lang: "eng", title: "Commentary (English) Director", words: "English · Commentary Director" },
            { tag: "a dash left alone goes", lang: "eng", title: "Commentary - English - Director", words: "English · Commentary - Director" },
            { tag: "und with a title that says more", lang: "UND", title: "Director", words: "Director" },
            // W3: a title that is only a code is read as a code, also beside "und" or no language.
            { tag: "und with the code as its title", lang: "und", title: "und", words: "Unknown" },
            { tag: "und with the code in capitals as its title", lang: "und", title: "UND", words: "Unknown" },
            { tag: "und with a language's code as its title", lang: "und", title: "eng", words: "English" },
            { tag: "no language with a code as its title", lang: "", title: "eng", words: "English" },
            { tag: "no language with a code in capitals as its title", lang: "", title: "ENG", words: "English" },
            { tag: "no language with a code and region as its title", lang: "", title: "EN-US", words: "English (United States)" },
            { tag: "a code joined to a region", lang: "eng", title: "EN-US", words: "English · US" },
            { tag: "the name joined to a region", lang: "en", title: "English-US", words: "English · US" },
            // W4: a negation or a joining mark keeps the title whole; what is left begins with a
            // capital; a full stop at the end is not part of the word; no word is said twice.
            { tag: "a negation", lang: "eng", title: "Not English", words: "English · Not English" },
            { tag: "a negation, no", lang: "eng", title: "No English", words: "English · No English" },
            { tag: "a negation, non", lang: "eng", title: "Non English", words: "English · Non English" },
            { tag: "an ampersand", lang: "eng", title: "English & Spanish", words: "English · English & Spanish" },
            { tag: "a plus", lang: "eng", title: "English + Commentary", words: "English · English + Commentary" },
            { tag: "a small first letter left", lang: "eng", title: "English subtitles", words: "English · Subtitles" },
            { tag: "a full stop at the end", lang: "eng", title: "English.", words: "English" },
            { tag: "a short form with a full stop", lang: "eng", title: "Eng.", words: "English" },
            { tag: "a full stop after the dropped word", lang: "eng", title: "Commentary - English.", words: "English · Commentary" },
            // A full stop after a closing bracket at the end is a gap too: no lone "." is left.
            { tag: "a full stop after a dropped bracket", lang: "eng", title: "Commentary (English).", words: "English · Commentary" },
            { tag: "a full stop after a dropped bracket, SDH", lang: "eng", title: "SDH (English).", words: "English · SDH" },
            { tag: "a full stop after a dropped square bracket", lang: "eng", title: "[English].", words: "English" },
            { tag: "a full stop after a dropped region", lang: "en-US", title: "English (US).", words: "English (United States)" },
            { tag: "a full stop after a bracket that is left", lang: "eng", title: "English (Forced).", words: "English · Forced" },
            { tag: "a full stop after a bracket that is left, SDH", lang: "eng", title: "English (SDH).", words: "English · SDH" },
            { tag: "several languages", lang: "mul", title: "Multi", words: "Several languages" }
        ]
    }
    function test_pw4_only_whole_runs_are_dropped(data) {
        var words = make()
        compare(words.trackWords({ label: "L", trackId: "1", lang: data.lang, title: data.title }), data.words)
    }

    // pw-4 and V1: the readers' pairs of rows, alone and in their whole list (with the list's own
    // "Automatic" and "Off" rows), where no two rows may read the same.
    function test_pw4_pairs_of_rows_data() {
        var pairs = [
            [["eng", "English"], ["en", ""], undefined, undefined, "English", "English", "English · Track 1", "English · Track 2"],
            [["eng", ""], ["en-US", ""], undefined, undefined, "English", "English (United States)", "English", "English (United States)"],
            [["eng", "English 5.1"], ["eng", ""], 0, 6, "English · 5.1", "English · 5.1", "English · 5.1 · Track 1", "English · 5.1 · Track 2"],
            [["eng", ""], ["eng", "5.1"], 6, 0, "English · 5.1", "English · 5.1", "English · 5.1 · Track 1", "English · 5.1 · Track 2"],
            [["eng", "English 2.0"], ["eng", "Stereo"], 0, 0, "English · Stereo", "English · Stereo", "English · Stereo · Track 1", "English · Stereo · Track 2"],
            [["eng", "English"], ["eng", "ENG"], undefined, undefined, "English", "English", "English · Track 1", "English · Track 2"],
            [["und", ""], ["", ""], undefined, undefined, "Unknown", "B", "Unknown", "B"],
            [["und", ""], ["und", ""], undefined, undefined, "Unknown", "Unknown", "Unknown · Track 1", "Unknown · Track 2"],
            [["", "Commentary"], ["und", "Commentary"], undefined, undefined, "Commentary", "Commentary", "Commentary · Track 1", "Commentary · Track 2"],
            [["chi", ""], ["zho", ""], undefined, undefined, "Chinese", "Chinese", "Chinese · Track 1", "Chinese · Track 2"],
            [["eng", "English (Forced)"], ["eng", "Forced"], undefined, undefined, "English · Forced", "English · Forced", "English · Forced · Track 1", "English · Forced · Track 2"],
            [["eng", "Commentary 1"], ["eng", "Commentary 2"], undefined, undefined, "English · Commentary 1", "English · Commentary 2", "English · Commentary 1", "English · Commentary 2"],
            [["eng", "Commentary"], ["eng", "commentary"], undefined, undefined, "English · Commentary", "English · commentary", "English · Commentary · Track 1", "English · commentary · Track 2"],
            [["eng", "English Commentary"], ["eng", "Commentary"], undefined, undefined, "English · Commentary", "English · Commentary", "English · Commentary · Track 1", "English · Commentary · Track 2"],
            [["pt", "Portuguese"], ["pt-BR", "Portuguese"], undefined, undefined, "Portuguese", "Portuguese (Brazil)", "Portuguese", "Portuguese (Brazil)"],
            [["eng", "Off"], ["eng", "Automatic"], undefined, undefined, "English · Off", "English · Automatic", "English · Off", "English · Automatic"],
            [["", "Off"], ["", "Automatic"], undefined, undefined, "Off", "Automatic", "Off · Track 1", "Automatic · Track 2"],
            [["eng", ""], ["eng", ""], 3, 7, "English", "English", "English · Track 1", "English · Track 2"]
        ]
        return pairs.map(function(pair) {
            return { tag: JSON.stringify([pair[0], pair[1]]), a: pair[0], b: pair[1], channelsA: pair[2], channelsB: pair[3],
                     wordsA: pair[4], wordsB: pair[5], listedA: pair[6], listedB: pair[7] }
        })
    }
    function test_pw4_pairs_of_rows(data) {
        var words = make()
        var a = { label: "A", trackId: "1", lang: data.a[0], title: data.a[1], channels: data.channelsA }
        var b = { label: "B", trackId: "2", lang: data.b[0], title: data.b[1], channels: data.channelsB }
        var list = [{ label: "Auto", trackId: "auto" }, { label: "Off", trackId: "no" }, a, b]
        compare(words.trackWords(a, a.channels), data.wordsA)
        compare(words.trackWords(b, b.channels), data.wordsB)
        compare(words.trackWords(a, a.channels, list), data.listedA)
        compare(words.trackWords(b, b.channels, list), data.listedB)
        verify(data.listedA.toLowerCase() !== data.listedB.toLowerCase())
    }

    // pw-5, pw-6 and K5: every failure of the readers' matrix, at the start and an hour in.
    // Columns: the structured error, the error text, the main line at 0:00 and at 1:00:00.
    function test_pw5_every_failure_of_the_matrix_data() {
        var starting = "Something went wrong while starting this."
        var playing = "Something went wrong while playing this."
        var busy = "The server is busy right now. Try again in a few minutes."
        var server = "Something went wrong on the server."
        var ended = "The server ended this playback."
        var shapes = [
            ["capacity full", { code: "transcode_capacity_exhausted", message: "transcode_capacity_exhausted: source_bitrate_exceeds_policy",
                details: { error_taxonomy: "capacity_exhausted", remediation: { user_message: "This server cannot play this item with the requested settings." } } },
             "transcode_capacity_exhausted: source_bitrate_exceeds_policy",
             "This server cannot play this item with the requested settings.", "This server cannot play this item with the requested settings."],
            ["capacity no advice", { code: "transcode_capacity_exhausted", message: "transcode_capacity_exhausted: source_bitrate_exceeds_policy" },
             "transcode_capacity_exhausted: source_bitrate_exceeds_policy", busy, busy],
            ["readiness", { code: "internal_error", message: "generate h264 playback readiness source failed: Unknown encoder 'libx264'" },
             "generate h264 playback readiness source failed: Unknown encoder 'libx264'", server, server],
            ["seek restart", { code: "internal_error", message: "restarting the transcode job at the requested position failed" },
             "restarting the transcode job at the requested position failed", server, server],
            ["invalid session", { code: "unauthorized", message: "invalid session" }, "invalid session", ended, ended],
            ["poll error", {}, "startup_failed: ffmpeg exited before playlist was ready: exit status: 1", starting, playing],
            ["code only json raw", { code: "transcode_capacity_exhausted", message: "{\"code\":\"transcode_capacity_exhausted\"}", rawText: "{\"code\":\"transcode_capacity_exhausted\"}" },
             "{\"code\":\"transcode_capacity_exhausted\"}", busy, busy],
            ["cpp fallback", { code: "transcode_capacity_exhausted" }, "Playback failed.", busy, busy],
            ["Qt 503", { status: 503, message: "Error transferring http://10.0.0.5:44301/api/v1/play - server replied: Service Unavailable" },
             "Error transferring http://10.0.0.5:44301/api/v1/play - server replied: Service Unavailable", server, server],
            ["Qt 404", { status: 404, message: "Error transferring http://10.0.0.5:44301/api/v1/play - server replied: Not Found" },
             "Error transferring http://10.0.0.5:44301/api/v1/play - server replied: Not Found", server, server],
            ["Qt 409 empty body", { status: 409, message: "Error transferring http://10.0.0.5/api/v1/play - server replied: Conflict" },
             "Error transferring http://10.0.0.5/api/v1/play - server replied: Conflict", server, server],
            ["connection refused", { message: "Connection refused" }, "Connection refused",
             "The server did not answer.", "The server did not answer."],
            ["poll timed out text", {}, "startup_failed: timed out waiting for the first segment", starting, playing],
            ["Readable timed out", { message: "Preparing this title timed out. Try again in a minute." }, "Preparing this title timed out. Try again in a minute.",
             "Preparing this title timed out. Try again in a minute.", "Preparing this title timed out. Try again in a minute."],
            ["Readable", { message: "This file is no longer in your library." }, "This file is no longer in your library.",
             "This file is no longer in your library.", "This file is no longer in your library."],
            ["Readable with permission", { message: "Remote playback is not permitted for this account." }, "Remote playback is not permitted for this account.",
             "Remote playback is not permitted for this account.", "Remote playback is not permitted for this account."],
            ["Readable digit", { details: { remediation: { user_message: "4K files can't be played away from home." } } }, "Playback failed.",
             "4K files can't be played away from home.", "4K files can't be played away from home."],
            ["user msg signed out", { details: { remediation: { user_message: "You are signed out. Sign in again to play this." } } }, "Playback failed.", ended, ended],
            ["user msg sign in", { code: "unauthorized", details: { remediation: { user_message: "Your sign-in has expired. Sign in again." } } }, "Playback failed.", ended, ended],
            ["Not Found plain", { status: 404, message: "Not Found" }, "Not Found", starting, playing],
            ["Request failed", { message: "Request failed." }, "Request failed.", starting, playing],
            ["upstream", { message: "The upstream provider is not answering." }, "The upstream provider is not answering.",
             "The upstream provider is not answering.", "The upstream provider is not answering."],
            // W7: a text that names an HTTP status is not a sentence for people.
            ["HTTP code sentence", { message: "Upstream returned HTTP 502" }, "Upstream returned HTTP 502", starting, playing],
            ["HTTP status with its version", { message: "The provider answered HTTP/1.1 503 here" },
             "The provider answered HTTP/1.1 503 here", starting, playing],
            ["status code sentence", { message: "The provider gave status 404 for this file" },
             "The provider gave status 404 for this file", starting, playing],
            ["Capitalised code", { message: "InvalidRange: start beyond duration" }, "InvalidRange: start beyond duration", starting, playing],
            ["Dotted code", { message: "Error code 0x80004005 during probe" }, "Error code 0x80004005 during probe", starting, playing],
            ["retry none", { endpoint: "/api/v1/play", message: "No playback request is available to retry." }, "No playback request is available to retry.",
             "No playback request is available to retry.", "No playback request is available to retry."],
            ["auth refresh", { code: "auth_refresh_failed", message: "Session refresh failed" }, "Session refresh failed",
             "The app couldn't confirm your sign-in. Try again.", "The app couldn't confirm your sign-in. Try again."],
            ["forbidden", { status: 403, code: "forbidden", message: "Forbidden" }, "Forbidden",
             "You are not allowed to do this.", "You are not allowed to do this."],
            // More of pw-5: a wait that ran out on the server's side is not "no answer".
            ["gateway time-out", { status: 504, message: "Error transferring http://10.0.0.5/api/v1/play - server replied: Gateway Time-out" },
             "Error transferring http://10.0.0.5/api/v1/play - server replied: Gateway Time-out", server, server],
            ["a code with timed out", { code: "startup_timeout", message: "startup timed out" }, "startup timed out", starting, playing],
            ["a status with timed out", { status: 500, message: "upstream timed out" }, "upstream timed out", starting, playing],
            // W5: state "error" with no structured error is the poll's answer: the server answered.
            ["a poll's time-out", {}, "Timed out waiting for the first segment", starting, playing],
            ["a poll's network words", {}, "Connection refused", starting, playing],
            ["a poll's host words", {}, "Host 10.0.0.5 not found", starting, playing],
            ["a poll's sentence that names a time-out", {}, "Preparing this title timed out. Try again in a minute.",
             "Preparing this title timed out. Try again in a minute.", "Preparing this title timed out. Try again in a minute."],
            ["a poll's time-out, small letters", {}, "transcode job timed out", starting, playing],
            ["a poll's time-out naming the tool", {}, "ffmpeg timed out waiting for the playlist", starting, playing],
            ["a play failure's time-out", { endpoint: "/api/v1/play", message: "Timed out waiting for the first segment" },
             "Timed out waiting for the first segment", "The server did not answer.", "The server did not answer."],
            ["Qt's own timeout", { endpoint: "/api/v1/play", message: "Operation canceled" }, "Operation canceled",
             "The server did not answer.", "The server did not answer."],
            // More of K5: the advice is checked as the server's message is.
            ["advice: session expired", { status: 401, details: { remediation: { user_message: "Your session has expired. Sign in again." } } }, "Playback failed.", ended, ended],
            ["advice in the plan: signed out", { details: { plan_summary: { mode: "video_transcode",
                feasibility_remediation: { user_message: "You are signed out." } } } }, "Playback failed.", ended, ended]
        ]
        var rows = []
        for (var i = 0; i < shapes.length; i++) {
            rows.push({ tag: shapes[i][0], error: shapes[i][1], said: shapes[i][2], atStart: shapes[i][3], anHourIn: shapes[i][4] })
        }
        return rows
    }
    function test_pw5_every_failure_of_the_matrix(data) {
        var words = make()
        playerController.sessionState = "error"
        playerController.give("lastStructuredError", data.error)
        playerController.sessionError = data.said
        playerController.position = 0
        compare(words.failureSentence(), data.atStart, "at 0:00")
        playerController.position = 3600
        compare(words.failureSentence(), data.anHourIn, "at 1:00:00")
        verify(words.failureSentence() !== "You are signed out.")
        verify(words.failureSentence().indexOf("signed out") < 0)
    }

    // W1: the plan of the playback that was running does not speak for a failure. The server's
    // poll answer carries plan_summary.feasibility_remediation even for a plan that plays (S13's
    // polls), so the failure's main line reads only the failure's own advice, or a plan's that
    // says it cannot play. Columns: the structured error, the error text, the main line at 0:00
    // and an hour in, under a polled plan of a film played as it is and of one the server converts.
    function test_w1_a_polled_plan_under_each_failure_data() {
        var starting = "Something went wrong while starting this."
        var playing = "Something went wrong while playing this."
        var own = "4K files can't be played away from home."
        var shapes = [
            ["a play failure with its own advice", { endpoint: "/api/v1/play", status: 503, code: "transcode_capacity_exhausted",
                message: "transcode_capacity_exhausted: source_bitrate_exceeds_policy",
                details: { error_taxonomy: "capacity_exhausted", remediation: { user_message: own } } },
             "transcode_capacity_exhausted: source_bitrate_exceeds_policy", own, own],
            ["a play failure with the advice in its own plan", { endpoint: "/api/v1/play", status: 503,
                details: { plan_summary: { mode: "video_transcode", feasibility: { action: "reject" },
                    feasibility_remediation: { user_message: own } } } }, "Playback failed.", own, own],
            ["a play failure without advice", readinessError, readinessError.message,
             "Something went wrong on the server.", "Something went wrong on the server."],
            ["a play failure with a code only", { endpoint: "/api/v1/play", status: 503, code: "transcode_capacity_exhausted",
                message: "transcode_capacity_exhausted: source_bitrate_exceeds_policy" },
             "transcode_capacity_exhausted: source_bitrate_exceeds_policy",
             "The server is busy right now. Try again in a few minutes.", "The server is busy right now. Try again in a few minutes."],
            ["a poll's error", {}, "startup_failed: ffmpeg exited before playlist was ready: exit status: 1", starting, playing],
            ["a poll's time-out", {}, "Timed out waiting for the first segment", starting, playing],
            ["a retry that got no answer", { endpoint: "/api/v1/play", message: "Connection refused" }, "Connection refused",
             "The server did not answer.", "The server did not answer."],
            ["a retry that the client could not send", { endpoint: "/api/v1/play", message: "No playback request is available to retry." },
             "No playback request is available to retry.",
             "No playback request is available to retry.", "No playback request is available to retry."]
        ]
        var remediation = {
            user_message: "This server cannot play this item with the requested settings.",
            admin_message: "Playback planning returned no feasible direct, remux, transcode, fallback, or downgrade path.",
            remediation_codes: [], suggested_actions: ["try_original_quality", "lower_quality", "check_server_playback_settings"]
        }
        var direct = JSON.parse(JSON.stringify(longTidePlan))
        direct.feasibility_remediation = remediation
        var converted = JSON.parse(JSON.stringify(convertedPollPlan))
        converted.feasibility_remediation = remediation
        var rows = []
        var plans = [["direct", direct], ["converted", converted]]
        for (var p = 0; p < plans.length; p++) {
            for (var i = 0; i < shapes.length; i++) {
                rows.push({ tag: shapes[i][0] + " (" + plans[p][0] + ")", plan: plans[p][1], error: shapes[i][1],
                            said: shapes[i][2], atStart: shapes[i][3], anHourIn: shapes[i][4] })
            }
        }
        return rows
    }
    function test_w1_a_polled_plan_under_each_failure(data) {
        var words = make()
        playerController.give("planSummary", data.plan)
        playerController.sessionState = "error"
        playerController.give("lastStructuredError", data.error)
        playerController.sessionError = data.said
        playerController.position = 0
        compare(words.failureSentence(), data.atStart, "at 0:00")
        playerController.position = 3600
        compare(words.failureSentence(), data.anHourIn, "at 1:00:00")
        // Today's notice still reads the carried helper as it was: the running plan's advice
        // when the failure has none of its own.
        if (data.error.details === undefined) {
            compare(words.preferredRemediation().user_message,
                    "This server cannot play this item with the requested settings.")
        }
    }

    // W1: a plan that says it cannot play still gives its advice to the main line.
    function test_w1_a_plan_that_cannot_play_gives_its_advice() {
        var words = make()
        var advice = "This server cannot play this item with the requested settings."
        var rejected = JSON.parse(JSON.stringify(convertedPollPlan))
        rejected.feasibility = { action: "reject", reason: "source_bitrate_exceeds_policy" }
        rejected.feasibility_remediation = { user_message: advice }
        playerController.give("planSummary", rejected)
        playerController.sessionState = "error"
        playerController.give("lastStructuredError", { endpoint: "/api/v1/play", message: "Playback failed." })
        playerController.sessionError = "Playback failed."
        compare(words.failureSentence(), advice)
        var unplayable = JSON.parse(JSON.stringify(longTidePlan))
        unplayable.playable = false
        unplayable.feasibility_remediation = { user_message: advice }
        playerController.give("planSummary", unplayable)
        compare(words.failureSentence(), advice)
        // The failure's own advice comes first.
        playerController.give("lastStructuredError", { endpoint: "/api/v1/play",
            details: { remediation: { user_message: "4K files can't be played away from home." } } })
        compare(words.failureSentence(), "4K files can't be played away from home.")
    }

    // pw-6: what is a sentence for a person, and what is a code.
    function test_pw6_a_sentence_and_a_code_data() {
        return [
            { tag: "a leading digit", text: "4K files can't be played away from home.", sentence: true },
            { tag: "a curly quotation mark", text: "“Rain Week” can't be played here.", sentence: true },
            { tag: "a straight quotation mark", text: "\"Rain Week\" can't be played here.", sentence: true },
            { tag: "an accented capital", text: "Échec de la lecture du fichier.", sentence: true },
            { tag: "a rule's word inside another word", text: "The upstream provider is not answering.", sentence: true },
            { tag: "a plain sentence", text: "This file is no longer in your library.", sentence: true },
            { tag: "a CamelCase token", text: "InvalidRange: start beyond duration", sentence: false },
            { tag: "a CamelCase token inside", text: "The file failed with NoSuchKey here", sentence: false },
            { tag: "a hex code", text: "Error code 0x80004005 during probe", sentence: false },
            { tag: "a long hex token", text: "File ac14c10a9 is missing here", sentence: false },
            { tag: "two capitalised words", text: "Not Found", sentence: false },
            { tag: "two capitalised words with a stop", text: "Service Unavailable.", sentence: false },
            { tag: "a rule's word", text: "The stream ended early.", sentence: false },
            { tag: "a rule's word in the plural", text: "Sessions are full right now.", sentence: false },
            { tag: "a rule's word as a verb", text: "The file could not be transcoded.", sentence: false },
            { tag: "a lower-case start", text: "invalid range requested", sentence: false },
            { tag: "one word", text: "Forbidden", sentence: false },
            // W7: a text naming an HTTP status.
            { tag: "an HTTP status", text: "Upstream returned HTTP 502", sentence: false },
            { tag: "an HTTP status with a stop", text: "The provider returned HTTP 404.", sentence: false },
            { tag: "an HTTP status with its version", text: "The provider answered HTTP/1.1 503 here", sentence: false },
            { tag: "a status's number", text: "The provider gave status 404 for this file", sentence: false },
            { tag: "a status in words only", text: "The provider gave no status for this file.", sentence: true }
        ]
    }
    function test_pw6_a_sentence_and_a_code(data) {
        var words = make()
        compare(words.readableSentence(data.text), data.sentence)
    }
}
