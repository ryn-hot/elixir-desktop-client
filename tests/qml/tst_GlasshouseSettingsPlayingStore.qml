import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The store behind "Your videos playing now", alone, on a stand-in client. What it asks for and
// when, every word it can say for what the server reports, that "Stop" looks at the list first
// and then sends exactly the one video and shows the list the server then gives, and that a
// failed first load is told apart from a failed later check.
TestCase {
    id: testCase
    name: "GlasshouseSettingsPlayingStore"
    when: windowShown

    Support.TicketClient {
        id: apiClient
        property string activeProfileId: "profile-1"
        property var playbackAdminDiagnostics: ({})
        property bool playbackAdminDiagnosticsLoading: false
        function fetchPlaybackAdminDiagnostics() { note("fetchPlaybackAdminDiagnostics", []) }
        function stopPlaybackAdminSession(id) { note("stopPlaybackAdminSession", [id]) }
        // The server's list as the real client takes it in, then the ticket's own answer.
        function serverSays(answerBody) {
            playbackAdminDiagnostics = answerBody
            return answer()
        }
    }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    property double now: Date.parse("2026-11-20T18:00:00Z")
    property double idleAfter: 5 * 60000
    Component {
        id: storeComponent
        Settings.PlayingStore { clock: function() { return testCase.now }; idleAfter: testCase.idleAfter }
    }
    Component { id: askComponent; Glasshouse.Ask { failWords: "Could not stop this video." } }

    // Shapes from the stand-in's S13 admin/sessions fixture.
    function playingOne(change) {
        return Object.assign({
            id: "ee5f94e9-c64c-5371-8cc3-79f61e19e254", user_id: "04b3a3fa-56cc-5a6c-a14f-318951b7ee5b",
            media_file_id: "8deab8bb-e5cf-5907-aefe-ab1d2b261eee", server_id: "6ac282c6-9c88-5f88-a150-4422df0ab757",
            mode: "direct_play", delivery: "direct_file", state: "active", network_type: "lan",
            selected_tracks: { video: 0, audio: 1, subtitle: null }, transcode_speed: null,
            hardware: { enabled: false, api: null, decoder: null, encoder: null, fallback: "software" },
            bandwidth_estimate_bps: 8712082, last_error: null, error_taxonomy: null,
            process_id: null, process_group_id: null, temp_dir_bytes: null, last_progress_at: null,
            updated_at: "2026-11-20 17:59:40",
            stop_url: "/api/v1/sessions/ee5f94e9-c64c-5371-8cc3-79f61e19e254/end"
        }, change || ({}))
    }
    function failedOne(change) {
        return Object.assign({
            id: "7f3c1a9e-5d2b-5e60-8b4a-0c6e2d9f1b37", user_id: "04b3a3fa-56cc-5a6c-a14f-318951b7ee5b",
            media_file_id: "8deab8bb-e5cf-5907-aefe-ab1d2b261eee", server_id: "6ac282c6-9c88-5f88-a150-4422df0ab757",
            mode: "video_transcode", delivery: "hls_fmp4", state: "error", network_type: "wan",
            selected_tracks: { video: 0, audio: 1, subtitle: null }, transcode_speed: null,
            hardware: { enabled: true, api: "vaapi", decoder: "vaapi", encoder: "h264_vaapi", fallback: "software",
                decode_status: "selected", encode_status: "selected" },
            bandwidth_estimate_bps: 6000000,
            last_error: "startup_failed: ffmpeg exited before playlist was ready: exit status: 1",
            error_taxonomy: "ffmpeg_startup_failed", process_id: 47120, process_group_id: 47120,
            temp_dir_bytes: null, last_progress_at: "2026-11-20T16:42:08.990314+00:00",
            updated_at: "2026-11-20 16:42:09",
            stop_url: "/api/v1/sessions/7f3c1a9e-5d2b-5e60-8b4a-0c6e2d9f1b37/end"
        }, change || ({}))
    }
    function listOf(sessions) {
        return { generated_at: "2026-11-20T18:00:00.611203+00:00", sessions: sessions }
    }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.activeProfileId = "profile-1"
        apiClient.playbackAdminDiagnostics = ({})
        apiClient.playbackAdminDiagnosticsLoading = false
        testCase.now = Date.parse("2026-11-20T18:00:00Z")
        testCase.idleAfter = 5 * 60000
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function makeStore() {
        var store = createTemporaryObject(storeComponent, host)
        verify(store !== null)
        return store
    }
    // A store with the server's first answer in.
    function loadedStore(sessions) {
        var store = makeStore()
        store.load()
        apiClient.serverSays(listOf(sessions === undefined ? [playingOne(), failedOne()] : sessions))
        verify(store.loaded)
        return store
    }
    function row(store, i) { return store.videos.get(i) }
    // One session alone, as the store words it.
    function wordsFor(session) {
        var store = loadedStore([session])
        compare(store.count, 1)
        return row(store, 0)
    }

    function test_nothing_is_asked_until_told_and_nothing_when_signed_out() {
        var store = makeStore()
        wait(20)
        compare(apiClient.calls.length, 0)
        verify(!store.loading)
        apiClient.authToken = ""
        store.load()
        wait(20)
        compare(apiClient.calls.length, 0)
        verify(!store.loading)
        verify(!store.failed)
    }

    function test_one_request_at_a_time_each_inside_its_own_ticket() {
        var store = makeStore()
        store.load()
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 1)
        compare(apiClient.outsideTickets, 0)
        verify(apiClient.ticketOf("fetchPlaybackAdminDiagnostics") !== 0)
        verify(store.loading)
        verify(store.checking)
        store.load()
        store.load()
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 1)
        apiClient.serverSays(listOf([playingOne()]))
        verify(!store.loading)
        verify(!store.checking)
        verify(store.loaded)
        store.load()                                          // the part comes back into sight
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 2)
        verify(!store.loading)                                // a refresh is not "loading"
        verify(store.checking)
        compare(store.count, 1)                               // and the list stays while it asks
    }

    function test_what_apiClient_held_before_is_not_shown() {
        apiClient.playbackAdminDiagnostics = listOf([playingOne()])   // an earlier person's, perhaps
        var store = makeStore()
        compare(store.count, 0)
        verify(!store.loaded)
        verify(!store.isEmpty)
    }

    function test_the_list_in_plain_words() {
        var store = loadedStore()
        compare(store.count, 2)
        compare(store.playingCount, 1)
        compare(store.failedCount, 1)
        compare(store.summaryWords, "1 playing, 1 failed")
        verify(!store.isEmpty)

        var playing = row(store, 0)
        compare(playing.id, "ee5f94e9-c64c-5371-8cc3-79f61e19e254")
        compare(playing.fileId, "8deab8bb-e5cf-5907-aefe-ab1d2b261eee")
        compare(playing.name, "Video file 8DEAB8")
        verify(playing.playing)
        verify(!playing.failed)
        compare(playing.stateWords, "Playing")
        compare(playing.howWords, "Playing the file as it is")
        verify(!playing.converted)
        compare(playing.graphicsWords, "")
        compare(playing.whereWords, "On your home network")
        compare(playing.qualityWords, "About 8.7 Mbps")
        compare(playing.subtitlesWords, "No subtitles")
        compare(playing.whenWords, "Last active just now")
        verify(!playing.hasProblem)
        compare(playing.problemWords, "")
        compare(playing.problemDetail, "")
        verify(playing.canStop)
        compare(playing.stopQuestion, "Stop Video file 8DEAB8? If it is playing on a screen now, it stops there.")

        var broken = row(store, 1)
        compare(broken.name, "Video file 8DEAB8")            // the same file, tried twice
        verify(broken.failed)
        compare(broken.stateWords, "Failed")
        compare(broken.howWords, "Being converted to fit this device")
        verify(broken.converted)
        compare(broken.graphicsWords, "Using the server's graphics card")
        compare(broken.whereWords, "Over the internet")
        compare(broken.qualityWords, "About 6 Mbps")
        compare(broken.whenWords, "Failed 1 hour ago")
        verify(broken.hasProblem)
        compare(broken.problemWords, "The server could not start converting it.")
        compare(broken.problemDetail, "startup_failed: ffmpeg exited before playlist was ready: exit status: 1")
        compare(broken.stopQuestion, "Clear Video file 8DEAB8? It has already failed. This frees the space it used on the server.")
    }

    function test_playing_videos_come_first_in_the_servers_order() {
        var store = loadedStore([
            failedOne({ id: "f1" }), playingOne({ id: "p1" }), failedOne({ id: "f2" }), playingOne({ id: "p2" })
        ])
        compare(JSON.stringify(store.videos.toList().map(function(v) { return v.id })), JSON.stringify(["p1", "p2", "f1", "f2"]))
        compare(store.summaryWords, "2 playing, 2 failed")
    }

    function test_an_empty_list() {
        var store = loadedStore([])
        verify(store.isEmpty)
        compare(store.count, 0)
        compare(store.emptyWords, "Nothing is playing.")
        compare(store.summaryWords, "Nothing is playing.")
    }

    function test_every_way_of_playing() {
        var expected = {
            direct_play: ["Playing the file as it is", false, ""],
            direct_stream: ["Playing the file as it is, repacked for streaming", false, ""],
            audio_transcode: ["Sound being converted to fit this device", true, "Using the server's processor"],
            subtitle_transcode: ["Being converted to show its subtitles", true, "Using the server's processor"],
            video_transcode: ["Being converted to fit this device", true, "Using the server's processor"],
            adaptive_transcode: ["Being converted, with the quality following the connection", true, "Using the server's processor"],
            something_new: ["Being played", true, "Using the server's processor"]
        }
        for (var mode in expected) {
            var video = wordsFor(playingOne({ mode: mode }))
            compare(video.howWords, expected[mode][0], mode)
            compare(video.converted, expected[mode][1], mode)
            compare(video.graphicsWords, expected[mode][2], mode)
        }
        compare(wordsFor(playingOne({ mode: "video_transcode", hardware: null })).graphicsWords, "Using the server's processor")
        compare(wordsFor(playingOne({ mode: "video_transcode", hardware: { enabled: true, api: "nvenc" } })).graphicsWords, "Using the server's graphics card")
    }

    function test_speed_where_and_subtitles() {
        compare(wordsFor(playingOne({ mode: "video_transcode", transcode_speed: 1.53, bandwidth_estimate_bps: 25000000 })).qualityWords,
                "About 25 Mbps · Converting 1.5 times as fast as it plays")
        compare(wordsFor(playingOne({ mode: "video_transcode", transcode_speed: 0.84, bandwidth_estimate_bps: 640000 })).qualityWords,
                "About 640 kbps · Converting slower than it plays (0.8 times), so it may stop to catch up")
        // a file played as it is converts nothing, whatever the number says
        compare(wordsFor(playingOne({ transcode_speed: 2, bandwidth_estimate_bps: null })).qualityWords, "Speed not known yet")
        compare(wordsFor(playingOne({ network_type: null })).whereWords, "")
        compare(wordsFor(playingOne({ selected_tracks: { video: 0, audio: 1, subtitle: 3 } })).subtitlesWords, "With subtitles")
        compare(wordsFor(playingOne({ selected_tracks: null })).subtitlesWords, "")
    }

    function test_every_reason_a_video_can_fail() {
        var expected = {
            unsupported_codec: "This device cannot play this kind of video, and it could not be converted.",
            unsupported_subtitle: "The chosen subtitles could not be shown.",
            hdr_unsupported: "This device cannot show the file's HDR picture.",
            transcode_disabled: "It needed converting, and converting is turned off on the server.",
            capacity_exhausted: "The server was too busy to play it.",
            hardware_unavailable: "The server's graphics card could not be used.",
            source_unreadable: "The server could not read the file.",
            ffmpeg_startup_failed: "The server could not start converting it.",
            hls_artifact_missing: "Parts of the converted video went missing on the server.",
            session_expired: "It stopped after a long time with nothing playing.",
            auth_denied: "It was turned away because the sign-in was not accepted.",
            not_a_code_we_know: "Something went wrong while playing it."
        }
        for (var code in expected) {
            var video = wordsFor(failedOne({ error_taxonomy: code }))
            compare(video.problemWords, expected[code], code)
            verify(video.problemWords.indexOf("_") < 0)
        }
        var quiet = wordsFor(failedOne({ error_taxonomy: null, last_error: null }))
        verify(quiet.hasProblem)
        compare(quiet.problemWords, "Something went wrong while playing it.")
        // still playing, with a problem the server noted on the way
        var bumpy = wordsFor(playingOne({ last_error: "segment late" }))
        verify(bumpy.hasProblem)
        verify(!bumpy.failed)
        compare(bumpy.problemWords, "There was a problem while playing it.")
        compare(bumpy.problemDetail, "segment late")
    }

    function test_names_for_videos() {
        compare(wordsFor(playingOne({ media_file_id: "" })).name, "A video")
        compare(wordsFor(playingOne({ media_file_id: "ab-12" })).name, "Video file AB12")
        compare(wordsFor(playingOne({ id: "" })).canStop, false)
    }

    function test_times_by_the_servers_clock_and_its_formats() {
        testCase.idleAfter = 1e12                                     // the words for time alone
        // this computer's clock is a day out; the server's own answer time is what counts
        testCase.now = Date.parse("2026-11-21T18:00:00Z")
        compare(wordsFor(playingOne({ updated_at: "2026-11-20 17:48:00" })).whenWords, "Last active 12 minutes ago")
        compare(wordsFor(playingOne({ updated_at: "2026-11-20 17:59:00" })).whenWords, "Last active 1 minute ago")
        compare(wordsFor(playingOne({ updated_at: "2026-11-20 15:00:00+00" })).whenWords, "Last active 3 hours ago")
        compare(wordsFor(playingOne({ updated_at: "2026-11-20T17:00:00.5+00:00" })).whenWords, "Last active 1 hour ago")
        compare(wordsFor(playingOne({ updated_at: "2026-11-18 17:00:00" })).whenWords, "Last active 2 days ago")
        compare(wordsFor(playingOne({ updated_at: "2026-11-19 17:00:00" })).whenWords, "Last active 1 day ago")
        compare(wordsFor(playingOne({ updated_at: null })).whenWords, "")
        compare(wordsFor(playingOne({ updated_at: "not a time" })).whenWords, "")
        // with no answer time, this computer's clock
        testCase.now = Date.parse("2026-11-20T18:30:00Z")
        var store = makeStore()
        store.load()
        apiClient.serverSays({ sessions: [playingOne({ updated_at: "2026-11-20 18:00:00" })] })
        compare(row(store, 0).whenWords, "Last active 30 minutes ago")
    }

    function test_times_are_worked_out_again_when_the_part_comes_back_into_sight() {
        var store = loadedStore()
        store.active = true
        compare(row(store, 0).whenWords, "Last active just now")
        var removed = createTemporaryObject(spyComponent, testCase, { target: store.videos, signalName: "rowsRemoved" })
        var reset = createTemporaryObject(spyComponent, testCase, { target: store.videos, signalName: "modelReset" })
        testCase.now += 12 * 60000
        compare(row(store, 0).whenWords, "Last active just now")      // nothing ticks by itself
        store.active = false
        compare(row(store, 0).whenWords, "Last active just now")
        store.active = true
        compare(row(store, 0).whenWords, "Open, but idle for 12 minutes")
        compare(row(store, 0).stateWords, "Idle")
        compare(row(store, 1).whenWords, "Failed 1 hour ago")
        compare(removed.count, 0)                                     // the same rows, changed in place
        compare(reset.count, 0)
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 1)   // working out times asks nothing
    }
    Component { id: spyComponent; SignalSpy {} }

    function test_a_failed_first_load_says_so_and_can_be_tried_again() {
        var store = makeStore()
        store.load()
        apiClient.answer("The server did not answer")
        verify(store.failed)
        verify(!store.loaded)
        verify(!store.loading)
        compare(store.failure, "The server did not answer")
        compare(store.failedWords, "Could not check which videos are playing.")
        compare(store.count, 0)
        verify(!store.isEmpty)                                        // not "Nothing is playing."
        store.load()
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 2)
        verify(store.loading)
        apiClient.serverSays(listOf([playingOne()]))
        verify(store.loaded)
        verify(!store.failed)
        compare(store.failure, "")
        compare(store.count, 1)
    }

    function test_a_later_check_that_fails_changes_nothing() {
        var store = loadedStore()
        store.load()
        apiClient.answer("The server did not answer")
        verify(store.loaded)
        verify(!store.failed)
        compare(store.failure, "")
        compare(store.count, 2)
        compare(row(store, 0).name, "Video file 8DEAB8")
    }

    function test_a_first_load_dropped_by_a_sign_out_is_not_a_failure() {
        var store = makeStore()
        store.load()
        var ticket = apiClient.ticketOf("fetchPlaybackAdminDiagnostics")
        apiClient.waiting = []
        apiClient.requestFinished(ticket, false, { ticket: ticket, ok: false, cancelled: true, failures: [] })
        verify(!store.failed)
        verify(!store.loading)
    }

    function test_check_again_is_one_plain_call() {
        var store = loadedStore()
        apiClient.forget()
        var checking = createTemporaryObject(askComponent, host)
        verify(checking.run(function() { store.checkAgain() }))
        compare(apiClient.calls.length, 1)
        compare(apiClient.last("fetchPlaybackAdminDiagnostics").ticket, checking.ticket)
        apiClient.playbackAdminDiagnosticsLoading = true
        verify(store.checking)
        apiClient.playbackAdminDiagnosticsLoading = false
        apiClient.serverSays(listOf([failedOne()]))
        verify(checking.done)
        compare(store.count, 1)
        verify(row(store, 0).failed)
    }

    function test_stop_looks_first_then_sends_the_one_video_and_shows_the_list_the_server_gives_next() {
        var store = loadedStore()
        apiClient.forget()
        var video = row(store, 0)
        verify(store.stop(video.id))
        // first the list again, under the stop's own ticket, and no stop yet
        compare(apiClient.calls.length, 1)
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 1)
        compare(apiClient.ticketOf("fetchPlaybackAdminDiagnostics"), store.stopping.ticket)
        compare(apiClient.outsideTickets, 0)
        verify(store.stopping.busy)
        verify(store.checking)                                        // "Check again" waits
        compare(store.stoppingId, "ee5f94e9-c64c-5371-8cc3-79f61e19e254")
        verify(!store.stop(video.id))                                 // a second press does nothing
        verify(!store.stop(row(store, 1).id))
        compare(apiClient.calls.length, 1)
        // still there: now the stop, for that one video
        apiClient.serverSays(listOf([playingOne(), failedOne()]))
        compare(apiClient.sent("stopPlaybackAdminSession"), 1)
        compare(JSON.stringify(apiClient.last("stopPlaybackAdminSession").args), JSON.stringify(["ee5f94e9-c64c-5371-8cc3-79f61e19e254"]))
        compare(apiClient.ticketOf("stopPlaybackAdminSession"), store.stopping.ticket)
        verify(store.stopping.busy)                                   // busy from the press to the stop's answer
        verify(!store.stopping.done)
        compare(store.count, 2)                                       // nothing pretends it stopped
        verify(!store.stop(video.id))
        compare(apiClient.calls.length, 2)
        // the client asks for the list again under the same ticket, then the ticket is answered
        apiClient.serverSays(listOf([failedOne()]))
        verify(!store.stopping.busy)
        verify(store.stopping.done)
        compare(store.count, 1)
        compare(row(store, 0).id, "7f3c1a9e-5d2b-5e60-8b4a-0c6e2d9f1b37")
        compare(store.summaryWords, "1 failed")
        // its line has gone, and its "Stopped" with it: the row says it instead
        compare(store.endedNote, "Video file 8DEAB8 was stopped.")
        compare(apiClient.calls.length, 2)
        store.checkAgain()
        compare(store.endedNote, "")
        // a failed video is cleared, and said so
        apiClient.forget()
        verify(store.stop(row(store, 0).id))
        apiClient.serverSays(listOf([failedOne()]))
        apiClient.serverSays(listOf([]))
        verify(store.stopping.done)
        compare(store.endedNote, "Video file 8DEAB8 was cleared.")
    }

    // The stop worked, but the list after it did not come.
    function test_a_stop_whose_list_did_not_come_does_not_leave_the_video_playing() {
        var store = loadedStore()
        apiClient.forget()
        verify(store.stop(row(store, 0).id))
        apiClient.serverSays(listOf([playingOne(), failedOne()]))
        compare(apiClient.sent("stopPlaybackAdminSession"), 1)
        verify(apiClient.answer("Connection refused", store.stopping.ticket, "/api/v1/playback/admin/sessions", true) !== 0)
        verify(store.stopping.done)
        verify(store.stopping.stale)
        compare(store.stopping.error, "")
        // the server has ended it: not shown as playing, with "Stop…" on it
        compare(store.count, 1)
        compare(row(store, 0).id, "7f3c1a9e-5d2b-5e60-8b4a-0c6e2d9f1b37")
        compare(store.playingCount, 0)
        compare(store.endedNote, "Video file 8DEAB8 was stopped.")
        // and the list is asked for again in the background, inside its own ticket
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 2)
        compare(apiClient.outsideTickets, 0)
        compare(apiClient.sent("stopPlaybackAdminSession"), 1)       // the stop is not sent again
        apiClient.serverSays(listOf([failedOne()]))
        compare(store.count, 1)
        compare(store.endedNote, "Video file 8DEAB8 was stopped.")
    }

    function test_a_video_gone_before_the_stop_is_not_stopped_and_that_is_said() {
        var store = loadedStore()
        apiClient.forget()
        verify(store.stop(row(store, 0).id))
        apiClient.serverSays(listOf([failedOne()]))                   // it had ended meanwhile
        compare(apiClient.sent("stopPlaybackAdminSession"), 0)
        verify(!store.stopping.busy)
        verify(!store.stopping.done)                                  // not "Stopped": nothing was stopped
        compare(store.stopping.error, "")
        compare(store.endedNote, "That video had already ended.")
        compare(store.count, 1)
        store.checkAgain()
        compare(store.endedNote, "")
    }

    function test_what_a_failed_stop_says() {
        var store = loadedStore()
        // the stop itself turned away for a video that is gone
        verify(store.stop(row(store, 0).id))
        apiClient.serverSays(listOf([playingOne(), failedOne()]))
        var lists = apiClient.sent("fetchPlaybackAdminDiagnostics")
        apiClient.answer("invalid session")
        compare(store.stopping.error, "Could not stop this video. It may have ended already.")
        compare(store.count, 2)                                       // the list is not changed by a guess
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), lists + 1)   // it is asked for again instead
        verify(store.loading || store.checking)
        apiClient.serverSays(listOf([playingOne(), failedOne()]))

        // a stop the server failed for a reason of its own
        verify(store.stop(row(store, 0).id))
        apiClient.serverSays(listOf([playingOne(), failedOne()]))
        apiClient.answer("internal_error")
        compare(store.stopping.error, "Could not stop this video. Check again in a moment.")
        apiClient.serverSays(listOf([playingOne(), failedOne()]))

        // the look before it failed: nothing is stopped, and the words are not "ended already"
        apiClient.forget()                                            // nothing is waiting now
        verify(store.stop(row(store, 0).id))
        apiClient.answer("Connection refused")
        compare(store.stopping.error, "Could not stop this video. The server did not answer.")
        verify(store.stop(row(store, 0).id))
        apiClient.answer("invalid session")
        compare(store.stopping.error, "Could not stop this video. You are signed out.")
        compare(apiClient.sent("stopPlaybackAdminSession"), 0)
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 2)   // no list asked for after a look
        compare(store.stopProblem({ cancelled: true, failures: [] }), "")
        compare(store.stopProblem({ failures: [] }), "Could not stop this video. Check again in a moment.")
    }

    function test_try_again_asks_the_person_again_and_sends_nothing_itself() {
        var store = loadedStore()
        var asked = 0
        verify(store.stop(row(store, 0).id, function() { asked += 1 }))
        apiClient.serverSays(listOf([playingOne(), failedOne()]))
        apiClient.answer("internal_error")
        apiClient.serverSays(listOf([playingOne(), failedOne()]))     // the list asked for after it
        apiClient.forget()
        verify(store.stopping.offersRetry)
        verify(store.stopping.retry())
        compare(asked, 1)
        wait(20)
        compare(apiClient.sent("stopPlaybackAdminSession"), 0)
        // with no way to ask again there is no "Try again"
        verify(store.stop(row(store, 0).id))
        apiClient.serverSays(listOf([playingOne(), failedOne()]))
        apiClient.answer("internal_error")
        verify(!store.stopping.offersRetry)
        verify(!store.stopping.retry())
        compare(apiClient.sent("stopPlaybackAdminSession"), 1)
    }

    function test_a_stop_under_way_is_let_go_for_another_profile() {
        var store = loadedStore()
        apiClient.forget()
        verify(store.stop(row(store, 0).id))
        apiClient.activeProfileId = "profile-2"
        apiClient.sessionStateChanged()
        compare(store.stoppingId, "")
        verify(!store.stopping.busy)                                  // the next person's buttons are not held off
        verify(!store.checking)
        apiClient.serverSays(listOf([playingOne()]))                  // the look comes back after all
        compare(apiClient.sent("stopPlaybackAdminSession"), 0)
        compare(store.endedNote, "")
    }

    function test_a_video_not_heard_from_for_a_while_is_idle_not_playing() {
        var store = loadedStore([
            playingOne({ id: "p", updated_at: "2026-11-20 15:00:00" }), playingOne({ id: "q" }), failedOne({ id: "f" })
        ])
        compare(JSON.stringify(store.videos.toList().map(function(v) { return v.id })), JSON.stringify(["q", "p", "f"]))
        compare(store.summaryWords, "1 playing, 1 idle, 1 failed")
        compare(store.playingCount, 1)
        compare(store.idleCount, 1)
        var idle = row(store, 1)
        verify(idle.idle)
        verify(!idle.playing)
        verify(!idle.failed)
        compare(idle.stateWords, "Idle")
        compare(idle.whenWords, "Open, but idle for 3 hours")
        compare(idle.stopQuestion, "Clear Video file 8DEAB8? It has not been heard from for a while. This frees the space it used on the server.")
        verify(!row(store, 0).idle)
        verify(!row(store, 2).idle)                                   // a failed one is failed, however old
        compare(wordsFor(playingOne({ updated_at: "2026-11-20 17:56:00" })).stateWords, "Playing")
        var five = wordsFor(playingOne({ updated_at: "2026-11-20 17:55:00" }))
        compare(five.stateWords, "Idle")
        compare(five.whenWords, "Open, but idle for 5 minutes")
        compare(wordsFor(playingOne({ updated_at: "2026-11-19 17:00:00" })).whenWords, "Open, but idle for 1 day")
        compare(wordsFor(playingOne({ updated_at: null })).stateWords, "Playing")   // no time: not guessed
    }

    function test_a_sign_out_or_another_profile_forgets_the_videos() {
        var store = loadedStore()
        apiClient.authToken = "refreshed-token"                       // a new token for the same person
        compare(store.count, 2)
        verify(store.loaded)
        apiClient.activeProfileId = "profile-2"
        apiClient.sessionStateChanged()
        compare(store.count, 0)
        verify(!store.loaded)

        store.load()
        apiClient.serverSays(listOf([playingOne()]))
        compare(store.count, 1)
        store.load()                                                  // a check still on its way...
        apiClient.authToken = ""                                      // ...when the person signs out
        compare(store.count, 0)
        verify(!store.loaded)
        verify(!store.loading)
        apiClient.answer("Signed out")
        verify(!store.failed)                                         // the old answer is let go
        store.load()
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 3)   // and nothing is asked signed out
    }

    // ---- a request that never answers ----

    function test_a_first_load_that_never_answers_says_so_and_lets_go() {
        var store = makeStore()
        store.loadLimit = 50
        store.load()
        var first = store.loadTicket
        verify(store.loading)
        tryVerify(function() { return store.failed })
        verify(!store.loaded)                                         // failed, not loaded: nothing asks again by itself
        verify(!store.loading)
        verify(!store.checking)
        compare(store.loadTicket, 0)
        compare(store.failure, "The request timed out.")             // said as "The server did not answer."
        wait(80)
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 1)
        store.load()                                                  // "Try again" can be sent
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 2)
        var second = store.loadTicket
        // the first answer still comes: its list is the person's own, and it is shown, but it
        // does not answer the second look
        apiClient.playbackAdminDiagnostics = listOf([playingOne()])
        apiClient.answer(null, first)
        verify(store.loaded)
        compare(store.count, 1)
        compare(store.loadTicket, second)
        apiClient.answer(null, second)
        compare(store.loadTicket, 0)
    }

    function test_a_later_look_that_never_answers_changes_nothing_shown() {
        var store = loadedStore()
        store.loadLimit = 50
        store.load()
        verify(store.checking)
        tryVerify(function() { return !store.checking })
        verify(store.loaded)
        verify(!store.failed)
        compare(store.failure, "")
        compare(store.count, 2)
        store.load()
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 3)
    }

    // The client's own "loading" that never ends does not keep "Check again" off for good.
    function test_a_list_the_client_never_finishes_does_not_hold_check_again() {
        var store = loadedStore()
        store.loadLimit = 50
        apiClient.playbackAdminDiagnosticsLoading = true
        verify(store.checking)
        tryVerify(function() { return !store.checking })
        apiClient.playbackAdminDiagnosticsLoading = false
        apiClient.playbackAdminDiagnosticsLoading = true             // a new one is waited for again
        verify(store.checking)
        apiClient.playbackAdminDiagnosticsLoading = false
        verify(!store.checking)
    }

    // The look a stop takes first never answers: nothing was stopped, and that is said; the
    // buttons come back, and "Try again" asks the person again.
    function test_a_stop_whose_look_never_answers_stops_nothing_and_says_so() {
        var store = loadedStore()
        store.loadLimit = 50
        apiClient.forget()
        var asked = 0
        verify(store.stop(row(store, 0).id, function() { asked += 1 }))
        var look = store.stopping.ticket
        verify(store.stopping.busy)
        tryVerify(function() { return !store.stopping.busy })
        compare(store.stopping.error, "Could not stop this video. The server did not answer, so nothing was stopped.")
        compare(store.stopStep, "")
        verify(!store.checking)
        compare(apiClient.sent("stopPlaybackAdminSession"), 0)
        verify(store.stopping.offersRetry)
        verify(store.stopping.retry())
        compare(asked, 1)
        // the look still comes: it starts no stop
        apiClient.playbackAdminDiagnostics = listOf([playingOne(), failedOne()])
        apiClient.answer(null, look)
        wait(20)
        compare(apiClient.sent("stopPlaybackAdminSession"), 0)
        verify(store.stop(row(store, 0).id))                          // a new stop can start
    }

    // The stop itself never answers: it may have worked, so that is what is said. Nothing stays
    // busy, and "Check again" shows how it stands.
    function test_a_stop_that_never_answers_says_it_is_not_known() {
        var store = loadedStore()
        store.loadLimit = 30
        store.stopLimit = 60
        apiClient.forget()
        verify(store.stop(row(store, 0).id))
        apiClient.serverSays(listOf([playingOne(), failedOne()]))
        compare(apiClient.sent("stopPlaybackAdminSession"), 1)
        compare(store.stopping.limit, 60)                             // the stop has the longer wait
        var stopTicket = store.stopping.ticket
        tryVerify(function() { return !store.stopping.busy })
        compare(store.stopping.error, "No answer came, so it is not known whether this worked. Check again to see how it stands.")
        verify(!store.checking)
        compare(store.count, 2)                                       // nothing pretends it stopped
        // the stop's answer still comes: it says nothing on the row
        apiClient.answer(null, stopTicket)
        compare(store.stopping.error, "No answer came, so it is not known whether this worked. Check again to see how it stands.")
        verify(!store.stopping.done)
        verify(store.stop(row(store, 1).id))                          // another stop can start
        compare(store.stopping.limit, 30)                             // its look waits only as long as a look
    }
}
