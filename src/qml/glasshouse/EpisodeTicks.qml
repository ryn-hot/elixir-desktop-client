import QtQuick
import QtQuick.Controls

// A list of episodes with ticks that scrolls inside a sheet, in its own window of about six and
// a half rows with its own scrollbar, so the sheet's title, summary and buttons stay in sight.
// Each row: a tick, the episode's number, its name, and a quiet word at the right (an air date,
// or why it can be asked for). A shorter list is as tall as its rows.
//
// It shows what it is given and only asks: a press or Space says which episode and whether it
// is wanted (`asked`), and the tick follows the model when whoever holds the ticks changes it.
//
// model is a model or a plain list with the roles key, number, title, airWords and ticked; the
// role names can be changed (keyRole, numberRole, titleRole, asideRole, tickedRole). It is a
// ListView, so a season of hundreds builds only the rows in sight.
//
// The list is one Tab stop. Up and Down move the lit row and keep it in sight; Space ticks it.
// The keyboard's ring shows once a key has been used in the list or Tab brought the keyboard in,
// and a screen reader is told the lit row. Busy, it takes no press; the sheet that holds it greys
// it, once. It is a Control, not a plain Item, only so that it knows how the keyboard came
// (focusReason).
Control {
    id: root
    property var model: []
    property bool busy: false
    property string label: "Episodes"      // for a screen reader
    property string keyRole: "key"
    property string numberRole: "number"
    property string titleRole: "title"
    property string asideRole: "airWords"
    property string tickedRole: "ticked"
    property real rows: 6.5                // how many rows the window shows before it scrolls
    property int rowHeight: 40
    // The row the keyboard is on.
    property int lit: -1
    property bool keyed: false             // Tab brought the keyboard, or a key was used in the list since
    readonly property bool live: enabled && !busy
    readonly property int count: list.count
    readonly property bool scrolls: count > rows
    readonly property alias view: list
    signal asked(string key, bool wanted)

    implicitWidth: 552
    implicitHeight: Math.round(Math.min(count, rows) * rowHeight)
    height: implicitHeight
    // A list with no rows has nothing to show the keyboard, so it is not a Tab stop. One that
    // loses its rows while it holds the keyboard stays one until the keyboard leaves: Qt will
    // not take the stop from the item that holds it.
    activeFocusOnTab: count > 0 || activeFocus
    Accessible.role: Accessible.List
    Accessible.name: label

    function rowOf(model) {
        if (model === undefined || model === null) {
            return ({})
        }
        var plain = model.modelData
        return plain !== undefined && plain !== null && typeof plain === "object" ? plain : model
    }
    function textOf(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function ask(i) {
        var item = i >= 0 ? list.itemAtIndex(i) : null
        if (!live || item === null || item.rowKey === "") {
            return false
        }
        asked(item.rowKey, !item.ticked)
        return true
    }
    function light(i) {
        if (count === 0) {
            return
        }
        lit = Math.max(0, Math.min(count - 1, i))
        list.positionViewAtIndex(lit, ListView.Contain)
    }

    // Tab or Shift-Tab brought the keyboard here: show where it is.
    onActiveFocusChanged: {
        keyed = activeFocus && (focusReason === Qt.TabFocusReason || focusReason === Qt.BacktabFocusReason)
        if (activeFocus && (lit < 0 || lit >= count)) light(0)
    }
    onCountChanged: if (lit >= count) lit = count - 1
    Keys.onUpPressed: { keyed = true; light(lit - 1) }
    Keys.onDownPressed: { keyed = true; light(lit + 1) }
    Keys.onSpacePressed: {
        keyed = true
        if (lit < 0) light(0)
        list.positionViewAtIndex(lit, ListView.Contain)
        ask(lit)
    }

    Rectangle {
        anchors.fill: parent
        radius: Tokens.rGroup; color: Tokens.group
        border.width: 1; border.color: Tokens.groupBorder
    }
    ListView {
        id: list
        objectName: "episodeTicksView"
        anchors.fill: parent
        clip: true
        model: root.model
        interactive: root.scrolls
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        activeFocusOnTab: false
        ScrollBar.vertical: ScrollBar {
            objectName: "episodeTicksBar"
            visible: root.scrolls
            policy: root.scrolls ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
            width: 12
            padding: 4
            contentItem: Rectangle {
                implicitWidth: 5; radius: 2.5
                color: Qt.rgba(1, 1, 1, parent && parent.pressed ? 0.5 : 0.3)
            }
            background: Item {}
        }
        delegate: Item {
            id: row
            objectName: "episodeTickRow"
            required property int index
            required property var model
            readonly property var fields: root.rowOf(model)
            readonly property string rowKey: root.textOf(fields[root.keyRole])
            readonly property bool ticked: fields[root.tickedRole] === true
            readonly property string numberText: root.textOf(fields[root.numberRole])
            readonly property string titleText: root.textOf(fields[root.titleRole])
            readonly property string asideText: root.textOf(fields[root.asideRole])
            readonly property bool lit: root.activeFocus && root.lit === index
            width: ListView.view ? ListView.view.width : root.width
            height: root.rowHeight
            Accessible.role: Accessible.CheckBox
            Accessible.focusable: true
            Accessible.focused: lit
            Accessible.name: (numberText !== "" ? numberText + " " : "") + titleText
            Accessible.description: asideText
            Accessible.checkable: true
            Accessible.checked: ticked
            Accessible.onPressAction: root.ask(index)
            Accessible.onToggleAction: root.ask(index)

            Rectangle {   // a quiet wash under the pointer
                anchors.fill: parent; anchors.margins: 3; radius: Tokens.rControl
                visible: root.live && (hover.hovered || tap.pressed)
                color: tap.pressed ? Qt.rgba(0, 0, 0, 0.18) : Qt.rgba(1, 1, 1, 0.05)
            }
            Rectangle {   // the keyboard's place, once a key was used in the list
                objectName: "keyboardRing"
                visible: row.lit && root.keyed
                anchors.fill: parent; anchors.margins: 2; radius: Tokens.rControl + 2
                color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
            }
            Item {
                anchors.fill: parent
                Rectangle {
                    objectName: "episodeTickBox"
                    x: 16; width: 18; height: 18; radius: 5
                    anchors.verticalCenter: parent.verticalCenter
                    color: row.ticked ? Tokens.accent : Qt.rgba(1, 1, 1, 0.10)
                    border.width: 1; border.color: row.ticked ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.24)
                    Icon { visible: row.ticked; anchors.centerIn: parent; name: "check"; size: 13; strokeWidth: 2.8; color: "white" }
                }
                Txt {
                    objectName: "episodeTickNumber"
                    x: 46; width: 24; anchors.verticalCenter: parent.verticalCenter
                    text: row.numberText; font.pixelSize: Tokens.fsControl; color: Tokens.text3; elide: Text.ElideNone
                }
                Txt {
                    objectName: "episodeTickTitle"
                    x: 74; anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, aside.x - 74 - 16)
                    text: row.titleText; font.pixelSize: Tokens.fsBody
                }
                Txt {
                    id: aside
                    objectName: "episodeTickAside"
                    x: row.width - width - (root.scrolls ? 26 : 16); anchors.verticalCenter: parent.verticalCenter
                    text: row.asideText; font.pixelSize: Tokens.fsSmall; color: Tokens.text3; elide: Text.ElideNone
                }
            }
            Rectangle {
                visible: row.index < list.count - 1
                x: 46; width: parent.width - 46 - 14; height: 1; anchors.bottom: parent.bottom; color: Tokens.hairline
            }
            HoverHandler { id: hover; enabled: root.live; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                id: tap
                enabled: root.live
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    root.lit = row.index
                    root.ask(row.index)
                }
            }
        }
    }
}
