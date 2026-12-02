import QtQuick
import ".."

// One group of the Settings screen, opened in the right-hand pane: its tile, its name and a line
// that says what it is for, then its sections. Every group's file has this as its root.
//
// `page` is the Settings page, handed over when the group is loaded: its index, who may see
// what, its stores, its question sheet. A group does nothing while it is out of sight; `showing`
// says when it is in sight, and `shown()` is sent each time it comes into sight again. When it
// arrives `page` is there: read a store through it, not through a property that follows `page`.
Flickable {
    id: root
    property Item page: null
    property string groupId: ""
    readonly property var group: page !== null ? page.index.group(groupId) : null
    readonly property Item settingsPane: root          // what the rows and sections look for
    readonly property bool showing: visible && page !== null && page.showing
    default property alias sections: body.data
    signal shown()
    onShowingChanged: if (showing) shown()
    Component.onCompleted: if (showing) shown()

    objectName: "settingsPane:" + groupId
    contentWidth: width
    contentHeight: column.height + 40
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick

    // Whether the group has the answers that add rows or change their height. A group whose rows
    // come with answers says false until they are in, so that a wanted row is brought into sight
    // where it will stay, not where it was before the rows above it came. A group that waits
    // for nothing leaves it true.
    property bool settled: true

    // Brings a row into sight and lights it for a moment. False when the group has no such row
    // showing.
    function reveal(name) {
        var row = find(body, "setting:" + name)
        if (row === null || row.shown === false) {
            return false
        }
        // A row that has just shown, or rows above it that have, are placed only when the window
        // is next drawn: place everything now, so the row's place is where it will be.
        layOut(column)
        var top = row.mapToItem(column, 0, 0).y
        var most = Math.max(0, contentHeight - height)
        contentY = Math.max(0, Math.min(most, top - 90))
        row.flash()
        return true
    }
    // Places the rows of every column inside `item`, the innermost first, since a column's height
    // is known only once its own rows are placed.
    function layOut(item) {
        var kids = item.children
        for (var i = 0; i < kids.length; ++i) {
            layOut(kids[i])
        }
        if (typeof item.forceLayout === "function") {
            item.forceLayout()
        }
    }
    // A row that can be brought into sight now: it shows, it has its height, and its group has
    // the answers it waits for.
    function rowReady(name) {
        if (!settled) {
            return false
        }
        var row = find(body, "setting:" + name)
        return row !== null && row.shown !== false && row.height > 0
    }
    function find(item, wanted) {
        if (item.objectName === wanted) {
            return item
        }
        var kids = item.children
        for (var i = 0; i < kids.length; ++i) {
            var found = find(kids[i], wanted)
            if (found !== null) {
                return found
            }
        }
        return null
    }
    // Brings a row into sight once it is there to stay. A row that waits for the server's answer
    // is not there yet when its group is opened, and rows above it may still come with answers
    // of their own; a row that only shows after a choice made elsewhere may never be. So: the
    // row itself once it shows and its group is settled, or, once it has had its chance, the row
    // that brings it out (`instead`). It is brought into sight once, and the wait gives up after
    // five seconds. The person's own scroll, or another row wanted, ends it.
    property string wantedRow: ""
    property string wantedInstead: ""
    property int wantedTries: 0
    property double wantedSince: 0
    readonly property int wantLimit: 5000
    function want(name, instead) {
        wantedRow = ""
        if (rowReady(name) && reveal(name)) {
            return true
        }
        wantedRow = name
        wantedInstead = instead || ""
        wantedTries = 0
        wantedSince = Date.now()
        return false
    }
    // The person has taken the pane somewhere themselves: do not move it under their hands.
    onMovementStarted: wantedRow = ""
    // Nor when they come back to it later, from another group or another part of the app.
    onVisibleChanged: if (!visible) wantedRow = ""
    Timer {
        interval: 150
        repeat: true
        running: root.wantedRow !== "" && root.visible
        onTriggered: {
            root.wantedTries += 1
            if ((root.rowReady(root.wantedRow) && root.reveal(root.wantedRow))
                    || (root.wantedTries >= 6 && root.wantedInstead !== "" && root.rowReady(root.wantedInstead) && root.reveal(root.wantedInstead))
                    || Date.now() - root.wantedSince >= root.wantLimit) {
                root.wantedRow = ""
            }
        }
    }

    Column {
        id: column
        width: Math.min(root.width - 14, 860)          // the gutter is for the scroll mark
        Item {
            width: parent.width; height: 78
            IconTile {
                id: tile
                y: 2; size: 36
                icon: root.group ? root.group.icon : "sliders"
                tone: root.group ? root.group.tone : Tokens.accent
            }
            Txt {
                objectName: "paneTitle"
                x: 48; y: -2; width: parent.width - 48
                text: root.group ? root.group.title : ""
                font.pixelSize: 26; font.weight: Font.Bold; font.letterSpacing: -0.4
            }
            Txt {
                objectName: "paneSubtitle"
                x: 48; y: 32; width: parent.width - 48
                text: root.group ? root.group.subtitle : ""
                font.pixelSize: Tokens.fsControl; color: Tokens.text2
            }
        }
        Column { id: body; width: parent.width }
        Item {
            objectName: "paneFoot"
            visible: root.group !== null && root.group.saves === true
            width: parent.width; height: visible ? 32 : 0
            Icon { x: 2; name: "check-circle"; size: 15; color: Tokens.text3; anchors.verticalCenter: parent.verticalCenter }
            Txt {
                x: 24; anchors.verticalCenter: parent.verticalCenter
                text: "Changes are saved as you make them."; font.pixelSize: Tokens.fsSmall; color: Tokens.text3
            }
        }
    }
    // how far down the group you are, when it is taller than the window
    Rectangle {
        visible: root.contentHeight > root.height + 1
        parent: root
        x: root.width - 5; width: 3; radius: 1.5
        y: root.height * root.visibleArea.yPosition + 2
        height: Math.max(24, root.height * root.visibleArea.heightRatio - 4)
        color: Qt.rgba(1, 1, 1, root.moving ? 0.34 : 0.16)
        Behavior on color { ColorAnimation { duration: 200 } }
    }
}
