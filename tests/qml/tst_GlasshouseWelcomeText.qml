import QtQuick
import QtTest
import "../../src/qml/glasshouse/welcome" as Welcome
import "../../src/qml/glasshouse/settings" as Settings

// The Welcome card's words (glasshouse/welcome/WelcomeText.qml). What matters: every answer the
// app's C++ can hand over for a finished account request turns into the field and the sentence
// the specification's table gives, told apart by status and code and, where the server sends two
// refusals with the same status and code, by its message matched exactly; anything else falls
// to a plain line, never to the server's or Qt's text; the words Settings already says are
// Settings' own; and no word a person must not see is ever given.
TestCase {
    id: testCase
    name: "GlasshouseWelcomeText"
    when: windowShown

    // The few stand-ins Settings' own store needs to be made. Nothing here is asked of them:
    // the words only borrow its functions.
    QtObject {
        id: apiClient
        property string authToken: ""
        signal requestFinished(double ticket, bool ok, var result)
        signal requestFailedDetailed(string endpoint, var error)
    }
    QtObject {
        id: sessionManager
        property string baseUrl: "http://192.0.2.10:44301"
        property string networkType: "auto"
        property string registryUrl: ""
    }
    QtObject {
        id: controlPlaneClient
        property string authToken: ""
    }
    ListModel { id: homeModel }
    ListModel { id: accountModel }
    QtObject {
        id: serverDiscovery
        property var mdnsModel: homeModel
        property var registryModel: accountModel
        property bool browsing: false
        property string statusMessage: ""
        property string registryBaseUrl: ""
    }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: serverStoreComponent; Settings.ServerStore {} }
    Component { id: textComponent; Welcome.WelcomeText {} }

    property var words: null
    property var settings: null

    function init() {
        controlPlaneClient.authToken = ""
        settings =createTemporaryObject(serverStoreComponent, host)
        verify(settings !== null)
        words = createTemporaryObject(textComponent, host, { serverStore: settings })
        verify(words !== null)
    }

    // A finished request as the C++ hands it over (accountRequestFinished's `detail`): a map,
    // into which a write is lost. Frozen here, so that a write into it fails loudly.
    function detail(fields) {
        var out = {
            kind: "signIn", stage: "request", status: 0, code: "", message: "",
            answered: false, readable: false, cancelled: false
        }
        for (var key in fields) {
            out[key] = fields[key]
        }
        return Object.freeze(out)
    }
    // A refusal from the server, as its ApiError sends it ({"code": ..., "message": ...}).
    function refusal(kind, status, code, message) {
        return detail({ kind: kind, status: status, code: code, message: message, answered: true, readable: true })
    }
    function expectSaid(got, field, sentence, action) {
        compare(got.field, field, "field of: " + sentence)
        compare(got.words, sentence)
        compare(got.action, action === undefined ? "" : action, "action of: " + sentence)
        compare(got.actionWords, words.actionWords(got.action))
    }

    // ---- said(detail): the specification's table, row by row ----

    function test_said_signIn_401_is_under_password() {
        // elixir-server src/http/handlers/auth.rs 194 (no such account) and 700 (wrong password)
        expectSaid(words.said(refusal("signIn", 401, "unauthorized", "invalid credentials"), "Living Room Server", "http://192.0.2.10:44301"),
                   "password", "That email and password don't match.")
    }

    function test_said_not_answered_names_the_server_and_offers_try_again() {
        var none = detail({ kind: "signIn", status: 0, answered: false, message: "Connection refused" })
        expectSaid(words.said(none, "Living Room Server", "http://192.0.2.10:44301"), "", "Living Room Server isn't answering.", "tryAgain")
        var noneCreate = detail({ kind: "createAccount", status: 0, answered: false, message: "Host 192.0.2.10 not found" })
        expectSaid(words.said(noneCreate, "", "http://192.0.2.10:44301"), "", "The server at 192.0.2.10 isn't answering.", "tryAgain")
        // The reset's two steps get the same line when nothing answers.
        expectSaid(words.said(detail({ kind: "resetStart" }), "Studio Server", ""), "", "Studio Server isn't answering.", "tryAgain")
        expectSaid(words.said(detail({ kind: "resetComplete" }), "Studio Server", ""), "", "Studio Server isn't answering.", "tryAgain")
    }

    // A server with no known name: the sentence about the address.
    function test_said_not_elixir_for_404_3xx_and_unreadable() {
        var notElixir = "That address doesn't look like an Elixir server."
        expectSaid(words.said(detail({ status: 404, answered: true, readable: false, message: "Not Found" }), "", "http://192.0.2.10:44301"),
                   "", notElixir, "differentServer")
        expectSaid(words.said(detail({ kind: "createAccount", status: 404, answered: true, readable: true, code: "not_found", message: "route not found" }), "", ""),
                   "", notElixir, "differentServer")
        expectSaid(words.said(detail({ status: 301, answered: true, readable: false }), "  ", ""), "", notElixir, "differentServer")
        expectSaid(words.said(detail({ status: 302, answered: true, readable: false, kind: "resetStart" }), "", ""), "", notElixir, "differentServer")
        // A 200 web page that is not Elixir's answer.
        expectSaid(words.said(detail({ status: 200, answered: true, readable: false, message: "Unexpected login response." }), "", ""),
                   "", notElixir, "differentServer")
        // A refusal that is not what an Elixir server sends.
        expectSaid(words.said(detail({ status: 401, answered: true, readable: false, message: "<html>" }), "", ""), "", notElixir, "differentServer")
    }
    // A server whose name is known answered as Elixir before: the card does not deny it.
    function test_said_a_named_server_s_unreadable_answer_keeps_its_name() {
        var named = "Living Room Server sent an answer Elixir couldn't read."
        expectSaid(words.said(detail({ status: 404, answered: true, readable: false, message: "Not Found" }), "Living Room Server", "http://192.0.2.10:44301"),
                   "", named, "differentServer")
        expectSaid(words.said(detail({ kind: "createAccount", status: 404, answered: true, readable: true, code: "not_found", message: "route not found" }), "Living Room Server", ""),
                   "", named, "differentServer")
        expectSaid(words.said(detail({ status: 302, answered: true, readable: false, kind: "resetStart" }), " Living Room Server ", ""), "", named, "differentServer")
        expectSaid(words.said(detail({ status: 200, answered: true, readable: false, message: "Unexpected login response." }), "Living Room Server", ""),
                   "", named, "differentServer")
        // the address field's own sentence is unchanged
        compare(words.checkSaid({ address: "http://192.0.2.10", answered: true, status: 404, isElixir: false, name: "", error: "" }).words,
                "That address doesn't look like an Elixir server.")
    }

    function test_said_5xx_is_a_problem_of_the_server() {
        // auth.rs 624: "authentication service unavailable"
        expectSaid(words.said(refusal("signIn", 500, "internal_error", "authentication service unavailable"), "Living Room Server", ""),
                   "", "Living Room Server has a problem. Try again in a moment.")
        expectSaid(words.said(detail({ kind: "createAccount", status: 501, answered: true, readable: false, message: "Not Implemented" }), "", "https://media.example.test"),
                   "", "The server at media.example.test has a problem. Try again in a moment.")
        expectSaid(words.said(refusal("resetComplete", 505, "", ""), "Studio Server", ""), "", "Studio Server has a problem. Try again in a moment.")
    }
    // What a proxy says when the server behind it does not answer, as Settings has it.
    function test_said_502_to_504_are_not_answering() {
        expectSaid(words.said(detail({ kind: "createAccount", status: 502, answered: true, readable: false, message: "Bad Gateway" }), "", "https://media.example.test"),
                   "", "The server at media.example.test isn't answering.", "tryAgain")
        expectSaid(words.said(refusal("resetComplete", 503, "", ""), "Studio Server", ""), "", "Studio Server isn't answering.", "tryAgain")
        expectSaid(words.said(detail({ kind: "signIn", status: 504, answered: true, readable: false, message: "Gateway Timeout" }), "Living Room Server", ""),
                   "", "Living Room Server isn't answering.", "tryAgain")
    }

    function test_said_session_check_failed() {
        var session = detail({ kind: "signIn", stage: "session", status: 401, code: "unauthorized",
                               message: "invalid refresh token or account session", answered: true, readable: true })
        expectSaid(words.said(session, "Living Room Server", ""), "", "Living Room Server wouldn't finish signing you in. Try again.")
        var sessionNone = detail({ kind: "createAccount", stage: "session", status: 0, answered: false })
        expectSaid(words.said(sessionNone, "", "http://192.168.1.10:44301"), "", "The server at 192.168.1.10 wouldn't finish signing you in. Try again.")
    }

    function test_said_createAccount_409_is_under_email() {
        // auth.rs 255
        expectSaid(words.said(refusal("createAccount", 409, "conflict", "email already registered"), "X", ""),
                   "email", "This email already has an account.", "signInInstead")
        compare(words.actionWords("signInInstead"), "Sign in instead")
    }

    function test_said_createAccount_400_short_password_is_under_password() {
        // auth.rs 225-227
        expectSaid(words.said(refusal("createAccount", 400, "bad_request", "email required and password must be at least 8 characters"), "X", ""),
                   "password", "Use at least 8 characters.")
    }

    function test_said_resetComplete_refusals_by_the_servers_message() {
        // auth.rs 524: too old
        expectSaid(words.said(refusal("resetComplete", 400, "bad_request", "token expired"), "X", ""),
                   "code", "This reset ran out. Start again.")
        // auth.rs 517: no such code; 519 and 537: used already
        expectSaid(words.said(refusal("resetComplete", 400, "bad_request", "invalid token"), "X", ""),
                   "code", "That reset didn't work. Start again.")
        expectSaid(words.said(refusal("resetComplete", 400, "bad_request", "token already used"), "X", ""),
                   "code", "That reset didn't work. Start again.")
        // auth.rs 491-493: the new password
        expectSaid(words.said(refusal("resetComplete", 400, "bad_request", "new password must be at least 8 characters"), "X", ""),
                   "newPassword", "Use at least 8 characters.")
        // Any other 400 is about the code.
        expectSaid(words.said(refusal("resetComplete", 400, "bad_request", "something new"), "X", ""),
                   "code", "That reset didn't work. Start again.")
    }

    function test_said_resetStart_empty_email() {
        // auth.rs 459
        expectSaid(words.said(refusal("resetStart", 400, "bad_request", "email is required"), "X", ""),
                   "email", "Enter your email.")
    }

    function test_said_cancelled() {
        expectSaid(words.said(detail({ cancelled: true, message: "Operation canceled" }), "X", ""),
                   "", "The server changed. Sign in again.")
        expectSaid(words.said(detail({ kind: "resetComplete", cancelled: true, answered: false }), "X", ""),
                   "", "The server changed. Sign in again.")
    }

    // The message matched exactly: a near miss is not taken for the server's word.
    function test_said_matches_the_servers_message_exactly() {
        expectSaid(words.said(refusal("resetComplete", 400, "bad_request", "Token expired"), "X", ""),
                   "code", "That reset didn't work. Start again.")
        expectSaid(words.said(refusal("resetComplete", 400, "bad_request", "token expired."), "X", ""),
                   "code", "That reset didn't work. Start again.")
        // The C++ may hand over the server's whole body as the message: its "message" is read.
        expectSaid(words.said(refusal("resetComplete", 400, "bad_request", "{\"code\":\"bad_request\",\"message\":\"token expired\"}"), "X", ""),
                   "code", "This reset ran out. Start again.")
    }

    // Status and code first: the same status with another code is not that refusal.
    function test_said_tells_refusals_apart_by_code() {
        expectSaid(words.said(refusal("createAccount", 409, "profile_conflict", "email already registered"), "Living Room Server", ""),
                   "", "Living Room Server couldn't create the account. Try again.")
        expectSaid(words.said(refusal("signIn", 401, "forbidden", "invalid credentials"), "Living Room Server", ""),
                   "", "Living Room Server couldn't sign you in. Try again.")
    }

    // Anything not in the table falls to the plain line for its kind.
    function test_said_anything_else_is_the_plain_line_for_its_kind() {
        // auth.rs 177: the card checks the fields first, so this says nothing about which one.
        expectSaid(words.said(refusal("signIn", 400, "bad_request", "email and password are required"), "Living Room Server", ""),
                   "", "Living Room Server couldn't sign you in. Try again.")
        // auth.rs 618: the device's details refused.
        expectSaid(words.said(refusal("signIn", 400, "bad_request", "invalid device or client metadata"), "Living Room Server", ""),
                   "", "Living Room Server couldn't sign you in. Try again.")
        expectSaid(words.said(refusal("createAccount", 400, "bad_request", "invalid device or client metadata"), "Living Room Server", ""),
                   "", "Living Room Server couldn't create the account. Try again.")
        expectSaid(words.said(refusal("signIn", 403, "forbidden", "home membership is no longer active"), "", "http://192.0.2.10:44301"),
                   "", "The server at 192.0.2.10 couldn't sign you in. Try again.")
        expectSaid(words.said(refusal("resetStart", 409, "conflict", "x"), "Studio Server", ""),
                   "", "Studio Server couldn't start a new password. Try again.")
        expectSaid(words.said(refusal("resetComplete", 401, "unauthorized", "x"), "Studio Server", ""),
                   "", "That reset didn't work. Start again.")
        expectSaid(words.said(refusal("somethingElse", 418, "teapot", "x"), "Studio Server", ""),
                   "", "Something went wrong. Try again.")
    }

    // A request that worked says nothing; an empty or missing detail does not throw.
    function test_said_nothing_for_a_success() {
        expectSaid(words.said(detail({ status: 200, answered: true, readable: true }), "X", ""), "", "")
        expectSaid(words.said(detail({ kind: "resetComplete", status: 200, answered: true, readable: true }), "X", ""), "", "")
        expectSaid(words.said(null, "X", ""), "", "Something went wrong. Try again.")
        expectSaid(words.said(undefined, "", ""), "", "Something went wrong. Try again.")
    }

    // ---- the give-up and a sign-in kept ----

    function test_no_answer_after_the_give_up() {
        expectSaid(words.gaveUp("Living Room Server", "http://192.0.2.10:44301"), "", "No answer from Living Room Server yet.", "tryAgain")
        expectSaid(words.gaveUp("", "http://192.168.1.10:44301"), "", "No answer from the server at 192.168.1.10 yet.", "tryAgain")
        expectSaid(words.gaveUp("", ""), "", "No answer from the server yet.", "tryAgain")
        compare(words.actionWords("tryAgain"), "Try again")
        compare(words.actionWords("differentServer"), "Use a different server")
        compare(words.actionWords(""), "")
        compare(words.actionWords("nonsense"), "")
    }

    function test_restoring_and_kept_unanswered() {
        compare(words.restoring("Studio Server", "https://studio.example.test"), "Signing in to Studio Server…")
        compare(words.restoring("", "http://192.168.1.10:44301"), "Signing in to the server at 192.168.1.10…")
        compare(words.restoring("", ""), "Signing in…")
        compare(words.keptUnanswered("Living Room Server", ""), "Living Room Server isn't answering. Elixir will sign you in when it is back.")
        compare(words.keptUnanswered("", "http://192.0.2.10:44301"), "The server at 192.0.2.10 isn't answering. Elixir will sign you in when it is back.")
    }

    // ---- the line of welcome ----

    function test_welcome_line_in_its_three_forms() {
        compare(words.welcomeLine("sam@example.test", "Living Room Server", "http://192.0.2.10:44301"),
                "Welcome back. Sign in to Living Room Server.")
        compare(words.welcomeLine("", "Living Room Server", "http://192.0.2.10:44301"),
                "Sign in to Living Room Server.")
        compare(words.welcomeLine("", "", "http://192.168.1.10:44301"), "Sign in to the server at 192.168.1.10.")
        compare(words.welcomeLine("", "  ", "https://192.168.1.10:44301/"), "Sign in to the server at 192.168.1.10.")
        // Another port is kept: it is part of how the server is reached.
        compare(words.welcomeLine("", "", "http://192.168.1.10:8080"), "Sign in to the server at 192.168.1.10:8080.")
        compare(words.welcomeLine("sam@example.test", "", "http://192.168.1.10:44301"),
                "Welcome back. Sign in to the server at 192.168.1.10.")
        compare(words.welcomeLine("  ", "Studio Server", ""), "Sign in to Studio Server.")
        compare(words.welcomeLine("", "", ""), "Sign in to the server.")
        compare(words.welcomeBack, "Welcome back.")
    }

    function test_face_lines() {
        compare(words.faceLine("signin", "sam@example.test", "Living Room Server", "", false), "Welcome back. Sign in to Living Room Server.")
        compare(words.faceLine("server", "sam@example.test", "Living Room Server", "", false), "Choose a server.")
        compare(words.faceLine("server", "", "", "", true), "Find your Elixir server.")
        compare(words.faceLine("create", "", "Living Room Server", "", false), "Create an account on Living Room Server.")
        compare(words.faceLine("create", "", "", "http://192.168.1.10:44301", false), "Create an account on the server at 192.168.1.10.")
        compare(words.faceLine("password", "sam@example.test", "Living Room Server", "", false), "Choose a new password.")
    }

    // ---- the notice, by kind; never the frame's text ----

    function test_notice_words_by_kind() {
        compare(words.noticeWords("signedOut"), "You were signed out. Sign in again to carry on.")
        compare(words.noticeWords("online"), "Your online account signed you out. Servers at home still work.")
        compare(words.noticeWords("passwordChanged"), "Password changed. Sign in with your new password.")
        compare(words.noticeWords(""), "")
        compare(words.noticeWords("Session expired"), "")
        compare(words.noticeWords(undefined), "")
    }

    // ---- the buttons, idle, busy and done ----

    function test_button_words() {
        var rows = [
            ["signIn", "Sign in", "Signing in…", "Signed in"],
            ["create", "Create account", "Creating account…", "Account created"],
            ["resetStart", "Continue", "One moment…", "Continue"],
            ["resetComplete", "Save new password", "Saving…", "Password saved"],
            ["continue", "Continue", "Checking…", "Continue"],
            ["onlineSignIn", "Sign in", "Signing in…", "Signed in"],
            ["onlineCreate", "Create online account", "Creating…", "Account created"]
        ]
        for (var i = 0; i < rows.length; ++i) {
            compare(words.buttonWords(rows[i][0], ""), rows[i][1], rows[i][0])
            compare(words.buttonWords(rows[i][0], "busy"), rows[i][2], rows[i][0] + " busy")
            compare(words.buttonWords(rows[i][0], "done"), rows[i][3], rows[i][0] + " done")
        }
        compare(words.buttonWords("nonsense", "busy"), "")
    }

    // ---- the servers' rows: Settings' own words ----

    function test_row_words() {
        compare(words.stateWords("answers"), "Answers")
        compare(words.stateWords("checking"), "Checking…")
        compare(words.stateWords("notAnswering"), "Not answering")
        compare(words.stateWords("noAddress"), "No address to reach it")
        compare(words.stateWords("nonsense"), "")
        compare(words.stateTone("answers"), "good")
        compare(words.stateTone("checking"), "busy")
        compare(words.stateTone("notAnswering"), "bad")
        compare(words.stateTone("noAddress"), "quiet")
        compare(words.whereWords("lan"), "At home")
        compare(words.whereWords("wan"), "Over the internet")
        compare(words.whereWords(""), "")
        compare(words.rowDetail("http://192.0.2.10:44301", "lan"), "192.0.2.10 · At home")
        compare(words.rowDetail("", "wan"), "Over the internet")
        compare(words.rowDetail("http://living-room.local:44301", ""), "living-room.local")
        compare(words.rowDetail("", ""), "")
        compare(words.thisComputer, "This computer")
        compare(words.inUse, "In use")
    }

    // The words Settings says are asked of Settings' store, not kept a second time.
    function test_row_words_are_settings_own() {
        compare(words.stateWords("answers"), settings.answerOf({ selectedEndpoint: "http://a", selectedReachable: true }).words)
        compare(words.stateWords("checking"), settings.answerOf({ selectedEndpoint: "http://a", selectedReachable: false, selectedDetail: "" }).words)
        compare(words.stateWords("notAnswering"), settings.answerOf({ selectedEndpoint: "http://a", selectedReachable: false, selectedDetail: "x" }).words)
        compare(words.stateWords("noAddress"), settings.answerOf({ selectedEndpoint: "" }).words)
        compare(words.whereWords("lan"), settings.whereOf({ selectedNetwork: "lan" }))
        compare(words.addressWords("http://192.0.2.10:44301"), settings.hostWords("http://192.0.2.10:44301"))
        compare(words.addressWords("https://media.example.test:8443/"), "media.example.test:8443")
    }

    // ---- an address checked ----

    function test_check_said() {
        var nothing = Object.freeze({ address: "http://192.168.1.10:44301", answered: false, status: 0, isElixir: false, name: "", error: "Connection refused" })
        compare(words.checkSaid(nothing).field, "address")
        compare(words.checkSaid(nothing).words, "Nothing answered at 192.168.1.10.")
        var page = Object.freeze({ address: "http://192.168.1.10", answered: true, status: 200, isElixir: false, name: "", error: "" })
        compare(words.checkSaid(page).field, "address")
        compare(words.checkSaid(page).words, "That address doesn't look like an Elixir server.")
        var missing = Object.freeze({ address: "http://192.168.1.10", answered: true, status: 404, isElixir: false, name: "", error: "Not Found" })
        compare(words.checkSaid(missing).words, "That address doesn't look like an Elixir server.")
        var elixir = Object.freeze({ address: "http://192.0.2.10:44301", answered: true, status: 200, isElixir: true, name: "Living Room Server", error: "" })
        compare(words.checkSaid(elixir).field, "")
        compare(words.checkSaid(elixir).words, "")
        compare(words.nothingAnsweredAt("http://192.168.1.10:44301"), "Nothing answered at 192.168.1.10.")
        compare(words.checkSaid(null).words, "")
    }

    // ---- the online account: its own JSON read by its code ----

    function test_online_said() {
        var wrong = words.onlineSaid("{\"code\":\"unauthorized\",\"message\":\"invalid credentials\"}")
        compare(wrong.field, "password")
        compare(wrong.words, "That email and password don't match.")
        var taken = words.onlineSaid("{\"code\":\"conflict\",\"message\":\"email already registered\"}")
        compare(taken.field, "email")
        compare(taken.words, "This email already has an account.")
        var others = ["Connection refused", "Unexpected login response.", "Base URL is not set.",
                      "Invalid JSON: illegal value", "<html>Bad gateway</html>",
                      "[1,2]", "", "{\"code\":5}", "{\"code\":\"\"}", "null"]
        for (var i = 0; i < others.length; ++i) {
            compare(words.onlineSaid(others[i]).field, "", others[i])
            compare(words.onlineSaid(others[i]).words, "Your online account isn't answering.", others[i])
        }
        compare(words.onlineSaid(undefined).words, "Your online account isn't answering.")
        compare(words.onlineDone, "Signed in to your online account.")
    }
    // The online account answered, with a refusal the card does not know: it did answer.
    function test_online_said_a_refusal_it_does_not_know() {
        var bodies = ["{\"code\":\"bad_request\",\"message\":\"email and password are required\"}",
                      "{\"code\":\"internal_error\",\"message\":\"database unavailable\"}",
                      "{\"code\":\"forbidden\"}"]
        for (var i = 0; i < bodies.length; ++i) {
            var signIn = words.onlineSaid(bodies[i], "signIn")
            compare(signIn.field, "", bodies[i])
            compare(signIn.words, "Your online account couldn't sign you in.", bodies[i])
            var create = words.onlineSaid(bodies[i], "create")
            compare(create.field, "", bodies[i])
            compare(create.words, "Your online account couldn't create the account.", bodies[i])
        }
        // the two it knows keep their fields whichever press it was
        compare(words.onlineSaid("{\"code\":\"unauthorized\",\"message\":\"invalid credentials\"}", "create").field, "password")
        compare(words.onlineSaid("{\"code\":\"conflict\",\"message\":\"email already registered\"}", "signIn").field, "email")
        // nothing that the account itself said is still "isn't answering"
        compare(words.onlineSaid("Connection refused", "create").words, "Your online account isn't answering.")
    }

    // ---- the online account's list on the card ----

    // Settings' two sentences that send the person elsewhere become the card's own; every other
    // line of Settings' list is shown as Settings says it.
    function test_account_lines_say_the_card_s_own_words() {
        controlPlaneClient.authToken = "online"
        settings.take("Registry fetch failed: {\"code\":\"unauthorized\",\"message\":\"invalid or expired token\"}")
        compare(words.accountLine(settings.accountEmptyWords),
                "Your sign-in to the online account has run out. Sign in to it again under More options.")
        settings.askAccount()
        compare(words.accountLine(settings.accountEmptyWords), "The online account's address is not set. It is under More options.")
        settings.take("Registry fetch failed: boom")
        compare(words.accountLine(settings.accountEmptyWords), settings.accountEmptyWords)
        compare(words.accountLine(settings.accountEmptyWords), "Could not get the servers on your online account.")
        settings.take("Found 0 registry server(s).")
        compare(words.accountLine(settings.accountEmptyWords), "No servers are saved to your online account.")
        compare(words.accountLine(""), "")
        controlPlaneClient.authToken = ""
    }

    // ---- every fixed string, by its name ----

    function test_fixed_words() {
        var fixed = {
            emailLabel:"Email", emailPlaceholder: "name@example.com", passwordLabel: "Password",
            showPassword: "Show password", hidePassword: "Hide password",
            forgot: "Forgot password?", createLink: "Create an account", differentServer: "Use a different server",
            enterEmail: "Enter your email.", enterPassword: "Enter your password.",
            wrongPassword: "That email and password don't match.", tooShort: "Use at least 8 characters.",
            atLeast8: "At least 8 characters", emailTaken: "This email already has an account.",
            notElixir: "That address doesn't look like an Elixir server.",
            serverChanged: "The server changed. Sign in again.",
            back: "Back", chooseServer: "Choose a server.", findServer: "Find your Elixir server.",
            homeGroup: "Servers at home", accountGroup: "Servers on your online account",
            lookAgain: "Look again", typeAddress: "Or type its address",
            addressLabel: "Server address", addressPlaceholder: "192.168.1.10:44301",
            homeLooking: "Looking for servers at home…", homeNone: "No servers found at home.",
            accountRanOut: "Your sign-in to the online account has run out. Sign in to it again under More options.",
            accountNoAddress: "The online account's address is not set. It is under More options.",
            onlineRefusedSignIn: "Your online account couldn't sign you in.",
            onlineRefusedCreate: "Your online account couldn't create the account.",
            moreOptions: "More options", fewerOptions: "Fewer options",
            reachTitle: "How to reach the server", reachHelp: "Automatic works at home and away.",
            onlineTitle: "Sign in to your online account",
            onlineHelp: "It finds your servers when you are away from home.",
            onlineAddressLabel: "Online account address", onlineNotAnswering: "Your online account isn't answering.",
            onlineDone: "Signed in to your online account.",
            alreadyHave: "I already have an account",
            newPasswordTitle: "Choose a new password.", newPasswordLabel: "New password",
            haveCode: "Have a reset code?", codeLabel: "Reset code", codePlaceholder: "Type or paste the code",
            resetFailed: "That reset didn't work. Start again.", resetRanOut: "This reset ran out. Start again.",
            passwordChanged: "Password changed. Sign in with your new password.",
            welcomeBack: "Welcome back.", thisComputer: "This computer", inUse: "In use"
        }
        for (var name in fixed) {
            compare(words[name], fixed[name], name)
        }
    }

    // The two lines of the home list the card says by its own timer are word for word Settings'
    // own (the card shows Settings' problem lines and its online list's lines as Settings says
    // them, so they are not kept here a second time).
    function test_list_lines_are_settings_own() {
        compare(settings.homeEmptyWords === words.homeNone || settings.homeEmptyWords === words.homeLooking, true)
        compare(words.homeNone, "No servers found at home.")
        compare(words.homeLooking, "Looking for servers at home…")
        var copies = ["brand", "homeCannot", "homeFailed", "accountLooking", "accountNone", "accountFailed"]
        for (var i = 0; i < copies.length; ++i) {
            compare(words[copies[i]], undefined, copies[i] + " is Settings' to say, not copied here")
        }
        // the address field's name for a screen reader stays for the face to use
        compare(words.addressLabel, "Server address")
    }

    // ---- never a word a person must not see, and never the server's or Qt's text ----

    readonly property var forbidden: [/\bendpoints?\b/i, /\burls?\b/i, /\btokens?\b/i, /\bsessions?\b/i,
        /\bcredentials?\b/i, /\bauthenticat/i, /\bregistry\b/i, /\bcontrol plane\b/i, /\blan\b/i,
        /\bwan\b/i, /\bbase url\b/i, /\bmdns\b/i, /\bprobe/i]

    function check(text, where) {
        verify(typeof text === "string", where + " gives text")
        for (var i = 0; i < forbidden.length; ++i) {
            verify(!forbidden[i].test(text), where + " says \"" + text + "\"")
        }
    }

    function test_never_a_forbidden_word_and_never_the_servers_text() {
        var all = []
        function take(text, where) { all.push([text, where]) }
        for (var key in words) {
            if (typeof words[key] === "string" && key !== "objectName") {
                take(words[key], key)
            }
        }
        var names = ["Living Room Server", "", "Studio Server"]
        var addresses = ["http://192.0.2.10:44301", "", "https://media.example.test:8443/"]
        var kinds = ["signIn", "createAccount", "resetStart", "resetComplete", "other"]
        var messages = ["invalid credentials", "email and password are required", "sign-up is closed",
                        "email required and password must be at least 8 characters", "email already registered",
                        "email is required", "invalid token", "token already used", "token expired",
                        "new password must be at least 8 characters", "invalid device or client metadata",
                        "invalid refresh token or account session", "authentication service unavailable",
                        "Unexpected login response.", "Unexpected account-session response.",
                        "Connection refused", "Invalid JSON: illegal value", "Session expired"]
        var shapes = [
            { status: 0, answered: false }, { status: 200, answered: true, readable: true },
            { status: 200, answered: true, readable: false }, { status: 302, answered: true },
            { status: 400, code: "bad_request", answered: true, readable: true },
            { status: 401, code: "unauthorized", answered: true, readable: true },
            { status: 403, code: "forbidden", answered: true, readable: true },
            { status: 404, code: "not_found", answered: true, readable: true },
            { status: 409, code: "conflict", answered: true, readable: true },
            { status: 500, code: "internal_error", answered: true, readable: true },
            { status: 502, answered: true }, { cancelled: true }, { stage: "session", status: 401, answered: true, readable: true },
            { status: 403, code: "signup_closed", answered: true, readable: true },
            { status: 403, code: "setup_code_required", answered: true, readable: true },
            { status: 403, code: "setup_code_wrong", answered: true, readable: true },
            { status: 429, code: "too_many_tries", answered: true, readable: true, retryAfterSeconds: 120 },
            { status: 429, answered: true }
        ]
        for (var k = 0; k < kinds.length; ++k) {
            for (var s = 0; s < shapes.length; ++s) {
                for (var m = 0; m < messages.length; ++m) {
                    var fields = { kind: kinds[k], message: messages[m] }
                    for (var f in shapes[s]) {
                        fields[f] = shapes[s][f]
                    }
                    for (var n = 0; n < names.length; ++n) {
                        var got = words.said(detail(fields), names[n], addresses[n])
                        var where = "said(" + JSON.stringify(fields) + ")"
                        take(got.words, where)
                        take(got.actionWords, where + ".actionWords")
                        verify(["", "email", "password", "address", "code", "newPassword", "setupCode"].indexOf(got.field) >= 0, where + " field " + got.field)
                        verify(got.words.indexOf(messages[m]) < 0, where + " shows the server's text")
                    }
                }
            }
        }
        for (var n2 = 0; n2 < names.length; ++n2) {
            take(words.gaveUp(names[n2], addresses[n2]).words, "gaveUp")
            take(words.restoring(names[n2], addresses[n2]), "restoring")
            take(words.keptUnanswered(names[n2], addresses[n2]), "keptUnanswered")
            take(words.welcomeLine("sam@example.test", names[n2], addresses[n2]), "welcomeLine")
            take(words.welcomeLine("", names[n2], addresses[n2]), "welcomeLine")
            var faces = ["signin", "server", "create", "password"]
            for (var fc = 0; fc < faces.length; ++fc) {
                take(words.faceLine(faces[fc], "", names[n2], addresses[n2], n2 === 1), "faceLine")
            }
        }
        var noticeKinds = ["signedOut", "online", "passwordChanged", "", "Session expired"]
        for (var nk = 0; nk < noticeKinds.length; ++nk) {
            take(words.noticeWords(noticeKinds[nk]), "noticeWords")
        }
        var buttons = ["signIn", "create", "resetStart", "resetComplete", "continue", "onlineSignIn", "onlineCreate", "x"]
        var states = ["", "busy", "done"]
        for (var b = 0; b < buttons.length; ++b) {
            for (var st = 0; st < states.length; ++st) {
                take(words.buttonWords(buttons[b], states[st]), "buttonWords")
            }
        }
        var rowStates = ["answers", "checking", "notAnswering", "noAddress", "x"]
        for (var r = 0; r < rowStates.length; ++r) {
            take(words.stateWords(rowStates[r]), "stateWords")
        }
        take(words.whereWords("lan"), "whereWords"); take(words.whereWords("wan"), "whereWords")
        take(words.rowDetail("http://192.0.2.10:44301", "lan"), "rowDetail")
        var actions = ["tryAgain", "differentServer", "signInInstead", ""]
        for (var a = 0; a < actions.length; ++a) {
            take(words.actionWords(actions[a]), "actionWords")
        }
        var checks = [{ answered: false, address: "http://192.168.1.10" }, { answered: true, isElixir: false, address: "http://x" },
                      { answered: true, isElixir: true, address: "http://x" }]
        for (var c = 0; c < checks.length; ++c) {
            take(words.checkSaid(checks[c]).words, "checkSaid")
        }
        var bodies = ["{\"code\":\"unauthorized\",\"message\":\"invalid credentials\"}", "{\"code\":\"conflict\"}",
                      "{\"code\":\"signup_closed\",\"message\":\"sign-up is closed\"}",
                      "{\"code\":\"bad_request\",\"message\":\"invalid token\"}",
                      "Base URL is not set.", "Authentication expired."]
        for (var o = 0; o < bodies.length; ++o) {
            var presses = ["signIn", "create"]
            for (var p = 0; p < presses.length; ++p) {
                var online = words.onlineSaid(bodies[o], presses[p])
                take(online.words, "onlineSaid")
                verify(online.words.indexOf(bodies[o]) < 0)
            }
        }
        verify(all.length > 3000)
        for (var t = 0; t < all.length; ++t) {
            check(all[t][0], all[t][1])
        }
    }

    // The part has no state: the same question always gives the same answer, and nothing it is
    // asked changes it.
    function test_it_keeps_nothing() {
        var one = words.said(refusal("signIn", 401, "unauthorized", "invalid credentials"), "Living Room Server", "")
        words.said(detail({ cancelled: true }), "X", "")
        var two = words.said(refusal("signIn", 401, "unauthorized", "invalid credentials"), "Living Room Server", "")
        compare(JSON.stringify(one), JSON.stringify(two))
        verify(!words.visible)
    }

    // ---- a reset started without a code, the set-up code, too many tries ----

    function test_said_the_three_sign_up_refusals_by_their_code() {
        // signup_closed: under no field, whatever else the answer says
        expectSaid(words.said(refusal("createAccount", 403, "signup_closed", "sign-up is closed"), "Living Room Server", ""),
                   "", "This server isn't taking new accounts. Ask the person who runs it.")
        // setup_code_required: the field is asked for; its line is the face's, not an error
        expectSaid(words.said(refusal("createAccount", 403, "setup_code_required", "a set-up code is required"), "Living Room Server", ""),
                   "setupCode", "")
        expectSaid(words.said(refusal("createAccount", 403, "setup_code_wrong", "wrong set-up code"), "Living Room Server", ""),
                   "setupCode", "That set-up code isn't right.")
        // only for a new account
        compare(words.said(refusal("signIn", 403, "setup_code_wrong", "wrong set-up code"), "Living Room Server", "").field, "")
    }

    function test_said_too_many_tries_with_the_wait_in_words_data() {
        return [
            { tag: "no wait given", seconds: undefined, words: "Too many tries. Wait a moment and try again." },
            { tag: "0 s", seconds: 0, words: "Too many tries. Wait a moment and try again." },
            { tag: "1 s", seconds: 1, words: "Too many tries. Wait 1 second and try again." },
            { tag: "30 s", seconds: 30, words: "Too many tries. Wait 30 seconds and try again." },
            { tag: "59 s", seconds: 59, words: "Too many tries. Wait 59 seconds and try again." },
            { tag: "60 s", seconds: 60, words: "Too many tries. Wait 1 minute and try again." },
            { tag: "61 s", seconds: 61, words: "Too many tries. Wait 2 minutes and try again." },
            { tag: "120 s", seconds: 120, words: "Too many tries. Wait 2 minutes and try again." },
            { tag: "900 s", seconds: 900, words: "Too many tries. Wait 15 minutes and try again." },
            { tag: "3600 s", seconds: 3600, words: "Too many tries. Wait 60 minutes and try again." },
            { tag: "3601 s", seconds: 3601, words: "Too many tries. Wait 2 hours and try again." },
            { tag: "7200 s", seconds: 7200, words: "Too many tries. Wait 2 hours and try again." },
            { tag: "86399 s", seconds: 86399, words: "Too many tries. Wait 24 hours and try again." },
            { tag: "86400 s", seconds: 86400, words: "Too many tries. Wait a day and try again." },
            { tag: "a week", seconds: 604800, words: "Too many tries. Wait a day and try again." },
            { tag: "not whole", seconds: 2.5, words: "Too many tries. Wait a moment and try again." }
        ]
    }
    function test_said_too_many_tries_with_the_wait_in_words(data) {
        var kinds = ["signIn", "createAccount", "resetStart", "resetComplete"]
        for (var i = 0; i < kinds.length; ++i) {
            var fields = { kind: kinds[i], status: 429, code: "too_many_tries", message: "too many tries",
                           answered: true, readable: true }
            if (data.seconds !== undefined) {
                fields.retryAfterSeconds = data.seconds
            }
            expectSaid(words.said(detail(fields), "Living Room Server", ""), "", data.words)
        }
        // an answer that is not the server's own says the same
        expectSaid(words.said(detail({ kind: "signIn", status: 429, answered: true, readable: false }), "", ""),
                   "", "Too many tries. Wait a moment and try again.")
    }

    function test_the_words_of_a_reset_without_a_code_and_the_set_up_code() {
        var fixed = {
            resetCodeAsk: "Ask the person who runs this server for a reset code.",
            setupCodeLabel: "Set-up code",
            setupCodeLine: "This server has no account yet. Type the set-up code shown on the server's computer when it starts.",
            setupCodeWrong: "That set-up code isn't right.",
            setupCodeEmpty: "Type the set-up code.",
            signupClosed: "This server isn't taking new accounts. Ask the person who runs it.",
            classicFirstAccount: "Switch to the new look to make the first account."
        }
        for (var name in fixed) {
            compare(words[name], fixed[name], name)
        }
        compare(words.tooManyTries(120), "Too many tries. Wait 2 minutes and try again.")
    }

    // The online account's "Create online account" refused because it takes no new accounts.
    function test_online_said_sign_up_closed() {
        var got = words.onlineSaid('{"code":"signup_closed","message":"sign-up is closed"}', "create")
        compare(got.field, "")
        compare(got.words, "This server isn't taking new accounts. Ask the person who runs it.")
    }
    // The online account's sign-in and new account refused for too many tries.
    function test_online_said_too_many_tries() {
        var actions = ["signIn", "create"]
        for (var i = 0; i < actions.length; ++i) {
            var got = words.onlineSaid('{"code":"too_many_tries","message":"too many tries"}', actions[i])
            compare(got.field, "", actions[i])
            compare(got.words, "Too many tries. Wait a moment and try again.", actions[i])
        }
    }
}
