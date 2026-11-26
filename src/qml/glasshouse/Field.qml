import QtQuick

// Text field with an optional label above and an error line below.
// Set icon: "search" for a search field.
Item {
    id: root
    property string label: ""
    property alias text: input.text
    property alias readOnly: input.readOnly
    property alias echoMode: input.echoMode    // TextInput.Password for a password field
    property string placeholder: ""
    property string icon: ""
    property string error: ""
    property bool focused: input.activeFocus
    property bool hovered: hover.hovered
    property int fieldH: 32
    property bool clearable: false          // a small x that empties the field, shown while it has text
    signal edited(string text)              // the person changed the text (typing, pasting, the x)
    signal accepted()                       // Return or Enter was pressed in the field
    signal cancelled()                      // Escape was pressed in the field
    property string name: ""                // what the field is, for a screen reader, when it has no label
    function takeFocus() { input.forceActiveFocus() }
    function clear() { input.text = ""; root.edited("") }
    implicitWidth: 240
    implicitHeight: (label !== "" ? 22 : 0) + fieldH + (error !== "" ? 22 : 0)
    opacity: enabled ? 1 : 0.4

    Txt {
        visible: root.label !== ""
        text: root.label; font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
    }
    Item {
        id: box
        y: root.label !== "" ? 22 : 0
        width: parent.width; height: root.fieldH
        // focus ring, drawn outside the field like a system focus ring
        Rectangle {
            anchors.fill: parent; anchors.margins: -3; radius: Tokens.rControl + 3
            color: "transparent"; border.width: 3
            border.color: root.error !== "" ? Qt.rgba(1, 0.27, 0.23, 0.32) : Qt.rgba(0.04, 0.52, 1.0, 0.45)
            opacity: root.focused || root.error !== "" ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
        }
        Rectangle {
            anchors.fill: parent; radius: Tokens.rControl
            color: root.focused ? Qt.rgba(0, 0, 0, 0.34) : root.hovered ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.08)
            border.width: 1
            border.color: root.error !== "" ? Tokens.red : root.focused ? Tokens.accent : Qt.rgba(1, 1, 1, 0.10)
            Behavior on color { ColorAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
            Behavior on border.color { ColorAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
        }
        Icon {
            id: lead
            visible: root.icon !== ""
            x: 9; anchors.verticalCenter: parent.verticalCenter
            name: root.icon; size: 14; color: Tokens.text2; strokeWidth: 2.0
        }
        TextInput {
            id: input
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: root.icon !== "" ? 30 : 11
            anchors.rightMargin: root.clearable && input.text !== "" ? 30 : 11
            onTextEdited: root.edited(text)
            onAccepted: root.accepted()
            Keys.onEscapePressed: function(event) { root.cancelled(); event.accepted = false }
            activeFocusOnTab: true                  // reachable with Tab, as a system text field is
            Accessible.role: Accessible.EditableText
            Accessible.name: root.label !== "" ? root.label : root.name !== "" ? root.name : root.placeholder
            anchors.verticalCenter: parent.verticalCenter
            readonly property bool secret: echoMode === TextInput.Password
            color: Tokens.text; renderType: Tokens.textRender
            font.family: Tokens.fontFamily
            font.pixelSize: secret ? 20 : Tokens.fsControl      // password dots drawn at a size you can count
            font.letterSpacing: secret ? 1.5 : 0
            selectionColor: Tokens.accent; selectedTextColor: "white"
            passwordCharacter: "\u2022"
            clip: true
        }
        Txt {
            visible: input.text === ""
            anchors.left: input.left; anchors.verticalCenter: parent.verticalCenter
            text: root.placeholder; color: Tokens.text3; font.pixelSize: Tokens.fsControl
        }
        Rectangle {   // caret, shown when the focused state is forced on a still
            visible: root.focused && !input.activeFocus
            x: input.x + Math.min(input.contentWidth, input.width) + 1
            anchors.verticalCenter: parent.verticalCenter
            width: 1.5; height: 16; radius: 1; color: Tokens.accentText
        }
        HoverHandler { id: hover; enabled: root.enabled; cursorShape: Qt.IBeamCursor }
        // A click anywhere in the box, not only on the line of text, puts the keyboard in it.
        // It takes the press for itself where the press is on the box, so that nothing under
        // the field gets it too; but never from the text, which needs the press and what
        // follows it to place the cursor and to select by dragging.
        TapHandler {
            enabled: root.enabled
            gesturePolicy: TapHandler.ReleaseWithinBounds
            grabPermissions: PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesTakeOverByAnything
            onTapped: input.forceActiveFocus()
        }
        IconBtn {
            objectName: "fieldClear"
            visible: root.clearable && input.text !== ""
            anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
            size: 22; iconSize: 11; iconStroke: 2.4; icon: "close"; color: Tokens.text2
            label: "Clear"
            onClicked: root.clear()
        }
    }
    Row {
        visible: root.error !== ""
        y: box.y + root.fieldH + 7; spacing: 5
        Icon { name: "warning"; size: 13; color: Tokens.redText; strokeWidth: 2.0; anchors.verticalCenter: parent.verticalCenter }
        Txt { text: root.error; color: Tokens.redText; font.pixelSize: Tokens.fsSmall; anchors.verticalCenter: parent.verticalCenter }
    }
}
