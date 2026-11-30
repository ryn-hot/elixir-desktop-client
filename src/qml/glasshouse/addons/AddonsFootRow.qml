import QtQuick
import ".."

// The quiet row at the foot of the Add-ons page that leads to the tools for fixing problems, set
// as "Advanced" is under "Rarely needed" in Settings: a small grey label, then one row with a grey
// tile, its title, its line and a chevron.
Column {
    id: root

    // The words; the page hands in its own, else the row keeps its own.
    property var text: null
    AddonsText { id: ownWords }
    readonly property var wordList: text !== null && text !== undefined ? text : ownWords
    signal clicked()

    width: 360
    spacing: 6

    Txt {
        objectName: "addonsRarelyNeeded"
        x: 2
        text: root.wordList.rarelyNeeded
        font.pixelSize: Tokens.fsCaption; font.weight: Font.DemiBold; color: Tokens.text3
    }
    Group {
        width: parent.width
        Item {
            width: parent.width; height: 60
            ListRow {
                objectName: "addonsFixing"
                x: 3; y: 3; width: parent.width - 6; height: 54
                icon: "sliders"; tone: Tokens.grey
                title: root.wordList.forFixing
                summary: root.wordList.forFixingLine
                chevron: true
                onClicked: root.clicked()
            }
        }
    }
}
