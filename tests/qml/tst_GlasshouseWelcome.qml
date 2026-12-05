import QtQuick
import QtQuick.Controls
import QtTest
import "../../src/qml/glasshouse/welcome" as Welcome
import "support" as Support

// The whole Welcome page (glasshouse/welcome/WelcomePage.qml): the hills, the real card, faces,
// store and words, on the four stand-ins written from the app's C++. The page reads the app's
// objects by their context names, as in the app: here they are this test's own properties of the
// same names. The two new signals of the client come queued (client.deliver()). What is held:
// the page takes what the frame hands it; whole roads from the first key to the app opening, by
// mouse and by keyboard; the same requests as the classic screen made (ConnectServerView.qml, now gone) for the same
// actions; a sign-in that appears by itself opens the app, once; a kept sign-in that got no
// answer is kept; the page going leaves nothing secret and no timer running; the hills run under
// the window's buttons while the card keeps clear of them. No QML warning of any kind is allowed.
// No password or reset code is printed: the stand-ins record their length only.
TestCase {
    id: testCase
    name: "GlasshouseWelcome"
    when: windowShown

    // The app's objects, by the names main.cpp gives them.
    property var apiClient: null
    property var sessionManager: null
    property var serverDiscovery: null
    property var controlPlaneClient: null

    Window {
        id: testWindow
        width: 1440; height: 900
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }

    // apiClient's stand-in, with the request tickets' signal the real one has (Settings' store,
    // which the Welcome store borrows its helpers from, listens to it).
    Component { id: clientMaker; Support.WelcomeClient { signal requestFinished(double ticket, bool ok, var result) } }
    Component { id: sessionMaker; Support.WelcomeSession {} }
    Component { id: discoveryMaker; Support.WelcomeDiscovery {} }
    Component { id: onlineMaker; Support.WelcomeOnline {} }
    Component { id: pageMaker; Welcome.WelcomePage { anchors.fill: parent } }
    Component { id: plainPageMaker; Welcome.WelcomePage {} }
    Component { id: realStackMaker; StackView { anchors.fill: parent } }

    // The frame, as far as the page reads it through its stack: the strip under the window's
    // buttons.
    QtObject { id: standInFrame; property real topInset: 28 }
    // The frame's StackView, as far as the page uses it.
    QtObject {
        id: stack
        property var frame: standInFrame
        property var journal: null
        property var log: []
        function clear() { note("clear", []) }
        function push(page, properties) { note("push", [String(page), properties !== undefined && properties.stackView === stack]) }
        function note(name, args) {
            log = log.concat([{ name: name, args: args }])
            if (journal) {
                journal.push({ who: "stackView", name: name, args: args })
            }
        }
    }

    readonly property string home: "http://192.0.2.10:44301"
    readonly property string studio: "http://198.51.100.7:44301"
    readonly property string sam: "sam@example.test"
    readonly property string setupUrl: String(Qt.resolvedUrl("../../src/qml/glasshouse/addons/FirstStartPage.qml"))
    property var client: null
    property var session: null
    property var discovery: null
    property var online: null
    property var page: null
    property var journal: []

    function init() {
        failOnWarning(/./)                       // no warning of any kind
        standInFrame.topInset = 28
        resize(1440, 900)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        mouseMove(host, 2, 2)
    }
    function cleanup() {
        // The page goes before the stand-ins it reads, as in the app.
        if (page) {
            page.destroy()
            page = null
            wait(0)
        }
        client = null
        session = null
        discovery = null
        online = null
        stack.journal = null
        stack.log = []
    }
    function resize(w, h) {
        testWindow.width = w
        testWindow.height = h
        tryCompare(host, "width", w)
        tryCompare(host, "height", h)
    }

    // The four, then the page. `options` is the session's start; `before` runs after the start
    // and before the page is made; `extra` are more properties for the page.
    function stand(options, before) {
        var shared = []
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
        if (before) {
            before()
        }
        client.journal = shared
        stack.journal = shared
        journal = shared
        stack.log = []
        apiClient = client
        sessionManager = session
        serverDiscovery = discovery
        controlPlaneClient = online
    }
    function make(options, before, extra) {
        stand(options, before)
        var properties = { stackView: stack, notice: "", noticeKind: "" }
        for (var key in (extra || ({}))) {
            properties[key] = extra[key]
        }
        page = createTemporaryObject(pageMaker, host, properties)
        verify(page !== null, "the page is made")
        settle()
        return page
    }
    // The queued answers told, the face's change over, the card at its height.
    function settle() {
        client.deliver()
        verify(page.card !== null && page.card !== undefined, "the page has its card")
        tryCompare(page.card, "changing", false)
        tryVerify(function() { return page.card.height === page.card.targetHeight }, 3000, "the card at its height")
        waitForRendering(page)
    }
    function named(name) {
        var found = findChild(page, name)
        verify(found !== null, "an item named " + name)
        return found
    }
    function shown(name) {
        var item = findChild(page, name)
        if (item === null) return false
        for (var at = item; at !== null && at !== page.parent; at = at.parent) {
            if (!at.visible || at.opacity === 0) return false
        }
        return true
    }
    function timer(name) {
        var found = findChild(page, name)
        verify(found !== null, "timer " + name)
        return found
    }
    function inputOf(field) {
        var found = null
        function walk(item) {
            if (found !== null) return
            if (item !== field && item.cursorPosition !== undefined && item.echoMode !== undefined) { found = item; return }
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(field)
        verify(found !== null, "the field's text input")
        return found
    }
    function focused(name) { return inputOf(named(name)).activeFocus }
    // A press on a control in the card's middle, scrolled into sight first.
    function press(name) {
        var item = named(name)
        page.card.reveal(item)
        waitForRendering(page)
        mouseClick(item)
    }
    // Clicks into a field and types, letter by letter. Nothing is written to the session.
    function typeInto(name, letters) {
        var input = inputOf(named(name))
        page.card.reveal(input)
        waitForRendering(page)
        mouseClick(input)
        verify(input.activeFocus, name + " has the keyboard")
        var saved = session.saved.length
        for (var i = 0; i < letters.length; ++i) {
            keyClick(letters.charAt(i))
        }
        compare(session.saved.length, saved, "typing into " + name + " saved nothing")
    }
    function pressOut(kind) {
        var all = client.outstanding(kind)
        return all.length > 0 ? all[all.length - 1] : 0
    }
    // The newest check out for that address.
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
    // The calls after the newest call of that name, as "who.name", the rows' checks left out.
    function after(name) {
        var names = journal.map(function(one) { return one.name })
        var from = names.lastIndexOf(name)
        return journal.slice(from + 1)
                      .filter(function(one) { return one.name !== "checkServer" })
                      .map(function(one) { return one.who + "." + one.name })
    }
    function opensTheApp(from) {
        compare(after(from), ["apiClient.fetchLibrary", "stackView.clear", "stackView.push"])
        var push = stack.log[stack.log.length - 1]
        compare(push.args[0], setupUrl, "the rebuilt first start, for a stack without a frame")
        compare(push.args[1], true, "handed the stack")
    }
    // Every visible text in the page.
    function wordsShown() {
        var out = []
        function walk(item) {
            if (!item.visible || item.opacity === 0) return
            if (item.text !== undefined && typeof item.text === "string" && item.font !== undefined && item.text !== "") {
                out.push(item.text)
            }
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(page)
        return out
    }

    // ---- what the frame hands the page ----

    function test_the_page_is_named_and_takes_what_the_frame_hands_it() {
        make(null, null, { notice: "Session expired. Please sign in again.", noticeKind: "signedOut" })
        compare(page.objectName, "connectView")
        verify(page.stackView === stack)
        compare(page.notice, "Session expired. Please sign in again.")
        compare(page.noticeKind, "signedOut")
        // the parts it makes and hands on
        verify(page.store !== null && page.text !== null && page.card !== null)
        compare(page.card.objectName, "welcomeCard")
        verify(page.card.store === page.store, "the card has the page's store")
        verify(page.card.text === page.text, "the card has the page's words")
        verify(page.store.text === page.text, "the store has the page's words")
        verify(page.text.serverStore !== null && page.text.serverStore === page.store.serverStore,
               "the words have Settings' store, made by the store")
        verify(page.card.ground === named("welcomeGround"), "the glass blurs the hills")
        // the app's objects, read by their context names
        verify(page.store.apiClient === client)
        verify(page.store.sessionManager === session)
        verify(page.store.serverDiscovery === discovery)
        verify(page.store.controlPlaneClient === online)
        verify(page.store.stackView === stack)
        compare(page.store.notice, "Session expired. Please sign in again.")
        compare(page.store.noticeKind, "signedOut")
        // the face the store says, its first text read once from the store
        compare(page.card.liveFace.objectName, "signInFace")
        compare(inputOf(named("connectAccountEmail")).text, sam)
        compare(named("welcomeLine").text, "Welcome back. Sign in to the server at 192.0.2.10.")
    }

    // The frame's tools look for the fields the moment the page is there: nothing is waited for,
    // not even a turn of the event loop.
    function test_the_fields_are_there_as_soon_as_the_page_is() {
        stand(null, null)
        page = createTemporaryObject(pageMaker, host, { stackView: stack, notice: "", noticeKind: "" })
        verify(page !== null, "the page is made")
        verify(findChild(page, "connectAccountEmail") !== null, "the email field at once")
        verify(findChild(page, "connectAccountPassword") !== null, "the password field at once")
        verify(findChild(page, "connectSignIn") !== null, "the button at once")
        compare(inputOf(findChild(page, "connectAccountEmail")).text, sam, "with the kept email")
        compare(page.card.height, page.card.targetHeight, "the card at its height from the first frame")
        settle()
    }

    // In a short window the card's middle is cut: what the person has just asked for is brought
    // into sight, and coming back to the face does not scroll it.
    // In sight: wholly inside the middle as it shows, or, for a part taller than the middle, as
    // much as fits from its top. Measured against the middle itself, not against fixed pixels, so
    // that how far the cut middle reaches is the card's to say.
    function inSight(item) {
        var middle = page.card.middle
        var top = item.mapToItem(middle, 0, 0).y
        if (item.height > middle.height) {
            return top >= 0 && top <= 24
        }
        return top >= 0 && top + item.height <= middle.height
    }
    // Where the part sits in the middle's content: in sight only once the middle has scrolled.
    function needsAScroll(item) {
        var middle = page.card.middle
        var top = item.mapToItem(middle.contentItem, 0, 0).y
        return top + Math.min(item.height, middle.height) > middle.height
    }
    // The card's scroll toward the part asked for and the moment it keeps that wish, by their
    // names: the scroll is waited for, the moment is ended by hand.
    function cardPart(name) {
        var found = findChild(page.card, name)
        verify(found !== null, "the card's " + name)
        return found
    }
    function endTheWish() {
        tryVerify(function() { return !cardPart("welcomeScroll").running }, 3000, "the scroll is over")
        cardPart("welcomeWishDrop").triggered()
        cardPart("welcomeWishDrop").stop()      // as the timer is once it has fired
        compare(page.card.wish, null, "the card keeps no wish")
    }
    function noWish() { return !cardPart("welcomeWishDrop").running && !cardPart("welcomeScroll").running }
    function test_more_options_come_into_sight_in_a_short_window() {
        resize(800, 600)
        make()
        mouseClick(named("welcomeDifferent"))
        settle()
        compare(page.card.middle.contentY, 0)
        var before = page.card.middle.contentHeight
        press("serverMore")
        // the options built and laid out (a part just made has no place yet), the card at its
        // height
        tryVerify(function() { return findChild(page, "serverReach") !== null }, 3000, "the options are built")
        tryVerify(function() { return page.card.middle.contentHeight > before + 200 }, 3000, "the options took their room")
        settle()
        verify(page.card.overflow, "the middle is cut once the options are open")
        var reach = named("serverReach")
        verify(needsAScroll(reach), "how to reach the server lies below what showed")
        tryVerify(function() { return inSight(reach) }, 3000, "how to reach the server comes into sight")
        endTheWish()
        verify(inSight(reach), "and stays in sight")
        verify(page.card.middle.contentY > 0, "the middle scrolled for it")
        // the online account's servers, listed after signing in to it, are above: they come into sight
        verify(findChild(page, "serverAccountGroupTitle") === null || !shown("serverAccountGroupTitle"))
        page.store.typeOnlineEmail(sam)
        page.store.typeOnlinePassword("sample-pass-1")
        page.store.onlineSignIn()
        verify(online.answerOnline({}), "the online account answers")
        tryVerify(function() { return page.store.accountShown === true }, 3000, "signed in to the online account")
        tryVerify(function() { return shown("serverAccountGroupTitle") }, 3000, "the online account's list shows")
        settle()
        var title = named("serverAccountGroupTitle")
        tryVerify(function() { return inSight(title) }, 3000, "the online account's list comes into sight")
        endTheWish()
        verify(inSight(title), "and stays in sight")
        // back to the sign-in face and here again, the options still open: the face opens at its
        // top, and asks for nothing to be brought into sight
        press("welcomeBack")
        settle()
        mouseClick(named("welcomeDifferent"))
        settle()
        compare(page.store.moreOpen, true)
        verify(findChild(page, "serverReach") !== null, "the options are open")
        verify(noWish(), "coming back asks for no scroll")
        compare(page.card.middle.contentY, 0, "the face opens at its top")
        tryVerify(function() { return page.card.liveFace.opened === true }, 3000, "the face is open")
        verify(noWish(), "nor once it is open")
        compare(page.card.middle.contentY, 0, "still at its top")
    }

    // ---- a whole sign-in ----

    function test_a_whole_sign_in_by_the_button() {
        make()
        tryVerify(function() { return focused("connectAccountPassword") }, 1000, "the keyboard waits in the first empty field")
        typeInto("connectAccountPassword", "lanterns")
        compare(client.called("signIn"), 0)
        compare(savedOf("email").length, 0)
        mouseClick(named("connectSignIn"))
        compare(client.called("signIn"), 1)
        var n = pressOut("signIn")
        compare(client.requestOf(n).email, sam)
        compare(client.lastCall("signIn").args[1].length, 8)
        compare(named("connectSignIn").text, "Signing in…")
        // The key comes before the session check: the press is not over yet.
        verify(client.answer(n, {}))
        verify(client.authToken !== "")
        wait(20)
        compare(page.store.busy, "signin", "the press's own road, not a sign-in by itself")
        compare(page.store.done, "")
        compare(named("connectSignIn").text, "Signing in…")
        verify(client.answerSession(n, {}))
        compare(client.called("fetchLibrary"), 0, "nothing before the queued finish")
        client.deliver()
        compare(named("connectSignIn").text, "Signed in")
        compare(stack.log.length, 0, "\"Signed in\" shows for a moment first")
        timer("signedInMoment").triggered()
        opensTheApp("signIn")
        compare(page.store.password, "", "the password does not stay in the store")
    }

    function test_a_whole_sign_in_by_enter() {
        make({ baseUrl: home, email: "" })
        tryVerify(function() { return focused("connectAccountEmail") }, 1000)
        typeInto("connectAccountEmail", sam)
        keyClick(Qt.Key_Return)
        compare(client.called("signIn"), 0, "an empty password is said, nothing sent")
        compare(named("welcomePasswordError").text, "Enter your password.")
        verify(focused("connectAccountPassword"), "the keyboard goes to the empty field")
        for (var i = 0; i < "lanterns".length; ++i) {
            keyClick("lanterns".charAt(i))
        }
        keyClick(Qt.Key_Return)
        compare(client.called("signIn"), 1)
        compare(savedOf("email").length, 1, "the email is kept when it is sent")
        compare(savedOf("email")[0].value, sam)
        keyClick(Qt.Key_Return)
        compare(client.called("signIn"), 1, "one press at a time")
        verify(client.signInWorks(pressOut("signIn")))
        client.deliver()
        timer("signedInMoment").triggered()
        opensTheApp("signIn")
    }

    function test_a_refused_sign_in() {
        make()
        typeInto("connectAccountPassword", "lantern")
        keyClick(Qt.Key_Return)
        verify(client.wrongPassword(pressOut("signIn")))
        client.deliver()
        settle()
        verify(shown("welcomePasswordError"))
        compare(named("welcomePasswordError").text, "That email and password don't match.")
        verify(!shown("welcomeEmailError"), "Email is not marked: the server does not say which is wrong")
        var input = inputOf(named("connectAccountPassword"))
        verify(input.activeFocus)
        compare(input.selectedText.length, 7, "the password is selected, not emptied")
        compare(named("connectSignIn").text, "Sign in")
        compare(client.called("fetchLibrary"), 0)
        compare(stack.log.length, 0)
        keyClick("s")
        verify(!shown("welcomePasswordError"), "typing clears the error")
        compare(page.store.passwordError, "")
    }

    // ---- the faces ----

    function test_the_walk_to_each_face_and_back() {
        make()
        timer("homeLookingTimer").stop()        // the first look at home stays under way until said
        mouseClick(named("welcomeCreate"))
        settle()
        compare(page.card.liveFace.objectName, "createFace")
        compare(named("welcomeLine").text, "Create an account on the server at 192.0.2.10.")
        mouseClick(named("welcomeBack"))
        settle()
        compare(page.card.liveFace.objectName, "signInFace")
        verify(!shown("welcomeBack"), "no Back on the sign-in face")
        mouseClick(named("welcomeForgot"))
        settle()
        compare(page.card.liveFace.objectName, "passwordFace")
        compare(named("welcomeLine").text, "Choose a new password.")
        mouseClick(inputOf(named("resetEmail")))
        keyClick(Qt.Key_Escape)
        settle()
        compare(page.card.liveFace.objectName, "signInFace", "Escape goes Back")
        mouseClick(named("welcomeDifferent"))
        settle()
        compare(page.store.face, "server")
        verify(shown("serverContinue") && shown("serverAddress"))
        // "Look again" waits while the first look at home is under way, then shows
        verify(!shown("serverLookAgain"), "no Look again during the first look")
        timer("homeLookingTimer").triggered()
        tryVerify(function() { return shown("serverLookAgain") }, 1000, "Look again once the first look is over")
        compare(named("welcomeLine").text, "Choose a server.")
        tryVerify(function() { return focused("serverAddress") }, 1000, "the keyboard goes to the address")
        mouseClick(named("welcomeBack"))
        settle()
        compare(page.card.liveFace.objectName, "signInFace")
        compare(savedOf("baseUrl").length, 0)
    }

    // ---- "Use a different server" ----

    function test_a_different_server_by_a_chosen_row() {
        make()
        var key = discovery.found("Studio Server", "198.51.100.7", 44301)
        client.checkFindsElixir(checkOut(studio), "Studio Server")
        client.deliver()
        mouseClick(named("welcomeDifferent"))
        settle()
        var row = named("serverRow:home:0")
        compare(row.key, key)
        press("serverRow:home:0")
        compare(page.store.chosenKey, key)
        compare(savedOf("baseUrl").length, 0, "a row chosen is not yet taken")
        var checks = client.called("checkServer")
        press("serverContinue")
        settle()
        compare(client.called("checkServer"), checks, "a row is taken as it is")
        compare(session.baseUrl, studio)
        compare(savedOf("baseUrl").length, 1)
        compare(page.card.liveFace.objectName, "signInFace")
        compare(named("welcomeLine").text, "Welcome back. Sign in to Studio Server.")
    }

    function test_a_different_server_by_its_address_data() {
        return [
            { tag: "wrong", typed: "192.168.1.10:99999", answers: [],
              error: "The number after the colon must be from 1 to 65535.", taken: "" },
            { tag: "nothing answers", typed: "192.0.2.50",
              answers: [["http://192.0.2.50", "none"], ["http://192.0.2.50:44301", "none"]],
              error: "Nothing answered at 192.0.2.50.", taken: "" },
            { tag: "not Elixir", typed: "192.0.2.30:8080", answers: [["http://192.0.2.30:8080", "page"]],
              error: "That address doesn't look like an Elixir server.", taken: "" },
            { tag: "works", typed: "198.51.100.7:44301", answers: [["http://198.51.100.7:44301", "elixir"]],
              error: "", taken: "http://198.51.100.7:44301" }
        ]
    }
    function test_a_different_server_by_its_address(data) {
        make()
        mouseClick(named("welcomeDifferent"))
        settle()
        typeInto("serverAddress", data.typed)
        compare(page.store.addressTyped, data.typed)
        press("serverContinue")
        var asked = data.answers.map(function(one) { return one[0] })
        function checksAsked() {
            return client.calls.filter(function(one) { return one.name === "checkServer" && asked.indexOf(one.args[0]) >= 0 }).length
        }
        for (var i = 0; i < data.answers.length; ++i) {
            compare(checksAsked(), i + 1, "one check for each try")
            var n = checkOut(data.answers[i][0])
            verify(n !== 0, "checked: " + data.answers[i][0])
            compare(named("serverContinue").text, "Checking…")
            if (data.answers[i][1] === "none") client.checkNoAnswer(n)
            else if (data.answers[i][1] === "page") client.checkNotElixir(n, 200)
            else client.checkFindsElixir(n, "Studio Server")
            client.deliver()
        }
        if (data.answers.length === 0) {
            compare(checksAsked(), 0)
            compare(client.calls.filter(function(one) { return one.name === "checkServer" && one.args[0].indexOf("99999") >= 0 }).length,
                    0, "no check for an address Settings' check turns down")
        }
        settle()
        if (data.taken === "") {
            compare(page.store.face, "server")
            verify(shown("serverAddressError"))
            compare(named("serverAddressError").text, data.error)
            verify(focused("serverAddress"))
            compare(inputOf(named("serverAddress")).text, data.typed, "the field keeps what was typed")
            compare(savedOf("baseUrl").length, 0, "nothing written")
            compare(session.baseUrl, home)
        } else {
            compare(session.baseUrl, data.taken)
            compare(savedOf("baseUrl").length, 1, "written once, at Continue")
            compare(page.card.liveFace.objectName, "signInFace")
            compare(named("welcomeLine").text, "Welcome back. Sign in to Studio Server.")
        }
    }

    // ---- a new account, a new password ----

    function test_a_new_account() {
        make({ baseUrl: home, email: "" })
        mouseClick(named("welcomeCreate"))
        settle()
        verify(shown("createPassword"))
        typeInto("createEmail", "alex@example.test")
        typeInto("createPassword", "short")
        press("createSubmit")
        compare(client.called("createAccount"), 0, "a short password is caught before sending")
        compare(named("welcomePasswordError").text, "Use at least 8 characters.")
        for (var i = 0; i < " and long".length; ++i) {
            keyClick(" and long".charAt(i))
        }
        keyClick(Qt.Key_Return)
        compare(client.called("createAccount"), 1)
        var n = pressOut("createAccount")
        compare(client.requestOf(n).email, "alex@example.test")
        compare(named("createSubmit").text, "Creating account…")
        verify(client.signInWorks(n, { profileName: "Alex" }))
        client.deliver()
        compare(named("createSubmit").text, "Account created")
        timer("signedInMoment").triggered()
        opensTheApp("createAccount")
    }

    function test_a_new_password_in_two_steps() {
        make()
        mouseClick(named("welcomeForgot"))
        settle()
        compare(inputOf(named("resetEmail")).text, sam, "the email is filled in")
        press("resetContinue")
        compare(client.called("askPasswordReset"), 1)
        compare(client.lastCall("askPasswordReset").args[0], sam)
        var n = pressOut("resetStart")
        verify(client.answerResetStart(n, {}))
        client.deliver()
        settle()
        verify(shown("resetNewPassword"), "step two on the same face")
        verify(!shown("resetCode"), "the kept code is not shown")
        verify(inputOf(named("resetEmail")).readOnly, "the email is locked at step two")
        verify(focused("resetNewPassword"))
        for (var i = 0; i < "new lanterns".length; ++i) {
            keyClick("new lanterns".charAt(i))
        }
        keyClick(Qt.Key_Return)
        compare(client.called("finishPasswordReset"), 1)
        var sent = client.lastCall("finishPasswordReset").args
        verify(sent[0].given === true && sent[0].length === 36, "the kept code is sent, in the server's long form")
        compare(sent[1].length, 12)
        verify(client.answerResetComplete(pressOut("resetComplete"), {}))
        client.deliver()
        settle()
        compare(page.card.liveFace.objectName, "signInFace")
        verify(shown("welcomeNotice"))
        compare(page.card.noticeWords, "Password changed. Sign in with your new password.")
        compare(inputOf(named("connectAccountEmail")).text, sam)
        verify(focused("connectAccountPassword"))
        compare(client.called("signIn"), 0, "the person signs in with the new password")
    }

    // ---- the notice ----

    function test_the_notice_by_its_kind_data() {
        return [
            { tag: "signed out", kind: "signedOut", notice: "invalid refresh token or account session",
              words: "You were signed out. Sign in again to carry on." },
            { tag: "online account", kind: "online", notice: "Control plane session expired.", words: "" },
            { tag: "none", kind: "", notice: "", words: "" }
        ]
    }
    function test_the_notice_by_its_kind(data) {
        make(null, null, { notice: data.notice, noticeKind: data.kind })
        var expected = data.kind === "online" ? page.text.noticeWords("online") : data.words
        if (data.kind === "online") {
            verify(expected !== "")
        }
        compare(page.card.noticeWords, expected)
        compare(shown("welcomeNotice"), expected !== "")
        if (data.notice !== "") {
            verify(wordsShown().indexOf(data.notice) < 0, "the frame's text is never shown")
            verify(wordsShown().join(" ").indexOf(data.notice) < 0)
        }
        // the note goes at a press
        typeInto("connectAccountPassword", "lanterns")
        keyClick(Qt.Key_Return)
        settle()
        verify(!shown("welcomeNotice"))
    }

    // ---- sign-ins that come by themselves ----

    function test_a_sign_in_that_appears_by_itself_opens_the_app() {
        make({ baseUrl: home, email: sam, kept: [home] })
        compare(page.store.busy, "")
        var restored = 0
        client.sessionRestored.connect(function() { restored += 1 })
        // the frame's half-minute check renews the kept sign-in
        client.refreshAuth()
        verify(client.restoreWorks())
        compare(restored, 0, "no sessionRestored on this road: the frame does not open the app")
        verify(client.authToken !== "")
        tryCompare(timer("signedInMoment"), "running", true)
        compare(stack.log.length, 0, "\"Signed in\" for a moment first")
        compare(named("connectSignIn").text, "Signed in")
        timer("signedInMoment").triggered()
        opensTheApp("refreshAuth")
        timer("signedInMoment").triggered()
        page.store.opened()
        compare(client.called("fetchLibrary"), 1, "only once")
    }

    function test_a_restored_sign_in_is_opened_by_the_frame_not_the_page() {
        make({ baseUrl: home, email: sam, kept: [home] }, function() { client.restoreSession() })
        compare(page.store.restoring, true)
        verify(shown("welcomeRestoring"))
        verify(!shown("connectAccountPassword"), "no fields while a kept sign-in is brought back")
        var restored = 0
        client.sessionRestored.connect(function() { restored += 1 })
        verify(client.restoreWorks())
        compare(restored, 1)
        wait(20)
        compare(timer("signedInMoment").running, false)
        compare(page.store.done, "")
        compare(stack.log.length, 0, "the frame opens the app on sessionRestored")
        compare(client.called("fetchLibrary"), 0)
    }

    function test_a_late_sign_in_after_the_give_up_still_opens_the_app() {
        make()
        typeInto("connectAccountPassword", "lanterns")
        keyClick(Qt.Key_Return)
        var n = pressOut("signIn")
        timer("accountAuthGiveUp").triggered()
        settle()
        verify(shown("welcomeProblem"))
        compare(Object.keys(page.store.gaveUp).length, 1, "the press that gave up is kept by its number")
        verify(client.signInWorks(n))
        // the press's own finish, in the same turn: not the page's look for a sign-in by itself,
        // which comes a turn later
        client.deliver()
        compare(page.store.done, "signin", "\"Signed in\" from the press's own finish")
        compare(Object.keys(page.store.gaveUp).length, 0, "the press's number ends its wait")
        compare(timer("signedInMoment").running, true)
        timer("signedInMoment").triggered()
        opensTheApp("signIn")
        timer("signedInMoment").triggered()
        compare(client.called("fetchLibrary"), 1, "opened once")
    }
    // A press that gave up takes its own road: its key alone, before the session check, does not
    // open the app (the page's guard).
    function test_a_press_that_gave_up_opens_nothing_on_its_key_alone() {
        make()
        typeInto("connectAccountPassword", "lanterns")
        keyClick(Qt.Key_Return)
        var n = pressOut("signIn")
        timer("accountAuthGiveUp").triggered()
        verify(client.answer(n, {}), "the key comes")
        verify(client.authToken !== "")
        page.lookForSignIn()                    // what the page does a turn after the key
        compare(page.store.done, "", "no sign-in by itself")
        compare(timer("signedInMoment").running, false, "no moment of \"Signed in\" leading to the app")
        compare(client.called("fetchLibrary"), 0)
        compare(stack.log.length, 0)
        verify(client.answerSession(n, {}))
        client.deliver()
        compare(page.store.done, "signin")
        timer("signedInMoment").triggered()
        opensTheApp("signIn")
        page.lookForSignIn()
        compare(client.called("fetchLibrary"), 1, "opened once")
    }

    function test_the_kept_sign_in_unanswered_is_kept() {
        make({ baseUrl: home, email: sam, kept: [home] }, function() { client.restoreSession() })
        verify(client.restoreUnanswered())
        settle()
        compare(client.signInKeptUnanswered, true)
        compare(page.store.restoring, false)
        verify(shown("welcomeNoticeWait"), "the calm line")
        compare(page.card.noticeWords, page.text.keptUnanswered(page.store.serverName, home))
        compare(page.card.noticeWords, "The server at 192.0.2.10 isn't answering. Elixir will sign you in when it is back.")
        verify(!shown("welcomeProblem"), "not said as a problem")
        verify(shown("connectAccountPassword"), "the fields are there")
        // nothing thrown away
        compare(client.hasRefreshToken, true)
        compare(session.keeps(home), true)
        compare(client.called("logout"), 0)
        compare(session.called("clearAuth"), 0)
        // the frame's check, later, when the server is back
        var restored = 0
        client.sessionRestored.connect(function() { restored += 1 })
        client.refreshAuth()
        verify(client.restoreWorks())
        compare(restored, 1, "the frame opens the app")
        wait(20)
        compare(timer("signedInMoment").running, false)
        compare(stack.log.length, 0, "the page does not open it a second time")
    }

    // A press made while the frame's renewal of the kept sign-in is out is held; the renewal
    // signs the person in, the press is dropped and the frame opens the app.
    function test_a_press_under_a_renewal_that_signs_in_is_dropped() {
        make({ baseUrl: home, email: sam, kept: [home] }, function() { client.restoreSession() })
        verify(client.restoreUnanswered())
        settle()
        verify(shown("welcomeNoticeWait"), "the calm line, with the fields")
        client.refreshAuth()                    // the frame's half-minute check
        typeInto("connectAccountPassword", "lanterns")
        keyClick(Qt.Key_Return)
        compare(named("connectSignIn").text, "Signing in…", "busy as pressed")
        compare(client.called("signIn"), 0, "held while the renewal is out")
        var restored = 0
        client.sessionRestored.connect(function() { restored += 1 })
        verify(client.restoreWorks())
        compare(restored, 1, "the frame opens the app")
        tryVerify(function() { return page.frameOpens === true }, 1000)
        wait(0)     // a turn of the event loop, where the held press is judged
        compare(page.store.busy, "")
        page.lookForSignIn()
        compare(timer("signedInMoment").running, false, "the page does not open it a second time")
        compare(client.called("signIn"), 0, "no second sign-in")
        compare(stack.log.length, 0)
    }

    // ---- the page going ----

    function test_the_page_going_clears_the_password_and_stops_its_timers() {
        stand()
        var real = createTemporaryObject(realStackMaker, host)
        real.push(plainPageMaker, { stackView: real, notice: "", noticeKind: "" }, StackView.Immediate)
        page = real.currentItem
        verify(page !== null)
        compare(page.objectName, "connectView")
        settle()
        typeInto("connectAccountPassword", "lanterns")
        keyClick(Qt.Key_Return)
        compare(page.store.busy, "signin")
        var store = page.store
        var timers = ["accountAuthGiveUp", "serverCheckGiveUp", "homeLookingTimer", "lookAgainQuiet",
                      "signedInMoment"].map(function(name) { return timer(name) })
        verify(timers[0].running, "a press is under way")
        verify(timers[2].running, "the first look at home is under way")
        var seen = []
        var field = inputOf(named("connectAccountPassword"))
        store.fieldsCleared.connect(function() {
            seen.push({ password: store.password, field: field.text,
                        running: timers.filter(function(one) { return one.running }).map(function(one) { return one.objectName }) })
        })
        real.clear(StackView.Immediate)
        compare(seen.length, 1, "the page was told it went")
        compare(seen[0].password, "")
        compare(seen[0].field, "")
        compare(seen[0].running, [], "no timer runs")
        // a late answer after the page went opens nothing
        verify(client.signInWorks(pressOut("signIn")))
        client.deliver()
        wait(20)
        compare(client.called("fetchLibrary"), 0)
        page = null
        real.destroy()
        wait(0)
    }

    // ---- the same requests as the classic screen made ----

    // What views/ConnectServerView.qml called, and what the page calls for the same action:
    //   sign in          43  apiClient.login(sessionManager.email, password)        signIn(email, password): the same request
    //                    312 sessionManager.email written at every key             written once, when sent (S7)
    //   create account   49  apiClient.signup(sessionManager.email, password)       createAccount(email, password): the same request
    //   reset, step one  751 apiClient.startPasswordReset(email)                    askPasswordReset(email): the same request
    //   reset, step two  769 apiClient.completePasswordReset(token, newPassword)    finishPasswordReset(code, newPassword): the same
    //                        (the token filled into a field)                       (the code kept out of sight, S11)
    //   signed in        614 fetchLibrary, 616 stackView.clear, 617 push the first start (FirstStartPage.qml for a stack without a frame)    the same, in that order (S5)
    //   change server    252 sessionManager.baseUrl at every key                   baseUrl once, at Continue, after a
    //                        (+ selectedServerId "")                               GET /health of it (S1); a row is
    //                    537/576 a row's "Use": baseUrl, selectedServerId,          taken as it is; selectedServerId as
    //                        networkType                                           "Use" wrote it, when it differs
    //                                                                              (how to reach it: More options)
    //   at the start     650 refreshMdns, 651 refreshRegistry when signed in        refreshMdns and the online list's
    //                        to the online account                                fetch when signed in to it; checks
    //                                                                              of the rows and the saved address
    //   after Continue   (none)                                                    restoreSession when a sign-in is
    //                                                                              kept for that server (S3)
    function pathOfOld(call, args) {
        var before = client.outstanding("").length
        client[call].apply(client, args)
        var all = client.outstanding("")
        verify(all.length === before + 1, "the old call " + call + " sends one request")
        return client.requestOf(all[all.length - 1]).path
    }
    function test_the_same_requests_as_today_s_screen() {
        make()
        // a sign-in
        typeInto("connectAccountPassword", "lanterns")
        keyClick(Qt.Key_Return)
        var n = pressOut("signIn")
        var newPath = client.requestOf(n).path
        compare(newPath, "/api/v1/auth/login")
        compare(pathOfOld("login", [sam, "lanterns"]), newPath)
        compare(savedOf("email").length, 0, "today wrote the email at every key; the same email is not written again")
        verify(client.wrongPassword(n))
        client.deliver()
        settle()
        // an account
        mouseClick(named("welcomeCreate"))
        settle()
        typeInto("createPassword", "long enough")
        keyClick(Qt.Key_Return)
        n = pressOut("createAccount")
        compare(client.requestOf(n).path, "/api/v1/auth/signup")
        compare(pathOfOld("signup", [sam, "long enough"]), client.requestOf(n).path)
        verify(client.answer(n, { status: 409, code: "conflict", message: "email already registered" }))
        client.deliver()
        settle()
        compare(named("welcomeEmailError").text, "This email already has an account.")
        // a reset's two steps
        mouseClick(named("welcomeBack"))
        settle()
        mouseClick(named("welcomeForgot"))
        settle()
        press("resetContinue")
        n = pressOut("resetStart")
        compare(client.requestOf(n).path, "/api/v1/auth/reset/start")
        compare(pathOfOld("startPasswordReset", [sam]), client.requestOf(n).path)
        verify(client.answerResetStart(n, {}))
        client.deliver()
        settle()
        typeInto("resetNewPassword", "new lanterns")
        keyClick(Qt.Key_Return)
        n = pressOut("resetComplete")
        compare(client.requestOf(n).path, "/api/v1/auth/reset/complete")
        compare(pathOfOld("completePasswordReset", ["code", "new lanterns"]), client.requestOf(n).path)
        verify(client.answer(n, { status: 400, code: "bad_request", message: "token expired" }))
        client.deliver()
        settle()
        // a change of server: nothing at the keys, one check and one write at Continue
        mouseClick(named("welcomeBack"))
        settle()
        mouseClick(named("welcomeDifferent"))
        settle()
        var sessionCalls = session.saved.length
        typeInto("serverAddress", "198.51.100.7:44301")
        compare(session.saved.length, sessionCalls)
        press("serverContinue")
        var check = checkOut(studio)
        compare(client.requestOf(check).path, "/health")
        client.checkFindsElixir(check, "Studio Server")
        client.deliver()
        compare(savedOf("baseUrl").map(function(one) { return one.value }), [studio])
        compare(savedOf("selectedServerId").length, 0)
        compare(savedOf("networkType").length, 0)
        compare(client.called("restoreSession"), 0, "no sign-in kept for that server: nothing more")
        // signed in: the classic screen's three calls, in order
        settle()
        typeInto("connectAccountPassword", "lanterns")
        keyClick(Qt.Key_Return)
        verify(client.signInWorks(pressOut("signIn")))
        client.deliver()
        timer("signedInMoment").triggered()
        opensTheApp("signIn")
    }

    function test_at_the_start_as_today_s_screen() {
        stand({ baseUrl: home, email: sam, registryUrl: "https://account.example.test",
                controlPlaneEmail: sam, controlPlaneToken: "online-token" })
        var mdns = discovery.calls.filter(function(one) { return one.name === "refreshMdns" }).length
        var registry = discovery.calls.filter(function(one) { return one.name === "refreshRegistry" }).length
        page = createTemporaryObject(pageMaker, host, { stackView: stack, notice: "", noticeKind: "" })
        settle()
        compare(discovery.calls.filter(function(one) { return one.name === "refreshMdns" }).length, mdns + 1)
        compare(discovery.calls.filter(function(one) { return one.name === "refreshRegistry" }).length, registry + 1,
                "the online list is asked for when signed in to the online account")
        compare(session.saved.length, 0, "nothing is written at the start")
        compare(client.calls.filter(function(one) { return one.name !== "checkServer" }).length, 0)
    }

    // ---- the window's buttons ----

    function test_the_hills_run_under_the_window_s_top_strip_data() {
        return [
            { tag: "1440 by 900", w: 1440, h: 900, inset: 28 },
            { tag: "800 by 480", w: 800, h: 480, inset: 28 },
            { tag: "no strip", w: 1000, h: 720, inset: 0 }
        ]
    }
    function test_the_hills_run_under_the_window_s_top_strip(data) {
        standInFrame.topInset = data.inset
        resize(data.w, data.h)
        make()
        compare(page.topInset, data.inset, "the page is told the strip's height")
        var hills = named("welcomeGround")
        var at = hills.mapToItem(page, 0, 0)
        compare(at.y, 0, "the hills start at the window's very top")
        compare(at.x, 0)
        compare(hills.width, page.width)
        compare(hills.height, page.height)
        var card = page.card.mapToItem(page, 0, 0)
        // 24 from the strip and from the foot; 12 in a short room, where every line counts
        var gap = data.h - data.inset < 620 ? 12 : 24
        compare(page.card.edgeGap, gap)
        verify(card.y >= data.inset + gap - 0.5, "the card keeps clear of the strip (" + card.y + ")")
        verify(card.y + page.card.height <= page.height - gap + 0.5, "and of the foot (" + (card.y + page.card.height) + ")")
        if (data.h === 900) {
            compare(card.y, Math.max(24, Math.round((page.height - page.card.height) / 2) - 6),
                    "centred 6 above the middle of the window, as drawn")
        }
        compare(card.x, Math.round((page.width - page.card.width) / 2))
        // the server face, the tallest, keeps clear too
        mouseClick(named("welcomeDifferent"))
        settle()
        card = page.card.mapToItem(page, 0, 0)
        verify(card.y >= data.inset + gap - 0.5, "the server face keeps clear of the strip")
        verify(card.y + page.card.height <= page.height - gap + 0.5)
    }
}
