import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// Two parts of the Advanced group of the rebuilt Settings screen, with their real stores, on a
// stand-in client: "Playing now" (the person's own videos, "Stop…" after a question and a look
// at the list, "Check again") and "This app" (the online account's address, saved only on "Save", and the formats
// this computer can play, with a way back to the built-in list).
TestCase {
    id: testCase
    name: "GlasshouseSettingsAdvancedPlayingApp"
    when: windowShown

    Support.SettingsClient {
        id: apiClient
        // The server's list as the real client takes it in, then the ticket's own answer.
        function serverSays(answerBody, ticket) {
            says({ playbackAdminDiagnostics: answerBody })
            return answer(undefined, ticket)
        }
    }
    Support.SettingsSession { id: sessionManager }
    Support.SettingsDiscovery { id: serverDiscovery }
    Support.SettingsOnline { id: controlPlaneClient }

    Window {
        id: testWindow
        width: 1280; height: 900
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component {
        id: myGroup
        Settings.SettingsPane {
            groupId: "advanced"
            Settings.AdvancedPlayingPart {}
            Settings.AdvancedAppPart {}
        }
    }
    Component { id: emptyGroup; Settings.SettingsPane {} }
    Component {
        id: pageComponent
        Settings.SettingsPage {
            anchors.fill: parent
            open: "advanced"
            groupSources: ({
                "library": emptyGroup, "playback": emptyGroup, "privacy": emptyGroup, "sources": emptyGroup,
                "people": emptyGroup, "server": emptyGroup, "advanced": myGroup
            })
        }
    }

    property double now: Date.parse("2026-11-20T18:00:00Z")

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
            updated_at: "2026-11-20 17:58:40",
            stop_url: "/api/v1/sessions/ee5f94e9-c64c-5371-8cc3-79f61e19e254/end"
        }, change || ({}))
    }
    function failedOne(change) {
        return Object.assign({
            id: "7f3c1a9e-5d2b-5e60-8b4a-0c6e2d9f1b37", user_id: "04b3a3fa-56cc-5a6c-a14f-318951b7ee5b",
            media_file_id: "3c1d77aa-e5cf-5907-aefe-ab1d2b261eee", server_id: "6ac282c6-9c88-5f88-a150-4422df0ab757",
            mode: "video_transcode", delivery: "hls_fmp4", state: "error", network_type: "wan",
            selected_tracks: { video: 0, audio: 1, subtitle: null }, transcode_speed: null,
            hardware: { enabled: true, api: "vaapi", decoder: "vaapi", encoder: "h264_vaapi", fallback: "software" },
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
        apiClient.homeRole = "owner"
        apiClient.capabilities = ["settings_view", "settings_manage", "library_scan", "live_manage"]
        apiClient.playbackAdminDiagnostics = ({})
        apiClient.playbackAdminDiagnosticsLoading = false
        sessionManager.reset()
        controlPlaneClient.authToken = ""
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    // The page with Advanced open and, unless `waiting`, the server's first list in.
    function makePage(sessions, waiting) {
        var page = createTemporaryObject(pageComponent, host)
        verify(page !== null)
        page.playing.clock = function() { return testCase.now }
        apiClient.settleFacts()                              // what the page asks for its own list
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 1)
        if (waiting !== true) {
            apiClient.serverSays(listOf(sessions === undefined ? [playingOne(), failedOne()] : sessions))
        }
        waitForRendering(page)
        return page
    }
    function child(item, name) {
        var found = findChild(item, name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    function group(page) { return findChild(page, "settingsLoader:advanced").item }
    function row(page, name) { return child(group(page), "setting:" + name) }
    function video(page, id) { return findChild(group(page), "video:" + id) }
    function bring(page, name) {
        verify(group(page).reveal(name))
        waitForRendering(page)
    }
    function sheetOf(page) { return page.sheet }
    function sheetButton(page, name) { return child(page.sheet.contentItem, name) }
    function stopOf(page, id) {
        var line = video(page, id)
        verify(line !== null, "no line for " + id)
        return child(line, "videoStop")
    }
    // The box inside a Field that takes the keyboard, and what a screen reader calls it.
    function inputOf(item) {
        for (var i = 0; i < item.children.length; ++i) {
            var one = item.children[i]
            if (one.cursorPosition !== undefined && one.echoMode !== undefined) {
                return one
            }
            var deeper = inputOf(one)
            if (deeper !== null) {
                return deeper
            }
        }
        return null
    }
    // Presses "Stop…" on a line and says yes to the question.
    function stopAndAccept(page, id) {
        mouseClick(stopOf(page, id))
        tryVerify(function() { return sheetOf(page).opened })
        mouseClick(sheetButton(page, "confirmAccept"))
        tryVerify(function() { return !sheetOf(page).visible })
    }
    function typeInto(page, field, text) {
        mouseClick(field, field.width / 2, 16)
        keySequence(StandardKey.SelectAll)
        keyClick(Qt.Key_Backspace)
        for (var i = 0; i < text.length; ++i) {
            keyClick(text.charAt(i))
        }
        waitForRendering(page)
    }
    readonly property string playId: "ee5f94e9-c64c-5371-8cc3-79f61e19e254"
    readonly property string failId: "7f3c1a9e-5d2b-5e60-8b4a-0c6e2d9f1b37"

    // ---- Playing now ----

    function test_the_list_is_asked_for_once_and_shown_in_plain_words() {
        var page = makePage(undefined, true)
        compare(apiClient.outsideTickets, 0)
        verify(!row(page, "advanced.playing").visible)       // nothing made up before the answer
        verify(!child(group(page), "section:playing-now").visible)
        var notice = child(group(page), "loadNotice")
        tryVerify(function() { return notice.visible })
        compare(child(notice, "loadNoticeLoading").text, "Checking which videos are playing…")
        verify(row(page, "advanced.online-address").visible) // what is kept on this computer is there at once
        apiClient.serverSays(listOf([playingOne(), failedOne()]))
        verify(!notice.visible)
        verify(row(page, "advanced.playing").visible)

        var playing = video(page, playId)
        compare(child(playing, "subRowTitle").text, "Video file 8DEAB8")
        compare(child(playing, "subRowDetail").text,
                "Playing the file as it is · On your home network\nAbout 8.7 Mbps\nLast active 1 minute ago")
        compare(child(playing, "statusWord").text, "Playing")
        compare(child(playing, "videoState").tone, "good")
        verify(!child(playing, "subRowProblem").visible)
        verify(!child(playing, "subRowFine").visible)
        compare(child(playing, "videoStop").text, "Stop…")

        var broken = video(page, failId)
        compare(child(broken, "subRowTitle").text, "Video file 3C1D77")
        compare(child(broken, "subRowDetail").text,
                "Being converted to fit this device · Using the server's graphics card · Over the internet\nAbout 6 Mbps\nFailed 1 hour ago")
        compare(child(broken, "statusWord").text, "Failed")
        compare(child(broken, "videoState").tone, "bad")
        compare(child(broken, "subRowProblem").text, "The server could not start converting it.")
        // the server's own words, small and grey, for someone who may change settings
        verify(child(broken, "subRowFine").visible)
        compare(child(broken, "subRowFine").text, "startup_failed: ffmpeg exited before playlist was ready: exit status: 1")
        compare(child(broken, "videoStop").text, "Clear…")
        verify(!child(group(page), "videosEmpty").visible)
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 1)
        compare(apiClient.sent("stopPlaybackAdminSession"), 0)   // showing the list stops nothing
    }

    function test_nothing_playing_says_so() {
        var page = makePage([])
        var empty = child(group(page), "videosEmpty")
        verify(empty.visible)
        compare(empty.text, "Nothing is playing.")
        verify(row(page, "advanced.playing").visible)
    }

    function test_a_first_load_that_fails_says_so_and_can_be_tried_again() {
        var page = makePage(undefined, true)
        apiClient.answer("Connection refused")
        var notice = child(group(page), "loadNotice")
        verify(notice.failed)
        compare(child(notice, "loadNoticeFailed").text, "Could not check which videos are playing. The server did not answer.")
        verify(!row(page, "advanced.playing").visible)
        waitForRendering(page)
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 2)
        mouseClick(child(notice, "loadNoticeAgain"))         // busy: a second press asks for nothing
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 2)
        apiClient.serverSays(listOf([playingOne()]))
        verify(!notice.visible)
        verify(row(page, "advanced.playing").visible)
    }

    function test_stop_asks_first_and_refusing_sends_nothing() {
        var page = makePage()
        bring(page, "advanced.playing")
        mouseClick(stopOf(page, playId))
        var sheet = sheetOf(page)
        tryVerify(function() { return sheet.opened })
        compare(sheetButton(page, "confirmTitle").text, "Stop Video file 8DEAB8?")
        compare(sheetButton(page, "confirmMessage").text, "If it is playing on a screen now, it stops there.")
        compare(sheetButton(page, "confirmAccept").text, "Stop")
        verify(sheet.destructive)
        mouseClick(sheetButton(page, "confirmCancel"))
        tryVerify(function() { return !sheet.visible })
        wait(20)
        compare(apiClient.sent("stopPlaybackAdminSession"), 0)
        verify(!stopOf(page, playId).busy)
    }

    function test_stop_looks_first_sends_the_one_video_once_and_the_line_waits_for_the_server() {
        var page = makePage()
        bring(page, "advanced.playing")
        mouseClick(stopOf(page, playId))
        var sheet = sheetOf(page)
        tryVerify(function() { return sheet.opened })
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 1)   // the question comes first
        mouseClick(sheetButton(page, "confirmAccept"))
        tryVerify(function() { return !sheet.visible })
        // first a look at the list, and no stop yet
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 2)
        compare(apiClient.sent("stopPlaybackAdminSession"), 0)
        compare(apiClient.outsideTickets, 0)
        var button = stopOf(page, playId)
        verify(button.busy)
        verify(!stopOf(page, failId).busy)                   // busy only on the line that was pressed
        verify(!stopOf(page, failId).enabled)                // and one stop at a time
        verify(!child(group(page), "checkAgain").enabled)
        waitForRendering(page)
        mouseClick(button)                                   // a second press does nothing
        wait(20)
        verify(!sheet.visible)
        apiClient.serverSays(listOf([playingOne(), failedOne()]))     // still there
        compare(apiClient.sent("stopPlaybackAdminSession"), 1)
        compare(JSON.stringify(apiClient.last("stopPlaybackAdminSession").args), JSON.stringify([playId]))
        verify(stopOf(page, playId).busy)                    // busy from the press to the stop's answer
        verify(video(page, playId) !== null)                 // nothing pretends it stopped
        mouseClick(stopOf(page, playId))
        wait(20)
        verify(!sheet.visible)
        compare(apiClient.sent("stopPlaybackAdminSession"), 1)
        // the client asks for the list again under the same ticket; it comes without the video
        apiClient.serverSays(listOf([failedOne()]))
        tryVerify(function() { return video(page, playId) === null })
        verify(video(page, failId) !== null)
        verify(!child(video(page, failId), "subRowFailure").visible)
        verify(stopOf(page, failId).enabled)
        // the line went with its "Stopped": the row says it instead, until the next look
        var playing = row(page, "advanced.playing")
        verify(child(playing, "rowDetail").visible)
        compare(child(playing, "rowDetail").text, "Video file 8DEAB8 was stopped.")
        waitForRendering(page)
        mouseClick(child(group(page), "checkAgain"))
        verify(!child(playing, "rowDetail").visible)
    }

    function test_a_video_that_had_ended_is_not_stopped_and_the_row_says_so() {
        var page = makePage()
        bring(page, "advanced.playing")
        stopAndAccept(page, playId)
        apiClient.serverSays(listOf([failedOne()]))          // gone before the stop was sent
        compare(apiClient.sent("stopPlaybackAdminSession"), 0)
        tryVerify(function() { return video(page, playId) === null })
        var playing = row(page, "advanced.playing")
        verify(child(playing, "rowDetail").visible)
        compare(child(playing, "rowDetail").text, "That video had already ended.")
        verify(!child(playing, "rowProblem").visible)
        verify(stopOf(page, failId).enabled)
        waitForRendering(page)
        mouseClick(child(group(page), "checkAgain"))
        verify(!child(playing, "rowDetail").visible)         // a new look puts it away
    }

    function test_clearing_a_failed_video_asks_with_its_own_words() {
        var page = makePage()
        bring(page, "advanced.playing")
        mouseClick(stopOf(page, failId))
        var sheet = sheetOf(page)
        tryVerify(function() { return sheet.opened })
        compare(sheetButton(page, "confirmTitle").text, "Clear Video file 3C1D77?")
        compare(sheetButton(page, "confirmMessage").text, "It has already failed. This frees the space it used on the server.")
        compare(sheetButton(page, "confirmAccept").text, "Clear")
        verify(!sheet.destructive)
        mouseClick(sheetButton(page, "confirmAccept"))
        tryVerify(function() { return !sheet.visible })
        apiClient.serverSays(listOf([playingOne(), failedOne()]))
        compare(JSON.stringify(apiClient.last("stopPlaybackAdminSession").args), JSON.stringify([failId]))
    }

    function test_a_video_idle_for_hours_is_not_called_playing() {
        var page = makePage([playingOne({ updated_at: "2026-11-20 15:00:00" })])
        bring(page, "advanced.playing")
        var idle = video(page, playId)
        compare(child(idle, "statusWord").text, "Idle")
        compare(child(idle, "videoState").tone, "quiet")
        verify(child(idle, "subRowDetail").text.indexOf("Open, but idle for 3 hours") >= 0)
        compare(child(idle, "videoStop").text, "Clear…")
        mouseClick(stopOf(page, playId))
        tryVerify(function() { return sheetOf(page).opened })
        compare(sheetButton(page, "confirmTitle").text, "Clear Video file 8DEAB8?")
        compare(sheetButton(page, "confirmMessage").text, "It has not been heard from for a while. This frees the space it used on the server.")
        compare(sheetButton(page, "confirmAccept").text, "Clear")
        mouseClick(sheetButton(page, "confirmCancel"))
        tryVerify(function() { return !sheetOf(page).visible })
    }

    function test_a_failed_stop_is_said_on_its_line_and_try_again_asks_again() {
        var page = makePage()
        bring(page, "advanced.playing")
        stopAndAccept(page, playId)
        apiClient.serverSays(listOf([playingOne(), failedOne()]))
        apiClient.answer("invalid session")
        var line = video(page, playId)
        verify(child(line, "subRowFailure").visible)
        compare(child(line, "subRowFailureText").text, "Could not stop this video. It may have ended already.")
        verify(!child(video(page, failId), "subRowFailure").visible)
        verify(!stopOf(page, playId).busy)
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 3)   // the list may be out of date
        verify(!child(row(page, "advanced.playing"), "rowProblem").visible)   // not the row's own problem
        apiClient.serverSays(listOf([playingOne(), failedOne()]))
        // "Try again" asks the question again and sends nothing by itself
        var again = child(video(page, playId), "subRowTryAgain")
        verify(again.visible)
        waitForRendering(page)
        mouseClick(again)
        tryVerify(function() { return sheetOf(page).opened })
        compare(sheetButton(page, "confirmTitle").text, "Stop Video file 8DEAB8?")
        wait(20)
        compare(apiClient.sent("stopPlaybackAdminSession"), 1)
        mouseClick(sheetButton(page, "confirmAccept"))
        tryVerify(function() { return !sheetOf(page).visible })
        apiClient.serverSays(listOf([playingOne(), failedOne()]))
        compare(apiClient.sent("stopPlaybackAdminSession"), 2)
        // any other failure
        apiClient.answer("internal_error")
        compare(child(video(page, playId), "subRowFailureText").text, "Could not stop this video. Check again in a moment.")
    }

    function test_the_servers_own_words_are_only_for_people_who_may_change_settings() {
        apiClient.homeRole = "member"
        apiClient.capabilities = []
        var page = makePage()
        var broken = video(page, failId)
        compare(child(broken, "subRowProblem").text, "The server could not start converting it.")
        verify(!child(broken, "subRowFine").visible)
        compare(child(broken, "subRowFine").text, "")
    }

    function test_check_again_sits_at_the_top_right_of_the_row() {
        var page = makePage()
        bring(page, "advanced.playing")
        var playing = row(page, "advanced.playing")
        var again = child(group(page), "checkAgain")
        var title = child(playing, "rowTitle")
        var at = again.mapToItem(playing, 0, 0)
        verify(Math.abs(at.x + again.width - (playing.width - 18)) <= 1)
        verify(at.y < title.mapToItem(playing, 0, 0).y + title.height)
        verify(at.y < child(playing, "videoList").mapToItem(playing, 0, 0).y)
        var wide = again.width
        mouseClick(again)
        verify(again.busy)
        compare(again.width, wide)                           // one width, busy or not
    }

    function test_check_again_is_one_request_at_a_time_and_says_what_went_wrong() {
        var page = makePage()
        bring(page, "advanced.playing")
        var again = child(group(page), "checkAgain")
        compare(again.text, "Check again")
        verify(again.enabled)
        mouseClick(again)
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 2)
        compare(apiClient.outsideTickets, 0)
        verify(again.busy)
        mouseClick(again)
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 2)
        apiClient.serverSays(listOf([failedOne()]))
        verify(!again.busy)
        verify(again.done)
        tryVerify(function() { return video(page, playId) === null })
        // a check that fails is said beside the row, with "Try again"
        mouseClick(again)
        apiClient.answer("The server is busy")
        var playing = row(page, "advanced.playing")
        verify(child(playing, "rowProblem").visible)
        compare(child(playing, "rowProblemText").text, "Could not check again. The server said: \u201CThe server is busy\u201D.")
        verify(video(page, failId) !== null)                 // what was shown stays
        waitForRendering(page)
        mouseClick(child(playing, "rowTryAgain"))
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 4)
        apiClient.serverSays(listOf([failedOne()]))
        verify(!child(playing, "rowProblem").visible)
    }

    function test_check_again_waits_while_the_list_is_already_being_asked_for() {
        var page = makePage()
        bring(page, "advanced.playing")
        var again = child(group(page), "checkAgain")
        apiClient.playbackAdminDiagnosticsLoading = true     // a stop's own fresh list is on its way
        verify(!again.enabled)
        mouseClick(again)
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 1)
        apiClient.playbackAdminDiagnosticsLoading = false
        verify(again.enabled)
    }

    function test_a_hidden_part_asks_for_nothing_and_asks_again_when_shown() {
        var page = makePage()
        page.visible = false
        wait(20)
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 1)
        page.visible = true
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 2)
        verify(row(page, "advanced.playing").visible)        // keeps showing what it has meanwhile
        verify(!child(group(page), "loadNotice").visible)
        apiClient.answer("The server did not answer", apiClient.ticketOf("fetchPlaybackAdminDiagnostics"))
        verify(row(page, "advanced.playing").visible)
        page.openGroup("people")
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 2)
        page.openGroup("advanced")
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 3)
    }

    // ---- a request that never answers ----

    function test_a_first_load_that_never_answers_says_so_and_does_not_ask_by_itself() {
        var page = makePage(undefined, true)
        page.playing.loadLimit = 50
        var notice = child(group(page), "loadNotice")
        tryVerify(function() { return notice.failed })
        compare(child(notice, "loadNoticeFailed").text, "Could not check which videos are playing. The server did not answer.")
        verify(!row(page, "advanced.playing").visible)
        wait(150)
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 1)   // no asking again on its own
        waitForRendering(page)
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 2)
        apiClient.serverSays(listOf([playingOne()]), apiClient.ticketOf("fetchPlaybackAdminDiagnostics"))
        verify(!notice.visible)
        verify(row(page, "advanced.playing").visible)
    }

    function test_check_again_that_never_answers_comes_back_and_says_so() {
        var page = makePage()
        page.playing.loadLimit = 300
        bring(page, "advanced.playing")
        var again = child(group(page), "checkAgain")
        mouseClick(again)
        verify(again.busy)
        tryVerify(function() { return !again.busy })
        verify(again.enabled)
        var playing = row(page, "advanced.playing")
        compare(child(playing, "rowProblemText").text, "Could not check again. The server did not answer.")
        verify(video(page, playId) !== null)                 // what was shown stays
    }

    function test_a_stop_whose_look_never_answers_gives_its_button_back() {
        var page = makePage()
        page.playing.loadLimit = 600
        bring(page, "advanced.playing")
        stopAndAccept(page, playId)
        verify(stopOf(page, playId).busy)
        tryVerify(function() { return !stopOf(page, playId).busy })
        verify(stopOf(page, playId).enabled)
        verify(stopOf(page, failId).enabled)
        verify(child(group(page), "checkAgain").enabled)
        var line = video(page, playId)
        compare(child(line, "subRowFailureText").text, "Could not stop this video. The server did not answer, so nothing was stopped.")
        compare(apiClient.sent("stopPlaybackAdminSession"), 0)
        // "Try again" asks the question again
        waitForRendering(page)
        mouseClick(child(line, "subRowTryAgain"))
        tryVerify(function() { return sheetOf(page).opened })
        compare(sheetButton(page, "confirmTitle").text, "Stop Video file 8DEAB8?")
        mouseClick(sheetButton(page, "confirmCancel"))
        tryVerify(function() { return !sheetOf(page).visible })
        compare(apiClient.sent("stopPlaybackAdminSession"), 0)
    }

    function test_a_stop_that_never_answers_gives_its_button_back_and_says_it_is_not_known() {
        var page = makePage()
        page.playing.stopLimit = 50
        bring(page, "advanced.playing")
        stopAndAccept(page, playId)
        apiClient.serverSays(listOf([playingOne(), failedOne()]), apiClient.ticketOf("fetchPlaybackAdminDiagnostics"))
        compare(apiClient.sent("stopPlaybackAdminSession"), 1)
        tryVerify(function() { return !stopOf(page, playId).busy })
        verify(stopOf(page, playId).enabled)
        verify(child(group(page), "checkAgain").enabled)
        compare(child(video(page, playId), "subRowFailureText").text, "No answer came, so it is not known whether this worked. Check again to see how it stands.")
    }

    // ---- This app: the online account's address ----

    function test_the_address_is_saved_only_on_save_and_only_when_it_is_right() {
        var page = makePage()
        bring(page, "advanced.online-address")
        var addressRow = row(page, "advanced.online-address")
        var field = child(addressRow, "onlineAddressField")
        var save = child(addressRow, "onlineAddressSave")
        compare(field.text, "https://control.example.test")
        verify(!save.enabled)                                // nothing typed: nothing to save
        compare(field.error, "")

        typeInto(page, field, "https://new place")
        compare(sessionManager.registryUrl, "https://control.example.test")   // nothing saved while typing
        compare(field.error, "An address has no spaces in it.")
        verify(!save.enabled)
        mouseClick(save)
        compare(sessionManager.registryUrl, "https://control.example.test")

        typeInto(page, field, "https://control.example.test/")
        verify(!save.enabled)                                // the same address, tidied: nothing to save
        compare(field.error, "")

        typeInto(page, field, "HTTPS://Accounts.Example.TEST")
        compare(sessionManager.registryUrl, "https://control.example.test")
        verify(save.enabled)
        mouseClick(save)
        compare(sessionManager.registryUrl, "https://accounts.example.test")
        compare(field.text, "https://accounts.example.test")
        verify(child(addressRow, "rowSaved").visible)
        verify(!save.enabled)
        compare(apiClient.calls.length, 1)                   // only the first load: no request
    }

    // The app adds its own path to this address, so one that has a path of its own is refused.
    function test_an_address_with_something_after_the_name_and_port_is_refused() {
        var page = makePage()
        bring(page, "advanced.online-address")
        var addressRow = row(page, "advanced.online-address")
        var field = child(addressRow, "onlineAddressField")
        var save = child(addressRow, "onlineAddressSave")
        typeInto(page, field, "https://control.example.test/elixir/")
        verify(!save.enabled)
        compare(field.error, "Elixir uses only the computer's name and port here. Leave out what comes after them.")
        mouseClick(save)
        compare(sessionManager.registryUrl, "https://control.example.test")
    }

    function test_the_address_box_is_named_and_leaves_the_title_room() {
        var page = makePage()
        var addressRow = row(page, "advanced.online-address")
        var field = child(addressRow, "onlineAddressField")
        var input = inputOf(field)
        verify(input !== null)
        compare(input.Accessible.name, "Online account address")
        var full = field.width
        verify(full > 250 && full <= 300)
        testWindow.width = 980                               // about the narrowest the page goes
        waitForRendering(page)
        verify(field.width < full)                           // the box gives way...
        verify(field.width >= 180)
        verify(child(addressRow, "rowTitle").width >= 160)   // ...so the title keeps its room
        testWindow.width = 1280
    }

    function test_an_address_changed_elsewhere_shows_unless_something_was_typed() {
        var page = makePage()
        var addressRow = row(page, "advanced.online-address")
        var field = child(addressRow, "onlineAddressField")
        sessionManager.registryUrl = "https://other.example.test"
        compare(field.text, "https://other.example.test")
        bring(page, "advanced.online-address")
        typeInto(page, field, "https://typed.example.test")
        sessionManager.registryUrl = "https://third.example.test"
        compare(field.text, "https://typed.example.test")    // what the person typed is kept
    }

    // ---- This app: what this computer can play ----

    function test_the_formats_are_shown_as_saved_and_the_built_in_list_needs_no_button() {
        var page = makePage()
        var formats = row(page, "advanced.formats")
        compare(child(formats, "formatsFiles").text, "Files: MKV, MP4, WEBM")
        compare(child(formats, "formatsPicture").text, "Picture: H264, HEVC, AV1")
        compare(child(formats, "formatsSound").text, "Sound: AAC, AC3, OPUS")
        verify(!child(formats, "formatsRestore").visible)
        verify(!child(formats, "rowDetail").visible)
    }

    function test_a_changed_list_can_be_put_back_at_once_without_a_request() {
        var page = makePage()
        var formats = row(page, "advanced.formats")
        sessionManager.playbackSupportedVideoCodecs = ["h264, hevc"]   // what the broken boxes saved
        var restore = child(formats, "formatsRestore")
        verify(restore.visible)
        compare(restore.text, "Put back the built-in list")
        compare(child(formats, "formatsPicture").text, "Picture: H264, HEVC")
        verify(child(formats, "rowDetail").visible)
        sessionManager.playbackSupportedVideoCodecs = sessionManager.builtInVideoCodecs
        verify(!restore.visible)                             // worked out again when a list changes
        sessionManager.playbackSupportedAudioCodecs = []
        verify(restore.visible)
        compare(child(formats, "formatsSound").text, "Sound: None")
        bring(page, "advanced.formats")
        mouseClick(restore)
        compare(sessionManager.restored, 1)
        verify(!sheetOf(page).visible)                       // not asked first: see the part's comment
        verify(!restore.visible)
        compare(child(formats, "formatsSound").text, "Sound: AAC, AC3, OPUS")
        verify(child(formats, "rowSaved").visible)
        compare(apiClient.calls.length, 1)                   // only the first load
    }

    // ---- who sees the rows, and the index's words ----

    function test_everyone_signed_in_sees_the_rows() {
        var people = [
            { role: "owner", capabilities: ["settings_view", "settings_manage"] },
            { role: "admin", capabilities: ["settings_view", "settings_manage"] },
            { role: "member", capabilities: [] }
        ]
        for (var p = 0; p < people.length; ++p) {
            apiClient.forget()
            apiClient.homeRole = people[p].role
            apiClient.capabilities = people[p].capabilities
            var page = createTemporaryObject(pageComponent, host)
            page.playing.clock = function() { return testCase.now }
            apiClient.settleFacts()
            apiClient.serverSays(listOf([playingOne()]), apiClient.ticketOf("fetchPlaybackAdminDiagnostics"))
            verify(row(page, "advanced.playing").visible, people[p].role)
            verify(row(page, "advanced.online-address").visible, people[p].role)
            verify(row(page, "advanced.formats").visible, people[p].role)
            page.destroy()
            wait(0)
        }
    }

    function test_the_rows_carry_the_words_of_the_index() {
        var page = makePage()
        var sections = page.index.group("advanced").sections
        var names = []
        for (var s = 0; s < sections.length; ++s) {
            if (sections[s].id === "playing-now" || sections[s].id === "this-app") {
                names = names.concat(sections[s].rows)
            }
        }
        compare(names, ["advanced.playing", "advanced.online-address", "advanced.formats"])
        for (var i = 0; i < names.length; ++i) {
            var one = row(page, names[i])
            verify(one.visible, names[i] + " is shown")
            compare(one.title, page.index.row(names[i]).title)
            compare(one.help, page.index.row(names[i]).help)
            compare(child(one, "rowTitle").text, page.index.row(names[i]).title)
        }
        verify(child(group(page), "section:playing-now").visible)
        verify(child(group(page), "section:this-app").visible)
    }
}
