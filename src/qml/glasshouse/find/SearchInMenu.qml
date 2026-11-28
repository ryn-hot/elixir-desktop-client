import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import ".."

// The quiet "Search in: everywhere ▾" of Find & Add. It opens a short list with a tick on each
// row: "Everywhere" (or, for anime, Elixir's own lookup), then each add-on that can search, by
// its own name.
//
// It shows what the search store says is ticked and never ticks itself: a tick asks
// (`picked(id, wanted)`), and the list stays open for another. A tick that would change nothing
// ("Everywhere" when it is ticked) asks nothing.
//
// Tab reaches the button; Space, Return, Enter and Down open the list. In the list Up and Down
// move, Space and Return tick, and Escape closes it and puts the keyboard back on the button.
Item {
    id: root
    property string words: ""              // "Search in: everywhere"
    property var options: []               // { id, text, picked }
    property bool busy: false
    readonly property bool open: list.opened
    readonly property bool live: enabled && !busy
    signal picked(string id, bool wanted)

    function openList() {
        if (live && options.length > 0) {
            list.hadKeyboard = activeFocus
            panel.lit = 0
            list.open()
        }
    }
    function ask(i) {
        if (!live || i < 0 || i >= options.length) {
            return
        }
        var one = options[i]
        var id = String(one.id || "")
        if (id === "" && one.picked === true) {
            return                          // everywhere is ticked already: nothing would change
        }
        picked(id, id === "" ? true : one.picked !== true)
    }

    implicitHeight: 32
    implicitWidth: Math.round(row.implicitWidth + 24)
    activeFocusOnTab: true
    opacity: enabled ? 1 : 0.4
    Accessible.role: Accessible.ComboBox
    Accessible.name: words
    Accessible.onPressAction: openList()
    Keys.onSpacePressed: openList()
    Keys.onReturnPressed: openList()
    Keys.onEnterPressed: openList()
    Keys.onDownPressed: openList()

    Rectangle {
        visible: root.activeFocus && !root.open
        anchors.fill: parent; anchors.margins: -3; radius: Tokens.rControl + 3
        color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
    }
    Rectangle {
        anchors.fill: parent; radius: Tokens.rControl
        color: root.open || (tap.pressed && root.live) ? Tokens.fillPressed
             : hover.hovered && root.live ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.0)
        border.width: root.open ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.10)
        Behavior on color { ColorAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
    }
    Row {
        id: row
        anchors.centerIn: parent; spacing: 6
        Txt {
            objectName: "searchInWords"
            anchors.verticalCenter: parent.verticalCenter
            text: root.words; elide: Text.ElideNone
            font.pixelSize: Tokens.fsControl; font.weight: Font.Medium
            color: root.open ? Tokens.text : Tokens.text2
        }
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            name: "chevron-down"; size: 11; strokeWidth: 2.6
            color: root.open ? Tokens.text : Tokens.text2
        }
    }
    HoverHandler { id: hover; enabled: root.enabled; cursorShape: root.live ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { id: tap; enabled: root.live; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.open ? list.close() : root.openList() }

    // The ticks, hanging from the button, their right edge on the button's.
    Popup {
        id: list
        objectName: "searchInList"
        property bool hadKeyboard: false
        x: root.width - width
        y: root.height + 6
        width: Math.max(172, panel.implicitWidth)
        height: panel.implicitHeight
        padding: 0
        margins: 8
        modal: true
        focus: true
        // A press beside the list closes it when let go, and presses nothing else.
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnReleaseOutside
        onClosed: if (hadKeyboard) root.forceActiveFocus()
        Overlay.modal: PressShield {}
        background: Item {}
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Tokens.dHover } }
        exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Tokens.dPress } }
        contentItem: Item {
            id: panel
            property int lit: 0
            focus: true
            implicitWidth: Math.max(172, Math.ceil(widest.advanceWidth) + 37 + 22)
            implicitHeight: col.implicitHeight + 10
            Keys.onUpPressed: lit = Math.max(0, lit - 1)
            Keys.onDownPressed: lit = Math.min(root.options.length - 1, lit + 1)
            Keys.onSpacePressed: root.ask(lit)
            Keys.onReturnPressed: root.ask(lit)
            Keys.onEnterPressed: root.ask(lit)
            TextMetrics {
                id: widest
                font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsControl
                text: root.options.reduce(function(longest, one) {
                    return String(one.text).length > longest.length ? String(one.text) : longest
                }, "")
            }
            PressShield { anchors.fill: parent }
            Rectangle {   // shadow
                anchors.fill: parent; radius: Tokens.rCard; color: "black"; opacity: 0.9
                visible: GraphicsInfo.api !== GraphicsInfo.Software      // the shadow needs the graphics card
                layer.enabled: visible
                layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "black"; shadowOpacity: 0.55; shadowBlur: 1.0; blurMax: 40; shadowVerticalOffset: 10 }
            }
            Rectangle { anchors.fill: parent; radius: Tokens.rCard; color: Qt.rgba(0.16, 0.165, 0.19, 0.98); border.width: 1; border.color: Tokens.hairlineStrong }
            Column {
                id: col
                x: 5; y: 5; width: parent.width - 10
                Repeater {
                    model: root.options
                    Item {
                        id: line
                        required property int index
                        required property var modelData
                        readonly property string optionText: String(modelData.text)
                        readonly property bool picked: modelData.picked === true
                        readonly property bool hot: index === panel.lit
                        objectName: "searchInOption"
                        width: col.width; height: 32
                        Accessible.role: Accessible.CheckBox
                        Accessible.name: optionText
                        Accessible.checkable: true
                        Accessible.checked: picked
                        Accessible.onPressAction: root.ask(index)
                        Rectangle { anchors.fill: parent; radius: 6; color: Qt.rgba(1, 1, 1, lineTap.pressed ? 0.12 : 0.07); visible: line.hot }
                        // The tick shows what the store says; the row's own press asks.
                        Check {
                            x: 9; anchors.verticalCenter: parent.verticalCenter
                            checked: line.picked
                            enabled: false
                            opacity: 1
                            activeFocusOnTab: false
                        }
                        Txt {
                            x: 37; width: parent.width - 37 - 8; anchors.verticalCenter: parent.verticalCenter
                            text: line.optionText; font.pixelSize: Tokens.fsControl
                        }
                        Rectangle {
                            visible: line.index === 0 && root.options.length > 1
                            x: 8; width: parent.width - 16; height: 1; anchors.bottom: parent.bottom; color: Tokens.hairline
                        }
                        HoverHandler { onHoveredChanged: if (hovered) panel.lit = line.index; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            id: lineTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            grabPermissions: PointerHandler.TakeOverForbidden
                            onTapped: root.ask(line.index)
                        }
                    }
                }
            }
        }
    }
}
