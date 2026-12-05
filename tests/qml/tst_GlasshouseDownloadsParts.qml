import QtQuick
import QtQuick.Controls
import QtTest
import "../../src/qml/glasshouse" as Glasshouse
import "support" as Support

// The shared parts of the Downloads page: a download's row, its state pill and the protection
// card. What matters: a row shows what the store gives it and builds nothing its state does not
// show, each control in it takes its own press, a busy control takes no press at all, the
// keyboard does what the pointer does, and the parts of an opened row sit under it.
TestCase {
    id: testCase
    name: "GlasshouseDownloadsParts"
    when: windowShown
    // The tests' own picture: a file of the tests, so that no test leans on the app's resources.
    readonly property string standInPicture: Qt.resolvedUrl("support/stand-in-picture.svg")

    Support.DownloadsClient { id: apiClient }

    Window {
        id: testWindow
        width: 1200; height: 700
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // A row as the store gives it while it downloads (the sample server's "Saltwater Kings").
    Component {
        id: rowComponent
        Glasshouse.DownloadRow {
            x: 20; y: 40; width: 1144
            title: "Saltwater Kings"; subWords: "Season 1 · 8 episodes"; kind: "tv"
            pill: "downloading"; pillWords: "Downloading"
            sentence: "6 min left"; progress: 0.465; percentWords: "46%"
            sizeWords: "9.1 of 14.7 GB"; speedWords: "11.2 MB/s"
            canOpen: true
            menu: [{ id: "open_show", text: "Open the title" },
                   { id: "cancel_acquisition_downloads", text: "Stop downloading…", destructive: true }]
        }
    }
    // Two rows one under the other, with a button after them, as in the list.
    Component {
        id: twoRowsComponent
        Item {
            x: 20; y: 20; width: 1144; height: 400
            property alias first: first
            property alias second: second
            property alias after: after
            Glasshouse.DownloadRow {
                id: first
                width: parent.width
                title: "Iron Meadow"; subWords: "Movie · 2017"; kind: "film"
                pill: "needs"; pillWords: "Needs you"
                sentence: "This copy stalled."; sentenceTone: "attention"; progress: 0.37; percentWords: "37%"
                action: "find_another_release"; actionWords: "Find another copy"; actionKind: "primary"
                menu: [{ id: "remove_acquisition_request", text: "Remove from downloads…", destructive: true }]
                below: second
            }
            Glasshouse.DownloadRow {
                id: second
                y: first.height; width: parent.width
                title: "Ember Street"; subWords: "S1 · E5"; kind: "tv"
                pill: "downloading"; pillWords: "Downloading"
                sentence: "14 min left"; progress: 0.18; percentWords: "18%"
                menu: [{ id: "open_show", text: "Open the title" }]
                above: first
                last: true
            }
            Glasshouse.Btn { id: after; objectName: "afterRows"; y: 200; text: "After the rows" }
        }
    }
    // A row with a panel of its own under it, as the page puts one there.
    Component {
        id: rowWithPanelComponent
        Glasshouse.DownloadRow {
            x: 20; y: 20; width: 1144
            title: "Saltwater Kings"; subWords: "Season 1 · 8 episodes"; kind: "tv"
            pill: "downloading"; pillWords: "Downloading"
            sentence: "6 min left"; progress: 0.465; percentWords: "46%"
            canOpen: true
            Rectangle { objectName: "pagePanel"; x: 60; width: 1000; height: 120; color: "transparent" }
        }
    }
    Component { id: pillComponent; Glasshouse.Pill { x: 40; y: 40 } }
    Component {
        id: cardComponent
        Glasshouse.ProtectionCard {
            x: 40; y: 40; width: 470
            title: "Downloads are protected"; sub: "Free built-in VPN"
            detail: "Your address is hidden from other downloaders."; word: "On"; tone: "good"
        }
    }

    function init() {
        testWindow.requestActivate()                     // key presses go to the window that is active
        tryCompare(testWindow, "active", true)
        mouseMove(host, 1190, 690)                       // the pointer starts away from everything
    }

    function make(component, properties) {
        var item = createTemporaryObject(component, host, properties || ({}))
        verify(item !== null)
        if (item instanceof Item && item.visible && item.width > 0) {
            waitForRendering(item)
        }
        return item
    }
    // How often each of the row's signals has fired.
    function counted(row) {
        var c = { row: 0, action: 0, retry: 0, picked: [] }
        row.pressed.connect(function() { c.row += 1 })
        row.actionPressed.connect(function() { c.action += 1 })
        row.retryPressed.connect(function() { c.retry += 1 })
        row.menuPicked.connect(function(id) { c.picked.push(id) })
        return c
    }
    function shown(within, name) {
        var item = findChild(within, name)
        verify(item !== null, name)
        for (var at = item; at !== null && at !== within; at = at.parent) {
            if (!at.visible) return false
        }
        return true
    }
    // Not on screen: not built at all, or it or something above it inside `within` is hidden.
    function hidden(within, name) {
        var item = findChild(within, name)
        if (item === null) return true
        for (var at = item; at !== null; at = at.parent) {
            if (at === within) return false
            if (!at.visible) return true
        }
        return true
    }
    function built(within, name) { return findChild(within, name) !== null }
    function options(panel) {
        var out = []
        function walk(item) {
            if (item.objectName === "moreOption") out.push(item)
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(panel)
        return out
    }
    function panelOf(row) {
        var more = findChild(row, "downloadMore")
        return findChild(more.Overlay.overlay, "morePanel")
    }
    // Whether the keyboard is on `item` or on something inside it.
    function keyboardIn(item) {
        for (var at = testWindow.activeFocusItem; at !== null && at !== undefined; at = at.parent) {
            if (at === item) return true
        }
        return false
    }

    // ---- the pill ----

    function test_each_pill_kind_shows_its_words_and_look() {
        var pill = make(pillComponent)
        var looks = [
            { kind: "asked", text: "Asked for", icon: "plus", tone: "#98989F" },
            { kind: "searching", text: "Searching", icon: "search", tone: "#BF7AF2" },
            { kind: "queued", text: "Queued", icon: "clock", tone: "#98989F" },
            { kind: "downloading", text: "Downloading", icon: "download", tone: "#0A84FF" },
            { kind: "finishing", text: "Finishing up", icon: "", tone: "#5AC8F5" },
            { kind: "done", text: "Done", icon: "check", tone: "#30D158" },
            { kind: "needs", text: "Needs you", icon: "warning", tone: "#FF9F0A" },
            { kind: "failed", text: "Failed", icon: "close", tone: "#FF453A" },
            { kind: "other", text: "Moving files", icon: "", tone: "#98989F" }
        ]
        for (var i = 0; i < looks.length; ++i) {
            var look = looks[i]
            pill.kind = look.kind
            pill.text = look.text
            waitForRendering(pill)
            compare(findChild(pill, "pillText").text, look.text, look.kind)
            compare(pill.Accessible.name, look.text)
            verify(Qt.colorEqual(pill.tone, look.tone), look.kind + " is tinted " + look.tone)
            verify(Qt.colorEqual(findChild(pill, "pillText").color, pill.ink))
            var icon = findChild(pill, "pillIcon")
            compare(icon.visible, look.icon !== "", look.kind)
            if (look.icon !== "") compare(icon.name, look.icon)
            // the spinner is built only for "finishing up"
            compare(built(pill, "pillSpinner"), look.kind === "finishing", look.kind)
            verify(pill.width > findChild(pill, "pillText").implicitWidth)
        }
        // the needs-you pill is orange and the failed one red, in their own lighter words
        pill.kind = "needs"
        verify(Qt.colorEqual(findChild(pill, "pillText").color, "#FFB340"))
        pill.kind = "failed"
        verify(Qt.colorEqual(findChild(pill, "pillText").color, "#FF8A80"))
        // a kind it does not know is plain
        pill.kind = "something_new"
        compare(pill.mode, "other")
        verify(!findChild(pill, "pillIcon").visible)
        verify(Qt.colorEqual(pill.tone, "#98989F"))
    }

    // ---- the row's states, as the mock-ups draw them ----

    function test_downloading_shows_its_bar_and_numbers() {
        var row = make(rowComponent)
        compare(row.height, 72)
        compare(findChild(row, "downloadTitle").text, "Saltwater Kings")
        compare(findChild(row, "downloadSub").text, "Season 1 · 8 episodes")
        compare(findChild(row, "downloadPill").kind, "downloading")
        compare(findChild(row, "downloadPill").text, "Downloading")
        compare(findChild(row, "downloadSentence").text, "6 min left")
        compare(findChild(row, "downloadSentence").font.weight, Font.DemiBold)
        verify(shown(row, "downloadBar"))
        compare(findChild(row, "downloadBar").value, 0.465)
        verify(!findChild(row, "downloadBar").indeterminate)
        verify(Qt.colorEqual(findChild(row, "downloadBar").color, "#0A84FF"))
        compare(findChild(row, "downloadPercent").text, "46%")
        compare(findChild(row, "downloadSize").text, "9.1 of 14.7 GB")
        compare(findChild(row, "downloadSpeed").text, "11.2 MB/s")
        verify(shown(row, "downloadChevron"))
        compare(findChild(row, "downloadChevron").icon, "chevron-down")
        verify(shown(row, "downloadMore"))
        // what it does not show is not built
        verify(!built(row, "downloadAction"))
        verify(!built(row, "downloadProblemLine"))
        verify(!built(row, "downloadEdge"))
        verify(!built(row, "downloadOpenFill"))
        verify(!built(row, "downloadFocusRing"))
        verify(!built(row, "downloadMoreBusy"))
        verify(!built(row, "downloadPoster"))
        // the bars and numbers start and end on the shared grid
        var bar = findChild(row, "downloadBar")
        compare(bar.mapToItem(row, 0, 0).x, 416)
        compare(bar.width, row.progW)
        var size = findChild(row, "downloadSize")
        compare(size.mapToItem(row, size.width, 0).x, row.detailX + row.detailW)
        // the server reports no numbers: none are built
        row.sizeWords = ""; row.speedWords = ""
        verify(hidden(row, "downloadNumbers"))
        row.speedWords = "4.6 MB/s"
        verify(shown(row, "downloadSpeed"))
        verify(!findChild(row, "downloadSize").visible)
    }

    function test_needs_you_with_a_button() {
        var rows = make(twoRowsComponent)
        var row = rows.first
        compare(findChild(row, "downloadPill").kind, "needs")
        var sentence = findChild(row, "downloadSentence")
        compare(sentence.text, "This copy stalled.")
        verify(Qt.colorEqual(sentence.color, "#FF9F0A"))     // orange, as drawn
        compare(sentence.font.weight, Font.DemiBold)
        verify(shown(row, "downloadBar"))
        verify(Qt.colorEqual(findChild(row, "downloadBar").color, "#FF9F0A"))
        compare(findChild(row, "downloadPercent").text, "37%")
        verify(shown(row, "downloadAction"))
        var button = findChild(row, "downloadAction")
        compare(button.text, "Find another copy")
        compare(button.variant, "primary")
        compare(button.icon, "refresh")
        // a button stands where the chevron and the numbers would be
        verify(!built(row, "downloadChevron"))
        verify(!built(row, "downloadNumbers"))

        // a download that waits for review: no bar, no number
        row.sentence = "Elixir could not tell which episode this is."
        row.progress = -1; row.percentWords = ""
        row.action = "open_review"; row.actionWords = "Review…"
        waitForRendering(row)
        verify(hidden(row, "downloadBar"))
        verify(hidden(row, "downloadPercent"))
        compare(findChild(row, "downloadAction").text, "Review…")
        compare(findChild(row, "downloadAction").icon, "")
        compare(sentence.y, 8)                           // the words sit in the middle without a bar
    }

    function test_finishing_up_has_a_moving_bar() {
        var row = make(rowComponent, { pill: "finishing", pillWords: "Finishing up", sentence: "Adding to your library…",
                                       progress: -1, indeterminate: true, percentWords: "", sizeWords: "", speedWords: "",
                                       canOpen: false, kind: "film", subWords: "Movie · 2021", title: "Small Hours" })
        verify(shown(row, "downloadBar"))
        var bar = findChild(row, "downloadBar")
        verify(bar.indeterminate)
        verify(Qt.colorEqual(bar.color, "#5AC8F5"))
        var before = bar.sweep
        tryVerify(function() { return Math.abs(bar.sweep - before) > 0.05 }, 1000, "the bar moves")
        verify(!built(row, "downloadPercent"))           // no number while it moves
        verify(!built(row, "downloadNumbers"))
        verify(!built(row, "downloadChevron"))           // nothing to open: no chevron
        verify(built(row, "pillSpinner"))
        compare(findChild(row, "downloadSentence").font.weight, Font.Normal)
        fuzzyCompare(findChild(row, "downloadSentence").color.a, 0.66, 0.01)   // the quieter grey
        // when the bar is gone, nothing moves on
        row.indeterminate = false
        verify(hidden(row, "downloadBar"))
    }

    function test_searching_and_queued() {
        var row = make(rowComponent, { title: "Halcyon Run", subWords: "Season 2 · 12 episodes", pill: "searching", pillWords: "Searching",
                                       sentence: "Looking for the best copy…", progress: -1, indeterminate: true,
                                       percentWords: "", sizeWords: "", speedWords: "" })
        verify(findChild(row, "downloadBar").indeterminate)
        verify(Qt.colorEqual(findChild(row, "downloadBar").color, "#BF7AF2"))
        verify(!built(row, "downloadPercent"))
        verify(!built(row, "downloadNumbers"))
        verify(shown(row, "downloadChevron"))
        compare(findChild(row, "downloadPill").text, "Searching")

        row.pill = "queued"; row.pillWords = "Queued"; row.sentence = "Waiting its turn"
        row.indeterminate = false; row.progress = 0
        waitForRendering(row)
        verify(shown(row, "downloadBar"))                // an empty track, as drawn
        compare(findChild(row, "downloadBar").value, 0)
        verify(!findChild(row, "downloadBar").indeterminate)
        verify(!built(row, "downloadPercent"))
        compare(findChild(row, "downloadSentence").text, "Waiting its turn")
        compare(findChild(row, "downloadPill").kind, "queued")
    }

    function test_done_with_open() {
        var row = make(rowComponent, { title: "Nine Rivers", subWords: "Movie · 2018", kind: "film", posterUrl: standInPicture,
                                       pill: "done", pillWords: "Done", sentence: "Added to your library",
                                       progress: -1, percentWords: "", sizeWords: "", speedWords: "", canOpen: false,
                                       action: "open", actionWords: "Open", actionKind: "secondary" })
        verify(shown(row, "downloadAction"))
        compare(findChild(row, "downloadAction").text, "Open")
        compare(findChild(row, "downloadAction").variant, "secondary")
        compare(findChild(row, "downloadAction").icon, "")
        verify(!built(row, "downloadBar"))
        verify(!built(row, "downloadPercent"))
        verify(!built(row, "downloadNumbers"))
        verify(!built(row, "downloadChevron"))
        compare(findChild(row, "downloadPill").kind, "done")
        compare(findChild(row, "downloadSentence").text, "Added to your library")
    }

    function test_failed() {
        var row = make(rowComponent, { title: "Halcyon Run", subWords: "Season 2 · 12 episodes", pill: "failed", pillWords: "Failed",
                                       sentence: "No copy could be found.", sentenceTone: "bad", progress: -1, percentWords: "",
                                       sizeWords: "", speedWords: "", canOpen: false,
                                       action: "retry_missing", actionWords: "Try again", actionKind: "primary" })
        compare(findChild(row, "downloadPill").kind, "failed")
        var sentence = findChild(row, "downloadSentence")
        verify(Qt.colorEqual(sentence.color, "#FF6B61"))     // red, as drawn
        compare(sentence.font.weight, Font.DemiBold)
        verify(!built(row, "downloadBar"))
        compare(findChild(row, "downloadAction").text, "Try again")
        compare(findChild(row, "downloadAction").icon, "refresh")
        verify(!built(row, "downloadChevron"))
    }

    // ---- presses ----

    function test_the_button_the_menu_and_the_row_each_send_their_own() {
        var rows = make(twoRowsComponent)
        var row = rows.first
        var c = counted(row)
        var u = counted(rows.second)
        mouseClick(findChild(row, "downloadAction"))
        compare(c.action, 1)
        compare(c.row, 0)                                // the row did not open as well
        mouseClick(row, 150, 36)                         // on the title
        compare(c.row, 1)
        compare(c.action, 1)
        var more = findChild(row, "downloadMore")
        mouseClick(findChild(more, "moreButton"))
        tryVerify(function() { return more.open })
        compare(c.row, 1)
        compare(findChild(more, "moreButton").variant, "filled")   // lit while open, as drawn
        var list = options(panelOf(row))
        compare(list.length, 1)
        mouseClick(list[0])
        tryVerify(function() { return !more.menuShowing })
        compare(c.picked, ["remove_acquisition_request"])
        compare(c.row, 1)
        compare(c.action, 1)
        compare(u.row, 0)                                // the row under the list heard nothing
        compare(u.action, 0)
        compare(u.picked, [])

        // the chevron is the row's own press, once
        var other = rows.second
        other.canOpen = true
        waitForRendering(other)
        mouseClick(findChild(other, "downloadChevron"))
        compare(u.row, 1)
        compare(c.row, 1)
    }

    function test_a_busy_control_takes_no_press() {
        var rows = make(twoRowsComponent)
        var row = rows.first
        var c = counted(row)
        row.busy = "action"
        waitForRendering(row)
        verify(findChild(row, "downloadAction").busy)
        mouseClick(findChild(row, "downloadAction"))
        compare(c.action, 0)
        compare(c.row, 0)                                // the press did not go to the row either
        row.forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(c.action, 0)
        // the menu still works while the button waits
        keyClick(Qt.Key_M)
        var more = findChild(row, "downloadMore")
        tryVerify(function() { return more.open })
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !more.menuShowing })
        // a busy button whose action has gone stays built, hidden, until its request ends
        row.action = ""
        verify(built(row, "downloadAction"))
        verify(hidden(row, "downloadAction"))
        row.busy = ""
        verify(hidden(row, "downloadAction"))
        row.action = "find_another_release"
        waitForRendering(row)
        mouseClick(findChild(row, "downloadAction"))
        compare(c.action, 1)

        row.busy = "menu"
        waitForRendering(row)
        verify(shown(row, "downloadMoreBusy"))
        compare(more.opacity, 0)
        mouseClick(findChild(more, "moreButton"))
        wait(50)
        verify(!more.open)
        compare(c.row, 0)                                // nor did that press reach the row
        row.forceActiveFocus()
        keyClick(Qt.Key_M)
        wait(50)
        verify(!more.open)
        row.busy = ""
        verify(hidden(row, "downloadMoreBusy"))
        compare(more.opacity, 1)
        keyClick(Qt.Key_M)
        tryVerify(function() { return more.open })
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !more.menuShowing })
        compare(c.picked, [])
    }

    // ---- the keyboard ----

    function test_the_keyboard_does_what_the_pointer_does() {
        var rows = make(twoRowsComponent)
        var row = rows.first
        var c = counted(row)
        row.forceActiveFocus()
        verify(shown(row, "downloadFocusRing"))
        keyClick(Qt.Key_Return)
        compare(c.row, 1)
        keyClick(Qt.Key_Enter)
        compare(c.row, 2)
        keyClick(Qt.Key_Space)                           // the row's button
        compare(c.action, 1)
        compare(c.row, 2)
        var more = findChild(row, "downloadMore")
        keyClick(Qt.Key_M)
        tryVerify(function() { return more.open })
        keyClick(Qt.Key_Return)
        tryVerify(function() { return !more.menuShowing })
        compare(c.picked, ["remove_acquisition_request"])
        tryVerify(function() { return row.activeFocus })  // the keyboard is back on the row
        // a row with no button: Space does nothing
        var other = counted(rows.second)
        rows.second.forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(other.action, 0)
        compare(other.row, 0)
    }

    function test_the_list_is_one_tab_stop_and_the_arrows_move_between_rows() {
        var rows = make(twoRowsComponent)
        rows.first.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(rows.second.activeFocus)
        keyClick(Qt.Key_Down)                            // nothing below the last row
        verify(rows.second.activeFocus)
        keyClick(Qt.Key_Up)
        verify(rows.first.activeFocus)
        keyClick(Qt.Key_Up)
        verify(rows.first.activeFocus)
        // Tab leaves the row at once: its button and "…" are not stops of their own
        keyClick(Qt.Key_Tab)
        verify(rows.second.activeFocus)
        keyClick(Qt.Key_Tab)
        verify(rows.after.activeFocus)
        keyClick(Qt.Key_Tab, Qt.ShiftModifier)
        verify(rows.second.activeFocus)
    }

    // ---- what went wrong ----

    function test_a_problem_is_said_under_the_row_with_try_again() {
        var rows = make(twoRowsComponent)
        var row = rows.first
        var c = counted(row)
        verify(!built(row, "downloadProblemLine"))
        row.problem = "Could not look for another copy."
        row.problemReason = "The server did not answer in time."
        compare(row.height, 72 + 40)                     // one line taller
        compare(rows.second.y, 72 + 40)                  // and the next row moves down with it
        waitForRendering(row)
        verify(shown(row, "downloadProblem"))
        compare(findChild(row, "downloadProblem").text, "Could not look for another copy.")
        verify(Qt.colorEqual(findChild(row, "downloadProblem").color, "#FF6B61"))
        compare(findChild(row, "downloadProblemReason").text, "The server did not answer in time.")
        verify(!built(row, "downloadTryAgain"))
        compare(row.Accessible.description, "Could not look for another copy. The server did not answer in time.")
        row.canRetry = true
        waitForRendering(row)
        var again = findChild(row, "downloadTryAgain")
        verify(shown(row, "downloadTryAgain"))
        compare(again.text, "Try again")
        mouseClick(again)
        compare(c.retry, 1)
        compare(c.row, 0)                                // the row did not open as well
        compare(c.action, 0)
        mouseClick(row, 150, 90)                         // a press on the line itself is nobody's
        compare(c.row, 0)
        row.problem = ""
        compare(row.height, 72)
        verify(hidden(row, "downloadTryAgain"))
    }

    // "Try again" pressed from the keyboard: its line goes while the press is out, but the
    // keyboard stays in the row, so the row's keys still work and a second failure finds it on
    // the button.
    function test_try_again_from_the_keyboard_keeps_the_keyboard_in_the_row() {
        var rows = make(twoRowsComponent)
        var row = rows.first
        var c = counted(row)
        // As the page does: a press on Try again clears the problem while the request is out.
        row.retryPressed.connect(function() { row.problem = ""; row.problemReason = ""; row.busy = "action" })
        row.problem = "Could not look for another copy."
        row.canRetry = true
        waitForRendering(row)
        row.forceActiveFocus()
        keyClick(Qt.Key_Tab)
        var again = findChild(row, "downloadTryAgain")
        verify(again !== null)
        verify(again.activeFocus, "Tab goes from the row to its Try again")

        keyClick(Qt.Key_Return)
        compare(c.retry, 1)
        compare(c.row, 0)                                // Return on Try again is not Return on the row
        verify(hidden(row, "downloadTryAgain"))
        verify(keyboardIn(row), "the keyboard is still in the row")
        verify(row.keyboardHere)
        compare(row.height, 72)

        // the second try fails too: the button is back, with the keyboard on it
        row.busy = ""
        row.problem = "Could not look for another copy."
        again = findChild(row, "downloadTryAgain")
        verify(shown(row, "downloadTryAgain"))
        verify(again.activeFocus)
        verify(row.keyboardHere)

        // the third goes well
        keyClick(Qt.Key_Return)
        compare(c.retry, 2)
        row.busy = ""
        verify(keyboardIn(row))
        verify(row.keyboardHere)

        // the row's keys still reach it: M opens its menu, Escape gives the keyboard back
        var more = findChild(row, "downloadMore")
        keyClick(Qt.Key_M)
        tryVerify(function() { return more.open })
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !more.menuShowing })
        verify(keyboardIn(row))
        keyClick(Qt.Key_Down)
        verify(rows.second.activeFocus)
        keyClick(Qt.Key_Up)
        verify(row.activeFocus)
        verify(hidden(row, "downloadTryAgain"))
    }

    // ---- open and focused ----

    function test_an_open_row_keeps_its_highlight_and_holds_the_parts_under_it() {
        var row = make(rowWithPanelComponent)
        var c = counted(row)
        compare(row.height, 72)                          // shut: the panel takes no room
        verify(hidden(row, "pagePanel"))
        verify(!built(row, "downloadOpenFill"))
        compare(findChild(row, "downloadChevron").icon, "chevron-down")
        compare(findChild(row, "downloadChevron").Accessible.name, "Show more")
        row.open = true
        waitForRendering(row)
        compare(row.height, 72 + 120)                    // the panel's height adds to the row's
        verify(shown(row, "pagePanel"))
        compare(findChild(row, "pagePanel").mapToItem(row, 0, 0).y, 72)
        compare(findChild(row, "downloadChevron").icon, "chevron-up")
        compare(findChild(row, "downloadChevron").Accessible.name, "Show less")
        verify(shown(row, "downloadOpenFill"))
        compare(findChild(row, "downloadOpenFill").height, row.height - 8)   // round the parts too
        // a press on the panel's own room does not shut the row
        mouseClick(row, 600, 72 + 60)
        compare(c.row, 0)
        // with a problem, the panel sits under the problem line
        row.problem = "Could not stop the download."
        compare(row.height, 72 + 40 + 120)
        compare(findChild(row, "pagePanel").mapToItem(row, 0, 0).y, 72 + 40)
        mouseClick(findChild(row, "downloadChevron"))
        compare(c.row, 1)
        row.open = false
        compare(row.height, 72 + 40)
    }

    function test_the_focused_row_has_the_accent_edge() {
        var row = make(rowComponent)
        verify(!built(row, "downloadEdge"))
        row.focused = true
        verify(shown(row, "downloadEdge"))
        var edge = findChild(row, "downloadEdge")
        verify(Qt.colorEqual(edge.color, "#0A84FF"))
        compare(edge.mapToItem(row, 0, 0).x, 0)
        compare(edge.height, 72 - 20)
        row.focused = false
        verify(hidden(row, "downloadEdge"))
    }

    // ---- the art ----

    function test_the_poster_or_the_plain_tile() {
        var row = make(rowComponent)
        verify(shown(row, "downloadTile"))
        compare(findChild(row, "downloadTileIcon").name, "tv")
        verify(!built(row, "downloadPoster"))
        row.kind = "film"
        compare(findChild(row, "downloadTileIcon").name, "film")
        row.posterUrl = standInPicture
        verify(shown(row, "downloadPoster"))
        compare(String(findChild(row, "downloadPoster").source), standInPicture)
        verify(hidden(row, "downloadTile"))
        row.posterUrl = ""
        verify(shown(row, "downloadTile"))
        verify(hidden(row, "downloadPoster"))
    }

    function test_the_row_says_what_it_is_to_a_screen_reader() {
        var row = make(rowComponent)
        compare(row.Accessible.name, "Saltwater Kings, Downloading, 6 min left, 46%")
        compare(findChild(findChild(row, "downloadMore"), "moreButton").Accessible.name, "More for Saltwater Kings")
        row.menu = []
        verify(!findChild(row, "downloadMore").visible)  // no menu, no "…"
    }

    // ---- any width ----

    // What is drawn of a row, in the row's own coordinates: each shown part with its box.
    function boxes(row) {
        var names = ["downloadTitle", "downloadSub", "downloadPill", "downloadSentence", "downloadPercent", "downloadBar",
                     "downloadSize", "downloadSpeed", "downloadAction", "downloadChevron", "downloadMore"]
        var out = []
        for (var i = 0; i < names.length; ++i) {
            var item = findChild(row, names[i])
            if (item === null || hidden(row, names[i]) || item.width <= 0) continue
            var at = item.mapToItem(row, 0, 0)
            out.push({ name: names[i], x: at.x, y: at.y, r: at.x + item.width, b: at.y + item.height })
        }
        return out
    }
    // Nothing runs past the row's edges, and no two things that share a line overlap or touch.
    function apart(row, what) {
        var all = boxes(row)
        for (var i = 0; i < all.length; ++i) {
            var one = all[i]
            verify(one.x >= 0 && one.r <= row.width, what + ": " + one.name + " runs past the row: " + one.x + " to " + one.r)
            for (var j = i + 1; j < all.length; ++j) {
                var other = all[j]
                var sameLine = one.y < other.b && other.y < one.b
                if (!sameLine) continue
                var gap = Math.max(other.x - one.r, one.x - other.r)
                verify(gap >= 6, what + ": " + one.name + " (" + one.x + " to " + one.r + ") and " + other.name
                                 + " (" + other.x + " to " + other.r + ") are " + gap + " apart")
            }
        }
        return all
    }
    function named(all, name) {
        return all.filter(function(one) { return one.name === name })[0] || null
    }

    // The longest title, sentence and button a row can have, and the numbers, at the least width
    // a page can stand (560, whose rows are 496), and wider: nothing overlaps, nothing is under the
    // button, the chevron or the "…". The size and speed give way first, then the bar shrinks, then
    // the words are cut.
    function test_a_row_keeps_its_parts_apart_at_any_width() {
        var longest = { title: "The Extraordinarily Long Title of a Download That Goes On and On",
                     subWords: "Season 12 · 24 episodes",
                     sentence: "The copy stalled and is waiting for you to approve it, pick files, or find another copy.",
                     progress: 0.37, percentWords: "37%" }
        var widths = [496, 560, 760, 1180]
        for (var w = 0; w < widths.length; ++w) {
            var width = widths[w]
            // With the longest button.
            var withButton = make(rowComponent, Object.assign({}, longest, {
                x: 10, width: width, pill: "needs", pillWords: "Needs you", sentenceTone: "attention",
                sizeWords: "", speedWords: "", canOpen: true,
                action: "retry_missing", actionWords: "Look for missing episodes", actionKind: "primary" }))
            var button = findChild(withButton, "downloadAction")
            compare(button.text, "Look for missing episodes")
            verify(button.width >= button.implicitWidth, "the button keeps its real width")
            var drawn = apart(withButton, width + " with the button")
            verify(named(drawn, "downloadSentence") !== null, width + ": the words are there, cut if need be")
            compare(withButton.wide, width >= withButton.wideFrom)
            if (withButton.wide) {
                // The bar ends clear of the button, and keeps room to be read.
                verify(named(drawn, "downloadBar").r <= named(drawn, "downloadAction").x - 24)
                verify(named(drawn, "downloadBar").r - named(drawn, "downloadBar").x >= withButton.minBar)
            }
            // With the chevron, and size and speed.
            var withNumbers = make(rowComponent, Object.assign({}, longest, {
                x: 10, width: width, pill: "downloading", pillWords: "Downloading",
                sizeWords: "1023.9 of 1023.9 GB", speedWords: "1023.9 MB/s", canOpen: true }))
            drawn = apart(withNumbers, width + " with the numbers")
            verify(named(drawn, "downloadChevron") !== null)
            compare(named(drawn, "downloadSize") !== null, withNumbers.wide, width + ": the size and speed go first")
            verify(named(drawn, "downloadBar") !== null, width + ": the bar stays")
        }
        // The two layouts meet between 760 and 1180: a window of 1180 is wide, of 760 is not.
        verify(withNumbers.wideFrom > 760 && withNumbers.wideFrom <= 1180)
    }

    // ---- the protection card ----

    function test_the_protection_card_says_its_words_in_its_tone() {
        var card = make(cardComponent)
        compare(card.height, 64)
        compare(findChild(card, "protectionTitle").text, "Downloads are protected")
        compare(findChild(card, "protectionSub").text, "Free built-in VPN")
        compare(findChild(card, "protectionDetail").text, "Your address is hidden from other downloaders.")
        compare(findChild(card, "protectionWord").text, "On")
        compare(card.Accessible.name, "Downloads are protected, On")
        verify(Qt.colorEqual(findChild(card, "protectionWord").color, "#30D158"))
        verify(Qt.colorEqual(findChild(card, "protectionDot").color, "#30D158"))
        compare(findChild(card, "protectionIcon").name, "shield-check")

        card.title = "Downloads are not protected"; card.sub = ""
        card.detail = "Your address can be seen by other downloaders."; card.word = "Off"; card.tone = "attention"
        waitForRendering(card)
        verify(Qt.colorEqual(findChild(card, "protectionWord").color, "#FF9F0A"))
        compare(findChild(card, "protectionIcon").name, "warning")
        verify(!findChild(card, "protectionSub").visible)
        compare(findChild(card, "protectionWord").text, "Off")

        card.tone = "bad"
        verify(Qt.colorEqual(findChild(card, "protectionWord").color, "#FF6B61"))
        verify(Qt.colorEqual(findChild(card, "protectionIcon").color, "#FF453A"))

        card.tone = ""; card.word = ""
        verify(Qt.colorEqual(findChild(card, "protectionIcon").color, "#98989F"))
        compare(findChild(card, "protectionIcon").name, "shield")
        verify(!findChild(card, "protectionWord").parent.visible)   // no word, no dot
        // the words never run under the word at the right
        card.word = "On"; card.tone = "good"
        // ...and a line longer than two lines is cut at the end of the second.
        card.detail = "A very long line of detail that goes on and on and on, far past the room the card has for it at this width, "
                      + "and then on again for as long as it takes to fill a second line and run past the end of that one too."
        waitForRendering(card)
        var detail = findChild(card, "protectionDetail")
        compare(detail.lineCount, 2)
        verify(detail.truncated)
        verify(card.height >= detail.mapToItem(card, 0, detail.height).y + 8, "the words run out of the card")
        verify(detail.mapToItem(card, detail.width, 0).x < findChild(card, "protectionDot").mapToItem(card, 0, 0).x)
    }
}
