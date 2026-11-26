import QtQuick

// A small outlined tag beside a title's facts.
Rectangle {
    id: root
    property string text: ""
    implicitHeight: 18
    implicitWidth: Math.round(label.implicitWidth + 10)
    width: implicitWidth; height: implicitHeight
    radius: 4
    color: "transparent"
    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.42)
    Accessible.role: Accessible.StaticText
    Accessible.name: text
    Txt {
        id: label
        objectName: "tagText"
        anchors.centerIn: parent
        text: root.text; elide: Text.ElideNone
        color: Qt.rgba(1, 1, 1, 0.82)
        font.pixelSize: Tokens.fsCaption; font.weight: Font.DemiBold
    }
}
