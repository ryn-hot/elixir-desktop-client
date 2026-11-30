import QtQuick
import QtQuick.Controls
import ".."

// The Downloads page of the Glasshouse look: what is coming, how far along it is, what is stuck
// and what to do about it. The store holds the words and the state; the page puts the parts
// together, owns the requests of the rows' presses and opens what a row asks to open.
//
// The list is shared: the frame looks at it every 4 seconds (for 50 while this page is on top)
// and every look updates the rows in place. The page asks for it itself only when it comes into
// sight, through its store, and never because a list arrived. Nothing is asked while it is
// hidden.
//
// Each row's press runs in a request of that row's own, kept by the page rather than by the
// row: an answer can come after the row has left the list (a download removed), and its toast
// is still said. While it runs that row shows busy on the control that was pressed and a second
// press on the row does nothing; what went wrong is said under the row.
Item {
    id: root
    objectName: "acquisitionView"           // the frame, the tools and the tests know this page by it

    // ---- what the opener hands in ----
    property StackView stackView: null
    property string focusIntentId: ""       // the download a title's page opened this for
    property bool justAsked: false          // the opener has just asked for it: the list may lag

    // ---- what the frame reads ----
    readonly property bool seeThrough: true // drawn on the window's own wash
    readonly property string pageTitle: "Downloads"
    readonly property string searchPlaceholder: "Search downloads"
    readonly property string searchQuery: store.query
    function setSearchQuery(text) { store.setQuery(text) }
    readonly property var frame: stackView && stackView.frame !== undefined ? stackView.frame : null

    // What the rows open. A test may put stand-ins here.
    property var reviewPage: Qt.resolvedUrl("ReviewPage.qml")
    property var detailsPage: stackView && stackView.detailsPage !== undefined ? stackView.detailsPage
                                                                              : Qt.resolvedUrl("../details/DetailsPage.qml")
    // How long a press is waited for. A test shortens it.
    property int askLimit: 60000

    // ---- the store ----
    readonly property bool active: visible && String(apiClient.authToken || "") !== ""
    readonly property alias store: store
    DownloadsStore {
        id: store
        active: root.active
        focusId: root.focusIntentId
    }
    // The protection card's state is asked for once, when the page is first shown.
    onActiveChanged: if (active) store.askProtection()
    Component.onCompleted: {
        markedId = focusIntentId
        if (active) store.askProtection()
    }

    function toast(text, detail, options) {
        if (frame !== null && typeof frame.toast === "function") {
            frame.toast(text, detail || "", options || ({}))
        }
    }
    readonly property alias sheetParent: sheets

    // ---- the download a title's page opened this for ----

    // Marked with the accent edge until the person presses something else.
    property string markedId: ""
    onFocusIntentIdChanged: {
        markedId = focusIntentId
        focusRevealed = false
        forgetFocusLists()
    }
    function clearMark(except) {
        if (markedId !== "" && markedId !== except) {
            markedId = ""
        }
    }
    // A download just asked for may not be in the list for a look or two: until the list holds
    // it, the page says it is being set up. After two lists without it, or once it has been in
    // the list and gone, it is no longer there.
    property int listsWithout: 0
    property bool focusSeen: false
    readonly property bool settingUp: justAsked && !focusSeen && listsWithout < 2
    readonly property string missingWords: settingUp ? "Elixir is setting it up. It will show here in a moment."
                                                     : "This download is no longer in the list."
    function forgetFocusLists() {
        listsWithout = 0
        focusSeen = false
    }
    Connections {
        target: store
        function onListTaken() {
            if (root.focusIntentId === "") {
                return
            }
            if (store.rows.indexOfKey(root.focusIntentId) >= 0) {
                root.focusSeen = true
            } else if (store.focusMissing) {
                root.listsWithout += 1
            }
        }
    }
    Connections {
        target: apiClient
        function onAuthTokenChanged() {
            if (String(apiClient.authToken || "") === "") {
                root.forgetFocusLists()         // nothing of a session that ended
            }
        }
    }
    // Scrolled to once, when its row is first there.
    property bool focusRevealed: false
    function rowBuilt(id) {
        Qt.callLater(relink)
        if (id === focusIntentId && !focusRevealed) {
            revealLater.restart()
        }
    }
    Timer {
        id: revealLater
        interval: 1                         // once the groups have placed the row
        onTriggered: root.revealFocus()
    }
    function revealFocus() {
        var item = rowItem(focusIntentId)
        if (item === null || focusRevealed) {
            return
        }
        focusRevealed = true
        var top = item.mapToItem(flick.contentItem, 0, 0).y
        var most = Math.max(0, flick.contentHeight - flick.height)
        flick.contentY = Math.max(0, Math.min(most, top - 24))
    }

    // ---- the rows: built ten at once, then ten a frame ----

    readonly property int buildStep: 10
    property int built: buildStep
    readonly property int rowCount: store.rows.count
    onRowCountChanged: if (rowCount === 0) built = buildStep
    FrameAnimation {
        running: root.built < root.rowCount
        onTriggered: root.built += root.buildStep
    }

    // Bumped once rows have come, gone or been built, so that each looks up its neighbours again.
    property int links: 0
    function relink() { links += 1 }
    readonly property var groupOrder: ["needs", "progress", "done"]

    // The rows shown, as they are drawn (group by group, each in the server's order), worked out
    // once each time the list or what is shown changes, not once for every row: each row then
    // finds its neighbours and whether it is last in its group by a look-up.
    property var shownOrder: []             // ids
    property var shownAt: ({})              // id -> place in shownOrder
    property var lastShown: ({})            // group -> the id of its last row shown
    property int orderWorked: 0             // how often the order was worked out (a test reads it)
    function reorder() {
        var byGroup = { needs: [], progress: [], done: [] }
        for (var i = 0; i < store.rows.count; ++i) {
            var one = store.rows.get(i)
            if (one.visible === true && byGroup[one.group] !== undefined) {
                byGroup[one.group].push(String(one.id))
            }
        }
        var order = []
        var last = {}
        for (var g = 0; g < groupOrder.length; ++g) {
            var ids = byGroup[groupOrder[g]]
            last[groupOrder[g]] = ids.length > 0 ? ids[ids.length - 1] : ""
            order = order.concat(ids)
        }
        var at = {}
        for (var o = 0; o < order.length; ++o) {
            at[order[o]] = o
        }
        shownOrder = order
        shownAt = at
        lastShown = last
        orderWorked += 1
        relink()
    }
    // The rows built so far, by id: the copy that is shown, where a row has one in more than one
    // group. Each says when it is built, when it is shown again and when it goes.
    property var builtRows: ({})
    function rowMade(id, item) {
        builtRows[id] = item
        rowBuilt(id)
    }
    function rowGone(id, item) {
        if (builtRows[id] === item) {
            delete builtRows[id]
            Qt.callLater(relink)
        }
    }
    // The row of a download when it is shown and built; else null.
    function rowItem(id) {
        return links >= 0 && shownAt[id] !== undefined && builtRows[id] !== undefined ? builtRows[id] : null
    }
    // The built row above (-1) or below (1) a row, across the groups; null at either end.
    function neighbour(id, step) {
        var from = shownAt[id]
        if (from === undefined) {
            return null
        }
        for (var at = from + step; at >= 0 && at < shownOrder.length; at += step) {
            var item = rowItem(shownOrder[at])
            if (item !== null) {
                return item
            }
        }
        return null
    }

    // ---- what a row's press does ----

    function rowPressed(id) {
        clearMark(id)
        var at = store.rows.indexOfKey(id)
        if (at >= 0 && store.rows.get(at).canOpen === true) {
            store.setOpen(id, !store.isOpen(id))
        }
    }

    // The requests of the rows' presses, by row, each made at its row's first press.
    property var asks: ({})
    property int asksMade: 0
    function askOf(id) {
        return asksMade >= 0 && asks[id] !== undefined ? asks[id] : null
    }
    function askFor(id) {
        var ask = askOf(id)
        if (ask === null) {
            ask = askComponent.createObject(root, { rowId: id, limit: askLimit })
            var all = asks
            all[id] = ask
            asks = all
            asksMade += 1
        }
        return ask
    }
    Component {
        id: askComponent
        Ask {
            id: rowAsk
            property string rowId: ""
            property string actionId: ""
            property string from: ""        // action | menu: which control of the row shows busy
            property string titleWords: ""
            // The toast's words, worked out when it is sent: the row may have gone by the answer.
            property string doneText: ""
            onFinished: function(ok) { root.answered(rowAsk, ok) }
        }
    }
    // The reason after the app's words, for the lighter half of the line under the row.
    function reasonOf(ask) {
        var said = String(ask.error || "")
        return said.indexOf(ask.failWords) === 0 ? said.slice(ask.failWords.length).trim() : said
    }
    function answered(ask, ok) {
        if (ok) {
            // A stop or a remove that worked: the client's own look after it holds only 12, so
            // the store is told which row this page took out.
            store.went(ask.rowId, ask.actionId)
            if (ask.doneText !== "") {
                // It worked, but the list the client fetched afterwards did not come: said once.
                toast(ask.doneText, ask.stale ? ask.titleWords + ". The list may be out of date." : ask.titleWords)
            }
        } else if (!store.offers(ask.rowId, ask.actionId)) {
            // A list came while it was out and the row no longer offers it: the failure says
            // nothing true any more, and its "Try again" could not send anything.
            ask.clear()
        }
        if (store.rows.indexOfKey(ask.rowId) < 0) {
            Qt.callLater(root.forgetGone)
        }
    }
    // The requests of rows that have left the list, once they have ended.
    function forgetGone() {
        var all = asks
        var changed = false
        for (var id in all) {
            if (store.rows.indexOfKey(id) < 0 && !all[id].busy) {
                all[id].destroy()
                delete all[id]
                changed = true
            }
        }
        if (changed) {
            asks = all
            asksMade += 1
        }
    }
    // A failure line whose action the row no longer offers says nothing true any more, and its
    // "Try again" could not send anything: it goes. Looked at when a list changes the rows (a
    // row's offers are part of them) and when a press ends not ok (see answered()).
    function clearOutdated() {
        for (var id in asks) {
            var ask = asks[id]
            if (!ask.busy && ask.error !== "" && !store.offers(id, ask.actionId)) {
                ask.clear()
            }
        }
    }
    Connections {
        target: store
        function onRowsVersionChanged() {
            root.forgetGone()
            root.clearOutdated()
            root.reorder()
        }
    }

    // A press on a row's button or on an entry of its "…": what opens something opens it (after
    // the server's question when it has one); what asks first asks; the rest is sent. Also what
    // "Try again" does, so trying again asks again. The list may have moved on since the menu or
    // the question was opened: an action the row no longer offers does nothing.
    function act(id, actionId, from) {
        clearMark(id)
        var at = store.rows.indexOfKey(id)
        if (at < 0 || actionId === "" || !store.offers(id, actionId)) {
            return
        }
        var going = store.navigation(id, actionId)
        if (going !== null) {
            // The server's own question before an action that only opens something, or null
            // when it sends none (the store words it).
            var asked = store.openQuestion(id, actionId)
            if (asked !== null) {
                askQuestion(asked, function() { root.openAsked(id, actionId) })
                return
            }
            openWhat(going)
            return
        }
        var ask = askOf(id)
        if (ask !== null && ask.busy) {
            return                              // one request at a time on a row
        }
        var question = store.question(id, actionId)
        if (question.needed) {
            askQuestion(question, function() { root.send(id, actionId, from) })
            return
        }
        send(id, actionId, from)
    }
    // Opens what the action opens, once the question is answered, if the row still offers it.
    function openAsked(id, actionId) {
        var going = store.offers(id, actionId) ? store.navigation(id, actionId) : null
        if (going !== null) {
            openWhat(going)
        }
    }
    function send(id, actionId, from) {
        var at = store.rows.indexOfKey(id)
        if (at < 0 || !store.offers(id, actionId)) {
            return false                        // nothing to send: no request is begun
        }
        var ask = askFor(id)
        if (ask.busy) {
            return false
        }
        ask.actionId = actionId
        ask.from = from
        ask.titleWords = String(store.rows.get(at).title)
        ask.failWords = store.failWords(actionId, id)
        ask.doneText = store.doneWords(actionId, id)
        ask.retryVia = function() { root.act(id, actionId, from) }
        var sender = store
        return ask.run(function() { sender.run(id, actionId) })
    }

    // What a row asks to open: a review or a title on this page's own stack; an add-on's page in
    // the Add-ons place, through the frame, so that Back from it leads to the list of add-ons.
    function openWhat(going) {
        if (!stackView || going === null) {
            return
        }
        if (going.kind === "review") {
            stackView.push(reviewPage, { stackView: stackView, releaseId: String(going.releaseId || ""),
                                         subscriptionId: String(going.subscriptionId || "") })
        } else if (going.kind === "details") {
            stackView.push(detailsPage, { mediaId: String(going.mediaId), stackView: stackView })
        } else if (going.kind === "addon") {
            if (frame !== null && typeof frame.openAddon === "function") {
                frame.openAddon(String(going.extensionId))
            }
        }
    }
    // The review line: the review page, with nothing chosen first.
    function openReview() {
        clearMark("")
        openWhat({ kind: "review", releaseId: "", subscriptionId: "" })
    }

    // The question before a press that is hard to take back, built the first time one is asked.
    readonly property var questionSheet: questionSlot.item
    function askQuestion(question, then) {
        questionSlot.active = true
        questionSlot.item.ask({
            icon: question.icon !== undefined ? question.icon : question.destructive ? "close" : "refresh",
            title: question.title,
            message: question.message,
            confirmText: question.confirmText,
            cancelText: question.cancelText,
            destructive: question.destructive,
            accepted: then
        })
    }

    // ---- what is drawn ----

    readonly property bool showLoading: !store.loaded && !store.failed
    readonly property bool showList: store.rows.count > 0
    // The review line shows whenever downloads wait for review, also with no rows and after a
    // load that failed: it is the way from here to them. Not before the first answer, since
    // the rows that offer "Review…" themselves are not known yet; with rows, only where the tab
    // and the search show "Needs you" whole.
    readonly property bool showReviewLine: store.waitingReviews > 0 && (store.loaded || store.failed)
                                           && (!showList || (store.query.trim() === ""
                                                             && (store.tab === "all" || store.tab === "needs")))
    readonly property bool showEmpty: store.loaded && store.rows.count === 0 && !showReviewLine
    // Rows there, but the tab or the search shows none of them.
    readonly property bool showNothingShown: showList && store.emptyWords !== "" && !showReviewLine

    Flickable {
        id: flick
        objectName: "downloadsScroller"
        anchors.fill: parent
        contentWidth: width
        contentHeight: body.y + body.height + 48
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
            id: body
            x: Tokens.margin
            y: 26
            width: Math.max(0, Math.min(Tokens.contentW, flick.width - 2 * Tokens.margin))
            spacing: 0

            // The headline and the counts, or the first load, or the empty page; the protection
            // card at the right once its state is known. When the card and the words do not fit
            // side by side, the card goes under them at full width: the headline is never cut
            // while there is room below.
            Item {
                id: top
                width: parent.width
                readonly property real cardBesideWidth: Math.min(470, Math.max(300, width * 0.42))
                // What the words at the left need on lines of their own.
                readonly property real wordsNeed: words.visible ? Math.max(headlineMeasure.advanceWidth, countsMeasure.advanceWidth)
                                                                : loadingSlot.item !== null ? loadingSlot.item.implicitWidth : 0
                readonly property bool cardBeside: wordsNeed + 24 + cardBesideWidth <= width
                readonly property real leftHeight: Math.max(words.height, loadingSlot.item !== null ? 64 : 0)
                height: cardSlot.item === null ? leftHeight
                        : cardBeside ? Math.max(leftHeight, cardSlot.item.height)
                        : leftHeight + (leftHeight > 0 ? 18 : 0) + cardSlot.item.height
                TextMetrics { id: headlineMeasure; font: headline.font; text: headline.text }
                TextMetrics { id: countsMeasure; font: counts.font; text: counts.visible ? counts.text : "" }
                Column {
                    id: words
                    visible: root.showList || root.showEmpty
                    width: Math.max(0, parent.width - (cardSlot.item !== null && top.cardBeside ? cardSlot.width + 24 : 0))
                    height: visible ? implicitHeight : 0
                    spacing: 6
                    Txt {
                        id: headline
                        objectName: "downloadsHeadline"
                        width: parent.width
                        // Wraps rather than being cut when even a line of its own is too short.
                        wrapMode: Text.WordWrap
                        text: root.showEmpty ? "Nothing is downloading." : store.headlineWords
                        font.pixelSize: 28; font.weight: Font.Bold; font.letterSpacing: -0.4
                    }
                    Txt {
                        id: counts
                        objectName: "downloadsCounts"
                        visible: text !== ""
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: root.showEmpty ? "What you add in Find & Add shows up here." : store.countsWords
                        font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    }
                }
                Loader {
                    id: loadingSlot
                    active: root.showLoading
                    visible: active
                    height: 64
                    sourceComponent: Row {
                        spacing: 12
                        Spinner { size: 22; color: Tokens.text2; anchors.verticalCenter: parent.verticalCenter }
                        Txt {
                            objectName: "downloadsLoading"
                            text: store.loadingWords; elide: Text.ElideNone
                            font.pixelSize: Tokens.fsTitle3; font.weight: Font.DemiBold; color: Tokens.text2
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
                Loader {
                    id: cardSlot
                    active: store.protectionKnown
                    visible: active
                    anchors.right: parent.right
                    y: top.cardBeside ? 0 : top.leftHeight + (top.leftHeight > 0 ? 18 : 0)
                    width: top.cardBeside ? top.cardBesideWidth : parent.width
                    sourceComponent: ProtectionCard {
                        objectName: "downloadsProtection"
                        title: store.protectionTitle
                        sub: store.protectionSub
                        detail: store.protectionDetail
                        word: store.protectionWord
                        tone: store.protectionTone === "quiet" ? "" : store.protectionTone
                    }
                }
            }

            // The tabs, with their counts. The page never changes the tab by itself.
            Item {
                visible: root.showList
                width: parent.width; height: visible ? 22 + tabs.height : 0
                Segmented {
                    id: tabs
                    objectName: "downloadsTabs"
                    y: 22
                    label: "Downloads to show"
                    options: store.tabs.map(function(one) { return { label: one.label, count: one.count } })
                    index: { var at = store.tabs.map(function(one) { return one.id }).indexOf(store.tab); return at }
                    onPicked: function(i) {
                        root.clearMark("")
                        if (i >= 0 && i < store.tabs.length) store.setTab(store.tabs[i].id)
                    }
                }
            }

            // The download a title's page asked for has left the list, or is still being set up.
            Item {
                visible: store.focusMissing
                width: parent.width; height: visible ? 18 + missing.implicitHeight : 0
                Txt {
                    id: missing
                    objectName: "downloadsFocusMissing"
                    y: 18; width: parent.width
                    text: root.missingWords
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                }
            }

            // A load that did not work, above the rows it had.
            Item {
                visible: store.failed
                width: parent.width; height: visible ? 18 + 52 : 0
                Loader {
                    active: store.failed
                    y: 18; width: parent.width; height: 52
                    sourceComponent: Rectangle {
                        objectName: "downloadsFailed"
                        radius: Tokens.rGroup
                        color: Qt.rgba(1, 0.27, 0.23, 0.08); border.width: 1; border.color: Qt.rgba(1, 0.27, 0.23, 0.26)
                        Icon {
                            id: failMark
                            x: 18; anchors.verticalCenter: parent.verticalCenter
                            name: "warning"; size: 17; strokeWidth: 2.1; color: Tokens.redText
                        }
                        Txt {
                            id: failWords
                            objectName: "downloadsFailedWords"
                            x: failMark.x + failMark.width + 10; anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, againButton.x - x - 16)
                            text: store.failedWords; font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold
                        }
                        Txt {
                            objectName: "downloadsFailedReason"
                            x: failWords.x + failWords.width + 10; anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(0, againButton.x - x - 16)
                            text: [store.failureWords, store.loaded ? "What you see may be out of date." : ""]
                                  .filter(function(w) { return w !== "" }).join(" ")
                            font.pixelSize: Tokens.fsControl; color: Tokens.text2
                        }
                        Btn {
                            id: againButton
                            objectName: "downloadsTryAgain"
                            anchors.right: parent.right; anchors.rightMargin: 14 + 36; anchors.verticalCenter: parent.verticalCenter
                            text: "Try again"; icon: "refresh"
                            busy: store.asking      // also while the client folded it into its own look
                            onClicked: {
                                root.clearMark("")
                                store.load()
                            }
                        }
                    }
                }
            }

            // The tab or the search shows none of the rows.
            Item {
                visible: root.showNothingShown
                width: parent.width; height: visible ? 24 + nothingShown.implicitHeight : 0
                Txt {
                    id: nothingShown
                    objectName: "downloadsNothingShown"
                    y: 24; width: parent.width
                    text: store.emptyWords
                    font.pixelSize: Tokens.fsBody; color: Tokens.text2
                }
            }

            Item { visible: root.showList || root.showReviewLine; width: 1; height: visible ? 24 : 0 }

            DownloadGroup {
                id: needsGroup
                objectName: "downloadsNeeds"
                width: parent.width
                page: root; store: store
                groupId: "needs"; title: "Needs you"
                reviewLine: root.showReviewLine
            }
            Item { visible: needsGroup.shown; width: 1; height: visible ? 18 : 0 }
            DownloadGroup {
                id: progressGroup
                objectName: "downloadsProgress"
                width: parent.width
                page: root; store: store
                groupId: "progress"; title: "In progress"
            }
            Item { visible: progressGroup.shown; width: 1; height: visible ? 18 : 0 }
            DownloadGroup {
                id: doneGroup
                objectName: "downloadsDone"
                width: parent.width
                page: root; store: store
                groupId: "done"; title: "Done"
            }

            // The page's own list holds the first 50; the server has more.
            Item {
                visible: store.moreThanShown && root.showList
                width: parent.width; height: visible ? 18 + moreShown.implicitHeight : 0
                Txt {
                    id: moreShown
                    objectName: "downloadsMoreThanShown"
                    y: 18; width: parent.width
                    text: store.moreWords
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                }
            }
        }
    }

    // Questions are centred on this, above the page.
    Item {
        id: sheets
        objectName: "downloadsSheets"
        anchors.fill: parent
        z: 10
        Loader {
            id: questionSlot
            active: false
            sourceComponent: ConfirmSheet {
                objectName: "downloadQuestion"
                parent: sheets
            }
        }
    }
}
