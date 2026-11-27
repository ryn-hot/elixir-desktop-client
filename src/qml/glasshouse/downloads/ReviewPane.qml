import QtQuick
import ".."
import "../settings" as Settings
import "../Plain.js" as Plain

// The chosen download, top to bottom as drawn: what it is and the copy found, why it waits, its
// files with what each one is, what it will add, how it downloads (only when there is a choice),
// and the folded technical details. The foot with the decisions stays in sight below while the
// pane scrolls.
//
// The pane binds to the store and presses: every word comes from the store, every choice is
// asked of it. Each decision is one request in the Ask of its own button, busy on that button,
// the others not pressable meanwhile; the store's words for the answer are said beside the foot
// and in a toast (the store then chooses the next download, so the pane shows another). What
// went wrong is said beside the foot with the reason, and "Try again" asks again where the first
// press asked.
//
// A press belongs to the download it was made for. A question or sheet closes when another
// download is chosen, and sends only for the one it named. The press is over when the server has
// answered the decision itself (the store's `decided`), although the client then fetches both
// lists under the same ticket: so busy never carries over to the next download, and a failure of
// those lists is said once, as a list that may be out of date.
//
// A download that left the list, or whose detail says it no longer waits, shows that in place of
// why it waited, with only "Check again" left. One decided here just now is shown read-only: what
// was decided in place of the reason and in the foot, and no decision.
Item {
    id: root
    objectName: "reviewPane"
    property Item store: null               // the ReviewStore
    property Item page: null                // the review page: toast()
    property bool narrow: false             // the pane lies over the list, with a way back to it
    // How long a decision is waited for. A test shortens it.
    property int askLimit: 600000
    signal listWanted()                     // back to the list (narrow window, or a download gone)

    readonly property bool loaded: store !== null && store.detailLoaded
    readonly property bool shown: store !== null && store.chosenId !== ""
    // The store says when a decision can be sent: its detail is in and no newer one is on its
    // way ("Check again"), and it still waits.
    readonly property bool canDecide: store !== null && store.canDecide
    // Decided here just now: shown read-only.
    readonly property bool decidedHere: store !== null && store.chosenDecided
    // It left the list, or its detail says it no longer waits.
    readonly property bool offList: store !== null && (store.chosenGone || store.notWaiting)
    readonly property bool wrongBusy: wrongSlot.item !== null && wrongSlot.item.busy
    // A decision is out: nothing else can be pressed until it is answered.
    readonly property bool busy: mainAsk.busy || findAsk.busy || menuAsk.busy || lookAsk.busy || wrongBusy
    // Ticks and pickers: only while a decision could be sent with them.
    readonly property bool locked: busy || !canDecide
    readonly property int footH: foot.wanted

    // The sheets, built the first time each is asked for; null before. For a test to look into.
    readonly property var confirmSheet: confirmSlot.item
    readonly property var findSheet: findSlot.item
    readonly property var wrongSheet: wrongSlot.item
    readonly property alias mainAsk: mainAsk
    readonly property alias findAsk: findAsk
    readonly property alias menuAsk: menuAsk

    // Bumped when any file or episode changed, so that each picker reads its entries again.
    property int revision: 0
    Connections {
        target: root.store !== null ? root.store.files : null
        function onDataChanged() { root.revision += 1 }
        function onModelReset() { root.revision += 1 }
        function onRowsInserted() { root.revision += 1 }
        function onRowsRemoved() { root.revision += 1 }
    }
    Connections {
        target: root.store !== null ? root.store.adds : null
        function onDataChanged() { root.revision += 1 }
        function onModelReset() { root.revision += 1 }
        function onRowsInserted() { root.revision += 1 }
        function onRowsRemoved() { root.revision += 1 }
    }

    // The words the server's answer brought, for the download they belong to; for one decided
    // just now, what was decided.
    property string saidWords: ""
    property string saidFor: ""
    property string saidKind: ""
    // After "Look inside" the files group says what comes next while no file is listed, and once
    // the files have come there is nothing more to say: the foot never says it.
    readonly property bool saidAbove: saidKind === "inspect" && store !== null && saidWords === store.lookingWords
    readonly property bool saying: store !== null && (decidedHere ? store.decidedWords !== ""
                                                                  : saidWords !== "" && saidFor === store.chosenId && !saidAbove)
    readonly property string sayWords: !saying ? "" : decidedHere ? store.decidedWords : saidWords
    // Whose failure is said beside the foot: "main" | "find" | "menu" | "".
    property string lastFailed: ""
    readonly property Item failedAsk: lastFailed === "main" ? mainAsk : lastFailed === "find" ? findAsk
                                    : lastFailed === "menu" ? menuAsk : null
    readonly property string problem: failedAsk !== null ? failedAsk.error : ""
    // "Check again" was asked and did not answer: what is shown is the last answer.
    readonly property bool checkFailed: store !== null && store.detailFailed && store.detailLoaded
    property bool techOpen: false

    Connections {
        target: root.store
        function onChosenIdChanged() {
            // Another download: its technical details folded, the pane at its top, and nothing
            // said of the last one.
            root.techOpen = false
            flick.contentY = 0
            root.lastFailed = ""
            mainAsk.clear(); findAsk.clear(); menuAsk.clear(); lookAsk.clear()
            root.filesBuilt = root.buildStep
            root.addsBuilt = root.buildStep
            // A question belongs to the download it was asked for.
            if (confirmSlot.item !== null) confirmSlot.item.close()
            if (findSlot.item !== null) findSlot.item.close()
            if (wrongSlot.item !== null && !wrongSlot.item.busy) wrongSlot.item.close()
        }
        function onDecided(id, kind, words) {
            // The server has answered the decision: the press that sent it is over.
            var asks = [mainAsk, findAsk, menuAsk, lookAsk]
            for (var i = 0; i < asks.length; ++i) {
                if (asks[i].busy && asks[i].forId === id) {
                    root.follow(root.release(asks[i]))
                }
            }
            if (wrongSlot.item !== null) {
                root.follow(wrongSlot.item.answered(id))
            }
            if (words === "") {
                return
            }
            root.saidWords = words
            root.saidFor = id
            root.saidKind = kind
            root.lastFailed = ""
            // Said in a toast too: the next download is chosen and the pane shows it. Looking
            // inside is said on the pane at length; its toast is short.
            root.toast(kind === "inspect" ? "Looking inside the download" : words, root.store.titleFor(id))
        }
    }

    function toast(words, detail) {
        if (page !== null && typeof page.toast === "function") {
            page.toast(words, detail)
        }
    }
    // Ends a press whose decision the server has answered, and gives back its ticket: the lists
    // the client fetches afterwards still run under it.
    function release(ask) {
        return ask.release()
    }
    // The tickets of answered decisions whose lists are still being fetched.
    property var following: []
    function follow(ticket) {
        if (ticket !== 0) {
            following = following.concat([ticket])
        }
    }
    readonly property string staleWords: "The list may be out of date."
    function sayStale() {
        // Also after "Look inside", which is not a decision: words that fit every press.
        toast(staleWords, "It worked, but the list could not be fetched again.")
    }
    Connections {
        target: apiClient
        function onRequestFinished(ticket, ok, result) {
            if (root.following.indexOf(ticket) < 0) {
                return
            }
            root.following = root.following.filter(function(one) { return one !== ticket })
            if (!ok && !(result && result.cancelled === true)) {
                root.sayStale()
            }
        }
    }
    // A press that ended without the server's answer: the store forgets it was sent, and its
    // failure is said beside the foot, or in a toast when another download is shown by now.
    function ended(ask, ok, name) {
        if (ok) {
            if (ask.stale) sayStale()
            return
        }
        if (store !== null) store.forgetSent(ask.forId)
        if (ask.error === "") {
            return
        }
        if (store !== null && ask.forId !== store.chosenId) {
            var words = ask.error
            ask.clear()
            toast(words, store.titleFor(ask.forId))
            return
        }
        if (name !== "") lastFailed = name
    }

    // ---- the decisions ----

    // Each Ask keeps the download it was pressed for (forId).
    Ask {
        id: mainAsk
        property string forId: ""
        failWords: root.store !== null && root.store.stalled ? "Could not keep waiting." : "Could not go ahead with it."
        limit: root.askLimit
        retryVia: function() { return root.pressMain() }
        onFinished: function(ok) { root.ended(mainAsk, ok, "main") }
    }
    Ask {
        id: findAsk
        property string forId: ""
        failWords: "Could not look for another copy."
        limit: root.askLimit
        retryVia: function() { return root.pressFind() }
        onFinished: function(ok) { root.ended(findAsk, ok, "find") }
    }
    Ask {
        id: menuAsk
        property string forId: ""
        property string entry: ""           // the "…" entry it sent, for "Try again"
        limit: root.askLimit
        retryVia: function() { return root.pickMenu(menuAsk.entry) }
        onFinished: function(ok) { root.ended(menuAsk, ok, "menu") }
    }
    Ask {
        id: lookAsk
        property string forId: ""
        failWords: "Could not look inside this download."
        limit: root.askLimit
        retryVia: function() { return root.lookInside() }
        onFinished: function(ok) { root.ended(lookAsk, ok, "") }
    }

    function questionOfMain() {
        var title = store.title
        if (store.stalled) {
            // The same approval: the other copies that wait are let go, so it says so.
            var same = store.kind === "film" ? "the same film" : "the same episodes"
            return { title: "Keep waiting for " + title + "?",
                     message: "The download stays as it is and Elixir goes on with it. Other copies that wait for "
                              + same + " are let go. This cannot be undone.",
                     cancelText: "Not yet", confirmText: store.mainWords }
        }
        var them = store.mainWords === "Use these files" ? "them" : "it"
        var others = store.kind === "film" ? "Other copies of the same movie that wait are let go."
                                           : "Other copies of the same episodes that wait are let go."
        return { title: store.mainWords + " for " + title + "?",
                 message: "The downloader is told to go on with " + them + ". " + others + " This cannot be undone.",
                 cancelText: "Not yet", confirmText: store.mainWords }
    }
    function confirm() {
        confirmSlot.active = true
        return confirmSlot.item
    }
    // The main button asks first; "Try again" after a failure asks again. The answer is sent
    // only for the download the question named.
    function pressMain() {
        if (!canDecide || !store.canUse || busy) {
            return false
        }
        var forId = store.chosenId
        var question = questionOfMain()
        question.accepted = function() { root.sendMain(forId) }
        confirm().ask(question)
        return true
    }
    function sendMain(forId) {
        var keeper = store
        if (keeper === null || keeper.chosenId !== forId || !canDecide || !keeper.canUse || busy) {
            return false
        }
        lastFailed = ""
        mainAsk.forId = forId
        return mainAsk.run(function() { keeper.approve() })
    }
    function pressFind() {
        if (!canDecide || busy) {
            return false
        }
        var forId = store.chosenId
        findSlot.active = true
        findSlot.item.ask(function(also) { root.sendFind(forId, also) })
        return true
    }
    function sendFind(forId, also) {
        var keeper = store
        if (keeper === null || keeper.chosenId !== forId || !canDecide || busy) {
            return false
        }
        lastFailed = ""
        findAsk.forId = forId
        return findAsk.run(function() { keeper.retry("source_discovery", also === true) })
    }
    function pressWrong() {
        if (!canDecide || busy) {
            return
        }
        lastFailed = ""
        wrongSlot.active = true
        wrongSlot.item.ask(store.chosenId)
    }
    readonly property var menuFailWords: ({
        "inspect": "Could not look inside this download.",
        "same_release": "Could not try this download again.",
        "import": "Could not try adding it again.",
        "verification": "Could not check the files again."
    })
    // The store's entries; a decision among them is off while one cannot be sent here.
    readonly property var menuItems: {
        if (store === null) {
            return []
        }
        return store.menuItems.map(function(one) {
            return one.id === "check" ? one : { id: one.id, text: one.text, enabled: one.enabled === true && root.canDecide }
        })
    }
    function pickMenu(id) {
        var keeper = store
        if (keeper === null || busy) {
            return false
        }
        if (id === "check") {
            return checkAgain()
        }
        if (!canDecide || menuFailWords[id] === undefined || (id === "inspect" && !keeper.canInspect)) {
            return false
        }
        lastFailed = ""
        menuAsk.failWords = menuFailWords[id]
        menuAsk.forId = keeper.chosenId
        menuAsk.entry = id
        if (id === "inspect") {
            return menuAsk.run(function() { keeper.inspect() })
        }
        return menuAsk.run(function() { keeper.retry(id, false) })
    }
    // A look, not a decision: the store watches it. Offered also once it no longer waits.
    function checkAgain() {
        if (store === null || busy || store.detailLoading || store.chosenDecided) {
            return false
        }
        return store.loadDetail()
    }
    function lookInside() {
        var keeper = store
        if (!canDecide || busy || !keeper.canInspect) {
            return false
        }
        lookAsk.forId = keeper.chosenId
        return lookAsk.run(function() { keeper.inspect() })
    }
    // In a narrow window the keyboard comes into the pane with it, at the way back.
    function takeKeyboard() {
        if (backSlot.item !== null) {
            backSlot.item.link.forceActiveFocus()
        }
    }

    // ---- what is drawn ----

    // A long list of files is not built in one go: ten at once, then ten on each frame.
    readonly property int buildStep: 10
    property int filesBuilt: buildStep
    property int addsBuilt: buildStep
    FrameAnimation {
        running: root.store !== null && (root.filesBuilt < root.store.files.count || root.addsBuilt < root.store.adds.count)
        onTriggered: {
            root.filesBuilt += root.buildStep
            root.addsBuilt += root.buildStep
        }
    }

    Flickable {
        id: flick
        objectName: "reviewPaneScroll"
        width: parent.width
        // The pane ends where the foot begins, so nothing under the foot can be pressed.
        height: parent.height - (foot.visible ? root.footH : 0)
        visible: root.shown
        contentWidth: width
        contentHeight: column.height + 32
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        Column {
            id: column
            width: Math.max(0, Math.min(flick.width - 14, 1000))   // the gutter is for the scroll mark
            spacing: 0

            // In a narrow window the pane lies over the list: the way back to it.
            Loader {
                id: backSlot
                active: root.narrow
                visible: active
                width: parent.width; height: active ? 40 : 0
                sourceComponent: Item {
                    readonly property Item link: back
                    Item {
                        id: back
                        objectName: "reviewBackToList"
                        // Off the edges by the ring's width: the scroll clips what lies outside it.
                        x: 3; y: 3
                        width: backWords.implicitWidth + 18; height: 28
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Link
                        Accessible.name: "Waiting for you"
                        Keys.onReturnPressed: root.listWanted()
                        Keys.onEnterPressed: root.listWanted()
                        Keys.onSpacePressed: root.listWanted()
                        Rectangle {
                            visible: back.activeFocus
                            anchors.fill: parent; anchors.margins: -3; radius: 8
                            color: "transparent"; border.width: 2; border.color: Tokens.accent
                        }
                        Row {
                            id: backWords
                            anchors.verticalCenter: parent.verticalCenter; spacing: 4
                            Icon { name: "chevron-left"; size: 12; strokeWidth: 2.4; color: Tokens.accentText; anchors.verticalCenter: parent.verticalCenter }
                            Txt { text: "Waiting for you"; font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.accentText; anchors.verticalCenter: parent.verticalCenter }
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.listWanted() }
                    }
                }
            }

            // 1. the title, what it is, and the copy found
            Item {
                width: parent.width
                height: Math.max(tile.height, head.implicitHeight)
                ReviewTile { id: tile; w: 46; kind: root.store !== null ? root.store.kind : "tv" }
                Column {
                    id: head
                    x: 60; width: parent.width - 60; spacing: 3
                    y: Math.max(0, (tile.height - implicitHeight) / 2)
                    Txt {
                        objectName: "reviewTitle"
                        width: parent.width
                        text: root.store !== null ? root.store.title : ""
                        font.pixelSize: 26; font.weight: Font.Bold; font.letterSpacing: -0.4
                    }
                    Txt {
                        objectName: "reviewWhat"
                        width: parent.width
                        text: root.store !== null ? root.store.whatWords : ""
                        font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    }
                    Item {
                        id: found
                        readonly property bool hasName: root.store !== null && root.store.foundAs !== ""
                        readonly property bool hasFacts: root.store !== null && root.store.factsWords !== ""
                        visible: root.loaded && (hasName || hasFacts)
                        width: parent.width; height: visible ? 19 : 0
                        FontMetrics { id: smallMetrics; font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsSmall }
                        readonly property real labelW: hasName ? Math.ceil(smallMetrics.advanceWidth("Found as")) + 6 : 0
                        readonly property string factsText: (hasName ? "·  " : "") + (root.store !== null ? root.store.factsWords : "")
                        readonly property real factsW: hasFacts ? Math.ceil(smallMetrics.advanceWidth(factsText)) + 2 : 0
                        readonly property real nameRoom: Math.max(0, width - labelW - (hasFacts ? factsW + 6 : 0))
                        Txt {
                            visible: found.hasName
                            y: 3
                            text: "Found as"; font.pixelSize: Tokens.fsSmall; color: Tokens.text3; elide: Text.ElideNone
                        }
                        Txt {
                            id: foundName
                            objectName: "reviewFoundAs"
                            visible: found.hasName
                            x: found.labelW; y: 3
                            width: found.hasName ? Math.min(implicitWidth, found.nameRoom) : 0
                            text: root.store !== null ? root.store.foundAs : ""
                            font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2; elide: Text.ElideMiddle
                        }
                        Txt {
                            objectName: "reviewFacts"
                            visible: found.hasFacts
                            x: foundName.x + foundName.width + (found.hasName ? 6 : 0); y: 3
                            width: Math.max(0, Math.min(found.factsW, found.width - x))
                            text: found.factsText
                            font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                        }
                    }
                }
            }

            // It left the list by itself, or its detail says it no longer waits: said in place of
            // why it waited. "Back to the list" where the list is not beside it, and for one that
            // left (beside the list it goes to the first that waits).
            Loader {
                active: root.offList
                visible: active
                width: parent.width             // as tall as what it holds
                sourceComponent: Item {
                    height: 22 + goneGroup.height
                    Group {
                        id: goneGroup
                        y: 22; width: parent.width
                        Item {
                            width: parent.width; height: 56
                            readonly property bool backShown: root.narrow || (root.store !== null && root.store.chosenGone)
                            Icon { x: 18; anchors.verticalCenter: parent.verticalCenter; name: "info"; size: 17; strokeWidth: 2.0; color: Tokens.text2 }
                            Txt {
                                objectName: "reviewGone"
                                x: 46; anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 46 - (parent.backShown ? goneBack.width + 36 : 18)
                                text: root.store === null ? "" : root.store.chosenGone ? root.store.goneWords : root.store.notWaitingWords
                                font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
                            }
                            Btn {
                                id: goneBack
                                objectName: "reviewGoneBack"
                                visible: parent.backShown
                                anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter
                                text: "Back to the list"
                                onClicked: root.listWanted()
                            }
                        }
                    }
                }
            }
            // Decided here just now: what was decided, in place of why it waited.
            Loader {
                active: root.decidedHere
                visible: active
                width: parent.width             // as tall as what it holds
                sourceComponent: Item {
                    height: 22 + decidedGroup.height
                    Group {
                        id: decidedGroup
                        y: 22; width: parent.width
                        Item {
                            width: parent.width; height: Math.max(56, decidedText.implicitHeight + 28)
                            Icon { x: 18; anchors.verticalCenter: parent.verticalCenter; name: "check-circle"; size: 17; strokeWidth: 2.0; color: Tokens.green }
                            Txt {
                                id: decidedText
                                objectName: "reviewDecidedWords"
                                x: 46; anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 46 - 18
                                text: root.store !== null ? root.store.decidedWords : ""
                                font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
                                wrapMode: Text.WordWrap; elide: Text.ElideNone
                            }
                        }
                    }
                }
            }

            // Before its detail has come, or when it could not be loaded.
            Item {
                visible: !root.loaded && detailNotice.shown
                width: parent.width; height: visible ? 22 + detailNotice.height : 0
                Settings.LoadNotice {
                    id: detailNotice
                    objectName: "reviewPaneNotice"
                    y: 22
                    width: parent.width
                    loading: root.store !== null && root.store.detailLoading && !root.store.detailLoaded
                    failed: root.store !== null && root.store.detailFailed && !root.store.detailLoaded
                    loadingWords: root.store !== null ? root.store.detailLoadingWords : ""
                    failedWords: root.store !== null ? root.store.detailFailedWords : ""
                    detail: root.store !== null ? root.store.detailFailure : ""
                    onAgain: if (root.store !== null) root.store.loadDetail()
                }
            }

            Column {
                id: sections
                objectName: "reviewSections"
                visible: root.loaded
                width: parent.width
                spacing: 0

                // 2. why it is waiting
                Column {
                    objectName: "reviewWhySection"
                    // Only while it waits: once decided, the server's line is about its new
                    // state ("Approved by…"), not a reason for waiting.
                    visible: root.store !== null && !root.offList && !root.decidedHere && root.store.editable
                             && (root.store.whyWords !== "" || root.store.whyProgress >= 0)
                    width: parent.width
                    Item { width: 1; height: 24 }
                    SectionHeader { width: parent.width; small: true; title: "Why it is waiting" }
                    Item { width: 1; height: 6 }
                    Group {
                        width: parent.width
                        color: Qt.rgba(1, 0.62, 0.04, 0.07); border.color: Qt.rgba(1, 0.62, 0.04, 0.26)
                        Item {
                            width: parent.width
                            height: 18 + whyText.height + (bar.active ? 34 : 18)
                            Icon { x: 18; y: 18; name: "warning"; size: 17; strokeWidth: 2.0; color: Tokens.orange }
                            Txt {
                                id: whyText
                                objectName: "reviewWhyWords"
                                x: 46; y: 18; width: parent.width - 46 - 18
                                text: root.store !== null ? root.store.whyWords : ""
                                font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
                                wrapMode: Text.WordWrap; elide: Text.ElideNone
                            }
                            // Only when the server gives how far a stalled copy got.
                            Loader {
                                id: bar
                                active: root.store !== null && root.store.whyProgress >= 0
                                visible: active
                                x: 46; y: whyText.y + whyText.height + 12
                                width: parent.width - 46 - 18; height: 16
                                sourceComponent: Item {
                                    ProgressBar {
                                        objectName: "reviewWhyBar"
                                        width: Math.min(360, parent.width - percent.width - 12); height: 4
                                        anchors.verticalCenter: parent.verticalCenter
                                        value: root.store !== null ? root.store.whyProgress : 0
                                        color: Tokens.orange
                                    }
                                    Txt {
                                        id: percent
                                        objectName: "reviewWhyPercent"
                                        x: Math.min(360, parent.width - width - 12) + 12
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.store !== null ? Math.round(root.store.whyProgress * 100) + "%" : ""
                                        font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2; elide: Text.ElideNone
                                    }
                                }
                            }
                        }
                    }
                }

                // 3. the files, each with what it is
                Item { width: 1; height: 22 }
                SectionHeader {
                    objectName: "reviewFilesHeader"
                    width: parent.width; small: true
                    title: "Files in this download"
                    detail: root.store !== null && root.store.hasFiles ? String(root.store.files.count) : ""
                }
                Item { width: 1; height: 6 }
                Group {
                    id: fileGroup
                    objectName: "reviewFiles"
                    visible: root.store !== null && root.store.hasFiles
                    width: parent.width
                    Repeater {
                        id: fileRows
                        model: root.store !== null ? root.store.files : null
                        Item {
                            id: fileHolder
                            required property int index
                            required property var model
                            width: fileGroup.width
                            height: fileSlot.item !== null ? fileSlot.item.height : 64
                            readonly property bool due: index >= 0 && index < root.filesBuilt
                            onDueChanged: if (due) fileSlot.active = true
                            Component.onCompleted: if (due) fileSlot.active = true
                            Loader {
                                id: fileSlot
                                active: false
                                sourceComponent: ReviewFileRow {
                                    width: fileHolder.width
                                    store: root.store
                                    fileId: String(fileHolder.model.id)
                                    name: fileHolder.model.name
                                    metaWords: fileHolder.model.metaWords
                                    selectable: fileHolder.model.selectable === true
                                    use: fileHolder.model.use === true
                                    unsure: fileHolder.model.unsure === true
                                    targetId: String(fileHolder.model.targetId || "")
                                    moreWords: String(fileHolder.model.moreWords || "")
                                    suggested: fileHolder.model.suggested === true
                                    refusedWords: String(fileHolder.model.refusedWords || "")
                                    last: fileHolder.index === (root.store !== null ? root.store.files.count - 1 : 0)
                                    locked: root.locked
                                    revision: root.revision
                                }
                            }
                        }
                    }
                }
                // Nothing listed yet: the server can be asked to look inside, and the main button
                // still works without it. Once this page's "Look inside" was answered, the files
                // come later: it says so, with "Check again" in place of "Look inside", also
                // under the server's placeholder for the copy, which is shown as a file.
                Item {
                    width: 1; height: 8
                    visible: fileGroup.visible && noFilesGroup.visible
                }
                Group {
                    id: noFilesGroup
                    objectName: "reviewNoFilesGroup"
                    visible: root.store !== null && (!root.store.hasFiles || root.store.lookingInside)
                    width: parent.width
                    Item {
                        id: noFiles
                        readonly property bool looking: root.store !== null && root.store.lookingInside
                        readonly property real buttonW: looking ? (checkSlot.item !== null ? checkSlot.item.width : 0)
                                                        : lookButton.visible ? lookButton.width : 0
                        width: parent.width; height: Math.max(56, noFilesText.implicitHeight + 28)
                        Txt {
                            id: noFilesText
                            objectName: "reviewNoFiles"
                            x: 18; anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 18 - (noFiles.buttonW > 0 ? noFiles.buttonW + 36 : 18)
                            text: root.store === null ? "" : noFiles.looking ? root.store.lookingWords : root.store.noFilesWords
                            font.pixelSize: Tokens.fsBody; color: Tokens.text2
                            wrapMode: Text.WordWrap; elide: Text.ElideNone
                        }
                        Btn {
                            id: lookButton
                            objectName: "reviewLookInside"
                            visible: !noFiles.looking && !root.decidedHere
                            anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter
                            text: "Look inside"
                            busy: lookAsk.busy
                            enabled: root.canDecide && root.store.canInspect && (!root.busy || lookAsk.busy)
                            onClicked: root.lookInside()
                        }
                        Loader {
                            id: checkSlot
                            active: noFiles.looking
                            visible: active
                            anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter
                            sourceComponent: Btn {
                                objectName: "reviewLookCheck"
                                text: "Check again"
                                busy: root.store !== null && root.store.detailLoading
                                enabled: !root.busy
                                onClicked: root.checkAgain()
                            }
                        }
                    }
                    Loader {
                        active: lookAsk.error !== ""
                        visible: active
                        width: parent.width; height: active ? 40 : 0
                        sourceComponent: Item {
                            Txt {
                                objectName: "reviewLookProblem"
                                x: 18; y: 2; width: parent.width - 18 - (lookAgain.visible ? lookAgain.width + 36 : 18)
                                text: lookAsk.error; font.pixelSize: Tokens.fsControl; color: Tokens.redText
                                wrapMode: Text.WordWrap; elide: Text.ElideNone; maximumLineCount: 2
                            }
                            // Only while it can still be sent: not once it no longer waits.
                            Btn {
                                id: lookAgain
                                objectName: "reviewLookAgain"
                                visible: root.canDecide && root.store !== null && root.store.canInspect
                                anchors.right: parent.right; anchors.rightMargin: 18; y: 0
                                text: "Try again"; size: "small"
                                enabled: !root.busy
                                onClicked: lookAsk.retry()
                            }
                        }
                    }
                }

                // 4. what it will add
                Column {
                    objectName: "reviewAddsSection"
                    visible: root.store !== null && root.store.adds.count > 0
                    width: parent.width
                    Item { width: 1; height: 22 }
                    SectionHeader { width: parent.width; small: true; title: "What it will add" }
                    Item { width: 1; height: 6 }
                    Group {
                        id: addGroup
                        width: parent.width
                        Repeater {
                            model: root.store !== null ? root.store.adds : null
                            Item {
                                id: addHolder
                                required property int index
                                required property var model
                                width: addGroup.width
                                height: addSlot.item !== null ? addSlot.item.height : 48
                                readonly property bool due: index >= 0 && index < root.addsBuilt
                                onDueChanged: if (due) addSlot.active = true
                                Component.onCompleted: if (due) addSlot.active = true
                                Loader {
                                    id: addSlot
                                    active: false
                                    sourceComponent: ReviewAddRow {
                                        width: addHolder.width
                                        store: root.store
                                        targetId: String(addHolder.model.id)
                                        title: addHolder.model.title
                                        fileId: String(addHolder.model.fileId || "")
                                        fileWords: addHolder.model.fileWords
                                        refusedWords: String(addHolder.model.refusedWords || "")
                                        last: addHolder.index === (root.store !== null ? root.store.adds.count - 1 : 0)
                                        locked: root.locked
                                        revision: root.revision
                                    }
                                }
                            }
                        }
                    }
                }

                // 5. how it downloads, only when there is a choice
                Loader {
                    objectName: "reviewWaysSection"
                    active: root.store !== null && root.store.ways.length > 1
                    visible: active
                    width: parent.width             // as tall as what it holds
                    sourceComponent: Column {
                        Item { width: 1; height: 22 }
                        SectionHeader { width: parent.width; small: true; title: "How it downloads" }
                        Item { width: 1; height: 6 }
                        Group {
                            width: parent.width
                            SettingsRow {
                                objectName: "reviewWayRow"
                                width: parent.width; last: true
                                title: "Download through"
                                help: root.store !== null ? root.store.wayHelpWords : ""
                                Select {
                                    objectName: "reviewWayPicker"
                                    width: 220
                                    options: root.store !== null ? root.store.ways.map(function(one) { return { value: one.id, label: one.text } }) : []
                                    value: root.store !== null ? root.store.wayId : undefined
                                    label: "Download through"
                                    enabled: !root.locked
                                    onPicked: function(value) { if (root.store !== null) root.store.setWay(value) }
                                }
                            }
                        }
                    }
                }

                // 7. technical details, folded; closed again for each newly chosen download
                Item { width: 1; height: 22 }
                Group {
                    objectName: "reviewTechnical"
                    width: parent.width
                    Item {
                        id: techHead
                        objectName: "reviewTechnicalToggle"
                        width: parent.width; height: 56
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: "Technical details"
                        Accessible.description: root.techOpen ? "Shown" : "Folded"
                        Accessible.onPressAction: root.techOpen = !root.techOpen
                        Keys.onReturnPressed: root.techOpen = !root.techOpen
                        Keys.onEnterPressed: root.techOpen = !root.techOpen
                        Keys.onSpacePressed: root.techOpen = !root.techOpen
                        Rectangle {
                            visible: techHead.activeFocus
                            anchors.fill: parent; anchors.margins: 3; radius: Tokens.rControl
                            color: "transparent"; border.width: 2; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
                        }
                        Icon {
                            x: 20; anchors.verticalCenter: parent.verticalCenter
                            name: root.techOpen ? "chevron-down" : "chevron-right"; size: 12; strokeWidth: 2.4; color: Tokens.text3
                        }
                        Column {
                            x: 46; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                            width: parent.width - 46 - 18
                            Txt { text: "Technical details"; font.pixelSize: Tokens.fsBody; font.weight: Font.Medium }
                            Txt {
                                width: parent.width
                                text: "What Elixir saw when it could not decide. For when something must be reported."
                                font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                            }
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.techOpen = !root.techOpen }
                    }
                    Loader {
                        active: root.techOpen
                        visible: active
                        width: parent.width             // as tall as what it holds
                        sourceComponent: Item {
                            id: techBody
                            height: techLines.implicitHeight + 20
                            // The labels' column fits the longest label, up to 280 (and half the
                            // room); a longer label wraps, so none is ever cut.
                            FontMetrics { id: techMetrics; font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsSmall }
                            readonly property real labelW: {
                                var widest = 0
                                var measure = function(label) { widest = Math.max(widest, Math.ceil(techMetrics.advanceWidth(label)) + 2) }
                                if (root.store !== null) {
                                    root.store.technical.forEach(function(one) { measure(one.label) })
                                    root.store.technicalGroups.forEach(function(group) {
                                        group.entries.forEach(function(entry) {
                                            entry.lines.forEach(function(one) { measure(one.label) })
                                        })
                                    })
                                }
                                return Math.max(60, Math.min(widest, 280, Math.floor(techLines.width / 2)))
                            }
                            Rectangle { x: 18; width: parent.width - 36; height: 1; color: Tokens.hairline }
                            Column {
                                id: techLines
                                x: 46; y: 12; width: parent.width - 46 - 18
                                Repeater {
                                    model: root.store !== null ? root.store.technical : []
                                    TechLine {
                                        objectName: "reviewTechnicalLine"
                                        width: techLines.width; labelW: techBody.labelW
                                    }
                                }
                                // Under the lines, what the server noted of each file and of each
                                // episode (or the movie): a quiet title, then each one's name and
                                // its lines.
                                Repeater {
                                    model: root.store !== null ? root.store.technicalGroups : []
                                    Column {
                                        id: techGroup
                                        required property var modelData
                                        width: techLines.width
                                        Item { width: 1; height: 14 }
                                        Txt {
                                            objectName: "reviewTechnicalGroup"
                                            width: parent.width
                                            text: techGroup.modelData.title
                                            font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text3
                                        }
                                        Repeater {
                                            model: techGroup.modelData.entries
                                            Column {
                                                id: techEntry
                                                required property var modelData
                                                width: techLines.width
                                                Item { width: 1; height: 8 }
                                                Txt {
                                                    objectName: "reviewTechnicalHeading"
                                                    width: parent.width
                                                    text: techEntry.modelData.heading; elide: Text.ElideMiddle
                                                    font.pixelSize: Tokens.fsSmall; color: Tokens.text
                                                }
                                                Repeater {
                                                    model: techEntry.modelData.lines
                                                    TechLine {
                                                        objectName: "reviewTechnicalNote"
                                                        width: techLines.width; labelW: techBody.labelW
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
            }
        }
    }
    // One label and value of the technical details. Each wraps rather than being cut.
    component TechLine: Item {
        id: techLine
        required property var modelData
        property real labelW: 130
        readonly property string label: modelData.label
        readonly property string value: modelData.value
        height: Math.max(24, Math.max(labelText.implicitHeight, valueText.implicitHeight) + 8)
        Txt {
            id: labelText
            objectName: "reviewTechnicalLabel"
            y: 4; width: techLine.labelW
            text: techLine.label; font.pixelSize: Tokens.fsSmall; color: Tokens.text3
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
        Txt {
            id: valueText
            objectName: "reviewTechnicalValue"
            x: techLine.labelW + 10; y: 4; width: techLine.width - techLine.labelW - 10
            text: techLine.value; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            // Between words; a long name with no space still breaks inside.
            wrapMode: Text.Wrap; elide: Text.ElideNone
        }
    }
    // how far down the pane you are, when it is taller than the window
    Rectangle {
        visible: flick.visible && flick.contentHeight > flick.height + 1
        x: flick.width - 5; width: 3; radius: 1.5
        y: flick.height * flick.visibleArea.yPosition + 2
        height: Math.max(24, flick.height * flick.visibleArea.heightRatio - 4)
        color: Qt.rgba(1, 1, 1, flick.moving ? 0.34 : 0.16)
    }

    // 6. the foot, always in sight below the pane. Its words sit between "Wrong download…" and
    // the buttons at the right when they fit there in two lines; else they go on a line of their
    // own above the buttons. When even "Wrong download…" does not fit beside the buttons, it goes
    // above them. For one decided just now the foot says what was decided, with no buttons.
    Item {
        id: foot
        objectName: "reviewFoot"
        visible: root.shown && root.loaded
        x: -16; width: column.width + 16 + 14; height: root.footH
        anchors.bottom: parent.bottom
        readonly property bool deciding: !root.decidedHere
        readonly property real room: column.width
        readonly property real wrongW: deciding ? wrongButton.width : 0
        readonly property real actionsW: deciding ? actions.width : 0
        readonly property bool wrongBeside: !deciding || wrongW + 12 + actionsW <= room
        readonly property real besideRoom: deciding ? room - wrongW - 18 - actionsW - 12 : room
        readonly property bool statusBeside: wrongBeside && besideRoom >= 240
                                             && status.needed <= 1.8 * (besideRoom - status.extra)
        readonly property bool statusAbove: status.hasWords && !statusBeside
        readonly property real buttonsY: height - 16 - 32
        readonly property int wanted: 16 + (statusAbove ? Math.ceil(status.height) + 12 : 0)
                                      + (wrongBeside ? 0 : 32 + 10) + 32 + 16
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.051, 0.055, 0.071, 0.86) }
                GradientStop { position: 1.0; color: Qt.rgba(0.051, 0.055, 0.071, 0.96) }
            }
        }
        Rectangle { x: 16; width: column.width; height: 1; color: Tokens.hairline }
        Btn {
            id: wrongButton
            objectName: "reviewWrong"
            visible: foot.deciding
            x: 16; y: foot.wrongBeside ? foot.buttonsY : foot.buttonsY - 42
            text: "Wrong download…"
            busy: root.wrongBusy
            enabled: root.canDecide && (!root.busy || root.wrongBusy)
            onClicked: root.pressWrong()
        }
        // What went wrong, else what the answer said (or what was decided), else what is still
        // missing before the main button can be pressed.
        Item {
            id: status
            x: foot.statusBeside && foot.deciding ? 16 + foot.wrongW + 18 : 16
            y: foot.statusAbove ? 16 : foot.buttonsY + 16 - height / 2
            width: foot.statusBeside ? foot.besideRoom : foot.room
            height: problemRow.visible ? problemRow.height : sayRow.visible ? sayRow.height
                  : missingText.visible ? missingText.height : 0
            readonly property string failure: root.problem !== "" ? root.problem
                : root.checkFailed ? root.store.detailFailedWords + (Plain.reason(root.store.detailFailure) !== "" ? " " + Plain.reason(root.store.detailFailure) : "")
                : ""
            // A decision is offered again only while one could be sent: not once the download
            // left or no longer waits (its failure is still said).
            readonly property bool offersRetry: (root.failedAsk !== null && root.problem !== "" && root.failedAsk.offersRetry
                                                 && root.canDecide)
                                                || (root.problem === "" && root.checkFailed)
            readonly property bool missingShown: failure === "" && !root.saying && root.canDecide
                                                 && root.store !== null && root.store.missingWords !== ""
            readonly property bool hasWords: failure !== "" || root.saying || missingShown
            readonly property string words: failure !== "" ? failure : root.saying ? root.sayWords
                                          : missingShown ? root.store.missingWords : ""
            // The room the words take on one line, and what sits beside them.
            readonly property real needed: Math.ceil(footMetrics.advanceWidth(words))
            readonly property real extra: failure !== "" ? (offersRetry ? retry.width + 10 : 0) : root.saying ? 20 : 0
            readonly property int lines: foot.statusAbove ? 6 : 2
            FontMetrics { id: footMetrics; font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsSmall }
            Row {
                id: problemRow
                visible: status.failure !== ""
                spacing: 10
                width: parent.width
                Txt {
                    objectName: "reviewFootProblem"
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, parent.width - (retry.visible ? retry.width + 10 : 0))
                    text: status.failure; font.pixelSize: Tokens.fsSmall; color: Tokens.redText
                    wrapMode: Text.WordWrap; elide: Text.ElideRight; maximumLineCount: status.lines
                }
                Btn {
                    id: retry
                    objectName: "reviewFootRetry"
                    visible: status.offersRetry
                    anchors.verticalCenter: parent.verticalCenter
                    size: "small"; text: "Try again"
                    enabled: !root.busy
                    onClicked: {
                        if (root.problem !== "" && root.failedAsk !== null) root.failedAsk.retry()
                        else root.store.loadDetail()
                    }
                }
            }
            Row {
                id: sayRow
                visible: status.failure === "" && root.saying
                spacing: 6
                width: parent.width
                Icon { name: "check-circle"; size: 14; strokeWidth: 2.0; color: Tokens.green; anchors.verticalCenter: parent.verticalCenter }
                Txt {
                    objectName: "reviewFootWords"
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 20
                    text: root.sayWords
                    font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideRight; maximumLineCount: status.lines
                }
            }
            Txt {
                id: missingText
                objectName: "reviewMissing"
                visible: status.missingShown
                width: parent.width
                text: root.store !== null ? root.store.missingWords : ""
                font.pixelSize: Tokens.fsSmall; color: Tokens.orange
                wrapMode: Text.WordWrap; elide: Text.ElideRight; maximumLineCount: status.lines
            }
        }
        // At the right: "…", then "Find another copy" and the main button. For a copy that
        // stalled, "Keep waiting" comes first and "Find another copy" is the one drawn blue.
        Item {
            id: actions
            visible: foot.deciding
            readonly property bool stalled: root.store !== null && root.store.stalled
            readonly property real firstX: more.width + 10
            x: 16 + column.width - width
            y: foot.buttonsY
            width: more.width + 10 + findButton.width + 10 + mainButton.width
            height: 32
            Item {
                id: more
                width: 32; height: 32
                readonly property bool working: menuAsk.busy || (root.store !== null && root.store.detailLoading && root.store.detailLoaded)
                MoreMenu {
                    id: moreMenu
                    objectName: "reviewMore"
                    anchors.fill: parent
                    size: 32; variant: "filled"
                    label: "More for " + (root.store !== null ? root.store.title : "")
                    items: root.menuItems
                    opacity: more.working ? 0 : 1
                    enabled: !root.busy && !more.working
                    onPicked: function(id) { root.pickMenu(id) }
                }
                Loader {
                    active: more.working
                    visible: active
                    anchors.centerIn: parent
                    sourceComponent: Spinner { objectName: "reviewMoreBusy"; size: 15; color: Tokens.text2 }
                }
            }
            Btn {
                id: findButton
                objectName: "reviewFind"
                x: actions.stalled ? actions.firstX + mainButton.width + 10 : actions.firstX
                text: "Find another copy"; icon: "refresh"
                variant: actions.stalled ? "primary" : "secondary"
                busy: findAsk.busy
                enabled: root.canDecide && (!root.busy || findAsk.busy)
                onClicked: root.pressFind()
            }
            Btn {
                id: mainButton
                objectName: "reviewMain"
                x: actions.stalled ? actions.firstX : actions.firstX + findButton.width + 10
                text: root.store !== null ? root.store.mainWords : ""
                variant: actions.stalled ? "secondary" : "primary"
                busy: mainAsk.busy
                enabled: root.canDecide && root.store.canUse && (!root.busy || mainAsk.busy)
                onClicked: root.pressMain()
            }
        }
    }

    // ---- the sheets, built when first asked for ----
    Loader {
        id: confirmSlot
        active: false
        sourceComponent: ConfirmSheet {}
    }
    Loader {
        id: findSlot
        active: false
        sourceComponent: ReviewFindSheet { store: root.store }
    }
    Loader {
        id: wrongSlot
        active: false
        sourceComponent: WrongDownloadSheet { store: root.store; askLimit: root.askLimit }
    }
}
