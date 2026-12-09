import QtQuick
import QtTest
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/player" as Player

// The player's top and its one floating bar: the scrubber, Play or Pause, the time, volume,
// "Audio and subtitles" and full screen. What matters: each part shows what it is given and
// never changes itself; a press, a drag and a key give the signal the page acts on, and only
// that; nothing is offered that the page has not offered; and the keyboard reaches every
// control, from left to right; every glass is the one player glass.
TestCase {
    id: testCase
    name: "GlasshousePlayerBar"
    when: windowShown

    Window {
        id: testWindow
        width: 1440; height: 900
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }

    ListModel {
        id: audioRows
        ListElement { words: "Automatic" }
        ListElement { words: "English · 5.1" }
        ListElement { words: "English · Commentary" }
    }
    ListModel {
        id: subtitleRows
        ListElement { words: "Off" }
        ListElement { words: "English" }
        ListElement { words: "Spanish" }
    }

    // A scrubber 800 wide over a film of 400 seconds: a quarter is 100 s, three quarters 300 s.
    Component {
        id: scrubberComponent
        Player.Scrubber { x: 100; y: 300; width: 800; duration: 400; position: 100 }
    }
    // The bar as the page places it at 1440 by 900.
    Component {
        id: barComponent
        Player.PlayerBar {
            x: 160; y: 900 - 24 - 100; width: 1120
            position: 1100; duration: 2880; clockText: "18:20 / 48:00"
            volume: 70; showTracks: true
        }
    }
    Component {
        id: topComponent
        Player.PlayerTop { y: 44; width: 1440; title: "Paper Lanterns"; line: "S2 · E4 · The Night Market" }
    }
    Component {
        id: menuComponent
        Player.TrackMenu {
            x: 1280 - width; y: 900 - 124 - 10 - height
            audioModel: audioRows; subtitleModel: subtitleRows
            audioIndex: 0; subtitleIndex: 1
        }
    }
    // The whole top and bar together, for the order of Tab.
    Component {
        id: bothComponent
        Item {
            anchors.fill: parent
            property alias topPart: top
            property alias barPart: bar
            Player.PlayerTop { id: top; y: 44; width: parent.width; title: "Paper Lanterns"; line: "S2 · E4 · The Night Market" }
            Player.PlayerBar {
                id: bar
                x: 160; y: parent.height - 124; width: 1120
                position: 1100; duration: 2880; clockText: "18:20 / 48:00"; volume: 70; showTracks: true
            }
        }
    }
    // The window at 1000 by 720, as the narrow picture draws it.
    Component {
        id: narrowComponent
        Item {
            width: 1000; height: 720
            property alias topPart: top
            property alias barPart: bar
            property alias menuPart: menu
            Player.PlayerTop {
                id: top; y: 44; width: parent.width; narrow: true
                title: "Halcyon Run, a title long enough that it has to be cut short before it reaches the button at the right of the window"
                line: "S1 · E1 · Departure Board"
            }
            Player.PlayerBar {
                id: bar
                x: 16; y: parent.height - 124; width: parent.width - 32; narrow: true
                position: 754; duration: 1440; clockText: "12:34 / 24:00"; volume: 70; showTracks: true; tracksOpen: true
            }
            Player.TrackMenu {
                id: menu
                narrow: true; showAudio: false
                x: bar.x + bar.width - width; y: bar.y - 10 - height
                audioModel: audioRows; subtitleModel: subtitleRows; audioIndex: 0; subtitleIndex: 1
            }
        }
    }
    // The picture under everything, as the page has it: a MouseArea that counts its presses.
    Component {
        id: pictureComponent
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            property int presses: 0
            property int clicks: 0
            onPressed: presses += 1
            onClicked: clicks += 1
        }
    }
    // Many subtitles: "Off" and nineteen languages, twenty rows.
    ListModel { id: manyRows }
    function fillMany() {
        manyRows.clear()
        manyRows.append({ words: "Off" })
        for (var i = 1; i < 20; ++i) manyRows.append({ words: "Language " + i })
    }
    // The menu with a key catcher around it, standing for the page under it.
    Component {
        id: pageMenuComponent
        Item {
            anchors.fill: parent
            property alias menuPart: menu
            property int keysSeen: 0
            Keys.onPressed: function(event) { keysSeen += 1 }
            Player.TrackMenu {
                id: menu
                x: 1280 - width; y: 900 - 124 - 10 - height
                audioModel: audioRows; subtitleModel: subtitleRows
                audioIndex: 0; subtitleIndex: 1
            }
        }
    }
    Component { id: spyComponent; SignalSpy {} }

    function init() {
        testWindow.requestActivate()                     // key presses go to the window that is active
        tryCompare(testWindow, "active", true)
        mouseMove(host, 5, 5)                            // the pointer starts away from everything
    }

    function make(component, properties) {
        var item = createTemporaryObject(component, host, properties || ({}))
        verify(item !== null)
        waitForRendering(item)
        return item
    }
    function spy(target, signalName) {
        var s = createTemporaryObject(spyComponent, testCase, { target: target, signalName: signalName })
        verify(s.valid, signalName)
        return s
    }
    function named(within, name) {
        var item = findChild(within, name)
        verify(item !== null, name)
        return item
    }
    // On screen: built, and neither it nor anything above it inside `within` is hidden.
    function shown(within, name) {
        var item = findChild(within, name)
        if (item === null) return false
        for (var at = item; at !== null && at !== within; at = at.parent) {
            if (!at.visible) return false
        }
        return true
    }
    // An item's box in the window's coordinates.
    function box(item) {
        var p = item.mapToItem(host, 0, 0)
        return { x: p.x, y: p.y, w: item.width, h: item.height }
    }
    function apart(a, b) {
        return a.x + a.w <= b.x || b.x + b.w <= a.x || a.y + a.h <= b.y || b.y + b.h <= a.y
    }
    function near(actual, expected, slack, what) {
        verify(Math.abs(actual - expected) <= slack, what + ": " + actual + " is not about " + expected)
    }

    // ---- the scrubber ----

    function test_scrubber_hover_thickens_and_tells_the_time_under_the_pointer() {
        var scrubber = make(scrubberComponent)
        compare(scrubber.hovering, false)
        compare(scrubber.pointerSeconds, -1)
        compare(scrubber.trackH, 4)
        verify(!named(scrubber, "scrubberThumb").visible)
        verify(!named(scrubber, "scrubberLabel").visible)

        mouseMove(scrubber, 200, 16)                     // a quarter of the way
        tryCompare(scrubber, "hovering", true)
        near(scrubber.pointerSeconds, 100, 1, "a quarter")
        compare(scrubber.trackH, 6)
        verify(named(scrubber, "scrubberThumb").visible)
        verify(named(scrubber, "scrubberLabel").visible)
        compare(named(scrubber, "scrubberLabel").text, "1:40")
        compare(scrubber.shownSeconds, 100)              // hovering moves nothing

        mouseMove(scrubber, 600, 16)                     // three quarters
        near(scrubber.pointerSeconds, 300, 1, "three quarters")
        compare(named(scrubber, "scrubberLabel").text, "5:00")
        compare(scrubber.shownSeconds, 100)

        // the page's own words for a time, when it gives them
        scrubber.timeWords = function(s) { return "at " + Math.floor(s) }
        compare(named(scrubber, "scrubberLabel").text, "at 300")

        mouseMove(host, 5, 5)
        tryCompare(scrubber, "hovering", false)
        compare(scrubber.pointerSeconds, -1)
        verify(!named(scrubber, "scrubberLabel").visible)
    }

    function test_a_drag_moves_the_picture_only_on_release() {
        var scrubber = make(scrubberComponent)
        var released = spy(scrubber, "released")
        mouseMove(scrubber, 200, 16)
        mousePress(scrubber, 200, 16)
        compare(scrubber.held, true)
        near(scrubber.shownSeconds, 100, 1, "pressed at a quarter")
        mouseMove(scrubber, 400, 16)
        mouseMove(scrubber, 600, 16)
        compare(scrubber.held, true)
        near(scrubber.pointerSeconds, 300, 1, "held at three quarters")
        near(scrubber.shownSeconds, 300, 1, "the played part follows the pointer")
        near(named(scrubber, "scrubberPlayed").width, 600, 2, "played part")
        compare(named(scrubber, "scrubberThumb").width, 16)
        compare(named(scrubber, "scrubberLabel").text, "5:00")
        compare(released.count, 0, "nothing before release")
        scrubber.position = 104                          // the clock ticks while held: the held place stays
        near(scrubber.shownSeconds, 300, 1, "held place")
        mouseRelease(scrubber, 600, 16)
        compare(released.count, 1)
        near(released.signalArguments[0][0], 300, 1, "released at three quarters")
        compare(scrubber.held, false)
        compare(scrubber.shownSeconds, 104)              // it shows the clock again: it never moves itself

        // let go below the scrubber: the time under the pointer across, kept inside the film
        mousePress(scrubber, 400, 16)
        mouseMove(scrubber, 700, 16)
        mouseMove(scrubber, 900, 120)
        compare(released.count, 1)
        mouseRelease(scrubber, 900, 120)
        compare(released.count, 2)
        compare(released.signalArguments[1][0], 400)
    }

    function test_the_preview_crops_the_sprite_above_the_time_and_leaves_seeking_alone() {
        var spriteUrl = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAIAAAB7QOjdAAAADUlEQVR4nGP4zwAE/wEHAAH/4iOeWQAAAABJRU5ErkJggg=="
        var scrubber = make(scrubberComponent, { previewRightEdge: 250 })
        var preview = named(scrubber, "scrubberPreview")
        var label = named(scrubber, "scrubberLabel")
        var released = spy(scrubber, "released")
        var pointer = scrubber.width - 15

        mouseMove(scrubber, pointer, 16)
        tryCompare(label, "visible", true)
        compare(preview.visible, false)
        compare(scrubber.popupTop, label.y)
        scrubber.previewTile = { x: 160, y: 0, width: 160, height: 90,
                                 pageWidth: 320, pageHeight: 90, url: spriteUrl }
        tryCompare(preview, "visible", true)
        compare(preview.width, 160)
        compare(preview.height, 90)
        compare(preview.x + preview.width, 250)
        verify(preview.y + preview.height < label.y)
        compare(scrubber.popupTop, preview.y)
        var area = box(preview)
        var color = grabImage(host).pixel(Math.round(area.x + 120), Math.round(area.y + 40))
        verify(color.b > 0.75 && color.r < 0.25, "the right, blue tile is selected")
        compare(released.count, 0)

        mousePress(scrubber, pointer, 16)
        mouseMove(scrubber, 220, 16)
        compare(released.count, 0)
        mouseRelease(scrubber, 220, 16)
        compare(released.count, 1)
        mouseMove(host, 5, 5)
        tryCompare(preview, "visible", false)
        compare(scrubber.popupTop, 0)
    }

    function test_with_no_length_it_is_empty_and_takes_no_press() {
        var scrubber = make(scrubberComponent, { duration: 0, position: 0 })
        var released = spy(scrubber, "released")
        verify(!named(scrubber, "scrubberPlayed").visible)
        verify(!scrubber.activeFocusOnTab)
        mouseMove(scrubber, 200, 16)
        wait(50)
        compare(scrubber.hovering, false)
        compare(scrubber.pointerSeconds, -1)
        mousePress(scrubber, 200, 16)
        compare(scrubber.held, false)
        mouseRelease(scrubber, 200, 16)
        mouseClick(scrubber, 600, 16)
        compare(released.count, 0)
        verify(!named(scrubber, "scrubberLabel").visible)
        // switched off, the same
        scrubber.duration = 400
        scrubber.enabled = false
        mouseClick(scrubber, 600, 16)
        compare(released.count, 0)
    }

    function test_the_target_is_drawn_until_the_clock_gets_there() {
        var scrubber = make(scrubberComponent)
        near(named(scrubber, "scrubberPlayed").width, 200, 1, "at the position")
        scrubber.target = 300
        compare(scrubber.shownSeconds, 300)
        near(named(scrubber, "scrubberPlayed").width, 600, 1, "at the target")
        scrubber.target = -1
        compare(scrubber.shownSeconds, 100)
        near(named(scrubber, "scrubberPlayed").width, 200, 1, "back at the position")
    }

    function test_left_and_right_ask_for_ten_seconds() {
        var scrubber = make(scrubberComponent)
        var steps = spy(scrubber, "stepRequested")
        scrubber.forceActiveFocus()
        verify(scrubber.activeFocus)
        compare(scrubber.trackH, 6)                      // where the keyboard is shows
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Right)
        compare(steps.count, 2)
        compare(steps.signalArguments[0][0], -10)
        compare(steps.signalArguments[1][0], 10)
        compare(scrubber.position, 100)                  // it moves nothing itself
    }

    // ---- the bar ----

    function test_play_and_pause_by_click_return_and_space() {
        var bar = make(barComponent)
        var asked = spy(bar, "playPauseRequested")
        var play = named(bar, "playerPlayPause")
        compare(play.Accessible.name, "Pause")
        verify(shown(bar, "pauseIcon"))
        verify(!shown(bar, "playIcon"))
        mouseClick(play)
        compare(asked.count, 1)
        compare(play.Accessible.name, "Pause")           // it shows what it is told, not what it guesses
        bar.paused = true
        compare(play.Accessible.name, "Play")
        verify(shown(bar, "playIcon"))
        verify(!shown(bar, "pauseIcon"))
        play.forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(asked.count, 2)
        keyClick(Qt.Key_Space)
        compare(asked.count, 3)
        keyClick(Qt.Key_Enter)
        compare(asked.count, 4)
    }

    function test_play_is_not_offered_while_the_page_holds_the_picture() {
        var bar = make(barComponent, { paused: true, pauseOffered: false })
        var asked = spy(bar, "playPauseRequested")
        var play = named(bar, "playerPlayPause")
        verify(shown(bar, "playBusy"))
        verify(!shown(bar, "playIcon"))
        verify(!shown(bar, "pauseIcon"))
        compare(play.Accessible.name, "Busy")
        mouseClick(play)
        play.forceActiveFocus()
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Space)
        compare(asked.count, 0)
        bar.pauseOffered = true
        compare(play.Accessible.name, "Play")
        verify(!shown(bar, "playBusy"))
        mouseClick(play)
        compare(asked.count, 1)
    }

    function test_the_clock_shows_the_pointer_time_while_the_scrubber_is_held() {
        var bar = make(barComponent)
        var seeks = spy(bar, "seekRequested")
        var clock = named(bar, "playerClock")
        compare(clock.text, "18:20 / 48:00")
        compare(clock.Accessible.name, "18:20 / 48:00")
        bar.timeWords = function(s) {
            var t = Math.floor(s)
            return Math.floor(t / 60) + ":" + ((t % 60) < 10 ? "0" : "") + (t % 60)
        }
        var scrubber = named(bar, "playerScrubber")
        mousePress(scrubber, scrubber.width * 0.75, 16)
        compare(bar.held, true)
        compare(clock.text, "36:00 / 48:00")
        compare(seeks.count, 0)
        mouseRelease(scrubber, scrubber.width * 0.75, 16)
        compare(bar.held, false)
        compare(seeks.count, 1)
        near(seeks.signalArguments[0][0], 2160, 3, "seek")
        compare(clock.text, "18:20 / 48:00")
        // the page's words change, the bar follows
        bar.clockText = "18:21 / 48:00"
        compare(clock.text, "18:21 / 48:00")
        // a step from the keyboard reaches the page through the bar
        var steps = spy(bar, "stepRequested")
        scrubber.forceActiveFocus()
        keyClick(Qt.Key_Right)
        compare(steps.count, 1)
        compare(steps.signalArguments[0][0], 10)
    }

    function test_the_volume_icon_has_three_states_and_a_press_mutes() {
        var bar = make(barComponent)
        var mutes = spy(bar, "muteToggled")
        var volume = named(bar, "playerVolume")
        compare(volume.icon, "volume")
        compare(volume.Accessible.name, "Mute")
        bar.volume = 20
        compare(volume.icon, "volume-low")
        bar.volume = 0
        compare(volume.icon, "volume-off")
        bar.volume = 70
        bar.muted = true
        compare(volume.icon, "volume-off")
        compare(volume.Accessible.name, "Unmute")
        mouseClick(volume)
        compare(mutes.count, 1)
        compare(bar.muted, true)                         // it waits to be told
        volume.forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(mutes.count, 2)
    }

    function test_the_volume_panel_opens_and_its_slider_moves_in_fives() {
        var bar = make(barComponent)
        var moved = spy(bar, "volumeMoved")
        bar.volumeMoved.connect(function(value) { bar.volume = value })   // as the page does
        var volume = named(bar, "playerVolume")
        var control = volume.parent
        compare(control.open, false)
        verify(findChild(bar, "playerVolumeSlider") === null)    // not built while closed

        mouseMove(volume, 18, 18)
        tryCompare(control, "open", true)
        var slider = named(bar, "playerVolumeSlider")
        compare(slider.Accessible.name, "Volume")
        compare(slider.Accessible.description, "70%")
        verify(bar.resting)
        // the panel stands clear above the bar
        verify(box(named(bar, "playerVolumePanel")).y + 168 <= box(bar).y)

        // the pointer travels up from the button to the panel: it stays open
        var panel = named(bar, "playerVolumePanel")
        var p = panel.mapToItem(host, 26, 0)
        var b = volume.mapToItem(host, 18, 0)
        for (var y = b.y; y > p.y + 60; y -= 12) mouseMove(host, b.x, y)
        wait(400)
        compare(control.open, true)

        slider.forceActiveFocus()
        keyClick(Qt.Key_Up)
        compare(moved.signalArguments[moved.count - 1][0], 75)
        keyClick(Qt.Key_Up)
        compare(bar.volume, 80)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Down)
        compare(bar.volume, 65)
        compare(slider.Accessible.description, "65%")
        bar.volume = 98
        keyClick(Qt.Key_Up)
        compare(bar.volume, 100)                         // never past the top
        bar.volume = 3
        keyClick(Qt.Key_Down)
        compare(bar.volume, 0)                           // nor below the bottom
        // a press on the track sets the level under it
        mouseClick(slider, slider.width / 2, 8 + 108 / 2)
        near(bar.volume, 50, 1, "half way up")

        // Up and Down work on the button too, and focusing it opens the panel
        volume.forceActiveFocus()
        keyClick(Qt.Key_Up)
        near(bar.volume, 55, 1, "up from the button")

        // the keyboard and the pointer leave: it closes a moment later
        named(bar, "playerTracks").forceActiveFocus()
        mouseMove(host, 5, 5)
        tryCompare(control, "open", false)
        verify(findChild(bar, "playerVolumeSlider") === null)
    }

    function test_the_tracks_button_shows_only_when_told() {
        var bar = make(barComponent, { showTracks: false })
        verify(!shown(bar, "playerTracks"))
        bar.showTracks = true
        verify(shown(bar, "playerTracks"))
        var tracks = named(bar, "playerTracks")
        var asked = spy(bar, "tracksRequested")
        waitForRendering(bar)
        mouseClick(tracks)
        compare(asked.count, 1)
        tracks.forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(asked.count, 2)
        // the page is told where the button is, to put the menu over it
        near(bar.tracksX, tracks.mapToItem(bar, 0, 0).x, 0.5, "tracksX")
        compare(bar.tracksButton, tracks)
        bar.showTracks = false
        compare(bar.tracksX, -1)
        // without volume and full screen, only "Audio and subtitles" at the right
        bar.showTracks = true
        bar.showVolume = false
        bar.showFullScreen = false
        waitForRendering(bar)                            // the row lays itself out again
        verify(!shown(bar, "playerVolume"))
        verify(!shown(bar, "playerFullScreen"))
        near(box(tracks).x + tracks.width, box(bar).x + bar.width - 16, 0.5, "at the right edge")
    }

    function test_full_screen_says_what_it_does() {
        var bar = make(barComponent)
        var asked = spy(bar, "fullScreenRequested")
        var full = named(bar, "playerFullScreen")
        compare(full.icon, "fullscreen")
        compare(full.Accessible.name, "Full screen")
        mouseClick(full)
        compare(asked.count, 1)
        bar.fullScreen = true
        compare(full.icon, "fullscreen-exit")
        compare(full.Accessible.name, "Leave full screen")
    }

    function test_the_bar_says_when_the_pointer_rests_on_it() {
        var bar = make(barComponent)
        compare(bar.resting, false)
        mouseMove(bar, 500, 70)
        tryCompare(bar, "resting", true)
        mouseMove(host, 5, 5)
        tryCompare(bar, "resting", false)
    }

    // The keyboard on a control of the bar does not hold the controls: only the pointer does.
    function test_the_keyboard_on_the_bar_does_not_hold_it() {
        var bar = make(barComponent)
        compare(bar.controlsShown, true)
        var controls = ["playerPlayPause", "playerFullScreen", "playerTracks", "playerScrubber"]
        for (var i = 0; i < controls.length; ++i) {
            named(bar, controls[i]).forceActiveFocus()
            verify(bar.keyboardHere, controls[i])
            compare(bar.resting, false, controls[i])
        }
        // On the volume button the keyboard opens the panel while the controls show...
        var volume = named(bar, "playerVolume")
        var control = volume.parent
        volume.forceActiveFocus()
        tryCompare(control, "open", true)
        verify(control.wanted)
        // ...and no longer once the page says they are hidden: the panel closes and nothing holds.
        bar.controlsShown = false
        verify(!control.wanted)
        tryCompare(control, "open", false)
        compare(bar.resting, false)
        verify(volume.activeFocus)                       // the page takes the keyboard back, not the bar
        // the pointer still opens it
        mouseMove(volume, 18, 18)
        tryCompare(control, "open", true)
        verify(bar.resting)
        mouseMove(host, 5, 5)
        tryCompare(control, "open", false)
        // shown again, the keyboard on the button opens it again
        bar.controlsShown = true
        tryCompare(control, "open", true)
    }

    // The gap between the volume panel and the bar keeps the panel open, and a press in it is
    // nobody's: it does not reach the picture under the bar.
    function test_a_press_in_the_gap_under_the_volume_panel_goes_nowhere() {
        var picture = make(pictureComponent)
        var bar = make(barComponent)
        var volume = named(bar, "playerVolume")
        mouseMove(volume, 18, 18)
        tryCompare(volume.parent, "open", true)
        var panel = named(bar, "playerVolumePanel")
        waitForRendering(panel)
        var foot = box(panel).y + panel.height
        verify(box(bar).y - foot >= 8, "a gap above the bar")
        var x = box(panel).x + 26
        mouseMove(host, x, foot + 4)
        mouseClick(host, x, foot + 4)
        compare(picture.presses, 0)
        compare(picture.clicks, 0)
        compare(volume.parent.open, true)                // the press did not close it either
        // under the bar and away from it, the picture still takes its press
        mouseClick(host, 40, 40)
        compare(picture.clicks, 1)
    }

    // Only the gap under the volume panel is shielded: the scrubber above the speaker button
    // still takes its press while the panel is open, opened by the pointer or by the keyboard.
    // The pointer on the way there still keeps the panel open.
    function test_the_scrubber_above_the_speaker_takes_its_press_while_the_panel_is_open() {
        var bar = make(barComponent)
        var volume = named(bar, "playerVolume")
        var control = volume.parent
        var seeks = spy(bar, "seekRequested")
        var scrubber = named(bar, "playerScrubber")
        var x = volume.mapToItem(host, 18, 0).x
        var y = scrubber.mapToItem(host, 0, 16).y
        // closed: the press seeks
        mouseMove(host, x, y)
        mouseClick(host, x, y)
        compare(seeks.count, 1)
        mouseMove(host, 5, 5)
        tryCompare(control, "open", false)
        // opened by the pointer, which then goes straight up onto the scrubber
        mouseMove(volume, 18, 18)
        tryCompare(control, "open", true)
        mouseMove(host, x, y + 10)
        mouseMove(host, x, y)
        wait(400)
        compare(control.open, true, "the pointer on its way up keeps the panel open")
        mouseClick(host, x, y)
        compare(seeks.count, 2, "the press on the scrubber seeks while the panel is open")
        // opened by the keyboard on the speaker button
        mouseMove(host, 5, 5)
        tryCompare(control, "open", false)
        volume.forceActiveFocus()
        tryCompare(control, "open", true)
        mouseMove(host, x, y)
        mouseClick(host, x, y)
        compare(seeks.count, 3, "and while the keyboard holds it open")
    }

    // The scrubber above the speaker button still shows the pointer while the panel is open:
    // the thicker line, the thumb and the time under the pointer. The panel stays open on the
    // way from the speaker up to its slider, and the gap under it still stops a press.
    function test_the_scrubber_above_the_speaker_shows_the_pointer_while_the_panel_is_open() {
        var picture = make(pictureComponent)
        var bar = make(barComponent)
        var volume = named(bar, "playerVolume")
        var control = volume.parent
        var scrubber = named(bar, "playerScrubber")
        var x = volume.mapToItem(host, 18, 0).x
        var y = scrubber.mapToItem(host, 0, 16).y
        mouseMove(volume, 18, 18)
        tryCompare(control, "open", true)
        mouseMove(host, x, y + 10)
        mouseMove(host, x, y)
        wait(400)
        compare(control.open, true, "the pointer on the scrubber keeps the panel open")
        compare(scrubber.hovering, true, "the scrubber is hovered under the open panel")
        compare(scrubber.trackH, 6)
        verify(named(scrubber, "scrubberThumb").visible)
        verify(named(scrubber, "scrubberLabel").visible)
        near(scrubber.pointerSeconds, scrubber.secondsAt(scrubber.mapFromItem(host, x, y).x), 1, "the time under the pointer")
        // on up through the gap to the slider, the panel stays open
        var panel = named(bar, "playerVolumePanel")
        var foot = box(panel).y + panel.height
        mouseMove(host, x, foot + 4)
        wait(400)
        compare(control.open, true, "the gap keeps the panel open")
        compare(scrubber.hovering, false)
        mouseClick(host, x, foot + 4)
        compare(picture.presses, 0, "the gap still stops a press")
        mouseMove(named(bar, "playerVolumeSlider"), 26, 60)
        wait(400)
        compare(control.open, true, "the slider keeps it open")
        // away from it all, the panel closes
        mouseMove(host, x - 40, y)
        tryCompare(control, "open", false)
        compare(scrubber.hovering, true)
    }

    // The time under the pointer on the scrubber above the speaker is drawn over the open
    // volume panel, not under it. The label's glass lets a little of what is behind it through,
    // so hiding the panel may shift its pixels a shade, but never by more than that.
    function test_the_time_under_the_pointer_is_drawn_over_the_open_volume_panel() {
        var bar = make(barComponent)
        var volume = named(bar, "playerVolume")
        var control = volume.parent
        var scrubber = named(bar, "playerScrubber")
        var label = named(scrubber, "scrubberLabel")
        var x = volume.mapToItem(host, 18, 0).x
        var y = scrubber.mapToItem(host, 0, 16).y
        mouseMove(volume, 18, 18)
        tryCompare(control, "open", true)
        mouseMove(host, x, y + 10)
        mouseMove(host, x, y)
        wait(400)
        compare(control.open, true)
        var panel = named(bar, "playerVolumePanel")
        verify(label.visible)
        var l = box(label), p = box(panel)
        verify(!apart(l, p), "the label and the panel meet, so the order they are drawn in matters")
        waitForRendering(host)
        var shown = grabImage(host)
        panel.opacity = 0
        waitForRendering(host)
        var hidden = grabImage(host)
        var most = 0, total = 0
        for (var px = Math.round(l.x) + 2; px < l.x + l.w - 2; px += 2) {
            for (var py = Math.round(l.y) + 2; py < l.y + l.h - 2; py += 2) {
                total++
                var a = shown.pixel(px, py), b = hidden.pixel(px, py)
                most = Math.max(most, Math.abs(a.r - b.r), Math.abs(a.g - b.g), Math.abs(a.b - b.b))
            }
        }
        verify(total > 100)
        verify(most <= 0.2, "the panel draws over none of the label: a pixel moved by " + most)
    }

    // The keyboard on the volume slider (one Tab past the speaker button) holds the panel open
    // only while the page says the controls show; once they are hidden the panel closes and the
    // bar no longer rests, so nothing holds the controls.
    function test_the_keyboard_on_the_volume_slider_does_not_hold_it() {
        var bar = make(barComponent)
        bar.volumeMoved.connect(function(value) { bar.volume = value })   // as the page does
        var volume = named(bar, "playerVolume")
        var control = volume.parent
        volume.forceActiveFocus()
        tryCompare(control, "open", true)
        keyClick(Qt.Key_Tab)
        var slider = named(bar, "playerVolumeSlider")
        verify(slider.activeFocus, "Tab from the speaker button goes to the slider")
        keyClick(Qt.Key_Up)
        compare(bar.volume, 75)
        // while the controls show, the keyboard on the slider keeps the panel open
        wait(400)
        compare(control.open, true)
        verify(bar.resting)
        // hidden: the panel closes and the bar no longer rests
        bar.controlsShown = false
        tryCompare(control, "open", false)
        compare(bar.resting, false)
        compare(bar.volumeOpen, false)
    }

    // The bar tells the page whether its volume panel is open and where the panel's top edge
    // stands in the bar's own coordinates, so the page need not look for it or measure it.
    function test_the_bar_tells_where_its_volume_panel_stands() {
        var bar = make(barComponent)
        compare(bar.volumeOpen, false)
        var closedTop = bar.volumePanelTop
        verify(closedTop < 0, "above the bar")
        var volume = named(bar, "playerVolume")
        mouseMove(volume, 18, 18)
        tryCompare(bar, "volumeOpen", true)
        var panel = named(bar, "playerVolumePanel")
        near(bar.volumePanelTop, panel.mapToItem(bar, 0, 0).y, 0.5, "volumePanelTop")
        compare(bar.volumePanelTop, closedTop)
        verify(bar.volumePanelTop + panel.height <= -8, "the panel's foot stands clear above the bar")
        mouseMove(host, 5, 5)
        tryCompare(bar, "volumeOpen", false)
        // the page only reads them
        var refused = false
        try { bar.volumeOpen = true } catch (e) { refused = true }
        verify(refused, "volumeOpen is read-only")
        refused = false
        try { bar.volumePanelTop = 0 } catch (e) { refused = true }
        verify(refused, "volumePanelTop is read-only")
    }

    function test_a_press_on_the_bar_glass_goes_nowhere_else() {
        var bar = make(barComponent)
        var signals = ["playPauseRequested", "seekRequested", "tracksRequested", "fullScreenRequested", "muteToggled"]
        var spies = signals.map(function(n) { return spy(bar, n) })
        mouseClick(bar, 500, 70)                         // between the clock and the buttons
        for (var i = 0; i < spies.length; ++i) compare(spies[i].count, 0, signals[i])
    }

    // ---- one glass ----

    // Every glass of the bar is the one player glass: the window chrome's own tint, the
    // stronger one only under the scrubber's time label.
    function checkGlass(glass, strong, what) {
        verify(glass !== null, what)
        compare(glass.strong, strong, what)
        compare(glass.strength, strong ? 0.86 : 0.76, what)
        compare(glass.tint.r, Glasshouse.Tokens.glassChrome.r, what)
        compare(glass.tint.g, Glasshouse.Tokens.glassChrome.g, what)
        compare(glass.tint.b, Glasshouse.Tokens.glassChrome.b, what)
    }
    function test_the_bar_and_its_panels_stand_on_the_one_player_glass() {
        var bar = make(barComponent)
        var barGlass = null
        for (var i = 0; i < bar.children.length; ++i) {
            if (bar.children[i].objectName === "playerGlass") barGlass = bar.children[i]
        }
        checkGlass(barGlass, false, "the bar")
        compare(barGlass.width, bar.width)
        compare(barGlass.radius, Glasshouse.Tokens.rPanel)

        var scrubber = named(bar, "playerScrubber")
        mouseMove(scrubber, 200, 16)
        tryCompare(scrubber, "hovering", true)
        checkGlass(findChild(named(scrubber, "scrubberLabel"), "playerGlass"), true, "the time label")

        var volume = named(bar, "playerVolume")
        mouseMove(volume, 18, 18)
        tryCompare(volume.parent, "open", true)
        checkGlass(findChild(named(bar, "playerVolumePanel"), "playerGlass"), false, "the volume panel")

        var menu = make(menuComponent)
        var menuGlass = null
        for (var j = 0; j < menu.children.length; ++j) {
            if (menu.children[j].objectName === "playerGlass") menuGlass = menu.children[j]
        }
        checkGlass(menuGlass, false, "the menu")
        compare(menuGlass.radius, Glasshouse.Tokens.rGroup)
    }

    // ---- the menu ----

    function test_the_menu_ticks_the_chosen_rows_and_stays_open_on_a_press() {
        var menu = make(menuComponent)
        compare(menu.width, 240 * 2 + 8 * 3)
        compare(menu.Accessible.name, "Audio and subtitles")
        var words = ["Automatic", "English · 5.1", "English · Commentary"]
        for (var i = 0; i < 3; ++i) {
            var row = named(menu, "playerAudioRow" + i)
            compare(row.Accessible.name, words[i])
            compare(named(row, "trackTick").visible, i === 0, "audio " + i)
            compare(row.Accessible.checked, i === 0)
            var sub = named(menu, "playerSubtitleRow" + i)
            compare(named(sub, "trackTick").visible, i === 1, "subtitle " + i)
        }
        compare(named(menu, "playerSubtitleRow0").Accessible.name, "Off")

        var audio = spy(menu, "audioChosen")
        var subs = spy(menu, "subtitleChosen")
        var close = spy(menu, "closeRequested")
        mouseClick(named(menu, "playerSubtitleRow2"))
        compare(subs.count, 1)
        compare(subs.signalArguments[0][0], 2)
        compare(close.count, 0)
        verify(menu.visible)
        // the tick follows what the page says is chosen, not the press
        verify(named(named(menu, "playerSubtitleRow1"), "trackTick").visible)
        menu.subtitleIndex = 2
        verify(named(named(menu, "playerSubtitleRow2"), "trackTick").visible)
        verify(!named(named(menu, "playerSubtitleRow1"), "trackTick").visible)
        mouseClick(named(menu, "playerAudioRow1"))
        compare(audio.count, 1)
        compare(audio.signalArguments[0][0], 1)
        // a press between the rows is nobody's
        mouseClick(menu, 4, 4)
        compare(audio.count + subs.count, 2)
    }

    // The rows drawn as marked, in the whole menu, as "list:row".
    function marked(menu) {
        var out = []
        var lists = [["playerAudioRow", "audio", menu.audioCount], ["playerSubtitleRow", "subtitle", menu.subtitleCount]]
        for (var l = 0; l < lists.length; ++l) {
            for (var i = 0; i < lists[l][2]; ++i) {
                var row = findChild(menu, lists[l][0] + i)
                if (row !== null && row.visible && row.hot) out.push(lists[l][1] + ":" + i)
            }
        }
        return out
    }

    function test_the_menu_opens_with_the_mark_on_the_chosen_subtitle() {
        var menu = make(menuComponent)
        verify(menu.activeFocus, "the keyboard comes into the menu when it opens")
        compare(marked(menu), ["subtitle:1"])
        compare(menu.markedList, "subtitle")
        compare(menu.markedRow, 1)
        // nothing in the menu but the menu itself holds the keyboard, so nothing else is ringed
        compare(testWindow.activeFocusItem, menu)
        // with no chosen subtitle, the mark starts on the first row
        var other = make(menuComponent, { subtitleIndex: -1 })
        compare(marked(other), ["subtitle:0"])
    }

    function test_the_menu_opens_on_the_audio_list_when_only_that_is_shown() {
        var menu = make(menuComponent, { subtitleModel: null, audioIndex: 2 })
        compare(menu.subtitleCount, 0)
        compare(marked(menu), ["audio:2"])
    }

    // Two audio tracks and no subtitle track: the subtitle list holds only "Off", so the menu
    // can only have been opened for the audio, and the mark starts there, in both shapes.
    ListModel {
        id: offOnly
        ListElement { words: "Off" }
    }
    function test_the_menu_opens_on_the_audio_when_the_subtitles_hold_only_off() {
        var shapes = [false, true]
        for (var n = 0; n < shapes.length; ++n) {
            var what = shapes[n] ? "narrow" : "wide"
            var menu = make(menuComponent, { subtitleModel: offOnly, subtitleIndex: 0, audioIndex: 1, narrow: shapes[n] })
            compare(menu.subtitleCount, 1, what)
            compare(marked(menu), ["audio:1"], what)
            keyClick(Qt.Key_Down)
            compare(marked(menu), ["audio:2"], what + ": Down moves within the audio")
            var subs = spy(menu, "subtitleChosen")
            var audio = spy(menu, "audioChosen")
            keyClick(Qt.Key_Return)
            compare(subs.count, 0, what + ": Return does not choose Off again")
            compare(audio.signalArguments[0][0], 2, what)
            keyClick(Qt.Key_Tab)
            compare(marked(menu), ["subtitle:0"], what + ": Tab still reaches Off")
            menu.destroy()
        }
        // with no audio choice shown, the one row "Off" is where the mark starts
        var alone = make(menuComponent, { subtitleModel: offOnly, subtitleIndex: 0, showAudio: false })
        compare(marked(alone), ["subtitle:0"])
    }

    function test_the_menu_works_from_the_keyboard_and_escape_asks_to_close() {
        var menu = make(menuComponent)
        var audio = spy(menu, "audioChosen")
        var subs = spy(menu, "subtitleChosen")
        var close = spy(menu, "closeRequested")
        compare(marked(menu), ["subtitle:1"])
        // Up and Down move within the list and stop at its ends
        keyClick(Qt.Key_Down)
        compare(marked(menu), ["subtitle:2"])
        keyClick(Qt.Key_Down)
        compare(marked(menu), ["subtitle:2"])
        keyClick(Qt.Key_Up)
        keyClick(Qt.Key_Up)
        keyClick(Qt.Key_Up)
        compare(marked(menu), ["subtitle:0"])
        // Tab and Shift+Tab move between the lists, to the chosen row of the other
        keyClick(Qt.Key_Tab)
        compare(marked(menu), ["audio:0"])
        keyClick(Qt.Key_Down)
        compare(marked(menu), ["audio:1"])
        keyClick(Qt.Key_Tab)
        compare(marked(menu), ["subtitle:1"])
        keyClick(Qt.Key_Tab, Qt.ShiftModifier)
        compare(marked(menu), ["audio:0"])
        keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
        compare(marked(menu), ["subtitle:1"])
        // Left is the Audio list, Right the Subtitles list
        keyClick(Qt.Key_Left)
        compare(marked(menu), ["audio:0"])
        keyClick(Qt.Key_Left)
        compare(marked(menu), ["audio:0"])
        keyClick(Qt.Key_Right)
        compare(marked(menu), ["subtitle:1"])
        verify(menu.activeFocus, "the keyboard stays in the menu")
        // Return and Space choose the marked row; the menu stays open
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        compare(audio.count, 1)
        compare(audio.signalArguments[0][0], 1)
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Up)
        keyClick(Qt.Key_Space)
        compare(subs.count, 1)
        compare(subs.signalArguments[0][0], 0)
        keyClick(Qt.Key_Enter)
        compare(subs.count, 2)
        compare(close.count, 0)
        verify(menu.activeFocus)
        keyClick(Qt.Key_Escape)
        compare(close.count, 1)
    }

    // One marked row in the whole menu, for the pointer and the keys alike.
    function test_a_hover_moves_the_one_mark() {
        var menu = make(menuComponent)
        compare(marked(menu), ["subtitle:1"])
        mouseMove(named(menu, "playerSubtitleRow2"), 40, 16)
        tryVerify(function() { return marked(menu).join() === "subtitle:2" })
        mouseMove(named(menu, "playerAudioRow1"), 40, 16)
        tryVerify(function() { return marked(menu).join() === "audio:1" })
        // the keys go on from where the pointer left the mark
        keyClick(Qt.Key_Down)
        compare(marked(menu), ["audio:2"])
        // the pointer leaving the menu leaves the mark where it is
        mouseMove(host, 5, 5)
        wait(50)
        compare(marked(menu), ["audio:2"])
        var audio = spy(menu, "audioChosen")
        keyClick(Qt.Key_Return)
        compare(audio.signalArguments[0][0], 2)
    }

    // While the menu holds the keyboard no key goes past it to the page.
    function test_the_menu_lets_no_key_through() {
        var page = make(pageMenuComponent)
        var menu = page.menuPart
        verify(menu.activeFocus)
        var keys = [Qt.Key_Space, Qt.Key_F, Qt.Key_M, Qt.Key_A, Qt.Key_Home, Qt.Key_End, Qt.Key_PageUp,
                    Qt.Key_PageDown, Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_Tab,
                    Qt.Key_Return, Qt.Key_Escape, Qt.Key_Delete, Qt.Key_1]
        for (var i = 0; i < keys.length; ++i) {
            keyClick(keys[i])
            compare(page.keysSeen, 0, "key " + keys[i])
            verify(menu.activeFocus, "the keyboard stays in the menu after key " + keys[i])
        }
        keyClick(Qt.Key_Tab, Qt.ShiftModifier)
        compare(page.keysSeen, 0)
        verify(menu.activeFocus)
    }

    // The page's six-second reread empties the rows and fills them again: the mark stays.
    function test_a_reread_of_the_rows_keeps_the_mark() {
        var menu = make(menuComponent)
        keyClick(Qt.Key_Down)
        compare(marked(menu), ["subtitle:2"])
        var kept = []
        for (var i = 0; i < subtitleRows.count; ++i) kept.push(subtitleRows.get(i).words)
        subtitleRows.clear()
        for (var j = 0; j < kept.length; ++j) subtitleRows.append({ words: kept[j] })
        waitForRendering(menu)
        compare(marked(menu), ["subtitle:2"])
    }

    // ---- the menu's ceiling ----

    // The headings stay where they are; the rows of each list scroll under them.
    function checkScrolling(menu, what) {
        var list = named(menu, "playerSubtitleRows")
        verify(list.scrolls, what + ": the subtitles scroll")
        var heading = named(menu, "playerSubtitleHeading")
        var headingY = box(heading).y
        // the keyboard's mark is kept in view
        compare(list.contentY, 0, what)
        for (var i = 0; i < 25; ++i) keyClick(Qt.Key_Down)
        compare(marked(menu), ["subtitle:19"], what)
        var last = box(named(menu, "playerSubtitleRow19"))
        var view = box(list)
        verify(last.y >= view.y - 0.5 && last.y + last.h <= view.y + view.h + 0.5, what + ": the last row in view")
        compare(box(heading).y, headingY, what + ": the heading stays")
        for (var k = 0; k < 25; ++k) keyClick(Qt.Key_Up)
        compare(list.contentY, 0, what + ": back at the top")
        // a wheel scrolls
        mouseWheel(list, list.width / 2, list.height / 2, 0, -240)
        tryVerify(function() { return list.contentY > 0 }, 2000, what + ": the wheel")
        list.contentY = 0
        // a drag scrolls, and is no press of a row
        var subs = spy(menu, "subtitleChosen")
        var at = list.mapToItem(host, list.width / 2, list.height - 10)
        mousePress(host, at.x, at.y)
        for (var s = 1; s <= 12; ++s) mouseMove(host, at.x, at.y - s * 12, 16, Qt.LeftButton)
        mouseRelease(host, at.x, at.y - 144)
        tryVerify(function() { return list.contentY > 40 }, 2000, what + ": the drag")
        compare(subs.count, 0, what + ": the drag chose nothing")
        compare(box(heading).y, headingY, what + ": the heading stays")
    }

    function test_many_subtitles_scroll_inside_two_columns() {
        fillMany()
        var menu = make(menuComponent, { subtitleModel: manyRows, subtitleIndex: 0, maxHeight: 400 })
        verify(menu.two)
        verify(menu.height <= 400, "no taller than its ceiling: " + menu.height)
        verify(menu.height > 400 - 32, "and using the room it has: " + menu.height)
        verify(shown(menu, "playerAudioHeading"))
        verify(shown(menu, "playerSubtitleHeading"))
        // the audio list is short: it does not scroll
        verify(!named(menu, "playerAudioRows").scrolls)
        // the list stays inside the menu
        var list = named(menu, "playerSubtitleRows")
        verify(box(list).y + list.height <= box(menu).y + menu.height)
        checkScrolling(menu, "two columns")
    }

    function test_many_subtitles_scroll_inside_one_column() {
        fillMany()
        var menu = make(menuComponent, { subtitleModel: manyRows, subtitleIndex: 0, narrow: true, maxHeight: 420 })
        verify(!menu.two)
        verify(menu.height <= 420, "no taller than its ceiling: " + menu.height)
        verify(menu.height > 420 - 32, "and using the room it has: " + menu.height)
        // the three audio rows are all there, above the subtitles
        verify(!named(menu, "playerAudioRows").scrolls)
        compare(named(menu, "playerAudioRows").height, 3 * 32)
        verify(box(named(menu, "playerAudioRow2")).y < box(named(menu, "playerSubtitleHeading")).y)
        checkScrolling(menu, "one column")
        // with the audio list left out too
        var only = make(menuComponent, { subtitleModel: manyRows, subtitleIndex: 0, narrow: true, showAudio: false, maxHeight: 420 })
        verify(only.height <= 420)
        verify(named(only, "playerSubtitleRows").scrolls)
    }

    function test_many_rows_open_on_the_chosen_row_in_view() {
        fillMany()
        var menu = make(menuComponent, { subtitleModel: manyRows, subtitleIndex: 17, maxHeight: 300 })
        compare(marked(menu), ["subtitle:17"])
        var row = box(named(menu, "playerSubtitleRow17"))
        var view = box(named(menu, "playerSubtitleRows"))
        verify(row.y >= view.y - 0.5 && row.y + row.h <= view.y + view.h + 0.5, "the chosen row in view")
    }

    function test_a_reread_keeps_where_the_list_was_scrolled() {
        fillMany()
        var menu = make(menuComponent, { subtitleModel: manyRows, subtitleIndex: 0, maxHeight: 300 })
        for (var i = 0; i < 15; ++i) keyClick(Qt.Key_Down)
        var list = named(menu, "playerSubtitleRows")
        var y = list.contentY
        verify(y > 0)
        fillMany()                                       // emptied and filled again in one go
        waitForRendering(menu)
        compare(list.contentY, y)
        compare(marked(menu), ["subtitle:15"])
    }

    function test_with_no_ceiling_the_menu_is_as_tall_as_its_rows() {
        fillMany()
        var menu = make(menuComponent, { subtitleModel: manyRows, maxHeight: 0 })
        compare(menu.height, 8 * 2 + 30 + 20 * 32)
        verify(!named(menu, "playerSubtitleRows").scrolls)
        menu.maxHeight = -1
        compare(menu.height, 8 * 2 + 30 + 20 * 32)
        menu.maxHeight = 2000
        compare(menu.height, 8 * 2 + 30 + 20 * 32)
    }

    function test_the_audio_list_is_left_out_when_there_is_no_choice() {
        var menu = make(menuComponent, { showAudio: false })
        verify(findChild(menu, "playerAudioRow0") === null)
        verify(shown(menu, "playerSubtitleRow0"))
        compare(menu.width, 240 + 16)
        compare(menu.height, 8 * 2 + 30 + 3 * 32)
        menu.showAudio = true
        verify(shown(menu, "playerAudioRow2"))
    }

    // ---- the top ----

    function test_the_top_names_what_is_playing_and_its_buttons() {
        var top = make(topComponent)
        var back = spy(top, "backRequested")
        var tech = spy(top, "technicalRequested")
        compare(named(top, "playerTitle").text, "Paper Lanterns")
        compare(named(top, "playerLine").text, "S2 · E4 · The Night Market")
        compare(named(top, "playerBack").Accessible.name, "Back")
        compare(named(top, "playerInfo").Accessible.name, "Technical details")
        mouseClick(named(top, "playerBack"))
        compare(back.count, 1)
        mouseClick(named(top, "playerInfo"))
        compare(tech.count, 1)
        compare(named(top, "playerInfo").Accessible.checked, false)
        top.technicalOpen = true
        compare(named(top, "playerInfo").Accessible.checked, true)
        named(top, "playerBack").forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(back.count, 2)
        named(top, "playerInfo").forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(tech.count, 2)
        top.line = ""
        verify(!named(top, "playerLine").visible)
    }

    // ---- all together ----

    function test_accessible_names() {
        var both = make(bothComponent)
        var names = {
            playerBack: "Back", playerInfo: "Technical details", playerScrubber: "Playback position",
            playerPlayPause: "Pause", playerVolume: "Mute", playerTracks: "Audio and subtitles",
            playerFullScreen: "Full screen", playerClock: "18:20 / 48:00"
        }
        for (var n in names) compare(named(both, n).Accessible.name, names[n], n)
        compare(named(both, "playerScrubber").Accessible.role, Accessible.Slider)
        compare(named(both, "playerPlayPause").Accessible.role, Accessible.Button)
    }

    function test_tab_goes_from_left_to_right() {
        var both = make(bothComponent)
        named(both, "playerBack").forceActiveFocus()
        var order = ["playerBack", "playerInfo", "playerScrubber", "playerPlayPause", "playerVolume",
                     "playerVolumeSlider", "playerTracks", "playerFullScreen"]
        for (var i = 1; i < order.length; ++i) {
            keyClick(Qt.Key_Tab)
            var now = named(both, order[i])
            verify(now.activeFocus, order[i] + " after " + order[i - 1])
        }
        // the bar's controls from left to right
        var row = ["playerPlayPause", "playerVolume", "playerTracks", "playerFullScreen"]
        for (var j = 1; j < row.length; ++j) {
            verify(box(named(both, row[j])).x > box(named(both, row[j - 1])).x, row[j])
        }
        keyClick(Qt.Key_Tab, Qt.ShiftModifier)
        verify(named(both, "playerTracks").activeFocus)
    }

    function test_narrow_nothing_lies_over_anything_else() {
        var narrow = make(narrowComponent)
        var top = narrow.topPart, bar = narrow.barPart, menu = narrow.menuPart
        compare(menu.width, 260 + 16)
        // the menu is one column, stays inside the window, and stands clear above the bar
        verify(box(menu).x >= 0 && box(menu).x + menu.width <= 1000)
        verify(box(menu).y + menu.height <= box(bar).y)
        // the bar's controls, one beside the other
        var parts = ["playerScrubber", "playerPlayPause", "playerClock", "playerVolume", "playerTracks", "playerFullScreen"]
        for (var i = 0; i < parts.length; ++i) {
            var a = box(named(bar, parts[i]))
            verify(a.x >= box(bar).x && a.x + a.w <= box(bar).x + bar.width, parts[i] + " inside the bar")
            for (var j = i + 1; j < parts.length; ++j) {
                verify(apart(a, box(named(bar, parts[j]))), parts[i] + " and " + parts[j])
            }
        }
        // the top: the title is cut short before the info button
        var title = named(top, "playerTitle")
        verify(title.truncated)
        var heads = ["playerBack", "playerTitle", "playerLine", "playerInfo"]
        for (var k = 0; k < heads.length; ++k) {
            for (var l = k + 1; l < heads.length; ++l) {
                if (heads[k] === "playerTitle" && heads[l] === "playerLine") continue
                verify(apart(box(named(top, heads[k])), box(named(top, heads[l]))), heads[k] + " and " + heads[l])
            }
        }
        compare(box(named(top, "playerBack")).x, 16)
        compare(box(named(top, "playerInfo")).x + 36, 1000 - 16)
        verify(box(named(top, "playerTitle")).y + title.height <= box(named(top, "playerLine")).y + 1)
    }
}
