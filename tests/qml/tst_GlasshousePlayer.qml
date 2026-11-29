import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import Elixir.Testing 1.0
import "../../src/qml/glasshouse/player" as Player
import "support" as Support

// The whole player page of the Glasshouse look (glasshouse/player/PlayerPage.qml) on the
// stand-ins written from the real C++: the controller (PlayerDouble), the client
// (PlaybackClient), the surface (MpvDouble, given through surfaceComponent) and the session
// manager's player settings (PlaybackSession). With real clicks, moves and keys in a visible
// window. What matters:
//   - the drop-in contract the frame, its tests and the scripted runner count on;
//   - each thing shows when the specification says, with its words, and each control makes the
//     one call it stands for;
//   - the controls hide and the pointer with them, except while something holds them;
//   - nothing lies over anything else in a narrow window.
// Every timer of the page and of its core is held (an hour) and moved by hand: a test emits its
// `triggered`. mpv's clock is moved by hand too.
TestCase {
    id: testCase
    name: "GlasshousePlayer"
    when: windowShown

    // The context names the page and its parts read, as the app gives them.
    property var playbackAutomationActions: undefined
    property var playbackAutomationCaptureDir: undefined
    LibraryModel { id: libraryModel }
    Support.PlaybackSession { id: sessionManager }
    Support.PlaybackClient { id: apiClient; controller: playerController; session: sessionManager }
    Support.PlayerDouble { id: playerController; client: apiClient }

    // What the page reads of the frame through its stackView: the note and the keeper of names.
    QtObject {
        id: standInNames
        function words(episodeId, spoken) { return "" }
    }
    QtObject {
        id: standInFrame
        property var playing: ({})
        property var episodeNames: standInNames
    }
    QtObject {
        id: stack
        property int pops: 0
        property var frame: standInFrame
        function pop() { pops += 1 }
    }

    Window {
        id: testWindow
        width: 1440; height: 900
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }
    // Where "Copy" is read back from the clipboard.
    TextEdit { id: pasteBox; visible: false }

    // As PlayerSurface.qml gives the real surface its delivery.
    Component { id: mpvComponent; Support.MpvDouble { delivery: playerController.delivery } }
    // The page fills the window, as the frame's pages do when a film covers it.
    Component { id: pageComponent; Player.PlayerPage { anchors.fill: parent } }
    Component { id: stackPageComponent; Player.PlayerPage {} }
    Component {
        id: realStackComponent
        StackView {
            anchors.fill: parent
            property var frame: standInFrame
            initialItem: Item { objectName: "titlePage" }
        }
    }

    readonly property int hour: 3600000
    readonly property string filmId: "040a5795-39c6-5bc3-8455-aa598cb0421a"
    readonly property string seriesId: "fb864c18-73c3-5388-b8ad-a7b93696924f"
    readonly property string e4: "8552f2dc-cdb3-570f-98f4-f0848d682dd4"
    readonly property string e5: "934ff20f-9e69-58ac-9ae4-0dcd08158bc0"

    // ---- what the server answers ----
    function directFilm(extra) {
        return Object.assign({ session_id: "s1", mode: "direct_play", delivery: "direct_file",
                               stream_url: "/stream/direct/f1?sid=s1&session=tok1", duration_seconds: 7080,
                               logical_start_seconds: 0, server_seek_required: false,
                               playback_state: { item_type: "movie", item_id: filmId } }, extra || {})
    }
    function convertedFilm(extra) {
        return Object.assign({ session_id: "s1", mode: "video_transcode", delivery: "hls_fmp4",
                               stream_url: "/sessions/s1/master.m3u8?session=tok1", duration_seconds: 7080,
                               logical_start_seconds: 0, server_seek_required: true,
                               playback_state: { item_type: "movie", item_id: filmId } }, extra || {})
    }
    function rainWeek(extra) {
        return Object.assign({ available: true, media_item_id: seriesId, series_id: seriesId, episode_id: e5,
                               title: "Rain Week", season_number: 2, episode_number: 5, start_after_seconds: 22,
                               countdown_seconds: 8 }, extra || {})
    }
    function episode(extra) {
        return Object.assign({ session_id: "s1", mode: "direct_play", delivery: "direct_file",
                               stream_url: "/stream/direct/f9?sid=s1&session=tok1", duration_seconds: 30,
                               logical_start_seconds: 0, server_seek_required: false,
                               playback_state: { item_type: "episode", item_id: e4 },
                               segments: [{ id: "i1", segment_type: "intro", start_seconds: 3, end_seconds: 8 }],
                               up_next: rainWeek(), playback_preferences: {} }, extra || {})
    }
    readonly property var filmTracks: [
        { id: 1, type: "video", selected: true },
        { id: 1, type: "audio", lang: "eng", "demux-channel-count": 6, selected: true, "default": true },
        { id: 2, type: "audio", lang: "eng", title: "Commentary", "demux-channel-count": 2 },
        { id: 1, type: "sub", lang: "eng" },
        { id: 2, type: "sub", lang: "spa" }
    ]
    readonly property var lowerOffered: ({ retry: { lower_quality: { max_bitrate_bps: 2000000 } } })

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
        sessionManager.subtitleMode = "default"
        sessionManager.subtitleLang = ""
        sessionManager.subtitleTitle = ""
        sessionManager.playbackVolume = 100
        sessionManager.playbackMuted = false
        sessionManager.writes = []
        stack.pops = 0
        standInFrame.playing = ({})
        libraryModel.setItems([])
        testWindow.requestActivate()                     // key presses go to the window that is active
        tryCompare(testWindow, "active", true)
    }
    function cleanup() {
        settle()
        if (testWindow.visibility === Window.FullScreen) {
            testWindow.visibility = Window.Windowed
        }
        testWindow.width = 1440
        testWindow.height = 900
    }
    // Lets the turns pass in which the frame and the page act (Qt.callLater).
    function settle() {
        wait(0)
        wait(0)
        wait(0)
    }
    // Every timer held: the test moves them by hand.
    function hold(page) {
        var core = page.core
        var held = ["readMs", "watchMs", "askMs", "countdownMs", "rereadMs", "verifyMs", "reloadMs", "limitMs",
                    "resumeWaitMs", "shownTargetMs", "firstTracksMs", "firstTracksHlsMs"]
        for (var i = 0; i < held.length; ++i) {
            core[held[i]] = hour
        }
        core.trackRefreshTimer.stop()
        page.hideMs = hour
        page.stallMs = hour
        page.clickMs = hour
        page.copiedMs = hour
        page.fadeMs = 0
    }
    function make(props) {
        var page = createTemporaryObject(pageComponent, host, Object.assign({
            stackView: stack, surfaceComponent: mpvComponent }, props || {}))
        verify(page !== null)
        hold(page)
        settle()
        mouseMove(page, page.width / 2, page.height / 2 - 120)   // the pointer on the picture, away from the controls
        waitForRendering(page, 200)
        return page
    }
    // A first start: the play answer, then the frame's beginPlayback a turn later, then the page.
    function begin(info) {
        apiClient.startPlayback(filmId, "")
        apiClient.answerPlay(info)
        settle()
        compare(playerController.sessionId, info.session_id)
    }
    function opened(info, props) {
        begin(info)
        var page = make(props)
        firstRead(page)
        return page
    }
    // The first read after a load is thrown away by the core: mpv may still answer for the file
    // it is leaving. A test reads once after each load before it plays the picture.
    function firstRead(page) {
        settle()
        tick(page)
    }
    function failedStart(error, props) {
        apiClient.startPlayback(filmId, "")
        apiClient.failPlay(error)
        settle()
        return make(props)
    }
    function tick(page) { page.core.positionTimer.triggered() }
    function playTo(page, seconds) {
        page.surface.play(seconds)
        tick(page)
    }
    // The picture moves from `from`: two reads, half a second apart.
    function playing(page, from) {
        playTo(page, from)
        playTo(page, from + 0.5)
    }
    function named(within, name) {
        var item = findChild(within, name)
        verify(item !== null, name)
        return item
    }
    // On screen: built, and neither it nor anything above it inside the page is hidden.
    function shown(within, name) {
        var item = findChild(within, name)
        if (item === null) return false
        for (var at = item; at !== null && at !== within; at = at.parent) {
            if (!at.visible || at.opacity === 0) return false
        }
        return true
    }
    function box(item) {
        var p = item.mapToItem(host, 0, 0)
        return { x: p.x, y: p.y, w: item.width, h: item.height }
    }
    function apart(a, b) {
        return a.x + a.w <= b.x || b.x + b.w <= a.x || a.y + a.h <= b.y || b.y + b.h <= a.y
    }
    function click(page, name) {
        var item = named(page, name)
        verify(shown(page, name), name + " is on screen")
        // A frame drawn since the last change; when nothing changed none comes, so the wait is short.
        waitForRendering(page, 50)
        mouseClick(item)
        settle()
    }
    function pasted() {
        pasteBox.text = ""
        pasteBox.paste()
        return pasteBox.text
    }
    function clockText(page) { return named(page, "playerClock").text }
    // Every item of a name under `item`, in order (the rows a Repeater made).
    function collect(item, name, out) {
        out = out || []
        if (item.objectName === name) out.push(item)
        var kids = item.children || []
        for (var i = 0; i < kids.length; ++i) collect(kids[i], name, out)
        return out
    }
    function texts(items) { return items.map(function(item) { return item.text }) }
    function dragScrubber(page, from, to) {
        var scrubber = named(page, "playerScrubber")
        mouseMove(scrubber, scrubber.width * from, 16)
        mousePress(scrubber, scrubber.width * from, 16)
        mouseMove(scrubber, scrubber.width * (from + to) / 2, 16)
        mouseMove(scrubber, scrubber.width * to, 16)
        mouseRelease(scrubber, scrubber.width * to, 16)
        settle()
    }
    function withTracks(page, tracks) {
        page.surface.set("track-list", tracks)
        page.core.refreshTracks()
    }
    function seriesNote() {
        return { mediaId: seriesId, title: "Paper Lanterns", year: 2021, kind: "series", art: "",
                 episodeId: e4, line: "S2 · E4 · The Night Market", lines: {} }
    }

    // =====================================================================================
    // The drop-in contract.
    // =====================================================================================

    function test_the_page_is_what_the_frame_expects() {
        var page = opened(directFilm())
        compare(page.objectName, "playerView")
        verify(page.stackView === stack)
        compare(page.backdropSource, undefined)
        compare(page.pageTitle, undefined)
        compare(page.searchPlaceholder, undefined)
        compare(page.setSearchQuery, undefined)
        verify(page.surface !== null && page.surface.loaded !== "", "the test's surface is used and loaded")
        verify(page.core.mpv === page.surface)
        compare(playerController.endSessionCalls, 0)
        page.destroy()
        settle()
        compare(playerController.endSessionCalls, 1, "the playback is ended when the page goes, whatever happened")
    }

    function test_the_times_are_as_specified() {
        begin(directFilm())
        var page = createTemporaryObject(pageComponent, host, { stackView: stack, surfaceComponent: mpvComponent })
        compare(page.hideMs, 2400)
        compare(page.hideTimer.interval, 2400)
        compare(page.stallMs, 600)
        compare(page.copiedMs, 2000)
        compare(page.clickMs, Qt.styleHints.mouseDoubleClickInterval)
        compare(page.core.limitMs, 60000)
        compare(page.core.seekNoticeMs, 6000)
        compare(page.core.readMs, 500)
    }

    function test_back_ends_stops_and_pops_on_a_real_stack() {
        begin(directFilm())
        var view = createTemporaryObject(realStackComponent, host)
        view.push(stackPageComponent, { stackView: view, surfaceComponent: mpvComponent }, StackView.Immediate)
        var page = view.currentItem
        compare(page.objectName, "playerView")
        hold(page)
        settle()
        playing(page, 10)
        var mpv = page.surface
        click(page, "playerBack")
        compare(apiClient.sent("endSession"), 1, "the server is told")
        compare(mpv.log[mpv.log.length - 1].args, ["stop"], "the picture is stopped")
        tryCompare(view, "depth", 1)
        compare(view.currentItem.objectName, "titlePage")
        tryCompare(playerController, "endSessionCalls", 2)   // Back's, and the page's own as it goes
        compare(apiClient.sent("endSession"), 1, "and only once")
    }

    function test_back_works_whatever_the_page_is_busy_with() {
        var kinds = ["starting", "seeking", "subtitles", "again", "lower", "next"]
        for (var i = 0; i < kinds.length; ++i) {
            init()
            var kind = kinds[i]
            var page = null
            if (kind === "lower") {
                page = failedStart({ message: "Too fast for this network.", details: lowerOffered })
                click(page, "playerRetryLower")
            } else {
                page = opened(kind === "next" ? episode() : convertedFilm())
                if (kind !== "starting") {
                    playing(page, 22.5)
                }
                if (kind === "seeking") keyClick(Qt.Key_Right)
                if (kind === "subtitles") {
                    withTracks(page, filmTracks)
                    page.core.chooseSubtitle(2)
                    page.core.subtitleReloadTimer.triggered()
                }
                if (kind === "again") page.core.tryAgainFrom()
                if (kind === "next") click(page, "playerNextPlay")
            }
            compare(page.busy, kind, kind)
            verify(shown(page, "playerBusy"), kind)
            compare(named(page, "playerBusyText").text, page.words.busyWords(kind, page.core.busyTarget), kind)
            verify(shown(page, "playerBack"), kind + ": the controls stay while busy")
            var sessionBefore = playerController.sessionId
            var endsBefore = playerController.endSessionCalls
            apiClient.clearCalls()
            page.surface.clearLog()
            click(page, "playerBack")
            compare(playerController.endSessionCalls, endsBefore + 1, kind)
            compare(apiClient.sent("endSession"), sessionBefore !== "" ? 1 : 0, kind)
            compare(page.surface.log[page.surface.log.length - 1].args, ["stop"], kind)
            compare(stack.pops, 1, kind)
            compare(page.busy, "", kind)
            page.destroy()
            settle()
        }
    }

    // =====================================================================================
    // Starting, playing, pausing.
    // =====================================================================================

    function test_a_first_start_says_starting_until_the_picture_moves() {
        standInFrame.playing = { mediaId: filmId, title: "Quiet Orbit", year: 2022, kind: "movie", art: "",
                                 episodeId: "", line: "", lines: {} }
        var page = opened(directFilm())
        compare(named(page, "playerTitle").text, "Quiet Orbit")
        compare(named(page, "playerLine").text, "2022")
        compare(page.busy, "starting")
        verify(shown(page, "playerBusy"))
        compare(named(page, "playerBusyText").text, "Starting…")
        verify(shown(page, "playerBar"))
        page.hideTimer.triggered()
        verify(page.controlsVisible, "the controls stay while it starts")
        tick(page)
        playTo(page, 0)
        playTo(page, 0)
        compare(named(page, "playerBusyText").text, "Starting…", "a time that does not move is not the picture")
        playTo(page, 0.4)
        compare(page.busy, "")
        verify(!shown(page, "playerBusy"))
        compare(clockText(page), "0:00 / 1:58:00")
    }

    function test_an_episodes_title_and_line_come_from_the_note() {
        standInFrame.playing = seriesNote()
        var page = opened(episode())
        compare(named(page, "playerTitle").text, "Paper Lanterns")
        compare(named(page, "playerLine").text, "S2 · E4 · The Night Market")
    }

    function test_a_film_that_resumes_shows_the_pictures_place() {
        var page = opened(directFilm({ logical_start_seconds: 4318 }))
        compare(page.surface.lastSet("start"), "4318", "mpv is told where to start")
        compare(clockText(page), "1:11:58 / 1:58:00")
        playTo(page, 0)                                  // the file opening says 0: not the film's place
        compare(clockText(page), "1:11:58 / 1:58:00")
        playing(page, 4318)
        compare(page.busy, "")
        playTo(page, 4330)
        compare(playerController.position, 4330)
        compare(clockText(page), "1:12:10 / 1:58:00", "the clock is the picture's place")
        compare(named(page, "playerScrubber").position, 4330)
    }

    function test_pause_and_play_by_the_button_space_and_a_click_on_the_picture() {
        var page = opened(directFilm())
        playing(page, 10)
        var play = named(page, "playerPlayPause")
        compare(play.Accessible.name, "Pause")
        click(page, "playerPlayPause")
        verify(playerController.paused)
        verify(!page.clickTimer.running, "a press on the bar is not a click on the picture")
        compare(page.surface.lastSet("pause"), true)
        compare(play.Accessible.name, "Play")
        verify(shown(page, "playIcon"))
        click(page, "playerPlayPause")
        verify(!playerController.paused)
        compare(page.surface.lastSet("pause"), false)

        verify(page.activeFocus, "the page holds the keyboard")
        keyClick(Qt.Key_Space)
        verify(playerController.paused)
        keyClick(Qt.Key_Space)
        verify(!playerController.paused)

        // L1: a click on the picture pauses at once, and the next plays at once.
        mouseClick(page, page.width / 2, page.height / 2 - 120)
        verify(playerController.paused, "at once")
        compare(page.surface.lastSet("pause"), true)
        page.clickTimer.stop()
        page.clickTimer.triggered()
        verify(playerController.paused, "the double-click time running out changes nothing")
        mouseClick(page, page.width / 2, page.height / 2 - 120)
        verify(!playerController.paused)
        compare(page.surface.lastSet("pause"), false)
    }

    // L1: a double click undoes what its first click did, so the film is as it was, and goes
    // full screen. A click does nothing while busy, ended or failed, and a click that closes the
    // menu does only that.
    function test_a_double_click_leaves_the_film_as_it_was() {
        var page = opened(directFilm())
        playing(page, 10)
        page.surface.clearLog()
        mouseDoubleClickSequence(page, page.width / 2, page.height / 2 - 120)
        settle()
        tryCompare(testWindow, "visibility", Window.FullScreen)
        verify(!playerController.paused, "playing, as before the first click")
        compare(page.surface.sets("pause"), [true, false], "the logic is told the pause and the play")
        keyClick(Qt.Key_F)
        tryVerify(function() { return testWindow.visibility !== Window.FullScreen })

        // Paused before: paused after.
        keyClick(Qt.Key_Space)
        verify(playerController.paused)
        mouseDoubleClickSequence(page, page.width / 2 + 10, page.height / 2 - 120)
        settle()
        tryCompare(testWindow, "visibility", Window.FullScreen)
        verify(playerController.paused, "paused, as before the first click")
        keyClick(Qt.Key_F)
        tryVerify(function() { return testWindow.visibility !== Window.FullScreen })
        keyClick(Qt.Key_Space)

        // A click that closes the menu does only that.
        withTracks(page, filmTracks)
        click(page, "playerTracks")
        verify(page.menuOpen)
        page.surface.clearLog()
        mouseClick(page, page.width / 2, page.height / 2 - 120)
        settle()
        verify(!page.menuOpen)
        verify(!playerController.paused)
        compare(page.surface.sets("pause"), [])

        // page-v4: a double click whose first click closed the menu does nothing more.
        click(page, "playerTracks")
        verify(page.menuOpen)
        page.surface.clearLog()
        mouseDoubleClickSequence(page, page.width / 2, page.height / 2 - 120)
        settle()
        wait(100)
        verify(!page.menuOpen, "the menu is closed")
        verify(!playerController.paused, "no pause")
        compare(page.surface.sets("pause"), [])
        verify(testWindow.visibility !== Window.FullScreen, "and no full screen")
        verify(!page.clickTimer.running)
    }

    function test_a_click_on_the_picture_does_nothing_while_busy_ended_or_failed() {
        var page = opened(convertedFilm())
        compare(page.busy, "starting")
        page.surface.clearLog()
        mouseClick(page, page.width / 2, page.height / 2 - 120)
        settle()
        verify(!playerController.paused, "busy")
        compare(page.surface.sets("pause"), [])
        // A double click while busy still goes full screen, and pauses nothing.
        mouseDoubleClickSequence(page, page.width / 2 + 10, page.height / 2 - 120)
        settle()
        tryCompare(testWindow, "visibility", Window.FullScreen)
        verify(!playerController.paused)
        keyClick(Qt.Key_F)
        tryVerify(function() { return testWindow.visibility !== Window.FullScreen })
        page.destroy()
        settle()

        init()
        page = opened(directFilm({ duration_seconds: 30 }))
        playing(page, 29)
        page.surface.reachEnd()
        tick(page)
        compare(page.ended, "finished")
        page.surface.clearLog()
        mouseClick(page, 100, page.height / 2 + 200)
        settle()
        compare(page.surface.sets("pause"), [], "ended")
        page.destroy()
        settle()

        init()
        page = opened(directFilm())
        playing(page, 10)
        playerController.applySessionPoll({ id: "s1", state: "error", error: "The server stopped working on this film." })
        settle()
        compare(page.ended, "failed")
        page.surface.clearLog()
        mouseClick(page, 100, page.height / 2 + 200)
        settle()
        compare(page.surface.sets("pause"), [], "failed")
        verify(!playerController.paused)
    }

    function test_a_double_click_goes_full_screen_without_pausing() {
        var page = opened(directFilm())
        playing(page, 10)
        verify(!page.fullScreen)
        mouseDoubleClickSequence(page, page.width / 2, page.height / 2 - 120)
        settle()
        tryCompare(testWindow, "visibility", Window.FullScreen)
        verify(page.fullScreen)
        verify(!page.clickTimer.running, "the single click is undone")
        verify(!playerController.paused)
        compare(named(page, "playerFullScreen").Accessible.name, "Leave full screen")
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return testWindow.visibility !== Window.FullScreen })
        verify(!page.fullScreen)
        keyClick(Qt.Key_F)
        tryCompare(testWindow, "visibility", Window.FullScreen)
        click(page, "playerFullScreen")
        tryVerify(function() { return testWindow.visibility !== Window.FullScreen })
        // The page that made the window full screen puts it back when it goes.
        keyClick(Qt.Key_F)
        tryCompare(testWindow, "visibility", Window.FullScreen)
        page.destroy()
        settle()
        tryVerify(function() { return testWindow.visibility !== Window.FullScreen })
        verify(!playerController.paused || playerController.sessionId === "")
    }

    // =====================================================================================
    // The scrubber, and Left and Right.
    // =====================================================================================

    function test_a_drag_on_a_film_the_player_seeks_moves_the_picture_and_the_clock() {
        var page = opened(directFilm())
        playing(page, 100)
        dragScrubber(page, 0.25, 0.5)
        var target = page.surface.lastSet("time-pos")
        verify(Math.abs(target - 3540) < 10, "about half way: " + target)
        compare(playerController.position, target)
        compare(page.core.shownTarget, target)
        compare(clockText(page), page.words.clockWords(target, 7080))
        compare(page.busy, "", "the player seeks a film sent as it is itself")
        playing(page, target)
        compare(page.core.shownTarget, -1, "the clock caught up")
    }

    function test_a_seek_the_server_makes_shows_moving_until_the_answer_and_the_picture() {
        var page = opened(convertedFilm())
        playing(page, 100)
        dragScrubber(page, 0.25, 0.5)
        var target = page.core.busyTarget
        verify(Math.abs(target - 3540) < 10, "about half way: " + target)
        compare(page.busy, "seeking")
        compare(named(page, "playerBusyText").text, "Moving to " + page.words.clock(target) + "…")
        compare(named(page, "playerScrubber").target, target)
        compare(clockText(page), page.words.clockWords(target, 7080))
        var play = named(page, "playerPlayPause")
        compare(play.Accessible.name, "Busy", "Play is not offered: the page paused the picture itself")
        verify(shown(page, "playBusy"))
        page.surface.clearLog()
        mouseClick(play)
        keyClick(Qt.Key_Space)
        compare(page.surface.sets("pause"), [])
        verify(playerController.paused)
        page.hideTimer.triggered()
        verify(page.controlsVisible)

        apiClient.answerSeek()
        settle()
        compare(page.busy, "seeking", "the answer alone is not the end")
        tick(page)
        playTo(page, 0)
        compare(page.busy, "seeking")
        playTo(page, 0.5)
        compare(page.busy, "")
        verify(!shown(page, "playerBusy"))
        compare(play.Accessible.name, "Pause")
        compare(playerController.position, target + 0.5)
    }

    function test_a_refused_seek_says_so_for_six_seconds_and_the_clock_goes_back() {
        var page = opened(convertedFilm())
        playing(page, 100)
        keyClick(Qt.Key_Right)
        compare(page.busy, "seeking")
        compare(page.core.busyTarget, 110.5)
        apiClient.failSeek("No.")
        settle()
        compare(page.busy, "")
        verify(shown(page, "playerSeekNotice"))
        compare(named(page, "playerSeekNoticeText").text, "Couldn't move to 1:50.")
        compare(clockText(page), "1:40 / 1:58:00", "the clock is back where the picture is")
        compare(page.core.seekNoticeTimer.interval, 6000)
        verify(page.core.seekNoticeTimer.running)
        page.core.seekNoticeTimer.stop()
        page.core.seekNoticeTimer.triggered()
        verify(!shown(page, "playerSeekNotice"))
    }

    // S1 (the page's half): while a seek the server makes is out, the scrubber, Left and Right
    // still take the person's wish through the core, and the bar shows the newest place wanted.
    // One seek is out at a time: the place wanted is sent once that seek is answered.
    function test_a_seek_wanted_while_one_is_out_is_shown_and_sent_after_its_answer() {
        var page = opened(convertedFilm())
        playing(page, 100)
        keyClick(Qt.Key_Right)
        compare(page.busy, "seeking")
        compare(apiClient.sent("seekPlayback"), 1)
        keyClick(Qt.Key_Right)
        compare(apiClient.sent("seekPlayback"), 1, "one seek out at a time")
        compare(page.core.busyTarget, 120.5, "a step counts from the place wanted")
        compare(named(page, "playerBusyText").text, "Moving to 2:00…")
        compare(named(page, "playerScrubber").target, 120.5)
        compare(clockText(page), page.words.clockWords(120.5, 7080))
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Left)
        compare(page.core.busyTarget, 90.5, "Left too")
        compare(named(page, "playerScrubber").target, 90.5)
        compare(apiClient.sent("seekPlayback"), 1)

        dragScrubber(page, 0.25, 0.5)
        var target = page.core.busyTarget
        verify(Math.abs(target - 3540) < 10, "about half way: " + target)
        compare(apiClient.sent("seekPlayback"), 1, "the scrubber too")
        compare(page.busy, "seeking")
        compare(named(page, "playerBusyText").text, "Moving to " + page.words.clock(target) + "…")
        compare(named(page, "playerScrubber").target, target)
        compare(clockText(page), page.words.clockWords(target, 7080))

        apiClient.answerSeek()
        settle()
        compare(apiClient.sent("seekPlayback"), 2, "the place wanted goes once the seek out is answered")
        compare(apiClient.last("seekPlayback").args[1], target)
        compare(page.busy, "seeking")
        compare(named(page, "playerScrubber").target, target)
        apiClient.answerSeek()
        settle()
        firstRead(page)
        playTo(page, 0)
        compare(page.busy, "seeking")
        playTo(page, 0.5)
        compare(page.busy, "")
        compare(playerController.position, target + 0.5)
    }

    // S1: a refused seek sends the place wanted meanwhile, which the bar went on showing.
    function test_a_seek_wanted_while_one_is_out_goes_when_that_one_is_refused() {
        var page = opened(convertedFilm())
        playing(page, 100)
        keyClick(Qt.Key_Right)
        dragScrubber(page, 0.25, 0.5)
        var target = page.core.busyTarget
        compare(apiClient.sent("seekPlayback"), 1)
        apiClient.failSeek("No.")
        settle()
        compare(apiClient.sent("seekPlayback"), 2)
        compare(apiClient.last("seekPlayback").args[1], target)
        compare(page.busy, "seeking", "still moving, to the place wanted")
        compare(named(page, "playerBusyText").text, "Moving to " + page.words.clock(target) + "…")
        compare(named(page, "playerScrubber").target, target)
        verify(!shown(page, "playerSeekNotice"), "a place no longer wanted is not told as refused")
    }

    // S1: Skip pressed while a seek is out is kept, shown, and sent as a skip after the answer.
    function test_skip_while_a_seek_is_out_is_kept_and_sent_as_a_skip() {
        var page = opened(episode({ mode: "video_transcode", delivery: "hls_fmp4", server_seek_required: true,
                                    stream_url: "/sessions/s1/master.m3u8?session=tok1" }))
        playing(page, 12)
        dragScrubber(page, 0.6, 5 / 30)
        compare(page.busy, "seeking")
        var first = page.core.busyTarget
        verify(first > 3 && first < 8, "into the intro: " + first)
        verify(shown(page, "playerSkip"), "Skip is offered there")
        click(page, "playerSkip")
        compare(apiClient.sent("seekPlayback"), 1, "one seek out at a time")
        compare(page.core.busyTarget, 8)
        compare(named(page, "playerBusyText").text, "Moving to 0:08…")
        compare(named(page, "playerScrubber").target, 8)
        compare(clockText(page), page.words.clockWords(8, 30))
        apiClient.answerSeek()
        settle()
        compare(apiClient.sent("seekPlayback"), 2)
        compare(apiClient.last("seekPlayback").args[1], 8)
        compare(playerController.eventsNamed("segment_skip_requested").length, 1, "sent as the skip it was")
        compare(page.busy, "seeking")
        // Fix 6 (R2 c): the skip is told to the server once its own seek has worked.
        verify(apiClient.named("reportPlaybackProgress").every(function(call) { return call.args[4] !== "segment_skip" }))
        apiClient.answerSeek()
        compare(apiClient.last("reportPlaybackProgress").args[4], "segment_skip")
        compare(apiClient.last("reportPlaybackProgress").args[1], 8)
    }

    function test_left_and_right_move_ten_seconds_within_the_film() {
        var page = opened(directFilm())
        playing(page, 100)
        keyClick(Qt.Key_Right)
        compare(page.surface.lastSet("time-pos"), 110.5)
        keyClick(Qt.Key_Right)
        compare(page.surface.lastSet("time-pos"), 120.5, "from the place asked for, not a late read")
        keyClick(Qt.Key_Left)
        compare(page.surface.lastSet("time-pos"), 110.5)
        compare(playerController.position, 110.5)
        page.core.seekTo(7075)
        keyClick(Qt.Key_Right)
        compare(page.surface.lastSet("time-pos"), 7080, "not past the end")
        page.core.seekTo(4)
        keyClick(Qt.Key_Left)
        compare(page.surface.lastSet("time-pos"), 0, "nor before the start")
    }

    // =====================================================================================
    // Volume.
    // =====================================================================================

    function test_the_volume_by_the_slider_the_arrows_and_m_is_kept_for_the_next_load() {
        var page = opened(directFilm())
        playing(page, 10)
        compare(page.surface.lastSet("volume"), 100)
        compare(page.surface.lastSet("mute"), false)
        var volume = named(page, "playerVolume")
        mouseMove(volume, 18, 18)
        tryVerify(function() { return findChild(page, "playerVolumeSlider") !== null })
        var slider = named(page, "playerVolumeSlider")
        waitForRendering(page, 50)
        mouseClick(slider, slider.width / 2, 8 + 108 / 2)
        compare(sessionManager.playbackVolume, 50)
        compare(page.surface.lastSet("volume"), 50)
        mouseMove(page, page.width / 2, page.height / 2 - 120)

        verify(page.activeFocus)
        keyClick(Qt.Key_Up)
        compare(sessionManager.playbackVolume, 55)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Down)
        compare(sessionManager.playbackVolume, 45)
        compare(page.surface.lastSet("volume"), 45)
        keyClick(Qt.Key_M)
        verify(sessionManager.playbackMuted)
        compare(page.surface.lastSet("mute"), true)
        compare(volume.icon, "volume-off")
        keyClick(Qt.Key_M)
        verify(!sessionManager.playbackMuted)
        compare(volume.icon, "volume")
        keyClick(Qt.Key_M)

        // A new load of the surface (here a retry from the same place) gets both first.
        page.surface.clearLog()
        page.core.tryAgainFrom()
        apiClient.answerPlay(directFilm({ session_id: "s2", stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        compare(page.surface.lastSet("volume"), 45)
        compare(page.surface.lastSet("mute"), true)
        verify(page.surface.lastIndexOf("set", "volume") < page.surface.lastIndexOf("command", "loadfile"))
        verify(page.surface.lastIndexOf("set", "mute") < page.surface.lastIndexOf("command", "loadfile"))
    }

    // =====================================================================================
    // Audio and subtitles.
    // =====================================================================================

    function test_audio_and_subtitles_show_only_with_a_choice_and_choose_from_the_menu() {
        var page = opened(directFilm())
        playing(page, 10)
        verify(!shown(page, "playerTracks"))
        withTracks(page, [{ id: 1, type: "video", selected: true }, { id: 1, type: "audio", lang: "und", selected: true }])
        verify(!shown(page, "playerTracks"), "one sound track and no subtitles is no choice")
        withTracks(page, filmTracks)
        verify(shown(page, "playerTracks"))
        verify(findChild(page, "playerTrackMenu") === null, "built only when open")

        click(page, "playerTracks")
        verify(shown(page, "playerTrackMenu"))
        compare(named(page, "playerAudioRow0").words, "Automatic")
        compare(named(page, "playerAudioRow1").words, "English · 5.1")
        compare(named(page, "playerAudioRow2").words, "English · Commentary · Stereo")
        compare(named(page, "playerSubtitleRow0").words, "Off")
        compare(named(page, "playerSubtitleRow1").words, "English")
        compare(named(page, "playerSubtitleRow2").words, "Spanish")
        verify(named(page, "playerSubtitleRow1").chosen)
        var menu = named(page, "playerTrackMenu")
        var bar = named(page, "playerBar")
        compare(box(menu).x + menu.width, box(bar).x + bar.width, "right above the tracks button's end of the bar")
        compare(box(menu).y + menu.height, box(bar).y - 10)

        click(page, "playerSubtitleRow2")
        compare(page.core.subtitleIndex, 2)
        compare(page.surface.lastSet("sid"), 2)
        compare(sessionManager.subtitleLang, "spa")
        verify(named(page, "playerSubtitleRow2").chosen)
        verify(shown(page, "playerTrackMenu"), "a choice leaves the menu open")
        click(page, "playerAudioRow2")
        compare(page.core.audioIndex, 2)
        compare(page.surface.lastSet("aid"), 2)

        keyClick(Qt.Key_Escape)
        verify(!page.menuOpen)
        verify(!shown(page, "playerTrackMenu"))
        verify(page.activeFocus, "the keyboard is back on the page")

        // A press outside closes it, and does nothing else.
        click(page, "playerTracks")
        verify(page.menuOpen)
        mouseClick(page, page.width / 2, page.height / 2 - 120)
        settle()
        verify(!page.menuOpen)
        verify(!page.clickTimer.running)
        verify(!playerController.paused)
        verify(page.activeFocus)

        // From the keyboard: the menu takes it, and gives it back to the button.
        var tracks = named(page, "playerTracks")
        tracks.forceActiveFocus()
        keyClick(Qt.Key_Space)
        verify(page.menuOpen)
        verify(named(page, "playerTrackMenu").activeFocus, "the menu takes the keyboard")
        keyClick(Qt.Key_Escape)
        verify(!page.menuOpen)
        verify(tracks.activeFocus, "back on the tracks button")
    }

    function test_changing_subtitles_on_a_stream_the_server_restarts() {
        var page = opened(convertedFilm())
        playing(page, 100)
        withTracks(page, filmTracks)
        click(page, "playerTracks")
        click(page, "playerSubtitleRow2")
        page.core.subtitleReloadTimer.triggered()
        settle()
        compare(page.busy, "subtitles")
        compare(named(page, "playerBusyText").text, "Changing subtitles…")
        verify(!page.menuOpen, "the lists went with the old playback")
        verify(page.activeFocus)
        apiClient.answerPlay(convertedFilm({ session_id: "s2", stream_url: "/sessions/s2/master.m3u8?session=tok2",
                                             logical_start_seconds: 100 }))
        settle()
        compare(page.busy, "subtitles")
        firstRead(page)
        playing(page, 0)
        compare(page.busy, "")
        compare(apiClient.last("retryLastPlaybackFrom").subtitles.preferred_subtitle_language, "spa")
    }

    // =====================================================================================
    // Skip and the next episode.
    // =====================================================================================

    function test_skip_stays_when_the_controls_hide_and_moves_the_picture() {
        var page = opened(episode())
        playing(page, 3.5)
        verify(shown(page, "playerSkip"))
        compare(named(page, "playerSkipText").text, "Skip intro")
        var skip = named(page, "playerSkip")
        compare(skip.x + skip.width, page.rightEdge)
        compare(skip.y + skip.height, page.barY - 16, "above the bar while it shows")
        page.hideTimer.triggered()
        verify(!page.controlsVisible)
        verify(!shown(page, "playerBar"))
        verify(shown(page, "playerSkip"), "Skip stays when the controls hide")
        compare(skip.y + skip.height, page.barY - 16, "where it was: nothing moves when the controls wake")
        click(page, "playerSkip")
        compare(playerController.position, 8)
        compare(page.surface.lastSet("time-pos"), 8, "the picture follows")
        verify(!shown(page, "playerSkip"))
    }

    function test_the_next_episode_card_counts_down_stays_and_cancels() {
        var page = opened(episode())
        playing(page, 22.5)
        verify(shown(page, "playerNextCard"))
        compare(named(page, "playerNextTitle").text, "Rain Week")
        compare(named(page, "playerNextLine").text, "S2 · E5")
        compare(named(page, "playerNextStatus").text, "Plays in 8 seconds")
        var ring = named(page, "playerNextRing")
        verify(ring.visible)
        compare(ring.value, 0)
        verify(shown(page, "playerNextCancel"))
        page.core.countdownTimer.triggered()
        page.core.countdownTimer.triggered()
        compare(named(page, "playerNextStatus").text, "Plays in 6 seconds")
        compare(ring.value, 2 / 8, "the ring fills as the seconds go")
        var card = named(page, "playerNextCard")
        compare(card.width, 360)
        compare(card.mapToItem(page, 0, 0).x + card.width, page.rightEdge)
        compare(card.mapToItem(page, 0, 0).y + card.height, page.barY - 16)
        page.hideTimer.triggered()
        verify(!page.controlsVisible)
        verify(shown(page, "playerNextCard"), "the card stays when the controls hide")
        compare(card.mapToItem(page, 0, 0).y + card.height, page.barY - 16, "where it was")
        click(page, "playerNextCancel")
        verify(!shown(page, "playerNextCard"))
        compare(apiClient.last("reportPlaybackProgress").args[4], "autoplay_cancelled")
    }

    function test_the_card_sits_over_skip_and_play_now_starts_the_next_episode() {
        var page = opened(episode({ segments: [{ id: "c1", segment_type: "credits", start_seconds: 22, end_seconds: 29 }] }))
        playing(page, 22.5)
        verify(shown(page, "playerSkip"))
        compare(named(page, "playerSkipText").text, "Skip credits")
        var card = named(page, "playerNextCard")
        var skip = named(page, "playerSkip")
        compare(card.mapToItem(page, 0, 0).y + card.height, skip.y - 12)
        click(page, "playerNextPlay")
        compare(apiClient.last("startEpisodePlayback").args, [seriesId, e5])
        compare(page.busy, "next")
        compare(named(page, "playerBusyText").text, "Starting the next episode…")
        verify(!shown(page, "playerNextCard"))
    }

    // =====================================================================================
    // The end.
    // =====================================================================================

    function test_the_end_of_a_film_says_finished_and_back_leaves() {
        var page = opened(directFilm({ duration_seconds: 30 }))
        playing(page, 29)
        page.surface.reachEnd()
        tick(page)
        compare(page.ended, "finished")
        verify(shown(page, "playerStatePanel"))
        compare(named(page, "playerStateTitle").text, "Finished")
        verify(!shown(page, "playerStateAgain"))
        verify(!shown(page, "playerBar"), "nothing to move through")
        verify(shown(page, "playerBack"))
        verify(!shown(page, "playerNextCard"))
        compare(named(page, "playerDim").opacity, 0.55)
        page.hideTimer.triggered()
        verify(page.controlsVisible, "the top stays at the end")
        settle()
        verify(named(page, "playerStateBack").activeFocus, "Return does the obvious thing")
        // No key but Escape and the panel's own: M does nothing.
        page.forceActiveFocus()
        keyClick(Qt.Key_M)
        verify(!sessionManager.playbackMuted)
        click(page, "playerStateBack")
        compare(stack.pops, 1)
    }

    function test_the_end_of_an_episode_offers_the_next_from_the_kept_copy() {
        var page = opened(episode({ playback_preferences: { autoplay_enabled: false } }))
        playing(page, 22.5)
        verify(shown(page, "playerNextCard"))
        compare(named(page, "playerNextStatus").text, "Autoplay is off")
        compare(named(page, "playerNextCancel").text, "Hide", "nothing-lost-1: with no countdown the card can be hidden")
        verify(!named(page, "playerNextRing").visible)
        page.surface.reachEnd()
        tick(page)
        compare(page.ended, "finished")
        compare(Object.keys(playerController.upNext).length, 0, "the logic forgot the next episode")
        verify(shown(page, "playerStatePanel"))
        verify(shown(page, "playerNextCard"))
        compare(named(page, "playerNextTitle").text, "Rain Week")
        compare(named(page, "playerNextLine").text, "S2 · E5")
        compare(named(page, "playerNextStatus").text, "Autoplay is off")
        verify(!shown(page, "playerNextCancel"))
        var card = named(page, "playerNextCard")
        compare(card.mapToItem(page, 0, 0).y + card.height, page.height - 24)
        click(page, "playerNextPlay")
        compare(apiClient.last("startEpisodePlayback").args, [seriesId, e5])
        compare(page.busy, "next")
        verify(!shown(page, "playerStatePanel"))
    }

    // =====================================================================================
    // Failures.
    // =====================================================================================

    function test_a_start_that_failed_offers_try_again_and_close() {
        var page = failedStart({ code: "transcode_capacity_exhausted",
                                 message: "This server cannot play this item with the requested settings." })
        compare(page.ended, "failed")
        verify(shown(page, "playerFailure"))
        compare(named(page, "playerFailureSentence").text, "This server cannot play this item with the requested settings.")
        verify(shown(page, "playerRetry"))
        verify(!shown(page, "playerRetryFrom"), "nothing played: no place to go back to")
        verify(!shown(page, "playerRetryLower"), "not offered")
        verify(shown(page, "playerFailureClose"))
        verify(shown(page, "playerFailureDetails"))
        verify(!shown(page, "playerBar"))
        verify(shown(page, "playerBack"))
        compare(named(page, "playerDim").opacity, 1)
        keyClick(Qt.Key_Space)
        compare(apiClient.plays().length, 1, "no key but Escape and the panel's own")
        click(page, "playerRetry")
        compare(apiClient.sent("retryLastPlayback"), 1)
        compare(page.busy, "again")
        compare(named(page, "playerBusyText").text, "Starting again…")
        verify(!shown(page, "playerFailure"))
    }

    function test_a_failure_after_the_film_began_offers_its_place_and_keeps_its_sentence() {
        var page = opened(directFilm())
        playing(page, 4318)
        playerController.applySessionPoll({ id: "s1", state: "error", error: "The server stopped working on this film." })
        settle()
        compare(page.ended, "failed")
        verify(shown(page, "playerFailure"))
        compare(named(page, "playerFailureSentence").text, "The server stopped working on this film.")
        compare(named(page, "playerRetryFrom").text, "Try again from 1:11:58")
        // A later poll empties the logic's text: the sentence stays.
        playerController.applySessionPoll({ id: "s1", state: "error", error: null })
        settle()
        compare(playerController.sessionError, "")
        verify(page.words.failureSentence() !== "The server stopped working on this film.")
        compare(named(page, "playerFailureSentence").text, "The server stopped working on this film.")
        click(page, "playerRetryFrom")
        compare(apiClient.last("retryLastPlaybackFrom").args, [4318.5])
        compare(page.busy, "again")
    }

    function test_try_a_lower_quality_only_when_offered_and_close_leaves() {
        var page = failedStart({ message: "Too fast for this network.", details: lowerOffered })
        verify(shown(page, "playerRetryLower"))
        compare(named(page, "playerRetryLower").text, "Try a lower quality")
        click(page, "playerRetryLower")
        compare(apiClient.sent("retryLastPlaybackWithLowerQuality"), 1)
        compare(page.busy, "lower")
        compare(named(page, "playerBusyText").text, "Trying a lower quality…")
        apiClient.failPlay({ message: "Still too fast for this network." })
        settle()
        compare(page.ended, "failed")
        compare(named(page, "playerFailureSentence").text, "Still too fast for this network.")
        verify(!shown(page, "playerRetryLower"))
        var ends = playerController.endSessionCalls
        click(page, "playerFailureClose")
        compare(stack.pops, 1)
        compare(playerController.endSessionCalls, ends + 1)
    }

    function test_the_failures_details_fold_open_and_copy() {
        var page = failedStart({ code: "transcode_capacity_exhausted",
                                 message: "This server cannot play this item with the requested settings." })
        verify(!shown(page, "playerFailureRows"))
        click(page, "playerFailureDetails")
        verify(shown(page, "playerFailureRows"))
        var labels = texts(collect(named(page, "playerFailure"), "techLabel"))
        verify(labels.indexOf("The server's answer") >= 0, labels.join(", "))
        page.hideTimer.triggered()
        verify(page.controlsVisible, "the top stays while failed")
        click(page, "playerFailureCopy")
        compare(pasted(), page.words.technicalText())
        verify(pasted().indexOf("What went wrong") >= 0)
        compare(named(page, "playerFailureCopy").text, "Copied")
        compare(page.copiedBy, "failure")
        page.copiedTimer.triggered()
        compare(named(page, "playerFailureCopy").text, "Copy")
    }

    function test_a_playback_the_server_ended_says_so_and_back_leaves() {
        var page = opened(directFilm())
        playing(page, 10)
        apiClient.sessionGone("s1")
        settle()
        compare(page.ended, "stopped")
        verify(shown(page, "playerStatePanel"))
        compare(named(page, "playerStateTitle").text, "Playback stopped")
        compare(named(page, "playerStateSentence").text, "The server ended this playback.")
        verify(!shown(page, "playerStateAgain"))
        verify(!shown(page, "playerBar"))
        click(page, "playerStateBack")
        compare(stack.pops, 1)
        compare(apiClient.sent("endSession"), 1, "Back still tells the server")
    }

    function test_a_wait_without_an_answer_ends_after_a_minute() {
        var page = opened(directFilm())
        compare(page.busy, "starting")
        verify(page.core.limitTimer.running)
        page.core.limitTimer.triggered()
        compare(page.ended, "noAnswer")
        verify(!shown(page, "playerBusy"))
        verify(shown(page, "playerStatePanel"))
        compare(named(page, "playerStateTitle").text, "No answer came from the server.")
        compare(named(page, "playerStateAgain").text, "Try again")
        verify(shown(page, "playerStateBack"))
        click(page, "playerStateAgain")
        compare(apiClient.sent("retryLastPlayback"), 1, "a start that hung is asked for again as it was")
        compare(page.busy, "again")
        page.core.limitTimer.triggered()
        compare(page.ended, "noAnswer")
        click(page, "playerStateBack")
        compare(stack.pops, 1)
    }

    // J: with no playback held the retry's start is still out, so a second "Try again" could put
    // another start beside it. Back is the one choice; a late answer still plays.
    function test_no_answer_to_a_retry_offers_back_only() {
        var page = opened(directFilm())
        page.core.limitTimer.triggered()
        click(page, "playerStateAgain")
        compare(page.busy, "again")
        page.core.limitTimer.triggered()
        compare(page.ended, "noAnswer")
        verify(shown(page, "playerStatePanel"))
        compare(named(page, "playerStateTitle").text, "No answer came from the server.")
        verify(!shown(page, "playerStateAgain"), "no second start beside the first")
        verify(shown(page, "playerStateBack"))
        compare(apiClient.sent("retryLastPlayback"), 1)
        apiClient.answerPlay(directFilm({ session_id: "s2", stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        settle()
        compare(page.ended, "")
        verify(!shown(page, "playerStatePanel"))
        compare(page.busy, "starting")
        firstRead(page)
        playing(page, 0)
        compare(page.busy, "")
    }

    // =====================================================================================
    // Hiding.
    // =====================================================================================

    function test_the_controls_hide_and_the_pointer_with_them() {
        var page = opened(directFilm())
        playing(page, 10)
        var pointer = named(page, "playerPointer")
        verify(page.controlsVisible)
        verify(page.hideTimer.running)
        page.hideTimer.triggered()
        verify(!page.controlsVisible)
        verify(!shown(page, "playerBar"))
        verify(!shown(page, "playerBack"))
        verify(page.pointerHidden)
        compare(pointer.cursorShape, Qt.BlankCursor)
        mouseMove(page, page.width / 2 + 10, page.height / 2 - 120)
        verify(page.controlsVisible, "the first move shows them")
        compare(pointer.cursorShape, Qt.ArrowCursor)
        page.hideTimer.triggered()
        keyClick(Qt.Key_Up)
        verify(page.controlsVisible, "and a key")
        page.hideTimer.triggered()
        mouseClick(page, page.width / 2 + 10, page.height / 2 - 120)
        verify(page.controlsVisible, "and a press")
        page.clickTimer.stop()
    }

    function test_what_holds_the_controls() {
        var page = opened(directFilm())
        playing(page, 10)
        withTracks(page, filmTracks)
        var held = function(what) {
            page.hideTimer.triggered()
            verify(page.controlsVisible, what)
        }
        keyClick(Qt.Key_Space)
        held("paused")
        keyClick(Qt.Key_Space)

        var scrubber = named(page, "playerScrubber")
        mousePress(scrubber, scrubber.width / 2, 16)
        held("the scrubber held")
        mouseRelease(scrubber, scrubber.width / 2, 16)
        mouseMove(page, page.width / 2, page.height / 2 - 120)

        click(page, "playerTracks")
        mouseMove(page, page.width / 2, page.height / 2 - 120)
        held("the menu open")
        keyClick(Qt.Key_Escape)

        click(page, "playerInfo")
        mouseMove(page, page.width / 2, page.height / 2 - 120)
        held("the technical panel open")
        keyClick(Qt.Key_Escape)

        mouseMove(named(page, "playerBar"), 500, 70)
        held("the pointer on the bar")
        mouseMove(named(page, "playerTitle"), 5, 5)
        held("the pointer on the top")
        mouseMove(page, page.width / 2, page.height / 2 - 120)
        page.hideTimer.triggered()
        verify(!page.controlsVisible, "and nothing else")
        // A hover the window repeats under a still pointer, after what is under it changed, is
        // not a move: the controls stay hidden.
        waitForRendering(page, 100)
        wait(50)
        verify(!page.controlsVisible)
    }

    function test_the_stall_disc_shows_only_after_a_while() {
        var page = opened(directFilm())
        playing(page, 10)
        playTo(page, 10.5)
        playTo(page, 10.5)
        verify(page.core.stalled)
        verify(!shown(page, "playerBusy"), "a short stall does not flash it")
        verify(page.stallTimer.running)
        page.stallTimer.triggered()
        verify(shown(page, "playerBusy"))
        compare(named(page, "playerBusy").text, "", "the disc alone")
        verify(!shown(page, "playerBusyText"))
        playTo(page, 11)
        verify(!shown(page, "playerBusy"))
        verify(!page.stallTimer.running)
    }

    // =====================================================================================
    // Technical details.
    // =====================================================================================

    function test_the_technical_panel_opens_from_the_info_button() {
        var page = opened(directFilm())
        playing(page, 10)
        verify(findChild(page, "playerTech") === null, "built only when open")
        click(page, "playerInfo")
        verify(page.techOpen)
        verify(!page.clickTimer.running, "a press on a button of the top is not a click on the picture")
        verify(shown(page, "playerTech"))
        verify(named(page, "playerInfo").Accessible.checked)
        var tech = named(page, "playerTech")
        compare(box(tech).x + tech.width, page.width - 32)
        compare(box(tech).y, 72)
        verify(box(tech).y + tech.height <= page.barY - 16)
        var labels = texts(collect(tech, "techLabel"))
        compare(labels[0], "How it plays")
        verify(labels.indexOf("Playback state") >= 0, labels.join(", "))
        click(page, "playerTechCopy")
        compare(pasted(), page.words.technicalText())
        compare(named(page, "playerTechCopy").text, "Copied")
        compare(page.copiedBy, "tech")
        page.copiedTimer.triggered()
        compare(named(page, "playerTechCopy").text, "Copy")
        keyClick(Qt.Key_Escape)
        verify(!page.techOpen)
        verify(!shown(page, "playerTech"))
        verify(page.activeFocus)
        click(page, "playerInfo")
        click(page, "playerTechClose")
        verify(!page.techOpen)
        // Escape with nothing open and the window not full screen does nothing.
        keyClick(Qt.Key_Escape)
        compare(stack.pops, 0)
        verify(page.activeFocus)
    }

    // =====================================================================================
    // A narrow window.
    // =====================================================================================

    function test_narrow_nothing_lies_over_anything_else() {
        testWindow.width = 1000
        testWindow.height = 720
        tryCompare(host, "width", 1000)
        var page = opened(episode({ segments: [{ id: "c1", segment_type: "credits", start_seconds: 22, end_seconds: 29 }] }))
        verify(page.narrow)
        playing(page, 22.5)
        withTracks(page, filmTracks)
        compare(box(named(page, "playerBack")).x, 16)
        compare(box(named(page, "playerBar")).x, 16)
        compare(named(page, "playerBar").width, 1000 - 32)
        compare(named(page, "playerNextCard").width, 320)
        var check = function(names, what) {
            for (var i = 0; i < names.length; ++i) {
                verify(shown(page, names[i]), what + ": " + names[i])
                var a = box(named(page, names[i]))
                verify(a.x >= 0 && a.y >= 0 && a.x + a.w <= 1000 && a.y + a.h <= 720, what + ": " + names[i] + " inside the window")
                for (var j = i + 1; j < names.length; ++j) {
                    verify(apart(a, box(named(page, names[j]))), what + ": " + names[i] + " and " + names[j])
                }
            }
        }
        click(page, "playerTracks")
        compare(named(page, "playerTrackMenu").width, 260 + 16, "one column")
        check(["playerBack", "playerTitle", "playerInfo", "playerBar", "playerTrackMenu"], "the menu open")
        verify(!shown(page, "playerSkip"), "Skip makes way for the menu")
        verify(!shown(page, "playerNextCard"), "and so does the card")
        keyClick(Qt.Key_Escape)
        click(page, "playerInfo")
        compare(named(page, "playerTech").width, 320)
        check(["playerBack", "playerTitle", "playerInfo", "playerBar", "playerTech", "playerSkip", "playerNextCard"],
              "the technical panel open")
    }

    // =====================================================================================
    // The keyboard and the hidden controls (page-1, page-2, page-3, page-4).
    // =====================================================================================

    function focusOn() { return testWindow.activeFocusItem }

    // page-1: Back, the first Tab stop, hides with the controls; Space must then pause, not leave.
    function test_the_keyboard_leaves_the_top_and_the_bar_when_they_hide() {
        var page = opened(directFilm())
        playing(page, 10)
        verify(page.activeFocus)
        keyClick(Qt.Key_Tab)
        verify(named(page, "playerBack").activeFocus, "the first Tab stop is Back")
        page.hideTimer.triggered()
        verify(!page.controlsVisible)
        verify(page.activeFocus, "the keyboard is back on the page")
        keyClick(Qt.Key_Space)
        verify(playerController.paused, "Space pauses")
        compare(stack.pops, 0, "and does not leave the film")
        compare(playerController.endSessionCalls, 0)
        keyClick(Qt.Key_Space)
        verify(!playerController.paused)

        // "Technical details" opened and closed from the keyboard leaves the keyboard on Info.
        keyClick(Qt.Key_Tab)
        keyClick(Qt.Key_Tab)
        verify(named(page, "playerInfo").activeFocus)
        keyClick(Qt.Key_Return)
        verify(page.techOpen)
        keyClick(Qt.Key_Escape)
        verify(!page.techOpen)
        verify(named(page, "playerInfo").activeFocus)
        page.hideTimer.triggered()
        verify(!page.controlsVisible)
        verify(page.activeFocus)
        keyClick(Qt.Key_Space)
        verify(playerController.paused)
        verify(!page.techOpen, "Space does not open the panel unseen")
        keyClick(Qt.Key_Space)

        // A control of the bar.
        named(page, "playerFullScreen").forceActiveFocus(Qt.TabFocusReason)
        page.hideTimer.triggered()
        verify(!page.controlsVisible)
        verify(page.activeFocus)
        keyClick(Qt.Key_Space)
        verify(playerController.paused)
        verify(!page.fullScreen)
    }

    // page-1: Return on Skip skips, Skip goes, and Space pauses again.
    function test_return_on_skip_then_space_pauses() {
        var page = opened(episode())
        playing(page, 3.5)
        named(page, "playerSkip").forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Return)
        settle()
        compare(playerController.position, 8)
        verify(!shown(page, "playerSkip"))
        verify(page.activeFocus, "the keyboard is back on the page")
        keyClick(Qt.Key_Space)
        verify(playerController.paused)
    }

    // page-1, page-v2: Skip and the card stay when the controls hide, and so does the keyboard on
    // them; they give it back to the page when they go.
    function test_skip_and_the_card_keep_the_keyboard_while_shown_and_give_it_back_when_gone() {
        var page = opened(episode())
        playing(page, 3.5)
        var skip = named(page, "playerSkip")
        skip.forceActiveFocus(Qt.TabFocusReason)
        page.hideTimer.triggered()
        settle()
        verify(!page.controlsVisible)
        verify(shown(page, "playerSkip"), "Skip stays")
        verify(skip.activeFocus, "and keeps the keyboard")
        playing(page, 9)                                  // the intro is over
        settle()
        verify(!shown(page, "playerSkip"))
        verify(page.activeFocus, "Skip gone: the keyboard is back on the page")
        keyClick(Qt.Key_Space)
        verify(playerController.paused)
        keyClick(Qt.Key_Space)

        // Skip still shown: Return on it skips.
        page.core.seekTo(4)
        playing(page, 4)
        verify(shown(page, "playerSkip"))
        skip.forceActiveFocus(Qt.TabFocusReason)
        page.hideTimer.triggered()
        settle()
        verify(!page.controlsVisible)
        verify(skip.activeFocus)
        keyClick(Qt.Key_Return)
        settle()
        compare(playerController.position, 8, "Return skips")
        verify(!shown(page, "playerSkip"))
        verify(page.activeFocus)

        // The card: the keyboard on "Cancel" stays there while the card shows, and Return cancels.
        playing(page, 22.5)
        verify(shown(page, "playerNextCard"))
        var cancel = named(page, "playerNextCancel")
        cancel.forceActiveFocus(Qt.TabFocusReason)
        page.hideTimer.triggered()
        settle()
        verify(!page.controlsVisible)
        verify(shown(page, "playerNextCard"), "the card stays")
        verify(cancel.activeFocus, "and so does the keyboard on it")
        keyClick(Qt.Key_Return)
        settle()
        compare(apiClient.last("reportPlaybackProgress").args[4], "autoplay_cancelled")
        verify(!shown(page, "playerNextCard"))
        verify(page.activeFocus, "the card gone: the keyboard is back on the page")
        compare(apiClient.sent("startEpisodePlayback"), 0)
    }

    // page-2: every key wakes the controls, and Tab then reaches them.
    function test_every_key_wakes_the_controls() {
        var page = opened(directFilm())
        playing(page, 10)
        page.hideTimer.triggered()
        verify(!page.controlsVisible)
        keyClick(Qt.Key_Escape)
        verify(page.controlsVisible, "Escape")
        compare(stack.pops, 0)
        page.hideTimer.triggered()
        keyClick(Qt.Key_A)
        verify(page.controlsVisible, "a key the page does not act on")
        page.hideTimer.triggered()
        verify(!page.controlsVisible)
        keyClick(Qt.Key_Tab)
        verify(page.controlsVisible, "Tab")
        verify(named(page, "playerBack").activeFocus, "and Tab is not taken: it reaches Back")

        // With the fade the app has, Tab still reaches the controls it wakes.
        page.forceActiveFocus()
        page.fadeMs = 180
        page.hideTimer.triggered()
        verify(!page.controlsVisible)
        tryVerify(function() { return !shown(page, "playerBack") })
        keyClick(Qt.Key_Tab)
        verify(page.controlsVisible)
        verify(named(page, "playerBack").activeFocus)
    }

    // page-3: a shown stall holds the controls and wakes them.
    function test_a_shown_stall_holds_and_wakes_the_controls() {
        var page = opened(directFilm())
        playing(page, 10)
        page.hideTimer.triggered()
        verify(!page.controlsVisible)
        playTo(page, 10.5)
        playTo(page, 10.5)
        page.stallTimer.triggered()
        verify(shown(page, "playerBusy"))
        verify(page.controlsVisible, "the stall wakes them")
        page.hideTimer.triggered()
        verify(page.controlsVisible, "and holds them: Back is there")
        verify(shown(page, "playerBack"))
        playTo(page, 11)
        verify(!shown(page, "playerBusy"))
        page.hideTimer.triggered()
        verify(!page.controlsVisible)
    }

    // page-4: the keyboard on the bar does not hold the controls.
    function test_the_keyboard_on_the_bar_does_not_hold_the_controls() {
        var page = opened(directFilm())
        playing(page, 10)
        named(page, "playerVolume").forceActiveFocus(Qt.TabFocusReason)
        tryVerify(function() { return findChild(page, "playerVolumePanel") !== null }, 1000, "the keyboard opens the panel")
        page.hideTimer.triggered()
        tryVerify(function() { return !page.controlsVisible }, 3000, "the controls hide")
        verify(findChild(page, "playerVolumePanel") === null, "and the volume panel with them")
        verify(page.activeFocus)

        // page-v1: Tab from the volume button reaches its slider; the keyboard there holds
        // nothing either, and comes back to the page when the controls hide.
        mouseMove(page, page.width / 2 + 5, page.height / 2 - 120)
        verify(page.controlsVisible)
        named(page, "playerVolume").forceActiveFocus(Qt.TabFocusReason)
        tryVerify(function() { return findChild(page, "playerVolumeSlider") !== null }, 1000)
        keyClick(Qt.Key_Tab)
        verify(named(page, "playerVolumeSlider").activeFocus, "Tab from the volume button lands on the slider")
        keyClick(Qt.Key_Up)
        compare(sessionManager.playbackVolume, 100)
        keyClick(Qt.Key_Down)
        compare(sessionManager.playbackVolume, 95, "the slider takes the keys")
        page.hideTimer.triggered()
        tryVerify(function() { return !page.controlsVisible }, 3000, "the controls hide with the keyboard on the slider")
        verify(page.pointerHidden)
        verify(!page.volumeOpen)
        verify(findChild(page, "playerVolumePanel") === null, "and the volume panel with them")
        verify(page.activeFocus, "the keyboard is the page's")
        keyClick(Qt.Key_Space)
        verify(playerController.paused, "Space pauses")
        keyClick(Qt.Key_Space)

        // The tracks button the keyboard comes back to when the menu closes.
        withTracks(page, filmTracks)
        mouseMove(page, page.width / 2 + 5, page.height / 2 - 120)
        var tracks = named(page, "playerTracks")
        tracks.forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Space)
        verify(page.menuOpen)
        keyClick(Qt.Key_Escape)
        verify(tracks.activeFocus)
        page.hideTimer.triggered()
        verify(!page.controlsVisible)
        verify(page.activeFocus)
    }

    // =====================================================================================
    // What lies over what (page-5, page-6, page-7, page-8, visual-5, visual-9, visual-11).
    // =====================================================================================

    // page-5
    function test_the_technical_panel_closes_when_the_playback_fails_stops_or_hangs() {
        var kinds = ["failed", "stopped", "noAnswer"]
        for (var i = 0; i < kinds.length; ++i) {
            init()
            var kind = kinds[i]
            var page = opened(directFilm())
            if (kind !== "noAnswer") playing(page, 4318)
            click(page, "playerInfo")
            verify(page.techOpen, kind)
            if (kind === "failed") playerController.applySessionPoll({ id: "s1", state: "error", error: "The server stopped working on this film." })
            if (kind === "stopped") apiClient.sessionGone("s1")
            if (kind === "noAnswer") page.core.limitTimer.triggered()
            settle()
            compare(page.ended, kind)
            verify(!page.techOpen, kind)
            verify(!shown(page, "playerTech"), kind)
            page.destroy()
            settle()
        }
    }

    // page-6, visual-3: the volume panel is clear of Skip and the card, and its slider takes presses.
    function test_skip_and_the_card_stand_above_the_open_volume_panel() {
        var page = opened(episode({ segments: [{ id: "c1", segment_type: "credits", start_seconds: 22, end_seconds: 29 }] }))
        playing(page, 22.5)
        verify(shown(page, "playerSkip"))
        verify(shown(page, "playerNextCard"))
        mouseMove(named(page, "playerVolume"), 18, 18)
        tryVerify(function() { return findChild(page, "playerVolumePanel") !== null })
        waitForRendering(page, 100)
        var panel = box(named(page, "playerVolumePanel"))
        verify(apart(panel, box(named(page, "playerSkip"))), "clear of Skip")
        verify(apart(panel, box(named(page, "playerNextCard"))), "clear of the card")
        var skip = box(named(page, "playerSkip"))
        var card = box(named(page, "playerNextCard"))
        verify(skip.y + skip.h <= panel.y && card.y + card.h <= skip.y, "above it")
        var slider = named(page, "playerVolumeSlider")
        var at = slider.mapToItem(host, slider.width / 2, 8 + 108 / 2)
        var before = playerController.position
        mouseMove(host, at.x, at.y)
        mouseClick(host, at.x, at.y)
        settle()
        compare(sessionManager.playbackVolume, 50, "the press reaches the slider")
        compare(playerController.position, before, "and skips nothing")
        verify(shown(page, "playerNextCard"), "nor starts the next episode")
        compare(apiClient.sent("startEpisodePlayback"), 0)
    }

    // V4: the page takes where the volume panel is, and whether it is open, from the bar's own
    // word; it does not look for the control by name or repeat its measures.
    function test_the_page_takes_the_volume_panels_place_from_the_bar() {
        var page = opened(episode({ segments: [{ id: "c1", segment_type: "credits", start_seconds: 22, end_seconds: 29 }] }))
        playing(page, 22.5)
        var bar = named(page, "playerBar")
        compare(page.volumeControl, undefined, "no control found by its name")
        verify(!bar.volumeOpen)
        verify(!page.volumeOpen)
        compare(page.volumeTop, page.barY + bar.volumePanelTop)
        mouseMove(named(page, "playerVolume"), 18, 18)
        tryVerify(function() { return findChild(page, "playerVolumePanel") !== null })
        verify(bar.volumeOpen)
        verify(page.volumeOpen)
        waitForRendering(page, 100)
        var panel = box(named(page, "playerVolumePanel"))
        compare(panel.y, page.barY + bar.volumePanelTop, "where the bar says its panel's top is")
        compare(page.volumeTop, panel.y)
        var skip = box(named(page, "playerSkip"))
        compare(skip.y + skip.h, panel.y - 12, "Skip stands 12 above it")
        mouseMove(page, page.width / 2, page.height / 2 - 120)
        tryVerify(function() { return !bar.volumeOpen }, 2000)
        verify(!page.volumeOpen)
        skip = box(named(page, "playerSkip"))
        compare(skip.y + skip.h, page.barY - 16, "and back above the bar once it closes")
    }

    // V5: the open volume panel is drawn above "Technical details", and takes the presses there.
    function test_the_open_volume_panel_lies_above_the_technical_panel() {
        // Windows low enough for the panel's rows to reach down beside the volume panel.
        var sizes = [[1440, 720], [1000, 720]]
        for (var s = 0; s < sizes.length; ++s) {
            init()
            testWindow.width = sizes[s][0]
            testWindow.height = sizes[s][1]
            tryCompare(host, "height", sizes[s][1])
            tryCompare(host, "width", sizes[s][0])
            var what = sizes[s].join("x")
            var page = opened(directFilm())
            playing(page, 10)
            click(page, "playerInfo")
            verify(page.techOpen, what)
            mouseMove(named(page, "playerVolume"), 18, 18)
            tryVerify(function() { return findChild(page, "playerVolumePanel") !== null })
            waitForRendering(page, 100)
            var panel = box(named(page, "playerVolumePanel"))
            var tech = box(named(page, "playerTech"))
            verify(!apart(panel, tech), what + ": the two meet here, so the order matters " + JSON.stringify(panel) + " " + JSON.stringify(tech))
            // A point of the slider's track that lies over the technical panel.
            var slider = named(page, "playerVolumeSlider")
            var trackTop = slider.mapToItem(host, 0, 8).y
            var low = Math.max(trackTop, tech.y)
            var high = Math.min(trackTop + 108, tech.y + tech.h)
            verify(high - low > 8, what + ": the slider's track meets the technical panel")
            var at = slider.mapToItem(host, slider.width / 2, 0)
            at = { x: at.x, y: Math.round((low + high) / 2) }
            verify(at.x >= tech.x && at.x <= tech.x + tech.w, what)
            var wanted = slider.valueAt(slider.mapFromItem(host, at.x, at.y).y)
            verify(wanted > 0 && wanted < 100, what + ": " + wanted)
            mouseMove(host, at.x, at.y)
            wait(400)
            verify(findChild(page, "playerVolumePanel") !== null, what + ": the pointer on it keeps it open")
            mouseClick(host, at.x, at.y)
            settle()
            compare(sessionManager.playbackVolume, wanted, what + ": the press reaches the slider")
            verify(page.techOpen, what + ": and the technical panel stays")
            page.destroy()
            settle()
        }
    }

    // page-v5: while the playback is stopped or ran into the limit, the info button opens the
    // technical panel as usual and the state panel stands in the room left of it.
    function test_the_state_panel_stands_clear_of_the_technical_panel() {
        var sizes = [[1000, 720], [1440, 900]]
        var kinds = ["stopped", "noAnswer"]
        for (var s = 0; s < sizes.length; ++s) {
            for (var k = 0; k < kinds.length; ++k) {
                init()
                testWindow.width = sizes[s][0]
                testWindow.height = sizes[s][1]
                tryCompare(host, "width", sizes[s][0])
                var what = sizes[s].join("x") + " " + kinds[k]
                var page = opened(directFilm())
                if (kinds[k] === "stopped") {
                    playing(page, 10)
                    apiClient.sessionGone("s1")
                } else {
                    page.core.limitTimer.triggered()
                }
                settle()
                compare(page.ended, kinds[k], what)
                var state = named(page, "playerStatePanel")
                compare(box(state).x + state.width / 2, page.width / 2, what + ": centred while alone")
                click(page, "playerInfo")
                verify(page.techOpen, what + ": the panel opens as usual")
                verify(shown(page, "playerTech"), what)
                waitForRendering(page, 50)
                var a = box(state)
                var t = box(named(page, "playerTech"))
                verify(apart(a, t), what + ": neither covers the other " + JSON.stringify(a) + " " + JSON.stringify(t))
                verify(a.x + a.w <= t.x, what + ": the state panel stands left of it")
                verify(a.x >= 0 && a.y >= 0 && a.y + a.h <= page.height, what + ": inside the window")
                verify(apart(a, box(named(page, "playerBack"))), what + ": and clear of the top")
                click(page, "playerTechClose")
                verify(!page.techOpen, what)
                compare(box(state).x + state.width / 2, page.width / 2, what + ": centred again")
                page.destroy()
                settle()
            }
        }
    }

    // page-7: while the menu is open Skip and the card are not shown; the menu and the
    // technical panel take turns.
    function test_the_menu_and_the_technical_panel_take_turns_and_skip_and_the_card_make_way() {
        testWindow.width = 1000
        testWindow.height = 720
        tryCompare(host, "width", 1000)
        var page = opened(episode({ segments: [{ id: "c1", segment_type: "credits", start_seconds: 22, end_seconds: 29 }] }))
        playing(page, 22.5)
        var tracks = [{ id: 1, type: "video", selected: true },
                      { id: 1, type: "audio", lang: "jpn", selected: true }, { id: 2, type: "audio", lang: "eng" }]
        var langs = ["eng", "spa", "por", "fre", "ger", "ita", "ara", "rus", "ind", "may", "tha"]
        for (var i = 0; i < langs.length; ++i) tracks.push({ id: i + 1, type: "sub", lang: langs[i] })
        withTracks(page, tracks)
        verify(shown(page, "playerSkip"))
        verify(shown(page, "playerNextCard"))
        click(page, "playerTracks")
        verify(page.menuOpen)
        verify(!shown(page, "playerSkip"), "Skip makes way for the menu")
        verify(!shown(page, "playerNextCard"), "the card too")
        var menu = box(named(page, "playerTrackMenu"))
        verify(apart(menu, box(named(page, "playerInfo"))), "the menu keeps under the top")
        verify(menu.y >= page.techY, "16 under the top's foot: " + menu.y)
        keyClick(Qt.Key_Escape)
        verify(shown(page, "playerSkip"), "they come back")
        verify(shown(page, "playerNextCard"))

        click(page, "playerInfo")
        verify(page.techOpen)
        click(page, "playerTracks")
        verify(page.menuOpen)
        verify(!page.techOpen, "opening the menu closes the panel")
        page.openTech()
        verify(page.techOpen)
        verify(!page.menuOpen, "opening the panel closes the menu")
    }

    // page-7: when the technical panel has less room than its least height, Skip and the card give way.
    function test_skip_and_the_card_give_way_to_a_technical_panel_short_of_room() {
        testWindow.width = 1000
        testWindow.height = 600
        tryCompare(host, "height", 600)
        var page = opened(episode({ segments: [{ id: "c1", segment_type: "credits", start_seconds: 22, end_seconds: 29 }] }))
        playing(page, 22.5)
        verify(shown(page, "playerSkip"))
        verify(shown(page, "playerNextCard"))
        click(page, "playerInfo")
        var tech = box(named(page, "playerTech"))
        verify(!shown(page, "playerSkip"), "Skip gives way")
        verify(!shown(page, "playerNextCard"), "and the card")
        verify(tech.y + tech.h <= page.barY - 16, "the panel keeps clear of the bar")
        click(page, "playerTechClose")
        verify(shown(page, "playerSkip"))
        verify(shown(page, "playerNextCard"))

        // With room enough they stay beside it.
        testWindow.height = 900
        tryCompare(host, "height", 900)
        click(page, "playerInfo")
        verify(shown(page, "playerSkip"))
        verify(shown(page, "playerNextCard"))
        verify(apart(box(named(page, "playerTech")), box(named(page, "playerNextCard"))))
    }

    // visual-4 (the page's half): the menu takes the room under the top and no more.
    function test_the_menu_keeps_under_the_top_with_many_tracks() {
        var sizes = [[1000, 720], [1280, 720]]
        for (var s = 0; s < sizes.length; ++s) {
            init()
            testWindow.width = sizes[s][0]
            testWindow.height = sizes[s][1]
            tryCompare(host, "width", sizes[s][0])
            var page = opened(directFilm())
            playing(page, 10)
            var tracks = [{ id: 1, type: "video", selected: true },
                          { id: 1, type: "audio", lang: "jpn", selected: true }, { id: 2, type: "audio", lang: "eng" }]
            for (var i = 0; i < 20; ++i) tracks.push({ id: i + 1, type: "sub", lang: "eng", title: "Track " + i })
            withTracks(page, tracks)
            click(page, "playerTracks")
            var menu = named(page, "playerTrackMenu")
            compare(menu.maxHeight, page.barY - 10 - page.techY, sizes[s].join("x"))
            var m = box(menu)
            verify(m.y >= page.techY, sizes[s].join("x") + ": " + m.y)
            compare(m.y + m.h, page.barY - 10)
            page.destroy()
            settle()
        }
    }

    // page-8, visual-7: the refused seek's notice goes when the playback ends.
    function test_the_seek_notice_shows_only_while_nothing_has_ended() {
        var page = opened(convertedFilm())
        playing(page, 100)
        keyClick(Qt.Key_Right)
        apiClient.failSeek("No.")
        settle()
        verify(shown(page, "playerSeekNotice"))
        playerController.applySessionPoll({ id: "s1", state: "error", error: "The server stopped working on this film." })
        settle()
        compare(page.ended, "failed")
        verify(!shown(page, "playerSeekNotice"), "not over the failure")
        page.destroy()
        settle()

        init()
        page = opened(convertedFilm())
        playing(page, 100)
        keyClick(Qt.Key_Right)
        apiClient.failSeek("No.")
        settle()
        verify(shown(page, "playerSeekNotice"))
        apiClient.sessionGone("s1")
        settle()
        compare(page.ended, "stopped")
        verify(!shown(page, "playerSeekNotice"), "not under \"Playback stopped\"")
        page.destroy()
        settle()

        // page-v3: nor does it come back when a retry begins after the failure.
        var retries = ["playerRetry", "playerRetryFrom"]
        for (var i = 0; i < retries.length; ++i) {
            init()
            page = opened(convertedFilm())
            playing(page, 100)
            keyClick(Qt.Key_Right)
            apiClient.failSeek("No.")
            settle()
            verify(shown(page, "playerSeekNotice"), retries[i])
            playerController.applySessionPoll({ id: "s1", state: "error", error: "The server stopped working on this film." })
            settle()
            compare(page.ended, "failed", retries[i])
            click(page, retries[i])
            compare(page.busy, "again", retries[i])
            compare(page.ended, "", retries[i])
            verify(!shown(page, "playerSeekNotice"), retries[i] + ": not beside \"Starting again…\"")
            compare(named(page, "playerSeekNoticeText").text, "", retries[i])
            page.destroy()
            settle()
        }
    }

    // visual-9: the notice stands above the band where the scrubber shows the pointer's time.
    function test_the_seek_notice_stands_above_the_pointers_time() {
        var page = opened(convertedFilm())
        playing(page, 100)
        keyClick(Qt.Key_Right)
        apiClient.failSeek("No.")
        settle()
        var notice = named(page, "playerSeekNotice")
        verify(shown(page, "playerSeekNotice"))
        var scrubber = named(page, "playerScrubber")
        mouseMove(scrubber, 40, 16)
        tryVerify(function() { return shown(page, "scrubberLabel") })
        verify(apart(box(notice), box(named(page, "scrubberLabel"))))
        verify(box(notice).y + notice.height <= page.barY - 44)
    }

    // visual-5: Skip and the card stand above the bar's place, so nothing moves when the
    // pointer wakes the controls; a click aimed at Skip skips.
    function test_skip_and_the_card_do_not_move_when_the_controls_wake() {
        var page = opened(episode())
        playing(page, 3.5)
        var skip = named(page, "playerSkip")
        waitForRendering(page, 100)
        var shownBox = box(skip)
        page.hideTimer.triggered()
        verify(!page.controlsVisible)
        compare(JSON.stringify(box(skip)), JSON.stringify(shownBox))
        waitForRendering(page, 100)
        var at = skip.mapToItem(host, skip.width / 2, skip.height / 2)
        mouseMove(host, at.x, at.y)
        settle()
        verify(page.controlsVisible)
        compare(JSON.stringify(box(skip)), JSON.stringify(shownBox), "Skip stays where it was")
        waitForRendering(page, 50)
        mouseClick(host, at.x, at.y)
        settle()
        compare(playerController.position, 8, "the click skips")
        verify(!page.core.muted)

        // The card, without Skip.
        playing(page, 22.5)
        var card = named(page, "playerNextCard")
        waitForRendering(page, 50)
        var cardBox = JSON.stringify(box(card))
        page.hideTimer.triggered()
        verify(!page.controlsVisible)
        compare(JSON.stringify(box(card)), cardBox)
        mouseMove(host, at.x - 40, at.y - 60)
        settle()
        verify(page.controlsVisible)
        compare(JSON.stringify(box(card)), cardBox, "the card stays where it was")
    }

    // visual-11: the failure panel keeps clear of the top, unfolded and long.
    function test_the_failure_panel_keeps_clear_of_the_top() {
        testWindow.width = 1000
        testWindow.height = 720
        tryCompare(host, "width", 1000)
        standInFrame.playing = { mediaId: filmId, title: "The Lord of the Rings: The Return of the King (Extended Edition)",
                                 year: 2003, kind: "movie", art: "", episodeId: "", line: "", lines: {} }
        var log = []
        for (var i = 0; i < 60; ++i) log.push("line " + i + " of the server log with some words")
        var page = failedStart({ code: "transcode_capacity_exhausted",
                                 message: "This server cannot play this item with the requested settings.",
                                 details: { log: log.join("\n") } })
        click(page, "playerFailureDetails")
        waitForRendering(page, 50)
        var failure = box(named(page, "playerFailure"))
        verify(failure.y >= page.topY + 40 + 16, "under the top's foot: " + failure.y)
        verify(apart(failure, box(named(page, "playerTitle"))))
        verify(failure.y + failure.h <= 720)
    }

    // =====================================================================================
    // K2, K3, K4.
    // =====================================================================================

    // K2: nothing plays or pauses while busy; Back, the details, volume and full screen work.
    function test_play_and_pause_are_not_offered_while_busy() {
        var page = opened(convertedFilm())
        compare(page.busy, "starting")
        var play = named(page, "playerPlayPause")
        compare(play.Accessible.name, "Busy")
        verify(shown(page, "playBusy"))
        page.surface.clearLog()
        keyClick(Qt.Key_Space)
        mouseClick(page, page.width / 2, page.height / 2 - 120)
        mouseClick(play)
        settle()
        verify(!playerController.paused)
        compare(page.surface.sets("pause"), [])
        keyClick(Qt.Key_Down)
        compare(sessionManager.playbackVolume, 95, "volume")
        click(page, "playerInfo")
        verify(page.techOpen, "the technical details")
        keyClick(Qt.Key_Escape)
        keyClick(Qt.Key_F)
        tryCompare(testWindow, "visibility", Window.FullScreen)
        keyClick(Qt.Key_F)
        tryVerify(function() { return testWindow.visibility !== Window.FullScreen })
        click(page, "playerBack")
        compare(stack.pops, 1, "Back")
    }

    // K3: while the menu is open no key of the page's acts.
    function test_no_key_of_the_page_acts_while_the_menu_is_open() {
        var page = opened(directFilm())
        playing(page, 10)
        withTracks(page, filmTracks)
        click(page, "playerTracks")
        verify(named(page, "playerTrackMenu").activeFocus)
        page.surface.clearLog()
        keyClick(Qt.Key_Space)
        verify(!playerController.paused, "Space chooses in the menu")
        verify(page.menuOpen)
        // Even with the keyboard on the page.
        page.forceActiveFocus()
        keyClick(Qt.Key_Space)
        keyClick(Qt.Key_M)
        keyClick(Qt.Key_F)
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Down)
        settle()
        verify(!playerController.paused)
        verify(!sessionManager.playbackMuted)
        verify(!page.fullScreen)
        compare(page.surface.sets("time-pos"), [])
        compare(sessionManager.playbackVolume, 100)
        verify(page.menuOpen)
        keyClick(Qt.Key_Escape)
        verify(!page.menuOpen, "Escape closes it")
    }

    // K4: while failed, the info button unfolds the failure panel's own details.
    function test_the_info_button_unfolds_the_failures_details() {
        var page = failedStart({ code: "transcode_capacity_exhausted",
                                 message: "This server cannot play this item with the requested settings." })
        verify(!shown(page, "playerFailureRows"))
        click(page, "playerInfo")
        verify(!page.techOpen, "the panel at the right is not opened")
        verify(findChild(page, "playerTech") === null)
        verify(shown(page, "playerFailureRows"))
        verify(named(page, "playerInfo").Accessible.checked)
        click(page, "playerInfo")
        verify(!shown(page, "playerFailureRows"), "and folds them again")
    }

    // =====================================================================================
    // What the first step changed (lost-1, lost-2, page-9, standins-5).
    // =====================================================================================

    // lost-1: the six-second reread does not close the open menu.
    function test_the_menu_stays_open_through_the_tracks_reread() {
        var page = opened(directFilm())
        playing(page, 10)
        withTracks(page, filmTracks)
        click(page, "playerTracks")
        verify(page.menuOpen)
        page.core.trackRereadTimer.triggered()
        settle()
        verify(page.menuOpen, "the same tracks: the menu stays")
        verify(shown(page, "playerTrackMenu"))
        verify(named(page, "playerTrackMenu").activeFocus)
        withTracks(page, [{ id: 1, type: "video", selected: true }, { id: 1, type: "audio", lang: "eng", selected: true }])
        settle()
        verify(!page.menuOpen, "the choice is gone: it closes")
    }

    // lost-2: at "Finished", Technical details still says why the next episode is next.
    function test_why_the_next_episode_is_next_stays_after_the_end() {
        var page = opened(episode({ up_next: rainWeek({ reason: "next_unwatched_episode" }),
                                    playback_preferences: { autoplay_enabled: false } }))
        playing(page, 22.5)
        page.surface.reachEnd()
        tick(page)
        compare(page.ended, "finished")
        click(page, "playerInfo")
        var labels = texts(collect(named(page, "playerTech"), "techLabel"))
        verify(labels.indexOf("Why this episode is next") >= 0, labels.join(", "))
        click(page, "playerTechCopy")
        verify(pasted().indexOf("next_unwatched_episode") >= 0, "and in the copy")
    }

    // page-9: a next episode the server says is not available is not offered at the end.
    function test_a_kept_next_episode_not_available_is_not_offered() {
        var page = opened(episode({ up_next: rainWeek({ available: false }) }))
        playing(page, 22.5)
        verify(!shown(page, "playerNextCard"))
        page.surface.reachEnd()
        tick(page)
        compare(page.ended, "finished")
        verify(!shown(page, "playerNextCard"), "no card, no \"Play now\"")
    }

    // standins-5: the test's surface takes its delivery from the controller, as PlayerSurface
    // does, so a converted stream's first track read waits longer.
    function test_a_converted_streams_first_track_read_waits_longer() {
        var page = opened(convertedFilm())
        verify(page.surface.hlsDelivery)
        compare(page.core.trackRefreshTimer.interval, 1200)
        page.destroy()
        settle()

        init()
        page = opened(episode())
        verify(!page.surface.hlsDelivery)
        compare(page.core.trackRefreshTimer.interval, 500)
        page.core.firstTracksMs = hour - 2
        page.core.firstTracksHlsMs = hour - 1
        playing(page, 22.5)
        click(page, "playerNextPlay")
        apiClient.answerPlay(episode({ session_id: "s2", mode: "video_transcode", delivery: "hls_fmp4",
                                       server_seek_required: true, stream_url: "/sessions/s2/master.m3u8?session=tok2",
                                       playback_state: { item_type: "episode", item_id: e5 } }))
        settle()
        verify(page.surface.hlsDelivery, "the next playback's delivery")
        compare(page.core.trackRefreshTimer.interval, hour - 1)
    }

    // =====================================================================================
    // The third fix round (pp-1, pp-2, pp-4, nothing-lost-1, O1, T2, mp-3, mp-5).
    // =====================================================================================

    // pp-1: a hold by the page's state that ends starts the hide timer again, also while the
    // keyboard on the volume button or slider keeps the volume panel open.
    function test_a_hold_by_the_pages_state_that_ends_starts_the_hide_timer_again() {
        // A stall that outlasts the timer, the keyboard on the volume button.
        var page = opened(directFilm())
        playing(page, 10)
        named(page, "playerVolume").forceActiveFocus(Qt.TabFocusReason)
        tryVerify(function() { return findChild(page, "playerVolumePanel") !== null }, 1000)
        playTo(page, 10.5)
        playTo(page, 10.5)
        page.stallTimer.triggered()
        verify(page.stallShown)
        page.hideTimer.stop()
        page.hideTimer.triggered()                   // it runs out during the stall, as a one-shot does
        verify(page.controlsVisible)
        verify(!page.hideDue, "a hold by state sets nothing due")
        playTo(page, 11)                             // the stall ends by itself
        verify(!page.stallShown)
        verify(page.hideTimer.running, "the stall's end starts the timer again")
        page.hideTimer.triggered()
        tryVerify(function() { return !page.controlsVisible }, 3000, "the controls hide")
        verify(page.pointerHidden)
        verify(!page.volumeOpen)
        verify(findChild(page, "playerVolumePanel") === null, "and the volume panel with them")
        verify(page.activeFocus, "the keyboard is the page's")
        page.destroy()
        settle()

        // The same stall with the keyboard on the page.
        init()
        page = opened(directFilm())
        playing(page, 10)
        playTo(page, 10.5)
        playTo(page, 10.5)
        page.stallTimer.triggered()
        page.hideTimer.stop()
        page.hideTimer.triggered()
        playTo(page, 11)
        verify(page.hideTimer.running)
        page.hideTimer.triggered()
        verify(!page.controlsVisible)
        page.destroy()
        settle()

        // "Starting…" that outlasts the timer, the keyboard on the volume button.
        init()
        page = opened(directFilm())
        compare(page.busy, "starting")
        named(page, "playerVolume").forceActiveFocus(Qt.TabFocusReason)
        tryVerify(function() { return page.volumeOpen }, 1000)
        page.hideTimer.stop()
        page.hideTimer.triggered()
        verify(page.controlsVisible)
        playing(page, 0)
        compare(page.busy, "")
        verify(page.hideTimer.running, "the start's end starts the timer again")
        page.hideTimer.triggered()
        tryVerify(function() { return !page.controlsVisible }, 3000)
        verify(!page.volumeOpen)
        verify(page.activeFocus)

        // A stall with the keyboard on the slider.
        mouseMove(page, page.width / 2 + 5, page.height / 2 - 120)
        verify(page.controlsVisible)
        named(page, "playerVolume").forceActiveFocus(Qt.TabFocusReason)
        tryVerify(function() { return findChild(page, "playerVolumeSlider") !== null }, 1000)
        keyClick(Qt.Key_Tab)
        verify(named(page, "playerVolumeSlider").activeFocus)
        playTo(page, 1)
        playTo(page, 1)
        playTo(page, 1)                              // two reads that stand still
        page.stallTimer.triggered()
        verify(page.stallShown)
        page.hideTimer.stop()
        page.hideTimer.triggered()
        playTo(page, 1.5)
        verify(!page.stallShown)
        verify(page.hideTimer.running)
        page.hideTimer.triggered()
        tryVerify(function() { return !page.controlsVisible }, 3000, "the controls hide with the keyboard on the slider")
        verify(!page.volumeOpen)
        verify(page.activeFocus)
    }

    // pp-2: whether the technical panel is crowded is worked out from where Skip and the card
    // stand at rest, so the volume panel's lift does not take them away.
    function test_skip_and_the_card_stay_beside_the_technical_panel_while_the_volume_panel_is_open() {
        var sizes = [[1280, 720], [1000, 720], [1440, 900]]
        for (var s = 0; s < sizes.length; ++s) {
            init()
            testWindow.width = sizes[s][0]
            testWindow.height = sizes[s][1]
            tryCompare(host, "width", sizes[s][0])
            tryCompare(host, "height", sizes[s][1])
            var what = sizes[s].join("x")
            var page = opened(episode({ segments: [{ id: "c1", segment_type: "credits", start_seconds: 22, end_seconds: 29 }] }))
            playing(page, 22.5)
            click(page, "playerInfo")
            verify(page.techOpen, what)
            verify(shown(page, "playerSkip"), what)
            verify(shown(page, "playerNextCard"), what)
            verify(!page.techCrowded, what)
            var techHeight = named(page, "playerTech").height
            var cancel = named(page, "playerNextCancel")
            cancel.forceActiveFocus(Qt.TabFocusReason)
            mouseMove(named(page, "playerVolume"), 18, 18)
            tryVerify(function() { return page.volumeOpen }, 1000, what)
            waitForRendering(page, 50)
            verify(shown(page, "playerSkip"), what + ": Skip stays")
            verify(shown(page, "playerNextCard"), what + ": the card stays")
            verify(!page.techCrowded, what)
            compare(named(page, "playerTech").height, techHeight, what + ": the panel keeps its room")
            var panel = box(named(page, "playerVolumePanel"))
            var skip = box(named(page, "playerSkip"))
            var card = box(named(page, "playerNextCard"))
            compare(skip.y + skip.h, panel.y - 12, what + ": still lifted above the volume panel")
            verify(card.y + card.h <= skip.y, what)
            verify(cancel.activeFocus, what + ": the keyboard stays on the card")
            mouseMove(page, page.width / 2, page.height / 2 - 120)
            tryVerify(function() { return !page.volumeOpen }, 2000, what)
            verify(shown(page, "playerNextCard"), what)
            verify(cancel.activeFocus, what)
            page.destroy()
            settle()
        }
    }

    // pp-4: Escape folds the failure's details when they are open, before it leaves full screen.
    function test_escape_folds_the_failures_details_before_it_leaves_full_screen() {
        var page = failedStart({ code: "transcode_capacity_exhausted",
                                 message: "This server cannot play this item with the requested settings." })
        click(page, "playerInfo")
        verify(page.failureDetailsOpen)
        verify(named(page, "playerInfo").Accessible.checked)
        page.forceActiveFocus()
        keyClick(Qt.Key_Escape)
        settle()
        verify(!page.failureDetailsOpen, "Escape folds them")
        verify(!named(page, "playerInfo").Accessible.checked)
        verify(!shown(page, "playerFailureRows"))

        // In full screen: first the details, then full screen.
        page.toggleFullScreen()
        tryVerify(function() { return page.fullScreen }, 3000)
        click(page, "playerFailureDetails")
        verify(page.failureDetailsOpen)
        var copy = named(page, "playerFailureCopy")
        copy.forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Escape)
        settle()
        verify(!page.failureDetailsOpen)
        verify(page.fullScreen, "full screen stays for now")
        verify(page.activeFocus, "the keyboard leaves the folded rows for the page")
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !page.fullScreen }, 3000, "the next Escape leaves full screen")
    }

    // nothing-lost-1 (the page's half): with no countdown the card's second button is "Hide". It
    // puts the card away for the rest of this playback, telling the logic nothing; the card shows
    // again at the end of the episode, from the kept copy, and for a new playback.
    function test_a_card_with_no_countdown_can_be_hidden_for_this_playback() {
        var page = opened(episode({ playback_preferences: { autoplay_enabled: false } }))
        playing(page, 22.5)
        verify(shown(page, "playerNextCard"))
        compare(named(page, "playerNextStatus").text, "Autoplay is off")
        verify(shown(page, "playerNextCancel"), "the second button is shown")
        compare(named(page, "playerNextCancel").text, "Hide")
        var before = apiClient.calls.length
        var events = playerController.events.length
        click(page, "playerNextCancel")
        verify(!shown(page, "playerNextCard"), "the card is put away")
        compare(apiClient.calls.length, before, "nothing is sent")
        compare(playerController.events.length, events, "the logic is told nothing")
        verify(playerController.upNextPromptVisible, "the logic still offers it")
        playTo(page, 24)
        playTo(page, 26)
        page.hideTimer.triggered()
        verify(!shown(page, "playerNextCard"), "away for the rest of this playback")
        page.surface.reachEnd()
        tick(page)
        compare(page.ended, "finished")
        verify(shown(page, "playerNextCard"), "shown again at the end, from the kept copy")
        compare(named(page, "playerNextTitle").text, "Rain Week")
        verify(!shown(page, "playerNextCancel"))
        click(page, "playerNextPlay")
        compare(page.busy, "next")
        apiClient.answerPlay(episode({ session_id: "s2", stream_url: "/stream/direct/f10?sid=s2&session=tok2",
                                       playback_state: { item_type: "episode", item_id: e5 },
                                       playback_preferences: { autoplay_enabled: false } }))
        settle()
        compare(playerController.sessionId, "s2")
        firstRead(page)
        playing(page, 22.5)
        verify(shown(page, "playerNextCard"), "a new playback shows it again")
        compare(named(page, "playerNextCancel").text, "Hide")
        page.destroy()
        settle()

        // While a countdown runs the button is "Cancel" and does what it did.
        init()
        page = opened(episode())
        playing(page, 22.5)
        compare(named(page, "playerNextCancel").text, "Cancel")
        click(page, "playerNextCancel")
        verify(!shown(page, "playerNextCard"))
        compare(apiClient.last("reportPlaybackProgress").args[4], "autoplay_cancelled")
    }

    // O1 (the page's half): while the film opens, Left, Right and the scrubber still go to the
    // core, which keeps the place; the bar shows it, and it is applied once the picture moves.
    function test_a_seek_while_the_film_opens_is_kept_shown_and_applied_once_the_picture_moves() {
        var page = opened(directFilm())
        compare(page.busy, "starting")
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Right)
        compare(page.core.wantedTarget, 20, "a step counts from the place wanted")
        compare(named(page, "playerBusyText").text, "Starting…")
        compare(named(page, "playerScrubber").target, 20)
        compare(clockText(page), "0:20 / 1:58:00", "the bar shows the place wanted")
        compare(page.surface.sets("time-pos"), [], "nothing is sent to the picture")
        compare(page.surface.refusedSets("time-pos"), [])
        compare(playerController.position, 0, "nor to the logic")
        playing(page, 0)
        compare(page.busy, "")
        compare(page.surface.lastSet("time-pos"), 20, "the seek is applied once the picture moves")
        compare(playerController.position, 20)
        compare(clockText(page), "0:20 / 1:58:00")
        playing(page, 20)
        compare(page.core.shownTarget, -1)
        page.destroy()
        settle()

        // On a stream the server restarts the place goes as the server's seek.
        init()
        page = opened(convertedFilm())
        keyClick(Qt.Key_Right)
        dragScrubber(page, 0.25, 0.5)
        var target = page.core.wantedTarget
        verify(Math.abs(target - 3540) < 10, "about half way: " + target)
        compare(page.busy, "starting")
        compare(named(page, "playerScrubber").target, target)
        compare(clockText(page), page.words.clockWords(target, 7080))
        compare(apiClient.sent("seekPlayback"), 0, "nothing is asked of the server")
        playing(page, 0)
        compare(page.busy, "seeking")
        compare(apiClient.last("seekPlayback").args, ["s1", target])
        compare(named(page, "playerBusyText").text, "Moving to " + page.words.clock(target) + "…")
    }

    // T2: while the page waits for a picture the surface is watched every 100 ms, so the disc
    // leaves soon after the picture moves; the logic is fed only by the 500 ms read.
    function test_the_disc_leaves_soon_after_the_picture_moves() {
        var page = opened(directFilm())
        compare(page.busy, "starting")
        page.core.watchMs = 100
        page.surface.play(0)
        wait(250)
        compare(named(page, "playerBusyText").text, "Starting…", "a time that does not move is not the picture")
        var t = 0
        var t0 = Date.now()
        while (page.busy !== "" && Date.now() - t0 < 2000) {
            wait(20)
            t += 0.02
            page.surface.play(t)
        }
        var took = Date.now() - t0
        compare(page.busy, "")
        verify(!shown(page, "playerBusy"))
        verify(took < 400, "the disc leaves soon after the picture moves: " + took + " ms")
        compare(playerController.position, 0, "a watch feeds nothing")
        tick(page)
        compare(playerController.position, page.surface.getProperty("time-pos"))
    }

    // mp-3: a start whose first read is already the end has its picture, the last one: the disc
    // goes and the next episode's countdown runs.
    function test_a_start_that_is_already_the_end_does_not_stay_starting() {
        var page = opened(episode({ logical_start_seconds: 25,
                                    segments: [{ id: "c1", segment_type: "credits", start_seconds: 22, end_seconds: 31.5 }],
                                    playback_preferences: { skip_credits_behavior: "auto" } }))
        compare(page.busy, "starting")
        page.surface.play(29.97)
        page.surface.reachEnd()
        tick(page)
        compare(page.busy, "")
        verify(!shown(page, "playerBusy"), "no \"Starting…\" over the last picture")
        compare(page.ended, "")
        verify(shown(page, "playerNextCard"))
        compare(named(page, "playerNextStatus").text, "Plays in 8 seconds")
        compare(named(page, "playerNextCancel").text, "Cancel")
        verify(page.core.countdownTimer.running, "the end is held for the countdown")
        verify(named(page, "playerPlayPause").Accessible.name !== "Busy", "Play and Pause are offered")
        verify(!page.core.limitTimer.running)
    }

    // mp-5: "Try again" at the limit goes on to the place wanted, once the new picture is there.
    function test_try_again_at_the_limit_goes_on_to_the_place_wanted() {
        var page = opened(convertedFilm())
        playing(page, 100)
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Right)
        compare(apiClient.sent("seekPlayback"), 1)
        compare(page.core.busyTarget, 120.5)
        page.core.limitTimer.triggered()             // the seek out never answers
        compare(page.ended, "noAnswer")
        compare(named(page, "playerStateTitle").text, "No answer came from the server.")
        click(page, "playerStateAgain")
        compare(apiClient.last("retryLastPlaybackFrom").args, [110.5], "asked for again from the clock")
        compare(page.busy, "again")
        compare(named(page, "playerBusyText").text, "Starting again…")
        compare(named(page, "playerScrubber").target, 120.5, "the bar keeps the place wanted")
        apiClient.answerPlay(convertedFilm({ session_id: "s2", logical_start_seconds: 110.5,
                                             stream_url: "/sessions/s2/master.m3u8?session=tok2" }))
        settle()
        compare(apiClient.sent("seekPlayback"), 1, "nothing before the new picture is there")
        firstRead(page)
        playing(page, 0)
        compare(page.busy, "seeking")
        compare(apiClient.last("seekPlayback").args, ["s2", 120.5], "then the place wanted")
        compare(named(page, "playerBusyText").text, "Moving to 2:00…")
    }
}
