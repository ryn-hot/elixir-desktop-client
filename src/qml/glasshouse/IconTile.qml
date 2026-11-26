import QtQuick

// Coloured rounded tile with a white icon: tells settings groups apart at a glance.
Rectangle {
    id: root
    property string icon: "sliders"
    property color tone: Tokens.accent
    property real size: 28
    width: size; height: size; radius: Math.round(size * 0.27)
    gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.lighter(root.tone, 1.18) }
        GradientStop { position: 1.0; color: Qt.darker(root.tone, 1.12) }
    }
    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
    Icon { anchors.centerIn: parent; name: root.icon; size: Math.round(root.size * 0.58); color: "white"; strokeWidth: 2.0 }
}
