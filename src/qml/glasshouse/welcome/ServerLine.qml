import QtQuick
import ".."

// The one line under the line of welcome for what belongs to no field: the server isn't
// answering, its answer can't be read, a kept sign-in waits for the server. Centred on the card:
// a mark, the words, and a small blue link for the one thing to do about it.
//
//   text           the words
//   action         the link's words ("" for none)
//   actionBelow    the link goes on a line of its own under the words
//   tone           "problem" (red, the warning mark) | "calm" (quiet white, no mark: a wait that
//                  will sort itself out)
//   busy           a small spinner in place of the mark
//   actionPressed  the link was pressed (pointer, Return, Enter or Space)
Item {
    id: root
    objectName: "welcomeProblem"
    property string text: ""
    property string action: ""
    property bool actionBelow: false
    property string tone: "problem"
    property bool busy: false
    signal actionPressed()

    readonly property color ink: tone === "problem" ? Tokens.redText : Tokens.text2
    readonly property bool hasAction: action !== ""
    implicitWidth: 340
    implicitHeight: col.height
    Accessible.role: Accessible.AlertMessage
    Accessible.name: text

    Column {
        id: col
        width: parent.width
        Item {
            id: line
            width: parent.width
            readonly property real markW: (root.tone === "problem" || root.busy) ? 13 + 6 : 0
            readonly property real inlineActW: !root.actionBelow && root.hasAction ? inlineAct.implicitWidth : 0
            height: Math.max(words.height, inlineActW > 0 ? inlineAct.height : 0)
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                height: parent.height
                Item {
                    visible: line.markW > 0
                    width: line.markW; height: parent.height
                    Icon {
                        objectName: "welcomeProblemMark"
                        visible: !root.busy && root.tone === "problem"
                        y: Math.round(Math.max(0, (words.y + firstLine.height / 2) - size / 2))
                        name: "warning"; size: 13; color: root.ink; strokeWidth: 2.0
                    }
                    Spinner {
                        objectName: "welcomeProblemBusy"
                        visible: root.busy
                        running: visible
                        y: Math.round(Math.max(0, (words.y + firstLine.height / 2) - size / 2))
                        size: 13; color: root.ink
                    }
                }
                Txt {
                    id: words
                    objectName: "welcomeProblemText"
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(Math.ceil(implicitWidth), line.width - line.markW - line.inlineActW)
                    text: root.text; color: root.ink
                    font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                    horizontalAlignment: line.markW > 0 ? Text.AlignLeft : Text.AlignHCenter
                }
                Btn {
                    id: inlineAct
                    objectName: !root.actionBelow ? "welcomeProblemAction" : ""
                    visible: line.inlineActW > 0
                    anchors.verticalCenter: parent.verticalCenter
                    variant: "quiet"; size: "small"
                    text: root.action
                    onClicked: root.actionPressed()
                }
            }
            // the height of one line of the words, to set the mark beside the first line
            Txt { id: firstLine; visible: false; text: "X"; font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium }
        }
        Btn {
            objectName: root.actionBelow ? "welcomeProblemAction" : ""
            visible: root.actionBelow && root.hasAction
            anchors.horizontalCenter: parent.horizontalCenter
            variant: "quiet"; size: "small"
            text: root.action
            onClicked: root.actionPressed()
        }
    }
}
