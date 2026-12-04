import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/live" as Live
import "support" as Support

// The parts of Live TV set-up for the rarer work, each drawn over the real store on its
// stand-in, as the page will draw them: "Protect Live TV" (the rule for using the VPN, saved as
// it is changed, asking first only when it weakens), the orange line, the allowed addresses with
// their add-on choice and their sheet, and the security keys with theirs. The parts draw what the
// store says and work nothing out: the address sheet shows the store's draft and the store's
// sentence under each field, and every button the store would turn away waits, greyed.
TestCase {
    id: testCase
    name: "GlasshouseLiveSetupProtectParts"
    when: windowShown

    // Fresh stand-ins for each test; the store finds them by these names, as it finds the app's.
    property var apiClient: null
    property var liveApiClient: null
    property var store: null
    property var page: null
    property var addressSheet: null
    property var keySheet: null
    property var made: []
    property var refused: []
    readonly property double epoch: Date.parse("2026-12-02T18:00:00Z")

    Window {
        id: testWindow
        width: 1208; height: 848
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }

    Component { id: standInMaker; Support.LiveSetupStandIn {} }
    Component { id: storeMaker; Live.LiveSetupStore {} }
    Component { id: warningMaker; Live.LiveSetupWarning { x: 20; y: 20; width: 376 } }

    // What the page is to its parts: it asks the questions, with one question sheet.
    Component {
        id: pageMaker
        Item {
            anchors.fill: parent
            property var asked: []
            readonly property alias question: question
            function confirm(q) {
                asked.push(q)
                question.ask(q)
            }
            Glasshouse.ConfirmSheet { id: question; objectName: "liveSetupQuestion" }
        }
    }
    // Group 4 as the page draws it: the group bound to the store, the part inside its card.
    Component {
        id: protectMaker
        Live.LiveSetupGroup {
            x: 20; y: 20; width: 376
            readonly property var s: testCase.store
            words: s ? s.words : null
            key: "protect"
            title: words ? words.protectHeading : ""
            state: s ? s.groupState("protect") : "hidden"
            status: s ? s.groupStatus("protect") : ({ text: "", tone: "" })
            help: s ? s.groupHelp("protect") : ""
            warning: s ? s.orangeLine : ""
            failure: s ? s.groupFailure("protect") : ({})
            note: words ? words.savedAsChanged : ""
            noteIcon: "check-circle"
            onRetried: s.retry("protect")
            Live.LiveSetupProtect { store: testCase.store; page: testCase.page }
        }
    }
    // Group 5 as the page draws it: the add-on choice first, the rows, "Add an address…".
    Component {
        id: addressesMaker
        Live.LiveSetupFoldGroup {
            x: 20; y: 20; width: 744
            readonly property var s: testCase.store
            words: s ? s.words : null
            key: "addresses"
            title: words ? words.addressesHeading : ""
            summary: words ? words.addressesLine : ""
            open: true
            state: s ? s.groupState("addresses") : "hidden"
            failure: s ? s.groupFailure("addresses") : ({})
            foldRows: s ? s.groupFold("addresses") : []
            emptyWords: s ? s.addressesEmptyWords : ""
            lead: Component { Live.LiveSetupAddressRow.AddonChoice { store: testCase.store } }
            Column {
                Repeater {
                    model: testCase.store ? testCase.store.addresses : 0
                    Live.LiveSetupAddressRow {
                        width: parent.width
                        store: testCase.store; page: testCase.page; sheet: testCase.addressSheet
                        ruleId: model.ruleId; title: model.title; line: model.line; busy: model.busy
                        note: model.note; noteTone: model.noteTone; noteCode: model.noteCode; noteSaid: model.noteSaid
                    }
                }
                Live.LiveSetupAddressRow.AddFoot { width: parent.width; store: testCase.store; sheet: testCase.addressSheet }
            }
        }
    }
    // Group 6 as the page draws it.
    Component {
        id: keysMaker
        Live.LiveSetupFoldGroup {
            x: 20; y: 20; width: 744
            readonly property var s: testCase.store
            words: s ? s.words : null
            key: "keys"
            title: words ? words.keysHeading : ""
            summary: words ? words.keysLine : ""
            open: true
            state: s ? s.groupState("keys") : "hidden"
            failure: s ? s.groupFailure("keys") : ({})
            foldRows: s ? s.groupFold("keys") : []
            Column {
                Repeater {
                    model: testCase.store ? testCase.store.keys : 0
                    Live.LiveSetupKeyRow {
                        width: parent.width
                        store: testCase.store; sheet: testCase.keySheet
                        domain: model.domain; name: model.name; title: model.title; line: model.line; busy: model.busy
                        note: model.note; noteTone: model.noteTone; noteCode: model.noteCode; noteSaid: model.noteSaid
                        last: index === 2
                    }
                }
            }
        }
    }
    Component { id: addressSheetMaker; Live.LiveSetupAddressSheet { store: testCase.store; page: testCase.page } }
    Component { id: keySheetMaker; Live.LiveSetupKeySheet { store: testCase.store; page: testCase.page } }

    SignalSpy { id: spy }

    function init() {
        refused = []
        made = []
        apiClient = createTemporaryObject(standInMaker, testCase)
        liveApiClient = apiClient.live
        liveApiClient.now = epoch
        liveApiClient.failWith = function(message) { testCase.refused.push(message) }
        apiClient.world = apiClient.sampleWorld({})
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        mouseMove(host, 1200, 840)
    }
    function cleanup() {
        compare(refused.length, 0, "no call the stand-in refuses: " + refused.join("; "))
        // The parts go first, then the sheets and the page, then the store they read.
        for (var i = made.length - 1; i >= 0; --i) {
            if (made[i]) {
                made[i].destroy()
            }
        }
        made = []
        addressSheet = null
        keySheet = null
        page = null
        wait(0)
        if (store !== null) {
            store.active = false
            store.destroy()
            store = null
        }
        wait(0)
    }

    // ---- the store on its stand-in (as in the store's own tests) ----

    function local() { return liveApiClient.ids.localChannels }
    function night() { return liveApiClient.ids.nightSports }
    function kids() { return apiClient.setupIds.kidsProfile }
    function ruleOne() { return apiClient.setupIds.ruleOne }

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
    function answerReads() {
        var reads = ["browse", "adminProviders", "adminSessions", "keyState", "destinationRules"]
        var n = 0
        var out = liveApiClient.outIds().slice().sort(function(a, b) { return a - b })
        for (var i = 0; i < out.length; ++i) {
            var one = sentWith(out[i])
            if (one !== null && reads.indexOf(nameOf(one)) >= 0 && liveApiClient.answerWorld(out[i])) {
                n += 1
            }
        }
        while (apiOut("profileList") !== null) {
            apiClient.profileListArrives()
            n += 1
        }
        while (apiOut("egress") !== null) {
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
    // The store opened and every read answered. options: world (sampleWorld's options).
    function opened(options) {
        var o = options || ({})
        if (o.world !== undefined) {
            apiClient.world = apiClient.sampleWorld(o.world)
        }
        store = createTemporaryObject(storeMaker, testCase)
        store.now = function() { return testCase.epoch }
        store.active = true
        settle()
        compare(store.state, "shown", "the page is shown")
        page = createTemporaryObject(pageMaker, host)
        return store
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
    function lastBody(name) {
        for (var i = liveApiClient.sent.length - 1; i >= 0; --i) {
            if (nameOf(liveApiClient.sent[i]) === name) {
                return liveApiClient.sent[i].body
            }
        }
        return null
    }
    function row(model, key) {
        var at = model.indexOfKey(key)
        return at < 0 ? null : model.get(at)
    }
    function ruleArgs() {
        var call = apiClient.last("updateLiveEgressPolicy")
        return call === null ? null : call.args
    }
    function ruleCalls() {
        return apiClient.calls.filter(function(call) { return call.name === "updateLiveEgressPolicy" }).length
    }
    function answerRule() {
        apiClient.egressPolicyAnswer()
        apiClient.egressAnswer()
        pass()
    }
    function rowOf(scopeType, scopeKey, mode, fallback, n) {
        return { id: "e1f2a3b4-c5d6-4e7f-8091-a2b3c4d5e6f" + n, scopeType: scopeType, scopeKey: scopeKey, mode: mode,
                 policyId: mode === "off" ? null : "warp", allowFallback: mode === "prefer_protected" && fallback === true, revision: 1 }
    }

    // ---- drawing helpers ----

    function keep(item) {
        verify(item !== null)
        var list = made
        list.push(item)
        made = list
        return item
    }
    function draw(component, properties) {
        var item = keep(createTemporaryObject(component, host, properties || ({})))
        waitForRendering(item)
        return item
    }
    function sheets() {
        addressSheet = keep(createTemporaryObject(addressSheetMaker, host))
        keySheet = keep(createTemporaryObject(keySheetMaker, host))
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
    function drawn(item, name) {
        var found = findChild(item, name)
        return found !== null && shown(found)
    }
    // Every child named so, in the item tree's order.
    function findAll(item, name) {
        var out = []
        function walk(at) {
            var kids = at.children || []
            for (var i = 0; i < kids.length; ++i) {
                if (kids[i].objectName === name) {
                    out.push(kids[i])
                }
                walk(kids[i])
            }
        }
        walk(item)
        return out
    }
    function sameColour(a, b) {
        return Math.abs(a.r - b.r) < 0.01 && Math.abs(a.g - b.g) < 0.01 && Math.abs(a.b - b.b) < 0.01 && Math.abs(a.a - b.a) < 0.01
    }
    function topIn(item, inside) {
        return Math.round(item.mapToItem(inside, 0, 0).y)
    }
    function leftIn(item, inside) {
        return Math.round(item.mapToItem(inside, 0, 0).x)
    }
    function watch(target, signalName) {
        spy.signalName = ""
        spy.target = target
        spy.signalName = signalName
        spy.clear()
        verify(spy.valid)
    }
    // A press as a person makes it: on what the window has laid out. A control the store has
    // just shown (the fall-back switch after "Use the VPN when it works" is saved) is placed by
    // its column only when the window next lays out, and a press that comes before that is not
    // delivered to it at all (Qt's way, in the app too). A person only presses what a drawn
    // frame shows, which is laid out by then; the test waits for the same, not for a time.
    function press(item) {
        verify(item !== null && item !== undefined, "something to press")
        if (isPolishScheduled(testWindow)) {
            verify(waitForPolish(testWindow), "the window laid out what it shows")
        }
        mouseClick(item)
    }
    // The page's question, open, and its two buttons.
    function questionOpen() {
        tryCompare(page.question, "opened", true)
        return page.question
    }
    function questionButton(name) {
        return part(page.question.contentItem, name)
    }
    function typeInto(field, words) {
        field.takeFocus()
        tryCompare(field, "focused", true)
        for (var i = 0; i < words.length; ++i) {
            keyClick(words.charAt(i))
        }
    }
    // A note drawn as a row's note: its words, ink and icon.
    function noteIs(item, textName, words, tone) {
        var inks = { calm: Glasshouse.Tokens.text2, good: Glasshouse.Tokens.green, attention: Glasshouse.Tokens.orange,
                     bad: Glasshouse.Tokens.redText }
        var icons = { calm: "info", good: "check", attention: "warning", bad: "warning" }
        verify(shown(item), "the note is drawn")
        var said = part(item, textName)
        compare(said.text, words)
        verify(sameColour(said.color, inks[tone]), "the note's ink is " + tone)
        var icon = part(item, "liveSetupNoteIcon")
        compare(icon.name, icons[tone])
        verify(sameColour(icon.color, inks[tone]))
    }

    // ================= the orange line =================

    function test_the_orange_line_part() {
        var w = draw(warningMaker, { text: "Live TV must use the VPN, and the VPN isn't ready." })
        var body = part(w, "liveSetupWarningText")
        compare(body.text, "Live TV must use the VPN, and the VPN isn't ready.")
        verify(sameColour(body.color, Glasshouse.Tokens.orange), "orange words")
        var o = Glasshouse.Tokens.orange
        verify(sameColour(w.color, Qt.rgba(o.r, o.g, o.b, 0.08)), "a faint orange fill")
        verify(sameColour(w.border.color, Qt.rgba(o.r, o.g, o.b, 0.28)), "an orange edge")
        compare(w.radius, Glasshouse.Tokens.rControl)
        var dot = part(w, "liveSetupWarningDot")
        verify(sameColour(dot.color, o), "the needs-you dot")
        compare(Math.round(dot.width), 8)
        compare(leftIn(dot, w), 13)
        compare(leftIn(body, w), 32)
        compare(w.Accessible.role, Accessible.StaticText)
        compare(w.Accessible.name, "Live TV must use the VPN, and the VPN isn't ready.")
        compare(Math.round(w.height), Math.round(body.implicitHeight + 20))
        var one = w.height
        // It wraps at its width and grows.
        w.width = 240
        waitForRendering(w)
        verify(body.lineCount > 1, "the words wrap")
        verify(w.height > one, "and the line grows")
        verify(leftIn(body, w) + body.width <= w.width - 12)
    }

    // ================= "Protect Live TV" =================

    function test_protect_draws_the_rule_for_everyone() {
        opened()
        var g = draw(protectMaker)
        compare(g.objectName, "liveSetupGroup_protect")
        compare(part(g, "sectionTitle").text, "Protect Live TV")
        var status = part(g, "liveSetupGroupStatus")
        compare(status.text, "Use the VPN when it works")
        compare(status.tone, "good")
        verify(!drawn(g, "liveSetupGroupHelp"), "no rule for one add-on: no grey line")
        verify(!drawn(g, "liveSetupVpnWarning"), "the VPN is ready: no orange line")
        compare(part(g, "liveSetupGroupNote").text, "Changes are saved as you make them.")

        // For whom: Everyone, then the person's own profile, then the household's.
        var whom = part(g, "liveSetupWhom")
        verify(shown(whom))
        verify(!drawn(g, "liveSetupWhomChoice"), "the segments fit")
        compare(whom.options.map(function(one) { return one.label }), ["Everyone", "Sam", "Kids"])
        compare(whom.index, 0)
        compare(whom.label, "For whom")
        compare(part(g, "liveSetupWhomSentence").text, "The strictest rule that applies always wins.")
        compare(part(g, "liveSetupModeTitle").text, "When to use the VPN")

        // The three choices: the rule's mode ticked.
        var off = part(g, "liveSetupMode_off"), prefer = part(g, "liveSetupMode_prefer"), require = part(g, "liveSetupMode_require")
        compare([off.text, prefer.text, require.text], ["Off", "Use the VPN when it works", "Always use the VPN"])
        verify(off.radio && prefer.radio && require.radio)
        compare([off.checked, prefer.checked, require.checked], [false, true, false])
        // The sample server's own settings ask for "Use the VPN when it works": "Off" for everyone
        // could not take effect, so it is greyed, with the grey line saying why.
        verify(!off.enabled && prefer.enabled && require.enabled)
        verify(!drawn(g, "liveSetupNoVpn"))
        compare(part(g, "liveSetupServerAsks").text, store.words.serverAsksLineFor("prefer_protected"))
        verify(shown(part(g, "liveSetupServerAsks")))

        // The VPN to use, and playing without it.
        // The server's "ready" says only that a VPN is set up: the line says no more than the counts.
        compare(part(g, "liveSetupVpnLine").text, "0 in use, 4 free")
        verify(sameColour(part(g, "liveSetupVpnLine").color, Glasshouse.Tokens.text2))
        var vpn = part(g, "liveSetupVpn")
        verify(shown(vpn))
        compare(vpn.value, "warp")
        compare(vpn.options, [{ value: "warp", label: "Cloudflare WARP" }])
        compare(vpn.label, "VPN to use")
        compare(Math.round(vpn.width), 200)
        var fallback = part(g, "liveSetupFallback")
        verify(shown(fallback))
        compare(fallback.checked, true)
        compare(fallback.label, "If the VPN is down, play without it")
        compare(part(g, "liveSetupFallbackHelp").text, "When this is off, Live TV doesn't play while the VPN is down.")
        verify(!drawn(g, "liveSetupProtectNote"), "nothing said yet")

        // Everything inside the card, nothing cut.
        var card = part(g, "liveSetupProtect")
        verify(card.height > 300)
        verify(leftIn(fallback, g) + fallback.width <= g.width - 17)
        verify(topIn(fallback, g) + fallback.height <= topIn(card, g) + card.height)
    }

    function test_protect_draws_a_profiles_rule_when_chosen() {
        apiClient.world.egress.assignments.push(rowOf("profile", kids(), "require_protected", false, 2))
        opened()
        var g = draw(protectMaker)
        compare(part(g, "liveSetupWhomSentence").text, "Kids has its own rule: Always use the VPN. The strictest rule that applies always wins.")
        var segments = findAll(part(g, "liveSetupWhom"), "segment")
        compare(segments.length, 3)
        press(segments[2])
        compare(store.whom, kids(), "choosing whom asks the store")
        compare(part(g, "liveSetupWhom").index, 2)
        compare(ruleCalls(), 0, "choosing whom sends nothing")
        compare(part(g, "liveSetupModeTitle").text, "When Kids uses the VPN")
        compare(part(g, "liveSetupWhomSentence").text, "For everyone: Use the VPN when it works. The strictest rule that applies always wins.")
        compare(part(g, "liveSetupMode_require").checked, true)
        verify(shown(part(g, "liveSetupVpn")), "the VPN to use for Always")
        verify(!drawn(g, "liveSetupFallback"), "playing without it only for Use the VPN when it works")
        // The status word stays the rule for everyone.
        compare(part(g, "liveSetupGroupStatus").text, "Use the VPN when it works")

        // A profile with nothing saved: Off, and nothing about the VPN.
        press(findAll(part(g, "liveSetupWhom"), "segment")[1])
        compare(part(g, "liveSetupModeTitle").text, "When Sam uses the VPN")
        compare(part(g, "liveSetupMode_off").checked, true)
        verify(!drawn(g, "liveSetupVpn"), "no VPN to choose at Off")
        verify(!drawn(g, "liveSetupVpnLine"))
        verify(!drawn(g, "liveSetupFallback"))
    }

    function test_protect_with_no_vpn_offers_only_off() {
        opened({ world: { noVpn: true } })
        var g = draw(protectMaker)
        compare(part(g, "liveSetupGroupStatus").text, "Off")
        compare(part(g, "liveSetupGroupStatus").tone, "quiet")
        var off = part(g, "liveSetupMode_off")
        compare(off.checked, true)
        verify(off.enabled)
        verify(!part(g, "liveSetupMode_prefer").enabled, "greyed")
        verify(!part(g, "liveSetupMode_require").enabled, "greyed")
        var why = part(g, "liveSetupNoVpn")
        verify(shown(why))
        compare(why.text, "No VPN is set up on this server.")
        verify(topIn(why, g) > topIn(part(g, "liveSetupMode_require"), g), "under the three choices")
        verify(!drawn(g, "liveSetupVpn"))
        verify(!drawn(g, "liveSetupVpnLine"), "no word for a VPN that is not there")
        verify(!drawn(g, "liveSetupFallback"))
        verify(!drawn(g, "liveSetupVpnWarning"), "Off demands no VPN")
        // A greyed choice sends nothing when pressed.
        press(part(g, "liveSetupMode_require"))
        compare(ruleCalls(), 0)
    }

    // "If the VPN is down, play without it" names the rule's own VPN: while the server lists no
    // VPN, or not that one, it is greyed as the VPN choices are, and a press asks nothing and
    // sends nothing.
    function test_the_fall_back_switch_is_greyed_while_its_vpn_is_not_listed_data() {
        return [
            { tag: "no VPN set up", vpns: [], noVpn: true },
            { tag: "another VPN listed, not the rule's own",
              vpns: [{ id: "home-wg", name: "Home WireGuard", kind: "wireguard", selectableByProfiles: true }], noVpn: false }
        ]
    }
    function test_the_fall_back_switch_is_greyed_while_its_vpn_is_not_listed(data) {
        apiClient.world.egress = { enabled: true, ready: data.vpns.length > 0, activeBindings: 0, availableCapacity: data.vpns.length > 0 ? 4 : 0,
                                   defaultPolicy: { mode: "prefer_protected", policyId: "warp", allowFallback: false },
                                   profiles: data.vpns, assignments: [] }
        opened()
        var g = draw(protectMaker)
        compare(part(g, "liveSetupMode_prefer").checked, true)
        var fallback = part(g, "liveSetupFallback")
        verify(shown(fallback), "the switch of the rule in force is drawn")
        verify(!fallback.enabled, "greyed: the rule's own VPN is not listed")
        compare(store.fallbackChoosable, false)
        if (data.noVpn) {
            var why = part(g, "liveSetupNoVpn")
            verify(shown(why), "the sentence that says why")
            verify(topIn(why, g) < topIn(fallback, g), "above the switch")
            verify(!drawn(g, "liveSetupVpn"))
        } else {
            verify(part(g, "liveSetupVpn").enabled, "another VPN can still be chosen")
        }
        press(fallback)
        fallback.asked(true)
        compare(page.asked.length, 0, "no question for a switch that is greyed")
        verify(!page.question.opened)
        compare(ruleCalls(), 0, "nothing sent")
    }

    // With no VPN set up, nothing that names a VPN is sent: not by the pointer, not by the keys,
    // not by the store asked directly.
    function test_with_no_vpn_set_up_nothing_that_names_one_is_sent_by_any_road() {
        apiClient.world.egress = { enabled: true, ready: false, activeBindings: 0, availableCapacity: 0,
                                   defaultPolicy: { mode: "off", policyId: null, allowFallback: false },
                                   profiles: [],
                                   assignments: [{ id: "e1f2a3b4-c5d6-4e7f-8091-a2b3c4d5e6f9", scopeType: "server_default",
                                                   scopeKey: "", mode: "prefer_protected", policyId: "warp",
                                                   allowFallback: false, revision: 1 }] }
        opened()
        var g = draw(protectMaker)
        compare(part(g, "liveSetupMode_prefer").checked, true)
        verify(store.noVpn)
        var controls = [part(g, "liveSetupMode_require"), part(g, "liveSetupFallback")]
        for (var i = 0; i < controls.length; ++i) {
            verify(!controls[i].enabled, controls[i].objectName + " greyed")
            press(controls[i])
            controls[i].forceActiveFocus()
            keyClick(Qt.Key_Space)
            keyClick(Qt.Key_Return)
        }
        pass()
        verify(!store.setMode("require_protected"))
        verify(!store.setMode("prefer_protected"))
        verify(!store.setVpn("warp"))
        verify(!store.setFallback(true))
        pass()
        compare(page.asked.length, 0, "no question")
        compare(ruleCalls(), 0, "nothing sent")
        // "Off" names no VPN and can still be sent.
        verify(store.setMode("off"))
        compare(ruleCalls(), 1)
    }

    // Under a refusal of the rule's read, nothing of the rule is drawn and no status word; under
    // a failed read after a good one, what was read stays, greyed, still with no status word.
    function test_a_refused_read_draws_nothing_of_the_rule_and_a_failed_one_keeps_it_greyed() {
        opened()
        var g = draw(protectMaker)
        verify(shown(part(g, "liveSetupMode_prefer")))
        compare(part(g, "liveSetupGroupStatus").text, "Use the VPN when it works")

        // A failed read after a good one.
        store.refresh()
        var e = apiOut("egress")
        verify(e !== null)
        apiClient.egressFail("The Live egress service is unavailable.", e.id, { status: 503, code: "LIVE_PROVIDER_UNAVAILABLE", retryable: true })
        settle()
        compare(store.protectState, "failed")
        verify(shown(part(g, "liveSetupProtect")), "what was read stays")
        verify(shown(part(g, "liveSetupMode_prefer")))
        compare(part(g, "liveSetupMode_prefer").checked, true)
        verify(!part(g, "liveSetupMode_prefer").enabled, "greyed")
        verify(!part(g, "liveSetupFallback").enabled, "greyed")
        verify(!drawn(g, "liveSetupGroupStatus"), "no status word over a rule that could not be read again")

        // A refusal.
        store.refresh()
        e = apiOut("egress")
        verify(e !== null)
        apiClient.egressFail("The active profile cannot manage Live egress.", e.id, { status: 403, code: "LIVE_CAPABILITY_REQUIRED", retryable: false })
        settle()
        compare(store.protectState, "notAllowed")
        verify(!drawn(g, "liveSetupProtect"), "nothing of the rule")
        verify(!drawn(g, "liveSetupWhom"))
        verify(!drawn(g, "liveSetupWhomChoice"))
        verify(!drawn(g, "liveSetupMode_off") && !drawn(g, "liveSetupMode_prefer") && !drawn(g, "liveSetupMode_require"))
        verify(!drawn(g, "liveSetupVpn"))
        verify(!drawn(g, "liveSetupFallback"))
        verify(!drawn(g, "liveSetupGroupStatus"), "no status word")
        // The part also draws nothing while the store says the rule is not drawn.
        compare(part(g, "liveSetupProtect").visible, false)
        compare(part(g, "liveSetupProtect").height, 0)
    }

    function test_a_rule_for_one_add_on_is_said_in_the_grey_line() {
        apiClient.world.egress.assignments.push({ id: "e1f2a3b4-c5d6-4e7f-8091-a2b3c4d5e6f7", scopeType: "provider", scopeKey: local(),
                                                  mode: "require_protected", policyId: "warp", allowFallback: false, revision: 1 })
        opened()
        var g = draw(protectMaker)
        var help = part(g, "liveSetupGroupHelp")
        verify(shown(help))
        compare(help.text, "One add-on has a rule of its own, set outside the app.")
        compare(part(g, "liveSetupGroupStatus").text, "Use the VPN when it works", "the status word is still the rule for everyone")
    }

    function test_the_orange_line_shows_exactly_when_the_store_says_data() {
        return [
            { tag: "the rule for everyone needs the VPN", def: "require_protected", expect: "Live TV must use the VPN, and the VPN isn't ready." },
            { tag: "a profile's own rule needs it", def: "off", kids: "require_protected",
              expect: "Live TV must use the VPN for Kids, and the VPN isn't ready." },
            { tag: "nothing needs it", def: "off", expect: "" }
        ]
    }
    function test_the_orange_line_shows_exactly_when_the_store_says(data) {
        var assignments = []
        if (data.kids !== undefined) {
            assignments.push(rowOf("profile", kids(), data.kids, false, 2))
        }
        // No VPN set up: the only "not ready" a real server says.
        apiClient.world.egress = { enabled: true, ready: false, activeBindings: 0, availableCapacity: 0,
                                   defaultPolicy: { mode: data.def, policyId: data.def === "off" ? null : "warp", allowFallback: false },
                                   profiles: [], assignments: assignments }
        opened()
        var g = draw(protectMaker)
        compare(store.orangeLine, data.expect)
        if (data.expect === "") {
            verify(!drawn(g, "liveSetupVpnWarning"))
            return
        }
        var line = part(g, "liveSetupVpnWarning")
        verify(shown(line))
        compare(line.text, data.expect)
        verify(sameColour(part(line, "liveSetupWarningText").color, Glasshouse.Tokens.orange))
        verify(topIn(line, g) < topIn(part(g, "liveSetupProtect"), g), "over the card")
        verify(shown(part(g, "liveSetupNoVpn")), "and the reason in the group")
    }

    function test_a_choice_that_weakens_asks_first_and_one_that_does_not_is_sent_at_once() {
        // The server's own settings ask for nothing, and a rule for everyone is saved: "Off" is a
        // true weakening here.
        opened({ world: { serverAsks: "off", everyone: "prefer_protected" } })
        var g = draw(protectMaker)
        // "Off" takes the VPN away: the question first.
        press(part(g, "liveSetupMode_off"))
        var q = questionOpen()
        var expected = store.words.question("vpnOff", { name: "" })
        compare(q.title, expected.title)
        compare(q.message, expected.message)
        compare(q.confirmText, "Stop using it")
        compare(ruleCalls(), 0, "nothing sent before the answer")
        press(questionButton("confirmCancel"))
        tryCompare(q, "visible", false)
        compare(ruleCalls(), 0, "Cancel sends nothing")
        compare(part(g, "liveSetupMode_prefer").checked, true, "the choice shows the rule, unchanged")

        // "Always use the VPN" weakens nothing: sent at once, and only its own choice is busy.
        press(part(g, "liveSetupMode_require"))
        verify(!page.question.opened, "no question")
        compare(ruleArgs(), ["server_default", "", "require_protected", "warp", false, 1])
        compare(store.protectBusy, "mode")
        compare(part(g, "liveSetupMode_require").busy, true)
        verify(shown(part(part(g, "liveSetupMode_require").parent, "liveSetupModeBusy")), "the busy mark beside the choice asked")
        compare(findAll(g, "liveSetupModeBusy").filter(function(one) { return testCase.shown(one) }).length, 1, "and beside no other")
        compare(part(g, "liveSetupMode_off").busy, false)
        // The other controls wait while the change is out: the store would send nothing for them.
        verify(!part(g, "liveSetupMode_off").enabled)
        verify(!part(g, "liveSetupVpn").enabled)
        verify(!part(g, "liveSetupFallback").enabled)
        verify(part(g, "liveSetupWhom").enabled, "choosing whom is never busy")
        press(part(g, "liveSetupMode_off"))
        compare(ruleCalls(), 1, "a greyed choice sends nothing")
        verify(!page.question.opened)
        answerRule()
        compare(part(g, "liveSetupMode_require").checked, true)
        compare(part(g, "liveSetupMode_require").busy, false)
        compare(findAll(g, "liveSetupModeBusy").filter(function(one) { return testCase.shown(one) }).length, 0)
        verify(part(g, "liveSetupMode_off").enabled)
        compare(part(g, "liveSetupGroupStatus").text, "Always use the VPN")
        verify(!drawn(g, "liveSetupFallback"))

        // From "Always" to "Use the VPN when it works" is no weakening.
        press(part(g, "liveSetupMode_prefer"))
        verify(!page.question.opened)
        compare(ruleArgs(), ["server_default", "", "prefer_protected", "warp", false, 2])
        answerRule()
        compare(part(g, "liveSetupFallback").checked, false)

        // Playing without the VPN weakens: the question first; switching it off does not.
        press(part(g, "liveSetupFallback"))
        q = questionOpen()
        expected = store.words.question("fallbackOn", {})
        compare(q.title, expected.title)
        compare(q.message, expected.message)
        compare(q.confirmText, "Play without it")
        compare(ruleCalls(), 2)
        press(questionButton("confirmAccept"))
        tryCompare(q, "visible", false)
        compare(ruleArgs(), ["server_default", "", "prefer_protected", "warp", true, 3])
        compare(store.protectBusy, "fallback")
        compare(part(g, "liveSetupFallback").busy, true)
        answerRule()
        compare(part(g, "liveSetupFallback").checked, true)
        press(part(g, "liveSetupFallback"))
        verify(!page.question.opened)
        compare(ruleArgs(), ["server_default", "", "prefer_protected", "warp", false, 4])
        answerRule()

        // "Off", accepted, is sent.
        press(part(g, "liveSetupMode_off"))
        q = questionOpen()
        press(questionButton("confirmAccept"))
        tryCompare(q, "visible", false)
        compare(ruleArgs(), ["server_default", "", "off", "", false, 5])
        answerRule()
        compare(part(g, "liveSetupMode_off").checked, true)
        verify(!drawn(g, "liveSetupVpn"))
        compare(page.asked.length, 3, "three questions in all")
    }

    function test_turning_a_profiles_rule_off_names_the_profile() {
        apiClient.world.egress.assignments.push(rowOf("profile", kids(), "require_protected", false, 2))
        opened()
        var g = draw(protectMaker)
        press(findAll(part(g, "liveSetupWhom"), "segment")[2])
        press(part(g, "liveSetupMode_off"))
        var q = questionOpen()
        var expected = store.words.question("vpnOff", { name: "Kids" })
        compare(q.title, "Stop using the VPN for Kids?")
        compare(q.message, expected.message)
        press(questionButton("confirmAccept"))
        tryCompare(q, "visible", false)
        compare(ruleArgs(), ["profile", kids(), "off", "", false, 1])
    }

    function test_another_vpn_is_sent_at_once() {
        apiClient.world.egress.profiles.push({ id: "home-wg", name: "Home WireGuard", kind: "wireguard", selectableByProfiles: true })
        opened()
        var g = draw(protectMaker)
        var vpn = part(g, "liveSetupVpn")
        compare(vpn.options.length, 2)
        vpn.picked("home-wg")
        verify(!page.question.opened, "another VPN weakens nothing")
        compare(ruleArgs(), ["server_default", "", "prefer_protected", "home-wg", true, 0])
        compare(store.protectBusy, "vpn")
        compare(vpn.busy, true)
        answerRule()
        compare(part(g, "liveSetupVpn").value, "home-wg")
        compare(part(g, "liveSetupVpn").busy, false)
    }

    // The rule for everyone is the stronger of the server's own default and the row saved for
    // everyone. A choice weaker than the server's own default cannot take effect: under
    // "Everyone" it is greyed, with one grey line under the choices, and nothing weaker is sent.
    function test_a_choice_weaker_than_the_servers_own_default_is_greyed_with_one_line_data() {
        return [
            { tag: "the server asks for Always, Off saved", asks: "require_protected", saved: "off",
              inForce: "require_protected", word: "Always use the VPN", greyed: ["off", "prefer_protected"] },
            { tag: "the server asks for When it works, nothing saved", asks: "prefer_protected",
              inForce: "prefer_protected", word: "Use the VPN when it works", greyed: ["off"] },
            { tag: "the saved row is stronger than the server's own", asks: "prefer_protected", saved: "require_protected",
              inForce: "require_protected", word: "Always use the VPN", greyed: ["off"], line: "Use the VPN when it works" },
            { tag: "the server asks for nothing", asks: "off", saved: "prefer_protected",
              inForce: "prefer_protected", word: "Use the VPN when it works", greyed: [] }
        ]
    }
    function test_a_choice_weaker_than_the_servers_own_default_is_greyed_with_one_line(data) {
        opened({ world: { serverAsks: data.asks, everyone: data.saved } })
        var g = draw(protectMaker)
        compare(part(g, "liveSetupGroupStatus").text, data.word, "the status word is the rule in force")
        var names = ["off", "prefer", "require"], modes = ["off", "prefer_protected", "require_protected"]
        for (var i = 0; i < 3; ++i) {
            var choice = part(g, "liveSetupMode_" + names[i])
            compare(choice.checked, modes[i] === data.inForce, names[i] + ": the rule in force is checked")
            compare(choice.enabled, data.greyed.indexOf(modes[i]) < 0, names[i] + ": greyed only when weaker than the server's own")
        }
        // The VPN and the fall-back show the rule in force.
        verify(shown(part(g, "liveSetupVpn")))
        compare(part(g, "liveSetupVpn").value, "warp")
        compare(drawn(g, "liveSetupFallback"), data.inForce === "prefer_protected")
        if (data.greyed.length === 0) {
            verify(!drawn(g, "liveSetupServerAsks"), "nothing greyed: no line")
            return
        }
        var lines = findAll(g, "liveSetupServerAsks").filter(function(one) { return testCase.shown(one) })
        compare(lines.length, 1, "one grey line")
        var line = lines[0]
        var asked = data.line !== undefined ? data.line : data.word
        compare(line.text, "This server's own settings ask for at least “" + asked
                           + "”. That is changed in the server's settings, not from the app.")
        compare(line.text, store.serverAsksLine)
        verify(sameColour(line.color, Glasshouse.Tokens.text2), "grey")
        verify(topIn(line, g) >= topIn(part(g, "liveSetupMode_require"), g) + part(g, "liveSetupMode_require").height,
               "under the three choices")
        verify(line.lineCount > 1, "it wraps in the card")
        verify(leftIn(line, g) + line.width <= g.width - 18)
        var card = part(g, "liveSetupProtect")
        verify(topIn(line, card) + line.height <= card.height)

        // A weaker choice can't be pressed, by the pointer or otherwise: no question, nothing sent.
        press(part(g, "liveSetupMode_off"))
        card.chooseMode("off")
        for (var w = 0; w < data.greyed.length; ++w) {
            card.chooseMode(data.greyed[w])
        }
        wait(50)
        verify(!page.question.opened, "no question")
        compare(page.asked.length, 0)
        compare(ruleCalls(), 0, "nothing weaker is sent")
        compare(store.protectBusy, "")
        compare(findAll(g, "liveSetupModeBusy").filter(function(one) { return testCase.shown(one) }).length, 0, "no busy mark")

        // A person's own choices are never greyed, and the line is not said for them.
        press(findAll(part(g, "liveSetupWhom"), "segment")[2])
        compare(store.whom, kids())
        verify(part(g, "liveSetupMode_off").enabled && part(g, "liveSetupMode_prefer").enabled
               && part(g, "liveSetupMode_require").enabled, "a person's choices are not greyed")
        verify(!drawn(g, "liveSetupServerAsks"))
        compare(part(g, "liveSetupWhomSentence").text, "For everyone: " + data.word + ". The strictest rule that applies always wins.")
        // Back to everyone: greyed again.
        press(findAll(part(g, "liveSetupWhom"), "segment")[0])
        verify(!part(g, "liveSetupMode_off").enabled)
        verify(drawn(g, "liveSetupServerAsks"))
    }

    // A change of the VPN or of the fall-back by the owner is saved for everyone with the mode in
    // force, even when the server's own default is what stands.
    function test_the_vpn_and_the_fall_back_change_the_rule_in_force() {
        apiClient.world = apiClient.sampleWorld({ serverAsks: "require_protected", everyone: "off" })
        apiClient.world.egress.profiles.push({ id: "home-wg", name: "Home WireGuard", kind: "wireguard", selectableByProfiles: true })
        opened()
        var g = draw(protectMaker)
        compare(part(g, "liveSetupMode_require").checked, true)
        part(g, "liveSetupVpn").picked("home-wg")
        verify(!page.question.opened)
        compare(ruleArgs(), ["server_default", "", "require_protected", "home-wg", false, 1], "the saved row's number, the mode in force")
        answerRule()
        compare(part(g, "liveSetupVpn").value, "home-wg")
        compare(part(g, "liveSetupMode_require").checked, true)
    }
    function test_the_fall_back_of_the_servers_own_default_is_saved_for_everyone() {
        opened({ world: { serverAsks: "prefer_protected" } })
        var g = draw(protectMaker)
        var fallback = part(g, "liveSetupFallback")
        verify(shown(fallback))
        compare(fallback.checked, true, "the server's own fall-back")
        press(fallback)
        verify(!page.question.opened, "switching it off weakens nothing")
        compare(ruleArgs(), ["server_default", "", "prefer_protected", "warp", false, 0], "nothing saved yet: number 0")
        answerRule()
        compare(part(g, "liveSetupFallback").checked, false)
        compare(part(g, "liveSetupMode_prefer").checked, true)
    }

    // "Saved" belongs to the "For whom" it was said for.
    function test_the_protect_note_shows_only_for_whom_it_was_said() {
        opened()
        var g = draw(protectMaker)
        press(part(g, "liveSetupMode_require"))
        answerRule()
        noteIs(part(g, "liveSetupProtectNote"), "liveSetupProtectNoteText", "Saved", "good")
        press(findAll(part(g, "liveSetupWhom"), "segment")[2])
        compare(store.whom, kids())
        verify(!drawn(g, "liveSetupProtectNote"), "not under another person's rule")
        press(findAll(part(g, "liveSetupWhom"), "segment")[0])
        noteIs(part(g, "liveSetupProtectNote"), "liveSetupProtectNoteText", "Saved", "good")
    }

    function test_the_protect_note_in_each_tone_with_its_fold_data() {
        return [
            { tag: "saved", how: "saved", words: "Saved", tone: "good", code: "" },
            { tag: "changed meanwhile", how: "conflict", words: "This changed meanwhile. Look and try once more.", tone: "calm",
              code: "LIVE_SESSION_CONFLICT" },
            { tag: "an answer Elixir does not understand", how: "unknown", words: "The server answered in a way Elixir doesn't understand.",
              tone: "bad", code: "LIVE_EGRESS_SOMETHING" },
            { tag: "another change still out", how: "wait", words: "Wait a moment: another change is still being saved.", tone: "calm",
              code: "" }
        ]
    }
    function test_the_protect_note_in_each_tone_with_its_fold(data) {
        opened()
        var g = draw(protectMaker)
        if (data.how === "wait") {
            store.turnOff(local())
            press(part(g, "liveSetupMode_require"))
            compare(ruleCalls(), 0, "nothing sent while another change is out")
        } else {
            press(part(g, "liveSetupMode_require"))
            if (data.how === "saved") {
                answerRule()
            } else {
                apiClient.egressPolicyFail("The server's own sentence.", undefined,
                                           data.how === "conflict" ? { status: 409, code: "LIVE_SESSION_CONFLICT", retryable: true }
                                                                   : { status: 409, code: "LIVE_EGRESS_SOMETHING", retryable: false })
                pass()
            }
        }
        waitForRendering(g)
        var note = part(g, "liveSetupProtectNote")
        noteIs(note, "liveSetupProtectNoteText", data.words, data.tone)
        var card = part(g, "liveSetupProtect")
        verify(topIn(note, card) > topIn(part(g, "liveSetupMode_require"), card), "at the foot of the card")
        verify(topIn(note, card) + note.height <= card.height)
        if (data.code === "") {
            verify(!drawn(g, "liveSetupProtectNoteFold"), "no code, no fold")
            return
        }
        var toggle = part(g, "liveSetupProtectNoteFold")
        verify(shown(toggle))
        var fold = toggle.parent
        compare(fold.open, false, "closed")
        compare(toggle.Accessible.name, "What the server answered", "the fold under a note is named apart")
        compare(fold.rows[0].label, "Code")
        compare(fold.rows[0].value, data.code)
        compare(fold.rows[1].value, "The server's own sentence.")
        // The controls show the rule as it is: nothing was saved.
        compare(part(g, "liveSetupMode_prefer").checked, true)
    }

    function test_protect_draws_nothing_it_has_not_read_and_waits_while_its_read_fails() {
        apiClient.world.egress.assignments = []
        store = createTemporaryObject(storeMaker, testCase)
        store.active = true
        // Everything answers but the VPN rule, which is refused.
        for (var round = 0; round < 4; ++round) {
            pass()
            var reads = ["browse", "adminProviders", "adminSessions"]
            var out = liveApiClient.outIds().slice()
            for (var i = 0; i < out.length; ++i) {
                var one = sentWith(out[i])
                if (one !== null && reads.indexOf(nameOf(one)) >= 0) {
                    liveApiClient.answerWorld(out[i])
                }
            }
            while (apiOut("profileList") !== null) {
                apiClient.profileListArrives()
            }
        }
        var e = apiOut("egress")
        verify(e !== null)
        apiClient.egressFail("The Live egress service is unavailable.", e.id, { status: 503, code: "LIVE_PROVIDER_UNAVAILABLE", retryable: true })
        pass()
        compare(store.protectState, "failed")
        page = createTemporaryObject(pageMaker, host)
        var g = draw(protectMaker)
        verify(shown(part(g, "liveSetupGroupFailed")))
        verify(!drawn(g, "liveSetupMode_off"), "no rule is drawn that was never read")
        verify(!drawn(g, "liveSetupWhom"))
        // Read once it works.
        press(part(g, "liveSetupGroupRetry"))
        apiClient.egressAnswer()
        pass()
        compare(store.protectState, "shown")
        verify(shown(part(g, "liveSetupMode_off")))
        verify(part(g, "liveSetupMode_require").enabled)
        // A later read refused: the rule read before stays drawn, and the controls wait.
        store.refresh()
        e = apiOut("egress")
        apiClient.egressFail("The Live egress service is unavailable.", e.id, { status: 503, code: "LIVE_PROVIDER_UNAVAILABLE", retryable: true })
        settle()
        compare(store.protectState, "failed")
        verify(!part(g, "liveSetupMode_off").enabled)
        verify(!part(g, "liveSetupMode_require").enabled)
        verify(!part(g, "liveSetupVpn").enabled)
        verify(!part(g, "liveSetupFallback").enabled)
        press(part(g, "liveSetupMode_require"))
        compare(ruleCalls(), 0)
    }

    function test_for_whom_becomes_a_choice_list_when_the_segments_do_not_fit() {
        opened()
        var g = draw(protectMaker, { width: 220 })
        verify(!drawn(g, "liveSetupWhom"), "the segments do not fit")
        var choice = part(g, "liveSetupWhomChoice")
        verify(shown(choice))
        compare(choice.value, "")
        compare(choice.options.map(function(one) { return one.label }), ["Everyone", "Sam", "Kids"])
        compare(choice.menuEdge, "left")
        compare(choice.keyboardBack, true)
        choice.picked(kids())
        compare(store.whom, kids())
        compare(part(g, "liveSetupWhomChoice").value, kids())
        verify(leftIn(choice, g) + choice.width <= g.width - 18)
        // Every line wraps in the narrow column.
        verify(part(g, "liveSetupWhomSentence").lineCount > 1)
        verify(leftIn(part(g, "liveSetupWhomSentence"), g) + part(g, "liveSetupWhomSentence").width <= g.width - 18)
    }

    // ================= "Allowed addresses" =================

    function test_an_address_row_and_the_add_on_choice() {
        opened({ world: { rules: 1, twoAddOns: true } })
        store.openGroup("addresses")
        settle()
        sheets()
        var g = draw(addressesMaker)
        var r = part(g, "liveSetupAddress:" + ruleOne())
        compare(part(r, "liveSetupRowTitle").text, "streams.example.org/hls")
        compare(part(r, "liveSetupRowLine").text, "Secure web · on the internet · the server may fetch from here")
        compare(r.textX, 18, "no tile")
        var edit = part(r, "liveSetupEdit"), remove = part(r, "liveSetupRemove")
        compare(edit.text, "Edit…")
        compare(remove.text, "Remove…")
        compare(edit.variant, "secondary")
        compare(remove.variant, "secondary")
        verify(leftIn(edit, r) < leftIn(remove, r), "Edit… first")

        // With two add-ons, the choice of the add-on, first in the card.
        var choice = part(g, "liveSetupAddressAddon")
        verify(shown(choice))
        compare(choice.value, local())
        compare(choice.options.map(function(one) { return one.label }), ["Local Channels", "Night Sports"])
        compare(choice.label, "Add-on")
        verify(topIn(choice, g) < topIn(r, g))
        var m = mark()
        choice.picked(night())
        compare(store.addressAddon, night())
        compare(asked(m), ["destinationRules"], "that add-on's addresses are read")
        settle()
        compare(store.addressesState, "empty")
        verify(shown(part(g, "liveSetupGroupEmpty")))
        verify(shown(part(g, "liveSetupAddressAddon")), "the choice stays over an empty list")
        verify(shown(part(g, "liveSetupAddAddress")), "and so does the way to add one")

        // "Add an address…" opens the sheet on a fresh draft.
        var add = part(g, "liveSetupAddAddress")
        compare(add.text, "Add an address…")
        compare(add.variant, "quiet")
        compare(add.icon, "plus")
        press(add)
        tryCompare(addressSheet, "opened", true)
        compare(store.draft.ruleId, "")
        compare(addressSheet.title, "Add an address")
        compare(addressSheet.subtitle, "For Night Sports")
    }

    function test_one_add_on_draws_no_add_on_choice_and_edit_and_remove_ask_the_store() {
        opened({ world: { rules: 2 } })
        store.openGroup("addresses")
        settle()
        sheets()
        var g = draw(addressesMaker)
        verify(!drawn(g, "liveSetupAddressAddon"), "one add-on: no choice")
        var r = part(g, "liveSetupAddress:" + ruleOne())
        press(part(r, "liveSetupEdit"))
        tryCompare(addressSheet, "opened", true)
        compare(store.draft.ruleId, ruleOne())
        compare(addressSheet.title, "Edit an address")
        compare(part(addressSheet.contentItem, "liveSetupAddressHost").text, "streams.example.org")
        press(part(addressSheet.contentItem, "liveSetupAddressCancel"))
        tryCompare(addressSheet, "visible", false)
        compare(Object.keys(store.draft).length, 0, "closing drops the draft")

        // "Remove…" asks first; Cancel sends nothing; accepted, one request, the row busy.
        press(part(r, "liveSetupRemove"))
        var q = questionOpen()
        var expected = store.words.question("removeAddress", { addonName: "Local Channels" })
        compare(q.title, "Remove this address?")
        compare(q.message, expected.message)
        compare(q.confirmText, "Remove")
        var m = mark()
        press(questionButton("confirmCancel"))
        tryCompare(q, "visible", false)
        compare(asked(m), [])
        press(part(r, "liveSetupRemove"))
        q = questionOpen()
        press(questionButton("confirmAccept"))
        tryCompare(q, "visible", false)
        compare(asked(m), ["destinationRuleDelete"])
        compare(part(r, "liveSetupRemove").busy, true, "its own change is out")
        verify(!part(r, "liveSetupEdit").enabled)
        // Refused because it changed meanwhile: said on the row.
        failOp("destinationRuleDelete", liveApiClient.serverError("LIVE_REVISION_CONFLICT", "Changed.", false, { status: 409 }))
        r = part(g, "liveSetupAddress:" + ruleOne())
        compare(part(r, "liveSetupRowNoteText").text, "This changed meanwhile. Look and try once more.")
        // The change is over when the read it asked for has ended.
        compare(part(r, "liveSetupRemove").busy, true, "busy until the read it asked for ends")
        settle()
        r = part(g, "liveSetupAddress:" + ruleOne())
        compare(part(r, "liveSetupRowNoteText").text, "This changed meanwhile. Look and try once more.")
        compare(part(r, "liveSetupRemove").busy, false)
        verify(drawn(r, "liveSetupRowNoteFold"), "the server's code in a closed fold")
    }

    // With no add-on bringing Live TV there is nothing an address could be for: the group says so
    // and offers nothing to add.
    function test_with_no_add_on_no_address_can_be_added() {
        apiClient.world = apiClient.sampleWorld({})
        apiClient.world.providers = []
        opened()
        store.openGroup("addresses")
        settle()
        sheets()
        var g = draw(addressesMaker)
        compare(store.addressesState, "empty")
        verify(shown(part(g, "liveSetupGroupEmpty")))
        compare(part(g, "liveSetupGroupEmptyText").text, "No add-on brings Live TV yet.")
        verify(!drawn(g, "liveSetupAddAddress"), "nothing to add an address to")
        verify(!drawn(g, "liveSetupAddressAddon"))
        // With an add-on again, the way to add one comes back.
        apiClient.world = apiClient.sampleWorld({})
        store.refresh()
        settle()
        compare(part(g, "liveSetupGroupEmptyText").text, "No allowed addresses.")
        verify(drawn(g, "liveSetupAddAddress"))
    }

    function test_a_long_address_wraps_and_its_row_grows() {
        var longHost = "channels-of-a-very-long-name-that-goes-on-and-on-and-on.example.com"
        apiClient.world = apiClient.sampleWorld({ rules: 1 })
        apiClient.world.rules[local()][0].host = longHost
        apiClient.world.rules[local()][0].path = "/a/path/that/goes/on/and/on/for/ever/and/ever/and/ever/index.m3u8"
        opened()
        store.openGroup("addresses")
        settle()
        sheets()
        var g = draw(addressesMaker, { width: 560 })
        var r = part(g, "liveSetupAddress:" + ruleOne())
        var title = part(r, "liveSetupRowTitle")
        verify(title.lineCount > 1, "the address wraps")
        compare(title.elide, Text.ElideNone)
        verify(r.height > 66)
        verify(leftIn(title, r) + title.width <= leftIn(part(r, "liveSetupEdit"), r) || r.stackedTrail)
    }

    function test_the_address_sheet_draws_the_stores_draft() {
        opened()
        store.openGroup("addresses")
        settle()
        sheets()
        addressSheet.openFor("")
        tryCompare(addressSheet, "opened", true)
        var c = addressSheet.contentItem
        compare(addressSheet.objectName, "liveSetupAddressSheet")
        compare(addressSheet.width, 560)
        compare(addressSheet.subtitle, "For Local Channels")
        var kind = part(c, "liveSetupAddressKind"), where = part(c, "liveSetupAddressWhere")
        var hostField = part(c, "liveSetupAddressHost"), port = part(c, "liveSetupAddressPort"), path = part(c, "liveSetupAddressPath")
        var fetch = part(c, "liveSetupAddressFetch"), signIn = part(c, "liveSetupAddressSignIn"), direct = part(c, "liveSetupAddressDirect")
        compare(kind.value, "https")
        compare(kind.options.map(function(one) { return one.label }), ["Web", "Secure web", "RTMP", "SRT"])
        compare(Math.round(kind.width), 168)
        compare(where.index, 0)
        compare(where.options.map(function(one) { return one.label }), ["On the internet", "On your home network"])
        compare(hostField.label, "Address")
        compare(hostField.text, "")
        // The empty field shows an example of an address, from the words.
        compare(hostField.placeholder, "channels.example.com")
        compare(hostField.placeholder, store.words.hostExample)
        compare(port.label, "Port")
        compare(port.text, "443")
        compare(Math.round(port.width), 120)
        compare(path.label, "Path starts with")
        compare(path.text, "/")
        compare([fetch.checked, signIn.checked, direct.checked], [true, false, false])
        compare([fetch.text, signIn.text, direct.text], ["The server may fetch from here", "Send the add-on's sign-in to this address",
                                                         "Let apps play from this address directly"])
        compare(part(c, "liveSetupAddressKindLabel").text, "Kind of address")
        compare(part(c, "liveSetupAddressWhereLabel").text, "Where it is")
        var accept = part(addressSheet.contentItem, "liveSetupAddressAccept")
        compare(accept.text, "Add address")
        verify(!accept.enabled, "an empty address: the button waits")
        compare(part(addressSheet.contentItem, "liveSetupAddressCancel").text, "Cancel")
        verify(!drawn(c, "liveSetupAddressHostError"), "an untouched empty address is not told off")

        // Each edit goes to the store's draft; the controls show the draft.
        typeInto(hostField, "cdn.example.net")
        compare(store.draft.host, "cdn.example.net")
        compare(hostField.text, "cdn.example.net")
        verify(accept.enabled)
        kind.picked("rtmp")
        compare(store.draft.kind, "rtmp")
        compare(part(c, "liveSetupAddressPort").text, "1935", "the usual port follows the kind")
        kind.picked("https")
        press(findAll(where, "segment")[1])
        compare(store.draft.place, "private_lan")
        compare(where.index, 1)
        press(signIn)
        compare(store.draft.signIn, true)
        compare(signIn.checked, true)
        press(fetch)
        compare(store.draft.fetch, false)
        typeInto(path, "live")
        compare(store.draft.path, "/live")

        // Leaving an emptied address field tells the store it was touched.
        var sheetM = mark()
        hostField.clear()
        compare(store.draft.host, "")
        port.takeFocus()
        tryCompare(port, "focused", true)
        compare(store.draft.touched.host, true)
        var hostError = part(c, "liveSetupAddressHostError")
        verify(shown(hostError))
        compare(hostError.text, "Give the address.")
        compare(asked(sheetM), [], "the sheet itself sends nothing")
    }

    // Two add-ons whose names cannot be read: the sheet names the add-on as its choice does.
    function test_an_address_of_a_numbered_nameless_add_on_is_for_that_number() {
        apiClient.listsOff = true
        opened({ world: { rules: 1, twoAddOns: true } })
        store.openGroup("addresses")
        settle()
        sheets()
        var g = draw(addressesMaker)
        var choice = part(g, "liveSetupAddressAddon")
        compare(choice.options.map(function(one) { return one.label }), ["Add-on 1", "Add-on 2"])
        compare(store.addressAddonName, "Add-on 1")
        addressSheet.openFor(ruleOne())
        tryCompare(addressSheet, "opened", true)
        compare(addressSheet.subtitle, "For Add-on 1")
        press(part(addressSheet.contentItem, "liveSetupAddressCancel"))
        tryCompare(addressSheet, "visible", false)
        choice.picked(night())
        settle()
        compare(store.addressAddonName, "Add-on 2")
        press(part(g, "liveSetupAddAddress"))
        tryCompare(addressSheet, "opened", true)
        compare(addressSheet.subtitle, "For Add-on 2")
    }

    // One add-on named and one whose name cannot be read: the named one by its name; the other
    // is the only one with no name, its choice reads "Add-on" and the sheet "For this add-on".
    function test_an_address_of_a_named_and_a_nameless_add_on() {
        var w = apiClient.sampleWorld({ rules: 1, twoAddOns: true })
        w.providers[1].name = ""
        apiClient.world = w
        opened()
        store.openGroup("addresses")
        settle()
        sheets()
        var g = draw(addressesMaker)
        var choice = part(g, "liveSetupAddressAddon")
        compare(choice.options.map(function(one) { return one.label }), ["Local Channels", "Add-on"])
        compare(store.addressAddonName, "Local Channels")
        addressSheet.openFor(ruleOne())
        tryCompare(addressSheet, "opened", true)
        compare(addressSheet.subtitle, "For Local Channels")
        press(part(addressSheet.contentItem, "liveSetupAddressCancel"))
        tryCompare(addressSheet, "visible", false)
        choice.picked(night())
        settle()
        compare(store.addressAddonName, "")
        press(part(g, "liveSetupAddAddress"))
        tryCompare(addressSheet, "opened", true)
        compare(addressSheet.subtitle, "For this add-on")
    }
    // No add-on at all: no name to give.
    function test_an_address_with_no_add_on_names_none() {
        var w = apiClient.sampleWorld({})
        w.providers = []
        w.rules = ({})
        apiClient.world = w
        opened()
        store.openGroup("addresses")
        settle()
        compare(store.addressAddonName, "")
        verify(store.addressesNoAddon)
    }

    function test_an_address_of_an_add_on_without_a_name_is_for_this_add_on() {
        apiClient.listsOff = true
        opened({ world: { rules: 1 } })
        store.openGroup("addresses")
        settle()
        sheets()
        compare(store.addressAddonName, "")
        addressSheet.openFor(ruleOne())
        tryCompare(addressSheet, "opened", true)
        compare(addressSheet.subtitle, "For this add-on")
        compare(addressSheet.title, "Edit an address")
        compare(part(addressSheet.contentItem, "liveSetupAddressAccept").text, "Save")
        verify(!part(addressSheet.contentItem, "liveSetupAddressAccept").enabled, "nothing changed yet: Save waits")
    }

    function test_each_broken_rule_is_said_under_its_field_data() {
        var longHost = new Array(255).join("a")
        var longPath = "/" + new Array(2049).join("a")
        return [
            { tag: "the empty address, touched", set: {}, touch: true, field: "Host", words: "Give the address." },
            { tag: "an address with a slash", set: { host: "cdn.example.net/live" }, field: "Host",
              words: "Give only the address, without /, ?, # or @." },
            { tag: "an address too long", set: { host: longHost }, field: "Host", words: "This address is too long." },
            { tag: "a port that is not a number", set: { host: "cdn.example.net", port: "44x" }, field: "Port",
              words: "Give a port from 1 to 65535." },
            { tag: "a path without its slash", set: { host: "cdn.example.net", path: "live" }, field: "Path",
              words: "The path must start with /." },
            { tag: "a path with a question mark", set: { host: "cdn.example.net", path: "/live?x" }, field: "Path",
              words: "The path can't have ? or #." },
            { tag: "a path too long", set: { host: "cdn.example.net", path: longPath }, field: "Path", words: "This path is too long." },
            { tag: "RTMP not fetched", set: { kind: "rtmp", host: "cdn.example.net", fetch: false }, field: "Fetch",
              words: "RTMP and SRT addresses can only be fetched by the server." },
            { tag: "the sign-in to plain web", set: { kind: "http", host: "cdn.example.net", signIn: true }, field: "SignIn",
              words: "Sending the sign-in needs a secure web address the server may fetch from." },
            { tag: "apps playing from the home network", set: { place: "private_lan", host: "cdn.example.net", direct: true },
              field: "Direct", words: "An address on your home network can't be played from directly." },
            { tag: "apps playing from plain web", set: { kind: "http", host: "cdn.example.net", direct: true }, field: "Direct",
              words: "Playing straight from here needs a secure web address the server may fetch from." },
            { tag: "a port typed into the address", set: { host: "cdn.example.net:8443" }, field: "Host",
              words: "Give the port in its own field." },
            { tag: "an IPv6 address written wrong", set: { host: "fe80::1::2" }, field: "Host",
              words: "This IPv6 address isn't written right." },
            { tag: "an address with an underscore", set: { host: "my_host.example.com" }, field: "Host",
              words: "An address has only letters, numbers, dots and dashes." },
            { tag: "an address with a star", set: { host: "*.example.com" }, field: "Host",
              words: "An address has only letters, numbers, dots and dashes." },
            { tag: "a part of the address starting with a dash", set: { host: "-cdn.example.com" }, field: "Host",
              words: "Each part between dots has 1 to 63 characters and can't start or end with a dash." },
            { tag: "a path with a space", set: { host: "cdn.example.net", path: "/a b" }, field: "Path",
              words: "The path can't have spaces, \\ or *." },
            { tag: "a path with a star", set: { host: "cdn.example.net", path: "/x*" }, field: "Path",
              words: "The path can't have spaces, \\ or *." },
            { tag: "a path with a bad escape", set: { host: "cdn.example.net", path: "/a%zz" }, field: "Path",
              words: "Each % in the path needs two of 0 to 9 or A to F after it." },
            { tag: "a path with an escaped slash", set: { host: "cdn.example.net", path: "/a%2Fb" }, field: "Path",
              words: "A % in the path can't stand for /, \\, a dot or a hidden character." },
            { tag: "apps playing from an address sent the sign-in", set: { host: "cdn.example.net", signIn: true, direct: true },
              field: "Direct", words: "Letting apps play directly can't go with sending the sign-in." }
        ]
    }
    function test_each_broken_rule_is_said_under_its_field(data) {
        opened()
        store.openGroup("addresses")
        settle()
        sheets()
        addressSheet.openFor("")
        tryCompare(addressSheet, "opened", true)
        var c = addressSheet.contentItem
        if (data.set.kind !== undefined) {
            store.setDraft("kind", data.set.kind)
        }
        for (var name in data.set) {
            if (name !== "kind") {
                store.setDraft(name, data.set[name])
            }
        }
        if (data.touch === true) {
            store.touchDraft("host")
        }
        waitForRendering(c)
        var error = part(c, "liveSetupAddress" + data.field + "Error")
        verify(shown(error))
        compare(error.text, data.words)
        // Under its own control: below it and beside no other.
        var control = part(c, "liveSetupAddress" + data.field)
        verify(topIn(error, c) >= topIn(control, c), "under its control")
        verify(leftIn(error, c) + error.width <= leftIn(control, c) + Math.max(control.width, addressSheet.innerWidth) + 1)
        // Only the one sentence of that field, and no other field's.
        var fields = ["Host", "Port", "Path", "Fetch", "SignIn", "Direct"]
        for (var i = 0; i < fields.length; ++i) {
            if (fields[i] !== data.field) {
                verify(!drawn(c, "liveSetupAddress" + fields[i] + "Error"), fields[i] + " says nothing")
            }
        }
        compare(findAll(c, "liveSetupAddress" + data.field + "Error").filter(function(one) { return testCase.shown(one) }).length, 1)
        var accept = part(addressSheet.contentItem, "liveSetupAddressAccept")
        verify(!accept.enabled, "the button waits")
        var m = mark()
        press(accept)
        compare(asked(m), [], "a press of a waiting button sends nothing")
    }

    function test_adding_an_address_asks_nothing_more_and_a_refusal_stays_in_the_sheet() {
        opened()
        store.openGroup("addresses")
        settle()
        sheets()
        addressSheet.openFor("")
        tryCompare(addressSheet, "opened", true)
        store.setDraft("host", "cdn.example.net")
        var accept = part(addressSheet.contentItem, "liveSetupAddressAccept")
        var m = mark()
        press(accept)
        verify(!page.question.opened, "no question before adding")
        compare(asked(m), ["destinationRuleCreate"])
        compare(accept.busy, true)
        verify(addressSheet.busy, "Escape and the x wait for the answer")
        keyClick(Qt.Key_Escape)
        compare(addressSheet.opened, true)
        failOp("destinationRuleCreate", liveApiClient.serverError("LIVE_DESTINATION_RULE_CONFLICT", "There is one.", false, { status: 409 }))
        compare(addressSheet.opened, true, "a refusal stays in the sheet")
        var problem = part(addressSheet.contentItem, "liveSetupAddressProblem")
        noteIs(problem, "liveSetupAddressProblemText", "There's already an address like this, or the server can't take any more.", "bad")
        var toggle = part(addressSheet.contentItem, "liveSetupSheetNoteFold")
        verify(shown(toggle))
        compare(toggle.parent.open, false)
        compare(toggle.Accessible.name, "What the server answered", "the fold under a note is named apart")
        compare(toggle.parent.rows[0].value, "LIVE_DESTINATION_RULE_CONFLICT")
        compare(store.draft.host, "cdn.example.net", "what was typed is kept")
        // Pressed again, it works: the sheet closes and the draft is dropped.
        press(accept)
        answerOp("destinationRuleCreate")
        tryCompare(addressSheet, "visible", false)
        compare(Object.keys(store.draft).length, 0)
        compare(Object.keys(store.sheetNote).length, 0)
    }

    function test_saving_a_changed_address_asks_first_and_closes_only_on_success() {
        opened({ world: { rules: 1 } })
        store.openGroup("addresses")
        settle()
        sheets()
        addressSheet.openFor(ruleOne())
        tryCompare(addressSheet, "opened", true)
        var accept = part(addressSheet.contentItem, "liveSetupAddressAccept")
        compare(accept.text, "Save")
        verify(!accept.enabled)
        typeInto(part(addressSheet.contentItem, "liveSetupAddressPath"), "2")
        compare(store.draft.path, "/hls2")
        verify(accept.enabled)
        var m = mark()
        press(accept)
        var q = questionOpen()
        var expected = store.words.question("changeAddress", { addonName: "Local Channels" })
        compare(q.title, "Change this address?")
        compare(q.message, expected.message)
        compare(q.confirmText, "Change")
        compare(asked(m), [], "nothing sent before the answer")
        press(questionButton("confirmCancel"))
        tryCompare(q, "visible", false)
        compare(asked(m), [])
        compare(addressSheet.opened, true, "the sheet stays")
        press(accept)
        q = questionOpen()
        press(questionButton("confirmAccept"))
        tryCompare(q, "visible", false)
        compare(asked(m), ["destinationRuleUpdate"])
        compare(lastBody("destinationRuleUpdate").path, "/hls2")
        compare(addressSheet.opened, true, "open until the answer")
        answerOp("destinationRuleUpdate")
        tryCompare(addressSheet, "visible", false)
        compare(Object.keys(store.draft).length, 0)
    }

    function test_a_changed_meanwhile_refusal_makes_the_button_wait_for_the_read() {
        opened({ world: { rules: 1 } })
        store.openGroup("addresses")
        settle()
        sheets()
        addressSheet.openFor("")
        tryCompare(addressSheet, "opened", true)
        store.setDraft("host", "cdn.example.net")
        var accept = part(addressSheet.contentItem, "liveSetupAddressAccept")
        press(accept)
        failOp("destinationRuleCreate", liveApiClient.serverError("LIVE_REVISION_CONFLICT", "Changed.", false, { status: 409 }))
        verify(store.sheetReading)
        noteIs(part(addressSheet.contentItem, "liveSetupAddressProblem"), "liveSetupAddressProblemText",
               "This changed meanwhile. Look and try once more.", "calm")
        verify(!accept.enabled, "waits while the read is out")
        settle()
        verify(!store.sheetReading)
        verify(accept.enabled)
    }

    function test_the_address_sheet_closes_at_once_when_the_page_starts_anew() {
        opened()
        store.openGroup("addresses")
        settle()
        sheets()
        addressSheet.openFor("")
        tryCompare(addressSheet, "opened", true)
        store.setDraft("host", "cdn.example.net")
        press(part(addressSheet.contentItem, "liveSetupAddressAccept"))
        verify(addressSheet.busy)
        apiClient.changeProfile(kids())
        tryCompare(addressSheet, "visible", false)
        compare(Object.keys(store.draft).length, 0)
    }

    // ================= "Security keys" =================

    function test_the_key_rows() {
        opened({ world: { watching: 2, relayed: true } })
        store.openGroup("keys")
        settle()
        sheets()
        var g = draw(keysMaker)
        var names = ["envelope", "token_hash", "audit"]
        var titles = ["Locks stream addresses", "Protects sign-in links", "Signs the record of changes"]
        var lines = ["Key in use: env-1", "Key in use: tok-1", "Key in use: aud-1"]
        var tops = []
        for (var i = 0; i < 3; ++i) {
            var r = part(g, "liveSetupKey:" + names[i])
            compare(part(r, "liveSetupRowTitle").text, titles[i])
            compare(part(r, "liveSetupRowLine").text, lines[i])
            compare(r.textX, 18, "no tile")
            var change = part(r, "liveSetupKeyChange")
            compare(change.text, "Change…")
            compare(change.variant, "secondary")
            verify(!drawn(r, "liveSetupRowNote"))
            tops.push(topIn(r, g))
        }
        verify(tops[0] < tops[1] && tops[1] < tops[2], "in the C++'s order")
        verify(!drawn(part(g, "liveSetupKey:audit"), "liveSetupRowHairline"), "the last row has no hairline")
        // The keys' number is only in the group's closed fold.
        var fold = part(g, "liveSetupGroupFold")
        verify(shown(fold))
        compare(fold.parent.open, false)
        compare(fold.parent.rows, [{ label: "Change number of the keys", value: "4" }])

        // "Change…" opens the sheet for that key.
        press(part(part(g, "liveSetupKey:token_hash"), "liveSetupKeyChange"))
        tryCompare(keySheet, "opened", true)
        compare(store.keyDraft.domain, "token_hash")
        compare(keySheet.title, "Use another key for protecting sign-in links")
        typeInto(part(keySheet.contentItem, "liveSetupKeyName"), "tok-2")
        press(part(keySheet.contentItem, "liveSetupKeyUse"))
        compare(part(part(g, "liveSetupKey:token_hash"), "liveSetupKeyChange").busy, true)
        answerOp("keyRotate:token_hash")
        tryCompare(keySheet, "visible", false)
        var done = part(g, "liveSetupKey:token_hash")
        compare(part(done, "liveSetupRowLine").text, "Key in use: tok-2")
        compare(part(done, "liveSetupRowNoteText").text, "Key changed just now. 2 playbacks were stopped.")
        verify(sameColour(part(done, "liveSetupRowNoteText").color, Glasshouse.Tokens.green))
        verify(!drawn(done, "liveSetupRowNoteFold"), "a done note has no fold")
    }

    function test_the_key_sheet_never_shows_a_value_data() {
        return [
            { tag: "envelope", domain: "envelope", title: "Use another key for locking stream addresses", inUse: "env-1", next: "env-2",
              done: "Key changed just now." },
            { tag: "token_hash", domain: "token_hash", title: "Use another key for protecting sign-in links", inUse: "tok-1", next: "tok-2",
              done: "Key changed just now. No playback was stopped." },
            { tag: "audit", domain: "audit", title: "Use another key for signing the record of changes", inUse: "aud-1", next: "aud-2",
              done: "Key changed just now." }
        ]
    }
    function test_the_key_sheet_never_shows_a_value(data) {
        opened()
        store.openGroup("keys")
        settle()
        sheets()
        keySheet.openFor(data.domain, data.inUse)
        tryCompare(keySheet, "opened", true)
        var c = keySheet.contentItem
        compare(keySheet.objectName, "liveSetupKeySheet")
        compare(keySheet.width, 520)
        compare(keySheet.title, data.title)
        compare(keySheet.subtitle, "In use now: " + data.inUse)
        if (data.domain === "token_hash") {
            var warning = part(c, "liveSetupKeyWarning")
            verify(shown(warning))
            compare(warning.text, "Everyone watching Live TV through the server is stopped when this key changes.")
            verify(topIn(warning, c) < topIn(part(c, "liveSetupKeyName"), c), "said first")
        } else {
            verify(!drawn(c, "liveSetupKeyWarning"))
        }
        var field = part(c, "liveSetupKeyName")
        compare(field.label, "Name of a key already set up on the server")
        compare(field.text, "")
        compare(field.echoMode, TextInput.Normal, "a name, not a secret")
        compare(part(c, "liveSetupKeyHelp").text, "Keys are added to the server by whoever installs it. Elixir never shows a key.")
        var use = part(c, "liveSetupKeyUse")
        compare(use.text, "Use this key")
        compare(part(c, "liveSetupKeyCancel").text, "Cancel")
        verify(!use.enabled, "no name: the button waits")
        verify(!drawn(c, "liveSetupKeyNameError"), "an untouched sheet is not told off")

        // The name in use: the button waits, and says why.
        typeInto(field, data.inUse)
        compare(store.keyDraft.name, data.inUse)
        var error = part(c, "liveSetupKeyNameError")
        verify(shown(error))
        compare(error.text, "That key is already in use.")
        verify(!use.enabled)
        var m = mark()
        press(use)
        compare(asked(m), [], "nothing sent")
        // Emptied after an edit: the empty name is said.
        field.clear()
        compare(part(c, "liveSetupKeyNameError").text, "Give the name of a key.")
        typeInto(field, "not a key!")
        compare(part(c, "liveSetupKeyNameError").text, "A key's name has at most 32 letters, numbers, dots, dashes, tildes or underscores.")
        field.clear()
        typeInto(field, data.next)
        verify(!drawn(c, "liveSetupKeyNameError"))
        verify(use.enabled)
        press(use)
        compare(asked(m), ["keyRotate:" + data.domain])
        compare(lastBody("keyRotate:" + data.domain).keyId, data.next)
        compare(use.busy, true)
        answerOp("keyRotate:" + data.domain)
        tryCompare(keySheet, "visible", false)
        compare(row(store.keys, data.domain).note, data.done)
        compare(Object.keys(store.keyDraft).length, 0, "closing drops the sheet's draft")
    }

    function test_a_name_the_server_does_not_hold_is_said_under_the_field_and_other_refusals_at_the_foot() {
        opened()
        store.openGroup("keys")
        settle()
        sheets()
        keySheet.openFor("envelope", "env-1")
        tryCompare(keySheet, "opened", true)
        var c = keySheet.contentItem
        typeInto(part(c, "liveSetupKeyName"), "env-9")
        press(part(c, "liveSetupKeyUse"))
        answerOp("keyRotate:envelope")
        compare(keySheet.opened, true, "a refusal stays in the sheet")
        var error = part(c, "liveSetupKeyNameError")
        verify(shown(error))
        compare(error.text, "The server has no key by that name.")
        verify(!drawn(c, "liveSetupKeyProblem"), "said under the field, not at the foot")
        // Another refusal is said at the foot, with the server's code in a closed fold.
        press(part(c, "liveSetupKeyUse"))
        failOp("keyRotate:envelope", liveApiClient.serverError("LIVE_KEY_ROTATION_INCOMPLETE", "Half done.", true, { status: 500 }))
        noteIs(part(c, "liveSetupKeyProblem"), "liveSetupKeyProblemText", "The change of key didn't finish on the server. Try again.", "bad")
        var toggle = part(c, "liveSetupSheetNoteFold")
        verify(shown(toggle))
        compare(toggle.parent.rows[0].value, "LIVE_KEY_ROTATION_INCOMPLETE")
        compare(toggle.Accessible.name, "What the server answered", "the fold under a note is named apart")
        press(part(c, "liveSetupKeyCancel"))
        tryCompare(keySheet, "visible", false)
        compare(Object.keys(store.sheetNote).length, 0)
    }

    // "In use now" follows the key the store holds, not the name taken when the sheet opened.
    function test_in_use_now_follows_the_store() {
        opened()
        store.openGroup("keys")
        settle()
        sheets()
        var g = draw(keysMaker)
        press(part(part(g, "liveSetupKey:envelope"), "liveSetupKeyChange"))
        tryCompare(keySheet, "opened", true)
        compare(keySheet.subtitle, "In use now: env-1")
        // Someone else changes the key meanwhile, and the page reads it again.
        apiClient.world.keys.envelope = "env-2"
        store.refresh()
        settle()
        compare(part(part(g, "liveSetupKey:envelope"), "liveSetupRowLine").text, "Key in use: env-2")
        compare(keySheet.subtitle, "In use now: env-2")
        compare(keySheet.opened, true)
    }

    // A key the server names with nothing: the row and the sheet say so in words, never an
    // empty name.
    function test_a_key_named_with_nothing_is_said_in_words() {
        opened()
        store.openGroup("keys")
        settle()
        sheets()
        var g = draw(keysMaker)
        var names = store.keyNames
        store.keyNames = { envelope: "", token_hash: names.token_hash, audit: names.audit }
        store.present()
        var r = part(g, "liveSetupKey:envelope")
        compare(part(r, "liveSetupRowLine").text, "The server names no key in use.")
        compare(part(part(g, "liveSetupKey:token_hash"), "liveSetupRowLine").text, "Key in use: tok-1")
        press(part(r, "liveSetupKeyChange"))
        tryCompare(keySheet, "opened", true)
        compare(keySheet.subtitle, "The server names no key in use.")
    }

    function test_nothing_changed_is_said_on_the_row() {
        opened()
        store.openGroup("keys")
        settle()
        sheets()
        var g = draw(keysMaker)
        press(part(part(g, "liveSetupKey:audit"), "liveSetupKeyChange"))
        tryCompare(keySheet, "opened", true)
        typeInto(part(keySheet.contentItem, "liveSetupKeyName"), "aud-2")
        press(part(keySheet.contentItem, "liveSetupKeyUse"))
        answerOp("keyRotate:audit", { status: "completed", revision: 5, keyDomain: "audit", primaryKeyId: "aud-2",
                                      previousPrimaryKeyId: "aud-2", reencryptedSessions: 0, reencryptedReplays: 0,
                                      terminatedSessions: 0, invalidatedCacheEntries: 0, audit: apiClient.auditSample() })
        tryCompare(keySheet, "visible", false)
        var r = part(g, "liveSetupKey:audit")
        compare(part(r, "liveSetupRowNoteText").text, "Nothing changed.")
        verify(sameColour(part(r, "liveSetupRowNoteText").color, Glasshouse.Tokens.text2), "calm")
    }
}
