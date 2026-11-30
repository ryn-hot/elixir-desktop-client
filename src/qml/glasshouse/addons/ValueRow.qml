import QtQuick
import QtQuick.Controls
import ".."

// One value the server reports for an add-on, as a quiet row 40 tall: its label on the left and
// the value on the right, both as the server sends them ("Download rate", "15.1 MiB/s"). A value
// that is not words (a number, a switch, a list) is said in plain words. `help` puts a quiet
// line under the label (a section's policy in the details), and the row grows for it. A value
// too long for its room is cut, and shown whole on hover.
//
//     ValueRow { valueId: model.id; label: model.label; value: model.value; last: index === count - 1 }
Item {
    id: root
    property string valueId: ""             // the metric's id: the row's test name follows it
    property string label: ""
    property var value: ""
    property var options: []                // a choice's options, to say its value by its label
    property string help: ""
    property bool strong: false             // the value in white and semibold
    property bool last: false
    property var words: ownWords            // the page's AddonsText

    AddonsText { id: ownWords }

    readonly property string shownValue: typeof value === "string" ? value : words.valueWords(value, options)

    objectName: valueId !== "" ? "addonValue:" + valueId : ""
    implicitWidth: 376
    implicitHeight: help !== "" ? Math.max(40, labels.implicitHeight + 22) : 40
    height: implicitHeight
    Accessible.role: Accessible.StaticText
    Accessible.name: label + ", " + shownValue

    Column {
        id: labels
        x: 18; anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, valueText.x - x - 12)
        spacing: 2
        Txt { objectName: "valueRowLabel"; width: parent.width; text: root.label; font.pixelSize: Tokens.fsControl; color: Tokens.text2 }
        Txt {
            objectName: "valueRowHelp"
            visible: root.help !== ""
            width: parent.width; text: root.help; font.pixelSize: Tokens.fsSmall; color: Tokens.text3
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
    }
    Txt {
        id: valueText
        objectName: "valueRowValue"
        anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, root.width * 0.6)
        horizontalAlignment: Text.AlignRight
        text: root.shownValue
        font.pixelSize: Tokens.fsControl
        font.weight: root.strong ? Font.DemiBold : Font.Medium
        color: root.strong ? Tokens.text : Tokens.text2
        HoverHandler { id: valueHover }
        ToolTip.visible: valueHover.hovered && valueText.truncated
        ToolTip.text: valueText.text
        ToolTip.delay: 700
    }
    Rectangle {
        visible: !root.last
        x: 18; width: parent.width - 36; height: 1
        anchors.bottom: parent.bottom
        color: Tokens.hairline
    }
}
