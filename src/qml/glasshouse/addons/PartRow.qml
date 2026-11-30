import QtQuick
import QtQuick.Controls
import ".."

// One part of a set on the set's page (Prowlarr, Radarr, Sonarr in Arr Stack), 58 tall like a
// list's row, so the two sit in one group: its tile, its name, its sentence in plain words and
// its status word, and a chevron. Never counts of what it holds: those would need a heavy read
// of each part's own page. The whole row opens the part's own page (`opened`), by a press,
// Return, Enter or Space; not once its set is gone (`opens` false), when it only says what it
// last was. A name or a sentence too long for its room is cut, and shown whole on hover.
//
//     PartRow { extensionId: model.id; title: model.name; line: model.line
//               statusWords: model.statusWords; statusTone: model.statusTone
//               onOpened: function(id) { page.openPart(id) } }
Item {
    id: root
    property string extensionId: ""
    property string title: ""
    property string line: ""
    property string statusWords: ""
    property string statusTone: "good"
    property string icon: "grid"
    property color tone: Tokens.indigo
    property bool last: false
    property bool opens: true                // false: the row says what it was, and opens nothing
    property bool hovered: hover.hovered
    property bool pressed: tap.pressed
    signal opened(string extensionId)

    objectName: extensionId !== "" ? "addonPart:" + extensionId : ""
    implicitWidth: 744
    implicitHeight: 58
    height: implicitHeight
    activeFocusOnTab: opens
    Accessible.role: opens ? Accessible.Button : Accessible.ListItem
    Accessible.name: statusWords !== "" ? title + ", " + statusWords : title
    Accessible.description: line
    Accessible.onPressAction: open()
    Keys.onReturnPressed: open()
    Keys.onEnterPressed: open()
    Keys.onSpacePressed: open()
    function open() {
        if (opens) {
            opened(extensionId)
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Tokens.rControl
        color: !root.opens ? Qt.rgba(1, 1, 1, 0.0) : root.pressed ? Qt.rgba(0, 0, 0, 0.22) : root.hovered ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(1, 1, 1, 0.0)
    }
    Rectangle {
        objectName: "partRowRing"
        visible: root.activeFocus
        anchors.fill: parent; anchors.margins: 3; radius: Tokens.rControl
        color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
    }
    IconTile { x: 18; anchors.verticalCenter: parent.verticalCenter; size: 32; icon: root.icon; tone: root.tone }
    Column {
        x: 62; anchors.verticalCenter: parent.verticalCenter
        width: trail.x - 62 - 16
        spacing: 3
        Txt {
            id: partTitle
            objectName: "partRowTitle"
            width: parent.width; text: root.title; font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
            HoverHandler { id: titleHover }
            ToolTip.visible: titleHover.hovered && partTitle.truncated
            ToolTip.text: partTitle.text
            ToolTip.delay: 700
        }
        Txt {
            id: partLine
            objectName: "partRowLine"
            visible: root.line !== ""
            width: parent.width; text: root.line; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            HoverHandler { id: lineHover }
            ToolTip.visible: lineHover.hovered && partLine.truncated
            ToolTip.text: partLine.text
            ToolTip.delay: 700
        }
    }
    Row {
        id: trail
        anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
        spacing: 14
        StatusWord {
            objectName: "partRowStatus"
            visible: root.statusWords !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.statusWords; tone: root.statusTone
        }
        Icon { visible: root.opens; name: "chevron-right"; size: 13; strokeWidth: 2.2; color: Tokens.text3; anchors.verticalCenter: parent.verticalCenter }
    }
    Rectangle {
        visible: !root.last
        x: 62; width: parent.width - x - 18; height: 1
        anchors.bottom: parent.bottom
        color: Tokens.hairline
    }
    HoverHandler { id: hover; enabled: root.opens; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: tap; enabled: root.opens; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.open() }
}
