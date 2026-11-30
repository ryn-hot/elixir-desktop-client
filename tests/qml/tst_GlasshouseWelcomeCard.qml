import QtQuick
import QtTest
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/welcome" as Welcome
import "support" as Support

// The Welcome card (glasshouse/welcome/WelcomeCard.qml) and three of its faces: sign in, create an
// account, choose a new password. The card is given the real store and the real words, and the
// store the four stand-ins written from the app's C++, as the store's own tests make them. The
// two new signals come queued (client.deliver()). What is held: each face shows what the store
// says and nothing else; the keyboard (where focus goes, Tab, Enter, Escape, the eye); a press
// reaches the store once; nothing typed reaches sessionManager; the drop, "Elixir" and the line
// of welcome stay in place; the card fits a small window or its middle scrolls, with no control
// cut or under another. No password or reset code is printed: the stand-ins record lengths only.
TestCase {
    id: testCase
    name: "GlasshouseWelcomeCard"
    when: windowShown

    Window {
        id: testWindow
        width: 1000; height: 720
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
    Component { id: textMaker; Welcome.WelcomeText {} }
    Component { id: storeMaker; Welcome.WelcomeStore {} }
    Component { id: cardMaker; Welcome.WelcomeCard {} }

    QtObject {
        id: stack
        function clear() {}
        function push(page, properties) {}
    }

    readonly property string home: "http://192.0.2.10:44301"
    readonly property string sam: "sam@example.test"
    property var client: null
    property var session: null
    property var discovery: null
    property var online: null
    property var words: null
    property var store: null
    property var card: null

    function init() {
        resize(1000, 720)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        mouseMove(host, 2, 2)
    }
    function cleanup() {
        card = null
        store = null
        words = null
        client = null
        session = null
        discovery = null
        online = null
    }
    function resize(w, h) {
        testWindow.width = w
        testWindow.height = h
        tryCompare(host, "width", w)
        tryCompare(host, "height", h)
    }

    // The four, the words, the store and the card. `options` is the session's start; `before`
    // runs after the start and before the store is made.
    function make(options, before, extra) {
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
        words = createTemporaryObject(textMaker, testCase)
        var properties = { apiClient: client, sessionManager: session, serverDiscovery: discovery,
                           controlPlaneClient: online, text: words, stackView: stack }
        for (var key in (extra || ({}))) {
            properties[key] = extra[key]
        }
        store = createTemporaryObject(storeMaker, testCase, properties)
        verify(store !== null)
        card = createTemporaryObject(cardMaker, host, { store: store, text: words })
        verify(card !== null)
        settle()
        return card
    }
    // A page gets its size after it is made (a StackView sizes what it shows afterwards). The
    // card made in a room that has no height yet is not a card in a short room, and when the room
    // takes its size the card takes its own at once: nothing grows before the person's eyes.
    function test_a_room_sized_after_the_card_is_made() {
        make()
        var first = createTemporaryObject(storeMaker, testCase, {
            apiClient: client, sessionManager: session, serverDiscovery: discovery,
            controlPlaneClient: online, text: words, stackView: stack })
        var late = createTemporaryObject(cardMaker, host, { store: first, text: words, roomHeight: 0 })
        verify(late !== null)
        compare(late.shortRoom, false, "no height yet is not a short room")
        wait(0)
        wait(0)
        late.roomHeight = 900
        compare(late.shortRoom, false)
        compare(late.lockupSize, 84)
        compare(late.height, late.targetHeight, "at its height at once, not growing")
        verify(late.targetHeight > 400, "a whole sign-in face")
        // later changes of height are still soft
        tryCompare(late, "settled", true)
        late.roomHeight = 600
        compare(late.shortRoom, true)
        verify(late.height !== late.targetHeight, "a later change of height is animated")
        tryVerify(function() { return late.height === late.targetHeight }, 3000)
    }

    // The queued answers told, the faces' change over, the card at its height.
    function settle() {
        client.deliver()
        tryCompare(card, "changing", false)
        tryVerify(function() { return card.height === card.targetHeight }, 3000, "the card at its height")
        waitForRendering(card)
        tryVerify(function() { return card.height === card.targetHeight }, 3000, "the card at its height")
    }
    function named(name) {
        var found = findChild(card, name)
        verify(found !== null, "an item named " + name)
        return found
    }
    function shown(name) {
        var item = findChild(card, name)
        if (item === null) return false
        for (var at = item; at !== null && at !== card.parent; at = at.parent) {
            if (!at.visible || at.opacity === 0) return false
        }
        return true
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
    function pressOut(kind) {
        var all = client.outstanding(kind)
        return all.length > 0 ? all[all.length - 1] : 0
    }
    function type(letters) {
        for (var i = 0; i < letters.length; ++i) {
            keyClick(letters.charAt(i))
        }
    }
    // Every visible Txt-like item's words in the card.
    function wordsShown() {
        var out = []
        function walk(item) {
            if (!item.visible || item.opacity === 0) return
            if (item.text !== undefined && typeof item.text === "string" && item.font !== undefined && item.text !== "") {
                out.push(item.text)
            }
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(card)
        return out
    }
    // The controls a person can reach, shown now: what Tab stops at.
    function controls() {
        var out = []
        function walk(item) {
            if (!item.visible || item.opacity === 0) return
            if (item.activeFocusOnTab === true && item.width > 0 && item.height > 0) out.push(item)
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(card)
        return out
    }
    function rectIn(item, within) {
        var p = item.mapToItem(within, 0, 0)
        return { x: p.x, y: p.y, w: item.width, h: item.height }
    }
    function overlaps(a, b) {
        return a.x < b.x + b.w - 0.5 && b.x < a.x + a.w - 0.5 && a.y < b.y + b.h - 0.5 && b.y < a.y + a.h - 0.5
    }
    function isInside(item, ancestor) {
        for (var at = item; at !== null; at = at.parent) {
            if (at === ancestor) return true
        }
        return false
    }
    // The card inside the window; no two controls on top of each other; each control inside the
    // card, and inside the visible middle once the middle is scrolled to it.
    function checkLayout(what) {
        var W = host.width, H = host.height
        verify(card.x >= 0 && card.y >= 0, what + ": the card starts inside the window")
        verify(card.x + card.width <= W + 0.5, what + ": the card ends inside the window, across")
        verify(card.y + card.height <= H + 0.5, what + ": the card ends inside the window, down")
        if (card.overflow) {
            verify(card.middle.contentHeight > card.middle.height, what + ": a cut middle scrolls")
        } else {
            compare(card.middle.contentHeight, card.middle.height, what + ": the middle is whole")
        }
        var all = controls()
        verify(all.length >= 3, what + ": controls found")
        for (var i = 0; i < all.length; ++i) {
            var r = rectIn(all[i], card)
            verify(r.x >= 0 && r.x + r.w <= card.width + 0.5, what + ": " + all[i] + " across inside the card")
            for (var j = i + 1; j < all.length; ++j) {
                if (isInside(all[i], all[j]) || isInside(all[j], all[i])) continue
                verify(!overlaps(r, rectIn(all[j], card)),
                       what + ": " + all[i] + " is not under " + all[j])
            }
            if (isInside(all[i], card.middle)) {
                card.reveal(all[i])
                var v = rectIn(all[i], card.middle)
                verify(v.y >= -0.5 && v.y + v.h <= card.middle.height + 0.5,
                       what + ": " + all[i] + " can be seen whole in the middle (" + v.y + ", " + v.h + ")")
                var top = rectIn(all[i], card).y
                verify(top >= card.middle.y - 0.5, what + ": " + all[i] + " is not under the line of welcome")
            }
        }
        card.middle.contentY = 0
    }

    // A press on a control in the middle, scrolled into sight first.
    function press(item) {
        card.reveal(item)
        waitForRendering(card)
        mouseClick(item)
    }

    // ---- the names ----

    function test_every_name_of_the_three_faces() {
        make()
        ;["welcomeLine", "welcomeLockup", "welcomeMiddle", "connectAccountEmail",
          "connectAccountPassword", "connectSignIn", "welcomeForgot", "welcomeCreate",
          "welcomeDifferent", "welcomeShowPassword", "welcomeProblem", "welcomeNotice",
          "welcomeBack"].forEach(function(name) { named(name) })
        compare(card.objectName, "welcomeCard")
        compare(card.liveFace.objectName, "signInFace")
        verify(!shown("welcomeBack"), "no Back on the sign-in face")
        mouseClick(named("welcomeCreate"))
        settle()
        compare(card.liveFace.objectName, "createFace")
        ;["createEmail", "createPassword", "createSubmit", "createAlready", "welcomeBack",
          "welcomeShowPassword"].forEach(function(name) { verify(shown(name), name) })
        mouseClick(named("welcomeBack"))
        settle()
        mouseClick(named("welcomeForgot"))
        settle()
        compare(card.liveFace.objectName, "passwordFace")
        ;["resetEmail", "resetContinue", "resetHaveCode", "welcomeBack"].forEach(function(name) { verify(shown(name), name) })
        verify(!shown("resetCode") && !shown("resetNewPassword") && !shown("resetSave"))
        mouseClick(named("resetHaveCode"))
        settle()
        ;["resetCode", "resetNewPassword", "resetSave"].forEach(function(name) { verify(shown(name), name) })
    }

    // ---- what the store says, and nothing else ----

    function test_the_sign_in_face_shows_the_store() {
        make()
        compare(named("welcomeLine").text, store.line)
        compare(store.line, "Welcome back. Sign in to the server at 192.0.2.10.")
        compare(inputOf(named("connectAccountEmail")).text, sam)
        compare(inputOf(named("connectAccountPassword")).text, "")
        compare(named("connectSignIn").text, store.buttonWords)
        compare(named("connectAccountEmail").label, words.emailLabel)
        compare(named("connectAccountPassword").label, words.passwordLabel)
        compare(named("welcomeForgot").text, words.forgot)
        compare(named("welcomeCreate").text, words.createLink)
        compare(named("welcomeDifferent").text, words.differentServer)
        verify(!shown("welcomeEmailError") && !shown("welcomePasswordError"))
        verify(!shown("welcomeProblem") && !shown("welcomeNotice"))
    }

    function test_a_refusal_under_password_and_nowhere_else() {
        make()
        mouseClick(named("connectAccountPassword"))
        type("lantern5")
        mouseClick(named("connectSignIn"))
        verify(client.wrongPassword(pressOut("signIn")))
        settle()
        verify(shown("welcomePasswordError"))
        compare(named("welcomePasswordError").text, words.wrongPassword)
        verify(!shown("welcomeEmailError"), "Email is not marked")
        compare(named("connectAccountEmail").error, "")
        verify(!shown("welcomeProblem"))
        // the password keeps the keyboard, selected, not emptied
        var input = inputOf(named("connectAccountPassword"))
        tryVerify(function() { return input.activeFocus })
        compare(input.text.length, 8)
        compare(input.selectedText.length, 8)
    }

    function test_empty_fields_are_said_under_each_and_nothing_is_sent() {
        make({ baseUrl: home, email: "" })
        mouseClick(named("connectSignIn"))
        settle()
        compare(client.called("signIn"), 0)
        compare(named("welcomeEmailError").text, words.enterEmail)
        compare(named("welcomePasswordError").text, words.enterPassword)
        verify(shown("welcomeEmailError") && shown("welcomePasswordError"))
        tryVerify(function() { return focused("connectAccountEmail") }, 1000, "the first empty field takes the keyboard")
    }

    function test_the_problem_line_and_try_again() {
        make()
        mouseClick(named("connectAccountPassword"))
        type("lanterns")
        keyClick(Qt.Key_Return)
        verify(client.noAnswer(pressOut("signIn")))
        settle()
        verify(shown("welcomeProblem"))
        compare(named("welcomeProblem").text, store.problem)
        verify(store.problem !== "")
        verify(!shown("welcomeEmailError") && !shown("welcomePasswordError"), "it belongs to no field")
        compare(inputOf(named("connectAccountPassword")).text.length, 8, "the fields keep what was typed")
        var action = named("welcomeProblemAction")
        verify(shown("welcomeProblemAction"))
        compare(action.text, words.actionWords("tryAgain"))
        var spy = createTemporaryObject(spyMaker, testCase, { target: action, signalName: "clicked" })
        var before = client.called("signIn")
        mouseClick(action)
        compare(spy.count, 1)
        compare(client.called("signIn"), before + 1, "Try again sends once")
        settle()
        verify(!shown("welcomeProblem"))
    }
    Component { id: spyMaker; SignalSpy {} }

    function test_not_elixir_puts_use_a_different_server_under_the_words() {
        make()
        mouseClick(named("connectAccountPassword"))
        type("lanterns")
        mouseClick(named("connectSignIn"))
        verify(client.answerSignIn(pressOut("signIn"), { status: 404, page: "<html>Not found</html>" }))
        settle()
        compare(store.problemAction, "differentServer")
        compare(named("welcomeProblem").actionBelow, true)
        compare(named("welcomeProblemAction").text, words.differentServer)
        mouseClick(named("welcomeProblemAction"))
        compare(store.face, "server", "the server face is asked for")
    }

    function test_the_notice_by_its_kind_never_the_frame_s_text() {
        make(null, null, { notice: "Session expired: token rejected", noticeKind: "signedOut" })
        verify(shown("welcomeNotice"))
        compare(card.noticeWords, words.noticeWords("signedOut"))
        verify(wordsShown().indexOf(words.noticeWords("signedOut")) >= 0)
        verify(wordsShown().join(" ").indexOf("token") < 0, "the frame's text is never shown")
        tryVerify(function() { return focused("connectAccountPassword") }, 1000, "the email is filled: the keyboard waits in Password")
    }

    function test_a_kept_sign_in_while_the_server_is_off() {
        make({ baseUrl: home, email: sam, kept: [home] }, function() { client.restoreSession() })
        verify(shown("welcomeRestoring"), "a kept sign-in being brought back: the wait in place of the fields")
        verify(!shown("connectAccountEmail") && !shown("connectSignIn") && !shown("welcomeForgot"))
        verify(wordsShown().indexOf(store.restoringWords) >= 0)
        verify(client.restoreUnanswered())
        settle()
        verify(!shown("welcomeRestoring"))
        verify(shown("connectAccountEmail"))
        verify(shown("welcomeNotice"))
        compare(store.noticeShown, "keptUnanswered")
        verify(wordsShown().indexOf(store.noticeWords) >= 0, "the calm line")
        verify(!shown("welcomeProblem"), "not red")
    }

    function test_password_changed_with_its_mark() {
        make()
        mouseClick(named("welcomeForgot"))
        settle()
        mouseClick(named("resetContinue"))
        verify(client.answerResetStart(pressOut("resetStart"), {}))
        settle()
        tryVerify(function() { return focused("resetNewPassword") })
        type("quietfox")
        keyClick(Qt.Key_Return)
        verify(client.answerResetComplete(pressOut("resetComplete"), {}))
        settle()
        compare(card.liveFace.objectName, "signInFace")
        verify(shown("welcomeNotice"))
        verify(wordsShown().indexOf(words.passwordChanged) >= 0)
        compare(card.noticeIcon, "check")
        compare(inputOf(named("connectAccountEmail")).text, sam)
    }

    function test_busy_and_done_on_the_big_button() {
        make()
        mouseClick(named("connectAccountPassword"))
        type("lanterns")
        mouseClick(named("connectSignIn"))
        var button = named("connectSignIn")
        compare(button.busy, true)
        compare(button.text, words.buttonWords("signIn", "busy"))
        var email = named("connectAccountEmail"), password = named("connectAccountPassword")
        compare(email.readOnly, true)
        compare(password.readOnly, true)
        compare(email.opacity, 1, "read-only, not dimmed")
        compare(password.opacity, 1)
        compare(inputOf(password).text.length, 8, "the fields keep their words")
        ;["welcomeForgot", "welcomeCreate", "welcomeDifferent"].forEach(function(name) {
            compare(named(name).enabled, false, name + " waits")
        })
        keyClick(Qt.Key_Return)
        compare(client.called("signIn"), 1, "one at a time")
        verify(client.signInWorks(pressOut("signIn")))
        client.deliver()
        compare(button.done, true)
        compare(button.busy, false)
        compare(button.text, words.buttonWords("signIn", "done"))
        compare(named("welcomeForgot").enabled, false)
    }

    // ---- the keyboard ----

    function test_focus_goes_to_the_first_empty_field() {
        make({ baseUrl: home, email: "" })
        tryVerify(function() { return focused("connectAccountEmail") })
        cleanup()
        make()
        tryVerify(function() { return focused("connectAccountPassword") })
        mouseClick(named("welcomeCreate"))
        settle()
        tryVerify(function() { return focused("createPassword") })
    }

    function test_tab_goes_top_to_bottom() {
        make()
        inputOf(named("connectAccountEmail")).forceActiveFocus()
        var order = [inputOf(named("connectAccountEmail")), inputOf(named("connectAccountPassword")),
                     named("welcomeShowPassword"), named("connectSignIn"), named("welcomeForgot"),
                     named("welcomeCreate"), named("welcomeDifferent")]
        for (var i = 1; i < order.length; ++i) {
            keyClick(Qt.Key_Tab)
            verify(order[i].activeFocus, "Tab " + i + " reaches " + order[i].objectName)
            var a = rectIn(order[i - 1], card), b = rectIn(order[i], card)
            var ay = a.y + a.h / 2, by = b.y + b.h / 2
            verify(by > ay + 4 || (Math.abs(by - ay) <= 4 && b.x > a.x), "top to bottom, then left to right")
        }
        // the create face: Back first, then down the face
        mouseClick(named("welcomeCreate"))
        settle()
        named("welcomeBack").forceActiveFocus()
        var create = [named("welcomeBack"), inputOf(named("createEmail")), inputOf(named("createPassword")),
                      named("welcomeShowPassword"), named("createSubmit"), named("createAlready")]
        for (var j = 1; j < create.length; ++j) {
            keyClick(Qt.Key_Tab)
            verify(create[j].activeFocus, "create: Tab " + j)
        }
    }

    function test_enter_does_what_the_big_button_does_from_any_field() {
        make()
        mouseClick(named("connectAccountPassword"))
        type("lanterns")
        inputOf(named("connectAccountEmail")).forceActiveFocus()
        keyClick(Qt.Key_Return, Qt.ShiftModifier)
        compare(client.called("signIn"), 0, "Shift+Enter is left alone")
        keyClick(Qt.Key_Enter, Qt.KeypadModifier)
        compare(client.called("signIn"), 1, "Enter from Email")
        verify(client.wrongPassword(pressOut("signIn")))
        settle()
        tryVerify(function() { return focused("connectAccountPassword") })
        keyClick(Qt.Key_Return)
        compare(client.called("signIn"), 2, "Enter from Password")
        verify(client.noAnswer(pressOut("signIn")))
        settle()
        // the create face
        mouseClick(named("welcomeCreate"))
        settle()
        inputOf(named("createEmail")).forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(client.called("createAccount"), 1)
        verify(client.answerCreate(pressOut("createAccount"), { status: 0, error: "Connection refused" }))
        settle()
        // the new-password face
        keyClick(Qt.Key_Escape)
        settle()
        mouseClick(named("welcomeForgot"))
        settle()
        inputOf(named("resetEmail")).forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(client.called("askPasswordReset"), 1)
    }

    function test_escape_goes_back_where_there_is_a_back() {
        make()
        tryVerify(function() { return focused("connectAccountPassword") })
        keyClick(Qt.Key_Escape)
        compare(store.face, "signin", "nowhere to go from the sign-in face")
        mouseClick(named("welcomeCreate"))
        settle()
        tryVerify(function() { return focused("createPassword") })
        keyClick(Qt.Key_Escape)
        compare(store.face, "signin")
        settle()
        mouseClick(named("welcomeForgot"))
        settle()
        inputOf(named("resetEmail")).forceActiveFocus()
        keyClick(Qt.Key_Escape)
        compare(store.face, "signin")
        settle()
        // not while a press is out
        mouseClick(named("welcomeCreate"))
        settle()
        mouseClick(named("createPassword"))
        type("harbour77")
        mouseClick(named("createSubmit"))
        compare(store.busy, "create")
        keyClick(Qt.Key_Escape)
        compare(store.face, "create")
        verify(!named("welcomeBack").enabled)
    }

    function test_the_eye_shows_and_hides() {
        make()
        var field = named("connectAccountPassword")
        var input = inputOf(field)
        var eye = named("welcomeShowPassword")
        mouseClick(field)
        type("lanterns")
        compare(input.echoMode, TextInput.Password)
        compare(eye.label, words.showPassword)
        mouseClick(eye)
        compare(input.echoMode, TextInput.Normal)
        compare(eye.label, words.hidePassword)
        compare(input.text.length, 8)
        eye.forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(input.echoMode, TextInput.Password)
    }

    // ---- presses reach the store once; nothing typed reaches sessionManager ----

    function test_a_press_and_a_key_reach_the_store_once() {
        make()
        mouseClick(named("connectAccountPassword"))
        type("lanterns")
        var button = named("connectSignIn")
        var spy = createTemporaryObject(spyMaker, testCase, { target: button, signalName: "clicked" })
        mouseClick(button)
        compare(spy.count, 1)
        compare(client.called("signIn"), 1)
        verify(client.noAnswer(pressOut("signIn")))
        settle()
        button.forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(spy.count, 2)
        compare(client.called("signIn"), 2)
        verify(client.noAnswer(pressOut("signIn")))
        settle()
        // a link: one press, one change of face
        var faces = createTemporaryObject(spyMaker, testCase, { target: store, signalName: "faceChanged" })
        var create = named("welcomeCreate")
        var links = createTemporaryObject(spyMaker, testCase, { target: create, signalName: "clicked" })
        create.forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(links.count, 1)
        compare(faces.count, 1)
        compare(store.face, "create")
        settle()
        var already = named("createAlready")
        var back = createTemporaryObject(spyMaker, testCase, { target: already, signalName: "clicked" })
        mouseClick(already)
        compare(back.count, 1)
        compare(faces.count, 2)
        compare(store.face, "signin")
    }

    function test_nothing_typed_reaches_the_session() {
        make({ baseUrl: home, email: "" })
        tryVerify(function() { return focused("connectAccountEmail") })
        var saved = session.saved.length
        type("riley")
        compare(store.email, "riley")
        compare(session.saved.length, saved, "no key writes to sessionManager")
        compare(String(session.email), "")
        keyClick(Qt.Key_Tab)
        type("secret99")
        compare(store.password.length, 8)
        compare(session.saved.length, saved)
        mouseClick(named("welcomeCreate"))
        settle()
        compare(inputOf(named("createEmail")).text, "riley", "the next face starts from what was typed")
        inputOf(named("createEmail")).forceActiveFocus()
        type("x")
        compare(session.saved.length, saved)
        keyClick(Qt.Key_Escape)
        settle()
        mouseClick(named("welcomeForgot"))
        settle()
        inputOf(named("resetEmail")).forceActiveFocus()
        type("y")
        mouseClick(named("resetHaveCode"))
        settle()
        inputOf(named("resetCode")).forceActiveFocus()
        type("abc")
        compare(session.saved.length, saved)
        compare(session.calls.length, 0)
    }

    function test_the_page_leaving_empties_the_password() {
        make()
        mouseClick(named("connectAccountPassword"))
        type("lanterns")
        store.leave()
        compare(inputOf(named("connectAccountPassword")).text, "")
    }

    // ---- the create face and the new-password face ----

    function test_create_a_taken_email_with_sign_in_instead() {
        make()
        mouseClick(named("welcomeCreate"))
        settle()
        compare(named("welcomeLine").text, store.line)
        compare(named("createPassword").helper, words.atLeast8)
        verify(shown("createPassword") && wordsShown().indexOf(words.atLeast8) >= 0)
        mouseClick(named("createPassword"))
        type("kite")
        mouseClick(named("createSubmit"))
        compare(client.called("createAccount"), 0, "a short password is caught before sending")
        compare(named("welcomePasswordError").text, words.tooShort)
        type("harbour7")
        compare(named("createPassword").error, "", "typing clears it")
        mouseClick(named("createSubmit"))
        compare(named("createSubmit").busy, true)
        verify(client.answerCreate(pressOut("createAccount"), { status: 409, code: "conflict", message: "email already registered" }))
        settle()
        compare(named("welcomeEmailError").text, words.emailTaken)
        verify(!shown("welcomePasswordError"))
        verify(shown("createSignInInstead"))
        compare(named("createSignInInstead").text, words.actionWords("signInInstead"))
        mouseClick(named("createSignInInstead"))
        compare(store.face, "signin")
    }

    function test_new_password_in_two_steps_with_the_code_out_of_sight() {
        make()
        mouseClick(named("welcomeForgot"))
        settle()
        compare(named("welcomeLine").text, words.newPasswordTitle)
        compare(named("resetContinue").text, store.buttonWords)
        mouseClick(named("resetContinue"))
        compare(named("resetContinue").busy, true)
        compare(named("resetEmail").readOnly, true)
        verify(client.answerResetStart(pressOut("resetStart"), {}))
        settle()
        verify(shown("resetNewPassword") && shown("resetSave"))
        verify(!shown("resetCode"), "the kept code is not shown")
        verify(store.resetCodeNotForShowing !== "")
        verify(wordsShown().join(" ").indexOf(store.resetCodeNotForShowing) < 0)
        compare(named("resetEmail").readOnly, true, "the email can no longer be changed")
        compare(named("resetNewPassword").helper, words.atLeast8)
        tryVerify(function() { return focused("resetNewPassword") })
        type("short")
        keyClick(Qt.Key_Return)
        compare(client.called("finishPasswordReset"), 0)
        compare(named("resetNewPasswordError").text, words.tooShort)
        verify(!shown("welcomeEmailError"))
        // a code typed by hand
        mouseClick(named("resetHaveCode"))
        settle()
        tryVerify(function() { return focused("resetCode") })
        compare(inputOf(named("resetCode")).text, "")
        type("abc")
        inputOf(named("resetNewPassword")).forceActiveFocus()
        type("quietfox")
        mouseClick(named("resetSave"))
        verify(client.answerResetComplete(pressOut("resetComplete"), { status: 400, code: "bad_request", message: "invalid token" }))
        settle()
        compare(named("resetCodeError").text, words.resetFailed)
        verify(!shown("resetNewPasswordError"))
    }

    // ---- what stays in place, and the sizes ----

    function test_the_drop_the_word_and_the_line_stay_in_place() {
        make()
        var lockup = named("welcomeLockup"), line = named("welcomeLine")
        var at = rectIn(lockup, card), lineAt = rectIn(line, card)
        mouseClick(named("welcomeCreate"))
        tryVerify(function() { return card.changing })
        compare(rectIn(lockup, card).y, at.y, "during the change")
        settle()
        compare(rectIn(lockup, card).y, at.y)
        compare(rectIn(lockup, card).x, at.x)
        compare(rectIn(line, card).y, lineAt.y)
        keyClick(Qt.Key_Escape)
        settle()
        mouseClick(named("welcomeForgot"))
        settle()
        compare(rectIn(lockup, card).y, at.y)
        compare(rectIn(line, card).y, lineAt.y)
        // a window too short: the middle scrolls, the head does not move
        resize(800, 360)
        settle()
        verify(card.overflow)
        var cut = rectIn(lockup, card), lineCut = rectIn(line, card)
        card.middle.contentY = card.middle.contentHeight - card.middle.height
        waitForRendering(card)
        compare(rectIn(lockup, card).y, cut.y)
        compare(rectIn(line, card).y, lineCut.y)
        verify(shown("welcomeScrollBar"))
    }

    function test_the_card_grows_and_changes_its_face_softly() {
        make()
        var before = card.height
        mouseClick(named("welcomeCreate"))
        verify(card.changing, "the faces cross-fade")
        verify(card.middle.contentItem.children.length >= 2)
        settle()
        verify(card.height !== before, "the create face has its own height")
        compare(card.height, card.targetHeight)
    }

    function test_it_fits_or_scrolls_at_1000_by_720_and_800_by_600_data() {
        return [ { tag: "1000x720", w: 1000, h: 720 }, { tag: "800x600", w: 800, h: 600 },
                 { tag: "800x480", w: 800, h: 480 }, { tag: "440x600", w: 440, h: 600 } ]
    }
    function test_it_fits_or_scrolls_at_1000_by_720_and_800_by_600(data) {
        resize(data.w, data.h)
        make()
        compare(card.width, data.w >= 468 ? 420 : data.w - 32)
        checkLayout(data.tag + " sign in")
        // a refusal, a problem and the notice
        press(named("connectAccountPassword"))
        type("lanterns")
        press(named("connectSignIn"))
        verify(client.wrongPassword(pressOut("signIn")))
        settle()
        checkLayout(data.tag + " refused")
        inputOf(named("connectAccountPassword")).forceActiveFocus()
        keyClick(Qt.Key_Return)
        verify(client.answerSignIn(pressOut("signIn"), { status: 404, page: "<html></html>" }))
        settle()
        checkLayout(data.tag + " not Elixir")
        // create, with both errors
        press(named("welcomeCreate"))
        settle()
        store.typeEmail("")
        store.typePassword("")
        press(named("createSubmit"))
        settle()
        checkLayout(data.tag + " create")
        // a new password, step two with the code
        keyClick(Qt.Key_Escape)
        settle()
        store.typeEmail(sam)
        press(named("welcomeForgot"))
        settle()
        press(named("resetHaveCode"))
        settle()
        press(named("resetSave"))
        settle()
        checkLayout(data.tag + " new password")
    }

    // ---- the cut middle: its edges, its fades, what Tab and a wish bring into sight ----

    // The part of the middle a person sees clearly: under the top fade when it shows, above the
    // bottom fade when it shows.
    function clearBand() {
        var mid = card.middle
        var top = named("welcomeFadeTop"), bottom = named("welcomeFadeBottom")
        return { from: shown("welcomeFadeTop") ? top.y + top.height : mid.y,
                 to: shown("welcomeFadeBottom") ? bottom.y : mid.y + mid.height }
    }
    function clearOfFades(item, what) {
        var r = rectIn(item, card), band = clearBand()
        verify(r.y >= band.from - 0.5 && r.y + r.h <= band.to + 0.5,
               what + ": " + item + " wholly in sight, clear of the fades (" + r.y + ".." + (r.y + r.h)
               + " in " + band.from + ".." + band.to + ")")
    }
    // Every control cut by an edge of the middle has that edge's fade over it.
    function noHardEdge(what) {
        var mid = card.middle
        var all = controls()
        for (var i = 0; i < all.length; ++i) {
            if (!isInside(all[i], mid)) continue
            var r = rectIn(all[i], card)
            if (r.y < mid.y - 0.5 && r.y + r.h > mid.y + 0.5) {
                verify(shown("welcomeFadeTop"), what + ": " + all[i] + " cut at the top under the fade")
                verify(r.y + r.h <= mid.y + named("welcomeFadeTop").height + 0.5, what + ": " + all[i] + " cut within the fade")
            }
            var end = mid.y + mid.height
            if (r.y < end - 0.5 && r.y + r.h > end + 0.5) {
                verify(shown("welcomeFadeBottom"), what + ": " + all[i] + " cut at the bottom under the fade")
                verify(r.y >= end - named("welcomeFadeBottom").height - 0.5, what + ": " + all[i] + " cut within the fade")
            }
        }
    }

    function test_a_cut_middle_ends_22_above_the_border_with_a_fade_at_each_cut_edge() {
        resize(800, 420)
        make()
        verify(card.overflow, "the middle is cut")
        var mid = card.middle
        compare(mid.y + mid.height, card.height - 22, "the 22 under the middle is not part of what scrolls")
        var top = named("welcomeFadeTop"), bottom = named("welcomeFadeBottom")
        compare(top.y, mid.y)
        compare(bottom.y + bottom.height, mid.y + mid.height)
        verify(top.height >= 12 && top.height <= 20 && bottom.height === top.height, "about 16 high")
        compare(mid.contentY, 0)
        verify(!shown("welcomeFadeTop"), "nothing above: no fade at the top")
        verify(shown("welcomeFadeBottom"), "more below: a fade at the bottom")
        noHardEdge("at the top")
        mid.contentY = Math.round((mid.contentHeight - mid.height) / 2)
        waitForRendering(card)
        verify(shown("welcomeFadeTop") && shown("welcomeFadeBottom"), "half way: both")
        noHardEdge("half way")
        mid.contentY = mid.contentHeight - mid.height
        waitForRendering(card)
        verify(shown("welcomeFadeTop") && !shown("welcomeFadeBottom"), "at the end: only the top")
        var last = rectIn(named("welcomeDifferent"), card)
        verify(last.y + last.h <= mid.y + mid.height + 0.5, "the last link wholly in sight")
        verify(card.height - (last.y + last.h) >= 22 - 0.5, "with the 22 under it")
        // the fades take no presses: the big button, its middle under the bottom fade, is pressed
        var button = named("connectSignIn")
        var at = button.mapToItem(mid.contentItem, 0, 0).y + button.height / 2
        mid.contentY = Math.max(0, Math.min(mid.contentHeight - mid.height, at - (mid.height - 6)))
        waitForRendering(card)
        verify(shown("welcomeFadeBottom"))
        var point = bottom.mapToItem(button, bottom.width / 2, bottom.height - 6)
        verify(point.y >= 0 && point.y <= button.height && point.x >= 0 && point.x <= button.width,
               "the point pressed is on the button and under the fade")
        var spy = createTemporaryObject(spyMaker, testCase, { target: button, signalName: "clicked" })
        mouseClick(bottom, bottom.width / 2, bottom.height - 6)
        compare(spy.count, 1, "the press went through the fade to the button")
    }

    function test_tab_brings_each_control_wholly_into_sight_in_a_cut_middle() {
        resize(800, 420)
        make({ baseUrl: home, email: "" })
        verify(card.overflow)
        inputOf(named("connectAccountEmail")).forceActiveFocus()
        var order = [inputOf(named("connectAccountEmail")), inputOf(named("connectAccountPassword")),
                     named("welcomeShowPassword"), named("connectSignIn"), named("welcomeForgot"),
                     named("welcomeCreate"), named("welcomeDifferent")]
        for (var i = 1; i < order.length; ++i) {
            keyClick(Qt.Key_Tab)
            verify(order[i].activeFocus, "Tab " + i)
            waitForRendering(card)
            clearOfFades(order[i], "Tab " + i)
        }
        verify(card.middle.contentY > 0, "it scrolled")
        for (var j = order.length - 2; j >= 0; --j) {
            keyClick(Qt.Key_Backtab)
            verify(order[j].activeFocus, "Shift+Tab " + j)
            waitForRendering(card)
            clearOfFades(order[j], "Shift+Tab " + j)
        }
    }

    function test_more_options_come_wholly_into_sight_with_no_sliver_above_data() {
        return [ { tag: "800 by 600, the options taller than the middle", w: 800, h: 600, rows: 0 },
                 { tag: "1000 by 900, the options shorter than the middle", w: 1000, h: 900, rows: 3 } ]
    }
    function test_more_options_come_wholly_into_sight_with_no_sliver_above(data) {
        resize(data.w, data.h)
        make()
        press(named("welcomeDifferent"))
        settle()
        for (var n = 0; n < data.rows; ++n) {
            discovery.found("Server " + (n + 1), "192.0.2." + (30 + n), 44301)
        }
        settle()
        press(named("serverMore"))
        var scroll = named("welcomeScroll"), drop = named("welcomeWishDrop")
        tryVerify(function() { return named("serverMore") && findChild(card, "serverReach") !== null }, 3000, "the options are built")
        tryVerify(function() { return card.overflow && card.height === card.targetHeight && !scroll.running && card.middle.contentY > 0 },
                  3000, "the card at its height and the scroll over")
        drop.triggered()          // the wish is over: what shows now stays
        waitForRendering(card)
        verify(!scroll.running)
        verify(card.middle.contentY > 0)
        clearOfFades(named("serverMore"), "the button that opened them")
        clearOfFades(named("serverReach"), "how to reach the server")
        var section = named("serverMore").parent
        var fitsWhole = section.height + 2 * named("welcomeFadeTop").height <= card.middle.height
        compare(fitsWhole, data.rows > 0, "the options are " + (data.rows > 0 ? "shorter" : "taller") + " than the middle")
        if (fitsWhole) {
            clearOfFades(named("onlineCreate"), "the options fit: their last control too")
        }
        noHardEdge("after More options")
    }

    // ---- a short room ----

    // The room the page gives the card in an 800 by 600 window on a Mac: the window less the 32
    // under its own buttons. There the card may come within 12 of its room's edges.
    function test_a_short_room_takes_the_smaller_drop_and_the_faces_fit() {
        resize(800, 568)
        make(null, null, { notice: "Session expired. Please sign in again.", noticeKind: "signedOut" })
        var lockup = named("welcomeLockup")
        compare(lockup.size, 64)
        compare(rectIn(lockup, card).y, 28)
        compare(card.edgeGap, 12)
        compare(card.maxHeight, 544)
        function fits(what) {
            settle()
            verify(!card.overflow, what + " fits 800 by 600 (" + (card.headHeight + card.middleHeight) + " in " + card.maxHeight + ")")
            verify(card.y >= card.edgeGap && card.y + card.height <= 568 - card.edgeGap, what + ": within 12 of neither edge")
            checkLayout(what)
        }
        verify(shown("welcomeNotice"), "the calm note of a sign-out shows")
        fits("sign in, with the calm note")
        press(named("connectAccountPassword"))
        type("lanterns")
        keyClick(Qt.Key_Return)
        verify(client.wrongPassword(pressOut("signIn")))
        fits("sign in, a line under Password")
        press(named("welcomeCreate"))
        fits("create")
        press(named("createPassword"))
        named("createPassword").selectAll()
        type("kite")
        press(named("createSubmit"))
        compare(client.called("createAccount"), 0)
        compare(named("welcomePasswordError").text, words.tooShort)
        fits("create, a line under Password")
        keyClick(Qt.Key_Escape)
        settle()
        press(named("welcomeForgot"))
        fits("new password, step one")
        press(named("resetContinue"))
        verify(client.answerResetStart(pressOut("resetStart"), {}))
        fits("new password, step two")
        verify(!shown("resetCode"))
        tryVerify(function() { return focused("resetNewPassword") })
        type("short")
        keyClick(Qt.Key_Return)
        compare(named("resetNewPasswordError").text, words.tooShort)
        fits("new password, step two, a line under New password")
        // A reset started without a code, and the first account's set-up code asked for.
        keyClick(Qt.Key_Escape)
        settle()
        press(named("welcomeForgot"))
        settle()
        press(named("resetContinue"))
        verify(client.answerResetStart(pressOut("resetStart"), { json: { status: "accepted" } }))
        fits("reset code asked")
        verify(shown("resetCode") && shown("resetNewPassword") && shown("resetSave"))
        keyClick(Qt.Key_Escape)
        settle()
        press(named("welcomeCreate"))
        settle()
        press(named("createPassword"))
        named("createPassword").selectAll()
        type("harbour77")
        keyClick(Qt.Key_Return)
        verify(client.answerCreate(pressOut("createAccount"), { status: 403, code: "setup_code_required", message: "a set-up code is required" }))
        fits("set-up code asked")
        verify(shown("createSetupCode"))
        tryVerify(function() { return focused("createSetupCode") })
        type("ABCD-EFGH-JKMN")
        keyClick(Qt.Key_Return)
        verify(client.answerCreate(pressOut("createAccount"), { status: 403, code: "setup_code_wrong", message: "wrong set-up code" }))
        fits("set-up code asked, then wrong")
        verify(shown("createSetupCodeError") && shown("createSubmit") && shown("welcomeBack"))
        // a taller room: the drop at 84, 38 from the top, 24 kept from the edges
        resize(1000, 720)
        settle()
        compare(lockup.size, 84)
        compare(rectIn(lockup, card).y, 38)
        compare(card.edgeGap, 24)
        compare(card.maxHeight, 720 - 48)
    }

    // ---- the wait for a kept sign-in ----

    function test_the_wait_wraps_a_long_name_inside_the_card() {
        var longName = "The Very Long Named Media Server In The Upstairs Back Office"
        compare(longName.length, 60)
        make({ baseUrl: home, email: sam, kept: [home] }, function() { client.restoreSession() })
        var checks = client.outstanding("check")
        verify(checks.length > 0, "the server's name is asked for")
        verify(client.checkFindsElixir(checks[checks.length - 1], longName))
        settle()
        verify(store.restoringWords.indexOf(longName) >= 0, "the name is in the words")
        var wait = named("welcomeRestoring"), words = named("welcomeRestoringWords"), spin = named("welcomeRestoringSpinner")
        verify(shown("welcomeRestoring"))
        compare(words.text, store.restoringWords)
        verify(words.lineCount >= 2, "the words wrap")
        verify(!words.truncated)
        compare(words.horizontalAlignment, Text.AlignHCenter)
        var w = rectIn(words, card), s = rectIn(spin, card)
        verify(w.x >= card.pad - 0.5 && w.x + w.w <= card.width - card.pad + 0.5, "inside the card's inner width")
        verify(s.x >= card.pad - 0.5 && s.x + s.w <= w.x + 0.5, "the spinner beside them, inside")
        verify(Math.abs((s.x + w.x + w.w) / 2 - card.width / 2) <= 1, "centred")
        var inWait = rectIn(words, wait)
        verify(inWait.y >= -0.5 && inWait.y + inWait.h <= wait.height + 0.5, "the wait holds its words")
        verify(card.y + card.height <= host.height + 0.5)
    }

    function test_the_wait_takes_the_keyboard_and_is_an_alert() {
        make({ baseUrl: home, email: sam, kept: [home] }, function() { client.restoreSession() })
        var wait = named("welcomeRestoring")
        verify(shown("welcomeRestoring"))
        compare(wait.Accessible.role, Accessible.AlertMessage)
        compare(wait.Accessible.name, store.restoringWords)
        verify(store.restoringWords !== "")
        tryVerify(function() { return wait.activeFocus }, 1000, "the wait takes the keyboard")
        waitForRendering(card)
        verify(wait.activeFocus, "and keeps it")
        compare(testWindow.activeFocusItem, wait)
        verify(client.restoreUnanswered())
        settle()
        tryVerify(function() { return focused("connectAccountPassword") }, 1000, "the face that shows takes the keyboard, as faces do")
    }

    // ---- what a screen reader hears ----

    function alertsSaying(words) {
        var n = 0
        function walk(item) {
            if (!item.visible || item.opacity === 0) return
            if (item.Accessible.role === Accessible.AlertMessage && String(item.Accessible.name) === words) n += 1
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(card)
        return n
    }
    function test_the_calm_note_is_one_alert() {
        make(null, null, { noticeKind: "signedOut" })
        verify(card.noticeWords !== "")
        compare(alertsSaying(card.noticeWords), 1, "the signed-out note")
        cleanup()
        make({ baseUrl: home, email: sam, kept: [home] }, function() { client.restoreSession() })
        verify(client.restoreUnanswered())
        settle()
        compare(store.noticeShown, "keptUnanswered")
        compare(alertsSaying(card.noticeWords), 1, "the calm wait for the server")
    }

    function test_a_refusal_is_said_with_its_field() {
        make()
        press(named("connectAccountPassword"))
        type("lanterns")
        keyClick(Qt.Key_Return)
        verify(client.wrongPassword(pressOut("signIn")))
        settle()
        var input = inputOf(named("connectAccountPassword"))
        tryVerify(function() { return input.activeFocus })
        compare(input.Accessible.name, words.passwordLabel)
        compare(input.Accessible.description, words.wrongPassword)
        press(named("welcomeCreate"))
        settle()
        compare(inputOf(named("createPassword")).Accessible.description, words.atLeast8, "the helper, while nothing is wrong")
    }

    function test_selected_words_are_the_soft_blue_on_every_face() {
        var a = Glasshouse.Tokens.accent
        function soft(what) {
            var n = 0
            function walk(item) {
                if (item.cursorPosition !== undefined && item.echoMode !== undefined && item.selectionColor !== undefined) {
                    var c = item.selectionColor, t = item.selectedTextColor, tt = Glasshouse.Tokens.text
                    verify(Math.abs(c.r - a.r) < 0.01 && Math.abs(c.g - a.g) < 0.01 && Math.abs(c.b - a.b) < 0.01
                           && Math.abs(c.a - 0.38) < 0.01, what + ": a soft selection")
                    verify(Math.abs(t.r - tt.r) < 0.01 && Math.abs(t.a - tt.a) < 0.01, what + ": the words keep their colour")
                    n += 1
                }
                for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
            }
            walk(card.liveFace)
            verify(n >= 1, what + ": fields found")
        }
        make()
        soft("sign in")
        press(named("welcomeCreate"))
        settle()
        soft("create")
        keyClick(Qt.Key_Escape)
        settle()
        press(named("welcomeForgot"))
        settle()
        press(named("resetHaveCode"))
        settle()
        soft("new password")
    }

    // ---- nothing stale in a field ----

    function test_a_refused_kept_code_leaves_nothing_stale() {
        make()
        press(named("welcomeForgot"))
        settle()
        press(named("resetContinue"))
        verify(client.answerResetStart(pressOut("resetStart"), {}))
        settle()
        tryVerify(function() { return focused("resetNewPassword") })
        type("quietfox")
        keyClick(Qt.Key_Return)
        verify(client.answerResetComplete(pressOut("resetComplete"), { status: 400, code: "bad_request", message: "invalid token" }))
        settle()
        compare(store.resetStep, 1, "back to step one")
        verify(!shown("resetNewPassword"))
        compare(inputOf(named("resetNewPassword")).text, "", "the hidden field holds nothing")
        compare(inputOf(named("resetCode")).text, "")
        var at = testWindow.activeFocusItem
        verify(at !== null, "the keyboard is somewhere")
        for (var up = at; up !== null && up !== card; up = up.parent) {
            verify(up.visible && up.opacity > 0, "the keyboard is on a control that shows: " + at)
        }
        // asked again: step two starts empty
        press(named("resetContinue"))
        verify(client.answerResetStart(pressOut("resetStart"), {}))
        settle()
        verify(shown("resetNewPassword"))
        compare(inputOf(named("resetNewPassword")).text, "")
        compare(store.newPassword, "")
    }

    // The face's own half: whatever the store sends, a step that goes out of sight keeps nothing the
    // store no longer holds, and does not keep the keyboard.
    function test_a_step_out_of_sight_keeps_nothing_and_not_the_keyboard() {
        make()
        press(named("welcomeForgot"))
        settle()
        press(named("resetContinue"))
        verify(client.answerResetStart(pressOut("resetStart"), {}))
        settle()
        tryVerify(function() { return focused("resetNewPassword") })
        type("quietfox")
        compare(store.newPassword.length, 8)
        store.resetStep = 1            // the store goes back to step one and empties what it held,
        store.newPassword = ""         // in that order, and says nothing else
        verify(!shown("resetNewPassword"))
        compare(inputOf(named("resetNewPassword")).text, "", "the hidden field holds nothing")
        verify(focused("resetEmail"), "the keyboard is in Email, which shows")
    }

    function test_fields_cleared_empties_every_secret_field() {
        make()
        press(named("connectAccountPassword"))
        type("lanterns")
        store.fieldsCleared()
        compare(inputOf(named("connectAccountPassword")).text, "", "sign in")
        press(named("welcomeCreate"))
        settle()
        press(named("createPassword"))
        type("harbour77")
        store.fieldsCleared()
        compare(inputOf(named("createPassword")).text, "", "create")
        keyClick(Qt.Key_Escape)
        settle()
        press(named("welcomeForgot"))
        settle()
        press(named("resetHaveCode"))
        settle()
        press(named("resetCode"))
        type("abc")
        press(named("resetNewPassword"))
        type("quietfox")
        store.fieldsCleared()
        compare(inputOf(named("resetCode")).text, "", "the code")
        compare(inputOf(named("resetNewPassword")).text, "", "the new password")
    }

    // ---- the keyboard on the new-password face, and the problem line's link ----

    function tabsThrough(order, what) {
        order[0].forceActiveFocus()
        verify(order[0].activeFocus, what + ": the start")
        for (var i = 1; i < order.length; ++i) {
            keyClick(Qt.Key_Tab)
            verify(order[i].activeFocus, what + ": Tab " + i + " reaches " + (order[i].objectName || order[i]))
        }
        for (var j = order.length - 2; j >= 0; --j) {
            keyClick(Qt.Key_Backtab)
            verify(order[j].activeFocus, what + ": Shift+Tab back to " + (order[j].objectName || order[j]))
        }
    }
    function test_tab_and_shift_tab_on_the_new_password_face() {
        make()
        press(named("welcomeForgot"))
        settle()
        tabsThrough([named("welcomeBack"), inputOf(named("resetEmail")), named("resetContinue"), named("resetHaveCode")], "step one")
        press(named("resetContinue"))
        verify(client.answerResetStart(pressOut("resetStart"), {}))
        settle()
        tabsThrough([named("welcomeBack"), inputOf(named("resetEmail")), inputOf(named("resetNewPassword")),
                     named("welcomeShowPassword"), named("resetSave"), named("resetHaveCode")], "step two")
        press(named("resetHaveCode"))
        settle()
        tabsThrough([named("welcomeBack"), inputOf(named("resetEmail")), inputOf(named("resetCode")),
                     inputOf(named("resetNewPassword")), named("welcomeShowPassword"), named("resetSave")], "with the code")
    }

    function test_the_problem_line_s_link_is_in_the_tab_order_and_the_keyboard_stays() {
        make()
        press(named("connectAccountPassword"))
        type("lanterns")
        keyClick(Qt.Key_Return)
        verify(client.noAnswer(pressOut("signIn")))
        settle()
        verify(shown("welcomeProblemAction"))
        tryVerify(function() { return focused("connectAccountPassword") }, 1000, "the keyboard stays in the field it was in")
        tabsThrough([named("welcomeProblemAction"), inputOf(named("connectAccountEmail")), inputOf(named("connectAccountPassword"))],
                    "the link, then the fields")
    }

    function test_every_control_of_the_three_faces_has_its_name() {
        make()
        function said(name, expected) {
            compare(String(named(name).Accessible.name), expected, name)
        }
        function fieldSaid(name, expected) {
            compare(String(inputOf(named(name)).Accessible.name), expected, name)
        }
        fieldSaid("connectAccountEmail", words.emailLabel)
        fieldSaid("connectAccountPassword", words.passwordLabel)
        said("welcomeShowPassword", words.showPassword)
        said("connectSignIn", store.buttonWords)
        said("welcomeForgot", words.forgot)
        said("welcomeCreate", words.createLink)
        said("welcomeDifferent", words.differentServer)
        press(named("welcomeCreate"))
        settle()
        said("welcomeBack", words.back)
        fieldSaid("createEmail", words.emailLabel)
        fieldSaid("createPassword", words.passwordLabel)
        said("welcomeShowPassword", words.showPassword)
        said("createSubmit", store.buttonWords)
        said("createAlready", words.alreadyHave)
        keyClick(Qt.Key_Escape)
        settle()
        press(named("welcomeForgot"))
        settle()
        said("welcomeBack", words.back)
        fieldSaid("resetEmail", words.emailLabel)
        said("resetContinue", store.buttonWords)
        said("resetHaveCode", words.haveCode)
        press(named("resetHaveCode"))
        settle()
        fieldSaid("resetCode", words.codeLabel)
        fieldSaid("resetNewPassword", words.newPasswordLabel)
        said("welcomeShowPassword", words.showPassword)
        said("resetSave", store.buttonWords)
        ;["connectSignIn", "welcomeBack", "resetSave"].forEach(function(name) {
            if (findChild(card, name) !== null) verify(String(named(name).Accessible.name) !== "", name)
        })
    }

    // ---- a press dragged off and released does nothing ----

    function dragOff(item) {
        mousePress(item, item.width / 2, item.height / 2)
        mouseMove(item, item.width / 2, item.height + 40, -1, Qt.LeftButton)
        mouseMove(item, item.width + 60, item.height + 60, -1, Qt.LeftButton)
        mouseRelease(item, item.width + 60, item.height + 60, Qt.LeftButton)
    }
    function test_a_press_dragged_off_and_released_does_nothing() {
        make()
        press(named("connectAccountPassword"))
        type("lanterns")
        var big = named("connectSignIn"), link = named("welcomeForgot"), eye = named("welcomeShowPassword")
        var spies = [big, link, eye].map(function(item) {
            return createTemporaryObject(spyMaker, testCase, { target: item, signalName: "clicked" })
        })
        dragOff(big)
        compare(client.called("signIn"), 0, "the big button sent nothing")
        compare(store.busy, "")
        dragOff(link)
        compare(store.face, "signin", "the quiet link changed nothing")
        dragOff(eye)
        compare(inputOf(named("connectAccountPassword")).echoMode, TextInput.Password, "the eye showed nothing")
        spies.forEach(function(spy) { compare(spy.count, 0) })
        // and a press that stays does what it says
        mouseClick(eye)
        compare(inputOf(named("connectAccountPassword")).echoMode, TextInput.Normal)
    }

    // ---- read-only while busy, on the other two faces ----

    function test_the_create_and_new_password_faces_are_read_only_while_busy() {
        make()
        press(named("welcomeCreate"))
        settle()
        press(named("createPassword"))
        type("harbour77")
        press(named("createSubmit"))
        compare(store.busy, "create")
        ;["createEmail", "createPassword"].forEach(function(name) {
            compare(named(name).readOnly, true, name + " read-only")
            compare(named(name).opacity, 1, name + " not dimmed")
        })
        compare(named("createAlready").enabled, false)
        verify(client.answerCreate(pressOut("createAccount"), { status: 0, error: "Connection refused" }))
        settle()
        compare(named("createPassword").readOnly, false)
        keyClick(Qt.Key_Escape)
        settle()
        press(named("welcomeForgot"))
        settle()
        press(named("resetHaveCode"))
        settle()
        press(named("resetCode"))
        type("abc")
        press(named("resetNewPassword"))
        type("quietfox")
        press(named("resetSave"))
        compare(store.busy, "resetComplete")
        ;["resetEmail", "resetCode", "resetNewPassword"].forEach(function(name) {
            compare(named(name).readOnly, true, name + " read-only")
            compare(named(name).opacity, 1, name + " not dimmed")
        })
    }

    // ---- a reset started without a code, the set-up code, too many tries ----

    // The quiet line under a field (its helper), when it shows.
    function helperOf(fieldName) {
        var line = findChild(named(fieldName), "fieldHelper")
        return line !== null && line.visible && line.text !== "" ? line : null
    }
    // The first account's set-up code asked for, on the create face, with what is typed kept.
    function askSetupCode() {
        press(named("welcomeCreate"))
        settle()
        press(named("createPassword"))
        type("harbour77")
        keyClick(Qt.Key_Return)
        verify(client.answerCreate(pressOut("createAccount"), { status: 403, code: "setup_code_required", message: "a set-up code is required" }))
        settle()
        tryVerify(function() { return focused("createSetupCode") }, 1000, "the keyboard is in the field")
    }

    // A server that hands back no code: the Reset code field at once, its line under it.
    function test_a_reset_code_asked_for_shows_its_field_with_its_line() {
        make()
        press(named("welcomeForgot"))
        settle()
        press(named("resetContinue"))
        verify(client.answerResetStart(pressOut("resetStart"), { json: { status: "accepted" } }))
        settle()
        verify(shown("resetCode"), "the field at once")
        verify(shown("resetNewPassword") && shown("resetSave"))
        verify(!shown("resetHaveCode"), "nothing to unfold")
        verify(!shown("welcomeProblem"))
        var line = helperOf("resetCode")
        verify(line !== null, "with its line")
        compare(line.text, words.resetCodeAsk)
        verify(wordsShown().indexOf(words.resetCodeAsk) >= 0)
        var input = inputOf(named("resetCode"))
        verify(rectIn(line, card).y >= rectIn(input, card).y + input.height, "the line is under the field")
        compare(line.lineCount, 1, "one line at the card's width")
        verify(!line.truncated, "whole")
        verify(rectIn(line, card).x + line.width <= rectIn(named("resetCode"), card).x + named("resetCode").width + 0.5,
               "inside the field's width")
        compare(String(line.color), String(helperOf("resetNewPassword").color), "as quiet as the line under New password")
        compare(String(input.Accessible.name), words.codeLabel)
        compare(String(input.Accessible.description), words.resetCodeAsk, "a screen reader is told the line with the field")
        compare(alertsSaying(words.resetCodeAsk), 0, "not a separate note")
        compare(named("resetCode").placeholder, "Type or paste the code")
        tryVerify(function() { return focused("resetCode") }, 1000, "the keyboard is in the field")
        type("abcd-efgh-jkmn")
        keyClick(Qt.Key_Tab)
        tryVerify(function() { return focused("resetNewPassword") })
        type("quietfox")
        keyClick(Qt.Key_Return)
        compare(client.called("finishPasswordReset"), 1, "sent once")
        compare(client.lastCall("finishPasswordReset").args[0].length, 14, "the code as typed")
        verify(client.answerResetComplete(pressOut("resetComplete"), {}))
        settle()
        compare(card.liveFace.objectName, "signInFace")
        compare(card.noticeWords, words.passwordChanged)
        checkLayout("after the reset")
    }
    // A code handed back: no line and no field until asked for; a field opened by choice has no
    // line under it.
    function test_a_code_handed_back_shows_no_line() {
        make()
        press(named("welcomeForgot"))
        settle()
        press(named("resetContinue"))
        verify(client.answerResetStart(pressOut("resetStart"), {}))
        settle()
        verify(!shown("resetCode"))
        press(named("resetHaveCode"))
        settle()
        verify(shown("resetCode"))
        compare(helperOf("resetCode"), null, "a code typed by choice has no line")
        compare(String(inputOf(named("resetCode")).Accessible.description), "")
        verify(wordsShown().indexOf(words.resetCodeAsk) < 0)
    }
    // The set-up code's field appears once the server asks for it, with its line under it.
    function test_the_set_up_code_field_appears_when_asked_for() {
        make()
        press(named("welcomeCreate"))
        settle()
        verify(!shown("createSetupCode"), "not before it is asked for")
        verify(wordsShown().indexOf(words.setupCodeLine) < 0)
        var quiet = String(helperOf("createPassword").color)
        press(named("createPassword"))
        type("harbour77")
        keyClick(Qt.Key_Return)
        compare(client.called("createAccount"), 1)
        compare(client.lastCall("createAccount").args[2].given, false, "no code sent")
        verify(client.answerCreate(pressOut("createAccount"), { status: 403, code: "setup_code_required", message: "a set-up code is required" }))
        settle()
        verify(shown("createSetupCode"), "the field")
        var line = helperOf("createSetupCode")
        verify(line !== null, "and its line")
        compare(line.text, words.setupCodeLine)
        compare(String(line.color), quiet, "as quiet as the line that was under Password")
        verify(line.lineCount >= 2 && !line.truncated, "it wraps, whole")
        var field = named("createSetupCode"), input = inputOf(field)
        compare(field.label, words.setupCodeLabel)
        compare(field.placeholder, "", "no hint beyond its line")
        compare(String(input.Accessible.name), words.setupCodeLabel)
        compare(String(input.Accessible.description), words.setupCodeLine, "a screen reader is told the line with the field")
        compare(alertsSaying(words.setupCodeLine), 0, "not a separate note")
        verify(rectIn(field, card).y > rectIn(named("createPassword"), card).y, "under Password")
        verify(rectIn(line, card).y >= rectIn(input, card).y + input.height, "the line under its field")
        verify(rectIn(line, card).y + line.height <= rectIn(named("createSubmit"), card).y, "above the button")
        compare(inputOf(named("createEmail")).text, sam, "the email is kept")
        compare(inputOf(named("createPassword")).text, "harbour77", "the password is kept")
        verify(!shown("welcomeProblem") && !shown("welcomeEmailError") && !shown("welcomePasswordError"))
        tryVerify(function() { return focused("createSetupCode") }, 1000, "the keyboard is in the field")
        type("ABCD-EFGH-JKMN")
        keyClick(Qt.Key_Return)
        compare(client.called("createAccount"), 2, "Return in the field sends the form, once")
        compare(client.lastCall("createAccount").args[2].length, 14)
        compare(client.requestOf(pressOut("createAccount")).setupCodeSent, true)
        verify(client.answerCreate(pressOut("createAccount"), { status: 403, code: "setup_code_wrong", message: "wrong set-up code" }))
        settle()
        compare(named("createSetupCodeError").text, words.setupCodeWrong, "under the field")
        compare(helperOf("createSetupCode"), null, "the error takes the line's place")
        compare(String(input.Accessible.description), words.setupCodeWrong, "a screen reader is told the error with the field")
        verify(!shown("welcomeProblem") && !shown("welcomePasswordError"))
        tryVerify(function() { return focused("createSetupCode") })
        compare(input.selectedText, "ABCD-EFGH-JKMN", "selected, to type again")
        checkLayout("the set-up code asked for")
        // typing again: the error goes and the line comes back
        type("ABCD-EFGH-JKMP")
        compare(String(input.Accessible.description), words.setupCodeLine)
        verify(helperOf("createSetupCode") !== null)
    }
    // Return twice in the set-up code field while a press is out sends once; the keypad's Enter
    // sends too.
    function test_the_set_up_code_field_sends_once_by_return_or_enter() {
        make()
        askSetupCode()
        type("ABCD-EFGH-JKMN")
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Return)
        compare(client.called("createAccount"), 2, "one press for the two")
        verify(client.answerCreate(pressOut("createAccount"), { status: 403, code: "setup_code_wrong", message: "wrong set-up code" }))
        settle()
        tryVerify(function() { return focused("createSetupCode") })
        keyClick(Qt.Key_Enter, Qt.KeypadModifier)
        compare(client.called("createAccount"), 3, "the keypad's Enter")
    }
    // The field showing and empty: nothing is sent; the line under it says so; the keyboard is there.
    function test_an_empty_set_up_code_is_said_under_its_field() {
        make()
        askSetupCode()
        named("createPassword").takeFocus()
        keyClick(Qt.Key_Return)
        compare(client.called("createAccount"), 1, "nothing sent")
        compare(named("createSetupCodeError").text, "Type the set-up code.")
        compare(String(inputOf(named("createSetupCode")).Accessible.description), "Type the set-up code.")
        tryVerify(function() { return focused("createSetupCode") }, 1000, "the keyboard goes to the field")
        verify(!shown("welcomeProblem"))
    }
    // Back after the code was asked for, and Create again: the field is still there, with what
    // was typed. It goes with a change of address, with sign-up closed, and once the account is made.
    function test_the_set_up_code_field_through_back_and_when_it_goes() {
        make()
        askSetupCode()
        type("ABCD-EFGH-JKMN")
        press(named("welcomeBack"))
        settle()
        compare(card.liveFace.objectName, "signInFace")
        press(named("welcomeCreate"))
        settle()
        verify(shown("createSetupCode"), "still there")
        compare(inputOf(named("createSetupCode")).text, "ABCD-EFGH-JKMN", "with what was typed")
        // sign-up closed: the field and its line go before the sentence is shown
        named("createSetupCode").takeFocus()
        keyClick(Qt.Key_Return)
        verify(client.answerCreate(pressOut("createAccount"), { status: 403, code: "signup_closed", message: "sign-up is closed" }))
        settle()
        verify(!shown("createSetupCode"))
        compare(inputOf(named("createSetupCode")).text, "", "nothing kept in it")
        compare(named("welcomeProblem").text, words.signupClosed)
        verify(wordsShown().indexOf(words.setupCodeLine) < 0)
    }
    function test_the_set_up_code_field_goes_with_the_address() {
        make()
        askSetupCode()
        type("ABCD-EFGH-JKMN")
        store.takeAddress("http://198.51.100.7:44301", "Studio Server", "")
        settle()
        compare(store.setupCode, "")
        compare(store.setupCodeAsked, false)
        store.showFace("create")
        settle()
        verify(!shown("createSetupCode"), "not asked for by this server")
        compare(inputOf(named("createSetupCode")).text, "", "nothing kept in the field")
    }
    function test_the_set_up_code_goes_when_the_page_goes_and_once_the_account_is_made() {
        make()
        askSetupCode()
        type("ABCD-EFGH-JKMN")
        store.leave()
        compare(store.setupCode, "")
        compare(inputOf(named("createSetupCode")).text, "", "the page going: emptied")
        cleanup()
        make()
        askSetupCode()
        type("ABCD-EFGH-JKMN")
        keyClick(Qt.Key_Return)
        verify(client.signInWorks(pressOut("createAccount")))
        client.deliver()
        tryCompare(store, "done", "create")
        store.opened()
        compare(store.setupCode, "")
        compare(store.setupCodeAsked, false)
        compare(inputOf(named("createSetupCode")).text, "", "the account made: emptied")
    }
    function test_tab_reaches_the_set_up_code_after_the_password() {
        make()
        press(named("welcomeCreate"))
        settle()
        press(named("createPassword"))
        type("harbour77")
        keyClick(Qt.Key_Return)
        verify(client.answerCreate(pressOut("createAccount"), { status: 403, code: "setup_code_required", message: "a set-up code is required" }))
        settle()
        inputOf(named("createPassword")).forceActiveFocus()
        keyClick(Qt.Key_Tab)        // the eye
        keyClick(Qt.Key_Tab)
        tryVerify(function() { return focused("createSetupCode") }, 1000, "after Password and its eye")
    }

    // While the set-up code is asked for, nobody has an account on that server and it has taken
    // the password: "I already have an account" and "At least 8 characters" are not shown. Back
    // stays. Both come back once the code is no longer asked for.
    function linkAndHintShown(what) {
        verify(shown("createAlready"), what + ": I already have an account")
        var hint = helperOf("createPassword")
        verify(hint !== null, what + ": the password's hint")
        compare(hint.text, words.atLeast8, what + ": the password's hint")
        compare(String(inputOf(named("createPassword")).Accessible.description), words.atLeast8,
                what + ": a screen reader is told the hint with the field")
    }
    function linkAndHintHidden(what) {
        verify(!shown("createAlready"), what + ": no I already have an account")
        compare(helperOf("createPassword"), null, what + ": no hint under Password")
        verify(wordsShown().indexOf(words.atLeast8) < 0, what + ": At least 8 characters is not shown")
        verify(wordsShown().indexOf(words.alreadyHave) < 0, what + ": I already have an account is not shown")
        compare(String(inputOf(named("createPassword")).Accessible.description), "",
                what + ": a screen reader is told no hint")
        verify(shown("welcomeBack"), what + ": Back stays")
    }
    function test_the_set_up_code_asked_hides_the_link_and_the_password_s_hint() {
        make()
        press(named("welcomeCreate"))
        settle()
        linkAndHintShown("before the code is asked for")
        press(named("welcomeBack"))
        settle()
        askSetupCode()
        linkAndHintHidden("the code asked for")
        compare(helperOf("createSetupCode").text, words.setupCodeLine, "the field's line, whole")
        type("ABCD-EFGH-JKMN")
        keyClick(Qt.Key_Return)
        verify(client.answerCreate(pressOut("createAccount"), { status: 403, code: "setup_code_wrong", message: "wrong set-up code" }))
        settle()
        linkAndHintHidden("the code wrong")
        // Back and Create again: still asked for, still hidden
        press(named("welcomeBack"))
        settle()
        press(named("welcomeCreate"))
        settle()
        linkAndHintHidden("Back, then Create again")
    }
    function test_the_link_and_the_hint_come_back_after_sign_up_closed() {
        make()
        askSetupCode()
        linkAndHintHidden("the code asked for")
        type("ABCD-EFGH-JKMN")
        keyClick(Qt.Key_Return)
        verify(client.answerCreate(pressOut("createAccount"), { status: 403, code: "signup_closed", message: "sign-up is closed" }))
        settle()
        verify(!shown("createSetupCode"))
        linkAndHintShown("sign-up closed")
        checkLayout("sign-up closed")
    }
    function test_the_link_and_the_hint_come_back_with_another_address() {
        make()
        askSetupCode()
        linkAndHintHidden("the code asked for")
        store.takeAddress("http://198.51.100.7:44301", "Studio Server", "")
        settle()
        store.showFace("create")
        settle()
        verify(!shown("createSetupCode"))
        linkAndHintShown("another address")
    }
    // With the link hidden, Tab goes from field to field to the button, and back again.
    function test_tab_with_the_link_hidden_goes_field_to_field_to_the_button() {
        make()
        askSetupCode()
        tabsThrough([named("welcomeBack"), inputOf(named("createEmail")), inputOf(named("createPassword")),
                     named("welcomeShowPassword"), inputOf(named("createSetupCode")), named("createSubmit")],
                    "the code asked for")
        named("createSubmit").forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(!named("createAlready").activeFocus, "the hidden link takes no Tab")
    }
    // A short password typed after the code was asked for still gets its error under Password.
    function test_a_short_password_after_the_code_was_asked_is_said_under_password() {
        make()
        askSetupCode()
        type("ABCD-EFGH-JKMN")
        press(named("createPassword"))
        named("createPassword").selectAll()
        type("kite")
        keyClick(Qt.Key_Return)
        compare(client.called("createAccount"), 1, "nothing sent")
        settle()
        var error = named("welcomePasswordError")
        verify(shown("welcomePasswordError"))
        compare(error.text, words.tooShort)
        var input = inputOf(named("createPassword"))
        verify(isInside(error, named("createPassword")), "the error is the Password field's own")
        verify(rectIn(error, card).y >= rectIn(input, card).y + input.height, "under the password")
        verify(rectIn(error, card).y + error.height <= rectIn(named("createSetupCode"), card).y, "above the set-up code")
        compare(String(input.Accessible.description), words.tooShort, "a screen reader is told the error")
        verify(!shown("createAlready"), "the link stays hidden")
        checkLayout("a short password with the code asked for")
    }

    // Sign-up closed and too many tries: lines under no field, in the card's general place.
    function test_sign_up_closed_and_too_many_tries_are_said_under_no_field_data() {
        return [
            { tag: "sign-up closed", face: "create", reply: { status: 403, code: "signup_closed", message: "sign-up is closed" },
              words: "This server isn't taking new accounts. Ask the person who runs it." },
            { tag: "too many tries, 120 s", face: "signin",
              reply: { status: 429, code: "too_many_tries", message: "too many tries", retryAfter: "120" },
              words: "Too many tries. Wait 2 minutes and try again." },
            { tag: "too many tries, 45 s, a new account", face: "create",
              reply: { status: 429, code: "too_many_tries", message: "too many tries", retryAfter: "45" },
              words: "Too many tries. Wait 45 seconds and try again." },
            { tag: "too many tries, no wait", face: "signin",
              reply: { status: 429, code: "too_many_tries", message: "too many tries" },
              words: "Too many tries. Wait a moment and try again." }
        ]
    }
    function test_sign_up_closed_and_too_many_tries_are_said_under_no_field(data) {
        make()
        var field = "connectAccountPassword", kind = "signIn"
        if (data.face === "create") {
            press(named("welcomeCreate"))
            settle()
            field = "createPassword"
            kind = "createAccount"
        }
        press(named(field))
        type("harbour77")
        keyClick(Qt.Key_Return)
        verify(client.answer(pressOut(kind), data.reply))
        settle()
        verify(shown("welcomeProblem"))
        compare(named("welcomeProblem").text, data.words)
        compare(alertsSaying(data.words), 1, "one alert")
        verify(!shown("welcomeEmailError") && !shown("welcomePasswordError") && !shown("createSetupCode"))
        compare(inputOf(named(field)).text, "harbour77", "what was typed stays")
        compare(session.called("clearAuth"), 0, "nobody is signed out")
    }
}
