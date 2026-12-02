import QtQuick
import QtQuick.Controls
import QtTest
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/addons" as Addons

// The parts of the Add-ons page, each built alone in a window and looked at as it is drawn: one
// add-on's card, the summary line, the banner about the add-on engine, the calm and the orange
// panel, the row at the foot and the engine's sheet. What is held: a card is 120 tall and never
// moves its parts whatever its status says; its one button keeps its own width, ends at the right
// of its fixed slot of 160, and every button the card can show fits there, busy and done too; a
// failure is said in red in place of the sentence; each control of a card takes its own press;
// the panel and the banner say their words in their tones; the sheet's reset is busy while it runs.
TestCase {
    id: testCase
    name: "GlasshouseAddonsParts"
    when: windowShown

    Window {
        id: testWindow
        width: 1300; height: 800
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }

    Addons.AddonsText { id: words }

    // A card as the store gives it for Debrid on the sample server: not started, "Start".
    Component {
        id: cardComponent
        Addons.AddonCard {
            x: 20; y: 30; width: 564
            text: words
            addonId: "elixir.modules.debrid"
            name: "Debrid"; line: "Add an account for instant downloads"
            icon: "globe"; tone: "accent"
            statusWords: "Needs you"; statusTone: "attention"
            sentence: "Not started yet. Start it to use it."
            action: "start"; actionWords: "Start"; actionStyle: "primary"; actionEnabled: true
            canTurnOff: true; canOpen: true
        }
    }
    Component { id: summaryComponent; Addons.AddonsSummary { x: 20; y: 20; width: 1144; text: words } }
    Component { id: bannerComponent; Addons.AddonsBanner { x: 20; y: 20; width: 1144 } }
    Component { id: panelComponent; Addons.AddonsPanel { x: 20; y: 20; text: words } }
    Component { id: footComponent; Addons.AddonsFootRow { x: 20; y: 20; text: words } }
    Component { id: engineComponent; Addons.EngineSheet { text: words } }

    function init() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        mouseMove(host, 1290, 790)                       // the pointer starts away from everything
    }

    function make(component, properties) {
        var item = createTemporaryObject(component, host, properties || ({}))
        verify(item !== null)
        if (item instanceof Item && item.visible && item.width > 0) {
            waitForRendering(item)
        }
        return item
    }
    function part(within, name) {
        var found = findChild(within, name)
        verify(found !== null, name)
        return found
    }
    // Where an item is, in the window.
    function at(item) {
        var p = item.mapToItem(null, 0, 0)
        return { x: Math.round(p.x), y: Math.round(p.y), w: Math.round(item.width), h: Math.round(item.height) }
    }
    // Shown: it and everything above it inside `within` are visible.
    function shown(item, within) {
        if (item === null) return false
        for (var up = item; up !== null && up !== within; up = up.parent) {
            if (!up.visible) return false
        }
        return true
    }
    function counted(card) {
        var c = { opened: 0, acted: 0, picked: [] }
        card.opened.connect(function() { c.opened += 1 })
        card.acted.connect(function() { c.acted += 1 })
        card.picked.connect(function(id) { c.picked.push(id) })
        return c
    }
    function sameColor(a, b) {
        return Math.abs(a.r - b.r) < 0.01 && Math.abs(a.g - b.g) < 0.01 && Math.abs(a.b - b.b) < 0.01 && Math.abs(a.a - b.a) < 0.01
    }
    function menuTexts(more) {
        return more.items.map(function(one) { return one.text })
    }

    // ---- the card ----

    // A part made without the page's words says the very words of the list all the same, letter
    // for letter: it keeps a list of its own rather than words of its own.
    function test_parts_made_without_words_say_the_words_of_the_list() {
        var card = make(cardComponent, { text: null, canTurnOff: true, canRemove: true })
        var more = part(card, "addonMore:elixir.modules.debrid")
        compare(more.items.map(function(one) { return one.text }), [words.turnOffWords, words.removeWords])
        compare(more.items.map(function(one) { return one.text }), ["Turn off", "Remove…"])
        compare(more.label, words.moreFor("Debrid"))
        compare(card.Accessible.name, words.cardName("Debrid", "Needs you"))
        compare(part(card, "addonAction:elixir.modules.debrid").Accessible.name, words.actionName("Start", "Debrid"))
        card.canTurnOff = false
        card.canTurnOn = true
        compare(more.items[0].text, words.turnOnWords)
        compare(more.items[0].text, "Turn on")

        var summary = make(summaryComponent, { text: null })
        compare(part(summary, "addonsGetMore").text, words.getMore)
        compare(part(summary, "addonsGetMore").text, "Get more add-ons")
        compare(part(summary, "addonsCheckAgain").label, words.checkAgain)
        compare(part(summary, "addonsChecking").Accessible.name, "Check again")

        var banner = make(bannerComponent, { tone: "orange", text: "The add-on engine on your server isn't working." })
        compare(part(banner, "addonsBannerButton").text, words.seeWhatsWrong)
        compare(part(banner, "addonsBannerButton").text, "See what's wrong")

        var foot = make(footComponent, { text: null })
        compare(part(foot, "addonsRarelyNeeded").text, "Rarely needed")
        compare(part(foot, "addonsFixing").title, "For fixing problems")
        compare(part(foot, "addonsFixing").summary, "Tools for when an add-on does not work")

        var sheet = make(engineComponent, { parent: host, text: null })
        sheet.open()
        tryVerify(function() { return sheet.opened })
        compare(sheet.title, "The add-on engine")
        compare(part(sheet.contentItem, "addonsEngineClose").text, "Close")
        var reset = part(sheet.contentItem, "addonsEngineReset")
        compare(reset.sizeFor, "Reset the add-on engine")
        sheet.resetting = true
        compare(reset.text, "Resetting…")
        sheet.close()
    }

    function test_card_is_120_tall_and_every_action_fits_its_slot() {
        var card = make(cardComponent)
        compare(card.height, 120)
        var slot = part(card, "addonActionSlot")
        compare(slot.width, 160)
        compare(slot.height, 32)
        var more = part(card, "addonMore:elixir.modules.debrid")
        // The slot ends 8 before More, More 12 before the card's edge.
        compare(at(slot).x + slot.width, at(more).x - 8)
        compare(at(more).x + more.width, at(card).x + card.width - 12)
        var button = part(card, "addonAction:elixir.modules.debrid")
        var all = ["Fix", "Start", "Set up", "Turn on", "Add key", "Try again", "Add account", "Open live TV", "Finish setting up"]
        var styles = ["primary", "secondary", "quiet"]
        for (var i = 0; i < all.length; ++i) {
            for (var s = 0; s < styles.length; ++s) {
                card.actionWords = all[i]
                card.actionStyle = styles[s]
                card.actionBusy = false
                card.actionDone = false
                var natural = button.width
                verify(natural <= 160, all[i] + " is " + natural + " wide")
                compare(at(button).x + button.width, at(slot).x + slot.width, all[i] + " ends at the slot's right edge")
                card.actionBusy = true
                compare(button.width, natural, all[i] + " busy keeps its width")
                compare(at(button).x + button.width, at(slot).x + slot.width)
                card.actionBusy = false
                card.actionDone = true
                compare(button.width, natural, all[i] + " done keeps its width")
                compare(card.height, 120)
            }
        }
        // No action: the slot stays where it was, empty.
        card.actionWords = ""
        card.action = ""
        verify(!shown(button, card))
        compare(at(slot).x + slot.width, at(more).x - 8)
        compare(slot.width, 160)
    }

    function test_card_parts_never_move_across_statuses() {
        var card = make(cardComponent)
        var names = ["addonTile", "addonName", "addonLine", "addonHairline", "addonActionSlot", "addonMore:elixir.modules.debrid"]
        function places() {
            var out = {}
            for (var n = 0; n < names.length; ++n) out[names[n]] = at(part(card, names[n]))
            out.card = at(card)
            return out
        }
        var before = places()
        var statuses = [
            { statusWords: "Ready", statusTone: "good", sentence: "Working normally.", actionWords: "", action: "", error: "" },
            { statusWords: "Needs you", statusTone: "attention", sentence: "Not started yet. Start it to use it.", actionWords: "Start", action: "start", error: "" },
            { statusWords: "Starting", statusTone: "busy", sentence: "It is still starting. This takes a moment.", actionWords: "Start", action: "", actionEnabled: false, error: "" },
            { statusWords: "Not working", statusTone: "bad", sentence: "It is not responding normally.", actionWords: "Fix", action: "openPage", error: "" },
            { statusWords: "Removing", statusTone: "busy", sentence: "Working normally.", actionWords: "", action: "", removing: true, canOpen: false, error: "" },
            { statusWords: "Needs you", statusTone: "attention", sentence: "Not started yet.", actionWords: "Start", action: "start",
              error: "Could not start it. Only the person who runs this server can do that." },
            { statusWords: "Waiting for something the app has no word for, said at length", statusTone: "quiet", sentence: "", actionWords: "", action: "", error: "" }
        ]
        for (var i = 0; i < statuses.length; ++i) {
            for (var key in statuses[i]) card[key] = statuses[i][key]
            waitForRendering(card)
            var now = places()
            for (var name in before) {
                // The name and the line keep their place; their width makes room for the word.
                var keep = name === "addonName" || name === "addonLine" ? ["x", "y", "h"] : ["x", "y", "w", "h"]
                for (var k = 0; k < keep.length; ++k) {
                    compare(now[name][keep[k]], before[name][keep[k]], statuses[i].statusWords + ": " + name + " " + keep[k] + " stays")
                }
            }
            // The status word ends 18 from the right edge and grows to the left only.
            var word = part(card, "addonStatus:elixir.modules.debrid")
            compare(at(word).x + word.width, at(card).x + card.width - 18)
            compare(word.text, statuses[i].statusWords)
            // The name and line never run under the status word (14 apart, as the drawing's measures give).
            verify(at(part(card, "addonName")).x + part(card, "addonName").width <= at(word).x - 14 + 1)
        }
    }

    function test_error_replaces_the_sentence_in_red() {
        var card = make(cardComponent)
        var line = part(card, "addonSentence:elixir.modules.debrid")
        var mark = part(card, "addonErrorMark")
        compare(line.text, "Not started yet. Start it to use it.")
        verify(sameColor(line.color, Glasshouse.Tokens.text2))
        verify(!shown(mark, card))
        card.error = "Could not start it. The server did not answer."
        waitForRendering(card)
        compare(line.text, "Could not start it. The server did not answer.")
        verify(sameColor(line.color, Glasshouse.Tokens.redText))
        verify(shown(mark, card))
        // The line keeps clear of the button whether it holds the sentence or the error.
        var button = part(card, "addonAction:elixir.modules.debrid")
        verify(at(line).x + line.width <= at(button).x - 12 + 1)
        card.error = ""
        compare(line.text, "Not started yet. Start it to use it.")
        verify(!shown(mark, card))
    }

    // At a window of 1440 a card is 564 wide: the sentence takes the room the button leaves, and
    // wraps to a second line rather than being cut.
    function test_the_card_shows_its_whole_sentence_and_reason_at_1440() {
        var card = make(cardComponent)
        var line = part(card, "addonSentence:elixir.modules.debrid")
        var button = part(card, "addonAction:elixir.modules.debrid")
        var more = part(card, "addonMore:elixir.modules.debrid")
        var foot = { top: at(part(card, "addonHairline")).y + 1, bottom: at(card).y + card.height }
        var cases = [
            { sentence: "Optional. Add a Usenet server to download from Usenet.", error: "", actionWords: "Set up" },
            { sentence: "Not started yet.", error: "Could not start it. Only the person who runs this server can do that.", actionWords: "Start" },
            { sentence: "Working normally.", error: "Could not remove it. It is busy. Nothing was removed; try again in a moment.", actionWords: "" },
            { sentence: "Working normally.", error: "Could not remove it. It is busy. Nothing was removed; try again in a moment.", actionWords: "Try again" },
            { sentence: "Optional. Turn on or add a Usenet server to download from Usenet.", error: "", actionWords: "Turn on" }
        ]
        for (var i = 0; i < cases.length; ++i) {
            for (var key in cases[i]) card[key] = cases[i][key]
            waitForRendering(card)
            var said = cases[i].error !== "" ? cases[i].error : cases[i].sentence
            compare(line.text, said)
            verify(!line.truncated, said + " is whole")
            verify(line.lineCount <= 2, said + " takes at most two lines")
            compare(card.height, 120)
            // Inside the foot, clear of the button (or of More when there is none).
            verify(at(line).y + line.height / 2 >= foot.top && at(line).y + line.height / 2 <= foot.bottom)
            verify(at(line).y >= foot.top && at(line).y + line.height <= foot.bottom, said + " stays in the foot")
            var end = cases[i].actionWords !== "" ? at(button).x : at(more).x
            verify(at(line).x + line.width <= end - 12 + 1, said + " keeps clear of what is on its right")
            // The button and More stay centred in the foot.
            compare(Math.round(at(more).y + more.height / 2), Math.round((foot.top + foot.bottom) / 2))
        }
        // Too long even for two lines: cut after the second, with the whole of it on hover.
        card.actionWords = "Start"
        card.error = "Could not set it up. The server said: “" + new Array(12).join("the add-on engine could not be reached ") + "”."
        waitForRendering(card)
        verify(line.truncated)
        compare(line.lineCount, 2)
        mouseMove(line, 20, line.height / 2)
        tryVerify(function() { return line.ToolTip.visible }, 2000, "the whole reason on hover")
        compare(line.ToolTip.text, card.error)
        mouseMove(host, 1290, 790)
    }

    function test_a_not_working_card_says_why_in_red() {
        var card = make(cardComponent, { statusWords: "Not working", statusTone: "bad", sentence: "It is not responding normally.",
                                         action: "openPage", actionWords: "Fix", actionStyle: "secondary" })
        var line = part(card, "addonSentence:elixir.modules.debrid")
        verify(shown(part(card, "addonErrorMark"), card))
        verify(sameColor(line.color, Glasshouse.Tokens.redText))
        compare(line.text, "It is not responding normally.")
        // A press's reason still stands over the sentence.
        card.error = "Could not start it. The server did not answer."
        compare(line.text, "Could not start it. The server did not answer.")
        card.error = ""
        card.statusTone = "attention"
        verify(!shown(part(card, "addonErrorMark"), card))
        verify(sameColor(line.color, Glasshouse.Tokens.text2))
    }

    function test_the_card_tells_a_screen_reader_its_sentence_or_reason() {
        var card = make(cardComponent)
        compare(card.Accessible.description, "Not started yet. Start it to use it.")
        card.error = "Could not start it. The server did not answer."
        compare(card.Accessible.description, "Could not start it. The server did not answer.")
    }

    function test_a_cut_name_and_line_show_whole_on_hover() {
        var longName = "A very long add-on name that the person who made it wrote out in full, words and all"
        var card = make(cardComponent, { name: longName, line: longName + ", and its line too" })
        var name = part(card, "addonName")
        var own = part(card, "addonLine")
        verify(name.truncated)
        verify(own.truncated)
        mouseMove(name, 20, name.height / 2)
        tryVerify(function() { return name.ToolTip.visible }, 2000, "the whole name on hover")
        compare(name.ToolTip.text, longName)
        mouseMove(own, 20, own.height / 2)
        tryVerify(function() { return own.ToolTip.visible }, 2000, "the whole line on hover")
        compare(own.ToolTip.text, longName + ", and its line too")
        mouseMove(host, 1290, 790)
        // Not cut: no tooltip.
        card.name = "Debrid"
        mouseMove(name, 10, name.height / 2)
        wait(900)
        verify(!name.ToolTip.visible)
        mouseMove(host, 1290, 790)
    }

    function test_disabled_and_busy_action_keep_their_place() {
        var card = make(cardComponent)
        var button = part(card, "addonAction:elixir.modules.debrid")
        var place = at(button)
        verify(button.enabled)
        card.actionEnabled = false
        compare(at(button), place)
        verify(!button.enabled)
        verify(shown(button, card))
        card.actionEnabled = true
        card.actionBusy = true
        compare(at(button), place)
        verify(button.busy)
        verify(!button.enabled)
        card.actionBusy = false
        card.actionDone = true
        compare(at(button), place)
        verify(button.done)
        // A busy or disabled button takes no press, and the press does not reach the card either.
        var c = counted(card)
        card.actionDone = false
        card.actionBusy = true
        mouseClick(button)
        compare(c.acted, 0)
        compare(c.opened, 0)
        card.actionBusy = false
        mouseClick(button)
        compare(c.acted, 1)
        compare(c.opened, 0)
    }

    function test_status_word_tones() {
        var card = make(cardComponent)
        var word = part(card, "addonStatus:elixir.modules.debrid")
        var tones = ["good", "attention", "bad", "quiet", "busy"]
        for (var i = 0; i < tones.length; ++i) {
            card.statusTone = tones[i]
            compare(word.tone, tones[i])
        }
        card.statusWords = "Not working"
        card.statusTone = "bad"
        compare(word.text, "Not working")
        verify(sameColor(word.ink, Glasshouse.Tokens.redText))
        card.statusTone = "attention"
        verify(sameColor(word.ink, Glasshouse.Tokens.orange))
    }

    function test_card_tile_takes_its_colour_by_name() {
        var card = make(cardComponent)
        var tile = part(card, "addonTile")
        compare(tile.icon, "globe")
        verify(sameColor(tile.tone, Glasshouse.Tokens.accent))
        card.icon = "grid"
        card.tone = "indigo"
        compare(tile.icon, "grid")
        verify(sameColor(tile.tone, Glasshouse.Tokens.indigo))
        card.tone = "not a colour"
        verify(sameColor(tile.tone, Glasshouse.Tokens.grey))
        compare(part(card, "addonName").text, "Debrid")
        compare(part(card, "addonLine").text, "Add an account for instant downloads")
    }

    function test_each_part_of_a_card_takes_its_own_press() {
        var card = make(cardComponent)
        var c = counted(card)
        mouseClick(part(card, "addonAction:elixir.modules.debrid"))
        compare(c.acted, 1)
        compare(c.opened, 0)                              // the card did not open as well
        mouseClick(card, 120, 30)                         // on the name
        compare(c.opened, 1)
        mouseClick(card, 200, 95)                         // on the sentence
        compare(c.opened, 2)
        var more = part(card, "addonMore:elixir.modules.debrid")
        mouseClick(findChild(more, "moreButton"))
        tryVerify(function() { return more.open })
        compare(c.opened, 2)
        var panel = findChild(more.Overlay.overlay, "morePanel")
        verify(panel !== null)
        var options = []
        ;(function walk(item) {
            if (item.objectName === "moreOption") options.push(item)
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        })(panel)
        compare(options.length, 1)
        mouseClick(options[0])
        tryVerify(function() { return !more.menuShowing })
        compare(c.picked, ["turnOff"])
        compare(c.opened, 2)
        compare(c.acted, 1)
        // A card that cannot be opened (being removed) opens nothing.
        card.canOpen = false
        mouseClick(card, 120, 30)
        compare(c.opened, 2)
    }

    function test_more_holds_what_the_row_allows() {
        var card = make(cardComponent)
        var more = part(card, "addonMore:elixir.modules.debrid")
        compare(more.label, "More for Debrid")
        compare(menuTexts(more), ["Turn off"])
        card.canTurnOff = false
        card.canTurnOn = true
        compare(menuTexts(more), ["Turn on"])
        compare(more.items[0].id, "turnOn")
        card.canRemove = true
        compare(menuTexts(more), ["Turn on", "Remove…"])
        compare(more.items[1].id, "remove")
        compare(more.items[1].destructive, true)
        card.canTurnOn = false
        compare(menuTexts(more), ["Remove…"])
        // Nothing allowed: More stays where it is, and cannot be opened.
        card.canRemove = false
        compare(more.items.length, 0)
        verify(shown(more, card))
        verify(!findChild(more, "moreButton").enabled)
    }

    function test_card_keyboard_enter_opens_tab_reaches_action_then_more() {
        var card = make(cardComponent)
        var c = counted(card)
        card.forceActiveFocus()
        verify(card.activeFocus)
        verify(shown(part(card, "addonFocusRing"), card))
        keyClick(Qt.Key_Return)
        compare(c.opened, 1)
        keyClick(Qt.Key_Space)
        compare(c.opened, 2)
        keyClick(Qt.Key_Tab)
        var button = part(card, "addonAction:elixir.modules.debrid")
        verify(button.activeFocus)
        keyClick(Qt.Key_Space)
        compare(c.acted, 1)
        compare(c.opened, 2)
        keyClick(Qt.Key_Tab)
        verify(findChild(part(card, "addonMore:elixir.modules.debrid"), "moreButton").activeFocus)
        // The button that had the keyboard turns disabled: the keyboard goes to its card.
        keyClick(Qt.Key_Backtab)
        verify(button.activeFocus)
        card.actionEnabled = false
        tryVerify(function() { return card.activeFocus }, 1000, "the card takes the keyboard back")
        compare(card.Accessible.name, "Debrid, Needs you")
        compare(button.Accessible.name, "Start Debrid")
    }

    // ---- the summary ----

    function test_summary_lines_and_its_two_buttons() {
        var summary = make(summaryComponent, { headline: "6 add-ons · 1 needs you", detail: "4 ready  ·  1 not set up" })
        compare(part(summary, "addonsHeadline").text, "6 add-ons · 1 needs you")
        compare(part(summary, "addonsHeadline").font.pixelSize, 28)
        compare(part(summary, "addonsDetail").text, "4 ready  ·  1 not set up")
        verify(!shown(part(summary, "addonsStale"), summary))
        var get = part(summary, "addonsGetMore")
        var check = part(summary, "addonsCheckAgain")
        compare(get.text, "Get more add-ons")
        compare(get.icon, "plus")
        compare(check.label, "Check again")
        compare(at(check).x + check.width, at(summary).x + summary.width)
        verify(at(get).x + get.width <= at(check).x - 8 + 1)
        var got = 0, checked = 0
        summary.getMore.connect(function() { got += 1 })
        summary.checkAgain.connect(function() { checked += 1 })
        mouseClick(get)
        mouseClick(check)
        compare(got, 1)
        compare(checked, 1)
        summary.staleWords = "May be out of date. Could not reach your server."
        waitForRendering(summary)
        verify(shown(part(summary, "addonsStale"), summary))
        compare(part(summary, "addonsStale").text, "May be out of date. Could not reach your server.")
        verify(sameColor(part(summary, "addonsStale").color, Glasshouse.Tokens.orange))
        summary.checking = true
        verify(!shown(check, summary))
        verify(shown(part(summary, "addonsChecking"), summary))
        summary.showGet = false
        verify(!shown(get, summary))
        // The headline wraps at a narrow width rather than being cut, and stays clear of the buttons.
        summary.showGet = true
        summary.checking = false
        summary.width = 420
        waitForRendering(summary)
        var headline = part(summary, "addonsHeadline")
        verify(at(headline).x + headline.width <= at(get).x)
        verify(headline.lineCount >= 2)
        compare(headline.truncated, false)
    }

    // The install's line under the headline, from a store that says only what the line reads.
    Addons.StoreText { id: storeWords }
    Component {
        id: lineStoreComponent
        QtObject {
            property string lineTone: "busy"
            property string lineWords: ""
            property bool lineShown: true
            property var words: storeWords
        }
    }
    function test_a_long_install_line_is_cut_inside_the_summary_and_read_whole_on_hover() {
        var longName = "Subtitle Finder with a name that goes on and on well past the room the summary gives to it"
        var installs = createTemporaryObject(lineStoreComponent, testCase, { lineWords: "Installing " + longName })
        var summary = make(summaryComponent, { width: 700, headline: "6 add-ons", detail: "4 ready", installs: installs })
        var line = part(summary, "installLine")
        verify(shown(line, summary))
        var column = part(summary, "addonsHeadline").parent
        var words = part(line, "installLineWords")
        var open = part(line, "installLineOpen")
        waitForRendering(summary)
        var openRight = open.mapToItem(column, open.width, 0).x
        verify(openRight <= column.width, "See steps ends at " + openRight + ", the column at " + column.width)
        verify(words.truncated, "the words are cut")
        compare(line.Accessible.name, "Installing " + longName)
        // On hover the words are shown whole.
        mouseMove(words, 10, words.height / 2)
        tryVerify(function() { return words.ToolTip.visible }, 3000)
        compare(words.ToolTip.text, "Installing " + longName)
        // A short line is not cut, and "See steps" sits right after it.
        installs.lineWords = "Installing Subtitle Finder"
        waitForRendering(summary)
        verify(!words.truncated)
        compare(words.width, words.implicitWidth)
    }

    // ---- the banner ----

    function test_banner_tones() {
        var banner = make(bannerComponent, { tone: "orange", text: "The add-on engine on your server isn't working.",
                                             note: "Add-ons that run their own apps are paused.", button: "See what's wrong" })
        compare(banner.height, 52)
        compare(part(banner, "addonsBannerMark").name, "warning")
        verify(sameColor(part(banner, "addonsBannerText").color, Glasshouse.Tokens.orange))
        verify(sameColor(part(banner, "addonsBannerFill").color, Qt.rgba(1, 0.62, 0.04, 0.08)))
        compare(part(banner, "addonsBannerNote").text, "Add-ons that run their own apps are paused.")
        var button = part(banner, "addonsBannerButton")
        compare(button.text, "See what's wrong")
        compare(at(button).x + button.width, at(banner).x + banner.width - 10)
        var clicks = 0
        banner.clicked.connect(function() { clicks += 1 })
        mouseClick(button)
        compare(clicks, 1)
        banner.tone = "calm"
        compare(part(banner, "addonsBannerMark").name, "info")
        verify(sameColor(part(banner, "addonsBannerText").color, Glasshouse.Tokens.text))
        verify(sameColor(part(banner, "addonsBannerFill").color, Glasshouse.Tokens.group))
        // At a narrow width the note is cut first, and nothing runs under the button.
        banner.tone = "orange"
        banner.width = 704
        waitForRendering(banner)
        var note = part(banner, "addonsBannerNote")
        verify(note.truncated || !note.visible)
        compare(part(banner, "addonsBannerText").truncated, false)
        verify(at(note).x + note.width <= at(button).x)
        verify(at(part(banner, "addonsBannerText")).x + part(banner, "addonsBannerText").width <= at(button).x)
    }

    // ---- the panels ----

    function test_panel_words_and_code_font() {
        var panel = make(panelComponent, { kind: "notOwner" })
        compare(panel.objectName, "addonsPanel")
        compare(panel.width, 560)
        compare(part(panel, "addonsPanelText").text, "Add-ons are looked after by the person who runs this server.")
        compare(part(panel, "addonsPanelLine").text, "Ask them if you want something added.")
        compare(part(panel, "addonsPanelTile").icon, "lock")
        verify(sameColor(part(panel, "addonsPanelTile").tone, Glasshouse.Tokens.grey))
        verify(sameColor(part(panel, "addonsPanelText").color, Glasshouse.Tokens.text))
        verify(!shown(part(panel, "addonsPanelCode"), panel))
        verify(!shown(part(panel, "addonsPanelButton"), panel))
        compare(panel.height, part(panel, "addonsPanelColumn").implicitHeight + 64)

        panel.kind = "ownerNotTold"
        waitForRendering(panel)
        compare(part(panel, "addonsPanelText").text, "This server cannot tell yet who runs it.")
        verify(sameColor(part(panel, "addonsPanelText").color, Glasshouse.Tokens.orange))
        compare(part(panel, "addonsPanelTile").icon, "warning")
        verify(sameColor(part(panel, "addonsPanelTile").tone, Glasshouse.Tokens.orange))
        var code = part(panel, "addonsPanelCode")
        verify(shown(code, panel))
        compare(code.text, "marketplace-owner-setup")
        compare(code.font.family, Qt.platform.os === "osx" ? "Menlo" : Qt.platform.os === "windows" ? "Consolas" : "monospace")
        var button = part(panel, "addonsPanelButton")
        verify(shown(button, panel))
        compare(button.text, "Check again")
        compare(button.icon, "refresh")
        var clicks = 0
        panel.clicked.connect(function() { clicks += 1 })
        mouseClick(button)
        compare(clicks, 1)
        panel.busy = true
        verify(button.busy)
        mouseClick(button)
        compare(clicks, 1)
        panel.busy = false
        verify(!shown(part(panel, "addonsPanelFailed"), panel))
        panel.failWords = "Could not check. The server did not answer."
        verify(shown(part(panel, "addonsPanelFailed"), panel))
        verify(sameColor(part(panel, "addonsPanelFailed").color, Glasshouse.Tokens.redText))
        compare(panel.height, part(panel, "addonsPanelColumn").implicitHeight + 64)

        panel.failWords = ""
        panel.kind = "onlyBuiltIns"
        panel.buttonName = "addonsGetAddOns"
        waitForRendering(panel)
        compare(panel.width, 520)
        compare(part(panel, "addonsPanelText").text, "Nothing from the add-on store yet.")
        compare(part(panel, "addonsGetAddOns").text, "Get add-ons")
        compare(part(panel, "addonsGetAddOns").icon, "plus")
        verify(sameColor(part(panel, "addonsPanelTile").tone, Glasshouse.Tokens.accent))
    }

    // ---- the foot row ----

    function test_foot_row() {
        var foot = make(footComponent)
        compare(foot.width, 360)
        compare(part(foot, "addonsRarelyNeeded").text, "Rarely needed")
        var row = part(foot, "addonsFixing")
        compare(row.title, "For fixing problems")
        compare(row.summary, "Tools for when an add-on does not work")
        compare(row.icon, "sliders")
        verify(row.chevron)
        compare(row.height, 54)
        var clicks = 0
        foot.clicked.connect(function() { clicks += 1 })
        mouseClick(row)
        compare(clicks, 1)
        row.forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(clicks, 2)
    }

    // ---- the engine's sheet ----

    function test_engine_sheet_lines_and_reset() {
        var sheet = make(engineComponent, { parent: host })
        var lines = words.engineSheet({ state: "degraded", description: "Docker daemon is unavailable.",
                                        affectedSubsystems: [{ id: "extensions", status: "blocked" }, { id: "nzbget", status: "blocked" }],
                                        autoResetBudget: { attemptsUsed: 0, attemptsAllowed: 1, windowSeconds: 3600 } }, {})
        sheet.lines = lines
        sheet.open()
        tryVerify(function() { return sheet.opened })
        compare(sheet.title, "The add-on engine")
        var body = sheet.contentItem
        compare(part(body, "addonsEngineText").text, "The add-on engine on your server isn't working.")
        compare(part(body, "addonsEngineSaysLabel").text, "What the server says")
        compare(part(body, "addonsEngineSays").text, "The server said: “Docker daemon is unavailable”.")
        compare(part(body, "addonsEnginePaused").text, "Paused for now: add-ons and the Usenet downloader.")
        compare(part(body, "addonsEngineResets").text, "Elixir has reset it by itself 0 of 1 times in the last hour.")
        verify(!shown(part(body, "addonsEngineResult"), body))
        var reset = part(body, "addonsEngineReset")
        compare(reset.text, "Reset the add-on engine")
        var asked = 0
        sheet.resetAsked.connect(function() { asked += 1 })
        mouseClick(reset)
        compare(asked, 1)
        sheet.resetting = true
        sheet.lines = words.engineSheet({ state: "degraded" }, { state: "resetting" })
        verify(reset.busy)
        compare(reset.text, "Resetting…")
        compare(part(body, "addonsEngineResult").text, "Resetting the add-on engine…")
        mouseClick(reset)
        compare(asked, 1)
        sheet.resetting = false
        sheet.following = true
        verify(!reset.enabled)
        sheet.following = false
        sheet.lines = words.engineSheet({ state: "degraded" }, { state: "failed", words: "Could not reset the add-on engine." })
        verify(sameColor(part(body, "addonsEngineResult").color, Glasshouse.Tokens.redText))
        // The description left out leaves out its label too.
        verify(!shown(part(body, "addonsEngineSaysLabel"), body))
        mouseClick(part(body, "addonsEngineClose"))
        tryVerify(function() { return !sheet.visible })
    }

    function test_engine_sheet_says_the_restart_once() {
        var sheet = make(engineComponent, { parent: host })
        sheet.lines = words.engineSheet({ state: "reboot_required", rebootRecommended: true, description: "Restart the host." },
                                        { state: "reboot" })
        sheet.open()
        tryVerify(function() { return sheet.opened })
        var body = sheet.contentItem
        var first = part(body, "addonsEngineText")
        compare(first.text, words.rebootWords)
        compare(sheet.lines.result, words.rebootWords)
        verify(!shown(part(body, "addonsEngineResult"), body), "the result does not say the first line again")
        // Said in the reboot line, it is not said again as the result either.
        sheet.lines = words.engineSheet({ state: "degraded", rebootRecommended: true }, { state: "reboot" })
        compare(part(body, "addonsEngineReboot").text, words.rebootWords)
        verify(!shown(part(body, "addonsEngineResult"), body))
        sheet.close()
        tryVerify(function() { return !sheet.visible })
    }

    function test_engine_sheet_once_the_engine_works_again_offers_only_close() {
        var sheet = make(engineComponent, { parent: host })
        sheet.lines = words.engineSheet({}, { state: "back" })
        sheet.open()
        tryVerify(function() { return sheet.opened })
        var body = sheet.contentItem
        var result = part(body, "addonsEngineResult")
        verify(shown(result, body))
        compare(result.text, "The add-on engine is working again.")
        verify(!shown(part(body, "addonsEngineText"), body))
        verify(!shown(part(body, "addonsEngineReset"), body), "nothing to reset")
        verify(shown(part(body, "addonsEngineClose"), body))
        // No empty band between the head and the result: the body holds nothing.
        var scroller = part(body, "sheetBody")
        verify(scroller.height <= 8 + 1, "the body is " + scroller.height + " tall")
        // Unwell again: the reset is offered again.
        sheet.lines = words.engineSheet({ state: "degraded" }, {})
        verify(shown(part(body, "addonsEngineReset"), body))
        verify(shown(part(body, "addonsEngineText"), body))
        sheet.close()
        tryVerify(function() { return !sheet.visible })
    }
}
