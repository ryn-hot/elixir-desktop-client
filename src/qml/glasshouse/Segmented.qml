import QtQuick

// Segmented control for a few short choices. options: strings, or { label, count }.
// It shows what is true: a tap on another segment asks for it (`picked`), and the raised
// segment follows `index`. Tab reaches it; Left and Right ask for the neighbour.
Item {
    id: root
    property var options: []
    property int index: 0
    property bool busy: false
    property int hoveredIndex: -1
    property int segH: 32
    property int padH: 14
    property string label: ""             // what the choice is for, for a screen reader
    readonly property bool live: enabled && !busy
    signal picked(int i)
    implicitHeight: segH
    implicitWidth: row.implicitWidth + 4
    opacity: enabled ? 1 : 0.4
    activeFocusOnTab: true
    Accessible.role: Accessible.PageTabList
    Accessible.name: label
    Keys.onLeftPressed: if (live && index > 0) picked(index - 1)
    Keys.onRightPressed: if (live && index < options.length - 1) picked(index + 1)

    readonly property Item target: { var n = rep.count; return index >= 0 ? rep.itemAt(root.index) : null }

    Rectangle {
        visible: root.activeFocus
        anchors.fill: parent; anchors.margins: -3; radius: Tokens.rControl + 3
        color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
    }
    Rectangle {
        anchors.fill: parent; radius: Tokens.rControl
        color: Qt.rgba(1, 1, 1, 0.07); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.07)
    }
    Rectangle {   // the raised, selected segment
        id: thumb
        visible: root.target !== null
        y: 2; height: root.segH - 4; radius: 6
        x: root.target ? root.target.x + 2 : 2
        width: root.target ? root.target.width : 0
        color: Qt.rgba(1, 1, 1, 0.19)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10)
        Behavior on x { NumberAnimation { duration: Tokens.dState; easing.type: Tokens.ease } }
        Behavior on width { NumberAnimation { duration: Tokens.dState; easing.type: Tokens.ease } }
        Rectangle { y: parent.height; x: 4; width: parent.width - 8; height: 1; color: Qt.rgba(0, 0, 0, 0.25) }
    }
    Row {
        id: row
        x: 2; y: 2
        Repeater {
            id: rep
            model: root.options
            Item {
                id: seg
                required property int index
                required property var modelData
                readonly property bool sel: index === root.index
                readonly property string lbl: typeof modelData === "string" ? modelData : String(modelData.label || "")
                readonly property string cnt: typeof modelData === "string" || modelData.count === undefined ? "" : String(modelData.count)
                objectName: "segment"
                width: Math.round(inner.implicitWidth + root.padH * 2); height: root.segH - 4
                Accessible.role: Accessible.PageTab
                Accessible.name: lbl
                Accessible.selected: sel
                Accessible.onPressAction: if (root.live && !seg.sel) root.picked(seg.index)
                Rectangle {
                    anchors.fill: parent; radius: 6
                    color: segTap.pressed && root.live ? Qt.rgba(0, 0, 0, 0.22) : Qt.rgba(1, 1, 1, 0.07)
                    visible: !seg.sel && root.live && (seg.index === root.hoveredIndex || segHover.hovered || segTap.pressed)
                }
                Rectangle {
                    visible: seg.index > 0 && !seg.sel && seg.index - 1 !== root.index
                    width: 1; height: 14; anchors.verticalCenter: parent.verticalCenter; color: Qt.rgba(1, 1, 1, 0.12)
                }
                Row {
                    id: inner
                    anchors.centerIn: parent; spacing: 6
                    Txt {
                        text: seg.lbl; font.pixelSize: Tokens.fsControl; font.weight: Font.Medium
                        color: seg.sel ? Tokens.text : Tokens.text2; elide: Text.ElideNone
                    }
                    Txt {
                        visible: seg.cnt !== ""
                        text: seg.cnt; font.pixelSize: Tokens.fsControl
                        color: seg.sel ? Tokens.text2 : Tokens.text3; elide: Text.ElideNone
                    }
                }
                HoverHandler { id: segHover; enabled: root.live; cursorShape: Qt.PointingHandCursor }
                TapHandler { id: segTap; enabled: root.live; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: if (!seg.sel) root.picked(seg.index) }
            }
        }
    }
}
