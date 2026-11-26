import QtQuick

// A box for several lines of text that someone pastes or types, such as the settings file of a
// VPN. A label above, a quiet hint while it is empty, and an error line below, as on Field.
// `secret` is for text that holds a key: it is shown as typed while the box has the keyboard,
// and as "Pasted: N lines" when it has not, so it is not left on screen.
Item {
    id: root
    property string label: ""
    property alias text: input.text
    property string placeholder: ""
    property string error: ""
    property bool secret: false
    property int boxH: 132
    property bool focused: input.activeFocus
    signal edited(string text)
    readonly property int lines: input.text === "" ? 0 : input.text.split("\n").length
    implicitWidth: 400
    implicitHeight: (label !== "" ? 22 : 0) + boxH + (error !== "" ? 22 : 0)
    opacity: enabled ? 1 : 0.4
    Accessible.role: Accessible.EditableText
    Accessible.name: label
    function clear() { input.text = ""; root.edited("") }

    Txt {
        visible: root.label !== ""
        text: root.label; font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
    }
    Item {
        id: box
        y: root.label !== "" ? 22 : 0
        width: parent.width; height: root.boxH
        Rectangle {
            anchors.fill: parent; anchors.margins: -3; radius: Tokens.rControl + 3
            color: "transparent"; border.width: 3
            border.color: root.error !== "" ? Qt.rgba(1, 0.27, 0.23, 0.32) : Qt.rgba(0.04, 0.52, 1.0, 0.45)
            opacity: root.focused || root.error !== "" ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
        }
        Rectangle {
            anchors.fill: parent; radius: Tokens.rControl
            color: root.focused ? Qt.rgba(0, 0, 0, 0.34) : Qt.rgba(1, 1, 1, 0.08)
            border.width: 1
            border.color: root.error !== "" ? Tokens.red : root.focused ? Tokens.accent : Qt.rgba(1, 1, 1, 0.10)
        }
        Flickable {
            id: view
            anchors.fill: parent; anchors.margins: 9
            contentWidth: width; contentHeight: input.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            function keepInSight(r) {
                if (contentY > r.y) contentY = r.y
                else if (contentY + height < r.y + r.height) contentY = r.y + r.height - height
            }
            TextEdit {
                id: input
                objectName: "textBoxInput"
                width: view.width
                height: Math.max(view.height, implicitHeight)
                opacity: root.secret && !activeFocus && text !== "" ? 0 : 1
                activeFocusOnTab: true
                selectByMouse: true
                wrapMode: TextEdit.WrapAnywhere
                textFormat: TextEdit.PlainText
                color: Tokens.text; renderType: Tokens.textRender
                font.family: Qt.platform.os === "osx" ? "Menlo" : Qt.platform.os === "windows" ? "Consolas" : "monospace"
                font.pixelSize: Tokens.fsSmall
                selectionColor: Tokens.accent; selectedTextColor: "white"
                onTextChanged: if (activeFocus) root.edited(text)
                onCursorRectangleChanged: view.keepInSight(cursorRectangle)
                Keys.onTabPressed: function(event) { nextItemInFocusChain(true).forceActiveFocus(); event.accepted = true }
                Keys.onBacktabPressed: function(event) { nextItemInFocusChain(false).forceActiveFocus(); event.accepted = true }
            }
        }
        Txt {
            objectName: "textBoxHint"
            visible: input.text === ""
            x: 11; y: 9; width: parent.width - 22
            text: root.placeholder; color: Tokens.text3; font.pixelSize: Tokens.fsControl
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
        Txt {
            objectName: "textBoxKept"
            visible: root.secret && !input.activeFocus && input.text !== ""
            x: 11; y: 9; width: parent.width - 22
            text: root.lines === 1 ? "Pasted: 1 line. Click to see it." : "Pasted: " + root.lines + " lines. Click to see them."
            color: Tokens.text2; font.pixelSize: Tokens.fsControl
        }
        HoverHandler { cursorShape: Qt.IBeamCursor }
    }
    Row {
        visible: root.error !== ""
        y: box.y + root.boxH + 7; spacing: 5
        Icon { name: "warning"; size: 13; color: Tokens.redText; strokeWidth: 2.0; anchors.verticalCenter: parent.verticalCenter }
        Txt { objectName: "textBoxError"; text: root.error; color: Tokens.redText; font.pixelSize: Tokens.fsSmall; anchors.verticalCenter: parent.verticalCenter }
    }
}
