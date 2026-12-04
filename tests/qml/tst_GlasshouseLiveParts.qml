import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtTest
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/live" as Live

// The parts Live TV is made of, each on its own: the card (its size and the places of its parts
// never move with its state, the play button only on a programme on now, reachable and named,
// greyed while another card plays, the tile when there is no picture, the add-on's badges as
// sent), the notice line (calm, or orange when the person can act), the calm panel, the top row's
// add-on choice (a greyed add-on says why and cannot be picked) and the Filter panel (every kind of
// filter, the top row's search and on/off filter not repeated, the date as a field), and the fold
// "Details for fixing problems" under a name given to its toggle. The parts
// read a store's few values; here a small stand-in store records what they ask of it.
TestCase {
    id: testCase
    name: "GlasshouseLiveParts"
    when: windowShown

    Window {
        id: testWindow
        width: 1208; height: 848
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }

    Live.LiveText { id: liveWords }
    // A picture that loads at once, from no file and no network.
    readonly property string pic: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='16' height='9'/>"

    Component { id: cardMaker; Live.LiveCard { x: 40; y: 40; words: liveWords } }
    Component { id: noticeMaker; Live.LiveNotice { x: 20; y: 20; width: 1144 } }
    Component { id: panelMaker; Live.LivePanel { x: 20; y: 20 } }
    Component { id: topRowMaker; Live.LiveTopRow { x: 20; y: 20; width: 1144; words: liveWords } }
    Component { id: filterPanelMaker; Live.LiveFilterPanel { x: 600; y: 20; words: liveWords; maxHeight: 800 } }
    Component { id: foldMaker; Live.LiveFold { x: 20; y: 20; width: 600; words: liveWords } }

    // What the top row and the Filter panel read of the store, and what they ask of it.
    Component {
        id: storeMaker
        QtObject {
            property var addons: []
            property string addonId: ""
            property var lists: []
            property string listId: ""
            property var filters: ({})
            property int filterCount: 0
            property bool anyFilterSet: false
            property string state: "shown"
            property var asked: []
            function chooseAddon(id) { asked.push(["addon", id]); asked = asked; return true }
            function chooseList(id) { asked.push(["list", id]); asked = asked; return true }
            // As the store does: the value changes at once (unset when empty).
            function setFilter(id, value) {
                asked.push(["filter", id, value]); asked = asked
                var next = JSON.parse(JSON.stringify(filters))
                if (value === undefined || value === "" || (value instanceof Array && value.length === 0)) delete next[id]
                else next[id] = value
                filters = next
                return true
            }
            // When set, clearing sets nothing at once, as the store does.
            property bool clearSets: false
            function clearFilters() {
                asked.push(["clear"]); asked = asked
                if (clearSets) {
                    filters = {}
                    anyFilterSet = false
                }
                return true
            }
        }
    }

    function init() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        mouseMove(host, 1200, 840)
    }

    // ---- helpers ----

    function row(extra) {
        var r = { key: "a\u001fevent\u001fharbor", itemType: "event", title: "Harbor City FC vs Northgate United",
                  subtitle: "League · Matchday 14", status: "live", stateWord: "On now", time: "Until 7:20 PM",
                  progress: 0.3, picture: "", badges: ["HD"], addonName: "", canPlay: true, playBusy: false, cardW: 370 }
        for (var k in (extra || {})) {
            r[k] = extra[k]
        }
        return r
    }
    function card(extra) {
        var c = createTemporaryObject(cardMaker, host, row(extra))
        verify(c !== null)
        waitForRendering(c)
        return c
    }
    function part(item, name) {
        var found = findChild(item, name)
        verify(found !== null, name)
        return found
    }
    function placeOf(item, inside) {
        var p = item.mapToItem(inside, 0, 0)
        return Math.round(p.x) + "," + Math.round(p.y) + "," + Math.round(item.width) + "," + Math.round(item.height)
    }
    function shown(item) {
        for (var at = item; at !== null && at !== undefined; at = at.parent) {
            if (!at.visible || at.opacity === 0) {
                return false
            }
        }
        return true
    }
    function sameColour(a, b) {
        return Math.abs(a.r - b.r) < 0.01 && Math.abs(a.g - b.g) < 0.01 && Math.abs(a.b - b.b) < 0.01 && Math.abs(a.a - b.a) < 0.01
    }
    function sportsFilters() {
        return [
            { id: "q", label: "Search sports", type: "search", required: false, "default": null, options: [] },
            { id: "sport", label: "Sport", type: "single_select", required: false, "default": null, options: [
                { value: "football", label: "Football" }, { value: "tennis", label: "Tennis" }] },
            { id: "teams", label: "Teams", type: "multi_select", required: false, "default": null, options: [
                { value: "harbor", label: "Harbor City" }, { value: "north", label: "Northgate" }] },
            { id: "live_now", label: "Live now", type: "toggle", required: false, "default": false, options: [] },
            { id: "hd", label: "Only HD", type: "toggle", required: false, "default": false, options: [] },
            { id: "words", label: "Words in the title", type: "search", required: false, "default": null, options: [] },
            { id: "day", label: "Day", type: "date", required: false, "default": null, options: [] }
        ]
    }
    function fakeStore(extra) {
        var s = createTemporaryObject(storeMaker, testCase)
        for (var k in (extra || {})) {
            s[k] = extra[k]
        }
        return s
    }

    // ---- the card ----

    function test_card_never_moves_across_states() {
        var names = ["liveCardPicture", "liveCardTitle", "liveCardSubtitle", "liveCardTime"]
        var first = null
        var states = [["live", "On now"], ["scheduled", "Later"], ["ended", "Ended"], ["unavailable", "Can't play now"], ["unknown", ""]]
        for (var s = 0; s < states.length; ++s) {
            for (var p = 0; p < 2; ++p) {
                var c = card({ status: states[s][0], stateWord: states[s][1], canPlay: states[s][0] === "live",
                               picture: p === 0 ? "" : testCase.pic })
                var places = names.map(function(name) { return placeOf(part(c, name), c) })
                places.push(Math.round(c.width) + "x" + Math.round(c.height))
                if (states[s][1] !== "") {
                    var pill = part(c, "liveCardPill")
                    places.push(Math.round(pill.mapToItem(c, 0, 0).x) + "," + Math.round(pill.mapToItem(c, 0, 0).y))
                }
                // hovered, then the keyboard on it, then busy: nothing moves
                mouseMove(c, 100, 60)
                var hovered = names.map(function(name) { return placeOf(part(c, name), c) })
                c.forceActiveFocus()
                var focused = names.map(function(name) { return placeOf(part(c, name), c) })
                if (c.canPlay) {
                    c.playBusy = true
                }
                var busy = names.map(function(name) { return placeOf(part(c, name), c) })
                compare(hovered.join(" "), places.slice(0, names.length).join(" "))
                compare(focused.join(" "), hovered.join(" "))
                compare(busy.join(" "), hovered.join(" "))
                var whole = places.slice(0, names.length + 1).join(" ")
                if (first === null) {
                    first = whole
                }
                compare(whole, first, "the card's parts stand where they stood, for " + states[s][0])
                if (states[s][1] !== "") {
                    compare(places[names.length + 1], "10,10")
                }
                mouseMove(host, 1200, 840)
                c.destroy()
            }
        }
        // the measures of the drawing: 370 wide, the picture 16 by 9, 72 under it
        var one = card()
        compare(one.width, 370)
        compare(one.height, Math.round(370 * 9 / 16) + 72)
        compare(part(one, "liveCardTitle").mapToItem(one, 0, 0).y, Math.round(370 * 9 / 16) + 10)
    }

    function test_card_words_fit() {
        var titles = ["Harbor City FC vs Northgate United", "Coast Road Rally, Stage 6", "Evening Open, Quarter-finals",
                      "City Marathon Highlights", "Evening Bulletin", "The Weather Hour", "Classic Cinema: The Paper Boat",
                      "Late Feature: Harbour Lights"]
        var widths = [370, 360]
        for (var w = 0; w < widths.length; ++w) {
            for (var i = 0; i < titles.length; ++i) {
                var c = card({ title: titles[i], cardW: widths[w] })
                verify(c.contentFits, titles[i] + " at " + widths[w])
                c.destroy()
            }
        }
        // a title too long for one line is cut, never wider than the card
        var lengthy = card({ title: "An intentionally long championship event title that must remain inside its card at every supported viewport" })
        var title = part(lengthy, "liveCardTitle")
        verify(title.width <= lengthy.width)
        verify(lengthy.contentFits)
        compare(lengthy.Accessible.name, "An intentionally long championship event title that must remain inside its card at every supported viewport")
    }

    function test_card_play_button_only_on_now() {
        var states = ["scheduled", "ended", "unavailable", "unknown"]
        for (var s = 0; s < states.length; ++s) {
            var c = card({ status: states[s], stateWord: liveWords.stateWord(states[s]), canPlay: false, progress: -1 })
            mouseMove(c, 100, 60)
            c.forceActiveFocus()
            var play = findChild(c, "liveCardPlay")
            verify(play === null || !shown(play), "no play button for " + states[s])
            verify(!shown(part(c, "liveCardProgress")))
            c.destroy()
        }
        mouseMove(host, 1200, 840)
        var on = card()
        var button = part(on, "liveCardPlay")
        verify(!button.drawn, "at rest the card shows no play button")
        mouseMove(on, 100, 60)
        tryVerify(function() { return button.drawn }, 1000, "the pointer over it shows the play button")
        verify(shown(part(on, "liveCardProgress")))
        // pressed: the busy disc in its place
        on.playBusy = true
        mouseMove(host, 1200, 840)
        verify(button.drawn, "busy stays drawn")
        verify(shown(part(on, "liveCardPlayBusy")))
    }

    function test_card_play_button_is_reachable_and_named() {
        var c = card()
        var opened = 0, played = 0
        c.opened.connect(function() { opened += 1 })
        c.played.connect(function() { played += 1 })
        var button = part(c, "liveCardPlay")
        compare(button.Accessible.name, "Play Harbor City FC vs Northgate United")
        compare(button.Accessible.role, Accessible.Button)
        compare(c.Accessible.role, Accessible.Button)
        compare(c.Accessible.description, "On now, Until 7:20 PM")
        c.forceActiveFocus()
        verify(part(c, "liveCardRing").visible, "the keyboard's card is ringed")
        verify(button.drawn, "the play button shows with the keyboard on the card")
        keyClick(Qt.Key_Return)
        compare(opened, 1)
        keyClick(Qt.Key_Space)
        compare(opened, 2)
        keyClick(Qt.Key_Tab)
        verify(button.activeFocus, "Tab goes from the card to its play button")
        verify(part(c, "liveCardRing").visible)
        keyClick(Qt.Key_Space)
        compare(played, 1)
        keyClick(Qt.Key_Return)
        compare(played, 2)
        compare(opened, 2)
        // a click on the button plays; elsewhere on the card it opens
        mouseClick(button)
        compare(played, 3)
        mouseClick(c, 20, c.height - 10)
        compare(opened, 3)
        // an untitled programme
        var nameless = card({ title: "" })
        compare(part(nameless, "liveCardTitle").text, "Untitled")
        compare(nameless.Accessible.name, "Untitled")
        compare(part(nameless, "liveCardPlay").Accessible.name, "Play Untitled")
    }

    function test_card_play_button_disabled_while_another_plays() {
        var c = card({ otherPlaying: true })
        var played = 0
        c.played.connect(function() { played += 1 })
        var button = part(c, "liveCardPlay")
        verify(!button.enabled)
        mouseMove(c, 100, 60)
        mouseClick(button)
        compare(played, 0)
        c.forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(!button.activeFocus, "a disabled play button is not in the Tab chain")
        c.otherPlaying = false
        verify(button.enabled)
        mouseClick(button)
        compare(played, 1)
    }

    function test_no_image_tile() {
        var c = card({ picture: "" })
        var tile = part(c, "liveCardNoImage")
        verify(shown(tile))
        compare(tile.Accessible.name, "No image")
        compare(part(tile, "liveCardNoImageMark").name, "live")
        var channel = card({ picture: "", itemType: "channel" })
        compare(part(channel, "liveCardNoImageMark").name, "tv")
        var pictured = card({ picture: testCase.pic })
        verify(!shown(part(pictured, "liveCardNoImage")))
        // an ended card is dimmed, its title a step greyer
        var ended = card({ status: "ended", stateWord: "Ended", canPlay: false })
        compare(part(ended, "liveCardPicture").opacity, 0.5)
        verify(sameColour(part(ended, "liveCardTitle").color, Glasshouse.Tokens.text2))
    }

    function test_card_shows_badges_as_sent() {
        var c = card({ status: "ended", stateWord: "Ended", canPlay: false, badges: ["Replay", "HD"], time: "Ended 3:00 PM" })
        var tags = part(c, "liveCardBadges")
        compare(tags.shownBadges.join(","), "Replay,HD")
        var many = card({ badges: ["HD", "Subtitles", "Replay", "4K"] })
        compare(part(many, "liveCardBadges").shownBadges.length, 3)
        var named = card({ addonName: "Local Channels" })
        compare(part(named, "liveCardTime").text, "Until 7:20 PM  ·  Local Channels")
        var time = part(named, "liveCardTime")
        verify(time.mapToItem(named, 0, 0).x + time.width <= part(named, "liveCardBadges").mapToItem(named, 0, 0).x,
               "the time stops before the badges")
    }

    // ---- the notice line and the calm panel ----

    function test_notice_tones() {
        var orange = createTemporaryObject(noticeMaker, host, { kind: "account", tone: "orange",
                                                               text: "Local Channels needs its account.", button: "Connect Local Channels…" })
        waitForRendering(orange)
        compare(orange.objectName, "liveNotice")
        verify(shown(part(orange, "liveNoticeDot")))
        verify(!shown(part(orange, "liveNoticeMark")))
        verify(sameColour(part(orange, "liveNoticeText").color, Glasshouse.Tokens.orange))
        compare(orange.height, 48)
        var clicks = 0
        orange.clicked.connect(function() { clicks += 1 })
        var button = part(orange, "liveNoticeButton")
        compare(button.text, "Connect Local Channels…")
        mouseClick(button)
        compare(clicks, 1)

        var calm = createTemporaryObject(noticeMaker, host, { y: 100, kind: "account", tone: "calm",
                                                             text: "Local Channels needs its account.",
                                                             note: "Ask the owner of the server." })
        waitForRendering(calm)
        verify(!shown(part(calm, "liveNoticeDot")))
        verify(sameColour(part(calm, "liveNoticeText").color, Glasshouse.Tokens.text))
        compare(part(calm, "liveNoticeMark").name, "info")
        verify(!shown(part(calm, "liveNoticeButton")), "no button for someone who cannot act")
        compare(part(calm, "liveNoticeNote").text, "Ask the owner of the server.")

        var stale = createTemporaryObject(noticeMaker, host, { y: 180, kind: "stale", tone: "calm",
                                                              text: "This list may be out of date.", button: "Refresh", buttonBusy: true })
        waitForRendering(stale)
        compare(part(stale, "liveNoticeMark").name, "clock")
        verify(part(stale, "liveNoticeButton").busy)

        // narrow: the words are cut before the button, never under it
        var narrow = createTemporaryObject(noticeMaker, host, { y: 260, width: 736, kind: "account", tone: "calm",
                                                               text: "A rather long add-on name for this line needs its account.",
                                                               note: "Ask the owner of the server, who looks after the add-ons here." })
        waitForRendering(narrow)
        var note = part(narrow, "liveNoticeNote")
        verify(note.mapToItem(narrow, 0, 0).x + note.width <= narrow.width - 16)
    }

    function test_panel_words() {
        var states = ["off", "noLive", "notAllowed", "unreachable", "nothingReady", "noMatch", "emptyList", "listFailed"]
        for (var i = 0; i < states.length; ++i) {
            var said = liveWords.panel(states[i], { isOwner: true, addons: [{ name: "Local Channels", reasonWords: "Needs its account connected",
                                                                           needsAccount: true, reconnect: false }] })
            var panel = createTemporaryObject(panelMaker, host, { kind: states[i], icon: said.icon, text: said.text,
                                                                  line: said.line, button: said.button })
            waitForRendering(panel)
            compare(panel.objectName, "livePanel")
            compare(panel.width, 520)
            compare(part(panel, "livePanelText").text, said.text)
            compare(shown(part(panel, "livePanelLine")), said.line !== "")
            compare(shown(part(panel, "livePanelButton")), said.button !== "")
            compare(part(panel, "livePanelTile").icon, said.icon)
            verify(panel.height >= part(panel, "livePanelText").height + 64)
            panel.destroy()
        }
        var withButton = createTemporaryObject(panelMaker, host, { kind: "noLive", text: "No Live TV yet",
                                                                   line: "Add an add-on that brings live channels.",
                                                                   button: "Open the add-on store" })
        waitForRendering(withButton)
        var clicks = 0
        withButton.clicked.connect(function() { clicks += 1 })
        mouseClick(part(withButton, "livePanelButton"))
        compare(clicks, 1)
        withButton.busy = true
        verify(part(withButton, "livePanelButton").busy)
    }

    // ---- the top row ----

    function test_select_greys_an_addon_with_its_reason() {
        var store = fakeStore({
            addons: [{ providerId: "p1", name: "Local Channels", greyed: false, reasonWords: "" },
                     { providerId: "p2", name: "Night Sports", greyed: true, reasonWords: "Needs its account connected" }],
            addonId: "p1",
            lists: [{ catalogId: "sports", name: "Sports", filters: [] }, { catalogId: "news", name: "News", filters: [] }],
            listId: "sports"
        })
        var top = createTemporaryObject(topRowMaker, host, { store: store })
        waitForRendering(top)
        var select = part(top, "liveAddonSelect")
        verify(shown(select))
        compare(select.label, "Add-on")
        compare(select.disabledRows.join(","), "1")
        compare(select.notes[1], "Needs its account connected")
        compare(select.notes[0], "")
        verify(select.width >= 150)
        select.openMenu()
        tryVerify(function() { return select.open })
        var overlay = select.Overlay.overlay
        var panel = findChild(overlay, "selectPanel")
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        compare(store.asked.length, 0, "the greyed add-on cannot be picked")
        select.closeMenu()
        tryVerify(function() { return !select.menuShowing })
        // one add-on: no choice of add-on
        store.addons = [store.addons[0]]
        verify(!shown(select))
        // the lists
        var lists = part(top, "liveLists")
        compare(lists.label, "Lists")
        compare(lists.options.join(","), "Sports,News")
        lists.picked(1)
        compare(JSON.stringify(store.asked[0]), JSON.stringify(["list", "news"]))
        // no filters other than the row's own: no "Filter"
        verify(!shown(part(top, "liveFilterButton")))
    }

    function test_top_row_search_toggle_and_filter_count() {
        var store = fakeStore({
            addons: [{ providerId: "p1", name: "Local Channels", greyed: false, reasonWords: "" }],
            addonId: "p1",
            lists: [{ catalogId: "sports", name: "Sports", filters: sportsFilters() }],
            listId: "sports", filters: { q: "harbor" }, filterCount: 0, anyFilterSet: true
        })
        var top = createTemporaryObject(topRowMaker, host, { store: store })
        waitForRendering(top)
        var search = part(top, "liveSearch")
        compare(search.text, "harbor")
        compare(search.placeholder, "Search sports")
        compare(search.width, 220)
        var toggle = part(top, "liveToggleFilter")
        var knob = part(toggle, "liveToggleFilterSwitch")
        verify(!knob.checked)
        compare(knob.label, "Live now")
        mouseClick(toggle)
        compare(JSON.stringify(store.asked[0]), JSON.stringify(["filter", "live_now", true]))
        verify(knob.checked, "the switch follows the store")
        store.filters = { q: "harbor" }
        verify(!knob.checked, "and only the store")
        var button = part(top, "liveFilterButton")
        compare(button.text, "Filter")
        store.filterCount = 2
        compare(button.text, "Filter · 2")
        // typed words are sent on Return, trimmed, and not again when unchanged
        search.takeFocus()
        search.selectAll()
        keyClick(Qt.Key_Delete)
        keyClick("f"); keyClick("c"); keyClick(Qt.Key_Space)
        keyClick(Qt.Key_Return)
        compare(JSON.stringify(store.asked[1]), JSON.stringify(["filter", "q", "fc"]))
        // Escape in a field that holds words empties it and sends
        store.filters = { q: "fc" }
        keyClick(Qt.Key_Escape)
        compare(search.text, "")
        compare(JSON.stringify(store.asked[2]), JSON.stringify(["filter", "q", ""]))
        compare(store.asked.length, 3)
        // the lists become a choice when they do not fit beside the right group
        var many = []
        for (var i = 0; i < 12; ++i) {
            many.push({ catalogId: "list" + i, name: "A list with a long name " + i, filters: i === 0 ? sportsFilters() : [] })
        }
        store.lists = many
        store.listId = "list0"
        tryVerify(function() { return !shown(part(top, "liveLists")) }, 1000, "the lists no longer fit")
        verify(shown(part(top, "liveListsSelect")))
    }

    // ---- the Filter panel ----

    function test_filter_panel_every_kind() {
        var store = fakeStore({
            addons: [{ providerId: "p1", name: "Local Channels", greyed: false, reasonWords: "" }],
            addonId: "p1",
            lists: [{ catalogId: "sports", name: "Sports", filters: sportsFilters() }],
            listId: "sports", filters: { sport: "tennis", teams: ["north"] }, filterCount: 2, anyFilterSet: true
        })
        var panel = createTemporaryObject(filterPanelMaker, host, { store: store })
        waitForRendering(panel)
        compare(panel.width, 300)
        // the top row's search ("q") and on/off filter ("live_now") are not repeated
        verify(findChild(panel, "liveFilter:q") === null)
        verify(findChild(panel, "liveFilter:live_now") === null)
        var ids = ["sport", "teams", "hd", "words", "day"]
        var last = -1
        for (var i = 0; i < ids.length; ++i) {
            var block = part(panel, "liveFilter:" + ids[i])
            var y = block.mapToItem(panel, 0, 0).y
            verify(y > last, "the add-on's order")
            last = y
        }
        // single choice: "All" first, the value in force ticked
        var all = part(panel, "liveFilterOption:sport/")
        compare(all.text, "All")
        verify(all.radio)
        verify(!all.checked)
        verify(part(panel, "liveFilterOption:sport/tennis").checked)
        mouseClick(part(panel, "liveFilterOption:sport/football"), 8, 10)
        compare(JSON.stringify(store.asked[0]), JSON.stringify(["filter", "sport", "football"]))
        mouseClick(all, 8, 10)
        compare(store.asked[1][1], "sport")
        compare(store.asked[1][2], undefined)
        // several choices: ticks add and take away
        var harbor = part(panel, "liveFilterOption:teams/harbor")
        verify(!harbor.radio)
        verify(part(panel, "liveFilterOption:teams/north").checked)
        mouseClick(harbor, 8, 10)
        compare(JSON.stringify(store.asked[2]), JSON.stringify(["filter", "teams", ["north", "harbor"]]))
        mouseClick(part(panel, "liveFilterOption:teams/north"), 8, 10)
        compare(JSON.stringify(store.asked[3]), JSON.stringify(["filter", "teams", ["harbor"]]))
        // the second on/off filter
        var hd = part(panel, "liveFilterOption:hd/")
        verify(!hd.checked)
        mouseClick(hd)
        compare(JSON.stringify(store.asked[4]), JSON.stringify(["filter", "hd", true]))
        // the second search field
        var field = part(panel, "liveFilterField:words")
        compare(field.placeholder, "Search")
        field.takeFocus()
        keyClick("a"); keyClick("b")
        keyClick(Qt.Key_Return)
        compare(JSON.stringify(store.asked[5]), JSON.stringify(["filter", "words", "ab"]))
        // the date: a field that takes any day
        var day = part(panel, "liveFilterField:day")
        compare(day.placeholder, "Any day")
        day.takeFocus()
        var typed = "2026-12-24"
        for (var c = 0; c < typed.length; ++c) keyClick(typed[c])
        keyClick(Qt.Key_Return)
        compare(JSON.stringify(store.asked[6]), JSON.stringify(["filter", "day", "2026-12-24"]))
        compare(day.error, "")
        day.selectAll()
        keyClick(Qt.Key_Delete)
        keyClick("t"); keyClick("o")
        keyClick(Qt.Key_Return)
        compare(store.asked.length, 7, "words that are not a date are not sent")
        compare(day.error, "Use a date like 2026-12-24.")
        day.selectAll()
        keyClick(Qt.Key_Delete)
        keyClick(Qt.Key_Return)
        compare(store.asked[7][1], "day")
        compare(store.asked[7][2], undefined, "an empty date unsets it")
        compare(day.error, "")
        day.selectAll()
        keyClick("2"); keyClick("0"); keyClick("2"); keyClick("6"); keyClick("-"); keyClick("1"); keyClick("3"); keyClick("-")
        keyClick("4"); keyClick("0")
        keyClick(Qt.Key_Return)
        compare(day.error, "Use a date like 2026-12-24.", "a day that does not exist")
        compare(store.asked.length, 8)
        // "Clear filters" at the foot, off when nothing is set
        var clear = part(panel, "liveClearFilters")
        compare(clear.text, "Clear filters")
        verify(clear.enabled)
        mouseClick(clear)
        compare(JSON.stringify(store.asked[8]), JSON.stringify(["clear"]))
        store.anyFilterSet = false
        verify(!clear.enabled)
        // Escape asks to close
        var closes = 0
        panel.closeAsked.connect(function() { closes += 1 })
        panel.takeKeyboard()
        keyClick(Qt.Key_Escape)
        compare(closes, 1)
    }

    // Escape in a field of the panel that holds words empties it and sends the empty value, as the
    // top row's field does, and the panel stays open; Escape in an empty field closes it. The same
    // for the date field, also while what it holds is not yet a date.
    function test_escape_in_a_filter_field_empties_it_before_it_closes() {
        var store = fakeStore({
            addons: [{ providerId: "p1", name: "Local Channels", greyed: false, reasonWords: "" }],
            addonId: "p1",
            lists: [{ catalogId: "sports", name: "Sports", filters: sportsFilters() }],
            listId: "sports", filters: { words: "derby" }, filterCount: 1, anyFilterSet: true
        })
        var panel = createTemporaryObject(filterPanelMaker, host, { store: store })
        waitForRendering(panel)
        var closes = 0
        panel.closeAsked.connect(function() { closes += 1 })
        // a search field holding the value in force
        var field = part(panel, "liveFilterField:words")
        compare(field.text, "derby")
        field.takeFocus()
        keyClick(Qt.Key_Escape)
        compare(closes, 0, "the panel stays open")
        compare(field.text, "")
        compare(store.asked.length, 1, "the empty value is sent")
        compare(store.asked[0][1], "words")
        compare(store.asked[0][2], undefined)
        verify(field.focused, "the field keeps the keyboard")
        // the empty field: Escape closes
        keyClick(Qt.Key_Escape)
        compare(closes, 1)
        compare(store.asked.length, 1, "nothing more is sent")
        // words typed and not yet sent: emptied, and nothing is sent, as nothing changes
        field.takeFocus()
        keyClick("a"); keyClick("b")
        keyClick(Qt.Key_Escape)
        compare(closes, 1)
        compare(field.text, "")
        compare(store.asked.length, 1)
        // the date field, holding what is not yet a date
        var day = part(panel, "liveFilterField:day")
        day.takeFocus()
        keyClick("t"); keyClick("o")
        keyClick(Qt.Key_Return)
        compare(day.error, "Use a date like 2026-12-24.")
        keyClick(Qt.Key_Escape)
        compare(closes, 1, "the panel stays open")
        compare(day.text, "")
        compare(day.error, "")
        verify(day.focused)
        keyClick(Qt.Key_Escape)
        compare(closes, 2, "the empty date field closes")
    }

    // ---- the keyboard in the parts ----

    function holderIn(item) {
        for (var at = testWindow.activeFocusItem; at !== null && at !== undefined; at = at.parent) {
            if (at === item) {
                return true
            }
        }
        return false
    }

    function test_clear_filters_from_the_keyboard_keeps_the_keyboard_in_the_panel() {
        var store = fakeStore({
            addons: [{ providerId: "p1", name: "Local Channels", greyed: false, reasonWords: "" }],
            addonId: "p1",
            lists: [{ catalogId: "sports", name: "Sports", filters: sportsFilters() }],
            listId: "sports", filters: { sport: "tennis" }, filterCount: 1, anyFilterSet: true, clearSets: true
        })
        var panel = createTemporaryObject(filterPanelMaker, host, { store: store })
        waitForRendering(panel)
        var clear = part(panel, "liveClearFilters")
        clear.forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(JSON.stringify(store.asked[0]), JSON.stringify(["clear"]))
        verify(!clear.enabled)
        verify(part(panel, "liveFilterOption:sport/").activeFocus, "the panel's first control has the keyboard")
    }

    function test_tab_goes_round_inside_the_filter_panel() {
        var store = fakeStore({
            addons: [{ providerId: "p1", name: "Local Channels", greyed: false, reasonWords: "" }],
            addonId: "p1",
            lists: [{ catalogId: "sports", name: "Sports", filters: sportsFilters() }],
            listId: "sports", filters: { sport: "tennis" }, filterCount: 1, anyFilterSet: true
        })
        var outside = createTemporaryObject(cardMaker, host, row({ x: 40, y: 500 }))
        var panel = createTemporaryObject(filterPanelMaker, host, { store: store })
        waitForRendering(panel)
        panel.takeKeyboard()
        var first = part(panel, "liveFilterOption:sport/")
        verify(first.activeFocus)
        var clear = part(panel, "liveClearFilters")
        // the last control, then round to the first
        clear.forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(first.activeFocus, "Tab after the last control goes round to the first")
        keyClick(Qt.Key_Tab, Qt.ShiftModifier)
        verify(clear.activeFocus, "Shift+Tab before the first goes round to the last")
        for (var i = 0; i < 20; ++i) {
            keyClick(Qt.Key_Tab)
            verify(holderIn(panel), "Tab " + (i + 1) + " stays in the panel")
        }
        // from outside the open panel, Tab goes into it
        outside.forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(holderIn(panel), "Tab from outside goes into the open panel")
    }

    // With the panel's Shortcuts switched off, as on a machine where Tab reaches the control that
    // holds the keyboard as a key press: every kind of control of the panel, a text field included,
    // takes Tab and Shift+Tab itself and goes round the panel, never to a text field beside it.
    function test_every_control_of_the_filter_panel_takes_tab_itself() {
        var store = fakeStore({
            addons: [{ providerId: "p1", name: "Local Channels", greyed: false, reasonWords: "" }],
            addonId: "p1",
            lists: [{ catalogId: "sports", name: "Sports", filters: sportsFilters() }],
            listId: "sports", filters: { sport: "tennis" }, filterCount: 1, anyFilterSet: true
        })
        var top = createTemporaryObject(topRowMaker, host, { store: store })
        var panel = createTemporaryObject(filterPanelMaker, host, { store: store, y: 80 })
        waitForRendering(panel)
        var off = 0
        for (var i = 0; i < panel.data.length; ++i) {
            if (panel.data[i] !== null && panel.data[i].portableText !== undefined && panel.data[i].autoRepeat !== undefined) {
                panel.data[i].enabled = false
                off += 1
            }
        }
        compare(off, 2, "the panel's two Shortcuts")
        var search = part(top, "liveSearch")
        var round = panel.controls()
        // All, Football, Tennis, Harbor City, Northgate, Only HD, the words, the day, Clear filters
        compare(round.length, 9)
        verify(round[7] === part(panel, "liveFilterField:day"), "a text field is one control of the round")
        panel.takeKeyboard()
        for (i = 0; i < 2 * round.length; ++i) {
            var want = round[(i + 1) % round.length]
            keyClick(Qt.Key_Tab)
            verify(holderIn(want), "Tab " + (i + 1) + " goes to the next control of the round")
            verify(!search.focused)
        }
        for (i = 0; i < round.length; ++i) {
            want = round[(round.length - i - 1) % round.length]
            keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
            verify(holderIn(want), "Shift+Tab " + (i + 1) + " goes to the control before")
            verify(!search.focused)
        }
        // a field's words can still be typed in, and the field is found by its words
        var words = part(panel, "liveFilterField:words")
        words.takeFocus()
        verify(panel.controlOf(testWindow.activeFocusItem) === words)
        keyClick("a")
        compare(words.text, "a")
    }

    function test_card_takes_the_keyboard_from_a_play_button_that_goes() {
        var c = card()
        var opened = 0
        c.opened.connect(function() { opened += 1 })
        c.forceActiveFocus()
        keyClick(Qt.Key_Tab)
        var button = part(c, "liveCardPlay")
        verify(button.activeFocus)
        c.canPlay = false                // read again: the programme has ended
        verify(!shown(button))
        verify(c.activeFocus, "the card has the keyboard")
        verify(part(c, "liveCardRing").visible)
        keyClick(Qt.Key_Return)
        compare(opened, 1, "and Return opens the programme")
        // a card that cannot play has no play button in the Tab chain
        var other = card({ y: 400, canPlay: false, status: "ended", stateWord: "Ended" })
        other.forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(!part(other, "liveCardPlay").activeFocus)
    }

    function test_card_badges_start_at_the_edge_without_a_foot() {
        var c = card({ time: "", addonName: "", badges: ["HD"] })
        compare(part(c, "liveCardTime").text, "")
        compare(part(c, "liveCardBadges").x, 0)
        var timed = card({ y: 400 })
        verify(part(timed, "liveCardBadges").x >= part(timed, "liveCardTime").width + 6)
    }

    function test_notice_orange_is_the_token() {
        var orange = createTemporaryObject(noticeMaker, host, { kind: "account", tone: "orange",
                                                               text: "Local Channels needs its account.", button: "Connect Local Channels…" })
        waitForRendering(orange)
        var fill = orange.children[0]
        var token = Glasshouse.Tokens.orange
        function exact(a, b, alpha) {
            return Math.abs(a.r - b.r) < 0.001 && Math.abs(a.g - b.g) < 0.001 && Math.abs(a.b - b.b) < 0.001
                   && Math.abs(a.a - alpha) < 0.003
        }
        verify(exact(fill.color, token, 0.08), "the fill is the token at 0.08: " + fill.color)
        verify(exact(fill.border.color, token, 0.30), "the border is the token at 0.30: " + fill.border.color)
    }

    function test_lists_control_is_the_one_shown() {
        var store = fakeStore({
            addons: [{ providerId: "p1", name: "Local Channels", greyed: false, reasonWords: "" }],
            addonId: "p1",
            lists: [{ catalogId: "sports", name: "Sports", filters: [] }, { catalogId: "news", name: "News", filters: [] }],
            listId: "sports"
        })
        var top = createTemporaryObject(topRowMaker, host, { store: store })
        waitForRendering(top)
        compare(top.listsControl.objectName, "liveLists")
        var many = []
        for (var i = 0; i < 12; ++i) {
            many.push({ catalogId: "list" + i, name: "A list with a long name " + i, filters: [] })
        }
        store.lists = many
        store.listId = "list0"
        tryVerify(function() { return shown(part(top, "liveListsSelect")) })
        compare(top.listsControl.objectName, "liveListsSelect", "the choice, when the lists are shown as one")
    }

    // A press anywhere on the on/off filter asks once: on its words, between its words and its
    // switch, at its middle, and on the switch.
    function test_a_press_anywhere_on_the_on_off_filter_asks_once() {
        var store = fakeStore({
            addons: [{ providerId: "p1", name: "Local Channels", greyed: false, reasonWords: "" }],
            addonId: "p1",
            lists: [{ catalogId: "sports", name: "Sports", filters: sportsFilters() }],
            listId: "sports", filters: {}, filterCount: 0, anyFilterSet: false
        })
        var top = createTemporaryObject(topRowMaker, host, { store: store })
        waitForRendering(top)
        var toggle = part(top, "liveToggleFilter")
        var knob = part(toggle, "liveToggleFilterSwitch")
        var knobLeft = knob.mapToItem(toggle, 0, 0).x
        var places = [["the left edge", 2], ["the words", toggle.width * 0.25], ["the middle", toggle.width / 2],
                      ["just before the switch", knobLeft - 3], ["the switch", knobLeft + knob.width / 2],
                      ["the right edge", toggle.width - 2]]
        var missed = []
        for (var i = 0; i < places.length; ++i) {
            var before = store.asked.length
            mouseClick(toggle, places[i][1], toggle.height / 2)
            if (store.asked.length !== before + 1 || store.asked[before][1] !== "live_now") {
                missed.push(places[i][0] + " asked " + (store.asked.length - before) + " times")
            }
        }
        compare(missed.join("; "), "", "a press anywhere on the on/off filter asks once")
    }

    // The add-on menu grows to the right from the choice's own left edge.
    function test_addon_menu_starts_at_the_choice_left_edge() {
        var store = fakeStore({
            addons: [{ providerId: "p1", name: "Local Channels", greyed: false, reasonWords: "" },
                     { providerId: "p2", name: "Night Sports", greyed: true, reasonWords: "Needs its account connected" }],
            addonId: "p1",
            lists: [{ catalogId: "sports", name: "Sports", filters: [] }, { catalogId: "news", name: "News", filters: [] }],
            listId: "sports"
        })
        var top = createTemporaryObject(topRowMaker, host, { store: store })
        waitForRendering(top)
        var select = part(top, "liveAddonSelect")
        select.openMenu()
        tryVerify(function() { return select.open })
        var panel = findChild(select.Overlay.overlay, "selectPanel")
        verify(panel !== null)
        verify(panel.width > select.width, "the menu is wider than the choice")
        tryCompare(panel, "opacity", 1)
        compare(Math.round(panel.mapToItem(null, 0, 0).x), Math.round(select.mapToItem(null, 0, 0).x),
                "the menu's left edge is the choice's")
        select.closeMenu()
        tryVerify(function() { return !select.menuShowing })
    }

    // ---- the fold "Details for fixing problems" ----

    // Its toggle can be given a name of its own, so that a page with many folds tells them apart;
    // left alone it keeps the name it always had.
    function test_a_fold_can_be_given_its_toggle_name() {
        var rows = [{ label: "Code", value: "LIVE_SOMETHING_NEW" }]
        var plain = createTemporaryObject(foldMaker, host, { rows: rows })
        waitForRendering(plain)
        compare(plain.toggleName, "programmeFold")
        compare(findChild(plain, "programmeFold"), plain.toggleItem)

        var named = createTemporaryObject(foldMaker, host, { rows: rows, toggleName: "liveSetupGroupFold", y: 80 })
        waitForRendering(named)
        compare(findChild(named, "liveSetupGroupFold"), named.toggleItem)
        compare(findChild(named, "programmeFold"), null)
        // It works as before under its new name.
        mouseClick(named.toggleItem)
        compare(named.open, true)
        compare(named.count, 1)
        compare(findChild(named, "programmeFoldValue").text, "LIVE_SOMETHING_NEW")
        named.toggleName = "liveSetupRowNoteFold"
        compare(named.toggleItem.objectName, "liveSetupRowNoteFold")
    }
}
