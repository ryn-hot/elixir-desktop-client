import QtQuick

// Selectable list row with an icon tile, a title and a one-line summary.
// Selection is the same quiet grey used in the sidebar, so the colour stays in the icon tile.
// Tab reaches it; Return, Enter and Space choose it.
Item {
    id: root
    property string icon: "sliders"
    property color tone: Tokens.accent
    property string title: ""
    property string summary: ""
    property string status: ""            // short trailing word, e.g. "On"
    property string statusTone: "good"    // good | attention | bad | quiet
    property bool selected: false
    property bool hovered: hover.hovered
    property bool pressed: tap.pressed
    property bool chevron: false
    signal clicked()
    implicitHeight: 54
    implicitWidth: 320
    activeFocusOnTab: true
    Accessible.role: Accessible.ListItem
    Accessible.name: status !== "" ? title + ", " + summary + ", " + status : title + ", " + summary
    Accessible.selected: selected
    Accessible.onPressAction: clicked()
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    Keys.onSpacePressed: clicked()
    Rectangle {
        visible: root.activeFocus
        anchors.fill: parent; anchors.margins: -2; radius: Tokens.rCard + 2
        color: "transparent"; border.width: 2; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
    }
    Rectangle {
        anchors.fill: parent; radius: Tokens.rCard
        color: root.selected ? Qt.rgba(1, 1, 1, 0.115) : root.pressed ? Qt.rgba(0, 0, 0, 0.22) : root.hovered ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.0)
        border.width: root.selected ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.09)
        Behavior on color { ColorAnimation { duration: root.pressed ? Tokens.dPress : Tokens.dHover; easing.type: Tokens.ease } }
    }
    IconTile {
        x: 10; anchors.verticalCenter: parent.verticalCenter; size: 30
        icon: root.icon; tone: root.tone
    }
    Column {
        x: 52; anchors.verticalCenter: parent.verticalCenter; spacing: 2
        width: parent.width - 52 - 12 - trail.width - (trail.width > 0 ? 8 : 0)
        Txt { objectName: "listRowTitle"; width: parent.width; text: root.title; font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold }
        Txt { objectName: "listRowSummary"; width: parent.width; text: root.summary; font.pixelSize: Tokens.fsSmall; color: Tokens.text2 }
    }
    Row {
        id: trail
        anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 6
        StatusWord {
            objectName: "listRowStatus"
            visible: root.status !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.status; tone: root.statusTone
        }
        Icon { visible: root.chevron; name: "chevron-right"; size: 12; strokeWidth: 2.4; color: Tokens.text3; anchors.verticalCenter: parent.verticalCenter }
    }
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: tap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.clicked() }
}
