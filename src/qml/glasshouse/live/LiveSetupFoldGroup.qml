import QtQuick
import ".."

// A group of Live TV set-up that few people need, folded until someone opens it ("Allowed
// addresses", "Security keys"). Folded, it is one quiet card: a chevron, the group's name, one
// grey line saying what it is for, and a grey count. The whole head is one button; a press, or
// Return, Enter or Space, sends toggled() and the page decides whether it is open. Open, the
// card holds the group's rows by the group's state, as any group's card does, built only while
// open, and the group's own fold of the numbers kept for fixing problems follows under the card.
//
//   key           addresses or keys: its name is "liveSetupGroup_" + key, its head's "liveSetupFold_" + key
//   title, summary  the head's words
//   detail        a grey count at the head's right ("" = none)
//   open          drawn open (the page's)
//   state, failure, emptyWords, emptyButton, foldRows, words, rows, lead
//                 as a group's (LiveSetupGroup), for the inside
//
// A press of "Try again" inside sends retried().
Item {
    id: root
    property string key: ""
    property string title: ""
    property string summary: ""
    property string detail: ""
    property bool open: false
    property string state: "folded"
    property var failure: ({})
    property string emptyWords: ""
    property string emptyButton: ""
    property string emptyButtonName: "liveSetupGroupEmptyButton"
    property var foldRows: []
    property var words: null
    default property Component rows: null
    property Component lead: null
    signal toggled()
    signal retried()
    signal emptyPressed()

    objectName: "liveSetupGroup_" + key
    visible: state !== "hidden"
    width: 744
    height: whole.height
    implicitHeight: whole.height

    function lengthOf(list) {
        return list !== null && list !== undefined && typeof list.length === "number" ? list.length : 0
    }
    // Return, Enter and Space open or close it once; a held key's repeats do nothing more.
    function keyPressed(event) {
        event.accepted = true
        if (!event.isAutoRepeat) {
            toggled()
        }
    }

    Column {
        id: whole
        width: parent.width
        spacing: 0
        Group {
            id: card
            width: parent.width
            Item {
                id: head
                objectName: "liveSetupFold_" + root.key
                width: card.width
                height: Math.max(60, headWords.implicitHeight + 22)
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: root.title
                Accessible.description: root.summary
                // This Qt has no state for a control that opens something: it is told as a button
                // that is on while the group is open.
                Accessible.checkable: true
                Accessible.checked: root.open
                Accessible.onPressAction: root.toggled()
                Keys.onReturnPressed: function(event) { root.keyPressed(event) }
                Keys.onEnterPressed: function(event) { root.keyPressed(event) }
                Keys.onSpacePressed: function(event) { root.keyPressed(event) }
                Rectangle {
                    anchors.fill: parent; radius: Tokens.rGroup
                    color: headTap.pressed ? Qt.rgba(0, 0, 0, 0.22) : headHover.hovered ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.0)
                }
                Icon {
                    objectName: "liveSetupFoldChevron"
                    x: 18; anchors.verticalCenter: parent.verticalCenter
                    name: root.open ? "chevron-down" : "chevron-right"
                    size: 13; strokeWidth: 2.4; color: Tokens.text2
                }
                Column {
                    id: headWords
                    x: 42; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 18 - (count.visible ? count.width + 16 : 0)
                    spacing: 3
                    Txt {
                        objectName: "liveSetupFoldTitle"
                        width: parent.width
                        text: root.title
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                        font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
                    }
                    Txt {
                        objectName: "liveSetupFoldSummary"
                        visible: text !== ""
                        width: parent.width
                        text: root.summary
                        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
                        font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                    }
                }
                Txt {
                    id: count
                    objectName: "liveSetupFoldCount"
                    visible: root.detail !== ""
                    anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter
                    text: root.detail; elide: Text.ElideNone
                    font.pixelSize: Tokens.fsControl; color: Tokens.text3
                }
                Rectangle {
                    visible: root.open
                    x: 18; width: parent.width - 36; height: 1
                    anchors.bottom: parent.bottom
                    color: Tokens.hairline
                }
                HoverHandler { id: headHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { id: headTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.toggled() }
            }
            // The inside is built only while open.
            Loader {
                id: inside
                active: root.open && root.state !== "hidden"
                visible: active
                width: card.width
                sourceComponent: LiveSetupGroup.CardBody {
                    width: card.width
                    title: root.title
                    cardState: root.state
                    failure: root.failure
                    emptyWords: root.emptyWords
                    emptyButton: root.emptyButton
                    emptyButtonName: root.emptyButtonName
                    words: root.words
                    rows: root.rows
                    lead: root.lead
                    onRetried: root.retried()
                    onEmptyPressed: root.emptyPressed()
                }
            }
        }
        Item {
            visible: groupFold.visible
            width: 1; height: 6
        }
        LiveFold {
            id: groupFold
            x: 2
            width: parent.width - 2
            visible: root.open && (root.state === "shown" || root.state === "listsOff") && root.lengthOf(root.foldRows) > 0
            toggleName: "liveSetupGroupFold"
            rows: root.foldRows
            words: root.words ? root.words.text : null
        }
    }
    // The ring round the head while it has the keyboard.
    Rectangle {
        objectName: "liveSetupFoldRing"
        visible: head.activeFocus
        x: -3; y: -3; width: parent.width + 6; height: head.height + 6
        radius: Tokens.rGroup + 3
        color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
    }
}
