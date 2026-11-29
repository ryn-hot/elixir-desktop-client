import QtQuick
import ".."

// The player is busy, in words: a round glass disc with a spinner, and under it one line in a
// glass label so it reads over any picture. With no words (the picture stalled) the disc
// stands alone. It takes no press: a click on it reaches what lies under it.
//
//   text   the line under the disc ("Starting…", "Moving to 59:00…"); "" gives the disc alone
Item {
    id: root
    objectName: "playerBusy"
    property string text: ""
    readonly property real disc: 72

    width: Math.max(disc, words.visible ? words.width : 0)
    height: disc + (words.visible ? 12 + words.height : 0)
    Accessible.role: Accessible.StaticText
    Accessible.name: text !== "" ? text : "Waiting for the picture"

    Item {
        width: root.disc; height: root.disc
        anchors.horizontalCenter: parent.horizontalCenter
        PlayerGlass { anchors.fill: parent; radius: width / 2 }
        Spinner { objectName: "playerBusySpinner"; anchors.centerIn: parent; size: 32; color: "white"; running: root.visible }
    }
    Item {
        id: words
        visible: root.text !== ""
        y: root.disc + 12
        anchors.horizontalCenter: parent.horizontalCenter
        width: line.implicitWidth + 32; height: 36
        PlayerGlass { anchors.fill: parent; radius: height / 2 }
        Txt {
            id: line
            objectName: "playerBusyText"
            anchors.centerIn: parent
            text: root.text; font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
            font.features: { "tnum": 1 }
            elide: Text.ElideNone
        }
    }
}
