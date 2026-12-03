import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import "../../src/qml/glasshouse/live" as Live
import "support" as Support

// One programme's page of the Glasshouse look, on its real store, words and parts, and on the two
// stand-ins of the Live client and the account client (answers only on their own number, failures
// a turn later, keys sealed anew at every answer, lists that are not arrays), in a StackView as the
// frame gives it, over a stand-in of Live TV, with a stand-in page where the player would open.
// What is held: the card's fields shown at once while the programme is read; "Watch" handing the
// player exactly its eight names, and reading again first when the read is old; "Choose a picture"
// only with two or more; the words and buttons of every state (later, ended, nothing to play,
// can't play now, the add-on's account for the owner and for someone else, a failed read, moved
// on); "Replay" left out when nothing can play; the fold, wrapped; the keyboard going to "Watch"
// and coming back after the player; readAgain reading once; the page opened with the player's
// copies; nothing asked out of sight; the narrow window. Every timer is driven by hand and the
// store's clock is swapped.
TestCase {
    id: testCase
    name: "GlasshouseProgramme"
    when: windowShown

    // Fresh stand-ins for each test; the page and its store find them by these names.
    property var apiClient: null
    property var liveApiClient: null
    property var stack: null
    property var page: null
    property var frame: null
    property var refused: []
    property double epoch: Date.now()
    property double clock: epoch
    readonly property string harbor: "Harbor City FC vs Northgate United"

    Component { id: accountMaker; Support.LiveAccountClient {} }
    Component { id: liveMaker; Support.LiveBrowseStandIn {} }

    // The page's room at a window of 1440 by 900: right of the sidebar, under the toolbar.
    Window {
        id: testWindow
        width: 1208; height: 848
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }
    Component { id: stackMaker; StackView { anchors.fill: parent; property var frame: null } }
    // Live TV, under the programme's page.
    Component { id: baseMaker; Item { objectName: "liveView" } }
    Component { id: pageMaker; Live.ProgrammePage { playerPage: playerStandIn } }
    Component { id: overMaker; Item { objectName: "overPage" } }
    // The place that holds the page's stack, as the frame hides a place that is left.
    Component { id: placeMaker; Item { anchors.fill: parent } }
    // The frame's roads, recorded.
    Component {
        id: frameMaker
        QtObject {
            property var calls: []
            function openAddon(extensionId, instanceId) {
                calls.push(arguments.length > 1 ? ["openAddon", extensionId, instanceId] : ["openAddon", extensionId])
                calls = calls
            }
        }
    }
    // The player, with exactly its eight names: a push with any other is a warning, and fails.
    Component {
        id: playerStandIn
        Item {
            objectName: "playerStandIn"
            property var stackView
            property var providerId
            property var itemKey
            property var streamOptionKey
            property var title
            property var listedEnd
            property var provider
            property var programme
        }
    }
    // Live TV's store, as far as the page reads it: its add-ons and a fresher key.
    Component {
        id: listMaker
        QtObject {
            property var addons: []
            function freshKeyOf(key) { return null }
        }
    }
    // The fold alone, for its long keys.
    Component { id: foldMaker; Live.LiveFold {} }
    // The calm panel alone, for its button's name.
    Component { id: panelMaker; Live.LivePanel { text: "This has moved on."; button: "Back to Live TV" } }

    function init() {
        resize(1208, 848)
        epoch = Date.now()
        clock = epoch
        refused = []
        apiClient = createTemporaryObject(accountMaker, testCase)
        liveApiClient = createTemporaryObject(liveMaker, testCase)
        liveApiClient.now = epoch
        liveApiClient.failWith = function(message) { testCase.refused.push(message) }
        liveApiClient.account = apiClient
        frame = createTemporaryObject(frameMaker, testCase)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        mouseMove(host, 1200, 840)
    }
    // The page lets its read go while the stand-ins still stand, then goes.
    function cleanup() {
        if (page !== null && page.store) {
            page.store.cancel()
        }
        page = null
        if (stack !== null) {
            stack.destroy()
            stack = null
        }
        compare(refused.length, 0, "no call below browseGenerationStart: " + refused.join("; "))
    }

    // ---- helpers ----

    function resize(w, h) {
        testWindow.width = w
        testWindow.height = h
    }
    function ids() { return liveApiClient.ids }
    // A programme as the client answers it, without pictures: a test has no server to fetch them.
    function item(which, changes) {
        var data = liveApiClient.sampleItem(which === undefined ? harbor : which)
        data.item.poster = null
        data.item.background = null
        for (var name in changes) {
            data.item[name] = changes[name]
        }
        return data
    }
    // A card of Live TV's list as its store copies it: plain values, times in milliseconds.
    function cardOf(which, changes) {
        var it = item(which).item
        var out = {
            key: "", providerId: it.providerId, itemKey: it.itemKey, itemType: it.itemType,
            title: it.title, subtitle: it.subtitle, status: it.status, stateWord: "",
            startsAt: it.startsAt, endsAt: it.endsAt, time: "", progress: -1,
            picture: "", pictureAt: clock, badges: it.badges.slice(), addonName: "", canPlay: it.status === "live",
            playBusy: false
        }
        out.key = [it.providerId, it.itemType, it.title.toLowerCase(), it.subtitle.toLowerCase(),
                   String(Math.floor(it.startsAt / 60000))].join("\u001f")
        for (var name in changes) {
            out[name] = changes[name]
        }
        return out
    }
    // The add-on's copy from Live TV's list.
    function addonCopy() {
        var p = liveApiClient.sampleProviders().providers[0]
        return { providerId: p.providerId, instanceId: p.instanceId, extensionId: p.extensionId, name: p.name,
                 accountState: p.accountState, needsAccount: false, reconnect: false }
    }
    function open(options) {
        var o = options || {}
        var c = o.card !== undefined ? o.card : cardOf(o.which)
        stack = stackMaker.createObject(o.into !== undefined ? o.into : host)
        stack.frame = frame
        stack.push(baseMaker, {}, StackView.Immediate)
        var names = { stackView: stack, providerId: c.providerId, itemKey: c.itemKey, card: c,
                      addon: o.addon !== undefined ? o.addon : addonCopy(),
                      listStore: o.listStore !== undefined ? o.listStore : null, given: o.given }
        page = stack.push(pageMaker, names, StackView.Immediate)
        verify(page !== null)
        page.store.now = function() { return testCase.clock }
        tryCompare(page, "visible", true)
        compare(page.store.state, o.given && o.given.data ? "shown" : o.given && o.given.error ? "failed" : "loading")
        laidOut()
        return page
    }
    function answer(data) {
        var asked = liveApiClient.lastSent("item")
        verify(asked !== null, "the programme was read")
        verify(liveApiClient.answer(asked.id, data === undefined ? item() : data))
        verify(!page.store.reading, "the answer was taken")
        laidOut()
        return liveApiClient.handed(asked.id)
    }
    function failWith(error) {
        verify(liveApiClient.failLatest("item", error))
        liveApiClient.turn()
        verify(!page.store.reading, "the failure was taken")
        wait(0)
        laidOut()
    }
    function shown(options) {
        open(options)
        var handed = answer(options && options.data !== undefined ? options.data : undefined)
        compare(page.store.state, "shown")
        return handed
    }
    function child(name, inside) {
        var found = findChild(inside === undefined ? page : inside, name)
        verify(found !== null, name)
        return found
    }
    function visibleNow(item) {
        for (var at = item; at !== null && at !== undefined; at = at.parent) {
            if (!at.visible || at.opacity === 0) {
                return false
            }
        }
        return true
    }
    // Every part under `inside` with this name, in the order they stand.
    function children(name, inside) {
        var out = []
        var parts = inside.children
        for (var i = 0; i < parts.length; ++i) {
            if (parts[i].objectName === name) {
                out.push(parts[i])
            }
            out = out.concat(children(name, parts[i]))
        }
        return out
    }
    function shownChild(name) {
        var found = findChild(page, name)
        return found !== null && visibleNow(found)
    }
    function settle() {
        tryCompare(stack, "busy", false)
        wait(0)
        laidOut()
    }
    // The window's parts placed where they stand now (the positioners lay out before a frame is
    // drawn, and the offscreen window draws none a test can wait for).
    function laidOut() {
        verify(waitForPolish(testWindow, 2000), "laid out")
    }
    function itemsSent() { return liveApiClient.sentOf("item").length }
    // True when an item under `inside` shows exactly these words.
    function findTextIn(inside, words) {
        if (inside === null || inside === undefined) {
            return false
        }
        if (inside.text !== undefined && String(inside.text) === words && inside.visible) {
            return true
        }
        var kids = inside.children
        for (var i = 0; i < kids.length; ++i) {
            if (findTextIn(kids[i], words)) {
                return true
            }
        }
        return false
    }
    function press(name) {
        var target = child(name)
        laidOut()
        verify(visibleNow(target), name + " is shown")
        mouseClick(target)
    }

    // ---- reading ----

    function test_shows_the_card_at_once_while_reading() {
        open()
        compare(itemsSent(), 1, "one read when the page opens")
        compare(page.store.state, "loading")
        compare(child("programmeTitle").text, harbor)
        compare(child("programmeState").text, page.text.headerTime("live", page.store.startsAt, page.store.endsAt, clock))
        verify(child("programmeState").text.indexOf("On now") === 0)
        verify(shownChild("programmeWatch"), "Watch is there at once")
        verify(child("programmeWatch").busy, "and waits while the programme is read")
        verify(!shownChild("programmeDescription"), "the card knows no description")
        verify(!shownChild("programmeFold"), "the fold waits for the answer")
        verify(!shownChild("programmePicture"))
        verify(!shownChild("programmeFact"))
        var titleY = child("programmeTitle").mapToItem(page, 0, 0).y
        var watchY = child("programmeWatch").mapToItem(page, 0, 0).y
        answer()
        compare(child("programmeDescription").text, "Harbor City host Northgate United in a top-of-the-table match.")
        verify(shownChild("programmeFold"))
        verify(shownChild("programmeFact"))
        verify(!child("programmeWatch").busy)
        compare(child("programmeTitle").mapToItem(page, 0, 0).y, titleY, "the title does not move")
        verify(child("programmeWatch").mapToItem(page, 0, 0).y >= watchY)
        // what Live TV's play button already read is taken as it is
        cleanup()
        init()
        open({ given: { data: liveApiClient.foreign(item()) } })
        compare(itemsSent(), 0, "nothing is read when the answer was handed over")
        compare(page.store.state, "shown")
        verify(shownChild("programmeWatch"))
    }

    function test_read_again_reads_once() {
        shown()
        page.readAgain()
        page.readAgain()
        compare(itemsSent(), 2, "one read on opening, one again")
        answer()
        compare(page.store.state, "shown")
    }

    // ---- Watch ----

    function test_watch_opens_the_player_with_the_first_picture() {
        var handed = shown()
        press("programmeWatch")
        settle()
        compare(stack.currentItem.objectName, "playerStandIn")
        compare(stack.currentItem.streamOptionKey, handed.streams[0].streamOptionKey)
        compare(stack.depth, 3)
    }

    function test_watch_pushes_the_players_names() {
        var handed = shown()
        child("programmeWatch").forceActiveFocus()
        keyClick(Qt.Key_Return)
        settle()
        var player = stack.currentItem
        compare(player.objectName, "playerStandIn")
        compare(player.stackView, stack)
        compare(player.providerId, ids().localChannels)
        compare(player.itemKey, handed.item.itemKey, "the newest key")
        compare(player.streamOptionKey, handed.streams[0].streamOptionKey)
        compare(player.title, harbor)
        compare(typeof player.listedEnd, "number")
        compare(player.listedEnd, epoch + 4500 * 1000)
        compare(player.provider.providerId, ids().localChannels)
        compare(player.provider.name, "Local Channels")
        compare(player.provider.instanceId, ids().localChannelsInstance)
        compare(player.provider.extensionId, ids().localChannelsExtension)
        compare(player.provider.accountState, addonCopy().accountState)
        compare(Object.keys(player.provider).sort().join(","), "accountState,extensionId,instanceId,name,providerId")
        compare(player.programme.key, page.card.key, "the card's copy")
        // no end: null, never NaN
        stack.pop(StackView.Immediate)
        settle()
        cleanup()
        init()
        shown({ data: item(harbor, { endsAt: undefined }) })
        press("programmeWatch")
        settle()
        compare(stack.currentItem.listedEnd, null)
    }

    function test_watch_reads_again_first_when_the_read_is_old() {
        shown()
        clock += 11 * 60000
        press("programmeWatch")
        compare(itemsSent(), 2, "an old read is read again before playing")
        verify(child("programmeWatch").busy)
        compare(stack.currentItem, page)
        var handed = answer()
        settle()
        compare(stack.currentItem.objectName, "playerStandIn")
        compare(stack.currentItem.itemKey, handed.item.itemKey)
        compare(stack.currentItem.streamOptionKey, handed.streams[0].streamOptionKey)
    }

    function test_choose_a_picture_only_with_two() {
        var handed = shown()
        var list = child("programmePictures")
        verify(visibleNow(list))
        compare(list.count, 2)
        compare(list.rowAt(1).Accessible.name, "Watch Backup feed")
        // The language by its name, as drawn: "1080p · English", never the code.
        compare(handed.streams[0].language, "en")
        compare(list.rowAt(0).Accessible.description, "1080p · English")
        compare(list.rowAt(1).Accessible.description, "720p · English")
        verify(findTextIn(list.rowAt(0), "1080p · English"), "the row shows the language's name")
        mouseClick(list.rowAt(1))
        settle()
        compare(stack.currentItem.objectName, "playerStandIn")
        compare(stack.currentItem.streamOptionKey, handed.streams[1].streamOptionKey)
        // one picture: no list
        cleanup()
        init()
        var one = item()
        one.streams = [one.streams[0]]
        shown({ data: one })
        verify(shownChild("programmeWatch"))
        verify(!shownChild("programmePictures"))
        verify(!shownChild("programmePicture"))
    }

    // ---- every state ----

    function test_later_and_ended_say_when() {
        shown({ which: "Evening Open, Quarter-finals", card: cardOf("Evening Open, Quarter-finals"),
                data: item("Evening Open, Quarter-finals") })
        verify(!shownChild("programmeWatch"))
        verify(shownChild("programmeWhen"))
        compare(child("programmeWhen").text, page.text.whenWords("scheduled", page.store.startsAt, page.store.endsAt, clock))
        verify(child("programmeWhen").text.indexOf("Starts ") === 0)
        compare(child("programmeState").text, "Later")
        verify(!child("programmeTile").dimmed)
        cleanup()
        init()
        shown({ card: cardOf("City Marathon Highlights"), data: item("City Marathon Highlights") })
        verify(!shownChild("programmeWatch"))
        verify(child("programmeWhen").text.indexOf("Ended at ") === 0)
        compare(child("programmeState").text, "Ended")
        verify(child("programmeTitle").color.a < 0.9, "the title a step greyer")
        verify(child("programmeTile").dimmed, "the picture dimmed")
    }

    // A programme as the client answers it, with the first `count` pictures of a live one.
    function withPictures(which, count) {
        var data = item(which)
        data.streams = item().streams.slice(0, count)
        return data
    }

    // A replay: an ended programme whose add-on sends two pictures has "Watch" and both rows, and
    // its when moves up to the state line.
    function test_ended_with_pictures_plays() {
        var ended = "City Marathon Highlights"
        var handed = shown({ card: cardOf(ended), data: withPictures(ended, 2) })
        verify(shownChild("programmeWatch"))
        verify(!shownChild("programmeWhen"), "the slot does not say when again")
        compare(child("programmeState").text, page.text.whenWords("ended", page.store.startsAt, page.store.endsAt, clock))
        verify(child("programmeState").text.indexOf("Ended at ") === 0)
        verify(child("programmeTile").dimmed, "still an ended programme")
        var list = child("programmePictures")
        verify(visibleNow(list))
        compare(list.count, 2)
        press("programmeWatch")
        settle()
        compare(stack.currentItem.objectName, "playerStandIn")
        compare(stack.currentItem.streamOptionKey, handed.streams[0].streamOptionKey)
        stack.pop(StackView.Immediate)
        settle()
        mouseClick(child("programmePictures").rowAt(1))
        settle()
        compare(stack.currentItem.streamOptionKey, handed.streams[1].streamOptionKey)
    }

    function test_coming_with_a_picture_plays() {
        var coming = "Evening Open, Quarter-finals"
        var handed = shown({ card: cardOf(coming), data: withPictures(coming, 1) })
        verify(shownChild("programmeWatch"))
        verify(!shownChild("programmeWhen"))
        verify(!shownChild("programmePictures"), "one picture: no list")
        compare(child("programmeState").text, page.text.whenWords("scheduled", page.store.startsAt, page.store.endsAt, clock))
        verify(child("programmeState").text.indexOf("Starts ") === 0)
        press("programmeWatch")
        settle()
        compare(stack.currentItem.objectName, "playerStandIn")
        compare(stack.currentItem.streamOptionKey, handed.streams[0].streamOptionKey)
    }

    function test_nothing_to_play_and_unavailable_lines() {
        var none = item()
        none.streams = []
        shown({ data: none })
        verify(!shownChild("programmeWatch"))
        verify(shownChild("programmeLine2"))
        compare(child("programmeLineText").text, "This can't play right now")
        compare(child("programmeLineNote").text, "Local Channels has nothing to play for this yet.")
        compare(child("programmeLineButton").text, "Check again")
        compare(child("programmeLine2").tone, "calm")
        press("programmeLineButton")
        compare(itemsSent(), 2, "Check again reads it again")
        answer()
        verify(shownChild("programmeWatch"), "now it can play")
        // the server says it can't play now
        cleanup()
        init()
        var off = item(harbor, { status: "unavailable" })
        off.streams = []
        shown({ data: off })
        compare(child("programmeState").text, "Can't play now")
        compare(child("programmeLineText").text, "This can't play right now")
        compare(child("programmeLineNote").text, "Local Channels says it isn't available now.")
        compare(child("programmeLineButton").text, "Check again")
        // Can't play now keeps its line though the add-on sends pictures.
        cleanup()
        init()
        var sent = withPictures(harbor, 2)
        sent.item.status = "unavailable"
        shown({ data: sent })
        verify(!shownChild("programmeWatch"))
        verify(!shownChild("programmePictures"))
        compare(child("programmeLineNote").text, "Local Channels says it isn't available now.")
    }

    function test_account_line_owner_and_someone_else() {
        open()
        failWith(liveApiClient.accountRequired(ids().localChannels))
        verify(!shownChild("programmeWatch"))
        compare(child("programmeLine2").tone, "orange")
        compare(child("programmeLineText").text, "Local Channels needs its account.")
        compare(child("programmeLineButton").text, "Connect Local Channels…")
        compare(child("programmeLineButton").variant, "primary")
        press("programmeLineButton")
        compare(frame.calls.length, 1)
        compare(frame.calls[0][0], "openAddon")
        compare(frame.calls[0][1], ids().localChannelsExtension)
        compare(frame.calls[0].length, 3, "and the add-on's copy")
        compare(frame.calls[0][2], ids().localChannelsInstance)
        compare(itemsSent(), 1, "connecting opens the add-on's page and asks nothing yet")
        // someone else: calm, and nothing to press
        cleanup()
        init()
        apiClient.homeRole = "member"
        open()
        failWith(liveApiClient.accountRequired(ids().localChannels))
        compare(child("programmeLine2").tone, "calm")
        compare(child("programmeLineText").text, "Local Channels needs its account.")
        compare(child("programmeLineNote").text, "Ask the owner of the server.")
        verify(!shownChild("programmeLineButton"))
    }

    function test_a_failed_read_says_so_with_try_again() {
        open()
        failWith(liveApiClient.unavailable())
        compare(page.store.state, "failed")
        compare(child("programmeTitle").text, harbor, "the card's fields stay")
        compare(child("programmeLineText").text, "Couldn't read this programme.")
        compare(child("programmeLineNote").text, "The add-on isn't working right now.")
        compare(child("programmeLineButton").text, "Try again")
        press("programmeLineButton")
        compare(itemsSent(), 2)
        verify(child("programmeLineButton").busy, "busy while it reads")
        answer()
        verify(shownChild("programmeWatch"))
    }

    function test_untitled() {
        shown({ card: cardOf(harbor, { title: "" }), data: item(harbor, { title: "  " }) })
        compare(child("programmeTitle").text, "Untitled")
        press("programmeWatch")
        settle()
        compare(stack.currentItem.title, "Untitled")
    }

    function test_moved_on_back_to_live_tv() {
        open()
        failWith(liveApiClient.runOut())
        compare(page.store.state, "movedOn")
        verify(shownChild("programmeMovedOn"))
        compare(child("livePanelText", child("programmeMovedOn")).text, "This has moved on.")
        compare(child("programmeBackToLive").text, "Back to Live TV")
        verify(!shownChild("programmeTitle"), "the panel stands in the page's place")
        verify(!shownChild("programmeWatch"))
        press("programmeBackToLive")
        settle()
        compare(stack.currentItem.objectName, "liveView")
        compare(stack.depth, 1)
    }

    function test_replay_left_out_when_nothing_can_play() {
        shown({ card: cardOf("City Marathon Highlights"), data: item("City Marathon Highlights") })
        compare(child("programmeBadges").shownBadges.length, 0, "an ended programme with nothing to play has no Replay")
        cleanup()
        init()
        var replay = item(harbor, { badges: ["HD", "Replay"] })
        shown({ data: replay })
        compare(child("programmeBadges").shownBadges.join(","), "HD,Replay", "something can play: every badge as sent")
    }

    // ---- the fold ----

    function test_fold_closed_then_open() {
        var handed = shown()
        var fold = child("programmeFold")
        compare(fold.Accessible.name, "Details for fixing problems")
        verify(!shownChild("programmeFoldRow"), "closed until someone opens it")
        mouseClick(fold)
        laidOut()
        var part = child("programmeFoldPart")
        tryCompare(part, "open", true)
        compare(part.count, 4)
        compare(part.rowAt(0).label, "Add-on")
        compare(part.rowAt(0).value, "Local Channels")
        compare(part.rowAt(1).label, "Programme key")
        compare(part.rowAt(1).value, handed.item.itemKey)
        compare(part.rowAt(2).label, "Main feed")
        compare(part.rowAt(2).value, handed.streams[0].streamOptionKey + " · http_progressive")
        verify(child("programmeFoldValue", part.rowAt(1)).color.a <= 0.66, "in grey")
        fold.forceActiveFocus()
        keyClick(Qt.Key_Space)
        verify(!part.open)
        // after a failure: its code and the server's own words
        keyClick(Qt.Key_Space)
        page.readAgain()
        failWith(liveApiClient.unavailable())
        compare(part.count, 6)
        compare(part.rowAt(4).value, "LIVE_PROVIDER_UNAVAILABLE")
        compare(part.rowAt(5).label, "The server said")
    }

    function test_fold_wraps_long_keys() {
        var fold = createTemporaryObject(foldMaker, host, { width: 420 })
        var key = "standin-item-" + "b0dd198a-c35e-5d79-8405-a361b34f2695".repeat(4)
        fold.rows = [{ label: "Add-on", value: "Local Channels" }, { label: "Programme key", value: key }]
        fold.open = true
        tryVerify(function() { return fold.rowAt(1) !== null && fold.rowAt(1) !== undefined })
        var row = fold.rowAt(1)
        var value = child("programmeFoldValue", row)
        tryVerify(function() { return value.lineCount > 1 })
        compare(value.text, key, "the key whole, never shortened")
        verify(value.lineCount > 1, "it wraps")
        verify(value.x + value.paintedWidth <= row.width + 0.5, "within its row")
        verify(row.height > 40, "the row grows for it")
        compare(fold.rowAt(0).height, 40)
    }

    // ---- About this ----

    function test_a_long_fact_wraps_to_two_lines() {
        var data = item()
        var venue = "Harbor City Stadium, North Stand, entrance by Gate 4"
        var longer = "Harbor City Stadium, North Stand, entrance by Gate 4, past the ticket office and the club shop"
        data.item.facts = [{ label: "Venue", value: venue }, { label: "Getting there", value: longer },
                           { label: "Channel", value: "Sports 1" }]
        shown({ data: data })
        var rows = children("programmeFact", child("programmeAbout"))
        compare(rows.length, 5, "When, the add-on's three, and From")
        var two = rows[1]
        var value = child("programmeFactValue", two)
        compare(value.text, venue)
        compare(value.lineCount, 2, "the value goes on to a second line")
        verify(!value.truncated, "and is read whole")
        verify(value.y >= 0 && value.y + value.height <= two.height, "inside its row")
        verify(two.height > 40, "the row grows for it")
        verify(child("programmeFactLabel", two).x + child("programmeFactLabel", two).width <= value.x, "beside its label")
        // Longer than two lines: two, cut at the end; the row's name says it whole.
        var three = rows[2]
        var cut = child("programmeFactValue", three)
        compare(cut.lineCount, 2)
        verify(cut.truncated)
        compare(three.Accessible.name, "Getting there, " + longer)
        // A short value keeps its one line and the row its 40.
        compare(child("programmeFactValue", rows[3]).lineCount, 1)
        compare(rows[3].height, 40)
    }

    // "From" names the add-on when Live TV has more than one, or when that is not known (the
    // page opened from the player); with one add-on it is left out, as on the card.
    function test_about_this_says_where_it_is_from() {
        shown({ listStore: null })
        var rows = children("programmeFact", child("programmeAbout"))
        var last = rows[rows.length - 1]
        compare(child("programmeFactLabel", last).text, "From")
        compare(child("programmeFactValue", last).text, "Local Channels")
        cleanup()
        init()
        var list = createTemporaryObject(listMaker, testCase)
        list.addons = [{ name: "Local Channels" }]
        shown({ listStore: list })
        verify(!findTextIn(child("programmeAbout"), "From"), "one add-on: left out")
        cleanup()
        init()
        list = createTemporaryObject(listMaker, testCase)
        list.addons = [{ name: "Local Channels" }, { name: "Night Sports" }]
        shown({ listStore: list })
        verify(findTextIn(child("programmeAbout"), "From"), "two add-ons: named")
    }

    // ---- the calm panel's button ----

    function test_the_panels_button_takes_the_name_it_is_given() {
        var plain = createTemporaryObject(panelMaker, host)
        compare(plain.buttonItem.objectName, "livePanelButton", "Live TV's own name by default")
        var named = createTemporaryObject(panelMaker, host, { buttonName: "programmeBackToLive" })
        compare(named.buttonItem.objectName, "programmeBackToLive")
    }

    // ---- the keyboard ----

    function test_keyboard_goes_to_watch() {
        open()
        tryVerify(function() { return child("programmeWatch").activeFocus }, 1000, "Watch has the keyboard while reading")
        answer()
        verify(child("programmeWatch").activeFocus)
        var list = child("programmePictures")
        keyClick(Qt.Key_Tab)
        verify(list.rowAt(0).activeFocus, "then each picture")
        keyClick(Qt.Key_Tab)
        verify(list.rowAt(1).activeFocus)
        keyClick(Qt.Key_Tab)
        verify(child("programmeFold").activeFocus, "then the fold")
        // nothing to play: the line's button
        cleanup()
        init()
        var none = item()
        none.streams = []
        open()
        tryVerify(function() { return child("programmeWatch").activeFocus })
        answer(none)
        tryVerify(function() { return child("programmeLineButton").activeFocus }, 1000, "Check again has it")
    }

    function test_keyboard_comes_back_after_the_player_and_the_programme() {
        shown()
        var watch = child("programmeWatch")
        tryVerify(function() { return watch.activeFocus })
        keyClick(Qt.Key_Return)
        settle()
        compare(stack.currentItem.objectName, "playerStandIn")
        stack.pop()
        settle()
        tryVerify(function() { return watch.activeFocus }, 1000, "Watch has the keyboard again")
        // a picture row
        var row = child("programmePictures").rowAt(1)
        row.forceActiveFocus()
        keyClick(Qt.Key_Space)
        settle()
        compare(stack.currentItem.objectName, "playerStandIn")
        stack.pop()
        settle()
        tryVerify(function() { return row.activeFocus }, 1000, "the picture row has it again")
    }

    // The place is left by the sidebar while a page lies over this one: the page over it is
    // closed at once, the place is hidden and the frame takes the keyboard out of it. The page
    // under it never takes the keyboard back while it is out of sight, so a Return opens nothing
    // there; back in sight, with the keyboard still waiting on the frame, it takes it again.
    function test_no_keyboard_taken_out_of_sight() {
        shown()
        var watch = child("programmeWatch")
        tryVerify(function() { return watch.activeFocus })
        stack.push(overMaker, {}, StackView.Immediate)
        settle()
        var over = stack.currentItem
        over.forceActiveFocus()
        verify(over.activeFocus)
        stack.pop(StackView.Immediate)
        stack.visible = false
        host.forceActiveFocus()
        compare(stack.currentItem, page)
        wait(50)
        verify(host.activeFocus, "the keyboard waits where the frame put it")
        verify(!watch.activeFocus, "Watch out of sight has no keyboard")
        verify(!page.activeFocus, "nor has its page")
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Space)
        wait(0)
        compare(stack.depth, 2, "nothing opened out of sight")
        compare(itemsSent(), 1)
        stack.visible = true
        tryVerify(function() { return watch.activeFocus }, 1000, "back in sight: Watch has it again")
    }

    // Another place is shown from the sidebar: the frame hides Live TV's place and the keyboard
    // stays where it was, on a control of the hidden page. No key acts on the page out of sight,
    // and back in sight the control that had the keyboard has it again and works.
    function pressEveryKey() {
        var keys = [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space, Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down,
                    Qt.Key_Escape]
        for (var i = 0; i < keys.length; ++i) {
            keyClick(keys[i])
        }
        wait(0)
        wait(20)
    }
    function nothingActed(what, sent) {
        compare(liveApiClient.sent.length, sent, what + ": nothing is asked of the Live client")
        compare(stack.depth, 2, what + ": nothing is opened")
        verify(stack.currentItem === page, what + ": the page is still on top")
        compare(JSON.stringify(frame.calls), "[]", what + ": nothing is asked of the frame")
    }
    function test_no_key_acts_on_the_page_out_of_sight() {
        // "Watch"
        var place = createTemporaryObject(placeMaker, host)
        var handed = shown({ into: place })
        var watch = child("programmeWatch")
        tryVerify(function() { return watch.activeFocus })
        var sent = liveApiClient.sent.length
        place.visible = false
        verify(!page.visible)
        pressEveryKey()
        nothingActed("Watch", sent)
        compare(page.focusName, "watch")
        place.visible = true
        tryVerify(function() { return watch.activeFocus }, 1000, "back in sight: Watch has the keyboard again")
        keyClick(Qt.Key_Return)
        settle()
        compare(stack.currentItem.objectName, "playerStandIn", "and Return plays")
        compare(stack.currentItem.streamOptionKey, handed.streams[0].streamOptionKey)

        // a picture's row
        cleanup()
        init()
        place = createTemporaryObject(placeMaker, host)
        handed = shown({ into: place })
        var row = child("programmePictures").rowAt(1)
        row.forceActiveFocus()
        sent = liveApiClient.sent.length
        place.visible = false
        pressEveryKey()
        nothingActed("a picture's row", sent)
        compare(page.focusName, "picture:1")
        place.visible = true
        tryVerify(function() { return row.activeFocus }, 1000, "back in sight: the row has the keyboard again")
        keyClick(Qt.Key_Space)
        settle()
        compare(stack.currentItem.objectName, "playerStandIn", "and Space plays that picture")
        compare(stack.currentItem.streamOptionKey, handed.streams[1].streamOptionKey)

        // the line's button, "Connect Local Channels…"
        cleanup()
        init()
        place = createTemporaryObject(placeMaker, host)
        open({ into: place })
        failWith(liveApiClient.accountRequired(ids().localChannels))
        var line = child("programmeLineButton")
        tryVerify(function() { return line.activeFocus }, 1000)
        sent = liveApiClient.sent.length
        place.visible = false
        pressEveryKey()
        nothingActed("the line's button", sent)
        place.visible = true
        tryVerify(function() { return line.activeFocus }, 1000, "back in sight: the line's button has it again")
        keyClick(Qt.Key_Return)
        compare(frame.calls.length, 1, "and Return opens the add-on's page")
        compare(frame.calls[0][0], "openAddon")

        // "Back to Live TV"
        cleanup()
        init()
        place = createTemporaryObject(placeMaker, host)
        open({ into: place })
        failWith(liveApiClient.runOut())
        var back = child("programmeBackToLive")
        tryVerify(function() { return back.activeFocus }, 1000)
        sent = liveApiClient.sent.length
        place.visible = false
        pressEveryKey()
        nothingActed("Back to Live TV", sent)
        place.visible = true
        tryVerify(function() { return back.activeFocus }, 1000, "back in sight: Back to Live TV has it again")
        keyClick(Qt.Key_Return)
        settle()
        compare(stack.depth, 1, "and Return goes back to Live TV")
    }

    // ---- the player's copies, out of sight, the frame ----

    function test_the_players_copies_open_the_page() {
        var c = cardOf(harbor)
        var provider = { providerId: ids().localChannels, name: "Local Channels", extensionId: ids().localChannelsExtension,
                         instanceId: ids().localChannelsInstance, accountState: "not_required" }
        stack = stackMaker.createObject(host)
        stack.frame = frame
        stack.push(baseMaker, {}, StackView.Immediate)
        page = stack.push(pageMaker, { stackView: stack, providerId: c.providerId, itemKey: c.itemKey, card: c,
                                       addon: provider, listStore: null, given: undefined }, StackView.Immediate)
        page.store.now = function() { return testCase.clock }
        tryCompare(page, "visible", true)
        laidOut()
        compare(itemsSent(), 1)
        compare(child("programmeTitle").text, harbor)
        answer()
        press("programmeWatch")
        settle()
        compare(stack.currentItem.provider.instanceId, ids().localChannelsInstance)
        compare(stack.currentItem.programme.key, c.key)
    }

    function test_nothing_is_asked_out_of_sight() {
        shown()
        verify(child("programmeMinute", page.store).running)
        stack.push(overMaker, {}, StackView.Immediate)
        settle()
        verify(!page.active)
        verify(!child("programmeMinute", page.store).running, "the words' clock stops out of sight")
        apiClient.extensionAccountSetupCompleted(ids().localChannelsExtension, ids().localChannelsInstance, "setup-1")
        compare(itemsSent(), 1, "nothing is asked out of sight")
        stack.pop(StackView.Immediate)
        settle()
        verify(page.active)
        compare(itemsSent(), 2, "read once when it comes back into sight")
    }

    function test_what_the_frame_reads() {
        open()
        compare(page.objectName, "liveDetailsView")
        compare(stack.get(1), page, "found by its place in its stack")
        compare(page.pageTitle, "Live TV")
        verify(page.seeThrough)
        compare(page.toolbarTint, 0.22)
        compare(page.backdropSource, page.store.picture)
        compare(page.refreshShown, undefined, "no Refresh in the toolbar")
        verify(String(page.playerPage) !== "")
    }

    // ---- the narrow window ----

    function test_narrow_window() {
        resize(768, 668)
        shown()
        var right = page.width - 16
        var column = child("programmeColumn")
        verify(column.mapToItem(page, 0, 0).x + column.width <= right + 0.5, "the header fits")
        var fold = child("programmeFold")
        var about = child("programmeAbout")
        verify(about.mapToItem(page, 0, 0).y > fold.mapToItem(page, 0, 0).y, "About this goes under the fold")
        compare(about.width, page.width - 32)
        // the line fits beside the picture too
        cleanup()
        init()
        resize(768, 668)
        open()
        failWith(liveApiClient.accountRequired(ids().localChannels))
        var line = child("programmeLine2")
        verify(line.mapToItem(page, 0, 0).x + line.width <= right + 0.5, "the line fits")
        var button = child("programmeLineButton")
        verify(button.mapToItem(page, 0, 0).x + button.width <= right + 0.5)
        var words = child("programmeLineText")
        verify(words.mapToItem(page, 0, 0).x + words.width <= button.mapToItem(page, 0, 0).x, "the words never run under the button")
    }
}
