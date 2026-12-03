import QtQuick
import QtQuick.Controls
import QtTest
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/player" as Player

// What lies over the player's picture: the busy disc, "Skip intro", the next-episode card, the
// state panel, the failure panel, the technical panel and the seek notice. What matters: each
// part shows what it is given and asks with its signal once per press (pointer, Return and
// Space alike); what is not offered is not shown; the panels stay inside the window and scroll
// inside themselves, and the keyboard scrolls them; a technical row shows its plain answer and
// the server's word after it; the next-episode card's ring fills as the seconds go; every part
// stands on the one player glass; the busy disc and the notice let a click through to the
// picture; and in the places the page gives them no two parts lie over each other.
TestCase {
    id: testCase
    name: "GlasshousePlayerPanels"
    when: windowShown

    Window {
        id: testWindow
        width: 1440; height: 900
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }

    // Something under a part, standing for the picture's own click: it counts its presses.
    Component {
        id: underComponent
        Glasshouse.Btn { objectName: "under"; x: 0; y: 0; width: 600; height: 400; text: "Under" }
    }
    Component { id: busyComponent; Player.BusyDisc { x: 100; y: 100 } }
    Component { id: noticeComponent; Player.SeekNotice { x: 100; y: 100 } }
    Component { id: skipComponent; Player.SkipButton { x: 100; y: 100 } }
    Component {
        id: nextComponent
        Player.NextCard {
            x: 100; y: 100
            title: "Rain Week"; line: "S2 · E5"; status: "Plays in 8 seconds"; showCancel: true
        }
    }
    Component { id: stateComponent; Player.StatePanel { anchors.centerIn: parent } }
    Component {
        id: failureComponent
        Player.FailurePanel {
            anchors.centerIn: parent
            sentence: "This server cannot play this item with the requested settings."
        }
    }
    Component { id: techComponent; Player.TechPanel { } }

    function init() {
        testWindow.width = 1440
        testWindow.height = 900
        tryCompare(host, "width", 1440)
        testWindow.requestActivate()                     // key presses go to the window that is active
        tryCompare(testWindow, "active", true)
        mouseMove(host, 1430, 890)                       // the pointer starts away from everything
    }

    function make(component, properties, parentItem) {
        var item = createTemporaryObject(component, parentItem || host, properties || ({}))
        verify(item !== null)
        if (item.visible && item.width > 0) {
            waitForRendering(item)
        }
        return item
    }
    // How often each of the named signals of `item` has fired.
    function counted(item, names) {
        var c = {}
        names.forEach(function(name) {
            c[name] = 0
            item[name].connect(function() { c[name] += 1 })
        })
        return c
    }
    function shown(within, name) {
        var item = findChild(within, name)
        if (item === null) return false
        for (var at = item; at !== null && at !== within.parent; at = at.parent) {
            if (!at.visible) return false
        }
        return true
    }
    function all(within, name) {
        var out = []
        function walk(item) {
            if (item.objectName === name) out.push(item)
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(within)
        return out
    }
    function shownAll(within, name) {
        return all(within, name).filter(function(item) {
            for (var at = item; at !== null && at !== within.parent; at = at.parent) {
                if (!at.visible) return false
            }
            return true
        })
    }
    // Press a control three ways: a click, Return, Space.
    function pressThreeWays(control) {
        mouseClick(control)
        control.forceActiveFocus()
        verify(control.activeFocus)
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Space)
    }
    function box(item) {
        var p = item.mapToItem(host, 0, 0)
        return { x: p.x, y: p.y, w: item.width, h: item.height }
    }
    function overlaps(a, b) {
        return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h
    }
    function inside(a, w, h) {
        return a.x >= 0 && a.y >= 0 && a.x + a.w <= w && a.y + a.h <= h
    }
    function resize(w, h) {
        testWindow.width = w
        testWindow.height = h
        tryCompare(host, "width", w)
        tryCompare(host, "height", h)
    }
    // The glass a part stands on (the first one found inside it).
    function glassOf(item) {
        var found = all(item, "playerGlass")
        verify(found.length > 0, "a glass inside " + item.objectName)
        return found[0]
    }
    // The shown technical rows' parts, in order, as plain facts.
    function techRowsOf(within) {
        return shownAll(within, "techLabel").map(function(label) {
            var row = label.parent
            function first(name) {
                var parts = shownAll(row, name)
                return parts.length > 0 ? parts[0] : null
            }
            return { label: label.text, value: first("techValue"), code: first("techCode"), row: row }
        })
    }
    function longRows(count) {
        var rows = []
        for (var i = 0; i < count; ++i) {
            rows.push({ label: "Line " + (i + 1),
                        value: "A long value that says a good deal and goes on past the panel's edge, number " + (i + 1)
                               + ", /media/films/The Long Tide (2024)/The.Long.Tide.2024.2160p.mkv" })
        }
        return rows
    }

    // ---- one glass ----

    function test_every_part_stands_on_the_one_player_glass() {
        var parts = [
            { item: make(busyComponent, { text: "Starting…" }), strong: false },
            { item: make(noticeComponent, { text: "Couldn't move to 59:00." }), strong: false },
            { item: make(skipComponent), strong: false },
            { item: make(nextComponent), strong: false },
            { item: make(stateComponent, { title: "Playback stopped", sentence: "The server ended this playback." }), strong: true },
            { item: make(failureComponent), strong: true },
            { item: make(techComponent, { x: 1028, y: 100, rows: [{ label: "File", code: "8deab8bb" }] }), strong: true }
        ]
        for (var i = 0; i < parts.length; ++i) {
            var glass = glassOf(parts[i].item)
            var name = parts[i].item.objectName
            compare(glass.strong, parts[i].strong, name)
            compare(glass.strength, parts[i].strong ? 0.86 : 0.76, name)
            // the window chrome's own tint, no new colour
            compare(glass.tint.r, Glasshouse.Tokens.glassChrome.r, name)
            compare(glass.tint.g, Glasshouse.Tokens.glassChrome.g, name)
            compare(glass.tint.b, Glasshouse.Tokens.glassChrome.b, name)
            fuzzyCompare(glass.tint.a, glass.strength, 0.01, name)
            compare(glass.width, parts[i].item.objectName === "playerBusy" ? 72 : parts[i].item.width, name)
        }
    }

    // ---- the busy disc ----

    function test_busy_disc_shows_its_line_or_the_disc_alone() {
        var disc = make(busyComponent, { text: "Moving to 59:00…" })
        compare(disc.objectName, "playerBusy")
        verify(shown(disc, "playerBusyText"))
        compare(findChild(disc, "playerBusyText").text, "Moving to 59:00…")
        compare(disc.Accessible.name, "Moving to 59:00…")
        verify(findChild(disc, "playerBusySpinner").running)
        var tall = disc.height
        disc.text = ""
        waitForRendering(disc)
        verify(!shown(disc, "playerBusyText"))
        compare(disc.width, 72)
        compare(disc.height, 72)
        verify(tall > disc.height)
        compare(disc.Accessible.name, "Waiting for the picture")
    }

    function test_busy_disc_lets_a_click_through() {
        var under = make(underComponent)
        var presses = counted(under, ["clicked"])
        var disc = make(busyComponent, { text: "Starting…" })
        mouseClick(disc, disc.width / 2, 36)             // on the disc
        compare(presses.clicked, 1)
        mouseClick(findChild(disc, "playerBusyText"))     // on its words
        compare(presses.clicked, 2)
    }

    // ---- the seek notice ----

    function test_seek_notice_shows_its_line_and_hides_when_empty() {
        var notice = make(noticeComponent, { text: "" })
        compare(notice.objectName, "playerSeekNotice")
        verify(!notice.visible)
        notice.text = "Couldn't move to 59:00."
        waitForRendering(notice)
        verify(notice.visible)
        compare(findChild(notice, "playerSeekNoticeText").text, "Couldn't move to 59:00.")
        compare(notice.Accessible.name, "Couldn't move to 59:00.")
        // a quiet line: no wider than the words, and a click on it reaches the picture
        verify(notice.width < 300)
        var under = make(underComponent)
        under.z = -1
        var presses = counted(under, ["clicked"])
        mouseClick(notice)
        compare(presses.clicked, 1)
    }

    // ---- "Skip intro" ----

    function test_skip_shows_its_words_and_asks_once_per_press() {
        var skip = make(skipComponent, { text: "Skip credits" })
        compare(skip.objectName, "playerSkip")
        compare(findChild(skip, "playerSkipText").text, "Skip credits")
        compare(skip.Accessible.name, "Skip credits")
        compare(skip.Accessible.role, Accessible.Button)
        compare(skip.height, 44)
        verify(skip.activeFocusOnTab)
        var c = counted(skip, ["pressed"])
        mouseClick(skip)
        compare(c.pressed, 1)
        verify(!findChild(skip, "playerSkipFocus").visible)
        skip.forceActiveFocus()
        verify(findChild(skip, "playerSkipFocus").visible)  // it shows where the keyboard is
        keyClick(Qt.Key_Return)
        compare(c.pressed, 2)
        keyClick(Qt.Key_Space)
        compare(c.pressed, 3)
        keyClick(Qt.Key_Enter)
        compare(c.pressed, 4)
    }

    function test_skip_takes_its_press_from_what_lies_under_it() {
        var under = make(underComponent)
        var presses = counted(under, ["clicked"])
        var skip = make(skipComponent)
        var c = counted(skip, ["pressed"])
        mouseClick(skip)
        compare(c.pressed, 1)
        compare(presses.clicked, 0)
    }

    // ---- the next-episode card ----

    function test_next_card_shows_what_it_is_given() {
        var card = make(nextComponent)
        compare(card.objectName, "playerNextCard")
        compare(findChild(card, "playerNextTitle").text, "Rain Week")
        compare(findChild(card, "playerNextLine").text, "S2 · E5")
        compare(findChild(card, "playerNextStatus").text, "Plays in 8 seconds")
        compare(card.width, 360)
        compare(card.Accessible.name, "Next episode: Rain Week, S2 · E5, Plays in 8 seconds")
        compare(findChild(card, "playerNextPlay").Accessible.name, "Play now")
        compare(findChild(card, "playerNextCancel").Accessible.name, "Cancel")
        // no picture: none is built, and the words start at the card's edge
        verify(findChild(card, "playerNextArt") === null)
        verify(findChild(card, "playerNextTitle").mapToItem(card, 0, 0).x < 20)
        card.art = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNwaDgAAAKEAYEml6crAAAAAElFTkSuQmCC"
        waitForRendering(card)
        verify(shown(card, "playerNextArt"))
        verify(findChild(card, "playerNextTitle").mapToItem(card, 0, 0).x > 130)
    }

    function test_next_card_asks_once_per_press_and_hides_cancel_without_a_countdown() {
        var card = make(nextComponent)
        var c = counted(card, ["playRequested", "cancelRequested"])
        pressThreeWays(findChild(card, "playerNextPlay"))
        compare(c.playRequested, 3)
        compare(c.cancelRequested, 0)
        pressThreeWays(findChild(card, "playerNextCancel"))
        compare(c.cancelRequested, 3)
        compare(c.playRequested, 3)
        // Tab goes from "Play now" to "Cancel"
        findChild(card, "playerNextPlay").forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(findChild(card, "playerNextCancel").activeFocus)
        // no countdown: no Cancel
        card.showCancel = false
        card.status = "Autoplay is off"
        waitForRendering(card)
        verify(!shown(card, "playerNextCancel"))
        compare(findChild(card, "playerNextStatus").text, "Autoplay is off")
        // nothing to play: "Play now" takes no press
        card.canPlay = false
        waitForRendering(card)
        mouseClick(findChild(card, "playerNextPlay"))
        compare(c.playRequested, 3)
    }

    // The second button's words are the page's: "Cancel" unless told, "Hide" when no countdown
    // runs. It is the same button and the same signal either way.
    function test_next_card_second_button_takes_the_page_words() {
        var card = make(nextComponent)
        var c = counted(card, ["playRequested", "cancelRequested"])
        var second = findChild(card, "playerNextCancel")
        compare(card.cancelText, "Cancel")
        compare(second.text, "Cancel")
        compare(second.Accessible.name, "Cancel")
        card.cancelText = "Hide"
        card.status = "Autoplay is off"
        waitForRendering(card)
        verify(shown(card, "playerNextCancel"))
        compare(findChild(card, "playerNextCancel"), second)
        compare(second.text, "Hide")
        compare(second.Accessible.name, "Hide")
        // the words still stand clear of the buttons
        var status = findChild(card, "playerNextStatus")
        verify(status.mapToItem(card, 0, 0).x + status.width <= findChild(card, "playerNextPlay").mapToItem(card, 0, 0).x)
        pressThreeWays(second)
        compare(c.cancelRequested, 3)
        compare(c.playRequested, 0)
        card.showCancel = false
        waitForRendering(card)
        verify(!shown(card, "playerNextCancel"))
    }

    // The words under the title are bright only while a countdown runs; with none they are in
    // the quieter colour, whether or not the second button shows.
    function test_next_card_status_is_bright_only_while_counting() {
        var card = make(nextComponent, { countdown: 8, countdownFrom: 10 })
        var status = findChild(card, "playerNextStatus")
        compare(String(status.color), String(Glasshouse.Tokens.text))
        card.countdown = 0
        compare(String(status.color), String(Glasshouse.Tokens.text), "the last second still counts")
        card.countdown = -1
        card.status = "Autoplay is off"
        card.cancelText = "Hide"
        verify(card.showCancel)
        compare(String(status.color), String(Glasshouse.Tokens.text2), "Autoplay is off")
        card.status = "Stopped after 3 episodes in a row"
        compare(String(status.color), String(Glasshouse.Tokens.text2), "stopped after a run")
        card.showCancel = false
        compare(String(status.color), String(Glasshouse.Tokens.text2), "with no second button")
    }

    function test_next_card_ring_fills_as_the_seconds_go() {
        var card = make(nextComponent, { countdown: 5, countdownFrom: 10 })
        var ring = findChild(card, "playerNextRing")
        verify(ring !== null)
        verify(shown(card, "playerNextRing"))
        fuzzyCompare(ring.value, 0.5, 0.001)               // 5 of 10: half
        compare(ring.size, 22)
        // the words stand after the ring, clear of it
        var status = findChild(card, "playerNextStatus")
        verify(status.mapToItem(card, 0, 0).x >= ring.mapToItem(card, 0, 0).x + ring.width + 8 - 0.5)
        verify(status.mapToItem(card, 0, 0).x + status.width <= findChild(card, "playerNextPlay").mapToItem(card, 0, 0).x)
        card.countdown = 8
        fuzzyCompare(ring.value, 0.2, 0.001)               // as drawn: 8 seconds left of 10, a fifth filled
        card.countdown = 10
        fuzzyCompare(ring.value, 0, 0.001)                 // empty at the start
        card.countdown = 0
        fuzzyCompare(ring.value, 1, 0.001)                 // full when it plays
        card.countdown = 12                                // a count above its start stays empty
        fuzzyCompare(ring.value, 0, 0.001)
        // no count: no ring, and the words start at the edge again
        card.countdown = -1
        waitForRendering(card)
        verify(!shown(card, "playerNextRing"))
        compare(status.mapToItem(card, 0, 0).x, findChild(card, "playerNextTitle").mapToItem(card, 0, 0).x)
        // a count with no start: no ring either
        card.countdown = 5
        card.countdownFrom = -1
        waitForRendering(card)
        verify(!shown(card, "playerNextRing"))
        card.countdownFrom = 0
        verify(!shown(card, "playerNextRing"))
    }

    function test_next_card_has_no_ring_unless_told() {
        var card = make(nextComponent)
        compare(card.countdown, -1)
        compare(card.countdownFrom, -1)
        verify(!shown(card, "playerNextRing"))
        verify(!card.counting)
    }

    function test_next_card_keeps_a_press_on_its_body() {
        var under = make(underComponent)
        var presses = counted(under, ["clicked"])
        var card = make(nextComponent)
        mouseClick(findChild(card, "playerNextTitle"))
        mouseClick(card, 8, 8)
        compare(presses.clicked, 0)
    }

    // ---- the state panel ----

    function test_state_panel_finished_shows_the_title_and_back() {
        var panel = make(stateComponent, { title: "Finished" })
        compare(panel.objectName, "playerStatePanel")
        verify(panel.plain)
        compare(findChild(panel, "playerStateTitle").text, "Finished")
        verify(shown(panel, "playerStateTitle"))
        verify(!shown(panel, "playerStateAgain"))
        verify(!shown(panel, "playerStateSign"))
        var back = findChild(panel, "playerStateBack")
        verify(shown(panel, "playerStateBack"))
        compare(back.Accessible.name, "Back")
        tryVerify(function() { return back.activeFocus })     // the keyboard starts on Back
        var c = counted(panel, ["backRequested", "againRequested"])
        keyClick(Qt.Key_Return)
        compare(c.backRequested, 1)
        keyClick(Qt.Key_Space)
        compare(c.backRequested, 2)
        mouseClick(back)
        compare(c.backRequested, 3)
        compare(c.againRequested, 0)
    }

    function test_state_panel_stopped_shows_its_sentence_and_back() {
        var panel = make(stateComponent, { title: "Playback stopped", sentence: "The server ended this playback." })
        verify(!panel.plain)
        compare(findChild(panel, "playerStateTitle").text, "Playback stopped")
        compare(findChild(panel, "playerStateSentence").text, "The server ended this playback.")
        verify(shown(panel, "playerStateSentence"))
        verify(!shown(panel, "playerStateAgain"))
        verify(!shown(panel, "playerStateSign"))             // calm: nothing went wrong on this side
        var back = findChild(panel, "playerStateBack")
        verify(shown(panel, "playerStateBack"))
        compare(back.variant, "primary")
        tryVerify(function() { return back.activeFocus })
        compare(panel.Accessible.name, "Playback stopped The server ended this playback.")
        var c = counted(panel, ["backRequested"])
        mouseClick(back)
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Space)
        compare(c.backRequested, 3)
    }

    function test_state_panel_no_answer_starts_on_try_again() {
        var panel = make(stateComponent, { title: "No answer came from the server.", againText: "Try again" })
        var again = findChild(panel, "playerStateAgain")
        var back = findChild(panel, "playerStateBack")
        verify(shown(panel, "playerStateAgain"))
        verify(shown(panel, "playerStateSign"))              // the orange "needs you" sign
        verify(!shown(panel, "playerStateSentence"))
        compare(again.Accessible.name, "Try again")
        compare(back.variant, "secondary")
        tryVerify(function() { return again.activeFocus })   // the keyboard starts on the first button
        var c = counted(panel, ["againRequested", "backRequested"])
        keyClick(Qt.Key_Return)
        compare(c.againRequested, 1)
        keyClick(Qt.Key_Tab)
        verify(back.activeFocus)
        keyClick(Qt.Key_Space)
        compare(c.backRequested, 1)
        mouseClick(again)
        compare(c.againRequested, 2)
        mouseClick(back)
        compare(c.backRequested, 2)
        // the offer goes: the keyboard moves to Back
        panel.againText = ""
        panel.sentence = "The server ended this playback."
        tryVerify(function() { return findChild(panel, "playerStateBack").activeFocus })
        verify(!shown(panel, "playerStateAgain"))
    }

    // The first button holds the keyboard from the start, but its ring is drawn only once a key
    // was used on the panel: nobody used the keyboard to get there.
    function test_state_panel_rings_its_button_only_after_a_key() {
        var panel = make(stateComponent, { title: "No answer came from the server.", againText: "Try again" })
        var again = findChild(panel, "playerStateAgain")
        var back = findChild(panel, "playerStateBack")
        tryVerify(function() { return again.activeFocus })
        compare(panel.showFocus, false)
        compare(again.focused, false)                      // Btn draws its ring on `focused`
        var c = counted(panel, ["againRequested", "backRequested"])
        keyClick(Qt.Key_Return)                            // Return works at once
        compare(c.againRequested, 1)
        keyClick(Qt.Key_Space)
        compare(c.againRequested, 2)
        keyClick(Qt.Key_Tab)                               // a key that moves: now the ring shows
        verify(back.activeFocus)
        compare(panel.showFocus, true)
        compare(back.focused, true)
        compare(again.focused, false)
        keyClick(Qt.Key_Tab, Qt.ShiftModifier)
        verify(again.activeFocus)
        compare(again.focused, true)

        // the plain "Finished": no ring on Back until a key
        var plain = make(stateComponent, { title: "Finished" })
        var endBack = findChild(plain, "playerStateBack")
        tryVerify(function() { return endBack.activeFocus })
        compare(endBack.focused, false)
        keyClick(Qt.Key_Down)
        compare(plain.showFocus, true)
        compare(endBack.focused, true)

        // "Playback stopped": the same
        var stopped = make(stateComponent, { title: "Playback stopped", sentence: "The server ended this playback." })
        var stoppedBack = findChild(stopped, "playerStateBack")
        tryVerify(function() { return stoppedBack.activeFocus })
        compare(stoppedBack.focused, false)
        // a press with the pointer is no key: still no ring
        mouseClick(stoppedBack)
        compare(stoppedBack.focused, false)
        keyClick(Qt.Key_Right)
        compare(stoppedBack.focused, true)
    }

    function test_state_panel_keeps_a_press_on_its_body() {
        var under = make(underComponent, { width: 1440, height: 900 })
        var presses = counted(under, ["clicked"])
        var panel = make(stateComponent, { title: "Playback stopped", sentence: "The server ended this playback." })
        mouseClick(panel, 10, 10)
        compare(presses.clicked, 0)
    }

    // ---- the failure panel ----

    function test_failure_panel_shows_its_words_and_only_what_is_offered() {
        var panel = make(failureComponent)
        compare(panel.objectName, "playerFailure")
        compare(findChild(panel, "playerFailureTitle").text, "This can't play right now")
        compare(findChild(panel, "playerFailureSentence").text, "This server cannot play this item with the requested settings.")
        compare(panel.width, 520)
        verify(shown(panel, "playerRetry"))
        verify(shown(panel, "playerFailureClose"))
        verify(shown(panel, "playerFailureDetails"))
        verify(!shown(panel, "playerRetryFrom"))             // nothing had played
        verify(!shown(panel, "playerRetryLower"))            // not offered
        verify(!shown(panel, "playerFailureRows"))           // folded
        verify(!shown(panel, "playerFailureCopy"))
        compare(findChild(panel, "playerRetry").Accessible.name, "Try again")
        compare(findChild(panel, "playerFailureClose").Accessible.name, "Close")
        compare(findChild(panel, "playerFailureDetails").Accessible.name, "Technical details")
        compare(panel.Accessible.name, "This can't play right now This server cannot play this item with the requested settings.")
        panel.retryFromText = "Try again from 1:12:40"
        panel.lowerOffered = true
        waitForRendering(panel)
        verify(shown(panel, "playerRetryFrom"))
        compare(findChild(panel, "playerRetryFrom").text, "Try again from 1:12:40")
        compare(findChild(panel, "playerRetryFrom").Accessible.name, "Try again from 1:12:40")
        verify(shown(panel, "playerRetryLower"))
        compare(findChild(panel, "playerRetryLower").Accessible.name, "Try a lower quality")
    }

    function test_failure_panel_asks_once_per_press() {
        var panel = make(failureComponent, { retryFromText: "Try again from 1:12:40", lowerOffered: true,
                                             rows: [{ label: "Why", value: "transcode_capacity_exhausted" }] })
        var c = counted(panel, ["retryRequested", "retryFromRequested", "lowerRequested", "closeRequested", "copyRequested"])
        pressThreeWays(findChild(panel, "playerRetry"))
        compare(c.retryRequested, 3)
        pressThreeWays(findChild(panel, "playerRetryFrom"))
        compare(c.retryFromRequested, 3)
        pressThreeWays(findChild(panel, "playerRetryLower"))
        compare(c.lowerRequested, 3)
        pressThreeWays(findChild(panel, "playerFailureClose"))
        compare(c.closeRequested, 3)
        compare(c.retryRequested, 3)
        compare(c.copyRequested, 0)
        mouseClick(findChild(panel, "playerFailureDetails"))
        verify(shown(panel, "playerFailureCopy"))
        waitForRendering(panel)
        pressThreeWays(findChild(panel, "playerFailureCopy"))
        compare(c.copyRequested, 3)
        compare(c.retryRequested + c.retryFromRequested + c.lowerRequested + c.closeRequested, 12)
    }

    function test_failure_copy_says_copied_while_the_page_says_so() {
        var panel = make(failureComponent, { rows: [{ label: "File", code: "8deab8bb" }] })
        compare(panel.copied, false)
        mouseClick(findChild(panel, "playerFailureDetails"))
        waitForRendering(panel)
        var copy = findChild(panel, "playerFailureCopy")
        verify(shown(panel, "playerFailureCopy"))
        compare(copy.text, "Copy")
        compare(copy.Accessible.name, "Copy")
        var wide = copy.width
        var c = counted(panel, ["copyRequested"])
        mouseClick(copy)
        compare(c.copyRequested, 1)
        compare(copy.text, "Copy")                          // the panel never says it by itself
        panel.copied = true
        waitForRendering(panel)
        compare(copy.text, "Copied")
        compare(copy.Accessible.name, "Copied")
        verify(copy.done)
        compare(copy.width, wide)                            // the same width: nothing moves
        panel.copied = false
        compare(copy.text, "Copy")
        verify(!copy.done)
    }

    function test_failure_details_fold_open_and_closed() {
        var rows = [{ label: "How it plays", value: "Original quality", code: "direct_play · direct_file" },
                    { label: "Why the server chose this", code: "transcode_capacity_exhausted", group: "What went wrong" }]
        var panel = make(failureComponent, { rows: rows })
        var folded = panel.height
        var fold = findChild(panel, "playerFailureDetails")
        mouseClick(fold)
        verify(panel.detailsOpen)
        waitForRendering(panel)
        verify(shown(panel, "playerFailureRows"))
        compare(shownAll(panel, "techLabel").length, 2)
        var shownRows = techRowsOf(panel)
        compare(shownRows[0].value.text, "Original quality")
        compare(shownRows[0].code.text, "direct_play · direct_file")
        compare(shownRows[1].label, "Why the server chose this")
        compare(shownRows[1].value, null)                    // a code alone
        compare(shownRows[1].code.text, "transcode_capacity_exhausted")
        verify(shownRows[1].code.font.family !== Glasshouse.Tokens.fontFamily)
        compare(shownAll(panel, "techGroup").length, 1)
        compare(shownAll(panel, "techGroup")[0].text, "What went wrong")
        verify(panel.height > folded)
        mouseClick(fold)
        verify(!panel.detailsOpen)
        waitForRendering(panel)
        verify(!shown(panel, "playerFailureRows"))
        compare(all(panel, "techLabel").length, 0)           // the rows are built only while unfolded
        compare(panel.height, folded)
        // the keyboard folds it too, and shows where it is
        fold.forceActiveFocus()
        verify(findChild(panel, "playerFailureDetailsFocus").visible)
        keyClick(Qt.Key_Return)
        verify(panel.detailsOpen)
        keyClick(Qt.Key_Space)
        verify(!panel.detailsOpen)
        keyClick(Qt.Key_Enter)
        verify(panel.detailsOpen)
    }

    function test_failure_panel_stays_inside_a_small_window() {
        resize(1000, 720)
        var panel = make(failureComponent, { retryFromText: "Try again from 1:12:40", lowerOffered: true, rows: longRows(20) })
        mouseClick(findChild(panel, "playerFailureDetails"))
        waitForRendering(panel)
        var p = box(panel)
        verify(inside(p, 1000, 720), JSON.stringify(p))
        verify(panel.height <= 720 - 64)
        compare(panel.width, 520)
        var rows = findChild(panel, "playerFailureRows")
        verify(rows.scrolls)
        verify(rows.contentHeight > rows.height)
        // the buttons and Copy stay in sight while the rows scroll
        verify(inside(box(findChild(panel, "playerFailureCopy")), 1000, 720))
        verify(inside(box(findChild(panel, "playerRetry")), 1000, 720))
        compare(rows.contentY, 0)
        mouseWheel(rows, rows.width / 2, rows.height / 2, 0, -360)
        tryVerify(function() { return rows.contentY > 0 })
        // a narrower window still keeps it inside
        resize(480, 720)
        waitForRendering(panel)
        verify(inside(box(panel), 480, 720))
        compare(panel.width, 480 - 64)
    }

    // ---- the technical panel ----

    function test_tech_panel_shows_its_rows_and_groups() {
        var rows = [
            { label: "How it plays", value: "Original quality · direct_play · direct_file", group: "This playback" },
            { label: "Picture quality", value: "Original", group: "This playback" },
            { label: "Server checks", value: "support ok", group: "After the failure" },
            { label: "Server log", value: "first line\nsecond line\nthird line", group: "After the failure" }
        ]
        var tech = make(techComponent, { x: 1440 - 32 - 380, y: 100, rows: rows })
        compare(tech.objectName, "playerTech")
        compare(tech.width, 380)
        var labels = shownAll(tech, "techLabel")
        compare(labels.length, 4)
        compare(labels[0].text, "How it plays")
        compare(labels[3].text, "Server log")
        var values = shownAll(tech, "techValue")
        compare(values[0].text, "Original quality · direct_play · direct_file")
        compare(values[2].text, "support ok")
        // a heading where the group changes, and only there
        var groups = shownAll(tech, "techGroup")
        compare(groups.length, 2)
        compare(groups[0].text, "This playback")
        compare(groups[1].text, "After the failure")
        // a log in a fixed-width face, every line of it
        var log = values[3]
        verify(log.lineCount >= 3)
        verify(log.font.family !== values[0].font.family)
        compare(values[0].font.family, Glasshouse.Tokens.fontFamily)
        // rows without a group have no heading
        tech.rows = [{ label: "File", value: "8deab8bb" }, { label: "Playback state", value: "active" }]
        waitForRendering(tech)
        compare(shownAll(tech, "techGroup").length, 0)
        compare(shownAll(tech, "techLabel").length, 2)
        compare(tech.Accessible.name, "Technical details")
    }

    function test_tech_panel_shows_the_server_word_after_the_plain_answer() {
        var rows = [
            { label: "How it plays", value: "Original quality", code: "direct_play · direct_file", group: "" },
            { label: "Picture quality", value: "Original", code: "", group: "" },
            { label: "File", value: "", code: "8deab8bb-e5cf-5907-aefe-ab1d2b261eee", group: "" }
        ]
        var tech = make(techComponent, { x: 1440 - 32 - 380, y: 100, rows: rows })
        var shownRows = techRowsOf(tech)
        compare(shownRows.length, 3)
        // the plain answer in the ordinary face, then the server's word after it, fixed-width
        var value = shownRows[0].value, code = shownRows[0].code
        compare(value.text, "Original quality")
        compare(value.font.family, Glasshouse.Tokens.fontFamily)
        compare(value.font.pixelSize, Glasshouse.Tokens.fsControl)
        compare(code.text, "direct_play · direct_file")
        verify(code.font.family !== Glasshouse.Tokens.fontFamily)
        compare(code.font.pixelSize, Glasshouse.Tokens.fsSmall)
        var v = value.mapToItem(tech, 0, 0), k = code.mapToItem(tech, 0, 0)
        verify(k.x >= v.x + value.width, "the code comes after the value")
        verify(Math.abs(k.y - v.y) < 4, "on the same line")
        compare(String(code.color), String(Glasshouse.Tokens.text2))   // quieter beside the plain answer
        compare(shownRows[0].row.Accessible.name, "How it plays: Original quality, direct_play · direct_file")
        // a value alone: no code
        compare(shownRows[1].value.text, "Original")
        compare(shownRows[1].code, null)
        // a code alone: no value, the code in full strength
        compare(shownRows[2].value, null)
        compare(shownRows[2].code.text, "8deab8bb-e5cf-5907-aefe-ab1d2b261eee")
        verify(shownRows[2].code.font.family !== Glasshouse.Tokens.fontFamily)
        compare(String(shownRows[2].code.color), String(Glasshouse.Tokens.text))
        compare(shownRows[2].row.Accessible.name, "File: 8deab8bb-e5cf-5907-aefe-ab1d2b261eee")
        // the code sits where the value would: right under the label
        var label = shownAll(tech, "techLabel")[2]
        verify(Math.abs(shownRows[2].code.mapToItem(tech, 0, 0).x - label.mapToItem(tech, 0, 0).x) < 0.5)
    }

    function test_tech_panel_wraps_long_values_inside_itself() {
        var path = "/media/films/The Long Tide (2024)/The.Long.Tide.2024.2160p.UHD.BluRay.HDR10.DTS-HD.MA.5.1-GROUPNAME.mkv"
        var tech = make(techComponent, { x: 1028, y: 100, rows: [{ label: "File", value: path },
                                                                  { label: "Why", value: "direct_play_all_capabilities_satisfied_with_a_very_long_reason_word" },
                                                                  { label: "Why", value: "Original quality", code: "direct_play_all_capabilities_satisfied_with_a_very_long_reason_word" }] })
        var values = shownAll(tech, "techValue")
        verify(values[0].lineCount > 1)
        verify(values[1].lineCount > 1)                     // one long word breaks anywhere
        values.push(shownAll(tech, "techCode")[0])          // a long code too, after its value
        verify(values[3].lineCount > 1)
        for (var i = 0; i < values.length; ++i) {
            var b = values[i].mapToItem(tech, 0, 0)
            verify(b.x + values[i].contentWidth <= tech.width - 20 + 0.5, "value " + i + " stays inside")
        }
    }

    function test_tech_panel_scrolls_when_long_and_stays_inside_its_room() {
        resize(1000, 720)
        // as the page places it in a narrow window: at the right, under the top, clear of the bar
        var tech = make(techComponent, { x: 1000 - 16 - 320, y: 100, width: 320, room: 720 - 124 - 16 - 100,
                                         rows: longRows(30) })
        verify(tech.height <= 720 - 124 - 16 - 100)
        verify(inside(box(tech), 1000, 720))
        var scroller = findChild(tech, "playerTechRows")
        verify(scroller.scrolls)
        verify(findChild(tech, "playerTechScrollBar").visible)
        // Copy and the close button stay in sight
        verify(inside(box(findChild(tech, "playerTechCopy")), 1000, 720 - 124 - 16))
        verify(box(findChild(tech, "playerTechCopy")).y + 32 <= box(tech).y + tech.height)
        compare(scroller.contentY, 0)
        mouseWheel(scroller, scroller.width / 2, scroller.height / 2, 0, -480)
        tryVerify(function() { return scroller.contentY > 0 })
        // short: it is as tall as what it holds, with no scroll bar
        tech.rows = [{ label: "File", value: "8deab8bb" }]
        waitForRendering(tech)
        verify(!scroller.scrolls)
        verify(tech.height < 300)
        // by default it keeps 24 clear of the bottom of what holds it
        var free = make(techComponent, { x: 0, y: 100, rows: longRows(30) })
        compare(free.height, 720 - 100 - 24)
    }

    // Up, Down, Page Up and Page Down move a list that has the keyboard, and never past its ends.
    function checkKeyScrolling(list, ring) {
        verify(list.scrolls)
        verify(list.activeFocus)
        verify(ring.visible, "it shows where the keyboard is")
        compare(list.contentY, 0)
        keyClick(Qt.Key_Down)
        compare(list.contentY, 40)
        keyClick(Qt.Key_Down)
        compare(list.contentY, 80)
        keyClick(Qt.Key_Up)
        compare(list.contentY, 40)
        keyClick(Qt.Key_PageDown)
        var page = list.height - 40
        compare(list.contentY, 40 + page)
        keyClick(Qt.Key_PageUp)
        compare(list.contentY, 40)
        keyClick(Qt.Key_PageUp)
        compare(list.contentY, 0)                           // not past the top
        keyClick(Qt.Key_Up)
        compare(list.contentY, 0)
        for (var i = 0; i < 60; ++i) keyClick(Qt.Key_PageDown)
        compare(list.contentY, list.contentHeight - list.height)   // not past the end
        keyClick(Qt.Key_Down)
        compare(list.contentY, list.contentHeight - list.height)
    }

    function test_tech_panel_rows_scroll_from_the_keyboard() {
        resize(1000, 720)
        var tech = make(techComponent, { x: 1000 - 16 - 320, y: 100, width: 320, room: 720 - 124 - 16 - 100,
                                         rows: longRows(30) })
        var list = findChild(tech, "playerTechRows")
        var ring = findChild(tech, "playerTechRowsFocus")
        verify(list.activeFocusOnTab)
        verify(!ring.visible)
        // in Tab order: the close button, the rows, Copy
        findChild(tech, "playerTechClose").forceActiveFocus()
        keyClick(Qt.Key_Tab)
        checkKeyScrolling(list, ring)
        compare(list.Accessible.role, Accessible.List)
        keyClick(Qt.Key_Tab)
        verify(findChild(tech, "playerTechCopy").activeFocus)
        verify(!ring.visible)
        keyClick(Qt.Key_Backtab)
        verify(list.activeFocus)
    }

    function test_failure_rows_scroll_from_the_keyboard() {
        resize(1000, 720)
        var panel = make(failureComponent, { rows: longRows(20) })
        var fold = findChild(panel, "playerFailureDetails")
        fold.forceActiveFocus()
        keyClick(Qt.Key_Return)
        verify(panel.detailsOpen)
        waitForRendering(panel)
        var list = findChild(panel, "playerFailureRows")
        var ring = findChild(panel, "playerFailureRowsFocus")
        verify(!ring.visible)
        // in Tab order: the fold, the rows, Copy
        keyClick(Qt.Key_Tab)
        checkKeyScrolling(list, ring)
        keyClick(Qt.Key_Tab)
        verify(findChild(panel, "playerFailureCopy").activeFocus)
        // folded, the rows take no Tab
        fold.forceActiveFocus()
        keyClick(Qt.Key_Space)
        verify(!panel.detailsOpen)
        keyClick(Qt.Key_Tab)
        verify(!list.activeFocus)
    }

    function test_tech_panel_copy_and_close_ask_once_per_press() {
        var tech = make(techComponent, { x: 1028, y: 100, rows: [{ label: "File", value: "8deab8bb" }] })
        var c = counted(tech, ["copyRequested", "closeRequested"])
        var copy = findChild(tech, "playerTechCopy")
        var close = findChild(tech, "playerTechClose")
        compare(copy.text, "Copy")
        compare(copy.Accessible.name, "Copy")
        compare(close.Accessible.name, "Close technical details")
        verify(close.activeFocusOnTab)
        pressThreeWays(copy)
        compare(c.copyRequested, 3)
        compare(c.closeRequested, 0)
        pressThreeWays(close)
        compare(c.closeRequested, 3)
        compare(c.copyRequested, 3)
        // the page says it copied: the button says so, and keeps its width
        var wide = copy.width
        tech.copied = true
        waitForRendering(tech)
        compare(copy.text, "Copied")
        compare(copy.Accessible.name, "Copied")
        compare(copy.width, wide)
        tech.copied = false
        compare(copy.text, "Copy")
    }

    function test_tech_panel_keeps_a_press_on_its_body() {
        var under = make(underComponent, { width: 1440, height: 900 })
        var presses = counted(under, ["clicked"])
        var tech = make(techComponent, { x: 100, y: 100, rows: longRows(3) })
        mouseClick(tech, 10, 10)
        mouseClick(shownAll(tech, "techLabel")[0])
        compare(presses.clicked, 0)
    }

    // ---- where the page puts them: never one over another ----

    Component {
        id: stageComponent
        Item {
            id: stage
            anchors.fill: parent
            property bool chrome: true
            readonly property bool narrow: width < 1100
            readonly property int side: narrow ? 16 : 32
            readonly property int barW: Math.min(width - side * 2, 1120)
            readonly property int barX: Math.round((width - barW) / 2)
            readonly property int barY: height - 24 - 100
            readonly property int rightEdge: barX + barW
            readonly property real bottomBase: chrome ? barY - 16 : height - 24
            property alias bar: bar
            property alias skip: skip
            property alias next: next
            property alias busy: busy
            property alias notice: notice
            property alias tech: tech
            // the bar's place (not a part of this file)
            Item { id: bar; visible: stage.chrome; x: stage.barX; y: stage.barY; width: stage.barW; height: 100 }
            Player.BusyDisc { id: busy; anchors.centerIn: parent; text: "Moving to 59:00…" }
            Player.SeekNotice { id: notice; x: stage.barX; y: stage.barY - 16 - height; text: "Couldn't move to 59:00." }
            Player.SkipButton { id: skip; text: "Skip credits"; x: stage.rightEdge - width; y: stage.bottomBase - height }
            Player.NextCard {
                id: next
                width: stage.narrow ? 320 : 360
                x: stage.rightEdge - width; y: skip.y - 12 - height
                title: "Rain Week"; line: "S2 · E5"; status: "Plays in 8 seconds"; showCancel: true
            }
            Player.TechPanel {
                id: tech
                width: stage.narrow ? 320 : 380
                x: stage.width - stage.side - width; y: 28 + 16 + 40 + 16
                room: stage.barY - 16 - y
                rows: testCase.longRows(30)
            }
        }
    }

    function checkStage(w, h) {
        resize(w, h)
        var stage = make(stageComponent)
        waitForRendering(stage)
        for (var round = 0; round < 2; ++round) {
            stage.chrome = round === 0
            waitForRendering(stage)
            var where = w + " by " + h + (stage.chrome ? ", controls shown" : ", controls hidden")
            var skip = box(stage.skip), next = box(stage.next), busy = box(stage.busy)
            var notice = box(stage.notice), bar = box(stage.bar), tech = box(stage.tech)
            var parts = { skip: skip, next: next, busy: busy, notice: notice }
            if (stage.chrome) parts.bar = bar
            var names = Object.keys(parts)
            for (var i = 0; i < names.length; ++i) {
                verify(inside(parts[names[i]], w, h), names[i] + " inside the window at " + where)
                for (var j = i + 1; j < names.length; ++j) {
                    verify(!overlaps(parts[names[i]], parts[names[j]]), names[i] + " and " + names[j] + " apart at " + where)
                }
            }
            // The technical panel opens over the picture; the next-episode card and "Skip" are
            // the page's to keep apart from it (the drawings never show them together).
            verify(inside(tech, w, h), "tech inside the window at " + where)
            verify(!overlaps(tech, busy), "tech and busy apart at " + where)
            verify(!overlaps(tech, notice), "tech and notice apart at " + where)
            verify(!overlaps(tech, bar), "tech and bar apart at " + where)
        }
    }

    function test_parts_never_overlap_in_a_full_window() {
        checkStage(1440, 900)
    }

    function test_parts_never_overlap_in_a_narrow_window() {
        checkStage(1000, 720)
    }

    // ---- the top without its info button ----

    Component { id: topComponent; Player.PlayerTop { x: 0; y: 16; width: 1440; title: "Evening match"; line: "Until 7:20 PM" } }

    // A player that puts "Technical details" elsewhere hides the top's info button; the title's
    // column then reaches the top's right side.
    function test_player_top_without_info() {
        var top = make(topComponent)
        verify(shown(top, "playerInfo"), "the info button shows by default")
        var column = findChild(top, "playerTitle").parent
        compare(column.x + column.width, findChild(top, "playerInfo").x - 24)
        var bare = make(topComponent, { showInfo: false })
        verify(!shown(bare, "playerInfo"), "no info button")
        var bareColumn = findChild(bare, "playerTitle").parent
        compare(bareColumn.x + bareColumn.width, bare.width - bare.side)
        bare.narrow = true
        compare(bareColumn.x + bareColumn.width, bare.width - bare.side)
        compare(bare.side, 16)
    }
}
