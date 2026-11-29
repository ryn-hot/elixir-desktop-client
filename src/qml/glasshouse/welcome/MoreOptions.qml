import QtQuick
import ".."

// What "More options" unfolds on the server face: how to reach the server, and the online
// account (its address, email, password, "Sign in" and "Create online account"). The online
// account sits back, in a quiet inset with the kit's smaller fields and plain buttons, so that
// "Continue" above stays the one big thing. The server face builds it only while it is open.
//
// Like the face, it shows what the store says and never changes itself; the fields take their
// first words from the store once and tell it at every key.
//
//   store   a WelcomeStore
//   text    a WelcomeText
Column {
    id: root
    property var store: null
    property var text: null
    readonly property bool ready: store !== null && text !== null
    readonly property bool onlineBusy: ready && store.busy === "online"
    spacing: 0

    Connections {
        target: root.store
        function onFocusWanted(field, select) {
            var wanted = field === "onlineAddress" ? onlineAddress
                       : field === "onlineEmail" ? onlineEmail
                       : field === "onlinePassword" ? onlinePassword : null
            if (wanted !== null) {
                wanted.takeFocus()
                if (select) wanted.selectAll()
            }
        }
        // The store emptied the passwords it keeps: the field empties too.
        function onFieldsCleared() {
            if (root.store.onlinePassword === "") onlinePassword.text = ""
        }
    }
    Component.onCompleted: {
        if (!ready) {
            return
        }
        onlineAddress.text = store.onlineAddress
        onlineEmail.text = store.onlineEmail
        onlinePassword.text = store.onlinePassword
    }

    Item { width: 1; height: 10 }
    Rectangle { width: parent.width; height: 1; color: Tokens.hairline }
    Item { width: 1; height: 18 }

    // ---- how to reach the server ----
    Txt {
        objectName: "serverReachTitle"
        text: root.text ? root.text.reachTitle : ""
        font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
    }
    Item { width: 1; height: 8 }
    Select {
        objectName: "serverReach"
        width: 230
        options: root.ready ? root.store.reachOptions : []
        value: root.ready ? root.store.reach : undefined
        label: root.text ? root.text.reachTitle : ""
        onPicked: function(wanted) { root.store.setReach(wanted) }
    }
    Item { width: 1; height: 7 }
    Txt {
        objectName: "serverReachHelp"
        width: parent.width
        text: root.text ? root.text.reachHelp : ""
        font.pixelSize: Tokens.fsSmall; color: Tokens.text3
        wrapMode: Text.WordWrap; elide: Text.ElideNone
    }
    Item { width: 1; height: 22 }

    // ---- the online account, set back in a quiet inset ----
    Group {
        objectName: "onlinePanel"
        width: parent.width
        Item {
            width: parent.width
            height: online.implicitHeight + 28
            Column {
                id: online
                x: 14; y: 14
                width: parent.width - 28
                spacing: 0
                Txt {
                    objectName: "onlineTitle"
                    width: parent.width
                    text: root.text ? root.text.onlineTitle : ""
                    font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
                Item { width: 1; height: 3 }
                Txt {
                    objectName: "onlineHelp"
                    width: parent.width
                    text: root.text ? root.text.onlineHelp : ""
                    font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
                Item { width: 1; height: 12 }
                Field {
                    id: onlineAddress
                    objectName: "onlineAddress"
                    width: parent.width
                    label: root.text ? root.text.onlineAddressLabel : ""
                    error: root.ready ? root.store.onlineAddressError : ""
                    wrapError: true
                    softSelection: true
                    errorName: "onlineAddressError"
                    readOnly: root.onlineBusy
                    onEdited: function(typed) { root.store.typeOnlineAddress(typed) }
                    onAccepted: root.store.onlineSignIn()
                }
                Item { width: 1; height: 10 }
                Field {
                    id: onlineEmail
                    objectName: "onlineEmail"
                    width: parent.width
                    label: root.text ? root.text.emailLabel : ""
                    placeholder: root.text ? root.text.emailPlaceholder : ""
                    error: root.ready ? root.store.onlineEmailError : ""
                    wrapError: true
                    softSelection: true
                    errorName: "onlineEmailError"
                    readOnly: root.onlineBusy
                    onEdited: function(typed) { root.store.typeOnlineEmail(typed) }
                    onAccepted: root.store.onlineSignIn()
                }
                Item { width: 1; height: 10 }
                Field {
                    id: onlinePassword
                    objectName: "onlinePassword"
                    width: parent.width
                    label: root.text ? root.text.passwordLabel : ""
                    echoMode: TextInput.Password
                    revealable: true
                    revealLabel: root.text ? root.text.showPassword : ""
                    concealLabel: root.text ? root.text.hidePassword : ""
                    revealName: "onlinePasswordReveal"
                    error: root.ready ? root.store.onlinePasswordError : ""
                    wrapError: true
                    softSelection: true
                    errorName: "onlinePasswordError"
                    readOnly: root.onlineBusy
                    onEdited: function(typed) { root.store.typeOnlinePassword(typed) }
                    onAccepted: root.store.onlineSignIn()
                }
                Item { width: 1; height: 14 }
                Row {
                    spacing: 8
                    Btn {
                        objectName: "onlineSignIn"
                        variant: "secondary"
                        text: root.ready ? root.store.onlineSignInWords : ""
                        sizeFor: root.text ? root.text.buttonWords("onlineSignIn", "busy") : ""
                        busy: root.onlineBusy && root.store.onlineAction === "signIn"
                        enabled: root.ready && (root.store.busy === "" || busy)
                        onClicked: root.store.onlineSignIn()
                    }
                    Btn {
                        objectName: "onlineCreate"
                        variant: "quiet"
                        text: root.ready ? root.store.onlineCreateWords : ""
                        sizeFor: root.text ? root.text.buttonWords("onlineCreate", "") : ""
                        busy: root.onlineBusy && root.store.onlineAction === "create"
                        enabled: root.ready && (root.store.busy === "" || busy)
                        onClicked: root.store.onlineCreate()
                    }
                }
                // the one plain line that belongs to no field, or that it worked
                Item { width: 1; height: 8; visible: onlineError.visible || onlineDone.visible }
                Txt {
                    id: onlineError
                    objectName: "onlineError"
                    visible: text !== ""
                    Accessible.role: Accessible.AlertMessage
                    Accessible.name: text
                    width: parent.width
                    text: root.ready ? root.store.onlineProblem : ""
                    font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
                Txt {
                    id: onlineDone
                    objectName: "onlineDone"
                    visible: root.ready && root.store.onlineSignedIn && root.store.onlineProblem === "" && !root.onlineBusy
                    Accessible.role: Accessible.AlertMessage
                    Accessible.name: text
                    width: parent.width
                    text: root.text ? root.text.onlineDone : ""
                    font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
            }
        }
    }
    Item { width: 1; height: 4 }
}
