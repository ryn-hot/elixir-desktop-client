import QtQuick
import ".."

// "Choose a picture" on one programme's page: a small grey heading and a quiet group with one row
// per picture the add-on offers, in its order: the picture's name, its quality and language, and
// a play mark at the right (a spinner while that picture's read or start is out). Each row is a
// button that plays that picture. Shown only when there are two or more.
//
// The rows are kept by their place: the server seals the pictures' keys anew at every read, so the
// rows are made again only when the number of pictures changes, and a row that has the keyboard
// keeps it across a read.
Column {
    id: root
    property var words: null                   // the page's LiveText
    property var pictures: []                  // [{ key, label, quality, language, protocolHint }]
    property string busyKey: ""                // the picture being started, "" when none
    signal chosen(string key)
    // The keyboard came to the row at `place`.
    signal keyboardTaken(int place)

    readonly property int count: rowRepeater.count
    function rowAt(i) { return rowRepeater.itemAt(i) }

    width: 744
    spacing: 0

    function said(value) {
        return value === undefined || value === null ? "" : String(value)
    }

    Item {
        width: parent.width; height: 32
        SectionHeader {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            small: true
            title: root.words !== null ? root.words.choosePictureWords : "Choose a picture"
        }
    }
    Item { width: 1; height: 4 }
    Group {
        width: parent.width
        Repeater {
            id: rowRepeater
            // A number, so a read that keeps the count keeps the rows.
            model: root.pictures ? root.pictures.length : 0
            Item {
                id: row
                required property int index
                readonly property var picture: index < root.pictures.length ? root.pictures[index] : ({})
                readonly property string key: root.said(picture.key)
                readonly property string label: root.words !== null ? root.words.pictureLabel(picture.label, index + 1) : root.said(picture.label)
                readonly property bool busy: root.busyKey !== "" && root.busyKey === key
                objectName: "programmePicture"
                width: root.width
                height: 52
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: root.words !== null ? root.words.watchName(label) : "Watch " + label
                Accessible.description: root.words !== null ? root.words.pictureLine(picture) : ""
                Accessible.onPressAction: row.press()
                Keys.onReturnPressed: function(event) { row.keyPress(event) }
                Keys.onEnterPressed: function(event) { row.keyPress(event) }
                Keys.onSpacePressed: function(event) { row.keyPress(event) }
                onActiveFocusChanged: if (activeFocus) root.keyboardTaken(index)

                function press() {
                    if (root.busyKey === "" && key !== "") {
                        root.chosen(key)
                    }
                }
                function keyPress(event) {
                    event.accepted = true
                    if (!event.isAutoRepeat) {
                        press()
                    }
                }

                Rectangle {   // under the pointer
                    anchors.fill: parent; anchors.margins: 1; radius: Tokens.rGroup - 1
                    color: Qt.rgba(1, 1, 1, rowHover.hovered ? 0.05 : 0)
                }
                Rectangle {   // the keyboard's ring
                    visible: row.activeFocus
                    anchors.fill: parent; anchors.margins: 2; radius: Tokens.rControl
                    color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
                }
                Txt {
                    x: 18; anchors.verticalCenter: parent.verticalCenter
                    width: 100
                    text: row.label
                    font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold
                }
                Txt {
                    x: 128; anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, row.width - x - 56)
                    text: root.words !== null ? root.words.pictureLine(row.picture) : ""
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                }
                Item {
                    width: 15; height: 15
                    anchors.right: parent.right; anchors.rightMargin: 20; anchors.verticalCenter: parent.verticalCenter
                    Icon { visible: !row.busy; anchors.centerIn: parent; name: "play"; size: 15; color: Tokens.text3 }
                    Spinner { visible: row.busy; running: visible; anchors.centerIn: parent; size: 15; color: Tokens.text2 }
                }
                Rectangle {
                    visible: row.index < rowRepeater.count - 1
                    x: 18; width: parent.width - 36; height: 1
                    anchors.bottom: parent.bottom
                    color: Tokens.hairline
                }
                HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: row.press() }
            }
        }
    }
}
