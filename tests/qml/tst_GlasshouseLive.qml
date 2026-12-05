import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse/live" as Live
import "support" as Support

// The whole Live TV page of the Glasshouse look, on its real store, words and parts, and on the
// two stand-ins of the Live client and the account client (as unkind as the real ones: answers
// only on their own number, failures a turn later, keys sealed anew at every answer), in a
// StackView as the frame gives it, with stand-in pages where the programme's page and the player
// would open. What is held: a read by the clock builds no card anew and keeps the scroll and the
// keyboard's card; the arrows, Return and Space; the play button's road to the player, with
// exactly the player's names, and its greyed state while another card plays; the first read's
// four endings as panels; each notice and its button; the Filter panel; three columns at 1440 and
// two at 1000; the keyboard coming back after the player and the programme's page; the toolbar's
// refresh; nothing asked out of sight; the spoken names kept from the classic page. Every timer is
// triggered by hand and the store's clock is swapped.
TestCase {
    id: testCase
    name: "GlasshouseLive"
    when: windowShown

    // Fresh stand-ins for each test; the page and its store find them by these names.
    property var apiClient: null
    property var liveApiClient: null
    property var stack: null
    property var page: null
    property var frame: null
    property var refused: []
    // The store's first read starts with the page, before a test can swap its clock: the test's
    // clock starts at the real time, so the two agree.
    property double epoch: Date.now()
    property double clock: epoch

    Component { id: accountMaker; Support.LiveAccountClient {} }
    Component { id: liveMaker; Support.LiveBrowseStandIn {} }

    // The page's room at a window of 1440 by 900: right of the sidebar, under the toolbar.
    Window {
        id: testWindow
        width: 1208; height: 848
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
        // A control of the window outside the page's stack, as the frame's sidebar is.
        Item { id: elsewhere; width: 10; height: 10; activeFocusOnTab: true }
    }
    // A stack that carries its frame, as the frame's own stacks do.
    Component { id: stackMaker; StackView { anchors.fill: parent; property var frame: null } }
    Component { id: baseMaker; Item { objectName: "basePage" } }
    Component { id: pageMaker; Live.LivePage { programmePage: programmeStandIn; playerPage: playerStandIn } }
    // The frame's roads, recorded.
    Component {
        id: frameMaker
        QtObject {
            property var calls: []
            // Every value it was called with: the add-on, then the copy of it when one is given.
            function openAddon() { calls.push(["openAddon"].concat(Array.prototype.slice.call(arguments))); calls = calls }
            function openStore() { calls.push(["openStore", arguments.length]); calls = calls }
            function openSettingsAt(rowName) { calls.push(["openSettingsAt", rowName]); calls = calls }
            function openLiveSetup(group) { calls.push(["openLiveSetup", group]); calls = calls }
        }
    }
    // The programme's page, with exactly its own seven names.
    Component {
        id: programmeStandIn
        Item {
            objectName: "programmeStandIn"
            property var stackView
            property var providerId
            property var itemKey
            property var card
            property var addon
            property var listStore
            property var given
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
    Component { id: overMaker; Item { objectName: "overPage" } }
    // The place that holds the page's stack, as the frame hides a place that is left.
    Component { id: placeMaker; Item { anchors.fill: parent } }

    // The page of a test that starts over is made inert while its stand-ins still stand: the
    // new stand-ins take the same names, and their numbers start again from one.
    function teardown() {
        if (page !== null && page.store) {
            page.store.forget()
        }
        page = null
        if (stack !== null) {
            stack.destroy()
            stack = null
        }
    }
    function init() {
        teardown()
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
    function cleanup() {
        teardown()
        compare(refused.length, 0, "no call below browseGenerationStart: " + refused.join("; "))
    }

    // ---- helpers ----

    function resize(w, h) {
        testWindow.width = w
        testWindow.height = h
    }
    function open(into) {
        stack = stackMaker.createObject(into === undefined ? host : into)
        stack.frame = frame
        stack.push(baseMaker, {}, StackView.Immediate)
        page = stack.push(pageMaker, { stackView: stack }, StackView.Immediate)
        verify(page !== null)
        page.store.now = function() { return testCase.clock }
        tryCompare(page, "visible", true)
        return page
    }
    function pass() {
        liveApiClient.turn()
        wait(0)
        liveApiClient.turn()
        wait(0)
        waitForRendering(page)
    }
    function ids() { return liveApiClient.ids }
    function index(providers, catalogs) {
        verify(liveApiClient.answerLatest("providers", providers === undefined ? liveApiClient.sampleProviders() : providers),
               "the add-ons were asked for")
        verify(liveApiClient.answerLatest("catalogs", catalogs === undefined ? liveApiClient.sampleCatalogs() : catalogs),
               "the lists were asked for")
        waitForRendering(page)
    }
    function answerPage(data) {
        // No pictures: a test has no server to fetch them from.
        for (var i = 0; i < data.items.length; ++i) {
            data.items[i].poster = null
            data.items[i].background = null
        }
        var asked = liveApiClient.lastSent("page")
        verify(asked !== null, "a page was asked for")
        data.catalogId = asked.catalogId
        verify(liveApiClient.answerLatest("page", data), "a page was asked for")
        waitForRendering(page)
    }
    function shown(data, into) {
        open(into)
        index()
        answerPage(data === undefined ? liveApiClient.samplePage("sports") : data)
        compare(page.store.state, "shown")
        waitForRendering(page)
        return page
    }
    function child(name, inside) {
        var found = findChild(inside === undefined ? page : inside, name)
        verify(found !== null, name)
        return found
    }
    function cardAt(i) {
        var key = page.store.cards.keyAt(i)
        return child("liveCard:" + key)
    }
    function cards() {
        var out = []
        for (var i = 0; i < page.store.cards.count; ++i) {
            out.push(cardAt(i))
        }
        return out
    }
    function visibleNow(item) {
        for (var at = item; at !== null && at !== undefined; at = at.parent) {
            if (!at.visible || at.opacity === 0) {
                return false
            }
        }
        return true
    }
    function settle() {
        tryCompare(stack, "busy", false)
        wait(0)
    }
    function topOf(item) {
        var scroller = child("liveScroller")
        return item.mapToItem(scroller.contentItem, 0, 0).y
    }

    // ---- a read never builds a card anew ----

    function test_a_read_by_the_clock_rebuilds_no_card() {
        shown()
        var before = cards()
        compare(before.length, 4)
        var destroyed = page.cardsTakenDown
        // the clock reads again: every programme with a new sealed key, one changed, one new
        child("liveClock", page.store).triggered()
        index()
        var data = liveApiClient.samplePage("sports")
        data.items[2].status = "live"                        // "Evening Open" has begun
        data.items.splice(2, 0, { providerId: ids().localChannels, itemKey: "standin-item-new-one", itemType: "event",
                                   title: "Harbour Sprint", subtitle: "Athletics", status: "live",
                                   startsAt: liveApiClient.now - 60000, endsAt: liveApiClient.now + 600000,
                                   poster: null, background: null, logo: null, categories: [], badges: [], facts: [] })
        answerPage(data)
        waitForRendering(page)
        compare(page.store.cards.count, 5)
        compare(page.cardsTakenDown, destroyed, "no card was taken down")
        var after = cards()
        verify(after[0] === before[0])
        verify(after[1] === before[1])
        verify(after[3] === before[2], "the card whose state changed is the same card")
        verify(after[4] === before[3])
        compare(child("liveCardPillWord", after[3]).text, "On now")
        compare(child("liveCardTitle", after[2]).text, "Harbour Sprint")
        // the newest sealed key is the row's, read at a press
        verify(page.store.rowOf(after[0].key).itemKey !== "standin-item-b0dd198a-c35e-5d79-8405-a361b34f2695")
    }

    function test_scroll_and_keyboard_card_survive_a_read() {
        resize(768, 668)
        shown(liveApiClient.sampleLongPage("sports", 0, 20, ""))
        var scroller = child("liveScroller")
        tryVerify(function() { return scroller.contentHeight > 2000 })
        scroller.contentY = 1200
        wait(0)
        // the first card whose top is in sight takes the keyboard
        var all = cards()
        var held = null
        for (var i = 0; i < all.length && held === null; ++i) {
            if (topOf(all[i]) >= scroller.contentY) {
                held = all[i]
            }
        }
        verify(held !== null)
        held.forceActiveFocus()
        tryVerify(function() { return held.activeFocus })
        var stood = topOf(held) - scroller.contentY
        // a read that brings a programme above it
        child("liveClock", page.store).triggered()
        index()
        var data = liveApiClient.sampleLongPage("sports", 0, 20, "")
        data.items.unshift({ providerId: ids().localChannels, itemKey: "standin-item-early-bird", itemType: "event",
                             title: "Early Bird", subtitle: "League", status: "live", startsAt: liveApiClient.now - 60000,
                             endsAt: liveApiClient.now + 600000, poster: null, background: null, logo: null,
                             categories: [], badges: [], facts: [] })
        data.items.unshift({ providerId: ids().localChannels, itemKey: "standin-item-earlier-bird", itemType: "event",
                             title: "Earlier Bird", subtitle: "League", status: "live", startsAt: liveApiClient.now - 60000,
                             endsAt: liveApiClient.now + 600000, poster: null, background: null, logo: null,
                             categories: [], badges: [], facts: [] })
        answerPage(data)
        compare(page.store.cards.count, 22)
        tryVerify(function() { return Math.abs(topOf(held) - scroller.contentY - stood) < 1 }, 1000,
                  "the card stands where it stood")
        verify(held.activeFocus, "and still has the keyboard")
    }

    // ---- the keyboard ----

    function test_arrows_move_between_cards_and_return_opens() {
        shown()
        var all = cards()
        all[0].forceActiveFocus()
        keyClick(Qt.Key_Right)
        verify(all[1].activeFocus)
        keyClick(Qt.Key_Down)                                // one row on: past the end, the last card
        verify(all[3].activeFocus)
        keyClick(Qt.Key_Left)
        verify(all[2].activeFocus)
        keyClick(Qt.Key_Up)                                  // one row back: before the start, the first
        verify(all[0].activeFocus)
        keyClick(Qt.Key_Left)
        verify(all[0].activeFocus, "clamped at the start")
        keyClick(Qt.Key_Right)
        var key = all[1].key
        var fresh = page.store.rowOf(key).itemKey
        keyClick(Qt.Key_Return)
        settle()
        var opened = stack.currentItem
        compare(opened.objectName, "programmeStandIn")
        compare(opened.stackView, stack)
        compare(opened.providerId, ids().localChannels)
        compare(opened.itemKey, fresh)
        compare(opened.card.key, key)
        compare(opened.addon.providerId, ids().localChannels)
        verify(opened.listStore === page.store)
        compare(opened.given, undefined)
        stack.pop(StackView.Immediate)
        settle()
        // a click on the card opens it too
        mouseClick(all[2], 30, all[2].height - 12)
        settle()
        compare(stack.currentItem.objectName, "programmeStandIn")
        compare(stack.currentItem.card.key, all[2].key)
    }

    function test_space_on_the_play_button_plays() {
        shown()
        var all = cards()
        all[0].forceActiveFocus()
        keyClick(Qt.Key_Tab)
        var play = child("liveCardPlay", all[0])
        verify(play.activeFocus, "the play button follows its card in the Tab chain")
        compare(play.Accessible.name, "Play Harbor City FC vs Northgate United")
        keyClick(Qt.Key_Space)
        var asked = liveApiClient.lastSent("item")
        verify(asked !== null, "the programme is read first")
        compare(asked.itemKey, page.store.rowOf(all[0].key).itemKey)
        verify(child("liveCardPlayBusy", all[0]).visible)
        // while it is busy, no other card's play button can be pressed
        var other = child("liveCardPlay", all[1])
        verify(!other.enabled)
        mouseMove(all[1], 100, 60)
        mouseClick(other)
        compare(liveApiClient.sentOf("item").length, 1)
        verify(liveApiClient.answerLatest("item", liveApiClient.sampleItem("Harbor City FC vs Northgate United")))
        settle()
        compare(stack.currentItem.objectName, "playerStandIn")
        verify(other.enabled)
    }

    function test_the_player_is_pushed_with_its_own_names() {
        shown()
        var all = cards()
        mouseMove(all[0], 100, 60)
        mouseClick(child("liveCardPlay", all[0]))
        var item = liveApiClient.sampleItem("Harbor City FC vs Northgate United")
        verify(liveApiClient.answerLatest("item", item))
        settle()
        var player = stack.currentItem
        compare(player.objectName, "playerStandIn")
        compare(player.stackView, stack)
        compare(player.providerId, ids().localChannels)
        compare(player.itemKey, liveApiClient.handed(liveApiClient.lastSent("item").id).item.itemKey)
        compare(player.streamOptionKey, liveApiClient.handed(liveApiClient.lastSent("item").id).streams[0].streamOptionKey)
        compare(player.title, "Harbor City FC vs Northgate United")
        compare(typeof player.listedEnd, "number")
        compare(player.listedEnd, epoch + 4500 * 1000)
        compare(player.provider.instanceId, ids().localChannelsInstance)
        compare(player.provider.name, "Local Channels")
        compare(player.programme.key, all[0].key)
        // a programme with nothing to play opens its page instead
        stack.pop(StackView.Immediate)
        settle()
        mouseMove(all[1], 100, 60)
        mouseClick(child("liveCardPlay", all[1]))
        var nothing = liveApiClient.sampleItem("Coast Road Rally, Stage 6")
        nothing.streams = []
        verify(liveApiClient.answerLatest("item", nothing))
        settle()
        compare(stack.currentItem.objectName, "programmeStandIn")
        verify(stack.currentItem.given.data !== undefined)
        verify(stack.currentItem.listStore === page.store)
    }

    function test_keyboard_comes_back_after_the_player_and_the_programme() {
        shown()
        var all = cards()
        // the programme's page, from a card
        all[1].forceActiveFocus()
        keyClick(Qt.Key_Return)
        settle()
        compare(stack.currentItem.objectName, "programmeStandIn")
        stack.pop()
        settle()
        tryVerify(function() { return all[1].activeFocus }, 1000, "the card has the keyboard again")
        // the player, from a play button
        all[0].forceActiveFocus()
        keyClick(Qt.Key_Tab)
        var play = child("liveCardPlay", all[0])
        verify(play.activeFocus)
        keyClick(Qt.Key_Return)
        verify(liveApiClient.answerLatest("item", liveApiClient.sampleItem("Harbor City FC vs Northgate United")))
        settle()
        compare(stack.currentItem.objectName, "playerStandIn")
        stack.pop()
        settle()
        tryVerify(function() { return play.activeFocus }, 1000, "the play button has the keyboard again")
    }

    function test_nothing_is_asked_out_of_sight() {
        shown()
        var sent = liveApiClient.sent.length
        stack.push(overMaker, {}, StackView.Immediate)
        settle()
        verify(!page.visible)
        verify(!page.active)
        verify(!child("liveClock", page.store).running)
        verify(!child("liveMinute", page.store).running)
        child("liveClock", page.store).triggered()
        compare(liveApiClient.sent.length, sent, "nothing asked while the page is covered")
        // back within five minutes: nothing; after more than five: one read
        stack.pop(StackView.Immediate)
        settle()
        compare(liveApiClient.sent.length, sent)
        stack.push(overMaker, {}, StackView.Immediate)
        settle()
        clock = epoch + 6 * 60000
        stack.pop(StackView.Immediate)
        settle()
        compare(liveApiClient.sentOf("providers").length, 2)
    }

    // ---- the grid ----

    function test_three_columns_at_1440_and_two_at_1000() {
        shown()
        var grid = child("liveGrid")
        compare(grid.columns, 3)
        compare(cardAt(0).width, 370)
        compare(Math.round(grid.mapToItem(page, 0, 0).x), 32)
        resize(768, 668)
        tryCompare(grid, "columns", 2)
        compare(cardAt(0).width, 360)
        compare(Math.round(cardAt(0).height), 203 + 72)
        var scroller = child("liveScroller")
        verify(scroller.contentWidth <= scroller.width, "no scroll across")
        compare(Math.round(grid.mapToItem(page, 0, 0).x), 16)
    }

    // ---- the first read ----

    function test_panels_of_the_first_read() {
        // still loading: the spinner, and a quiet line after five seconds
        open()
        var loading = child("liveLoading")
        verify(visibleNow(loading))
        verify(!page.refreshShown)
        child("liveStillLoading").triggered()
        verify(visibleNow(child("liveStillLoadingText")))
        // switched off
        liveApiClient.failLatest("providers", liveApiClient.switchedOff())
        pass()
        compare(page.store.state, "off")
        var panel = child("livePanel")
        compare(child("livePanelText", panel).text, "Live TV is switched off on this server.")
        compare(child("livePanelLine", panel).text, "It is switched on in the server's own settings, not from the app.")
        verify(!visibleNow(child("livePanelButton", panel)))
        verify(!visibleNow(loading))

        // no Live TV, the owner
        init()
        open()
        index({ providers: [], stale: false, partial: false, errors: [] }, { catalogs: [], stale: false, partial: false, errors: [] })
        compare(page.store.state, "noLive")
        compare(child("livePanelText").text, "No Live TV yet")
        compare(child("livePanelButton").text, "Open the add-on store")
        // someone else
        init()
        apiClient.homeRole = "member"
        apiClient.capabilities = ["settings_view"]
        open()
        index({ providers: [], stale: false, partial: false, errors: [] }, { catalogs: [], stale: false, partial: false, errors: [] })
        compare(child("livePanelText").text, "There's no Live TV for you here yet.")
        compare(child("livePanelLine").text, "Ask the owner of the server.")
        verify(!visibleNow(child("livePanelButton")))
        // not allowed
        init()
        open()
        liveApiClient.failLatest("providers", liveApiClient.notAllowed())
        pass()
        compare(page.store.state, "notAllowed")
        compare(child("livePanelText").text, "You can't see Live TV on this server.")
        verify(!visibleNow(child("livePanelButton")))
        // could not reach: it tries again by itself, and "Try again" asks at once
        init()
        open()
        liveApiClient.failLatest("providers", liveApiClient.unavailable())
        pass()
        compare(page.store.state, "unreachable")
        compare(child("livePanelText").text, "Could not reach Live TV.")
        compare(child("livePanelLine").text, "Elixir keeps trying by itself.")
        var retry = child("livePanelButton")
        compare(retry.text, "Try again")
        verify(page.refreshShown)
        var asked = liveApiClient.sentOf("providers").length
        mouseClick(retry)
        compare(liveApiClient.sentOf("providers").length, asked + 1)
        verify(retry.busy, "busy while the try is out")
    }

    // An answer Elixir could not read: the panel says so, never that the server was not reached,
    // and only the person's "Try again" asks again.
    function test_the_panel_of_an_answer_elixir_could_not_read() {
        open()
        verify(liveApiClient.failLatest("providers", liveApiClient.unknownTo(503)))
        pass()
        compare(page.store.state, "unreachable")
        compare(child("livePanelText").text, "The server answered in a way Elixir doesn't understand.")
        verify(!visibleNow(child("livePanelLine")), "no line: nothing is tried by itself")
        var retry = child("livePanelButton")
        compare(retry.text, "Try again")
        verify(visibleNow(retry))
        verify(page.refreshShown)
        var asked = liveApiClient.sentOf("providers").length
        mouseClick(retry)
        compare(liveApiClient.sentOf("providers").length, asked + 1)
    }

    function test_refresh_is_offered_with_its_label() {
        shown()
        compare(page.refreshLabel, "Refresh Live streams")
        verify(page.refreshShown)
        verify(!page.refreshBusy)
        var asked = liveApiClient.sentOf("providers").length
        page.refreshNow()
        compare(liveApiClient.sentOf("providers").length, asked + 1)
        verify(page.refreshBusy)
        // nothing ready: offered
        init()
        open()
        var night = liveApiClient.sampleTwoProviders()
        night.providers.shift()
        index(night, { catalogs: [], stale: false, partial: true, errors: [
            { code: "LIVE_ACCOUNT_REQUIRED", message: "Connect or reconnect this Live provider account.", retryable: false,
              providerId: ids().nightSports }] })
        compare(page.store.state, "nothingReady")
        verify(page.refreshShown)
        // switched off: offered, and a press reads once
        init()
        open()
        verify(!page.refreshShown, "not while loading")
        liveApiClient.failLatest("providers", liveApiClient.switchedOff())
        pass()
        compare(page.store.state, "off")
        verify(page.refreshShown, "offered when Live TV is switched off")
        asked = liveApiClient.sentOf("providers").length
        page.refreshNow()
        compare(liveApiClient.sentOf("providers").length, asked + 1, "a press in off reads once")
        // no Live TV yet: offered, and a press reads once
        init()
        open()
        index({ providers: [], stale: false, partial: false, errors: [] }, { catalogs: [], stale: false, partial: false, errors: [] })
        compare(page.store.state, "noLive")
        verify(page.refreshShown, "offered when there is no Live TV yet")
        asked = liveApiClient.sentOf("providers").length
        page.refreshNow()
        compare(liveApiClient.sentOf("providers").length, asked + 1, "a press in noLive reads once")
        // not allowed: offered, and a press reads once
        init()
        open()
        liveApiClient.failLatest("providers", liveApiClient.notAllowed())
        pass()
        compare(page.store.state, "notAllowed")
        verify(page.refreshShown, "offered when the person may not see Live TV")
        asked = liveApiClient.sentOf("providers").length
        page.refreshNow()
        compare(liveApiClient.sentOf("providers").length, asked + 1, "a press in notAllowed reads once")
    }

    // Signed out: no Refresh.
    function test_refresh_is_not_offered_signed_out() {
        shown()
        verify(page.refreshShown)
        apiClient.forgetSignIn()
        wait(0)
        compare(page.store.state, "signedOut")
        verify(!page.refreshShown)
    }

    // The panel's "Connect…" opens the add-on's page with the add-on's copy too.
    function test_the_panel_connect_passes_the_addons_copy() {
        shown()
        frame.calls = []
        page.panelAct("connect")
        var one = page.store.addons[0]
        compare(JSON.stringify(frame.calls), JSON.stringify([["openAddon", one.extensionId, one.instanceId]]))
        verify(one.instanceId !== "", "the row carries its copy")
    }

    // ---- the notices ----

    function test_connect_opens_the_addon_page_for_the_owner_only() {
        open()
        index(liveApiClient.sampleTwoProviders(), liveApiClient.sampleCatalogsNeedingAccount())
        answerPage(liveApiClient.samplePage("sports"))
        var notice = child("liveNotice")
        verify(visibleNow(notice))
        compare(notice.kind, "account")
        compare(notice.tone, "orange")
        compare(child("liveNoticeText", notice).text, "Night Sports needs its account.")
        var button = child("liveNoticeButton", notice)
        compare(button.text, "Connect Night Sports…")
        mouseClick(button)
        compare(JSON.stringify(frame.calls), JSON.stringify([["openAddon", ids().nightSportsExtension, ids().nightSportsInstance]]),
                "the add-on and its copy")
        // the add-on choice greys it with its reason
        var select = child("liveAddonSelect")
        compare(select.disabledRows.join(","), "1")
        compare(select.notes[1], "Needs its account connected")
        // someone else: calm, and nothing to press
        init()
        apiClient.homeRole = "member"
        apiClient.capabilities = ["settings_view"]
        open()
        index(liveApiClient.sampleTwoProviders(), liveApiClient.sampleCatalogsNeedingAccount())
        answerPage(liveApiClient.samplePage("sports"))
        compare(child("liveNotice").tone, "calm")
        compare(child("liveNoticeNote").text, "Ask the owner of the server.")
        verify(!visibleNow(child("liveNoticeButton")))
        compare(frame.calls.length, 0)
    }

    function test_open_the_addon_store() {
        open()
        index({ providers: [], stale: false, partial: false, errors: [] }, { catalogs: [], stale: false, partial: false, errors: [] })
        mouseClick(child("livePanelButton"))
        compare(JSON.stringify(frame.calls), JSON.stringify([["openStore", 0]]), "the store, with no filter")
    }

    function test_set_it_up_opens_live_tv_set_up_at_its_vpn_rule() {
        open()
        verify(apiClient.egressAnswer(apiClient.sampleEgress({ enabled: true, ready: false, mode: "require_protected" })) !== undefined)
        index()
        answerPage(liveApiClient.samplePage("sports"))
        var notice = child("liveNotice")
        compare(notice.kind, "vpn")
        compare(notice.tone, "orange")
        compare(child("liveNoticeButton", notice).text, "Set it up")
        mouseClick(child("liveNoticeButton", notice))
        compare(JSON.stringify(frame.calls), JSON.stringify([["openLiveSetup", "protect"]]))
    }

    function test_each_notice_couldnt_reach_and_older_copy() {
        open()
        var two = liveApiClient.sampleTwoProviders()
        two.providers[1].readiness = "ready"
        two.providers[1].disabledReason = ""
        two.providers[1].accountState = "not_required"
        var catalogs = liveApiClient.sampleCatalogs()
        catalogs.partial = true
        catalogs.errors = [{ code: "LIVE_PROVIDER_TIMEOUT", message: "The Live provider did not respond in time.", retryable: true,
                             providerId: ids().nightSports }]
        index(two, catalogs)
        answerPage(liveApiClient.samplePage("sports"))
        compare(child("liveNotice").kind, "unreached")
        compare(child("liveNoticeText").text, "Couldn't reach Night Sports.")
        verify(!visibleNow(child("liveNoticeButton")))
        // the cards name their add-on when two bring Live TV
        compare(child("liveCardTime", cardAt(0)).text, page.store.rowOf(cardAt(0).key).time + "  ·  Local Channels")
        // an older copy
        init()
        open()
        index()
        var stale = liveApiClient.samplePage("sports")
        stale.stale = true
        answerPage(stale)
        compare(child("liveNotice").kind, "stale")
        compare(child("liveNoticeText").text, "This list may be out of date.")
        var refresh = child("liveNoticeButton")
        compare(refresh.text, "Refresh")
        var asked = liveApiClient.sentOf("providers").length
        mouseClick(refresh)
        compare(liveApiClient.sentOf("providers").length, asked + 1)
        verify(refresh.busy)
    }

    // A list that could not be read, and its "Try again" failing again: the panel alone, with one
    // button, and no line that the list may be out of date.
    function listFailsTwiceOnThePage(error) {
        shown()
        verify(page.store.chooseList("news"))
        verify(liveApiClient.failLatest("page", error))
        pass()
        compare(page.panelKind, "listFailed")
        verify(!visibleNow(child("liveNotice")), "the first failure: no notice")
        var retry = child("livePanelButton")
        compare(retry.text, "Try again")
        mouseClick(retry)
        index()
        verify(liveApiClient.failLatest("page", error))
        pass()
        compare(page.panelKind, "listFailed")
        compare(child("livePanelText").text, "Couldn't read this list.")
        verify(visibleNow(child("livePanelButton")))
        verify(!visibleNow(child("liveNotice")), "the second failure: still no notice")
    }
    function test_a_list_failing_twice_in_an_unknown_code_shows_no_notice() {
        listFailsTwiceOnThePage(liveApiClient.unknownTo(500))
    }
    function test_a_list_failing_twice_in_a_known_code_shows_no_notice() {
        listFailsTwiceOnThePage(liveApiClient.unavailable())
    }
    // Then another list chosen that reads well: its cards, with no line left from before.
    function test_a_list_read_well_after_another_failed_shows_no_notice() {
        listFailsTwiceOnThePage(liveApiClient.unknownTo(500))
        verify(page.store.chooseList("movies"))
        answerPage(liveApiClient.samplePage("movies"))
        waitForRendering(page)
        verify(page.store.count > 0)
        verify(!visibleNow(child("livePanelButton")), "no panel")
        verify(!visibleNow(child("liveNotice")), "a list read well: no notice")
    }

    // ---- the Filter panel, the top row and "Show more" ----

    function test_filter_panel_opens_under_its_button_and_escape_closes() {
        shown()
        var button = child("liveFilterButton")
        compare(button.text, "Filter")
        // the top row's on/off filter is not counted on "Filter"
        mouseClick(child("liveToggleFilterSwitch"))
        answerPage(liveApiClient.samplePage("sports", { liveNow: true }))
        verify(page.store.anyFilterSet)
        compare(button.text, "Filter")
        verify(page.filterPanel === null || !page.filterPanel.visible, "built when first pressed")
        mouseClick(button)
        var panel = page.filterPanel
        verify(panel !== null && panel.visible)
        var b = button.mapToItem(null, 0, 0)
        var p = panel.mapToItem(null, 0, 0)
        compare(Math.round(p.x + panel.width), Math.round(b.x + button.width))
        compare(Math.round(p.y), Math.round(b.y + button.height + 8))
        // and is not in the panel
        verify(findChild(panel, "liveFilter:live_now") === null)
        mouseClick(child("liveFilterOption:sport/football", panel), 8, 10)
        verify(page.store.dimmed, "the cards dim until the answer")
        tryVerify(function() { return child("liveGrid").opacity === 0.5 })
        answerPage(liveApiClient.samplePage("sports", { liveNow: true }))
        compare(button.text, "Filter · 1")
        verify(panel.visible, "the panel stays open")
        // Escape closes it and gives the keyboard back to "Filter"
        panel.takeKeyboard()
        keyClick(Qt.Key_Escape)
        verify(!panel.visible)
        verify(button.activeFocus)
        // from the keyboard
        keyClick(Qt.Key_Return)
        verify(panel.visible)
        tryVerify(function() { return panel.activeFocus || findChild(panel, "liveFilterOption:sport/").activeFocus
                                       || panel.Window.window.activeFocusItem !== button })
        keyClick(Qt.Key_Escape)
        verify(!panel.visible)
        verify(button.activeFocus)
        // a press outside closes it
        mouseClick(button)
        verify(panel.visible)
        mouseClick(child("liveScroller"), 200, 600)
        verify(!panel.visible)
    }

    function test_show_more_appends_and_says_a_failure_on_its_row() {
        shown(liveApiClient.sampleLongPage("sports", 0, 6, "next-place-0001"))
        var more = child("liveShowMore")
        verify(visibleNow(more))
        compare(more.text, "Show more")
        var before = cards()
        mouseClick(more)
        verify(more.busy)
        var asked = liveApiClient.lastSent("page")
        compare(asked.cursor, "next-place-0001")
        liveApiClient.failLatest("page", liveApiClient.timedOut(ids().localChannels))
        pass()
        compare(child("liveShowMoreFailure").text, "The add-on didn't answer in time.")
        var again = child("liveShowMoreRetry")
        compare(again.text, "Try again")
        mouseClick(again)
        verify(liveApiClient.answerLatest("page", liveApiClient.sampleLongPage("sports", 6, 6, "")))
        waitForRendering(page)
        compare(page.store.cards.count, 12)
        var after = cards()
        for (var i = 0; i < before.length; ++i) {
            verify(after[i] === before[i], "the cards held stay as they are")
        }
        verify(!visibleNow(more), "no more to show")
    }

    // ---- names ----

    function test_accessible_names_kept_from_the_golden() {
        open()
        compare(child("liveLoading").Accessible.name, liveAccessibilityGolden.indexLoading)
        compare(page.refreshLabel, liveAccessibilityGolden.refresh)
        index()
        var data = liveApiClient.samplePage("sports")
        data.items[0].title = liveAccessibilityGolden.eventCard
        answerPage(data)
        compare(cardAt(0).Accessible.name, liveAccessibilityGolden.eventCard)
        // a list chosen with nothing shown yet: the page's own loading
        // a list chosen with no card shown yet: the page's own loading
        init()
        open()
        index()
        var empty = liveApiClient.samplePage("sports")
        empty.items = []
        answerPage(empty)
        verify(page.store.chooseList("news"))
        var pageLoading = child("livePageLoading")
        verify(visibleNow(pageLoading))
        compare(pageLoading.Accessible.name, liveAccessibilityGolden.pageLoading)
    }

    function test_page_is_found_by_its_place_in_the_stack() {
        shown()
        compare(stack.depth, 2)
        verify(stack.get(1) === page)
        compare(stack.get(1).objectName, "liveView")
        compare(page.pageTitle, "Live TV")
        verify(page.seeThrough)
        verify(page.frame === frame)
    }

    // The frame hands the page its stack alone: the other names the classic page took are not declared.
    function test_page_declares_only_what_the_frame_hands() {
        open()
        compare(page.liveModel, undefined)
        compare(page.client, undefined)
        compare(page.playerController, undefined)
        compare(page.serverBaseUrl, undefined)
    }

    // ---- the keyboard's whole rule ----

    function holder() { return testWindow.activeFocusItem }
    function keyboardInside(item) {
        for (var at = holder(); at !== null && at !== undefined; at = at.parent) {
            if (at === item) {
                return true
            }
        }
        return false
    }

    function test_keyboard_given_before_the_first_answer_goes_to_the_first_card() {
        open()
        page.forceActiveFocus()          // the frame, as Live TV opens
        wait(0)
        wait(0)
        compare(holder(), page, "nothing to hand it to yet: the page holds it")
        index()
        answerPage(liveApiClient.samplePage("sports"))
        var all = cards()
        tryVerify(function() { return all[0].activeFocus }, 1000, "the first card has the keyboard once it comes")
        verify(child("liveCardRing", all[0]).visible)
        keyClick(Qt.Key_Right)
        verify(all[1].activeFocus, "and the arrows move between cards")
    }

    function test_keyboard_goes_to_the_lists_shown_as_a_choice() {
        resize(768, 668)
        open()
        var catalogs = liveApiClient.sampleCatalogs()
        for (var i = 0; i < catalogs.catalogs.length; ++i) {
            catalogs.catalogs[i].name = "A list with a rather long name, number " + (i + 1)
        }
        index(undefined, catalogs)
        var empty = liveApiClient.samplePage("sports")
        empty.items = []
        answerPage(empty)
        compare(page.store.state, "shown")
        var select = child("liveListsSelect")
        tryVerify(function() { return visibleNow(select) }, 1000, "the lists do not fit: a choice")
        page.forceActiveFocus()
        tryVerify(function() { return select.activeFocus }, 1000, "no card: the lists' choice has the keyboard")
    }

    function test_keyboard_comes_back_after_a_programme_opened_with_the_pointer() {
        shown()
        var all = cards()
        mouseClick(all[2], 30, all[2].height - 12)
        settle()
        compare(stack.currentItem.objectName, "programmeStandIn")
        stack.pop()
        settle()
        tryVerify(function() { return all[2].activeFocus }, 1000, "the card that was opened has the keyboard")
        verify(page.activeFocus)
    }

    function test_back_keeps_the_place_of_the_card_opened() {
        resize(768, 668)
        shown(liveApiClient.sampleLongPage("sports", 0, 20, ""))
        var scroller = child("liveScroller")
        tryVerify(function() { return scroller.contentHeight > 2400 })
        cardAt(0).forceActiveFocus()
        scroller.contentY = 2000
        wait(0)
        var all = cards()
        var seen = null
        for (var i = 0; i < all.length && seen === null; ++i) {
            if (topOf(all[i]) >= scroller.contentY + 10 && topOf(all[i]) + all[i].height <= scroller.contentY + scroller.height) {
                seen = all[i]
            }
        }
        verify(seen !== null)
        var y = scroller.contentY
        mouseClick(seen, 30, seen.height - 12)
        settle()
        compare(stack.currentItem.objectName, "programmeStandIn")
        stack.pop()
        settle()
        tryVerify(function() { return seen.activeFocus }, 1000, "Back gives the keyboard to the card opened")
        compare(Math.round(scroller.contentY), Math.round(y), "and the grid stays where it was")
    }

    function test_keyboard_is_not_taken_back_out_of_sight() {
        shown()
        var all = cards()
        all[1].forceActiveFocus()
        stack.push(overMaker, {}, StackView.Immediate)
        settle()
        elsewhere.forceActiveFocus()
        // the frame leaves the place: the page on top is popped and the place hidden at once
        stack.pop(StackView.Immediate)
        stack.visible = false
        wait(0)
        wait(0)
        wait(20)
        verify(elsewhere.activeFocus, "the hidden page took no keyboard")
        // back in sight, given the keyboard by the frame: the card that had it
        stack.visible = true
        page.forceActiveFocus()
        tryVerify(function() { return all[1].activeFocus }, 1000)
    }

    // Another place is shown from the sidebar: the frame hides Live TV's place and the keyboard
    // stays where it was, on a control of the hidden page. No key acts on the page out of sight,
    // and back in sight the control that had the keyboard has it again and works.
    function placeFor() {
        return createTemporaryObject(placeMaker, host)
    }
    // Every key a person might press on the page; each one is sent to the window.
    function pressEveryKey() {
        var keys = [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space, Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down,
                    Qt.Key_Escape]
        for (var i = 0; i < keys.length; ++i) {
            keyClick(keys[i])
        }
        wait(0)
        wait(20)
    }
    function nothingActed(what, sent, depth) {
        compare(liveApiClient.sent.length, sent, what + ": nothing is asked of the Live client")
        compare(stack.depth, depth, what + ": nothing is opened")
        verify(stack.currentItem === page, what + ": the page is still on top")
        compare(JSON.stringify(frame.calls), "[]", what + ": nothing is asked of the frame")
        compare(refused.length, 0)
    }
    function test_no_key_acts_on_the_page_out_of_sight() {
        // a card
        var place = placeFor()
        shown(undefined, place)
        var all = cards()
        all[1].forceActiveFocus()
        var key = all[1].key
        var sent = liveApiClient.sent.length
        var depth = stack.depth
        place.visible = false
        verify(!page.visible)
        pressEveryKey()
        nothingActed("a card", sent, depth)
        compare(page.focusKey, key, "the remembered card did not move")
        compare(page.focusOnPlay, false)
        place.visible = true
        tryVerify(function() { return all[1].activeFocus }, 1000, "back in sight: the card has the keyboard again")
        keyClick(Qt.Key_Return)
        settle()
        compare(stack.currentItem.objectName, "programmeStandIn", "and Return opens it")
        compare(stack.currentItem.card.key, key)

        // a play button
        init()
        place = placeFor()
        shown(undefined, place)
        all = cards()
        all[0].forceActiveFocus()
        keyClick(Qt.Key_Tab)
        var play = child("liveCardPlay", all[0])
        verify(play.activeFocus)
        sent = liveApiClient.sent.length
        depth = stack.depth
        place.visible = false
        pressEveryKey()
        nothingActed("a play button", sent, depth)
        compare(page.focusKey, all[0].key)
        compare(page.focusOnPlay, true)
        place.visible = true
        tryVerify(function() { return play.activeFocus }, 1000, "back in sight: the play button has it again")
        keyClick(Qt.Key_Space)
        verify(liveApiClient.lastSent("item") !== null, "and Space plays")

        // the panel's "Open the add-on store"
        init()
        place = placeFor()
        open(place)
        index({ providers: [], stale: false, partial: false, errors: [] }, { catalogs: [], stale: false, partial: false, errors: [] })
        compare(page.store.state, "noLive")
        var storeButton = child("livePanelButton")
        tryVerify(function() { return storeButton.activeFocus }, 1000)
        sent = liveApiClient.sent.length
        depth = stack.depth
        place.visible = false
        pressEveryKey()
        nothingActed("the panel's button", sent, depth)
        place.visible = true
        tryVerify(function() { return storeButton.activeFocus }, 1000, "back in sight: the panel's button has it again")
        keyClick(Qt.Key_Return)
        compare(JSON.stringify(frame.calls), JSON.stringify([["openStore", 0]]), "and Return opens the store")

        // "Filter", then a control of the open Filter panel
        init()
        place = placeFor()
        shown(undefined, place)
        var button = child("liveFilterButton")
        button.forceActiveFocus()
        sent = liveApiClient.sent.length
        depth = stack.depth
        place.visible = false
        pressEveryKey()
        nothingActed("Filter", sent, depth)
        verify(!page.filterOpen, "the Filter panel did not open out of sight")
        place.visible = true
        tryVerify(function() { return button.activeFocus }, 1000, "back in sight: Filter has it again")
        keyClick(Qt.Key_Return)
        var panel = page.filterPanel
        verify(panel !== null && panel.visible, "and Return opens the panel")
        tryVerify(function() { return page.keyboardIn(panel) }, 1000)
        var held = panel.Window.window.activeFocusItem
        place.visible = false
        pressEveryKey()
        nothingActed("the Filter panel", sent, depth)
        verify(page.filterOpen, "the panel stays open")
        compare(JSON.stringify(page.store.filters), "{}", "no filter was set")
        place.visible = true
        tryVerify(function() { return panel.Window.window.activeFocusItem === held }, 1000,
                  "back in sight: the panel's control has it again")

        // "Show more"
        init()
        place = placeFor()
        shown(liveApiClient.sampleLongPage("sports", 0, 6, "next-place-0001"), place)
        var more = child("liveShowMore")
        more.forceActiveFocus()
        sent = liveApiClient.sent.length
        depth = stack.depth
        place.visible = false
        pressEveryKey()
        nothingActed("Show more", sent, depth)
        place.visible = true
        tryVerify(function() { return more.activeFocus }, 1000, "back in sight: Show more has it again")
        keyClick(Qt.Key_Space)
        compare(liveApiClient.sent.length, sent + 1, "and Space asks for more")
    }

    function test_a_hidden_holder_hands_the_keyboard_on() {
        // the panel's "Try again", once the list has come
        open()
        liveApiClient.failLatest("providers", liveApiClient.unavailable())
        pass()
        var retry = child("livePanelButton")
        retry.forceActiveFocus()
        keyClick(Qt.Key_Return)
        index()
        answerPage(liveApiClient.samplePage("sports"))
        tryVerify(function() { return cardAt(0).activeFocus }, 1000, "the panel went: the first card")

        // "Show more", once the last page has come: the last card
        init()
        shown(liveApiClient.sampleLongPage("sports", 0, 6, "next-place-0001"))
        var more = child("liveShowMore")
        more.forceActiveFocus()
        keyClick(Qt.Key_Space)
        verify(liveApiClient.answerLatest("page", liveApiClient.sampleLongPage("sports", 6, 6, "")))
        waitForRendering(page)
        compare(page.store.cards.count, 12)
        tryVerify(function() { return cardAt(11).activeFocus }, 1000, "\"Show more\" went: the last card")

        // its "Try again", busy and then gone
        init()
        shown(liveApiClient.sampleLongPage("sports", 0, 6, "next-place-0001"))
        mouseClick(child("liveShowMore"))
        liveApiClient.failLatest("page", liveApiClient.timedOut(ids().localChannels))
        pass()
        var again = child("liveShowMoreRetry")
        again.forceActiveFocus()
        keyClick(Qt.Key_Return)
        tryVerify(function() { return child("liveShowMore").activeFocus }, 1000, "while it reads: \"Show more\"")
        verify(liveApiClient.answerLatest("page", liveApiClient.sampleLongPage("sports", 6, 6, "")))
        waitForRendering(page)
        tryVerify(function() { return cardAt(11).activeFocus }, 1000, "then the last card")

        // the notice's button, once the notice has gone
        init()
        open()
        index()
        var stale = liveApiClient.samplePage("sports")
        stale.stale = true
        answerPage(stale)
        var refresh = child("liveNoticeButton")
        refresh.forceActiveFocus()
        keyClick(Qt.Key_Return)
        index()
        answerPage(liveApiClient.samplePage("sports"))
        verify(!visibleNow(child("liveNotice")))
        tryVerify(function() { return cardAt(0).activeFocus }, 1000, "the notice went: the first card")
    }

    function test_filter_panel_keeps_the_keyboard_and_shields_the_cards() {
        shown()
        var button = child("liveFilterButton")
        button.forceActiveFocus()
        keyClick(Qt.Key_Return)
        var panel = page.filterPanel
        verify(panel !== null && panel.visible)
        tryVerify(function() { return keyboardInside(panel) })
        // Tab and Shift+Tab go round inside the panel
        for (var i = 0; i < 9; ++i) {
            keyClick(Qt.Key_Tab)
            verify(keyboardInside(panel), "Tab " + (i + 1) + " stays in the panel")
        }
        for (i = 0; i < 9; ++i) {
            keyClick(Qt.Key_Tab, Qt.ShiftModifier)
            verify(keyboardInside(panel), "Shift+Tab " + (i + 1) + " stays in the panel")
        }
        keyClick(Qt.Key_Escape)
        verify(!panel.visible)
        // opened with the pointer while a card has the keyboard: the panel takes the keyboard, so
        // Return and Space reach nothing under it
        var all = cards()
        all[0].forceActiveFocus()
        mouseClick(button)
        verify(panel.visible)
        verify(keyboardInside(panel), "opened by the pointer, the panel has the keyboard")
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Space)
        compare(stack.currentItem, page, "nothing opens under the panel")
        verify(panel.visible)
        keyClick(Qt.Key_Tab)
        verify(keyboardInside(panel), "Tab from under the panel goes into it")
        mouseClick(child("liveScroller"), 200, 600)
        verify(!panel.visible)
        // a play pressed before the panel opened: the player opens and the panel closes
        mouseMove(all[0], 100, 60)
        mouseClick(child("liveCardPlay", all[0]))
        mouseClick(button)
        verify(panel.visible)
        verify(liveApiClient.answerLatest("item", liveApiClient.sampleItem("Harbor City FC vs Northgate United")))
        settle()
        compare(stack.currentItem.objectName, "playerStandIn")
        verify(!page.filterOpen, "the panel closed as the player opened")
    }

    // The Sports list with every kind of filter: the top row holds the first search ("q") and the
    // first on/off filter; the panel holds a choice, a second search and a day.
    function catalogsWithEveryKind() {
        var catalogs = liveApiClient.sampleCatalogs()
        catalogs.catalogs[0].filters = [
            { id: "q", label: "Search sports", type: "search", required: false, "default": null, options: [] },
            { id: "sport", label: "Sport", type: "single_select", required: false, "default": null, options: [
                { value: "football", label: "Football" }, { value: "tennis", label: "Tennis" }] },
            { id: "live_now", label: "Live now", type: "toggle", required: false, "default": false, options: [] },
            { id: "words", label: "Words in the title", type: "search", required: false, "default": null, options: [] },
            { id: "day", label: "Day", type: "date", required: false, "default": null, options: [] }
        ]
        return catalogs
    }
    function shownWithEveryKind() {
        open()
        index(undefined, catalogsWithEveryKind())
        answerPage(liveApiClient.samplePage("sports"))
        compare(page.store.state, "shown")
        waitForRendering(page)
    }

    // The panel's own Shortcuts for Tab and Shift+Tab, switched off: so it is on a machine where a
    // text field is handed Tab as a key press before any Shortcut can take it. Each key then
    // reaches the control that holds the keyboard, and only that control can keep it in the panel.
    function switchOffPanelShortcuts(panel) {
        var off = 0
        for (var i = 0; i < panel.data.length; ++i) {
            var one = panel.data[i]
            if (one !== null && one.portableText !== undefined && one.autoRepeat !== undefined) {
                one.enabled = false
                off += 1
            }
        }
        compare(off, 2, "the panel's two Shortcuts, for Tab and for Shift+Tab")
    }
    function tabRoundFromAField(panel, search) {
        var words = child("liveFilterField:words", panel)
        var day = child("liveFilterField:day", panel)
        // in the panel's round, the day field comes after the words field
        words.takeFocus()
        verify(words.focused)
        keyClick(Qt.Key_Tab)
        verify(day.focused, "Tab in the words field goes to the next control of the panel, the day field")
        keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
        verify(words.focused, "Shift+Tab in the day field goes back to the words field")
        day.takeFocus()
        for (var i = 0; i < 8; ++i) {
            keyClick(Qt.Key_Tab)
            verify(keyboardInside(panel), "Tab " + (i + 1) + " from the day field stays in the panel")
            verify(!search.focused, "and never reaches the top row's search")
        }
        words.takeFocus()
        for (i = 0; i < 2; ++i) {
            keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
            verify(keyboardInside(panel), "Shift+Tab " + (i + 1) + " from the words field stays in the panel")
            verify(!search.focused, "and never reaches the top row's search")
        }
        verify(page.filterOpen, "the panel stays open")
    }

    // Tab and Shift+Tab pressed in a text field of the open panel go round the panel's controls, as
    // from any other control of it, and never reach the top row's search field beside it: with the
    // panel's Shortcuts taking the key, and with the key handed to the control itself.
    function test_tab_in_a_filter_field_stays_in_the_panel() {
        shownWithEveryKind()
        var search = child("liveSearch")
        verify(visibleNow(search), "a text field outside the panel, in the same window")
        var button = child("liveFilterButton")
        button.forceActiveFocus()
        keyClick(Qt.Key_Return)
        var panel = page.filterPanel
        verify(panel !== null && panel.visible)
        tryVerify(function() { return keyboardInside(panel) })
        tabRoundFromAField(panel, search)
        // the key handed to the control that holds the keyboard
        switchOffPanelShortcuts(panel)
        tabRoundFromAField(panel, search)
    }

    // While the panel is open its right edge stays on the right edge of "Filter", also when "Filter"
    // grows to show the count and shrinks again after "Clear filters", and when the window narrows.
    function test_filter_panel_follows_its_button() {
        shown()
        var button = child("liveFilterButton")
        mouseClick(button)
        var panel = page.filterPanel
        verify(panel !== null && panel.visible)
        function edgesMeet(what) {
            var b = button.mapToItem(page, button.width, 0).x
            var p = panel.mapToItem(page, panel.width, 0).x
            verify(Math.abs(b - p) <= 1, what + ": the panel's right edge " + p + " on the button's " + b)
        }
        edgesMeet("opened")
        var before = button.width
        mouseClick(child("liveFilterOption:sport/football", panel), 8, 10)
        answerPage(liveApiClient.samplePage("sports"))
        compare(button.text, "Filter · 1")
        verify(button.width > before, "the count makes the button wider")
        waitForRendering(page)
        edgesMeet("with the count")
        mouseClick(child("liveClearFilters", panel))
        answerPage(liveApiClient.samplePage("sports"))
        compare(button.text, "Filter")
        waitForRendering(page)
        edgesMeet("after Clear filters")
        resize(1000, 848)
        waitForRendering(page)
        verify(panel.visible)
        edgesMeet("in a narrower window")
    }

    // ---- the pictures ----

    function test_card_pictures_share_one_rounded_mask() {
        shown()
        var all = cards()
        var mask = null
        for (var i = 0; i < all.length; ++i) {
            var picture = child("liveCardPicture", all[i])
            var art = null
            for (var j = 0; j < picture.children.length && art === null; ++j) {
                if (picture.children[j].mask !== undefined) {
                    art = picture.children[j]
                }
            }
            verify(art !== null, "the card's picture")
            verify(art.mask !== null, "is cut to the card's rounded corners")
            if (mask === null) {
                mask = art.mask
            }
            verify(art.mask === mask, "by one mask shared by every card")
        }
        compare(mask.width, all[0].width)
        compare(mask.height, Math.round(all[0].width * 9 / 16))
    }

    // ---- words that are never left out ----

    function test_still_loading_for_a_list_being_read() {
        open()
        index()
        var empty = liveApiClient.samplePage("sports")
        empty.items = []
        answerPage(empty)
        verify(page.store.chooseList("news"))
        verify(visibleNow(child("livePageLoading")))
        verify(!visibleNow(child("liveStillLoadingText")))
        var timer = child("liveStillLoading")
        verify(timer.running, "the clock of five seconds runs for a list being read")
        timer.triggered()
        verify(visibleNow(child("liveStillLoadingText")), "\"Still loading…\" after five seconds")
        answerPage(liveApiClient.samplePage("news"))
        verify(!visibleNow(child("liveStillLoadingText")))
    }

    function test_show_more_failure_wraps_and_is_never_cut() {
        resize(636, 668)            // the page's room in a window 868 wide
        shown(liveApiClient.sampleLongPage("sports", 0, 6, "next-place-0001"))
        child("liveShowMore").forceActiveFocus()
        keyClick(Qt.Key_Space)
        liveApiClient.failLatest("page", liveApiClient.serverError("LIVE_DESTINATION_RULE_CONFLICT",
                                                                   "The destination rules changed.", true, { status: 409 }))
        pass()
        var failure = child("liveShowMoreFailure")
        verify(visibleNow(failure))
        verify(failure.text.length > 0)
        verify(!failure.truncated, "the whole failure is read")
        verify(failure.lineCount <= 2)
        verify(failure.width <= child("liveGrid").width)
    }

    // ---- the line's button, the pictures under a page, the add-on menu, the on/off filter ----

    // The one add-on needs its account and nothing can be shown: the line alone, and the keyboard
    // the frame gave before the answer goes to the line's button.
    function test_keyboard_goes_to_the_notice_button_when_it_is_all_there_is() {
        open()
        page.forceActiveFocus()          // the frame, as Live TV opens
        index()
        liveApiClient.failLatest("page", liveApiClient.accountRequired(ids().localChannels))
        pass()
        compare(page.store.state, "nothingReady")
        compare(page.store.notice.kind, "account")
        var button = child("liveNoticeButton")
        verify(visibleNow(button))
        tryVerify(function() { return button.activeFocus }, 1000, "the notice's button has the keyboard: " + holder())
        keyClick(Qt.Key_Return)
        compare(JSON.stringify(frame.calls), JSON.stringify([["openAddon", ids().localChannelsExtension, ids().localChannelsInstance]]),
                "the add-on and its copy")
    }

    // A card keeps its picture while the page is covered and uncovered: the player covers the
    // whole window, so the frame widens the page under it, and gives it its width back at Back.
    // Neither that, nor the programme's read before playing, nor the programme's page asks any
    // card's picture again.
    function test_cards_keep_their_pictures_under_the_player_and_back() {
        shown()
        var all = cards()
        var arts = []
        var changes = []
        function artOf(card) {
            var picture = child("liveCardPicture", card)
            for (var j = 0; j < picture.children.length; ++j) {
                if (picture.children[j].decodeWidth !== undefined) {
                    return picture.children[j]
                }
            }
            return null
        }
        for (var i = 0; i < all.length; ++i) {
            var art = artOf(all[i])
            verify(art !== null)
            arts.push(art)
            ;(function(at, one) {
                one.sourceChanged.connect(function() { changes.push("source of card " + at) })
                one.decodeWidthChanged.connect(function() { changes.push("size asked of card " + at + ": " + one.decodeWidth) })
            })(i, art)
        }
        var narrow = testWindow.width
        // the programme read before playing, and the player over the whole window
        mouseMove(all[0], 100, 60)
        mouseClick(child("liveCardPlay", all[0]))
        verify(liveApiClient.answerLatest("item", liveApiClient.sampleItem("Harbor City FC vs Northgate United")))
        settle()
        compare(stack.currentItem.objectName, "playerStandIn")
        testWindow.width = narrow + 232
        waitForRendering(stack)
        // Back: the frame gives the page its room again
        testWindow.width = narrow
        stack.pop()
        settle()
        waitForRendering(page)
        // the programme's page, and Back
        mouseClick(all[2], 30, all[2].height - 12)
        settle()
        stack.pop()
        settle()
        compare(changes.join("; "), "", "no card's picture was asked again")
    }

    // A press on a greyed add-on leaves the menu open and chooses nothing; the menu closed with
    // nothing chosen gives the keyboard to the add-on choice, never to a card.
    function test_a_greyed_addon_row_does_nothing_and_the_keyboard_goes_back_to_the_choice() {
        open()
        index(liveApiClient.sampleTwoProviders(), liveApiClient.sampleCatalogsNeedingAccount())
        answerPage(liveApiClient.samplePage("sports"))
        var select = child("liveAddonSelect")
        compare(select.disabledRows.join(","), "1")
        var chosen = page.store.addonId
        mouseClick(select)
        tryVerify(function() { return select.open })
        var panel = findChild(select.Overlay.overlay, "selectPanel")
        verify(panel !== null)
        tryCompare(panel, "opacity", 1)
        var rows = []
        for (var i = 0; i < 2; ++i) {
            var found = null
            var count = 0
            ;(function walk(item) {
                for (var k = 0; k < item.children.length; ++k) {
                    var c = item.children[k]
                    if (c.objectName === "menuOption") {
                        if (count === i) found = c
                        count += 1
                    }
                    walk(c)
                }
            })(panel)
            rows.push(found)
        }
        verify(rows[1] !== null && rows[1].off, "the second row is greyed")
        mouseClick(rows[1])
        wait(50)
        verify(select.open, "a press on a greyed row leaves the menu open")
        compare(page.store.addonId, chosen, "and chooses nothing")
        // closed by a press beside it
        mouseClick(page, page.width - 20, page.height - 20)
        tryVerify(function() { return !select.menuShowing })
        wait(0)
        wait(0)
        compare(page.store.addonId, chosen)
        tryVerify(function() { return select.activeFocus }, 1000, "the choice has the keyboard: " + holder())
        for (i = 0; i < page.store.cards.count; ++i) {
            verify(!cardAt(i).activeFocus, "no card has it")
        }
    }

    // A press on the words of the on/off filter, or anywhere on it, asks once, on the page too.
    function test_the_on_off_filter_takes_a_press_on_its_words() {
        shown()
        var toggle = child("liveToggleFilter")
        var knob = child("liveToggleFilterSwitch")
        mouseClick(toggle, toggle.width * 0.25, toggle.height / 2)
        compare(page.store.filters.live_now, true, "a press on the words asks for it")
        answerPage(liveApiClient.samplePage("sports"))
        mouseClick(toggle, toggle.width / 2, toggle.height / 2)
        compare(page.store.filters.live_now, undefined, "a press at its middle asks again")
        answerPage(liveApiClient.samplePage("sports"))
        mouseClick(knob)
        compare(page.store.filters.live_now, true, "and on the switch")
    }
}
