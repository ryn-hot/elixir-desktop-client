import QtQuick
import QtQuick.Controls
import ".."

// A start or a playback that went wrong, in the middle of the window. One sentence a person can
// read leads; then the choices; then "Technical details", folded, for whoever looks after the
// server. Unfolded, the rows open in place under it and scroll inside the panel when long: the
// panel never grows past the window (32 kept clear above and below). The rows are the technical
// panel's own, and their list takes the keyboard in Tab order as there.
//
//   sentence              the reason, for people
//   retryFromText         "Try again from 1:12:40"; "" hides it
//   lowerOffered          shows "Try a lower quality"
//   rows                  the technical rows: a list of { label, value, code, group }, made by the
//                         page, as the technical panel takes them. Read by index and length.
//   detailsOpen           whether "Technical details" is unfolded (the panel folds it itself)
//   retryRequested()      "Try again"
//   retryFromRequested()  "Try again from …"
//   lowerRequested()      "Try a lower quality"
//   closeRequested()      "Close"
//   copied                the page sets it for two seconds after a copy: "Copy" says "Copied"
//   copyRequested()       "Copy" under the unfolded rows: the page does the copying
Item {
    id: root
    objectName: "playerFailure"
    property string sentence: ""
    property string retryFromText: ""
    property bool lowerOffered: false
    property var rows: []
    property bool detailsOpen: false
    property bool copied: false
    signal retryRequested()
    signal retryFromRequested()
    signal lowerRequested()
    signal closeRequested()
    signal copyRequested()

    readonly property string title: "This can't play right now"
    // The most height the panel may take: the window less 32 above and below.
    readonly property real room: parent ? parent.height - 64 : 656
    // Everything but the unfolded rows, which get what the window leaves (never less than a few
    // lines) and scroll inside it.
    readonly property real rest: 24 + head.implicitHeight + (detailsOpen ? 8 + 12 + 32 : 0) + 24
    readonly property real rowsRoom: Math.max(80, room - rest)
    readonly property real rowsHeight: detailsOpen ? Math.min(rowColumn.implicitHeight, rowsRoom) : 0

    width: Math.min(520, parent ? parent.width - 64 : 520)
    height: rest + rowsHeight
    Accessible.role: Accessible.AlertMessage
    Accessible.name: title + " " + sentence

    // A press on the panel stops here, so it does not also pause the film under it.
    PressShield { anchors.fill: parent }
    PlayerGlass { anchors.fill: parent; radius: Tokens.rPanel; strong: true }

    Column {
        id: head
        x: 24; y: 24; width: root.width - 48
        spacing: 0
        Row {
            spacing: 12
            Rectangle {
                width: 32; height: 32; radius: 9
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.rgba(Tokens.red.r, Tokens.red.g, Tokens.red.b, 0.20)
                Icon { anchors.centerIn: parent; name: "warning"; size: 17; color: Tokens.red }
            }
            Txt {
                objectName: "playerFailureTitle"
                anchors.verticalCenter: parent.verticalCenter
                width: head.width - 44
                text: root.title; font.pixelSize: Tokens.fsTitle3; font.weight: Font.Bold
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
        }
        Item { visible: root.sentence !== ""; width: 1; height: 10 }
        Txt {
            objectName: "playerFailureSentence"
            visible: root.sentence !== ""
            width: head.width
            text: root.sentence; font.pixelSize: Tokens.fsBody; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Item { width: 1; height: 22 }
        Flow {
            width: head.width
            spacing: 8
            Btn {
                objectName: "playerRetry"
                text: "Try again"; variant: "primary"
                onClicked: root.retryRequested()
            }
            Btn {
                objectName: "playerRetryFrom"
                visible: root.retryFromText !== ""
                text: root.retryFromText; variant: "secondary"
                onClicked: root.retryFromRequested()
            }
            Btn {
                objectName: "playerRetryLower"
                visible: root.lowerOffered
                text: "Try a lower quality"; variant: "secondary"
                onClicked: root.lowerRequested()
            }
            Btn {
                objectName: "playerFailureClose"
                text: "Close"; variant: "secondary"
                onClicked: root.closeRequested()
            }
        }
        Item { width: 1; height: 20 }
        Rectangle { width: head.width; height: 1; color: Tokens.hairline }
        Item { width: 1; height: 6 }
        // The folded disclosure: a 32 px row, the whole of it presses.
        Item {
            id: fold
            objectName: "playerFailureDetails"
            width: head.width; height: 32
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: "Technical details"
            Accessible.description: root.detailsOpen ? "Shown" : "Folded"
            Accessible.onPressAction: fold.toggle()
            Keys.onReturnPressed: fold.toggle()
            Keys.onEnterPressed: fold.toggle()
            Keys.onSpacePressed: fold.toggle()
            function toggle() { root.detailsOpen = !root.detailsOpen }
            Rectangle {
                x: -8; width: parent.width + 16; height: parent.height; radius: Tokens.rControl
                color: foldTap.pressed ? Tokens.fillPressed : foldHover.hovered ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
            }
            Rectangle {
                objectName: "playerFailureDetailsFocus"
                visible: fold.activeFocus
                x: -8; width: parent.width + 16; height: parent.height; radius: Tokens.rControl
                color: "transparent"; border.width: 2; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: root.detailsOpen ? "chevron-down" : "chevron-right"; size: 14; color: Tokens.text2; strokeWidth: 2.2
                }
                Txt {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Technical details"; font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold; color: Tokens.text2
                    elide: Text.ElideNone
                }
            }
            HoverHandler { id: foldHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: foldTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: fold.toggle() }
        }
    }

    // The unfolded rows, built only while unfolded, scrolling inside the panel when long.
    TechPanel.KeyScroller {
        id: scroller
        objectName: "playerFailureRows"
        visible: root.detailsOpen
        x: 24; y: 24 + head.implicitHeight + 8
        width: root.width - 48; height: root.rowsHeight
        contentWidth: width; contentHeight: rowColumn.implicitHeight
        Accessible.name: "Technical details"
        Column {
            id: rowColumn
            width: scroller.width - 14
            Repeater {
                model: root.detailsOpen ? root.rows : []
                TechPanel.TechRow { width: rowColumn.width; all: root.rows }
            }
        }
        ScrollBar.vertical: ScrollBar {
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
    TechPanel.KeyRing { objectName: "playerFailureRowsFocus"; around: scroller }
    Item {
        id: copyRow
        visible: root.detailsOpen
        x: 24; y: scroller.y + scroller.height + 12
        width: root.width - 48; height: 32
        Btn {
            objectName: "playerFailureCopy"
            text: root.copied ? "Copied" : "Copy"
            sizeFor: "Copied"
            done: root.copied
            variant: "secondary"
            onClicked: root.copyRequested()
        }
    }
}
