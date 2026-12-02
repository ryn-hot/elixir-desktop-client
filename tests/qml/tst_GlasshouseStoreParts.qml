import QtQuick
import QtQuick.Window
import QtTest
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/addons" as Addons

// The parts of the add-on store's page, each alone with the store's words: one row of a group
// (64 tall; its tile, name, publisher and line never move whatever its state, only the right end
// changes), the one status line (its tones, its button, a long sentence that wraps and is read
// whole), and the note "Before you install" with the developer's link. A press is said by the
// part that was pressed: the row, or its button.
TestCase {
    id: testCase
    name: "GlasshouseStoreParts"
    when: windowShown

    Window {
        id: testWindow
        width: 900; height: 400
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }
    Component { id: textMaker; Addons.StoreText {} }
    Component { id: rowMaker; Addons.StoreRow {} }
    Component { id: lineMaker; Addons.StoreStatusLine {} }
    Component { id: noteMaker; Addons.StoreNote {} }

    SignalSpy { id: openedSpy; signalName: "opened" }
    SignalSpy { id: actedSpy; signalName: "acted" }
    SignalSpy { id: clickedSpy; signalName: "clicked" }
    SignalSpy { id: fileSpy; signalName: "fileAsked" }

    property var words: null

    function init() {
        words = createTemporaryObject(textMaker, testCase)
        openedSpy.clear()
        actedSpy.clear()
        clickedSpy.clear()
        fileSpy.clear()
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function part(item, name) {
        var found = findChild(item, name)
        verify(found !== null, name)
        return found
    }
    function placeOf(row, name) {
        var item = part(row, name)
        var at = item.mapToItem(row, 0, 0)
        // Where it stands, not how wide: the right end grows to the left and the words before it
        // give it room.
        return { x: Math.round(at.x), y: Math.round(at.y), h: Math.round(item.height) }
    }
    function makeRow(fields) {
        var given = { text: words, width: 800, rowId: "elx:standinharbourlabs/subtitle-finder", name: "Subtitle Finder",
                      by: "by Harbour Labs", line: "Finds subtitles for what you watch", icon: "", tone: "grey",
                      letter: "S", state: "install", canInstall: true, canOpen: false, isSet: false, source: "store" }
        for (var key in (fields || ({}))) given[key] = fields[key]
        var row = createTemporaryObject(rowMaker, host, given)
        verify(row !== null)
        openedSpy.target = row
        actedSpy.target = row
        return row
    }

    // ---- a row ----

    function test_a_row_is_64_tall_and_its_parts_never_move_across_states() {
        var row = makeRow()
        compare(row.height, 64)
        compare(row.objectName, "storeRow:elx:standinharbourlabs/subtitle-finder")
        var first = null
        var states = ["install", "installed", "installing", "waiting"]
        for (var i = 0; i < states.length; ++i) {
            row.state = states[i]
            wait(0)
            compare(row.height, 64, states[i])
            var now = { tile: placeOf(row, "storeRowLetterTile"), name: placeOf(row, "storeRowName"),
                        by: placeOf(row, "storeRowBy"), line: placeOf(row, "storeRowLine") }
            if (first === null) {
                first = now
                compare(now.tile.x, 16)
                compare(part(row, "storeRowLetterTile").width, 36)
                compare(now.tile.y, 14)
                compare(now.name.x, 66)
                compare(now.line.x, 66)
            } else {
                compare(JSON.stringify(now), JSON.stringify(first), states[i])
            }
        }
        // The hairline under every row but the last.
        verify(part(row, "storeRowHairline").visible)
        row.last = true
        verify(!part(row, "storeRowHairline").visible)
    }

    function test_the_lettered_tile_is_grey_with_the_first_letter() {
        var row = makeRow()
        var tile = part(row, "storeRowLetterTile")
        verify(tile.visible)
        verify(!part(row, "storeRowTile").visible)
        compare(part(row, "storeRowLetter").text, "S")
        compare(String(tile.gradient.stops[0].color), String(Qt.lighter(Glasshouse.Tokens.grey, 1.18)))
        compare(String(tile.gradient.stops[1].color), String(Qt.darker(Glasshouse.Tokens.grey, 1.12)))
        compare(tile.radius, 10)
        // A row from Elixir has its own tile in its own colour.
        var mine = makeRow({ icon: "globe", tone: "accent", letter: "D", name: "Debrid", state: "installed" })
        verify(part(mine, "storeRowTile").visible)
        verify(!part(mine, "storeRowLetterTile").visible)
        compare(String(part(mine, "storeRowTile").tone), String(Glasshouse.Tokens.accent))
        compare(part(mine, "storeRowTile").icon, "globe")
    }

    function test_the_button_is_96_and_says_see_steps_while_installing() {
        var row = makeRow()
        var id = row.rowId
        var button = part(row, "storeRowButton:" + id)
        compare(button.width, 96)
        compare(button.text, "Install")
        verify(button.visible)
        verify(button.enabled)

        row.state = "installing"
        wait(0)
        compare(button.text, "See steps")
        compare(button.width, 96)
        verify(button.enabled)
        var word = part(row, "storeRowState:" + id)
        verify(word.visible)
        compare(word.text, "Installing…")
        compare(word.tone, "busy")

        row.state = "waiting"
        wait(0)
        compare(button.text, "See steps")
        compare(part(row, "storeRowState:" + id).text, "Waiting for you")
        compare(part(row, "storeRowState:" + id).tone, "attention")

        row.state = "installed"
        wait(0)
        verify(!button.visible)
        verify(part(row, "storeRowInstalled:" + id).visible)
        compare(part(row, "storeRowInstalledWords").text, "Installed")

        // An install that cannot be made now shows the button off.
        row.state = "install"
        row.canInstall = false
        wait(0)
        verify(button.visible)
        verify(!button.enabled)
    }

    function test_a_row_says_its_press_on_its_own_part() {
        var row = makeRow()
        var button = part(row, "storeRowButton:" + row.rowId)
        mouseClick(row, 200, 32)
        compare(openedSpy.count, 1)
        compare(actedSpy.count, 0)
        mouseClick(button, button.width / 2, button.height / 2)
        compare(actedSpy.count, 1)
        compare(openedSpy.count, 1)
        row.forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(openedSpy.count, 2)
        keyClick(Qt.Key_Space)
        compare(openedSpy.count, 3)
        verify(part(row, "storeRowRing").visible)
        // The button says what it does to whom.
        compare(button.Accessible.name, "Install Subtitle Finder")
        row.state = "installing"
        wait(0)
        compare(button.Accessible.name, "See the steps of Subtitle Finder")
        compare(row.Accessible.name, "Subtitle Finder, Installing…")
    }

    function test_a_got_set_not_set_up_yet_offers_set_it_up() {
        var row = makeRow({ rowId: "standin.registry.media_kit", name: "Media kit", by: "", line: "A set of add-ons",
                            icon: "grid", tone: "indigo", letter: "M", state: "setUp", canInstall: false, canOpen: false,
                            isSet: true, source: "list" })
        var id = row.rowId
        var button = part(row, "storeRowButton:" + id)
        verify(button.visible)
        verify(button.enabled)
        compare(button.width, 96)
        compare(button.text, words.setUpRowWords)
        compare(button.Accessible.name, words.setUpFor("Media kit"))
        verify(!part(row, "storeRowInstalled:" + id).visible)
        var word = part(row, "storeRowState:" + id)
        verify(word.visible)
        compare(word.text, words.notSetUpRowWords)
        compare(word.tone, "quiet")
        compare(row.Accessible.name, words.rowName("Media kit", words.notSetUpRowWords))
        mouseClick(button, button.width / 2, button.height / 2)
        compare(actedSpy.count, 1)
        compare(openedSpy.count, 0)
        // The parts that say what it is stand where they stand in every other state.
        var placed = { name: placeOf(row, "storeRowName"), line: placeOf(row, "storeRowLine") }
        row.state = "installed"
        wait(0)
        compare(JSON.stringify({ name: placeOf(row, "storeRowName"), line: placeOf(row, "storeRowLine") }),
                JSON.stringify(placed))
        verify(!button.visible)
        verify(!word.visible)
    }

    function test_a_long_name_leaves_room_for_who_made_it() {
        var row = makeRow({ name: "A very long name for an add-on that goes on and on and on past the room it has" })
        var name = part(row, "storeRowName")
        var by = part(row, "storeRowBy")
        verify(name.truncated)
        verify(by.width > 40)
        verify(!by.truncated)
    }

    // ---- the status line ----

    function test_the_status_line_tones_and_its_button() {
        var line = createTemporaryObject(lineMaker, host, { width: 800, tone: "busy", text: "Connecting to the add-on store.", button: "" })
        clickedSpy.target = line
        compare(line.height, 52)
        verify(part(line, "storeStatusSpinner").visible)
        verify(part(line, "storeStatusSpinner").running)
        verify(!part(line, "storeStatusMark").visible)
        verify(!part(line, "storeStatusButton").visible)
        compare(String(part(line, "storeStatusBack").color), String(Glasshouse.Tokens.group))
        compare(String(part(line, "storeStatusText").color), String(Glasshouse.Tokens.text))
        compare(part(line, "storeStatusText").x, 44)

        line.tone = "quiet"
        line.button = "Set it up"
        wait(0)
        verify(!part(line, "storeStatusSpinner").visible)
        verify(part(line, "storeStatusMark").visible)
        compare(part(line, "storeStatusMark").name, "info")
        var button = part(line, "storeStatusButton")
        verify(button.visible)
        compare(button.text, "Set it up")
        compare(Math.round(line.width - (button.x + button.width)), 10)
        mouseClick(button, button.width / 2, button.height / 2)
        compare(clickedSpy.count, 1)

        line.mark = "search"
        wait(0)
        compare(part(line, "storeStatusMark").name, "search")

        line.tone = "red"
        line.mark = ""
        wait(0)
        compare(part(line, "storeStatusMark").name, "warning")
        compare(String(part(line, "storeStatusMark").color), String(Glasshouse.Tokens.redText))
        compare(String(part(line, "storeStatusText").color), String(Glasshouse.Tokens.redText))
        var red = Glasshouse.Tokens.red
        compare(String(part(line, "storeStatusBack").color), String(Qt.rgba(red.r, red.g, red.b, 0.08)))

        line.tone = "orange"
        wait(0)
        compare(String(part(line, "storeStatusMark").color), String(Glasshouse.Tokens.orange))
        compare(String(part(line, "storeStatusText").color), String(Glasshouse.Tokens.orange))

        // Busy through its own press.
        line.buttonBusy = true
        wait(0)
        verify(button.busy)
    }

    function test_a_long_status_line_wraps_and_is_read_whole() {
        var sentence = "The add-on store could not connect yet, and this sentence goes on to say a great deal more than one line can hold, "
                 + "more than two lines can hold too, so that it has to be cut after its second line and shown whole in another way."
        var line = createTemporaryObject(lineMaker, host, { width: 800, tone: "red", text: sentence, button: "See settings" })
        var words_ = part(line, "storeStatusText")
        compare(words_.lineCount, 2)
        verify(words_.truncated)
        verify(line.height > 52)
        compare(line.height, Math.max(52, Math.ceil(words_.height) + 24))
        compare(line.spoken, sentence)
        // The words never run under the button.
        verify(words_.x + words_.width <= part(line, "storeStatusButton").x)
        line.text = "Short."
        wait(0)
        compare(line.height, 52)
    }

    // ---- the note ----

    function test_the_side_note_words_and_link() {
        var note = createTemporaryObject(noteMaker, host, { width: 320, text: words, linkEnabled: true })
        fileSpy.target = note
        compare(note.objectName, "storeNote")
        compare(part(note, "storeNoteTitle").title, "Before you install")
        compare(part(note, "storeNoteLine:0").text, "Nothing is installed without you. You see what it will be able to do first.")
        compare(part(note, "storeNoteLine:1").text, "Checked against its public source when you install it.")
        compare(part(note, "storeNoteLine:2").text, "Popular is not the same as safe.")
        compare(part(note, "storeNoteIcon:0").name, "check-circle")
        compare(part(note, "storeNoteIcon:1").name, "shield-check")
        compare(part(note, "storeNoteIcon:2").name, "info")
        verify(!part(note, "storeNoteLine:0").truncated)
        var link = part(note, "storeFileLink")
        compare(link.text, "Have a file from a developer?")
        compare(link.variant, "quiet")
        verify(link.enabled)
        mouseClick(link, link.width / 2, link.height / 2)
        compare(fileSpy.count, 1)
        note.linkEnabled = false
        wait(0)
        verify(!link.enabled)
        mouseClick(link, link.width / 2, link.height / 2)
        compare(fileSpy.count, 1)
        verify(note.height >= part(note, "storeFileLink").y + link.height)
    }
}
