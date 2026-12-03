import QtQuick
import QtQuick.Controls
import QtTest
import "support" as Support
import "../../src/qml/glasshouse/live" as Live

// The Live player of the Glasshouse look (glasshouse/live/LivePlayerPage.qml) in a StackView with
// stand-in pages under it, on the stand-in for livePlayerController (LivePlayerStandIn), the
// surface stand-in (MpvDouble, given through surfaceComponent) and the session manager's kept
// volume (PlaybackSession). With real clicks, drags and keys in a visible window. What matters:
//   - the page takes the eight names Live TV and a programme hand it, and nothing else;
//   - every view the store gives is drawn with its words and its buttons, and each button makes
//     the one call it stands for;
//   - Back ends the playback once and leaves; Escape closes what is open, else leaves full screen,
//     else does nothing, and never ends a playback; full screen is given back on every road out;
//   - one let-go of the rewind window's handle is one move;
//   - a heartbeat rebuilds no row of the open menu;
//   - "Open the programme" goes back to the programme's page under the player, or puts one in the
//     player's place; the add-on's page is pushed over the player and taken away when the
//     account is connected.
// Every timer of the page and of its store is held (an hour) and moved by hand.
TestCase {
    id: testCase
    name: "GlasshouseLivePlayer"
    when: windowShown

    // The context names the page and its store read, as the app gives them. The controller is
    // a fresh stand-in in every test.
    property var livePlayerController: null
    QtObject {
        id: apiClient
        property string homeRole: "owner"
        signal extensionAccountSetupCompleted(string extensionId, string instanceId, string setupId)
    }
    Support.PlaybackSession { id: sessionManager }
    // The film player's words, which the Live words hold for a track's name, read these two.
    QtObject {
        id: playerController
        property string sessionState: ""
        property string sessionError: ""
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

    // What the page reads of the frame through its stack: the pages by what they are.
    QtObject {
        id: standInFrame
        property var pageSources: ({ "addon": addonPageMaker })
        function pageSource(kind) { return pageSources[kind] }
    }

    Component { id: standInMaker; Support.LivePlayerStandIn {} }
    Component { id: mpvMaker; Support.MpvDouble {} }
    Component {
        id: stackMaker
        StackView {
            anchors.fill: parent
            property var frame: null
        }
    }
    // The player as Live TV or a programme pushes it; only the surface is the test's.
    Component { id: playerMaker; Live.LivePlayerPage { surfaceComponent: mpvMaker } }
    // The pages that lie under the player, and the add-on's page pushed over it.
    Component { id: listPageMaker; Item { objectName: "liveView" } }
    Component {
        id: programmePageMaker
        Item {
            objectName: "liveDetailsView"
            property var stackView: null
            property string providerId: ""
            property string itemKey: ""
            property var card: null
            property var addon: null
            property var listStore: null
            property var given: "not handed"
            property int readAgains: 0
            function readAgain() { readAgains += 1 }
        }
    }
    Component {
        id: addonPageMaker
        Item {
            objectName: "extensionControlView"
            property var stackView: null
            property string extensionId: ""
            property string instanceId: ""
        }
    }
    Component { id: spyMaker; SignalSpy {} }

    readonly property int hour: 3600000
    readonly property var addon: ({ providerId: "4f6c1d2a-9b7e-4c3d-8a1f-2e5b6c7d8e9f", name: "Local Channels",
                                    extensionId: "ext.local", instanceId: "", accountState: "needs_account" })
    readonly property var card: ({ key: "harbor-city", title: "Harbor City FC vs Northgate United", status: "live" })
    readonly property var neverWords: ["provider", "catalog", "egress", "session", "lease", "relay", "remux", "failover",
                                       "manifest", "upstream", "endpoint", "token", "payload", "capability", "grant",
                                       "revision"]

    property var sb: null
    property var stack: null
    property int hideMsAsMade: 0

    function init() {
        apiClient.homeRole = "owner"
        sessionManager.playbackVolume = 100
        sessionManager.playbackMuted = false
        sb = createTemporaryObject(standInMaker, testCase)
        testCase.livePlayerController = sb
        stack = null
        testWindow.requestActivate()                     // key presses go to the window that is active
        tryCompare(testWindow, "active", true)
    }
    function cleanup() {
        settle()
        if (testWindow.visibility === Window.FullScreen) {
            testWindow.visibility = Window.Windowed
            tryVerify(function() { return testWindow.visibility !== Window.FullScreen })
        }
        testWindow.width = 1440
        testWindow.height = 900
    }
    // Lets the turns pass in which the page acts (Qt.callLater).
    function settle() {
        wait(0)
        wait(0)
        wait(0)
    }
    function hold(page) {
        hideMsAsMade = page.hideMs
        page.hideMs = hour
        page.copiedMs = hour
        page.clickMs = hour
        page.fadeMs = 0
        page.store.sampleMs = hour
        page.store.stallMs = hour
        page.store.quietMs = hour
        page.store.accountRetryMs = hour
        page.store.targetMs = hour
    }
    function handOver(extra) {
        return Object.assign({ stackView: stack, providerId: addon.providerId, itemKey: "item-key-000000000001",
                               streamOptionKey: "option-key-0000000001", title: "Harbor City FC vs Northgate United",
                               listedEnd: null, provider: addon, programme: card }, extra || {})
    }
    // A stack with a page under the player ("list" or "programme"), and the player pushed on it
    // with the eight names.
    function openPlayer(opts) {
        var o = opts || {}
        // One player at a time, as in the app: the one before goes (and ends its playback).
        if (stack !== null) {
            stack.destroy()
            settle()
        }
        stack = createTemporaryObject(stackMaker, host, { frame: standInFrame })
        verify(stack !== null)
        if (o.under === "programme") {
            stack.push(programmePageMaker, { stackView: stack, providerId: addon.providerId,
                                             itemKey: "an-older-seal-of-the-same-programme" }, StackView.Immediate)
        } else {
            stack.push(listPageMaker, {}, StackView.Immediate)
        }
        stack.push(playerMaker, handOver(o.props), StackView.Immediate)
        var page = stack.currentItem
        compare(page.objectName, "livePlayerView")
        hold(page)
        settle()
        mouseMove(page, page.width / 2, page.height / 2 - 120)   // the pointer on the picture, away from the controls
        waitForRendering(page, 200)
        return page
    }
    // The create answered, the file loaded and the first picture seen.
    function play(page, opts) {
        verify(sb.answerCreate(opts || {}))
        verify(sb.fileLoaded())
        var mpv = page.surface
        mpv.set("vo-configured", true)
        mpv.play(1)
        page.store.sample()
        compare(page.store.view, "watching")
        settle()
    }
    // A stream with a rewind window of five minutes, 42 s behind the live edge.
    function playBehind(page) {
        play(page, { seekable: true, windowSeconds: 300 })
        page.surface.play(100)
        page.surface.set("demuxer-cache-time", 142)
        page.store.sample()
        compare(page.store.behind, 42)
        settle()
    }
    function tracks(subtitleChosen) {
        return [{ id: 1, type: "video", selected: true },
                { id: 1, type: "audio", lang: "en", title: "", selected: true },
                { id: 2, type: "audio", lang: "fr", title: "", selected: false },
                { id: 3, type: "sub", lang: "en", title: "", selected: subtitleChosen === true }]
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
        for (var at = item; at !== null && at !== within.parent; at = at.parent) {
            if (!at.visible || at.opacity === 0) return false
        }
        return true
    }
    function click(page, name) {
        var item = named(page, name)
        verify(shown(page, name), name + " is on screen")
        waitForRendering(page, 50)
        mouseClick(item)
        settle()
    }
    function key(k, modifiers) {
        keyClick(k, modifiers === undefined ? Qt.NoModifier : modifiers)
        settle()
    }
    // Every shown word inside `item`, in order: the text of each shown Text, less the grey codes
    // of "Technical details".
    function wordsIn(item, out) {
        out = out || []
        if (!item || !item.visible || item.opacity === 0) return out
        if (typeof item.text === "string" && typeof item.lineCount === "number" && item.text !== ""
                && item.objectName !== "techCode") {
            out.push(item.text)
        }
        var kids = item.children || []
        for (var i = 0; i < kids.length; ++i) wordsIn(kids[i], out)
        return out
    }
    function has(list, words) { return list.indexOf(words) >= 0 }
    function routeExits() { return sb.callsOf("routeExited").length }
    function stops() { return sb.callsOf("stop").length }
    function starts() { return sb.callsOf("start").length }
    function seeks(mpv) {
        return mpv.commands("seek")
    }
    function pasted() {
        pasteBox.text = ""
        pasteBox.paste()
        return pasteBox.text
    }
    function spyOn(target, signalName) {
        return createTemporaryObject(spyMaker, testCase, { target: target, signalName: signalName })
    }
    // The panel's shown buttons' words, in order.
    function panelButtons(page) {
        var ids = ["livePlayerRetry", "livePlayerReloadEvent", "livePlayerAccount", "livePlayerPanelBack"]
        var out = []
        for (var i = 0; i < ids.length; ++i) {
            if (shown(page, ids[i])) out.push(named(page, ids[i]).text)
        }
        return out
    }
    function openMenu(page) {
        click(page, "liveTracksButton")
        verify(page.menuOpen)
        verify(shown(page, "liveTrackMenu"))
        waitForRendering(page, 50)
        return named(page, "liveTrackMenu")
    }

    // =====================================================================================
    // What Live TV and a programme hand the player.
    // =====================================================================================

    function test_the_push_from_live_tv_and_a_programme_takes_the_eight_names() {
        // A listed end still to come: a playback begun after it would be a replay, given no end.
        var end = Math.ceil((Date.now() + 2 * 3600 * 1000) / 60000) * 60000
        var page = openPlayer({ props: { listedEnd: end } })
        compare(page.objectName, "livePlayerView")
        verify(page.stackView === stack)
        compare(page.providerId, addon.providerId)
        compare(page.itemKey, "item-key-000000000001")
        compare(page.streamOptionKey, "option-key-0000000001")
        compare(page.title, "Harbor City FC vs Northgate United")
        compare(page.listedEnd, end)
        compare(page.provider.name, "Local Channels")
        compare(page.programme.key, "harbor-city")
        // Started once, with the listed end plus three hours.
        compare(starts(), 1)
        var args = sb.callsOf("start")[0].args
        compare(args.slice(0, 4), [addon.providerId, "item-key-000000000001", "option-key-0000000001",
                                   "Harbor City FC vs Northgate United"])
        compare(args[4], new Date(end + 3 * 3600 * 1000).toISOString())
        compare(sb.state, "creating_session")
        compare(page.store.view, "starting")
        // The top: the title and the listed end, no info button of its own.
        compare(named(page, "playerTitle").text, "Harbor City FC vs Northgate United")
        compare(named(page, "playerLine").text, page.liveText.cardTime("live", -1, end, page.store.now))
        verify(!shown(page, "playerInfo"))
        // A programme with no end and no title.
        var bare = openPlayer({ props: { listedEnd: null, title: "" } })
        compare(sb.callsOf("start")[1].args[4], null)
        compare(named(bare, "playerTitle").text, "Untitled")
        verify(!shown(bare, "playerLine"))
    }

    // =====================================================================================
    // The bar.
    // =====================================================================================

    function test_one_row_bar_as_drawn() {
        var page = openPlayer()
        play(page)
        var bar = named(page, "livePlayerControls")
        verify(shown(page, "livePlayerControls"))
        compare(bar.height, 56)
        compare(bar.width, 1120)
        compare(bar.mapToItem(page, 0, 0).x, 160)
        compare(bar.mapToItem(page, 0, 0).y, page.height - 24 - 56)
        verify(shown(page, "liveWord"))
        compare(wordsIn(named(page, "liveWord")), ["Live"])
        compare(named(page, "liveWord").Accessible.name, "Live")
        verify(!shown(page, "liveBehindWords"))
        verify(!shown(page, "liveGoLiveButton"))
        verify(!shown(page, "livePauseButton"), "no Pause where the stream cannot pause")
        verify(!shown(page, "liveWindowSlider"), "no scrubber without a rewind window")
        verify(shown(page, "liveVolume"))
        verify(shown(page, "liveTracksButton"), "two pictures are a choice")
        compare(named(page, "liveTracksButton").Accessible.name, "Audio, subtitles and picture")
        verify(shown(page, "liveInfoButton"))
        compare(named(page, "liveInfoButton").Accessible.name, "Technical details")
        verify(shown(page, "liveFullscreenButton"))
        compare(named(page, "liveFullscreenButton").Accessible.name, "Full screen")
        // Left to right: volume, the menu, the details, full screen (laid out at the next frame).
        waitForRendering(page, 200)
        var order = ["liveVolume", "liveTracksButton", "liveInfoButton", "liveFullscreenButton"].map(function(name) {
            return named(page, name).mapToItem(bar, 0, 0).x
        })
        for (var i = 1; i < order.length; ++i) verify(order[i] > order[i - 1], JSON.stringify(order))
        // One picture and no tracks: no choice, no menu button.
        var single = openPlayer()
        play(single, { pictures: [{ label: "Main feed", quality: "1080p" }] })
        verify(!shown(single, "liveTracksButton"))
    }

    // A programme listed as ended plays as a replay: the bar reads "Replay", with no dot, and says
    // so to a screen reader. One on now whose listed end has passed still reads "Live".
    function test_a_replay_reads_replay_without_the_dot() {
        var at = Date.now()
        var ended = Object.assign({}, card, { status: "ended" })
        var page = openPlayer({ props: { programme: ended, listedEnd: at - 3600 * 1000 } })
        play(page)
        verify(shown(page, "liveWord"))
        compare(wordsIn(named(page, "liveWord")), ["Replay"])
        compare(named(page, "liveWord").Accessible.name, "Replay")
        named(page, "liveWordDot")
        verify(!shown(page, "liveWordDot"), "no dot for a replay")

        var overrun = openPlayer({ props: { listedEnd: at - 10 * 60000 } })
        play(overrun)
        compare(overrun.store.replay, true)
        compare(wordsIn(named(overrun, "liveWord")), ["Live"])
        compare(named(overrun, "liveWord").Accessible.name, "Live")
        verify(shown(overrun, "liveWordDot"))

        var none = openPlayer({ props: { programme: null } })
        play(none)
        compare(wordsIn(named(none, "liveWord")), ["Live"])
        verify(shown(none, "liveWordDot"))
    }

    function test_rewind_bar_as_drawn() {
        var page = openPlayer()
        playBehind(page)
        var bar = named(page, "livePlayerControls")
        compare(bar.height, 100)
        compare(bar.mapToItem(page, 0, 0).y, page.height - 24 - 100)
        verify(shown(page, "liveWindowSlider"))
        var slider = named(page, "liveWindowSlider")
        compare(slider.Accessible.name, "Rewind")
        compare(slider.Accessible.description, "42 s behind")
        verify(shown(page, "livePauseButton"))
        compare(named(page, "livePauseButton").Accessible.name, "Pause")
        verify(!shown(page, "liveWord"))
        compare(named(page, "liveBehindWords").text, "42 s behind")
        compare(named(page, "liveGoLiveButton").text, "Back to live")
        // Pause and Back to live each make their one call.
        var mpv = page.surface
        click(page, "livePauseButton")
        compare(mpv.lastSet("pause"), true)
        click(page, "liveGoLiveButton")
        compare(mpv.commands("seek"), [["seek", 100, "absolute-percent", "exact"]])
        compare(mpv.lastSet("pause"), false)
        // At the live edge again: "Live" with its dot.
        mpv.set("demuxer-cache-time", 101)
        page.store.sample()
        settle()
        verify(shown(page, "liveWord"))
        verify(!shown(page, "liveGoLiveButton"))
    }

    function test_a_drag_sends_one_move() {
        var page = openPlayer()
        playBehind(page)
        var mpv = page.surface
        var slider = named(page, "liveWindowSlider")
        waitForRendering(page, 50)
        mouseMove(slider, slider.width * 0.9, 16)
        mousePress(slider, slider.width * 0.9, 16)
        for (var step = 1; step <= 8; ++step) {
            mouseMove(slider, slider.width * (0.9 - step * 0.05), 16)
        }
        compare(seeks(mpv).length, 0, "nothing moves while the handle is held")
        var x = slider.width * 0.5
        mouseRelease(slider, x, 16)
        settle()
        var moves = seeks(mpv)
        compare(moves.length, 1, "one move for one let-go")
        var seconds = Math.max(0, Math.min(1, x / slider.width)) * 300
        compare(moves[0][0], "seek")
        fuzzyCompare(moves[0][1], 42 - (300 - seconds), 0.001)
        compare(moves[0].slice(2), ["relative", "exact"])
        // The handle stays where it was let go until a sample agrees.
        fuzzyCompare(page.store.scrubTarget, seconds, 0.001)
        // Right on the scrubber: one move of ten seconds.
        slider.forceActiveFocus()
        key(Qt.Key_Right)
        compare(seeks(mpv).length, 2)
    }

    // =====================================================================================
    // Leaving, Escape and full screen.
    // =====================================================================================

    function test_escape_never_ends_a_playback() {
        var page = openPlayer()
        play(page, { pictures: [{ label: "Main feed", quality: "1080p" }, { label: "Backup feed", quality: "720p" }] })
        // Nothing open: Escape does nothing.
        key(Qt.Key_Escape)
        compare(routeExits(), 0)
        compare(stops(), 0)
        compare(stack.currentItem, page)
        // Full screen, then the menu over it: Escape closes the menu alone.
        key(Qt.Key_F)
        tryCompare(testWindow, "visibility", Window.FullScreen)
        openMenu(page)
        key(Qt.Key_Escape)
        verify(!page.menuOpen, "the menu closes first")
        compare(testWindow.visibility, Window.FullScreen)
        // Then "Technical details": Escape closes it.
        click(page, "liveInfoButton")
        verify(page.techOpen)
        key(Qt.Key_Escape)
        verify(!page.techOpen)
        compare(testWindow.visibility, Window.FullScreen)
        // Then full screen is left.
        key(Qt.Key_Escape)
        tryVerify(function() { return testWindow.visibility !== Window.FullScreen })
        // Then nothing at all.
        key(Qt.Key_Escape)
        key(Qt.Key_Escape)
        compare(routeExits(), 0, "Escape never ends a playback")
        compare(stops(), 0)
        compare(stack.currentItem, page)
        compare(page.store.view, "watching")
        // On a failure: Escape folds the panel's open details, and then does nothing.
        verify(sb.failHeartbeat("LIVE_PROVIDER_UNAVAILABLE", "The add-on is down.", true))
        settle()
        compare(page.store.view, "failed")
        click(page, "livePlayerPanelDetails")
        verify(shown(page, "livePlayerPanelRows"))
        key(Qt.Key_Escape)
        verify(!shown(page, "livePlayerPanelRows"), "the details fold")
        key(Qt.Key_Escape)
        compare(routeExits(), 0)
        compare(stops(), 0)
        compare(stack.currentItem, page)
    }

    function test_back_ends_it_once_and_pops() {
        var page = openPlayer()
        play(page)
        compare(stack.depth, 2)
        click(page, "playerBack")
        tryCompare(stack, "depth", 1)
        compare(stack.currentItem.objectName, "liveView")
        tryVerify(function() { return stack.busy === false })
        settle()
        compare(routeExits(), 1, "the playback is ended once, though the page goes too")
        compare(stops(), 0, "never with stop")
        // A panel's Back does the same.
        var failed = openPlayer()
        verify(sb.failCreate("LIVE_PROVIDER_UNAVAILABLE", "The add-on is down.", true))
        settle()
        var before = routeExits()
        click(failed, "livePlayerPanelBack")
        tryCompare(stack, "depth", 1)
        tryVerify(function() { return stack.busy === false })
        settle()
        compare(routeExits(), before + 1)
        compare(stops(), 0)
    }

    // While the page pops after a panel's Back, nothing on it changes: the panel's view stays,
    // the bar does not come back and the dim does not move.
    function test_nothing_changes_while_the_page_pops() {
        var page = openPlayer()
        verify(sb.failCreate("LIVE_PROVIDER_UNAVAILABLE", "The add-on is down.", true))
        settle()
        compare(page.view, "failed")
        verify(page.bar === null)
        var dim = named(page, "liveDim")
        compare(dim.opacity, 0.78)
        waitForRendering(page, 50)
        mouseClick(named(page, "livePlayerPanelBack"))
        compare(routeExits(), 1)
        compare(sb.state, "idle")
        compare(page.view, "failed")
        verify(!page.barWanted, "the bar does not come back")
        verify(page.bar === null)
        compare(dim.opacity, 0.78, "the dim does not move")
        verify(!page.discShown)
        verify(page.panelShown, "the panel goes with the page")
        // A second press of the panel on its way out does nothing more.
        page.panelPressed("openProgramme")
        page.panelPressed("back")
        compare(routeExits(), 1)
        tryCompare(stack, "depth", 1)
        tryVerify(function() { return stack.busy === false })
        compare(stack.currentItem.objectName, "liveView")
    }

    function test_full_screen_given_back_on_back_and_when_the_frame_closes_the_page() {
        var page = openPlayer()
        play(page)
        click(page, "liveFullscreenButton")
        tryCompare(testWindow, "visibility", Window.FullScreen)
        compare(named(page, "liveFullscreenButton").Accessible.name, "Leave full screen")
        click(page, "playerBack")
        tryVerify(function() { return testWindow.visibility !== Window.FullScreen }, 5000, "given back on Back")
        tryCompare(stack, "depth", 1)
        // The frame closes the player at once when it goes to another place: the page is destroyed.
        var again = openPlayer()
        play(again)
        key(Qt.Key_F)
        tryCompare(testWindow, "visibility", Window.FullScreen)
        var before = routeExits()
        stack.pop(stack.get(0, StackView.DontLoad), StackView.Immediate)
        settle()
        tryVerify(function() { return testWindow.visibility !== Window.FullScreen }, 5000, "given back when destroyed")
        compare(routeExits(), before + 1, "and the playback ended once")
        compare(stops(), 0)
    }

    function test_page_takes_the_keyboard() {
        var page = openPlayer()
        play(page)
        tryVerify(function() { return page.activeFocus }, 2000, "the page has the keyboard when it opens")
        key(Qt.Key_M)
        compare(sessionManager.playbackMuted, true, "keys reach it")
        // Another page over it, then back: the keyboard comes back to the player.
        stack.push(addonPageMaker, { stackView: stack, extensionId: "ext.other" }, StackView.Immediate)
        settle()
        stack.currentItem.forceActiveFocus()
        verify(!page.activeFocus)
        stack.pop(StackView.Immediate)
        settle()
        tryVerify(function() { return page.activeFocus }, 2000, "and when it is on top again")
        key(Qt.Key_M)
        compare(sessionManager.playbackMuted, false)
        // A failure's panel takes the keyboard on its first button; when "Try again" takes the
        // panel away, the keyboard comes back to the page and keys reach it again.
        verify(sb.failHeartbeat("LIVE_PROVIDER_UNAVAILABLE", "The add-on is down.", true))
        settle()
        tryVerify(function() { return named(page, "livePlayerRetry").activeFocus }, 2000, "the panel's first button")
        key(Qt.Key_Return)
        compare(page.store.view, "starting")
        tryVerify(function() { return page.activeFocus }, 2000, "back to the page")
        key(Qt.Key_M)
        compare(sessionManager.playbackMuted, true)
    }

    function test_keys() {
        var page = openPlayer()
        play(page)
        var mpv = page.surface
        // Space and Left or Right do nothing where the stream cannot pause or rewind.
        key(Qt.Key_Space)
        compare(mpv.sets("pause"), [])
        key(Qt.Key_Left)
        key(Qt.Key_Right)
        compare(seeks(mpv), [])
        // Up and Down move the kept volume by five; M mutes; F is full screen.
        key(Qt.Key_Down)
        compare(sessionManager.playbackVolume, 95)
        compare(mpv.lastSet("volume"), 95)
        key(Qt.Key_Up)
        compare(sessionManager.playbackVolume, 100)
        key(Qt.Key_M)
        compare(sessionManager.playbackMuted, true)
        compare(mpv.lastSet("mute"), true)
        key(Qt.Key_Down)
        compare(sessionManager.playbackMuted, false, "moving the volume unmutes")
        key(Qt.Key_F)
        tryCompare(testWindow, "visibility", Window.FullScreen)
        key(Qt.Key_F)
        tryVerify(function() { return testWindow.visibility !== Window.FullScreen })
        // With Ctrl, Cmd or Alt held, nothing.
        key(Qt.Key_M, Qt.ControlModifier)
        compare(sessionManager.playbackMuted, false)
        // Where the stream can be paused and rewound: Space pauses, Left and Right move ten seconds.
        var rewind = openPlayer()
        playBehind(rewind)
        var mpv2 = rewind.surface
        tryVerify(function() { return rewind.activeFocus })
        key(Qt.Key_Space)
        compare(mpv2.lastSet("pause"), true)
        key(Qt.Key_Left)
        compare(seeks(mpv2).length, 1)
        compare(seeks(mpv2)[0], ["seek", -10, "relative", "exact"])
        // mpv follows: ten seconds further behind.
        mpv2.set("demuxer-cache-time", 152)
        rewind.store.sample()
        key(Qt.Key_Right)
        compare(seeks(mpv2).length, 2)
        compare(seeks(mpv2)[1], ["seek", 10, "relative", "exact"])
        // In a panel view only Escape and the panel's own buttons act.
        verify(sb.failHeartbeat("LIVE_PROVIDER_UNAVAILABLE", "The add-on is down.", true))
        settle()
        var volume = sessionManager.playbackVolume
        key(Qt.Key_Down)
        compare(sessionManager.playbackVolume, volume)
    }

    // =====================================================================================
    // The controls hide and wake.
    // =====================================================================================

    function test_controls_hide_after_2400_and_wake() {
        var page = openPlayer()
        compare(hideMsAsMade, 2400)
        play(page)
        verify(page.controlsVisible)
        page.hideTimer.triggered()
        settle()
        verify(!page.controlsVisible, "the controls hide")
        verify(!shown(page, "livePlayerControls"))
        compare(named(page, "livePointer").cursorShape, Qt.BlankCursor, "and the pointer with them")
        mouseMove(page, page.width / 2 + 10, page.height / 2 - 100)
        settle()
        verify(page.controlsVisible, "a move wakes them")
        compare(named(page, "livePointer").cursorShape, Qt.ArrowCursor)
        page.hideTimer.triggered()
        settle()
        verify(!page.controlsVisible)
        key(Qt.Key_Shift)
        verify(page.controlsVisible, "a key wakes them")
        // Held while the menu is open.
        openMenu(page)
        page.hideTimer.triggered()
        settle()
        verify(page.controlsVisible, "held while the menu is open")
        key(Qt.Key_Escape)
        page.hideTimer.triggered()
        settle()
        verify(!page.controlsVisible)
        // Held while paused.
        var rewind = openPlayer()
        playBehind(rewind)
        rewind.surface.set("pause", true)
        rewind.store.sample()
        compare(sb.state, "paused")
        rewind.hideTimer.triggered()
        settle()
        verify(rewind.controlsVisible, "held while paused")
        // Held in a panel view.
        verify(sb.failHeartbeat("LIVE_PROVIDER_UNAVAILABLE", "The add-on is down.", true))
        settle()
        rewind.hideTimer.triggered()
        settle()
        verify(rewind.controlsVisible, "held while a panel shows")
        verify(shown(rewind, "playerBack"), "Back stays")
    }

    // =====================================================================================
    // "Audio, subtitles and picture" and "Technical details".
    // =====================================================================================

    function test_open_menu_keeps_its_rows_through_a_heartbeat() {
        var page = openPlayer()
        play(page)
        page.surface.set("track-list", tracks(false))
        page.store.sample()
        var menu = openMenu(page)
        compare(named(menu, "livePictureHeading").visible, true)
        var rows = ["liveAudioRow0", "liveAudioRow1", "liveSubtitleRow0", "liveSubtitleRow1", "livePictureRow0",
                    "livePictureRow1"].map(function(name) { return named(menu, name) })
        var made = menu.rowsMade
        compare(menu.rowsGone, 0)
        verify(made >= 6)
        var spies = []
        var models = [page.store.audioRows, page.store.subtitleRows, page.store.pictureRows]
        for (var m = 0; m < models.length; ++m) {
            spies.push(spyOn(models[m], "modelReset"), spyOn(models[m], "rowsInserted"), spyOn(models[m], "rowsRemoved"),
                       spyOn(models[m], "dataChanged"))
        }
        var keysBefore = String(sb.selectedSourceKey)
        verify(sb.heartbeatAnswer({}))
        verify(String(sb.selectedSourceKey) !== keysBefore, "the heartbeat sealed new keys")
        for (var i = 0; i < 10; ++i) page.store.sample()
        settle()
        verify(page.menuOpen, "the menu stays open")
        compare(menu.rowsGone, 0, "no row was destroyed")
        compare(menu.rowsMade, made, "and none made again")
        for (var s = 0; s < spies.length; ++s) compare(spies[s].count, 0)
        var after = ["liveAudioRow0", "liveAudioRow1", "liveSubtitleRow0", "liveSubtitleRow1", "livePictureRow0",
                     "livePictureRow1"].map(function(name) { return named(menu, name) })
        for (var r = 0; r < rows.length; ++r) verify(after[r] === rows[r], "the same row " + r)
        verify(named(menu, "livePictureRow0").Accessible.checked, "the mark stays")
        verify(!named(menu, "livePictureRow1").Accessible.checked)
    }

    // A reload of the stream (every reconnect makes one) reads the tracks anew: mpv holds none while
    // it opens the file, then the same ones again. The audio and subtitle rows are kept by their
    // place: a row stays while its place still holds a track, and only its words and tick follow.
    function test_open_menu_keeps_its_track_rows_through_a_reload() {
        var page = openPlayer()
        play(page)
        page.surface.set("track-list", tracks(true))
        page.store.sample()
        var menu = openMenu(page)
        var names = ["liveAudioRow0", "liveAudioRow1", "liveSubtitleRow0", "liveSubtitleRow1"]
        var rows = names.map(function(name) { return named(menu, name) })
        var made = menu.rowsMade
        compare(menu.rowsGone, 0)
        var frenchWords = rows[1].Accessible.name
        // The stream breaks and is loaded again; the first try reads as watching, so the menu stays.
        verify(sb.breakDown())
        verify(sb.reconnectFires())
        compare(sb.state, "loading")
        page.store.sample()                    // mpv is opening the file again: no track yet
        settle()
        verify(page.menuOpen, "the menu stays open")
        verify(sb.fileLoaded())
        page.surface.play(1)
        page.surface.set("track-list", tracks(true))
        page.store.sample()
        settle()
        function same(why, more) {
            compare(menu.rowsGone, 0, why + ": no row was destroyed")
            compare(menu.rowsMade, made + (more || 0), why + ": and none made again")
            var after = names.map(function(name) { return named(menu, name) })
            for (var r = 0; r < rows.length; ++r) verify(after[r] === rows[r], why + ": the same row " + names[r])
        }
        same("the same tracks")
        compare(rows[1].Accessible.name, frenchWords)
        verify(rows[3].Accessible.checked, "the tick stays")
        // The same number of tracks, the second audio with another title and every id new: the
        // rows stay, their words and ticks follow, and a choice sends the track in that place now.
        page.surface.set("track-list", [{ id: 1, type: "video", selected: true },
                                         { id: 4, type: "audio", lang: "en", title: "", selected: false },
                                         { id: 5, type: "audio", lang: "fr", title: "Commentary", selected: true },
                                         { id: 6, type: "sub", lang: "en", title: "", selected: false }])
        page.store.sample()
        settle()
        same("another title")
        verify(rows[1].Accessible.name !== frenchWords, "the words followed")
        verify(rows[1].Accessible.name.indexOf("Commentary") >= 0, rows[1].Accessible.name)
        verify(rows[1].Accessible.checked && !rows[0].Accessible.checked, "the tick followed")
        verify(rows[2].Accessible.checked && !rows[3].Accessible.checked, "Off is ticked again")
        mouseClick(rows[1])
        settle()
        compare(page.surface.lastSet("aid"), "5")
        mouseClick(rows[3])
        settle()
        compare(page.surface.lastSet("sid"), "6")
        mouseClick(rows[2])
        settle()
        compare(page.surface.lastSet("sid"), "no")
        // A track more makes one row, and nothing else.
        page.surface.set("track-list", [{ id: 1, type: "video", selected: true },
                                         { id: 4, type: "audio", lang: "en", title: "", selected: false },
                                         { id: 5, type: "audio", lang: "fr", title: "Commentary", selected: true },
                                         { id: 7, type: "audio", lang: "de", title: "", selected: false },
                                         { id: 6, type: "sub", lang: "en", title: "", selected: false }])
        page.store.sample()
        settle()
        same("a track more", 1)
    }

    function test_menu_shows_what_plays() {
        var page = openPlayer()
        play(page)
        page.surface.set("track-list", tracks(false))
        page.store.sample()
        var menu = openMenu(page)
        compare(menu.Accessible.name, "Audio, subtitles and picture")
        compare(wordsIn(named(menu, "liveAudioHeading")), ["Audio"])
        compare(wordsIn(named(menu, "liveSubtitleHeading")), ["Subtitles"])
        compare(wordsIn(named(menu, "livePictureHeading")), ["Picture"])
        compare(named(menu, "liveAudioRow0").Accessible.name, "English")
        compare(named(menu, "liveAudioRow1").Accessible.name, "French")
        compare(named(menu, "liveSubtitleRow0").Accessible.name, "Off")
        compare(named(menu, "livePictureRow0").Accessible.name, "Main feed · 1080p")
        compare(named(menu, "livePictureRow1").Accessible.name, "Backup feed · 720p")
        verify(findChild(menu, "liveAudioRow2") === null, "no Automatic row")
        verify(named(menu, "liveAudioRow0").Accessible.checked)
        verify(named(menu, "liveSubtitleRow0").Accessible.checked, "Off is ticked with no subtitle")
        verify(!named(menu, "liveSubtitleRow1").Accessible.checked)
        verify(named(menu, "livePictureRow0").Accessible.checked)
        // The keyboard: it opens on the chosen row of the last list, Left goes to the list before,
        // landing on its chosen row, and Return chooses.
        compare(menu.markedList, "picture")
        compare(menu.markedRow, 0)
        key(Qt.Key_Down)
        compare(menu.markedRow, 1)
        key(Qt.Key_Left)
        compare(menu.markedList, "subtitle")
        compare(menu.markedRow, 0)
        key(Qt.Key_Left)
        compare(menu.markedList, "audio")
        compare(menu.markedRow, 0)
        key(Qt.Key_Down)
        key(Qt.Key_Return)
        compare(page.surface.lastSet("aid"), "2")
        verify(page.menuOpen)
        // A press on a row chooses it and the menu stays open; the tick follows mpv.
        mouseClick(named(menu, "liveSubtitleRow1"))
        settle()
        verify(page.menuOpen)
        compare(page.surface.lastSet("sid"), "3")
        compare(sb.callsOf("selectTrack").pop().args, ["subtitle", "3"])
        page.surface.set("track-list", tracks(true))
        page.store.sample()
        settle()
        verify(named(menu, "liveSubtitleRow1").Accessible.checked)
        verify(!named(menu, "liveSubtitleRow0").Accessible.checked)
        // A press outside closes it.
        mouseClick(page, 100, page.height / 2)
        settle()
        verify(!page.menuOpen)
    }

    function test_a_refused_change_of_picture_says_so_in_the_menu() {
        var page = openPlayer()
        play(page)
        var menu = openMenu(page)
        verify(!shown(menu, "livePictureNote"))
        mouseClick(named(menu, "livePictureRow1"))
        settle()
        compare(sb.callsOf("switchSource").length, 1)
        compare(page.store.view, "changingPicture")
        verify(page.menuOpen, "the menu stays open through the person's own change")
        verify(sb.failRecovery("LIVE_SOURCE_UNAVAILABLE", "No.", false))
        settle()
        compare(sb.state, "refreshing")
        verify(page.menuOpen)
        verify(sb.answerCreate({}))
        verify(sb.fileLoaded())
        page.store.sample()
        settle()
        verify(page.menuOpen)
        verify(shown(menu, "livePictureNote"))
        compare(named(menu, "livePictureNote").text, "Couldn't change the picture.")
        verify(named(menu, "livePictureRow0").Accessible.checked, "the old picture stays ticked")
        key(Qt.Key_Escape)
        verify(!page.menuOpen)
        compare(page.store.pictureNote, "", "the note goes when the menu closes")
    }

    function test_technical_details_open_from_the_bar_and_copy() {
        var page = openPlayer()
        play(page)
        click(page, "liveInfoButton")
        verify(page.techOpen)
        verify(shown(page, "liveTech"))
        var words = wordsIn(named(page, "liveTech"))
        verify(has(words, "Technical details"))
        verify(has(words, "Main feed, 1080p"))
        verify(has(words, "How it reaches you"))
        verify(has(words, "Through the server"))
        verify(has(words, "Not through the VPN"))
        verify(has(words, "Playback number"))
        // The menu and the details take turns; a press outside the open menu only closes it.
        openMenu(page)
        verify(!page.techOpen)
        click(page, "liveInfoButton")
        verify(!page.menuOpen)
        verify(!page.techOpen)
        click(page, "liveInfoButton")
        verify(page.techOpen)
        click(page, "playerTechCopy")
        compare(pasted(), page.store.technicalText())
        compare(named(page, "playerTechCopy").text, "Copied")
        page.copiedTimer.triggered()
        compare(named(page, "playerTechCopy").text, "Copy")
        click(page, "playerTechClose")
        verify(!page.techOpen)
    }

    function test_failure_closes_menu_and_panel_and_unfolds_details() {
        var page = openPlayer()
        play(page)
        click(page, "liveInfoButton")
        verify(page.techOpen)
        verify(sb.failHeartbeat("LIVE_PROVIDER_UNAVAILABLE", "The add-on is down.", true))
        settle()
        compare(page.store.view, "failed")
        verify(!page.techOpen, "the panel at the right closes")
        verify(shown(page, "livePlayerPanelRows"), "the failure's own details open in its place")
        var words = wordsIn(named(page, "livePlayerPanelRows"))
        verify(has(words, "What happened"))
        verify(has(words, "The server's words"))
        verify(has(words, "Main feed, 1080p"), "the picture is kept after the failure")
        verify(has(words, "How it reached you"))
        click(page, "livePlayerPanelCopy")
        compare(pasted(), page.store.technicalText())
        compare(named(page, "livePlayerPanelCopy").text, "Copied")
        // With the menu open instead: it closes, and the details stay folded.
        var again = openPlayer()
        play(again)
        openMenu(again)
        verify(sb.failHeartbeat("LIVE_PROVIDER_UNAVAILABLE", "The add-on is down.", true))
        settle()
        verify(!again.menuOpen)
        verify(shown(again, "livePlayerPanelDetails"))
        compare(named(again, "livePlayerPanelDetails").Accessible.description, "Folded")
        verify(!shown(again, "livePlayerPanelRows"))
    }

    // A short reconnect is a stall: the menu stays open, the bar stays, no card. One that lasts
    // 2 s shows the card, and the menu closes then.
    function test_a_short_reconnect_keeps_the_menu_open() {
        var page = openPlayer()
        play(page)
        openMenu(page)
        verify(sb.breakDown())
        settle()
        compare(sb.state, "reconnecting")
        compare(page.store.view, "watching")
        verify(page.menuOpen, "the menu stays open")
        verify(!shown(page, "liveRecover"), "no card")
        verify(shown(page, "livePlayerControls"), "the bar as it is")
        page.store.stallTimer.triggered()
        settle()
        verify(shown(page, "liveBusy"), "the stall's disc")
        compare(named(page, "liveBusy").text, "")
        verify(sb.reconnectFires())
        verify(sb.fileLoaded())
        page.surface.play(2)
        page.store.sample()
        settle()
        compare(sb.state, "playing")
        verify(page.menuOpen, "the menu is still open")
        verify(!shown(page, "liveBusy"))
        verify(!shown(page, "liveRecover"))
        // One that lasts.
        verify(sb.stableFires())
        verify(sb.breakDown())
        settle()
        verify(page.menuOpen)
        page.store.quietTimer.triggered()
        settle()
        compare(page.store.view, "connecting")
        verify(shown(page, "liveRecover"), "the card at 2 s")
        verify(!page.menuOpen, "the menu closes with the card")
    }

    // =====================================================================================
    // Every view, drawn.
    // =====================================================================================

    function test_each_view_draws_its_part_and_words() {
        // Starting: black, the disc and "Starting…".
        var page = openPlayer()
        compare(page.store.view, "starting")
        verify(shown(page, "liveBusy"))
        compare(named(page, "liveBusy").text, "Starting…")
        compare(named(page, "liveDim").opacity, 1)
        verify(!shown(page, "livePlayerPanel"))
        verify(!shown(page, "liveRecover"))

        // Watching: the picture, no disc.
        play(page)
        verify(!shown(page, "liveBusy"))
        compare(named(page, "liveDim").opacity, 0)

        // A short stall: the disc alone, after its moment.
        page.surface.set("paused-for-cache", true)
        page.store.sample()
        page.store.sample()
        compare(sb.state, "buffering")
        verify(!shown(page, "liveBusy"), "not at once")
        page.store.stallTimer.triggered()
        settle()
        verify(shown(page, "liveBusy"))
        compare(named(page, "liveBusy").text, "")
        compare(named(page, "liveDim").opacity, 0.35)

        // Connecting again, with its seconds, "Try now" and "Stop trying".
        sb.reconnectDelaysMs = [4000, 4000, 4000, 4000, 4000]
        verify(sb.stallFires())
        page.store.quietTimer.triggered()   // the first try has lasted 2 s: the card shows
        settle()
        compare(page.store.view, "connecting")
        verify(shown(page, "liveRecover"))
        verify(!shown(page, "liveBusy"))
        var recover = wordsIn(named(page, "liveRecover"))
        verify(has(recover, "Connecting again…"))
        compare(named(page, "liveReconnectCountdown").text, "Trying again in 4 s")
        compare(named(page, "liveRecoveryRetryNow").text, "Try now")
        verify(named(page, "liveRecoveryRetryNow").enabled)
        compare(named(page, "liveRecoveryCancel").text, "Stop trying")
        sb.countdownTick()
        settle()
        compare(named(page, "liveReconnectCountdown").text, "Trying again in 3 s")
        click(page, "liveRecoveryRetryNow")
        compare(sb.callsOf("retryRecoveryNow").length, 1)
        compare(sb.state, "loading")
        compare(page.store.view, "connecting", "the step's words go on through the reload")
        compare(named(page, "liveReconnectCountdown").text, "Trying again now…")
        verify(!named(page, "liveRecoveryRetryNow").enabled, "Try now is not live in the reload")
        // From the keyboard: "Try now" turns not live under it, and the keyboard goes to "Stop trying".
        verify(sb.breakDown())
        settle()
        compare(page.store.view, "connecting")
        verify(named(page, "liveRecoveryRetryNow").enabled)
        named(page, "liveRecoveryRetryNow").forceActiveFocus()
        verify(named(page, "liveRecoveryRetryNow").activeFocus)
        key(Qt.Key_Return)
        compare(sb.callsOf("retryRecoveryNow").length, 2)
        verify(!named(page, "liveRecoveryRetryNow").enabled)
        verify(named(page, "liveRecoveryCancel").activeFocus, "the keyboard is on Stop trying")

        // Stop trying: the one panel for a stream that stopped.
        click(page, "liveRecoveryCancel")
        compare(page.store.view, "stopped")
        verify(shown(page, "livePlayerPanel"))
        compare(named(page, "livePlayerPanelHeading").text, "This stream stopped")
        compare(named(page, "livePlayerFailureMessage").text, "Open the programme again to see what can play.")
        compare(panelButtons(page), ["Open the programme", "Back"])
        verify(!shown(page, "livePlayerPanelDetails"), "calm, no fold")
        compare(named(page, "livePlayerPanel").width, 400)
        verify(!shown(page, "livePlayerPanelSign"), "no sign")
        compare(named(page, "liveDim").opacity, 0.6)
        verify(!shown(page, "livePlayerControls"), "no bar under a panel")
        verify(shown(page, "playerBack"))

        // Picking up the stream again, and trying another picture.
        var recovering = openPlayer()
        play(recovering)
        verify(sb.runOutOfReconnects())
        settle()
        compare(recovering.store.view, "pickingUp")
        compare(named(recovering, "liveBusy").text, "Picking up the stream again…")
        compare(named(recovering, "liveDim").opacity, 0.35)
        verify(sb.toAnotherPicture())
        settle()
        compare(recovering.store.view, "anotherPicture")
        compare(named(recovering, "liveBusy").text, "Trying another picture…")

        // The listed end has passed: the same panel reads "This programme has ended".
        verify(sb.failRecovery("LIVE_FAILOVER_EXHAUSTED", "", false))
        settle()
        compare(recovering.store.view, "stopped")
        compare(named(recovering, "livePlayerPanelHeading").text, "This stream stopped")
        // Begun before its listed end, and the end has passed since.
        var listed = Date.now() + 60000
        var ended = openPlayer({ props: { listedEnd: listed } })
        play(ended)
        ended.store.clockMs = listed + 60000
        ended.store.minuteTimer.triggered()
        verify(sb.failHeartbeat("LIVE_SESSION_EXPIRED", "", false))
        settle()
        compare(ended.store.view, "stopped")
        compare(named(ended, "livePlayerPanelHeading").text, "This programme has ended")
        compare(panelButtons(ended), ["Open the programme", "Back"])

        // The controller's own end: "This programme has ended" and Back, large, on the picture.
        // Begun before its listed end; the controller's clock is then 10 s short of that end plus
        // three hours.
        var end = Date.now() + 60000
        var closing = openPlayer({ props: { listedEnd: end } })
        play(closing)
        sb.nowMs = end + 3 * 3600 * 1000 - 10000
        verify(sb.fileEnded("eof"))
        settle()
        compare(sb.closedReason, "programmeEnded")
        compare(closing.store.view, "ended")
        verify(shown(closing, "liveEnded"))
        compare(named(closing, "playerStateTitle").text, "This programme has ended")
        compare(named(closing, "playerStateBack").text, "Back")
        compare(named(closing, "liveDim").opacity, 0.55)
        verify(!shown(closing, "livePlayerControls"))
        sb.nowMs = -1

        // The sign-in changed.
        var signedOut = openPlayer()
        play(signedOut)
        sb.contextChanged({ road: "authContextInvalidated" })
        settle()
        compare(signedOut.store.view, "signInChanged")
        compare(named(signedOut, "livePlayerPanelHeading").text, "Live TV stopped because your sign-in changed.")
        verify(!shown(signedOut, "livePlayerFailureMessage"))
        compare(panelButtons(signedOut), ["Back"])
        compare(named(signedOut, "livePlayerPanelBack").icon, "chevron-left", "Back alone carries the chevron")

        // A failure where trying can help: red, its sentence, "Try again", "Back", folded details.
        var failed = openPlayer()
        verify(sb.failCreate("LIVE_PROVIDER_UNAVAILABLE", "The add-on is down.", true))
        settle()
        compare(failed.store.view, "failed")
        compare(named(failed, "livePlayerPanelHeading").text, "This can't play right now")
        compare(named(failed, "livePlayerFailureMessage").text, "The add-on isn't working right now.")
        compare(panelButtons(failed), ["Try again", "Back"])
        verify(shown(failed, "livePlayerPanelSign"))
        compare(named(failed, "livePlayerPanelSign").tone, "red")
        verify(shown(failed, "livePlayerPanelDetails"))
        compare(named(failed, "liveDim").opacity, 0.78)
        var startsBefore = starts()
        click(failed, "livePlayerRetry")
        compare(starts(), startsBefore + 1, "Try again starts once more")
        compare(failed.store.view, "starting")

        // A picture that cannot play: no "Try again"; "Open the programme" and "Back".
        var gone = openPlayer()
        verify(sb.failCreate("LIVE_PROTOCOL_UNSUPPORTED", "", false))
        settle()
        compare(gone.store.view, "failed")
        compare(panelButtons(gone), ["Open the programme", "Back"])

        // The add-on needs its account: orange for the owner, with "Connect…".
        var account = openPlayer()
        verify(sb.failCreate("LIVE_ACCOUNT_REQUIRED", "Connect it.", false))
        settle()
        compare(account.store.view, "account")
        compare(named(account, "livePlayerPanelHeading").text, "This can't play right now")
        compare(named(account, "livePlayerFailureMessage").text, "Local Channels needs its account.")
        compare(panelButtons(account), ["Connect Local Channels…", "Back"])
        compare(named(account, "livePlayerPanelSign").tone, "orange")
        verify(shown(account, "livePlayerPanelDetails"))

        // Calm, with no button, for someone else.
        apiClient.homeRole = "member"
        settle()
        compare(named(account, "livePlayerFailureMessage").text,
                "Local Channels needs its account. Ask the owner of the server.")
        compare(panelButtons(account), ["Back"])
        verify(!shown(account, "livePlayerPanelSign"))
    }

    // A start that cannot be made says so on the failure panel with Back alone: nothing it could
    // try again would help, and nothing is started.
    function test_a_start_that_cannot_be_made_offers_back_alone() {
        var page = openPlayer({ props: { itemKey: "" } })
        compare(page.store.view, "failed")
        compare(page.store.localFailure, "LIVE_CLIENT_INVALID_REQUEST")
        compare(panelButtons(page), ["Back"])
        compare(sb.callsOf("attachPlayer").length, 0)
        compare(starts(), 0)
        sb.refuseSurface = true
        var refused = openPlayer()
        compare(refused.store.view, "failed")
        compare(refused.store.localFailure, "LIVE_CLIENT_PLAYER_UNAVAILABLE")
        compare(named(refused, "livePlayerFailureMessage").text, "The player isn't ready.")
        compare(panelButtons(refused), ["Back"])
        verify(!shown(refused, "livePlayerRetry"))
        compare(starts(), 0)
        click(refused, "livePlayerPanelBack")
        tryCompare(stack, "depth", 1)
    }

    function test_panels_read_over_a_black_picture() {
        var page = openPlayer()
        verify(sb.failCreate("LIVE_PROVIDER_UNAVAILABLE", "The add-on is down.", true))
        settle()
        // Nothing has played: the ground is black, and the panel stands on its own glass with an edge.
        compare(named(page, "liveDim").opacity, 0.78)
        var panel = named(page, "livePlayerPanel")
        var glass = findChild(panel, "playerGlass")
        verify(glass !== null && glass.strong, "the stronger glass")
        var edge = glass.children[glass.children.length - 1]
        verify(edge.border.width >= 1 && edge.border.color.a > 0.1, "a light edge that shows on black")
        // Inside the page, clear of the top.
        var box = panel.mapToItem(page, 0, 0)
        verify(box.y >= 16 + 40)
        verify(box.y + panel.height <= page.height)
    }

    // =====================================================================================
    // The account, and "Open the programme".
    // =====================================================================================

    function test_connect_pushes_the_add_on_page_and_it_closes_when_connected() {
        var page = openPlayer()
        verify(sb.failCreate("LIVE_ACCOUNT_REQUIRED", "Connect it.", false))
        settle()
        verify(page.addonPageSource === addonPageMaker, "the frame's page for an add-on")
        click(page, "livePlayerAccount")
        tryVerify(function() { return stack.busy === false })
        compare(stack.depth, 3, "pushed over the player")
        var over = stack.currentItem
        compare(over.objectName, "extensionControlView")
        compare(over.extensionId, "ext.local")
        compare(over.instanceId, "")
        verify(over.stackView === stack)
        compare(starts(), 1, "nothing starts under the add-on's page")
        // Another add-on's set-up changes nothing.
        apiClient.extensionAccountSetupCompleted("ext.other", "", "setup-0")
        settle()
        compare(stack.depth, 3)
        // This one's: the page closes and, after a moment, the player tries once more.
        apiClient.extensionAccountSetupCompleted("ext.local", "", "setup-1")
        settle()
        compare(stack.depth, 2)
        verify(stack.currentItem === page)
        verify(page.store.accountRetryTimer.running)
        page.store.accountRetryTimer.triggered()
        compare(starts(), 2)
        // The same set-up told again does nothing.
        apiClient.extensionAccountSetupCompleted("ext.local", "", "setup-1")
        settle()
        compare(stack.depth, 2)
        compare(starts(), 2)
    }

    function test_connect_returning_by_hand_tries_once() {
        var page = openPlayer()
        verify(sb.failCreate("LIVE_ACCOUNT_REQUIRED", "Connect it.", false))
        settle()
        click(page, "livePlayerAccount")
        tryVerify(function() { return stack.busy === false })
        compare(stack.depth, 3)
        stack.pop(StackView.Immediate)
        settle()
        verify(page.store.accountRetryTimer.running, "back on top with the account still missing: one try")
        page.store.accountRetryTimer.triggered()
        compare(starts(), 2)
    }

    // The add-on's page can open pages of its own over itself. The account connected there leaves
    // them where they are, and the player starts nothing while it is under them; once it is on top
    // again it tries once.
    function test_connect_under_other_pages_waits_for_the_player_on_top() {
        var page = openPlayer()
        verify(sb.failCreate("LIVE_ACCOUNT_REQUIRED", "Connect it.", false))
        settle()
        click(page, "livePlayerAccount")
        tryVerify(function() { return stack.busy === false })
        compare(stack.depth, 3)
        stack.push(addonPageMaker, { stackView: stack, extensionId: "ext.local" }, StackView.Immediate)
        settle()
        compare(stack.depth, 4)
        verify(!page.visible)
        apiClient.extensionAccountSetupCompleted("ext.local", "", "setup-1")
        settle()
        compare(stack.depth, 4, "the pages over the player stay")
        page.store.accountRetryTimer.triggered()
        compare(starts(), 1, "nothing starts under them")
        stack.pop(page, StackView.Immediate)
        settle()
        verify(page.visible)
        verify(page.store.accountRetryTimer.running)
        page.store.accountRetryTimer.triggered()
        compare(starts(), 2)
    }

    function test_open_the_programme_pops_to_it_or_replaces() {
        // The programme's own page lies under the player: back to it, and it reads again.
        var page = openPlayer({ under: "programme" })
        var under = stack.get(0, StackView.DontLoad)
        verify(sb.failCreate("LIVE_STREAM_EXPIRED", "", false))
        settle()
        compare(panelButtons(page), ["Open the programme", "Back"])
        click(page, "livePlayerReloadEvent")
        tryCompare(stack, "depth", 1)
        verify(stack.currentItem === under)
        compare(under.readAgains, 1)
        tryVerify(function() { return stack.busy === false })
        settle()
        compare(routeExits(), 1)
        // Live TV lies under it: the player is replaced by the programme's page.
        compare(String(openPlayer().programmePageSource), String(Qt.resolvedUrl("../../src/qml/glasshouse/live/ProgrammePage.qml")))
        var second = openPlayer()
        second.programmePageSource = programmePageMaker
        var list = stack.get(0, StackView.DontLoad)
        verify(sb.failCreate("LIVE_STREAM_UNAVAILABLE", "", false))
        settle()
        compare(panelButtons(second), ["Open the programme", "Back"])
        click(second, "livePlayerReloadEvent")
        tryVerify(function() { return stack.busy === false })
        compare(stack.depth, 2)
        verify(stack.get(0, StackView.DontLoad) === list)
        var replaced = stack.currentItem
        compare(replaced.objectName, "liveDetailsView")
        verify(replaced.stackView === stack)
        compare(replaced.providerId, addon.providerId)
        compare(replaced.itemKey, "item-key-000000000001")
        compare(replaced.card.key, "harbor-city")
        compare(replaced.addon.name, "Local Channels")
        compare(replaced.listStore, null)
        verify(replaced.given === undefined, "given is handed as undefined")
        compare(replaced.readAgains, 0)
        // A programme page of another add-on under the player is not this programme's.
        var other = openPlayer({ under: "programme" })
        stack.get(0, StackView.DontLoad).providerId = "another-add-on"
        other.programmePageSource = programmePageMaker
        verify(sb.failCreate("LIVE_STREAM_UNAVAILABLE", "", false))
        settle()
        click(other, "livePlayerReloadEvent")
        tryVerify(function() { return stack.busy === false })
        compare(stack.depth, 2)
        compare(stack.get(0, StackView.DontLoad).readAgains, 0)
        compare(stack.currentItem.providerId, addon.providerId)
    }

    // =====================================================================================
    // Words and a narrow window.
    // =====================================================================================

    function test_no_word_of_the_never_list_on_screen() {
        var seen = []
        function look(page) { seen = seen.concat(wordsIn(page)) }
        var page = openPlayer()
        look(page)
        play(page)
        page.surface.set("track-list", tracks(false))
        page.store.sample()
        openMenu(page)
        look(page)
        click(page, "liveInfoButton")
        look(page)
        verify(sb.failHeartbeat("LIVE_PROVIDER_UNAVAILABLE", "The add-on is down.", true))
        settle()
        click(page, "livePlayerPanelDetails")
        look(page)
        var others = [function() { return sb.failCreate("LIVE_ACCOUNT_REQUIRED", "", false) },
                      function() { return sb.failCreate("LIVE_PROTOCOL_UNSUPPORTED", "", false) },
                      function() { return sb.failCreate("LIVE_STREAM_EXPIRED", "", false) }]
        for (var i = 0; i < others.length; ++i) {
            var another = openPlayer()
            verify(others[i]())
            settle()
            look(another)
        }
        var gone = openPlayer()
        play(gone)
        sb.contextChanged({})
        settle()
        look(gone)
        var stopped = openPlayer()
        play(stopped)
        verify(sb.failHeartbeat("LIVE_SESSION_EXPIRED", "", false))
        settle()
        look(stopped)
        verify(seen.length > 20)
        for (var w = 0; w < seen.length; ++w) {
            var lower = String(seen[w]).toLowerCase()
            for (var n = 0; n < neverWords.length; ++n) {
                verify(lower.indexOf(neverWords[n]) < 0, "\"" + seen[w] + "\" says " + neverWords[n])
            }
        }
    }

    function test_narrow_window() {
        testWindow.width = 1000
        testWindow.height = 720
        tryCompare(host, "width", 1000)
        var page = openPlayer()
        play(page)
        page.surface.set("track-list", tracks(false))
        page.store.sample()
        settle()
        verify(page.narrow)
        var bar = named(page, "livePlayerControls")
        var barBox = bar.mapToItem(page, 0, 0)
        compare(barBox.x, 16)
        compare(bar.width, 1000 - 32)
        verify(barBox.y + bar.height <= page.height)
        var menu = openMenu(page)
        compare(menu.width, 260 + 16, "one column")
        var box = menu.mapToItem(page, 0, 0)
        verify(box.x >= 0 && box.x + menu.width <= page.width)
        verify(box.y >= 16 + 40)
        verify(box.y + menu.height <= barBox.y)
        var audio = named(menu, "liveAudioHeading").mapToItem(menu, 0, 0)
        var subtitles = named(menu, "liveSubtitleHeading").mapToItem(menu, 0, 0)
        var pictures = named(menu, "livePictureHeading").mapToItem(menu, 0, 0)
        verify(audio.y < subtitles.y && subtitles.y < pictures.y, "one list over another")
        key(Qt.Key_Escape)
        click(page, "liveInfoButton")
        compare(named(page, "liveTech").width, 320)
        verify(named(page, "liveTech").mapToItem(page, 0, 0).x + 320 <= page.width - 16)
    }
}
