import QtQuick
import ".."

// The choose-a-new-password face of the Welcome card, in two steps on the same face. Step one:
// Email and "Continue". Step two: the email can no longer be changed, "New password" with "At
// least 8 characters" and its eye, "Save new password". "Have a reset code?" unfolds a field to
// paste a code in place of the one the server handed back, which is never shown. It shows what
// `store` says, takes every word from `text`, and sends every action to the store. A field's
// first text is read from the store once.
Item {
    id: face
    objectName: "passwordFace"

    property var store: null
    property var text: null
    // False while the face fades out: it no longer moves the keyboard.
    property bool live: true

    readonly property bool held: !!store && (store.busy !== "" || store.done !== "")
    readonly property bool linksLive: !!store && store.linksLive
    readonly property bool stepTwo: !!store && store.resetStep === 2
    readonly property bool codeOpen: !!store && store.codeOpen
    readonly property bool codeAsked: codeOpen && store.codeAsked === true

    implicitWidth: 340
    implicitHeight: column.implicitHeight

    // Enter in any field does what the big button does (as on the sign-in face).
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
            || inputIn(codeField).inputMethodComposing === true
            || inputIn(newPasswordField).inputMethodComposing === true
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
        if (emailField.text.trim() === "" || !stepTwo) emailField.takeFocus()
        else if (codeOpen && codeField.text.trim() === "") codeField.takeFocus()
        else newPasswordField.takeFocus()
    }
    function take(field, select) {
        var target = field === "email" ? emailField : field === "code" ? codeField
                   : field === "newPassword" ? newPasswordField : null
        if (!target || !live) return
        target.takeFocus()
        if (select) target.selectAll()
    }

    Connections {
        target: face.store
        function onFocusWanted(field, select) { face.take(field, select) }
        function onFieldsCleared() {
            codeField.text = ""
            newPasswordField.text = ""
        }
        // emptied by the store while out of sight: emptied here too
        function onCodeChanged() { if (!face.codeOpen) codeField.text = String(face.store.code) }
        function onNewPasswordChanged() { if (!face.stepTwo) newPasswordField.text = String(face.store.newPassword) }
    }
    // A step or a field that goes out of sight shows nothing stale when it comes back: what it
    // holds is read again from the store, and a hidden field gives the keyboard to Email.
    function refresh() {
        if (!store) return
        if (!codeOpen) codeField.text = String(store.code)
        if (!stepTwo) newPasswordField.text = String(store.newPassword)
        if (live && ((!stepTwo && newPasswordField.focused) || (!codeOpen && codeField.focused))) {
            emailField.takeFocus()
        }
    }
    onStepTwoChanged: refresh()
    onCodeOpenChanged: refresh()
    Component.onCompleted: {
        if (store) {
            emailField.text = String(store.email)
            codeField.text = String(store.code)
            newPasswordField.text = String(store.newPassword)
        }
        focusSoon.start()
    }
    Timer { id: focusSoon; interval: 0; onTriggered: face.focusFirst() }

    Column {
        id: column
        width: parent.width

        Field {
            id: emailField
            objectName: "resetEmail"
            width: parent.width; fieldH: 40
            label: face.text ? face.text.emailLabel : ""
            placeholder: face.text ? face.text.emailPlaceholder : ""
            error: face.store ? face.store.emailError : ""
            wrapError: true
            softSelection: true
            errorName: "welcomeEmailError"
            readOnly: face.held || face.stepTwo
            onEdited: function(value) { face.store.typeEmail(value) }
            Keys.onReturnPressed: function(event) { face.enter(event) }
            Keys.onEnterPressed: function(event) { face.enter(event) }
        }
        Item { width: 1; height: 14; visible: face.codeOpen }
        Field {
            id: codeField
            objectName: "resetCode"
            visible: face.codeOpen
            width: parent.width; fieldH: 40
            label: face.text ? face.text.codeLabel : ""
            placeholder: face.text ? face.text.codePlaceholder : ""
            // The server handed back no code: the quiet line under the field says where the code
            // comes from (and is what a screen reader is told with the field); an error takes
            // its place.
            helper: face.codeAsked && face.text ? face.text.resetCodeAsk : ""
            error: face.store ? face.store.codeError : ""
            wrapError: true
            softSelection: true
            errorName: "resetCodeError"
            readOnly: face.held
            onEdited: function(value) { face.store.typeCode(value) }
            Keys.onReturnPressed: function(event) { face.enter(event) }
            Keys.onEnterPressed: function(event) { face.enter(event) }
        }
        Item { width: 1; height: 14; visible: face.stepTwo }
        Field {
            id: newPasswordField
            objectName: "resetNewPassword"
            visible: face.stepTwo
            width: parent.width; fieldH: 40
            label: face.text ? face.text.newPasswordLabel : ""
            helper: face.text ? face.text.atLeast8 : ""
            echoMode: TextInput.Password
            revealable: true
            revealLabel: face.text ? face.text.showPassword : ""
            concealLabel: face.text ? face.text.hidePassword : ""
            revealName: "welcomeShowPassword"
            error: face.store ? face.store.newPasswordError : ""
            wrapError: true
            softSelection: true
            errorName: "resetNewPasswordError"
            readOnly: face.held
            onEdited: function(value) { face.store.typeNewPassword(value) }
            Keys.onReturnPressed: function(event) { face.enter(event) }
            Keys.onEnterPressed: function(event) { face.enter(event) }
        }

        Item { width: 1; height: 24 }
        Btn {
            objectName: face.stepTwo ? "resetSave" : "resetContinue"
            width: parent.width
            variant: "primary"; size: "large"; glow: true
            text: face.store ? face.store.buttonWords : ""
            busy: !!face.store && (face.store.busy === "resetStart" || face.store.busy === "resetComplete")
            onClicked: face.store.submit()
        }
        Item { width: 1; height: 10; visible: !face.codeOpen }
        Btn {
            objectName: "resetHaveCode"
            visible: !face.codeOpen
            anchors.horizontalCenter: parent.horizontalCenter
            variant: "quiet"
            text: face.text ? face.text.haveCode : ""
            enabled: face.linksLive
            onClicked: face.store.openCode()
        }
    }
}
