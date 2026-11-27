import QtQuick
import ".."

// One group of the Downloads page: "Needs you", "In progress" or "Done", with its count, then
// its rows in the server's order, each bound to its row in the store. "Needs you" can begin with
// the line about downloads that wait for review.
//
// Every group repeats over the store's one list and shows the rows of its own group that the
// tab and the search let through, so a row updated in place keeps its item. A row is built when
// the page says its turn has come (ten at once, then ten a frame), and once built it stays built
// while it exists, so a tab or a search that hides it and shows it again does not build it anew.
// What a row does is handed to the page, which owns the requests.
Column {
    id: root
    property Item page: null                // the DownloadsPage
    property Item store: null               // the DownloadsStore
    property string groupId: ""             // needs | progress | done
    property string title: ""
    property bool reviewLine: false         // the review line comes first

    readonly property int count: store !== null ? store.groupCount(groupId) : 0
    readonly property bool shown: count > 0 || reviewLine
    visible: shown
    spacing: 0

    SectionHeader {
        objectName: "downloadsGroupHeader"
        width: parent.width
        small: true
        title: root.title
        // "Needs you" can hold only the review line: no "0" beside it then.
        detail: root.count > 0 ? String(root.count) : ""
    }
    Item { width: 1; height: 6 }
    Group {
        id: group
        objectName: "downloadsGroup_" + root.groupId
        width: parent.width
        color: root.groupId === "needs" ? Qt.rgba(1, 0.62, 0.04, 0.07) : Tokens.group
        border.color: root.groupId === "needs" ? Qt.rgba(1, 0.62, 0.04, 0.26) : Tokens.groupBorder

        // More downloads wait for review than the rows here offer "Review…" for.
        Loader {
            active: root.reviewLine
            visible: active
            width: group.width
            sourceComponent: Item {
                objectName: "downloadsReviewLine"
                height: 52
                Icon {
                    x: 27; anchors.verticalCenter: parent.verticalCenter
                    name: "eye"; size: 18; strokeWidth: 2.0; color: "#FFB340"
                }
                Txt {
                    objectName: "downloadsReviewWords"
                    x: 72; width: Math.max(0, reviewButton.x - 72 - 16); anchors.verticalCenter: parent.verticalCenter
                    text: root.store !== null ? root.store.reviewLineWords : ""
                    font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold
                }
                Btn {
                    id: reviewButton
                    objectName: "downloadsReviewButton"
                    anchors.right: parent.right; anchors.rightMargin: 14 + 36; anchors.verticalCenter: parent.verticalCenter
                    text: "Review…"
                    Accessible.description: root.store !== null ? root.store.reviewLineWords : ""
                    onClicked: if (root.page !== null) root.page.openReview()
                }
                Rectangle {
                    visible: root.count > 0
                    x: 72; width: parent.width - 72 - 18; height: 1; anchors.bottom: parent.bottom; color: Tokens.hairline
                }
            }
        }

        Repeater {
            id: rows
            model: root.store !== null ? root.store.rows : null
            onItemAdded: if (root.page !== null) Qt.callLater(root.page.relink)
            onItemRemoved: if (root.page !== null) Qt.callLater(root.page.relink)
            Item {
                id: holder
                required property int index
                required property var model
                readonly property string rowId: String(model.id)
                readonly property bool wanted: index >= 0 && model.group === root.groupId && model.visible === true
                readonly property Item row: slot.item
                visible: wanted
                width: group.width
                // A row not built yet holds a row's room, so the page does not jump.
                height: wanted ? (slot.item !== null ? slot.item.height : 72) : 0
                // Set, never bound: once its turn has come the row stays built while it exists.
                readonly property bool due: wanted && root.page !== null
                                            && (index < root.page.built || rowId === root.page.focusIntentId)
                onDueChanged: if (due) slot.active = true
                Component.onCompleted: if (due) slot.active = true
                // Every group keeps its copy of a row built, so a row that moves to another group
                // and back is shown by a copy built earlier: the page is told which one is shown.
                // A copy that is hidden while it has the keyboard would keep it out of sight: the
                // keyboard goes to the copy that is shown, once the move is done (it may be built in
                // the same pass).
                onWantedChanged: {
                    if (root.page === null || slot.item === null) {
                        return
                    }
                    if (wanted) {
                        root.page.rowMade(rowId, slot.item)
                    } else if (slot.item.keyboardHere) {
                        var hidden = slot.item, page = root.page, id = rowId
                        Qt.callLater(function() {
                            var shownRow = page.rowItem(id)
                            if (shownRow !== null && shownRow !== hidden && !hidden.visible) {
                                shownRow.forceActiveFocus(Qt.OtherFocusReason)
                            }
                        })
                    }
                }

                Loader {
                    id: slot
                    active: false
                    width: holder.width
                    sourceComponent: DownloadRow {
                        id: downloadRow
                        objectName: "downloadRow"
                        readonly property string rowId: holder.rowId
                        // The request of this row's last press, or null before its first.
                        readonly property Item ask: root.page !== null ? root.page.askOf(rowId) : null
                        readonly property bool failedHere: ask !== null && ask.error !== ""
                        width: holder.width
                        title: holder.model.title
                        subWords: holder.model.subWords
                        kind: holder.model.kind
                        posterUrl: holder.model.posterUrl
                        pill: holder.model.pill
                        pillWords: holder.model.pillWords
                        sentence: holder.model.sentence
                        sentenceTone: holder.model.sentenceTone
                        progress: holder.model.progress
                        indeterminate: holder.model.indeterminate === true
                        percentWords: holder.model.percentWords
                        sizeWords: holder.model.sizeWords
                        speedWords: holder.model.speedWords
                        action: holder.model.action
                        actionWords: holder.model.actionWords
                        actionKind: holder.model.actionKind !== "" ? holder.model.actionKind : "primary"
                        menu: holder.model.menu
                        canOpen: holder.model.canOpen === true
                        open: root.store.isOpen(rowId)
                        focused: root.page !== null && root.page.markedId === rowId
                        // Look-ups in the order the page works out once per list.
                        last: root.page !== null && root.page.lastShown[root.groupId] === rowId
                        above: { root.page.links; return root.page.neighbour(rowId, -1) }
                        below: { root.page.links; return root.page.neighbour(rowId, 1) }
                        busy: ask !== null && ask.busy ? ask.from : ""
                        problem: failedHere ? ask.failWords : ""
                        problemReason: failedHere ? root.page.reasonOf(ask) : ""
                        canRetry: failedHere && ask.offersRetry

                        onPressed: root.page.rowPressed(rowId)
                        onActionPressed: root.page.act(rowId, holder.model.action, "action")
                        onMenuPicked: function(id) { root.page.act(rowId, id, "menu") }
                        onRetryPressed: if (ask !== null) ask.retry()
                        Component.onCompleted: root.page.rowMade(rowId, downloadRow)
                        Component.onDestruction: if (root.page !== null) root.page.rowGone(rowId, downloadRow)

                        // The opened row's parts, built only while it is open.
                        Loader {
                            active: downloadRow.open
                            visible: active
                            width: downloadRow.width
                            sourceComponent: DownloadParts {
                                store: root.store
                                rowId: holder.rowId
                                // Named apart: inside the panel, "row" is the panel's own.
                                row: downloadRow
                                sentence: holder.model.sentence
                                sentenceTone: holder.model.sentenceTone
                                problemDetail: holder.model.problemDetail
                                detailWords: holder.model.detailWords
                            }
                        }
                    }
                }
            }
        }
    }
}
