import QtQuick
import ".."

// The top of the player, on the top scrim with no panel of its own: Back at the left, the title
// of what is playing and its second line (an episode's number and name, a film's year), and
// "Technical details" (the info icon) at the right, marked while its panel is open. The title and
// the line are cut short before they reach the info button.
//
// In:  title, line, technicalOpen, narrow (16 at the sides instead of 32), showInfo (false for a
//      player that puts "Technical details" elsewhere: the info button goes and the title's
//      column reaches the right side).
// Signals: backRequested(), technicalRequested().
Item {
    id: root
    property string title: ""
    property string line: ""
    property bool technicalOpen: false
    property bool narrow: false
    property bool showInfo: true
    signal backRequested()
    signal technicalRequested()

    readonly property int side: narrow ? Tokens.s4 : Tokens.margin
    implicitHeight: 40
    height: 40

    IconBtn {
        id: back
        objectName: "playerBack"
        x: root.side; anchors.verticalCenter: parent.verticalCenter
        icon: "chevron-left"; label: "Back"; size: 36; iconSize: 20; iconStroke: 2.2
        variant: "onArt"
        tabStop: true
        onClicked: root.backRequested()
    }
    Column {
        x: back.x + back.width + 14; anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, (root.showInfo ? info.x - 24 : root.width - root.side) - x)
        spacing: 1
        Txt {
            objectName: "playerTitle"
            width: parent.width
            text: root.title
            font.pixelSize: Tokens.fsTitle3; font.weight: Font.Bold
        }
        Txt {
            objectName: "playerLine"
            visible: root.line !== ""
            width: parent.width
            text: root.line
            font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.text2
        }
    }
    IconBtn {
        id: info
        objectName: "playerInfo"
        visible: root.showInfo
        x: root.width - root.side - width; anchors.verticalCenter: parent.verticalCenter
        icon: "info"; label: "Technical details"; size: 36; iconSize: 19
        variant: "onArt"
        tabStop: true
        Accessible.checkable: true
        Accessible.checked: root.technicalOpen
        onClicked: root.technicalRequested()
        Rectangle {   // marked while the panel is open
            z: -1
            visible: root.technicalOpen
            anchors.fill: parent; radius: Tokens.rControl
            color: Qt.rgba(1, 1, 1, 0.20)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.24)
        }
    }
}
