import QtQuick
import ".."

// A quiet line above the bar, for a moment: "Couldn't move to 59:00." when the server refused a
// seek. It takes no press: a click on it reaches what lies under it.
//
//   text   the line; "" hides it
Item {
    id: root
    objectName: "playerSeekNotice"
    property string text: ""

    visible: text !== ""
    width: Math.min(line.implicitWidth, 448) + 32
    height: 32
    Accessible.role: Accessible.AlertMessage
    Accessible.name: text

    PlayerGlass { anchors.fill: parent; radius: height / 2 }
    Txt {
        id: line
        objectName: "playerSeekNoticeText"
        x: 16; width: parent.width - 32; anchors.verticalCenter: parent.verticalCenter
        text: root.text; font.pixelSize: Tokens.fsControl; font.weight: Font.Medium
        font.features: { "tnum": 1 }
    }
}
