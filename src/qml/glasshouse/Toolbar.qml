import QtQuick

// Frosted toolbar over the content: back, the page title, page controls, search.
Item {
    id: root
    property Item source: null
    property string title: ""
    property bool canGoBack: false
    property bool searchVisible: false
    property string searchPlaceholder: "Search"
    property string searchText: ""          // what the field should show; typing reports through searchEdited
    property real tintOpacity: 0.50
    property alias items: slot.data
    signal back()
    signal searchEdited(string text)
    signal dragStarted()                    // the person started dragging the empty part of the bar
    height: Tokens.toolbarH

    onSearchTextChanged: if (search.text !== searchText) search.text = searchText

    Glass {
        anchors.fill: parent; source: root.source; saturation: 0.45
        tint: Qt.rgba(0.070, 0.075, 0.095, root.tintOpacity)
    }
    Rectangle { anchors.fill: parent; color: Qt.rgba(1, 1, 1, 0.035) }   // frost: a touch lighter than the page
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.07) }
    // The empty part of the bar moves the window, as a title bar does.
    Item {
        anchors.fill: parent
        DragHandler { target: null; onActiveChanged: if (active) root.dragStarted() }
    }

    Row {
        x: 24; anchors.verticalCenter: parent.verticalCenter; spacing: 2
        IconBtn {
            objectName: "glasshouseBack"
            icon: "chevron-left"; size: 28; iconSize: 15
            enabled: root.canGoBack
            onClicked: root.back()
        }
        Item { width: 8; height: 1 }
        Txt {
            objectName: "glasshouseTitle"
            anchors.verticalCenter: parent.verticalCenter
            text: root.title; font.pixelSize: Tokens.fsHeadline; font.weight: Font.DemiBold
        }
    }
    Row {
        anchors.right: parent.right; anchors.rightMargin: Tokens.margin
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        Row { id: slot; spacing: 8; anchors.verticalCenter: parent.verticalCenter }
        Field {
            id: search
            objectName: "glasshouseSearch"
            visible: root.searchVisible
            width: 240; fieldH: 30; icon: "search"; clearable: true
            placeholder: root.searchPlaceholder
            anchors.verticalCenter: parent.verticalCenter
            onEdited: function(text) { root.searchEdited(text) }
        }
    }
}
