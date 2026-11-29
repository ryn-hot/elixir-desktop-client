import QtQuick
import QtQuick.Controls
import ".."

// "Technical details": a calm list at the right of the window, opened by the info button. Each
// row: a plain label, then the plain answer and, after it, the server's own word in a fixed-width
// face; a small heading where the rows' group changes. Long values wrap; a value of several lines
// (a log) is shown in the fixed-width face. The rows scroll inside the panel when long, with the
// heading and "Copy" kept in sight; the list takes the keyboard in Tab order and Up, Down,
// Page Up and Page Down move it.
//
//   rows             the technical rows: a list of { label, value, code, group }, made by the
//                    page; a row may have only a value or only a code. Read by index and length.
//   copied           the page sets it for two seconds after a copy: the button says "Copied"
//   room             the most height the panel may take (by default down to 24 above the
//                    bottom of what holds it); the page lowers it to keep clear of the bar
//   copyRequested()  "Copy": the page does the copying
//   closeRequested() the close button
Item {
    id: root
    objectName: "playerTech"
    property var rows: []
    property bool copied: false
    property real room: parent ? parent.height - y - 24 : 600
    signal copyRequested()
    signal closeRequested()

    readonly property real headHeight: 56
    readonly property real footHeight: 1 + 16 + foot.height + 20
    readonly property real fullHeight: headHeight + rowColumn.implicitHeight + footHeight

    width: 380
    height: Math.min(fullHeight, Math.max(headHeight + footHeight + 80, room))
    Accessible.role: Accessible.Grouping
    Accessible.name: "Technical details"

    // One technical row: a small heading when its group changes, the plain label, then the plain
    // answer in the ordinary face and the server's own word after it in a fixed-width face, as
    // the drawing shows them. A value of several lines (a log) is set in the fixed-width face too.
    // The failure panel uses the same row (TechPanel.TechRow).
    component TechRow: Column {
        id: techRow
        required property var modelData
        required property int index
        property var all: []
        readonly property string fixedFace: Qt.platform.os === "osx" ? "Menlo" : Qt.platform.os === "windows" ? "Consolas" : "monospace"
        function field(row, key) {
            return row && row[key] !== undefined && row[key] !== null ? String(row[key]) : ""
        }
        readonly property string label: field(modelData, "label")
        readonly property string group: field(modelData, "group")
        readonly property string before: index > 0 && all ? field(all[index - 1], "group") : ""
        readonly property bool heads: group !== "" && (index === 0 || group !== before)
        readonly property string value: field(modelData, "value")
        readonly property string code: field(modelData, "code")
        readonly property bool log: value.indexOf("\n") >= 0
        spacing: 0
        Accessible.role: Accessible.StaticText
        Accessible.name: label + ": " + [value, code].filter(function(w) { return w !== "" }).join(", ")
        Txt {
            objectName: "techGroup"
            visible: techRow.heads
            width: parent.width
            topPadding: techRow.index > 0 ? 14 : 2; bottomPadding: 2
            text: techRow.group; font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold
        }
        Rectangle { visible: techRow.index > 0 && !techRow.heads; width: parent.width; height: 1; color: Tokens.hairline }
        Item { width: 1; height: 10 }
        Txt {
            objectName: "techLabel"
            width: parent.width
            text: techRow.label
            font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
        }
        Item { width: 1; height: 4 }
        Flow {
            width: parent.width
            spacing: 8
            Txt {
                objectName: "techValue"
                visible: techRow.value !== ""
                width: techRow.log ? parent.width : Math.min(implicitWidth, parent.width)
                text: techRow.value
                font.pixelSize: techRow.log ? Tokens.fsSmall : Tokens.fsControl
                font.weight: techRow.log ? Font.Normal : Font.Medium
                font.family: techRow.log ? techRow.fixedFace : Tokens.fontFamily
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere; elide: Text.ElideNone
            }
            Txt {
                objectName: "techCode"
                visible: techRow.code !== ""
                width: Math.min(implicitWidth, parent.width)
                text: techRow.code
                font.pixelSize: Tokens.fsSmall; font.family: techRow.fixedFace
                // Quieter beside the plain answer; the line's whole answer when it stands alone.
                color: techRow.value !== "" ? Tokens.text2 : Tokens.text
                topPadding: techRow.value !== "" && !techRow.log ? 1 : 0
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere; elide: Text.ElideNone
            }
        }
        Item { width: 1; height: 10 }
    }

    // A list of rows that the keyboard can scroll: it takes the keyboard in Tab order, Up and
    // Down move it a line, Page Up and Page Down a page. The failure panel uses it too.
    component KeyScroller: Flickable {
        id: keyScroller
        readonly property bool scrolls: contentHeight > height + 0.5
        readonly property real step: 40
        function scrollBy(dy) {
            contentY = Math.max(0, Math.min(Math.max(0, contentHeight - height), contentY + dy))
        }
        activeFocusOnTab: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Accessible.role: Accessible.List
        Keys.onUpPressed: scrollBy(-step)
        Keys.onDownPressed: scrollBy(step)
        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_PageUp) {
                scrollBy(-Math.max(step, height - step))
                event.accepted = true
            } else if (event.key === Qt.Key_PageDown) {
                scrollBy(Math.max(step, height - step))
                event.accepted = true
            }
        }
    }

    // Where the keyboard is, around a list of rows.
    component KeyRing: Rectangle {
        property Item around: null
        visible: around !== null && around.visible && around.activeFocus
        x: around ? around.x - 6 : 0; y: around ? around.y - 2 : 0
        width: around ? around.width + 12 : 0; height: around ? around.height + 4 : 0
        radius: Tokens.rControl
        color: "transparent"; border.width: 2; border.color: Qt.rgba(Tokens.accent.r, Tokens.accent.g, Tokens.accent.b, 0.6)
    }

    // A press on the panel stops here, so it does not also pause the film under it.
    PressShield { anchors.fill: parent }
    PlayerGlass { anchors.fill: parent; radius: Tokens.rPanel; strong: true }

    Item {
        x: 20; y: 14; width: root.width - 32; height: 32
        Txt {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 40
            text: "Technical details"; font.pixelSize: Tokens.fsHeadline; font.weight: Font.DemiBold
        }
        IconBtn {
            objectName: "playerTechClose"
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            icon: "close"; size: 32; iconSize: 15; iconStroke: 2.2
            label: "Close technical details"
            tabStop: true
            onClicked: root.closeRequested()
        }
    }

    KeyScroller {
        id: scroller
        objectName: "playerTechRows"
        x: 20; y: root.headHeight
        width: root.width - 40; height: Math.max(0, root.height - root.headHeight - root.footHeight)
        contentWidth: width; contentHeight: rowColumn.implicitHeight
        Accessible.name: "Technical details"
        Column {
            id: rowColumn
            // Room kept for the scroll bar whether it shows or not: the rows never re-wrap.
            width: scroller.width - 12
            Repeater {
                model: root.rows
                TechRow { width: rowColumn.width; all: root.rows }
            }
        }
        ScrollBar.vertical: ScrollBar {
            objectName: "playerTechScrollBar"
            visible: scroller.scrolls
            policy: scroller.scrolls ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
            width: 12; padding: 4
            contentItem: Rectangle {
                implicitWidth: 5; radius: 2.5
                color: Qt.rgba(1, 1, 1, parent && parent.pressed ? 0.5 : 0.3)
            }
            background: Item {}
        }
    }
    KeyRing { objectName: "playerTechRowsFocus"; around: scroller }

    Column {
        x: 20; y: root.height - root.footHeight; width: root.width - 40
        spacing: 0
        Rectangle { width: parent.width; height: 1; color: Tokens.hairline }
        Item { width: 1; height: 16 }
        Row {
            id: foot
            spacing: 12
            Btn {
                id: copyButton
                objectName: "playerTechCopy"
                text: root.copied ? "Copied" : "Copy"
                sizeFor: "Copied"
                done: root.copied
                variant: "secondary"
                onClicked: root.copyRequested()
            }
            Txt {
                anchors.verticalCenter: parent.verticalCenter
                width: root.width - 40 - copyButton.width - 12
                text: "Copies every line, to send to whoever runs the server."
                font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.15
            }
        }
    }
}
