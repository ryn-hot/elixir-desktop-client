import QtQuick
import ".."

// The create-an-account face of the Welcome card: Email, Password with "At least 8 characters"
// under it and its eye, "Create account", and "I already have an account". A taken email is said
// under Email with "Sign in instead". Once the server asks for the first account's set-up code,
// a "Set-up code" field under Password, with its quiet line under it; while it is asked for,
// "At least 8 characters" and "I already have an account" are not shown. It shows what `store`
// says, takes every word from `text`, and sends every action to the store. A field's first text
// is read from the store once.
Item {
    id: face
    objectName: "createFace"

    property var store: null
    property var text: null
    // False while the face fades out: it no longer moves the keyboard.
    property bool live: true

    readonly property bool held: !!store && (store.busy !== "" || store.done !== "")
    readonly property bool linksLive: !!store && store.linksLive
    readonly property bool setupAsked: !!store && store.setupCodeAsked === true

    implicitWidth: 340
    implicitHeight: column.implicitHeight

    // Enter in either field does what the big button does (as on the sign-in face).
    function enter(event) {
        if (composing() || (event.modifiers & ~Qt.KeypadModifier)) {
            event.accepted = false
            return
        }
        event.accepted = true
        if (!event.isAutoRepeat) {
            store.submit()
        }
    }
    function composing() {
        return inputIn(emailField).inputMethodComposing === true
            || inputIn(passwordField).inputMethodComposing === true
            || inputIn(setupCodeField).inputMethodComposing === true
    }
    function inputIn(field) {
        var found = null
        function walk(item) {
            if (found !== null) return
            if (item !== field && item.inputMethodComposing !== undefined) { found = item; return }
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(field)
        return found || ({})
    }
    function focusFirst() {
        if (!live) return
        if (emailField.text.trim() === "") emailField.takeFocus()
        else passwordField.takeFocus()
    }
    function take(field, select) {
        var target = field === "email" ? emailField : field === "password" ? passwordField
                   : field === "setupCode" ? setupCodeField : null
        if (!target || !live) return
        target.takeFocus()
        if (select) target.selectAll()
    }

    Connections {
        target: face.store
        function onFocusWanted(field, select) { face.take(field, select) }
        function onFieldsCleared() {
            passwordField.text = ""
            setupCodeField.text = String(face.store.setupCode)
        }
        function onSetupCodeChanged() { if (!face.setupAsked) setupCodeField.text = String(face.store.setupCode) }
    }
    // The field gone: what it held goes with it.
    onSetupAskedChanged: if (!setupAsked && store) setupCodeField.text = String(store.setupCode)
    Component.onCompleted: {
        if (store) {
            emailField.text = String(store.email)
            passwordField.text = String(store.password)
            setupCodeField.text = String(store.setupCode)
        }
        focusSoon.start()
    }
    Timer { id: focusSoon; interval: 0; onTriggered: face.focusFirst() }

    Column {
        id: column
        width: parent.width

        Field {
            id: emailField
            objectName: "createEmail"
            width: parent.width; fieldH: 40
            label: face.text ? face.text.emailLabel : ""
            placeholder: face.text ? face.text.emailPlaceholder : ""
            error: face.store ? face.store.emailError : ""
            errorAction: face.store ? face.store.emailErrorActionWords : ""
            wrapError: true
            softSelection: true
            errorName: "welcomeEmailError"
            errorActionName: "createSignInInstead"
            readOnly: face.held
            onEdited: function(value) { face.store.typeEmail(value) }
            onErrorActionPressed: face.store.act(face.store.emailErrorAction)
            Keys.onReturnPressed: function(event) { face.enter(event) }
            Keys.onEnterPressed: function(event) { face.enter(event) }
        }
        Item { width: 1; height: 14 }
        Field {
            id: passwordField
            objectName: "createPassword"
            width: parent.width; fieldH: 40
            label: face.text ? face.text.passwordLabel : ""
            // The server asks for the set-up code only once it has taken the password: no hint
            // then. A short password typed afterwards still gets its error here.
            helper: face.text && !face.setupAsked ? face.text.atLeast8 : ""
            echoMode: TextInput.Password
            revealable: true
            revealLabel: face.text ? face.text.showPassword : ""
            concealLabel: face.text ? face.text.hidePassword : ""
            revealName: "welcomeShowPassword"
            error: face.store ? face.store.passwordError : ""
            wrapError: true
            softSelection: true
            errorName: "welcomePasswordError"
            readOnly: face.held
            onEdited: function(value) { face.store.typePassword(value) }
            Keys.onReturnPressed: function(event) { face.enter(event) }
            Keys.onEnterPressed: function(event) { face.enter(event) }
        }
        // The first account's set-up code, once the server has asked for it. Its quiet line
        // under it says where the code comes from (and is what a screen reader is told with the
        // field); an error takes its place.
        Item { width: 1; height: 14; visible: face.setupAsked }
        Field {
            id: setupCodeField
            objectName: "createSetupCode"
            visible: face.setupAsked
            width: parent.width; fieldH: 40
            label: face.text ? face.text.setupCodeLabel : ""
            helper: face.text ? face.text.setupCodeLine : ""
            error: face.store ? face.store.setupCodeError : ""
            wrapError: true
            softSelection: true
            errorName: "createSetupCodeError"
            readOnly: face.held
            onEdited: function(value) { face.store.typeSetupCode(value) }
            Keys.onReturnPressed: function(event) { face.enter(event) }
            Keys.onEnterPressed: function(event) { face.enter(event) }
        }

        Item { width: 1; height: 24 }
        Btn {
            objectName: "createSubmit"
            width: parent.width
            variant: "primary"; size: "large"; glow: true
            text: face.store ? face.store.buttonWords : ""
            busy: !!face.store && face.store.busy === "create"
            done: !!face.store && face.store.done === "create"
            onClicked: face.store.submit()
        }
        // A server that asks for the set-up code has no account yet: nobody has one to sign in
        // with, so the link is not shown while the code is asked for (Back stays).
        Item { width: 1; height: 10; visible: !face.setupAsked }
        Btn {
            objectName: "createAlready"
            visible: !face.setupAsked
            anchors.horizontalCenter: parent.horizontalCenter
            variant: "quiet"
            text: face.text ? face.text.alreadyHave : ""
            enabled: face.linksLive
            onClicked: face.store.back()
        }
    }
}
