import QtQuick
import ".."

// The sign-in face of the Welcome card: Email, Password with its eye, "Sign in", then "Forgot
// password?" and "Create an account" side by side, and "Use a different server" under them.
// It shows what `store` says, takes every word from `text`, and sends every action to the store.
// A field holds what the person typed: its first text is read from the store once, and nothing
// rewrites it after that (only the store's fieldsCleared empties the password).
Item {
    id: face
    objectName: "signInFace"

    property var store: null
    property var text: null
    // False while the face fades out: it no longer moves the keyboard.
    property bool live: true

    readonly property bool held: !!store && (store.busy !== "" || store.done !== "")
    readonly property bool linksLive: !!store && store.linksLive

    implicitWidth: 340
    implicitHeight: column.implicitHeight

    // Enter in either field does what the big button does. Enter that finishes a composed
    // character, or comes with Shift, Ctrl, Alt or Cmd, is left alone; a held key does not
    // press again.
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
    // Where the person will type: the first empty field.
    function focusFirst() {
        if (!live) return
        if (emailField.text.trim() === "") emailField.takeFocus()
        else passwordField.takeFocus()
    }
    function take(field, select) {
        var target = field === "email" ? emailField : field === "password" ? passwordField : null
        if (!target || !live) return
        target.takeFocus()
        if (select) target.selectAll()
    }

    Connections {
        target: face.store
        function onFocusWanted(field, select) { face.take(field, select) }
        function onFieldsCleared() { passwordField.text = "" }
    }
    Component.onCompleted: {
        if (store) {
            emailField.text = String(store.email)
            passwordField.text = String(store.password)
        }
        focusSoon.start()
    }
    Timer { id: focusSoon; interval: 0; onTriggered: face.focusFirst() }

    Column {
        id: column
        width: parent.width

        Field {
            id: emailField
            objectName: "connectAccountEmail"
            width: parent.width; fieldH: 40
            label: face.text ? face.text.emailLabel : ""
            placeholder: face.text ? face.text.emailPlaceholder : ""
            error: face.store ? face.store.emailError : ""
            errorAction: face.store ? face.store.emailErrorActionWords : ""
            wrapError: true
            softSelection: true
            errorName: "welcomeEmailError"
            readOnly: face.held
            onEdited: function(value) { face.store.typeEmail(value) }
            onErrorActionPressed: face.store.act(face.store.emailErrorAction)
            Keys.onReturnPressed: function(event) { face.enter(event) }
            Keys.onEnterPressed: function(event) { face.enter(event) }
        }
        Item { width: 1; height: 14 }
        Field {
            id: passwordField
            objectName: "connectAccountPassword"
            width: parent.width; fieldH: 40
            label: face.text ? face.text.passwordLabel : ""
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

        Item { width: 1; height: 24 }
        Btn {
            objectName: "connectSignIn"
            width: parent.width
            variant: "primary"; size: "large"; glow: true
            text: face.store ? face.store.buttonWords : ""
            busy: !!face.store && face.store.busy === "signin"
            done: !!face.store && face.store.done === "signin"
            onClicked: face.store.submit()
        }
        Item { width: 1; height: 10 }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8
            Btn {
                objectName: "welcomeForgot"
                variant: "quiet"
                text: face.text ? face.text.forgot : ""
                enabled: face.linksLive
                onClicked: face.store.showFace("password")
            }
            Btn {
                objectName: "welcomeCreate"
                variant: "quiet"
                text: face.text ? face.text.createLink : ""
                enabled: face.linksLive
                onClicked: face.store.showFace("create")
            }
        }
        Btn {
            objectName: "welcomeDifferent"
            anchors.horizontalCenter: parent.horizontalCenter
            variant: "quiet"
            text: face.text ? face.text.differentServer : ""
            enabled: face.linksLive
            onClicked: face.store.showFace("server")
        }
    }
}
