import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/live" as Live
import "support" as Support

// The whole Live TV set-up page of the Glasshouse look, on its real store, words and parts, and
// on the stand-in of its two clients (as unkind as the real ones: answers only on their own number
// or ticket, failures a turn later, lists that are not arrays, a world whose changes have their
// effects on the next read), in a StackView over a first page, as the Settings place gives it,
// with a frame stand-in that records its roads. What is held: every state of the page and of each
// group; who sees which group; the folded groups read when first opened; the page opened at a
// named group and kept there while the groups above it fill; the toolbar's Refresh by its four
// names; the questions asked before a change that takes something away, and none before one that
// takes nothing; one change at a time; rows kept in place through a read; the half-typed address
// kept; everything closed when the store starts anew; the two columns and the narrow window; the
// keyboard as the rebuilt Settings page has it (Qt's own Tab chain, the kit's own keys, the page
// taking the keyboard when opened and, on return, only when nobody has it).
TestCase {
    id: testCase
    name: "GlasshouseLiveSetup"
    when: windowShown

    // Fresh stand-ins for each test; the page and its store find them by these names.
    property var apiClient: null
    property var liveApiClient: null
    property var place: null
    property var stack: null
    property var page: null
    property var frame: null
    property var refused: []
    readonly property double epoch: Date.parse("2026-12-02T18:00:00Z")

    Component { id: standInMaker; Support.LiveSetupStandIn {} }

    // The page's room at a window of 1440 by 900: right of the sidebar, under the toolbar.
    Window {
        id: testWindow
        width: 1208; height: 848
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
        // A control of the window outside the page's stack, as the frame's sidebar is.
        Item { id: elsewhere; x: -40; width: 10; height: 10; activeFocusOnTab: true }
    }
    // The place that holds the stack, as the frame hides a place that is left.
    Component { id: placeMaker; Item { anchors.fill: parent } }
    // A stack that carries its frame, as the frame's own stacks do.
    Component { id: stackMaker; StackView { anchors.fill: parent; property var frame: null } }
    Component { id: baseMaker; Item { objectName: "settingsPage" } }
    Component { id: overMaker; Item { objectName: "overPage" } }
    Component { id: pageMaker; Live.LiveSetupPage {} }
    // The frame's roads, recorded. keyboardBackInPlace answers as the test sets it.
    Component {
        id: frameMaker
        QtObject {
            property var calls: []
            property bool giveBack: false
            property var backTo: null
            function openAddon() { calls.push(["openAddon"].concat(Array.prototype.slice.call(arguments))); calls = calls }
            function openStore() { calls.push(["openStore", arguments.length]); calls = calls }
            function keyboardBackInPlace() {
                calls.push(["keyboardBackInPlace"])
                calls = calls
                if (giveBack && backTo !== null) {
                    backTo.forceActiveFocus()
                    return true
                }
                return false
            }
        }
    }

    // The page of a test that starts over is made inert while its stand-ins still stand.
    function teardown() {
        if (page !== null && page.store) {
            var popups = [page.question, page.whoSheet, page.addressSheet, page.keySheet]
            for (var i = 0; i < popups.length; ++i) {
                if (popups[i].visible) {
                    popups[i].exit = null
                    popups[i].close()
                }
            }
            page.store.active = false
        }
        page = null
        if (place !== null) {
            place.destroy()
            place = null
            stack = null
        }
        wait(0)
    }
    function init() {
        teardown()
        resize(1208, 848)
        refused = []
        apiClient = createTemporaryObject(standInMaker, testCase)
        liveApiClient = apiClient.live
        liveApiClient.now = epoch
        liveApiClient.failWith = function(message) { testCase.refused.push(message) }
        apiClient.world = apiClient.sampleWorld({})
        frame = createTemporaryObject(frameMaker, testCase)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        mouseMove(host, 1200, 840)
    }
    function cleanup() {
        teardown()
        compare(refused.length, 0, "no call the stand-in refuses: " + refused.join("; "))
    }

    // ---- helpers ----

    function resize(w, h) {
        testWindow.width = w
        testWindow.height = h
    }
    // The page, pushed over a first page. options: world (sampleWorld's), person (made first),
    // group (the group asked for), hidden (the place out of sight), narrow (1000 by 720).
    function open(options) {
        var o = options || ({})
        if (o.narrow === true) {
            resize(768, 668)
        }
        if (o.world !== undefined) {
            apiClient.world = apiClient.sampleWorld(o.world)
        }
        if (o.person !== undefined && o.person !== "owner") {
            verify(apiClient.person(o.person), "the person " + o.person)
        }
        place = placeMaker.createObject(host, { visible: o.hidden !== true })
        stack = stackMaker.createObject(place)
        stack.frame = frame
        stack.push(baseMaker, {}, StackView.Immediate)
        page = stack.push(pageMaker, { stackView: stack, group: o.group === undefined ? "" : o.group }, StackView.Immediate)
        verify(page !== null)
        if (o.hidden !== true) {
            tryCompare(page, "visible", true)
            waitForRendering(page)
        }
        return page
    }
    function shown(options) {
        open(options)
        settle()
        compare(page.store.state, "shown", "the page is shown")
        waitForRendering(page)
        return page
    }
    // A turn passes: the clients' posted failures and ticket ends, and what the page left for later.
    function pass() {
        for (var i = 0; i < 3; ++i) {
            liveApiClient.turn()
            apiClient.turn()
            wait(0)
        }
    }
    function nameOf(sent) {
        return sent.kind === "admin" ? sent.operation : sent.kind === "providers" ? "browse" : sent.kind
    }
    function sentWith(id) {
        for (var i = 0; i < liveApiClient.sent.length; ++i) {
            if (liveApiClient.sent[i].id === id) {
                return liveApiClient.sent[i]
            }
        }
        return null
    }
    function liveOut(name) {
        for (var i = liveApiClient.sent.length - 1; i >= 0; --i) {
            var one = liveApiClient.sent[i]
            if (nameOf(one) === name && one.wire && liveApiClient.isOut(one.id)) {
                return one.id
            }
        }
        return 0
    }
    function apiOut(kind) {
        return apiClient.newestOut(function(one) { return one.kind === kind })
    }
    // Every read out answered from the world, or only those named. Returns how many.
    function answerReads(only) {
        var reads = only !== undefined ? only : ["browse", "adminProviders", "adminSessions", "keyState", "destinationRules", "profiles", "egress"]
        var n = 0
        var out = liveApiClient.outIds().slice().sort(function(a, b) { return a - b })
        for (var i = 0; i < out.length; ++i) {
            var one = sentWith(out[i])
            if (one !== null && reads.indexOf(nameOf(one)) >= 0 && liveApiClient.answerWorld(out[i])) {
                n += 1
            }
        }
        while (reads.indexOf("profiles") >= 0 && apiOut("profileList") !== null) {
            apiClient.profileListArrives()
            n += 1
        }
        while (reads.indexOf("egress") >= 0 && apiOut("egress") !== null) {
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
    function answerOp(name, data) {
        var id = liveOut(name)
        verify(id > 0, name + " was sent")
        if (data === undefined) {
            liveApiClient.answerAdmin(id)
        } else {
            verify(liveApiClient.answerAdmin(id, data), name + " answered")
        }
        pass()
    }
    function failOp(name, error) {
        var id = liveOut(name)
        verify(id > 0, name + " was sent")
        verify(liveApiClient.failAdmin(id, error))
        pass()
    }
    function mark() {
        return { live: liveApiClient.sent.length, api: apiClient.calls.length }
    }
    function asked(since) {
        var m = since || ({ live: 0, api: 0 })
        var out = liveApiClient.sent.slice(m.live).map(function(one) { return testCase.nameOf(one) })
        var calls = apiClient.calls.slice(m.api).map(function(call) {
            return call.name === "fetchProfiles" ? "profiles" : call.name === "fetchLiveEgressStatus" ? "egress" : call.name
        }).filter(function(name) { return name !== "selectProfile" && name !== "logout" })
        return out.concat(calls).sort()
    }
    function count(list, name) {
        return list.filter(function(one) { return one === name }).length
    }
    function local() { return liveApiClient.ids.localChannels }
    function people() { return apiClient.setupIds }
    function words() { return page.store.words }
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
            if (at === testWindow.contentItem) {
                return true
            }
        }
        return false
    }
    function group(key) { return child("liveSetupGroup_" + key) }
    // The page scrolled so that an item is in the window, for a press on it.
    function reveal(item) {
        var y = item.mapToItem(page.scroller.contentItem, 0, 0).y
        var most = Math.max(0, page.scroller.contentHeight - page.scroller.height)
        page.scroller.contentY = Math.max(0, Math.min(most, y - 120))
        waitForRendering(page)
        return item
    }
    // Every row drawn inside an item, by its kind's name.
    function rowsIn(item) {
        var out = []
        var kinds = ["liveSetupAddon:", "liveSetupPerson:", "liveSetupPlayback:", "liveSetupFault:", "liveSetupAddress:", "liveSetupKey:"]
        function walk(at) {
            if (at === null || at === undefined) {
                return
            }
            var name = String(at.objectName || "")
            for (var k = 0; k < kinds.length; ++k) {
                if (name.indexOf(kinds[k]) === 0 && visibleNow(at)) {
                    out.push(name)
                }
            }
            var kids = at.children
            for (var i = 0; kids && i < kids.length; ++i) {
                walk(kids[i])
            }
        }
        walk(item)
        return out
    }
    function keyboard() { return testWindow.activeFocusItem }
    // The group a control of the page belongs to, by its place in the tree.
    function groupOf(item) {
        for (var at = item; at !== null && at !== undefined; at = at.parent) {
            var name = String(at.objectName || "")
            if (name.indexOf("liveSetupGroup_") === 0) {
                return name.substring("liveSetupGroup_".length)
            }
            if (at === page) {
                return "page"
            }
        }
        return ""
    }
    function inPage(item) {
        for (var at = item; at !== null && at !== undefined; at = at.parent) {
            if (at === page) {
                return true
            }
        }
        return false
    }
    function foldToggleOpen(toggle) {
        return toggle.parent.open === true
    }
    function questionOpen() { return page.question.opened }
    // Where the page stands after it brings an item into sight from contentY `from`: left where it
    // is while the item is wholly in sight (one taller than the window: while its top is in the
    // window's upper half); otherwise scrolled only as far as it must, with 16 to spare.
    function sightFrom(item, from) {
        var h = page.scroller.height
        var most = Math.max(0, page.scroller.contentHeight - h)
        var top = item.y, bottom = item.y + item.height
        var fits = item.height + 32 <= h
        if (fits ? top >= from && bottom <= from + h : top >= from && top <= from + h / 2) {
            return from
        }
        return Math.max(0, Math.min(most, fits && top >= from ? bottom + 16 - h : top - 16))
    }
    function wholeInSight(item) {
        var y = page.scroller.contentY
        return item.y >= y && item.y + item.height <= y + page.scroller.height
    }
    function egressWorld(change) {
        var w = apiClient.world
        change(w.egress)
        apiClient.world = w
    }

    // ---------------- the page, its states and its groups ----------------

    function test_the_page_is_named_and_found_by_its_place() {
        open()
        compare(page.objectName, "liveSetupPage")
        compare(stack.get(1, StackView.DontLoad), page, "the page over the first page")
        compare(stack.currentItem, page)
        compare(page.pageTitle, undefined, "the toolbar shows the lit place's word")
        compare(page.searchPlaceholder, undefined, "no search field over it")
        verify(page.seeThrough)
        compare(page.stackView, stack)
    }

    function test_the_owner_sees_six_groups_in_order() {
        shown()
        var keys = ["sources", "who", "watching", "protect", "addresses", "keys"]
        var items = keys.map(function(k) { return testCase.group(k) })
        for (var i = 0; i < items.length; ++i) {
            verify(visibleNow(items[i]), keys[i] + " is drawn")
            compare(items[i].parent, items[0].parent, "siblings")
        }
        var kids = items[0].parent.children
        var at = items.map(function(it) {
            for (var j = 0; j < kids.length; ++j) {
                if (kids[j] === it) {
                    return j
                }
            }
            return -1
        })
        for (var n = 1; n < at.length; ++n) {
            verify(at[n] > at[n - 1], "tree order 1 to 6: " + at.join(","))
        }
        verify(page.twoColumns)
        compare(page.leftW, 744)
        compare(items[0].x, page.margin)
        compare(items[0].y, 88)
        compare(items[1].y, items[0].y + items[0].height + 20)
        compare(items[2].y, items[1].y + items[1].height + 20)
        compare(items[3].x, page.margin + page.leftW + 24, "group 4 in the right column")
        compare(items[3].y, 88)
        compare(items[3].width, 376)
        var rarely = child("liveSetupRarely")
        verify(visibleNow(rarely))
        compare(rarely.text, words().advancedHeading)
        compare(rarely.y, items[2].y + items[2].height + 18)
        compare(items[4].y, rarely.y + 20 + 6)
        compare(items[5].y, items[4].y + items[4].height + 10)
        verify(!items[4].open, "allowed addresses folded")
        verify(!items[5].open, "security keys folded")
        verify(visibleNow(child("liveSetupHeading")))
        compare(child("liveSetupHeadingLine").text, words().pageLine)
    }

    function test_each_group_while_loading_shows_the_busy_mark_and_no_empty_words_data() {
        return [{ tag: "sources", other: ["adminSessions"] }, { tag: "who", other: ["adminSessions"] },
                { tag: "watching", other: ["adminProviders"] }, { tag: "protect", other: ["adminProviders"] },
                { tag: "addresses" }, { tag: "keys" }]
    }
    function test_each_group_while_loading_shows_the_busy_mark_and_no_empty_words(data) {
        var key = data.tag
        open()
        pass()
        if (data.other !== undefined) {
            // One read the group's rows do not rest on ends: the page is shown, the group still waits.
            verify(answerReads(data.other) > 0)
            pass()
        } else {
            settle()
            page.showGroup(key)
            pass()
        }
        waitForRendering(page)
        compare(page.store.state, "shown")
        compare(page.store.groupState(key), "loading")
        var g = group(key)
        verify(visibleNow(g))
        var busy = child("liveSetupGroupLoading", g)
        verify(visibleNow(busy), "the busy mark")
        compare(busy.Accessible.name, words().loadingGroupName(g.title))
        var empty = findChild(g, "liveSetupGroupEmpty")
        verify(empty === null || !visibleNow(empty), "never a false nothing here")
        compare(rowsIn(g), [], "no row")
        if (key === "protect") {
            var part = findChild(g, "liveSetupProtect")
            verify(part === null || !visibleNow(part), "no control of the rule")
        }
    }

    function test_the_page_while_loading_shows_one_busy_mark_and_no_group() {
        open()
        compare(page.store.state, "loading")
        var busy = child("liveSetupLoading")
        verify(visibleNow(busy))
        compare(busy.Accessible.name, words().loadingName)
        verify(visibleNow(child("liveSetupHeading")))
        var keys = ["sources", "who", "watching", "protect", "addresses", "keys"]
        for (var i = 0; i < keys.length; ++i) {
            verify(!visibleNow(group(keys[i])), keys[i] + " not drawn while loading")
        }
        verify(!page.refreshShown, "no Refresh while the busy mark is on the page")
    }

    function test_each_group_that_can_be_empty_says_its_words_data() {
        return [{ tag: "no add-on, the owner", key: "sources", noAddOn: true, button: true },
                { tag: "no add-on, an admin with the Live right", key: "sources", noAddOn: true, person: "liveAdmin", button: false },
                { tag: "nobody watching", key: "watching" },
                { tag: "no allowed address", key: "addresses" },
                { tag: "no allowed address and no add-on", key: "addresses", noAddOn: true }]
    }
    function test_each_group_that_can_be_empty_says_its_words(data) {
        if (data.noAddOn === true) {
            var w = apiClient.sampleWorld({})
            w.providers = []
            apiClient.world = w
        }
        shown({ person: data.person })
        if (data.key === "addresses") {
            page.showGroup("addresses")
            settle()
        }
        compare(page.store.groupState(data.key), "empty")
        var g = group(data.key)
        var line = child("liveSetupGroupEmpty", g)
        verify(visibleNow(line))
        var expected = data.key === "sources" ? words().sourcesEmpty : data.key === "watching" ? words().watchingEmpty
                     : data.noAddOn === true ? words().sourcesEmpty : words().addressesEmpty
        compare(child("liveSetupGroupEmptyText", g).text, expected)
        if (data.key === "sources") {
            var store = findChild(g, "liveSetupOpenStore")
            if (data.button) {
                verify(visibleNow(store), "the owner may open the add-on store")
                compare(store.text, words().openStore)
                mouseClick(store)
                compare(frame.calls, [["openStore", 0]], "the store, with no filter")
            } else {
                verify(store === null || !visibleNow(store), "only the owner installs add-ons")
            }
        }
        if (data.key === "addresses" && data.noAddOn === true) {
            var add = findChild(g, "liveSetupAddAddress")
            verify(add === null || !visibleNow(add), "no address can be added for no add-on")
        } else if (data.key === "addresses") {
            verify(visibleNow(child("liveSetupAddAddress", g)), "an address can be added")
        }
    }

    function test_a_group_whose_read_failed_says_so_and_the_others_stay_data() {
        return [{ tag: "sources", read: "adminProviders" }, { tag: "who", read: "profiles" },
                { tag: "watching", read: "adminSessions" }, { tag: "protect", read: "egress" },
                { tag: "addresses", read: "destinationRules", folded: true }, { tag: "keys", read: "keyState", folded: true },
                { tag: "watching, refused by right", key: "watching", read: "adminSessions", refusedByRight: true }]
    }
    function test_a_group_whose_read_failed_says_so_and_the_others_stay(data) {
        var key = data.key !== undefined ? data.key : data.tag
        open({ world: { watching: 1 } })
        if (data.folded === true) {
            settle()
            page.showGroup(key)
        }
        pass()
        if (data.read === "profiles") {
            apiClient.profilesFail("The server couldn't list the profiles.", undefined,
                                   { status: 503, code: "SERVICE_UNAVAILABLE", retryable: true })
        } else if (data.read === "egress") {
            apiClient.egressFail("The Live provider service is unavailable.", undefined,
                                 { status: 503, code: "LIVE_PROVIDER_UNAVAILABLE", retryable: true })
        } else if (data.refusedByRight === true) {
            failOp(data.read, liveApiClient.serverError("LIVE_CAPABILITY_REQUIRED", "The active profile cannot manage Live.",
                                                        false, { status: 403 }))
        } else {
            failOp(data.read, liveApiClient.unavailable())
        }
        settle()
        waitForRendering(page)
        var g = group(key)
        var failedRow = child("liveSetupGroupFailed", g)
        verify(visibleNow(failedRow), "the group says its read failed")
        compare(child("liveSetupGroupFailedText", g).text, data.refusedByRight === true ? words().notAllowedLine : words().readFailed)
        verify(visibleNow(child("liveSetupGroupRetry", g)), "Try again")
        var keys = ["sources", "who", "watching", "protect", "addresses", "keys"]
        for (var i = 0; i < keys.length; ++i) {
            if (keys[i] === key) {
                continue
            }
            var st = page.store.groupState(keys[i])
            verify(st !== "failed" && st !== "loading", keys[i] + " unharmed: " + st)
            var other = findChild(group(keys[i]), "liveSetupGroupFailed")
            verify(other === null || !visibleNow(other), keys[i] + " draws no failure")
        }
    }

    function test_try_again_asks_only_that_group() {
        open({ world: { watching: 1 } })
        pass()
        failOp("adminSessions", liveApiClient.unavailable())
        settle()
        waitForRendering(page)
        var m = mark()
        mouseClick(child("liveSetupGroupRetry", group("watching")))
        compare(asked(m), ["adminSessions"], "that group's read only")
        settle()
        compare(page.store.groupState("watching"), "shown")
        compare(rowsIn(group("watching")).length, 1)
    }

    function test_an_answer_elixir_does_not_understand_is_said_on_its_group() {
        open({ world: { watching: 1 } })
        pass()
        var m = mark()
        failOp("adminSessions", liveApiClient.unknownTo(500))
        settle()
        waitForRendering(page)
        var g = group("watching")
        compare(child("liveSetupGroupFailedText", g).text, words().readFailed)
        compare(child("liveSetupGroupFailedLine", g).text, page.text.unknownAnswerWords)
        var toggle = child("liveSetupGroupFailedFold", g)
        verify(visibleNow(toggle))
        verify(!foldToggleOpen(toggle), "the fold is closed")
        mouseClick(toggle)
        verify(foldToggleOpen(toggle))
        var fold = toggle.parent
        compare(fold.count, 2)
        compare([fold.rowAt(0).label, fold.rowAt(0).value], ["Code", "LIVE_SOMETHING_NEW"])
        compare([fold.rowAt(1).label, fold.rowAt(1).value], ["The server said", "Something new."])
        wait(50)
        pass()
        compare(asked(m), [], "nothing asked again by itself")
        mouseClick(child("liveSetupGroupRetry", g))
        compare(asked(m), ["adminSessions"], "Try again sends one")
    }

    function test_a_refused_change_keeps_the_servers_code_in_a_closed_fold_under_its_note() {
        shown({ world: { watching: 1 } })
        var addon = child("liveSetupAddon:" + local())
        page.store.turnOff(local())
        failOp("providerDisable", liveApiClient.unknownTo(409))
        waitForRendering(page)
        var note = child("liveSetupRowNoteText", addon)
        compare(note.text, page.text.unknownAnswerWords)
        compare(addon.noteTone, "bad")
        verify(Qt.colorEqual(note.color, Glasshouse.Tokens.redText), "the bad ink")
        var toggle = child("liveSetupRowNoteFold", addon)
        verify(visibleNow(toggle))
        verify(!foldToggleOpen(toggle))
        mouseClick(toggle)
        compare(toggle.parent.rowAt(0).value, "LIVE_SOMETHING_NEW")
        compare(toggle.parent.rowAt(1).value, "Something new.")
        // A stop refused with a code the app knows: its fold holds that code.
        var playback = child("liveSetupPlayback:" + people().sessionOne)
        page.store.stop(people().sessionOne)
        failOp("sessionTerminate", liveApiClient.serverError("LIVE_CAPABILITY_REQUIRED", "Not yours to stop.", false, { status: 403 }))
        waitForRendering(page)
        var stopFold = child("liveSetupRowNoteFold", playback)
        verify(visibleNow(stopFold))
        mouseClick(stopFold)
        compare(stopFold.parent.rowAt(0).value, "LIVE_CAPABILITY_REQUIRED")
        // A done note has no fold.
        page.store.turnOff(local())
        answerOp("providerDisable")
        settle()
        addon = child("liveSetupAddon:" + local())
        var doneFold = findChild(addon, "liveSetupRowNoteFold")
        verify(doneFold === null || !visibleNow(doneFold), "no fold under a note that kept no code")
    }

    function test_live_switched_off_is_one_calm_panel_data() {
        return [{ tag: "the owner", person: "owner", line: true }, { tag: "an admin with the Live right", person: "liveAdmin", line: false }]
    }
    function test_live_switched_off_is_one_calm_panel(data) {
        apiClient.liveOff = true
        open({ person: data.person })
        settle()
        waitForRendering(page)
        compare(page.store.state, "off")
        var panel = child("livePanel")
        verify(visibleNow(panel))
        var said = page.text.panel("off", { isOwner: page.store.isOwner })
        compare(child("livePanelText", panel).text, said.text)
        compare(child("livePanelText", panel).text, "Live TV is switched off on this server.")
        var line = findChild(panel, "livePanelLine")
        if (data.line) {
            verify(visibleNow(line))
            compare(line.text, said.line)
        } else {
            verify(!visibleNow(line), "the first sentence only")
        }
        verify(!visibleNow(child("liveSetupHeading")), "no heading")
        var keys = ["sources", "who", "watching", "protect", "addresses", "keys"]
        for (var i = 0; i < keys.length; ++i) {
            verify(!visibleNow(group(keys[i])), keys[i] + " not drawn")
        }
        verify(page.refreshShown, "Refresh stays")
        var m = mark()
        page.refreshNow()
        compare(asked(m).length, 1, "one read")
    }

    function test_lists_switched_off_say_so_and_name_no_add_on() {
        apiClient.listsOff = true
        shown({ person: "liveOnly" })
        var g = group("sources")
        compare(page.store.groupState("sources"), "listsOff")
        compare(child("liveSetupGroupHelp", g).text, words().listsOffLine)
        var row = child("liveSetupAddon:" + local())
        compare(child("liveSetupRowTitle", row).text, "Add-on")
        compare(child("liveSetupRowLine", row).text, words().nameUnknown)
        verify(!visibleNow(child("liveSetupAddonMore", row)), "nothing to open, no right to turn off")
        compare(child("liveSetupRowTitle", row).text.indexOf(local()), -1, "no id on the open page")
        compare(child("liveSetupRowLine", row).text.indexOf(local()), -1)
    }

    function test_someone_who_may_use_none_of_it_gets_the_calm_panel_with_back() {
        shown()
        apiClient.changeRights([])
        pass()
        waitForRendering(page)
        compare(page.store.state, "none")
        var panel = child("livePanel")
        verify(visibleNow(panel))
        compare(child("livePanelText", panel).text, words().noneText)
        compare(child("livePanelLine", panel).text, page.text.askOwnerWords)
        verify(!page.refreshShown, "no Refresh")
        var back = child("liveSetupPanelBack", panel)
        tryVerify(function() { return back.activeFocus }, 1000, "Back has the keyboard")
        compare(back.text, words().back)
        mouseClick(back)
        compare(stack.depth, 1, "Back pops the page")
    }

    function test_an_admin_with_the_live_right_sees_three_groups_and_the_foot() {
        shown({ person: "liveAdmin" })
        verify(visibleNow(group("sources")))
        verify(visibleNow(group("who")))
        verify(visibleNow(group("watching")))
        verify(!group("protect").visible, "left out")
        verify(!group("addresses").visible)
        verify(!group("keys").visible)
        verify(!visibleNow(child("liveSetupRarely")))
        var lines = page.store.footLines
        compare(lines.map(function(one) { return one.key }), ["protect", "keys"])
        for (var i = 0; i < lines.length; ++i) {
            var foot = child("liveSetupFoot_" + lines[i].key)
            verify(visibleNow(foot))
            verify(child("liveSetupFootText", foot).text === lines[i].words)
        }
        var g3 = group("watching")
        var footRow = child("liveSetupFoot_protect")
        verify(footRow.mapToItem(page, 0, 0).y >= g3.mapToItem(page, 0, g3.height).y + 18 - 1, "the foot under the last group")
        var more = child("liveSetupAddonMore", child("liveSetupAddon:" + local()))
        verify(visibleNow(more))
        compare(more.items.map(function(one) { return one.id }), ["open", "turnOff"])
    }

    function test_the_live_right_alone_shows_rows_without_their_buttons() {
        shown({ person: "liveOnly", world: { watching: 1 } })
        verify(rowsIn(group("who")).length >= 2)
        var changes = 0
        var rows = rowsIn(group("who"))
        for (var i = 0; i < rows.length; ++i) {
            var b = findChild(child(rows[i]), "liveSetupChange")
            if (b !== null && visibleNow(b)) {
                changes += 1
            }
        }
        compare(changes, 0, "no Change…")
        var more = findChild(child("liveSetupAddon:" + local()), "liveSetupAddonMore")
        if (more !== null && visibleNow(more)) {
            compare(more.items.filter(function(one) { return one.id === "turnOff" }).length, 0, "no Turn off for everyone…")
        }
        verify(visibleNow(child("liveSetupFoot_who")))
        verify(visibleNow(child("liveSetupFoot_turnOff")))
    }

    function test_a_person_with_only_the_right_for_secrets_finds_the_keys_open_and_read() {
        open({ person: "secretsOnly", hidden: true })
        verify(!page.store.keysAlone, "the rights are not read before the page is in sight")
        compare(page.foldOpen, {})
        var g = group("keys")
        var trail = []
        g.openChanged.connect(function() { trail.push(g.open) })
        var states = []
        page.store.keysStateChanged.connect(function() { states.push(page.store.keysState) })
        place.visible = true
        tryCompare(page, "visible", true)
        verify(page.store.keysAlone)
        verify(page.isOpen("keys"))
        verify(g.open, "open from then on")
        compare(page.store.keysState, "loading")
        compare(asked(), ["keyState"], "its read out at once, and nothing else")
        settle()
        waitForRendering(page)
        verify(g.open)
        compare(trail.indexOf(false), -1, "never drawn folded: " + trail.join(","))
        compare(states.indexOf("folded"), -1)
        compare(rowsIn(g).length, 3, "the three keys")
        verify(visibleNow(child("liveSetupKey:envelope")))
        verify(visibleNow(child("liveSetupKey:token_hash")))
        verify(visibleNow(child("liveSetupKey:audit")))
        verify(!visibleNow(child("liveSetupRarely")), "no Rarely needed over one group")
        compare(child("liveSetupHeadingLine").text, "The keys that protect Live TV", "the heading names only what is seen")
        compare(child("liveSetupHeadingLine").text, words().pageLineKeys)
        compare(g.y, 88)
        verify(visibleNow(child("liveSetupFoot_sources")))
        verify(visibleNow(child("liveSetupFoot_protect")))
    }

    function test_nothing_is_drawn_or_asked_for_a_group_the_person_may_not_use_data() {
        return [{ tag: "sources", person: "secretsOnly", read: "adminProviders" },
                { tag: "who", person: "secretsOnly", read: "profiles" },
                { tag: "watching", person: "secretsOnly", read: "adminSessions" },
                { tag: "protect", person: "liveAdmin", read: "egress" },
                { tag: "addresses", person: "liveAdmin", read: "destinationRules" },
                { tag: "keys", person: "liveAdmin", read: "keyState" }]
    }
    function test_nothing_is_drawn_or_asked_for_a_group_the_person_may_not_use(data) {
        shown({ person: data.person, world: { watching: 1, rules: 1 } })
        page.showGroup(data.tag)
        settle()
        var g = group(data.tag)
        verify(!g.visible, "left out")
        compare(page.store.groupState(data.tag), "hidden")
        compare(rowsIn(g), [], "no row made")
        var made = 0
        var kinds = ["liveSetupAddon:", "liveSetupPerson:", "liveSetupPlayback:", "liveSetupAddress:", "liveSetupKey:"]
        function walk(at) {
            var name = String(at.objectName || "")
            for (var k = 0; k < kinds.length; ++k) {
                if (name.indexOf(kinds[k]) === 0) {
                    made += 1
                }
            }
            for (var i = 0; at.children && i < at.children.length; ++i) {
                walk(at.children[i])
            }
        }
        walk(g)
        compare(made, 0, "nothing made inside it")
        compare(count(asked(), data.read), 0, "its read was never asked")
    }

    function test_the_folded_groups_are_read_when_first_opened() {
        shown({ world: { rules: 2 } })
        compare(count(asked(), "destinationRules"), 0, "opening the page asks no addresses")
        compare(count(asked(), "keyState"), 0, "and no keys")
        var head = reveal(child("liveSetupFold_addresses"))
        mouseClick(head)
        verify(page.isOpen("addresses"))
        compare(count(asked(), "destinationRules"), 1, "asked once when first opened")
        settle()
        waitForRendering(page)
        compare(rowsIn(group("addresses")).length, 2)
        compare(child("liveSetupFoldCount", group("addresses")).text, "2")
        mouseClick(reveal(head))
        verify(!page.isOpen("addresses"))
        mouseClick(reveal(head))
        verify(page.isOpen("addresses"))
        pass()
        compare(count(asked(), "destinationRules"), 1, "closing and opening again asks nothing")
        mouseClick(reveal(child("liveSetupFold_keys")))
        compare(count(asked(), "keyState"), 1)
    }

    // ---------------- opened at a group ----------------

    function test_the_page_opened_at_protect_shows_that_group() {
        open({ narrow: true, group: "protect", world: { watching: 3, faults: 3 } })
        settle()
        var before = page.scroller.contentY
        page.keepWish()
        waitForRendering(page)
        verify(!page.twoColumns, "one column")
        var g = group("protect")
        compare(page.scroller.contentY, sightFrom(g, before), "scrolled only as far as it must")
        verify(wholeInSight(g), "the whole group in sight")
        verify(page.scroller.contentY > 0, "scrolled to it")
        compare(keyboard(), page, "the page itself holds the keyboard, no control")
    }

    function test_the_page_opened_at_a_folded_group_opens_it_data() {
        return [{ tag: "addresses", read: "destinationRules" }, { tag: "keys", read: "keyState" }]
    }
    function test_the_page_opened_at_a_folded_group_opens_it(data) {
        open({ group: data.tag, world: { rules: 1 } })
        settle()
        verify(page.isOpen(data.tag), "the fold opens")
        verify(group(data.tag).open)
        compare(count(asked(), data.read), 1, "its read asked once")
        compare(keyboard(), page)
    }

    function test_the_named_group_stays_in_sight_while_the_groups_above_fill() {
        open({ narrow: true, group: "protect", world: { watching: 3, faults: 2 } })
        pass()
        verify(page.holding, "the wish is held")
        // Each look moves the page only as far as the group needs to be in sight again.
        var from = 0
        function placed() {
            return testCase.sightFrom(testCase.group("protect"), from)
        }
        verify(answerReads(["egress"]) > 0)
        pass()
        from = page.scroller.contentY
        page.keepWish()
        compare(page.scroller.contentY, placed())
        verify(wholeInSight(group("protect")))
        verify(answerReads(["adminProviders", "browse"]) > 0)
        pass()
        from = page.scroller.contentY
        page.keepWish()
        compare(page.scroller.contentY, placed(), "kept in sight as group 1 fills")
        verify(wholeInSight(group("protect")))
        verify(page.holding)
        verify(answerReads(["profiles"]) > 0)
        pass()
        from = page.scroller.contentY
        page.keepWish()
        compare(page.scroller.contentY, placed())
        verify(answerReads(["adminSessions"]) > 0)
        pass()
        from = page.scroller.contentY
        page.keepWish()
        compare(page.scroller.contentY, placed(), "the groups above have filled")
        verify(wholeInSight(group("protect")))
        verify(page.scroller.contentY > 0)
        verify(!page.holding, "the wish ends once nothing above is loading")

        // A scroll by the person ends it.
        page.showGroup("protect")
        verify(page.holding)
        page.scroller.movementStarted()
        verify(!page.holding)
        // Five seconds end it.
        teardown()
        open({ narrow: true, group: "protect" })
        var now = epoch
        page.store.now = function() { return now }
        page.showGroup("protect")
        pass()
        page.keepWish()
        verify(page.holding)
        now = epoch + 5001
        page.keepWish()
        verify(!page.holding, "five seconds end it")
    }

    function test_show_group_on_the_page_already_open() {
        shown({ narrow: true })
        elsewhere.forceActiveFocus()
        page.showGroup("keys")
        verify(page.isOpen("keys"))
        compare(count(asked(), "keyState"), 1)
        compare(keyboard(), page, "the page takes the keyboard")
        settle()
        var before = page.scroller.contentY
        page.keepWish()
        var g = group("keys")
        compare(page.scroller.contentY, sightFrom(g, before))
        verify(wholeInSight(g))

        // Out of sight, it waits until the page is in sight.
        page.scroller.contentY = 0
        place.visible = false
        elsewhere.forceActiveFocus()
        page.showGroup("addresses")
        compare(count(asked(), "destinationRules"), 0, "nothing done out of sight")
        compare(keyboard(), elsewhere, "nothing taken out of sight")
        place.visible = true
        tryVerify(function() { return page.isOpen("addresses") }, 1000)
        compare(count(asked(), "destinationRules"), 1)
        compare(keyboard(), page)
    }

    // ---------------- changes and questions ----------------

    function test_a_question_comes_before_each_change_that_takes_something_away_data() {
        return [{ tag: "turn off", kind: "turnOff", op: "providerDisable" },
                { tag: "stop", kind: "stop", op: "sessionTerminate" },
                { tag: "change an address", kind: "changeAddress", op: "destinationRuleUpdate" },
                { tag: "remove an address", kind: "removeAddress", op: "destinationRuleDelete" },
                { tag: "the VPN off", kind: "vpnOff", op: "updateLiveEgressPolicy" },
                { tag: "play without it", kind: "fallbackOn", op: "updateLiveEgressPolicy" }]
    }
    function test_a_question_comes_before_each_change_that_takes_something_away(data) {
        // "Off" for everyone takes something away only where the server's own settings ask for
        // nothing and a stronger rule is saved for everyone.
        apiClient.world = apiClient.sampleWorld(data.kind === "vpnOff"
                                                ? { watching: 1, rules: 1, serverAsks: "off", everyone: "prefer_protected" }
                                                : { watching: 1, rules: 1 })
        if (data.kind === "fallbackOn") {
            egressWorld(function(e) { e.defaultPolicy.allowFallback = false })
        }
        shown()
        if (data.kind === "changeAddress" || data.kind === "removeAddress") {
            page.showGroup("addresses")
            settle()
        }
        var ctx = null
        var m = mark()
        switch (data.kind) {
        case "turnOff":
            ctx = { addonName: "Local Channels", isOwner: true, turnOnHere: true }
            child("liveSetupAddon:" + local()).askTurnOff()
            break
        case "stop":
            ctx = { name: "Kids" }
            child("liveSetupPlayback:" + people().sessionOne).askStop()
            break
        case "changeAddress":
            ctx = { addonName: "Local Channels" }
            child("liveSetupAddress:" + people().ruleOne).edit()
            verify(page.addressSheet.opened || page.addressSheet.visible)
            page.store.setDraft("port", "8443")
            page.addressSheet.accept()
            break
        case "removeAddress":
            ctx = { addonName: "Local Channels" }
            child("liveSetupAddress:" + people().ruleOne).remove()
            break
        case "vpnOff":
            ctx = { name: "" }
            child("liveSetupProtect").chooseMode("off")
            break
        case "fallbackOn":
            ctx = {}
            child("liveSetupProtect").chooseFallback(true)
            break
        }
        tryVerify(function() { return page.question.opened }, 1000, "the question is up")
        var q = words().question(data.kind, ctx)
        compare(page.question.title, q.title)
        compare(page.question.message, q.message)
        compare(page.question.confirmText, q.confirmText)
        var cancel = findChild(page.question.contentItem, "confirmCancel")
        verify(cancel !== null)
        tryVerify(function() { return cancel.activeFocus }, 1000, "Cancel has the keyboard")
        compare(asked(m), [], "nothing sent before the answer")
        page.question.accept()
        compare(count(asked(m), data.op), 1, "exactly one request: " + asked(m).join(","))
        compare(asked(m).filter(function(one) {
            return one !== "fetchLiveEgressStatus"
        }).length, 1)
    }

    function test_no_question_before_a_change_that_takes_nothing_away_data() {
        return [{ tag: "turn on", kind: "turnOn", op: "setExtensionInstanceEnabled" },
                { tag: "add an address", kind: "add", op: "destinationRuleCreate" },
                { tag: "can watch", kind: "who", choice: "watch", op: "grantSet" },
                { tag: "can only browse", kind: "who", choice: "browse", op: "grantSet" },
                { tag: "can't see", kind: "who", choice: "none", op: "grantRevoke" },
                { tag: "always use the VPN", kind: "require", op: "updateLiveEgressPolicy" },
                { tag: "use the VPN when it works, from always", kind: "prefer", op: "updateLiveEgressPolicy" },
                { tag: "another VPN", kind: "vpn", op: "updateLiveEgressPolicy" },
                { tag: "play without it switched off", kind: "fallbackOff", op: "updateLiveEgressPolicy" }]
    }
    function test_no_question_before_a_change_that_takes_nothing_away(data) {
        // "When it works" from "Always" for everyone, where the server's own settings ask for
        // nothing (a choice weaker than those is never sent).
        apiClient.world = apiClient.sampleWorld(data.kind === "turnOn" ? { copyOff: true }
                                                : data.kind === "prefer" ? { serverAsks: "off", everyone: "require_protected" } : {})
        if (data.kind === "vpn") {
            egressWorld(function(e) { e.profiles.push({ id: "home-wg", name: "Home WireGuard", kind: "wireguard", selectableByProfiles: true }) })
        }
        shown()
        var m = mark()
        switch (data.kind) {
        case "turnOn":
            mouseClick(child("liveSetupTurnOn", child("liveSetupAddon:" + local())))
            break
        case "add":
            page.showGroup("addresses")
            settle()
            m = mark()
            mouseClick(reveal(child("liveSetupAddAddress")))
            verify(page.addressSheet.opened || page.addressSheet.visible)
            page.store.setDraft("host", "streams.example.org")
            page.store.touchDraft("host")
            verify(page.store.draftReady, JSON.stringify(page.store.draftProblems))
            page.addressSheet.accept()
            break
        case "who":
            mouseClick(child("liveSetupChange", child("liveSetupPerson:" + people().kidsProfile)))
            tryVerify(function() { return page.whoSheet.opened }, 1000)
            page.whoSheet.choice = data.choice
            page.whoSheet.save()
            break
        case "require":
            child("liveSetupProtect").chooseMode("require_protected")
            break
        case "prefer":
            child("liveSetupProtect").chooseMode("prefer_protected")
            break
        case "vpn":
            child("liveSetupVpn").picked("home-wg")
            break
        case "fallbackOff":
            child("liveSetupProtect").chooseFallback(false)
            break
        }
        verify(!page.question.opened && !page.question.visible, "no question")
        compare(count(asked(m), data.op), 1, "sent at once: " + asked(m).join(","))
    }

    function test_cancel_and_escape_on_a_question_send_nothing() {
        shown()
        var m = mark()
        child("liveSetupAddon:" + local()).askTurnOff()
        tryVerify(function() { return page.question.opened }, 1000)
        mouseClick(findChild(page.question.contentItem, "confirmCancel"))
        tryVerify(function() { return !page.question.visible }, 1000)
        child("liveSetupAddon:" + local()).askTurnOff()
        tryVerify(function() { return page.question.opened }, 1000)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !page.question.visible }, 1000)
        pass()
        compare(asked(m), [], "nothing sent")
    }

    function test_a_second_change_while_one_is_out_says_wait_where_it_was_pressed() {
        shown({ world: { watching: 1 } })
        page.store.stop(people().sessionOne)
        var m = mark()
        child("liveSetupAddon:" + local()).askTurnOff()
        tryVerify(function() { return page.question.opened }, 1000)
        page.question.accept()
        waitForRendering(page)
        compare(child("liveSetupRowNoteText", child("liveSetupAddon:" + local())).text, words().waitOther)
        child("liveSetupProtect").chooseMode("require_protected")
        waitForRendering(page)
        compare(child("liveSetupProtectNoteText").text, words().waitOther)
        compare(asked(m), [], "nothing sent")
    }

    function test_a_row_keeps_its_place_and_its_fold_through_a_read() {
        shown({ world: { watching: 1, faults: 1 } })
        var playback = child("liveSetupPlayback:" + people().sessionOne)
        var faultRow = rowsIn(group("watching")).filter(function(n) { return n.indexOf("liveSetupFault:") === 0 })[0]
        var fault = child(faultRow)
        var playbackFold = child("liveSetupPlaybackFold", playback)
        var faultFold = child("liveSetupFaultFold", fault)
        mouseClick(playbackFold)
        mouseClick(faultFold)
        verify(foldToggleOpen(playbackFold))
        verify(foldToggleOpen(faultFold))
        // One more playback starts on the server.
        var w = apiClient.world
        var more = JSON.parse(JSON.stringify(w.sessions[0]))
        more.sessionId = people().sessionTwo
        more.profileId = people().ownerProfile
        w.sessions.push(more)
        apiClient.world = w
        page.refreshNow()
        settle()
        waitForRendering(page)
        verify(child("liveSetupPlayback:" + people().sessionOne) === playback, "the same row")
        verify(child(faultRow) === fault, "the same fault row")
        verify(foldToggleOpen(playbackFold), "its fold still open")
        verify(foldToggleOpen(faultFold))
        verify(visibleNow(child("liveSetupPlayback:" + people().sessionTwo)), "the new row in its place")
    }

    function test_a_half_typed_address_is_kept_when_the_page_reads_again() {
        shown({ world: { rules: 1 } })
        page.showGroup("addresses")
        settle()
        mouseClick(child("liveSetupAddAddress"))
        tryVerify(function() { return page.addressSheet.opened }, 1000)
        var host = findChild(page.addressSheet.contentItem, "liveSetupAddressHost")
        verify(host !== null)
        page.store.setDraft("host", "half.exam")
        page.store.setDraft("path", "/li")
        page.refreshNow()
        settle()
        compare(page.store.draft.host, "half.exam")
        compare(host.text, "half.exam", "the field holds what was typed")
        compare(findChild(page.addressSheet.contentItem, "liveSetupAddressPath").text, "/li")
        verify(page.addressSheet.opened)
    }

    function test_a_change_cut_off_by_a_sign_in_change_closes_everything_and_says_nothing() {
        shown({ world: { watching: 1 } })
        mouseClick(child("liveSetupFold_addresses"))
        settle()
        mouseClick(child("liveSetupChange", child("liveSetupPerson:" + people().kidsProfile)))
        tryVerify(function() { return page.whoSheet.opened }, 1000)
        page.whoSheet.choice = "browse"
        page.whoSheet.save()
        verify(page.store.sheetBusy, "the sheet's change is out")
        page.confirm(words().question("stop", { name: "Kids" }))
        tryVerify(function() { return page.question.opened }, 1000)
        var dropped = 0
        var dropSheet = page.store.dropSheet
        page.store.sheetNoteChanged.connect(function() { dropped += 1 })
        verify(apiClient.changeProfile(people().ownerProfile))
        verify(!page.whoSheet.visible, "the sheet closed at once")
        verify(!page.question.visible, "the question closed at once")
        compare(page.foldOpen, {}, "the folds closed")
        settle()
        waitForRendering(page)
        verify(!page.isOpen("addresses"))
        var rows = rowsIn(page)
        for (var i = 0; i < rows.length; ++i) {
            var note = findChild(child(rows[i]), "liveSetupRowNote")
            verify(note === null || !visibleNow(note), rows[i] + " says nothing afterwards")
        }
        compare(page.store.sheetNote, {})
    }

    function test_a_menu_is_closed_when_the_store_starts_anew() {
        shown()
        var more = child("liveSetupAddonMore", child("liveSetupAddon:" + local()))
        more.openMenu()
        tryVerify(function() { return more.open }, 1000)
        verify(apiClient.changeProfile(people().ownerProfile))
        verify(!more.open, "the menu closed")
    }

    function test_a_sheet_closes_when_the_store_says_it_succeeded() {
        shown({ world: { watching: 1 } })
        mouseClick(child("liveSetupChange", child("liveSetupPerson:" + people().kidsProfile)))
        tryVerify(function() { return page.whoSheet.opened }, 1000)
        page.whoSheet.choice = "watch"
        page.whoSheet.save()
        answerOp("grantSet")
        tryVerify(function() { return !page.whoSheet.visible }, 1000, "closed on success")
        waitForRendering(page)
        var line = child("liveSetupRowLine", child("liveSetupPerson:" + people().kidsProfile)).text
        verify(line.indexOf("can watch") >= 0, "the row says what was set: " + line)
    }

    function test_refresh_by_the_toolbar_names() {
        open()
        compare(page.store.state, "loading")
        verify(!page.refreshShown, "loading: no")
        compare(page.refreshLabel, "Refresh Live TV set-up")
        compare(page.refreshLabel, words().refreshName)
        verify(typeof page.refreshNow === "function")
        settle()
        verify(page.refreshShown, "shown: yes")
        verify(!page.refreshBusy)
        var m = mark()
        page.refreshNow()
        verify(asked(m).length > 0, "the store's read")
        verify(page.refreshBusy, "busy follows it")
        settle()
        verify(!page.refreshBusy)
        apiClient.changeRights([])
        pass()
        compare(page.store.state, "none")
        verify(!page.refreshShown, "none: no")
        teardown()
        verify(apiClient.person("owner"))
        apiClient.liveOff = true
        open()
        settle()
        compare(page.store.state, "off")
        verify(page.refreshShown, "off: yes")
    }

    // ---------------- the narrow window and what wraps ----------------

    function test_the_narrow_window_has_one_column_and_cuts_nothing() {
        shown({ narrow: true, world: { watching: 2, faults: 7, twoAddOns: true, rules: 2 } })
        page.showGroup("addresses")
        settle()
        page.showGroup("keys")
        settle()
        waitForRendering(page)
        compare(page.width, 768)
        compare(page.margin, 16)
        compare(page.contentW, 736)
        verify(!page.twoColumns)
        compare(page.leftW, 736)
        var keys = ["sources", "who", "watching", "protect", "addresses", "keys"]
        var lastBottom = -1
        for (var i = 0; i < keys.length; ++i) {
            var g = group(keys[i])
            compare(g.x, 16, keys[i] + " in the one column")
            compare(g.width, 736)
            verify(g.y > lastBottom, keys[i] + " under the one before")
            lastBottom = g.y + g.height
        }
        compare(page.scroller.contentWidth, page.scroller.width, "no horizontal scroll")
        // Every visible item's right edge within the page.
        var worst = ""
        function walk(at) {
            if (!at.visible) {
                return
            }
            var right = at.mapToItem(page, at.width, 0).x
            if (at.width > 0 && right > page.width + 0.5 && worst === "") {
                worst = String(at.objectName || at) + " at " + right
            }
            for (var k = 0; k < at.children.length; ++k) {
                walk(at.children[k])
            }
        }
        walk(page.scroller.contentItem)
        compare(worst, "", "nothing past the page's edge")
        // The sheets within the window.
        mouseClick(child("liveSetupAddAddress"))
        tryVerify(function() { return page.addressSheet.opened }, 1000)
        verify(page.addressSheet.height <= testWindow.height, "the sheet within the window")
        verify(page.addressSheet.width <= testWindow.width)
        page.addressSheet.close()
    }

    function test_long_names_keys_and_addresses_wrap() {
        var longName = "A very long name for an add-on that brings Live TV, written out so that it never fits on one line at all"
        longName = (longName + " and more").substring(0, 120)
        var w = apiClient.sampleWorld({ rules: 1 })
        w.providers[0].name = longName
        w.rules[local()][0].host = "a-very-long-address-with-no-spaces-at-all-that-must-break-anywhere-" + "x".repeat(40) + ".example.org"
        w.keys.envelope = "k".repeat(32)
        w.keys.held.envelope = ["k".repeat(32), "env-2"]
        apiClient.world = w
        shown()
        page.showGroup("addresses")
        settle()
        page.showGroup("keys")
        settle()
        waitForRendering(page)
        var addon = child("liveSetupAddon:" + local())
        var title = child("liveSetupRowTitle", addon)
        compare(title.text, longName)
        verify(title.lineCount > 1, "the name wraps")
        var line = child("liveSetupRowLine", addon)
        var wordsEnd = (line.visible ? line.mapToItem(addon, 0, line.height) : title.mapToItem(addon, 0, title.height)).y
        verify(addon.height >= wordsEnd + 11, "the row grows for its words: nothing is cut")
        compare(title.elide, Text.ElideNone)
        var address = child("liveSetupAddress:" + people().ruleOne)
        verify(child("liveSetupRowTitle", address).lineCount > 1, "the address wraps")
        var key = child("liveSetupKey:envelope")
        verify(child("liveSetupRowLine", key).text.indexOf("k".repeat(32)) >= 0, "the key's whole name")
    }

    // ---------------- the keyboard ----------------

    function test_the_page_takes_the_keyboard_when_opened_and_rings_nothing_data() {
        return [{ tag: "the top", group: "" }, { tag: "Protect Live TV", group: "protect" }]
    }
    function test_the_page_takes_the_keyboard_when_opened_and_rings_nothing(data) {
        elsewhere.forceActiveFocus()
        open({ group: data.group })
        tryVerify(function() { return page.activeFocus }, 1000)
        compare(keyboard(), page, "the page itself, no control")
        settle()
        compare(keyboard(), page, "still the page after the reads")
    }

    function test_tab_walks_the_page_in_the_order_of_its_groups() {
        shown({ world: { watching: 1, faults: 1, rules: 1 } })
        page.showGroup("addresses")
        settle()
        page.showGroup("keys")
        settle()
        page.forceActiveFocus()
        var order = ["sources", "who", "watching", "protect", "addresses", "keys"]
        var walked = []
        for (var i = 0; i < 120; ++i) {
            keyClick(Qt.Key_Tab)
            var at = keyboard()
            if (!inPage(at)) {
                break
            }
            walked.push(groupOf(at))
        }
        verify(walked.length > 10, "Tab stops on the page's controls: " + walked.length)
        for (var g = 0; g < order.length; ++g) {
            verify(walked.indexOf(order[g]) >= 0, "Tab reaches " + order[g])
        }
        for (var n = 1; n < walked.length; ++n) {
            verify(order.indexOf(walked[n]) >= order.indexOf(walked[n - 1]),
                   "in the order of the groups: " + walked.join(" "))
        }
        // Backtab walks it the other way.
        var back = []
        for (var j = 0; j < 120; ++j) {
            keyClick(Qt.Key_Backtab)
            var b = keyboard()
            if (!inPage(b) || b === page) {
                break
            }
            back.push(groupOf(b))
        }
        verify(back.length > 10)
        for (var k = 1; k < back.length; ++k) {
            verify(order.indexOf(back[k]) <= order.indexOf(back[k - 1]), "the other way: " + back.join(" "))
        }
    }

    function test_the_arrows_do_only_what_the_kit_does() {
        shown({ world: { watching: 1, serverAsks: "off", everyone: "prefer_protected" } })
        var stop = child("liveSetupStop", child("liveSetupPlayback:" + people().sessionOne))
        stop.forceActiveFocus()
        var y = page.scroller.contentY
        keyClick(Qt.Key_Down)
        compare(keyboard(), stop, "Down on a button moves nothing")
        compare(page.scroller.contentY, y)
        var head = child("liveSetupFold_addresses")
        head.forceActiveFocus()
        keyClick(Qt.Key_Down)
        compare(keyboard(), head, "nor on a fold's head")
        // "For whom": Left and Right choose.
        var whom = child("liveSetupWhom")
        whom.forceActiveFocus()
        keyClick(Qt.Key_Right)
        compare(page.store.whomIndex, 1)
        verify(page.store.whom !== "", "a profile chosen")
        keyClick(Qt.Key_Left)
        compare(page.store.whom, "")
        // "VPN to use" opens its menu with Down; Up and Down move in it.
        var vpn = child("liveSetupVpn")
        vpn.forceActiveFocus()
        keyClick(Qt.Key_Down)
        tryVerify(function() { return vpn.open }, 1000, "Down opens the menu")
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !vpn.menuShowing }, 1000)
        // The More opens with Down.
        var more = child("liveSetupAddonMore", child("liveSetupAddon:" + local()))
        child("moreButton", more).forceActiveFocus()
        keyClick(Qt.Key_Down)
        tryVerify(function() { return more.open }, 1000)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !more.menuShowing }, 1000)
        // The three choices of the VPN rule: nothing chosen by an arrow; Space asks it.
        var off = child("liveSetupMode_off")
        off.forceActiveFocus()
        var m = mark()
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Up)
        compare(keyboard(), off)
        compare(asked(m), [])
        keyClick(Qt.Key_Space)
        tryVerify(function() { return page.question.opened }, 1000, "Off asks first")
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !page.question.visible }, 1000)
        compare(asked(m), [])
    }

    function test_escape_closes_a_sheet_a_menu_and_a_question_and_nothing_else() {
        shown({ world: { watching: 1 } })
        var change = child("liveSetupChange", child("liveSetupPerson:" + people().kidsProfile))
        mouseClick(change)
        tryVerify(function() { return page.whoSheet.opened }, 1000)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !page.whoSheet.visible }, 1000, "Escape closes the sheet")
        child("liveSetupPlayback:" + people().sessionOne).askStop()
        tryVerify(function() { return page.question.opened }, 1000)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !page.question.visible }, 1000, "and the question")
        var more = child("liveSetupAddonMore", child("liveSetupAddon:" + local()))
        child("moreButton", more).forceActiveFocus()
        keyClick(Qt.Key_Down)
        tryVerify(function() { return more.open }, 1000)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !more.open }, 1000, "and the menu")
        tryVerify(function() { return !more.menuShowing }, 1000)
        // On the page itself, nothing.
        page.forceActiveFocus()
        keyClick(Qt.Key_Escape)
        compare(stack.depth, 2, "the page stays")
        compare(stack.currentItem, page)
        // On an open fold, nothing.
        var fold = child("liveSetupPlaybackFold", child("liveSetupPlayback:" + people().sessionOne))
        mouseClick(fold)
        verify(foldToggleOpen(fold))
        fold.forceActiveFocus()
        keyClick(Qt.Key_Escape)
        verify(foldToggleOpen(fold), "the fold stays open")
    }

    function test_the_keyboard_goes_back_to_the_button_that_opened_a_sheet() {
        shown({ world: { watching: 1, rules: 1 } })
        page.showGroup("addresses")
        settle()
        page.showGroup("keys")
        settle()
        var cases = [
            [child("liveSetupChange", child("liveSetupPerson:" + people().kidsProfile)), page.whoSheet],
            [child("liveSetupEdit", child("liveSetupAddress:" + people().ruleOne)), page.addressSheet],
            [child("liveSetupKeyChange", child("liveSetupKey:envelope")), page.keySheet]
        ]
        for (var i = 0; i < cases.length; ++i) {
            var button = cases[i][0], sheet = cases[i][1]
            button.forceActiveFocus()
            keyClick(Qt.Key_Space)
            tryVerify(function() { return sheet.opened }, 1000, "opened from the keyboard")
            keyClick(Qt.Key_Escape)
            tryVerify(function() { return !sheet.visible }, 1000)
            tryCompare(testWindow, "activeFocusItem", button, 1000, "back on the button that opened it")
        }
        var more = child("liveSetupAddonMore", child("liveSetupAddon:" + local()))
        var moreButton = child("moreButton", more)
        moreButton.forceActiveFocus()
        keyClick(Qt.Key_Down)
        tryVerify(function() { return more.open }, 1000)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !more.menuShowing }, 1000)
        tryCompare(testWindow, "activeFocusItem", moreButton, 1000, "back on the More")
    }

    function test_a_row_that_goes_with_the_keyboard_leaves_it_on_the_page() {
        shown({ world: { watching: 1, faults: 7, rules: 1 } })
        // A stopped playback.
        var stop = child("liveSetupStop", child("liveSetupPlayback:" + people().sessionOne))
        stop.forceActiveFocus()
        keyClick(Qt.Key_Space)
        tryVerify(function() { return page.question.opened }, 1000)
        page.question.accept()
        tryCompare(testWindow, "activeFocusItem", stop, 1000)
        answerOp("sessionTerminate")
        settle()
        compare(findChild(page, "liveSetupPlayback:" + people().sessionOne), null, "the row has gone")
        tryCompare(testWindow, "activeFocusItem", page, 1000, "the page itself holds it")
        // "Show all (N)" pressed.
        var showAll = child("liveSetupShowAllFaults")
        showAll.forceActiveFocus()
        keyClick(Qt.Key_Space)
        waitForRendering(page)
        verify(!visibleNow(showAll))
        tryCompare(testWindow, "activeFocusItem", page, 1000, "the page itself after Show all")
        // A removed address.
        page.showGroup("addresses")
        settle()
        var remove = child("liveSetupRemove", child("liveSetupAddress:" + people().ruleOne))
        remove.forceActiveFocus()
        keyClick(Qt.Key_Space)
        tryVerify(function() { return page.question.opened }, 1000)
        page.question.accept()
        tryCompare(testWindow, "activeFocusItem", remove, 1000)
        answerOp("destinationRuleDelete")
        settle()
        compare(findChild(page, "liveSetupAddress:" + people().ruleOne), null)
        tryCompare(testWindow, "activeFocusItem", page, 1000, "the page itself after the removal")
    }

    function test_coming_back_into_sight_gives_the_keyboard_back_only_when_nobody_has_it() {
        shown()
        var turnOff = child("moreButton", child("liveSetupAddonMore", child("liveSetupAddon:" + local())))
        // The frame gives the control back: the page leaves it there.
        frame.giveBack = true
        frame.backTo = turnOff
        place.visible = false
        host.forceActiveFocus()
        place.visible = true
        tryVerify(function() { return frame.calls.length > 0 }, 1000, "the frame was asked first")
        tryCompare(testWindow, "activeFocusItem", turnOff, 1000)
        wait(20)
        compare(keyboard(), turnOff, "the page leaves the keyboard where the frame put it")
        // The frame gives nothing back and nobody has the keyboard: the page takes it.
        frame.giveBack = false
        place.visible = false
        host.forceActiveFocus()
        place.visible = true
        tryCompare(testWindow, "activeFocusItem", page, 1000, "the page takes it")
        // Another control holds it: the page leaves it.
        place.visible = false
        elsewhere.forceActiveFocus()
        place.visible = true
        wait(20)
        pass()
        compare(keyboard(), elsewhere, "the page leaves it with whoever has it")
    }

    function test_on_top_again_takes_the_keyboard_only_when_nobody_has_it() {
        shown()
        stack.push(overMaker, {}, StackView.Immediate)
        tryCompare(page, "visible", false)
        host.forceActiveFocus()
        stack.pop(StackView.Immediate)
        tryCompare(testWindow, "activeFocusItem", page, 1000, "nobody had it: the page takes it")
        stack.push(overMaker, {}, StackView.Immediate)
        tryCompare(page, "visible", false)
        elsewhere.forceActiveFocus()
        stack.pop(StackView.Immediate)
        wait(20)
        pass()
        compare(keyboard(), elsewhere, "someone had it: the page leaves it")
    }

    function test_nothing_is_asked_while_out_of_sight() {
        open({ hidden: true })
        pass()
        compare(asked(), [], "nothing before the page is in sight")
        place.visible = true
        tryCompare(page, "visible", true)
        compare(asked().length, 5)
    }

    // ---------------- what is measured, and the roads in and out ----------------

    // An item's box in another item's frame.
    function boxIn(item, to) {
        var at = item.mapToItem(to, 0, 0)
        return { x: at.x, y: at.y, w: item.width, h: item.height }
    }
    function overlaps(a, b) {
        return a.w > 0 && a.h > 0 && b.w > 0 && b.h > 0
            && a.x < b.x + b.w - 0.5 && b.x < a.x + a.w - 0.5 && a.y < b.y + b.h - 0.5 && b.y < a.y + a.h - 0.5
    }
    function shownWithin(item, top) {
        for (var at = item; at !== null && at !== undefined && at !== top; at = at.parent) {
            if (!at.visible || at.opacity === 0) {
                return false
            }
        }
        return true
    }
    // What is wrong in one row: its words under its status word or a button, the status word and
    // the buttons over each other, a part outside the row, a title wider than its words.
    function rowFaults(row) {
        var faults = []
        var name = String(row.objectName)
        var title = findChild(row, "liveSetupRowTitle")
        var body = title.parent
        var bodyBox = { x: body.x, y: body.y, w: body.width, h: body.implicitHeight }
        if (title.contentWidth > body.width + 0.5) {
            faults.push(name + ": the title is wider than its words")
        }
        var trail = []
        var names = ["liveSetupRowStatus", "liveSetupTurnOn", "liveSetupAddonMore", "liveSetupChange", "liveSetupStop",
                     "liveSetupEdit", "liveSetupRemove", "liveSetupKeyChange"]
        for (var n = 0; n < names.length; ++n) {
            var one = findChild(row, names[n])
            if (one !== null && shownWithin(one, row)) {
                trail.push({ name: names[n], box: boxIn(one, row) })
            }
        }
        for (var i = 0; i < trail.length; ++i) {
            var b = trail[i].box
            if (overlaps(b, bodyBox)) {
                faults.push(name + ": " + trail[i].name + " over the words")
            }
            if (b.x < -0.5 || b.x + b.w > row.width + 0.5 || b.y < -0.5 || b.y + b.h > row.height + 0.5) {
                faults.push(name + ": " + trail[i].name + " outside the row")
            }
            for (var j = i + 1; j < trail.length; ++j) {
                if (overlaps(b, trail[j].box)) {
                    faults.push(name + ": " + trail[i].name + " over " + trail[j].name)
                }
            }
        }
        var kids = row.children
        for (var k = 0; k < kids.length; ++k) {
            if (kids[k].visible && kids[k].height > 0
                    && (kids[k].y + kids[k].height > row.height + 0.5 || kids[k].x + kids[k].width > row.width + 0.5)) {
                faults.push(name + ": " + String(kids[k].objectName || kids[k]) + " cut by the row")
            }
        }
        return faults
    }
    // Two parts of group 4 that sit side by side or one under the other.
    function apartIn(top, first, second) {
        var a = findChild(top, first), b = findChild(top, second)
        if (a === null || b === null || !shownWithin(a, top) || !shownWithin(b, top)) {
            return ""
        }
        return overlaps(boxIn(a, top), boxIn(b, top)) ? first + " over " + second : ""
    }
    function longWorld() {
        var w = apiClient.sampleWorld({ watching: 2, faults: 7, twoAddOns: true, rules: 2 })
        w.providers[0].name = "A very long name for an add-on that brings Live TV, written out so that it never fits on one line"
        w.rules[local()][0].host = "a-very-long-address-with-no-spaces-at-all-that-must-break-anywhere-" + "x".repeat(40) + ".example.org"
        w.keys.envelope = "k".repeat(32)
        w.keys.held.envelope = ["k".repeat(32), "env-2"]
        for (var i = 0; i < w.household.length; ++i) {
            if (w.household[i].id === people().kidsProfile) {
                w.household[i].display_name = "The children's profile with a name long enough to wrap"
            }
        }
        return w
    }

    function test_nothing_overlaps_and_nothing_is_cut_data() {
        return [{ tag: "the narrow window", narrow: true }, { tag: "a wide window", narrow: false }]
    }
    function test_nothing_overlaps_and_nothing_is_cut(data) {
        apiClient.world = longWorld()
        shown({ narrow: data.narrow })
        page.showGroup("addresses")
        settle()
        page.showGroup("keys")
        settle()
        waitForRendering(page)
        var rows = rowsIn(page)
        verify(rows.length >= 12, "rows of every group: " + rows.length)
        var faults = []
        for (var r = 0; r < rows.length; ++r) {
            faults = faults.concat(rowFaults(child(rows[r])))
        }
        // Group 4: its words beside its controls, never under them.
        var protect = group("protect")
        var pairs = [["liveSetupFallbackHelp", "liveSetupFallback"], ["liveSetupVpnLine", "liveSetupVpn"],
                     ["liveSetupWhomSentence", "liveSetupWhom"], ["liveSetupWhomSentence", "liveSetupWhomChoice"],
                     ["liveSetupModeTitle", "liveSetupMode_off"], ["liveSetupGroupStatus", "sectionTitle"]]
        for (var p = 0; p < pairs.length; ++p) {
            var wrong = apartIn(protect, pairs[p][0], pairs[p][1])
            if (wrong !== "") {
                faults.push(wrong)
            }
        }
        // The groups one under another in a column, never over each other.
        var keys = ["sources", "who", "watching", "protect", "addresses", "keys"]
        for (var a = 0; a < keys.length; ++a) {
            for (var b = a + 1; b < keys.length; ++b) {
                if (overlaps(boxIn(group(keys[a]), page), boxIn(group(keys[b]), page))) {
                    faults.push("group " + keys[a] + " over group " + keys[b])
                }
            }
        }
        var rarely = child("liveSetupRarely")
        for (var c = 0; c < keys.length; ++c) {
            if (overlaps(boxIn(rarely, page), boxIn(group(keys[c]), page))) {
                faults.push("\"Rarely needed\" over group " + keys[c])
            }
        }
        compare(faults, [], "nothing over anything, nothing cut")
        // The status word of group 4's title stands right of the title's words.
        var status = child("liveSetupGroupStatus", protect)
        var title = child("sectionTitle", protect)
        verify(boxIn(title, protect).x + title.contentWidth <= boxIn(status, protect).x + 0.5, "the title's words end before its status word")
    }

    function test_typing_in_the_address_sheet_goes_on_where_it_was_after_a_refresh() {
        shown({ world: { rules: 1 } })
        page.showGroup("addresses")
        settle()
        mouseClick(child("liveSetupAddAddress"))
        tryVerify(function() { return page.addressSheet.opened }, 1000)
        var host = findChild(page.addressSheet.contentItem, "liveSetupAddressHost")
        verify(host !== null)
        host.takeFocus()
        tryVerify(function() { return host.focused }, 1000)
        var typed = "half.ex"
        for (var i = 0; i < typed.length; ++i) {
            keyClick(typed.charAt(i))
        }
        compare(page.store.draft.host, "half.ex")
        page.refreshNow()
        settle()
        verify(page.addressSheet.opened, "the sheet stays open")
        verify(host.focused, "the field keeps the keyboard")
        keyClick("a")
        keyClick("m")
        compare(host.text, "half.exam", "the typing goes on at the end")
        compare(page.store.draft.host, "half.exam")
        // A change elsewhere and its reads do not touch the draft either.
        verify(page.store.turnOff(local()))
        answerOp("providerDisable")
        settle()
        compare(host.text, "half.exam")
        verify(page.addressSheet.opened)
    }

    function test_a_sheet_open_at_a_sign_out_closes_at_once_and_keeps_nothing() {
        shown({ world: { rules: 1 } })
        page.showGroup("addresses")
        settle()
        mouseClick(child("liveSetupAddAddress"))
        tryVerify(function() { return page.addressSheet.opened }, 1000)
        page.store.setDraft("host", "half.exam")
        var m = mark()
        apiClient.forgetSignIn()
        pass()
        verify(!page.addressSheet.visible, "the sheet closed")
        compare(page.store.draft, {}, "the half-typed address goes with the sign-in")
        compare(page.store.state, "signedOut")
        verify(!visibleNow(group("sources")), "nothing shown")
        verify(!page.refreshShown)
        compare(asked(m), [], "nothing asked")
    }

    Component { id: keeperMaker; Live.LiveSetupKeeper {} }
    function test_back_while_a_change_is_out_lets_it_go_and_leaves_no_note() {
        var keeper = createTemporaryObject(keeperMaker, testCase)
        apiClient.world = apiClient.sampleWorld({ watching: 1 })
        place = placeMaker.createObject(host, { visible: true })
        stack = stackMaker.createObject(place)
        stack.frame = frame
        stack.push(baseMaker, {}, StackView.Immediate)
        page = stack.push(pageMaker, { stackView: stack, group: "", keeper: keeper }, StackView.Immediate)
        tryCompare(page, "visible", true)
        settle()
        mouseClick(child("liveSetupChange", child("liveSetupPerson:" + people().kidsProfile)))
        tryVerify(function() { return page.whoSheet.opened }, 1000)
        page.whoSheet.choice = "browse"
        page.whoSheet.save()
        var id = liveOut("grantSet")
        verify(id > 0, "the change is out")
        // Back, with the sheet still open and busy.
        page.store.active = false
        stack.pop(StackView.Immediate)
        page = null
        wait(0)
        wait(0)
        compare(stack.depth, 1)
        liveApiClient.answerAdmin(id)
        pass()
        compare(keeper.noteOf(local(), people().kidsProfile), "", "a change whose page was closed leaves no note")
    }

    // A group of addresses the server refused this person offers nothing to add: the press could
    // only be refused again. A group whose read failed for another reason still offers it.
    function test_a_refused_address_group_offers_no_address_to_add() {
        shown({ world: { rules: 1 } })
        page.showGroup("addresses")
        pass()
        failOp("destinationRules", liveApiClient.serverError("LIVE_CAPABILITY_REQUIRED", "The active profile cannot manage Live.",
                                                             false, { status: 403 }))
        settle()
        waitForRendering(page)
        compare(page.store.groupState("addresses"), "notAllowed")
        var g = group("addresses")
        verify(visibleNow(child("liveSetupGroupFailed", g)), "it says it was refused")
        var add = findChild(g, "liveSetupAddAddress")
        verify(add === null || !visibleNow(add), "no \"Add an address…\" under a refused group")
        // Another failure of the read: the add-on is known, an address can still be added.
        teardown()
        init()
        shown({ world: { rules: 1 } })
        page.showGroup("addresses")
        pass()
        failOp("destinationRules", liveApiClient.unavailable())
        settle()
        waitForRendering(page)
        compare(page.store.groupState("addresses"), "failed")
        verify(visibleNow(child("liveSetupAddAddress", group("addresses"))), "offered under a failed read")
    }

    // The busy mark of a choice of "When to use the VPN" stands on the rule it was asked for:
    // looking at another person's rule meanwhile shows no busy mark there.
    function test_the_busy_choice_is_marked_only_on_the_rule_it_was_asked_for() {
        shown()
        var protect = child("liveSetupProtect")
        protect.chooseMode("require_protected")
        compare(page.store.protectBusy, "mode")
        function spinning() {
            var marks = []
            function walk(at) {
                if (String(at.objectName) === "liveSetupModeBusy" && visibleNow(at)) {
                    marks.push(at)
                }
                for (var i = 0; i < at.children.length; ++i) {
                    walk(at.children[i])
                }
            }
            walk(protect)
            return marks.length
        }
        compare(spinning(), 1, "the choice asked for is busy")
        page.store.chooseWhom(people().kidsProfile)
        waitForRendering(page)
        compare(spinning(), 0, "another person's rule is not the one being saved")
        page.store.chooseWhom("")
        waitForRendering(page)
        compare(spinning(), 1, "back on everyone's rule, the mark is there again")
    }

    // A More whose only item was "Turn off for everyone…" goes once the add-on is off. If it held
    // the keyboard (given back to it by the question), the page itself takes it.
    function test_a_more_that_goes_with_the_keyboard_leaves_it_on_the_page() {
        apiClient.listsOff = true
        shown()
        var row = child("liveSetupAddon:" + local())
        var more = child("liveSetupAddonMore", row)
        verify(visibleNow(more), "the owner may turn the nameless add-on off")
        var moreButton = child("moreButton", more)
        moreButton.forceActiveFocus()
        row.askTurnOff()
        tryVerify(function() { return page.question.opened }, 1000)
        page.question.accept()
        tryCompare(testWindow, "activeFocusItem", moreButton, 1000, "the question gives the keyboard back to the More")
        answerOp("providerDisable")
        settle()
        waitForRendering(page)
        verify(!visibleNow(more), "nothing left in the More: it goes")
        tryCompare(testWindow, "activeFocusItem", page, 1000, "the page itself holds the keyboard")
    }

    function test_the_frames_road_from_out_of_sight_opens_at_protect_with_the_keyboard() {
        elsewhere.forceActiveFocus()
        open({ narrow: true, hidden: true, group: "protect", world: { watching: 3, faults: 3 } })
        compare(keyboard(), elsewhere, "nothing taken while out of sight")
        // As the frame does it: pushed while the place is hidden, then the place shown, then the
        // page shown at its group and given the keyboard.
        place.visible = true
        page.showGroup("protect")
        page.forceActiveFocus()
        settle()
        var before = page.scroller.contentY
        page.keepWish()
        waitForRendering(page)
        var g = group("protect")
        compare(page.scroller.contentY, sightFrom(g, before), "group 4 brought into sight, no further")
        verify(wholeInSight(g))
        verify(page.scroller.contentY > 0)
        compare(keyboard(), page, "the page itself holds the keyboard")
        compare(count(asked(), "egress"), 1, "its rule read once")
    }

    // In this Qt a control that hides keeps the keyboard and the window tells nobody. The page
    // takes the keyboard whenever what it draws changes under it, so no key acts on a control
    // out of sight.
    function test_a_control_that_hides_under_the_keyboard_gives_it_to_the_page_data() {
        return [{ tag: "the fall-back switch", control: "liveSetupFallback", key: Qt.Key_Space },
                { tag: "the choice of VPN", control: "liveSetupVpn", key: Qt.Key_Down }]
    }
    function test_a_control_that_hides_under_the_keyboard_gives_it_to_the_page(data) {
        shown()
        var control = child(data.control)
        verify(visibleNow(control), "shown for everyone")
        control.forceActiveFocus()
        verify(control.activeFocus)
        // Another person chosen with the pointer: that person's rule is "Off", and the control hides.
        var m = mark()
        child("liveSetupWhom").picked(1)
        compare(page.store.rule.mode, "off")
        waitForRendering(page)
        verify(!visibleNow(control), "hidden for that person")
        tryCompare(testWindow, "activeFocusItem", page, 1000, "the page itself holds the keyboard")
        keyClick(data.key)
        wait(100)
        verify(!page.question.opened && !page.question.visible, "no question for a control out of sight")
        if (data.control === "liveSetupVpn") {
            verify(!control.menuShowing, "no menu for a control out of sight")
        }
        compare(asked(m), [], "nothing sent")
    }

    function test_turn_on_that_hides_after_its_success_gives_the_keyboard_to_the_page() {
        shown({ world: { copyOff: true } })
        var row = child("liveSetupAddon:" + local())
        var turnOn = child("liveSetupTurnOn", row)
        turnOn.forceActiveFocus()
        keyClick(Qt.Key_Space)
        apiClient.instanceEnabledAnswers()
        apiClient.instancesArrive([])
        apiClient.preferencesArrive({})
        settle()
        waitForRendering(page)
        verify(!visibleNow(turnOn), "turned on: no Turn on")
        tryCompare(testWindow, "activeFocusItem", page, 1000, "the page itself holds the keyboard")
        var m = mark()
        keyClick(Qt.Key_Space)
        pass()
        compare(asked(m), [], "nothing sent")
    }

    function test_a_rows_note_button_that_goes_with_its_note_gives_the_keyboard_to_the_page() {
        shown({ world: { copyOff: true, missingKey: true } })
        var row = child("liveSetupAddon:" + local())
        mouseClick(reveal(child("liveSetupTurnOn", row)))
        apiClient.instanceEnabledAnswers()
        settle()
        waitForRendering(page)
        var button = child("liveSetupRowNoteButton", row)
        verify(visibleNow(button), "the refusal offers Open add-on")
        button.forceActiveFocus()
        verify(button.activeFocus)
        // Turn on pressed again with the pointer: the row's note, and its button, go.
        page.store.turnOn(local())
        waitForRendering(page)
        verify(!visibleNow(button), "the note has gone")
        tryCompare(testWindow, "activeFocusItem", page, 1000, "the page itself holds the keyboard")
        var opened = frame.calls.length
        keyClick(Qt.Key_Space)
        keyClick(Qt.Key_Return)
        compare(frame.calls.slice(opened).filter(function(one) { return one[0] === "openAddon" }).length, 0,
                "no add-on opened by a button out of sight")
        apiClient.instanceEnabledAnswers()
        settle()
    }

    // ---------------- brought into sight only as far as it must ----------------

    // Opened at a group already in sight, the page stays where it is: from the top, the heading
    // stays. A group out of sight is brought in, and no further.
    function test_opened_at_a_group_in_sight_the_page_scrolls_no_further_than_it_must() {
        open({ group: "protect", world: { watching: 3, rules: 2 } })
        settle()
        page.keepWish()
        waitForRendering(page)
        verify(page.twoColumns, "a window of 1440 by 900: two columns")
        verify(page.scroller.contentHeight > page.scroller.height + 72, "a page taller than the window")
        verify(wholeInSight(group("protect")), "group 4 is in sight at the top")
        compare(page.scroller.contentY, 0, "the heading stays")
        verify(visibleNow(child("liveSetupHeading")))
        // The frame's road from out of sight, as Live TV's "Set it up" takes it.
        teardown()
        init()
        open({ hidden: true, group: "protect", world: { watching: 3, rules: 2 } })
        place.visible = true
        page.showGroup("protect")
        page.forceActiveFocus()
        settle()
        page.keepWish()
        waitForRendering(page)
        compare(page.scroller.contentY, 0, "from Live TV too, the heading stays")
        compare(keyboard(), page)
        // A group wholly in sight further down is left where it is.
        teardown()
        init()
        shown({ world: { watching: 3, rules: 2 } })
        page.scroller.contentY = 150
        page.showGroup("watching")
        settle()
        page.keepWish()
        verify(wholeInSight(group("watching")))
        compare(page.scroller.contentY, 150, "a group in sight is not scrolled to")
        page.showGroup("who")
        page.keepWish()
        compare(page.scroller.contentY, 150)
        // A group out of sight, not yet read: brought in only as far as it must, and kept in
        // sight while its rows arrive.
        page.scroller.contentY = 0
        page.showGroup("keys")
        verify(page.holding)
        settle()
        page.keepWish()
        waitForRendering(page)
        var g = group("keys")
        verify(page.isOpen("keys"))
        verify(wholeInSight(g), "the whole group in sight")
        compare(page.scroller.contentY, sightFrom(g, 0))
        verify(page.scroller.contentY < g.y - 16, "its foot at the window's foot, not its head at the top")
    }

    // A folded group opened near the window's foot brings its head and first rows into sight once
    // they arrive; a group whose rows are already in sight moves nothing.
    function test_a_fold_opened_near_the_windows_foot_brings_its_rows_into_sight() {
        compare(testWindow.width, 1208)
        compare(testWindow.height, 848)
        shown()
        var addresses = group("addresses")
        var keys = group("keys")
        addresses.toggled()
        settle()
        waitForRendering(page)
        pass()
        verify(wholeInSight(addresses), "its rows came in sight where it stood")
        compare(page.scroller.contentY, 0, "nothing moved")
        keys.toggled()
        compare(page.scroller.contentY, 0, "nothing moves before the rows arrive")
        settle()
        waitForRendering(page)
        tryVerify(function() { return testCase.wholeInSight(keys) }, 1000, "the keys' head and rows in sight: "
                  + page.scroller.contentY + " " + keys.y + " " + keys.height + " " + page.store.keysState + " " + page.foldShown)
        compare(page.scroller.contentY, sightFrom(keys, 0), "scrolled just enough")
        // Both folds, with more above them: the keys' head stands at the window's foot when
        // pressed, as it was seen.
        teardown()
        init()
        shown({ world: { watching: 3, rules: 2 } })
        addresses = group("addresses")
        keys = group("keys")
        addresses.toggled()
        settle()
        waitForRendering(page)
        tryVerify(function() { return testCase.wholeInSight(addresses) }, 1000, "the addresses' rows in sight")
        var before = page.scroller.contentY
        verify(before > 0)
        verify(keys.y < before + page.scroller.height && keys.y + 60 > before + page.scroller.height,
               "the keys' head at the window's foot")
        keys.toggled()
        pass()
        settle()
        waitForRendering(page)
        tryVerify(function() { return testCase.wholeInSight(keys) }, 1000, "the keys' head and rows in sight")
        compare(page.scroller.contentY, sightFrom(keys, before))
        var first = child(rowsIn(keys)[0])
        var at = first.mapToItem(page.scroller, 0, 0).y
        verify(at >= 0 && at + first.height <= page.scroller.height, "the first key in sight")
    }

    // A row's own "Details for fixing problems" (a playback's, a fault's) opened at the window's
    // foot is brought into sight once its rows are drawn, the page moved only as far as it must;
    // one opened wholly in sight moves nothing; a scroll by the person drops it.
    function areaSightFrom(top, height, from) {
        return sightFrom({ y: top, height: height }, from)
    }
    function foldArea(fold) {
        return { y: fold.mapToItem(page.scroller.contentItem, 0, 0).y, height: fold.height }
    }
    // The page scrolled by the person so that a fold's toggle stands at the window's foot, wholly
    // in sight.
    function toggleAtFoot(toggle) {
        page.scroller.movementStarted()
        var y = toggle.mapToItem(page.scroller.contentItem, 0, 0).y
        page.scroller.contentY = Math.max(0, y + toggle.height + 4 - page.scroller.height)
        waitForRendering(page)
        var at = toggle.mapToItem(page.scroller, 0, 0).y
        verify(at >= 0 && at + toggle.height <= page.scroller.height, "the toggle in sight")
        verify(at + toggle.height + 60 > page.scroller.height, "the toggle at the window's foot")
        return page.scroller.contentY
    }
    function test_a_rows_own_fold_opened_at_the_windows_foot_comes_into_sight_data() {
        return [
            { tag: "a fault's", row: "liveSetupFault:", toggle: "liveSetupFaultFold" },
            { tag: "a playback's", row: "liveSetupPlayback:", toggle: "liveSetupPlaybackFold" }
        ]
    }
    function test_a_rows_own_fold_opened_at_the_windows_foot_comes_into_sight(data) {
        shown({ world: { watching: 5, faults: 2, rules: 2 } })
        var rows = rowsIn(group("watching")).filter(function(name) { return name.indexOf(data.row) === 0 })
        verify(rows.length > 0, data.row)
        var row = child(rows[rows.length - 1])
        var toggle = child(data.toggle, row)
        var fold = toggle.parent
        verify(page.scroller.contentHeight > page.scroller.height + 200, "a page taller than the window")
        var before = toggleAtFoot(toggle)
        mouseClick(toggle)
        verify(fold.open, "the fold opened")
        tryVerify(function() { return fold.count > 0 }, 1000, "its rows drawn")
        waitForRendering(page)
        wait(300)
        waitForRendering(page)
        var area = foldArea(fold)
        verify(area.height > toggle.height + 100, "the open fold measured")
        verify(area.y + area.height > before + page.scroller.height, "the open fold went past the window's foot where it stood")
        verify(area.y >= page.scroller.contentY && area.y + area.height <= page.scroller.contentY + page.scroller.height,
               "the whole fold in sight")
        compare(page.scroller.contentY, areaSightFrom(area.y, area.height, before), "scrolled just enough")

        // Closed; the first row's fold opened wholly in sight: nothing moves.
        mouseClick(toggle)
        verify(!fold.open)
        waitForRendering(page)
        var firstToggle = child(data.toggle, child(rows[0]))
        var firstFold = firstToggle.parent
        page.scroller.movementStarted()
        var y = firstToggle.mapToItem(page.scroller.contentItem, 0, 0).y
        page.scroller.contentY = Math.max(0, Math.min(page.scroller.contentHeight - page.scroller.height, y - 120))
        waitForRendering(page)
        var still = page.scroller.contentY
        mouseClick(firstToggle)
        verify(firstFold.open)
        tryVerify(function() { return firstFold.count > 0 }, 1000)
        waitForRendering(page)
        wait(300)
        var firstArea = foldArea(firstFold)
        verify(firstArea.y >= still && firstArea.y + firstArea.height <= still + page.scroller.height, "opened in sight")
        compare(page.scroller.contentY, still, "a fold in sight already: nothing moved")
        mouseClick(firstToggle)
        verify(!firstFold.open)
        waitForRendering(page)

        // Opened at the foot and the person scrolls at once: the page leaves it where they are.
        verify(!fold.open)
        var mine = toggleAtFoot(toggle)
        fold.toggle()
        verify(fold.open)
        page.scroller.movementStarted()
        wait(300)
        compare(page.scroller.contentY, mine, "a scroll by the person drops it")
    }

    // A folded group opened by the person while the page still keeps the place it opened at: the
    // page's wish ends there, and the group is brought into sight and left there.
    function test_a_group_opened_by_the_person_ends_the_pages_wish() {
        shown()
        page.holding = true
        page.heldSince = page.clock()
        var keys = group("keys")
        keys.toggled()
        verify(!page.holding, "the person's opening ends the page's wish")
        settle()
        waitForRendering(page)
        tryVerify(function() { return testCase.wholeInSight(keys) }, 1000, "the keys in sight")
        wait(400)
        waitForRendering(page)
        verify(wholeInSight(keys), "and left there")
        compare(page.scroller.contentY, sightFrom(keys, 0))
    }

    // A row's fold that closes moves nothing; one opened while the page still keeps the group asked
    // for in sight is brought into sight once the press ends that wish.
    function test_a_rows_fold_that_closes_moves_nothing_and_a_press_ends_the_groups_wish() {
        shown({ world: { watching: 5, faults: 2, rules: 2 } })
        var rows = rowsIn(group("watching")).filter(function(name) { return name.indexOf("liveSetupFault:") === 0 })
        var toggle = child("liveSetupFaultFold", child(rows[rows.length - 1]))
        var fold = toggle.parent
        toggleAtFoot(toggle)
        mouseClick(toggle)
        tryVerify(function() { return fold.count > 0 }, 1000)
        wait(300)
        waitForRendering(page)
        var open = page.scroller.contentY
        mouseClick(toggle)
        verify(!fold.open)
        wait(300)
        waitForRendering(page)
        compare(page.scroller.contentY, Math.min(open, Math.max(0, page.scroller.contentHeight - page.scroller.height)),
                "a fold that closes: nothing moved but what the shorter page takes")
        verify(page.rowFoldShown === null || page.rowFoldShown === fold)

        // The page opened at a group: its wish still holds when the fold is pressed.
        teardown()
        init()
        shown({ group: "watching", world: { watching: 5, faults: 2, rules: 2 } })
        rows = rowsIn(group("watching")).filter(function(name) { return name.indexOf("liveSetupFault:") === 0 })
        toggle = child("liveSetupFaultFold", child(rows[rows.length - 1]))
        fold = toggle.parent
        page.holding = true
        page.heldSince = page.clock()
        var y = toggle.mapToItem(page.scroller.contentItem, 0, 0).y
        page.scroller.contentY = Math.max(0, y + toggle.height + 4 - page.scroller.height)
        waitForRendering(page)
        mouseClick(toggle)
        verify(!page.holding, "the fold opened by the person ends the group's wish")
        tryVerify(function() { return fold.count > 0 }, 1000)
        wait(400)
        waitForRendering(page)
        var area = foldArea(fold)
        verify(area.y >= page.scroller.contentY && area.y + area.height <= page.scroller.contentY + page.scroller.height,
               "the whole fold in sight: " + area.y + " " + area.height + " " + page.scroller.contentY)
    }

    // The keys' grey line: one line in a window of 1440, and never a word alone on a line in one
    // of 1000.
    // The lines a wrapped text is laid in, found with a text of the same font and width that is
    // handed the words one more at a time: a new line starts where its count of lines grows.
    Component { id: probeMaker; Text { visible: false; wrapMode: Text.WordWrap; textFormat: Text.PlainText } }
    function linesOf(txt) {
        var probe = createTemporaryObject(probeMaker, testCase, { width: txt.width, font: txt.font,
                                                                    lineHeight: txt.lineHeight, renderType: txt.renderType })
        var given = txt.text.split(" ")
        var lines = [[]]
        var count = 1
        for (var k = 0; k < given.length; ++k) {
            probe.text = given.slice(0, k + 1).join(" ")
            if (probe.lineCount > count) {
                count = probe.lineCount
                lines.push([])
            }
            lines[lines.length - 1].push(given[k])
        }
        compare(count, txt.lineCount, "the probe lays the words as the line does")
        return lines.map(function(one) { return one.join(" ") })
    }
    function test_the_keys_line_leaves_no_word_alone_data() {
        return [{ tag: "1440", narrow: false }, { tag: "1000", narrow: true }]
    }
    function test_the_keys_line_leaves_no_word_alone(data) {
        shown({ narrow: data.narrow })
        var summary = child("liveSetupFoldSummary", group("keys"))
        compare(summary.text, "Keys for stream addresses, sign-in links and the record of changes. Elixir never shows a key.")
        var lines = linesOf(summary)
        compare(lines.join(" "), summary.text, "the lines measured: " + JSON.stringify(lines))
        if (!data.narrow) {
            compare(summary.lineCount, 1, "one line at 1440: " + JSON.stringify(lines))
        }
        for (var i = 0; i < lines.length; ++i) {
            verify(lines[i].indexOf(" ") > 0, "no line of a single word: " + JSON.stringify(lines))
        }
    }

    // ---------------- a keyboard left on what nobody sees ----------------

    Component { id: outsideFieldMaker; TextInput { x: 20; y: 4; width: 120; height: 20; color: "white" } }

    // A field outside the page (as the toolbar's search) that holds the keyboard and is then
    // hidden over this page gives it to the page; a shown control outside the page keeps it.
    function test_a_hidden_field_outside_the_page_gives_the_keyboard_to_the_page() {
        shown()
        var field = createTemporaryObject(outsideFieldMaker, testWindow.contentItem)
        verify(field !== null)
        field.forceActiveFocus()
        pass()
        wait(20)
        compare(keyboard(), field, "a shown field outside the page keeps the keyboard")
        // Hidden while the page is on top and in sight.
        field.visible = false
        tryCompare(testWindow, "activeFocusItem", page, 1000, "the page takes it")
        keyClick(Qt.Key_F)
        compare(field.text, "", "nothing typed into a field out of sight")
        // The field took the keyboard while the page was out of sight, and was hidden as the
        // page came back: the frame is asked first, then the page takes it.
        field.visible = true
        place.visible = false
        field.forceActiveFocus()
        compare(keyboard(), field)
        var asked = frame.calls.length
        field.visible = false
        place.visible = true
        tryCompare(testWindow, "activeFocusItem", page, 1000, "the page takes it on coming back")
        verify(frame.calls.slice(asked).filter(function(one) { return one[0] === "keyboardBackInPlace" }).length > 0,
               "the frame had its turn first")
        keyClick(Qt.Key_F)
        keyClick(Qt.Key_M)
        compare(field.text, "")
        // Hidden while another page is over this one: taken when the page is on top again.
        field.visible = true
        stack.push(overMaker, {}, StackView.Immediate)
        tryCompare(page, "visible", false)
        field.forceActiveFocus()
        field.visible = false
        pass()
        compare(keyboard(), field, "nothing taken while the page is under another")
        stack.pop(StackView.Immediate)
        tryCompare(testWindow, "activeFocusItem", page, 1000, "on top again, the page takes it")
        // The sidebar's like: shown, never robbed.
        elsewhere.forceActiveFocus()
        place.visible = false
        place.visible = true
        wait(20)
        pass()
        compare(keyboard(), elsewhere)
    }

    // ---------------- out of sight, nothing stays open ----------------

    function test_out_of_sight_the_page_closes_its_sheets_question_and_menus_data() {
        return [{ tag: "its place hidden", away: "hide" }, { tag: "another page pushed over it", away: "push" }]
    }
    function test_out_of_sight_the_page_closes_its_sheets_question_and_menus(data) {
        shown({ world: { watching: 1, rules: 1 } })
        page.showGroup("addresses")
        settle()
        page.showGroup("keys")
        settle()
        page.scroller.contentY = 0
        var more = child("liveSetupAddonMore", child("liveSetupAddon:" + local()))
        var vpn = child("liveSetupVpn")
        function away() {
            if (data.away === "hide") {
                place.visible = false
            } else {
                stack.push(overMaker, {}, StackView.Immediate)
            }
        }
        function back() {
            if (data.away === "hide") {
                place.visible = true
            } else {
                stack.pop(StackView.Immediate)
            }
            tryCompare(page, "visible", true)
            waitForRendering(page)
        }
        function nothingOpen() {
            return !page.whoSheet.visible && !page.addressSheet.visible && !page.keySheet.visible
                && !page.question.visible && !more.open && !vpn.open
        }
        // "Change who can watch", with its change out: closed at once; the change goes on.
        mouseClick(reveal(child("liveSetupChange", child("liveSetupPerson:" + people().kidsProfile))))
        tryVerify(function() { return page.whoSheet.opened }, 1000)
        page.whoSheet.choice = "watch"
        page.whoSheet.save()
        verify(page.store.sheetBusy, "the change is out")
        away()
        verify(!page.whoSheet.visible, "the sheet closed at once")
        answerOp("grantSet")
        settle()
        back()
        verify(nothingOpen(), "nothing open on coming back")
        var line = child("liveSetupRowLine", child("liveSetupPerson:" + people().kidsProfile)).text
        verify(line.indexOf("can watch") >= 0, "the change went on to its end: " + line)
        compare(page.store.changing, "")
        // The question: closed, nothing sent.
        child("liveSetupPlayback:" + people().sessionOne).askStop()
        tryVerify(function() { return page.question.opened }, 1000)
        var m = mark()
        away()
        verify(!page.question.visible, "the question closed at once")
        pass()
        compare(asked(m), [], "nothing sent")
        back()
        verify(nothingOpen())
        // A row's More menu and a choice's menu.
        more.openMenu()
        tryVerify(function() { return more.open }, 1000)
        away()
        verify(!more.open, "the More's menu closed")
        back()
        tryVerify(function() { return !more.menuShowing }, 1000)
        verify(nothingOpen())
        vpn.openMenu()
        tryVerify(function() { return vpn.open }, 1000)
        away()
        verify(!vpn.open, "the menu of \"VPN to use\" closed")
        back()
        tryVerify(function() { return !vpn.menuShowing }, 1000)
        verify(nothingOpen())
        // The address sheet and the key sheet.
        mouseClick(reveal(child("liveSetupEdit", child("liveSetupAddress:" + people().ruleOne))))
        tryVerify(function() { return page.addressSheet.opened }, 1000)
        away()
        verify(!page.addressSheet.visible, "the address sheet closed at once")
        back()
        verify(nothingOpen())
        mouseClick(reveal(child("liveSetupKeyChange", child("liveSetupKey:envelope"))))
        tryVerify(function() { return page.keySheet.opened }, 1000)
        away()
        verify(!page.keySheet.visible, "the key sheet closed at once")
        back()
        verify(nothingOpen())
    }

    // A change of who can watch refused while its sheet was closed out of sight: the sheet opened
    // afterwards starts with no word left from it.
    function test_a_refusal_that_ends_while_out_of_sight_is_not_said_in_the_next_sheet() {
        shown({ world: { watching: 1 } })
        var person = child("liveSetupPerson:" + people().kidsProfile)
        mouseClick(reveal(child("liveSetupChange", person)))
        tryVerify(function() { return page.whoSheet.opened }, 1000)
        page.whoSheet.choice = "watch"
        page.whoSheet.save()
        verify(page.store.sheetBusy, "the change is out")
        place.visible = false
        verify(!page.whoSheet.visible, "the sheet closed at once")
        failOp("grantSet", liveApiClient.serverError("LIVE_DESTINATION_RULE_CONFLICT", "Not now.", false, { status: 409 }))
        settle()
        place.visible = true
        tryCompare(page, "visible", true)
        waitForRendering(page)
        compare(page.store.changing, "", "the change ended")
        mouseClick(reveal(child("liveSetupChange", child("liveSetupPerson:" + people().kidsProfile))))
        tryVerify(function() { return page.whoSheet.opened }, 1000)
        compare(page.whoSheet.noteWords, "", "a fresh sheet says nothing of a change it did not send")
        verify(!findChild(page.whoSheet.contentItem, "liveSetupWhoProblem").visible)
    }

    // An add-on the server does not trust reads "Off": its More holds nothing to turn off.
    function test_an_add_on_not_trusted_offers_nothing_to_turn_off() {
        shown({ world: { untrusted: true } })
        var row = child("liveSetupAddon:" + local())
        var more = findChild(row, "liveSetupAddonMore")
        var items = more !== null ? more.items : []
        for (var i = 0; i < items.length; ++i) {
            verify(items[i].id !== "turnOff", "no Turn off for everyone on a row that reads Off")
        }
        if (more !== null && more.visible) {
            verify(items.length > 0, "a More drawn holds something")
        }
    }
}
