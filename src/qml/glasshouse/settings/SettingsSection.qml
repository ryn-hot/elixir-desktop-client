import QtQuick
import ".."

// One section of a group: a small heading, sometimes a line under it, and a card of rows. Its
// heading comes from the index by the section's name. It shows only while one of its rows does,
// and it tells the last of them to leave off the dividing line.
Column {
    id: root
    property string name: ""
    property Item pane: null
    default property alias content: card.content
    readonly property var entry: {
        var group = pane !== null ? pane.group : null
        var sections = group ? group.sections : []
        for (var i = 0; i < sections.length; ++i) {
            if (sections[i].id === name) {
                return sections[i]
            }
        }
        return ({ title: "", note: "" })
    }
    // The last row that is showing. Only things that are rows count: a Repeater is not one.
    // A row says whether it shows through `shown`; `visible` would not do, since it is also
    // false for every row of a section that is itself out of sight.
    readonly property Item lastShown: {
        var rows = card.rows
        var found = null
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i].isSettingsRow === true && rows[i].shown) {
                found = rows[i]
            }
        }
        return found
    }
    objectName: "section:" + name
    width: parent ? parent.width : 0
    visible: lastShown !== null
    bottomPadding: 30
    onLastShownChanged: mark()
    function mark() {
        var rows = card.rows
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i].isSettingsRow === true) {
                rows[i].last = rows[i] === lastShown
            }
        }
    }
    Component.onCompleted: {
        var above = parent
        while (above && above.settingsPane === undefined) {
            above = above.parent
        }
        pane = above ? above.settingsPane : null
        mark()
    }

    SectionHeader { width: parent.width; small: true; title: root.entry.title }
    Txt {
        objectName: "sectionNote"
        visible: text !== ""
        width: parent.width; topPadding: 1
        text: String(root.entry.note || ""); font.pixelSize: Tokens.fsSmall; color: Tokens.text3
        wrapMode: Text.WordWrap; elide: Text.ElideNone
    }
    Item { width: 1; height: 6 }
    Group { id: card; width: parent.width }
}
