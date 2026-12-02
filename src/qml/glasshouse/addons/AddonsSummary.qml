import QtQuick
import ".."

// The top of the Add-ons page, set as the top of Downloads is: one line in large type that says
// how many add-ons there are and the one thing that matters most, a quiet line under it with the
// other counts, and, after a read that did not work, "May be out of date…" in orange, once. On the
// right, on the headline's middle: "Get more add-ons" and the refresh button ("Check again"), which
// turns into a small spinner while its read is out. The button keeps the keyboard meanwhile, so
// the spinner wears its ring.
//
// While the frame's one install is under way (or ended unseen), its line sits under the headline:
// "Installing <name>" with "See steps", which opens the install's sheet through the frame. It
// takes no room when there is none; a long name is cut inside the column and read whole on hover.
//
//   getMore()      "Get more add-ons"
//   checkAgain()   the refresh button
Item {
    id: root

    // The words; the page hands in its own, else the summary keeps its own.
    property var text: null
    AddonsText { id: ownWords }
    readonly property var wordList: text !== null && text !== undefined ? text : ownWords
    property string headline: ""
    property string detail: ""
    property string staleWords: ""
    property bool showGet: true                // hidden when the page's own panel offers the same
    property bool checking: false              // the refresh button's read is out
    property var installs: null                // the frame's install store, or null
    property var frame: null                   // the frame, for "See steps"

    signal getMore()
    signal checkAgain()

    // "Get more add-ons", for the page to give the keyboard to.
    readonly property Item getMoreButton: getMoreButton_

    implicitHeight: Math.max(62, lines.implicitHeight)
    height: implicitHeight

    Column {
        id: lines
        width: Math.max(0, root.width - buttons.width - 16)
        spacing: 6
        // It wraps at a narrow width rather than being cut.
        Txt {
            objectName: "addonsHeadline"
            width: parent.width
            text: root.headline
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            font.pixelSize: 28; font.weight: Font.Bold; font.letterSpacing: -0.4
        }
        Flow {
            width: parent.width
            spacing: 10
            Txt {
                objectName: "addonsDetail"
                visible: root.detail !== ""
                width: Math.min(implicitWidth, parent.width)
                text: root.detail
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                font.pixelSize: Tokens.fsControl; color: Tokens.text2
            }
            Row {
                visible: root.staleWords !== ""
                spacing: 6
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "warning"; size: 13; strokeWidth: 2.2; color: Tokens.orange
                }
                Txt {
                    objectName: "addonsStale"
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.staleWords
                    elide: Text.ElideNone
                    font.pixelSize: Tokens.fsControl; color: Tokens.orange
                }
            }
            InstallLine {
                store: root.installs
                frame: root.frame
                maxWidth: parent.width
            }
        }
    }

    Row {
        id: buttons
        anchors.right: parent.right
        y: 2
        spacing: 8
        Btn {
            id: getMoreButton_
            objectName: "addonsGetMore"
            visible: root.showGet
            icon: "plus"
            text: root.wordList.getMore
            onClicked: root.getMore()
        }
        Item {
            width: 32; height: 32
            IconBtn {
                id: checkButton
                objectName: "addonsCheckAgain"
                visible: !root.checking
                anchors.fill: parent
                size: 32; variant: "filled"; icon: "refresh"; iconSize: 15
                label: root.wordList.checkAgain
                tabStop: true
                onClicked: root.checkAgain()
            }
            Rectangle {
                objectName: "addonsChecking"
                visible: root.checking
                anchors.fill: parent
                radius: Tokens.rControl
                color: Tokens.fill; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
                Accessible.role: Accessible.StaticText
                Accessible.name: root.wordList.checkAgain
                Spinner { anchors.centerIn: parent; size: 14; color: Tokens.text }
                // The ring of the hidden button that still has the keyboard.
                Rectangle {
                    objectName: "addonsCheckingRing"
                    visible: checkButton.activeFocus
                    anchors.fill: parent; anchors.margins: -3
                    radius: Tokens.rControl + 3
                    color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
                }
            }
        }
    }
}
