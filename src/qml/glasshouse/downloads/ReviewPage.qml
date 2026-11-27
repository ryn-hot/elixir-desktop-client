import QtQuick
import QtQuick.Controls
import ".."

// The review page of the Glasshouse look: the downloads that wait because Elixir could not tell
// what they are, or because they stalled. Laid out as Settings: the waiting downloads at the
// left, the chosen one at the right. In a window too narrow for both, the list alone, and the
// chosen one over it with a way back.
//
// Whoever opens the page names the download to choose first (`releaseId`); otherwise the first
// is chosen. The chosen row is kept in sight in the list. In a narrow window Up and Down only
// move the lit row; a press, Return or Space opens the pane over the list, and the keyboard goes
// with it, and back to the row when the list is shown again. Once nothing is chosen, the pane
// steps aside until the next press.
//
// The page is a thin layer on ReviewStore: the store holds the words, the state and what the
// person chose, and asks the server only while the page is in sight. On the server,
// asking for the list or for one download can let a waiting download go, so the store asks for
// the list once each time the page is shown and for a detail once when it is chosen; nothing is
// asked because the client said something changed.
Item {
    id: root
    objectName: "acquisitionReviewView"     // the frame, the tools and the tests know this page by it

    // ---- what the opener hands in ----
    property StackView stackView: null
    property string releaseId: ""
    property string subscriptionId: ""

    // ---- what the frame reads ----
    readonly property string pageTitle: "Review"
    readonly property bool seeThrough: true // drawn on the window's own wash
    readonly property var frame: stackView && stackView.frame !== undefined ? stackView.frame : null

    // How long a decision is waited for, and a list or a detail. A test shortens them.
    property int askLimit: 600000
    property int loadLimit: 60000

    function toast(text, detail, options) {
        if (frame !== null && typeof frame.toast === "function") {
            frame.toast(text, detail || "", options || ({}))
        }
    }

    // ---- the store ----
    readonly property bool active: visible && String(apiClient.authToken || "") !== ""
    readonly property alias store: reviewStore
    ReviewStore {
        id: reviewStore
        active: root.active
        wantedId: root.releaseId
        loadLimit: root.loadLimit
    }

    // ---- layout ----
    readonly property int listX: 20
    readonly property int listW: width < 980 ? 264 : 328
    readonly property int paneX: listX + listW + 32
    readonly property int topY: 20
    // Too narrow for the list and the pane side by side.
    readonly property bool narrow: width < 760
    // In a narrow window: the chosen one is shown over the list. The opener's download is shown
    // at once.
    property bool paneOver: releaseId !== ""
    // Nothing waits and nothing was decided just now: the page's own empty state.
    readonly property bool nothingWaits: reviewStore.listLoaded && reviewStore.count === 0 && reviewStore.chosenId === ""
                                         && reviewStore.decidedNow.count === 0

    function choose(id) {
        reviewStore.choose(id)
        paneOver = true
        if (narrow) {
            Qt.callLater(function() { pane.takeKeyboard() })
        }
    }
    // Back to the list: in a narrow window the pane steps aside; beside the list, a download that
    // is no longer waiting gives way to the first that is.
    function showList() {
        if (narrow) {
            paneOver = false
            Qt.callLater(function() { list.focusChosen() })
            return
        }
        if (reviewStore.chosenGone) {
            reviewStore.choose(reviewStore.count > 0 ? reviewStore.waiting.keyAt(0) : "")
        }
    }
    // Keeps the chosen row in sight in the list: the opener's download may stand far down. The
    // list is laid out a moment after its rows come, so the scroll is owed until it can be made.
    property bool revealOwed: false
    function askReveal() {
        revealOwed = true
        Qt.callLater(revealChosen)
    }
    function revealChosen() {
        if (!revealOwed) {
            return
        }
        var place = list.placeOf(reviewStore.chosenId)
        if (place === null || listScroll.contentHeight <= listScroll.height) {
            return
        }
        revealOwed = false
        var y = listScroll.contentY
        if (place.y - 6 < y) {
            y = place.y - 6
        } else if (place.y + place.h + 6 > y + listScroll.height) {
            y = place.y + place.h + 6 - listScroll.height
        }
        listScroll.contentY = Math.max(0, Math.min(y, listScroll.contentHeight - listScroll.height))
    }
    Connections {
        target: reviewStore
        function onChosenIdChanged() {
            root.askReveal()
            // Nothing is chosen (the last one was decided): the pane steps aside, so that a
            // download the next list brings does not cover the list by itself. In a narrow
            // window the keyboard goes back to the list.
            if (reviewStore.chosenId === "" && root.paneOver) {
                root.paneOver = false
                if (root.narrow) {
                    Qt.callLater(function() { list.focusChosen() })
                }
            }
        }
        function onListLoadedChanged() { if (reviewStore.listLoaded) root.askReveal() }
    }

    // The list. It is as tall as its rows; in a window too short for it, it scrolls.
    Flickable {
        id: listScroll
        objectName: "reviewListScroll"
        visible: !root.nothingWaits && (!root.narrow || !root.paneOver || reviewStore.chosenId === "")
        x: root.listX; y: root.topY
        width: root.narrow ? root.width - 2 * root.listX : root.listW
        height: Math.min(list.height, root.height - root.topY - 12)
        contentWidth: width; contentHeight: list.height
        clip: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        onContentHeightChanged: if (root.revealOwed) Qt.callLater(root.revealChosen)
        onHeightChanged: if (root.revealOwed) Qt.callLater(root.revealChosen)
        ReviewList {
            id: list
            objectName: "reviewList"
            width: listScroll.width
            height: implicitHeight
            store: reviewStore
            locked: pane.busy
            onChosen: function(id) { root.choose(id) }
            onMoved: function(id) { reviewStore.choose(id) }
        }
    }

    ReviewPane {
        id: pane
        objectName: "reviewPane"
        visible: !root.nothingWaits && (!root.narrow || (root.paneOver && reviewStore.chosenId !== ""))
        x: root.narrow ? root.listX : root.paneX
        y: root.topY
        width: Math.max(0, root.width - x - (root.narrow ? root.listX : Tokens.margin))
        height: root.height - root.topY
        store: reviewStore
        page: root
        narrow: root.narrow
        askLimit: root.askLimit
        onListWanted: root.showList()
    }

    // Nothing waits.
    Loader {
        active: root.nothingWaits
        visible: active
        anchors.fill: parent
        sourceComponent: Item {
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round(parent.height * 0.30)
                width: Math.min(560, parent.width - 40)
                Rectangle {
                    width: 56; height: 56; radius: 28; anchors.horizontalCenter: parent.horizontalCenter
                    color: Qt.rgba(0.19, 0.82, 0.35, 0.14); border.width: 1; border.color: Qt.rgba(0.19, 0.82, 0.35, 0.28)
                    Icon { anchors.centerIn: parent; name: "check"; size: 26; strokeWidth: 2.6; color: Tokens.green }
                }
                Item { width: 1; height: 18 }
                Txt {
                    objectName: "reviewEmpty"
                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                    text: reviewStore.emptyWords; font.pixelSize: Tokens.fsTitle2; font.weight: Font.Bold; font.letterSpacing: -0.2
                }
                Item { width: 1; height: 8 }
                Txt {
                    objectName: "reviewEmptyDetail"
                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.25
                    text: reviewStore.emptyDetailWords
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                }
            }
        }
    }
}
