import QtQuick
import Elixir 1.0
import ".."

// What an opened download shows under its row, in a recessed panel inside the row's own fill:
// what the server says of the download when that says more than the row, the whole of its
// problem when it has one, its parts (episodes or transfers) one per line with their own state
// (and what the server says of a part only asked for), five at first with "Show all" when there
// are more, one small line about the transfer, and the folded "Technical details".
//
// The panel is built only while its row is open. Its parts live in a list of its own, keyed by
// the part's id and fed from the store each time the list arrives, so a part that moves is
// updated in place and nothing is built again on each look. Which rows show all their parts
// and which have their details unfolded is kept by the store, so it lasts across refreshes.
Item {
    id: root
    property Item store: null               // the DownloadsStore
    property string rowId: ""
    property Item row: null                 // the DownloadRow it hangs from: its grid lines the parts up
    // The row's own words, for the whole of its problem.
    property string sentence: ""
    property string sentenceTone: ""
    property string problemDetail: ""
    property string detailWords: ""         // what the server says of the download, "" for nothing more

    readonly property bool allShown: store !== null && store.allPartsShown(rowId)
    readonly property bool detailsOpen: store !== null && store.detailsOpen(rowId)
    readonly property int firstFew: 5
    readonly property bool problem: sentenceTone !== "" && sentence !== ""
    // The line of the problem's own detail only when it says more than the row's sentence.
    readonly property bool problemMore: problemDetail !== "" && problemDetail !== sentence

    // The row's grid, in this panel's own coordinates (the panel starts at x 60), when the row is
    // wide. When it is not, a grid of the panel's own: a narrower title, the pill, the words over
    // the bar to the panel's edge, and no size and speed.
    readonly property int inset: 60
    readonly property bool wide: row === null || row.wide
    readonly property int panelW: Math.max(0, width - inset - 14)
    readonly property int pillX: !wide ? 12 + Math.min(140, Math.max(60, Math.round(panelW * 0.28))) + 12
                                : row !== null ? row.pillX - inset : 220
    readonly property int pillW: row !== null ? row.pillW : 116
    readonly property int progX: !wide ? pillX + pillW + 20 : row !== null ? row.progX - inset : 356
    readonly property int progW: !wide ? Math.max(0, panelW - 12 - progX) : row !== null ? row.gridProgW : 400
    readonly property int detailX: row !== null ? row.detailX - inset : 780
    readonly property int detailW: row !== null ? row.detailW : 124
    // Something sits above the first part: what the server says, or the problem.
    readonly property bool headed: problem || detailWords !== ""

    property string transferWords: ""
    property string cutWords: ""            // "12 of 20 episodes shown" when the server sent only some
    property var lines: []

    width: row !== null ? row.width : 1144
    implicitHeight: panel.height + 12

    KeyedListModel {
        id: partList
        keyFields: ["id"]
        fields: ["id", "title", "pill", "pillWords", "sentence", "statusWords", "sentenceTone", "progress",
            "indeterminate", "percentWords", "sizeWords", "speedWords"]
    }
    readonly property alias parts: partList

    function feed() {
        if (store === null || rowId === "") {
            return
        }
        partList.setItems(store.partsOf(rowId))
        transferWords = store.transferWords(rowId)
        var words = store.partsWords(rowId)
        cutWords = / shown$/.test(words) ? words : ""
        var fresh = store.technicalLines(rowId)
        // A list handed to a Repeater builds its lines again, so only a changed one is handed on.
        if (JSON.stringify(fresh) !== JSON.stringify(lines)) {
            lines = fresh
        }
    }
    Component.onCompleted: feed()
    Connections {
        target: root.store
        // Every list that arrives, even when the row's own words did not move: a part may have.
        function onRawChanged() { root.feed() }
    }

    function barColor(pill) {
        return ({ downloading: Tokens.accent, finishing: Tokens.teal, searching: Tokens.purple,
                  needs: Tokens.orange, failed: Tokens.red })[pill] || Tokens.accent
    }
    function wordsColor(pill, tone) {
        return tone === "attention" ? Tokens.orange : tone === "bad" ? Tokens.redText
             : pill === "downloading" ? Tokens.text : Tokens.text2
    }

    Rectangle {
        id: panel
        objectName: "downloadParts"
        x: root.inset; width: Math.max(0, root.width - root.inset - 14); height: column.implicitHeight
        radius: Tokens.rCard
        color: Qt.rgba(0, 0, 0, 0.20)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.06)

        Column {
            id: column
            width: parent.width

            // What the server says of the download, first.
            Loader {
                active: root.detailWords !== ""
                visible: active
                width: column.width
                sourceComponent: Item {
                    height: detailText.implicitHeight + 24
                    Txt {
                        id: detailText
                        objectName: "downloadPartsDetail"
                        x: 12; y: 12; width: parent.width - 24
                        text: root.detailWords
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                        font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    }
                }
            }

            // The whole of the problem: the row shows one line of it.
            Loader {
                active: root.problem
                visible: active
                width: column.width
                sourceComponent: Column {
                    topPadding: 12; bottomPadding: 12; leftPadding: 12; spacing: 4
                    Txt {
                        objectName: "downloadPartsProblem"
                        width: column.width - 24
                        text: root.sentence
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                        font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold
                        color: root.sentenceTone === "bad" ? Tokens.redText : Tokens.orange
                    }
                    Loader {
                        active: root.problemMore
                        visible: active
                        width: column.width - 24
                        sourceComponent: Txt {
                            objectName: "downloadPartsProblemDetail"
                            text: root.problemDetail
                            wrapMode: Text.WordWrap; elide: Text.ElideNone
                            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                        }
                    }
                }
            }

            // The parts, the first five at first.
            Repeater {
                id: partRows
                model: partList
                Item {
                    id: holder
                    required property int index
                    required property var model
                    readonly property bool wanted: index >= 0 && (index < root.firstFew || root.allShown)
                    readonly property bool says: model.statusWords !== "" && model.statusWords !== undefined
                    visible: wanted
                    width: column.width
                    height: wanted ? (says ? 60 : 44) : 0
                    Loader {
                        active: holder.wanted
                        anchors.fill: parent
                        sourceComponent: Item {
                            id: part
                            objectName: "downloadPart"
                            readonly property string partId: String(holder.model.id)
                            readonly property bool showBar: holder.model.pill !== "done"
                                                            && (holder.model.progress >= 0 || holder.model.indeterminate === true)
                            Accessible.role: Accessible.ListItem
                            Accessible.name: [holder.model.title, holder.model.pillWords, holder.model.sentence,
                                              holder.model.statusWords, holder.model.percentWords, holder.model.sizeWords,
                                              holder.model.speedWords]
                                             .filter(function(w) { return w !== "" && w !== undefined }).join(", ")
                            Rectangle {
                                visible: holder.index > 0 || root.headed
                                x: 12; width: parent.width - 24; height: 1; color: Tokens.hairline
                            }
                            Txt {
                                objectName: "downloadPartTitle"
                                x: 12; width: Math.max(0, root.pillX - 12 - 12); anchors.verticalCenter: parent.verticalCenter
                                text: holder.model.title; font.pixelSize: Tokens.fsControl; font.weight: Font.Medium
                            }
                            Pill {
                                objectName: "downloadPartPill"
                                x: root.pillX; width: root.pillW; height: 22; anchors.verticalCenter: parent.verticalCenter
                                kind: holder.model.pill; text: holder.model.pillWords
                            }
                            Item {
                                x: root.progX; width: root.progW; height: holder.says ? 42 : 26
                                anchors.verticalCenter: parent.verticalCenter
                                Txt {
                                    id: partWords
                                    objectName: "downloadPartSentence"
                                    y: part.showBar || holder.says ? 0 : 5
                                    width: Math.max(0, parent.width - 50)
                                    text: holder.model.sentence; font.pixelSize: Tokens.fsSmall
                                    color: root.wordsColor(holder.model.pill, holder.model.sentenceTone)
                                }
                                Txt {
                                    objectName: "downloadPartPercent"
                                    visible: text !== ""
                                    anchors.right: parent.right; anchors.baseline: partWords.baseline
                                    text: holder.model.percentWords
                                    font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2; elide: Text.ElideNone
                                }
                                Loader {
                                    active: part.showBar
                                    y: 20; width: parent.width; height: 3
                                    sourceComponent: ProgressBar {
                                        id: partBar
                                        objectName: "downloadPartBar"
                                        value: Math.max(0, holder.model.progress); color: root.barColor(holder.model.pill)
                                        indeterminate: holder.model.indeterminate === true
                                        NumberAnimation on sweep {
                                            running: partBar.indeterminate && partBar.visible
                                            from: 0; to: 1; duration: 1600; loops: Animation.Infinite
                                        }
                                    }
                                }
                                // What the server says of a part only asked for, under its words.
                                Loader {
                                    active: holder.says
                                    visible: active
                                    y: part.showBar ? 26 : 20; width: parent.width
                                    sourceComponent: Txt {
                                        objectName: "downloadPartStatus"
                                        text: holder.model.statusWords
                                        font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                                    }
                                }
                            }
                            Column {
                                visible: root.wide
                                x: root.detailX; width: root.detailW
                                anchors.verticalCenter: parent.verticalCenter; spacing: 1
                                Txt {
                                    objectName: "downloadPartSize"
                                    visible: text !== ""
                                    width: parent.width; horizontalAlignment: Text.AlignRight
                                    text: holder.model.sizeWords; font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium
                                    color: holder.model.pill === "downloading" ? Tokens.text : Tokens.text2
                                }
                                Txt {
                                    objectName: "downloadPartSpeed"
                                    visible: text !== ""
                                    width: parent.width; horizontalAlignment: Text.AlignRight
                                    text: holder.model.speedWords; font.pixelSize: Tokens.fsCaption; color: Tokens.text2
                                }
                            }
                        }
                    }
                }
            }

            // "Show all 12" / "Show fewer", and how many the server sent when it sent only some.
            Loader {
                active: partList.count > root.firstFew || root.cutWords !== ""
                visible: active
                width: column.width
                sourceComponent: Item {
                    height: 40
                    Rectangle { x: 12; width: parent.width - 24; height: 1; color: Tokens.hairline }
                    Btn {
                        objectName: "downloadPartsMore"
                        visible: partList.count > root.firstFew
                        x: 6; anchors.verticalCenter: parent.verticalCenter
                        size: "small"; variant: "quiet"
                        text: root.allShown ? "Show fewer" : "Show all " + partList.count
                        Accessible.description: root.row !== null ? root.row.title : ""
                        onClicked: root.store.setAllPartsShown(root.rowId, !root.allShown)
                    }
                    Txt {
                        objectName: "downloadPartsCut"
                        visible: text !== ""
                        anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                        text: root.cutWords; font.pixelSize: Tokens.fsSmall; color: Tokens.text3; elide: Text.ElideNone
                    }
                }
            }

            // The transfer's details, in small words.
            Loader {
                active: root.transferWords !== ""
                visible: active
                width: column.width
                sourceComponent: Item {
                    height: 40
                    Rectangle {
                        visible: partList.count > 0 || root.headed
                        x: 12; width: parent.width - 24; height: 1; color: Tokens.hairline
                    }
                    Txt {
                        objectName: "downloadTransfer"
                        x: 12; width: parent.width - 24; anchors.verticalCenter: parent.verticalCenter
                        text: root.transferWords; font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                    }
                }
            }

            // "Technical details", folded; its lines built only while unfolded.
            Loader {
                active: root.lines.length > 0
                visible: active
                width: column.width
                sourceComponent: Column {
                    Item {
                        width: parent.width; height: 38
                        Rectangle {
                            visible: partList.count > 0 || root.headed || root.transferWords !== ""
                            x: 12; width: parent.width - 24; height: 1; color: Tokens.hairline
                        }
                        Item {
                            id: fold
                            objectName: "downloadTechnicalToggle"
                            x: 8; width: foldRow.implicitWidth + 8; height: 26
                            anchors.verticalCenter: parent.verticalCenter
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: "Technical details"
                            Accessible.description: root.row !== null ? root.row.title : ""
                            Accessible.onPressAction: fold.toggle()
                            Keys.onReturnPressed: fold.toggle()
                            Keys.onEnterPressed: fold.toggle()
                            Keys.onSpacePressed: fold.toggle()
                            function toggle() { root.store.setDetailsOpen(root.rowId, !root.detailsOpen) }
                            Rectangle {
                                visible: fold.activeFocus
                                anchors.fill: parent; anchors.margins: -2; radius: 6
                                color: "transparent"; border.width: 2; border.color: Tokens.accent
                            }
                            Row {
                                id: foldRow
                                x: 4; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                                Icon {
                                    name: root.detailsOpen ? "chevron-down" : "chevron-right"
                                    size: 12; strokeWidth: 2.4; color: Tokens.text2; anchors.verticalCenter: parent.verticalCenter
                                }
                                Txt {
                                    text: "Technical details"; elide: Text.ElideNone
                                    font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: fold.toggle() }
                        }
                    }
                    Loader {
                        active: root.detailsOpen
                        visible: active
                        width: parent.width
                        sourceComponent: Column {
                            objectName: "downloadTechnical"
                            bottomPadding: 10
                            Repeater {
                                model: root.lines
                                Item {
                                    required property var modelData
                                    width: parent.width; height: Math.max(20, value.implicitHeight + 4)
                                    Txt {
                                        objectName: "downloadTechnicalLabel"
                                        x: 12; width: 180
                                        text: modelData.label; font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                                    }
                                    Txt {
                                        id: value
                                        objectName: "downloadTechnicalValue"
                                        x: 200; width: parent.width - 200 - 12
                                        text: modelData.value; font.pixelSize: Tokens.fsSmall
                                        wrapMode: Text.Wrap; elide: Text.ElideNone
                                        color: modelData.tone === "success" ? Tokens.green
                                             : modelData.tone === "warning" ? Tokens.orange : Tokens.text2
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
