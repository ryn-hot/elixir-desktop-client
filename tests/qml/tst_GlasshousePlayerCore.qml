import QtQuick
import QtTest
import "../../src/qml/glasshouse/player" as Player
import "support" as Support

// The player's logic in the Glasshouse look (glasshouse/player/PlayerCore.qml), against
// stand-ins written from the real C++: the controller (PlayerDouble), the client
// (PlaybackClient), the surface (MpvDouble) and the session manager's player settings
// (PlaybackSession). What matters:
//   - each carried function decides as views/PlayerView.qml did at client commit 9f9c81c;
//   - each of the five things it does unlike the classic player (the start place, the end of a
//     film, the picture following the clock, the subtitle choice kept, a playback the server
//     ended left alone) holds, with a test that fails on the classic player's behaviour;
//   - the core does not fall for any of the connection's ways;
//   - each busy state begins, ends and gives up as the core's header says, and Back works
//     during it.
// Every timer of the core is held (its interval an hour) and moved by hand: a test emits its
// `triggered`. mpv's clock is moved by hand too.
TestCase {
    id: testCase
    name: "GlasshousePlayerCore"
    when: windowShown

    // The context names the core reads, as the app gives them.
    Support.PlaybackSession { id: sessionManager }
    Support.PlaybackClient { id: apiClient; controller: playerController; session: sessionManager }
    Support.PlayerDouble { id: playerController; client: apiClient }

    // The words of the rows, as PlayerText would give them. It keeps the list each row came with.
    QtObject {
        id: fakeText
        property var given: []
        function trackWords(row, channels, rows) {
            given = given.concat([{ label: row.label, rows: rows === undefined ? null : JSON.parse(JSON.stringify(rows)) }])
            return "W:" + row.label + (channels ? ":" + channels : "")
        }
    }
    // The real words, so that a row's words are made with its whole list.
    Component { id: textComponent; Player.PlayerText {} }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // As PlayerSurface.qml gives the real surface its delivery.
    Component { id: mpvComponent; Support.MpvDouble { delivery: playerController.delivery } }
    Component { id: coreComponent; Player.PlayerCore {} }

    readonly property int hour: 3600000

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
                               up_next: { available: true, media_item_id: "show1", episode_id: "e5", title: "Rain Week",
                                          season_number: 2, episode_number: 5, start_after_seconds: 22,
                                          reasons: ["next_unwatched"] },
                               playback_preferences: {} }, extra || {})
    }
    // An episode the server converts, with an intro to skip and a next episode offered from 3 s.
    function convertedEpisode(extra) {
        return episode(Object.assign({ mode: "video_transcode", delivery: "hls_fmp4",
                                       stream_url: "/sessions/s1/master.m3u8?session=tok1", server_seek_required: true,
                                       segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                                       up_next: { available: true, media_item_id: "show1", episode_id: "e5", title: "Rain Week",
                                                  season_number: 2, episode_number: 5, start_after_seconds: 3 } },
                                     extra || {}))
    }
    function nextEpisode(extra) {
        return episode(Object.assign({ session_id: "s2", stream_url: "/stream/direct/f10?sid=s2&session=tok2",
                                       up_next: {} }, extra || {}))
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
        playerController.reset()
        playerController.events = []
        playerController.endSessionCalls = 0
        playerController.nowMs = -1
        apiClient.clearCalls()
        apiClient.lastPlaybackBody = ({})
        apiClient.actsAsFrame = true
        apiClient.refuseSeeksAtOnce = ""
        apiClient.authToken = "test-token-0123456789abcdef"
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
    // Lets the turns pass in which the frame and the core act (Qt.callLater).
    function settle() {
        wait(0)
        wait(0)
        wait(0)
    }
    function make(props) {
        var mpv = createTemporaryObject(mpvComponent, host)
        verify(mpv !== null)
        var held = { mpv: mpv, readMs: hour, watchMs: hour, askMs: hour, countdownMs: hour, rereadMs: hour, verifyMs: hour,
                     reloadMs: hour, limitMs: hour, resumeWaitMs: hour, seekNoticeMs: hour,
                     shownTargetMs: hour, firstTracksMs: hour, firstTracksHlsMs: hour }
        var core = createTemporaryObject(coreComponent, host, Object.assign(held, props || {}))
        verify(core !== null)
        return core
    }
    // A first start: the play answer, then the frame's beginPlayback a turn later, then the page.
    function begin(info) {
        apiClient.startPlayback("m1", "")
        apiClient.answerPlay(info)
        settle()
        compare(playerController.sessionId, info.session_id)
    }
    // The page is made, loads, and makes its first read, which is thrown away.
    function opened(info, props) {
        begin(info)
        var core = make(props)
        settle()
        firstRead(core)
        return core
    }
    function tick(core) { core.positionTimer.triggered() }
    // The first read after any load: thrown away by the core, as mpv may still answer for the
    // file it is about to leave.
    function firstRead(core) { tick(core) }
    function playTo(core, seconds) {
        core.mpv.play(seconds)
        tick(core)
    }
    // The picture moves from `from`: two reads, half a second apart.
    function playing(core, from) {
        playTo(core, from)
        playTo(core, from + 0.5)
    }
    // A pause that does not come through the page (which offers none while busy): mpv's own,
    // copied into the logic at the next read.
    function pauseFromOutside(core, on) {
        core.mpv.set("pause", on)
        tick(core)
    }
    function names(calls) { return calls.map(function(call) { return call.name }) }
    function reports(eventType) {
        return apiClient.named("reportPlaybackProgress").filter(function(call) {
            return eventType === undefined || call.args[4] === eventType
        })
    }
    function fakeStack() {
        return { pops: 0, pop: function() { this.pops += 1 } }
    }

    // =====================================================================================
    // The stand-ins are as unkind as the C++.
    // =====================================================================================

    function test_double_hands_out_what_the_cpp_hands_out() {
        begin(episode({ segments: [{ id: "i1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                        plan_summary: { reasons: ["a", "b"] } }))
        var segments = playerController.mediaSegments
        verify(!Array.isArray(segments), "a list from the C++ fails Array.isArray")
        compare(segments.length, 1)
        verify(segments[0] !== segments[0], "each read of an item is a fresh object")
        segments[0].end_seconds = 99
        compare(segments[0].end_seconds, 8, "a write into it is lost")
        verify(!Array.isArray(playerController.planSummary.reasons))
        var kept = playerController.planSummary
        playerController.applySessionPoll({ id: "s1", state: "active", error: null, plan_summary: { reasons: ["c"] } })
        compare(kept.reasons.length, 1, "a kept map is a window onto the newest value")
        compare(kept.reasons[0], "c")
        var mpv = createTemporaryObject(mpvComponent, host)
        mpv.set("track-list", filmTracks)
        verify(!Array.isArray(mpv.getProperty("track-list")))
        // A property mpv does not hold comes back as MpvQt's error value: an object, not undefined.
        var missing = mpv.getProperty("never-set")
        verify(missing !== undefined && missing !== null, "not undefined, as MpvQt answers an error")
        compare(typeof missing, "object")
        verify(missing !== true)
        verify(isNaN(Number(missing)), "not a number")
        compare(missing.length, undefined)
        mpv.set("asked", undefined)
        compare(mpv.getProperty("asked"), undefined, "undefined only where a test asks")
        mpv.set("time-pos", 4)
        mpv.commandAsync(["stop"])
        verify(typeof mpv.getProperty("time-pos") === "object", "a file stopped: no time, an error")
    }

    function test_double_begins_a_playback_in_the_cpp_order() {
        playerController.beginPlayback(directFilm({ logical_start_seconds: 100 }))
        playerController.reset()
        var seen = null
        var spy = function() {
            seen = { sessionId: playerController.sessionId, seekOffset: playerController.seekOffset,
                     serverSeekRequired: playerController.serverSeekRequired, delivery: playerController.delivery }
        }
        playerController.streamUrlChanged.connect(spy)
        playerController.beginPlayback(convertedFilm({ logical_start_seconds: 3540 }))
        playerController.streamUrlChanged.disconnect(spy)
        verify(seen !== null)
        compare(seen.sessionId, "", "streamUrl is set before sessionId")
        compare(seen.seekOffset, 0, "and before seekOffset")
        compare(seen.serverSeekRequired, false, "and before serverSeekRequired")
        compare(seen.delivery, "", "and before delivery")
        compare(playerController.seekOffset, 3540)
        compare(playerController.position, 3540)
    }

    function test_double_tells_only_of_a_change() {
        begin(directFilm())
        var told = 0
        var spy = function() { told += 1 }
        playerController.sessionStateChanged.connect(spy)
        apiClient.pollSession("s1")
        apiClient.answerPoll({ state: "active" })
        playerController.setPaused(false)
        playerController.sessionStateChanged.disconnect(spy)
        compare(told, 0)
        compare(apiClient.sent("reportPlaybackProgress"), 0, "an unchanged pause reports nothing")
    }

    // =====================================================================================
    // What is carried over decides as today.
    // =====================================================================================

    function test_a_films_tracks_become_the_rows() {
        var core = opened(directFilm(), { playerText: fakeText })
        var tracks = filmTracks.concat([{ id: 3, type: "sub", metadata: { language: "fre", title: "Forced" } }])
        core.mpv.set("track-list", tracks)
        core.refreshTracks()
        compare(core.audioTracks.count, 3)
        compare(core.audioTracks.get(0).label, "Auto")
        compare(core.audioTracks.get(0).trackId, "auto")
        compare(core.audioTracks.get(0).words, "W:Auto")
        compare(core.audioTracks.get(1).label, "ENG")
        compare(core.audioTracks.get(1).trackId, "1")
        compare(core.audioTracks.get(1).lang, "eng")
        compare(core.audioTracks.get(1).channels, 6)
        compare(core.audioTracks.get(1).words, "W:ENG:6")
        compare(core.audioTracks.get(2).label, "ENG • Commentary")
        compare(core.audioTracks.get(2).title, "Commentary")
        compare(core.subtitleTracks.count, 4)
        compare(core.subtitleTracks.get(0).label, "Off")
        compare(core.subtitleTracks.get(0).trackId, "no")
        compare(core.subtitleTracks.get(1).label, "ENG")
        compare(core.subtitleTracks.get(2).label, "SPA")
        compare(core.subtitleTracks.get(3).label, "FRE • Forced", "the language and title from the metadata")
        compare(core.subtitleTracks.get(3).lang, "fre")
        compare(core.audioIndex, 1, "the track mpv chose")
        compare(core.subtitleIndex, 1, "with no choice ever made, English")
        compare(core.mpv.lastSet("sid"), 1)
        compare(core.mpv.lastSet("sub-visibility"), true)
        verify(core.hasTrackChoice)
    }

    function test_without_a_choice_there_is_no_menu() {
        var core = opened(directFilm())
        core.mpv.set("track-list", [{ id: 1, type: "video", selected: true }, { id: 1, type: "audio", lang: "und", selected: true }])
        core.refreshTracks()
        compare(core.audioTracks.count, 2)
        compare(core.subtitleTracks.count, 1)
        verify(!core.hasTrackChoice, "one audio track and no subtitle track is no choice")
        core.mpv.set("track-list", filmTracks.slice(0, 2).concat([{ id: 1, type: "sub", lang: "eng" }]))
        core.refreshTracks()
        verify(core.hasTrackChoice, "one subtitle track is a choice")
        compare(core.audioIndex, 1)
        compare(core.subtitleIndex, 1)
    }

    function test_timeline_lifts_plain_native_captions_and_restores_their_margin() {
        var core = make()
        var surface = core.mpv
        surface.set("sub-margin-y", 41)
        surface.set("sid", 1)
        surface.set("track-list", [
            { id: 1, type: "sub", codec: "mov_text" },
            { id: 2, type: "sub", codec: "ass" },
            { id: 3, type: "sub", codec: "hdmv_pgs_subtitle" }
        ])
        core.subtitleControlsMargin = 136
        compare(surface.sets("sub-margin-y"), [])

        core.timelinePreviewsAvailable = true
        compare(surface.getProperty("sub-margin-y"), 136)
        core.subtitleControlsMargin = 270
        compare(surface.getProperty("sub-margin-y"), 270)

        core.applySubtitleSid(2, "test")
        compare(surface.getProperty("sub-margin-y"), 41)
        core.applySubtitleSid(3, "test")
        compare(surface.getProperty("sub-margin-y"), 41)
        core.applySubtitleSid(1, "test")
        compare(surface.getProperty("sub-margin-y"), 270)
        core.subtitleControlsMargin = 0
        compare(surface.getProperty("sub-margin-y"), 41)
    }

    function test_the_subtitle_preference_picks_as_today() {
        var core = opened(directFilm())
        var cases = [
            { mode: "off", lang: "", title: "", tracks: filmTracks, index: 0, sid: "no" },
            { mode: "track", lang: "spa", title: "", tracks: filmTracks, index: 2, sid: 2 },
            { mode: "track", lang: "", title: "Signs", tracks: filmTracks.concat([{ id: 3, type: "sub", lang: "eng", title: "Signs" }]), index: 3, sid: 3 },
            { mode: "track", lang: "fre", title: "", tracks: filmTracks, index: 1, sid: 1 },       // no match: the default rule
            { mode: "default", lang: "", title: "", tracks: [{ id: 1, type: "sub", lang: "eng" }, { id: 2, type: "sub", lang: "spa", "default": true }], index: 2, sid: 2 },
            { mode: "default", lang: "", title: "", tracks: [{ id: 4, type: "sub", lang: "ger" }, { id: 5, type: "sub", lang: "spa" }], index: 1, sid: 4 },
            { mode: "", lang: "", title: "", tracks: filmTracks, index: 1, sid: 1 }
        ]
        for (var i = 0; i < cases.length; ++i) {
            var c = cases[i]
            sessionManager.subtitleMode = c.mode
            sessionManager.subtitleLang = c.lang
            sessionManager.subtitleTitle = c.title
            core.mpv.set("sid", undefined)
            core.mpv.set("track-list", c.tracks)
            core.refreshTracks()
            compare(core.subtitleIndex, c.index, "case " + i)
            compare(core.mpv.lastSet("sid"), c.sid, "case " + i)
            compare(core.mpv.lastSet("sub-visibility"), c.sid !== "no", "case " + i)
        }
    }

    function test_a_stream_the_server_restarts_ignores_a_shrinking_track_list() {
        var core = opened(convertedFilm())
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        compare(core.subtitleTracks.count, 3)
        core.mpv.set("track-list", filmTracks.slice(0, 4))
        core.refreshTracks()
        compare(core.subtitleTracks.count, 3, "fewer subtitle tracks: kept")
        core.mpv.set("track-list", filmTracks.slice(0, 3))
        core.refreshTracks()
        compare(core.subtitleTracks.count, 3, "no subtitle track: kept")
        core.mpv.set("track-list", [filmTracks[0], filmTracks[1], filmTracks[3], filmTracks[4]])
        core.refreshTracks()
        compare(core.audioTracks.count, 3, "fewer audio tracks: kept")
        compare(core.audioTracks.get(2).label, "ENG • Commentary")
    }

    function test_a_film_the_player_seeks_takes_the_shorter_list() {
        var core = opened(directFilm())
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        core.mpv.set("track-list", filmTracks.slice(0, 4))
        core.refreshTracks()
        compare(core.subtitleTracks.count, 2)
    }

    function test_the_audio_choice_is_kept_across_rereads() {
        var core = opened(directFilm())
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        core.chooseAudio(2)
        compare(core.audioIndex, 2)
        compare(core.preferredAudioLabel, "ENG • Commentary")
        compare(core.mpv.lastSet("aid"), 2)
        core.mpv.clearLog()
        core.trackRereadTimer.triggered()
        compare(core.audioIndex, 2, "the six-second reread chooses it again")
        compare(core.mpv.sets("aid"), [2])
        core.chooseAudio(0)
        compare(core.preferredAudioLabel, "")
        compare(core.mpv.lastSet("aid"), "auto")
    }

    function test_choosing_off_writes_the_choice_and_restarts_nothing() {
        var core = opened(convertedFilm())
        playing(core, 10)
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        core.chooseSubtitle(0)
        compare(sessionManager.subtitleMode, "off")
        compare(sessionManager.subtitleLang, "")
        compare(sessionManager.subtitleTitle, "")
        compare(core.mpv.lastSet("sid"), "no")
        compare(core.mpv.lastSet("sub-visibility"), false)
        verify(core.userSelectedSubtitle)
        verify(!core.subtitleReloadPending)
    }

    function test_choosing_a_track_restarts_a_converted_stream_from_its_place() {
        var core = opened(convertedFilm())
        playing(core, 10)
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        core.chooseSubtitle(1)
        compare(sessionManager.subtitleMode, "track")
        compare(sessionManager.subtitleLang, "eng")
        compare(sessionManager.subtitleTitle, "ENG", "the title falls back to the label")
        verify(core.subtitleReloadPending)
        compare(apiClient.sent("retryLastPlaybackFrom"), 0, "the restart waits for its timer")
        core.subtitleReloadTimer.triggered()
        compare(apiClient.sent("retryLastPlaybackFrom"), 1)
        compare(apiClient.last("retryLastPlaybackFrom").args[0], 10.5)
        compare(apiClient.last("endSession").args[3], "stopped")
        compare(playerController.eventsNamed("subtitle_replan_requested").length, 1)
        compare(core.busy, "subtitles")
    }

    function test_choosing_a_track_on_a_film_the_player_seeks_restarts_nothing() {
        var core = opened(directFilm())
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        core.chooseSubtitle(2)
        verify(!core.subtitleReloadPending)
        compare(core.mpv.lastSet("sid"), 2)
    }

    function test_a_picture_with_no_video_chosen_is_repaired_once() {
        var core = opened(directFilm())
        core.mpv.set("track-list", [{ id: 3, type: "video" }, { id: 1, type: "audio", lang: "eng" }])
        core.refreshTracks()
        core.refreshTracks()
        compare(core.mpv.commands("set").filter(function(c) { return c[1] === "vid" }).length, 1)
        compare(core.mpv.commands("set")[0], ["set", "vid", "3"])
    }

    function test_the_subtitle_switch_is_checked() {
        var core = opened(directFilm())
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        compare(core.pendingSubtitleSid, 1, "the switch waits to be checked")
        core.subtitleVerifyTimer.triggered()
        compare(core.pendingSubtitleSid, -1, "mpv took it")
        compare(core.subtitleSwitchAttempts, 0)
        core.mpv.set("sid", 5)
        core.applySubtitleSid(2, "test")
        compare(core.pendingSubtitleSid, 2)
        core.mpv.set("sid", 5)
        core.subtitleVerifyTimer.triggered()
        compare(core.subtitleSwitchAttempts, 1)
        compare(core.pendingSubtitleSid, -1)
    }

    function test_the_page_loads_the_stream_it_is_made_for() {
        sessionManager.playbackVolume = 40
        sessionManager.playbackMuted = true
        var core = opened(directFilm())
        var mpv = core.mpv
        compare(mpv.headers(), [apiClient.authToken, apiClient.authToken], "when made, and at the load, as today")
        compare(mpv.lastSet("vid"), "auto")
        compare(mpv.commands("loadfile"), [["loadfile", "http://192.168.1.20:44301/stream/direct/f1?sid=s1&session=tok1", "replace"]])
        verify(mpv.lastIndexOf("header") < mpv.lastIndexOf("command", "loadfile"))
        verify(mpv.lastIndexOf("command", "loadfile") < mpv.lastIndexOf("set", "pause"))
        compare(mpv.lastSet("pause"), false)
        compare(mpv.lastSet("volume"), 40)
        compare(mpv.lastSet("mute"), true)
        compare(mpv.sets("start"), [], "a film from its beginning needs no start")
        verify(core.trackRefreshTimer.running)
    }

    function test_only_exact_mpegts_webvtt_uses_file_local_frame_rate_probing() {
        const exactText = { subtitle_action: "convert_text_to_webvtt" }
        const options = ["replace", "-1", "demuxer-lavf-o-add=fpsprobesize=0"]
        const core = opened(convertedFilm({ delivery: "hls_mpegts", selected_id: "embedded:2",
                                           playback_plan: exactText }))
        compare(core.mpv.commands("loadfile")[0].slice(2), options)

        playing(core, 100)
        core.seekTo(150)
        apiClient.answerSeek()
        settle()
        const afterSeek = core.mpv.commands("loadfile")
        compare(afterSeek.length, 2)
        compare(afterSeek[1].slice(2), options)

        for (const next of [
            { delivery: "hls_adaptive_mpegts", selected_id: "embedded:2", playback_plan: exactText, expected: options },
            { delivery: "hls_mpegts", playback_plan: exactText, expected: ["replace"] },
            { delivery: "hls_mpegts", selected_id: "embedded:2", playback_plan: { subtitle_action: "burn_in" }, expected: ["replace"] },
            { delivery: "hls_fmp4", selected_id: "embedded:2", playback_plan: exactText, expected: ["replace"] }
        ]) {
            const id = "s" + (core.mpv.commands("loadfile").length + 1)
            begin(convertedFilm(Object.assign({ session_id: id,
                stream_url: "/sessions/" + id + "/master.m3u8" }, next)))
            compare(core.mpv.commands("loadfile").pop().slice(2), next.expected)
        }
    }

    function test_a_new_address_stops_and_loads_again() {
        var core = opened(episode())
        playing(core, 22.5)
        compare(playerController.upNextPromptVisible, true)
        core.mpv.clearLog()
        core.playNextNow()
        compare(core.mpv.commands("stop").length, 1, "the logic's reset stops the picture")
        apiClient.answerPlay(nextEpisode())
        settle()
        compare(core.mpv.commands("stop").length, 2)
        compare(core.mpv.commands("loadfile").length, 1)
        compare(core.mpv.commands("loadfile")[0][1], "http://192.168.1.20:44301/stream/direct/f10?sid=s2&session=tok2")
        verify(core.mpv.lastIndexOf("command", "stop") < core.mpv.lastIndexOf("command", "loadfile"))
    }

    function test_a_renewed_sign_in_reaches_the_surface() {
        var core = opened(directFilm())
        apiClient.authToken = "renewed-token-0123456789"
        compare(core.mpv.headers()[core.mpv.headers().length - 1], "renewed-token-0123456789")
    }

    function test_the_place_is_read_as_today() {
        var core = opened(directFilm())
        core.mpv.set("playback-time", 12)
        tick(core)
        compare(playerController.position, 12, "playback-time when time-pos is missing")
        core.mpv.set("playback-time", undefined)
        core.mpv.set("percent-pos", 50)
        tick(core)
        compare(playerController.position, 3540, "percent-pos times the length")
        compare(core.readPlaybackPosition(), 3540)
        core.mpv.set("percent-pos", undefined)
        compare(core.readPlaybackPosition(), null)
    }

    function test_the_four_second_timer_polls_while_playing_and_beats_while_paused() {
        var core = opened(directFilm())
        playing(core, 10)
        verify(core.sessionTimer.running)
        verify(core.positionTimer.running)
        core.sessionTimer.triggered()
        compare(apiClient.last("pollSession").args, ["s1"])
        core.togglePause()
        compare(core.mpv.lastSet("pause"), true)
        compare(playerController.paused, true)
        compare(reports("pause").length, 1)
        core.sessionTimer.triggered()
        compare(apiClient.last("heartbeatSession").args, ["s1"])
        compare(apiClient.sent("pollSession"), 1)
        apiClient.answerPoll({ state: "active", mode: "direct_play" })
        compare(playerController.sessionState, "active")
    }

    function test_a_pause_mpv_makes_is_copied() {
        var core = opened(directFilm())
        playing(core, 10)
        core.mpv.set("pause", true)
        tick(core)
        compare(playerController.paused, true)
    }

    function test_the_server_seek_pauses_first() {
        var core = opened(convertedFilm())
        playing(core, 100)
        apiClient.clearCalls()
        core.mpv.clearLog()
        core.seekTo(3540)
        compare(core.mpv.sets("pause"), [true])
        compare(core.mpv.sets("time-pos"), [], "the server moves the picture, not mpv")
        compare(names(apiClient.calls), ["reportPlaybackProgress", "seekPlayback", "reportPlaybackProgress"])
        compare(apiClient.calls[0].args[4], "pause")
        compare(apiClient.calls[1].args, ["s1", 3540])
        compare(apiClient.calls[2].args[4], "seek")
        compare(playerController.position, 3540, "the clock is at the target at once, as today")
    }

    function test_bitmap_seek_prepares_without_pausing_and_ignores_a_superseded_target() {
        var core = opened(convertedFilm({ bitmap_seek_preparation: true }))
        playing(core, 100)
        apiClient.clearCalls()
        core.mpv.clearLog()
        const priorPosition = playerController.position

        core.seekTo(3540)
        compare(apiClient.last("preparePlaybackBitmapSeek").args, ["s1", 3540])
        compare(apiClient.sent("seekPlayback"), 0)
        compare(playerController.position, priorPosition)
        compare(core.mpv.sets("pause"), [])

        apiClient.playbackExtrasReceived("s1", "bitmap-seek-preparation",
                                         { position_seconds: 3540, status: "preparing_bitmap" })
        verify(core.bitmapSeekWaiting)
        core.seekTo(3550)
        compare(apiClient.last("preparePlaybackBitmapSeek").args, ["s1", 3550])
        apiClient.playbackExtrasReceived("s1", "bitmap-seek-preparation",
                                         { position_seconds: 3540, ready: true })
        compare(apiClient.sent("seekPlayback"), 0)

        apiClient.playbackExtrasReceived("s1", "bitmap-seek-preparation",
                                         { position_seconds: 3550, ready: true })
        verify(!core.bitmapSeekWaiting)
        compare(core.mpv.sets("pause"), [true])
        compare(apiClient.last("seekPlayback").args, ["s1", 3550, true])
        compare(playerController.position, 3550)

        apiClient.failSeek("Preparing bitmap subtitles.")
        apiClient.bitmapSeekPreparationRequired("s1", 3550)
        compare(apiClient.last("preparePlaybackBitmapSeek").args, ["s1", 3550])
        compare(core.mpv.sets("pause"), [true, false])
        compare(playerController.position, priorPosition)
    }

    function test_cancel_bitmap_preparation_ignores_a_late_ready_answer() {
        var core = opened(convertedFilm({ bitmap_seek_preparation: true }))
        playing(core, 100)
        apiClient.clearCalls()
        core.mpv.clearLog()
        const priorPosition = playerController.position
        core.seekTo(3540)
        apiClient.playbackExtrasReceived("s1", "bitmap-seek-preparation",
                                         { position_seconds: 3540, status: "preparing_bitmap" })
        verify(core.bitmapSeekWaiting)
        core.cancelBitmapSeek()
        apiClient.playbackExtrasReceived("s1", "bitmap-seek-preparation",
                                         { position_seconds: 3540, ready: true })
        verify(!core.bitmapSeekPreparing)
        compare(apiClient.sent("seekPlayback"), 0)
        compare(core.mpv.sets("pause"), [])
        compare(playerController.position, priorPosition)
    }

    function test_a_seek_the_player_makes_itself() {
        var core = opened(directFilm())
        playing(core, 100)
        apiClient.clearCalls()
        core.mpv.clearLog()
        core.seekTo(3540)
        compare(core.mpv.sets("time-pos"), [3540])
        compare(core.mpv.sets("pause"), [])
        compare(names(apiClient.calls), ["reportPlaybackProgress"])
        compare(apiClient.calls[0].args[4], "seek")
        compare(core.busy, "", "nothing to wait for")
    }

    function test_active_going_false_stops_the_picture() {
        var core = opened(directFilm())
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        core.mpv.clearLog()
        playerController.endSession()          // as the frame does when the sign-in ran out
        compare(core.mpv.commands("stop").length, 1)
        compare(core.audioTracks.count, 0)
        compare(core.audioIndex, -1)
        compare(core.subtitleIndex, -1)
    }

    function test_the_countdown_ticks_while_playing() {
        var core = opened(episode({ playback_preferences: { autoplay_countdown_seconds: 5 } }))
        playing(core, 22)
        compare(playerController.upNextCountdownRemaining, 5)
        verify(core.countdownTimer.running)
        core.countdownTimer.triggered()
        compare(playerController.upNextCountdownRemaining, 4)
        core.togglePause()
        verify(!core.countdownTimer.running, "the countdown waits while paused")
    }

    function test_a_choice_never_made_becomes_english() {
        var core = opened(episode())
        playing(core, 22.5)
        core.playNextNow()
        compare(sessionManager.subtitleMode, "track")
        compare(sessionManager.subtitleLang, "eng")
        compare(sessionManager.subtitleTitle, "")
    }

    // =====================================================================================
    // The start: a film sent as it is resumes at the saved place.
    // =====================================================================================

    function test_mpv_is_told_where_a_resumed_film_starts() {
        var core = opened(directFilm({ logical_start_seconds: 4318 }))
        compare(core.mpv.sets("start"), ["4318"])
        verify(core.mpv.lastIndexOf("set", "start") < core.mpv.lastIndexOf("command", "loadfile"),
               "before the file is loaded")
    }

    function test_nothing_is_fed_while_the_resumed_film_opens() {
        var core = opened(directFilm({ logical_start_seconds: 4318 }))
        tick(core)
        compare(playerController.position, 4318, "no time yet")
        core.mpv.set("time-pos", null)
        tick(core)
        compare(playerController.position, 4318, "a null time is no time")
        core.mpv.play(0)
        tick(core)
        compare(playerController.position, 4318, "a time of 0 before the start is not the film's place")
        compare(core.busy, "starting")
        core.mpv.play(4318)
        tick(core)
        compare(playerController.position, 4318, "mpv's own time less the start")
        core.mpv.play(4318.5)
        tick(core)
        compare(playerController.position, 4318.5)
        compare(core.busy, "", "the picture moves at its place")
        var sent = reports()
        for (var i = 0; i < sent.length; ++i) {
            verify(sent[i].args[1] >= 4317, "never reported as back at the beginning: " + sent[i].args[1])
        }
    }

    function test_mpv_is_told_again_when_it_did_not_start_there() {
        var core = opened(directFilm({ logical_start_seconds: 4318 }))
        playing(core, 0)
        playTo(core, 4.5)
        compare(playerController.position, 4318)
        compare(core.busy, "starting", "a picture at the wrong place has not started")
        core.resumeTimer.triggered()
        compare(core.mpv.sets("time-pos"), [4318])
        playing(core, 4318)
        compare(playerController.position, 4318.5)
        compare(core.busy, "")
        core.resumeTimer.triggered()
        compare(playerController.seekOffset, 4318, "once there, the start is not given up")
    }

    function test_the_picture_is_believed_when_mpv_never_gets_there() {
        var core = opened(directFilm({ logical_start_seconds: 4318 }))
        playing(core, 0)
        core.resumeTimer.triggered()
        playing(core, 5)
        apiClient.clearCalls()
        core.resumeTimer.triggered()
        compare(playerController.seekOffset, 0)
        compare(playerController.position, 5.5, "the picture's own place")
        compare(reports("seek").length, 1)
        compare(reports("seek")[0].args[1], 5.5)
        playTo(core, 6)
        compare(playerController.position, 6)
        compare(core.busy, "")
    }

    function test_a_film_that_never_opens_is_not_reported_at_zero() {
        var core = opened(directFilm({ logical_start_seconds: 4318 }))
        core.resumeTimer.triggered()
        core.resumeTimer.triggered()
        core.mpv.set("time-pos", null)
        core.resumeTimer.triggered()
        compare(playerController.seekOffset, 4318)
        compare(reports("seek").length, 0)
    }

    function test_try_again_from_on_a_resumed_film_starts_there() {
        var core = opened(directFilm({ logical_start_seconds: 4318 }))
        playing(core, 4318)
        playTo(core, 4400)
        core.tryAgainFrom()
        compare(core.busy, "again")
        compare(apiClient.last("retryLastPlaybackFrom").args, [4400])
        apiClient.answerPlay(directFilm({ session_id: "s2", logical_start_seconds: 4400,
                                          stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        compare(core.mpv.lastSet("start"), "4400")
        playTo(core, 0)
        compare(playerController.position, 4400)
        playing(core, 4400)
        compare(playerController.position, 4400.5)
        compare(core.busy, "")
    }

    function test_a_lower_quality_on_a_resumed_film_starts_there() {
        begin(directFilm())
        playerController.endSession()
        apiClient.startPlayback("m1", "")
        apiClient.failPlay({ code: "bandwidth", message: "Too fast for this network.",
                             details: { retry: { lower_quality: { max_bitrate_bps: 4000000 } } } })
        var core = make()
        settle()
        verify(playerController.lowerQualityRetryAvailable)
        core.tryLowerQuality()
        compare(core.busy, "lower")
        compare(apiClient.last("retryLastPlaybackWithLowerQuality").args, [0, 4000000])
        apiClient.answerPlay(directFilm({ session_id: "s3", logical_start_seconds: 4318 }))
        settle()
        compare(core.mpv.lastSet("start"), "4318")
        firstRead(core)
        playing(core, 4318)
        compare(playerController.position, 4318.5)
        compare(core.busy, "")
    }

    function test_the_next_episode_from_its_beginning_needs_no_start() {
        var core = opened(episode({ logical_start_seconds: 12 }))
        compare(core.mpv.sets("start"), ["12"])
        playing(core, 22)
        core.playNextNow()
        apiClient.answerPlay(nextEpisode())
        settle()
        compare(core.mpv.sets("start"), ["12", "none"], "mpv keeps a start for the next file unless told")
        playing(core, 0)
        compare(playerController.position, 0.5)
    }

    function test_a_film_the_server_restarts_already_begins_at_its_place() {
        var core = opened(convertedFilm({ logical_start_seconds: 3540 }))
        compare(core.mpv.sets("start"), [])
        playTo(core, 0)
        compare(playerController.position, 3540)
        playTo(core, 2)
        compare(playerController.position, 3542)
        compare(core.busy, "")
    }

    // =====================================================================================
    // The end of a film.
    // =====================================================================================

    function test_the_surface_keeps_the_last_picture_open() {
        var core = opened(directFilm({ duration_seconds: 30 }))
        compare(core.mpv.sets("keep-open"), ["yes"], "so that the last picture stays and the end can be read")
        verify(core.mpv.lastIndexOf("set", "keep-open") < core.mpv.lastIndexOf("command", "loadfile"))
    }

    function test_the_pause_mpv_makes_at_the_end_is_not_the_persons() {
        var core = opened(directFilm({ duration_seconds: 30 }))
        playing(core, 29)
        apiClient.clearCalls()
        core.mpv.reachEnd()
        tick(core)
        compare(reports("pause").length, 0)
        verify(!playerController.paused)
    }

    function test_the_last_picture_of_a_finished_film_is_not_stopped() {
        var core = opened(directFilm({ duration_seconds: 30 }))
        playing(core, 29)
        core.mpv.clearLog()
        core.mpv.reachEnd()
        tick(core)
        verify(core.finished)
        compare(core.mpv.commands("stop").length, 0)
    }

    function test_the_end_is_told_once() {
        var core = opened(directFilm({ duration_seconds: 30 }))
        playing(core, 29)
        apiClient.clearCalls()
        core.mpv.clearLog()
        core.mpv.reachEnd()
        tick(core)
        compare(names(apiClient.calls), ["endSession"], "the pause mpv made at the end is not the person's")
        compare(apiClient.calls[0].args, ["s1", 29.5, 30, "ended"])
        compare(core.mpv.commands("stop").length, 0, "the last picture stays")
        verify(core.finished)
        compare(core.ended, "finished")
        verify(!core.positionTimer.running)
        verify(!core.sessionTimer.running)
        tick(core)
        tick(core)
        compare(apiClient.sent("endSession"), 1)
        compare(playerController.endSessionCalls, 1)
        compare(core.busy, "")
    }

    function test_the_next_episode_is_kept_as_a_plain_copy_before_the_end_empties_it() {
        var core = opened(episode({ playback_preferences: { autoplay_enabled: false } }))
        playing(core, 29)
        verify(playerController.upNextPromptVisible)
        core.mpv.reachEnd()
        tick(core)
        compare(Object.keys(playerController.upNext).length, 0, "the logic emptied it")
        compare(core.nextAtEnd.episode_id, "e5")
        compare(core.nextAtEnd.title, "Rain Week")
        verify(Array.isArray(core.nextAtEnd.reasons), "a plain copy, not the C++'s list")
        core.nextAtEnd.title = "kept"
        compare(core.nextAtEnd.title, "kept", "a plain copy takes a write")
        compare(core.preferencesAtEnd.autoplay_enabled, false)
    }

    function test_back_after_the_end_still_ends_and_pops() {
        var core = opened(directFilm({ duration_seconds: 30 }))
        playing(core, 29)
        core.mpv.reachEnd()
        tick(core)
        apiClient.clearCalls()
        core.mpv.clearLog()
        var stack = fakeStack()
        core.leave(stack)
        compare(playerController.endSessionCalls, 2, "endSession is still called")
        compare(apiClient.sent("endSession"), 0, "and only resets")
        compare(core.mpv.commands("stop").length, 1)
        compare(stack.pops, 1)
    }

    function test_a_film_that_ended_is_not_started_again_by_a_late_timer() {
        var core = opened(convertedFilm({ duration_seconds: 30 }))
        playing(core, 28)
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        core.chooseSubtitle(2)
        verify(core.subtitleReloadPending)
        core.mpv.reachEnd()
        tick(core)
        verify(core.finished)
        apiClient.clearCalls()
        core.subtitleReloadTimer.triggered()
        core.limitTimer.triggered()
        core.resumeTimer.triggered()
        core.countdownTimer.triggered()
        compare(apiClient.calls.length, 0)
        compare(core.ended, "finished")
    }

    function test_play_now_on_the_card_at_the_end_starts_the_kept_next_episode() {
        var core = opened(episode({ playback_preferences: { autoplay_enabled: false } }))
        playing(core, 29)
        core.mpv.reachEnd()
        tick(core)
        core.playNextAfterEnd()
        compare(apiClient.last("startEpisodePlayback").args, ["show1", "e5"])
        compare(core.busy, "next")
        compare(core.ended, "")
        apiClient.answerPlay(nextEpisode())
        settle()
        verify(!core.finished)
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(core.ended, "")
    }

    // =====================================================================================
    // The picture follows the clock when the logic moves it.
    // =====================================================================================

    function test_skip_moves_the_picture_on_a_film_the_player_seeks() {
        var core = opened(directFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }] }))
        playing(core, 3.5)
        compare(playerController.activeSkipLabel, "Skip Intro")
        core.mpv.clearLog()
        core.skipActiveSegment()
        compare(core.mpv.sets("time-pos"), [8])
        compare(playerController.position, 8)
        compare(playerController.activeSkipLabel, "")
        playTo(core, 8.2)
        compare(playerController.position, 8.2)
        compare(core.mpv.sets("time-pos"), [8], "the clock follows the picture again")
    }

    function test_the_logics_own_skip_moves_the_picture() {
        var core = opened(directFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                                       playback_preferences: { skip_intro_behavior: "auto" } }))
        playing(core, 2)
        core.mpv.clearLog()
        playTo(core, 3.2)
        compare(playerController.position, 8)
        compare(core.mpv.sets("time-pos"), [8])
        compare(playerController.eventsNamed("segment_skip_requested").length, 1)
    }

    function test_skip_on_a_stream_the_server_restarts_asks_the_server() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }] }))
        playing(core, 3.5)
        core.mpv.clearLog()
        core.skipActiveSegment()
        compare(core.mpv.sets("time-pos"), [])
        compare(apiClient.last("seekPlayback").args, ["s1", 8])
    }

    function test_ordinary_playing_never_moves_the_picture() {
        var core = opened(directFilm())
        playing(core, 10)
        playTo(core, 11)
        playTo(core, 30)
        compare(core.mpv.sets("time-pos"), [])
    }

    // =====================================================================================
    // The subtitle choice is kept.
    // =====================================================================================

    function test_another_language_is_kept_through_the_restart() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        core.chooseSubtitle(2)
        core.subtitleReloadTimer.triggered()
        var retry = apiClient.last("retryLastPlaybackFrom")
        verify(retry !== null)
        compare(retry.subtitles.subtitle_mode, "track")
        compare(retry.subtitles.preferred_subtitle_language, "spa", "the new request asks for the choice, not English")
        apiClient.answerPlay(convertedFilm({ session_id: "s2", logical_start_seconds: 100,
                                             stream_url: "/sessions/s2/master.m3u8?session=tok2" }))
        settle()
        compare(sessionManager.subtitleMode, "track")
        compare(sessionManager.subtitleLang, "spa")
        compare(sessionManager.written("subtitleLang"), ["spa"], "English was never written")
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        compare(core.subtitleIndex, 2)
    }

    function test_the_restart_remembers_that_the_person_chose() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        core.chooseSubtitle(1)
        core.subtitleReloadTimer.triggered()
        apiClient.answerPlay(convertedFilm({ session_id: "s2", logical_start_seconds: 100,
                                             stream_url: "/sessions/s2/master.m3u8?session=tok2" }))
        settle()
        verify(core.userSelectedSubtitle)
    }

    function test_off_stays_off_for_the_next_episode() {
        sessionManager.subtitleMode = "off"
        var core = opened(episode())
        playing(core, 22.5)
        core.playNextNow()
        apiClient.answerPlay(nextEpisode())
        settle()
        compare(sessionManager.subtitleMode, "off")
        compare(sessionManager.subtitleLang, "")
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        compare(core.subtitleIndex, 0)
        compare(core.mpv.lastSet("sid"), "no")
    }

    function test_a_chosen_language_stays_for_the_next_episode() {
        sessionManager.subtitleMode = "track"
        sessionManager.subtitleLang = "spa"
        var core = opened(episode())
        playing(core, 22.5)
        core.playNextNow()
        apiClient.answerPlay(nextEpisode())
        settle()
        compare(sessionManager.subtitleLang, "spa")
    }

    // =====================================================================================
    // A playback the server has ended is asked about no more.
    // =====================================================================================

    function test_a_poll_that_says_ended_stops_the_asking() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        core.sessionTimer.triggered()
        apiClient.answerPoll({ state: "ended" })
        compare(playerController.sessionState, "ended")
        verify(playerController.active, "the logic leaves active true")
        verify(!core.positionTimer.running)
        verify(!core.sessionTimer.running)
        compare(core.ended, "stopped")
    }

    // An episode with a part to skip and a next episode, so that each call below could send
    // something if its guard were gone.
    function test_nothing_is_sent_for_a_playback_the_server_ended_but_the_end_of_leaving() {
        var core = opened(convertedEpisode())
        playing(core, 3.5)
        verify(playerController.activeSkipLabel !== "", "a part to skip")
        verify(playerController.upNextPromptVisible, "a next episode")
        verify(playerController.upNextCountdownRemaining > 0, "its countdown")
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        core.sessionTimer.triggered()
        apiClient.answerPoll({ state: "ended" })
        verify(playerController.active, "the logic leaves active true")
        apiClient.clearCalls()
        for (var i = 0; i < 12; ++i) {
            if (core.countdownTimer.running) {
                core.countdownTimer.triggered()
            }
        }
        compare(names(apiClient.calls), [], "the countdown sends nothing")
        core.togglePause()
        core.seekTo(50)
        core.skipActiveSegment()
        core.cancelNext()
        core.playNextNow()
        core.chooseSubtitle(2)
        core.subtitleReloadTimer.triggered()
        compare(apiClient.calls.length, 0, "nothing is sent for that playback")
        var stack = fakeStack()
        core.leave(stack)
        compare(names(apiClient.calls), ["endSession"], "but the end of leaving")
        compare(apiClient.calls[0].args[0], "s1")
        compare(stack.pops, 1)
    }

    function test_a_poll_that_says_error_is_a_failure() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.sessionTimer.triggered()
        apiClient.answerPoll({ state: "error", error: "The conversion stopped." })
        verify(!core.sessionTimer.running)
        verify(!core.positionTimer.running)
        compare(core.ended, "failed")
    }

    function test_the_playback_the_server_ended_is_shown_and_back_still_tells_it() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.togglePause()
        core.sessionTimer.triggered()
        compare(apiClient.last("heartbeatSession").args, ["s1"])
        apiClient.sessionGone("s1")
        compare(playerController.sessionState, "ended")
        verify(!playerController.active)
        compare(playerController.sessionId, "s1", "kept so that Back tells the server")
        compare(core.ended, "stopped")
        verify(!core.sessionTimer.running)
        apiClient.clearCalls()
        core.togglePause()
        compare(apiClient.calls.length, 0)
        var stack = fakeStack()
        core.leave(stack)
        compare(names(apiClient.calls), ["endSession"])
        compare(apiClient.calls[0].args[0], "s1")
        compare(stack.pops, 1)
    }

    // =====================================================================================
    // The lesson: the core does not fall for the connection's ways.
    // =====================================================================================

    function test_the_same_answer_twice() {
        var core = opened(convertedFilm())
        playing(core, 100)
        apiClient.answerPlay(convertedFilm())          // the same play answer once more
        settle()
        compare(core.mpv.commands("loadfile").length, 1, "the same address loads nothing")
        compare(core.busy, "")
        core.seekTo(3540)
        apiClient.answerSeek()
        settle()
        apiClient.seekCompleted("s1", 3540)            // the same seek answer once more
        settle()
        compare(core.mpv.commands("loadfile").length, 2, "one reload for one seek")
        compare(core.busy, "seeking")
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        apiClient.seekCompleted("s1", 3540)
        settle()
        compare(core.busy, "")
        compare(core.mpv.commands("loadfile").length, 2)
        apiClient.pollSession("s1")
        apiClient.answerPoll({ state: "active" })
        apiClient.pollSession("s1")
        apiClient.answerPoll({ state: "active" })
        compare(core.ended, "")
    }

    function test_an_answer_for_an_older_playback() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.tryAgainFrom()
        apiClient.answerPlay(convertedFilm({ session_id: "s2", stream_url: "/sessions/s2/master.m3u8?session=tok2",
                                             logical_start_seconds: 3540 }))
        settle()
        compare(core.busy, "again")
        apiClient.answerSeek()                         // the seek of s1 comes back at last
        apiClient.failSeek("late", undefined)
        apiClient.answerPoll({ id: "s1", state: "ended" })
        apiClient.seekFailed("s1", "late", 3540)
        apiClient.playbackSessionGone("s1")
        settle()
        compare(playerController.sessionState, "active")
        compare(core.busy, "again", "nothing of s1 touches s2")
        compare(core.refusedSeekTarget, -1)
        compare(core.ended, "")
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
    }

    // Two seeks out at once come only from the logic now (a seek into a part it skips by
    // itself); the person's second seek waits (S1).
    function test_an_answer_for_an_older_target() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 1000, end_seconds: 2000 }],
                                          playback_preferences: { skip_intro_behavior: "auto" } }))
        playing(core, 100)
        core.seekTo(1500)
        compare(core.busyTarget, 2000)
        var first = apiClient.named("seekPlayback")[0].id
        var second = apiClient.named("seekPlayback")[1].id
        apiClient.failSeek("older", first)
        compare(core.busy, "seeking", "a refusal of the older target changes nothing")
        compare(core.refusedSeekTarget, -1)
        compare(playerController.position, 2000)
        apiClient.answerSeek(first)
        compare(core.busy, "seeking")
        playing(core, 5)
        compare(core.busy, "seeking", "the picture moving after an older answer is not the end")
        apiClient.answerSeek(second)
        settle()
        compare(core.busy, "seeking", "the newer answer is in; the picture has not moved since")
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 2000.5)
    }

    function test_a_polls_null_error_does_not_undo_a_refused_seek() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.mpv.clearLog()
        core.seekTo(3540)
        apiClient.failSeek("Seek failed.")
        compare(core.busy, "")
        compare(core.refusedSeekTarget, 3540)
        compare(playerController.sessionError, "Seek failed.")
        compare(playerController.position, 100.5, "the clock is put back where the picture is")
        compare(core.mpv.sets("pause"), [true], "the film stays paused where it was")
        apiClient.pollSession("s1")
        apiClient.answerPoll({ state: "active", error: null })
        compare(playerController.sessionError, "", "the poll emptied the error")
        compare(core.refusedSeekTarget, 3540, "the notice does not lean on it")
        compare(core.ended, "")
        core.seekNoticeTimer.triggered()
        compare(core.refusedSeekTarget, -1)
    }

    function test_a_reset_the_page_did_not_ask_for_is_the_next_episode() {
        var core = opened(episode({ playback_preferences: { autoplay_countdown_seconds: 2 } }))
        playing(core, 22)
        compare(playerController.upNextCountdownRemaining, 2)
        core.countdownTimer.triggered()
        core.countdownTimer.triggered()
        compare(playerController.sessionId, "", "the logic reset itself")
        compare(apiClient.last("endSession").args[3], "autoplay_next")
        compare(apiClient.last("startEpisodePlayback").args, ["show1", "e5"])
        compare(core.busy, "next")
        verify(!core.finished)
        compare(core.ended, "")
        apiClient.answerPlay(nextEpisode())
        settle()
        compare(core.busy, "next")
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
    }

    function test_a_reset_the_logic_made_outside_the_pages_calls() {
        var core = opened(episode())
        playing(core, 22.5)
        playerController.playUpNextNow()               // as the scripted runner does
        compare(core.busy, "")
        settle()
        compare(core.busy, "next")
    }

    function test_leaving_is_not_the_next_episode() {
        var core = opened(episode())
        playing(core, 22.5)
        core.leave(fakeStack())
        settle()
        compare(core.busy, "")
        compare(apiClient.last("endSession").args[3], "ended")
        compare(apiClient.sent("startEpisodePlayback"), 0)
    }

    function test_a_retry_that_fails() {
        apiClient.startPlayback("m1", "")
        apiClient.failPlay({ code: "transcode_capacity_exhausted", message: "The server is busy." })
        var core = make()
        settle()
        compare(core.ended, "failed")
        core.tryAgain()
        compare(playerController.sessionState, "retrying")
        compare(core.busy, "again")
        compare(core.ended, "")
        apiClient.failPlay({ code: "transcode_capacity_exhausted", message: "The server is still busy." })
        compare(core.busy, "")
        compare(core.ended, "failed")
    }

    function test_a_retry_with_nothing_to_retry_fails_at_once() {
        playerController.applyPlaybackFailure({ message: "Sign-out is in progress." })
        var core = make()
        settle()
        core.tryAgain()
        compare(core.busy, "")
        compare(core.ended, "failed")
        compare(playerController.sessionError, "No playback request is available to retry.")
    }

    function test_a_next_episode_that_fails_leaves_only_the_failure() {
        var core = opened(episode())
        playing(core, 22.5)
        core.playNextNow()
        compare(core.busy, "next")
        apiClient.failPlay({ message: "This episode is not available." })
        compare(core.busy, "")
        compare(core.ended, "failed")
        verify(!core.finished)
    }

    function test_the_page_made_after_a_failure_loads_nothing() {
        apiClient.startPlayback("m1", "")
        apiClient.failPlay({ message: "No." })
        var core = make()
        settle()
        compare(core.mpv.commands("loadfile").length, 0)
        compare(core.busy, "")
    }

    // =====================================================================================
    // What the page is busy with.
    // =====================================================================================

    function test_starting_begins_at_the_load_and_ends_when_the_picture_moves() {
        var core = opened(directFilm())
        compare(core.busy, "starting")
        verify(core.limitTimer.running)
        tick(core)
        compare(core.busy, "starting", "no time yet")
        playTo(core, 0)
        playTo(core, 0)
        compare(core.busy, "starting", "a time that does not advance")
        playTo(core, 0.4)
        compare(core.busy, "")
        verify(!core.limitTimer.running)
    }

    function test_a_start_that_hangs_ends_at_the_limit() {
        var core = opened(directFilm())
        core.limitTimer.triggered()
        compare(core.busy, "")
        verify(core.noAnswer)
        compare(core.noAnswerOf, "starting")
        compare(core.ended, "noAnswer")
        core.tryAgainAfterNoAnswer()
        compare(apiClient.sent("retryLastPlayback"), 1, "a hung start is asked for again as it was")
        compare(core.busy, "again")
        verify(!core.noAnswer)
    }

    function test_seeking_ends_on_the_picture_moving_after_the_answer() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        compare(core.busy, "seeking")
        compare(core.busyTarget, 3540)
        playTo(core, 101)
        playTo(core, 102)
        compare(core.busy, "seeking", "the picture moving before the answer is not the end")
        apiClient.answerSeek()
        compare(playerController.streamUrl.indexOf("ts=") > 0, true)
        settle()
        compare(core.mpv.commands("loadfile").length, 2)
        compare(core.busy, "seeking", "a new address is not the end")
        tick(core)
        playTo(core, 0)
        compare(core.busy, "seeking")
        playTo(core, 0.5)
        compare(core.busy, "")
        compare(playerController.position, 3540.5)
    }

    function test_seeking_ends_on_a_refusal_or_a_playback_gone() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        apiClient.failSeek("No.")
        compare(core.busy, "")
        compare(core.refusedSeekTarget, 3540)
        core.seekTo(200)
        apiClient.sessionGone("s1")
        compare(core.busy, "")
        compare(core.ended, "stopped")
        compare(core.refusedSeekTarget, -1)
    }

    function test_a_seek_that_hangs_ends_at_the_limit() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.limitTimer.triggered()
        verify(core.noAnswer)
        compare(core.noAnswerOf, "seeking")
        core.tryAgainAfterNoAnswer()
        compare(apiClient.last("retryLastPlaybackFrom").args, [3540], "a hung seek is tried again from the clock")
        compare(core.busy, "again")
    }

    function test_while_seeking_play_and_pause_are_not_offered() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.mpv.clearLog()
        core.togglePause()
        compare(core.mpv.sets("pause"), [])
        compare(playerController.paused, true)
    }

    function test_changing_subtitles_ends_with_the_new_picture_or_a_failure() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        core.chooseSubtitle(1)
        core.subtitleReloadTimer.triggered()
        compare(core.busy, "subtitles")
        settle()
        compare(core.busy, "subtitles", "the release of the old playback is not the end")
        apiClient.answerPlay(convertedFilm({ session_id: "s2", stream_url: "/sessions/s2/master.m3u8?session=tok2",
                                             logical_start_seconds: 100 }))
        settle()
        compare(core.busy, "subtitles")
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 100.5)
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        core.chooseSubtitle(2)
        core.subtitleReloadTimer.triggered()
        compare(core.busy, "subtitles")
        apiClient.failPlay({ message: "No." })
        compare(core.busy, "")
        compare(core.ended, "failed")
    }

    function test_again_and_lower_end_with_the_new_picture() {
        apiClient.startPlayback("m1", "")
        apiClient.failPlay({ message: "Too fast.", details: { retry: { lower_quality: { max_bitrate_bps: 2000000 } } } })
        var core = make()
        settle()
        core.tryAgain()
        compare(core.busy, "again")
        apiClient.answerPlay(directFilm({ session_id: "s2" }))
        settle()
        compare(core.busy, "again", "the address given is not the end")
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        playerController.applyPlaybackFailure({ message: "Too fast.", details: { retry: { lower_quality: { max_bitrate_bps: 2000000 } } } })
        core.tryLowerQuality()
        compare(core.busy, "lower")
        apiClient.answerPlay(directFilm({ session_id: "s3", stream_url: "/stream/direct/f1?sid=s3&session=tok3" }))
        settle()
        compare(core.busy, "lower")
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
    }

    function test_lower_is_not_begun_when_it_is_not_offered() {
        apiClient.startPlayback("m1", "")
        apiClient.failPlay({ message: "No." })
        var core = make()
        settle()
        core.tryLowerQuality()
        compare(core.busy, "")
        compare(apiClient.sent("retryLastPlaybackWithLowerQuality"), 0)
    }

    function test_back_works_during_every_busy_state() {
        var kinds = ["starting", "seeking", "subtitles", "again", "lower", "next"]
        for (var i = 0; i < kinds.length; ++i) {
            init()
            var core = null
            if (kinds[i] === "lower") {
                apiClient.startPlayback("m1", "")
                apiClient.failPlay({ message: "Too fast.", details: { retry: { lower_quality: { max_bitrate_bps: 2000000 } } } })
                core = make()
                settle()
            } else {
                core = opened(kinds[i] === "next" ? episode() : convertedFilm())
            }
            if (kinds[i] !== "starting") {
                if (kinds[i] !== "lower") {
                    playing(core, 22.5)
                }
                if (kinds[i] === "seeking") core.seekTo(3540)
                if (kinds[i] === "subtitles") {
                    core.mpv.set("track-list", filmTracks)
                    core.refreshTracks()
                    core.chooseSubtitle(1)
                    core.subtitleReloadTimer.triggered()
                }
                if (kinds[i] === "again") core.tryAgainFrom()
                if (kinds[i] === "lower") core.tryLowerQuality()
                if (kinds[i] === "next") core.playNextNow()
            }
            compare(core.busy, kinds[i])
            var sessionBefore = playerController.sessionId
            var endsBefore = playerController.endSessionCalls
            apiClient.clearCalls()
            core.mpv.clearLog()
            var stack = fakeStack()
            core.leave(stack)
            compare(playerController.endSessionCalls, endsBefore + 1, kinds[i])
            compare(apiClient.sent("endSession"), sessionBefore !== "" ? 1 : 0, kinds[i])
            verify(core.mpv.commands("stop").length >= 1, kinds[i])
            compare(core.mpv.log[core.mpv.log.length - 1].args, ["stop"], kinds[i])
            compare(stack.pops, 1, kinds[i])
            compare(core.busy, "", kinds[i])
            core.limitTimer.triggered()
            verify(!core.noAnswer, kinds[i])
            settle()
            compare(core.busy, "", kinds[i])
            core.destroy()
            settle()
        }
    }

    function test_the_seek_notice_is_cleared_by_its_timer() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(60)
        apiClient.failSeek("No.")
        compare(core.refusedSeekTarget, 60)
        verify(core.seekNoticeTimer.running)
        core.clearRefusedSeek()
        compare(core.refusedSeekTarget, -1)
        verify(!core.seekNoticeTimer.running)
    }

    function test_a_picture_that_stands_still_while_it_should_play_is_a_stall() {
        var core = opened(directFilm())
        playing(core, 10)
        verify(!core.stalled)
        playTo(core, 10.5)
        verify(!core.stalled, "one read without movement is not yet a stall")
        playTo(core, 10.5)
        verify(core.stalled, "two reads in a row")
        playTo(core, 11)
        verify(!core.stalled)
        core.togglePause()
        playTo(core, 11)
        playTo(core, 11)
        playTo(core, 11)
        verify(!core.stalled, "a paused picture does not stall")
    }

    function test_the_volume_is_kept_on_this_computer() {
        var core = opened(directFilm())
        core.setVolume(35.4)
        compare(sessionManager.playbackVolume, 35)
        compare(core.mpv.lastSet("volume"), 35)
        compare(core.volume, 35)
        core.setVolume(140)
        compare(core.volume, 100)
        core.toggleMute()
        verify(sessionManager.playbackMuted)
        compare(core.mpv.lastSet("mute"), true)
        verify(core.muted)
    }

    function test_the_logic_asks_for_the_controls() {
        var core = opened(episode())
        playing(core, 10)
        var asked = 0
        core.controlsWanted.connect(function() { asked += 1 })
        core.togglePause()
        verify(asked > 0, "a pause shows the controls")
    }

    // The next-episode prompt and its countdown no longer wake the controls; the card stands
    // by itself.
    function test_the_controls_stay_hidden_through_a_countdown() {
        var core = opened(episode({ playback_preferences: { autoplay_countdown_seconds: 5 } }))
        playing(core, 20)
        var asked = 0
        core.controlsWanted.connect(function() { asked += 1 })
        playTo(core, 22.5)
        verify(playerController.upNextPromptVisible)
        compare(playerController.upNextCountdownRemaining, 5)
        core.countdownTimer.triggered()
        core.countdownTimer.triggered()
        compare(playerController.upNextCountdownRemaining, 3)
        playTo(core, 23)
        compare(asked, 0, "neither the prompt nor a second of the countdown asks for the controls")
    }

    function test_a_time_read_is_told_to_the_runner() {
        var core = opened(directFilm())
        var told = 0
        core.positionRead.connect(function() { told += 1 })
        tick(core)
        compare(told, 0, "no time, nothing told")
        playTo(core, 3)
        compare(told, 1)
    }

    // =====================================================================================
    // How some cases are settled, as the core's header lists them.
    // =====================================================================================

    // A pause by the person while the film opens.
    function test_a_pause_as_the_film_opens_ends_starting() {
        var core = opened(directFilm())
        compare(core.busy, "starting")
        pauseFromOutside(core, true)
        verify(playerController.paused)
        compare(core.busy, "starting", "no time yet: the picture is not there")
        playTo(core, 0)
        compare(core.busy, "", "a paused picture does not move, but a time read is the picture being there")
        verify(!core.limitTimer.running)
        verify(!core.stalled)
        compare(core.ended, "")
    }

    function test_the_limit_does_not_count_while_the_person_has_paused() {
        var core = opened(directFilm())
        verify(core.limitTimer.running)
        pauseFromOutside(core, true)
        verify(!core.limitTimer.running, "held while paused")
        core.limitTimer.triggered()
        verify(!core.noAnswer, "no give-up while the person has paused")
        compare(core.busy, "starting")
        pauseFromOutside(core, false)
        verify(core.limitTimer.running, "it counts again once the person plays")
        core.limitTimer.triggered()
        verify(core.noAnswer)
        compare(core.noAnswerOf, "starting")
    }

    function test_a_pause_ends_the_other_states_that_wait_for_the_picture() {
        apiClient.startPlayback("m1", "")
        apiClient.failPlay({ message: "No." })
        var core = make()
        settle()
        core.tryAgain()
        apiClient.answerPlay(directFilm({ session_id: "s2", stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        compare(core.busy, "again")
        pauseFromOutside(core, true)
        playTo(core, 0)
        compare(core.busy, "", "again")
        core.destroy()
        settle()

        init()
        core = opened(episode())
        playing(core, 22.5)
        core.playNextNow()
        apiClient.answerPlay(nextEpisode())
        settle()
        compare(core.busy, "next")
        pauseFromOutside(core, true)
        playTo(core, 0)
        compare(core.busy, "", "next")
    }

    function test_a_paused_resumed_film_is_there_only_at_its_start() {
        var core = opened(directFilm({ logical_start_seconds: 4318 }))
        pauseFromOutside(core, true)
        playTo(core, 0)
        playTo(core, 0)
        compare(core.busy, "starting", "a time short of the start is the wrong place")
        compare(playerController.position, 4318)
        core.mpv.set("time-pos", null)              // no time while mpv goes to the start
        tick(core)
        playTo(core, 4318)
        compare(core.busy, "")
        compare(playerController.position, 4318)
    }

    function test_the_pages_own_pause_for_a_seek_is_not_the_persons() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        verify(playerController.paused)
        verify(core.limitTimer.running, "the limit counts while the page waits for a seek")
        playTo(core, 101)
        compare(core.busy, "seeking", "a time read is not the end of a seek")
        core.limitTimer.triggered()
        verify(core.noAnswer)
        compare(core.noAnswerOf, "seeking")
    }

    // The end of an episode while the next episode's countdown runs.
    function test_an_episode_that_ends_during_the_countdown_plays_the_next() {
        var core = opened(episode({ playback_preferences: { autoplay_countdown_seconds: 5 } }))
        playing(core, 28)
        compare(playerController.upNextCountdownRemaining, 5)
        apiClient.clearCalls()
        core.mpv.reachEnd()
        tick(core)
        verify(!core.finished, "the end waits for the countdown")
        compare(core.ended, "")
        compare(apiClient.sent("endSession"), 0)
        compare(playerController.endSessionCalls, 0)
        verify(!playerController.paused, "the pause mpv makes at the end is not the person's")
        verify(core.countdownTimer.running, "the countdown goes on")
        tick(core)
        tick(core)
        verify(!core.stalled, "a picture held at the end is not a stall")
        for (var i = 0; i < 5; ++i) {
            core.countdownTimer.triggered()
        }
        compare(apiClient.sent("endSession"), 1)
        compare(apiClient.last("endSession").args[3], "autoplay_next")
        compare(apiClient.last("startEpisodePlayback").args, ["show1", "e5"])
        compare(playerController.endSessionCalls, 0, "the logic started the next episode itself")
        compare(core.busy, "next")
        verify(!core.finished)
        apiClient.answerPlay(nextEpisode())
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(core.ended, "")
    }

    function test_cancel_at_the_end_tells_the_end_at_once() {
        var core = opened(episode({ playback_preferences: { autoplay_countdown_seconds: 5 } }))
        playing(core, 28)
        core.mpv.reachEnd()
        tick(core)
        verify(!core.finished)
        apiClient.clearCalls()
        core.cancelNext()
        verify(core.finished, "nothing holds the end back any more")
        compare(core.ended, "finished")
        compare(names(apiClient.calls), ["reportPlaybackProgress", "endSession"])
        compare(apiClient.calls[0].args[4], "autoplay_cancelled")
        compare(apiClient.calls[1].args[3], "ended")
        compare(playerController.endSessionCalls, 1)
        compare(core.nextAtEnd.episode_id, "e5", "the kept copy")
        apiClient.clearCalls()
        tick(core)
        core.countdownTimer.triggered()
        compare(apiClient.calls.length, 0)
        compare(playerController.endSessionCalls, 1, "told once")
    }

    function test_a_cancel_made_outside_the_page_tells_the_end_at_the_next_read() {
        var core = opened(episode({ playback_preferences: { autoplay_countdown_seconds: 5 } }))
        playing(core, 28)
        core.mpv.reachEnd()
        tick(core)
        playerController.cancelUpNextAutoplay()      // as the scripted runner may
        tick(core)
        verify(core.finished)
        compare(apiClient.last("endSession").args[3], "ended")
        compare(playerController.endSessionCalls, 1)
    }

    function test_a_countdown_that_cannot_run_tells_the_end_at_once() {
        var core = opened(episode({ playback_preferences: { autoplay_max_consecutive: 0 } }))
        playing(core, 28)
        verify(playerController.upNextPromptVisible)
        compare(playerController.upNextCountdownRemaining, -1, "autoplay is blocked")
        core.mpv.reachEnd()
        tick(core)
        verify(core.finished)
        compare(apiClient.last("endSession").args[3], "ended")
        compare(playerController.endSessionCalls, 1)
    }

    function test_play_now_while_the_end_waits_is_the_logics_own() {
        var core = opened(episode({ playback_preferences: { autoplay_countdown_seconds: 5 } }))
        playing(core, 28)
        core.mpv.reachEnd()
        tick(core)
        verify(!core.finished)
        core.playNextNow()
        compare(apiClient.last("endSession").args[3], "play_next")
        compare(apiClient.last("startEpisodePlayback").args, ["show1", "e5"])
        compare(apiClient.sent("endSession"), 1)
        compare(playerController.endSessionCalls, 0)
        compare(core.busy, "next")
        verify(!core.finished)
    }

    // Moving the volume while muted unmutes.
    function test_moving_the_volume_while_muted_unmutes() {
        var core = opened(directFilm())
        core.setMuted(true)
        verify(core.muted)
        core.setVolume(60)
        compare(core.volume, 60)
        verify(!core.muted)
        verify(!sessionManager.playbackMuted)
        compare(core.mpv.lastSet("mute"), false)
        compare(core.mpv.lastSet("volume"), 60)
    }

    // The place the scrubber shows after a seek.
    function test_the_scrubber_holds_the_place_a_seek_on_a_film_asked_for() {
        var core = opened(directFilm())
        playing(core, 100)
        compare(core.shownTarget, -1)
        core.seekTo(3540)
        compare(core.shownTarget, 3540)
        verify(core.shownTargetTimer.running)
        tick(core)                                   // mpv has not got there yet
        compare(playerController.position, 100.5)
        compare(core.shownTarget, 3540, "the scrubber does not jump back for a read")
        playTo(core, 3539)
        compare(core.shownTarget, -1, "the clock is within 1.5 s of it")
        verify(!core.shownTargetTimer.running)
    }

    function test_the_held_place_gives_up_after_two_seconds() {
        var bare = createTemporaryObject(coreComponent, host)
        compare(bare.shownTargetMs, 2000)
        bare.destroy()
        settle()
        var core = opened(directFilm())
        playing(core, 100)
        core.seekTo(3540)
        tick(core)
        compare(core.shownTarget, 3540)
        core.shownTargetTimer.triggered()
        compare(core.shownTarget, -1)
        tick(core)
        compare(core.shownTarget, -1)
    }

    function test_while_seeking_the_shown_place_is_the_target() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        compare(core.busy, "seeking")
        compare(core.shownTarget, 3540)
        compare(core.shownTarget, core.busyTarget)
        verify(!core.shownTargetTimer.running, "the server's seek has its own end")
        apiClient.failSeek("No.")
        compare(core.shownTarget, -1)
    }

    // A seek the client refuses before it is sent.
    function test_a_seek_refused_before_it_is_sent() {
        var core = opened(convertedFilm())
        playing(core, 100)
        apiClient.refuseSeeksAtOnce = "Sign-out is in progress."
        apiClient.clearCalls()
        core.seekTo(3540)
        compare(core.busy, "", "the refusal came inside the core's own call")
        verify(!core.limitTimer.running)
        compare(core.refusedSeekTarget, 3540)
        compare(core.shownTarget, -1)
        compare(playerController.position, 100.5, "the clock stays where the picture is")
        compare(playerController.seekOffset, 0)
        verify(!playerController.privateState().seekInFlight)
        compare(playerController.sessionError, "Sign-out is in progress.")
        compare(names(apiClient.calls), ["reportPlaybackProgress", "seekPlayback", "reportPlaybackProgress"])
        compare(apiClient.calls[0].args[4], "pause")
        compare(apiClient.calls[2].args[4], "progress", "the forced report of the true clock, and no seek report")
        compare(apiClient.calls[2].args[1], 100.5)
        compare(playerController.eventsNamed("seek_failed").length, 1)
        compare(playerController.eventsNamed("seek_applied").length, 0)
    }

    // =====================================================================================
    // Parts skipped by themselves, the end, skips, busy states and the kept next episode.
    // =====================================================================================

    // beginPlayback skips a part skipped by itself before the page loads (the stand-in
    // does it in the C++'s order: setActive, updateActiveSkipSegment, skipActiveSegment, seek).
    function autoIntroFilm(extra) {
        return directFilm(Object.assign({ logical_start_seconds: 300,
                                          segments: [{ id: "intro1", segment_type: "intro", start_seconds: 290, end_seconds: 340 }],
                                          playback_preferences: { skip_intro_behavior: "auto" } }, extra || {}))
    }
    function test_a_resume_inside_a_part_skipped_by_itself_starts_at_its_end() {
        var core = opened(autoIntroFilm())
        compare(playerController.seekOffset, 0, "the logic's own seek inside beginPlayback zeroed it")
        compare(playerController.position, 340)
        compare(core.mpv.sets("start"), ["340"], "the load's start is the logic's own place")
        verify(core.mpv.lastIndexOf("set", "start") < core.mpv.lastIndexOf("command", "loadfile"))
        apiClient.clearCalls()
        core.mpv.set("time-pos", null)
        tick(core)
        playTo(core, 0)
        playTo(core, 0.5)
        compare(playerController.position, 340, "nothing is fed before mpv is at the start")
        compare(reports().length, 0, "nothing reported at the film's beginning")
        compare(core.busy, "starting")
        core.resumeTimer.triggered()
        compare(core.mpv.sets("time-pos"), [340], "told again: the start the load was given")
        playing(core, 340)
        compare(playerController.position, 340.5)
        compare(core.busy, "")
        var sent = reports()
        for (var i = 0; i < sent.length; ++i) {
            verify(sent[i].args[1] >= 339, "never reported short of the start: " + sent[i].args[1])
        }
    }

    function test_a_lower_quality_resumed_inside_a_part_skipped_by_itself() {
        begin(directFilm())
        playerController.endSession()
        apiClient.startPlayback("m1", "")
        apiClient.failPlay({ code: "bandwidth", message: "Too fast for this network.",
                             details: { retry: { lower_quality: { max_bitrate_bps: 4000000 } } } })
        var core = make()
        settle()
        core.tryLowerQuality()
        apiClient.answerPlay(autoIntroFilm({ session_id: "s3", stream_url: "/stream/direct/f1?sid=s3&session=tok3" }))
        settle()
        compare(core.mpv.lastSet("start"), "340")
        playTo(core, 0)
        compare(playerController.position, 340)
        playing(core, 340)
        compare(playerController.position, 340.5)
        compare(core.busy, "")
    }

    function test_try_again_from_inside_a_part_skipped_by_itself() {
        var core = opened(autoIntroFilm())
        playTo(core, 0)
        core.tryAgainFrom()
        compare(apiClient.last("retryLastPlaybackFrom").args, [340], "from the logic's place, not the film's beginning")
        // The server resumes where it was asked. (The logic keeps the part as skipped: the same
        // segments do not clear the skipped ids, as in PlayerController::setMediaSegments.)
        apiClient.answerPlay(autoIntroFilm({ session_id: "s2", logical_start_seconds: 340,
                                             stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        compare(core.mpv.lastSet("start"), "340")
        playTo(core, 0.3)
        compare(playerController.position, 340)
        playing(core, 340)
        compare(core.busy, "")
        compare(playerController.position, 340.5)
    }

    function test_a_next_episode_resumed_inside_a_part_skipped_by_itself() {
        var core = opened(episode())
        playing(core, 22.5)
        core.playNextNow()
        apiClient.answerPlay(nextEpisode({ logical_start_seconds: 4,
                                           segments: [{ id: "i2", segment_type: "intro", start_seconds: 2, end_seconds: 9 }],
                                           playback_preferences: { skip_intro_behavior: "auto" } }))
        settle()
        compare(core.mpv.lastSet("start"), "9")
        playTo(core, 0)
        compare(playerController.position, 9)
        playing(core, 9)
        compare(playerController.position, 9.5)
        compare(core.busy, "")
    }

    // O1: a Skip while the film opens is kept, and made once the picture is there.
    function test_a_skip_while_a_resumed_film_opens_is_kept_and_made_once_the_picture_is_there() {
        var core = opened(directFilm({ logical_start_seconds: 300,
                                       segments: [{ id: "intro1", segment_type: "intro", start_seconds: 290, end_seconds: 340 }] }))
        compare(playerController.activeSkipLabel, "Skip Intro")
        core.mpv.clearLog()
        apiClient.clearCalls()
        core.skipActiveSegment()
        compare(core.mpv.log.length, 0, "nothing is asked of the surface")
        compare(apiClient.calls.length, 0, "nor of the server")
        compare(playerController.position, 300, "nor of the logic")
        compare(core.wantedTarget, 340)
        verify(core.wantedSkip)
        compare(core.shownTarget, 340, "the bar shows the place wanted")
        playTo(core, 0)
        compare(playerController.position, 300, "a time short of the start is not fed")
        core.resumeTimer.triggered()
        compare(core.mpv.sets("time-pos"), [300], "the wait is the surface's: told the start the load was given")
        playTo(core, 300)
        compare(core.busy, "", "the picture is there")
        compare(core.mpv.lastSet("time-pos"), 340, "the skip is made as if pressed now")
        compare(playerController.position, 340)
        compare(reports("segment_skip").length, 1)
        compare(core.wantedTarget, -1)
        playing(core, 340)
        compare(playerController.position, 340.5)
    }

    // K1: a saved place the file does not have.
    function test_a_saved_place_beyond_the_end_plays_from_the_beginning() {
        var core = opened(directFilm({ duration_seconds: 30, logical_start_seconds: 4318 }))
        compare(core.mpv.sets("start"), ["4318"])
        apiClient.clearCalls()
        core.mpv.clearLog()
        core.mpv.play(29.97)                         // mpv holds the file's last picture
        core.mpv.reachEnd()
        tick(core)
        verify(!core.finished, "never told as Finished then")
        compare(core.ended, "")
        compare(apiClient.sent("endSession"), 0)
        compare(playerController.endSessionCalls, 0)
        compare(core.mpv.sets("start"), ["none"], "the start is cleared")
        compare(core.mpv.sets("time-pos"), [0], "the surface is put at 0")
        compare(core.mpv.lastSet("pause"), false, "and plays")
        compare(playerController.seekOffset, 0)
        compare(playerController.position, 0, "the clock is true")
        compare(reports("seek").length, 1, "the logic is told with seek(0)")
        compare(reports("seek")[0].args[1], 0, "so the saved place is true")
        compare(playerController.eventsNamed("seek_applied").length, 1)
        tick(core)                                   // mpv has not left the end yet
        verify(!core.finished)
        compare(core.mpv.sets("time-pos"), [0], "told once")
        core.mpv.set("eof-reached", false)
        playing(core, 0)
        compare(playerController.position, 0.5)
        compare(core.busy, "")
        playing(core, 29)
        core.mpv.reachEnd()
        tick(core)
        verify(core.finished, "the film's own end is told as ever")
        compare(apiClient.last("endSession").args[3], "ended")
    }

    // The end of a restarted stream while "seeking".
    function test_the_end_right_after_a_seek_with_a_time() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(7080)
        apiClient.answerSeek()
        settle()
        tick(core)                                   // the new address opens: no time yet
        core.mpv.play(0.3)
        core.mpv.reachEnd()                          // the short tail played out within one read
        tick(core)
        verify(core.finished, "the end is told while seeking once the seek was answered and loaded")
        compare(core.ended, "finished")
        compare(core.busy, "")
        compare(playerController.endSessionCalls, 1)
        compare(apiClient.last("endSession").args[3], "ended")
        tick(core)
        compare(playerController.endSessionCalls, 1)
    }

    function test_the_end_right_after_a_seek_with_no_time_at_all() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(7080)
        apiClient.answerSeek()
        settle()
        core.mpv.set("eof-reached", true)            // opened at its end, never a time
        firstRead(core)
        verify(!core.finished, "the first read after the reload is thrown away")
        tick(core)
        verify(core.finished)
        compare(core.ended, "finished")
        compare(playerController.endSessionCalls, 1)
    }

    function test_the_old_streams_end_while_the_seek_is_out_is_not_the_end() {
        var core = opened(convertedFilm())
        playing(core, 7079)
        core.seekTo(3540)
        core.mpv.set("eof-reached", true)            // the old stream ran out as the seek went
        tick(core)
        verify(!core.finished)
        compare(core.busy, "seeking")
        compare(playerController.endSessionCalls, 0)
    }

    // Between a seek's answer and the newly loaded picture nothing is fed.
    function test_the_old_time_after_a_seek_answer_is_not_fed() {
        playerController.nowMs = 1000000
        var core = opened(convertedFilm())
        playing(core, 100)
        core.mpv.holdCommands = true                 // mpv carries out stop and loadfile later
        core.seekTo(3540)
        playerController.nowMs = 1015000             // the server took 15 s
        apiClient.answerSeek()
        settle()
        compare(core.mpv.commands("loadfile").length, 2, "the new address was given")
        compare(core.mpv.getProperty("time-pos"), 100.5, "mpv still holds the old picture's time")
        tick(core)
        tick(core)
        compare(playerController.position, 3540, "the clock stays at the target")
        var sent = reports()
        for (var i = 0; i < sent.length; ++i) {
            verify(sent[i].args[1] <= 3540.5, "never the target plus the old time: " + sent[i].args[1])
        }
        compare(core.busy, "seeking")
        core.mpv.carryOut()
        tick(core)
        playTo(core, 0)
        compare(playerController.position, 3540)
        compare(core.busy, "seeking")
        playTo(core, 0.5)
        compare(core.busy, "")
        compare(playerController.position, 3540.5)
    }

    // mpv holds the last picture without pausing.
    function test_the_surface_is_told_not_to_pause_at_the_end() {
        var core = opened(directFilm())
        compare(core.mpv.sets("keep-open-pause"), ["no"])
        verify(core.mpv.lastIndexOf("set", "keep-open-pause") < core.mpv.lastIndexOf("command", "loadfile"))
    }

    function test_a_seek_back_from_the_end_during_the_countdown_plays_on() {
        var core = opened(episode({ playback_preferences: { autoplay_countdown_seconds: 5 } }))
        playing(core, 28)
        core.mpv.reachEnd()
        tick(core)
        verify(!core.finished)
        verify(core.countdownTimer.running)
        apiClient.clearCalls()
        core.seekTo(25)
        core.mpv.set("eof-reached", false)           // mpv left the end; its own pause, if any, stays
        core.mpv.play(25)
        tick(core)
        verify(!playerController.paused, "nobody paused")
        compare(reports("pause").length, 0)
        verify(core.countdownTimer.running, "the countdown goes on")
        compare(core.mpv.getProperty("pause"), false)
    }

    // A skip on a stream the server restarts is a seek like any other.
    function test_skip_on_a_stream_the_server_restarts_is_a_seek() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }] }))
        playing(core, 3.5)
        apiClient.clearCalls()
        core.mpv.clearLog()
        core.skipActiveSegment()
        compare(core.mpv.sets("pause"), [true], "the picture is paused as for a seek")
        verify(playerController.paused)
        compare(core.busy, "seeking")
        compare(core.busyTarget, 8)
        compare(core.shownTarget, 8)
        verify(core.limitTimer.running)
        compare(names(apiClient.calls)[0], "reportPlaybackProgress")
        compare(apiClient.calls[0].args[4], "pause", "paused before the seek is asked")
        compare(apiClient.last("seekPlayback").args, ["s1", 8])
        playTo(core, 4.0)
        playTo(core, 4.5)
        compare(core.busy, "seeking", "the old picture moving is not the end")
        apiClient.answerSeek()
        settle()
        compare(core.busy, "seeking", "the reload is not a new start")
        tick(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 8.5)
    }

    function test_a_refused_skip_on_a_stream_the_server_restarts() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }] }))
        playing(core, 3.5)
        core.skipActiveSegment()
        apiClient.failSeek("No.")
        compare(core.busy, "")
        compare(core.refusedSeekTarget, 8, "the notice")
        verify(core.seekNoticeTimer.running)
        compare(playerController.position, 4, "the clock is put back")
    }

    function test_a_skip_that_hangs_ends_at_the_limit() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }] }))
        playing(core, 3.5)
        core.skipActiveSegment()
        core.limitTimer.triggered()
        verify(core.noAnswer)
        compare(core.noAnswerOf, "seeking")
    }

    function test_the_logics_own_skip_on_a_stream_the_server_restarts_is_a_seek() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                                          playback_preferences: { skip_intro_behavior: "auto" } }))
        playing(core, 2)
        core.mpv.clearLog()
        playTo(core, 3.2)
        compare(apiClient.last("seekPlayback").args, ["s1", 8])
        compare(core.busy, "seeking")
        compare(core.busyTarget, 8)
        verify(core.limitTimer.running)
        compare(core.mpv.sets("pause"), [true])
        verify(playerController.paused)
        compare(core.mpv.sets("time-pos"), [], "the server moves the picture, not mpv")
        apiClient.answerSeek()
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 8.5)
    }

    function test_the_logics_own_skip_in_the_first_read_after_a_seek_is_waited_for() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                                          playback_preferences: { skip_intro_behavior: "auto" } }))
        playing(core, 100)
        core.seekTo(2.8)
        apiClient.answerSeek()
        settle()
        firstRead(core)
        playTo(core, 0)
        playTo(core, 0.5)                            // the new picture moves, at 3.3: inside the intro
        compare(apiClient.last("seekPlayback").args, ["s1", 8], "the logic seeks on by itself")
        compare(core.busy, "seeking", "and the page waits for that seek")
        compare(core.busyTarget, 8)
        apiClient.answerSeek()
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 8.5)
    }

    function test_a_seek_into_a_part_skipped_by_itself_waits_for_the_logics_target() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                                          playback_preferences: { skip_intro_behavior: "auto" } }))
        playing(core, 100)
        core.seekTo(5)
        compare(apiClient.last("seekPlayback").args, ["s1", 8], "the logic skipped on inside its seek")
        compare(core.busyTarget, 8, "the place the logic now goes to")
        apiClient.answerSeek(apiClient.named("seekPlayback")[0].id)   // the older target's answer
        verify(!core.seekAnswered, "is not this seek's")
        apiClient.answerSeek()
        settle()
        verify(core.seekAnswered)
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 8.5)
    }

    // A skip pressed one second before the part's end moves the picture, and the clock stays.
    function test_a_skip_a_second_before_the_end_of_the_part() {
        var core = opened(directFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }] }))
        playing(core, 6.5)
        compare(playerController.position, 7)
        core.mpv.clearLog()
        core.skipActiveSegment()
        compare(core.mpv.sets("time-pos"), [8], "the picture is moved")
        compare(playerController.position, 8)
        playTo(core, 8.1)
        compare(playerController.position, 8.1, "the clock stays with the picture, not pulled back")
        compare(core.busy, "")
    }

    // The core's half: Play/Pause is not offered while the page is busy with anything.
    function test_toggle_pause_does_nothing_while_busy() {
        var core = opened(directFilm())
        compare(core.busy, "starting")
        core.mpv.clearLog()
        core.togglePause()
        compare(core.mpv.sets("pause"), [], "starting")
        verify(!playerController.paused)
        playing(core, 0)
        compare(core.busy, "")
        core.destroy()
        settle()

        init()
        core = opened(episode())
        playing(core, 22.5)
        core.playNextNow()
        compare(core.busy, "next")
        core.mpv.clearLog()
        core.togglePause()
        compare(core.mpv.sets("pause"), [], "next")
        core.destroy()
        settle()

        init()
        core = opened(convertedFilm())
        playing(core, 100)
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        core.chooseSubtitle(1)
        core.subtitleReloadTimer.triggered()
        compare(core.busy, "subtitles")
        core.mpv.clearLog()
        core.togglePause()
        compare(core.mpv.sets("pause"), [], "subtitles")
    }

    // The runner's stop is leave() without the pop.
    function test_stop_here_ends_the_playback_and_is_not_the_next_episode() {
        var core = opened(episode())
        playing(core, 22.5)
        verify(playerController.upNextPromptVisible)
        apiClient.clearCalls()
        core.mpv.clearLog()
        core.stopHere()
        compare(names(apiClient.calls), ["endSession"])
        compare(apiClient.calls[0].args[3], "ended")
        verify(core.mpv.commands("stop").length >= 1)
        compare(core.mpv.log[core.mpv.log.length - 1].args, ["stop"])
        verify(core.leaving)
        settle()
        compare(core.busy, "", "not taken for the logic's next episode")
        compare(apiClient.sent("startEpisodePlayback"), 0)
        var stack = fakeStack()
        core.leave(stack)
        compare(stack.pops, 1, "leave still pops")
    }

    // A reread never says "no choice" for a moment.
    function test_a_reread_keeps_the_track_choice() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        verify(core.hasTrackChoice)
        var changes = 0
        core.hasTrackChoiceChanged.connect(function() { changes += 1 })
        core.trackRereadTimer.triggered()
        core.refreshTracks()
        compare(changes, 0, "the same tracks read again change nothing")
        verify(core.hasTrackChoice)
        core.seekTo(3540)
        apiClient.answerSeek()
        settle()
        verify(!core.hasTrackChoice, "a new load empties the lists, and the choice goes")
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        verify(core.hasTrackChoice)
        core.mpv.set("track-list", [filmTracks[0], filmTracks[1]])
        core.refreshTracks()
        verify(core.hasTrackChoice, "a stream the server restarts keeps its longer list")
        playerController.endSession()
        verify(!core.hasTrackChoice, "the playback ending takes the tracks away")
    }

    // One check for "is a next episode offered".
    function test_one_check_for_a_next_episode_offered() {
        var core = opened(episode())
        verify(core.nextOffered({ available: true, media_item_id: "show1", episode_id: "e5" }))
        verify(core.nextOffered({ available: true, mediaItemId: "show1", episodeId: "e5" }))
        verify(core.nextOffered({ available: true, series_id: "show1", episode_id: "e5" }))
        verify(!core.nextOffered({ available: false, media_item_id: "show1", episode_id: "e5" }))
        verify(!core.nextOffered({ media_item_id: "show1", episode_id: "e5" }))
        verify(!core.nextOffered({ available: true, media_item_id: "show1", episode_id: " " }))
        verify(!core.nextOffered({}))
        verify(!core.nextOffered(null))
        verify(!core.nextOffered(undefined))
        verify(core.nextOffered(playerController.upNext), "the logic's own, a map from the C++")
        verify(core.upNextOffered())
    }

    function test_the_kept_next_episode_marked_not_available_is_not_played() {
        var core = opened(episode({ up_next: { available: false, media_item_id: "show1", episode_id: "e5", title: "Rain Week" } }))
        playing(core, 29)
        verify(!playerController.upNextPromptVisible)
        core.mpv.reachEnd()
        tick(core)
        verify(core.finished)
        compare(core.nextAtEnd.episode_id, "e5")
        verify(!core.nextOffered(core.nextAtEnd))
        apiClient.clearCalls()
        core.playNextAfterEnd()
        compare(apiClient.calls.length, 0, "the server said it is not available")
        compare(core.busy, "")
        compare(core.ended, "finished")
    }

    // The seek's busy state ignores an answer for another playback.
    function test_a_seek_answer_for_an_older_playback_while_seeking() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        var old = apiClient.last("seekPlayback").id
        core.tryAgainFrom()
        apiClient.answerPlay(convertedFilm({ session_id: "s2", stream_url: "/sessions/s2/master.m3u8?session=tok2",
                                             logical_start_seconds: 3540 }))
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        core.seekTo(3540)
        compare(core.busy, "seeking")
        compare(apiClient.last("seekPlayback").args, ["s2", 3540])
        apiClient.failSeek("late", old)              // s1's late answers, for the same target
        apiClient.answerSeek(old)
        settle()
        compare(core.busy, "seeking", "s1's refusal does not end s2's seek")
        compare(core.refusedSeekTarget, -1)
        verify(!core.seekAnswered, "s1's answer is not s2's")
        apiClient.answerSeek()
        settle()
        verify(core.seekAnswered)
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
    }

    // Every new busy state gets a full minute.
    function test_a_new_busy_state_gets_the_whole_limit() {
        var core = opened(convertedFilm(), { limitMs: 1000 })
        compare(core.busy, "starting")
        verify(core.limitTimer.running)
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        wait(700)
        core.chooseSubtitle(1)
        core.subtitleReloadTimer.triggered()
        compare(core.busy, "subtitles")
        wait(500)
        verify(!core.noAnswer, "the earlier state's time is not inherited")
        compare(core.busy, "subtitles")
        tryCompare(core, "noAnswer", true, 3000)
        compare(core.noAnswerOf, "subtitles")
    }

    // The surface takes its delivery from the controller, as PlayerSurface does.
    function test_a_converted_stream_reads_its_first_tracks_later() {
        var core = opened(convertedFilm(), { firstTracksMs: hour - 2, firstTracksHlsMs: hour - 1 })
        verify(core.mpv.hlsDelivery)
        compare(core.trackRefreshTimer.interval, hour - 1, "a converted stream's first read waits longer")
        core.destroy()
        settle()

        init()
        core = opened(episode(), { firstTracksMs: hour - 2, firstTracksHlsMs: hour - 1 })
        verify(!core.mpv.hlsDelivery)
        compare(core.trackRefreshTimer.interval, hour - 2)
        playing(core, 22.5)
        core.playNextNow()
        apiClient.answerPlay(nextEpisode({ mode: "video_transcode", delivery: "hls_fmp4", server_seek_required: true,
                                           stream_url: "/sessions/s2/master.m3u8?session=tok2" }))
        settle()
        verify(core.mpv.hlsDelivery, "the new playback's delivery, set after its address")
        compare(core.trackRefreshTimer.interval, hour - 1, "the load used the new playback's delivery")
    }

    // While a file opens mpv answers its error value for its time and
    // its end, an empty track list, and its options; the core takes the error for nothing.
    function test_the_error_value_of_a_file_opening_is_no_value() {
        var core = opened(directFilm())
        compare(typeof core.mpv.getProperty("time-pos"), "object")
        compare(typeof core.mpv.getProperty("eof-reached"), "object")
        compare(core.mpv.getProperty("pause"), false)
        tick(core)
        tick(core)
        compare(playerController.position, 0)
        verify(!playerController.paused)
        compare(core.busy, "starting")
        verify(!core.stalled)
        verify(!core.finished)
        compare(core.audioTracks.count, 0)
        core.refreshTracks()
        compare(core.audioTracks.count, 1, "an empty track list: Automatic alone")
        compare(core.subtitleTracks.count, 1, "and Off alone")
        verify(!core.hasTrackChoice)
    }

    // =====================================================================================
    // The machine of the reads. Each is a named case of the
    // machine written beside the core's readPlayback.
    // =====================================================================================

    // ---- the first read after any load is thrown away ----

    function test_the_first_read_after_a_seeks_reload_is_thrown_away() {
        // An episode whose end is held by the countdown; the person seeks back to watch again.
        var core = opened(convertedEpisode({ playback_preferences: { autoplay_countdown_seconds: 5 } }))
        playing(core, 29)
        core.mpv.reachEnd()
        tick(core)
        verify(!core.finished, "held by the countdown")
        core.seekTo(2)
        verify(!playerController.upNextPromptVisible)
        core.mpv.holdCommands = true                 // mpv carries out stop and loadfile later
        apiClient.answerSeek()
        settle()
        compare(core.mpv.getProperty("eof-reached"), true, "mpv still holds the old file")
        tick(core)
        verify(!core.finished, "the old file's end is not the restarted stream's")
        compare(playerController.endSessionCalls, 0)
        compare(core.busy, "seeking")
        core.mpv.carryOut()
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 2.5)
        verify(!core.finished)
    }

    function test_the_first_read_after_a_films_reload_is_thrown_away() {
        var core = opened(convertedFilm())
        playing(core, 7079)
        core.seekTo(3540)
        core.mpv.set("eof-reached", true)            // the old stream ran out while the seek was out
        tick(core)
        verify(!core.finished)
        core.mpv.holdCommands = true
        apiClient.answerSeek()
        settle()
        tick(core)
        verify(!core.finished, "the old file's end, read after the answer")
        compare(playerController.position, 3540)
    }

    function test_the_first_read_after_a_retrys_load_is_thrown_away() {
        var core = opened(directFilm())
        playing(core, 100)
        core.mpv.holdCommands = true
        core.tryAgainFrom()
        apiClient.answerPlay(directFilm({ session_id: "s2", logical_start_seconds: 100.5,
                                          stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        compare(core.mpv.lastSet("start"), "100.5")
        core.mpv.play(103)                           // the old file still plays on
        tick(core)
        compare(playerController.position, 100.5, "the old file's time is not the new playback's")
        compare(core.busy, "again")
        core.mpv.carryOut()
        playing(core, 100.5)
        compare(core.busy, "")
        compare(playerController.position, 101)
    }

    function test_the_first_read_after_a_next_episodes_load_is_thrown_away() {
        var core = opened(episode({ playback_preferences: { autoplay_countdown_seconds: 5 } }))
        playing(core, 28)
        core.mpv.reachEnd()
        tick(core)
        verify(!core.finished)
        core.mpv.holdCommands = true
        core.playNextNow()
        apiClient.answerPlay(nextEpisode())
        settle()
        compare(core.mpv.getProperty("eof-reached"), true, "mpv still holds the old episode's end")
        tick(core)
        verify(!core.finished, "the old episode's end is not the next one's")
        compare(playerController.endSessionCalls, 0)
        compare(playerController.position, 0, "nor its time")
        compare(core.busy, "next")
        core.mpv.carryOut()
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 0.5)
    }

    function test_the_first_read_after_a_load_counts_no_picture() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        apiClient.answerSeek()
        settle()
        playTo(core, 0)                              // thrown away
        playTo(core, 0.5)
        compare(core.busy, "seeking", "one read counted: the picture has not been seen to move")
        playTo(core, 1)
        compare(core.busy, "")
        compare(playerController.position, 3541)
    }

    // ---- O1: nothing of the person's moves a film while it opens ----

    function test_a_seek_while_a_resumed_film_opens_is_kept_and_applied_once_the_picture_is_there() {
        var core = opened(directFilm({ logical_start_seconds: 300 }))
        compare(core.mpv.sets("start"), ["300"])
        compare(core.busy, "starting")
        core.mpv.clearLog()
        apiClient.clearCalls()
        core.seekTo(290)                             // Left while it opens
        compare(core.mpv.log.length, 0, "nothing is asked of the surface")
        compare(apiClient.calls.length, 0, "nor of the server")
        compare(playerController.position, 300, "nor of the logic")
        compare(playerController.eventsNamed("seek_applied").length, 0)
        compare(core.wantedTarget, 290)
        verify(!core.wantedSkip)
        compare(core.busyTarget, 290)
        compare(core.shownTarget, 290, "the bar shows the place wanted")
        compare(core.busy, "starting")
        compare(core.resumeStart, 300, "the start waited for is the surface's")
        playTo(core, 0)                              // the file opening, before the place
        compare(playerController.position, 300)
        core.resumeTimer.triggered()
        compare(core.mpv.sets("time-pos"), [300], "told the start the load was given, not the place wanted")
        playTo(core, 300)                            // real mpv opens where "start" said
        compare(core.busy, "", "the picture is there")
        compare(core.mpv.lastSet("time-pos"), 290, "the place wanted goes as a seek pressed now")
        compare(playerController.position, 290)
        compare(playerController.eventsNamed("seek_applied").length, 1)
        compare(core.wantedTarget, -1)
        compare(core.shownTarget, 290)
        playing(core, 290)
        compare(playerController.position, 290.5, "the person's 290 is reached")
    }

    function test_a_seek_while_a_converted_film_starts_goes_to_the_server_once_the_picture_is_there() {
        var core = opened(convertedFilm())
        core.mpv.clearLog()
        apiClient.clearCalls()
        core.seekTo(3540)
        compare(apiClient.calls.length, 0, "the server is asked nothing yet")
        compare(core.mpv.log.length, 0, "the surface neither")
        verify(!playerController.paused)
        compare(playerController.position, 0)
        compare(core.busy, "starting")
        compare(core.shownTarget, 3540)
        playing(core, 0)
        compare(core.busy, "seeking", "the place wanted goes as the server's seek")
        compare(apiClient.last("seekPlayback").args, ["s1", 3540])
        compare(apiClient.sent("seekPlayback"), 1)
        compare(core.busyTarget, 3540)
        compare(core.mpv.lastSet("pause"), true)
        apiClient.answerSeek()
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 3540.5)
    }

    function test_a_place_kept_while_a_film_opens_is_dropped_when_the_wait_ends_otherwise() {
        // Back
        var core = opened(directFilm({ logical_start_seconds: 300 }))
        core.seekTo(290)
        playTo(core, 0)
        apiClient.clearCalls()
        core.leave(fakeStack())
        compare(apiClient.last("endSession").args[1], 300, "the logic's place: the film never went to the place kept")
        compare(core.wantedTarget, -1)
        compare(core.shownTarget, -1)
        core.destroy()
        settle()

        // a failure (K-A: before the retry's playback is there, a seek is not kept at all)
        init()
        core = opened(directFilm({ logical_start_seconds: 300 }))
        core.tryAgainFrom()
        compare(core.busy, "again")
        core.seekTo(100)
        compare(core.wantedTarget, -1, "no playback held: nothing to count from")
        apiClient.answerPlay(directFilm({ session_id: "s2", logical_start_seconds: 300,
                                          stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        firstRead(core)
        core.seekTo(100)
        compare(core.wantedTarget, 100, "kept for the retry's playback")
        apiClient.pollSession("s2")
        apiClient.answerPoll({ state: "error", error: "Broken." })
        compare(core.ended, "failed")
        compare(core.wantedTarget, -1)
        compare(core.shownTarget, -1)
        core.destroy()
        settle()

        // the server ending the playback
        init()
        core = opened(convertedFilm())
        core.seekTo(3540)
        apiClient.pollSession("s1")
        apiClient.answerPoll({ state: "ended" })
        compare(core.ended, "stopped")
        compare(core.wantedTarget, -1)
        compare(apiClient.sent("seekPlayback"), 0)
    }

    function test_a_seek_while_a_retry_starts_goes_once_its_picture_is_there() {
        var core = opened(directFilm())
        playing(core, 100)
        core.tryAgainFrom()
        compare(core.busy, "again")
        core.mpv.clearLog()
        core.seekTo(200)
        compare(core.wantedTarget, -1, "K-A: no playback held, nothing kept")
        compare(core.mpv.log.length, 0)
        apiClient.answerPlay(directFilm({ session_id: "s2", logical_start_seconds: 100.5,
                                          stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        core.mpv.clearLog()
        core.seekTo(200)                             // with the retry's playback held
        compare(core.wantedTarget, 200)
        compare(core.mpv.log.length, 0)
        firstRead(core)
        playing(core, 100.5)
        compare(core.busy, "")
        compare(core.mpv.lastSet("time-pos"), 200)
        compare(playerController.position, 200)
    }

    // After K1 the page still waits for the picture.
    function test_a_seek_after_k1_waits_for_the_picture_back_at_the_beginning() {
        var core = opened(directFilm({ duration_seconds: 7080, logical_start_seconds: 4318 }))
        core.mpv.play(29.97)
        core.mpv.reachEnd()
        tick(core)                                   // K1
        compare(playerController.position, 0)
        compare(core.busy, "starting", "still waiting for the picture")
        core.seekTo(10)                              // Right, from 0
        compare(core.mpv.sets("time-pos"), [0], "nothing more is asked of the surface")
        compare(playerController.position, 0)
        compare(core.wantedTarget, 10)
        core.mpv.set("eof-reached", false)
        playTo(core, 0.4)                            // mpv carried out K1's seek to 0
        compare(core.busy, "starting")
        playTo(core, 0.9)
        compare(core.busy, "", "the picture is back at the beginning and moves")
        compare(core.mpv.lastSet("time-pos"), 10, "then the place wanted")
        compare(playerController.position, 10)
        for (var t = 10; t <= 600; t += 0.5) {
            playTo(core, t)
        }
        compare(playerController.position, 600, "the clock is fed")
        apiClient.clearCalls()
        core.leave(fakeStack())
        compare(apiClient.last("endSession").args[1], 600, "the saved place after ten minutes watched")
    }

    // A seek while a film beyond its file opens does not defeat K1.
    function test_a_seek_while_a_film_beyond_its_file_opens_does_not_defeat_k1() {
        var core = opened(directFilm({ logical_start_seconds: 4318, duration_seconds: 30 }))
        core.seekTo(10)
        core.mpv.play(30)
        core.mpv.reachEnd()
        tick(core)
        verify(!core.finished, "not told Finished")
        compare(playerController.endSessionCalls, 0)
        compare(core.mpv.sets("time-pos"), [0], "K1 plays the file from its beginning")
        compare(playerController.position, 0)
        compare(core.busy, "starting")
        compare(core.wantedTarget, 10)
        core.mpv.set("eof-reached", false)
        playTo(core, 0.3)
        playTo(core, 0.8)
        compare(core.busy, "")
        compare(core.mpv.lastSet("time-pos"), 10)
        compare(playerController.position, 10)
        verify(!core.finished)
    }

    // ---- K1 against an end that is simply the end ----

    function test_a_resume_inside_credits_skipped_past_the_file_is_the_end() {
        var core = opened(episode({ logical_start_seconds: 25,
                                    segments: [{ id: "c1", segment_type: "credits", start_seconds: 22, end_seconds: 31.5 }],
                                    playback_preferences: { skip_credits_behavior: "auto" } }))
        compare(core.mpv.sets("start"), ["31.5"], "the logic's own skip put the start at the credits' end")
        apiClient.clearCalls()
        core.mpv.clearLog()
        core.mpv.play(29.97)
        core.mpv.reachEnd()
        tick(core)
        verify(playerController.position > 20, "the place is not put back to the beginning")
        compare(reports("seek").length, 0)
        compare(core.mpv.sets("time-pos"), [], "the file is not played again")
        verify(playerController.upNextPromptVisible, "the next episode's countdown")
        verify(core.countdownTimer.running)
        verify(!core.finished, "the end is held for the countdown")
    }

    function test_a_resume_at_a_credits_end_equal_to_the_length_with_no_time() {
        var core = opened(episode({ logical_start_seconds: 25,
                                    segments: [{ id: "c1", segment_type: "credits", start_seconds: 22, end_seconds: 30 }],
                                    playback_preferences: { skip_credits_behavior: "auto" } }))
        compare(core.mpv.sets("start"), ["30"])
        apiClient.clearCalls()
        core.mpv.set("eof-reached", true)            // opened at its end, no time yet
        tick(core)
        verify(playerController.position > 20, "the place is not put back to the beginning")
        compare(reports("seek").length, 0)
    }

    function test_a_film_resumed_at_its_very_end_is_finished() {
        var core = opened(directFilm({ duration_seconds: 30, logical_start_seconds: 29 }))
        core.mpv.set("eof-reached", true)
        tick(core)
        verify(core.finished, "Finished, not played again from the beginning")
        compare(core.ended, "finished")
        compare(core.mpv.sets("time-pos"), [])
        compare(apiClient.last("endSession").args[3], "ended")
    }

    function test_nothing_is_fed_after_k1_until_the_picture_is_back_at_the_beginning() {
        var core = opened(directFilm({ duration_seconds: 30, logical_start_seconds: 4318 }))
        core.mpv.play(29.97)
        core.mpv.reachEnd()
        tick(core)
        compare(playerController.position, 0)
        tick(core)                                   // mpv has not carried out the seek to 0 yet
        compare(playerController.position, 0, "the file's end is not the place")
        core.mpv.set("eof-reached", false)
        tick(core)
        compare(playerController.position, 0, "still at the end: nothing fed")
        apiClient.clearCalls()
        core.leave(fakeStack())
        compare(apiClient.last("endSession").args[1], 0, "the place told when leaving")
    }

    function test_k1_acts_once_and_a_tiny_files_end_is_its_end() {
        var core = opened(directFilm({ duration_seconds: 0.4, logical_start_seconds: 4318 }))
        core.mpv.play(0.38)
        core.mpv.reachEnd()
        tick(core)
        verify(!core.finished)
        compare(core.mpv.sets("time-pos"), [0])
        core.mpv.play(0.1)
        tick(core)
        core.mpv.play(0.38)
        core.mpv.reachEnd()
        tick(core)
        tick(core)
        verify(core.finished, "the file's own end is told")
        verify(!core.stalled)
        compare(core.mpv.sets("time-pos"), [0], "K1 acted once")
        core.destroy()
        settle()

        // The same file read at other moments: every read sees the end, at a time that moves.
        init()
        core = opened(directFilm({ duration_seconds: 0.4, logical_start_seconds: 4318 }))
        core.mpv.play(0.1)
        core.mpv.reachEnd()
        tick(core)
        verify(!core.finished)
        core.mpv.play(0.38)
        tick(core)
        tick(core)
        verify(core.finished, "an end read again after K1 is the end")
        compare(core.mpv.sets("time-pos"), [0])
    }

    // ---- "seeking" on a stream the server restarts ----

    // Reads while a seek is out never start its limit again.
    function test_a_hung_seek_reaches_the_limit_while_reads_go_on() {
        var core = opened(convertedFilm(), { limitMs: 800 })
        playing(core, 100)
        core.seekTo(3540)
        compare(core.busy, "seeking")
        for (var i = 0; i < 8; ++i) {
            wait(250)
            tick(core)                               // mpv still holds the old, paused picture
        }
        verify(core.noAnswer, "two seconds with a limit under one: busy " + core.busy)
        compare(core.noAnswerOf, "seeking")
        compare(apiClient.sent("seekPlayback"), 1, "the same seek going on is not a new one")
    }

    function test_a_hung_skip_reaches_the_limit_while_reads_go_on() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }] }),
                          { limitMs: 400 })
        playing(core, 3.5)
        core.skipActiveSegment()
        compare(core.busy, "seeking")
        for (var i = 0; i < 12; ++i) {
            tick(core)
            wait(100)
        }
        verify(core.noAnswer, "busy " + core.busy)
    }

    // S1: one seek of the person's out at a time.
    function test_a_seek_while_one_is_out_is_kept_and_sent_at_its_answer() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.seekTo(4200)
        compare(apiClient.sent("seekPlayback"), 1, "the server is asked nothing while a seek is out")
        compare(core.busy, "seeking")
        compare(core.busyTarget, 4200, "the place wanted is shown")
        compare(core.shownTarget, 4200)
        compare(core.wantedTarget, 4200)
        compare(playerController.position, 3540, "the logic's clock is at the seek out")
        apiClient.answerSeek()                       // 3540 worked
        compare(apiClient.sent("seekPlayback"), 2, "the place wanted goes at the answer")
        compare(apiClient.last("seekPlayback").args, ["s1", 4200])
        compare(core.busy, "seeking")
        compare(core.busyTarget, 4200)
        compare(core.wantedTarget, -1)
        verify(!core.seekAnswered)
        settle()
        compare(core.mpv.lastSet("pause"), true, "the picture stays paused while the seek wanted is out")
        firstRead(core)
        playing(core, 0)                             // 3540's picture: not this seek's end
        compare(core.busy, "seeking")
        compare(playerController.position, 4200)
        apiClient.answerSeek()
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 4200.5)
    }

    function test_the_newest_place_wanted_is_the_one_sent() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.seekTo(4200)
        core.seekTo(core.shownTarget + 10)           // Right, from the place shown
        compare(apiClient.sent("seekPlayback"), 1)
        compare(core.busyTarget, 4210)
        apiClient.answerSeek()
        compare(apiClient.sent("seekPlayback"), 2)
        compare(apiClient.last("seekPlayback").args, ["s1", 4210])
    }

    function test_a_refused_seek_sends_the_place_wanted() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.seekTo(4200)
        apiClient.failSeek("No.")                    // 3540 refused
        compare(apiClient.sent("seekPlayback"), 2)
        compare(apiClient.last("seekPlayback").args, ["s1", 4200])
        compare(core.busy, "seeking", "the page stays seeking")
        compare(core.refusedSeekTarget, -1, "a place no longer wanted is not told as refused")
        compare(playerController.position, 4200)
        apiClient.failSeek("No.")                    // 4200 refused too
        compare(core.busy, "")
        compare(core.refusedSeekTarget, 4200)
        compare(playerController.position, 100.5, "the clock back where the picture is")
    }

    function test_a_skip_while_a_seek_is_out_is_kept_and_sent_as_a_skip() {
        var core = opened(convertedFilm({ segments: [{ id: "intro9", segment_type: "intro", start_seconds: 3600, end_seconds: 3650 }] }))
        playing(core, 100)
        core.seekTo(3610)
        compare(playerController.activeSkipLabel, "Skip Intro")
        core.skipActiveSegment()
        compare(apiClient.sent("seekPlayback"), 1)
        compare(core.busyTarget, 3650)
        compare(reports("segment_skip").length, 0)
        apiClient.answerSeek()
        compare(apiClient.last("seekPlayback").args, ["s1", 3650])
        // The skip is told only once its own seek has worked.
        compare(reports("segment_skip").length, 0, "not before the skip's own answer")
        compare(playerController.eventsNamed("segment_skip_requested").length, 1)
        compare(core.busyTarget, 3650)
        apiClient.answerSeek()
        compare(reports("segment_skip").length, 1, "the logic's own skip, told to the server")
    }

    function test_after_the_answer_a_seek_is_sent_at_once() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        apiClient.answerSeek()
        settle()
        firstRead(core)
        core.seekTo(4200)
        compare(apiClient.sent("seekPlayback"), 2)
        compare(apiClient.last("seekPlayback").args, ["s1", 4200])
        compare(core.busyTarget, 4200)
        verify(!core.seekAnswered)
    }

    function test_a_place_kept_starts_no_limit_and_the_place_sent_starts_one() {
        var core = opened(convertedFilm(), { limitMs: 1000 })
        playing(core, 100)
        core.seekTo(3540)
        wait(400)
        core.seekTo(4200)                            // kept: nothing sent, no new limit
        wait(300)
        apiClient.answerSeek()                       // 4200 sent: its own limit
        wait(600)
        verify(!core.noAnswer, "the first request's limit is not the second's")
        compare(core.busy, "seeking")
        tryCompare(core, "noAnswer", true, 3000)
        compare(core.noAnswerOf, "seeking")
        core.destroy()
        settle()

        init()
        core = opened(convertedFilm(), { limitMs: 1000 })
        playing(core, 100)
        core.seekTo(3540)
        wait(600)
        core.seekTo(4200)
        wait(700)
        verify(core.noAnswer, "keeping a place does not start the limit again")
    }

    // The end found in the reloaded stream of an answered seek.
    function test_a_seek_to_the_end_during_the_countdown_lets_the_countdown_run() {
        var core = opened(convertedEpisode())
        playing(core, 25)
        verify(playerController.upNextPromptVisible)
        verify(core.countdownTimer.running)
        core.seekTo(30)
        apiClient.answerSeek()
        settle()
        firstRead(core)
        core.mpv.play(0.3)
        core.mpv.reachEnd()
        tick(core)
        tick(core)
        tick(core)
        compare(core.busy, "", "seeking ended at the end")
        verify(!playerController.paused, "the page's own pause for the seek is undone")
        verify(core.countdownTimer.running, "the countdown goes on")
        verify(!core.finished)
        verify(!core.noAnswer)
    }

    // A refusal that loads an older seek's address, with mpv slow.
    function autoIntroConverted() {
        return convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 300, end_seconds: 340 }],
                               playback_preferences: { skip_intro_behavior: "auto" } })
    }
    function test_a_refusal_that_reloads_an_older_seeks_place_is_still_seeking() {
        var core = opened(autoIntroConverted())
        playing(core, 100)
        var seen = []
        core.busyChanged.connect(function() { seen.push(core.busy) })
        core.seekTo(310)                             // inside a part skipped by itself
        var seeks = apiClient.named("seekPlayback")
        compare(seeks.length, 2, "the logic sent its own skip in the same call")
        compare(core.busyTarget, 340)
        apiClient.answerSeek(seeks[0].id)            // the person's 310 worked
        core.mpv.holdCommands = true
        var before = playerController.streamUrl
        apiClient.failSeek("No.", seeks[1].id)       // the logic's 340 refused
        verify(playerController.streamUrl !== before, "the logic goes back to 310 with its address")
        compare(playerController.position, 310)
        settle()
        compare(core.busy, "seeking", "a reload of the same playback is a seek's, not a start")
        compare(core.busyTarget, 310, "toward the logic's place")
        compare(core.refusedSeekTarget, -1, "the person's own place was reached: nothing to tell")
        tick(core)                                   // mpv still holds the old picture's time
        compare(playerController.position, 310, "not 310 plus the old time")
        core.mpv.carryOut()
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 310.5)
        verify(seen.indexOf("starting") < 0, "never Starting: " + JSON.stringify(seen))
    }

    // An older seek's address is not loaded for a playback the
    // server has already said failed, and the failure stays shown.
    function test_no_seeks_reload_for_a_playback_the_server_ended() {
        var core = opened(autoIntroConverted())
        playing(core, 100)
        core.seekTo(310)
        var seeks = apiClient.named("seekPlayback")
        apiClient.answerSeek(seeks[0].id)
        apiClient.pollSession("s1")
        apiClient.answerPoll({ state: "error", error: "The conversion stopped." })
        compare(core.ended, "failed")
        var loads = core.mpv.commands("loadfile").length
        apiClient.failSeek("No.", seeks[1].id)
        settle()
        compare(core.mpv.commands("loadfile").length, loads, "nothing loaded")
        compare(core.busy, "")
        compare(core.ended, "failed")
    }

    function test_a_refused_seek_into_a_part_skipped_by_itself_names_the_persons_place() {
        var core = opened(autoIntroConverted())
        playing(core, 100)
        core.seekTo(310)
        var seeks = apiClient.named("seekPlayback")
        apiClient.failSeek("No.", seeks[0].id)       // the older: changes nothing
        compare(core.busy, "seeking")
        apiClient.failSeek("No.", seeks[1].id)
        settle()
        compare(core.busy, "")
        compare(core.refusedSeekTarget, 310, "the place the person asked for")
        compare(playerController.position, 100.5)
    }

    // The refused seek's notice goes when the playback fails and when a retry begins.
    function test_a_refused_seeks_notice_goes_when_the_playback_fails() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(110)
        apiClient.failSeek("No.")
        compare(core.refusedSeekTarget, 110)
        apiClient.pollSession("s1")
        apiClient.answerPoll({ state: "error", error: "The conversion stopped." })
        compare(core.refusedSeekTarget, -1)
        verify(!core.seekNoticeTimer.running)
    }

    function test_a_refused_seeks_notice_goes_when_a_retry_begins() {
        var ways = ["again", "from", "lower", "subtitles"]
        for (var i = 0; i < ways.length; ++i) {
            init()
            var core = opened(convertedFilm())
            playing(core, 100)
            if (ways[i] === "subtitles") {
                core.mpv.set("track-list", filmTracks)
                core.refreshTracks()
            }
            core.seekTo(110)
            apiClient.failSeek("No.")
            compare(core.refusedSeekTarget, 110, ways[i])
            if (ways[i] === "again") core.tryAgain()
            if (ways[i] === "from") core.tryAgainFrom()
            if (ways[i] === "lower") {
                playerController.applyPlaybackFailure({ message: "Too fast.", details: { retry: { lower_quality: { max_bitrate_bps: 2000000 } } } })
                core.tryLowerQuality()
            }
            if (ways[i] === "subtitles") {
                core.chooseSubtitle(2)
                core.subtitleReloadTimer.triggered()
            }
            verify(core.busy !== "", ways[i])
            compare(core.refusedSeekTarget, -1, ways[i])
            verify(!core.seekNoticeTimer.running, ways[i])
            core.destroy()
            settle()
        }
    }

    // ---- the rest ----

    // A new playback clears "the page asked to stop".
    function test_a_later_playback_after_stop_here_still_shows_the_next_episode() {
        var core = opened(episode())
        playing(core, 10)
        core.stopHere()
        settle()
        compare(core.busy, "")
        apiClient.startPlayback("m1", "")           // a new playback on the page that stayed
        apiClient.answerPlay(episode({ session_id: "s3", stream_url: "/stream/direct/f9?sid=s3&session=tok3" }))
        settle()
        compare(playerController.sessionId, "s3")
        compare(core.busy, "starting")
        verify(!core.leaving)
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        playing(core, 22.5)
        verify(playerController.upNextPromptVisible)
        core.playNextNow()
        settle()
        compare(apiClient.last("startEpisodePlayback").args, ["show1", "e5"])
        compare(core.busy, "next", "Starting the next episode")
        verify(core.limitTimer.running, "and its minute runs")
    }

    // The first-tracks read stops with the playback.
    function test_the_first_tracks_read_stops_with_the_playback() {
        var core = opened(convertedFilm(), { firstTracksHlsMs: hour })
        playing(core, 100)
        core.seekTo(7080)
        apiClient.answerSeek()
        settle()
        verify(core.trackRefreshTimer.running, "started at the seek's reload")
        core.mpv.set("track-list", filmTracks)
        firstRead(core)
        core.mpv.play(0.3)
        core.mpv.reachEnd()
        tick(core)
        verify(core.finished)
        verify(!core.hasTrackChoice)
        verify(!core.trackRefreshTimer.running, "stopped when the playback ended")
        core.trackRefreshTimer.triggered()
        verify(!core.hasTrackChoice, "a finished film offers no track choice")
        compare(core.audioTracks.count, 0)
    }

    // The surface answers as mpv does with no file.
    function test_the_surface_answers_as_mpv_does_without_a_file() {
        var mpv = createTemporaryObject(mpvComponent, host)
        compare(mpv.getProperty("pause"), false, "an option: mpv always says it")
        compare(mpv.getProperty("aid"), "auto")
        compare(mpv.getProperty("sid"), "auto")
        var tracks = mpv.getProperty("track-list")
        compare(tracks.length, 0, "an empty list, not an error")
        verify(!Array.isArray(tracks))
        var runtime = ["time-pos", "playback-time", "percent-pos", "eof-reached", "video-params"]
        for (var i = 0; i < runtime.length; ++i) {
            compare(typeof mpv.getProperty(runtime[i]), "object", runtime[i] + " cannot be said without a file")
            verify(mpv.getProperty(runtime[i]) !== null, runtime[i])
        }
        mpv.set("track-list", filmTracks)
        mpv.play(4)
        mpv.set("eof-reached", false)
        mpv.commandAsync(["loadfile", "http://example.invalid/x", "replace"])
        compare(mpv.getProperty("track-list").length, 0, "a file opening has no tracks yet")
        compare(typeof mpv.getProperty("time-pos"), "object")
        compare(typeof mpv.getProperty("eof-reached"), "object")
        compare(mpv.getProperty("pause"), false)
    }

    // A reread that finds the same tracks touches no row.
    function test_a_reread_that_finds_the_same_tracks_touches_no_row() {
        var core = opened(directFilm(), { playerText: fakeText })
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        core.chooseAudio(2)
        var touched = { audio: 0, subtitle: 0 }
        var count = function(list, key) {
            var bump = function() { touched[key] += 1 }
            list.rowsInserted.connect(bump)
            list.rowsRemoved.connect(bump)
            list.dataChanged.connect(bump)
            list.modelReset.connect(bump)
            list.countChanged.connect(bump)
        }
        count(core.audioTracks, "audio")
        count(core.subtitleTracks, "subtitle")
        core.mpv.clearLog()
        core.trackRereadTimer.triggered()
        compare(touched.audio, 0, "no audio row touched")
        compare(touched.subtitle, 0, "no subtitle row touched")
        compare(core.audioIndex, 2, "the chosen rows are applied as today")
        compare(core.subtitleIndex, 1)
        compare(core.mpv.sets("aid"), [2], "the audio preference as today")
        compare(core.mpv.sets("sub-visibility"), [true], "the subtitle preference as today")
        verify(core.hasTrackChoice)
        core.mpv.set("track-list", filmTracks.concat([{ id: 3, type: "sub", lang: "fre" }]))
        core.trackRereadTimer.triggered()
        verify(touched.subtitle > 0, "a real change rewrites the list")
        compare(core.subtitleTracks.count, 4)
        compare(core.subtitleTracks.get(3).label, "FRE")
        var before = touched.audio
        core.mpv.set("track-list", [filmTracks[0], filmTracks[1],
                                    { id: 2, type: "audio", lang: "eng", title: "Director", "demux-channel-count": 2 },
                                    filmTracks[3], filmTracks[4], { id: 3, type: "sub", lang: "fre" }])
        core.trackRereadTimer.triggered()
        verify(touched.audio > before, "a changed title is a change")
        compare(core.audioTracks.get(2).label, "ENG • Director")
    }

    // The words of a row are made with its whole list.
    function test_a_rows_words_are_made_with_its_whole_list() {
        var core = opened(directFilm(), { playerText: fakeText })
        fakeText.given = []
        core.mpv.set("track-list", filmTracks)
        core.refreshTracks()
        var audio = fakeText.given.filter(function(g) { return g.label === "ENG • Commentary" })
        verify(audio.length > 0)
        verify(audio[0].rows !== null, "the list is given")
        compare(audio[0].rows.length, 3, "Auto and the two audio tracks")
        compare(audio[0].rows[0].trackId, "auto")
        compare(audio[0].rows[2].label, "ENG • Commentary")
        var sub = fakeText.given.filter(function(g) { return g.label === "SPA" })
        compare(sub[0].rows.length, 3, "Off and the two subtitle tracks")
        compare(sub[0].rows[0].trackId, "no")
        core.destroy()
        settle()

        init()
        var words = createTemporaryObject(textComponent, host)
        core = opened(directFilm(), { playerText: words })
        core.mpv.set("track-list", [{ id: 1, type: "video", selected: true },
                                    { id: 1, type: "audio", lang: "eng", "demux-channel-count": 2, selected: true },
                                    { id: 2, type: "audio", lang: "eng", "demux-channel-count": 2 }])
        core.refreshTracks()
        compare(core.audioTracks.count, 3)
        verify(core.audioTracks.get(1).words !== core.audioTracks.get(2).words,
               "two tracks never read the same: " + core.audioTracks.get(1).words)
    }

    // ---- The stand-in follows the C++ as it now is ----

    function test_double_goes_back_to_an_older_seeks_success_with_its_address() {
        begin(convertedFilm())
        playerController.updateLocalPosition(100)
        playerController.seek(300)
        var address300 = playerController.privateState().pendingStreamUrl
        playerController.seek(500)
        var seeks = apiClient.named("seekPlayback")
        apiClient.answerSeek(seeks[0].id)            // an older seek's success: kept
        compare(playerController.streamUrl.indexOf("ts=") < 0, true, "nothing loads for it yet")
        apiClient.failSeek("No.", seeks[1].id)       // the newest refused
        compare(playerController.position, 300, "back to the place the server really moved to")
        compare(playerController.streamUrl, address300, "with that seek's address")
        verify(!playerController.privateState().seekInFlight)
    }

    function test_double_ends_the_run_of_seeks_when_the_playback_is_gone() {
        begin(convertedFilm())
        playerController.updateLocalPosition(100)
        playerController.seek(300)
        var call = apiClient.last("seekPlayback")
        playerController.handlePlaybackSessionGone("s1")
        var kept = playerController.privateState()
        verify(!kept.seekInFlight, "nothing in flight")
        compare(kept.pendingStreamUrl, "", "nothing kept")
        compare(kept.seeksOut, 0)
        var url = playerController.streamUrl
        playerController.handleSeekCompleted("s1", 300)
        compare(playerController.streamUrl, url, "a later answer loads nothing")
        playerController.handleSeekFailed("s1", "No.", 300)
        compare(playerController.sessionError, "", "and changes nothing")
        compare(call.answered, false)
    }

    function test_double_keeps_the_reason_of_a_failed_playback_and_reports_nothing_after() {
        var states = ["error", "ended"]
        for (var i = 0; i < states.length; ++i) {
            init()
            begin(convertedFilm())
            playerController.updateLocalPosition(100)
            playerController.seek(300)
            // The page applies a poll's answer (onSessionPolled); here there is no page.
            playerController.applySessionPoll({ id: "s1", state: states[i],
                                                error: states[i] === "error" ? "The conversion stopped." : null })
            var reportsBefore = reports().length
            apiClient.failSeek("The server ended this playback.")
            if (states[i] === "error") {
                compare(playerController.sessionError, "The conversion stopped.", "the failure's own reason stays")
            }
            compare(reports().length, reportsBefore, states[i] + ": no forced report once the server is done")
        }
    }

    function test_double_keeps_a_failed_playback_failed_when_it_is_found_gone() {
        begin(convertedFilm())
        playerController.applySessionPoll({ id: "s1", state: "error", error: "The conversion stopped." })
        apiClient.sessionGone("s1")
        compare(playerController.sessionState, "error")
        verify(!playerController.active)
        compare(playerController.sessionId, "s1")
        compare(playerController.eventsNamed("session_gone").length, 1)
    }

    // The stand-in's last step: a playback found gone while a seek is out puts the clock back.
    function test_double_puts_the_clock_back_when_the_playback_is_found_gone_during_a_seek() {
        begin(convertedFilm())
        playerController.updateLocalPosition(100)
        playerController.seek(300)
        compare(playerController.position, 300)
        var url = playerController.streamUrl
        apiClient.clearCalls()
        apiClient.sessionGone("s1")                  // gone first, then the seek's own seekFailed
        compare(playerController.position, 100, "the clock back where the picture is")
        compare(playerController.streamUrl, url, "no address loaded")
        compare(reports().length, 0, "no report")
        compare(playerController.sessionState, "ended")
        playerController.endSession()
        compare(apiClient.last("endSession").args[1], 100, "Back tells the true place")

        // After an older seek's success: the place kept for a refused seek.
        init()
        begin(convertedFilm())
        playerController.updateLocalPosition(100)
        playerController.seek(300)
        playerController.seek(500)
        var seeks = apiClient.named("seekPlayback")
        apiClient.answerSeek(seeks[0].id)
        url = playerController.streamUrl
        apiClient.clearCalls()
        apiClient.sessionGone("s1")
        compare(playerController.position, 300, "the older seek's place, which the server reached")
        compare(playerController.streamUrl, url, "and still no address loaded")
        compare(reports().length, 0)
    }

    function test_back_after_a_seek_found_gone_tells_the_true_place() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(300)
        apiClient.sessionGone("s1")
        compare(core.ended, "stopped")
        apiClient.clearCalls()
        core.leave(fakeStack())
        compare(apiClient.last("endSession").args, ["s1", 100.5, 7080, "ended"])
    }

    // ---- At the limit the place wanted is kept for "Try again" ----

    function test_at_the_limit_the_place_wanted_is_kept_for_try_again() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.seekTo(4200)
        core.limitTimer.triggered()                  // 3540 never answers
        verify(core.noAnswer)
        compare(core.noAnswerOf, "seeking")
        compare(core.busy, "")
        compare(core.wantedTarget, 4200, "kept")
        compare(core.shownTarget, 4200)
        core.tryAgainAfterNoAnswer()
        compare(apiClient.last("retryLastPlaybackFrom").args, [3540], "the playback is asked for again from the clock")
        compare(core.busy, "again")
        compare(core.wantedTarget, 4200, "and the place wanted waits for its picture")
        apiClient.answerPlay(convertedFilm({ session_id: "s2", logical_start_seconds: 3540,
                                             stream_url: "/sessions/s2/master.m3u8?session=tok2" }))
        settle()
        compare(apiClient.sent("seekPlayback"), 1, "nothing before the new picture is there")
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "seeking")
        compare(apiClient.last("seekPlayback").args, ["s2", 4200], "then the place last asked for")
        compare(core.busyTarget, 4200)
    }

    function test_at_the_limit_of_a_start_the_place_wanted_is_kept_for_try_again() {
        var core = opened(directFilm())
        core.seekTo(500)
        core.limitTimer.triggered()
        compare(core.noAnswerOf, "starting")
        compare(core.wantedTarget, 500)
        core.tryAgainAfterNoAnswer()
        compare(apiClient.sent("retryLastPlayback"), 1)
        compare(core.wantedTarget, 500)
        apiClient.answerPlay(directFilm({ session_id: "s2", stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(core.mpv.lastSet("time-pos"), 500)
        compare(playerController.position, 500)
    }

    // ---- The server's own end is told after the limit ----

    function test_the_server_ending_the_playback_after_the_limit_is_told_as_stopped() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.seekTo(4200)
        core.limitTimer.triggered()
        compare(core.ended, "noAnswer")
        apiClient.pollSession("s1")
        apiClient.answerPoll({ state: "ended" })
        verify(!core.noAnswer)
        compare(core.noAnswerOf, "")
        compare(core.ended, "stopped", "Playback stopped, not No answer came")
        compare(core.wantedTarget, -1)
        core.destroy()
        settle()

        init()
        core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.limitTimer.triggered()
        apiClient.sessionGone("s1")
        verify(!core.noAnswer)
        compare(core.noAnswerOf, "")
        compare(core.ended, "stopped")
    }

    // ---- A place wanted that goes nowhere new is not sent ----

    function test_a_place_wanted_that_is_the_place_answered_is_not_asked_for_again() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.seekTo(core.shownTarget + 10)           // Right: 3550 kept
        core.seekTo(core.shownTarget - 10)           // Left: 3540, the seek out
        compare(core.wantedTarget, 3540)
        apiClient.answerSeek()
        compare(apiClient.sent("seekPlayback"), 1, "no second restart for the place just reached")
        compare(core.wantedTarget, -1)
        compare(core.busy, "seeking")
        verify(core.seekAnswered)
        compare(core.busyTarget, 3540)
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 3540.5)
        core.destroy()
        settle()

        // The same place refused: told, not asked for again at once.
        init()
        core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.seekTo(3550)
        core.seekTo(3540)
        apiClient.failSeek("No.")
        compare(apiClient.sent("seekPlayback"), 1)
        compare(core.busy, "")
        compare(core.refusedSeekTarget, 3540)
        compare(core.wantedTarget, -1)
        compare(playerController.position, 100.5)
    }

    function test_after_a_refusal_a_place_wanted_where_the_clock_is_goes_nowhere() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.seekTo(100.5)                           // back to where the picture is
        apiClient.failSeek("No.")
        compare(playerController.position, 100.5)
        compare(apiClient.sent("seekPlayback"), 1, "no restart to where the stream already plays")
        compare(core.busy, "")
        compare(core.wantedTarget, -1)
        compare(core.refusedSeekTarget, -1, "no notice: nothing the person still wants was refused")
        verify(!core.seekNoticeTimer.running)
        core.seekTo(3540)
        core.seekTo(100.9)                           // within half a second of the clock
        apiClient.failSeek("No.")
        compare(apiClient.sent("seekPlayback"), 2)
        compare(core.busy, "")
        compare(core.refusedSeekTarget, -1)
        core.seekTo(3540)
        core.seekTo(102)                             // further: it goes
        apiClient.failSeek("No.")
        compare(apiClient.sent("seekPlayback"), 4)
        compare(apiClient.last("seekPlayback").args, ["s1", 102])
        compare(core.busy, "seeking")
    }

    // ---- A new request of the person's clears the last refusal's notice ----

    function test_a_new_request_clears_the_last_refusals_notice() {
        var core = opened(convertedFilm({ segments: [{ id: "intro9", segment_type: "intro", start_seconds: 3600, end_seconds: 3650 }] }))
        playing(core, 100)
        core.seekTo(3540)
        apiClient.failSeek("No.")
        compare(core.refusedSeekTarget, 3540)
        core.seekTo(4200)                            // a new request, elsewhere
        compare(core.busy, "seeking")
        compare(core.ended, "")
        compare(core.refusedSeekTarget, -1, "not told beside the new move")
        verify(!core.seekNoticeTimer.running)
        apiClient.failSeek("No.")
        compare(core.refusedSeekTarget, 4200)
        core.seekTo(3610)
        apiClient.failSeek("No.")
        compare(core.refusedSeekTarget, 3610)
        playerController.updateLocalPosition(3605)   // the intro is offered
        compare(playerController.activeSkipLabel, "Skip Intro")
        core.skipActiveSegment()
        compare(core.busy, "seeking")
        compare(core.refusedSeekTarget, -1, "a Skip is a new request too")
    }

    // ---- A Skip kept while a seek is out, whose seek is refused ----

    function test_a_kept_skip_whose_seek_out_is_refused_goes_to_the_parts_end() {
        var core = opened(convertedFilm({ segments: [{ id: "intro9", segment_type: "intro", start_seconds: 3600, end_seconds: 3650 }] }))
        playing(core, 100)
        core.seekTo(3610)
        core.skipActiveSegment()
        compare(core.wantedTarget, 3650)
        verify(core.wantedSkip)
        apiClient.failSeek("No.")                    // 3610 refused: the clock back at 100.5
        compare(apiClient.last("seekPlayback").args, ["s1", 3650], "a plain seek to the part's end")
        compare(core.busy, "seeking")
        compare(core.busyTarget, 3650)
        compare(core.refusedSeekTarget, -1)
        apiClient.answerSeek()
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 3650.5)
    }

    // The answer of the seek out, and the place wanted refused inside the call.
    function test_the_place_wanted_refused_inside_the_call_after_the_answer() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.seekTo(4200)
        apiClient.refuseSeeksAtOnce = "Signed out."
        apiClient.answerSeek()                       // 3540 worked; 4200 refused inside the call
        compare(core.refusedSeekTarget, 4200, "the place the person asked for and did not get")
        compare(playerController.position, 3540, "the clock where the server moved")
        settle()
        compare(core.busy, "seeking", "the answered seek's picture loads")
        compare(core.busyTarget, 3540)
        verify(core.seekAnswered)
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 3540.5)
        compare(core.refusedSeekTarget, 4200, "the reload is no new request of the person's")
    }

    // ---- The picture follows the logic's place after every call into it ----

    function test_a_seek_into_a_part_skipped_by_itself_moves_the_picture_to_its_end() {
        var core = opened(directFilm({ segments: [{ id: "i1", segment_type: "intro", start_seconds: 60, end_seconds: 90 }],
                                       playback_preferences: { skip_intro_behavior: "auto" } }))
        playing(core, 10)
        core.mpv.clearLog()
        apiClient.clearCalls()
        core.seekTo(70)                              // the scrubber, inside the intro
        compare(playerController.position, 90, "the logic skipped on by itself")
        compare(core.mpv.sets("time-pos"), [70, 90], "and the picture follows it")
        compare(reports("segment_skip").length, 1)
        compare(core.shownTarget, 90)
        playing(core, 90)
        compare(playerController.position, 90.5)
    }

    function test_k1_on_a_film_whose_beginning_is_skipped_by_itself_moves_the_picture_there() {
        var core = opened(directFilm({ duration_seconds: 7080, logical_start_seconds: 4318,
                                       segments: [{ id: "i0", segment_type: "intro", start_seconds: 0, end_seconds: 60 }],
                                       playback_preferences: { skip_intro_behavior: "auto" } }))
        core.mpv.play(119.97)                        // a file of two minutes, at its end
        core.mpv.reachEnd()
        tick(core)
        compare(playerController.position, 60, "the logic skipped its intro")
        compare(core.mpv.sets("time-pos"), [0, 60], "and the picture is sent there")
        compare(core.busy, "starting")
        core.mpv.set("eof-reached", false)
        playTo(core, 60.4)
        playTo(core, 60.9)
        compare(core.busy, "")
        compare(playerController.position, 60.9, "the intro is not played")
    }

    function test_the_resume_timers_place_inside_a_part_skipped_by_itself_moves_the_picture() {
        var core = opened(directFilm({ logical_start_seconds: 4318,
                                       segments: [{ id: "i0", segment_type: "intro", start_seconds: 0, end_seconds: 60 }],
                                       playback_preferences: { skip_intro_behavior: "auto" } }))
        playing(core, 5)                             // mpv never gets to the start
        core.resumeTimer.triggered()
        playing(core, 6)
        core.mpv.clearLog()
        core.resumeTimer.triggered()                 // the picture's place, inside the intro
        compare(playerController.position, 60)
        compare(core.mpv.sets("time-pos"), [60])
    }

    // ---- A start whose first read is the end ----

    function test_a_start_whose_first_read_is_the_end_is_no_longer_starting() {
        var core = opened(episode({ logical_start_seconds: 25,
                                    segments: [{ id: "c1", segment_type: "credits", start_seconds: 22, end_seconds: 31.5 }],
                                    playback_preferences: { skip_credits_behavior: "auto" } }))
        core.mpv.play(29.97)
        core.mpv.reachEnd()
        tick(core)                                   // the first usable read is the end
        compare(core.busy, "", "the last picture is there")
        verify(!core.limitTimer.running)
        verify(core.countdownTimer.running, "the end is held for the countdown")
        verify(!core.finished)
        tick(core)
        tick(core)
        compare(core.busy, "")
    }

    // ---- A file under one read, replayed between reads ----

    function test_after_k1_four_watches_that_still_show_the_end_are_the_end() {
        var core = opened(directFilm({ duration_seconds: 7080, logical_start_seconds: 4318 }))
        core.mpv.play(0.38)
        core.mpv.reachEnd()
        tick(core)                                   // K1
        verify(!core.finished)
        tick(core)
        core.watchTimer.triggered()
        tick(core)
        verify(!core.finished, "three are not yet the end")
        core.watchTimer.triggered()
        verify(core.finished, "the fourth is")
        compare(core.ended, "finished")
        compare(core.busy, "")
        verify(!core.noAnswer)
        compare(core.mpv.sets("time-pos"), [0])
    }

    // ---- Rules no test held ----

    function test_a_start_some_seconds_short_of_the_length_with_an_end_read_is_k1() {
        var core = opened(directFilm({ duration_seconds: 30, logical_start_seconds: 25 }))
        core.mpv.play(19.97)                         // a file of 20 s
        core.mpv.reachEnd()
        tick(core)
        verify(!core.finished)
        compare(core.mpv.sets("time-pos"), [0])
        compare(playerController.position, 0)
    }

    function test_after_k1_the_end_time_of_a_short_file_is_not_fed() {
        var core = opened(directFilm({ duration_seconds: 7080, logical_start_seconds: 4318 }))
        core.mpv.play(3)                             // K1 on a 3 s file
        core.mpv.reachEnd()
        tick(core)
        core.mpv.set("eof-reached", false)
        tick(core)
        compare(playerController.position, 0, "the end of a 3 s file is not its beginning")
        playTo(core, 0.2)
        compare(playerController.position, 0.2)
    }

    function test_the_thrown_away_read_copies_no_pause() {
        begin(directFilm())
        var core = make()
        settle()
        core.mpv.set("pause", true)                  // the file mpv is leaving
        core.mpv.play(10)
        firstRead(core)
        verify(!playerController.paused)
        tick(core)
        verify(playerController.paused, "the next read is the new file's")
    }

    function test_a_time_on_the_thrown_away_read_reaches_the_runner() {
        begin(directFilm())
        var core = make()
        settle()
        var count = 0
        core.positionRead.connect(function() { count += 1 })
        firstRead(core)
        compare(count, 0, "no time, nothing told")
        core.loadCurrentStream("again")
        core.mpv.play(0)
        firstRead(core)
        compare(count, 1, "a time on the thrown read is told")
        compare(playerController.position, 0)
    }

    // ---- T2: the surface is watched every 100 ms while a picture is awaited ----

    function test_a_watch_feeds_nothing_and_ends_the_wait() {
        var bare = createTemporaryObject(coreComponent, host)
        compare(bare.watchMs, 100)
        compare(bare.readMs, 500)
        bare.destroy()
        settle()
        begin(directFilm())
        var core = make()
        settle()
        verify(core.watchTimer.running, "a load: a picture is awaited")
        compare(core.watchTimer.interval, hour, "held by the test")
        var count = 0
        core.positionRead.connect(function() { count += 1 })
        core.mpv.play(10)
        core.watchTimer.triggered()                  // the first watch after a load is thrown away
        core.mpv.play(10.1)
        core.watchTimer.triggered()
        compare(core.busy, "starting", "one watch counted")
        core.mpv.play(10.2)
        core.watchTimer.triggered()
        compare(core.busy, "", "the picture moves")
        compare(count, 0, "a watch tells the runner nothing")
        compare(playerController.position, 0, "nor feeds the logic")
        verify(!core.watchTimer.running, "nothing awaited")
        tick(core)
        compare(count, 1)
        compare(playerController.position, 10.2)
    }

    function test_while_a_picture_is_awaited_the_surface_is_watched_every_tenth_of_a_second() {
        begin(directFilm())
        var core = make({ readMs: 500, watchMs: 100 })
        settle()
        var count = 0
        core.positionRead.connect(function() { count += 1 })
        core.mpv.play(5)                             // a picture that stands
        wait(1200)
        compare(core.busy, "starting")
        verify(count <= 3, "the logic is fed at most every 500 ms: " + count)
        core.mpv.drop("time-pos")                    // the file has no time yet
        wait(250)
        var t = 0
        core.mpv.play(0)
        var t0 = Date.now()
        while (core.busy !== "" && Date.now() - t0 < 2000) {
            wait(20)
            t += 0.02
            core.mpv.play(t)
        }
        var took = Date.now() - t0
        compare(core.busy, "")
        verify(took < 400, "the disc leaves soon after the picture moves: " + took + " ms")
        verify(!core.watchTimer.running, "then only the reads every 500 ms")
        verify(core.positionTimer.running)
        compare(core.positionTimer.interval, 500)
    }

    // ---- mpv refuses a seek while it holds no file ----

    function test_the_surface_refuses_a_seek_while_it_holds_no_file() {
        var mpv = createTemporaryObject(mpvComponent, host)
        mpv.setPropertyAsync("time-pos", 10)
        compare(mpv.sets("time-pos"), [], "no file")
        compare(mpv.refusedSets("time-pos"), [10])
        mpv.commandAsync(["loadfile", "http://192.168.1.20:44301/f", "replace"])
        mpv.setPropertyAsync("time-pos", 20)
        compare(mpv.sets("time-pos"), [], "the file is opening")
        mpv.play(0)
        mpv.setPropertyAsync("time-pos", 30)
        compare(mpv.sets("time-pos"), [30], "open")
        compare(mpv.lastSet("time-pos"), 30)
        mpv.commandAsync(["stop"])
        mpv.setPropertyAsync("time-pos", 40)
        compare(mpv.sets("time-pos"), [30])
        compare(mpv.refusedSets("time-pos"), [10, 20, 40])
        compare(mpv.log.filter(function(entry) { return entry.kind === "set" && entry.name === "time-pos" }).length, 4,
                "every set is noted")
    }

    // ---- K-A: a kept place belongs to the playback it was pressed for ----

    // While the next episode starts the logic holds no playback, so a seek counts from
    // nothing and is not kept.
    function test_a_seek_while_the_next_episode_starts_with_no_playback_is_not_kept() {
        var core = opened(episode())
        playing(core, 22.5)
        verify(playerController.upNextPromptVisible)
        core.playNextNow()
        compare(core.busy, "next")
        compare(playerController.sessionId, "")
        core.mpv.clearLog()
        apiClient.clearCalls()
        core.seekTo(0)                               // Left, from the reset clock
        core.skipActiveSegment()
        compare(core.wantedTarget, -1, "nothing to count from: nothing kept")
        compare(core.shownTarget, -1)
        compare(core.mpv.log.length, 0)
        compare(apiClient.calls.length, 0)
        apiClient.answerPlay(nextEpisode({ duration_seconds: 1500, logical_start_seconds: 600 }))
        settle()
        compare(core.wantedTarget, -1)
        firstRead(core)
        playTo(core, 600)
        playTo(core, 600.5)
        compare(core.busy, "")
        compare(core.mpv.sets("time-pos"), [], "the next episode is not moved off its saved place")
        compare(playerController.position, 600.5)
    }

    function test_a_kept_place_never_crosses_to_another_playback() {
        // A place kept at the limit, and another playback begins without "Try again".
        var core = opened(directFilm())
        core.seekTo(500)
        core.limitTimer.triggered()
        compare(core.wantedTarget, 500)
        playerController.beginPlayback(directFilm({ session_id: "s2", stream_url: "/stream/direct/f2?sid=s2&session=tok2" }))
        compare(core.wantedTarget, -1, "the place was kept for the playback before")
        compare(core.shownTarget, -1)
        settle()
        firstRead(core)
        core.mpv.clearLog()
        playing(core, 0)
        compare(core.busy, "")
        compare(core.mpv.sets("time-pos"), [])
        core.destroy()
        settle()

        // "Try again" carries it to the playback it starts, and only to that one.
        init()
        core = opened(directFilm())
        core.seekTo(500)
        core.limitTimer.triggered()
        core.tryAgainAfterNoAnswer()
        apiClient.answerPlay(directFilm({ session_id: "s2", stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        compare(core.wantedTarget, 500, "carried to the playback Try again started")
        playerController.beginPlayback(directFilm({ session_id: "s3", stream_url: "/stream/direct/f3?sid=s3&session=tok3" }))
        compare(core.wantedTarget, -1, "not to the one after")
        settle()
        firstRead(core)
        core.mpv.clearLog()
        playing(core, 0)
        compare(core.busy, "")
        compare(core.mpv.sets("time-pos"), [])
    }

    // ---- O1 with the playback held, for each busy state that waits for a load ----

    function test_a_seek_while_the_next_episode_opens_with_its_playback_held_is_kept() {
        var core = opened(episode())
        playing(core, 22.5)
        core.playNextNow()
        apiClient.answerPlay(nextEpisode())
        settle()
        compare(core.busy, "next")
        compare(playerController.sessionId, "s2")
        core.mpv.clearLog()
        core.seekTo(12)
        compare(core.mpv.log.length, 0, "nothing is asked of the surface")
        compare(playerController.eventsNamed("seek_applied").length, 0, "nor of the logic")
        compare(core.wantedTarget, 12)
        compare(core.shownTarget, 12)
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(core.mpv.sets("time-pos"), [12], "it goes once the picture is there")
        compare(playerController.position, 12)
    }

    function test_a_seek_while_subtitles_restart_with_the_playback_held_is_kept() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.requestSubtitleReload("user-switch")
        core.subtitleReloadTimer.triggered()
        compare(core.busy, "subtitles")
        apiClient.answerPlay(convertedFilm({ session_id: "s2", logical_start_seconds: 100.5,
                                             stream_url: "/sessions/s2/master.m3u8?session=tok2" }))
        settle()
        compare(playerController.sessionId, "s2")
        apiClient.clearCalls()
        core.seekTo(300)
        compare(apiClient.calls.length, 0, "the server is asked nothing yet")
        compare(core.wantedTarget, 300)
        compare(core.busy, "subtitles")
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "seeking")
        compare(apiClient.last("seekPlayback").args, ["s2", 300])
    }

    function test_a_seek_while_a_lower_quality_starts_with_the_playback_held_is_kept() {
        var core = opened(directFilm())
        playing(core, 100)
        apiClient.failPlay({ message: "Too fast.", details: { retry: { lower_quality: { max_bitrate_bps: 2000000 } } } })
        verify(playerController.lowerQualityRetryAvailable)
        core.tryLowerQuality()
        compare(core.busy, "lower")
        apiClient.answerPlay(directFilm({ session_id: "s2", logical_start_seconds: 100.5,
                                          stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        core.mpv.clearLog()
        core.seekTo(50)
        compare(core.mpv.log.length, 0)
        compare(core.wantedTarget, 50)
        firstRead(core)
        playing(core, 100.5)
        compare(core.busy, "")
        compare(core.mpv.lastSet("time-pos"), 50)
        compare(playerController.position, 50)
    }

    function test_a_place_kept_goes_when_the_person_pauses_as_the_film_opens() {
        var core = opened(directFilm())
        core.seekTo(500)
        core.mpv.play(0)
        pauseFromOutside(core, true)
        compare(core.busy, "", "a time read while paused is the picture there")
        compare(core.mpv.lastSet("time-pos"), 500, "the place kept goes")
        compare(playerController.position, 500)
        compare(core.wantedTarget, -1)
    }

    // A seek kept during "next" is a new request of the person's.
    function test_a_seek_kept_while_the_next_episode_opens_clears_a_refusals_notice() {
        var core = opened(episode())
        playing(core, 22.5)
        core.playNextNow()
        apiClient.answerPlay(nextEpisode())
        settle()
        compare(core.busy, "next")
        // A notice still shown: the doubles have no road that leaves one here, so it is set.
        core.refusedSeekTarget = 20
        core.seekNoticeTimer.restart()
        core.seekTo(12)
        compare(core.wantedTarget, 12)
        compare(core.refusedSeekTarget, -1, "not told beside the new request")
        verify(!core.seekNoticeTimer.running)
    }

    // ---- K-B: while a place is kept on a stream the server restarts, the logic is fed nothing ----

    // After the limit of a hung start with a place kept, reads of a
    // still picture inside a part that skips by itself ask nothing, and the place goes first.
    function test_a_place_kept_at_a_hung_starts_limit_goes_before_the_logics_own_skip() {
        var info = { segments: [{ id: "i1", segment_type: "intro", start_seconds: 1, end_seconds: 60 }],
                     playback_preferences: { skip_intro_behavior: "auto" } }
        var core = opened(convertedFilm(info))
        core.seekTo(100)
        compare(core.wantedTarget, 100)
        core.limitTimer.triggered()
        verify(core.noAnswer)
        compare(core.busy, "")
        compare(core.wantedTarget, 100)
        playTo(core, 1.2)                            // a time inside the intro, the picture still
        tick(core)
        tick(core)
        compare(seekPlaces(), [], "nothing is asked while the place is kept")
        verify(core.noAnswer, "\"No answer\" stays")
        compare(core.busy, "")
        compare(core.wantedTarget, 100)
        compare(playerController.position, 0, "the logic is fed nothing")
        playTo(core, 1.7)                            // the picture comes by itself
        compare(seekPlaces(), [100], "one seek, to the place")
        verify(!core.noAnswer)
        compare(core.busy, "seeking")
        compare(core.busyTarget, 100)
        apiClient.answerSeek()
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 100.5)
        compare(seekPlaces(), [100])
        compare(reports("segment_skip").length, 0, "no report of a skip")
        compare(playerController.eventsNamed("segment_skip_requested").length, 0)
        core.destroy()
        settle()

        // "Try again" there carries the place, as before.
        init()
        core = opened(convertedFilm(info))
        core.seekTo(100)
        core.limitTimer.triggered()
        playTo(core, 1.2)
        tick(core)
        compare(seekPlaces(), [])
        verify(core.noAnswer)
        core.tryAgainAfterNoAnswer()
        compare(core.busy, "again")
        compare(core.wantedTarget, 100)
        verify(core.wantedCarried)
        compare(apiClient.sent("retryLastPlayback"), 1)
        apiClient.answerPlay(convertedFilm(Object.assign({ session_id: "s2", stream_url: "/sessions/s2/master.m3u8?session=tok2" }, info)))
        settle()
        compare(playerController.sessionId, "s2")
        compare(core.wantedTarget, 100)
        firstRead(core)
        playTo(core, 1.2)
        compare(seekPlaces(), [], "nothing is fed while the carried place is kept")
        playTo(core, 1.7)
        compare(seekPlaces(), [100])
        compare(apiClient.last("seekPlayback").args, ["s2", 100])
        compare(playerController.eventsNamed("segment_skip_requested").length, 0)
    }

    // ---- K-C: after the limit a place is kept only while "No answer" shows ----

    // The hung start's picture comes by itself.
    function test_a_place_kept_at_the_limit_goes_when_the_hung_start_comes_by_itself() {
        var core = opened(directFilm())
        core.seekTo(500)
        core.limitTimer.triggered()
        compare(core.ended, "noAnswer")
        playing(core, 0)
        compare(core.ended, "")
        compare(core.busy, "")
        compare(core.wantedTarget, -1, "nothing kept with nothing busy")
        compare(core.mpv.lastSet("time-pos"), 500, "the place goes as when a film finishes opening")
        compare(playerController.position, 500)
        playing(core, 500)
        compare(core.shownTarget, -1)
        compare(playerController.position, 500.5)
        core.destroy()
        settle()

        init()
        core = opened(convertedFilm())
        core.seekTo(3540)
        core.limitTimer.triggered()
        playing(core, 0)
        compare(core.ended, "")
        compare(core.busy, "seeking")
        compare(apiClient.sent("seekPlayback"), 1)
        compare(apiClient.last("seekPlayback").args, ["s1", 3540])
        compare(core.wantedTarget, -1)
        compare(core.shownTarget, 3540)
        apiClient.answerSeek()
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 3540.5)
    }

    // The late answer of a hung seek is that seek's answer.
    function test_the_late_answer_of_a_hung_seek_sends_the_place_kept() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.seekTo(4200)
        core.limitTimer.triggered()
        compare(core.ended, "noAnswer")
        apiClient.answerSeek()                       // 3540, after the limit
        compare(core.ended, "")
        compare(core.busy, "seeking")
        compare(apiClient.sent("seekPlayback"), 2)
        compare(apiClient.last("seekPlayback").args, ["s1", 4200])
        compare(core.busyTarget, 4200)
        compare(core.wantedTarget, -1)
        settle()
        firstRead(core)
        playing(core, 0)                             // 3540's picture: not this seek's end
        compare(core.busy, "seeking")
        apiClient.answerSeek()
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 4200.5)
        core.destroy()
        settle()

        // A late refusal is that seek's answer too.
        init()
        core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.seekTo(4200)
        core.limitTimer.triggered()
        apiClient.failSeek("No.")
        compare(core.ended, "")
        compare(core.busy, "seeking")
        compare(apiClient.last("seekPlayback").args, ["s1", 4200])
        compare(core.refusedSeekTarget, -1, "a place no longer wanted is not told as refused")
    }

    // ---- K-D: a kept place where the clock already is goes nowhere ----

    function test_a_kept_place_where_the_clock_already_is_is_not_sent() {
        var core = opened(convertedFilm({ logical_start_seconds: 3540 }))
        core.seekTo(3550)
        core.seekTo(3540)                            // Right, then Left back to where it opens
        playing(core, 0)
        compare(core.busy, "")
        compare(apiClient.sent("seekPlayback"), 0, "no restart of the stream for nothing")
        compare(core.wantedTarget, -1)
        compare(core.shownTarget, -1)
        // The read that found the picture there fed nothing, as a place was kept.
        compare(playerController.position, 3540)
        playTo(core, 1)
        compare(playerController.position, 3541)
        core.destroy()
        settle()

        init()
        core = opened(directFilm({ logical_start_seconds: 300 }))
        core.seekTo(310)
        core.seekTo(300)
        playTo(core, 300)
        playTo(core, 300.4)
        compare(core.busy, "")
        compare(core.mpv.sets("time-pos"), [])
        compare(playerController.position, 300.4)
    }

    // ---- How far the logic's place lies before the picture follows it, and the watch of an
    // answered seek's picture ----

    function test_a_seek_a_second_before_a_parts_end_skipped_by_itself_moves_the_picture() {
        var core = opened(directFilm({ segments: [{ id: "i1", segment_type: "intro", start_seconds: 60, end_seconds: 90 }],
                                       playback_preferences: { skip_intro_behavior: "auto" } }))
        playing(core, 10)
        core.mpv.clearLog()
        core.seekTo(89)
        compare(playerController.position, 90)
        compare(core.mpv.sets("time-pos"), [89, 90], "a second is still the logic's own move")
    }

    function test_an_answered_seeks_new_picture_is_watched() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        verify(!core.watchTimer.running, "no picture is awaited while the seek is out")
        apiClient.answerSeek()
        settle()
        firstRead(core)
        verify(!core.freshLoad)
        verify(core.watchTimer.running, "the new picture is watched")
        core.mpv.play(0)
        core.watchTimer.triggered()
        core.mpv.play(0.1)
        core.watchTimer.triggered()
        compare(core.busy, "", "and the busy state goes at a watch")
    }

    // ---- T-A: both timers count afresh from a load ----

    function test_after_a_load_the_first_watch_and_read_wait_their_periods() {
        begin(directFilm())
        var core = make({ readMs: 500, watchMs: 100 })
        settle()
        playing(core, 10)
        var events = []
        core.positionTimer.triggered.connect(function() { events.push({ read: true, at: Date.now() }) })
        core.watchTimer.triggered.connect(function() { events.push({ read: false, at: Date.now() }) })
        for (var trial = 0; trial < 3; ++trial) {
            core.readMs = 500 + trial                // the read's count starts now
            wait(450)
            events = []
            var t0 = Date.now()
            core.loadCurrentStream("again")
            core.mpv.play(20 + trial)
            tryVerify(function() { return events.length >= 2 && events.filter(function(e) { return e.read }).length >= 1 }, 2000)
            var first = events[0].at - t0
            var second = events[1].at - events[0].at
            var readAt = events.filter(function(e) { return e.read })[0].at - t0
            verify(first >= 75, "the first watch comes a watch period after the load: " + first + " ms")
            verify(second >= 75, "the next a watch period after the thrown one: " + second + " ms")
            verify(readAt >= 450, "the first read a read period after the load: " + readAt + " ms")
        }
    }

    // mpv carries out the reload's commands a moment after the thrown-away read.
    function test_an_old_streams_end_just_after_the_thrown_read_is_not_the_films() {
        var core = opened(convertedEpisode({ up_next: {} }))
        playing(core, 10)
        core.seekTo(25)
        core.mpv.holdCommands = true
        core.mpv.play(29.9)
        core.mpv.reachEnd()                          // the old stream ran out while the seek was out
        core.watchMs = 400
        core.readMs = 1000                           // the read's count starts now
        wait(800)
        apiClient.answerSeek()
        settle()
        verify(core.freshLoad, "the reload was given to the surface")
        tryVerify(function() { return !core.freshLoad }, 2000)
        wait(300)
        core.mpv.carryOut()                          // mpv leaves the old file
        wait(300)
        verify(!core.finished, "not told Finished")
        compare(core.ended, "")
        compare(core.busy, "seeking")
        core.readMs = hour
        core.watchMs = hour
        core.mpv.play(0)
        tick(core)
        core.mpv.play(0.5)
        tick(core)
        compare(core.busy, "")
        compare(playerController.position, 25.5)
        verify(!core.finished)
    }

    // ---- After the limit: Try again only beside a playback held (J), the carry (A), the end (B) ----

    // J: with no playback held, the start that hung is still out, and a second one could stand
    // beside it.
    function test_no_answer_with_no_playback_held_offers_no_try_again() {
        var core = opened(directFilm())
        core.limitTimer.triggered()
        verify(core.noAnswerRetry, "a playback is held: Try again is offered")
        core.tryAgainAfterNoAnswer()
        compare(playerController.sessionId, "")
        core.limitTimer.triggered()                  // the retry's own start is not answered either
        compare(core.ended, "noAnswer")
        verify(!core.noAnswerRetry, "no playback is held")
        core.tryAgainAfterNoAnswer()
        compare(apiClient.sent("retryLastPlayback"), 1, "no second start beside the first")
        compare(apiClient.sent("retryLastPlaybackFrom"), 0)
        compare(core.busy, "")
        compare(core.ended, "noAnswer")
        // Its answer comes late: the playback begins as any other.
        apiClient.answerPlay(directFilm({ session_id: "s2", stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        compare(core.ended, "")
        compare(core.busy, "starting")
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 0.5)
        core.destroy()
        settle()

        // The next episode's start, the same.
        init()
        core = opened(episode())
        playing(core, 22.5)
        core.playNextNow()
        settle()                                     // the turn after the reset passes long before the limit
        compare(core.busy, "next")
        compare(playerController.sessionId, "")
        core.limitTimer.triggered()
        compare(core.noAnswerOf, "next")
        verify(!core.noAnswerRetry)
        apiClient.clearCalls()
        core.tryAgainAfterNoAnswer()
        compare(apiClient.calls.length, 0, "nothing is asked again")
        compare(core.ended, "noAnswer")
        apiClient.answerPlay(nextEpisode())
        settle()
        compare(core.ended, "")
        compare(core.busy, "starting")
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
    }

    // A: the place Try again carries outlives a limit reached before the retry's playback is held.
    function test_a_place_try_again_carries_outlives_a_limit_before_its_playback_is_held() {
        var core = opened(directFilm())
        core.seekTo(500)
        core.limitTimer.triggered()
        core.tryAgainAfterNoAnswer()
        core.limitTimer.triggered()
        compare(core.ended, "noAnswer")
        compare(core.wantedTarget, 500)
        verify(core.wantedCarried, "still carried to the playback the retry starts")
        apiClient.answerPlay(directFilm({ session_id: "s2", stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        compare(core.ended, "")
        compare(core.busy, "starting")
        compare(core.wantedTarget, 500)
        verify(!core.wantedCarried, "it belongs to that playback now")
        firstRead(core)
        core.mpv.clearLog()
        playing(core, 0)
        compare(core.busy, "")
        compare(core.mpv.sets("time-pos"), [500], "it goes once that playback's picture is there")
        compare(playerController.position, 500)
        core.destroy()
        settle()

        // To that one playback only.
        init()
        core = opened(directFilm())
        core.seekTo(500)
        core.limitTimer.triggered()
        core.tryAgainAfterNoAnswer()
        core.limitTimer.triggered()
        apiClient.answerPlay(directFilm({ session_id: "s2", stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        compare(core.wantedTarget, 500)
        playerController.beginPlayback(directFilm({ session_id: "s3", stream_url: "/stream/direct/f3?sid=s3&session=tok3" }))
        compare(core.wantedTarget, -1, "not to the one after")
        core.destroy()
        settle()

        // A converted film after a hung seek.
        init()
        core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.seekTo(4200)
        core.limitTimer.triggered()
        core.tryAgainAfterNoAnswer()
        compare(apiClient.last("retryLastPlaybackFrom").args, [3540])
        core.limitTimer.triggered()
        apiClient.answerPlay(convertedFilm({ session_id: "s2", logical_start_seconds: 3540,
                                             stream_url: "/sessions/s2/master.m3u8?session=tok2" }))
        settle()
        compare(apiClient.named("seekPlayback").filter(function(call) { return call.args[0] === "s2" }).length, 0,
                "nothing before the new picture is there")
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "seeking")
        compare(apiClient.last("seekPlayback").args, ["s2", 4200])
    }

    // B: after the limit, a hung start whose first usable read is the end.
    function test_a_hung_start_whose_first_read_is_the_end_after_the_limit() {
        // With a place kept it goes, as without the limit: the film is not told finished.
        var core = opened(directFilm({ logical_start_seconds: 7079 }))
        core.seekTo(3000)
        core.limitTimer.triggered()
        compare(core.ended, "noAnswer")
        core.mpv.play(7079.9)
        core.mpv.reachEnd()
        tick(core)
        verify(!core.finished, "the person asked to go back")
        compare(apiClient.sent("endSession"), 0, "not told ended")
        compare(core.ended, "")
        verify(!core.noAnswer)
        compare(core.mpv.lastSet("time-pos"), 3000)
        compare(playerController.position, 3000)
        core.destroy()
        settle()

        init()
        core = opened(convertedFilm({ logical_start_seconds: 7078 }))
        core.seekTo(3000)
        core.limitTimer.triggered()
        core.mpv.play(1.9)
        core.mpv.reachEnd()
        tick(core)
        verify(!core.finished)
        compare(core.ended, "")
        compare(core.busy, "seeking")
        compare(apiClient.last("seekPlayback").args, ["s1", 3000])
        core.destroy()
        settle()

        // With nothing kept the end is the end, and "No answer" goes with it.
        init()
        core = opened(directFilm({ logical_start_seconds: 7079 }))
        core.limitTimer.triggered()
        core.mpv.play(7079.9)
        core.mpv.reachEnd()
        tick(core)
        verify(core.finished)
        verify(!core.noAnswer)
        compare(core.noAnswerOf, "")
        compare(core.ended, "finished", "never No answer over a film that has ended")
    }

    // ---- More rules no test held ----

    function test_only_the_newest_seeks_late_answer_of_a_hung_run_sends_the_place_kept() {
        var core = opened(convertedFilm({ segments: [{ id: "c1", segment_type: "credits", start_seconds: 3500, end_seconds: 3600 }],
                                          playback_preferences: { skip_credits_behavior: "auto" } }))
        playing(core, 100)
        core.seekTo(3540)                            // in credits skipped by itself: the logic seeks on
        compare(apiClient.named("seekPlayback").map(function(call) { return call.args[1] }), [3540, 3600])
        core.seekTo(4200)
        core.limitTimer.triggered()
        var ids = apiClient.named("seekPlayback").map(function(call) { return call.id })
        apiClient.answerSeek(ids[0])                 // the older seek's late answer
        compare(core.ended, "noAnswer")
        compare(core.busy, "")
        compare(apiClient.sent("seekPlayback"), 2, "nothing sent while the newest is still out")
        compare(core.wantedTarget, 4200)
        // An answer for another playback does nothing.
        apiClient.seekCompleted("s9", 3600)
        compare(core.ended, "noAnswer")
        compare(core.busy, "")
        compare(apiClient.sent("seekPlayback"), 2)
        apiClient.answerSeek(ids[1])
        compare(core.busy, "seeking")
        compare(apiClient.last("seekPlayback").args, ["s1", 4200])
    }

    function test_at_a_seeks_answer_a_place_kept_near_the_clock_is_dropped_and_one_farther_is_sent() {
        var core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.seekTo(3540.3)
        apiClient.answerSeek()
        compare(apiClient.sent("seekPlayback"), 1, "no restart for a place where the clock is")
        compare(core.wantedTarget, -1)
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 3540.5)
        core.destroy()
        settle()

        init()
        core = opened(convertedFilm())
        playing(core, 100)
        core.seekTo(3540)
        core.seekTo(3542)
        apiClient.answerSeek()
        compare(apiClient.sent("seekPlayback"), 2, "two seconds away is still the person's place")
        compare(apiClient.last("seekPlayback").args, ["s1", 3542])
    }

    function test_the_carry_ends_with_its_busy_state() {
        var core = opened(directFilm())
        core.seekTo(500)
        core.limitTimer.triggered()
        core.tryAgainAfterNoAnswer()
        verify(core.wantedCarried)
        apiClient.failPlay({ message: "The server could not start this." })
        compare(core.ended, "failed")
        verify(!core.wantedCarried, "the retry's failure ends it")
        compare(core.wantedTarget, -1)
        core.destroy()
        settle()

        // A new busy state ends it too. The page offers no road to this one while a retry is
        // out; the call stands for any busy state begun.
        init()
        core = opened(directFilm())
        core.seekTo(500)
        core.limitTimer.triggered()
        core.tryAgainAfterNoAnswer()
        verify(core.wantedCarried)
        core.tryAgain()
        verify(!core.wantedCarried)
        compare(core.wantedTarget, -1)
    }

    function test_a_kept_skip_goes_as_a_skip_after_a_hung_seeks_answer_and_after_a_hung_starts_limit() {
        // After a hung seek's late answer.
        var core = opened(convertedFilm({ segments: [{ id: "c1", segment_type: "credits", start_seconds: 3000, end_seconds: 3600 }] }))
        playing(core, 100)
        core.seekTo(3500)
        compare(core.skipTarget(), 3600)
        core.skipActiveSegment()
        compare(core.wantedTarget, 3600)
        verify(core.wantedSkip)
        core.limitTimer.triggered()
        apiClient.answerSeek()
        compare(apiClient.last("seekPlayback").args, ["s1", 3600])
        compare(playerController.eventsNamed("segment_skip_requested").length, 1, "sent as a skip")
        // Told once the skip's own seek has worked.
        compare(reports("segment_skip").length, 0)
        apiClient.answerSeek()
        compare(reports("segment_skip").length, 1)
        core.destroy()
        settle()

        // The recap is skipped by the person while the film opens
        // and the start hangs; after the limit, reads of a still picture inside the intro (which
        // skips by itself) ask nothing, and the Skip goes first, as a skip, when the picture comes.
        init()
        core = opened(convertedFilm({ segments: [{ id: "i1", segment_type: "intro", start_seconds: 1, end_seconds: 60 },
                                                 { id: "r1", segment_type: "recap", start_seconds: 0, end_seconds: 100 }],
                                      playback_preferences: { skip_intro_behavior: "auto" } }))
        compare(core.busy, "starting")
        compare(core.skipTarget(), 100)
        core.skipActiveSegment()
        compare(core.wantedTarget, 100)
        verify(core.wantedSkip)
        core.limitTimer.triggered()
        verify(core.noAnswer)
        verify(core.wantedSkip)
        playTo(core, 1.2)                            // a time inside the intro, the picture still
        tick(core)
        compare(seekPlaces(), [], "nothing is asked while the Skip is kept")
        verify(core.noAnswer, "\"No answer\" stays")
        verify(core.wantedSkip)
        playTo(core, 1.7)                            // the picture comes by itself
        compare(seekPlaces(), [100], "one seek, the Skip's")
        compare(core.busy, "seeking")
        var asked = playerController.eventsNamed("segment_skip_requested")
        compare(asked.length, 1, "sent as a skip")
        compare(asked[0].fields.segment_id, "r1")
        compare(reports("segment_skip").length, 0)
        apiClient.answerSeek()
        compare(reports("segment_skip").length, 1, "the person's skip, told at its answer")
        compare(reports("segment_skip")[0].args[5].segmentType, "recap")
        compare(seekPlaces(), [100])
    }

    // =====================================================================================
    // A part skipped by itself on a stream the server restarts (R1), and a skip the server
    // refuses (R2).
    // =====================================================================================

    function seekPlaces() { return apiClient.named("seekPlayback").map(function(call) { return call.args[1] }) }
    function activePartId() { return String(playerController.activeSkipSegment.id || "") }

    // R1: a converted film resumed at 4, inside an intro from 3 to 8 skipped by itself.
    function test_r1_a_converted_start_inside_a_part_skipped_by_itself_skips_at_the_first_fed_time() {
        begin(convertedFilm({ logical_start_seconds: 4,
                              segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                              playback_preferences: { skip_intro_behavior: "auto" } }))
        compare(seekPlaces(), [], "nothing is asked inside the start")
        compare(playerController.position, 4, "the clock is the place the server started at")
        compare(activePartId(), "intro1", "the part is the active part")
        var core = make()
        settle()
        compare(core.busy, "starting")
        compare(core.mpv.commands("loadfile").length, 1)
        firstRead(core)
        compare(seekPlaces(), [], "nor at the thrown-away first read")
        playTo(core, 0.2)                            // the first time fed
        compare(seekPlaces(), [8], "one seek to the part's end")
        compare(core.busy, "seeking", "the page says it is moving there")
        compare(core.busyTarget, 8)
        compare(reports("segment_skip").length, 0, "no report before the answer")
        apiClient.answerSeek()
        settle()
        compare(core.mpv.commands("loadfile").length, 2, "the stream is loaded once more at the answer")
        compare(reports("segment_skip").length, 1, "the report, after the answer")
        compare(reports("segment_skip")[0].args[1], 8)
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "", "the picture moves")
        compare(playerController.position, 8.5, "the part's end plus the picture's time")
        compare(seekPlaces(), [8])
        compare(reports("segment_skip").length, 1)
    }

    // R1: an episode the server converts, started at 0, whose intro begins at 0 and skips by itself.
    function test_r1_a_converted_episode_whose_part_begins_at_zero_skips_at_the_first_fed_time() {
        begin(convertedEpisode({ up_next: {},
                                 segments: [{ id: "intro0", segment_type: "intro", start_seconds: 0, end_seconds: 8 }],
                                 playback_preferences: { skip_intro_behavior: "auto" } }))
        compare(seekPlaces(), [], "nothing is asked inside the start")
        compare(playerController.position, 0)
        compare(activePartId(), "intro0")
        var core = make()
        settle()
        firstRead(core)
        playTo(core, 0.2)
        compare(seekPlaces(), [8])
        compare(core.busy, "seeking")
        compare(reports("segment_skip").length, 0)
        apiClient.answerSeek()
        settle()
        compare(core.mpv.commands("loadfile").length, 2)
        compare(reports("segment_skip").length, 1)
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 8.5)
    }

    // R2: "Skip intro" refused on a converted film, then pressed again.
    function test_r2_a_refused_skip_is_offered_again_and_told_only_when_it_happens() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }] }))
        playing(core, 3.5)
        compare(playerController.activeSkipLabel, "Skip Intro")
        core.skipActiveSegment()
        compare(seekPlaces(), [8])
        compare(reports("segment_skip").length, 0, "no report before the answer")
        apiClient.failSeek("No.")
        compare(core.busy, "")
        compare(core.refusedSeekTarget, 8, "the notice names the place")
        compare(playerController.position, 4, "the clock is back")
        compare(activePartId(), "intro1", "the part is the active part again")
        compare(playerController.activeSkipLabel, "Skip Intro", "and Skip is offered")
        compare(reports("segment_skip").length, 0, "a refused skip is not told")
        core.skipActiveSegment()
        compare(seekPlaces(), [8, 8], "a second press sends a second seek")
        compare(core.busy, "seeking")
        compare(core.refusedSeekTarget, -1, "the notice goes with the new request")
        compare(reports("segment_skip").length, 0)
        apiClient.answerSeek()
        compare(reports("segment_skip").length, 1, "its success sends the one report")
        compare(reports("segment_skip")[0].args[1], 8)
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 8.5)
    }

    // R2: a part skipped by itself at a fed time and refused is offered, never asked again.
    function test_r2_a_part_skipped_by_itself_and_refused_is_not_asked_again() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                                          playback_preferences: { skip_intro_behavior: "auto" } }))
        playing(core, 2)
        playTo(core, 3.2)
        compare(seekPlaces(), [8])
        compare(core.busy, "seeking")
        apiClient.failSeek("No.")
        compare(core.busy, "")
        compare(core.refusedSeekTarget, 8, "the notice")
        compare(playerController.position, 3.2, "the clock is back")
        compare(activePartId(), "intro1", "the part is offered")
        playTo(core, 3.7)
        playTo(core, 4.2)
        playTo(core, 5)
        compare(seekPlaces(), [8], "further fed times send no further seek")
        compare(activePartId(), "intro1")
        compare(playerController.position, 5)
        compare(reports("segment_skip").length, 0)
        compare(core.busy, "")
    }

    // R2: refused inside the call itself, the logic's own skip does not loop and is not told.
    function test_r2_a_part_skipped_by_itself_refused_inside_the_call() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                                          playback_preferences: { skip_intro_behavior: "auto" } }))
        playing(core, 2)
        apiClient.refuseSeeksAtOnce = "Sign-out is in progress."
        playTo(core, 3.2)
        compare(seekPlaces(), [8], "asked once")
        compare(playerController.eventsNamed("seek_failed").length, 1)
        compare(core.busy, "", "the page never waited")
        compare(playerController.position, 3.2)
        compare(activePartId(), "intro1", "the part is offered")
        compare(reports("segment_skip").length, 0)
        playTo(core, 3.7)
        compare(seekPlaces(), [8], "not asked again at the next fed time")
    }

    // R1 and R2: a film the player seeks itself is unchanged.
    function test_r1_a_film_the_player_seeks_itself_still_skips_inside_the_start() {
        begin(autoIntroFilm())
        compare(playerController.position, 340, "the skip inside the start moves the start")
        compare(seekPlaces(), [])
        compare(reports("segment_skip").length, 1, "the report goes at once")
        compare(reports("segment_skip")[0].args[1], 340)
        var core = make()
        settle()
        compare(core.mpv.sets("start"), ["340"])
    }

    // R2: a skip overtaken by another seek is no longer waited for.
    function test_r2_a_skip_overtaken_by_another_seek_is_not_told() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }] }))
        playing(core, 3.5)
        core.skipActiveSegment()
        var skipSeek = apiClient.last("seekPlayback")
        core.limitTimer.triggered()                  // the skip's seek hangs
        verify(core.noAnswer)
        core.seekTo(20)                              // another place, asked while the skip's seek is out
        compare(seekPlaces(), [8, 20])
        apiClient.answerSeek(skipSeek.id)            // the skip's late answer, now an older seek's
        compare(reports("segment_skip").length, 0)
        apiClient.answerSeek()
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 20.5)
        compare(reports("segment_skip").length, 0, "no report for an overtaken skip")
        core.seekTo(4)
        compare(playerController.position, 4)
        compare(activePartId(), "", "the part stays marked")
        compare(playerController.activeSkipLabel, "")
    }

    // =====================================================================================
    // A place kept while a converted start waits, refusals of the logic's own skip, and runs of
    // parts that skip by themselves.
    // =====================================================================================

    // A converted film started at 4, inside an intro from 3 to 8 that skips by itself.
    function autoIntroStart() {
        return convertedFilm({ logical_start_seconds: 4,
                               segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                               playback_preferences: { skip_intro_behavior: "auto" } })
    }
    function autoIntroFilm38() {
        return convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                               playback_preferences: { skip_intro_behavior: "auto" } })
    }

    // A place scrubbed during "Starting…" goes first, and the logic's own skip never goes.
    function test_m_a_place_kept_while_a_converted_start_waits_goes_before_the_logics_own_skip() {
        begin(autoIntroStart())
        var core = make()
        settle()
        compare(core.busy, "starting")
        core.seekTo(20)
        compare(core.wantedTarget, 20)
        firstRead(core)
        playTo(core, 0.2)                            // a read with a time, the picture not yet moving
        compare(seekPlaces(), [], "nothing is fed while the place is kept")
        compare(core.busy, "starting")
        compare(playerController.position, 4)
        playTo(core, 0.7)                            // the picture moves
        compare(seekPlaces(), [20], "one seek, to 20")
        compare(core.busy, "seeking")
        compare(core.busyTarget, 20)
        apiClient.answerSeek()
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 20.5)
        compare(seekPlaces(), [20])
        compare(reports("segment_skip").length, 0, "no report of a skip the person overrode")
        compare(playerController.eventsNamed("segment_skip_requested").length, 0)
    }

    // R1: a place kept inside the part goes, and the logic skips on from it at once.
    function test_m_a_place_kept_inside_the_part_seeks_there_and_on_to_its_end() {
        begin(autoIntroStart())
        var core = make()
        settle()
        core.seekTo(5)
        firstRead(core)
        playTo(core, 0.2)
        compare(seekPlaces(), [])
        playTo(core, 0.7)
        compare(seekPlaces(), [5, 8], "to 5 and, at once, on to 8")
        compare(core.busy, "seeking")
        compare(core.busyTarget, 8, "the page waits for the newest target")
        var asked = playerController.eventsNamed("segment_skip_requested")
        compare(asked.length, 1)
        compare(asked[0].fields.position_seconds, 5)
        compare(asked[0].fields.target_seconds, 8)
        apiClient.answerSeek()                       // 5's success, an older seek's
        compare(reports("segment_skip").length, 0)
        apiClient.answerSeek()                       // 8's
        compare(reports("segment_skip").length, 1)
        compare(reports("segment_skip")[0].args[1], 8)
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 8.5)
    }

    // Skip pressed during "Starting…" goes when the picture is there, with one seek.
    function test_m_skip_pressed_while_a_converted_start_waits_sends_one_seek() {
        begin(autoIntroStart())
        var core = make()
        settle()
        compare(core.skipTarget(), 8)
        core.skipActiveSegment()
        compare(core.wantedTarget, 8)
        verify(core.wantedSkip)
        firstRead(core)
        playTo(core, 0.2)
        compare(seekPlaces(), [], "kept until the picture is there")
        compare(core.busy, "starting")
        playTo(core, 0.7)
        compare(seekPlaces(), [8], "one seek")
        compare(core.busy, "seeking")
        compare(core.busyTarget, 8)
        compare(playerController.eventsNamed("segment_skip_requested").length, 1)
        apiClient.answerSeek()
        compare(reports("segment_skip").length, 1)
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(seekPlaces(), [8])
    }

    // With nothing kept, the logic skips at the first fed read, as before.
    function test_m_with_nothing_kept_the_logic_skips_at_the_first_fed_read() {
        begin(autoIntroStart())
        var core = make()
        settle()
        firstRead(core)
        compare(core.busy, "starting")
        playTo(core, 0.2)
        compare(seekPlaces(), [8], "at the first fed read")
        compare(core.busy, "seeking", "from \"Starting…\" straight to the move, the part never shown")
        compare(core.busyTarget, 8)
    }

    // As strict as the page: the logic's own skip refused at a fed time.
    function test_n_a_part_skipped_by_itself_and_refused_stays_paused_and_offers_its_button() {
        var core = opened(autoIntroFilm38())
        playing(core, 2)
        playTo(core, 3.2)
        compare(seekPlaces(), [8])
        compare(playerController.activeSkipLabel, "", "no button while it skips by itself")
        apiClient.failSeek("No.")
        compare(core.busy, "")
        compare(core.mpv.getProperty("pause"), true, "the picture is left paused")
        verify(playerController.paused, "and the logic")
        var words = createTemporaryObject(textComponent, host)
        compare(words.seekNoticeWords(core.refusedSeekTarget), "Couldn't move to 0:08.")
        compare(playerController.position, 3.2)
        compare(activePartId(), "intro1")
        compare(playerController.activeSkipLabel, "Skip Intro", "the button is the only way past it")
        tick(core)                                   // a read of the paused picture
        compare(playerController.position, 3.2, "a read feeds nothing new")
        compare(playerController.localPosition, 3.2)
        compare(seekPlaces(), [8])
        verify(playerController.paused)
        core.togglePause()                           // the person plays
        verify(!playerController.paused)
        compare(core.mpv.getProperty("pause"), false)
        playTo(core, 3.7)
        playTo(core, 4.2)
        playTo(core, 5)
        compare(seekPlaces(), [8], "further fed times send no further seek")
        compare(playerController.position, 5)
        compare(playerController.activeSkipLabel, "Skip Intro")
        compare(reports("segment_skip").length, 0)
        core.skipActiveSegment()                     // the person presses Skip
        compare(seekPlaces(), [8, 8], "the second seek")
        compare(core.busy, "seeking")
        compare(reports("segment_skip").length, 0)
        apiClient.answerSeek()
        compare(reports("segment_skip").length, 1, "its success sends the one report")
        compare(reports("segment_skip")[0].args[5].segmentType, "intro")
    }

    // Refused inside the call, the button shows at once, though the active part is the same.
    function test_k_a_skip_refused_inside_the_call_shows_its_button() {
        var core = opened(autoIntroFilm38())
        playing(core, 2)
        apiClient.refuseSeeksAtOnce = "Sign-out is in progress."
        playTo(core, 3.2)
        compare(seekPlaces(), [8])
        compare(core.busy, "", "the page never waited")
        compare(activePartId(), "intro1")
        compare(playerController.activeSkipLabel, "Skip Intro")
    }

    // Two parts in a row that skip by themselves go with one seek, reported after it.
    function test_g_two_parts_in_a_row_skipped_by_themselves_go_with_one_seek() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 },
                                                     { id: "recap1", segment_type: "recap", start_seconds: 8, end_seconds: 15 }],
                                          playback_preferences: { skip_intro_behavior: "auto", skip_recap_behavior: "auto" } }))
        playing(core, 2)
        playTo(core, 3.2)
        compare(seekPlaces(), [15], "one seek, to the last end")
        compare(core.busy, "seeking")
        compare(core.busyTarget, 15)
        var words = createTemporaryObject(textComponent, host)
        compare(words.busyWords(core.busy, core.busyTarget), "Moving to 0:15…")
        var asked = playerController.eventsNamed("segment_skip_requested")
        compare(asked.length, 2)
        compare(asked[0].fields.segment_id, "intro1")
        compare(asked[0].fields.position_seconds, 3.2)
        compare(asked[0].fields.target_seconds, 8)
        compare(asked[1].fields.segment_id, "recap1")
        compare(asked[1].fields.position_seconds, 8)
        compare(asked[1].fields.target_seconds, 15)
        compare(reports("segment_skip").length, 0)
        apiClient.answerSeek()
        var told = reports("segment_skip")
        compare(told.length, 2, "one report per part, after the answer")
        compare(told[0].args[5].segmentType, "intro")
        compare(told[1].args[5].segmentType, "recap")
        compare(told[0].args[1], 15)
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 15.5)
        compare(seekPlaces(), [15])
    }

    // "Try again" gives the server a fresh try at a skip it refused.
    function test_l_try_again_tries_a_refused_skip_again() {
        var core = opened(autoIntroFilm38())
        playing(core, 2)
        playTo(core, 3.2)
        apiClient.failSeek("No.")
        compare(playerController.activeSkipLabel, "Skip Intro")
        apiClient.pollSession("s1")
        apiClient.answerPoll({ state: "error", error: "The conversion stopped." })
        core.tryAgainFrom()
        compare(core.busy, "again")
        compare(apiClient.last("retryLastPlaybackFrom").args, [3.2])
        apiClient.answerPlay(convertedFilm({ session_id: "s2", stream_url: "/sessions/s2/master.m3u8?session=tok2",
                                             logical_start_seconds: 3.2,
                                             segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                                             playback_preferences: { skip_intro_behavior: "auto" } }))
        settle()
        compare(playerController.sessionId, "s2")
        compare(activePartId(), "intro1")
        compare(playerController.activeSkipLabel, "", "it skips by itself again, so no button")
        compare(seekPlaces(), [8], "nothing is asked while the start waits")
        firstRead(core)
        playTo(core, 0.2)
        compare(seekPlaces(), [8, 8], "tried again at the first fed time")
        compare(apiClient.last("seekPlayback").args, ["s2", 8])
        compare(core.busy, "seeking")
    }

    // Skip to 8, a seek to 20, a seek to 8 again, success at 8: no report.
    // Two seeks of the person's are out at once on the page only after the limit.
    function test_h_a_skip_overtaken_by_a_seek_to_its_own_place_is_not_told() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }] }))
        playing(core, 3.5)
        core.skipActiveSegment()
        core.limitTimer.triggered()                  // the skip's seek hangs
        core.seekTo(20)
        core.limitTimer.triggered()                  // and so does this one
        core.seekTo(8)
        compare(seekPlaces(), [8, 20, 8])
        apiClient.answerSeek(apiClient.named("seekPlayback")[2].id)
        compare(reports("segment_skip").length, 0, "the newest seek was the person's, not the skip's")
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 8.5)
        compare(reports("segment_skip").length, 0)
        core.seekTo(4)
        compare(activePartId(), "", "the part stays marked")
    }

    // =====================================================================================
    // Skips whose own seek never succeeded or was overtaken, refusals at a start, "Try again"
    // during a skip's seek, and how a run stops.
    // =====================================================================================

    // Back into a part that skips by itself from further on; the seek there and the
    // logic's skip on from it are both refused.
    function test_j_a_skip_whose_own_seek_never_succeeded_is_not_told_wherever_the_clock_is() {
        var core = opened(autoIntroFilm38())
        playing(core, 30)
        compare(playerController.position, 30.5)
        compare(activePartId(), "")
        core.seekTo(4)
        compare(seekPlaces(), [4, 8], "the logic skips on at once")
        compare(core.busyTarget, 8)
        apiClient.failSeek("No.", apiClient.named("seekPlayback")[0].id)     // 4, an older seek's
        apiClient.failSeek("No.")                                           // 8, the newest
        compare(core.busy, "")
        compare(playerController.position, 30.5, "the clock is back where it was")
        compare(reports("segment_skip").length, 0, "a skip that did not happen is not told")
        compare(playerController.privateState().refusedSkipSegmentIds, ["intro1"])
        core.seekTo(4)                               // asked again, and accepted this time
        compare(seekPlaces(), [4, 8, 4], "the refused part is not skipped by itself")
        compare(activePartId(), "intro1", "the part is no longer marked")
        compare(playerController.activeSkipLabel, "Skip Intro")
        apiClient.answerSeek()
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 4.5)
        compare(playerController.activeSkipLabel, "Skip Intro")
        compare(reports("segment_skip").length, 0)
    }

    // Skip, then the person's seeks to 20 and 30 (three seeks out at once, which the
    // page allows only after limits); 20 succeeds as an older seek, 30 is refused.
    function test_j_a_skip_is_not_told_when_another_older_seek_succeeded() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }] }))
        playing(core, 3.5)
        core.skipActiveSegment()
        core.limitTimer.triggered()                  // the skip's seek hangs
        core.seekTo(20)
        core.limitTimer.triggered()                  // and so does this one
        core.seekTo(30)
        compare(seekPlaces(), [8, 20, 30])
        apiClient.answerSeek(apiClient.named("seekPlayback")[1].id)         // 20, an older seek's success
        compare(reports("segment_skip").length, 0)
        apiClient.failSeek("No.", apiClient.named("seekPlayback")[2].id)    // 30, the newest
        compare(core.busy, "")
        compare(playerController.position, 20, "the clock is at the older success")
        compare(reports("segment_skip").length, 0, "the skip's own seek never succeeded")
        compare(playerController.privateState().refusedSkipSegmentIds, ["intro1"])
        settle()
        firstRead(core)
        playing(core, 0)
        core.seekTo(4)
        compare(activePartId(), "intro1", "the intro is no longer marked")
        compare(playerController.activeSkipLabel, "Skip Intro")
    }

    // An overtaken skip whose own seek succeeded as an older one happened, though the
    // newer seek is refused. Its part stays marked; the person's seek overtook it, so it is not
    // told, as it would not be had the newer seek succeeded.
    function test_j_an_overtaken_skip_whose_own_seek_succeeded_stays_marked_and_is_not_told() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }] }))
        playing(core, 3.5)
        core.skipActiveSegment()
        var skipSeek = apiClient.last("seekPlayback")
        core.limitTimer.triggered()                  // the skip's seek hangs
        core.seekTo(20)
        compare(seekPlaces(), [8, 20])
        apiClient.answerSeek(skipSeek.id)            // the skip's own seek succeeds, as an older one
        compare(reports("segment_skip").length, 0, "not before the run of seeks ends")
        apiClient.failSeek("No.")                    // 20, the newest
        compare(core.busy, "")
        compare(playerController.position, 8, "the clock is at the skip's target")
        compare(reports("segment_skip").length, 0, "overtaken: not told")
        compare(playerController.privateState().refusedSkipSegmentIds, [])
        settle()
        firstRead(core)
        playing(core, 0)
        compare(playerController.position, 8.5)
        core.seekTo(4)
        compare(activePartId(), "", "the part stays marked")
        compare(playerController.activeSkipLabel, "")
        compare(reports("segment_skip").length, 0)
    }

    // A run stops before the next part when that part is offered as a button.
    function test_g_a_run_stops_before_a_part_offered_as_a_button() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 },
                                                     { id: "recap1", segment_type: "recap", start_seconds: 8, end_seconds: 15 }],
                                          playback_preferences: { skip_intro_behavior: "auto", skip_recap_behavior: "prompt" } }))
        playing(core, 2)
        playTo(core, 3.2)
        compare(seekPlaces(), [8], "one seek, to the first end")
        compare(core.busyTarget, 8)
        var asked = playerController.eventsNamed("segment_skip_requested")
        compare(asked.length, 1)
        compare(asked[0].fields.segment_id, "intro1")
        apiClient.answerSeek()
        compare(reports("segment_skip").length, 1)
        compare(reports("segment_skip")[0].args[5].segmentType, "intro")
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 8.5)
        compare(activePartId(), "recap1")
        compare(playerController.activeSkipLabel, "Skip Recap")
        compare(seekPlaces(), [8])
    }

    // A run stops before a part whose skip was refused.
    function test_g_a_run_stops_before_a_refused_part() {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 },
                                                     { id: "recap1", segment_type: "recap", start_seconds: 8, end_seconds: 15 }],
                                          playback_preferences: { skip_intro_behavior: "auto", skip_recap_behavior: "auto" } }))
        apiClient.refuseSeeksAtOnce = "Sign-out is in progress."
        playing(core, 9)                             // inside the recap: its skip is refused at once
        compare(seekPlaces(), [15])
        compare(playerController.privateState().refusedSkipSegmentIds, ["recap1"])
        apiClient.refuseSeeksAtOnce = ""
        core.seekTo(2)
        apiClient.answerSeek()
        settle()
        firstRead(core)
        playing(core, 0)
        compare(core.busy, "")
        compare(playerController.position, 2.5)
        playTo(core, 1.2)                            // 3.2, inside the intro
        compare(seekPlaces(), [15, 2, 8], "one seek, to the intro's end")
        var asked = playerController.eventsNamed("segment_skip_requested")
        compare(asked[asked.length - 1].fields.segment_id, "intro1")
        compare(asked[asked.length - 1].fields.target_seconds, 8)
        apiClient.answerSeek()
        compare(reports("segment_skip").length, 1)
        compare(reports("segment_skip")[0].args[5].segmentType, "intro")
        settle()
        firstRead(core)
        playing(core, 0)
        compare(playerController.position, 8.5)
        compare(activePartId(), "recap1")
        compare(playerController.activeSkipLabel, "Skip Recap")
    }

    // A place kept on a converted start inside a part that skips by itself goes, and is
    // refused: nothing is asked inside the refusal, and the part skips at the next fed time.
    function test_o_a_refusal_on_a_start_inside_a_part_skipped_by_itself_asks_nothing_inside_it() {
        begin(autoIntroStart())
        var core = make()
        settle()
        core.seekTo(20)                              // kept during "Starting…"
        firstRead(core)
        playTo(core, 0.2)
        playTo(core, 0.7)                            // the picture moves: the place goes
        compare(seekPlaces(), [20])
        compare(core.busy, "seeking")
        apiClient.failSeek("No.")
        compare(seekPlaces(), [20], "nothing is asked inside the refusal")
        compare(playerController.events[playerController.events.length - 1].event, "seek_failed")
        compare(playerController.position, 4, "the clock is back at the start")
        compare(core.busy, "")
        compare(core.refusedSeekTarget, 20, "the notice names the place")
        compare(activePartId(), "intro1")
        compare(reports("segment_skip").length, 0)
        tick(core)                                   // the next read feeds a time
        compare(seekPlaces(), [20, 8], "the part skips at the next fed time")
        compare(core.busy, "seeking")
        compare(core.busyTarget, 8)
        apiClient.answerSeek()
        compare(reports("segment_skip").length, 1)
        compare(reports("segment_skip")[0].args[1], 8)
    }

    // "Try again" during a skip's seek; the new playback, started inside the part, skips it.
    function test_q_try_again_during_a_skips_seek_lets_the_new_playback_skip_the_part() {
        var core = opened(autoIntroFilm38())
        playing(core, 2)
        playTo(core, 3.2)
        compare(seekPlaces(), [8])
        compare(core.busy, "seeking")
        core.limitTimer.triggered()                  // the skip's seek hangs
        verify(core.noAnswer)
        core.tryAgainAfterNoAnswer()
        compare(core.busy, "again")
        compare(apiClient.last("retryLastPlaybackFrom").args, [8])
        // The server starts the new playback at a place of its own, inside the part.
        apiClient.answerPlay(convertedFilm({ session_id: "s2", stream_url: "/sessions/s2/master.m3u8?session=tok2",
                                             logical_start_seconds: 4,
                                             segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                                             playback_preferences: { skip_intro_behavior: "auto" } }))
        settle()
        compare(playerController.sessionId, "s2")
        compare(activePartId(), "intro1", "the part is no longer marked")
        compare(seekPlaces(), [8], "nothing is asked while the start waits")
        firstRead(core)
        playTo(core, 0.2)
        compare(seekPlaces(), [8, 8], "skipped at the first fed time")
        compare(apiClient.last("seekPlayback").args, ["s2", 8])
        compare(core.busy, "seeking")
    }

    // The same "Try again", and then the new playback's skip succeeds. The old run went
    // with the old playback, so only the new one is told: exactly one report.
    function test_q_try_again_during_a_skips_seek_then_the_new_skip_is_told_once() {
        var core = opened(autoIntroFilm38())
        playing(core, 2)
        playTo(core, 3.2)
        compare(seekPlaces(), [8])
        core.limitTimer.triggered()                  // the skip's seek hangs
        core.tryAgainAfterNoAnswer()
        apiClient.answerPlay(convertedFilm({ session_id: "s2", stream_url: "/sessions/s2/master.m3u8?session=tok2",
                                             logical_start_seconds: 4,
                                             segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                                             playback_preferences: { skip_intro_behavior: "auto" } }))
        settle()
        firstRead(core)
        playTo(core, 0.2)
        compare(seekPlaces(), [8, 8])
        apiClient.answerSeek(apiClient.last("seekPlayback").id)
        compare(playerController.position, 8)
        compare(reports("segment_skip").length, 1, "one skip, one report")
        compare(reports("segment_skip")[0].args[0], "s2")
    }

    // The poll says the playback ended, or failed, while a skip's seek is out; then the
    // answer comes. The server is done with the playback, so no "segment_skip" report goes.
    function skipAnsweredAfterThePollSays(state) {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }] }))
        playing(core, 3.5)
        core.skipActiveSegment()
        compare(seekPlaces(), [8])
        apiClient.answerPoll({ id: "s1", state: state, error: state === "error" ? "The conversion stopped." : null })
        compare(playerController.sessionState, state)
        apiClient.answerSeek()
        compare(playerController.position, 8)
        compare(reports("segment_skip").length, 0, state + ": no report")
    }
    // The same, decided by a refusal: the intro's seek hangs, "Skip recap" goes as a second run (not
    // the person's seek, so the intro's run is not overtaken), the intro's seek succeeds as an older
    // one, the poll says the server is done, and the recap's seek is refused.
    function skipDecidedByARefusalAfterThePollSays(state) {
        var core = opened(convertedFilm({ segments: [{ id: "intro1", segment_type: "intro", start_seconds: 3, end_seconds: 8 },
                                                     { id: "recap1", segment_type: "recap", start_seconds: 8, end_seconds: 15 }] }))
        playing(core, 3.5)
        core.skipActiveSegment()
        var introSeek = apiClient.last("seekPlayback")
        core.limitTimer.triggered()                  // the intro's seek hangs
        compare(activePartId(), "recap1")
        core.skipActiveSegment()
        compare(seekPlaces(), [8, 15])
        compare(playerController.eventsNamed("segment_skip_requested").length, 2, "sent as a skip")
        apiClient.answerSeek(introSeek.id)           // the intro's own seek succeeds, as an older one
        apiClient.answerPoll({ id: "s1", state: state, error: state === "error" ? "The conversion stopped." : null })
        apiClient.failSeek("No.")                    // 15, the newest
        compare(playerController.position, 8, "the intro's skip happened")
        compare(reports("segment_skip").length, 0, state + ": no report at the refusal")
    }
    function test_p_a_skip_decided_by_a_refusal_after_the_poll_says_ended_is_not_told() {
        skipDecidedByARefusalAfterThePollSays("ended")
    }
    function test_p_a_skip_decided_by_a_refusal_after_the_poll_says_error_is_not_told() {
        skipDecidedByARefusalAfterThePollSays("error")
    }
    function test_p_a_skip_answered_after_the_poll_says_ended_is_not_told() {
        skipAnsweredAfterThePollSays("ended")
    }
    function test_p_a_skip_answered_after_the_poll_says_error_is_not_told() {
        skipAnsweredAfterThePollSays("error")
    }
}
