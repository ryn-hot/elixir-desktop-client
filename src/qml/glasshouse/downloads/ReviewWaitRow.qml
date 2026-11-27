import QtQuick
import ".."

// One download in "Waiting for you": the plain tile, the title, what it is, and at the right in
// orange a short word on why it waits. The chosen one is lit in Settings' quiet grey. A press or
// Return chooses it; Up and Down go to the rows beside it.
Item {
    id: root
    objectName: "reviewWaitRow"
    property string rowId: ""
    property string kind: "tv"
    property string title: ""
    property string whatWords: ""
    property string whyWords: ""
    property bool selected: false
    property bool tabStop: false
    property bool hovered: hover.hovered
    property bool pressed: tap.pressed
    signal chosen()
    signal stepped(int by)
    implicitHeight: 58
    implicitWidth: 316
    opacity: enabled ? 1 : 0.6
    // Kept while it has the keyboard: Qt cannot take this away from the item that has it.
    activeFocusOnTab: tabStop || activeFocus
    Accessible.role: Accessible.ListItem
    Accessible.name: title + ", " + whatWords + (whyWords !== "" ? ", " + whyWords : "")
    Accessible.selected: selected
    Accessible.onPressAction: if (enabled) chosen()
    Keys.onReturnPressed: if (enabled) chosen()
    Keys.onEnterPressed: if (enabled) chosen()
    Keys.onSpacePressed: if (enabled) chosen()
    Keys.onUpPressed: if (enabled) stepped(-1)
    Keys.onDownPressed: if (enabled) stepped(1)

    Rectangle {
        visible: root.activeFocus
        anchors.fill: parent; anchors.margins: -2; radius: Tokens.rCard + 2
        color: "transparent"; border.width: 2; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
    }
    Rectangle {
        anchors.fill: parent; radius: Tokens.rCard
        color: root.selected ? Qt.rgba(1, 1, 1, 0.115) : root.pressed ? Qt.rgba(0, 0, 0, 0.22)
             : root.hovered && root.enabled ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.0)
        border.width: root.selected ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.09)
        Behavior on color { ColorAnimation { duration: root.pressed ? Tokens.dPress : Tokens.dHover; easing.type: Tokens.ease } }
    }
    ReviewTile { x: 12; anchors.verticalCenter: parent.verticalCenter; w: 28; kind: root.kind }
    Column {
        x: 52; anchors.verticalCenter: parent.verticalCenter; spacing: 2
        width: parent.width - 52 - 12 - why.width - 10
        Txt { objectName: "reviewWaitTitle"; width: parent.width; text: root.title; font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold }
        Txt { objectName: "reviewWaitWhat"; width: parent.width; text: root.whatWords; font.pixelSize: Tokens.fsSmall; color: Tokens.text2 }
    }
    Row {
        id: why
        anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
        spacing: 5
        visible: root.whyWords !== ""
        Rectangle { width: 7; height: 7; radius: 3.5; color: Tokens.orange; anchors.verticalCenter: parent.verticalCenter }
        Txt {
            objectName: "reviewWaitWhy"
            anchors.verticalCenter: parent.verticalCenter
            text: root.whyWords; elide: Text.ElideNone
            font.pixelSize: Tokens.fsSmall; font.weight: Font.DemiBold; color: "#FFB340"
        }
    }
    HoverHandler { id: hover; enabled: root.enabled; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: tap; enabled: root.enabled; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.chosen() }
}
