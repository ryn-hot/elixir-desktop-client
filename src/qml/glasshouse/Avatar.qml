import QtQuick

// Round user avatar with initials.
Rectangle {
    id: root
    property string initials: "S"
    property real size: 28
    width: size; height: size; radius: size / 2
    gradient: Gradient {
        GradientStop { position: 0.0; color: "#8EC5FF" }
        GradientStop { position: 1.0; color: "#3A6FE8" }
    }
    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.22)
    Txt {
        anchors.centerIn: parent
        text: root.initials; color: "white"; elide: Text.ElideNone
        font.pixelSize: Math.round(root.size * 0.46); font.weight: Font.DemiBold
    }
}
