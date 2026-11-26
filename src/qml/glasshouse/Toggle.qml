import QtQuick

// Switch. It shows what is true and never flips itself: a tap asks for the other position
// (`asked`), and the knob moves when whoever owns the setting changes `checked`. While the
// answer is on its way (`busy`) the knob stays pressed in, and `working` puts a spinner in it.
// `locked` means the setting is held on for safety and cannot be changed here: the track stays
// blue (a little softer), the knob stays on the right and carries a padlock.
// Tab reaches it; Space, Return and Enter ask.
Item {
    id: root
    property bool checked: false
    property bool busy: false
    property bool working: false
    property bool locked: false
    property string label: ""             // what the switch is for, for a screen reader
    property bool hovered: hover.hovered
    property bool pressed: tap.pressed
    readonly property bool live: enabled && !locked && !busy
    signal asked(bool wanted)
    implicitWidth: 42; implicitHeight: 25
    opacity: enabled ? 1 : 0.4
    activeFocusOnTab: true
    Accessible.role: Accessible.CheckBox
    Accessible.name: label
    Accessible.checkable: true
    Accessible.checked: checked
    Accessible.onPressAction: if (live) asked(!checked)
    Accessible.onToggleAction: if (live) asked(!checked)
    Keys.onSpacePressed: if (live) asked(!checked)
    Keys.onReturnPressed: if (live) asked(!checked)
    Keys.onEnterPressed: if (live) asked(!checked)
    Rectangle {
        visible: root.activeFocus
        anchors.fill: parent; anchors.margins: -3; radius: height / 2
        color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
    }
    Rectangle {
        anchors.fill: parent; radius: height / 2
        color: root.checked ? (root.locked ? Qt.rgba(0.04, 0.52, 1.0, 0.66) : root.hovered && root.live ? Tokens.accentHover : Tokens.accent)
                            : (root.hovered && root.live ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.17))
        border.width: 1; border.color: Qt.rgba(1, 1, 1, root.checked ? 0.10 : 0.06)
        Behavior on color { ColorAnimation { duration: Tokens.dState; easing.type: Tokens.ease } }
    }
    Rectangle {   // knob shadow
        x: knob.x; y: knob.y + 1.5; width: knob.width; height: knob.height; radius: height / 2
        color: Qt.rgba(0, 0, 0, 0.28)
    }
    Rectangle {
        id: knob
        objectName: "toggleKnob"
        width: (root.pressed && root.live) || root.busy ? 25 : 21; height: 21; radius: height / 2; y: 2
        x: root.checked ? root.width - width - 2 : 2
        color: "white"
        Behavior on x { NumberAnimation { duration: Tokens.dState; easing.type: Tokens.ease } }
        Behavior on width { NumberAnimation { duration: Tokens.dPress; easing.type: Tokens.ease } }
        Icon { visible: root.locked; anchors.centerIn: parent; name: "lock"; size: 12; color: "#0A63C2"; strokeWidth: 2.4 }
        Spinner { visible: root.working && !root.locked; anchors.centerIn: parent; size: 13; color: "#0A63C2" }
    }
    HoverHandler { id: hover; enabled: root.enabled && !root.locked; cursorShape: root.live ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { id: tap; enabled: root.live; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.asked(!root.checked) }
}
