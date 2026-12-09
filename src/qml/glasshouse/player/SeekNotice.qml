import QtQuick
import ".."

// A quiet line above the bar, for a moment: "Couldn't move to 59:00." when the server refused a
// seek. A bitmap preparation can also be cancelled while the current stream plays.
//
//   text   the line; "" hides it
Item {
    id: root
    objectName: "playerSeekNotice"
    property string text: ""
    property bool canCancel: false
    signal cancelled()

    visible: text !== ""
    width: Math.min(line.implicitWidth, 448) + 32 + (canCancel ? cancel.width + 10 : 0)
    height: 32
    Accessible.role: Accessible.AlertMessage
    Accessible.name: text

    PlayerGlass { anchors.fill: parent; radius: height / 2 }
    Txt {
        id: line
        objectName: "playerSeekNoticeText"
        x: 16; width: parent.width - 32 - (root.canCancel ? cancel.width + 10 : 0)
        anchors.verticalCenter: parent.verticalCenter
        text: root.text; font.pixelSize: Tokens.fsControl; font.weight: Font.Medium
        font.features: { "tnum": 1 }
    }

    Item {
        id: cancel
        objectName: "playerCancelBitmapPreparation"
        visible: root.canCancel
        activeFocusOnTab: visible
        anchors.right: parent.right; anchors.rightMargin: 12
        height: parent.height
        width: label.implicitWidth + 12
        Accessible.role: Accessible.Button
        Accessible.name: "Cancel bitmap subtitle preparation"
        Accessible.onPressAction: root.cancelled()
        Keys.onReturnPressed: root.cancelled()
        Keys.onEnterPressed: root.cancelled()
        Keys.onSpacePressed: root.cancelled()
        Txt {
            id: label
            anchors.centerIn: parent
            text: "Cancel"
            font.pixelSize: Tokens.fsControl
            font.weight: Font.DemiBold
            font.underline: hit.containsMouse || cancel.activeFocus
        }
        MouseArea {
            id: hit
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.cancelled()
        }
    }
}
