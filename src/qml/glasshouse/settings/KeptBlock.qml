import QtQuick
import ".."

// The frame around a block of the classic look that the rebuilt Settings screen keeps as it is,
// until the screen the block belongs to is rebuilt. A quiet line above the block says that it
// is the classic one and how it saves, since the rows around it work differently.
//
// The block is made only while `active` is true (while its section is in sight, and only for
// someone it is for): some of these blocks ask the server again and again for as long as they
// exist. `block` is the classic file's address; a test hands in a stand-in.
Rectangle {
    id: root
    property var block: undefined
    property bool active: false
    property string words: "This part still has the classic look. Its changes are saved with its own Save button."
    // Said in place of the block when the block itself will not show to this person.
    property string refusedWords: ""
    readonly property Item item: loader.item
    readonly property bool made: loader.item !== null
    // A classic block hides itself from anyone it does not let manage it (`canManage`).
    readonly property bool blockShown: made && loader.item.canManage !== false
    function aim() {
        if (block === undefined || block === null) {
            return
        }
        if (typeof block === "object" && typeof block.createObject === "function") {
            loader.sourceComponent = block
        } else {
            loader.source = block
        }
    }
    onBlockChanged: aim()
    objectName: "keptBlock"
    visible: made
    height: !made ? 0 : blockShown ? note.implicitHeight + 8 + loader.height + 28 : refused.implicitHeight + 24
    radius: Tokens.rControl
    color: Qt.rgba(0, 0, 0, 0.16)
    border.width: 1; border.color: Tokens.hairline
    clip: true
    Txt {
        id: note
        objectName: "keptNote"
        visible: root.blockShown
        x: 14; y: 12; width: parent.width - 28
        text: root.words
        font.pixelSize: Tokens.fsSmall; color: Tokens.text3
        wrapMode: Text.WordWrap; elide: Text.ElideNone
    }
    Loader {
        id: loader
        objectName: "keptLoader"
        x: 14; y: 12 + note.implicitHeight + 8
        width: parent.width - 28
        height: item !== null ? item.implicitHeight : 0
        visible: root.blockShown
        active: root.active
        Component.onCompleted: root.aim()
    }
    Txt {
        id: refused
        objectName: "keptRefused"
        visible: root.made && !root.blockShown && root.refusedWords !== ""
        x: 14; y: 12; width: parent.width - 28
        text: root.refusedWords
        font.pixelSize: Tokens.fsSmall; color: Tokens.text2
        wrapMode: Text.WordWrap; elide: Text.ElideNone
    }
}
