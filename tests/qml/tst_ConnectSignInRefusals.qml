import QtQuick
import QtTest
import "../../src/qml/views" as Views

// The classic sign-in screen and a server's answers: a reset's start that hands back no code,
// sign-up's three refusals, and too many tries. Its one line, and the reset dialog's line, say
// the Welcome card's own sentences, and its one line shows a refusal in the error colour. The
// stand-in tells the three signals of a refusal in the C++'s order (emitRequestError): the call's
// own, requestFailedDetailed, then requestFailed.
TestCase {
    id: testCase
    name: "ConnectSignInRefusals"
    when: windowShown

    Window {
        id: testWindow
        width: 1180
        height: 800
        visible: true
        // The classic frame the screen sits in: its request for the new look.
        Item {
            id: host
            objectName: "classicFrame"
            anchors.fill: parent
            signal lookRequested(bool glasshouse)
        }
    }

    QtObject {
        id: sessionManager
        property string baseUrl: "http://127.0.0.1:9"
        property string email: ""
        property string networkType: "auto"
        property string registryUrl: ""
        property string selectedServerId: ""
        property string controlPlaneEmail: ""
        function clearControlPlaneAuth() {}
    }

    QtObject {
        id: apiClient
        property var signups: []
        signal loginSucceeded()
        signal loginFailed(string error)
        signal requestFailed(string endpoint, string error)
        signal requestFailedDetailed(string endpoint, var error)
        signal passwordResetStarted(string token, string expiresAt)
        signal passwordResetCompleted()
        signal passwordResetFailed(string error)
        function login(email, password) {}
        function signup(email, password) { signups = signups.concat([arguments.length]) }
        function fetchLibrary() {}
        function startPasswordReset(email) {}
        function completePasswordReset(token, password) {}
        // A refusal as ApiClient tells it.
        function refuse(path, status, code, message, retryAfterSeconds) {
            var error = { endpoint: path, status: status, code: code, message: message }
            if (retryAfterSeconds !== undefined) {
                error.retryAfterSeconds = retryAfterSeconds
            }
            if (path.indexOf("/api/v1/auth/reset/") === 0) {
                passwordResetFailed(message)
            } else {
                loginFailed(message)
            }
            requestFailedDetailed(path, error)
            requestFailed(path, message)
        }
    }

    QtObject {
        id: controlPlaneClient
        property string authToken: ""
        signal loginSucceeded()
        signal loginFailed(string error)
        signal requestFailed(string endpoint, string error)
        signal authExpired(string message)
        function login(email, password) {}
        function signup(email, password) {}
        // A refusal as ControlPlaneClient tells it: its raw body on both signals.
        function refuse(path, body) {
            loginFailed(body)
            requestFailed(path, body)
        }
    }

    QtObject {
        id: serverDiscovery
        property ListModel mdnsModel: ListModel {}
        property ListModel registryModel: ListModel {}
        property string statusMessage: ""
        function refreshMdns() {}
        function refreshRegistry() {}
        function probeAll() {}
    }

    Component {
        id: viewComponent
        Views.ConnectServerView {}
    }

    property var view: null
    SignalSpy { id: lookSpy; target: host; signalName: "lookRequested" }

    function init() {
        apiClient.signups = []
        lookSpy.clear()
        view = createTemporaryObject(viewComponent, host, { width: host.width, height: host.height })
        verify(view)
        findChild(view, "connectAccountEmail").text = "sam@example.test"
        findChild(view, "connectAccountPassword").text = "harbour77"
    }

    function buttonSaying(words) {
        var found = null
        function walk(item) {
            if (found !== null) return
            if (item.text === words && item.clicked !== undefined) { found = item; return }
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(view)
        verify(found !== null, "a button saying " + words)
        return found
    }
    // The line as a person sees it, and its colour.
    function line() { return findChild(view, "connectStatusLine") }
    function calmColour() {
        view.statusText = "Signing in..."
        return String(line().color)
    }
    function errorColour() {
        view.statusText = "Request failed: something"
        return String(line().color)
    }

    // No code handed back: the field a person types the code into keeps what is in it, and the
    // line says where the code comes from.
    function test_a_reset_started_without_a_code() {
        var field = findChild(view, "connectResetCode")
        verify(field !== null, "the dialog's code field")
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        mouseClick(buttonSaying("Forgot password?"))
        tryVerify(function() { return field.visible && field.width > 0 }, 2000, "the dialog is open")
        mouseClick(field)
        tryVerify(function() { return field.activeFocus })
        var typed = "typed-by-hand"
        for (var i = 0; i < typed.length; ++i) keyClick(typed.charAt(i))
        compare(field.text, typed)
        apiClient.passwordResetStarted("", "")
        compare(field.text, "typed-by-hand", "the field is not emptied")
        compare(view.resetStatusText, "Ask the person who runs this server for a reset code.")
        // With a code handed back (a server that hands the code back), as before.
        apiClient.passwordResetStarted("8c1e6f2a-4b3d-4e5f-9a70-000000000001", "2026-11-29T12:00:00Z")
        compare(field.text, "8c1e6f2a-4b3d-4e5f-9a70-000000000001")
        compare(view.resetStatusText, "Reset token generated. Expires at 2026-11-29T12:00:00Z")
    }

    // The reset dialog speaks of a reset code.
    function test_the_reset_dialog_s_words() {
        compare(findChild(view, "connectResetIntro").text, "Start a reset, then type the reset code and a new password.")
        compare(findChild(view, "connectResetCode").placeholderText, "Reset code")
    }

    // Sign-up's refusals in the line. "Create account" sends no set-up code.
    function test_sign_up_refusals_data() {
        return [
            { tag: "closed", code: "signup_closed",
              words: "This server isn't taking new accounts. Ask the person who runs it." },
            { tag: "a set-up code needed", code: "setup_code_required",
              words: "Switch to the new look to make the first account." },
            { tag: "a wrong set-up code", code: "setup_code_wrong", words: "That set-up code isn't right." }
        ]
    }
    function test_sign_up_refusals(data) {
        view.submitSignUp()
        compare(apiClient.signups, [2], "the same call as before, with no set-up code")
        var error = errorColour(), calm = calmColour()
        verify(error !== calm)
        apiClient.refuse("/api/v1/auth/signup", 403, data.code, "refused")
        compare(view.statusText, data.words)
        compare(line().text, data.words)
        compare(String(line().color), error, "in the error colour")
        compare(view.accountAuthBusy, false)
    }

    // The first account: beside the line, and only while it shows, a quiet "Try the new look"
    // that asks the frame for the new look as the sidebar's does.
    function test_try_the_new_look_beside_the_first_account_line() {
        var button = findChild(view, "connectTryNewLook")
        verify(button !== null)
        verify(!button.visible, "not before")
        view.submitSignUp()
        apiClient.refuse("/api/v1/auth/signup", 403, "signup_closed", "refused")
        verify(!button.visible, "not for another refusal")
        view.submitSignUp()
        apiClient.refuse("/api/v1/auth/signup", 403, "setup_code_required", "refused")
        compare(view.statusText, "Switch to the new look to make the first account.")
        tryVerify(function() { return button.visible && button.width > 0 && button.height > 0 })
        compare(button.text, "Try the new look")
        compare(button.variant, "ghost")
        var b = button.mapToItem(view, 0, 0), l = line().mapToItem(view, 0, 0)
        verify(Math.abs((b.y + button.height / 2) - (l.y + line().height / 2)) <= button.height, "beside the line")
        mouseClick(button)
        compare(lookSpy.count, 1)
        compare(lookSpy.signalArguments[0][0], true, "the new look")
        view.submitSignIn()
        verify(!button.visible, "gone with the line")
    }

    // Too many tries, with the wait in words, in the line and in the reset dialog's line.
    function test_too_many_tries_data() {
        return [
            { tag: "sign-in, 30 s", path: "/api/v1/auth/login", wait: 30, words: "Too many tries. Wait 30 seconds and try again." },
            { tag: "sign-in, no wait", path: "/api/v1/auth/login", wait: undefined, words: "Too many tries. Wait a moment and try again." },
            { tag: "new account, 120 s", path: "/api/v1/auth/signup", wait: 120, words: "Too many tries. Wait 2 minutes and try again." }
        ]
    }
    function test_too_many_tries(data) {
        var error = errorColour()
        view.submitSignIn()
        apiClient.refuse(data.path, 429, "too_many_tries", "too many tries", data.wait)
        compare(view.statusText, data.words)
        compare(String(line().color), error, "in the error colour")
    }
    function test_too_many_tries_in_the_reset_dialog() {
        apiClient.refuse("/api/v1/auth/reset/complete", 429, "too_many_tries", "too many tries", 61)
        compare(view.resetStatusText, "Too many tries. Wait 2 minutes and try again.")
        compare(view.statusText, "Too many tries. Wait 2 minutes and try again.", "the screen's line says the same")
        apiClient.refuse("/api/v1/auth/reset/start", 429, "too_many_tries", "too many tries", 1)
        compare(view.resetStatusText, "Too many tries. Wait 1 second and try again.")
        compare(view.statusText, "Too many tries. Wait 1 second and try again.")
    }

    // A line set otherwise after a refusal is in the colour it always had.
    function test_the_error_colour_goes_with_the_refusal() {
        var calm = calmColour()
        view.submitSignIn()
        apiClient.refuse("/api/v1/auth/login", 429, "too_many_tries", "too many tries", 30)
        verify(String(line().color) !== calm)
        view.submitSignIn()
        compare(view.statusText, "Signing in...")
        compare(String(line().color), calm, "calm again")
    }

    // The online account's "Create control account" refused because it takes no new accounts.
    function test_create_control_account_closed() {
        controlPlaneClient.refuse("/api/v1/auth/signup", '{"code":"signup_closed","message":"sign-up is closed"}')
        compare(view.controlPlaneStatusText, "This server isn't taking new accounts. Ask the person who runs it.")
        controlPlaneClient.refuse("/api/v1/auth/signup", '{"code":"conflict","message":"email already registered"}')
        compare(view.controlPlaneStatusText, 'Control plane error: {"code":"conflict","message":"email already registered"}', "anything else as before")
    }

    // Anything else says what it said before.
    function test_other_refusals_as_before() {
        view.submitSignIn()
        apiClient.refuse("/api/v1/auth/login", 401, "unauthorized", "invalid credentials")
        compare(view.statusText, "Request failed: invalid credentials")
        apiClient.refuse("/api/v1/auth/reset/complete", 400, "bad_request", "invalid token")
        compare(view.resetStatusText, "Reset failed: invalid token")
        // a refusal's words are used once: the next failure without them is as before
        apiClient.refuse("/api/v1/auth/signup", 403, "signup_closed", "refused")
        apiClient.requestFailed("/api/v1/auth/login", "Connection refused")
        compare(view.statusText, "Request failed: Connection refused")
    }
}
