import QtQuick
import QtTest
import "../../src/qml/views" as Views

// The sign-in screen: Enter signs in, the button that was used shows busy, and nothing is sent
// twice. A click still sends exactly what it always sent.
TestCase {
    id: testCase
    name: "ConnectSignIn"
    when: windowShown

    Window {
        id: testWindow
        width: 1180
        height: 800
        visible: true

        Item {
            id: host
            anchors.fill: parent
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
        property var logins: []
        property var signups: []
        signal loginSucceeded()
        signal loginFailed(string error)
        signal requestFailed(string endpoint, string error)
        signal passwordResetStarted(string token, string expiresAt)
        signal passwordResetCompleted()
        signal passwordResetFailed(string error)
        function login(email, password) { logins = logins.concat([{ email: email, password: password }]) }
        function signup(email, password) { signups = signups.concat([{ email: email, password: password }]) }
        function fetchLibrary() {}
        function startPasswordReset(email) {}
        function completePasswordReset(token, password) {}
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
    property var email: null
    property var password: null
    property var signIn: null

    function init() {
        sessionManager.baseUrl = "http://127.0.0.1:9"
        sessionManager.email = ""
        apiClient.logins = []
        apiClient.signups = []
        view = createTemporaryObject(viewComponent, host, { width: host.width, height: host.height })
        verify(view)
        email = findChild(view, "connectAccountEmail")
        password = findChild(view, "connectAccountPassword")
        signIn = findChild(view, "connectSignIn")
        verify(email && password && signIn)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function findWhere(item, test) {
        if (!item) return null
        if (test(item)) return item
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) {
            const hit = findWhere(kids[i], test)
            if (hit) return hit
        }
        return null
    }

    function buttonNamed(text) {
        return findWhere(view, function(item) { return item.text === text && item.variant !== undefined })
    }

    function fill(emailText, passwordText) {
        email.text = emailText
        password.text = passwordText
    }

    function pressIn(field, key) {
        field.forceActiveFocus()
        tryCompare(field, "activeFocus", true)
        keyClick(key)
    }

    function test_enter_in_the_password_field_signs_in_once() {
        fill("sam@example.test", "sample-password")
        pressIn(password, Qt.Key_Return)
        compare(apiClient.logins.length, 1)
        compare(apiClient.logins[0].email, "sam@example.test")
        compare(apiClient.logins[0].password, "sample-password")
        compare(view.statusText, "Signing in...")
        compare(signIn.busy, true)
        compare(signIn.enabled, true)
        compare(signIn.text, "Sign in")

        // Nothing more is sent while that sign-in is on its way: not by Enter, not by a click.
        keyClick(Qt.Key_Return)
        mouseClick(signIn)
        compare(apiClient.logins.length, 1)
        compare(view.statusText, "Signing in...")

        apiClient.loginFailed("wrong password")
        compare(signIn.busy, false)
        compare(view.statusText, "Login failed: wrong password")
        pressIn(password, Qt.Key_Return)
        compare(apiClient.logins.length, 2)
    }

    function test_only_plain_enter_signs_in() {
        fill("sam@example.test", "sample-password")
        password.forceActiveFocus()
        tryCompare(password, "activeFocus", true)
        keyClick(Qt.Key_Return, Qt.ShiftModifier)
        keyClick(Qt.Key_Return, Qt.ControlModifier)
        keyClick(Qt.Key_Return, Qt.AltModifier)
        compare(apiClient.logins.length, 0)

        // A held key does not sign in again and again.
        const held = { isAutoRepeat: true, accepted: false, modifiers: Qt.NoModifier }
        view.submitFromKeyboard(held)
        compare(held.accepted, true)
        compare(apiClient.logins.length, 0)

        // An email of nothing but spaces counts as empty.
        fill("   ", "sample-password")
        pressIn(password, Qt.Key_Return)
        compare(apiClient.logins.length, 0)
        tryCompare(email, "activeFocus", true)
    }

    function test_the_buttons_work_again_when_no_answer_comes() {
        fill("sam@example.test", "sample-password")
        const giveUp = findChild(view, "accountAuthGiveUp")
        verify(giveUp)
        compare(giveUp.interval, 30000)
        compare(giveUp.running, false)
        mouseClick(signIn)
        compare(giveUp.running, true)
        compare(signIn.busy, true)
        giveUp.triggered()
        compare(signIn.busy, false)
        compare(view.statusText, "Still no answer from the server. You can try again.")
        mouseClick(signIn)
        compare(apiClient.logins.length, 2)
    }

    function test_a_failed_request_elsewhere_does_not_end_busy() {
        // Other account requests report through requestFailed too; only a sign-in result ends busy.
        fill("sam@example.test", "sample-password")
        mouseClick(signIn)
        apiClient.requestFailed("/api/v1/auth/refresh", "offline")
        compare(view.statusText, "Request failed: offline")
        compare(signIn.busy, true)
        apiClient.loginFailed("offline")
        compare(signIn.busy, false)
    }

    function test_keypad_enter_and_the_email_field_sign_in_too() {
        fill("sam@example.test", "sample-password")
        pressIn(password, Qt.Key_Enter)
        compare(apiClient.logins.length, 1)
        apiClient.loginFailed("no")
        pressIn(email, Qt.Key_Return)
        compare(apiClient.logins.length, 2)
    }

    function test_enter_with_a_field_empty_sends_nothing_and_moves_on() {
        fill("sam@example.test", "")
        pressIn(email, Qt.Key_Return)
        compare(apiClient.logins.length, 0)
        tryCompare(password, "activeFocus", true)

        fill("", "sample-password")
        pressIn(password, Qt.Key_Return)
        compare(apiClient.logins.length, 0)
        tryCompare(email, "activeFocus", true)
    }

    function test_a_click_sends_what_it_always_sent() {
        // Empty fields still go to the server on a click, as before; the server answers.
        mouseClick(signIn)
        compare(apiClient.logins.length, 1)
        compare(apiClient.logins[0].email, "")
        compare(apiClient.logins[0].password, "")
        compare(view.statusText, "Signing in...")
    }

    function test_create_account_shares_the_guard_and_shows_its_own_busy() {
        fill("riley@example.test", "sample-password")
        const create = buttonNamed("Create account")
        verify(create)
        mouseClick(create)
        compare(apiClient.signups.length, 1)
        compare(apiClient.signups[0].email, "riley@example.test")
        compare(view.statusText, "Creating account...")
        compare(create.busy, true)
        compare(signIn.busy, false)
        mouseClick(signIn)
        mouseClick(create)
        compare(apiClient.logins.length, 0)
        compare(apiClient.signups.length, 1)
        apiClient.loginFailed("email already used")
        compare(create.busy, false)
    }

    function test_busy_ends_when_the_server_address_changes() {
        fill("sam@example.test", "sample-password")
        mouseClick(signIn)
        compare(signIn.busy, true)
        sessionManager.baseUrl = "http://127.0.0.1:10"
        compare(signIn.busy, false)
        compare(view.statusText, "The server address changed. Sign in again.")
        mouseClick(signIn)
        compare(apiClient.logins.length, 2)
    }

    function test_busy_ends_on_success() {
        fill("sam@example.test", "sample-password")
        mouseClick(signIn)
        compare(view.accountAuthBusy, true)
        apiClient.loginSucceeded()
        compare(view.accountAuthBusy, false)
        compare(view.statusText, "Login successful. Preparing Elixir...")
    }

    function test_enter_in_the_address_field_does_not_sign_in() {
        fill("sam@example.test", "sample-password")
        const address = findWhere(view, function(item) { return item.placeholderText === "http://192.168.1.10:44301" })
        verify(address)
        pressIn(address, Qt.Key_Return)
        compare(apiClient.logins.length, 0)
    }
}
