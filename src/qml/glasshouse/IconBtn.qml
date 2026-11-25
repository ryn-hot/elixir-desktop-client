import QtQuick

// Icon-only button, always a rounded square.
// variant: quiet (no fill at rest) | filled (the secondary button's frosted fill) | onArt (that fill, a step brighter, for artwork).
// Pressing pushes it into the same dark well as a push button.
Item {
    id: root
    property string icon: "more"
    property real size: 30
    property real iconSize: 16
    property real iconStroke: 2.0
    property string variant: "quiet"
    property color color: Tokens.text
    property bool hovered: hover.hovered
    property bool pressed: tap.pressed
    signal clicked()
    readonly property bool down: pressed && enabled
    implicitWidth: size; implicitHeight: size
    opacity: enabled ? 1 : 0.30
    scale: down ? 0.93 : 1
    Behavior on scale { NumberAnimation { duration: Tokens.dPress; easing.type: Tokens.ease } }
    Rectangle {
        anchors.fill: parent
        radius: Tokens.rControl
        color: root.down ? Tokens.fillPressed
             : root.variant === "onArt" ? (root.hovered ? Qt.rgba(1, 1, 1, 0.27) : Qt.rgba(1, 1, 1, 0.18))
             : root.variant === "filled" ? (root.hovered ? Tokens.fillHover : Tokens.fill)
             : (root.hovered ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.0))
        border.width: root.variant === "quiet" && !root.down ? 0 : 1
        border.color: root.down ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, root.variant === "onArt" ? 0.12 : 0.08)
        Behavior on color { ColorAnimation { duration: root.down ? Tokens.dPress : Tokens.dHover; easing.type: Tokens.ease } }
    }
    Icon {
        anchors.centerIn: parent; name: root.icon; size: root.iconSize; color: root.color; strokeWidth: root.iconStroke
        opacity: root.down ? 0.78 : 1
    }
    HoverHandler { id: hover; enabled: root.enabled; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: tap; enabled: root.enabled; onTapped: root.clicked() }
}
