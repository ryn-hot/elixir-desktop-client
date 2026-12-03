import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/Plain.js" as Plain
import "support" as Support

// The controls the rebuilt Settings screen is made of. What matters about them: a control shows
// what is true and does not change itself, a request is tied to the press that caused it, a
// second press while it runs does nothing, and what went wrong is said beside the control.
TestCase {
    id: testCase
    name: "GlasshouseControls"
    when: windowShown

    Support.TicketClient {
        id: apiClient
        property bool refused: false
        function save(value) { note("save", [value]) }
    }

    Window {
        id: testWindow
        width: 900; height: 600
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: toggleComponent; Glasshouse.Toggle { x: 40; y: 40 } }
    Component { id: checkComponent; Glasshouse.Check { x: 40; y: 40; text: "Movies in English" } }
    Component { id: segmentedComponent; Glasshouse.Segmented { x: 40; y: 40; options: ["Any", "Prefer", "Hold back"] } }
    Component {
        id: selectComponent
        Glasshouse.Select {
            x: 40; y: 40; width: 200
            options: [{ value: "prompt", label: "Show a Skip button" }, { value: "auto", label: "Skip by itself" }, { value: "disabled", label: "Do nothing" }]
            value: "prompt"
        }
    }
    Component { id: numberComponent; Glasshouse.NumberBox { x: 40; y: 40; from: 0; to: 120; value: 10; unit: "seconds"; pause: 60 } }
    Component { id: askComponent; Glasshouse.Ask { failWords: "Could not save." } }
    Component { id: sheetComponent; Glasshouse.ConfirmSheet {} }
    Component {
        id: rowComponent
        Glasshouse.SettingsRow {
            id: row
            width: 700
            title: "Play the next episode automatically"
            help: "When an episode ends, the next one starts after a short wait."
            property alias toggle: toggle
            property alias saving: saving
            property bool on: false
            ask: saving
            Glasshouse.Ask { id: saving; failWords: "Could not save." }
            Glasshouse.Toggle {
                id: toggle
                checked: row.on
                busy: saving.busy; working: saving.slow
                onAsked: function(wanted) { saving.run(function() { apiClient.save(wanted) }) }
            }
        }
    }
    Component {
        id: sheetComponent2
        Glasshouse.Sheet {
            id: sheet
            title: "Add your own VPN"
            subtitle: "Step 1 of 3"
            Column {
                width: sheet.innerWidth
                Glasshouse.Txt { text: "Which company is your VPN from?" }
                Item { width: 1; height: 120 }
            }
            footer: [
                Glasshouse.Btn { objectName: "sheetCancel"; text: "Cancel"; onClicked: sheet.close() },
                Glasshouse.Btn { objectName: "sheetNext"; text: "Next"; variant: "primary" }
            ]
        }
    }
    Component { id: textBoxComponent; Glasshouse.TextBox { x: 40; y: 40; width: 420; label: "Settings from your VPN company"; placeholder: "Paste the text here" } }
    Component { id: subRowComponent; Glasshouse.SubRow { width: 500; title: "Living room"; detail: "192.168.1.20"; Glasshouse.StatusWord { text: "Answers" } } }
    Component {
        id: menuOverButtonComponent
        Item {
            width: 300; height: 220
            property int under: 0
            property alias select: select
            Glasshouse.Select {
                id: select
                x: 20; y: 10; width: 200
                options: ["First", "Second", "Third"]
                value: "First"
            }
            // what lies under the open menu
            Glasshouse.Btn { objectName: "underMenu"; x: 20; y: 52; width: 270; height: 160; text: "Under the menu"; onClicked: parent.under += 1 }
        }
    }
    Component { id: fieldComponent; Glasshouse.Field { x: 40; y: 40; width: 260; fieldH: 44; placeholder: "http://192.168.1.10:44301"; name: "Server address" } }
    Component {
        id: subRowAskComponent
        Glasshouse.SubRow {
            id: line
            width: 520
            title: "Torrentio"; detail: "Finds downloads of movies"
            property alias toggle: lineToggle
            property alias saving: lineAsk
            property bool on: true
            ask: lineAsk
            Glasshouse.Ask { id: lineAsk; failWords: "Could not turn it off." }
            Glasshouse.Toggle {
                id: lineToggle
                checked: line.on
                busy: lineAsk.busy
                onAsked: function(wanted) { lineAsk.run(function() { apiClient.save(wanted) }) }
            }
        }
    }
    Component {
        id: stackedRowComponent
        Glasshouse.SettingsRow {
            id: stackedRow
            width: 700
            stacked: true
            title: "Servers at home"; help: "Elixir servers this computer can see on your home network."
            actions: [ Glasshouse.Btn { objectName: "rowAction"; text: "Look again" } ]
            Item { objectName: "rowList"; width: stackedRow.innerWidth; height: 60 }
        }
    }
    Component { id: navComponent; Glasshouse.NavItem { x: 40; y: 60; width: 200; label: "Home"; icon: "home" } }
    Component { id: iconBtnComponent; Glasshouse.IconBtn { x: 40; y: 40; icon: "close"; label: "Close" } }
    Component { id: plainBtnComponent; Glasshouse.Btn { x: 40; y: 90; text: "Look again" } }
    Component { id: listRowComponent; Glasshouse.ListRow { width: 320; title: "Downloads & privacy"; summary: "Protected by the built-in VPN" } }
    SignalSpy { id: spy }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        testWindow.requestActivate()                     // key presses go to the window that is active
        tryCompare(testWindow, "active", true)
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

    function test_a_switch_asks_and_does_not_flip_itself() {
        var toggle = make(toggleComponent)
        watch(toggle, "asked")
        mouseClick(toggle)
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], true)        // it asks for the other position
        verify(!toggle.checked)                         // and stays where it is until told
        toggle.checked = true
        mouseClick(toggle)
        compare(spy.signalArguments[1][0], false)
        verify(toggle.checked)
    }

    function test_a_busy_or_locked_switch_asks_for_nothing() {
        var toggle = make(toggleComponent, { busy: true })
        watch(toggle, "asked")
        mouseClick(toggle)
        toggle.forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(spy.count, 0)
        toggle.busy = false
        toggle.locked = true
        mouseClick(toggle)
        compare(spy.count, 0)
        toggle.locked = false
        keyClick(Qt.Key_Space)                           // the keyboard asks as a click does
        compare(spy.count, 1)
    }

    function test_a_checkbox_asks_and_does_not_tick_itself() {
        var check = make(checkComponent)
        watch(check, "asked")
        mouseClick(check, 8, 10)
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], true)
        verify(!check.checked)
        check.radio = true
        check.checked = true
        mouseClick(check, 8, 10)                         // a radio button that is on has nothing to ask
        compare(spy.count, 1)
    }

    function test_a_segmented_control_asks_for_the_segment_pressed() {
        var control = make(segmentedComponent)
        watch(control, "picked")
        var segments = []
        for (var i = 0; i < 3; ++i) {
            segments.push(findSegment(control, i))
        }
        mouseClick(segments[2])
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], 2)
        compare(control.index, 0)                        // it has not moved by itself
        mouseClick(segments[0])                          // the one that is on asks for nothing
        compare(spy.count, 1)
        control.busy = true
        mouseClick(segments[1])
        compare(spy.count, 1)
    }
    function findSegment(control, wanted) {
        var found = null
        function walk(item) {
            if (item.objectName === "segment" && item.index === wanted) { found = item; return }
            for (var i = 0; i < item.children.length && found === null; ++i) walk(item.children[i])
        }
        walk(control)
        verify(found !== null)
        return found
    }

    function test_a_choice_shows_what_is_true_and_asks_for_the_one_picked() {
        var select = make(selectComponent)
        compare(findChild(select, "selectValue").text, "Show a Skip button")
        watch(select, "picked")
        mouseClick(select)
        tryVerify(function() { return select.open })
        var panel = findPanel(select)
        verify(panel !== null)
        compare(panel.index, 0)                          // the tick is on what is true
        panel.picked(1)
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], "auto")
        tryVerify(function() { return !select.open })
        compare(findChild(select, "selectValue").text, "Show a Skip button")   // not changed by itself
        select.value = "auto"
        compare(findChild(select, "selectValue").text, "Skip by itself")
        // picking what is already true asks for nothing
        select.openMenu()
        tryVerify(function() { return select.open })
        panel.picked(1)
        compare(spy.count, 1)
        tryVerify(function() { return !select.open })
    }
    function findPanel(select) {
        // the menu's panel lives in the window's overlay while the menu is open
        var overlay = select.Overlay.overlay
        return overlay ? findChild(overlay, "selectPanel") : null
    }

    function test_a_choice_can_be_made_from_the_keyboard() {
        var select = make(selectComponent)
        watch(select, "picked")
        select.forceActiveFocus()
        keyClick(Qt.Key_Down)                            // opens
        tryVerify(function() { return select.open })
        keyClick(Qt.Key_Down)                            // from "Show a Skip button" to the next
        keyClick(Qt.Key_Return)
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], "auto")
        tryVerify(function() { return !select.open })
        select.openMenu()
        tryVerify(function() { return select.open })
        keyClick(Qt.Key_Escape)                          // Escape closes and asks for nothing
        tryVerify(function() { return !select.open })
        compare(spy.count, 1)
    }

    function test_a_choice_shows_a_value_that_is_none_of_its_options() {
        var select = make(selectComponent, { value: "ask_each_time", placeholder: "Something else" })
        compare(select.current, -1)
        compare(findChild(select, "selectValue").text, "Something else")
        select.busy = true
        select.openMenu()
        wait(30)
        verify(!select.open)                             // nothing to choose while a change is on its way
    }

    function test_a_number_is_asked_for_once_after_the_person_stops() {
        var box = make(numberComponent)
        watch(box, "committed")
        var plus = findChild(box, "numberPlus")
        mouseClick(plus)
        mouseClick(plus)
        mouseClick(plus)
        compare(findChild(box, "numberInput").text, "13")   // it shows their number while they change it
        compare(spy.count, 0)                               // and has not asked yet
        tryCompare(spy, "count", 1)
        compare(spy.signalArguments[0][0], 13)
        tryCompare(findChild(box, "numberInput"), "text", "10")   // nobody took it up: back to what is true
        wait(120)
        compare(spy.count, 1)
    }

    function test_a_number_keeps_the_persons_figure_until_the_answer() {
        var box = make(numberComponent)
        watch(box, "committed")
        box.committed.connect(function() { box.busy = true })   // the owner starts a request
        var input = findChild(box, "numberInput")
        mouseClick(findChild(box, "numberMinus"))
        tryCompare(spy, "count", 1)
        compare(spy.signalArguments[0][0], 9)
        wait(30)
        compare(input.text, "9")                             // still theirs while the request is out
        verify(!findChild(box, "numberPlus").enabled)        // and nothing more can be asked
        box.value = 9
        box.busy = false
        compare(input.text, "9")
        compare(box.draft, undefined)
    }

    function test_a_typed_number_is_kept_in_range_and_asked_for_on_return() {
        var box = make(numberComponent)
        watch(box, "committed")
        var input = findChild(box, "numberInput")
        mouseClick(input)
        verify(input.activeFocus)
        input.selectAll()
        keyClick(Qt.Key_4); keyClick(Qt.Key_5)
        compare(spy.count, 0)                                // typing alone asks for nothing
        keyClick(Qt.Key_Return)
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], 45)
        input.selectAll()
        keyClick(Qt.Key_1); keyClick(Qt.Key_0)               // the same as what is true: nothing to ask
        keyClick(Qt.Key_Return)
        compare(spy.count, 1)
    }

    function test_a_number_can_say_a_value_in_words() {
        var box = make(numberComponent, { from: 1, to: 20, value: 0, unit: "episodes",
                                          words: function(saved) { return saved === 0 ? "0: never" : "" } })
        compare(findChild(box, "numberWords").text, "0: never")
        verify(findChild(box, "numberWords").visible)
        verify(!findChild(box, "numberUnit").visible)
        verify(!findChild(box, "numberMinus").enabled)       // below the range already
        watch(box, "committed")
        mouseClick(findChild(box, "numberPlus"))
        tryCompare(spy, "count", 1)
        compare(spy.signalArguments[0][0], 1)                // the first step lands inside the range
    }

    function test_a_request_is_tied_to_its_press_and_runs_once() {
        var ask = make(askComponent)
        watch(ask, "finished")
        verify(ask.run(function() { apiClient.save(1) }))
        verify(ask.busy)
        verify(!ask.run(function() { apiClient.save(2) }))   // a second press while it runs does nothing
        compare(apiClient.sent("save"), 1)
        compare(apiClient.outsideTickets, 0)
        verify(!ask.slow)
        tryVerify(function() { return ask.slow })            // after a moment it is time for a spinner
        apiClient.answer()
        verify(!ask.busy)
        verify(!ask.slow)
        verify(ask.done)
        compare(ask.error, "")
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], true)
    }

    function test_a_failed_request_says_why_and_can_be_sent_again() {
        var ask = make(askComponent)
        ask.run(function() { apiClient.save(7) })
        apiClient.answer("The server said no")
        verify(!ask.busy)
        verify(!ask.done)
        compare(ask.error, "Could not save. The server said: \u201CThe server said no\u201D.")   // the server's words, marked as the server's
        verify(ask.retry())
        compare(apiClient.sent("save"), 2)
        compare(apiClient.last("save").args[0], 7)           // the same again
        compare(ask.error, "")                               // the old complaint goes while it asks again
        apiClient.answer()
        verify(ask.done)
    }

    function test_an_answer_for_another_press_is_not_taken() {
        var first = make(askComponent)
        var second = make(askComponent)
        first.run(function() { apiClient.save(1) })
        second.run(function() { apiClient.save(2) })
        apiClient.answer("No", apiClient.calls[1].ticket)    // the second one's answer
        verify(first.busy)
        compare(first.error, "")
        compare(second.error, "Could not save. The server said: \u201CNo\u201D.")
        apiClient.answer()
        verify(first.done)
    }

    // The owner heard, by a signal, that the server answered the press; the ticket still waits
    // for lists the client fetches afterwards.
    function test_a_released_request_is_over_and_its_ticket_s_end_says_nothing_more() {
        var ask = make(askComponent, { patience: 40, limit: 150 })
        watch(ask, "finished")
        compare(ask.release(), 0)                            // nothing out: nothing to release
        verify(!ask.done)
        ask.run(function() { apiClient.save(1) })
        var ticket = apiClient.calls[0].ticket
        compare(ask.release(), ticket)
        verify(!ask.busy)
        verify(!ask.slow)
        verify(ask.done)
        compare(ask.error, "")
        wait(260)                                            // neither patience nor the limit speaks for it now
        verify(!ask.waiting)
        compare(ask.error, "")
        apiClient.answer("The list could not be fetched", ticket)
        compare(ask.error, "")                               // the ticket's end is the owner's business
        compare(spy.count, 0)
        verify(ask.run(function() { apiClient.save(2) }))    // and the next press is a new one
        apiClient.answer()
        compare(spy.count, 1)
    }

    function test_a_request_that_sent_nothing_is_a_failure_not_a_wait() {
        var ask = make(askComponent)
        ask.run(function() {})                                // the call turned itself away
        verify(ask.busy)
        tryVerify(function() { return !ask.busy })
        compare(ask.error, "Could not save.")
    }

    function test_a_request_that_takes_long_says_so_and_still_waits_for_its_answer() {
        var ask = make(askComponent, { patience: 80, stillGoing: "Still looking. This can take minutes." })
        ask.run(function() { apiClient.save(1) })
        tryVerify(function() { return ask.waiting })
        verify(ask.busy)                                     // still out: asking again would start it twice
        verify(!ask.run(function() { apiClient.save(2) }))
        compare(ask.error, "")                               // long is not wrong
        apiClient.answer()                                   // the late answer is taken
        verify(!ask.busy)
        verify(!ask.waiting)
        verify(ask.done)
    }

    function test_a_request_is_given_up_after_its_limit() {
        var ask = make(askComponent, { patience: 30, limit: 120 })
        watch(ask, "finished")
        ask.run(function() { apiClient.save(1) })
        tryVerify(function() { return !ask.busy })
        verify(!ask.waiting)
        compare(ask.error, "No answer came. Check whether it happened before you try again.")
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], false)
        verify(spy.signalArguments[0][1].waiting)            // not the server's answer: the work may still go on
        apiClient.answer()                                   // an answer that comes after that is nobody's
        verify(!ask.done)
        compare(spy.count, 1)
    }

    function test_a_good_answer_that_says_no_is_a_failure() {
        var ask = make(askComponent, { judge: function(result) { return apiClient.refused ? "The server would not switch." : "" } })
        watch(ask, "finished")
        apiClient.refused = true
        ask.run(function() { apiClient.save(1) })
        apiClient.answer()                                   // the reply itself went well
        verify(!ask.done)
        compare(ask.error, "The server would not switch.")
        compare(spy.signalArguments[0][0], false)
        apiClient.refused = false
        ask.retry()
        apiClient.answer()
        verify(ask.done)
        compare(ask.error, "")
    }

    function test_a_failure_can_be_put_in_plain_words() {
        var ask = make(askComponent, { explain: function(result) {
            return String(result.failures[0].message).indexOf("api_key") >= 0 ? "This source needs an account first." : ""
        } })
        ask.run(function() { apiClient.save(1) })
        apiClient.answer("instance:1234:api_key")
        compare(ask.error, "This source needs an account first.")   // not the server's own words
        ask.retry()
        apiClient.answer("The disk is full")
        compare(ask.error, "Could not save. The server said: \u201CThe disk is full\u201D.")   // nothing better to say: the usual words
    }

    function test_an_owner_can_say_how_it_went() {
        var ask = make(askComponent)
        ask.fail("Usenet changed, but torrents did not.")
        compare(ask.error, "Usenet changed, but torrents did not.")
        verify(!ask.done)
        ask.succeed()
        verify(ask.done)
        compare(ask.error, "")
        tryVerify(function() { return !ask.done }, 4000)     // "done" fades by itself, as after a request
    }

    function test_a_row_says_saved_or_what_went_wrong_beside_itself() {
        var row = make(rowComponent)
        var toggle = row.toggle
        mouseClick(toggle)
        compare(apiClient.sent("save"), 1)
        compare(apiClient.last("save").args[0], true)
        verify(toggle.busy)
        verify(!toggle.checked)                              // the switch waits for the server
        mouseClick(toggle)                                   // a second press sends nothing
        compare(apiClient.sent("save"), 1)
        verify(!findChild(row, "rowSaved").visible)
        row.on = true                                        // the server's answer arrives...
        apiClient.answer()
        verify(toggle.checked)
        verify(findChild(row, "rowSaved").visible)           // ...and the row says so
        compare(findChild(row, "rowSaved").text, "Saved")
        verify(!findChild(row, "rowProblem").visible)

        mouseClick(toggle)
        apiClient.answer("The server is busy")
        verify(toggle.checked)                               // a refused change leaves the switch where it was
        verify(findChild(row, "rowProblem").visible)
        compare(findChild(row, "rowProblemText").text, "Could not save. The server said: \u201CThe server is busy\u201D.")
        verify(!findChild(row, "rowSaved").visible)
        var again = findChild(row, "rowTryAgain")
        verify(again.visible)
        waitForRendering(row)
        mouseClick(again)
        compare(apiClient.sent("save"), 3)
        compare(apiClient.last("save").args[0], false)       // the change that failed, again
    }

    function test_a_row_kept_on_this_computer_can_say_saved_without_a_request() {
        var row = make(rowComponent)
        verify(!findChild(row, "rowSaved").visible)
        row.noteSaved()
        verify(findChild(row, "rowSaved").visible)
        compare(apiClient.calls.length, 0)
    }

    function test_the_question_sheet_does_nothing_until_agreed_to() {
        var sheet = make(sheetComponent)
        var done = 0, refused = 0
        sheet.ask({ title: "Sign out of this server?", message: "You will need to sign in again.",
                    confirmText: "Sign out", destructive: true,
                    accepted: function() { done += 1 }, rejected: function() { refused += 1 } })
        tryVerify(function() { return sheet.opened })
        compare(findChild(sheet.contentItem, "confirmTitle").text, "Sign out of this server?")
        compare(findChild(sheet.contentItem, "confirmAccept").text, "Sign out")
        verify(findChild(sheet.contentItem, "confirmCancel").activeFocus)   // the safe button has the keyboard
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !sheet.visible })
        compare(done, 0)
        compare(refused, 1)

        sheet.ask({ title: "Stop this video?", confirmText: "Stop", accepted: function() { done += 1 }, rejected: function() { refused += 1 } })
        tryVerify(function() { return sheet.opened })
        mouseClick(findChild(sheet.contentItem, "confirmAccept"))
        compare(done, 1)
        tryVerify(function() { return !sheet.visible })
        compare(refused, 1)                                  // agreeing is not refusing
    }

    function test_a_task_panel_holds_its_steps_and_cannot_be_closed_while_busy() {
        var sheet = make(sheetComponent2)
        sheet.open()
        tryVerify(function() { return sheet.opened })
        compare(findChild(sheet.contentItem, "sheetTitle").text, "Add your own VPN")
        compare(findChild(sheet.contentItem, "sheetSubtitle").text, "Step 1 of 3")
        verify(findChild(sheet.contentItem, "sheetNext").visible)
        verify(findChild(sheet.contentItem, "sheetBody").height >= 120)
        sheet.busy = true                                    // a request is out: the answer must not be lost
        keyClick(Qt.Key_Escape)
        wait(60)
        verify(sheet.opened)
        verify(!findChild(sheet.contentItem, "sheetClose").enabled)
        sheet.busy = false
        mouseClick(findChild(sheet.contentItem, "sheetClose"))
        tryVerify(function() { return !sheet.visible })
        sheet.open()
        tryVerify(function() { return sheet.opened })
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !sheet.visible })
        sheet.open()
        tryVerify(function() { return sheet.opened })
        mouseClick(findChild(sheet.contentItem, "sheetCancel"))
        tryVerify(function() { return !sheet.visible })
    }

    function test_a_text_box_takes_pasted_text_and_can_keep_a_secret_out_of_sight() {
        var box = make(textBoxComponent)
        var input = findChild(box, "textBoxInput")
        watch(box, "edited")
        verify(findChild(box, "textBoxHint").visible)
        compare(findChild(box, "textBoxHint").text, "Paste the text here")
        mouseClick(box, 60, 60)
        tryCompare(input, "activeFocus", true)
        keyClick(Qt.Key_A); keyClick(Qt.Key_B)
        compare(box.text, "ab")
        compare(spy.count, 2)                                // the person's typing is reported
        compare(spy.signalArguments[1][0], "ab")
        verify(!findChild(box, "textBoxHint").visible)
        box.text = "[Interface]\nPrivateKey = abc\nAddress = 10.0.0.2"
        compare(box.lines, 3)
        compare(spy.count, 3)                                // typed into while it has the keyboard
        // a secret is readable while the box has the keyboard, and not left on screen afterwards
        box.secret = true
        compare(input.opacity, 1)
        verify(!findChild(box, "textBoxKept").visible)
        var other = make(toggleComponent, { x: 500, y: 300 })
        other.forceActiveFocus()
        tryCompare(input, "activeFocus", false)
        compare(input.opacity, 0)
        verify(findChild(box, "textBoxKept").visible)
        compare(findChild(box, "textBoxKept").text, "Pasted: 3 lines. Click to see them.")
        box.error = "This does not look like VPN settings."
        compare(findChild(box, "textBoxError").text, "This does not look like VPN settings.")
        box.clear()
        compare(box.text, "")
        verify(findChild(box, "textBoxHint").visible)
    }

    function test_a_list_line_shows_a_title_a_detail_and_its_control() {
        var row = make(subRowComponent)
        compare(findChild(row, "subRowTitle").text, "Living room")
        compare(findChild(row, "subRowDetail").text, "192.168.1.20")
        verify(!findChild(row, "subRowProblem").visible)
        row.problem = "Not answering."
        verify(findChild(row, "subRowProblem").visible)
        compare(findChild(row, "statusWord").text, "Answers")
    }

    function test_a_click_on_the_menu_does_not_press_what_lies_under_it() {
        var both = make(menuOverButtonComponent)
        var select = both.select
        watch(select, "picked")
        mouseClick(select)
        tryVerify(function() { return select.open })
        var panel = findPanel(select)
        var options = []
        function walk(item) {
            if (item.objectName === "menuOption") options.push(item)
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(panel)
        compare(options.length, 3)
        // the second option sits over the button
        var at = options[1].mapToItem(both, options[1].width / 2, options[1].height / 2)
        var button = findChild(both, "underMenu")
        verify(at.y > button.y && at.y < button.y + button.height, "the option is over the button")
        mouseClick(options[1])
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], "Second")
        tryVerify(function() { return !select.menuShowing })
        compare(both.under, 0)                               // the click was the menu's alone
        mouseClick(button)                                   // and with the menu gone the button works
        compare(both.under, 1)
        // a click beside the open menu closes it and presses nothing
        mouseClick(select)
        tryVerify(function() { return select.open })
        mouseClick(both, 296, 216)
        tryVerify(function() { return !select.menuShowing })
        // every part of every option, and the menu's own edge, are the menu's alone
        var spots = [[options[2], 6], [options[2], options[2].width - 6], [options[0], options[0].width - 3], [panel, 2], [panel, panel.width - 2]]
        for (var k = 0; k < spots.length; ++k) {
            mouseClick(select)
            tryVerify(function() { return select.open })
            mouseClick(spots[k][0], spots[k][1], spots[k][0] === panel ? panel.height - 2 : 14)
            if (spots[k][0] === panel) {
                keyClick(Qt.Key_Escape)                      // a press on the edge picks nothing and closes nothing
            }
            tryVerify(function() { return !select.menuShowing })
            compare(both.under, 1, "spot " + k)
        }
        mouseClick(select)
        tryVerify(function() { return select.open })
        var picks = spy.count
        var beside = button.mapToItem(panel, 255, 145)       // a part of the button the menu does not cover
        verify(beside.x > panel.width || beside.y > panel.height, "the point is beside the menu")
        mouseClick(button, 255, 145)
        tryVerify(function() { return !select.menuShowing })
        compare(spy.count, picks)                            // nothing was picked
        compare(both.under, 1)                               // and the button was not pressed
    }

    function test_a_text_field_takes_the_keyboard_wherever_it_is_clicked() {
        var field = make(fieldComponent)
        var accepted = 0, cancelled = 0
        field.accepted.connect(function() { accepted += 1 })
        field.cancelled.connect(function() { cancelled += 1 })
        mouseClick(field, 130, 4)                            // in the box, above the line of text
        tryCompare(field, "focused", true)
        keyClick(Qt.Key_A)
        compare(field.text, "a")
        keyClick(Qt.Key_Return)
        compare(accepted, 1)
        keyClick(Qt.Key_Escape)
        compare(cancelled, 1)
    }

    // The box takes a press for itself, but not from its text: a drag across the text selects.
    function test_text_in_a_field_can_be_selected_by_dragging() {
        var field = make(fieldComponent)
        field.text = "http://192.168.1.10:44301"
        var input = null
        var look = function(item) {
            if (input === null && item.cursorPosition !== undefined && item.echoMode !== undefined) input = item
            for (var i = 0; i < item.children.length && input === null; ++i) look(item.children[i])
        }
        look(field)
        verify(input !== null)
        waitForRendering(field, 1000)
        var y = input.height / 2
        mousePress(input, 4, y)
        for (var x = 14; x <= 124; x += 10) {
            mouseMove(input, x, y, 5)
        }
        mouseRelease(input, 124, y)
        verify(input.activeFocus)
        verify(input.selectedText.length >= 5, "selected: \"" + input.selectedText + "\"")
        // and a press in the box away from the text still gives the field the keyboard
        var other = make(fieldComponent)
        other.y = 120
        mouseClick(other, 130, 4)
        tryCompare(other, "focused", true)
        verify(!input.activeFocus)
    }

    function test_a_click_beside_an_open_question_presses_nothing() {
        var both = make(menuOverButtonComponent)
        var sheet = make(sheetComponent)
        var done = 0
        sheet.ask({ title: "Stop this video?", confirmText: "Stop", accepted: function() { done += 1 } })
        tryVerify(function() { return sheet.opened })
        var button = findChild(both, "underMenu")
        mouseClick(button)                                   // on the dimmed window, where a button is
        mouseClick(both.select)
        wait(30)
        compare(both.under, 0)
        verify(!both.select.open)
        verify(sheet.opened)                                 // and the question is still there to be answered
        mouseClick(findChild(sheet.contentItem, "confirmAccept"))
        compare(done, 1)
        tryVerify(function() { return !sheet.visible })
        mouseClick(button)
        compare(both.under, 1)
    }

    function test_a_list_line_says_how_its_own_change_went() {
        var line = make(subRowAskComponent)
        mouseClick(line.toggle)
        compare(apiClient.sent("save"), 1)
        verify(!findChild(line, "subRowSaved").visible)
        line.on = false
        apiClient.answer()
        verify(findChild(line, "subRowSaved").visible)       // "Saved", on this line
        verify(!findChild(line, "subRowFailure").visible)
        mouseClick(line.toggle)
        apiClient.answer("Connection refused")
        verify(findChild(line, "subRowFailure").visible)
        compare(findChild(line, "subRowFailureText").text, "Could not turn it off. The server did not answer.")
        var again = findChild(line, "subRowTryAgain")
        verify(again.visible)
        waitForRendering(line)
        mouseClick(again)
        compare(apiClient.sent("save"), 3)
        apiClient.answer()
        verify(!findChild(line, "subRowFailure").visible)
    }

    function test_a_narrow_list_line_puts_its_controls_under_its_words() {
        var line = make(subRowAskComponent)
        verify(!line.narrow)
        var wide = line.height
        line.width = 240
        tryVerify(function() { return line.narrow })
        verify(line.height > wide)
        var title = findChild(line, "subRowTitle")
        verify(line.toggle.mapToItem(line, 0, 0).y > title.mapToItem(line, 0, 0).y + title.height - 1)
        compare(title.width, 240)                            // the words have the whole width
    }

    function test_a_change_that_worked_while_the_list_after_it_failed_is_saved_not_failed() {
        var row = make(rowComponent)
        mouseClick(row.toggle)
        row.on = true
        // the request itself worked; only what the client fetched by itself afterwards failed
        apiClient.answer("Connection refused", undefined, "/api/v1/list", true)
        verify(row.saving.done)
        verify(row.saving.stale)
        compare(row.saving.error, "")
        verify(findChild(row, "rowSaved").visible)
        verify(findChild(row, "rowStale").visible)
        compare(findChild(row, "rowStale").text, "What is shown here may be out of date.")
        verify(!findChild(row, "rowProblem").visible)
        row.saving.doneFor = 60
        row.saving.succeed(); row.saving.stale = true
        tryVerify(function() { return !row.saving.done })
        verify(findChild(row, "rowStale").visible)           // said until the next press, not only while "Saved" shows
        // a failure of the request itself is still a failure, whatever came after
        mouseClick(row.toggle)
        apiClient.answer("Connection refused")
        verify(!row.saving.done)
        verify(!row.saving.stale)
        verify(findChild(row, "rowProblem").visible)
    }

    function test_try_again_can_be_sent_another_way_or_not_offered() {
        var row = make(rowComponent)
        var asked = 0
        mouseClick(row.toggle)
        apiClient.answer("No")
        verify(findChild(row, "rowTryAgain").visible)
        // a change that asks the person first is asked for again, not simply sent again
        row.saving.retryVia = function() { asked += 1; return true }
        waitForRendering(row)
        mouseClick(findChild(row, "rowTryAgain"))
        compare(asked, 1)
        compare(apiClient.sent("save"), 1)
        row.saving.retryVia = null
        row.saving.canRetry = false
        verify(!findChild(row, "rowTryAgain").visible)
        verify(!row.saving.retry())
        compare(apiClient.sent("save"), 1)
    }

    function test_a_failure_is_said_in_the_apps_words_where_it_can_be() {
        var ask = make(askComponent)
        var cases = {
            "Connection refused": "Could not save. The server did not answer.",
            "Socket operation timed out": "Could not save. The server did not answer.",
            "Host media.example.test not found": "Could not save. The server did not answer.",
            "invalid or expired token": "Could not save. You are signed out.",
            "principal lacks the required capability": "Could not save. You are not allowed to do this.",
            "provider 'x' does not match binding kind 'external'.": "Could not save. The server said: \u201Cprovider 'x' does not match binding kind 'external'\u201D.",
            // the server's other words for a sign-in that is gone
            "session is no longer valid": "Could not save. You are signed out.",
            "invalid refresh token": "Could not save. You are signed out.",
            // the client's own words, and Qt's with the address in them, are not the server speaking
            "Download broker route response was not an object.": "Could not save. The server's answer could not be read.",
            "Error transferring http://192.168.1.20:44301/api/v1/x - server replied: Internal Server Error": "Could not save. Something went wrong on the server.",
            "Sign-out is in progress.": "Could not save. The app is signing in or out. Try again in a moment.",
            "Request failed.": "Could not save."
        }
        for (var message in cases) {
            ask.run(function() { apiClient.save(1) })
            apiClient.answer(message)
            compare(ask.error, cases[message], message)
        }
        ask.run(function() {})                               // nothing was sent: only the app's own words
        tryVerify(function() { return !ask.busy })
        compare(ask.error, "Could not save.")
    }

    // Two refusals come in words written to be shown as they are: the server's own for a person
    // who is not the one who runs it, and the app's own for a server that needs setting up. They
    // are given as they are, not quoted as the server's.
    function test_a_refusal_written_for_people_is_given_as_it_is() {
        var owner = "Only the person who runs this server can do that."
        var setUp = "This server needs setting up on its own computer before this can be changed. Ask the person who runs it."
        compare(Plain.reason(owner), owner)
        compare(Plain.reason("  " + owner + " "), owner)
        compare(Plain.reason(setUp), setUp)
        compare(Plain.refusal(owner), "owner")
        compare(Plain.refusal(setUp), "set-up")
        compare(Plain.refusal("Connection refused"), "")
        compare(Plain.refusal("Only the person who runs this server can do that, sometimes."), "")
        compare(Plain.reason("Only the person who runs this server can do that, sometimes."),
                "The server said: \u201COnly the person who runs this server can do that, sometimes\u201D.")
        var ask = make(askComponent)
        ask.run(function() { apiClient.save(1) })
        apiClient.answer(owner)
        compare(ask.error, "Could not save. Only the person who runs this server can do that.")
        ask.run(function() { apiClient.save(1) })
        apiClient.answer(setUp)
        compare(ask.error, "Could not save. " + setUp)
    }

    // The add-on store's own routes answer the same two refusals in their own words, which the
    // client does not rewrite there. They are known in one place and said plainly all the same.
    // A missing right is not one of them: it is said as it always was.
    function test_the_stores_own_refusals_are_said_plainly() {
        var owner = "Only the person who runs this server can do that."
        var setUp = "This server needs setting up on its own computer before this can be changed. Ask the person who runs it."
        var storeOwner = "current server owner authorization is required"
        var storeSetUp = "marketplace owner setup is ambiguous; trusted local setup is required"
        var lacksRight = "principal lacks the required capability"
        compare(Plain.storeOwnerSaid, storeOwner)
        compare(Plain.storeSetUpSaid, storeSetUp)
        compare(Plain.storeRefusal(storeOwner), "owner")
        compare(Plain.storeRefusal("  " + storeOwner + " "), "owner")
        compare(Plain.storeRefusal(storeSetUp), "set-up")
        compare(Plain.storeRefusal(owner), "owner")
        compare(Plain.storeRefusal(setUp), "set-up")
        compare(Plain.storeRefusal(lacksRight), "")
        compare(Plain.storeRefusal("Connection refused"), "")
        compare(Plain.storeRefusal(""), "")
        compare(Plain.storeRefusal(null), "")
        compare(Plain.storeRefusal(storeOwner + " now"), "")
        compare(Plain.reason(storeOwner), owner)
        compare(Plain.reason(storeSetUp), setUp)
        compare(Plain.reason(lacksRight), "You are not allowed to do this.")
        // refusal() still knows only the two sentences written for people.
        compare(Plain.refusal(storeOwner), "")
        compare(Plain.refusal(storeSetUp), "")
        var ask = make(askComponent)
        ask.run(function() { apiClient.save(1) })
        apiClient.answer(storeSetUp)
        compare(ask.error, "Could not save. " + setUp)
    }

    // The words a person must never read, kept in one place, so that every page that would quote
    // the server's own sentence leaves out one that holds such a word. Plain.reason itself does
    // not use it: a page decides whether to quote.
    function test_the_words_a_person_must_never_read_are_kept_in_one_place() {
        verify(Plain.neverSaid instanceof RegExp)
        var never = ["an extension", "Marketplace", "an instance", "a blueprint", "reconcile", "the runtime",
                     "a container", "its manifest", "a capability", "capabilities", "the provider", "an endpoint",
                     "a token", "the payload", "a plugin", "the shop", "a Plugin", "SHOP"]
        for (var i = 0; i < never.length; ++i) {
            verify(Plain.neverSaid.test(never[i]), never[i])
        }
        var fine = ["Disk is full.", "The add-on store is not connected right now.", "Your VPN file is saved.",
                    "Something went wrong on the server.", ""]
        for (var f = 0; f < fine.length; ++f) {
            verify(!Plain.neverSaid.test(fine[f]), fine[f])
        }
        // Asked many times, it answers the same each time: it keeps no place between questions.
        for (var n = 0; n < 3; ++n) {
            verify(Plain.neverSaid.test("a plugin"))
        }
        compare(Plain.reason("The plugin could not start."), "The server said: “The plugin could not start”.")
    }

    function test_a_number_box_keeps_the_keyboard_while_its_change_is_saved() {
        var box = make(numberComponent)
        box.committed.connect(function() { box.busy = true })
        var input = findChild(box, "numberInput")
        mouseClick(input)
        tryCompare(input, "activeFocus", true)
        input.selectAll()
        keyClick(Qt.Key_3); keyClick(Qt.Key_0)
        keyClick(Qt.Key_Return)
        verify(box.busy)
        verify(input.activeFocus)                            // not thrown out of the box
        verify(input.readOnly)                               // and nothing more can be typed meanwhile
        box.value = 30
        box.busy = false
        verify(input.activeFocus)
        compare(input.text, "30")
        keyClick(Qt.Key_Up)                                  // the arrows go on working from there
        compare(input.text, "31")
        // a number too large for the range cannot be typed; one too small is put inside it
        input.selectAll()
        keyClick(Qt.Key_9); keyClick(Qt.Key_9); keyClick(Qt.Key_9)
        compare(input.text, "120")                           // more than the most shows the most at once
    }

    function test_an_icon_button_takes_the_keyboard() {
        var button = make(iconBtnComponent)
        watch(button, "clicked")
        button.forceActiveFocus()
        tryCompare(button, "activeFocus", true)
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Space)
        compare(spy.count, 2)
        button.enabled = false
        keyClick(Qt.Key_Return)
        compare(spy.count, 2)
    }

    // A key held down presses a button once. The keyboard's own repeats of Return, Enter or Space
    // are taken and do nothing (the test hands the button a repeat as the keyboard would: the test
    // tools cannot hold a key).
    function test_a_held_key_presses_a_button_once_data() {
        return [ { tag: "Btn", component: plainBtnComponent }, { tag: "IconBtn", component: iconBtnComponent } ]
    }
    function test_a_held_key_presses_a_button_once(data) {
        var button = make(data.component)
        watch(button, "clicked")
        button.forceActiveFocus()
        tryCompare(button, "activeFocus", true)
        keyClick(Qt.Key_Space)
        compare(spy.count, 1, "the press itself")
        verify(typeof button.keyPressed === "function", "the button takes its keys in one place")
        var repeat = { isAutoRepeat: true, accepted: false }
        button.keyPressed(repeat)
        button.keyPressed(repeat)
        compare(spy.count, 1, "the repeats of a held key press nothing")
        compare(repeat.accepted, true, "and are taken, not passed on")
        var first = { isAutoRepeat: false, accepted: false }
        button.keyPressed(first)
        compare(spy.count, 2, "a new press presses")
        compare(first.accepted, true)
        button.enabled = false
        button.keyPressed({ isAutoRepeat: false, accepted: false })
        compare(spy.count, 2, "a button that is off presses nothing")
    }

    function test_the_questions_buttons_stack_when_their_words_do_not_fit() {
        var sheet = make(sheetComponent)
        sheet.ask({ title: "Stop this video?", confirmText: "Stop" })
        tryVerify(function() { return sheet.opened })
        var cancel = findChild(sheet.contentItem, "confirmCancel"), accept = findChild(sheet.contentItem, "confirmAccept")
        compare(cancel.y, accept.y)                          // side by side
        verify(accept.x > cancel.x)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !sheet.visible })
        sheet.ask({ title: "Change how downloads are protected?", confirmText: "Use my own download apps instead" })
        tryVerify(function() { return sheet.opened })
        verify(accept.implicitWidth > (sheet.width - 50) / 2)
        verify(cancel.y > accept.y)                          // the action over the safe one
        compare(accept.width, cancel.width)
        verify(accept.width >= accept.implicitWidth, "the words fit their button")
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !sheet.visible })
    }

    function test_a_menu_opens_upwards_when_there_is_no_room_below_and_gives_the_keyboard_back() {
        var select = make(selectComponent, { y: 540 })       // near the bottom of the 600 px window
        select.forceActiveFocus()
        keyClick(Qt.Key_Down)
        tryVerify(function() { return select.open })
        var panel = findPanel(select)
        verify(panel.mapToItem(null, 0, 0).y + panel.height <= testWindow.height, "the menu is inside the window")
        verify(panel.mapToItem(null, 0, 0).y < 540)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !select.menuShowing })
        tryCompare(select, "activeFocus", true)              // back on the button it came from
        select.y = 40                                        // moved (as by scrolling) since it last opened
        keyClick(Qt.Key_Down)
        tryVerify(function() { return select.open })
        verify(findPanel(select).mapToItem(null, 0, 0).y > 40)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !select.menuShowing })
    }

    function test_a_question_gives_the_keyboard_back_to_where_it_was() {
        var toggle = make(toggleComponent)
        var sheet = make(sheetComponent)
        toggle.forceActiveFocus()
        tryCompare(toggle, "activeFocus", true)
        sheet.ask({ title: "Stop this video?", confirmText: "Stop" })
        tryVerify(function() { return sheet.opened })
        verify(!toggle.activeFocus)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !sheet.visible })
        tryCompare(toggle, "activeFocus", true)
    }

    function test_a_stacked_rows_own_button_sits_at_the_top_right() {
        var row = make(stackedRowComponent)
        var action = findChild(row, "rowAction"), title = findChild(row, "rowTitle"), list = findChild(row, "rowList")
        var at = action.mapToItem(row, 0, 0)
        verify(at.x + action.width <= row.width - 17)
        verify(at.x > row.width / 2)
        verify(at.y < title.mapToItem(row, 0, 0).y + title.height)          // level with the title
        verify(list.mapToItem(row, 0, 0).y >= at.y + action.height)       // and the list starts under both
        verify(title.width < row.width - action.width - 36)               // the words stop before the button
    }

    function test_a_question_keeps_clicks_from_every_kind_of_thing_behind_it() {
        // a sidebar entry, a list row, a text box and a "See all" link, each under the dimmed window
        var nav = createTemporaryObject(navComponent, host)
        var list = make(listRowComponent, { x: 40, y: 120 })
        var field = make(fieldComponent, { x: 40, y: 200 })
        var presses = 0
        nav.clicked.connect(function() { presses += 1 })
        list.clicked.connect(function() { presses += 1 })
        var sheet = make(sheetComponent)
        sheet.x = 500; sheet.y = 300
        sheet.ask({ title: "Stop this video?", confirmText: "Stop" })
        tryVerify(function() { return sheet.opened })
        mouseClick(nav)
        mouseClick(list)
        mouseClick(field, 20, 20)
        wait(30)
        compare(presses, 0)
        verify(!field.focused)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !sheet.visible })
        mouseClick(nav)
        mouseClick(list)
        compare(presses, 2)                                  // and they work again once it is gone
    }

    function test_a_list_row_is_chosen_by_click_and_by_keyboard() {
        var row = make(listRowComponent, { status: "Needs you", statusTone: "attention" })
        watch(row, "clicked")
        mouseClick(row)
        compare(spy.count, 1)
        row.forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(spy.count, 2)
        compare(findChild(row, "statusWord").text, "Needs you")
        compare(findChild(row, "listRowStatus").ink, Glasshouse.Tokens.orange)
    }

    // ---- a menu row that cannot be picked, with a quiet line saying why ----

    Component {
        id: greyedSelectComponent
        Glasshouse.Select {
            x: 40; y: 40; width: 200
            options: [{ value: "one", label: "Local Channels" }, { value: "two", label: "Night Sports" },
                      { value: "three", label: "City Feeds" }]
            value: "one"
            notes: ["", "Needs its account connected", ""]
            disabledRows: [1]
        }
    }
    function sameColour(a, b) {
        return Math.abs(a.r - b.r) < 0.01 && Math.abs(a.g - b.g) < 0.01 && Math.abs(a.b - b.b) < 0.01 && Math.abs(a.a - b.a) < 0.01
    }
    function menuRows(panel) {
        var rows = []
        function walk(item) {
            if (item.objectName === "menuOption") { rows.push(item); return }
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(panel)
        rows.sort(function(a, b) { return a.index - b.index })
        return rows
    }

    function test_a_menu_row_can_carry_a_quiet_note() {
        var select = make(greyedSelectComponent)
        select.openMenu()
        tryVerify(function() { return select.open })
        var panel = findPanel(select)
        var rows = menuRows(panel)
        compare(rows.length, 3)
        var note = findChild(rows[1], "menuOptionNote")
        verify(note !== null && note.visible, "the greyed row says why")
        compare(note.text, "Needs its account connected")
        verify(sameColour(note.color, Glasshouse.Tokens.text3))
        verify(!findChild(rows[0], "menuOptionNote").visible, "a row without a note has no second line")
        verify(rows[1].height > rows[0].height, "a row with a note is taller")
        verify(panel.implicitWidth >= Math.ceil(note.implicitWidth) + 27, "the note fits the menu")
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !select.menuShowing })
    }

    function test_a_disabled_menu_row_is_greyed_and_cannot_be_picked() {
        var select = make(greyedSelectComponent)
        watch(select, "picked")
        select.forceActiveFocus()
        keyClick(Qt.Key_Down)
        tryVerify(function() { return select.open })
        var panel = findPanel(select)
        var rows = menuRows(panel)
        verify(sameColour(findChild(rows[1], "menuOptionText").color, Glasshouse.Tokens.text3))
        verify(sameColour(findChild(rows[0], "menuOptionText").color, Qt.rgba(1, 1, 1, 1)))   // the ticked row is lit
        // the pointer cannot pick it, nor light it
        mouseMove(rows[1], 40, 10)
        verify(panel.hoveredIndex !== 1, "a greyed row is never lit")
        mouseClick(rows[1], 40, 10)
        compare(spy.count, 0)
        // the keys step over it
        if (!select.open) {
            tryVerify(function() { return !select.menuShowing })
            select.forceActiveFocus()
            keyClick(Qt.Key_Down)
            tryVerify(function() { return select.open })
            panel = findPanel(select)
        }
        panel.hoveredIndex = 0
        keyClick(Qt.Key_Down)
        compare(panel.hoveredIndex, 2)
        keyClick(Qt.Key_Up)
        compare(panel.hoveredIndex, 0)
        panel.hoveredIndex = 1                               // even when it is lit by force
        keyClick(Qt.Key_Return)
        compare(spy.count, 0)
        panel.picked(1)                                      // a pick told by hand is let through: the
        compare(spy.count, 1)                                // panel only keeps the person from it
        tryVerify(function() { return !select.open })
        // a menu with no greyed rows is as it was
        var plain = make(selectComponent, { y: 300 })
        plain.openMenu()
        tryVerify(function() { return plain.open })
        var plainRows = menuRows(findPanel(plain))
        compare(plainRows[1].height, 28)
        verify(sameColour(findChild(plainRows[1], "menuOptionText").color, Glasshouse.Tokens.text))
        plain.closeMenu()
        tryVerify(function() { return !plain.menuShowing })
    }

    function test_a_press_on_a_greyed_menu_row_leaves_the_menu_open() {
        var select = make(greyedSelectComponent)
        watch(select, "picked")
        mouseClick(select)
        tryVerify(function() { return select.open })
        var panel = findPanel(select)
        tryCompare(panel, "opacity", 1)
        mouseClick(menuRows(panel)[1], 40, 10)
        wait(50)
        verify(select.open, "the menu is still open")
        compare(spy.count, 0, "and nothing was picked")
        // a press on another row still picks it and closes the menu
        mouseClick(menuRows(panel)[2], 40, 10)
        compare(spy.count, 1)
        tryVerify(function() { return !select.menuShowing })
    }

    function test_a_menu_lines_up_with_the_edge_it_is_given() {
        // as it always was: the menu's right edge on the button's, and a choice made with the
        // pointer leaves the keyboard where it was
        var plain = make(selectComponent, { x: 300, width: 120 })
        mouseClick(plain)
        tryVerify(function() { return plain.open })
        var panel = findPanel(plain)
        tryCompare(panel, "opacity", 1)
        verify(panel.width > plain.width)
        compare(Math.round(panel.mapToItem(null, panel.width, 0).x), Math.round(plain.mapToItem(null, plain.width, 0).x))
        mouseClick(host, 600, 500)
        tryVerify(function() { return !plain.menuShowing })
        verify(!plain.activeFocus, "the pointer's choice leaves the keyboard alone")
        // from the left edge, and the keyboard back on the button however the menu closed
        var left = make(selectComponent, { y: 300, width: 120, menuEdge: "left", keyboardBack: true })
        mouseClick(left)
        tryVerify(function() { return left.open })
        panel = findPanel(left)
        tryCompare(panel, "opacity", 1)
        compare(Math.round(panel.mapToItem(null, 0, 0).x), Math.round(left.mapToItem(null, 0, 0).x))
        mouseClick(host, 600, 500)
        tryVerify(function() { return !left.menuShowing })
        verify(left.activeFocus, "the button has the keyboard again")
    }
}
