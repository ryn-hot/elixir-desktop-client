import QtQuick

// One row of cards under a title: Continue watching, Recently added. Only the cards near the
// window exist; the rest are made as the row is scrolled. The arrows appear when there is more
// than fits. Tab reaches the row; the arrow keys move along it, Return opens a card and Space
// plays it.
Item {
    id: root
    property string title: ""
    property string detail: ""
    property string link: ""
    property alias model: list.model
    property alias delegate: list.delegate
    property real rowHeight: 238            // the height of one card
    property real cardWidth: 129            // how far one arrow click moves is worked out from this
    property real sidePad: Tokens.margin
    property bool mixed: false              // its cards are of more than one kind, so each says which it is
    readonly property alias list: list
    readonly property int count: list.count
    readonly property bool overflows: list.contentWidth > list.width - 2 * sidePad + 1
    signal linkClicked()
    signal opened(Item card)                // Return on the card the keyboard is on
    signal played(Item card)                // Space on it
    signal reached()                        // the keyboard has come to this row

    implicitHeight: 34 + rowHeight
    height: implicitHeight

    function page(direction) {
        var step = Math.max(cardWidth + Tokens.gutter, Math.floor((list.width - 2 * sidePad) / (cardWidth + Tokens.gutter)) * (cardWidth + Tokens.gutter))
        var from = list.contentX
        var least = list.originX - list.leftMargin
        var most = Math.max(least, list.originX + list.contentWidth + list.rightMargin - list.width)
        slide.from = from
        slide.to = Math.max(least, Math.min(most, from + direction * step))
        slide.restart()
    }

    SectionHeader {
        x: root.sidePad; width: root.width - 2 * root.sidePad
        title: root.title; detail: root.detail; link: root.link
        linkInset: arrows.visible ? arrows.width + 12 : 0
        onLinkClicked: root.linkClicked()
        onReached: root.reached()
    }
    Row {
        id: arrows
        objectName: "shelfArrows"
        visible: root.overflows
        anchors.right: parent.right; anchors.rightMargin: root.sidePad - 4
        height: 24; spacing: 2
        IconBtn {
            objectName: "shelfBack"
            anchors.verticalCenter: parent.verticalCenter
            icon: "chevron-left"; size: 24; iconSize: 13
            enabled: list.contentX > list.originX - list.leftMargin + 1
            onClicked: root.page(-1)
        }
        IconBtn {
            objectName: "shelfOn"
            anchors.verticalCenter: parent.verticalCenter
            icon: "chevron-right"; size: 24; iconSize: 13
            enabled: list.contentX < list.originX + list.contentWidth + list.rightMargin - list.width - 1
            onClicked: root.page(1)
        }
    }
    ListView {
        id: list
        readonly property bool mixed: root.mixed    // a card reads it through ListView.view
        y: 34; width: root.width; height: root.rowHeight
        orientation: ListView.Horizontal
        spacing: Tokens.gutter
        leftMargin: root.sidePad; rightMargin: root.sidePad
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: 480
        clip: false                             // a lifted card and its shadow reach past the row
        activeFocusOnTab: true
        keyNavigationEnabled: true
        highlightMoveDuration: 180
        // The row follows the card the keyboard is on, and only then: a refetch that takes the
        // first card away must not move a row someone has scrolled.
        currentIndex: -1
        highlightFollowsCurrentItem: activeFocus
        onActiveFocusChanged: {
            if (activeFocus && currentIndex < 0 && count > 0) currentIndex = Math.max(0, indexAt(contentX + root.sidePad + 4, 4))
            if (activeFocus) root.reached()
        }
        Keys.onReturnPressed: if (currentItem) root.opened(currentItem)
        Keys.onEnterPressed: if (currentItem) root.opened(currentItem)
        Keys.onSpacePressed: if (currentItem) root.played(currentItem)
    }
    NumberAnimation { id: slide; target: list; property: "contentX"; duration: 320; easing.type: Easing.OutCubic }
}
