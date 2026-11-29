import QtQuick
import QtTest
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/welcome" as Welcome
import "support" as Support

// The Welcome card's server face (glasshouse/welcome/ServerFace.qml) and its unfolding options
// (MoreOptions.qml), on the real store and words over the four stand-ins written from the app's
// C++. The face is put where the card puts it: in a scrolling middle 340 wide. What matters: the
// face shows what the store says and never changes itself; a row keeps its item while it and the
// others change; a press reaches the store once and writes nothing anywhere else; the keyboard
// reaches everything in order; nothing is cut or lies under another at the window sizes drawn.
// No password is ever printed.
TestCase {
    id: testCase
    name: "GlasshouseWelcomeServer"
    when: windowShown

    Window {
        id: testWindow
        width: 1440; height: 900
        visible: true
        color: "black"
        Item {
            id: host
            anchors.fill: parent
            // the card's middle: 340 wide, as tall as the card leaves it, scrolling
            Flickable {
                id: middle
                objectName: "middle"
                x: 40; y: 20
                width: 340; height: 860
                clip: true
                boundsBehavior: Flickable.StopAtBounds
            }
        }
    }

    // apiClient's stand-in, with the request tickets' signal the real one has (Settings' store,
    // which the Welcome store borrows its helpers from, listens to it).
    Component { id: clientMaker; Support.WelcomeClient { signal requestFinished(double ticket, bool ok, var result) } }
    Component { id: sessionMaker; Support.WelcomeSession {} }
    Component { id: discoveryMaker; Support.WelcomeDiscovery {} }
    Component { id: onlineMaker; Support.WelcomeOnline {} }
    Component { id: textMaker; Welcome.WelcomeText {} }
    Component { id: storeMaker; Welcome.WelcomeStore {} }
    // The real store, its presses counted: each counted function does what the real one does
    // to the state a face reads, so the face can be pressed twice and the count read.
    Component {
        id: spyMaker
        Welcome.WelcomeStore {
            property int continues: 0
            property int looks: 0
            property int toggles: 0
            property int chooses: 0
            property int onlineSignIns: 0
            property int onlineCreates: 0
            function continueWithServer() { continues += 1 }
            function lookAgain() { looks += 1 }
            function toggleMore() { toggles += 1; moreOpen = !moreOpen }
            function chooseServer(key) { chooses += 1; chosenKey = String(key) }
            function onlineSignIn() { onlineSignIns += 1 }
            function onlineCreate() { onlineCreates += 1 }
        }
    }
    Component { id: faceMaker; Welcome.ServerFace {} }

    readonly property string home: "http://192.0.2.10:44301"
    readonly property string den: "http://192.0.2.20:44301"
    readonly property string studio: "http://198.51.100.7:44301"
    readonly property string here: "http://127.0.0.1:44301"
    readonly property string sam: "sam@example.test"
    property var client: null
    property var session: null
    property var discovery: null
    property var online: null
    property var words: null
    property var store: null
    property var face: null

    function init() {
        testWindow.width = 1440
        testWindow.height = 900
        middle.height = 860
        middle.contentY = 0
        tryCompare(host, "width", 1440)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        mouseMove(host, 1430, 890)
    }
    function cleanup() {
        middle.contentHeight = 0
        face = null
        store = null
        words = null
        client = null
        session = null
        discovery = null
        online = null
    }

    // The four stand-ins, the words, the store (or `maker`'s) and the face in the middle.
    function make(options, maker) {
        client = createTemporaryObject(clientMaker, testCase)
        session = createTemporaryObject(sessionMaker, testCase)
        discovery = createTemporaryObject(discoveryMaker, testCase)
        online = createTemporaryObject(onlineMaker, testCase)
        client.session = session
        online.session = session
        session.client = client
        session.online = online
        session.discovery = discovery
        session.setUp(options || ({ baseUrl: home, email: sam, registryUrl: "https://account.example.test" }))
        words = createTemporaryObject(textMaker, testCase)
        store = createTemporaryObject(maker || storeMaker, testCase, {
            apiClient: client, sessionManager: session, serverDiscovery: discovery,
            controlPlaneClient: online, text: words, stackView: null })
        verify(store !== null)
        if (store.face !== "server") {
            store.showFace("server")
        }
        compare(store.face, "server")
        face = createTemporaryObject(faceMaker, middle.contentItem, { store: store, text: words, width: 340 })
        verify(face !== null, "the face is made")
        var made = face
        made.height = Qt.binding(function() { return made.implicitHeight })
        middle.contentHeight = Qt.binding(function() { return made.implicitHeight })
        waitForRendering(face)
        return face
    }
    function timer(name) {
        var found = findChild(store, name)
        verify(found !== null, "timer " + name)
        return found
    }
    function checkOut(address) {
        var all = client.outstanding("check")
        for (var i = all.length - 1; i >= 0; --i) {
            if (client.requestOf(all[i]).address === address) {
                return all[i]
            }
        }
        return 0
    }
    function savedOf(key) { return session.saved.filter(function(one) { return one.key === key }) }
    // The first look ends: four seconds.
    function lookEnds() {
        timer("homeLookingTimer").triggered()
        timer("homeLookingTimer").stop()
        compare(store.lookingHome, false)
    }
    // Two servers at home: Living Room Server (the one in use) answers; the Den does not.
    function twoAtHome() {
        var living = discovery.found("Living Room Server", "192.0.2.10", 44301)
        var denKey = discovery.found("Den", "192.0.2.20", 44301)
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.checkNotElixir(checkOut(den), 404)
        client.deliver()
        return [living, denKey]
    }
    function settle() {
        waitForRendering(face)
    }

    function named(name) { return findChild(face, name) }
    // Whether an item is there to be seen: found, and it and every item above it up to the face visible.
    function shown(name) {
        var item = typeof name === "string" ? named(name) : name
        if (item === null || item === undefined) return false
        for (var at = item; at !== null && at !== face.parent; at = at.parent) {
            if (!at.visible) return false
        }
        return true
    }
    function row(list, index) {
        var item = named("serverRow:" + list + ":" + index)
        return item !== null && shown(item) ? item : null
    }
    function rowCount(list) {
        var repeater = named(list === "home" ? "serverHomeRows" : "serverAccountRows")
        return repeater === null ? -1 : repeater.count
    }
    function inputOf(field) {
        var found = null
        function walk(item) {
            if (found !== null) return
            if (item.cursorPosition !== undefined && item.echoMode !== undefined) { found = item; return }
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(field)
        verify(found !== null, "the field's text input")
        return found
    }
    // The card's middle scrolls; a test scrolls it as a person would before pressing.
    function bringIntoView(item) {
        waitForRendering(face)
        var top = item.mapToItem(middle.contentItem, 0, 0).y
        if (top < middle.contentY || top + item.height > middle.contentY + middle.height) {
            middle.contentY = Math.max(0, Math.min(top - 12, middle.contentHeight - middle.height))
            waitForRendering(face)
        }
    }
    function press(item) {
        verify(item !== null && item !== undefined, "something to press")
        bringIntoView(item)
        mouseClick(item)
    }
    function typeInto(fieldName, letters) {
        var field = named(fieldName)
        verify(field !== null, fieldName)
        bringIntoView(field)
        mouseClick(field, field.width / 2, field.height - 12)
        verify(inputOf(field).activeFocus, fieldName + " has the keyboard")
        for (var i = 0; i < letters.length; ++i) {
            keyClick(letters.charAt(i))
        }
    }
    function sceneRect(item) {
        var p = item.mapToItem(null, 0, 0)
        return { x: p.x, y: p.y, w: item.width, h: item.height }
    }
    function below(a, b) {   // a lies wholly under b
        waitForRendering(face)
        var ra = sceneRect(a), rb = sceneRect(b)
        return ra.y >= rb.y + rb.h - 0.5
    }

    // ---- the rows ----

    function test_rows_follow_the_store_and_keep_their_items() {
        make()
        compare(rowCount("home"), 0)
        var living = discovery.found("Living Room Server", "192.0.2.10", 44301)
        settle()
        var first = row("home", 0)
        verify(first !== null, "a row for the server found")
        compare(first.name, "Living Room Server")
        compare(first.detail, "192.0.2.10 · At home")
        compare(first.status, "checking")
        compare(first.word, "Checking…")
        compare(first.inUse, true)
        verify(first.inUseWords !== "", "the tick is said")
        discovery.found("Den", "192.0.2.20", 44301)
        settle()
        compare(rowCount("home"), 2)
        var second = row("home", 1)
        compare(second.name, "Den")
        compare(second.inUse, false)
        verify(row("home", 0) === first, "the first row kept its item when another came")
        client.checkNotElixir(checkOut(den), 404)
        client.deliver()
        compare(second.status, "notAnswering")
        compare(second.word, "Not answering")
        verify(row("home", 0) === first, "the first row kept its item when another changed")
        verify(row("home", 1) === second, "a row keeps its item when it changes")
        compare(first.status, "checking")
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.deliver()
        compare(first.status, "answers")
        compare(first.word, "Answers")
        verify(row("home", 0) === first)
        verify(row("home", 1) === second)
        discovery.lost("Den")
        compare(rowCount("home"), 1)
        verify(row("home", 0) === first, "the row left kept its item when another went")
        compare(first.key, living)
        compare(first.divider, false, "no hairline under the last row")
    }
    function test_rows_follow_the_store_as_a_whole() {
        make()
        twoAtHome()
        compare(rowCount("home"), store.homeRows.length)
        for (var i = 0; i < store.homeRows.length; ++i) {
            var item = row("home", i)
            compare(item.key, store.homeRows[i].key)
            compare(item.name, store.homeRows[i].name)
            compare(item.detail, store.homeRows[i].detail)
            compare(item.status, store.homeRows[i].state)
            compare(item.inUse, store.homeRows[i].inUse)
        }
        compare(row("home", 0).divider, true)
        compare(row("home", 1).canChoose, false, "a server that does not answer cannot be chosen")
    }
    function test_a_press_or_return_on_a_row_chooses_it_and_writes_nothing() {
        make()
        var keys = twoAtHome()
        discovery.found("Attic", "192.0.2.30", 44301)
        client.checkFindsElixir(checkOut("http://192.0.2.30:44301"), "Attic")
        client.deliver()
        settle()
        var saved = session.saved.length
        var attic = row("home", 2)
        compare(attic.name, "Attic")
        press(attic)
        compare(store.chosenKey, attic.key)
        compare(attic.chosen, true)
        compare(row("home", 0).chosen, false)
        compare(session.saved.length, saved, "a choice writes nothing")
        compare(session.baseUrl, home)
        row("home", 0).forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(store.chosenKey, keys[0])
        compare(row("home", 0).chosen, true)
        compare(attic.chosen, false)
        // a screen reader hears which one is chosen
        compare(row("home", 0).Accessible.role, Accessible.RadioButton)
        compare(row("home", 0).Accessible.checked, true, "the chosen row is checked")
        compare(attic.Accessible.checked, false, "the one left is not")
        compare(row("home", 1).Accessible.checked, false)
        // the Den does not answer: no press chooses it
        press(row("home", 1))
        compare(store.chosenKey, keys[0])
        compare(session.saved.length, saved)
    }
    function test_a_row_press_reaches_the_store_once() {
        make(null, spyMaker)
        twoAtHome()
        settle()
        press(row("home", 0))
        compare(store.chooses, 1)
        row("home", 0).forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(store.chooses, 2)
    }
    function test_the_online_account_s_list_and_its_lines() {
        make({ baseUrl: home, email: sam, registryUrl: "https://account.example.test", controlPlaneToken: "token" })
        verify(shown("serverAccountGroup"), "signed in to the online account: its list shows")
        compare(named("serverAccountGroupTitle").text, "Servers on your online account")
        verify(shown("serverAccountWords"))
        compare(named("serverAccountWords").text, "Getting the servers on your online account…")
        verify(discovery.registryArrives([{ server_id: "s1", device_name: "Studio Server", status: "online",
                                            lan_addresses: [], wan_direct_endpoint: "198.51.100.7:44301" }]))
        settle()
        verify(!shown("serverAccountWords"))
        var studioRow = row("account", 0)
        verify(studioRow !== null)
        compare(studioRow.name, "Studio Server")
        compare(studioRow.detail, "198.51.100.7 · Over the internet")
        compare(studioRow.status, "checking")
        client.checkFindsElixir(checkOut(studio), "Studio Server")
        client.deliver()
        verify(row("account", 0) === studioRow)
        compare(studioRow.status, "answers")
        press(studioRow)
        compare(store.chosenKey, studioRow.key)
        make()
        verify(!shown("serverAccountGroup"), "not signed in to it: no list")
        verify(!shown("serverAccountGroupTitle"))
    }

    // ---- the lines that wait, and "Look again" ----

    function test_the_waiting_and_empty_lines() {
        make()
        verify(shown("serverHomeWords"))
        compare(named("serverHomeWords").text, "Looking for servers at home…")
        verify(shown("serverHomeSpinner"), "a spinner while it looks")
        verify(!shown("serverLookAgain"), "no Look again while the first look runs")
        lookEnds()
        compare(named("serverHomeWords").text, "No servers found at home.")
        verify(!shown("serverHomeSpinner"))
        verify(shown("serverLookAgain"))
        discovery.found("Den", "192.0.2.20", 44301)
        verify(!shown("serverHomeWords"), "a row found: the line goes")
        compare(rowCount("home"), 1)
    }
    function test_the_line_when_this_computer_cannot_look() {
        make()
        discovery.bonjour = false
        discovery.refreshMdns()
        lookEnds()
        store.lookAgain()
        compare(named("serverHomeWords").text, store.homeWords)
        compare(store.homeWords, "This computer cannot look for servers at home.")
    }
    function test_look_again_reaches_the_store_once() {
        make(null, spyMaker)
        lookEnds()
        var button = named("serverLookAgain")
        verify(shown(button))
        compare(button.text, "Look again")
        press(button)
        compare(store.looks, 1)
        button.forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(store.looks, 2)
    }
    function test_look_again_looks_again() {
        make()
        twoAtHome()
        lookEnds()
        timer("lookAgainQuiet").stop()
        var looks = discovery.called("refreshMdns")
        press(named("serverLookAgain"))
        compare(discovery.called("refreshMdns"), looks + 1)
        verify(shown("serverLookAgain"), "after the first look it stays, to be pressed again")
    }
    function test_look_again_waits_while_busy() {
        make()
        lookEnds()
        typeInto("serverAddress", "192.168.1.10")
        press(named("serverContinue"))
        compare(store.busy, "check")
        compare(named("serverLookAgain").enabled, false)
    }

    // ---- the address ----

    function test_typing_tells_the_store_and_writes_nothing_else() {
        make()
        var saved = session.saved.length
        var checks = client.called("checkServer")
        typeInto("serverAddress", "192.168.1.10:44301")
        compare(store.addressTyped, "192.168.1.10:44301")
        compare(inputOf(named("serverAddress")).text, "192.168.1.10:44301", "the field keeps what was typed")
        compare(session.saved.length, saved)
        compare(session.baseUrl, home)
        compare(client.called("checkServer"), checks)
    }
    function test_typing_drops_a_chosen_row() {
        make()
        var keys = twoAtHome()
        settle()
        press(row("home", 0))
        compare(store.chosenKey, keys[0])
        typeInto("serverAddress", "1")
        compare(store.chosenKey, "")
        compare(row("home", 0).chosen, false)
    }
    function test_the_field_starts_with_what_the_store_holds() {
        make()
        store.typeAddress("192.168.1.10")
        var second = createTemporaryObject(faceMaker, host, { store: store, text: words, width: 340, x: 600 })
        waitForRendering(second)
        compare(inputOf(findChild(second, "serverAddress")).text, "192.168.1.10")
    }
    function test_a_wrong_address_shows_under_the_field_and_selects_it() {
        make()
        lookEnds()
        typeInto("serverAddress", "192.168.1.10:99999")
        press(named("serverContinue"))
        compare(store.addressError, "The number after the colon must be from 1 to 65535.")
        var field = named("serverAddress")
        var error = named("serverAddressError")
        verify(shown(error))
        compare(error.text, store.addressError)
        verify(below(error, inputOf(field)), "the error is under the field")
        verify(below(named("serverContinue"), error), "Continue is under the error")
        var input = inputOf(field)
        verify(input.activeFocus, "the keyboard goes back to the address")
        compare(input.selectedText, "192.168.1.10:99999")
        typeInto("serverAddress", "9")
        compare(store.addressError, "")
        verify(!shown("serverAddressError"))
    }
    function test_a_long_error_wraps_inside_the_face() {
        make()
        lookEnds()
        var farHost = "elixir-server-in-the-living-room-cupboard.home.example.test"
        typeInto("serverAddress", farHost)
        keyClick(Qt.Key_Return)
        compare(store.busy, "check")
        client.checkNoAnswer(checkOut("http://" + farHost))
        client.deliver()
        client.checkNoAnswer(checkOut("http://" + farHost + ":44301"))
        client.deliver()
        compare(store.addressError, "Nothing answered at " + farHost + ".")
        var error = named("serverAddressError")
        verify(shown(error))
        verify(error.lineCount > 1, "the long error wraps")
        verify(!error.truncated)
        waitForRendering(face)
        var r = sceneRect(error), f = sceneRect(face)
        verify(r.x + r.w <= f.x + f.w + 0.5, "the error stays inside the face")
        verify(below(named("serverContinue"), error))
    }
    function test_enter_in_the_address_presses_continue() {
        make(null, spyMaker)
        typeInto("serverAddress", "192.168.1.10")
        keyClick(Qt.Key_Return)
        compare(store.continues, 1)
        keyClick(Qt.Key_Enter)
        compare(store.continues, 2)
    }

    // ---- Continue ----

    function test_continue_is_ready_only_when_the_store_says() {
        make()
        var button = named("serverContinue")
        compare(store.canContinue, false)
        compare(button.enabled, false)
        compare(button.text, "Continue")
        typeInto("serverAddress", "192.168.1.10")
        compare(store.canContinue, true)
        compare(button.enabled, true)
        press(button)
        compare(store.busy, "check")
        compare(button.busy, true)
        compare(button.text, "Checking…")
        verify(button.enabled, "busy, not greyed")
        compare(inputOf(named("serverAddress")).readOnly, true, "read-only while it checks")
        client.checkFindsElixir(checkOut("http://192.168.1.10"), "Studio Server")
        client.deliver()
        compare(store.busy, "")
        compare(session.baseUrl, "http://192.168.1.10")
    }
    function test_continue_reaches_the_store_once() {
        make(null, spyMaker)
        typeInto("serverAddress", "192.168.1.10")
        var button = named("serverContinue")
        press(button)
        compare(store.continues, 1)
        button.forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(store.continues, 2)
    }
    function test_continue_with_a_chosen_row_takes_it_once() {
        make()
        var keys = twoAtHome()
        discovery.found("Attic", "192.0.2.30", 44301)
        client.checkFindsElixir(checkOut("http://192.0.2.30:44301"), "Attic")
        client.deliver()
        settle()
        press(row("home", 2))
        compare(named("serverContinue").enabled, true)
        press(named("serverContinue"))
        compare(savedOf("baseUrl").length, 1)
        compare(session.baseUrl, "http://192.0.2.30:44301")
        compare(store.addressError, "", "pressed once, not twice")
        compare(store.face, "signin")
    }
    function test_a_first_start_offers_the_server_that_answers() {
        make({ baseUrl: here, email: "" })
        compare(store.firstStart, true)
        discovery.found("Living Room Server", "192.0.2.10", 44301)
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.deliver()
        settle()
        var living = null
        for (var i = 0; i < rowCount("home"); ++i) {
            if (row("home", i).name === "Living Room Server") living = row("home", i)
        }
        verify(living !== null)
        compare(living.chosen, true, "offered")
        compare(named("serverContinue").enabled, true)
        compare(session.baseUrl, here, "offered, not taken")
    }

    // ---- More options ----

    function test_more_options_opens_and_closes_and_builds_only_when_open() {
        make()
        var more = named("serverMore")
        compare(more.text, "More options")
        compare(more.icon, "chevron-down")
        compare(named("serverReach"), null, "nothing of the options is built while closed")
        compare(named("onlineAddress"), null)
        var closedHeight = face.implicitHeight
        press(more)
        compare(store.moreOpen, true)
        compare(more.text, "Fewer options")
        compare(more.icon, "chevron-up")
        tryVerify(function() { return named("serverReach") !== null })
        verify(shown("serverReach"))
        verify(shown("onlineAddress"))
        tryVerify(function() { return face.implicitHeight > closedHeight + 200 }, 1000, "the face grows")
        verify(below(named("serverReach"), more), "the options unfold under the link")
        middle.height = 520
        verify(middle.contentHeight > middle.height, "the middle then scrolls")
        middle.contentY = middle.contentHeight - middle.height
        waitForRendering(face)
        var last = sceneRect(named("onlineCreate")), view = sceneRect(middle)
        verify(last.y + last.h <= view.y + view.h + 0.5, "scrolled, the last button is in sight")
        middle.contentY = 0
        press(more)
        compare(store.moreOpen, false)
        tryVerify(function() { return named("serverReach") === null })
        tryCompare(face, "implicitHeight", closedHeight)
    }
    function test_more_options_reaches_the_store_once() {
        make(null, spyMaker)
        press(named("serverMore"))
        compare(store.toggles, 1)
        named("serverMore").forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(store.toggles, 2)
        compare(store.moreOpen, false)
    }
    function test_how_to_reach_the_server_shows_the_store_and_tells_it() {
        make({ baseUrl: home, email: sam, registryUrl: "https://account.example.test", networkType: "lan" })
        store.toggleMore()
        tryVerify(function() { return named("serverReach") !== null })
        var choice = named("serverReach")
        compare(choice.value, "lan")
        compare(choice.shown, "Only at home")
        compare(choice.options.length, store.reachOptions.length)
        compare(named("serverReachTitle").text, "How to reach the server")
        compare(named("serverReachHelp").text, "Automatic works at home and away.")
        choice.picked("wan")
        compare(session.networkType, "wan")
        compare(choice.shown, "Over the internet")
        session.networkType = "auto"
        compare(choice.shown, "Automatic (recommended)", "it follows the store, not itself")
    }
    function test_choosing_how_to_reach_by_its_menu() {
        make()
        store.toggleMore()
        tryVerify(function() { return named("serverReach") !== null })
        var choice = named("serverReach")
        choice.forceActiveFocus()
        keyClick(Qt.Key_Space)
        tryCompare(choice, "open", true)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        tryCompare(choice, "open", false)
        compare(session.networkType, "lan")
    }

    // ---- the online account ----

    function openOptions() {
        store.toggleMore()
        tryVerify(function() { return named("onlineAddress") !== null })
        waitForRendering(face)
    }
    function test_the_online_account_s_fields_start_from_the_store_and_tell_it() {
        make()
        openOptions()
        compare(inputOf(named("onlineAddress")).text, "https://account.example.test")
        compare(named("onlineTitle").text, "Sign in to your online account")
        compare(named("onlineHelp").text, "It finds your servers when you are away from home.")
        compare(inputOf(named("onlinePassword")).echoMode, TextInput.Password)
        var saved = session.saved.length
        typeInto("onlineEmail", "sam@account.example.test")
        compare(store.onlineEmail, "sam@account.example.test")
        typeInto("onlinePassword", "online pass")
        compare(store.onlinePassword.length, 11)
        compare(session.saved.length, saved, "typing writes nothing")
        compare(online.called("login"), 0)
    }
    function test_the_online_buttons_with_busy_and_errors_under_their_fields() {
        make()
        openOptions()
        typeInto("onlineEmail", "sam@account.example.test")
        typeInto("onlinePassword", "online pass")
        var signIn = named("onlineSignIn")
        var create = named("onlineCreate")
        compare(signIn.text, "Sign in")
        compare(create.text, "Create online account")
        press(signIn)
        compare(online.called("login"), 1)
        compare(signIn.busy, true)
        compare(signIn.text, "Signing in…")
        compare(create.enabled, false, "one at a time")
        compare(inputOf(named("onlineEmail")).readOnly, true)
        compare(inputOf(named("onlinePassword")).readOnly, true)
        verify(online.onlineRefused(401, "unauthorized", "invalid credentials"))
        compare(signIn.busy, false)
        compare(create.enabled, true)
        var error = named("onlinePasswordError")
        verify(shown(error))
        compare(error.text, "That email and password don't match.")
        verify(below(error, inputOf(named("onlinePassword"))))
        var input = inputOf(named("onlinePassword"))
        verify(input.activeFocus)
        compare(input.selectedText.length, 11, "selected, not emptied")
        // a plain line that belongs to no field
        press(signIn)
        verify(online.onlineNoAnswer())
        verify(!shown("onlinePasswordError"))
        var line = named("onlineError")
        verify(shown(line))
        compare(line.text, "Your online account isn't answering.")
        verify(below(line, signIn), "under the buttons, not under a field")
        // the email taken, at Create
        press(create)
        compare(online.called("signup"), 1)
        compare(create.busy, true)
        compare(create.text, "Creating…")
        compare(signIn.enabled, false)
        verify(online.onlineRefused(409, "conflict", "email already registered"))
        compare(named("onlineEmailError").text, "This email already has an account.")
        verify(below(named("onlineEmailError"), inputOf(named("onlineEmail"))))
        verify(!shown("onlineError"))
    }
    function test_the_online_address_error_under_its_field() {
        make()
        openOptions()
        var address = named("onlineAddress")
        bringIntoView(address)
        mouseClick(address, address.width / 2, address.height - 12)
        inputOf(address).selectAll()
        typeInto("onlineAddress", "account.example.test/sign-in")
        typeInto("onlineEmail", "a@b.test")
        typeInto("onlinePassword", "online pass")
        press(named("onlineSignIn"))
        compare(online.called("login"), 0)
        var error = named("onlineAddressError")
        verify(shown(error))
        compare(error.text, store.onlineAddressError)
        verify(error.lineCount > 1, "a long error wraps")
        verify(inputOf(address).activeFocus)
    }
    function test_the_online_buttons_reach_the_store_once() {
        make(null, spyMaker)
        openOptions()
        press(named("onlineSignIn"))
        compare(store.onlineSignIns, 1)
        press(named("onlineCreate"))
        compare(store.onlineCreates, 1)
        named("onlineSignIn").forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(store.onlineSignIns, 2)
    }
    function test_enter_in_an_online_field_signs_in_to_it() {
        make(null, spyMaker)
        openOptions()
        typeInto("onlineEmail", "a")
        keyClick(Qt.Key_Return)
        compare(store.onlineSignIns, 1)
        compare(store.continues, 0, "not the server's Continue")
    }
    function test_the_online_password_is_emptied_when_the_store_says() {
        make()
        openOptions()
        typeInto("onlineEmail", "sam@account.example.test")
        typeInto("onlinePassword", "online pass")
        press(named("onlineSignIn"))
        verify(online.onlineWorks())
        compare(store.onlinePassword, "")
        compare(inputOf(named("onlinePassword")).text, "")
        verify(shown("onlineDone"))
        compare(named("onlineDone").text, "Signed in to your online account.")
    }
    function test_the_online_account_sits_back() {
        make()
        openOptions()
        var continueButton = named("serverContinue")
        compare(continueButton.variant, "primary")
        compare(continueButton.size, "large")
        verify(named("onlineSignIn").variant !== "primary")
        verify(named("onlineCreate").variant !== "primary")
        verify(named("onlineSignIn").height < continueButton.height)
        compare(named("onlineEmail").fieldH, 32)
        compare(named("serverAddress").fieldH, 40)
        verify(shown("onlinePanel"), "in its own quiet inset")
    }

    // ---- the keyboard ----

    function test_arrow_keys_move_between_rows() {
        make({ baseUrl: home, email: sam, registryUrl: "https://account.example.test", controlPlaneToken: "token" })
        twoAtHome()
        verify(discovery.registryArrives([{ server_id: "s1", device_name: "Studio Server", status: "online",
                                            lan_addresses: [], wan_direct_endpoint: "198.51.100.7:44301" }]))
        settle()
        var chosenBefore = store.chosenKey
        compare(row("home", 1).status, "notAnswering", "the Den cannot be chosen")
        row("home", 0).forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(row("account", 0).activeFocus, "past the Den, which cannot be chosen, into the online account's list")
        verify(!row("home", 1).activeFocus)
        keyClick(Qt.Key_Down)
        verify(row("account", 0).activeFocus, "the last row stays")
        keyClick(Qt.Key_Up)
        verify(row("home", 0).activeFocus, "back up past the Den")
        keyClick(Qt.Key_Up)
        verify(row("home", 0).activeFocus, "the first row stays")
        verify(shown(row("home", 1)), "the Den still shows")
        compare(store.chosenKey, chosenBefore, "moving chooses nothing")
    }
    function test_tab_goes_top_to_bottom() {
        make()
        twoAtHome()
        lookEnds()
        typeInto("serverAddress", "192.168.1.10")
        named("serverLookAgain").forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(row("home", 0).activeFocus, "Look again, then the rows")
        compare(row("home", 1).status, "notAnswering")
        keyClick(Qt.Key_Tab)
        verify(!row("home", 1).activeFocus, "a row that cannot be chosen is no stop for Tab")
        verify(inputOf(named("serverAddress")).activeFocus, "then the address")
        keyClick(Qt.Key_Backtab)
        verify(row("home", 0).activeFocus, "and back again past it")
        keyClick(Qt.Key_Tab)
        verify(inputOf(named("serverAddress")).activeFocus)
        keyClick(Qt.Key_Tab)
        verify(named("serverContinue").activeFocus, "then Continue")
        keyClick(Qt.Key_Tab)
        verify(named("serverMore").activeFocus, "then More options")
        keyClick(Qt.Key_Return)
        tryVerify(function() { return named("serverReach") !== null })
        keyClick(Qt.Key_Tab)
        verify(named("serverReach").activeFocus, "then how to reach the server")
        keyClick(Qt.Key_Tab)
        verify(inputOf(named("onlineAddress")).activeFocus)
        keyClick(Qt.Key_Tab)
        verify(inputOf(named("onlineEmail")).activeFocus)
        keyClick(Qt.Key_Tab)
        verify(inputOf(named("onlinePassword")).activeFocus)
        keyClick(Qt.Key_Tab)
        verify(named("onlinePasswordReveal").activeFocus, "the eye")
        keyClick(Qt.Key_Tab)
        verify(named("onlineSignIn").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(named("onlineCreate").activeFocus)
        keyClick(Qt.Key_Backtab)
        verify(named("onlineSignIn").activeFocus)
    }
    function test_escape_goes_back() {
        make()
        compare(store.canGoBack, true)
        typeInto("serverAddress", "192")
        keyClick(Qt.Key_Escape)
        compare(store.face, "signin")
        make()
        twoAtHome()
        row("home", 0).forceActiveFocus()
        keyClick(Qt.Key_Escape)
        compare(store.face, "signin", "from a row too")
    }
    function test_escape_on_a_first_start_stays() {
        make({ baseUrl: here, email: "" })
        compare(store.canGoBack, false)
        typeInto("serverAddress", "192")
        keyClick(Qt.Key_Escape)
        compare(store.face, "server")
    }
    function test_the_keyboard_goes_where_the_store_says() {
        make()
        openOptions()
        store.focusWanted("address", false)
        verify(inputOf(named("serverAddress")).activeFocus)
        store.focusWanted("onlineEmail", false)
        verify(inputOf(named("onlineEmail")).activeFocus)
        store.focusWanted("onlinePassword", false)
        verify(inputOf(named("onlinePassword")).activeFocus)
        store.focusWanted("onlineAddress", true)
        var input = inputOf(named("onlineAddress"))
        verify(input.activeFocus)
        compare(input.selectedText, input.text)
    }

    // ---- names, words, and what a screen reader hears ----

    function test_every_name_the_specification_lists() {
        make({ baseUrl: home, email: sam, registryUrl: "https://account.example.test", controlPlaneToken: "token" })
        twoAtHome()
        verify(discovery.registryArrives([{ server_id: "s1", device_name: "Studio Server", status: "online",
                                            lan_addresses: [], wan_direct_endpoint: "198.51.100.7:44301" }]))
        lookEnds()
        settle()
        typeInto("serverAddress", "192.168.1.10:99999")
        keyClick(Qt.Key_Return)
        openOptions()
        store.onlineProblem = "Your online account isn't answering."
        var names = ["serverRow:home:0", "serverRow:home:1", "serverRow:account:0", "serverLookAgain",
                     "serverAddress", "serverAddressError", "serverContinue", "serverMore", "serverReach",
                     "onlineAddress", "onlineEmail", "onlinePassword", "onlineSignIn", "onlineCreate", "onlineError"]
        for (var i = 0; i < names.length; ++i) {
            verify(shown(names[i]), names[i])
        }
        compare(named("serverHomeGroupTitle").text, "Servers at home")
        compare(named("serverAddress").label, "Or type its address")
        compare(named("serverAddress").placeholder, "192.168.1.10:44301")
    }
    function test_every_control_has_a_name_for_a_screen_reader() {
        make()
        twoAtHome()
        lookEnds()
        openOptions()
        var controls = ["serverRow:home:0", "serverLookAgain", "serverContinue", "serverMore", "serverReach",
                        "onlineSignIn", "onlineCreate", "onlinePasswordReveal"]
        for (var i = 0; i < controls.length; ++i) {
            verify(String(named(controls[i]).Accessible.name) !== "", controls[i])
        }
        compare(named("serverReach").label, "How to reach the server")
        compare(named("onlinePasswordReveal").Accessible.name, "Show password")
        compare(inputOf(named("serverAddress")).Accessible.name, "Server address", "the address field's name, as Settings has it")
        compare(named("serverAddress").label, "Or type its address", "while its label shown stays the drawing's")
        compare(inputOf(named("onlineAddress")).Accessible.name, "Online account address")
        compare(inputOf(named("onlineEmail")).Accessible.name, "Email")
        compare(inputOf(named("onlinePassword")).Accessible.name, "Password")
    }

    // ---- at the window sizes drawn, nothing is cut or under another ----

    // Every text that shows, and every control: inside the face's width, not cut short, and no
    // two that are not one inside the other overlapping.
    function layoutHolds(where) {
        waitForRendering(face)
        var items = []
        function walk(item) {
            if (!item.visible || item.opacity === 0) return
            var isText = item.lineCount !== undefined && item.text !== undefined && item.truncated !== undefined
            var isControl = String(item.objectName).indexOf("serverRow:") === 0
                || ["serverLookAgain", "serverContinue", "serverMore", "serverReach", "onlineSignIn",
                    "onlineCreate", "serverAddress", "onlineAddress", "onlineEmail", "onlinePassword"].indexOf(item.objectName) >= 0
            if ((isText && item.text !== "" && item.width > 0) || isControl) items.push(item)
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(face)
        verify(items.length > 10, where + ": something to look at")
        var f = sceneRect(face)
        for (var i = 0; i < items.length; ++i) {
            var r = sceneRect(items[i])
            verify(r.x >= f.x - 0.5 && r.x + r.w <= f.x + f.w + 0.5,
                   where + ": inside the face's width: " + items[i].objectName + " " + (items[i].text || ""))
            verify(r.y + r.h <= f.y + face.implicitHeight + 0.5, where + ": inside the face's height: " + items[i].objectName)
            if (items[i].truncated !== undefined && items[i].lineCount !== undefined) {
                verify(!items[i].truncated, where + ": not cut short: " + items[i].text)
            }
        }
        function inside(a, b) {
            for (var at = a; at !== null; at = at.parent) if (at === b) return true
            return false
        }
        for (var a = 0; a < items.length; ++a) {
            for (var b = a + 1; b < items.length; ++b) {
                if (inside(items[a], items[b]) || inside(items[b], items[a])) continue
                var ra = sceneRect(items[a]), rb = sceneRect(items[b])
                var apart = ra.x + ra.w <= rb.x + 0.5 || rb.x + rb.w <= ra.x + 0.5
                         || ra.y + ra.h <= rb.y + 0.5 || rb.y + rb.h <= ra.y + 0.5
                verify(apart, where + ": " + (items[a].objectName || items[a].text) + " lies over "
                              + (items[b].objectName || items[b].text))
            }
        }
    }
    function test_nothing_cut_or_under_another_data() {
        return [
            { tag: "1440 by 900", w: 1440, h: 900 },
            { tag: "1000 by 720", w: 1000, h: 720 },
            { tag: "800 by 600", w: 800, h: 600 }
        ]
    }
    function test_nothing_cut_or_under_another(data) {
        make({ baseUrl: home, email: sam, registryUrl: "https://account.example.test", controlPlaneToken: "token" })
        testWindow.width = data.w
        testWindow.height = data.h
        tryCompare(host, "height", data.h)
        // what the card leaves its middle: the window less the title strip, the card's margins,
        // its head (the drop, "Elixir" and the line) and its padding
        middle.height = Math.max(120, data.h - 28 - 48 - 38 - 190 - 22)
        twoAtHome()
        verify(discovery.registryArrives([{ server_id: "s1", device_name: "Studio Server", status: "online",
                                            lan_addresses: [], wan_direct_endpoint: "198.51.100.7:44301" }]))
        lookEnds()
        settle()
        layoutHolds(data.tag + ", closed")
        typeInto("serverAddress", "192.168.1.10:99999")
        keyClick(Qt.Key_Return)
        openOptions()
        store.onlineProblem = "Your online account isn't answering."
        store.onlinePasswordError = "That email and password don't match."
        waitForRendering(face)
        layoutHolds(data.tag + ", open with errors")
        verify(middle.contentHeight >= face.implicitHeight - 0.5)
        if (data.h <= 720) {
            verify(middle.contentHeight > middle.height, data.tag + ": the middle scrolls")
        }
        middle.contentY = middle.contentHeight - middle.height
        waitForRendering(face)
        var last = sceneRect(named("onlineError")), view = sceneRect(middle)
        verify(last.y + last.h <= view.y + view.h + 0.5, data.tag + ": the end can be scrolled to")
    }

    // ---- the online account's lines are alerts ----

    function test_the_online_account_s_lines_are_alerts() {
        make()
        openOptions()
        typeInto("onlineEmail", "sam@account.example.test")
        typeInto("onlinePassword", "online pass")
        press(named("onlineSignIn"))
        verify(online.onlineNoAnswer())
        settle()
        var problem = named("onlineError")
        verify(shown(problem))
        compare(problem.Accessible.role, Accessible.AlertMessage)
        compare(problem.Accessible.name, store.onlineProblem)
        verify(store.onlineProblem !== "")
        press(named("onlineSignIn"))
        verify(online.onlineWorks())
        settle()
        var done = named("onlineDone")
        verify(shown(done))
        compare(done.Accessible.role, Accessible.AlertMessage)
        compare(done.Accessible.name, done.text)
        verify(done.text !== "")
    }

    // ---- the face's fields select softly ----

    function test_the_server_face_s_fields_select_softly() {
        make()
        openOptions()
        var a = Glasshouse.Tokens.accent, t = Glasshouse.Tokens.text
        ;["serverAddress", "onlineAddress", "onlineEmail", "onlinePassword"].forEach(function(name) {
            var input = inputOf(named(name))
            var c = input.selectionColor, w = input.selectedTextColor
            verify(Math.abs(c.r - a.r) < 0.01 && Math.abs(c.b - a.b) < 0.01 && Math.abs(c.a - 0.38) < 0.01, name + ": a soft selection")
            verify(Math.abs(w.r - t.r) < 0.01 && Math.abs(w.a - t.a) < 0.01, name + ": the words keep their colour")
        })
    }

    // ---- a row pressed, dragged off and released chooses nothing ----

    function test_a_row_pressed_dragged_off_and_released_chooses_nothing() {
        make()
        twoAtHome()
        settle()
        var first = row("home", 0)
        compare(first.status, "answers")
        var before = store.chosenKey
        var spy = createTemporaryObject(spyComponent, testCase, { target: first, signalName: "activated" })
        bringIntoView(first)
        mousePress(first, first.width / 2, first.height / 2)
        mouseMove(first, first.width / 2, first.height + 40, -1, Qt.LeftButton)
        mouseMove(first, first.width / 2, first.height + 90, -1, Qt.LeftButton)
        mouseRelease(first, first.width / 2, first.height + 90, Qt.LeftButton)
        compare(spy.count, 0, "dragged off: nothing chosen")
        compare(store.chosenKey, before)
        mouseClick(first)
        compare(spy.count, 1, "a press that stays chooses it")
    }
    Component { id: spyComponent; SignalSpy {} }

    // ---- the address is read-only while it is checked ----

    function test_the_address_is_read_only_while_it_is_checked() {
        make()
        typeInto("serverAddress", "192.0.2.30")
        press(named("serverContinue"))
        compare(store.busy, "check")
        var field = named("serverAddress")
        compare(field.readOnly, true, "read-only while checked")
        compare(field.opacity, 1, "not dimmed")
        keyClick(Qt.Key_X)
        compare(inputOf(field).text, "192.0.2.30", "a key changes nothing")
    }
}
