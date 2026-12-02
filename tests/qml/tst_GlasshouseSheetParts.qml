import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse

// The two parts the sheets share, by themselves: the list of which one is chosen ("How much",
// "What it could be") and the list of episodes with ticks. Each shows what it is given and only
// asks: a press, a tick, Space or Return says what the person wants, and nothing changes until
// whoever holds the choice changes it. Both take a plain list or a keyed model, and the list of
// episodes builds only the rows in sight.
TestCase {
    id: testCase
    name: "GlasshouseSheetParts"
    when: windowShown

    Window {
        id: testWindow
        width: 800; height: 700
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component {
        id: choiceMaker
        Glasshouse.ChoiceList { x: 20; y: 20; width: 552 }
    }
    Component {
        id: ticksMaker
        Glasshouse.EpisodeTicks { x: 20; y: 20; width: 552 }
    }
    Component {
        id: modelMaker
        KeyedListModel { keyFields: ["key"]; fields: ["key", "number", "title", "airWords", "ticked"] }
    }
    Component {
        id: fixModelMaker
        KeyedListModel { keyFields: ["key"]; fields: ["key", "title", "kindWords", "bestGuess", "markWords", "usable", "reasonWords", "chosen"] }
    }
    Component {
        id: getModelMaker
        KeyedListModel { keyFields: ["id"]; fields: ["id", "number", "title", "whyWords", "ticked"] }
    }
    Component {
        id: choicesModelMaker
        KeyedListModel { keyFields: ["id"]; fields: ["id", "title", "detail"] }
    }
    Component {
        id: buttonMaker
        Glasshouse.Btn { x: 20; y: 600; text: "Before" }
    }
    // A sheet with a tall body, a line that must stay in sight, and a button at its foot.
    Component {
        id: sheetMaker
        Glasshouse.Sheet {
            id: sheet
            title: "A sheet"
            property alias lower: lower
            Item { width: sheet.innerWidth; height: 500 }
            Glasshouse.Btn { id: lower; objectName: "lowerButton"; text: "Far down" }
            Item { width: sheet.innerWidth; height: 200 }
            summary: [
                Glasshouse.Txt { objectName: "sheetLine"; width: sheet.innerWidth; text: "What will happen." }
            ]
            footer: [ Glasshouse.Btn { objectName: "footButton"; text: "Done" } ]
        }
    }
    Component {
        id: shortSheetMaker
        Glasshouse.Sheet {
            id: shortSheet
            title: "A short sheet"
            Item { width: shortSheet.innerWidth; height: 120 }
        }
    }

    SignalSpy { id: askedSpy; signalName: "asked" }

    function init() {
        askedSpy.clear()
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function findAll(item, name, out) {
        var found = out || []
        if (!item) return found
        if (item.objectName === name) found.push(item)
        for (var i = 0; i < item.children.length; ++i) findAll(item.children[i], name, found)
        return found
    }
    function find(item, name) {
        var all = findAll(item, name)
        return all.length > 0 ? all[0] : null
    }
    function click(item) {
        verify(item !== null && item !== undefined)
        verify(waitForPolish(testWindow))
        mouseClick(item)
    }

    function howMuch() {
        return [{ id: "whole", title: "The whole show", detail: "24 episodes, once" },
                { id: "season", title: "One season", detail: "Season 2  ·  8 episodes" },
                { id: "some", title: "Some episodes", detail: "Tick the ones you want" },
                { id: "run", title: "A run of episodes", detail: "From one episode to another" }]
    }
    function choiceRow(list, id) {
        var rows = findAll(list, "choiceRow")
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i].choiceId === id) return rows[i]
        }
        return null
    }
    function part(row, name) { return find(row, name) }

    // ---- the list of which one is chosen ----

    function test_choices_show_what_they_are_given() {
        var list = createTemporaryObject(choiceMaker, host, { options: howMuch(), chosen: "season" })
        waitForRendering(list)
        compare(findAll(list, "choiceRow").length, 4)
        compare(list.height, 4 * 42)
        var season = choiceRow(list, "season")
        compare(part(season, "choiceTitle").text, "One season")
        compare(part(season, "choiceDetail").text, "Season 2  ·  8 episodes")
        verify(season.chosen)
        verify(part(season, "choiceFill").visible, "the chosen row is filled with the accent's soft tint")
        verify(!part(choiceRow(list, "whole"), "choiceFill").visible)
        verify(!choiceRow(list, "whole").chosen)
        // The detail sits beside the title on the same line.
        var title = part(season, "choiceTitle")
        var detail = part(season, "choiceDetail")
        fuzzyCompare(title.mapToItem(season, 0, title.height / 2).y, detail.mapToItem(season, 0, detail.height / 2).y, 1)
        verify(detail.mapToItem(season, 0, 0).x > title.mapToItem(season, 0, 0).x + title.width)
    }

    function test_a_press_asks_and_never_changes_the_choice() {
        var list = createTemporaryObject(choiceMaker, host, { options: howMuch(), chosen: "season" })
        askedSpy.target = list
        waitForRendering(list)
        click(choiceRow(list, "some"))
        compare(askedSpy.count, 1)
        compare(askedSpy.signalArguments[0][0], "some")
        compare(list.chosen, "season", "it only asks")
        verify(choiceRow(list, "season").chosen)
        verify(!choiceRow(list, "some").chosen)
        // The chosen one is not asked for again.
        click(choiceRow(list, "season"))
        compare(askedSpy.count, 1)
        // Whoever holds the choice changes it; the list follows.
        list.chosen = "some"
        verify(choiceRow(list, "some").chosen)
        verify(part(choiceRow(list, "some"), "choiceFill").visible)
    }

    function test_an_option_that_is_off_is_dimmed_with_its_reason_and_cannot_be_asked_for() {
        var options = howMuch()
        options[3] = { id: "run", title: "A run of episodes", detail: "From one episode to another",
                       off: true, reason: "This show has no episode numbers." }
        var list = createTemporaryObject(choiceMaker, host, { options: options, chosen: "whole" })
        askedSpy.target = list
        waitForRendering(list)
        var run = choiceRow(list, "run")
        verify(run.off)
        verify(part(run, "choiceBody").opacity < 0.6)
        compare(part(run, "choiceDetail").text, "This show has no episode numbers.", "its own reason in place of the detail")
        click(run)
        compare(askedSpy.count, 0)
    }

    function test_the_keyboard_moves_and_asks() {
        var before = createTemporaryObject(buttonMaker, host)
        var list = createTemporaryObject(choiceMaker, host, { options: howMuch(), chosen: "season", y: 300 })
        askedSpy.target = list
        waitForRendering(list)
        before.forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(list.activeFocus, "one Tab stop for the whole list")
        compare(list.lit, 1, "the keyboard starts on the chosen row")
        keyClick(Qt.Key_Down)
        compare(list.lit, 2)
        compare(askedSpy.count, 0, "moving asks nothing")
        keyClick(Qt.Key_Space)
        compare(askedSpy.count, 1)
        compare(askedSpy.signalArguments[0][0], "some")
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Down)
        compare(list.lit, 3, "the last row is the end")
        keyClick(Qt.Key_Return)
        compare(askedSpy.signalArguments[1][0], "run")
        keyClick(Qt.Key_Up); keyClick(Qt.Key_Up); keyClick(Qt.Key_Up); keyClick(Qt.Key_Up)
        compare(list.lit, 0)
        keyClick(Qt.Key_Tab)
        verify(!list.activeFocus, "Tab leaves the list at once")
        compare(list.chosen, "season")
    }

    function test_busy_asks_nothing() {
        var list = createTemporaryObject(choiceMaker, host, { options: howMuch(), chosen: "season", busy: true })
        askedSpy.target = list
        waitForRendering(list)
        click(choiceRow(list, "whole"))
        list.forceActiveFocus()
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Space)
        compare(askedSpy.count, 0)
    }

    function test_a_keyed_model_with_the_fix_match_shape() {
        var model = createTemporaryObject(fixModelMaker, testCase)
        model.setItems([
            { key: "a", title: "The Long Tide", kindWords: "Movie · 2024", bestGuess: true, usable: true, reasonWords: "", chosen: false },
            { key: "b", title: "Lighthouse Road", kindWords: "Movie · 2025", bestGuess: false, usable: true, reasonWords: "", chosen: false },
            { key: "c", title: "Tidewater", kindWords: "TV show · 2019", bestGuess: false, usable: false,
              reasonWords: "A different kind of title: cannot be used here.", chosen: false }])
        var list = createTemporaryObject(choiceMaker, host, {
            options: model, chosen: "b", idRole: "key", detailRole: "kindWords", reasonRole: "reasonWords",
            badgeRole: "bestGuess", badgeWords: "Best guess", stacked: true })
        askedSpy.target = list
        waitForRendering(list)
        compare(findAll(list, "choiceRow").length, 3)
        compare(list.height, 3 * 54)
        verify(choiceRow(list, "b").chosen)
        verify(part(choiceRow(list, "a"), "choiceBadge").visible)
        compare(part(choiceRow(list, "a"), "choiceBadgeText").text, "Best guess")
        verify(!part(choiceRow(list, "b"), "choiceBadge").visible)
        // Stacked: the detail under the title.
        var row = choiceRow(list, "a")
        verify(part(row, "choiceDetail").mapToItem(row, 0, 0).y > part(row, "choiceTitle").mapToItem(row, 0, 0).y + 10)
        // "usable: false" is off, with its reason.
        verify(choiceRow(list, "c").off)
        compare(part(choiceRow(list, "c"), "choiceDetail").text, "A different kind of title: cannot be used here.")
        click(choiceRow(list, "c"))
        compare(askedSpy.count, 0)
        click(choiceRow(list, "a"))
        compare(askedSpy.signalArguments[0][0], "a")
        // A row changed in place is shown as it is now.
        model.patch("a", { title: "The Long Tide (2024)" })
        compare(part(choiceRow(list, "a"), "choiceTitle").text, "The Long Tide (2024)")
        // The keyboard passes over nothing: an off row can be lit but not asked for.
        list.forceActiveFocus()
        keyClick(Qt.Key_Down); keyClick(Qt.Key_Down)
        compare(list.lit, 2)
        keyClick(Qt.Key_Space)
        compare(askedSpy.count, 1)
    }

    function test_get_episodes_choices_come_as_a_keyed_model() {
        var keyed = createTemporaryObject(choicesModelMaker, testCase)
        keyed.setItems([{ id: "season", title: "Every missing episode in Season 2", detail: "2 episodes" },
                        { id: "selected_targets", title: "Some episodes", detail: "Tick the ones you want" }])
        var list = createTemporaryObject(choiceMaker, host, { options: keyed, chosen: "season" })
        waitForRendering(list)
        compare(findAll(list, "choiceRow").length, 2)
        compare(part(choiceRow(list, "season"), "choiceDetail").text, "2 episodes")
        keyed.upsert({ id: "range", title: "A run of episodes", detail: "From one episode to another" })
        tryCompare(list, "count", 3)
        compare(list.height, 3 * 42)
    }

    // ---- the episodes with ticks ----

    function seasonRows(count) {
        var rows = []
        for (var i = 1; i <= count; ++i) {
            rows.push({ key: "S02E" + (i < 10 ? "0" + i : i), number: String(i), title: "Episode " + i,
                        airWords: "Mar " + i + ", 2021", ticked: i === 1 || i === 2 || i === 5 })
        }
        return rows
    }
    function tickRow(list, key) {
        var rows = findAll(list, "episodeTickRow")
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i].rowKey === key) return rows[i]
        }
        return null
    }

    function test_ticks_show_the_model_and_only_ask() {
        var model = createTemporaryObject(modelMaker, testCase)
        model.setItems(seasonRows(8))
        var list = createTemporaryObject(ticksMaker, host, { model: model })
        askedSpy.target = list
        waitForRendering(list)
        compare(list.height, Math.round(6.5 * 40), "a window of six and a half rows")
        verify(list.scrolls)
        verify(find(list, "episodeTicksBar").visible, "its own scrollbar")
        var first = tickRow(list, "S02E01")
        verify(first.ticked)
        compare(find(first, "episodeTickNumber").text, "1")
        compare(find(first, "episodeTickTitle").text, "Episode 1")
        compare(find(first, "episodeTickAside").text, "Mar 1, 2021")
        verify(!tickRow(list, "S02E03").ticked)
        click(tickRow(list, "S02E03"))
        compare(askedSpy.count, 1)
        compare(askedSpy.signalArguments[0][0], "S02E03")
        compare(askedSpy.signalArguments[0][1], true)
        verify(!tickRow(list, "S02E03").ticked, "it only asks")
        click(first)
        compare(askedSpy.signalArguments[1][0], "S02E01")
        compare(askedSpy.signalArguments[1][1], false)
        verify(tickRow(list, "S02E01").ticked)
        // Whoever holds the ticks changes them, in place; the row follows.
        model.patch("S02E03", { ticked: true })
        verify(tickRow(list, "S02E03").ticked)
    }

    function test_a_short_list_is_as_tall_as_its_rows() {
        var model = createTemporaryObject(getModelMaker, testCase)
        model.setItems([{ id: "e7", number: "7", title: "What the River Took", whyWords: "Not in your library yet", ticked: true },
                        { id: "e8", number: "8", title: "Festival", whyWords: "Not in your library yet", ticked: true }])
        var list = createTemporaryObject(ticksMaker, host, { model: model, keyRole: "id", asideRole: "whyWords" })
        askedSpy.target = list
        waitForRendering(list)
        compare(list.height, 80)
        verify(!list.scrolls)
        verify(!find(list, "episodeTicksBar").visible)
        compare(find(tickRow(list, "e7"), "episodeTickAside").text, "Not in your library yet")
        click(tickRow(list, "e8"))
        compare(askedSpy.signalArguments[0][0], "e8")
        compare(askedSpy.signalArguments[0][1], false)
    }

    function test_a_season_of_hundreds_builds_only_what_is_in_sight() {
        var model = createTemporaryObject(modelMaker, testCase)
        model.setItems(seasonRows(400))
        var list = createTemporaryObject(ticksMaker, host, { model: model })
        waitForRendering(list)
        compare(list.count, 400)
        var built = findAll(list, "episodeTickRow").length
        verify(built > 0 && built < 20, "built " + built + " rows")
        list.view.positionViewAtIndex(399, ListView.End)
        waitForRendering(list)
        verify(tickRow(list, "S02E400") !== null)
        verify(findAll(list, "episodeTickRow").length < 20)
    }

    function test_the_keyboard_moves_and_ticks() {
        var before = createTemporaryObject(buttonMaker, host)
        var model = createTemporaryObject(modelMaker, testCase)
        model.setItems(seasonRows(30))
        var list = createTemporaryObject(ticksMaker, host, { model: model, y: 300 })
        askedSpy.target = list
        waitForRendering(list)
        before.forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(list.activeFocus, "one Tab stop")
        compare(list.lit, 0)
        keyClick(Qt.Key_Space)
        compare(askedSpy.signalArguments[0][0], "S02E01")
        compare(askedSpy.signalArguments[0][1], false)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Down)
        compare(list.lit, 2)
        keyClick(Qt.Key_Space)
        compare(askedSpy.signalArguments[1][0], "S02E03")
        compare(askedSpy.signalArguments[1][1], true)
        // The lit row is kept in sight as it goes down the list.
        for (var i = 0; i < 20; ++i) keyClick(Qt.Key_Down)
        compare(list.lit, 22)
        waitForRendering(list)
        var lit = tickRow(list, "S02E23")
        verify(lit !== null)
        var top = lit.mapToItem(list, 0, 0).y
        verify(top >= 0 && top + lit.height <= list.height + 1, "the lit row is in sight")
        keyClick(Qt.Key_Tab)
        verify(!list.activeFocus)
    }

    function test_busy_ticks_nothing() {
        var model = createTemporaryObject(modelMaker, testCase)
        model.setItems(seasonRows(4))
        var list = createTemporaryObject(ticksMaker, host, { model: model, busy: true })
        askedSpy.target = list
        waitForRendering(list)
        click(tickRow(list, "S02E03"))
        list.forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(askedSpy.count, 0)
    }

    // ---- the keyboard's ring, and what a screen reader is told ----

    function ring(row) { return find(row, "keyboardRing") }

    function test_the_choices_ring_shows_only_once_a_key_is_used_in_the_list() {
        var list = createTemporaryObject(choiceMaker, host, { options: howMuch(), chosen: "season" })
        waitForRendering(list)
        list.forceActiveFocus()                                      // as a sheet gives it on opening
        verify(list.activeFocus)
        compare(list.lit, 1)
        verify(!ring(choiceRow(list, "season")).visible, "a list given the keyboard by the sheet shows no ring")
        keyClick(Qt.Key_Down)
        verify(ring(choiceRow(list, "some")).visible, "a key used in the list: the ring shows")
        verify(!ring(choiceRow(list, "season")).visible)
        // The keyboard leaves and comes back without a key in the list: no ring again.
        var before = createTemporaryObject(buttonMaker, host)
        before.forceActiveFocus()
        list.forceActiveFocus()
        verify(findAll(list, "keyboardRing").every(function(one) { return !one.visible }))
    }

    function test_the_ticks_ring_shows_only_once_a_key_is_used_in_the_list() {
        var model = createTemporaryObject(modelMaker, testCase)
        model.setItems(seasonRows(4))
        var list = createTemporaryObject(ticksMaker, host, { model: model })
        waitForRendering(list)
        list.forceActiveFocus()
        compare(list.lit, 0)
        verify(!ring(tickRow(list, "S02E01")).visible)
        keyClick(Qt.Key_Down)
        verify(ring(tickRow(list, "S02E02")).visible)
    }

    // The keyboard brought in by Tab or Shift-Tab shows where it is at once; given by code (as a
    // sheet gives it on opening), it does not.
    function test_the_ring_shows_when_tab_brings_the_keyboard_in() {
        var list = createTemporaryObject(choiceMaker, host, { options: howMuch(), chosen: "season" })
        var model = createTemporaryObject(modelMaker, testCase)
        model.setItems(seasonRows(4))
        var ticks = createTemporaryObject(ticksMaker, host, { model: model, y: 240 })
        var before = createTemporaryObject(buttonMaker, host)
        waitForRendering(list)
        list.forceActiveFocus(Qt.TabFocusReason)
        verify(ring(choiceRow(list, "season")).visible, "Tab into the choices: the ring on the chosen row")
        ticks.forceActiveFocus(Qt.BacktabFocusReason)
        verify(ring(tickRow(ticks, "S02E01")).visible, "Shift-Tab into the ticks: the ring on the lit row")
        verify(findAll(list, "keyboardRing").every(function(one) { return !one.visible }), "the list left shows none")
        before.forceActiveFocus()
        list.forceActiveFocus()
        verify(findAll(list, "keyboardRing").every(function(one) { return !one.visible }), "given by code: no ring")
        ticks.forceActiveFocus()
        verify(findAll(ticks, "keyboardRing").every(function(one) { return !one.visible }))
        // Real Tab presses, from a button before them.
        before.forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(list.activeFocus || ticks.activeFocus)
        var reached = list.activeFocus ? list : ticks
        verify(findAll(reached, "keyboardRing").some(function(one) { return one.visible }), "a Tab press shows it")
    }

    // find-v2-3: a list with no rows has nothing to show the keyboard, so Tab passes it by. One
    // that loses its rows while it holds the keyboard keeps it, without a warning, until it goes.
    function test_a_list_with_no_rows_is_not_a_tab_stop() {
        failOnWarning(/activeFocusOnTab/)
        var before = createTemporaryObject(buttonMaker, host, { y: 0 })
        var list = createTemporaryObject(choiceMaker, host, { options: [], y: 40 })
        var model = createTemporaryObject(modelMaker, testCase)
        var ticks = createTemporaryObject(ticksMaker, host, { model: model, y: 120 })
        var after = createTemporaryObject(buttonMaker, host, { y: 200, text: "After" })
        waitForRendering(after)
        compare(list.count, 0)
        compare(ticks.count, 0)
        before.forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(after.activeFocus, "Tab goes past both empty lists")
        keyClick(Qt.Key_Tab, Qt.ShiftModifier)
        verify(before.activeFocus, "and so does Shift-Tab")
        // With rows they are Tab stops again.
        list.options = howMuch()
        model.setItems(seasonRows(3))
        tryCompare(ticks, "count", 3)
        keyClick(Qt.Key_Tab)
        verify(list.activeFocus)
        keyClick(Qt.Key_Tab)
        verify(ticks.activeFocus)
        // Emptied while it holds the keyboard: it keeps it, and Tab moves on from it.
        model.setItems([])
        tryCompare(ticks, "count", 0)
        verify(ticks.activeFocus)
        keyClick(Qt.Key_Tab)
        verify(after.activeFocus)
        keyClick(Qt.Key_Tab, Qt.ShiftModifier)
        verify(list.activeFocus, "the emptied list is passed by once it has let the keyboard go")
        list.options = []
        tryCompare(list, "count", 0)
        keyClick(Qt.Key_Tab)
        verify(after.activeFocus)
        keyClick(Qt.Key_Tab, Qt.ShiftModifier)
        verify(before.activeFocus)
    }

    function test_a_screen_reader_is_told_the_row_the_arrows_moved_to() {
        var list = createTemporaryObject(choiceMaker, host, { options: howMuch(), chosen: "season" })
        waitForRendering(list)
        list.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(choiceRow(list, "some").Accessible.focused)
        verify(choiceRow(list, "some").Accessible.focusable)
        verify(!choiceRow(list, "season").Accessible.focused)

        var model = createTemporaryObject(modelMaker, testCase)
        model.setItems(seasonRows(4))
        var ticks = createTemporaryObject(ticksMaker, host, { model: model, y: 300 })
        waitForRendering(ticks)
        ticks.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(tickRow(ticks, "S02E02").Accessible.focused)
        verify(!tickRow(ticks, "S02E01").Accessible.focused)
    }

    // ---- a long list of choices, and a badge in each row's own words ----

    function manyChoices(count) {
        var out = []
        for (var i = 0; i < count; ++i) {
            out.push({ id: "c" + i, title: "Title " + i, detail: "Movie · " + (2000 + i) })
        }
        return out
    }

    function test_a_long_list_of_choices_builds_only_what_is_in_sight() {
        var list = createTemporaryObject(choiceMaker, host, { options: manyChoices(25), chosen: "c20", stacked: true, rows: 5.5 })
        askedSpy.target = list
        waitForRendering(list)
        compare(list.count, 25)
        compare(list.height, Math.round(5.5 * 54), "a window of five and a half rows")
        // The rows in sight and the list's own buffer below them (six and six here once the
        // list has settled), never all 25.
        var built = findAll(list, "choiceRow").length
        verify(built > 0 && built < 20, "built " + built + " rows")
        verify(find(list, "choiceBar").visible, "its own scrollbar")
        // The chosen row is found though it is not built, and the arrows keep the lit row in sight.
        list.forceActiveFocus()
        compare(list.lit, 20)
        keyClick(Qt.Key_Down)
        compare(list.lit, 21)
        waitForRendering(list)
        var lit = choiceRow(list, "c21")
        verify(lit !== null)
        var top = lit.mapToItem(list, 0, 0).y
        verify(top >= -1 && top + lit.height <= list.height + 1, "the lit row is in sight")
        keyClick(Qt.Key_Space)
        compare(askedSpy.signalArguments[0][0], "c21")
        // A short list is as tall as its rows and does not scroll.
        var brief = createTemporaryObject(choiceMaker, host, { options: howMuch(), chosen: "whole", rows: 5.5, y: 400 })
        waitForRendering(brief)
        compare(brief.height, 4 * 42)
        verify(!find(brief, "choiceBar").visible)
    }

    function test_a_badge_can_carry_each_row_s_own_words() {
        var model = createTemporaryObject(fixModelMaker, testCase)
        model.setItems([
            { key: "a", title: "The Long Tide", kindWords: "Movie · 2024", markWords: "Matched to now", usable: true },
            { key: "b", title: "Lighthouse Road", kindWords: "Movie · 2025", markWords: "", usable: true }])
        var list = createTemporaryObject(choiceMaker, host, {
            options: model, idRole: "key", detailRole: "kindWords", badgeRole: "markWords", stacked: true })
        waitForRendering(list)
        verify(part(choiceRow(list, "a"), "choiceBadge").visible)
        compare(part(choiceRow(list, "a"), "choiceBadgeText").text, "Matched to now")
        verify(!part(choiceRow(list, "b"), "choiceBadge").visible)
        model.patch("b", { markWords: "Best guess" })
        compare(part(choiceRow(list, "b"), "choiceBadgeText").text, "Best guess")
    }

    // ---- the sheet: a part that does not scroll, a body that shows where the keyboard is ----

    function test_the_sheet_keeps_its_summary_out_of_the_scroll_and_follows_the_keyboard() {
        var before = createTemporaryObject(buttonMaker, host)
        before.forceActiveFocus()
        var sheet = createTemporaryObject(sheetMaker, host)
        sheet.open()
        tryCompare(sheet, "opened", true)
        var body = find(sheet.contentItem, "sheetBody")
        var line = find(sheet.contentItem, "sheetLine")
        var foot = find(sheet.contentItem, "footButton")
        verify(waitForPolish(testWindow))
        // The summary lies below the body, outside it, and above the foot.
        var inside = false
        for (var up = line; up !== null; up = up.parent) if (up === body) inside = true
        verify(!inside, "the summary does not scroll")
        var lineY = line.mapToItem(sheet.contentItem, 0, 0).y
        verify(lineY >= body.y + body.height - 1, "under the body")
        verify(lineY + line.height <= foot.mapToItem(sheet.contentItem, 0, 0).y, "above the buttons")
        verify(sheet.height <= testWindow.height)
        // The body scrolls, and says so.
        verify(body.contentHeight > body.height)
        verify(find(sheet.contentItem, "sheetBodyBar").visible, "a scrollbar when it can scroll")
        compare(body.contentY, 0)
        // The keyboard moved below what is in sight: the body follows it.
        sheet.lower.forceActiveFocus()
        var top = sheet.lower.mapToItem(body, 0, 0).y
        verify(top >= 0 && top + sheet.lower.height <= body.height, "the control with the keyboard is in sight (" + top + ")")
        sheet.close()
    }

    function test_a_short_sheet_has_no_scrollbar() {
        var sheet = createTemporaryObject(shortSheetMaker, host)
        sheet.open()
        tryCompare(sheet, "opened", true)
        var body = find(sheet.contentItem, "sheetBody")
        verify(body.contentHeight > 0)
        verify(body.contentHeight <= body.height)
        verify(!find(sheet.contentItem, "sheetBodyBar").visible)
        sheet.close()
    }

    function test_a_plain_list_works_too() {
        var list = createTemporaryObject(ticksMaker, host, { model: seasonRows(3) })
        askedSpy.target = list
        waitForRendering(list)
        compare(list.count, 3)
        compare(list.height, 120)
        verify(tickRow(list, "S02E02").ticked)
        click(tickRow(list, "S02E02"))
        compare(askedSpy.signalArguments[0][1], false)
    }
}
