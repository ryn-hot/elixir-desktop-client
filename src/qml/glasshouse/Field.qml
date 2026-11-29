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
    // Added for the sign-in card. Each default leaves the field exactly as it was.
    property string helper: ""              // a quiet line under the field ("At least 8 characters"); an error takes its place
    property bool wrapError: false          // the error line wraps at the field's width instead of running past it
    property string errorAction: ""         // a small link at the end of the error line ("Sign in instead")
    signal errorActionPressed()             // that link was pressed
    property bool revealable: false         // an eye at the right end shows or hides a password's words
    property bool revealed: false           // the password is shown as words (only with revealable)
    property string revealLabel: ""         // the eye's name for a screen reader while the words are hidden
    property string concealLabel: ""        // and while they are shown
    property string errorName: "fieldError"             // objectNames, for tests and capture plans
    property string errorActionName: "fieldErrorAction"
    property string revealName: "fieldReveal"
    function selectAll() { input.selectAll() }          // a refused password is selected, not emptied
    property bool softSelection: false      // selected words on the accent at reduced strength, in their own colour
    property string spokenName: ""          // a name for a screen reader other than the label shown
    // The line under the field is laid out anew (wrapping, helper, link) only when one of the
    // additions asks for it; otherwise it is the one line it always was.
    readonly property bool fullUnder: wrapError || helper !== "" || errorAction !== ""
    readonly property real underH: error !== "" || helper !== "" ? Math.max(22, 7 + under.height) : 0
    implicitWidth: 240
    implicitHeight: (label !== "" ? 22 : 0) + fieldH + (fullUnder ? underH : (error !== "" ? 22 : 0))
    opacity: enabled ? 1 : 0.4

    Txt {
        objectName: "fieldLabel"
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
            anchors.rightMargin: root.revealable ? eye.width + 8 : root.clearable && input.text !== "" ? 30 : 11
            onTextEdited: root.edited(text)
            onAccepted: root.accepted()
            Keys.onEscapePressed: function(event) { root.cancelled(); event.accepted = false }
            activeFocusOnTab: true                  // reachable with Tab, as a system text field is
            Accessible.role: Accessible.EditableText
            Accessible.name: root.spokenName !== "" ? root.spokenName
                           : root.label !== "" ? root.label : root.name !== "" ? root.name : root.placeholder
            // what is wrong with it, or else the quiet help under it
            Accessible.description: root.error !== "" ? root.error : root.helper
            // a password that can be shown keeps the system's input help out even while shown
            inputMethodHints: root.revealable ? (Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase)
                                              : Qt.ImhNone
            anchors.verticalCenter: parent.verticalCenter
            readonly property bool secret: echoMode === TextInput.Password
            color: Tokens.text; renderType: Tokens.textRender
            font.family: Tokens.fontFamily
            font.pixelSize: secret ? 20 : Tokens.fsControl      // password dots drawn at a size you can count
            font.letterSpacing: secret ? 1.5 : 0
            selectionColor: root.softSelection ? Qt.rgba(Tokens.accent.r, Tokens.accent.g, Tokens.accent.b, 0.38) : Tokens.accent
            selectedTextColor: root.softSelection ? Tokens.text : "white"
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
        // Show password / Hide password. The words and the cursor stay where they are.
        IconBtn {
            id: eye
            objectName: root.revealName
            visible: root.revealable
            anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
            size: Math.min(32, root.fieldH - 8); iconSize: 16; iconStroke: 1.9
            icon: root.revealed ? "eye-off" : "eye"; color: Tokens.text2
            tabStop: true
            label: root.revealed ? root.concealLabel : root.revealLabel
            onClicked: root.revealed = !root.revealed
        }
    }
    Binding {
        target: input; property: "echoMode"; value: TextInput.Normal
        when: root.revealable && root.revealed
    }
    Row {
        visible: root.error !== "" && !root.fullUnder
        y: box.y + root.fieldH + 7; spacing: 5
        Icon { name: "warning"; size: 13; color: Tokens.redText; strokeWidth: 2.0; anchors.verticalCenter: parent.verticalCenter }
        Txt { objectName: root.fullUnder ? "" : root.errorName; text: root.error; color: Tokens.redText; font.pixelSize: Tokens.fsSmall; anchors.verticalCenter: parent.verticalCenter }
    }
    // The line under the field when an addition asks for it: the error (red, with its mark and
    // perhaps a link at its end) or else the helper (quiet). It wraps at the field's width; the
    // link stands after the words when it fits there, else under them.
    Item {
        id: under
        readonly property bool wrong: root.error !== ""
        readonly property real textX: wrong ? 18 : 0
        readonly property bool hasAct: wrong && root.errorAction !== ""
        // the link's words begin 6 after the error's, its button's own padding taken back
        readonly property bool actInline: hasAct
            && textX + underText.implicitWidth + 6 - act.padH + act.implicitWidth <= width
        visible: root.fullUnder && (wrong || root.helper !== "")
        y: box.y + root.fieldH + 7
        width: root.width
        height: !visible ? 0 : hasAct && !actInline ? act.y + act.height - 5 : underText.height
        FontMetrics { id: smallMetrics; font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsSmall }
        Icon {
            visible: under.wrong
            y: Math.round((smallMetrics.height - size) / 2)
            name: "warning"; size: 13; color: Tokens.redText; strokeWidth: 2.0
        }
        Txt {
            id: underText
            objectName: !root.fullUnder ? "" : under.wrong ? root.errorName : "fieldHelper"
            x: under.textX
            width: Math.max(0, Math.min(Math.ceil(implicitWidth), under.width - x))
            text: under.wrong ? root.error : root.helper
            color: under.wrong ? Tokens.redText : Tokens.text3
            font.pixelSize: Tokens.fsSmall
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
        Btn {
            id: act
            objectName: root.errorActionName
            visible: under.hasAct
            x: under.actInline ? underText.x + underText.width + 6 - padH : under.textX - padH
            y: under.actInline ? Math.round((smallMetrics.height - height) / 2) : underText.height - 3
            variant: "quiet"; size: "small"
            text: root.errorAction
            onClicked: root.errorActionPressed()
        }
    }
}
