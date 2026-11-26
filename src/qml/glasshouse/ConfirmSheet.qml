import QtQuick
import QtQuick.Controls
import QtQuick.Effects

// One question before something that is hard to take back: a title, a line that says what will
// happen, the safe button and the one that does it. Nothing behind it can be pressed while it is
// up. Escape and the safe button close it without doing anything; the safe button has the
// keyboard at first.
//
//     confirm.ask({ title: "Sign out of this server?", message: "...", confirmText: "Sign out",
//                   destructive: true, accepted: function() { ... } })
Popup {
    id: root
    objectName: "confirmSheet"
    property string icon: "warning"
    property string title: ""
    property string message: ""
    property string cancelText: "Cancel"
    property string confirmText: "OK"
    property bool destructive: false
    property var whenAccepted: null
    property var whenRejected: null
    readonly property color tone: destructive ? Tokens.red : Tokens.accent

    function ask(question) {
        var q = question || ({})
        icon = q.icon !== undefined ? q.icon : (q.destructive === true ? "warning" : "info")
        title = String(q.title || "")
        message = String(q.message || "")
        cancelText = String(q.cancelText || "Cancel")
        confirmText = String(q.confirmText || "OK")
        destructive = q.destructive === true
        whenAccepted = typeof q.accepted === "function" ? q.accepted : null
        whenRejected = typeof q.rejected === "function" ? q.rejected : null
        open()
    }
    function accept() {
        var then = whenAccepted
        whenAccepted = null
        whenRejected = null
        close()
        if (then) {
            then()
        }
    }
    function reject() {
        close()
    }
    onClosed: {
        var then = whenRejected
        whenAccepted = null
        whenRejected = null
        giveBack()
        if (then) {
            then()
        }
    }
    onOpened: cancel.forceActiveFocus()

    // Where the keyboard was when this opened: it goes back there when this closes, so that
    // someone working from the keyboard is not left nowhere.
    property Item cameFrom: null
    onAboutToShow: {
        var window = parent && parent.Window ? parent.Window.window : null
        cameFrom = window ? window.activeFocusItem : null
    }
    function giveBack() {
        var back = cameFrom
        cameFrom = null
        if (back !== null && back.visible && back.enabled) {
            back.forceActiveFocus()
        }
    }
    parent: Overlay.overlay
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: parent ? Math.round((parent.height - height) / 2) : 0
    width: 340
    height: body.implicitHeight + 40
    padding: 0
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape
    // The dimmed window behind takes presses and does nothing with them; so does the panel.
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.42); PressShield { anchors.fill: parent } }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Tokens.dHover } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Tokens.dPress } }
    background: Item {
        Rectangle {
            anchors.fill: parent; radius: Tokens.rPanel; color: "black"; opacity: 0.9
            visible: GraphicsInfo.api !== GraphicsInfo.Software      // the shadow needs the graphics card
            layer.enabled: visible
            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "black"; shadowOpacity: 0.6; shadowBlur: 1.0; blurMax: 56; shadowVerticalOffset: 18 }
        }
        Rectangle { anchors.fill: parent; radius: Tokens.rPanel; color: Qt.rgba(0.15, 0.155, 0.185, 0.98); border.width: 1; border.color: Tokens.hairlineStrong }
        PressShield { anchors.fill: parent }
    }
    contentItem: Item {
        Accessible.role: Accessible.AlertMessage
        Accessible.name: root.title
        Accessible.description: root.message
        Column {
            id: body
            x: 20; y: 20; width: parent.width - 40; spacing: 0
            Rectangle {
                width: 40; height: 40; radius: 11; anchors.horizontalCenter: parent.horizontalCenter
                color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.18)
                Icon { anchors.centerIn: parent; name: root.icon; size: 20; color: root.destructive ? Tokens.redText : Tokens.accentText }
            }
            Item { width: 1; height: 14 }
            Txt {
                objectName: "confirmTitle"
                width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; elide: Text.ElideNone
                text: root.title; font.pixelSize: Tokens.fsHeadline; font.weight: Font.DemiBold
            }
            Item { width: 1; height: 6 }
            Txt {
                objectName: "confirmMessage"
                width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; elide: Text.ElideNone
                text: root.message; font.pixelSize: Tokens.fsControl; color: Tokens.text2; lineHeight: 1.25
            }
            Item { width: 1; height: 18 }
            Item {
                id: buttons
                // side by side when both fit their half; the action over the safe one when not
                readonly property real half: (width - 10) / 2
                readonly property bool stackedUp: Math.max(cancel.implicitWidth, confirm.implicitWidth) > half
                width: parent.width; height: stackedUp ? confirm.height + 8 + cancel.height : cancel.height
                Btn {
                    id: cancel
                    objectName: "confirmCancel"
                    y: buttons.stackedUp ? confirm.height + 8 : 0
                    width: buttons.stackedUp ? parent.width : buttons.half
                    text: root.cancelText; variant: "secondary"
                    KeyNavigation.tab: confirm; KeyNavigation.right: confirm; KeyNavigation.up: confirm
                    onClicked: root.reject()
                }
                Btn {
                    id: confirm
                    objectName: "confirmAccept"
                    x: buttons.stackedUp ? 0 : buttons.half + 10
                    width: buttons.stackedUp ? parent.width : buttons.half
                    text: root.confirmText; variant: root.destructive ? "destructive" : "primary"
                    KeyNavigation.tab: cancel; KeyNavigation.left: cancel; KeyNavigation.down: cancel
                    onClicked: root.accept()
                }
            }
        }
    }
}
