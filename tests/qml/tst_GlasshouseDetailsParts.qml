import QtQuick
import QtQuick.Controls
import QtTest
import "../../src/qml/glasshouse" as Glasshouse
import "support" as Support

// The shared parts of the Details page: an episode's row, the season's strip of segments, the
// "…" menu, a tag and the progress ring. What matters: a row shows what it is given and never
// changes itself, each control in it takes its own press, a busy control takes no press at all,
// the keyboard does what the pointer does, and a press on an open menu never reaches what lies
// under it.
TestCase {
    id: testCase
    name: "GlasshouseDetailsParts"
    when: windowShown

    Support.DetailsClient { id: apiClient }

    Window {
        id: testWindow
        width: 1000; height: 600
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component {
        id: rowComponent
        Glasshouse.EpisodeRow {
            x: 20; y: 40; width: 860
            number: 4; title: "The Night Market"; subWords: "49 min"; label: "S2 · E4  The Night Market"
            state: "unwatched"; trailingWords: "49 min"; canPlay: true
        }
    }
    Component {
        id: menuOverButtonComponent
        Item {
            width: 400; height: 300
            property int under: 0
            property alias menu: menu
            Glasshouse.MoreMenu {
                id: menu
                x: 300; y: 10
                label: "More for this title"
                items: [{ id: "start-over", text: "Start from the beginning" },
                        { id: "not-now", text: "Not available now", enabled: false },
                        { id: "delete", text: "Delete…", destructive: true }]
            }
            // what lies under the open menu
            Glasshouse.Btn { objectName: "underMenu"; x: 20; y: 46; width: 370; height: 200; text: "Under the menu"; onClicked: parent.under += 1 }
        }
    }
    // Two rows one under the other, with a button after them, as in the list.
    Component {
        id: twoRowsComponent
        Item {
            x: 20; y: 40; width: 860; height: 300
            property alias first: first
            property alias second: second
            property alias after: after
            Glasshouse.EpisodeRow {
                id: first
                width: parent.width
                number: 4; title: "The Night Market"; subWords: "49 min"; label: "S2 · E4  The Night Market"
                state: "unwatched"; trailingWords: "49 min"; canPlay: true
                below: second
            }
            Glasshouse.EpisodeRow {
                id: second
                y: first.height; width: parent.width
                number: 5; title: "Low Tide"; subWords: "47 min"; label: "S2 · E5  Low Tide"
                state: "unwatched"; trailingWords: "47 min"; canPlay: true
                above: first
            }
            Glasshouse.Btn { id: after; objectName: "afterRows"; y: 130; text: "After the rows" }
        }
    }
    // A row whose "Delete episode…" opens a sheet, as the page's does.
    Component {
        id: rowWithSheetComponent
        Item {
            x: 20; y: 40; width: 860; height: 300
            property alias row: row
            property alias sheet: sheet
            Glasshouse.EpisodeRow {
                id: row
                width: parent.width
                number: 4; title: "The Night Market"; subWords: "49 min"; label: "S2 · E4  The Night Market"
                state: "unwatched"; trailingWords: "49 min"; canPlay: true
                menu: [{ id: "mark", text: "Mark as watched" }, { id: "delete", text: "Delete episode…", destructive: true }]
                onMenuPicked: function(id) { if (id === "delete") sheet.open() }
            }
            Glasshouse.Sheet {
                id: sheet
                title: "Delete this episode?"
                Glasshouse.Txt { width: sheet.innerWidth; text: "The file is deleted from the server." }
            }
        }
    }
    // Rows in a list that scrolls.
    Component {
        id: rowsInFlickableComponent
        Flickable {
            x: 20; y: 40; width: 860; height: 200
            contentWidth: width; contentHeight: rowsColumn.height
            property alias rows: rowsRepeater
            Column {
                id: rowsColumn
                width: parent.width
                Repeater {
                    id: rowsRepeater
                    model: 10
                    Glasshouse.EpisodeRow {
                        required property int index
                        width: rowsColumn.width
                        number: index + 1; title: "Episode " + (index + 1); subWords: "45 min"
                        state: "unwatched"; trailingWords: "45 min"; canPlay: true
                    }
                }
            }
        }
    }
    Component { id: stripComponent; Glasshouse.WatchedStrip { x: 40; y: 40 } }
    Component { id: tagComponent; Glasshouse.Tag { x: 40; y: 40; text: "New" } }
    Component { id: ringComponent; Glasshouse.ProgressRing { x: 40; y: 40; value: 0.42; Glasshouse.Txt { objectName: "ringInside"; text: "4" } } }
    SignalSpy { id: spy }

    function init() {
        testWindow.requestActivate()                     // key presses go to the window that is active
        tryCompare(testWindow, "active", true)
        mouseMove(host, 990, 590)                         // the pointer starts away from everything
    }

    function make(component, properties) {
        var item = createTemporaryObject(component, host, properties || ({}))
        verify(item !== null)
        if (item instanceof Item && item.visible && item.width > 0) {
            waitForRendering(item)
        }
        return item
    }
    function watch(target, signalName) {
        spy.signalName = ""
        spy.target = target
        spy.signalName = signalName
        spy.clear()
        verify(spy.valid)
    }
    // How often each of the row's signals has fired.
    function counted(row) {
        var c = { mark: 0, play: 0, action: 0, retry: 0, picked: [] }
        row.markPressed.connect(function() { c.mark += 1 })
        row.playPressed.connect(function() { c.play += 1 })
        row.actionPressed.connect(function() { c.action += 1 })
        row.retryPressed.connect(function() { c.retry += 1 })
        row.menuPicked.connect(function(id) { c.picked.push(id) })
        return c
    }
    function shown(row, name) {
        var item = findChild(row, name)
        verify(item !== null, name)
        // shown on screen: it and everything above it inside the row are visible
        for (var at = item; at !== null && at !== row; at = at.parent) {
            if (!at.visible) return false
        }
        return true
    }
    // Not on screen: a part the row builds only when its state shows it may not be there at
    // all; if it is there, it or something above it inside the row is hidden.
    function hidden(row, name) {
        var item = findChild(row, name)
        if (item === null) return true
        for (var at = item; at !== null; at = at.parent) {
            if (at === row) return false
            if (!at.visible) return true
        }
        return true                                      // let go by the row, not yet deleted
    }
    function overlayChild(control, name) {
        var overlay = control.Overlay.overlay
        return overlay ? findChild(overlay, name) : null
    }
    function options(panel) {
        var out = []
        function walk(item) {
            if (item.objectName === "moreOption") out.push(item)
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(panel)
        return out
    }

    function test_each_state_shows_its_own_mark_and_words() {
        var row = make(rowComponent, { state: "watched", trailingWords: "Watched" })
        compare(row.height, 58)
        verify(shown(row, "episodeMarkWatched"))
        verify(hidden(row, "episodeMarkProgress") && !shown(row, "episodeMarkUnwatched") && hidden(row, "episodeMarkMissing"))
        compare(findChild(row, "episodeTrailingWords").text, "Watched")
        verify(shown(row, "episodeTrailingWords"))
        verify(shown(row, "episodePlay"))
        compare(findChild(row, "episodeMark").Accessible.name, "Mark as not watched")
        verify(hidden(row, "episodeEdge"))

        row.state = "progress"
        row.progress = 0.42; row.percentWords = "42%"; row.leftWords = "23 min left"
        verify(shown(row, "episodeMarkProgress"))
        compare(findChild(row, "episodeMarkProgress").value, 0.42)
        verify(hidden(row, "episodeMarkWatched"))
        verify(shown(row, "episodeEdge"))                // the blue edge of the part-way row
        verify(shown(row, "episodeBar"))
        compare(findChild(row, "episodeBar").value, 0.42)
        compare(findChild(row, "episodePercent").text, "42%")
        compare(findChild(row, "episodeLeft").text, "23 min left")
        verify(!shown(row, "episodeTrailingWords"))
        compare(findChild(row, "episodePlay").variant, "filled")
        compare(findChild(row, "episodeMark").Accessible.name, "Mark as watched")

        row.state = "unwatched"; row.trailingWords = "49 min"
        verify(shown(row, "episodeMarkUnwatched"))
        verify(hidden(row, "episodeBar") && hidden(row, "episodeEdge"))
        compare(findChild(row, "episodeTrailingWords").text, "49 min")
        compare(findChild(row, "episodePlay").variant, "quiet")
        compare(findChild(row, "episodeMark").Accessible.name, "Mark as watched")

        row.state = "missing"; row.canPlay = false
        row.trailingWords = "Not in your library yet"; row.action = "get"; row.actionWords = "Get"
        verify(shown(row, "episodeMarkMissing"))
        verify(!shown(row, "episodeMark"))               // no mark button on a missing row
        verify(hidden(row, "episodePlay"))
        verify(shown(row, "episodeAction"))
        compare(findChild(row, "episodeAction").text, "Get")
        compare(findChild(row, "episodeTrailingWords").text, "Not in your library yet")
        compare(findChild(row, "episodeStill").opacity, 0.20)
        row.action = ""
        verify(hidden(row, "episodeAction"))             // no action, no button
    }

    function test_each_control_takes_its_own_press() {
        var rows = make(twoRowsComponent)
        var row = rows.first
        row.menu = [{ id: "mark", text: "Mark as watched" }, { id: "not-now", text: "Not available now", enabled: false }]
        var c = counted(row)
        var u = counted(rows.second)
        mouseClick(findChild(row, "episodeMark"))
        compare(c.mark, 1)
        compare(c.play, 0)                               // the row did not play as well
        verify(shown(row, "episodeMarkUnwatched"))       // and the mark did not change itself
        mouseClick(findChild(row, "episodePlay"))
        compare(c.play, 1)                               // once, not once for the button and once for the row
        compare(c.mark, 0 + 1)

        // the "…" shows while the pointer is over the row
        var more = findChild(row, "episodeMore")
        verify(!more.visible)
        mouseMove(row, 400, 20)
        tryVerify(function() { return more.visible })
        mouseClick(findChild(more, "moreButton"))
        tryVerify(function() { return more.open })
        compare(c.play, 1)
        var list = options(overlayChild(more, "morePanel"))
        compare(list.length, 2)
        // both lines lie over the row under this one
        for (var i = 0; i < list.length; ++i) {
            var at = list[i].mapToItem(rows.second, list[i].width / 2, list[i].height / 2)
            verify(at.y > 0 && at.y < rows.second.height, "line " + i + " is over the next row")
            verify(at.x > 180 && at.x < rows.second.width, "line " + i + " is over the next row's words")
        }
        mouseClick(list[1])                              // a dimmed line takes its press and does nothing
        wait(30)
        verify(more.open)
        compare(c.picked, [])
        mouseClick(list[0])
        tryVerify(function() { return !more.menuShowing })
        compare(c.picked, ["mark"])
        compare(c.play, 1)
        compare(c.mark, 1)
        compare(u.play, 0)                               // the row under the list heard nothing
        compare(u.mark, 0)
        compare(u.action, 0)

        row.state = "missing"; row.canPlay = false; row.action = "get"; row.actionWords = "Get"
        waitForRendering(row)
        mouseClick(findChild(row, "episodeAction"))
        compare(c.action, 1)                             // once, not twice
        compare(c.play, 1)
    }

    function test_a_press_on_the_row_plays_or_acts() {
        var row = make(rowComponent)
        var c = counted(row)
        mouseClick(row, 300, 29)                         // on the title
        compare(c.play, 1)
        compare(c.mark, 0)
        row.canPlay = false
        mouseClick(row, 300, 29)
        compare(c.play, 1)                               // nothing to play, nothing happens
        row.state = "missing"; row.action = "search-again"; row.actionWords = "Search again"
        mouseClick(row, 300, 29)
        compare(c.action, 1)
        compare(c.play, 1)
        row.action = ""
        mouseClick(row, 300, 29)
        compare(c.action, 1)
    }

    function test_a_busy_control_takes_no_press() {
        var row = make(rowComponent, { markBusy: true })
        var c = counted(row)
        verify(shown(row, "episodeMarkBusy"))            // a spinner in place of the mark
        verify(!shown(row, "episodeMarkUnwatched"))
        mouseClick(findChild(row, "episodeMark"))
        compare(c.mark, 0)
        compare(c.play, 0)                               // and the press did not go to the row either
        row.forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(c.mark, 0)
        row.markBusy = false
        verify(hidden(row, "episodeMarkBusy"))

        row.playBusy = true
        verify(shown(row, "episodePlayBusy"))
        mouseClick(findChild(row, "episodePlay"))
        mouseClick(row, 300, 29)
        keyClick(Qt.Key_Return)
        compare(c.play, 0)
        row.playBusy = false
        mouseClick(findChild(row, "episodePlay"))
        compare(c.play, 1)

        row.state = "missing"; row.canPlay = false; row.action = "get"; row.actionWords = "Get"; row.actionBusy = true
        waitForRendering(row)
        verify(findChild(row, "episodeAction").busy)
        mouseClick(findChild(row, "episodeAction"))
        mouseClick(row, 300, 29)
        compare(c.action, 0)
        row.actionBusy = false
        mouseClick(findChild(row, "episodeAction"))
        compare(c.action, 1)
    }

    function test_the_keyboard_does_what_the_pointer_does() {
        var row = make(rowComponent, { menu: [{ id: "start-over", text: "Start from the beginning" }, { id: "delete", text: "Delete…", destructive: true }] })
        var c = counted(row)
        var more = findChild(row, "episodeMore")
        verify(!more.visible)
        row.forceActiveFocus()
        verify(findChild(row, "episodeFocusRing").visible)
        verify(more.visible)                             // the "…" shows while the row has the keyboard
        keyClick(Qt.Key_Return)
        compare(c.play, 1)
        keyClick(Qt.Key_Enter)
        compare(c.play, 2)
        keyClick(Qt.Key_Space)
        compare(c.mark, 1)
        compare(c.play, 2)
        keyClick(Qt.Key_M)
        tryVerify(function() { return more.open })
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        tryVerify(function() { return !more.menuShowing })
        compare(c.picked, ["delete"])
        tryVerify(function() { return row.activeFocus })  // the keyboard is back on the row
        keyClick(Qt.Key_M)
        tryVerify(function() { return more.open })
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !more.menuShowing })
        verify(row.activeFocus)
        compare(c.picked, ["delete"])

    }

    function test_the_list_is_one_tab_stop_and_the_arrows_move_between_rows() {
        var rows = make(twoRowsComponent)
        rows.first.menu = [{ id: "mark", text: "Mark as watched" }]
        rows.second.menu = [{ id: "mark", text: "Mark as watched" }]
        rows.first.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(rows.second.activeFocus)
        keyClick(Qt.Key_Up)
        verify(rows.first.activeFocus)
        keyClick(Qt.Key_Up)                              // nothing above the first row
        verify(rows.first.activeFocus)
        // Tab leaves the row at once: its mark, play button and "…" are not stops of their own
        keyClick(Qt.Key_Tab)
        verify(!findChild(rows.first, "episodeMark").activeFocus)
        verify(!findChild(rows.first, "episodePlay").activeFocus)
        verify(!findChild(rows.first, "episodeMore").hasKeyboard)
        verify(rows.second.activeFocus)
        keyClick(Qt.Key_Tab)
        verify(rows.after.activeFocus)
        // and back again, passing nothing inside the row
        keyClick(Qt.Key_Tab, Qt.ShiftModifier)
        verify(rows.second.activeFocus)
        // a missing row's action button is not a stop either
        rows.second.state = "missing"; rows.second.canPlay = false; rows.second.action = "get"; rows.second.actionWords = "Get"
        rows.first.forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(rows.second.activeFocus)
        keyClick(Qt.Key_Tab)
        verify(rows.after.activeFocus)
    }

    function test_a_sheet_opened_from_the_menu_keeps_the_keyboard() {
        var both = make(rowWithSheetComponent)
        var row = both.row, sheet = both.sheet
        var c = counted(row)
        var more = findChild(row, "episodeMore")
        row.forceActiveFocus()
        keyClick(Qt.Key_M)
        tryVerify(function() { return more.open })
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        compare(c.picked, ["delete"])
        tryVerify(function() { return sheet.opened })
        tryVerify(function() { return !more.menuShowing })   // the list has faded out
        wait(Glasshouse.Tokens.dPress + 50)
        verify(sheet.activeFocus, "the sheet has the keyboard")
        verify(!row.activeFocus)
        keyClick(Qt.Key_Return)                          // keys meant for the sheet do not reach the row
        keyClick(Qt.Key_Space)
        compare(c.play, 0)
        compare(c.mark, 0)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !sheet.visible })
        tryVerify(function() { return row.activeFocus })  // and when it closes the keyboard is back on the row
    }

    function test_the_trailing_parts_of_all_rows_line_up() {
        var rows = make(twoRowsComponent)
        rows.first.menu = [{ id: "mark", text: "Mark as watched" }]
        rows.second.menu = []
        rows.second.state = "missing"; rows.second.canPlay = false; rows.second.action = "get"; rows.second.actionWords = "Get"
        waitForRendering(rows)
        var play = findChild(rows.first, "episodePlay")
        var action = findChild(rows.second, "episodeAction")
        verify(shown(rows.second, "episodeAction"))
        var playEnd = play.mapToItem(rows, play.width, 0).x
        var actionEnd = action.mapToItem(rows, action.width, 0).x
        compare(actionEnd, playEnd)
    }

    function test_the_line_under_the_title_says_the_time_once_and_what_it_is_about() {
        var row = make(rowComponent)
        var sub = findChild(row, "episodeSub")
        compare(sub.text, "")                            // an unwatched row says its time at the right only
        verify(!sub.visible)
        compare(findChild(row, "episodeTrailingWords").text, "49 min")
        row.description = "A storm closes the harbour."
        compare(sub.text, "A storm closes the harbour.")
        verify(sub.visible)
        row.state = "watched"; row.trailingWords = "Watched"
        compare(sub.text, "49 min · A storm closes the harbour.")
        row.description = ""
        compare(sub.text, "49 min")                      // no description: the time alone
        row.description = "A storm closes the harbour, and the night market moves inland to the old station, where everyone who has lost something comes to look for it at last."
        waitForRendering(row)
        verify(sub.truncated)                            // one line, cut short
        compare(sub.lineCount, 1)
        var subEnd = sub.mapToItem(row, sub.width, 0).x
        verify(subEnd < findChild(row, "episodeTrailing").x)
    }

    function test_a_row_in_a_list_can_be_dragged_and_the_drag_plays_nothing() {
        var list = make(rowsInFlickableComponent)
        var row = list.rows.itemAt(1)
        var c = counted(row)
        var start = list.contentY
        var at = row.mapToItem(list, 300, 29)
        mousePress(list, at.x, at.y)
        for (var moved = 10; moved <= 160; moved += 10) {
            mouseMove(list, at.x, at.y - moved, 8)
        }
        mouseRelease(list, at.x, at.y - 160)
        tryVerify(function() { return list.contentY > start + 40 })
        wait(50)
        compare(c.play, 0)                               // the drag played nothing
        compare(c.mark, 0)
    }

    function test_a_problem_is_said_under_the_title_with_try_again() {
        var row = make(rowComponent)
        var c = counted(row)
        verify(hidden(row, "episodeProblem"))
        row.problem = "Could not mark it. The server did not answer."
        compare(row.height, 58 + 24)                      // one line taller
        verify(shown(row, "episodeProblem"))
        compare(findChild(row, "episodeProblem").text, "Could not mark it. The server did not answer.")
        verify(hidden(row, "episodeTryAgain"))
        row.canRetry = true
        waitForRendering(row)
        var again = findChild(row, "episodeTryAgain")
        verify(shown(row, "episodeTryAgain"))
        compare(again.text, "Try again")
        mouseClick(again)
        compare(c.retry, 1)
        compare(c.play, 0)                               // the row did not play as well
        row.problem = ""
        compare(row.height, 58)
        verify(hidden(row, "episodeTryAgain"))
    }

    function test_a_long_title_is_cut_before_the_trailing_part() {
        var row = make(rowComponent, { state: "progress", progress: 0.5, percentWords: "50%", leftWords: "25 min left",
                                       title: "A very long title that goes on and on and on and on and on and on and on and on and on without end" })
        var title = findChild(row, "episodeTitle")
        verify(title.truncated)
        var titleEnd = title.mapToItem(row, title.width, 0).x
        var trail = findChild(row, "episodeTrailing")
        verify(titleEnd < trail.x, titleEnd + " < " + trail.x)
    }

    function test_the_strip_has_a_segment_per_episode_up_to_sixty() {
        var strip = make(stripComponent, { segments: [
            { state: "watched", progress: 1 }, { state: "watched", progress: 1 }, { state: "progress", progress: 0.42 },
            { state: "unwatched", progress: 0 }, { state: "missing", progress: 0 }] })
        var segments = [], fills = []
        function walk(item) {
            if (item.objectName === "stripSegment") segments.push(item)
            if (item.objectName === "stripSegmentFill") fills.push(item)
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(strip)
        compare(segments.length, 5)
        compare(strip.width, 5 * 26 + 4 * 4)
        verify(Qt.colorEqual(segments[0].color, "#30D158"))   // watched is green
        verify(fills[2].visible && !fills[0].visible && !fills[3].visible)
        compare(fills[2].width, 26 * 0.42)
        compare(segments[4].border.width, 1)             // not in the library: an outline
        var many = []
        for (var k = 0; k < 61; ++k) many.push({ state: "unwatched", progress: 0 })
        strip.segments = many
        compare(strip.width, 0)                          // too many to read: the words stand alone
        verify(!strip.visible)
        many.pop()
        strip.segments = many
        compare(strip.width, 60 * 26 + 59 * 4)
    }

    function test_the_strip_shrinks_to_the_room_it_is_given() {
        var season = []
        for (var k = 0; k < 24; ++k) season.push({ state: k < 3 ? "watched" : "unwatched", progress: k < 3 ? 1 : 0 })
        var strip = make(stripComponent, { segments: season, maxWidth: 400 })
        verify(strip.visible)
        verify(strip.width <= 400, strip.width + " <= 400")
        compare(strip.fitW, Math.floor((400 - 23 * 4) / 24))
        compare(strip.width, 24 * strip.fitW + 23 * 4)
        strip.maxWidth = 2000
        compare(strip.width, 24 * 26 + 23 * 4)           // with room enough, no wider than its own size
        strip.maxWidth = 24 * 6 + 23 * 4
        verify(strip.visible)                            // six pixels each still fits
        compare(strip.fitW, 6)
        strip.maxWidth = 24 * 6 + 23 * 4 - 1
        compare(strip.width, 0)                          // less than that is too small to read
        verify(!strip.visible)
    }

    function test_the_menu_opens_picks_and_closes() {
        var both = make(menuOverButtonComponent)
        var menu = both.menu
        watch(menu, "picked")
        var button = findChild(menu, "moreButton")
        compare(button.Accessible.name, "More for this title")
        mouseClick(button)
        tryVerify(function() { return menu.open })
        var panel = overlayChild(menu, "morePanel")
        var list = options(panel)
        compare(list.length, 3)
        verify(Qt.colorEqual(findChild(list[2], "moreOptionText").color, "#FF6B61"))   // destructive is red
        compare(findChild(list[1], "moreOptionText").opacity, 0.4)                      // not available is dimmed
        mouseClick(list[1])                              // cannot be picked, and stays open
        wait(30)
        verify(menu.open)
        mouseClick(panel, 2, panel.height - 2)           // nor does a press on its edge close it
        wait(30)
        verify(menu.open)
        compare(spy.count, 0)
        compare(both.under, 0)
        var under = findChild(both, "underMenu")
        var at = list[0].mapToItem(both, list[0].width / 2, list[0].height / 2)
        verify(at.y > under.y && at.y < under.y + under.height, "the action is over the button")
        mouseClick(list[0])
        tryVerify(function() { return !menu.menuShowing })
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], "start-over")
        compare(both.under, 0)                           // the press was the menu's alone
        mouseClick(under, 40, 150)
        compare(both.under, 1)                           // with the menu gone the button works

        // Escape closes it
        mouseClick(button)
        tryVerify(function() { return menu.open })
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !menu.menuShowing })
        compare(spy.count, 1)
        // a press outside closes it and presses nothing
        mouseClick(button)
        tryVerify(function() { return menu.open })
        mouseClick(under, 40, 150)
        tryVerify(function() { return !menu.menuShowing })
        compare(both.under, 1)
        compare(spy.count, 1)
    }

    function test_the_menu_works_from_the_keyboard_and_gives_it_back() {
        var both = make(menuOverButtonComponent)
        var menu = both.menu
        watch(menu, "picked")
        menu.takeKeyboard()
        verify(menu.hasKeyboard)
        keyClick(Qt.Key_Space)
        tryVerify(function() { return menu.open })
        keyClick(Qt.Key_Down)                            // past the action that is not available
        keyClick(Qt.Key_Return)
        tryVerify(function() { return !menu.menuShowing })
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], "delete")
        tryVerify(function() { return menu.hasKeyboard })
        keyClick(Qt.Key_Down)
        tryVerify(function() { return menu.open })
        keyClick(Qt.Key_Return)                          // the first action is lit when the keyboard opens it
        tryVerify(function() { return !menu.menuShowing })
        compare(spy.signalArguments[1][0], "start-over")
        tryVerify(function() { return menu.hasKeyboard })
        keyClick(Qt.Key_Return)
        tryVerify(function() { return menu.open })
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !menu.menuShowing })
        verify(menu.hasKeyboard)
        compare(spy.count, 2)
        compare(both.under, 0)
    }

    function test_a_tag_and_a_ring() {
        var tag = make(tagComponent)
        compare(tag.height, 18)
        compare(findChild(tag, "tagText").text, "New")
        verify(tag.width > findChild(tag, "tagText").implicitWidth)
        var ring = make(ringComponent)
        compare(ring.width, 22)
        var inside = findChild(ring, "ringInside")
        var middle = inside.mapToItem(ring, inside.width / 2, inside.height / 2)
        fuzzyCompare(middle.x, 11, 1)
        fuzzyCompare(middle.y, 11, 1)
    }
}
