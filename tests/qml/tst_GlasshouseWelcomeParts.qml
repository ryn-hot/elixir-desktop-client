import QtQuick
import QtQuick.Controls
import QtTest
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/welcome" as Welcome

// The parts the Welcome card is made of: the calm notice, the line that belongs to no field, a
// server's row, the drawn hills, and what the kit's Field gained for the card (a line that wraps,
// a helper line, a link at the end of the error, the eye, a selected password, read-only without
// dimming). What matters: each part shows what it is given and nothing it is not; a press reaches
// its signal once, by pointer, Return and Space alike; every control has a name for a screen
// reader; a Field that uses none of the additions is drawn as it was; and the hills draw without
// a graphics card, with no item of zero size and nothing moving.
TestCase {
    id: testCase
    name: "GlasshouseWelcomeParts"
    when: windowShown

    Window {
        id: testWindow
        width: 1440; height: 900
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }

    Component { id: noticeComponent; Welcome.NoticePill { x: 100; y: 100; width: 340 } }
    Component { id: lineComponent; Welcome.ServerLine { x: 100; y: 100; width: 340 } }
    Component { id: rowComponent; Welcome.ServerRow { x: 100; y: 100; width: 340 } }
    Component { id: hillsComponent; Welcome.HillsGround { anchors.fill: parent } }
    Component { id: fieldComponent; Glasshouse.Field { x: 100; y: 100; width: 340; fieldH: 40 } }

    readonly property var statusWords: ({ answers: "Answers", checking: "Checking…",
                                          notAnswering: "Not answering", noAddress: "No address to reach it" })
    readonly property string longError: "The number after the colon must be from 1 to 65535, and this line goes on past the field."

    function init() {
        testWindow.width = 1440
        testWindow.height = 900
        tryCompare(host, "width", 1440)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        mouseMove(host, 1430, 890)
    }

    function make(component, properties, parentItem) {
        var item = createTemporaryObject(component, parentItem || host, properties || ({}))
        verify(item !== null)
        if (item.visible && item.width > 0) {
            waitForRendering(item)
        }
        return item
    }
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
    function pressThreeWays(control) {
        mouseClick(control)
        control.forceActiveFocus()
        verify(control.activeFocus)
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Space)
    }
    function inputOf(field) {
        var found = null
        function walk(item) {
            if (found !== null) return
            if (item !== field && item.cursorPosition !== undefined && item.echoMode !== undefined) { found = item; return }
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(field)
        verify(found !== null, "the field's text input")
        return found
    }
    function rightEdgeIn(item, within) {
        return item.mapToItem(within, item.width, 0).x
    }
    function sameColour(a, b) {
        return Math.abs(a.r - b.r) < 0.01 && Math.abs(a.g - b.g) < 0.01
            && Math.abs(a.b - b.b) < 0.01 && Math.abs(a.a - b.a) < 0.01
    }
    function resize(w, h) {
        testWindow.width = w
        testWindow.height = h
        tryCompare(host, "width", w)
        tryCompare(host, "height", h)
    }

    // ---- the calm notice ----

    function test_notice_shows_its_words_and_mark() {
        var notice = make(noticeComponent, { text: "You were signed out. Sign in again to carry on." })
        compare(notice.objectName, "welcomeNotice")
        compare(findChild(notice, "welcomeNoticeText").text, "You were signed out. Sign in again to carry on.")
        compare(findChild(notice, "welcomeNoticeIcon").name, "info")
        compare(notice.Accessible.name, "You were signed out. Sign in again to carry on.")
        // calm, not red: the accent's soft pill and its blue mark
        verify(sameColour(findChild(notice, "welcomeNoticePill").color, Glasshouse.Tokens.accentSoft))
        verify(sameColour(findChild(notice, "welcomeNoticeIcon").color, Glasshouse.Tokens.accentText))
        notice.icon = "check"
        compare(findChild(notice, "welcomeNoticeIcon").name, "check")
        notice.text = ""
        verify(!notice.visible)
    }

    function test_notice_words_wrap_inside_it() {
        var notice = make(noticeComponent, { text: "Password changed. Sign in with your new password." })
        var oneLine = notice.height
        var words = findChild(notice, "welcomeNoticeText")
        verify(rightEdgeIn(words, notice) <= notice.width - 12)
        notice.width = 200
        waitForRendering(notice)
        verify(notice.height > oneLine, "the words take a second line")
        verify(rightEdgeIn(words, notice) <= notice.width - 12)
    }

    // ---- the line that belongs to no field ----

    function test_server_line_problem_shows_the_mark_and_red_words() {
        var line = make(lineComponent, { text: "Living Room Server isn't answering.", action: "Try again" })
        compare(line.objectName, "welcomeProblem")
        compare(findChild(line, "welcomeProblemText").text, "Living Room Server isn't answering.")
        verify(shown(line, "welcomeProblemMark"))
        verify(!shown(line, "welcomeProblemBusy"))
        verify(sameColour(findChild(line, "welcomeProblemText").color, Glasshouse.Tokens.redText))
        verify(shown(line, "welcomeProblemAction"))
        compare(findChild(line, "welcomeProblemAction").text, "Try again")
        compare(line.Accessible.name, "Living Room Server isn't answering.")
        compare(line.Accessible.role, Accessible.AlertMessage)
        compare(findChild(line, "welcomeProblemAction").Accessible.name, "Try again")
        // the link stands beside the words, on their line
        var words = findChild(line, "welcomeProblemText")
        var act = findChild(line, "welcomeProblemAction")
        verify(act.mapToItem(line, 0, 0).x >= words.mapToItem(line, words.width, 0).x)
    }

    function test_server_line_calm_has_no_red_and_no_mark() {
        var line = make(lineComponent, { text: "Living Room Server isn't answering. Elixir will sign you in when it is back.",
                                         tone: "calm", busy: true })
        verify(!shown(line, "welcomeProblemMark"))
        verify(shown(line, "welcomeProblemBusy"))
        verify(sameColour(findChild(line, "welcomeProblemText").color, Glasshouse.Tokens.text2))
        verify(!shown(line, "welcomeProblemAction"))
        line.busy = false
        waitForRendering(line)
        verify(!shown(line, "welcomeProblemBusy"))
        verify(!shown(line, "welcomeProblemMark"))
        // the long calm line wraps inside the card's width
        var words = findChild(line, "welcomeProblemText")
        verify(rightEdgeIn(words, line) <= line.width + 0.5, "right edge " + rightEdgeIn(words, line) + " x " + words.x + " w " + words.width)
        verify(words.lineCount >= 2)
    }

    function test_server_line_action_below_goes_under_the_words() {
        var line = make(lineComponent, { text: "That address doesn't look like an Elixir server.",
                                         action: "Use a different server", actionBelow: true })
        var words = findChild(line, "welcomeProblemText")
        var act = findChild(line, "welcomeProblemAction")
        verify(shown(line, "welcomeProblemAction"))
        verify(act.mapToItem(line, 0, 0).y >= words.mapToItem(line, 0, words.height).y - 0.5)
        verify(line.height >= words.height + act.height - 0.5)
    }

    function test_server_line_action_asks_once_per_press() {
        var line = make(lineComponent, { text: "Living Room Server isn't answering.", action: "Try again" })
        var c = counted(line, ["actionPressed"])
        pressThreeWays(findChild(line, "welcomeProblemAction"))
        compare(c.actionPressed, 3)
        verify(findChild(line, "welcomeProblemAction").activeFocusOnTab)
    }

    // ---- a server's row ----

    function test_server_row_data() {
        return [
            { tag: "answers", status: "answers", tone: "good", dim: false, choose: true },
            { tag: "checking", status: "checking", tone: "busy", dim: false, choose: true },
            { tag: "notAnswering", status: "notAnswering", tone: "quiet", dim: true, choose: false },
            { tag: "noAddress", status: "noAddress", tone: "quiet", dim: true, choose: false }
        ]
    }
    function test_server_row(data) {
        var row = make(rowComponent, { name: "Living Room Server", detail: "living-room.local · At home",
                                       status: data.status, statusWords: statusWords })
        compare(row.objectName, "serverRow")
        compare(row.height, 52)
        compare(findChild(row, "serverRowName").text, "Living Room Server")
        compare(findChild(row, "serverRowDetail").text, "living-room.local · At home")
        var word = findChild(row, "serverRowStatus")
        compare(word.text, statusWords[data.status])
        compare(word.tone, data.tone)
        verify(sameColour(findChild(row, "serverRowName").color, data.dim ? Glasshouse.Tokens.text3 : Glasshouse.Tokens.text))
        verify(sameColour(findChild(row, "serverRowDetail").color, data.dim ? Glasshouse.Tokens.text4 : Glasshouse.Tokens.text2))
        compare(row.canChoose, data.choose)
        compare(row.Accessible.name, "Living Room Server, living-room.local · At home, " + statusWords[data.status])
        // one of a set of which one is chosen, as the kit's ChoiceList says it
        compare(row.Accessible.role, Accessible.RadioButton)
        compare(row.Accessible.checkable, true)
        compare(row.Accessible.checked, false)
        // a row that cannot be chosen is no stop for Tab; it still shows
        compare(row.activeFocusOnTab, data.choose, "a stop for Tab only when it can be chosen")
        verify(row.visible)
        var c = counted(row, ["activated"])
        pressThreeWays(row)
        compare(c.activated, data.choose ? 3 : 0)
    }

    function test_server_row_shows_in_use_chosen_and_focus() {
        var row = make(rowComponent, { name: "Studio Server", detail: "Over the internet", status: "answers",
                                       statusWords: statusWords, inUseWords: "In use" })
        verify(!shown(row, "serverRowTick"))
        verify(!shown(row, "serverRowChosen"))
        verify(!shown(row, "serverRowFocus"))
        row.inUse = true
        verify(shown(row, "serverRowTick"))
        compare(row.Accessible.name, "Studio Server, Over the internet, Answers, In use")
        compare(row.Accessible.checked, false)
        row.chosen = true
        verify(shown(row, "serverRowChosen"))
        compare(row.Accessible.checked, true, "the chosen one is said to be checked")
        row.forceActiveFocus()
        verify(shown(row, "serverRowFocus"))
        verify(row.activeFocusOnTab)
        // the row's divider follows the property
        verify(shown(row, "serverRowDivider"))
        row.divider = false
        verify(!shown(row, "serverRowDivider"))
        // no detail: the name stands alone
        row.detail = ""
        verify(!shown(row, "serverRowDetail"))
        compare(row.Accessible.name, "Studio Server, Answers, In use")
    }

    function test_server_row_long_name_stays_left_of_its_status() {
        var row = make(rowComponent, { name: "A server with a very long name that would run under its status",
                                       detail: "192.0.2.10 · At home", status: "notAnswering", statusWords: statusWords })
        var name = findChild(row, "serverRowName")
        var word = findChild(row, "serverRowStatus")
        verify(rightEdgeIn(name, row) <= word.mapToItem(row, 0, 0).x)
        verify(rightEdgeIn(word, row) <= row.width)
    }

    // ---- the hills ----

    function itemsOf(root) {
        var out = []
        function walk(item) {
            out.push(item)
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(root)
        return out
    }
    function brightness(c) { return (c.r + c.g + c.b) / 3 }

    function test_hills_data() {
        return [
            { tag: "1440x900", w: 1440, h: 900 },
            { tag: "1000x720", w: 1000, h: 720 },
            { tag: "800x600", w: 800, h: 600 }
        ]
    }
    function test_hills(data) {
        resize(data.w, data.h)
        var ground = make(hillsComponent)
        compare(ground.objectName, "welcomeGround")
        compare(ground.width, data.w)
        compare(ground.height, data.h)
        var items = itemsOf(ground)
        verify(items.length > 6)
        items.forEach(function(item) {
            if (!item.visible || item.delegate !== undefined) return     // a Repeater draws nothing itself
            verify(item.width > 0 && item.height > 0, "an item of zero size: " + item)
            // still: nothing in the ground moves
            verify(!(item.running === true), "something runs in the ground: " + item)
        })
        // it takes no press, so the window can be moved by its top strip and the card gets its own
        verify(!ground.activeFocusOnTab)
        var picture = grabImage(ground)
        compare(picture.width, data.w)
        compare(picture.height, data.h)
        // a cool, dark sky over lighter hills that settle into a dark foot
        var sky = picture.pixel(Math.round(data.w * 0.10), Math.round(data.h * 0.06))
        var hill = picture.pixel(Math.round(data.w * 0.08), Math.round(data.h * 0.50))
        var foot = picture.pixel(Math.round(data.w * 0.5), Math.round(data.h * 0.97))
        verify(sky.b > sky.r && sky.b > sky.g, "the sky is blue: " + sky)
        verify(hill.b > hill.r, "the hills are blue: " + hill)
        verify(brightness(foot) < brightness(hill), "the foot is darker than the hills")
        verify(brightness(sky) < 0.35, "a quiet sky: " + sky)
        // the glow sits behind the card, at about a third of the height
        var glow = picture.pixel(Math.round(data.w / 2), Math.round(data.h * 330 / 900))
        var side = picture.pixel(Math.round(data.w * 0.02), Math.round(data.h * 330 / 900))
        verify(glow.b > side.b, "brighter blue at the glow than at the side")
    }

    function test_hills_glow_follows_its_place() {
        var ground = make(hillsComponent)
        compare(ground.glowX, 720)
        compare(ground.glowY, 330)
        ground.glowY = 450
        compare(findChild(ground, "welcomeGroundGlow").cy, 450)
    }

    // ---- Field: a page that uses none of the additions is as it was ----

    function test_field_without_additions_is_as_before() {
        var field = make(fieldComponent, { label: "Server address", error: "An address has no spaces in it." })
        compare(field.implicitHeight, 22 + 40 + 22)
        verify(shown(field, "fieldError"))
        compare(findChild(field, "fieldError").text, "An address has no spaces in it.")
        verify(!shown(field, "fieldReveal"))
        verify(!shown(field, "fieldHelper"))
        verify(!shown(field, "fieldErrorAction"))
        var input = inputOf(field)
        compare(input.anchors.rightMargin, 11)
        field.error = ""
        compare(field.implicitHeight, 22 + 40)
    }

    // ---- Field: the error line wraps at the field's width ----

    function test_field_error_wraps_data() {
        return [ { tag: "340", w: 340 }, { tag: "256", w: 256 } ]
    }
    function test_field_error_wraps(data) {
        var field = make(fieldComponent, { label: "Server address", width: data.w, wrapError: true,
                                           error: "An address has no spaces in it." })
        var words = findChild(field, "fieldError")
        // The line under the field is 7 above its words, and at least 22 high. With the Mac's
        // font one line is exactly the same height as before; other fonts draw taller lines.
        compare(field.implicitHeight, 22 + 40 + Math.max(22, 7 + words.height))
        if (Qt.platform.os === "osx")
            compare(field.implicitHeight, 22 + 40 + 22)   // one line: the same height as before
        verify(shown(field, "fieldError"))
        verify(rightEdgeIn(words, field) <= field.width + 0.5)
        field.error = longError
        waitForRendering(field)
        verify(words.lineCount >= 2, "the long line wraps")
        verify(rightEdgeIn(words, field) <= field.width + 0.5)
        verify(field.implicitHeight > 22 + 40 + 22)
        verify(field.implicitHeight >= 22 + 40 + 7 + words.height - 0.5)
    }

    // ---- Field: a helper line ----

    function test_field_helper_gives_way_to_the_error() {
        var field = make(fieldComponent, { label: "Password", helper: "At least 8 characters", echoMode: TextInput.Password })
        verify(shown(field, "fieldHelper"))
        compare(findChild(field, "fieldHelper").text, "At least 8 characters")
        verify(sameColour(findChild(field, "fieldHelper").color, Glasshouse.Tokens.text3))
        compare(field.implicitHeight, 22 + 40 + Math.max(22, 7 + findChild(field, "fieldHelper").height))
        if (Qt.platform.os === "osx")
            compare(field.implicitHeight, 22 + 40 + 22)
        field.error = "Use at least 8 characters."
        verify(!shown(field, "fieldHelper"))
        verify(shown(field, "fieldError"))
        compare(findChild(field, "fieldError").text, "Use at least 8 characters.")
        verify(sameColour(findChild(field, "fieldError").color, Glasshouse.Tokens.redText))
    }

    // ---- Field: a link at the end of the error line ----

    function test_field_error_action_data() {
        return [ { tag: "340", w: 340 }, { tag: "256", w: 256 } ]
    }
    function test_field_error_action(data) {
        var field = make(fieldComponent, { label: "Email", width: data.w, text: "sam@example.test",
                                           error: "This email already has an account.", errorAction: "Sign in instead" })
        var act = findChild(field, "fieldErrorAction")
        verify(shown(field, "fieldErrorAction"))
        compare(act.text, "Sign in instead")
        compare(act.Accessible.name, "Sign in instead")
        var words = findChild(field, "fieldError")
        verify(rightEdgeIn(words, field) <= field.width + 0.5)
        verify(rightEdgeIn(act, field) <= field.width + 0.5, "the link stays inside the field's width")
        var c = counted(field, ["errorActionPressed"])
        pressThreeWays(act)
        compare(c.errorActionPressed, 3)
        field.error = ""
        verify(!shown(field, "fieldErrorAction"))
    }

    function test_field_error_action_goes_below_when_the_line_is_full() {
        var field = make(fieldComponent, { label: "Email", width: 256, error: longError, errorAction: "Sign in instead" })
        var act = findChild(field, "fieldErrorAction")
        var words = findChild(field, "fieldError")
        verify(act.mapToItem(field, 0, 0).y >= words.mapToItem(field, 0, words.height).y - 8)
        verify(field.implicitHeight >= act.mapToItem(field, 0, act.height).y - 6)
    }

    // ---- Field: the eye ----

    function test_field_eye_shows_and_hides_without_losing_the_words_or_the_cursor() {
        var field = make(fieldComponent, { label: "Password", echoMode: TextInput.Password, revealable: true,
                                           revealLabel: "Show password", concealLabel: "Hide password",
                                           revealName: "welcomeShowPassword" })
        var eye = findChild(field, "welcomeShowPassword")
        verify(eye !== null)
        verify(shown(field, "welcomeShowPassword"))
        compare(eye.Accessible.name, "Show password")
        var input = inputOf(field)
        verify(input.anchors.rightMargin >= eye.width)
        field.takeFocus()
        keyClick(Qt.Key_L); keyClick(Qt.Key_A); keyClick(Qt.Key_N); keyClick(Qt.Key_T)
        compare(input.text, "lant")
        keyClick(Qt.Key_Left)
        compare(input.cursorPosition, 3)
        compare(input.echoMode, TextInput.Password)
        mouseClick(eye)
        verify(field.revealed)
        compare(input.echoMode, TextInput.Normal)
        compare(input.text, "lant")
        compare(input.cursorPosition, 3)
        verify(input.activeFocus, "the keyboard stays in the field")
        compare(eye.Accessible.name, "Hide password")
        keyClick(Qt.Key_E)
        compare(input.text, "lanet")
        // from the keyboard: Tab reaches the eye, Space hides the words again
        keyClick(Qt.Key_Tab)
        verify(eye.activeFocus)
        keyClick(Qt.Key_Space)
        verify(!field.revealed)
        compare(input.echoMode, TextInput.Password)
        compare(input.text, "lanet")
        compare(input.cursorPosition, 4)
        compare(eye.Accessible.name, "Show password")
    }

    // ---- Field: the soft selection the card's drawings have; off for every other page ----

    function test_field_selection_is_soft_only_when_asked() {
        var plain = make(fieldComponent, { label: "Server address", text: "192.0.2.10" })
        var input = inputOf(plain)
        verify(sameColour(input.selectionColor, Glasshouse.Tokens.accent), "another page keeps the full accent")
        verify(sameColour(input.selectedTextColor, Qt.rgba(1, 1, 1, 1)), "and white words")
        var soft = make(fieldComponent, { label: "Password", echoMode: TextInput.Password, text: "lanterns",
                                          softSelection: true, y: 200 })
        var softInput = inputOf(soft)
        var a = Glasshouse.Tokens.accent
        verify(sameColour(softInput.selectionColor, Qt.rgba(a.r, a.g, a.b, 0.38)), "the accent at reduced strength")
        verify(sameColour(softInput.selectedTextColor, Glasshouse.Tokens.text), "the words keep their colour")
        soft.takeFocus()
        soft.selectAll()
        compare(softInput.selectedText, "lanterns")
    }

    // ---- Field: the error, or else the helper, is what a screen reader hears after the name ----

    function test_field_error_or_helper_is_its_description() {
        var field = make(fieldComponent, { label: "Password", echoMode: TextInput.Password, helper: "At least 8 characters" })
        var input = inputOf(field)
        compare(input.Accessible.name, "Password")
        compare(input.Accessible.description, "At least 8 characters")
        field.error = "Use at least 8 characters."
        compare(input.Accessible.description, "Use at least 8 characters.")
        compare(input.Accessible.name, "Password", "the name is not changed")
        field.error = ""
        compare(input.Accessible.description, "At least 8 characters")
        var plain = make(fieldComponent, { label: "Server address", y: 200 })
        compare(inputOf(plain).Accessible.description, "")
        plain.error = "An address has no spaces in it."
        compare(inputOf(plain).Accessible.description, "An address has no spaces in it.")
        compare(inputOf(plain).Accessible.name, "Server address")
    }

    // ---- Field: a name for a screen reader other than the label, only when asked ----

    function test_field_spoken_name_wins_over_the_label_only_when_set() {
        var field = make(fieldComponent, { label: "Or type its address", spokenName: "Server address" })
        compare(inputOf(field).Accessible.name, "Server address")
        compare(findChild(field, "fieldLabel").text, "Or type its address", "the label shown is not changed")
        field.spokenName = ""
        compare(inputOf(field).Accessible.name, "Or type its address")
    }

    // ---- Field: a password that can be shown keeps its hints to the system while shown ----

    function test_field_revealable_keeps_its_hints_while_shown() {
        var wanted = Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        var field = make(fieldComponent, { label: "Password", echoMode: TextInput.Password, revealable: true,
                                           revealLabel: "Show password", concealLabel: "Hide password" })
        var input = inputOf(field)
        compare(input.inputMethodHints & wanted, wanted, "hidden")
        field.revealed = true
        compare(input.echoMode, TextInput.Normal)
        compare(input.inputMethodHints & wanted, wanted, "shown in clear: still sensitive, no prediction, no capitals")
        var plain = make(fieldComponent, { label: "Server address", y: 200 })
        compare(inputOf(plain).inputMethodHints, Qt.ImhNone, "a field that cannot be shown is as it was")
    }

    function test_field_eye_absent_unless_asked() {
        var field = make(fieldComponent, { label: "Password", echoMode: TextInput.Password })
        verify(!shown(field, "fieldReveal"))
        field.revealed = true                             // without the eye nothing is shown
        compare(inputOf(field).echoMode, TextInput.Password)
    }

    // ---- Field: a refused password is selected, not emptied; busy is read-only, not dim ----

    function test_field_select_all_and_read_only_without_dimming() {
        var field = make(fieldComponent, { label: "Password", echoMode: TextInput.Password, text: "lanterns" })
        var input = inputOf(field)
        field.takeFocus()
        field.selectAll()
        compare(input.selectedText, "lanterns")
        compare(field.text, "lanterns")
        field.readOnly = true
        compare(field.opacity, 1)
        verify(field.enabled)
        keyClick(Qt.Key_X)
        compare(field.text, "lanterns")
        field.readOnly = false
        field.selectAll()                                 // typing over the selected words replaces them
        keyClick(Qt.Key_X)
        compare(field.text, "x")
    }
}
