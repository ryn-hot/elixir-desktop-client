import QtQuick
import ".."

// "Skip intro" (recap, preview, credits, ending): a large glass button, words and an arrow,
// bottom right. It stays on screen for as long as the part lasts, controls shown or not.
// Tab reaches it; Return, Enter and Space press it.
//
//   text       the words ("Skip intro")
//   pressed()  the person asked to skip
Item {
    id: root
    objectName: "playerSkip"
    property string text: "Skip intro"
    signal pressed()

    width: row.implicitWidth + 44; height: 44
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: root.pressed()
    Keys.onReturnPressed: root.pressed()
    Keys.onEnterPressed: root.pressed()
    Keys.onSpacePressed: root.pressed()

    readonly property bool down: tap.pressed
    scale: down ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: Tokens.dPress; easing.type: Tokens.ease } }

    // keyboard focus ring
    Rectangle {
        objectName: "playerSkipFocus"
        visible: root.activeFocus
        anchors.fill: parent; anchors.margins: -3; radius: 15
        color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
    }
    PlayerGlass { anchors.fill: parent; radius: 12 }
    Rectangle {
        anchors.fill: parent; radius: 12
        color: root.down ? Tokens.fillPressed : hover.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.0)
        Behavior on color { ColorAnimation { duration: root.down ? Tokens.dPress : Tokens.dHover; easing.type: Tokens.ease } }
    }
    Row {
        id: row
        anchors.centerIn: parent; spacing: 10
        opacity: root.down ? 0.80 : 1
        Txt {
            objectName: "playerSkipText"
            anchors.verticalCenter: parent.verticalCenter
            text: root.text; font.pixelSize: Tokens.fsHeadline; font.weight: Font.DemiBold; elide: Text.ElideNone
        }
        Icon { anchors.verticalCenter: parent.verticalCenter; name: "arrow-right"; size: 17; strokeWidth: 2.2; color: Tokens.text }
    }
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: tap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.pressed() }
}
