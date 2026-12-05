import QtQuick

// One sidebar destination.
Item {
    id: root
    property string label: ""
    property string icon: "home"
    property int badge: 0
    property bool selected: false
    property bool hovered: hover.hovered
    property bool pressed: tap.pressed
    signal clicked()
    implicitWidth: 208; implicitHeight: 32
    Rectangle {
        anchors.fill: parent; radius: Tokens.rControl
        color: root.selected ? Qt.rgba(1, 1, 1, 0.14) : root.pressed ? Qt.rgba(1, 1, 1, 0.11) : root.hovered ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.0)
        border.width: root.selected ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.06)
        Behavior on color { ColorAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
    }
    Icon {
        x: 10; anchors.verticalCenter: parent.verticalCenter
        name: root.icon; size: 17; strokeWidth: 1.8
        color: root.selected ? Tokens.accentText : Qt.rgba(1, 1, 1, 0.72)
    }
    Txt {
        x: 38; anchors.verticalCenter: parent.verticalCenter
        width: parent.width - 38 - (root.badge > 0 ? 40 : 10)
        text: root.label; font.pixelSize: Tokens.fsControl
        font.weight: root.selected ? Font.DemiBold : Font.Medium
        color: root.selected ? Tokens.text : Qt.rgba(1, 1, 1, 0.86)
    }
    Badge {
        objectName: "navBadge"
        visible: root.badge > 0
        anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
        text: root.badge > 99 ? "99+" : String(root.badge)   // capped at 99+, as the classic sidebar capped it
    }
    HoverHandler { id: hover }
    // takes the press for itself, so a question or a menu open over the window can keep it away
    TapHandler { id: tap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.clicked() }
}
