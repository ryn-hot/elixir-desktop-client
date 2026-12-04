import QtQuick
import QtQuick.Window
import QtTest
import "../../src/qml/glasshouse/live" as Live
import "support" as Support

// The store behind one programme's page, alone, on the stand-in Live client (which answers
// nothing until told, seals every key anew at each answer, and hands out lists that are not
// arrays) and the stand-in account client: the read under its own number and generation, what
// is kept on show while it reads again, "Watch" reading again when the read is old, the fresher
// key of Live TV's list tried before "This has moved on.", the add-on's account, the sign-in
// changing under the page, and what is handed to the player. Every timer is triggered by hand.
TestCase {
    id: testCase
    name: "GlasshouseProgrammeStore"
    when: windowShown

    // Fresh stand-ins for each test; the store finds them by these names, as it finds the app's.
    property var apiClient: null
    property var liveApiClient: null
    property var store: null
    property var openedLog: []
    property var refusals: []
    property double clock: Date.parse("2026-12-02T18:00:00Z")
    readonly property double start: 1099511627776
    readonly property string rally: "Coast Road Rally, Stage 6"

    Component { id: accountMaker; Support.LiveAccountClient {} }
    Component { id: liveMaker; Support.LiveBrowseStandIn {} }
    Component { id: storeMaker; Live.ProgrammeStore {} }
    // What Live TV's list offers a programme's page: the fresher key of a card, by its key.
    Component {
        id: listMaker
        QtObject {
            property var fresh: null
            property var asked: []
            // Live TV's add-ons, as its store holds them.
            property var addons: []
            function freshKeyOf(key) {
                asked = asked.concat([key])
                return fresh
            }
        }
    }

    Live.LiveText { id: words }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    function init() {
        clock = Date.parse("2026-12-02T18:00:00Z")
        openedLog = []
        refusals = []
        apiClient = createTemporaryObject(accountMaker, testCase)
        liveApiClient = createTemporaryObject(liveMaker, testCase)
        liveApiClient.now = clock
        liveApiClient.failWith = function(message) { testCase.refusals.push(message) }
        liveApiClient.account = apiClient
    }
    function cleanup() {
        store = null
        compare(refusals.length, 0, "every read starts at the client's own first generation")
    }

    // ---- helpers ----

    function ids() { return liveApiClient.ids }
    // A card of Live TV's list as its store copies it: plain values, times in milliseconds.
    function cardOf(which) {
        var it = liveApiClient.sampleItem(which).item
        return {
            key: words.likenessOf(it), providerId: it.providerId, itemKey: it.itemKey, itemType: it.itemType,
            title: it.title, subtitle: it.subtitle, status: it.status, stateWord: words.stateWord(it.status),
            startsAt: it.startsAt, endsAt: it.endsAt, time: "", progress: -1,
            picture: "http://192.168.1.20:44301" + it.background.url, pictureAt: clock,
            badges: it.badges.slice(), addonName: "", canPlay: it.status === "live", playBusy: false
        }
    }
    // The add-on's copy from Live TV's list.
    function addonCopy(changes) {
        var p = liveApiClient.sampleProviders().providers[0]
        var out = { providerId: p.providerId, instanceId: p.instanceId, extensionId: p.extensionId, name: p.name,
                    accountState: p.accountState, needsAccount: false, reconnect: false }
        for (var name in changes) {
            out[name] = changes[name]
        }
        return out
    }
    function open(options) {
        var o = options || {}
        var c = o.card !== undefined ? o.card : cardOf(o.which === undefined ? rally : o.which)
        // The page opened before has gone, as a page goes.
        if (store !== null) {
            store.cancel()
        }
        store =createTemporaryObject(storeMaker, host, {
            providerId: c.providerId, itemKey: c.itemKey, card: c,
            addon: o.addon !== undefined ? o.addon : addonCopy(),
            listStore: o.listStore !== undefined ? o.listStore : null
        })
        store.now = function() { return testCase.clock }
        store.opened.connect(function(kind, handOver) { testCase.openedLog.push({ kind: kind, handOver: handOver }) })
        store.active = o.active === undefined ? true : o.active
        store.start(o.given)
        return store
    }
    function itemsSent() { return liveApiClient.sentOf("item").length }
    function answer(data) {
        var id = liveApiClient.lastSent("item").id
        verify(liveApiClient.answer(id, data === undefined ? liveApiClient.sampleItem(rally) : data))
        return liveApiClient.handed(id)
    }
    function failWith(error) {
        verify(liveApiClient.failLatest("item", error))
        liveApiClient.turn()
    }
    function shown(options) {
        open(options)
        var handed = answer(options && options.data !== undefined ? options.data : undefined)
        compare(store.state, "shown")
        return handed
    }
    function keysOf(map) { return Object.keys(map).sort().join(",") }

    // ---- the read ----

    function test_reads_once_on_opening_unless_given() {
        var card = cardOf(rally)
        open({ card: card })
        compare(itemsSent(), 1)
        var sent = liveApiClient.lastSent("item")
        compare(sent.providerId, ids().localChannels)
        compare(sent.itemKey, card.itemKey)
        compare(store.state, "loading")
        verify(store.reading)
        // What the card knew shows at once, "Watch" waiting for the read.
        compare(store.title, rally)
        compare(store.slot, "watch")
        var handed = answer()
        compare(store.state, "shown")
        verify(!store.reading)
        compare(store.itemKey, handed.item.itemKey, "the newest sealed key is the one kept")
        compare(store.pictures.length, 2)
        compare(store.pictures[0].label, "Main feed")
        compare(store.pictures[0].key, handed.streams[0].streamOptionKey)
        compare(itemsSent(), 1)

        // Live TV's play button read it already: taken as the answer, nothing asked.
        open({ given: { data: liveApiClient.foreign(liveApiClient.sampleItem(rally)) } })
        compare(itemsSent(), 1)
        compare(store.state, "shown")
        compare(store.pictures.length, 2)
        compare(store.slot, "watch")

        // Its read failed: taken as the failure, nothing asked.
        open({ given: { error: liveApiClient.foreign(liveApiClient.failureMap(liveApiClient.itemGone(ids().localChannels))) } })
        compare(itemsSent(), 1)
        compare(store.state, "failed")
        compare(store.failure.code, "LIVE_ITEM_NOT_FOUND")
        compare(store.slot, "line")
        compare(store.line.text, "Couldn't read this programme.")
        compare(store.line.note, "This programme isn't there any more.")
        compare(store.line.button, "")
    }

    function test_reads_use_generations_from_the_start() {
        open()
        compare(liveApiClient.lastSent("item").generation, start)
        compare(store.generation, start)
        liveApiClient.changeContext()
        compare(store.generation, start + 1, "a new context raises it by one")
    }

    function test_an_answer_counts_only_by_its_number_and_generation() {
        open()
        var sent = liveApiClient.lastSent("item")
        var data = liveApiClient.foreign(liveApiClient.sampleItem(rally))
        liveApiClient.browseAnswered(sent.id + 100, sent.generation, "item", data)
        compare(store.state, "loading", "another number is not this store's")
        liveApiClient.browseAnswered(sent.id, sent.generation + 1, "item", data)
        compare(store.state, "loading", "another generation is not this read's")
        liveApiClient.requestFailed(sent.id + 100, sent.generation, "/api/v1/live/items", liveApiClient.foreign(liveApiClient.unavailable()))
        compare(store.state, "loading")
        verify(store.reading)
        answer()
        compare(store.state, "shown")
    }

    function test_keeps_what_it_shows_while_reading_again() {
        shown()
        var picture = store.picture
        verify(picture !== "")
        var keys = store.pictures.map(function(one) { return one.key })
        verify(store.readAgain())
        verify(store.reading)
        compare(store.state, "shown")
        compare(store.title, rally)
        compare(store.slot, "watch")
        compare(store.pictures.map(function(one) { return one.key }), keys)
        verify(store.canWatch)

        var data = liveApiClient.sampleItem(rally)
        data.item.title = "Coast Road Rally, Stage 7"
        answer(data)
        compare(store.title, "Coast Road Rally, Stage 7")
        compare(store.picture, picture, "the picture's address is kept while the programme stays")

        // A read again that fails keeps what is shown, and says so where "Watch" was.
        verify(store.readAgain())
        failWith(liveApiClient.unavailable())
        compare(store.state, "shown")
        compare(store.title, "Coast Road Rally, Stage 7")
        compare(store.pictures.length, 2)
        compare(store.slot, "line")
        compare(store.line.text, "Couldn't read this programme.")
        compare(store.line.button, "Try again")
        compare(store.line.action, "check")
        verify(!store.canWatch)
        verify(store.readAgain())
        answer()
        compare(store.slot, "watch")
        compare(store.failure.code, undefined)
    }

    // ---- "Watch" ----

    function test_watch_reads_again_after_ten_minutes() {
        shown()
        verify(store.watch(store.pictures[0].key))
        compare(openedLog.length, 1, "a fresh read plays at once")
        compare(openedLog[0].kind, "player")
        compare(itemsSent(), 1)

        clock += 600000
        verify(store.watch(store.pictures[0].key))
        compare(openedLog.length, 2, "ten minutes is not older than ten minutes")
        compare(itemsSent(), 1)

        clock += 1000
        var key = store.pictures[0].key
        verify(store.watch(key))
        compare(openedLog.length, 2)
        compare(itemsSent(), 2)
        compare(store.watchBusy, key)
        verify(!store.watch(key), "one press at a time")
        var handed = answer()
        compare(store.watchBusy, "")
        compare(openedLog.length, 3)
        compare(openedLog[2].handOver.streamOptionKey, handed.streams[0].streamOptionKey, "the new seal of the same picture")
        compare(openedLog[2].handOver.itemKey, handed.item.itemKey)
    }

    // "Watch" opens the player only while the page is in sight, by either road.
    function test_watch_opens_nothing_out_of_sight() {
        shown()
        store.active = false
        verify(!store.watch(store.pictures[0].key), "a fresh read out of sight")
        compare(openedLog.length, 0)
        compare(itemsSent(), 1)

        store.active = true
        clock += 660000
        verify(store.watch(store.pictures[0].key))
        compare(itemsSent(), 2)
        store.active = false
        answer()
        compare(openedLog.length, 0, "the read's answer came out of sight")
        compare(store.watchBusy, "")
    }

    function test_watch_plays_the_picture_at_the_same_place_after_a_read() {
        shown()
        clock += 660000
        verify(store.watch(store.pictures[1].key))
        var handed = answer()
        compare(openedLog.length, 1)
        compare(openedLog[0].handOver.streamOptionKey, handed.streams[1].streamOptionKey, "Backup feed again")

        clock += 660000
        verify(store.watch(store.pictures[1].key))
        var data = liveApiClient.sampleItem(rally)
        data.streams[1].label = "Spare feed"
        handed = answer(data)
        compare(openedLog.length, 2)
        compare(openedLog[1].handOver.streamOptionKey, handed.streams[0].streamOptionKey, "another picture there: the first")

        clock += 660000
        verify(store.watch(store.pictures[0].key))
        data = liveApiClient.sampleItem(rally)
        data.streams = []
        answer(data)
        compare(openedLog.length, 2, "nothing to play any more: no player")
        compare(store.watchBusy, "")
        compare(store.slot, "line")
        compare(store.line.text, "This can't play right now")
    }

    function test_watch_hands_the_player_its_names() {
        var card = cardOf(rally)
        var handed = shown({ card: card })
        verify(store.watch(store.pictures[0].key))
        var h = openedLog[0].handOver
        compare(keysOf(h), "itemKey,listedEnd,programme,provider,providerId,streamOptionKey,title")
        compare(h.providerId, ids().localChannels)
        compare(h.itemKey, handed.item.itemKey)
        compare(h.title, rally)
        compare(typeof h.listedEnd, "number")
        compare(h.listedEnd, handed.item.endsAt.getTime())
        compare(keysOf(h.provider), "accountState,extensionId,instanceId,name,providerId")
        compare(h.provider.instanceId, ids().localChannelsInstance)
        compare(h.provider.extensionId, ids().localChannelsExtension)
        compare(h.programme.key, card.key)

        // No listed end: null, never NaN.
        var data = liveApiClient.sampleItem(rally)
        delete data.item.endsAt
        data.item.title = ""
        shown({ data: data })
        verify(store.watch(store.pictures[0].key))
        compare(openedLog[1].handOver.listedEnd, null)
        compare(openedLog[1].handOver.title, "Untitled")
    }

    // ---- "This has moved on." ----

    function test_moved_on_after_trying_a_fresher_key() {
        var list = createTemporaryObject(listMaker, testCase)
        list.fresh = { itemKey: "standin-item-fresher-key-0001", providerId: ids().localChannels }
        var card = cardOf(rally)
        open({ card: card, listStore: list })
        failWith(liveApiClient.runOut())
        compare(list.asked, [card.key], "Live TV's list is asked by the card's key")
        compare(itemsSent(), 2, "read once more with the fresher key")
        compare(liveApiClient.lastSent("item").itemKey, "standin-item-fresher-key-0001")
        verify(store.state !== "movedOn")
        failWith(liveApiClient.runOut())
        compare(store.state, "movedOn")
        compare(itemsSent(), 2, "only once")
        verify(!store.readAgain())
        compare(store.slot, "")

        // The fresher key works.
        open({ card: card, listStore: list })
        failWith(liveApiClient.runOut())
        answer()
        compare(store.state, "shown")

        // Live TV's list holds nothing fresher.
        list.fresh = null
        var before = itemsSent()
        open({ card: card, listStore: list })
        failWith(liveApiClient.runOut())
        compare(store.state, "movedOn")
        compare(itemsSent(), before + 1)

        // Opened by the player: no list to ask.
        before = itemsSent()
        open({ card: card, listStore: null })
        failWith(liveApiClient.runOut())
        compare(store.state, "movedOn")
        compare(itemsSent(), before + 1)
    }

    // Live TV's list reads only while its page is in sight, so once this store has taken an answer
    // of its own, the list's key is older than the one held: it is not tried.
    function test_no_fresher_key_after_an_answer_of_its_own() {
        var list = createTemporaryObject(listMaker, testCase)
        var card = cardOf(rally)
        list.fresh = { itemKey: card.itemKey, providerId: ids().localChannels }
        open({ card: card, listStore: list })
        answer()
        verify(store.readAgain())
        failWith(liveApiClient.runOut())
        compare(itemsSent(), 2, "no read with the list's older key")
        compare(list.asked, [])
        compare(store.state, "movedOn")

        // Live TV's play button handed its answer over: that answer holds the newest key too.
        var before = itemsSent()
        open({ card: card, listStore: list, given: { data: liveApiClient.foreign(liveApiClient.sampleItem(rally)) } })
        verify(store.readAgain())
        failWith(liveApiClient.runOut())
        compare(itemsSent(), before + 1)
        compare(store.state, "movedOn")
    }

    function test_given_run_out_tries_the_fresher_key_too() {
        var list = createTemporaryObject(listMaker, testCase)
        list.fresh = { itemKey: "standin-item-fresher-key-0002", providerId: ids().localChannels }
        open({ listStore: list, given: { error: liveApiClient.foreign(liveApiClient.failureMap(liveApiClient.runOut())) } })
        compare(itemsSent(), 1)
        compare(liveApiClient.lastSent("item").itemKey, "standin-item-fresher-key-0002")
        answer()
        compare(store.state, "shown")
    }

    // ---- the add-on's account ----

    function test_account_line_and_reading_again_after_set_up() {
        open()
        failWith(liveApiClient.accountRequired(ids().localChannels))
        compare(store.state, "failed")
        verify(store.needsAccount)
        compare(store.slot, "line")
        compare(store.line.tone, "orange")
        compare(store.line.text, "Local Channels needs its account.")
        compare(store.line.button, "Connect Local Channels…")
        compare(store.line.action, "connect")

        apiClient.homeRole = "member"
        apiClient.sessionStateChanged()
        verify(!store.isOwner)
        compare(store.line.tone, "calm")
        compare(store.line.note, "Ask the owner of the server.")
        compare(store.line.button, "")
        apiClient.homeRole = "owner"
        apiClient.sessionStateChanged()

        apiClient.extensionAccountSetupCompleted(ids().nightSportsExtension, ids().nightSportsInstance, "setup-1")
        compare(itemsSent(), 1, "another add-on's set-up changes nothing")
        apiClient.extensionAccountSetupCompleted(ids().localChannelsExtension, ids().localChannelsInstance, "setup-2")
        compare(itemsSent(), 2, "its own reads again at once")
        answer()
        verify(!store.needsAccount)
        compare(store.slot, "watch")

        // Out of sight: read when it comes back into sight.
        open()
        failWith(liveApiClient.accountRequired(ids().localChannels))
        store.active = false
        var before = itemsSent()
        apiClient.extensionAccountSetupCompleted(ids().localChannelsExtension, ids().localChannelsInstance, "setup-3")
        compare(itemsSent(), before)
        store.active = true
        compare(itemsSent(), before + 1)
        store.active = false
        store.active = true
        compare(itemsSent(), before + 1, "once")
    }

    // Live TV's mark holds for the answer its play button handed over; the server refuses a read
    // of the programme while the account is wanted, so an answer to the page's own read ends it.
    function test_an_addon_marked_by_live_tv_keeps_its_line_until_its_own_answer() {
        open({ addon: addonCopy({ needsAccount: true, accountState: "connected", reconnect: true }),
               given: { data: liveApiClient.foreign(liveApiClient.sampleItem(rally)) } })
        compare(store.state, "shown")
        verify(store.needsAccount)
        compare(store.slot, "line")
        compare(store.line.button, "Reconnect Local Channels…")
        verify(!store.watch(store.pictures[0].key))
        verify(store.readAgain())
        answer()
        verify(!store.needsAccount, "an answer to its own read says the account is not wanted now")
        compare(store.slot, "watch")
        verify(store.canWatch)

        // The same when the page reads on opening.
        open({ addon: addonCopy({ needsAccount: true, accountState: "connected", reconnect: true }) })
        verify(store.needsAccount)
        compare(store.slot, "line")
        answer()
        verify(!store.needsAccount)
        compare(store.slot, "watch")
    }

    // After the account was set up, a read that fails another way says so, with "Try again".
    function test_a_failure_after_the_set_up_is_said_as_it_is() {
        open()
        failWith(liveApiClient.accountRequired(ids().localChannels))
        verify(store.needsAccount)
        apiClient.extensionAccountSetupCompleted(ids().localChannelsExtension, ids().localChannelsInstance, "setup-8")
        compare(itemsSent(), 2)
        failWith(liveApiClient.noAnswer())
        verify(!store.needsAccount)
        compare(store.lineKind, "failed")
        compare(store.line.text, "Couldn't read this programme.")
        compare(store.line.button, "Try again")
        compare(store.line.action, "check")
        verify(store.readAgain())
        answer()
        compare(store.slot, "watch")

        // Live TV's mark goes the same way.
        open({ addon: addonCopy({ needsAccount: true, accountState: "connected", reconnect: true }),
               given: { data: liveApiClient.foreign(liveApiClient.sampleItem(rally)) } })
        verify(store.needsAccount)
        apiClient.extensionAccountSetupCompleted(ids().localChannelsExtension, ids().localChannelsInstance, "setup-9")
        failWith(liveApiClient.unavailable())
        verify(!store.needsAccount)
        compare(store.lineKind, "failed")
        compare(store.line.button, "Try again")

        // Still wanted after the set-up: the account's line stays.
        open()
        failWith(liveApiClient.accountRequired(ids().localChannels))
        apiClient.extensionAccountSetupCompleted(ids().localChannelsExtension, ids().localChannelsInstance, "setup-10")
        failWith(liveApiClient.accountRequired(ids().localChannels))
        verify(store.needsAccount)
        compare(store.lineKind, "account")

        // With no set-up seen, a failure of another kind leaves the account's line as it was.
        open()
        failWith(liveApiClient.accountRequired(ids().localChannels))
        verify(store.readAgain())
        failWith(liveApiClient.noAnswer())
        verify(store.needsAccount)
        compare(store.lineKind, "account")
    }

    function test_takes_the_players_provider_copy() {
        var provider = { providerId: ids().localChannels, name: "Local Channels", extensionId: ids().localChannelsExtension,
                         instanceId: ids().localChannelsInstance, accountState: "connected" }
        var programme = cardOf(rally)
        shown({ card: programme, addon: provider, listStore: null })
        verify(!store.needsAccount)
        verify(store.watch(store.pictures[0].key))
        compare(openedLog[0].handOver.provider, provider)
        compare(openedLog[0].handOver.programme.key, programme.key)

        verify(store.readAgain())
        failWith(liveApiClient.accountRequired(ids().localChannels))
        verify(store.needsAccount)
        verify(store.reconnect)
        compare(store.line.button, "Reconnect Local Channels…")
        var before = itemsSent()
        apiClient.extensionAccountSetupCompleted(ids().localChannelsExtension, ids().nightSportsInstance, "setup-5")
        compare(itemsSent(), before, "an instance it holds must match")
        apiClient.extensionAccountSetupCompleted(ids().localChannelsExtension, ids().localChannelsInstance, "setup-6")
        compare(itemsSent(), before + 1)

        // A copy without an instance: the add-on's id alone.
        provider.instanceId = ""
        open({ card: programme, addon: provider, listStore: null })
        failWith(liveApiClient.accountRequired(ids().localChannels))
        before = itemsSent()
        apiClient.extensionAccountSetupCompleted(ids().localChannelsExtension, ids().nightSportsInstance, "setup-7")
        compare(itemsSent(), before + 1)
    }

    // ---- nothing to play ----

    function test_nothing_to_play_and_check_again() {
        var data = liveApiClient.sampleItem(rally)
        data.streams = []
        shown({ data: data })
        compare(store.slot, "line")
        compare(store.line.text, "This can't play right now")
        compare(store.line.note, "Local Channels has nothing to play for this yet.")
        compare(store.line.button, "Check again")
        compare(store.line.action, "check")
        verify(!store.canWatch)
        verify(!store.watch("anything"))
        compare(openedLog.length, 0)
        verify(store.readAgain())
        compare(itemsSent(), 2)
        answer()
        compare(store.slot, "watch")

        data = liveApiClient.sampleItem(rally)
        data.item.status = "unavailable"
        data.streams = []
        verify(store.readAgain())
        answer(data)
        compare(store.line.note, "Local Channels says it isn't available now.")
        compare(store.line.button, "Check again")

        // A programme of another state with pictures still has "Watch", Later and Ended too.
        data = liveApiClient.sampleItem(rally)
        data.item.status = "unknown"
        verify(store.readAgain())
        answer(data)
        compare(store.slot, "watch")
        data = liveApiClient.sampleItem(rally)
        data.item.status = "scheduled"
        verify(store.readAgain())
        answer(data)
        compare(store.slot, "watch")
        verify(store.canWatch)
    }

    // ---- a programme listed as coming or ended whose add-on sends pictures ----

    // A programme as the client answers it, with the first `count` pictures of a live one.
    function withPictures(which, count) {
        var data = liveApiClient.sampleItem(which)
        data.streams = liveApiClient.sampleItem(rally).streams.slice(0, count)
        return data
    }

    // A replay: an ended programme with two pictures plays either, under every guard of "Watch".
    // The player is told the state the page last read, not the state on the card it was opened from.
    function test_the_player_is_handed_the_state_the_page_read() {
        var live = "Harbor City FC vs Northgate United"
        var data = withPictures(live, 2)
        data.item.status = "ended"
        shown({ which: live, data: data })
        compare(store.card.status, "live", "the card was listed as on now")
        compare(store.status, "ended", "the page's own read says it has ended")
        verify(store.watch(store.pictures[0].key))
        compare(openedLog.length, 1)
        compare(openedLog[0].handOver.programme.status, "ended")
        compare(openedLog[0].handOver.programme.key, store.card.key, "the rest of the card's copy is as it was")
    }

    function test_ended_with_pictures_plays() {
        var ended = "City Marathon Highlights"
        shown({ which: ended, data: withPictures(ended, 2) })
        compare(store.status, "ended")
        compare(store.slot, "watch")
        verify(store.canWatch)
        compare(store.pictures.length, 2)
        // The when goes to the state line; the slot holds "Watch".
        compare(store.whenLine, words.whenWords("ended", store.startsAt, store.endsAt, clock))
        compare(store.stateLine, store.whenLine)
        verify(store.stateLine !== "Ended" && store.stateLine !== "")
        verify(store.watch(store.pictures[1].key))
        compare(openedLog.length, 1)
        compare(openedLog[0].handOver.streamOptionKey, store.pictures[1].key)

        // Out of sight: nothing opens.
        store.active = false
        verify(!store.watch(store.pictures[0].key))
        store.active = true
        // An old read is read again first, one press at a time, and plays the newest key.
        clock += 660000
        verify(store.watch(store.pictures[0].key))
        compare(itemsSent(), 2)
        verify(!store.watch(store.pictures[0].key), "one press at a time")
        var handed = answer(withPictures(ended, 2))
        compare(openedLog.length, 2)
        compare(openedLog[1].handOver.itemKey, handed.item.itemKey)
        compare(openedLog[1].handOver.streamOptionKey, handed.streams[0].streamOptionKey)
        // A page that went opens nothing.
        store.cancel()
        verify(!store.watch(store.pictures[0].key))
        compare(openedLog.length, 2)

        // With no listed end the state line keeps its word.
        var bare = withPictures(ended, 1)
        delete bare.item.endsAt
        shown({ which: ended, data: bare })
        compare(store.slot, "watch")
        compare(store.stateLine, "Ended")
    }

    function test_coming_with_a_picture_plays() {
        var coming = "Evening Open, Quarter-finals"
        shown({ which: coming, data: withPictures(coming, 1) })
        compare(store.status, "scheduled")
        compare(store.slot, "watch")
        verify(store.canWatch)
        compare(store.stateLine, words.whenWords("scheduled", store.startsAt, store.endsAt, clock))
        verify(store.stateLine.indexOf("Starts ") === 0)
        verify(store.watch(store.pictures[0].key))
        compare(openedLog.length, 1)
        compare(openedLog[0].handOver.streamOptionKey, store.pictures[0].key)

        // With no listed start the state line keeps its word.
        var bare = withPictures(coming, 1)
        delete bare.item.startsAt
        shown({ which: coming, data: bare })
        compare(store.slot, "watch")
        compare(store.stateLine, "Later")
    }

    // Without a picture each is as before; "Can't play now" keeps its line with pictures.
    function test_without_pictures_coming_and_ended_say_when() {
        var coming = "Evening Open, Quarter-finals"
        open({ which: coming })
        compare(store.slot, "when", "while the first read is out the card's when stands")
        answer(liveApiClient.sampleItem(coming))
        compare(store.slot, "when")
        verify(!store.canWatch)
        compare(store.stateLine, "Later")
        compare(store.whenLine, words.whenWords("scheduled", store.startsAt, store.endsAt, clock))

        var ended = "City Marathon Highlights"
        shown({ which: ended, data: liveApiClient.sampleItem(ended) })
        compare(store.slot, "when")
        verify(!store.canWatch)
        compare(store.stateLine, "Ended")
        verify(!store.watch("anything"))

        var off = withPictures(rally, 2)
        off.item.status = "unavailable"
        shown({ data: off })
        compare(store.slot, "line")
        compare(store.lineKind, "unavailable")
        verify(!store.canWatch)
        compare(store.stateLine, "Can't play now")
        verify(!store.watch(store.pictures[0].key))
        compare(openedLog.length, 0)
    }

    // ---- "About this" names the add-on when there are several ----

    function test_about_this_names_the_addon_when_there_are_several() {
        // Opened from the player: how many there are is not known, so it is named.
        shown({ listStore: null })
        var last = store.facts[store.facts.length - 1]
        compare(last.label, "From")
        compare(last.value, "Local Channels")
        compare(store.facts[0].label, "When", "When stays first")

        var list = createTemporaryObject(listMaker, testCase)
        list.addons = [{ name: "Local Channels" }]
        shown({ listStore: list })
        compare(store.facts.filter(function(fact) { return fact.label === "From" }).length, 0, "one add-on: left out")

        list.addons = [{ name: "Local Channels" }, { name: "Night Sports" }]
        last = store.facts[store.facts.length - 1]
        compare(last.label, "From", "a second add-on: named")
        compare(last.value, "Local Channels")
    }

    function test_replay_left_out_when_nothing_can_play() {
        shown({ which: "City Marathon Highlights", data: liveApiClient.sampleItem("City Marathon Highlights") })
        compare(store.pictures.length, 0)
        compare(store.badges, [])
        compare(store.slot, "when")

        var data = liveApiClient.sampleItem(rally)
        data.item.badges = ["HD", "Replay"]
        shown({ data: data })
        compare(store.badges, ["HD", "Replay"])
    }

    // An answer Elixir could not read: the line says what was read, with "Try again"; the fold
    // under it shows the server's own code and words; nothing is read again by itself.
    function test_an_unknown_answer_shows_the_servers_code_and_is_not_read_again() {
        open()
        failWith(liveApiClient.unknownTo(503))
        compare(store.state, "failed")
        compare(store.lineKind, "failed")
        compare(store.line.text, "Couldn't read this programme.")
        compare(store.line.note, "The server answered in a way Elixir doesn't understand.")
        compare(store.line.button, "Try again")
        var code = store.foldRows.filter(function(row) { return row.label === "Code" })
        compare(code.length, 1)
        compare(code[0].value, "LIVE_SOMETHING_NEW", "the server's own code, not the app's")
        var said = store.foldRows.filter(function(row) { return row.label === "The server said" })
        compare(said.length, 1)
        compare(said[0].value, "Something new.")
        var minute = findChild(store, "programmeMinute")
        clock += 130000
        if (minute !== null && minute.running) {
            minute.triggered()
        }
        compare(itemsSent(), 1, "nothing is read again by itself")
        verify(store.readAgain(), "the person's own Try again")
        compare(itemsSent(), 2)
    }

    // ---- leaving, and the sign-in changing ----

    function test_read_again_reads_once() {
        shown()
        verify(store.readAgain())
        verify(!store.readAgain())
        verify(!store.read("check"))
        compare(itemsSent(), 2)
    }

    function test_cancel_on_leaving() {
        open()
        var id = liveApiClient.lastSent("item").id
        verify(liveApiClient.isOut(id))
        store.cancel()
        verify(!liveApiClient.isOut(id))
        verify(!store.reading)
        verify(!store.readAgain(), "a page that left asks nothing more")

        liveApiClient.abortsFinishLater = true
        shown()
        clock += 660000
        verify(store.watch(store.pictures[0].key))
        id = liveApiClient.lastSent("item").id
        store.cancel()
        compare(store.watchBusy, "")
        liveApiClient.finishAborted(id)
        compare(openedLog.length, 0)
        compare(store.state, "shown")
    }

    function test_context_change_says_moved_on() {
        shown()
        liveApiClient.changeContext()
        compare(store.state, "movedOn")
        verify(!store.readAgain())
        verify(!store.watch(store.pictures.length > 0 ? store.pictures[0].key : ""))
        compare(itemsSent(), 1)

        // During a read: the read is let go, and the page has moved on.
        open()
        liveApiClient.changeContext()
        compare(store.state, "movedOn")
        verify(!store.reading)
        compare(store.slot, "")

        // The same through the account client: a change of profile.
        open()
        var before = itemsSent()
        apiClient.activeProfileId = "6f1c2b3a-0d4e-4f5a-8b6c-7d8e9f0a1b2c"
        apiClient.sessionStateChanged()
        compare(store.state, "movedOn")
        compare(itemsSent(), before)
    }

    function test_sign_out_forgets() {
        open()
        apiClient.forgetSignIn()
        compare(store.state, "signedOut")
        verify(!store.reading)
        verify(!store.readAgain())
        compare(itemsSent(), 1)
    }

    // ---- the words follow the clock, and what is kept is plain ----

    function test_the_minute_moves_the_words_without_asking() {
        shown()
        var minute = findChild(store, "programmeMinute")
        verify(minute !== null)
        verify(minute.running)
        var before = store.progress
        verify(before > 0 && before < 1)
        clock += 300000
        minute.triggered()
        verify(store.progress > before)
        compare(store.stateLine, words.headerTime("live", store.startsAt, store.endsAt, clock))
        compare(itemsSent(), 1)
        store.active = false
        verify(!minute.running)
    }

    function test_never_keeps_what_the_client_gave() {
        var handed = shown()
        verify(Array.isArray(store.pictures))
        verify(Array.isArray(store.facts))
        verify(Array.isArray(store.badges))
        compare(typeof store.startsAt, "number")
        compare(store.startsAt, handed.item.startsAt.getTime())
        compare(store.facts[0].label, "When")
        compare(store.facts[1].label, "Stage")
        compare(store.foldRows[0].label, "Add-on")
        compare(store.foldRows[1].value, handed.item.itemKey)
        compare(store.foldRows.length, 4)
    }

    // The Live client can refuse the read inside the call that sends it, before the call returns
    // its number. The read ends exactly as when the refusal comes later.
    function test_a_refusal_inside_the_call_ends_as_one_told_later() {
        liveApiClient.refuseInside = liveApiClient.authQueueFull()
        open()
        compare(itemsSent(), 1)
        wait(0)
        compare(store.state, "failed", "the first read")
        verify(!store.reading)
        compare(store.failure.code, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        liveApiClient.refuseInside = null
        verify(store.readAgain(), "Try again reads again")
        answer()
        compare(store.state, "shown")

        // "Watch" after ten minutes: the read refused inside lets the press go.
        init()
        shown()
        clock += 601000
        liveApiClient.refuseInside = liveApiClient.authQueueFull()
        verify(store.watch(store.pictures[0].key))
        wait(0)
        compare(store.watchBusy, "", "the press is let go")
        verify(!store.reading)
        compare(store.state, "shown", "what was shown stays")
        compare(openedLog.length, 0)
        compare(store.failure.code, "LIVE_CLIENT_AUTH_QUEUE_FULL", "said as a later refusal is said")
        liveApiClient.refuseInside = null
        verify(store.readAgain(), "and read again")

        // A cancellation inside the call ends the read, as one told later.
        init()
        liveApiClient.refuseInside = "cancel"
        open()
        wait(0)
        verify(!store.reading, "a cancellation")
        liveApiClient.refuseInside = null
        verify(store.readAgain())
    }
}
