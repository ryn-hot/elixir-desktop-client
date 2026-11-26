import QtQuick

// Row title with an optional quiet link on the right ("See all").
Item {
    id: root
    property string title: ""
    property string detail: ""            // secondary text beside the title
    property string link: ""
    property bool small: false            // quieter label for groups inside a page
    property real linkInset: 0            // room kept free at the right edge, for a row's own controls
    property bool linkHovered: linkHover.hovered
    signal linkClicked()
    signal reached()                      // the keyboard has come to the link
    implicitHeight: 24
    implicitWidth: 400
    Txt {
        id: titleText
        objectName: "sectionTitle"
        anchors.verticalCenter: parent.verticalCenter
        text: root.title
        // a long title (a search for a long phrase) is cut, and leaves room for what follows it
        width: Math.min(Math.ceil(implicitWidth), Math.max(80, root.width * (root.detail !== "" || root.link !== "" ? 0.62 : 1)))
        font.pixelSize: root.small ? Tokens.fsControl : Tokens.fsTitle3
        font.weight: root.small ? Font.DemiBold : Font.Bold
        color: root.small ? Tokens.text2 : Tokens.text
    }
    Txt {
        visible: root.detail !== ""
        anchors.left: titleText.right; anchors.leftMargin: root.small ? 7 : 10; anchors.baseline: titleText.baseline
        text: root.detail; font.pixelSize: Tokens.fsControl; color: Tokens.text3
    }
    Item {
        id: linkRow
        objectName: "sectionLink"
        activeFocusOnTab: visible
        Accessible.role: Accessible.Link
        Accessible.name: root.link + " " + root.title
        onActiveFocusChanged: if (activeFocus) root.reached()
        Keys.onReturnPressed: root.linkClicked()
        Keys.onEnterPressed: root.linkClicked()
        Keys.onSpacePressed: root.linkClicked()
        visible: root.link !== ""
        width: linkWords.implicitWidth; height: linkWords.implicitHeight
        anchors.right: parent.right; anchors.rightMargin: root.linkInset; anchors.verticalCenter: parent.verticalCenter
        opacity: root.linkHovered ? 1 : 0.9
        Row {
            id: linkWords
            spacing: 2
            Txt { text: root.link; font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.accentText; anchors.verticalCenter: parent.verticalCenter }
            Icon { name: "chevron-right"; size: 12; strokeWidth: 2.4; color: Tokens.accentText; anchors.verticalCenter: parent.verticalCenter }
        }
        Rectangle {   // keyboard focus ring: beside the words, not among them (a Row cannot hold an item that fills it)
            visible: linkRow.activeFocus
            anchors.fill: parent; anchors.margins: -4; radius: 6
            color: "transparent"; border.width: 2; border.color: Tokens.accent
        }
        HoverHandler { id: linkHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.linkClicked() }
    }
}
