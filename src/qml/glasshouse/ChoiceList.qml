import QtQuick
import QtQuick.Controls

// A group of rows of which one is chosen, as a sheet's "How much": a round mark, the title in
// the row's weight, and a quieter detail beside it (or under it, `stacked`). The chosen row is
// filled with the accent's soft tint.
//
// It shows what it is told and only asks: a press, Space or Return says which one is wanted
// (`asked`), and the mark follows `chosen` when whoever holds the choice changes it. The chosen
// one is not asked for again.
//
// options is a plain list of { id, title, detail } or a model with those roles; the role names
// can be changed (idRole, titleRole, detailRole). An option is off when its `off` is true or its
// `usable` is false: it is dimmed, shows its own reason (reasonRole) in place of the detail, and
// cannot be asked for. A row whose badgeRole is true shows `badgeWords` at its right; with no
// badgeWords, a row shows its badgeRole's own words when they are not empty ("Matched to now").
//
// It is a ListView, so a long list (`rows` set) builds only the rows in sight, in its own window
// of that many rows with its own scrollbar. Without `rows` it is as tall as all its rows.
//
// The list is one Tab stop. Up and Down move the lit row and keep it in sight; Space and Return
// ask for it. The keyboard's ring shows once a key has been used in the list, or when Tab or
// Shift-Tab brought the keyboard in, so a list given the keyboard by its sheet on opening shows
// only the chosen row's fill. A screen reader is told the lit row. It is a Control, not a plain
// Item, only so that it knows how the keyboard came (focusReason).
Control {
    id: root
    property var options: []
    property string chosen: ""
    property bool busy: false
    property bool stacked: false
    property string label: ""              // what the choice is for, for a screen reader
    property string idRole: "id"
    property string titleRole: "title"
    property string detailRole: "detail"
    property string reasonRole: "reason"
    property string offRole: "off"
    property string usableRole: "usable"
    property string badgeRole: ""
    property string badgeWords: ""
    property real rows: 0                   // how many rows the window shows before it scrolls; 0: all
    // The row the keyboard is on: the chosen one until Up or Down moves it.
    property int moved: -1
    property int chosenTick: 0              // bumped by the rows, so `lit` finds the chosen one again
    readonly property int lit: {
        var seen = chosenTick
        var n = list.count
        if (moved >= 0 && moved < n) {
            return moved
        }
        for (var i = 0; i < n; ++i) {
            if (textOf(field(fieldsAt(i), idRole)) === chosen) {
                return i
            }
        }
        return n > 0 ? 0 : -1
    }
    property bool keyed: false              // Tab brought the keyboard, or a key was used in the list since
    readonly property bool live: enabled && !busy
    readonly property int count: list.count
    readonly property int rowHeight: stacked ? 54 : 42
    readonly property bool scrolls: rows > 0 && count > rows
    signal asked(string id)

    implicitWidth: 552
    implicitHeight: Math.round(Math.max(1, scrolls ? rows : count) * rowHeight)
    height: implicitHeight
    // A list with no rows has nothing to show the keyboard, so it is not a Tab stop. One that
    // loses its rows while it holds the keyboard stays one until the keyboard leaves: Qt will
    // not take the stop from the item that holds it.
    activeFocusOnTab: count > 0 || activeFocus
    Accessible.role: Accessible.List
    Accessible.name: label

    // A row's fields, from a plain list or from a model.
    function rowOf(model) {
        if (model === undefined || model === null) {
            return ({})
        }
        var plain = model.modelData
        return plain !== undefined && plain !== null && typeof plain === "object" ? plain : model
    }
    // The fields of row i, built or not.
    function fieldsAt(i) {
        if (options === undefined || options === null || i < 0) {
            return ({})
        }
        var row = typeof options.get === "function" ? options.get(i) : options[i]
        return row === undefined || row === null ? ({}) : row
    }
    function offAt(i) {
        var row = fieldsAt(i)
        return field(row, offRole) === true || field(row, usableRole) === false
    }
    function field(row, role) {
        if (role === "" || row === null || row === undefined) {
            return undefined
        }
        return row[role]
    }
    function textOf(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function ask(i) {
        if (!live || i < 0 || i >= count || offAt(i)) {
            return false
        }
        var id = textOf(field(fieldsAt(i), idRole))
        if (id === "" || id === chosen) {
            return false
        }
        asked(id)
        return true
    }
    function move(i) {
        keyed = true
        if (i >= 0 && i < count) {
            moved = i
            list.positionViewAtIndex(i, ListView.Contain)
        }
    }
    function pressed() {
        keyed = true
        if (lit >= 0) {
            list.positionViewAtIndex(lit, ListView.Contain)
        }
        ask(lit)
    }

    // Tab or Shift-Tab brought the keyboard here: show where it is. The focus a sheet gives at
    // opening shows only the chosen row's fill.
    onActiveFocusChanged: {
        keyed = activeFocus && (focusReason === Qt.TabFocusReason || focusReason === Qt.BacktabFocusReason)
        if (activeFocus) {
            moved = -1
            if (lit >= 0) list.positionViewAtIndex(lit, ListView.Contain)
        }
    }
    onChosenChanged: if (!activeFocus) moved = -1
    Keys.onUpPressed: move(lit - 1)
    Keys.onDownPressed: move(lit + 1)
    Keys.onSpacePressed: pressed()
    Keys.onReturnPressed: pressed()
    Keys.onEnterPressed: pressed()

    Rectangle {
        anchors.fill: parent
        radius: Tokens.rGroup; color: Tokens.group
        border.width: 1; border.color: Tokens.groupBorder
    }
    ListView {
        id: list
        objectName: "choiceView"
        anchors.fill: parent
        clip: root.scrolls
        model: root.options
        interactive: root.scrolls
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        activeFocusOnTab: false
        // The rows are made at once, as a Repeater would, not at the next frame: whoever reads
        // the list right after the options changed finds them.
        onCountChanged: forceLayout()
        onHeightChanged: forceLayout()
        ScrollBar.vertical: ScrollBar {
            objectName: "choiceBar"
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
            objectName: "choiceRow"
            required property int index
            required property var model
            readonly property var fields: root.rowOf(model)
            readonly property string choiceId: root.textOf(root.field(fields, root.idRole))
            readonly property string titleText: root.textOf(root.field(fields, root.titleRole))
            readonly property bool off: root.field(fields, root.offRole) === true || root.field(fields, root.usableRole) === false
            readonly property string detailText: off ? root.textOf(root.field(fields, root.reasonRole))
                                                     : root.textOf(root.field(fields, root.detailRole))
            // The badge's words: badgeWords on a row marked true, or the row's own words.
            readonly property string markText: {
                var mark = root.field(fields, root.badgeRole)
                if (root.badgeWords !== "") {
                    return mark === true ? root.badgeWords : ""
                }
                return typeof mark === "string" ? mark : ""
            }
            readonly property bool badged: markText !== ""
            readonly property bool chosen: choiceId !== "" && choiceId === root.chosen
            readonly property bool lit: root.activeFocus && root.lit === index
            width: ListView.view ? ListView.view.width : root.width
            height: root.rowHeight
            Accessible.role: Accessible.RadioButton
            Accessible.focusable: true
            Accessible.focused: lit
            Accessible.name: detailText !== "" ? titleText + ", " + detailText : titleText
            Accessible.checkable: true
            Accessible.checked: chosen
            Accessible.onPressAction: root.ask(index)
            onChosenChanged: root.chosenTick += 1
            onChoiceIdChanged: root.chosenTick += 1
            Component.onCompleted: root.chosenTick += 1

            Rectangle {
                objectName: "choiceFill"
                anchors.fill: parent; anchors.margins: 4; radius: Tokens.rControl
                visible: row.chosen
                color: Tokens.accentSoft
                border.width: 1; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.34)
            }
            Rectangle {   // a quiet wash under the pointer
                anchors.fill: parent; anchors.margins: 4; radius: Tokens.rControl
                visible: !row.chosen && !row.off && root.live && (hover.hovered || tap.pressed)
                color: tap.pressed ? Qt.rgba(0, 0, 0, 0.18) : Qt.rgba(1, 1, 1, 0.05)
            }
            Rectangle {   // the keyboard's place, once a key was used in the list
                objectName: "keyboardRing"
                visible: row.lit && root.keyed
                anchors.fill: parent; anchors.margins: 2; radius: Tokens.rControl + 2
                color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
            }
            Item {
                id: body
                objectName: "choiceBody"
                anchors.fill: parent
                opacity: row.off ? 0.45 : 1
                // the round mark
                Rectangle {
                    x: 16; width: 18; height: 18; radius: 9
                    anchors.verticalCenter: parent.verticalCenter
                    color: row.chosen ? Tokens.accent : Qt.rgba(1, 1, 1, 0.10)
                    border.width: 1; border.color: row.chosen ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.24)
                    Behavior on color { ColorAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
                    Rectangle { visible: row.chosen; anchors.centerIn: parent; width: 7; height: 7; radius: 3.5; color: "white" }
                }
                Txt {
                    id: title
                    objectName: "choiceTitle"
                    x: 46
                    y: root.stacked ? Math.round((row.height - height - 3 - detail.height) / 2)
                                    : Math.round((row.height - height) / 2)
                    width: Math.max(0, Math.min(implicitWidth, row.width - 46 - 14 - badge.room))
                    text: row.titleText
                    font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold
                }
                Txt {
                    id: detail
                    objectName: "choiceDetail"
                    visible: text !== ""
                    x: root.stacked ? 46 : title.x + title.width + 10
                    y: root.stacked ? title.y + title.height + 3 : Math.round((row.height - height) / 2)
                    width: Math.max(0, row.width - x - 14 - badge.room)
                    text: row.detailText
                    font.pixelSize: root.stacked ? Tokens.fsSmall : Tokens.fsControl
                    color: Tokens.text2
                }
            }
            Rectangle {
                id: badge
                objectName: "choiceBadge"
                readonly property real room: visible ? width + 12 : 0
                visible: row.badged
                anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                width: Math.round(badgeText.implicitWidth + 20); height: 24; radius: 12
                color: Qt.rgba(0.04, 0.52, 1.0, 0.20)
                border.width: 1; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.30)
                Txt {
                    id: badgeText
                    objectName: "choiceBadgeText"
                    anchors.centerIn: parent
                    text: row.markText; color: Tokens.accentInk; elide: Text.ElideNone
                    font.pixelSize: Tokens.fsSmall; font.weight: Font.DemiBold
                }
            }
            Rectangle {
                visible: row.index < list.count - 1
                x: 46; width: parent.width - 46 - 14; height: 1; anchors.bottom: parent.bottom; color: Tokens.hairline
            }
            HoverHandler { id: hover; enabled: root.live && !row.off; cursorShape: row.chosen ? Qt.ArrowCursor : Qt.PointingHandCursor }
            TapHandler {
                id: tap
                enabled: root.live && !row.off
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.ask(row.index)
            }
        }
    }
}
