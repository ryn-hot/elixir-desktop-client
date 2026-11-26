import QtQuick
import ".."

// The line above a series' episodes: which season is shown at the left, how much of it is
// watched at the right.
//
// The seasons are segments while they fit in a fair part of the width, else one pop-up button.
// Each says how many episodes it has. Neither moves by itself: a pick says which season was
// asked for (`picked`) and the page sets `seasonId`. With one season the picker is still shown,
// since it says which season this is. While a whole season is being marked the picker is held,
// so the run is not stopped part way by a pick.
Item {
    id: root
    property Item title: null              // the TitleStore
    property Item season: null             // the SeasonStore
    property Item page: null
    property string seasonId: ""           // the season shown, set by the page
    signal picked(string seasonId)

    // The seasons as the picker needs them, read again whenever the store's list changes.
    property var ids: []
    property var labels: []
    property var counts: []
    function readSeasons() {
        var list = title ? title.seasons : null
        var nextIds = []
        var nextLabels = []
        var nextCounts = []
        for (var i = 0; list && i < list.count; ++i) {
            var one = list.get(i)
            nextIds.push(String(one.id || ""))
            nextLabels.push(String(one.title || ""))
            nextCounts.push(Math.max(0, Number(one.episodeCount || 0) || 0))
        }
        ids = nextIds
        labels = nextLabels
        counts = nextCounts
    }
    onTitleChanged: readSeasons()
    Component.onCompleted: readSeasons()
    Connections {
        target: root.title ? root.title.seasons : null
        function onCountChanged() { root.readSeasons() }
        function onDataChanged() { root.readSeasons() }
        function onModelReset() { root.readSeasons() }
        function onRowsMoved() { root.readSeasons() }
        function onLayoutChanged() { root.readSeasons() }
    }

    // -1 when the season shown is not in the list: nothing is raised, and the page moves it.
    readonly property int current: ids.indexOf(seasonId)
    // A season with no count from the server shows its name alone.
    readonly property var segmentOptions: labels.map(function(label, i) {
        return counts[i] > 0 ? { label: label, count: counts[i] } : label
    })
    readonly property var choices: ids.map(function(id, i) {
        var count = counts[i]
        var label = labels[i]
        if (count > 0) {
            label += " · " + (count === 1 ? "1 episode" : count + " episodes")
        }
        return { value: id, label: label }
    })
    // Segments wider than this would crowd the count, and many seasons are easier to find in a list.
    readonly property bool useSelect: ids.length > 8 || segments.implicitWidth > width * 0.6
    readonly property bool switching: season !== null && season.loading && season.episodes.count > 0
    readonly property bool marking: season !== null && season.seasonBusy === true
    // The count and the strip are those of the rows shown, so they are shown only while those
    // rows are the chosen season's.
    readonly property bool showsCount: season !== null && season.showsChosen === true
    // What is left for the strip once the season control, the words and the gaps have their room.
    readonly property real leftWidth: useSelect ? select.width : segments.implicitWidth
    readonly property real stripRoom: Math.max(0, width - leftWidth - 24
                                               - (loadingSpinner.visible ? loadingSpinner.width + counted.spacing : 0)
                                               - (countText.visible ? countText.implicitWidth + counted.spacing : 0))

    implicitWidth: 800
    implicitHeight: 32

    Segmented {
        id: segments
        objectName: "seasonSegments"
        visible: !root.useSelect
        anchors.verticalCenter: parent.verticalCenter
        padH: 18; segH: 32
        label: "Season"
        options: root.segmentOptions
        index: root.current
        busy: root.marking
        onPicked: function(i) {
            if (i >= 0 && i < root.ids.length) root.picked(root.ids[i])
        }
    }
    Select {
        id: select
        objectName: "seasonSelect"
        visible: root.useSelect
        anchors.verticalCenter: parent.verticalCenter
        width: 200
        label: "Season"
        placeholder: "Choose a season"
        options: root.choices
        value: root.seasonId
        busy: root.marking
        onPicked: function(value) { root.picked(String(value)) }
    }

    Row {
        id: counted
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 32
        spacing: 12
        // Another season's episodes are on their way, or the season is being marked.
        Spinner {
            id: loadingSpinner
            objectName: "seasonLoading"
            visible: root.switching || root.marking
            anchors.verticalCenter: parent.verticalCenter
            size: 14; color: Tokens.text2
        }
        Txt {
            id: countText
            objectName: "seasonCount"
            visible: root.showsCount && text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.season ? root.season.countWords : ""
            font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold
            elide: Text.ElideNone
        }
        WatchedStrip {
            objectName: "seasonStrip"
            anchors.verticalCenter: parent.verticalCenter
            segments: root.showsCount && root.season ? root.season.strip : []
            maxWidth: root.stripRoom
        }
    }
}
