import QtQuick
import ".."

// "Details for fixing problems" at the foot of one programme's page: closed, a chevron and the
// words in grey. Opened, a quiet group of what someone fixing a problem looks for: the add-on, the
// programme's key, each picture's key and kind, and after a failure its code and the server's own
// words, all as sent. Keys are long: a value wraps inside its row, whole, and the row grows for it.
// The inside is built only once opened.
//
//     LiveFold { rows: store.foldRows }        rows: [{ label, value }]
//
// toggleName names the toggle, for a page with several folds; left alone it is "programmeFold".
Column {
    id: root
    property var words: null                   // the page's LiveText
    property var rows: []
    property bool open: false
    property string toggleName: "programmeFold"
    // How many rows are shown (0 while closed), and one of them, for tests.
    readonly property int count: inside.item ? inside.item.count : 0
    function rowAt(i) { return inside.item ? inside.item.rowAt(i) : null }
    readonly property alias toggleItem: toggleRow
    readonly property string monospace: Qt.platform.os === "osx" ? "Menlo" : Qt.platform.os === "windows" ? "Consolas" : "monospace"

    function toggle() { open = !open }

    width: 744
    spacing: 0

    Item {
        id: toggleRow
        objectName: root.toggleName
        width: Math.min(parent.width, toggleWords.implicitWidth + 24)
        height: 40
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: label.text
        // This Qt has no state for a control that opens something: it is told as a button that is
        // on while the details are open.
        Accessible.checkable: true
        Accessible.checked: root.open
        Accessible.onPressAction: root.toggle()
        Keys.onReturnPressed: function(event) { root.keyPress(event) }
        Keys.onEnterPressed: function(event) { root.keyPress(event) }
        Keys.onSpacePressed: function(event) { root.keyPress(event) }
        Rectangle {
            visible: toggleRow.activeFocus
            anchors.fill: parent; anchors.margins: 2; radius: Tokens.rControl
            color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
        }
        Row {
            id: toggleWords
            x: 4; anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Icon {
                name: root.open ? "chevron-down" : "chevron-right"
                size: 13; strokeWidth: 2.4; color: Tokens.text3
                anchors.verticalCenter: parent.verticalCenter
            }
            Txt {
                id: label
                anchors.verticalCenter: parent.verticalCenter
                text: root.words !== null ? root.words.foldWords : "Details for fixing problems"
                font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.text2
            }
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.toggle() }
    }
    // Return, Enter and Space open or close it once; a held key's repeats do nothing more.
    function keyPress(event) {
        event.accepted = true
        if (!event.isAutoRepeat) {
            toggle()
        }
    }

    Loader {
        id: inside
        active: root.open
        visible: active
        width: parent.width
        sourceComponent: Group {
            width: root.width
            readonly property int count: rowRepeater.count
            function rowAt(i) { return rowRepeater.itemAt(i) }
            Repeater {
                id: rowRepeater
                model: root.rows
                Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property string label: String(modelData.label)
                    readonly property string value: String(modelData.value)
                    objectName: "programmeFoldRow"
                    width: root.width
                    height: Math.max(40, Math.max(rowLabel.implicitHeight, rowValue.implicitHeight) + 22)
                    Accessible.role: Accessible.StaticText
                    Accessible.name: label + ", " + value
                    Txt {
                        id: rowLabel
                        x: 18; anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(Math.ceil(implicitWidth), Math.round(row.width * 0.4))
                        text: row.label
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                        font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    }
                    // The value whole, wrapped anywhere: a key has no spaces to break at.
                    Txt {
                        id: rowValue
                        objectName: "programmeFoldValue"
                        x: rowLabel.x + rowLabel.width + 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, row.width - x - 18)
                        horizontalAlignment: Text.AlignRight
                        text: row.value
                        wrapMode: Text.WrapAnywhere; elide: Text.ElideNone
                        font.pixelSize: Tokens.fsSmall; font.family: root.monospace; color: Tokens.text3
                    }
                    Rectangle {
                        visible: row.index < rowRepeater.count - 1
                        x: 18; width: parent.width - 36; height: 1
                        anchors.bottom: parent.bottom
                        color: Tokens.hairline
                    }
                }
            }
        }
    }
}
