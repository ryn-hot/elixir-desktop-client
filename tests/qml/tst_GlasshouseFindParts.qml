import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/find" as Find
import "support" as Support

// The small parts of Find & Add by themselves: one result's row, the quiet line that says where
// new titles come from, and "Search in". What matters: each shows what it is given and never
// changes itself, a press only asks, a busy or switched-off control asks nothing, the keyboard
// does what the pointer does, and a narrow row goes on two lines without anything running under
// its buttons.
TestCase {
    id: testCase
    name: "GlasshouseFindParts"
    when: windowShown
    // The tests' own picture: a file of the tests, so that no test leans on the app's resources.
    readonly property string standInPicture: Qt.resolvedUrl("support/stand-in-picture.svg")

    Support.FindClient { id: apiClient }

    Window {
        id: testWindow
        width: 1300; height: 700
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    function plainButtons(kind) {
        return [{ id: "choose", text: "Choose episodes…", primary: false, enabled: true, busy: false },
                { id: "add", text: kind === "movie" ? "Add" : "Add show", primary: true, enabled: true, busy: false }]
    }

    // A result as the search store gives it: Lantern Bay, not asked for.
    Component {
        id: rowComponent
        Find.ResultRow {
            x: 20; y: 30; width: 1144
            rowKey: "series::imdb:tt1000001"
            title: "Lantern Bay"; yearWords: "2020"
            kindWords: "TV show"; foundWords: "found by Sonarr"
            about: "When the keeper of the harbour light goes missing on the night of the winter fair, the whole town has a reason to lie."
            posterUrl: ""
            buttons: testCase.plainButtons("series")
        }
    }
    // Two rows, one under the other, with a button before and after them.
    Component {
        id: twoRowsComponent
        Item {
            x: 20; y: 20; width: 1144; height: 400
            property alias before: before
            property alias first: first
            property alias second: second
            property alias after: after
            Glasshouse.Btn { id: before; objectName: "before"; text: "Before"; y: 0 }
            Find.ResultRow {
                id: first
                y: 40; width: parent.width
                rowKey: "a"; title: "Lantern Bay"; yearWords: "2020"; kindWords: "TV show"; foundWords: "found by Sonarr"
                buttons: testCase.plainButtons("series")
                below: second
                above: before
            }
            Find.ResultRow {
                id: second
                y: 40 + first.height; width: parent.width
                rowKey: "b"; title: "Lantern Watch"; yearWords: "2016"; kindWords: "TV show"; foundWords: "found by Sonarr"
                asked: true; pill: "downloading"; pillWords: "Downloading"; standingWords: "46% · 6 min left"
                buttons: [{ id: "choose", text: "Choose episodes…", primary: false, enabled: true, busy: false },
                          { id: "downloads", text: "See in Downloads", primary: false, enabled: true, busy: false }]
                above: first
                last: true
            }
            Glasshouse.Btn { id: after; objectName: "after"; text: "After"; y: 360 }
        }
    }
    Component {
        id: whereComponent
        Find.WhereLine {
            x: 20; y: 30; width: 1144
            words: "New TV shows come through Elixir's own sources. “Add show” also gets new episodes as they come out; “Choose episodes…” gets only what you tick."
            action: "change"; actionWords: "Change…"
            options: [{ value: "auto", label: "Let Elixir choose (recommended)" }, { value: "suite", label: "Elixir's own sources" },
                      { value: "manager:m-sonarr", label: "Sonarr" }]
            value: "suite"
        }
    }
    // What the line reads of the Settings store's Ask for the kind.
    Component {
        id: savingComponent
        QtObject {
            property bool busy: false
            property string error: ""
            property bool offersRetry: true
            property int retried: 0
            function retry() { retried += 1; return true }
        }
    }
    Component {
        id: searchInComponent
        Item {
            x: 20; y: 20; width: 1000; height: 400
            property alias menu: menu
            property alias before: before
            Glasshouse.Btn { id: before; objectName: "before"; text: "Before" }
            Find.SearchInMenu {
                id: menu
                x: 700; y: 0
                words: "Search in: everywhere"
                options: [{ id: "", text: "Everywhere", picked: true }, { id: "p-sonarr", text: "Sonarr", picked: false },
                          { id: "p-sonarr4k", text: "Sonarr 4K", picked: false }]
            }
        }
    }

    SignalSpy { id: pressedSpy; signalName: "pressed" }
    SignalSpy { id: retrySpy; signalName: "retryPressed" }
    SignalSpy { id: pickedSpy; signalName: "picked" }
    SignalSpy { id: addOnsSpy; signalName: "addOnsWanted" }
    SignalSpy { id: recordSpy; signalName: "recordWanted" }

    function init() {
        pressedSpy.clear(); pressedSpy.target = null
        retrySpy.clear(); retrySpy.target = null
        pickedSpy.clear(); pickedSpy.target = null
        addOnsSpy.clear(); addOnsSpy.target = null
        recordSpy.clear(); recordSpy.target = null
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function findAll(item, name, out) {
        var found = out || []
        if (!item) return found
        if (item.objectName === name) found.push(item)
        var kids = item.children || []
        for (var i = 0; i < kids.length; ++i) findAll(kids[i], name, found)
        if (item.contentItem && kids.indexOf(item.contentItem) < 0) findAll(item.contentItem, name, found)
        return found
    }
    function find(item, name) {
        var all = findAll(item, name)
        return all.length > 0 ? all[0] : null
    }
    function part(item, name) {
        var found = find(item, name)
        verify(found !== null, "no " + name)
        return found
    }
    function shownIn(item, name) {
        var found = find(item, name)
        if (found === null) return false
        for (var up = found; up !== null; up = up.parent) {
            if (!up.visible) return false
            if (up === item) return true
        }
        return true
    }
    // The rows of a list that is open now, wherever its popup has put them.
    function openRows(name) {
        return findAll(testWindow.contentItem, name).filter(function(one) {
            for (var up = one; up !== null; up = up.parent) {
                if (!up.visible) return false
            }
            return true
        })
    }
    function click(item) {
        verify(item !== null && item !== undefined)
        verify(waitForPolish(testWindow))
        waitForRendering(testWindow.contentItem, 100)
        mouseClick(item)
    }
    function make(component, properties) {
        var made = createTemporaryObject(component, host, properties || ({}))
        verify(made !== null)
        verify(waitForPolish(testWindow))
        waitForRendering(testWindow.contentItem, 100)
        return made
    }
    function words(item) { return item.text }

    // ---- one result ----

    function test_a_row_says_what_the_result_is() {
        var row = make(rowComponent)
        compare(row.height, 88)
        compare(words(part(row, "resultTitle")), "Lantern Bay")
        compare(words(part(row, "resultYear")), "2020")
        compare(words(part(row, "resultSub")), "TV show  ·  found by Sonarr")
        compare(words(part(row, "resultAbout")), row.about)
        verify(part(row, "resultAbout").truncated)              // one line, cut with an ellipsis
        compare(part(row, "resultAbout").lineCount, 1)
        // No poster: the plate with the title's first letter, 48 by 72.
        var art = part(row, "resultPoster")
        compare(art.width, 48)
        compare(art.height, 72)
        compare(String(art.source), "")
        // Not asked for: no pill, no words beside it, no failure line.
        verify(find(row, "resultPill") === null)
        verify(find(row, "resultProblem") === null)
        // Its buttons, from the store's data: a quiet one and the blue one, left to right.
        var choose = part(row, "resultButton_choose")
        var add = part(row, "resultButton_add")
        compare(choose.text, "Choose episodes…")
        compare(choose.variant, "secondary")
        compare(add.text, "Add show")
        compare(add.variant, "primary")
        compare(add.icon, "plus")
        verify(choose.x + choose.width <= add.x)
        verify(!shownIn(row, "resultButton_downloads"))
        verify(!shownIn(row, "resultButton_review"))
        verify(!shownIn(row, "resultButton_open"))
        // The buttons stand at the right, clear of the words.
        var title = part(row, "resultTitle")
        verify(title.mapToItem(row, 0, 0).x + part(row, "resultAboutBox").width < choose.mapToItem(row, 0, 0).x)
    }

    function test_a_press_only_asks_and_a_busy_or_off_button_asks_nothing() {
        var row = make(rowComponent)
        pressedSpy.target = row
        click(part(row, "resultButton_add"))
        compare(pressedSpy.count, 1)
        compare(pressedSpy.signalArguments[0][0], "add")
        click(part(row, "resultButton_choose"))
        compare(pressedSpy.count, 2)
        compare(pressedSpy.signalArguments[1][0], "choose")
        // The row never changes itself: it still shows what it was given.
        compare(part(row, "resultButton_add").text, "Add show")
        // Its add is out: "Adding", busy, and the other button is off. Neither asks.
        row.buttons = [{ id: "choose", text: "Choose episodes…", primary: false, enabled: false, busy: false },
                       { id: "add", text: "Adding", primary: true, enabled: false, busy: true }]
        var add = part(row, "resultButton_add")
        compare(add.text, "Adding")
        verify(add.busy)
        verify(!part(row, "resultButton_choose").enabled)
        click(add)
        click(part(row, "resultButton_choose"))
        compare(pressedSpy.count, 2)
        // The busy button keeps the width it had, so nothing beside it moves.
        verify(add.width >= 112)
    }

    function test_a_row_asked_for_shows_where_it_stands() {
        var row = make(rowComponent, {
            asked: true, pill: "downloading", pillWords: "Downloading", standingWords: "46% · 6 min left",
            buttons: [{ id: "choose", text: "Choose episodes…", primary: false, enabled: true, busy: false },
                      { id: "downloads", text: "See in Downloads", primary: false, enabled: true, busy: false }]
        })
        var pill = part(row, "resultPill")
        compare(pill.kind, "downloading")
        compare(pill.text, "Downloading")
        compare(pill.width, 116)
        var standing = part(row, "resultStanding")
        compare(standing.text, "46% · 6 min left")
        compare(standing.font.weight, Font.DemiBold)
        // On the grid: the pill at 480, its words after it, all clear of the buttons.
        compare(pill.mapToItem(row, 0, 0).x, 480)
        verify(standing.mapToItem(row, 0, 0).x + standing.width < part(row, "resultButton_choose").mapToItem(row, 0, 0).x)
        verify(!shownIn(row, "resultButton_add"))
        compare(part(row, "resultButton_downloads").text, "See in Downloads")
        compare(part(row, "resultButton_downloads").variant, "secondary")
        // Needs you: orange words and the blue "Review…".
        row.pill = "needs"; row.pillWords = "Needs you"; row.sentenceTone = "attention"
        row.standingWords = "Elixir could not tell which episode this is."
        row.buttons = [{ id: "downloads", text: "See in Downloads", primary: false, enabled: true, busy: false },
                       { id: "review", text: "Review…", primary: true, enabled: true, busy: false }]
        compare(String(part(row, "resultStanding").color), String(Glasshouse.Tokens.orange))
        compare(part(row, "resultButton_review").variant, "primary")
        pressedSpy.target = row
        click(part(row, "resultButton_review"))
        click(part(row, "resultButton_downloads"))
        compare(pressedSpy.signalArguments.map(function(a) { return a[0] }), ["review", "downloads"])
        // Done: "Open".
        row.buttons = [{ id: "downloads", text: "See in Downloads", primary: false, enabled: true, busy: false },
                       { id: "open", text: "Open", primary: false, enabled: true, busy: false }]
        click(part(row, "resultButton_open"))
        compare(pressedSpy.count, 3)
        compare(pressedSpy.signalArguments[2][0], "open")
    }

    function test_a_failure_is_said_under_its_row_with_try_again() {
        var row = make(rowComponent, { errorWords: "Could not add it.", reasonWords: "The server did not answer.", canRetry: true })
        compare(row.height, 88 + 40)
        compare(part(row, "resultProblem").text, "Could not add it.")
        compare(String(part(row, "resultProblem").color), String(Glasshouse.Tokens.redText))
        compare(part(row, "resultProblemReason").text, "The server did not answer.")
        verify(find(row, "resultDetails") === null)          // nothing of the server's own to show
        retrySpy.target = row
        click(part(row, "resultTryAgain"))
        compare(retrySpy.count, 1)
        // The server's own words wait under "Details", in quotation marks.
        row.reasonWords = ""
        row.detailWords = "“Sonarr refused the request”"
        var details = part(row, "resultDetails")
        verify(!shownIn(row, "resultDetailWords"))
        click(details)
        compare(part(row, "resultDetailWords").text, "“Sonarr refused the request”")
        verify(row.height > 88 + 40)
        click(details)
        verify(!shownIn(row, "resultDetailWords"))
        // No "Try again" where trying again cannot help.
        row.canRetry = false
        verify(!shownIn(row, "resultTryAgain"))
        // The failure goes: the row is its own height again.
        row.errorWords = ""
        row.detailWords = ""
        compare(row.height, 88)
        verify(!shownIn(row, "resultProblem"))
    }

    function test_a_poster_when_there_is_one() {
        var row = make(rowComponent, { posterUrl: standInPicture })
        compare(String(part(row, "resultPoster").source), standInPicture)
        compare(part(row, "resultPoster").title, "Lantern Bay")
    }

    function test_a_narrow_row_goes_on_two_lines() {
        var row = make(rowComponent, { width: 700 })
        verify(!row.wide)
        compare(row.height, 88)                                // not asked for: one line
        var words = part(row, "resultAboutBox")
        var choose = part(row, "resultButton_choose")
        verify(words.mapToItem(row, 0, 0).x + words.width <= choose.mapToItem(row, 0, 0).x)
        row.asked = true
        row.pill = "asked"; row.pillWords = "Asked for"; row.standingWords = "Elixir has not looked for it yet."
        row.buttons = [{ id: "downloads", text: "See in Downloads", primary: false, enabled: true, busy: false }]
        compare(row.height, 88 + 30)
        var pill = part(row, "resultPill")
        compare(pill.mapToItem(row, 0, 0).x, 82)
        verify(pill.mapToItem(row, 0, 0).y >= 80)
        var standing = part(row, "resultStanding")
        verify(standing.mapToItem(row, 0, 0).x + standing.width <= row.width - 18)
        // Wide again: one line.
        row.width = 1144
        verify(row.wide)
        compare(row.height, 88)
    }

    // At the drawings' width the sentence beside the pill is never cut mid-way: it takes two
    // lines, and when two are not enough the row takes its two-line form.
    function test_the_sentence_is_never_cut() {
        var row = make(rowComponent, {
            asked: true, pill: "needs", pillWords: "Needs you", sentenceTone: "attention",
            standingWords: "Elixir could not tell which copy of the film this is.",
            buttons: [{ id: "downloads", text: "See in Downloads", primary: false, enabled: true, busy: false },
                      { id: "review", text: "Review…", primary: true, enabled: true, busy: false }]
        })
        verify(row.wide)
        var standing = part(row, "resultStanding")
        verify(!standing.truncated, "cut: " + standing.text)
        verify(standing.lineCount <= 2)
        verify(standing.mapToItem(row, 0, 0).x + standing.width < part(row, "resultButton_downloads").mapToItem(row, 0, 0).x)
        compare(row.height, 88)
        // Too long for two lines there: the row's two-line form, the sentence whole under the words.
        row.standingWords = "Elixir found a copy, but it could not tell which episode of the season this is, so it waits for you to say which one it is before it goes on."
        verify(!row.wide)
        standing = part(row, "resultStanding")
        verify(!standing.truncated, "cut: " + standing.text)
        verify(standing.mapToItem(row, 0, 0).x + standing.width <= row.width - 18)
        verify(standing.mapToItem(row, 0, 0).y + standing.height <= row.height)
        // A short sentence: one line, wide again.
        row.standingWords = "46% · 6 min left"
        verify(row.wide)
        compare(part(row, "resultStanding").lineCount, 1)
    }

    function test_the_keyboard_reaches_each_button_and_up_and_down_move_between_rows() {
        var rows = make(twoRowsComponent)
        rows.before.forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(part(rows.first, "resultButton_choose").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(part(rows.first, "resultButton_add").activeFocus)
        // Space and Return press the button that has the keyboard.
        pressedSpy.target = rows.first
        keyClick(Qt.Key_Space)
        keyClick(Qt.Key_Return)
        compare(pressedSpy.count, 2)
        compare(pressedSpy.signalArguments[0][0], "add")
        // Down goes to the row below; the button of the same kind if it has one, else the first.
        keyClick(Qt.Key_Down)
        verify(part(rows.second, "resultButton_choose").activeFocus)
        keyClick(Qt.Key_Down)                                  // the last row: the key goes on, nothing moves
        verify(part(rows.second, "resultButton_choose").activeFocus)
        keyClick(Qt.Key_Up)
        verify(part(rows.first, "resultButton_choose").activeFocus)
        keyClick(Qt.Key_Up)
        verify(rows.before.activeFocus)
        // A button that goes while it has the keyboard hands it to another in its row.
        part(rows.first, "resultButton_add").forceActiveFocus()
        rows.first.buttons = [{ id: "choose", text: "Choose episodes…", primary: false, enabled: true, busy: false },
                              { id: "downloads", text: "See in Downloads", primary: false, enabled: true, busy: false }]
        tryVerify(function() { return part(rows.first, "resultButton_downloads").activeFocus })
        // A row whose buttons are all off is passed over.
        rows.second.buttons = [{ id: "add", text: "Add show", primary: true, enabled: false, busy: false }]
        part(rows.first, "resultButton_choose").forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(part(rows.first, "resultButton_choose").activeFocus)
    }

    // ---- where new titles come from ----

    function test_the_line_with_change_opens_the_list_in_place_and_only_asks() {
        var line = make(whereComponent)
        pickedSpy.target = line
        compare(part(line, "whereWords").text, line.words)
        var change = part(line, "whereChange")
        compare(change.text, "Change…")
        // "Change…" follows the words: on their last line when it fits there.
        var wordsItem = part(line, "whereWords")
        verify(change.mapToItem(line, 0, 0).y >= wordsItem.mapToItem(line, 0, 0).y)
        verify(change.mapToItem(line, 0, 0).y < wordsItem.mapToItem(line, 0, 0).y + wordsItem.height)
        verify(find(line, "whereMark") === null || !shownIn(line, "whereMark"))
        click(change)
        tryVerify(function() { return line.listOpen })
        var options = openRows("menuOption")
        compare(options.length, 3)
        compare(options.map(function(one) { return String(one.modelData) }),
                ["Let Elixir choose (recommended)", "Elixir's own sources", "Sonarr"])
        // The choice in use: nothing is sent.
        click(options[1])
        compare(pickedSpy.count, 0)
        tryVerify(function() { return !line.listShowing })
        click(change)
        tryVerify(function() { return line.listOpen })
        click(openRows("menuOption")[2])
        compare(pickedSpy.count, 1)
        compare(pickedSpy.signalArguments[0][0], "manager:m-sonarr")
        // It never changes itself: the value is what it was given.
        compare(line.value, "suite")
        tryVerify(function() { return !line.listOpen })
    }

    function test_the_line_while_saving_and_after_a_failed_save() {
        var saving = createTemporaryObject(savingComponent, testCase)
        var line = make(whereComponent, { saving: saving })
        pickedSpy.target = line
        saving.busy = true
        verify(shownIn(line, "whereBusy"))
        click(part(line, "whereChange"))
        verify(!line.listOpen)                                  // nothing is asked while it saves
        saving.busy = false
        saving.error = "Could not save. The server did not answer."
        verify(!shownIn(line, "whereBusy"))
        compare(part(line, "whereError").text, "Could not save. The server did not answer.")
        click(part(line, "whereRetry"))
        compare(saving.retried, 1)
        saving.offersRetry = false
        verify(!shownIn(line, "whereRetry"))
        saving.error = ""
        verify(!shownIn(line, "whereError"))
    }

    // The record held while something is out (a save, or its load): busy, and
    // nothing opens.
    function test_the_line_is_busy_while_the_record_is_held() {
        var line = make(whereComponent, { held: true })
        pickedSpy.target = line
        verify(line.busy)
        verify(shownIn(line, "whereBusy"))
        click(part(line, "whereChange"))
        verify(!line.listOpen)
        compare(pickedSpy.count, 0)
        // The orange form: its choice is busy too.
        line.tone = "attention"
        line.action = "choose"
        line.actionWords = "Choose…"
        var choose = part(line, "whereChoose")
        verify(choose.busy)
        click(choose)
        verify(!choose.open)
        line.held = false
        verify(!line.busy)
        verify(!choose.busy)
    }

    // The record is not in and nothing is out. The line is not busy (it waits for
    // nothing); "Change…" and "Choose…" ask for the record and open nothing, and once it is
    // asked for the line is busy and the keyboard stays on the choice. "Open Add-ons" needs no
    // record and is never held.
    function test_a_record_not_in_with_nothing_out_is_asked_for_by_the_press() {
        var line = make(whereComponent, { unready: true })
        pickedSpy.target = line
        recordSpy.target = line
        verify(!line.busy)
        verify(!shownIn(line, "whereBusy"))
        click(part(line, "whereChange"))
        compare(recordSpy.count, 1)
        wait(50)
        verify(!line.listShowing)
        part(line, "whereChange").forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(recordSpy.count, 2)
        verify(!line.listShowing)
        // The orange form: the choice asks for the record, and is not shown busy.
        line.tone = "attention"
        line.action = "choose"
        line.actionWords = "Choose…"
        verify(!shownIn(line, "whereChoose"))
        var ask = part(line, "whereChooseAsk")
        verify(shownIn(line, "whereChooseAsk"))
        compare(ask.text, "Choose…")
        verify(!ask.busy)
        verify(!shownIn(line, "whereBusy"))
        click(ask)
        compare(recordSpy.count, 3)
        compare(pickedSpy.count, 0)
        // From the keyboard: the record is asked for, the load goes out, and the choice that
        // replaces the press keeps the keyboard.
        ask.forceActiveFocus(Qt.TabFocusReason)
        recordSpy.target = null
        line.recordWanted.connect(function() { line.unready = false; line.held = true })
        keyClick(Qt.Key_Space)
        verify(line.busy)
        verify(shownIn(line, "whereBusy"))
        var choose = part(line, "whereChoose")
        verify(shownIn(line, "whereChoose"))
        verify(choose.busy)
        tryVerify(function() { return choose.activeFocus })
        // The record came: the choice opens.
        line.held = false
        verify(!choose.busy)
        click(choose)
        tryVerify(function() { return choose.open })
        click(openRows("menuOption")[1])
        compare(pickedSpy.count, 1)
        tryVerify(function() { return !choose.menuShowing })
        // "Open Add-ons", while something is out or while the record is not in: never held.
        line.words = "Nothing can add movies yet."
        line.action = "addons"
        line.actionWords = "Open Add-ons"
        addOnsSpy.target = line
        line.held = true
        verify(!line.busy)
        verify(!shownIn(line, "whereBusy"))
        click(part(line, "whereAddOns"))
        compare(addOnsSpy.count, 1)
        line.held = false
        line.unready = true
        verify(!shownIn(line, "whereBusy"))
        click(part(line, "whereAddOns"))
        compare(addOnsSpy.count, 2)
    }

    // "Choose…" pressed from the keyboard while the record is not in; the load goes
    // out, and fails again. The choice that stood there is hidden: the keyboard goes back to the
    // press that stands in its place, and no key reaches the hidden choice.
    function test_a_hidden_choice_never_holds_the_keyboard() {
        var line = make(whereComponent, {
            unready: true, tone: "attention", action: "choose", actionWords: "Choose…",
            words: "Choose how new TV shows are added before adding one."
        })
        pickedSpy.target = line
        recordSpy.target = line
        var ask = part(line, "whereChooseAsk")
        var choose = part(line, "whereChoose")
        line.recordWanted.connect(function() { line.unready = false; line.held = true })
        ask.forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Space)
        compare(recordSpy.count, 1)
        tryVerify(function() { return choose.activeFocus })
        // The load failed again: nothing is out, and the record is not in.
        line.held = false
        line.unready = true
        verify(!shownIn(line, "whereChoose"))
        verify(!choose.activeFocus, "the hidden choice lets the keyboard go")
        verify(ask.activeFocus, "the press in its place has it")
        keyClick(Qt.Key_Space)
        verify(!choose.open)
        compare(recordSpy.count, 2, "Space asks for the record again")
        compare(pickedSpy.count, 0)
    }

    // The line's action changes while "Change…" holds the keyboard: the keyboard goes
    // to what stands there now, with no warning, and a key there does what it says.
    function test_the_keyboard_follows_what_stands_after_the_words() {
        failOnWarning(/activeFocusOnTab/)
        var line = make(whereComponent)
        pickedSpy.target = line
        addOnsSpy.target = line
        var change = part(line, "whereChange")
        change.forceActiveFocus(Qt.TabFocusReason)
        // A search answer turns the line orange with the choice in place.
        line.tone = "attention"
        line.action = "choose"
        line.actionWords = "Choose…"
        var choose = part(line, "whereChoose")
        verify(!change.activeFocus)
        verify(choose.activeFocus, "the choice in place has the keyboard")
        keyClick(Qt.Key_Space)
        tryVerify(function() { return choose.open })
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !choose.menuShowing })
        tryVerify(function() { return choose.activeFocus })
        // Then "Open Add-ons".
        line.action = "addons"
        line.actionWords = "Open Add-ons"
        var addOns = part(line, "whereAddOns")
        verify(!choose.activeFocus)
        verify(addOns.activeFocus)
        keyClick(Qt.Key_Space)
        compare(addOnsSpy.count, 1)
        // Back to "Change…", then nothing after the words: the line itself holds it.
        line.tone = ""
        line.action = "change"
        line.actionWords = "Change…"
        verify(change.activeFocus)
        line.action = ""
        verify(!change.activeFocus)
        verify(line.activeFocus)
        compare(pickedSpy.count, 0)
    }

    function test_no_change_for_someone_who_may_not_change_it() {
        var line = make(whereComponent, { action: "", actionWords: "" })
        verify(!shownIn(line, "whereChange"))
        compare(part(line, "whereWords").text, line.words)
    }

    function test_the_orange_forms() {
        var line = make(whereComponent, {
            words: "Choose how new TV shows are added before adding one.", tone: "attention",
            action: "choose", actionWords: "Choose…"
        })
        pickedSpy.target = line
        addOnsSpy.target = line
        verify(shownIn(line, "whereMark"))
        compare(String(part(line, "whereWords").color), String(Qt.color("#FFB340")))
        verify(!shownIn(line, "whereChange"))
        // The choice in place, with nothing shown as chosen, and without the choice in use.
        var choose = part(line, "whereChoose")
        compare(find(choose, "selectValue").text, "Choose…")
        click(choose)
        tryVerify(function() { return choose.open })
        var options = openRows("menuOption")
        compare(options.map(function(one) { return String(one.modelData) }), ["Let Elixir choose (recommended)", "Sonarr"])
        click(options[1])
        compare(pickedSpy.count, 1)
        compare(pickedSpy.signalArguments[0][0], "manager:m-sonarr")
        compare(find(choose, "selectValue").text, "Choose…")   // it does not change itself
        tryVerify(function() { return !choose.menuShowing })
        // Nothing can add: "Open Add-ons".
        line.words = "Nothing can add movies yet."
        line.action = "addons"
        line.actionWords = "Open Add-ons"
        verify(!shownIn(line, "whereChoose"))
        click(part(line, "whereAddOns"))
        compare(addOnsSpy.count, 1)
        // Someone who may not choose: the orange words alone.
        line.words = "The owner has to choose how new TV shows are added first."
        line.action = ""
        verify(!shownIn(line, "whereAddOns"))
        verify(!shownIn(line, "whereChoose"))
        verify(shownIn(line, "whereMark"))
    }

    function test_change_goes_under_the_words_when_their_last_line_is_full() {
        var line = make(whereComponent, { width: 700 })
        var wordsItem = part(line, "whereWords")
        verify(wordsItem.lineCount >= 2)
        var change = part(line, "whereChange")
        verify(change.mapToItem(line, 0, 0).x + change.width <= line.width)
        verify(line.height >= wordsItem.height)
        verify(change.mapToItem(line, 0, 0).y + change.height <= line.height + 1)
    }

    function test_the_keyboard_opens_the_list_and_picks() {
        var line = make(whereComponent)
        pickedSpy.target = line
        part(line, "whereChange").forceActiveFocus()
        keyClick(Qt.Key_Return)
        tryVerify(function() { return line.listOpen })
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        compare(pickedSpy.count, 1)
        compare(pickedSpy.signalArguments[0][0], "manager:m-sonarr")
        tryVerify(function() { return !line.listOpen })
        // The keyboard is put back on "Change…".
        tryVerify(function() { return part(line, "whereChange").activeFocus })
        keyClick(Qt.Key_Space)
        tryVerify(function() { return line.listOpen })
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !line.listOpen })
        compare(pickedSpy.count, 1)
    }

    // ---- "Search in" ----

    function test_search_in_shows_its_words_and_its_ticks_only_ask() {
        var made = make(searchInComponent)
        var menu = made.menu
        pickedSpy.target = menu
        compare(part(menu, "searchInWords").text, "Search in: everywhere")
        click(menu)
        tryVerify(function() { return menu.open })
        var rows = openRows("searchInOption")
        compare(rows.length, 3)
        compare(rows.map(function(one) { return one.optionText }), ["Everywhere", "Sonarr", "Sonarr 4K"])
        compare(rows.map(function(one) { return one.picked }), [true, false, false])
        click(rows[1])
        compare(pickedSpy.count, 1)
        compare(pickedSpy.signalArguments[0][0], "p-sonarr")
        compare(pickedSpy.signalArguments[0][1], true)
        // It does not tick itself, and it stays open for another tick.
        compare(openRows("searchInOption")[1].picked, false)
        verify(menu.open)
        // The store says what is ticked.
        menu.options = [{ id: "", text: "Everywhere", picked: false }, { id: "p-sonarr", text: "Sonarr", picked: true },
                        { id: "p-sonarr4k", text: "Sonarr 4K", picked: false }]
        menu.words = "Search in: Sonarr"
        compare(openRows("searchInOption")[1].picked, true)
        compare(part(menu, "searchInWords").text, "Search in: Sonarr")
        click(openRows("searchInOption")[1])
        compare(pickedSpy.signalArguments[1][0], "p-sonarr")
        compare(pickedSpy.signalArguments[1][1], false)
        click(openRows("searchInOption")[0])
        compare(pickedSpy.signalArguments[2][0], "")
        compare(pickedSpy.signalArguments[2][1], true)
        // "Everywhere" ticked already asks nothing.
        menu.options = [{ id: "", text: "Everywhere", picked: true }, { id: "p-sonarr", text: "Sonarr", picked: false }]
        click(openRows("searchInOption")[0])
        compare(pickedSpy.count, 3)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !menu.open })
    }

    function test_search_in_from_the_keyboard() {
        var made = make(searchInComponent)
        var menu = made.menu
        pickedSpy.target = menu
        made.before.forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(menu.activeFocus)
        keyClick(Qt.Key_Space)
        tryVerify(function() { return menu.open })
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Space)
        compare(pickedSpy.count, 1)
        compare(pickedSpy.signalArguments[0][0], "p-sonarr4k")
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !menu.open })
        tryVerify(function() { return menu.activeFocus })
        // Busy: nothing opens.
        menu.busy = true
        keyClick(Qt.Key_Return)
        verify(!menu.open)
    }
}
