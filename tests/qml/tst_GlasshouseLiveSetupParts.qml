import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtTest
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/live" as Live
import "support" as Support

// The parts Live TV set-up is made of, each on its own: a group (its title, status word, grey
// line, orange line, card, note and fold, and what its card holds in each state), a folded group
// (one button for its head, its inside built only while open) and the row every list of the page
// is made of (it wraps and grows, puts its buttons under its words when narrow, and says a note
// in one of four tones). The parts draw what they are handed and work nothing out; here they are
// handed the values the store would give, with the words of the set-up's own words file.
TestCase {
    id: testCase
    name: "GlasshouseLiveSetupParts"
    when: windowShown

    Window {
        id: testWindow
        width: 1208; height: 848
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }

    Live.LiveSetupText { id: setupWords }
    SignalSpy { id: spy }

    // ---- makers ----

    // A group with two rows; `rows` is built only while the card shows rows.
    Component {
        id: groupMaker
        Live.LiveSetupGroup {
            x: 20; y: 20; width: 744
            words: setupWords
            key: "who"
            title: setupWords.whoHeading
            state: "shown"
            Column {
                objectName: "testRows"
                Live.LiveSetupRow { objectName: "testRowOne"; width: parent.width; words: setupWords; title: "Owner's profile"; line: setupWords.ownerAlways; initial: "O" }
                Live.LiveSetupRow { objectName: "testRowTwo"; width: parent.width; words: setupWords; title: "Managed profile"; line: setupWords.cantShow; lineTone: "text3"; initial: "M"; last: true }
            }
        }
    }
    // A folded group whose head opens and closes it, as the page does.
    Component {
        id: foldGroupMaker
        Live.LiveSetupFoldGroup {
            x: 20; y: 20; width: 744
            words: setupWords
            key: "addresses"
            title: setupWords.addressesHeading
            summary: setupWords.addressesLine
            state: "folded"
            onToggled: open = !open
            Column {
                objectName: "testRows"
                Live.LiveSetupRow { width: parent.width; words: setupWords; title: "channels.example.com"; line: "Web"; last: true }
            }
        }
    }
    Component {
        id: rowMaker
        Live.LiveSetupRow {
            x: 20; y: 20; width: 744
            words: setupWords
            title: "Local Channels"
            line: "1 watching now"
        }
    }
    Component {
        id: rowWithButtonMaker
        Live.LiveSetupRow {
            x: 20; y: 20; width: 744
            words: setupWords
            title: "Managed profile"
            line: setupWords.cantShow
            lineTone: "text3"
            initial: "M"
            Glasshouse.Btn { objectName: "testChange"; text: setupWords.change }
        }
    }

    // A row inside something that keeps a row's fold in sight, as the page does.
    Component {
        id: keeperOfFoldsMaker
        Item {
            property var handed: []
            function keepRowFoldInSight(fold) {
                var list = handed
                list.push(fold)
                handed = list
            }
            x: 20; y: 20; width: 744; height: 400
            Column {
                width: parent.width
                Live.LiveSetupRow {
                    objectName: "testKeptRow"
                    width: parent.width
                    words: setupWords
                    title: "Local Channels"
                    line: "1 watching now"
                }
            }
        }
    }

    function init() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        mouseMove(host, 1200, 840)
    }

    // ---- helpers ----

    function make(component, properties) {
        var item = createTemporaryObject(component, host, properties || ({}))
        verify(item !== null)
        waitForRendering(item)
        return item
    }
    function part(item, name) {
        var found = findChild(item, name)
        verify(found !== null, name)
        return found
    }
    function shown(item) {
        for (var at = item; at !== null && at !== undefined; at = at.parent) {
            if (!at.visible || at.opacity === 0) {
                return false
            }
        }
        return true
    }
    // Shown and found: a part that is there but hidden counts as not drawn.
    function drawn(item, name) {
        var found = findChild(item, name)
        return found !== null && shown(found)
    }
    function sameColour(a, b) {
        return Math.abs(a.r - b.r) < 0.01 && Math.abs(a.g - b.g) < 0.01 && Math.abs(a.b - b.b) < 0.01 && Math.abs(a.a - b.a) < 0.01
    }
    function watch(target, signalName) {
        spy.signalName = ""
        spy.target = target
        spy.signalName = signalName
        spy.clear()
        verify(spy.valid)
    }
    function topIn(item, inside) {
        return Math.round(item.mapToItem(inside, 0, 0).y)
    }
    function leftIn(item, inside) {
        return Math.round(item.mapToItem(inside, 0, 0).x)
    }
    // A failure as the store keeps one for a group.
    function failure(extra) {
        var f = { words: setupWords.readFailed, line: setupWords.text.unknownAnswerWords, code: "LIVE_SOMETHING_NEW",
                  said: "Something new happened", foldRows: setupWords.failureFold("LIVE_SOMETHING_NEW", "Something new happened") }
        for (var k in (extra || {})) {
            f[k] = extra[k]
        }
        return f
    }

    // ---- a group ----

    function test_a_group_draws_its_title_status_help_warning_and_note() {
        var g = make(groupMaker)
        compare(g.objectName, "liveSetupGroup_who")
        compare(part(g, "sectionTitle").text, "Who can watch")

        // Nothing is drawn for what is "".
        verify(!drawn(g, "liveSetupGroupStatus"), "no status word")
        verify(!drawn(g, "liveSetupGroupHelp"), "no grey line")
        verify(!drawn(g, "liveSetupVpnWarning"), "no orange line")
        verify(!drawn(g, "liveSetupGroupNote"), "no note")
        verify(!drawn(g, "liveSetupGroupFold"), "no fold")

        g.key = "protect"
        g.title = setupWords.protectHeading
        g.status = { text: "Use the VPN when it works", tone: "good" }
        g.help = "One add-on has a rule of its own, set outside the app."
        g.warning = "Live TV must use the VPN, and the VPN isn't ready."
        g.note = setupWords.savedAsChanged
        g.noteIcon = "check-circle"
        waitForRendering(g)
        compare(g.objectName, "liveSetupGroup_protect")

        var status = part(g, "liveSetupGroupStatus")
        verify(shown(status))
        compare(status.text, "Use the VPN when it works")
        compare(status.tone, "good")
        g.status = { text: "Off", tone: "quiet" }
        compare(status.tone, "quiet")
        // the status word stands at the title's right
        var title = part(g, "sectionTitle")
        verify(leftIn(status, g) + status.width <= g.width && leftIn(status, g) + status.width >= g.width - 4)
        verify(Math.abs(topIn(status, g) + status.height / 2 - (topIn(title, g) + title.height / 2)) <= 1, "level with the title")

        var help = part(g, "liveSetupGroupHelp")
        verify(shown(help))
        compare(help.text, "One add-on has a rule of its own, set outside the app.")
        verify(topIn(help, g) >= topIn(title, g) + title.height)

        var warning = part(g, "liveSetupVpnWarning")
        verify(shown(warning))
        compare(warning.text, "Live TV must use the VPN, and the VPN isn't ready.")
        verify(topIn(warning, g) >= topIn(help, g) + help.height, "the orange line under the grey line")
        var rows = part(g, "testRows")
        verify(topIn(rows, g) >= topIn(warning, g) + warning.height + 8, "and 8 above the card")

        var note = part(g, "liveSetupGroupNote")
        verify(shown(note))
        compare(note.text, "Changes are saved as you make them.")
        verify(topIn(note, g) > topIn(rows, g) + rows.height, "the note under the card")
        compare(part(g, "liveSetupGroupNoteIcon").name, "check-circle")
        g.noteIcon = "info"
        compare(part(g, "liveSetupGroupNoteIcon").name, "info")

        // Each goes again with its words.
        g.status = { text: "", tone: "" }
        g.help = ""
        g.warning = ""
        g.note = ""
        waitForRendering(g)
        verify(!drawn(g, "liveSetupGroupStatus"))
        verify(!drawn(g, "liveSetupGroupHelp"))
        verify(!drawn(g, "liveSetupVpnWarning"))
        verify(!drawn(g, "liveSetupGroupNote"))
    }

    function test_a_groups_note_shows_only_while_it_shows_its_rows_data() {
        return [{ tag: "shown", state: "shown", note: true },
                { tag: "lists off", state: "listsOff", note: true },
                { tag: "empty", state: "empty", note: true },
                { tag: "loading", state: "loading", note: false },
                { tag: "failed", state: "failed", note: false },
                { tag: "refused", state: "notAllowed", note: false }]
    }
    function test_a_groups_note_shows_only_while_it_shows_its_rows(data) {
        var g = make(groupMaker, { state: data.state, failure: failure(), note: setupWords.savedAsChanged })
        compare(drawn(g, "liveSetupGroupNote"), data.note, "the note in state " + data.state)
        compare(drawn(g, "liveSetupGroupNoteIcon"), data.note, "and its icon")
    }

    function test_a_group_grows_for_long_words() {
        var g = make(groupMaker, { width: 360 })
        g.help = "One add-on has a rule of its own, set outside the app, and this line is long enough to wrap."
        g.note = setupWords.whoNote
        waitForRendering(g)
        var help = part(g, "liveSetupGroupHelp"), note = part(g, "liveSetupGroupNote")
        verify(help.lineCount > 1, "the grey line wraps")
        verify(note.lineCount > 1, "the note wraps")
        verify(help.width <= g.width)
        verify(leftIn(note, g) + note.width <= g.width)
        compare(g.height, g.implicitHeight)
        verify(g.height >= topIn(note, g) + note.height, "the group holds all of it")
    }

    function test_a_groups_card_in_each_state() {
        var g = make(groupMaker, { state: "loading" })
        // Loading: the busy mark alone, named, and no row built, never an empty sentence.
        var loading = part(g, "liveSetupGroupLoading")
        verify(shown(loading))
        compare(loading.Accessible.name, "Loading Who can watch")
        compare(Math.round(loading.height), 58)
        verify(findChild(g, "testRows") === null, "no row is built while loading")
        verify(!drawn(g, "liveSetupGroupEmpty"))
        verify(!drawn(g, "liveSetupGroupFailed"))

        g.state = "shown"
        waitForRendering(g)
        verify(!drawn(g, "liveSetupGroupLoading"))
        var rows = part(g, "testRows")
        verify(shown(rows))
        compare(rows.width, g.width, "the rows take the card's width")
        compare(part(g, "testRowOne").width, g.width)

        g.state = "listsOff"
        waitForRendering(g)
        verify(shown(part(g, "testRows")), "rows without names are drawn as shown")

        // Empty: the store's sentence, and a button only when one is given.
        g.state = "empty"
        g.emptyWords = setupWords.sourcesEmpty
        waitForRendering(g)
        var empty = part(g, "liveSetupGroupEmpty")
        verify(shown(empty))
        compare(part(empty, "liveSetupGroupEmptyText").text, "No add-on brings Live TV yet.")
        verify(!drawn(g, "liveSetupOpenStore"), "no button when none is given")
        g.emptyButton = setupWords.openStore
        waitForRendering(g)
        var store = part(g, "liveSetupOpenStore")
        verify(shown(store))
        compare(store.text, "Open the add-on store")
        verify(leftIn(store, g) > g.width / 2, "at the line's right")
        watch(g, "emptyPressed")
        mouseClick(store)
        compare(spy.count, 1)

        // A group whose own rows sit around the empty line keeps them (an empty list draws none).
        verify(findChild(g, "testRows") !== null)
    }

    function test_a_failed_or_refused_group_says_so_with_try_again_data() {
        return [
            { tag: "failed", state: "failed", words: "Couldn't read this part." },
            { tag: "notAllowed", state: "notAllowed", words: "You can't change this part on this server." }
        ]
    }
    function test_a_failed_or_refused_group_says_so_with_try_again(data) {
        var g = make(groupMaker)
        var rowsBefore = part(g, "testRows")
        g.failure = failure({ words: data.words })
        g.state = data.state
        waitForRendering(g)

        var failed = part(g, "liveSetupGroupFailed")
        verify(shown(failed))
        compare(part(failed, "liveSetupGroupFailedText").text, data.words)
        var line = part(failed, "liveSetupGroupFailedLine")
        verify(shown(line))
        compare(line.text, "The server answered in a way Elixir doesn't understand.")
        var retry = part(failed, "liveSetupGroupRetry")
        compare(retry.text, "Try again")
        compare(retry.variant, "secondary")
        compare(retry.size, "small")
        watch(g, "retried")
        mouseClick(retry)
        compare(spy.count, 1)

        // The server's own code and words, in a closed fold under the row.
        var fold = part(failed, "liveSetupGroupFailedFold")
        verify(shown(fold))
        compare(fold.objectName, "liveSetupGroupFailedFold")
        var whole = fold.parent
        while (whole !== null && whole.rows === undefined) {
            whole = whole.parent
        }
        verify(whole !== null)
        compare(whole.open, false)
        compare(whole.rows.length, 2)
        compare(whole.rows[0].value, "LIVE_SOMETHING_NEW")

        // The rows the group already showed stay drawn above it.
        var rows = part(g, "testRows")
        compare(rows, rowsBefore, "the rows are not built again")
        verify(shown(rows))
        verify(topIn(failed, g) >= topIn(rows, g) + rows.height)

        // No line and no fold when the store keeps none.
        g.failure = failure({ words: data.words, line: "", foldRows: [] })
        waitForRendering(g)
        verify(!drawn(g, "liveSetupGroupFailedLine"))
        verify(!drawn(g, "liveSetupGroupFailedFold"))
        verify(shown(part(g, "liveSetupGroupRetry")))
    }

    function test_a_groups_fold_is_drawn_closed_only_under_its_rows() {
        var g = make(groupMaker, { key: "sources", title: setupWords.sourcesHeading, state: "loading" })
        g.foldRows = [{ label: setupWords.foldAddonId("Local Channels"), value: "local" }]
        waitForRendering(g)
        verify(!drawn(g, "liveSetupGroupFold"), "not while loading")
        g.state = "shown"
        waitForRendering(g)
        var fold = part(g, "liveSetupGroupFold")
        verify(shown(fold))
        var rows = part(g, "testRows")
        verify(topIn(fold, g) >= topIn(rows, g) + rows.height, "under the card")
        g.state = "listsOff"
        verify(shown(part(g, "liveSetupGroupFold")))
        g.foldRows = []
        waitForRendering(g)
        verify(!drawn(g, "liveSetupGroupFold"), "nothing to show")
    }

    // ---- a folded group ----

    function test_a_folded_group_opens_and_closes_by_press_and_key_and_builds_its_inside_only_open() {
        var g = make(foldGroupMaker)
        compare(g.objectName, "liveSetupGroup_addresses")
        var head = part(g, "liveSetupFold_addresses")
        compare(head.Accessible.role, Accessible.Button)
        compare(head.Accessible.name, "Allowed addresses")
        compare(head.Accessible.description, "Where the server may fetch Live TV from.")
        compare(head.Accessible.checkable, true)
        compare(head.Accessible.checked, false)
        compare(head.activeFocusOnTab, true)
        var headTitle = part(g, "liveSetupFoldTitle"), headSummary = part(g, "liveSetupFoldSummary")
        compare(Math.round(head.height), Math.round(Math.max(60, headTitle.height + 3 + headSummary.height + 22)),
                "the words with 11 above and below, at least 60")
        if (Qt.platform.os === "osx")
            compare(Math.round(head.height), 60, "a head of a title and one line is 60, as drawn")
        compare(part(g, "liveSetupFoldTitle").text, "Allowed addresses")
        compare(part(g, "liveSetupFoldSummary").text, "Where the server may fetch Live TV from.")
        compare(part(g, "liveSetupFoldChevron").name, "chevron-right")
        verify(!drawn(g, "liveSetupFoldCount"), "no count while none is given")
        verify(findChild(g, "testRows") === null, "nothing inside is built while folded")
        verify(findChild(g, "liveSetupGroupLoading") === null)

        // A press anywhere on the head toggles it once.
        watch(g, "toggled")
        mouseClick(head, head.width - 40, head.height / 2)
        compare(spy.count, 1)
        compare(g.open, true)
        compare(head.Accessible.checked, true)
        compare(part(g, "liveSetupFoldChevron").name, "chevron-down")
        g.state = "loading"
        waitForRendering(g)
        verify(shown(part(g, "liveSetupGroupLoading")), "its read shows the busy mark")
        compare(part(g, "liveSetupGroupLoading").Accessible.name, "Loading Allowed addresses")
        g.state = "shown"
        g.detail = "3"
        waitForRendering(g)
        verify(shown(part(g, "testRows")))
        verify(topIn(part(g, "testRows"), g) >= Math.round(head.height), "the inside is under the head")
        compare(part(g, "liveSetupFoldCount").text, "3")
        verify(g.height > head.height + 40, "the group grows for its inside")

        mouseClick(head)
        compare(spy.count, 2)
        compare(g.open, false)
        tryVerify(function() { return findChild(g, "testRows") === null }, 1000, "closing takes the inside away")
        tryVerify(function() { return Math.round(g.height) === Math.round(head.height) }, 1000, "and the group is its head again")

        // The keyboard: the ring, and Return, Enter and Space toggle once each.
        head.forceActiveFocus()
        tryCompare(head, "activeFocus", true)
        verify(shown(part(g, "liveSetupFoldRing")))
        keyClick(Qt.Key_Return)
        compare(spy.count, 3)
        compare(g.open, true)
        keyClick(Qt.Key_Space)
        compare(spy.count, 4)
        compare(g.open, false)
        keyClick(Qt.Key_Enter)
        compare(spy.count, 5)
        compare(g.open, true)
        verify(typeof g.keyPressed === "function", "the head takes its keys in one place")
        var repeat = { isAutoRepeat: true, accepted: false }
        g.keyPressed(repeat)
        compare(spy.count, 5, "a held key's repeats toggle nothing more")
        compare(repeat.accepted, true)
        head.focus = false
        verify(!drawn(g, "liveSetupFoldRing"))
    }

    function test_a_folded_group_draws_its_inside_by_state() {
        var g = make(foldGroupMaker, { open: true, state: "failed" })
        g.failure = failure()
        waitForRendering(g)
        var failed = part(g, "liveSetupGroupFailed")
        verify(shown(failed))
        watch(g, "retried")
        mouseClick(part(failed, "liveSetupGroupRetry"))
        compare(spy.count, 1)

        g.state = "empty"
        g.emptyWords = setupWords.addressesEmpty
        waitForRendering(g)
        compare(part(g, "liveSetupGroupEmptyText").text, "No allowed addresses.")
        verify(!drawn(g, "liveSetupGroupFailed"))

        // Its own foot fold, under its card, only while it shows rows.
        g.state = "shown"
        g.foldRows = [{ label: setupWords.foldAddressId("channels.example.com"), value: "rule-1" }]
        waitForRendering(g)
        var fold = part(g, "liveSetupGroupFold")
        verify(shown(fold))
        verify(topIn(fold, g) >= topIn(part(g, "testRows"), g) + part(g, "testRows").height)
        g.open = false
        waitForRendering(g)
        verify(!drawn(g, "liveSetupGroupFold"), "closed: nothing of the inside")
    }

    function test_a_folded_group_wraps_its_words() {
        var g = make(foldGroupMaker, { width: 360, key: "keys", title: setupWords.keysHeading, summary: setupWords.keysLine })
        compare(g.objectName, "liveSetupGroup_keys")
        var head = part(g, "liveSetupFold_keys")
        var summary = part(g, "liveSetupFoldSummary")
        verify(summary.lineCount > 1, "the summary wraps")
        verify(head.height >= summary.height + 20, "the head grows for it")
        verify(leftIn(summary, g) + summary.width <= g.width - 18)
    }

    // ---- a row ----

    function test_a_row_wraps_and_grows_and_puts_its_buttons_under_its_words_when_narrow() {
        var r = make(rowWithButtonMaker)
        var title = part(r, "liveSetupRowTitle"), line = part(r, "liveSetupRowLine"), button = part(r, "testChange")
        compare(Math.round(r.height), Math.round(Math.max(58, title.height + 3 + line.height + 22)), "the words with 11 above and below, at least 58")
        if (Qt.platform.os === "osx")   // with the Mac's font; other fonts draw taller lines
            compare(Math.round(r.height), 58, "a row of a title and one line is 58, as drawn")
        compare(line.lineHeight, 1, "the line is set as the drawing sets it")
        compare(leftIn(title, r), 62, "after the initial")
        verify(!r.stackedTrail)
        verify(leftIn(button, r) + button.width <= r.width - 11 && leftIn(button, r) + button.width >= r.width - 13, "the buttons at the right, 12 in")
        verify(leftIn(title, r) + title.width <= leftIn(button, r) - 16, "the words stop before the buttons")
        verify(sameColour(line.color, Glasshouse.Tokens.text3), "a greyer line")
        r.lineTone = "text2"
        verify(sameColour(line.color, Glasshouse.Tokens.text2))

        // A long address, which has no space to break at, wraps anywhere and the row grows.
        r.title = "http://channels-of-a-very-long-name.example.com:8080/a/path/that/goes/on/and/on/for/ever/and/ever"
        waitForRendering(r)
        verify(title.lineCount > 1, "the title wraps")
        verify(r.height > 58, "and the row grows")
        verify(leftIn(title, r) + title.width <= leftIn(button, r) - 16)
        verify(topIn(line, r) + line.height <= r.height - 11, "nothing is cut: 11 under the words")
        compare(title.elide, Text.ElideNone)

        // Narrow: the buttons go under the words, at the words' left.
        r.width = 360
        waitForRendering(r)
        verify(r.stackedTrail)
        compare(leftIn(button, r), 62)
        verify(topIn(button, r) >= topIn(line, r) + line.height + 8)
        verify(r.height >= topIn(button, r) + button.height + 8)
        verify(leftIn(title, r) + title.width <= r.width - 18)

        // No tile: the words start at 18.
        var plain = make(rowMaker)
        compare(leftIn(part(plain, "liveSetupRowTitle"), plain), 18)
        verify(!plain.stackedTrail, "a row with no buttons never stacks")
        plain.icon = "live"
        waitForRendering(plain)
        compare(leftIn(part(plain, "liveSetupRowTitle"), plain), 62)
        compare(part(plain, "liveSetupRowTile").icon, "live")
        verify(sameColour(part(plain, "liveSetupRowTile").tone, Glasshouse.Tokens.teal))
        plain.icon = "user"
        plain.tone = Glasshouse.Tokens.grey
        verify(sameColour(part(plain, "liveSetupRowTile").tone, Glasshouse.Tokens.grey))
    }

    function test_a_rows_status_word_hairline_and_spoken_words() {
        var r = make(rowWithButtonMaker, { status: { text: "Playing", tone: "good" } })
        var status = part(r, "liveSetupRowStatus")
        verify(shown(status))
        compare(status.text, "Playing")
        compare(status.tone, "good")
        verify(leftIn(status, r) + status.width < leftIn(part(r, "testChange"), r), "first in the trail, then the buttons")
        compare(r.Accessible.role, Accessible.ListItem)
        compare(r.Accessible.name, "Managed profile")
        compare(r.Accessible.description, "Elixir can't show what is set. Playing")
        verify(shown(part(r, "liveSetupRowHairline")))
        r.last = true
        verify(!drawn(r, "liveSetupRowHairline"))
        r.status = { text: "", tone: "" }
        verify(!drawn(r, "liveSetupRowStatus"))
        compare(r.Accessible.description, "Elixir can't show what is set.")
        r.status = { text: "Turning off…", tone: "busy" }
        compare(part(r, "liveSetupRowStatus").tone, "busy")
    }

    function test_a_rows_note_is_drawn_in_its_tone_data() {
        return [
            { tag: "calm", tone: "calm", icon: "info", ink: Glasshouse.Tokens.text2 },
            { tag: "good", tone: "good", icon: "check", ink: Glasshouse.Tokens.green },
            { tag: "attention", tone: "attention", icon: "warning", ink: Glasshouse.Tokens.orange },
            { tag: "bad", tone: "bad", icon: "warning", ink: Glasshouse.Tokens.redText }
        ]
    }
    function test_a_rows_note_is_drawn_in_its_tone(data) {
        var r = make(rowWithButtonMaker)
        verify(!drawn(r, "liveSetupRowNote"), "no note")
        var before = r.height
        r.note = "The server answered in a way Elixir doesn't understand."
        r.noteTone = data.tone
        waitForRendering(r)
        var note = part(r, "liveSetupRowNote")
        verify(shown(note))
        var words = part(note, "liveSetupRowNoteText")
        compare(words.text, "The server answered in a way Elixir doesn't understand.")
        verify(sameColour(words.color, data.ink), "the note's ink")
        var icon = part(note, "liveSetupRowNoteIcon")
        compare(icon.name, data.icon)
        verify(sameColour(icon.color, data.ink), "the icon's ink")
        compare(leftIn(note, r), 62, "under the words")
        verify(topIn(note, r) >= topIn(part(r, "liveSetupRowLine"), r) + part(r, "liveSetupRowLine").height)
        verify(r.height >= before + note.height, "the row grows for it")
        compare(r.Accessible.description, "Elixir can't show what is set. The server answered in a way Elixir doesn't understand.")

        // The note's button, only when it has words.
        verify(!drawn(r, "liveSetupRowNoteButton"))
        r.noteButton = setupWords.openAddon
        waitForRendering(r)
        var button = part(r, "liveSetupRowNoteButton")
        verify(shown(button))
        compare(button.text, "Open add-on")
        compare(button.variant, "quiet")
        verify(leftIn(button, r) > leftIn(words, r), "at the note's right")
        watch(r, "notePressed")
        mouseClick(button)
        compare(spy.count, 1)

        // The note's fold, closed, only when it has rows.
        verify(!drawn(r, "liveSetupRowNoteFold"))
        r.noteFold = setupWords.failureFold("LIVE_SOMETHING_NEW", "Something new happened")
        waitForRendering(r)
        var fold = part(r, "liveSetupRowNoteFold")
        verify(shown(fold))
        verify(topIn(fold, r) >= topIn(note, r) + note.height, "under the note")
        compare(leftIn(fold, r), 62)
        verify(r.height >= topIn(fold, r) + fold.height)
        r.noteFold = setupWords.failureFold("", "")
        waitForRendering(r)
        verify(!drawn(r, "liveSetupRowNoteFold"), "a note with no code has no fold")

        r.note = ""
        waitForRendering(r)
        verify(!drawn(r, "liveSetupRowNote"))
        compare(r.height, before, "back to its own height")
    }

    // Each fold of a row the person opens (the row's own, the one under its note) is handed to
    // what holds the row, to be brought into sight; closing hands nothing; a row alone asks nobody.
    function test_a_rows_opened_fold_is_handed_to_what_keeps_it_in_sight() {
        var keeper = make(keeperOfFoldsMaker)
        var r = part(keeper, "testKeptRow")
        r.fold.toggleName = "liveSetupPlaybackFold"
        r.fold.rows = setupWords.playbackFold({ foldNumber: "s-1", foldWay: "server_relay", foldState: "playing", foldRevision: 3, foldFailovers: 0, foldRenewals: 1 })
        r.note = "Couldn't stop it."
        r.noteTone = "bad"
        r.noteFold = setupWords.failureFold("LIVE_SOMETHING_NEW", "Something new happened")
        waitForRendering(r)
        var own = part(r, "liveSetupPlaybackFold"), under = part(r, "liveSetupRowNoteFold")
        mouseClick(own)
        compare(keeper.handed.length, 1)
        verify(keeper.handed[0] === own.parent, "the row's own fold")
        mouseClick(own)
        compare(keeper.handed.length, 1, "closing hands nothing")
        waitForRendering(r)
        mouseClick(under)
        compare(keeper.handed.length, 2)
        verify(keeper.handed[1] === under.parent, "the fold under the note")
        var alone = make(rowMaker)
        alone.fold.rows = setupWords.playbackFold({ foldNumber: "s-2" })
        waitForRendering(alone)
        mouseClick(part(alone, "liveSetupRowFold"))
        verify(alone.fold.open, "a row alone opens its fold and asks nobody")
    }

    function test_a_rows_own_fold_is_drawn_closed_under_its_words() {
        var r = make(rowMaker, { initial: "S" })
        verify(!drawn(r, "liveSetupPlaybackFold"))
        r.fold.toggleName = "liveSetupPlaybackFold"
        r.fold.rows = setupWords.playbackFold({ foldNumber: "s-1", foldWay: "server_relay", foldState: "playing", foldRevision: 3, foldFailovers: 0, foldRenewals: 1 })
        waitForRendering(r)
        var toggle = part(r, "liveSetupPlaybackFold")
        verify(shown(toggle))
        compare(r.fold.open, false)
        compare(leftIn(toggle, r), 62)
        verify(r.height >= topIn(toggle, r) + toggle.height)
        // No loose space under "Details for fixing problems": its words stand 20 over the row's
        // foot, as drawn.
        compare(Math.round(r.height - (topIn(toggle, r) + toggle.height / 2)), 20, "20 under the fold's words")
        var closed = r.height
        mouseClick(toggle)
        compare(r.fold.open, true)
        waitForRendering(r)
        verify(r.height > closed, "the row grows when its fold opens")
        compare(r.fold.count, 5)
        // The words file's title for the fold.
        compare(toggle.Accessible.name, "Details for fixing problems")
    }

    // A row with a note's fold and its own fold carries two folds of different names: the one
    // under the note says it holds what the server answered.
    function test_a_notes_fold_and_the_rows_own_fold_are_named_apart() {
        var r = make(rowMaker, { initial: "S" })
        r.fold.toggleName = "liveSetupPlaybackFold"
        r.fold.rows = setupWords.playbackFold({ foldNumber: "s-1", foldWay: "server_relay", foldState: "playing", foldRevision: 3, foldFailovers: 0, foldRenewals: 1 })
        r.note = setupWords.cantShow
        r.noteTone = "bad"
        r.noteFold = setupWords.failureFold("LIVE_SOMETHING_NEW", "Something new happened")
        waitForRendering(r)
        var noteToggle = part(r, "liveSetupRowNoteFold")
        var ownToggle = part(r, "liveSetupPlaybackFold")
        verify(shown(noteToggle) && shown(ownToggle))
        compare(noteToggle.Accessible.name, setupWords.noteFoldTitle)
        compare(noteToggle.Accessible.name, "What the server answered")
        compare(ownToggle.Accessible.name, "Details for fixing problems", "the row's own fold keeps its name")
        // Opened, the note's fold still shows the server's code.
        mouseClick(noteToggle)
        waitForRendering(r)
        compare(noteToggle.parent.count, 2)
    }

    // ================= the rows of groups 1 to 3 and "Change who can watch" =================
    // Each is drawn on the real store over its stand-in, as the page draws it: a Repeater over
    // the store's keyed list, one part per row, handed the row's model object. The page is a
    // stand-in that notes the questions it is asked and the add-ons it is asked to open.

    // The store finds the clients by these names, as it finds the app's.
    property var apiClient: null
    property var liveApiClient: null
    property var store: null
    property var refusedCalls: []
    property var asked: []
    property var lastQuestion: null
    property var openedAddons: []
    property var changeAskedFor: null
    readonly property double epoch: Date.parse("2026-12-02T18:00:00Z")
    readonly property var fakePage: ({
        confirm: function(q) { testCase.asked = testCase.asked.concat([q]); testCase.lastQuestion = q },
        frame: { openAddon: function(extensionId, instanceId) { testCase.openedAddons = testCase.openedAddons.concat([[extensionId, instanceId]]) } }
    })

    Component { id: standInMaker; Support.LiveSetupStandIn {} }
    Component { id: storeMaker; Live.LiveSetupStore {} }
    Component {
        id: sourcesMaker
        Column {
            x: 20; y: 20; width: 744
            Repeater {
                model: testCase.store ? testCase.store.sources : 0
                Live.LiveSetupAddonRow { width: parent.width; row: model; store: testCase.store; page: testCase.fakePage }
            }
        }
    }
    Component {
        id: peopleMaker
        Column {
            x: 20; y: 20; width: 744
            Repeater {
                model: testCase.store ? testCase.store.people : 0
                Live.LiveSetupPersonRow {
                    width: parent.width; row: model; store: testCase.store
                    onChangeAsked: function(person) { testCase.changeAskedFor = person }
                }
            }
        }
    }
    Component {
        id: playbackMaker
        Column {
            x: 20; y: 20; width: 744
            Repeater {
                model: testCase.store ? testCase.store.watching : 0
                Live.LiveSetupPlaybackRow { width: parent.width; row: model; store: testCase.store; page: testCase.fakePage }
            }
        }
    }
    Component {
        id: faultsMaker
        Live.LiveSetupFaults { x: 20; y: 20; width: 744; store: testCase.store }
    }
    Component {
        id: whoSheetMaker
        Live.LiveSetupWhoSheet { store: testCase.store }
    }

    function cleanup() {
        compare(refusedCalls.length, 0, "no call the stand-in refuses: " + refusedCalls.join("; "))
        if (store !== null) {
            store.active = false
            store = null
        }
        apiClient = null
        liveApiClient = null
        asked = []
        lastQuestion = null
        openedAddons = []
        changeAskedFor = null
        wait(0)
    }

    // A store on a fresh stand-in, opened and read. options: world (sampleWorld's options),
    // person (made before the store), listsOff, degraded (the first add-on not working), before
    // (a function given the world before any read).
    function begin(options) {
        var o = options || ({})
        apiClient = createTemporaryObject(standInMaker, testCase)
        liveApiClient = apiClient.live
        liveApiClient.now = epoch
        liveApiClient.failWith = function(message) { testCase.refusedCalls.push(message) }
        apiClient.world = apiClient.sampleWorld(o.world || ({}))
        if (o.person !== undefined && o.person !== "owner") {
            verify(apiClient.person(o.person), "the person " + o.person)
        }
        if (o.listsOff === true) {
            apiClient.listsOff = true
        }
        if (o.degraded === true) {
            apiClient.world.providers[0].health = "degraded"
        }
        if (typeof o.before === "function") {
            o.before(apiClient.world)
        }
        store = createTemporaryObject(storeMaker, testCase, { keeper: null })
        store.now = function() { return testCase.epoch }
        store.active = true
        settle()
        compare(store.state, "shown", "the page is shown")
        return store
    }
    function pass() {
        for (var i = 0; i < 3; ++i) {
            liveApiClient.turn()
            apiClient.turn()
            wait(0)
        }
    }
    function sentWith(id) {
        for (var i = 0; i < liveApiClient.sent.length; ++i) {
            if (liveApiClient.sent[i].id === id) {
                return liveApiClient.sent[i]
            }
        }
        return null
    }
    function opOf(sent) {
        return sent.kind === "admin" ? sent.operation : sent.kind === "providers" ? "browse" : sent.kind
    }
    function liveOut(name) {
        for (var i = liveApiClient.sent.length - 1; i >= 0; --i) {
            var one = liveApiClient.sent[i]
            if (opOf(one) === name && one.wire && liveApiClient.isOut(one.id)) {
                return one.id
            }
        }
        return 0
    }
    function answerReads() {
        var reads = ["browse", "adminProviders", "adminSessions", "keyState", "destinationRules"]
        var n = 0
        var out = liveApiClient.outIds().slice().sort(function(a, b) { return a - b })
        for (var i = 0; i < out.length; ++i) {
            var one = sentWith(out[i])
            if (one !== null && reads.indexOf(opOf(one)) >= 0 && liveApiClient.answerWorld(out[i])) {
                n += 1
            }
        }
        while (apiClient.newestOut(function(one) { return one.kind === "profileList" }) !== null) {
            apiClient.profileListArrives()
            n += 1
        }
        while (apiClient.newestOut(function(one) { return one.kind === "egress" }) !== null) {
            apiClient.egressAnswer()
            n += 1
        }
        return n
    }
    function settle() {
        for (var round = 0; round < 8; ++round) {
            pass()
            if (answerReads() === 0) {
                pass()
                return
            }
        }
    }
    function lastSentOp() {
        var list = liveApiClient.sent
        return list.length > 0 ? list[list.length - 1] : null
    }
    function rowIn(item, name) {
        var found = findChild(item, name)
        verify(found !== null, name)
        return found
    }
    function moreOptions(more) {
        var out = []
        var overlay = more.Overlay.overlay
        function walk(item) {
            if (item.objectName === "moreOption" && item.visible) out.push(item)
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(overlay)
        return out
    }
    function optionTexts(more) {
        return moreOptions(more).map(function(one) { return findChild(one, "moreOptionText").text })
    }
    function openMore(more) {
        tryCompare(more, "menuShowing", false)
        mouseClick(findChild(more, "moreButton"))
        tryCompare(more, "open", true)
    }
    function local() { return liveApiClient.ids.localChannels }
    function night() { return liveApiClient.ids.nightSports }
    function kids() { return apiClient.setupIds.kidsProfile }

    // ---- group 1: an add-on ----

    function test_an_add_on_row_in_each_state_data() {
        return [
            { tag: "ready", key: "local", title: "Local Channels", line: "", word: "Ready", tone: "good", turnOn: false, more: true },
            { tag: "needs you", world: { twoAddOns: true }, key: "night", title: "Night Sports", line: "", word: "Needs you",
              tone: "attention", turnOn: false, more: true },
            { tag: "off by its copy, owner", world: { copyOff: true }, key: "local", title: "Local Channels",
              line: "Turned off for everyone", lineTone: "text2", word: "Off", tone: "quiet", turnOn: true, more: true },
            { tag: "off by its copy, not the owner", world: { copyOff: true }, person: "liveAdmin", key: "local",
              title: "Local Channels", line: "Turned off for everyone", lineTone: "text2", word: "Off", tone: "quiet",
              turnOn: false, more: true },
            { tag: "off in Add-ons", world: { offInAddOns: true }, key: "night", title: "Night Sports",
              line: "Turned off in Add-ons", lineTone: "text3", word: "Off", tone: "quiet", turnOn: false, more: true,
              options: ["Open add-on"] },
            { tag: "not working", degraded: true, key: "local", title: "Local Channels", line: "", word: "Not working",
              tone: "bad", turnOn: false, more: true },
            { tag: "nameless, nobody may turn it off", listsOff: true, person: "liveOnly", key: "local", title: "Add-on",
              line: "Elixir couldn't read its name.", lineTone: "text3", word: "Ready", tone: "good", turnOn: false, more: false },
            { tag: "1 watching", world: { watching: 1 }, key: "local", title: "Local Channels", line: "1 watching now",
              lineTone: "text2", word: "Ready", tone: "good", turnOn: false, more: true },
            { tag: "3 watching", world: { watching: 3 }, key: "local", title: "Local Channels", line: "3 watching now",
              lineTone: "text2", word: "Ready", tone: "good", turnOn: false, more: true },
            { tag: "turning off", key: "local", act: "turnOff", title: "Local Channels", line: "", word: "Turning off…",
              tone: "busy", turnOn: false, more: true, busy: true },
            { tag: "turning on", world: { copyOff: true }, key: "local", act: "turnOn", title: "Local Channels",
              line: "Turned off for everyone", lineTone: "text2", word: "Turning on…", tone: "busy", turnOn: true, more: true,
              busy: true }
        ]
    }
    function test_an_add_on_row_in_each_state(data) {
        begin({ world: data.world, person: data.person, listsOff: data.listsOff, degraded: data.degraded })
        var list = make(sourcesMaker)
        var id = data.key === "night" ? night() : local()
        if (data.act === "turnOff") {
            verify(store.turnOff(id))
        } else if (data.act === "turnOn") {
            mouseClick(rowIn(list, "liveSetupTurnOn"))
            verify(store.changing !== "", "the press sent the change")
        }
        waitForRendering(list)
        var row = rowIn(list, "liveSetupAddon:" + id)
        compare(part(row, "liveSetupRowTitle").text, data.title)
        var line = part(row, "liveSetupRowLine")
        compare(line.text, data.line)
        compare(shown(line), data.line !== "")
        if (data.line !== "") {
            verify(sameColour(line.color, data.lineTone === "text3" ? Glasshouse.Tokens.text3 : Glasshouse.Tokens.text2), "the line's tone")
        }
        var status = part(row, "liveSetupRowStatus")
        verify(shown(status))
        compare(status.text, data.word)
        compare(status.tone, data.tone)
        var tile = part(row, "liveSetupRowTile")
        verify(shown(tile))
        compare(tile.icon, "live")
        verify(sameColour(tile.tone, Glasshouse.Tokens.teal))
        compare(drawn(row, "liveSetupTurnOn"), data.turnOn, "Turn on only where the owner may")
        if (data.turnOn) {
            compare(part(row, "liveSetupTurnOn").text, "Turn on")
            compare(part(row, "liveSetupTurnOn").busy, data.busy === true)
        }
        compare(drawn(row, "liveSetupAddonMore"), data.more, "a More only when its menu holds something")
        if (data.options !== undefined) {
            var more = part(row, "liveSetupAddonMore")
            openMore(more)
            compare(optionTexts(more), data.options)
            more.closeMenu()
            tryCompare(more, "open", false)
        }
        compare(row.Accessible.name, data.title)
    }

    function test_the_more_menu_holds_only_what_the_row_allows() {
        begin({})
        var list = make(sourcesMaker)
        var row = rowIn(list, "liveSetupAddon:" + local())
        var more = part(row, "liveSetupAddonMore")
        compare(more.label, "More for Local Channels")
        compare(more.tabStop, true)
        compare(Math.round(more.width), 32)
        openMore(more)
        compare(optionTexts(more), ["Open add-on", "Turn off for everyone…"])
        verify(sameColour(findChild(moreOptions(more)[1], "moreOptionText").color, Glasshouse.Tokens.redText), "drawn red")

        // "Open add-on" opens the add-on's own copy through the frame.
        mouseClick(moreOptions(more)[0])
        tryCompare(more, "open", false)
        compare(openedAddons.length, 1)
        compare(openedAddons[0][0], liveApiClient.ids.localChannelsExtension)
        compare(openedAddons[0][1], liveApiClient.ids.localChannelsInstance)

        // "Turn off for everyone…" asks first, in the store's words, and turns off only when accepted.
        openMore(more)
        mouseClick(moreOptions(more)[1])
        tryCompare(more, "open", false)
        compare(asked.length, 1)
        var q = lastQuestion
        compare(q.title, "Turn off Local Channels for everyone?")
        compare(q.message, "This turns off the whole add-on, not only its Live TV. Anyone watching it now is stopped. You can turn it on again here.")
        compare(q.confirmText, "Turn off")
        compare(q.destructive, true)
        compare(liveOut("providerDisable"), 0, "nothing is sent before the answer")
        q.accepted()
        verify(liveOut("providerDisable") !== 0, "accepted: turned off")
        // While its change is out, the menu's turning off cannot be picked again.
        openMore(more)
        verify(moreOptions(more).length === 2)
        compare(more.itemEnabled(1), false, "turning off again waits for the answer")
        more.closeMenu()
        tryCompare(more, "open", false)
    }

    function test_the_more_menu_by_person_and_name_data() {
        return [
            { tag: "nameless, may turn off", listsOff: true, options: ["Turn off for everyone…"],
              message: "This turns off the whole add-on, not only its Live TV. Anyone watching it now is stopped. You can turn it on again in Add-ons." },
            { tag: "named, may not turn off", person: "liveOnly", options: ["Open add-on"] },
            { tag: "not the owner", person: "liveAdmin", options: ["Open add-on", "Turn off for everyone…"],
              message: "This turns off the whole add-on, not only its Live TV. Anyone watching it now is stopped. Only the owner of the server can turn it on again." }
        ]
    }
    function test_the_more_menu_by_person_and_name(data) {
        begin({ person: data.person, listsOff: data.listsOff })
        var list = make(sourcesMaker)
        var more = part(rowIn(list, "liveSetupAddon:" + local()), "liveSetupAddonMore")
        openMore(more)
        compare(optionTexts(more), data.options)
        if (data.message !== undefined) {
            mouseClick(moreOptions(more)[data.options.length - 1])
            tryCompare(more, "open", false)
            compare(lastQuestion.message, data.message)
        } else {
            more.closeMenu()
            tryCompare(more, "open", false)
        }
    }

    function test_two_nameless_add_ons_are_numbered_in_their_rows_and_questions() {
        begin({ world: { twoAddOns: true }, listsOff: true })
        var list = make(sourcesMaker)
        var first = rowIn(list, "liveSetupAddon:" + local()), second = rowIn(list, "liveSetupAddon:" + night())
        compare(part(first, "liveSetupRowTitle").text, "Add-on 1")
        compare(part(second, "liveSetupRowTitle").text, "Add-on 2")
        compare(part(second, "liveSetupAddonMore").label, "More for Add-on 2")
        second.askTurnOff()
        compare(lastQuestion.title, "Turn off Add-on 2 for everyone?", "the question names the row it was asked from")
        first.askTurnOff()
        compare(lastQuestion.title, "Turn off Add-on 1 for everyone?")
    }

    function test_one_nameless_add_on_is_asked_about_as_this_add_on() {
        begin({ listsOff: true })
        var list = make(sourcesMaker)
        var row = rowIn(list, "liveSetupAddon:" + local())
        compare(part(row, "liveSetupRowTitle").text, "Add-on")
        row.askTurnOff()
        compare(lastQuestion.title, "Turn off this add-on for everyone?")
    }

    function test_a_refusal_for_something_missing_offers_open_add_on() {
        begin({ world: { copyOff: true, missingKey: true } })
        var list = make(sourcesMaker)
        var row = rowIn(list, "liveSetupAddon:" + local())
        mouseClick(part(row, "liveSetupTurnOn"))
        apiClient.instanceEnabledAnswers()
        pass()
        waitForRendering(list)
        var note = part(row, "liveSetupRowNoteText")
        verify(shown(note))
        compare(note.text, "This add-on can't be turned on yet. Open it to see why.")
        verify(sameColour(note.color, Glasshouse.Tokens.orange), "needs you: orange")
        var button = part(row, "liveSetupRowNoteButton")
        verify(shown(button))
        compare(button.text, "Open add-on")
        mouseClick(button)
        compare(openedAddons.length, 1)
        compare(openedAddons[0][0], liveApiClient.ids.localChannelsExtension)
        compare(openedAddons[0][1], liveApiClient.ids.localChannelsInstance)
    }

    function test_a_refusal_for_something_missing_offers_nothing_for_an_add_on_without_a_name() {
        begin({ listsOff: true })
        var list = make(sourcesMaker)
        var row = rowIn(list, "liveSetupAddon:" + local())
        verify(store.turnOff(local()))
        liveApiClient.failAdmin(liveOut("providerDisable"), liveApiClient.accountRequired(local()))
        pass()
        waitForRendering(list)
        verify(shown(part(row, "liveSetupRowNote")), "the refusal is said")
        verify(!drawn(row, "liveSetupRowNoteButton"), "but the app can't name the add-on to open")
    }

    // ---- group 2: a person ----

    function test_a_person_row_data() {
        return [
            { tag: "own, owner", who: "own", name: "Sam", initial: "S", line: "Owner · can always watch", lineTone: "text3", change: false },
            { tag: "own, admin", person: "liveAdmin", who: "own", name: "Riley", initial: "R", line: "Admin · can always watch",
              lineTone: "text3", change: false },
            { tag: "managed, may change", who: "kids", name: "Kids", initial: "K", line: "Elixir can't show what is set.",
              lineTone: "text3", change: true },
            { tag: "managed, may not change", person: "liveOnly", who: "kids", name: "Kids", initial: "K",
              line: "Elixir can't show what is set.", lineTone: "text3", change: false },
            { tag: "set just now: watch", who: "kids", name: "Kids", initial: "K", set: [["local", "watch"]],
              line: "Set just now: can watch", lineTone: "text2", change: true },
            { tag: "set just now: browse", who: "kids", name: "Kids", initial: "K", set: [["local", "browse"]],
              line: "Set just now: can only browse", lineTone: "text2", change: true },
            { tag: "set just now: none", who: "kids", name: "Kids", initial: "K", set: [["local", "none"]],
              line: "Set just now: can't see Live TV", lineTone: "text2", change: true },
            { tag: "two add-ons", world: { twoAddOns: true }, who: "kids", name: "Kids", initial: "K",
              set: [["local", "browse"], ["night", "watch"]],
              line: "Set just now on Local Channels: can only browse · Set just now on Night Sports: can watch",
              lineTone: "text2", change: true }
        ]
    }
    function test_a_person_row(data) {
        begin({ world: data.world, person: data.person })
        var list = make(peopleMaker)
        var sets = data.set || []
        for (var i = 0; i < sets.length; ++i) {
            verify(store.changeWho(kids(), sets[i][0] === "night" ? night() : local(), sets[i][1]))
            liveApiClient.answerLatestAdmin(sets[i][1] === "none" ? "grantRevoke" : "grantSet")
            settle()
        }
        var id = data.who === "kids" ? kids() : apiClient.activeProfileId
        var row = rowIn(list, "liveSetupPerson:" + id)
        compare(part(row, "liveSetupRowTitle").text, data.name)
        compare(part(row, "liveSetupRowAvatar").initials, data.initial)
        verify(shown(part(row, "liveSetupRowAvatar")))
        var line = part(row, "liveSetupRowLine")
        compare(line.text, data.line)
        verify(sameColour(line.color, data.lineTone === "text3" ? Glasshouse.Tokens.text3 : Glasshouse.Tokens.text2))
        compare(drawn(row, "liveSetupChange"), data.change, "Change… only with the right, never on an own row that may always watch")
        verify(!drawn(row, "liveSetupRowNote"), "a person's row has no note")
        if (data.change) {
            var change = part(row, "liveSetupChange")
            compare(change.text, "Change…")
            compare(change.variant, "secondary")
            mouseClick(change)
            verify(changeAskedFor !== null)
            compare(changeAskedFor.profileId, kids())
            compare(changeAskedFor.name, "Kids")
        }
    }

    function test_a_person_rows_change_is_busy_while_its_change_is_out() {
        begin({})
        var list = make(peopleMaker)
        var change = part(rowIn(list, "liveSetupPerson:" + kids()), "liveSetupChange")
        compare(change.busy, false)
        verify(store.changeWho(kids(), local(), "watch"))
        compare(change.busy, true)
        liveApiClient.answerLatestAdmin("grantSet")
        settle()
        compare(change.busy, false)
    }

    // ---- "Change who can watch" ----

    function inSheet(sheet, name) {
        return findChild(sheet.contentItem, name)
    }
    function sheetShown(sheet, name) {
        var found = inSheet(sheet, name)
        return found !== null && shown(found)
    }
    function openWho(options) {
        begin(options || ({}))
        var sheet = createTemporaryObject(whoSheetMaker, host)
        verify(sheet !== null)
        sheet.openFor({ profileId: kids(), name: "Kids" })
        tryCompare(sheet, "opened", true)
        return sheet
    }

    function test_the_who_sheet_says_every_sentence_data() {
        return [
            { tag: "one add-on", world: {}, choice: false },
            { tag: "two add-ons", world: { twoAddOns: true }, choice: true }
        ]
    }
    function test_the_who_sheet_says_every_sentence(data) {
        var sheet = openWho({ world: data.world })
        compare(sheet.objectName, "liveSetupWhoSheet")
        compare(Math.round(sheet.width), 520)
        compare(inSheet(sheet, "sheetTitle").text, "Change who can watch")
        compare(inSheet(sheet, "sheetSubtitle").text, "Kids", "the person's name, never the add-on's")
        compare(inSheet(sheet, "liveSetupWhoIntro").text, "Elixir can't show what is set for Kids now. What you choose here takes its place.")
        compare(sheetShown(sheet, "liveSetupWhoAddon"), data.choice, "a choice of add-on only with two or more")
        if (data.choice) {
            var addon = inSheet(sheet, "liveSetupWhoAddon")
            compare(addon.value, local(), "the first add-on chosen")
            compare(addon.shown, "Local Channels")
            compare(addon.label, "Add-on")
        }
        var rows = [["liveSetupWho_watch", "Can watch", "Sees what's on and can play it."],
                    ["liveSetupWho_browse", "Can only browse", "Sees what's on, but can't play it."],
                    ["liveSetupWho_none", "Can't see Live TV", "Live TV is hidden for Kids."]]
        for (var i = 0; i < rows.length; ++i) {
            var row = inSheet(sheet, rows[i][0])
            verify(row !== null && shown(row), rows[i][0])
            compare(findChild(row, "liveSetupWhoChoiceTitle").text, rows[i][1])
            compare(findChild(row, "liveSetupWhoChoiceLine").text, rows[i][2])
            var check = findChild(row, "liveSetupWhoCheck")
            compare(check.radio, true)
            compare(check.checked, false, "nothing is chosen at first")
            compare(check.Accessible.name, rows[i][1])
        }
        var save = inSheet(sheet, "liveSetupWhoSave")
        compare(save.text, "Save")
        compare(save.variant, "primary")
        compare(save.enabled, false, "Save waits for a choice")
        compare(inSheet(sheet, "liveSetupWhoCancel").text, "Cancel")
        verify(!sheetShown(sheet, "liveSetupWhoSentence"))

        // A press anywhere on a choice's row chooses it.
        var browse = inSheet(sheet, "liveSetupWho_browse")
        mouseClick(browse, browse.width - 30, browse.height / 2)
        compare(sheet.choice, "browse")
        compare(findChild(browse, "liveSetupWhoCheck").checked, true)
        compare(save.enabled, true)
        verify(sheetShown(sheet, "liveSetupWhoSentence"))
        compare(inSheet(sheet, "liveSetupWhoSentence").text, "If Kids is watching Local Channels now, it stops.",
                "the add-on the change is for")
        if (data.choice) {
            sheet.addon = night()
            compare(inSheet(sheet, "liveSetupWhoSentence").text, "If Kids is watching Night Sports now, it stops.",
                    "the other add-on, once chosen")
            sheet.addon = local()
        }
        mouseClick(findChild(inSheet(sheet, "liveSetupWho_none"), "liveSetupWhoCheck"))
        compare(sheet.choice, "none")
        verify(sheetShown(sheet, "liveSetupWhoSentence"), "and for can't see")
        mouseClick(inSheet(sheet, "liveSetupWho_watch"))
        compare(sheet.choice, "watch")
        verify(!sheetShown(sheet, "liveSetupWhoSentence"), "not for can watch")

        // Save sends the choice for the add-on chosen.
        if (data.choice) {
            sheet.addon = night()
        }
        mouseClick(save)
        var sent = lastSentOp()
        compare(sent.operation, "grantSet")
        compare(sent.body.canBrowse, true)
        compare(sent.body.canPlay, true)
        verify(sent.endpoint.indexOf(data.choice ? night() : local()) > 0, "for the add-on chosen")
        verify(sent.endpoint.indexOf(kids()) > 0, "for the person")
    }

    function test_the_who_sheet_names_a_nameless_add_on_as_its_row_does_data() {
        return [{ tag: "one", world: {}, sentence: "If Kids is watching Live TV now, it stops.", shown: "" },
                { tag: "two", world: { twoAddOns: true }, sentence: "If Kids is watching Add-on 2 now, it stops.", shown: "Add-on 2" }]
    }
    function test_the_who_sheet_names_a_nameless_add_on_as_its_row_does(data) {
        var sheet = openWho({ world: data.world, listsOff: true })
        if (data.shown !== "") {
            sheet.addon = night()
            compare(inSheet(sheet, "liveSetupWhoAddon").shown, data.shown, "the choice reads as the row")
        }
        sheet.choice = "none"
        waitForRendering(sheet.contentItem)
        compare(inSheet(sheet, "liveSetupWhoSentence").text, data.sentence)
        sheet.close()
        tryCompare(sheet, "opened", false)
    }

    function test_the_who_sheet_closes_only_on_success() {
        var sheet = openWho({})
        mouseClick(inSheet(sheet, "liveSetupWho_watch"))
        // The state moves on under the sheet: the change is refused.
        apiClient.world.providers[0].grantRevision += 1
        var save = inSheet(sheet, "liveSetupWhoSave")
        mouseClick(save)
        compare(store.sheetBusy, true)
        compare(sheet.busy, true)
        compare(save.busy, true)
        compare(inSheet(sheet, "sheetClose").enabled, false, "the x waits")
        keyClick(Qt.Key_Escape)
        compare(sheet.opened, true, "Escape does nothing while it is busy")

        liveApiClient.answerLatestAdmin("grantSet")
        pass()
        compare(sheet.opened, true, "a refusal stays in the sheet")
        compare(store.sheetReading, true)
        verify(sheetShown(sheet, "liveSetupWhoProblem"))
        compare(inSheet(sheet, "liveSetupWhoProblemText").text, "This changed meanwhile. Look and try once more.")
        verify(sheetShown(sheet, "liveSetupSheetNoteFold"), "the server's code in a closed fold")
        compare(inSheet(sheet, "liveSetupSheetNoteFold").Accessible.name, "What the server answered",
                "the fold under a note says what it holds")
        compare(sheet.choice, "watch", "the choice is kept")
        compare(save.enabled, false, "Save waits while the add-on is read again")

        settle()
        compare(store.sheetReading, false)
        compare(save.enabled, true)
        mouseClick(save)
        liveApiClient.answerLatestAdmin("grantSet")
        pass()
        tryCompare(sheet, "opened", false)
        compare(store.sheetNote.words, undefined, "closing drops the sheet's note")
        // Opened again: nothing chosen, nothing said.
        sheet.openFor({ profileId: kids(), name: "Kids" })
        tryCompare(sheet, "opened", true)
        compare(sheet.choice, "")
        verify(!sheetShown(sheet, "liveSetupWhoProblem"))
    }

    function test_the_who_sheet_closes_by_cancel_and_when_the_page_starts_anew() {
        var sheet = openWho({})
        mouseClick(inSheet(sheet, "liveSetupWho_none"))
        mouseClick(inSheet(sheet, "liveSetupWhoCancel"))
        tryCompare(sheet, "opened", false)
        compare(liveOut("grantRevoke"), 0, "Cancel sends nothing")
        sheet.openFor({ profileId: kids(), name: "Kids" })
        tryCompare(sheet, "opened", true)
        store.startedAnew()
        tryCompare(sheet, "opened", false)
    }

    // ---- group 3: a playback, and the faults ----

    function test_a_playback_row_and_its_fold_data() {
        return [
            { tag: "playing", state: "playing", word: "Playing", tone: "good" },
            { tag: "starting", state: "starting_remux", word: "Starting", tone: "quiet" },
            { tag: "picking up again", state: "reconnecting", word: "Picking up again", tone: "quiet" }
        ]
    }
    function test_a_playback_row_and_its_fold(data) {
        begin({ world: { watching: 2 }, before: function(w) { w.sessions[0].state = data.state } })
        var list = make(playbackMaker)
        var row = rowIn(list, "liveSetupPlayback:" + apiClient.setupIds.sessionOne)
        compare(part(row, "liveSetupRowTitle").text, "Kids")
        compare(part(row, "liveSetupRowAvatar").initials, "K")
        verify(part(row, "liveSetupRowLine").text.indexOf("Local Channels · since ") === 0, part(row, "liveSetupRowLine").text)
        var status = part(row, "liveSetupRowStatus")
        compare(status.text, data.word)
        compare(status.tone, data.tone, "a quiet word with no busy mark")
        var stop = part(row, "liveSetupStop")
        compare(stop.text, "Stop…")
        compare(stop.busy, false)

        // The fold, closed, with the store's rows.
        var toggle = part(row, "liveSetupPlaybackFold")
        verify(shown(toggle))
        compare(row.fold.open, false)
        mouseClick(toggle)
        compare(row.fold.open, true)
        compare(row.fold.count, 5)
        compare(row.fold.rows[0].label, "Playback number")
        compare(row.fold.rows[0].value, apiClient.setupIds.sessionOne)
        compare(row.fold.rows[2].value, data.state + " · change 7")

        // Stop… asks first, in the store's words.
        mouseClick(stop)
        compare(lastQuestion.title, "Stop this playback?")
        compare(lastQuestion.message, "This stops what Kids is watching.")
        compare(lastQuestion.confirmText, "Stop")
        compare(liveOut("sessionTerminate"), 0)
        lastQuestion.accepted()
        verify(liveOut("sessionTerminate") !== 0)
        compare(stop.busy, true)
        compare(row.fold.open, true, "the fold stays open")
    }

    function test_a_stop_refused_twice_stays_busy_through_its_second_send_and_says_so() {
        begin({ world: { watching: 1 } })
        var list = make(playbackMaker)
        var row = rowIn(list, "liveSetupPlayback:" + apiClient.setupIds.sessionOne)
        var stop = part(row, "liveSetupStop")
        mouseClick(stop)
        lastQuestion.accepted()
        liveApiClient.beat()
        liveApiClient.answerLatestAdmin("sessionTerminate")
        pass()
        compare(stop.busy, true, "busy while the playbacks are read")
        answerReads()
        pass()
        verify(liveOut("sessionTerminate") !== 0, "sent once more by itself")
        compare(stop.busy, true, "busy through the second send")
        liveApiClient.beat()
        liveApiClient.answerLatestAdmin("sessionTerminate")
        settle()
        compare(stop.busy, false)
        var note = part(row, "liveSetupRowNoteText")
        verify(shown(note))
        compare(note.text, "It changed on the server each time Elixir tried to stop it, so it wasn't stopped. This is how it is now.")
        verify(sameColour(note.color, Glasshouse.Tokens.text2), "calm")
        verify(drawn(row, "liveSetupRowNoteFold"), "the server's code in a closed fold")
    }

    function test_someone_on_another_account_and_a_stopped_playback_leaving() {
        begin({ world: { watching: 1 }, before: function(w) { w.sessions[0].profileId = "7a8b9c0d-1e2f-4a3b-8c4d-5e6f7a8b9c0d" } })
        var list = make(playbackMaker)
        var row = rowIn(list, "liveSetupPlayback:" + apiClient.setupIds.sessionOne)
        compare(part(row, "liveSetupRowTitle").text, "Someone on another account")
        verify(!drawn(row, "liveSetupRowAvatar"))
        var tile = part(row, "liveSetupRowTile")
        verify(shown(tile))
        compare(tile.icon, "user")
        verify(sameColour(tile.tone, Glasshouse.Tokens.grey))
        mouseClick(part(row, "liveSetupStop"))
        compare(lastQuestion.message, "This playback stops.")
        lastQuestion.accepted()
        liveApiClient.answerLatestAdmin("sessionTerminate")
        settle()
        tryVerify(function() { return findChild(list, "liveSetupPlayback:" + apiClient.setupIds.sessionOne) === null }, 1000,
                  "a stopped playback leaves the list")
    }

    function test_the_faults_show_what_the_store_holds_and_show_all() {
        begin({ world: { faults: 12 } })
        var faults = make(faultsMaker)
        verify(shown(faults))
        compare(part(faults, "liveSetupFaultsTitle").text, "Stopped with a fault")
        verify(shown(part(faults, "liveSetupFaults")))
        function rows() {
            var out = []
            function walk(item) {
                if (String(item.objectName).indexOf("liveSetupFault:") === 0 && item.visible) out.push(item)
                for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
            }
            walk(faults)
            return out
        }
        compare(rows().length, 5, "the newest five")
        verify(findChild(faults, "liveSetupStop") === null, "a fault has no Stop…")
        var first = rows()[0]
        compare(part(first, "liveSetupRowTitle").text, "Kids")
        verify(part(first, "liveSetupRowLine").text.indexOf("Local Channels · ") === 0)
        verify(!drawn(first, "liveSetupRowStatus"), "no state word")
        var fold = part(first, "liveSetupFaultFold")
        verify(shown(fold))
        compare(first.fold.open, false, "each fold closed")
        compare(first.fold.rows[0].label, "Code")
        compare(first.fold.rows[0].value, "LIVE_UPSTREAM_STALLED")
        compare(first.fold.rows[2].label, "How it reached them")

        var all = part(faults, "liveSetupShowAllFaults")
        verify(shown(all))
        compare(all.text, "Show all (12)")
        compare(all.variant, "quiet")
        compare(all.size, "small")
        mouseClick(all)
        compare(store.faultsAll, true)
        tryCompare(store.faults, "count", 12)
        waitForRendering(faults)
        compare(rows().length, 12)
        verify(!drawn(faults, "liveSetupShowAllFaults"), "the button goes once pressed")
        verify(findChild(faults, "liveSetupShowFewerFaults") === null, "there is no Show fewer")
        verify(findChild(faults, "liveSetupStop") === null)
    }

    function test_the_faults_are_not_drawn_when_there_are_none_or_five() {
        begin({ world: { faults: 5 } })
        var faults = make(faultsMaker)
        verify(shown(faults))
        verify(!drawn(faults, "liveSetupShowAllFaults"), "five: nothing more to show")
        cleanup()
        begin({ world: { watching: 1 } })
        var none = make(faultsMaker)
        verify(!shown(none), "no fault: nothing drawn")
    }
}
