import QtQuick
import QtQuick.Controls
import QtQuick.Effects

// A panel over the page for a task of a few steps (adding a VPN, say): a title, the task's own
// content, and its buttons at the foot. Nothing behind it can be pressed while it is up. Escape
// and the x close it; set `busy` while a request is out and neither will, so the answer is not
// lost.
//
// The content scrolls when the window is too short for it, with a scrollbar, and follows the
// keyboard: a control Tab moves to below what is in sight is scrolled into sight. What must be
// read before the buttons are pressed (what will happen, why it did not work) goes in `summary`,
// a part between the content and the buttons that never scrolls; the content has the room left.
//
//     Sheet {
//         id: sheet
//         title: "Add your own VPN"
//         Column { width: sheet.innerWidth; ... }            // the content
//         summary: [ Txt { width: sheet.innerWidth; text: "..." } ]
//         footer: [ Btn { text: "Cancel"; onClicked: sheet.close() }, Btn { text: "Add"; variant: "primary" } ]
//     }
Popup {
    id: root
    property string title: ""
    property string subtitle: ""
    property bool busy: false
    default property alias content: body.data
    property alias footer: foot.data
    property alias summary: still.data
    readonly property real innerWidth: width - 48
    // How tall the content and the summary together may get before the content scrolls. A head
    // grown for a long subtitle takes its growth from this room.
    readonly property real room: parent ? Math.max(160, parent.height - 220 - head.grown) : 400

    // Where the keyboard was when this opened: it goes back there when this closes, so that
    // someone working from the keyboard is not left nowhere.
    property Item cameFrom: null
    onAboutToShow: {
        var window = parent && parent.Window ? parent.Window.window : null
        cameFrom = window ? window.activeFocusItem : null
    }
    // The keyboard moved to a control of the content: scroll it into sight, the top first when
    // it is taller than what can be shown.
    function reveal(item) {
        var inner = scroller.contentItem
        var up = item
        while (up !== null && up !== undefined && up !== inner) {
            up = up.parent
        }
        if (up !== inner) {
            return
        }
        var top = item.mapToItem(inner, 0, 0).y
        var y = scroller.contentY
        if (top + item.height > y + scroller.height) {
            y = top + item.height - scroller.height + 8
        }
        if (top < y) {
            y = top - 8
        }
        scroller.contentY = Math.max(0, Math.min(scroller.contentHeight - scroller.height, y))
    }
    function giveBack() {
        var back = cameFrom
        cameFrom = null
        if (back !== null && back.visible && back.enabled) {
            back.forceActiveFocus()
        }
    }
    parent: Overlay.overlay
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: parent ? Math.round((parent.height - height) / 2) : 0
    width: 560
    height: head.height + scroller.height + still.height + bar.height
    onClosed: giveBack()
    padding: 0
    modal: true
    focus: true
    closePolicy: busy ? Popup.NoAutoClose : Popup.CloseOnEscape
    // The dimmed window behind takes presses and does nothing with them; so does the panel.
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.42); PressShield { anchors.fill: parent } }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Tokens.dHover } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Tokens.dPress } }
    background: Item {
        Rectangle {
            anchors.fill: parent; radius: Tokens.rPanel; color: "black"; opacity: 0.9
            visible: GraphicsInfo.api !== GraphicsInfo.Software      // the shadow needs the graphics card
            layer.enabled: visible
            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "black"; shadowOpacity: 0.6; shadowBlur: 1.0; blurMax: 56; shadowVerticalOffset: 18 }
        }
        Rectangle { anchors.fill: parent; radius: Tokens.rPanel; color: Qt.rgba(0.15, 0.155, 0.185, 0.98); border.width: 1; border.color: Tokens.hairlineStrong }
        PressShield { anchors.fill: parent }
    }
    contentItem: Item {
        id: panel
        Accessible.role: Accessible.Dialog
        Accessible.name: root.title
        Item {
            id: head
            // A subtitle of one line gives a head of 78; one that wraps (a long name in it) adds
            // what its lines after the first take.
            readonly property real grown: root.subtitle !== "" && subtitleText.lineCount > 1
                                          ? Math.ceil(subtitleText.implicitHeight - subtitleText.implicitHeight / subtitleText.lineCount) : 0
            width: parent.width; height: root.subtitle !== "" ? 78 + grown : 60
            Txt {
                objectName: "sheetTitle"
                x: 24; y: 20; width: parent.width - 24 - 52
                text: root.title; font.pixelSize: Tokens.fsTitle3; font.weight: Font.Bold
            }
            Txt {
                id: subtitleText
                objectName: "sheetSubtitle"
                visible: root.subtitle !== ""
                x: 24; y: 46; width: parent.width - 48
                text: root.subtitle; font.pixelSize: Tokens.fsControl; color: Tokens.text2
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere; elide: Text.ElideNone
            }
            IconBtn {
                objectName: "sheetClose"
                anchors.right: parent.right; anchors.rightMargin: 14; y: 14
                icon: "close"; size: 28; iconSize: 13; iconStroke: 2.2; color: Tokens.text2
                enabled: !root.busy
                label: "Close"
                tabStop: true
                onClicked: root.close()
            }
        }
        Flickable {
            id: scroller
            objectName: "sheetBody"
            readonly property bool scrolls: contentHeight > height + 0.5
            y: head.height; width: parent.width
            height: Math.min(body.height + 8, Math.max(80, root.room - still.height))
            contentWidth: width; contentHeight: body.height + 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column { id: body; x: 24; width: root.innerWidth }
            ScrollBar.vertical: ScrollBar {
                objectName: "sheetBodyBar"
                visible: scroller.scrolls
                policy: scroller.scrolls ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
                width: 12
                padding: 4
                contentItem: Rectangle {
                    implicitWidth: 5; radius: 2.5
                    color: Qt.rgba(1, 1, 1, parent && parent.pressed ? 0.5 : 0.3)
                }
                background: Item {}
            }
        }
        // The part that never scrolls: empty, it takes no room.
        Column {
            id: still
            objectName: "sheetSummary"
            x: 24; y: head.height + scroller.height; width: root.innerWidth
        }
        Connections {
            target: root.opened ? panel.Window.window : null
            // The window can be gone before the sheet is (a page taken down with its sheet open).
            function onActiveFocusItemChanged() {
                var window = panel.Window.window
                if (window) {
                    root.reveal(window.activeFocusItem)
                }
            }
        }
        Item {
            id: bar
            y: head.height + scroller.height + still.height; width: parent.width; height: 64
            Rectangle { width: parent.width; height: 1; color: Tokens.hairline }
            Row { id: foot; anchors.right: parent.right; anchors.rightMargin: 24; anchors.verticalCenter: parent.verticalCenter; spacing: 10; layoutDirection: Qt.LeftToRight }
        }
    }
}
