import QtQuick
import ".."

// The quiet note beside the add-on store's list in a wide window: "Before you install" with its
// three lines (nothing is installed without the person, it is checked against its public source,
// popular is not the same as safe), and under it the developer's link. Its height follows its
// words.
//
//   linkEnabled    the link is live (the store can be searched)
//   fileAsked()    the link was pressed
Item {
    id: root
    objectName: "storeNote"

    // The words: the page's StoreText. Read through say(), which gives "" (and no notes) while
    // there are none (the note can outlive them for a moment when the page is taken down).
    property var text: null
    function say(name) {
        return text !== null && text !== undefined && text[name] !== undefined ? String(text[name]) : ""
    }
    readonly property var notes: text !== null && text !== undefined && text.notes !== undefined ? text.notes : []

    property bool linkEnabled: false
    signal fileAsked()

    readonly property alias link: fileLink
    width: 320
    height: column.implicitHeight
    implicitHeight: column.implicitHeight

    Column {
        id: column
        width: parent.width
        spacing: 0
        Item {
            width: parent.width; height: 32
            SectionHeader {
                objectName: "storeNoteTitle"
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                small: true
                title: root.say("beforeTitle")
            }
        }
        Item { width: 1; height: 4 }
        Group {
            width: parent.width
            Item {
                width: parent.width
                height: notes.implicitHeight + 36
                Column {
                    id: notes
                    x: 18; y: 18; width: parent.width - 36
                    spacing: 14
                    Repeater {
                        model: root.notes.length
                        Row {
                            required property int index
                            readonly property var note: root.notes[index] || ({})
                            width: notes.width
                            spacing: 10
                            Icon {
                                objectName: "storeNoteIcon:" + parent.index
                                y: 1
                                name: String(parent.note.icon || "info")
                                size: 15; strokeWidth: 2.0; color: Tokens.text3
                            }
                            Txt {
                                objectName: "storeNoteLine:" + parent.index
                                width: parent.width - 25
                                text: String(parent.note.text || "")
                                wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
                                font.pixelSize: Tokens.fsControl; color: Tokens.text2
                            }
                        }
                    }
                }
            }
        }
        Item { width: 1; height: 14 }
        Btn {
            id: fileLink
            objectName: "storeFileLink"
            x: -6
            variant: "quiet"
            icon: "arrow-right"
            text: root.say("fileLink")
            enabled: root.linkEnabled
            onClicked: root.fileAsked()
        }
    }
}
