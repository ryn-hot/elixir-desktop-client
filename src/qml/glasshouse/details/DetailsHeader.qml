import QtQuick
import QtQuick.Controls
import ".."
import "../settings" as Settings
import "../Plain.js" as Plain

// The top of a title's Details page: the poster, what kind of title it is, its name, the line
// under it, the description and the row of buttons. Everything shown is bound to the stores;
// a press runs a store's sender inside this part's own Ask, and the store's answer changes
// what is shown.
//
// The page sets `title` (the TitleStore), `season` (the SeasonStore), `seasonTitle` (the name
// of the season shown) and `page`, from which only page.toast() and page.sheetParent are used.
Item {
    id: root
    property var title: null
    property var season: null
    property var page: null
    property string seasonTitle: ""
    signal getMissing()
    signal deleted(string message)

    readonly property int posterW: 152
    readonly property int posterH: 228
    readonly property int textX: posterW + 28

    readonly property bool loaded: title !== null && title.loaded === true
    readonly property bool failed: title !== null && !loaded && title.failed === true
    readonly property bool firstLoading: title !== null && !loaded && !failed && title.loading === true
    readonly property bool isSeries: title !== null && title.isSeries === true
    readonly property string name: title !== null ? String(title.title || "") : ""

    implicitHeight: Math.max(posterH, facts.y + facts.height + (problems.shown ? 10 + problems.height : 0))

    function toast(text, detail, options) {
        if (page && typeof page.toast === "function") {
            page.toast(text, detail, options || ({}))
        }
    }
    // Sheets and questions are centred on the page's full-size item.
    readonly property Item sheetHolder: page && page.sheetParent ? page.sheetParent : null

    // ---- the big button ----

    // The player opens when the server has answered the start; until then the button is busy
    // and a second press sends nothing. The real client can say the start failed and still
    // end the request well, so that is listened for too. The client says so just before it
    // ends that request, so a failure followed by the end of another request was that one's.
    property bool playFailedHeard: false
    property string playFailedWhy: ""
    Ask {
        id: playing
        failWords: "Could not start playing."
        limit: 60000
        onFinished: function(ok, result) {
            if (ok && root.playFailedHeard) {
                playing.fail(playing.failWords + (root.playFailedWhy !== "" ? " " + root.playFailedWhy : ""))
            }
            root.playFailedHeard = false
            root.playFailedWhy = ""
        }
    }
    function play() {
        if (title === null || playing.busy) {
            return
        }
        playFailedHeard = false
        playFailedWhy = ""
        var store = title
        playing.run(function() { store.play() })
    }
    Connections {
        target: apiClient
        ignoreUnknownSignals: true
        function onPlaybackFailed(error) {
            if (playing.busy) {
                root.playFailedHeard = true
                root.playFailedWhy = Plain.reason(error && error.message ? error.message : "")
            }
        }
        function onRequestFinished(ticket, ok, result) {
            if (ticket !== 0 && ticket !== playing.ticket) {
                root.playFailedHeard = false
                root.playFailedWhy = ""
            }
        }
    }

    // ---- a film's mark ----

    property string markSent: ""            // the action this part's press sent, until it is answered
    property bool markIsUndo: false         // that press was an Undo: no further Undo is offered
    property bool placeLost: false          // the mark being undone had cleared a place
    readonly property var life: ({ gone: false })
    Component.onDestruction: life.gone = true
    Ask {
        id: marking
        failWords: "Could not mark this movie."
        limit: root.askLimit
        onFinished: root.markSent = ""
    }
    function sendMark(action, undo) {
        if (title === null || marking.busy) {
            return
        }
        markSent = action
        markIsUndo = undo === true
        var store = title
        if (!marking.run(function() { store.mark(action) })) {
            markSent = ""
        }
    }
    function undoMark(action, hadPlace) {
        if (marking.busy) {
            return
        }
        // The server sets the place back to 0 on every mark and cannot put it back.
        placeLost = action === "watched" && hadPlace === true
        sendMark(action === "watched" ? "unwatched" : "watched", true)
    }
    Connections {
        target: root.title
        ignoreUnknownSignals: true
        function onMarked(action, hadPlace) {
            // Only the answer to this part's own press brings a toast.
            if (!marking.busy || root.markSent === "" || String(action) !== root.markSent) {
                return
            }
            var said = String(action)
            if (said === "reset") {
                root.toast("Starts from the beginning", root.name)
                return
            }
            var words = said === "watched" ? "Marked as watched" : "Marked as not watched"
            if (root.markIsUndo) {
                root.toast(words, root.placeLost ? "The place you had reached could not be put back." : root.name)
                return
            }
            var place = hadPlace === true
            // The toast can outlive this part: once it is gone, Undo does nothing.
            var life = root.life
            root.toast(words, root.name, { action: "Undo", onAction: function() {
                if (life.gone !== true) {
                    root.undoMark(said, place)
                }
            } })
        }
    }

    // ---- a season's mark ----

    // The number comes from the store, which knows exactly which episodes a run would mark.
    readonly property bool seasonShown: isSeries && season !== null && season.episodeCount > 0
    readonly property bool seasonWantsWatched: season !== null && season.allWatched !== true
    readonly property int seasonCount: {
        if (!seasonShown) {
            return 0
        }
        season.raw; season.showsChosen
        return season.wouldMark(seasonWantsWatched)
    }
    property bool seasonWanted: true        // what the last run of the season was for
    // The question's words for marking `count` episodes, `places` of them part way.
    function seasonQuestionWords(watched, count, places) {
        var which = seasonTitle !== "" ? seasonTitle : "this season"
        var how = watched ? " as watched?" : " as not watched?"
        var lost = places === 0 ? ""
                 : count === 1 ? " The place you had reached in it is lost."
                 : " The place you had reached in " + places + " of them is lost."
        return {
            title: (count === 1 ? "Mark the episode of " : "Mark " + count + " episodes of ") + which + how,
            message: (count === 1 ? "There is no Undo for this." : "Elixir marks them one by one. There is no Undo for this.") + lost
        }
    }
    function askSeason(goOn) {
        if (season === null || season.seasonBusy) {
            return
        }
        var watched = goOn ? seasonWanted : seasonWantsWatched
        var store = season
        var count = store.wouldMark(watched)
        if (count === 0) {
            // Nothing is left to mark: going on only finishes the run.
            if (goOn) {
                store.continueSeason()
            }
            return
        }
        var words = seasonQuestionWords(watched, count, store.placesAmong(watched))
        seasonQuestionHolder.active = true
        seasonQuestionHolder.item.ask({
            icon: "check",
            title: words.title,
            message: words.message,
            confirmText: watched ? "Mark as watched" : "Mark as not watched",
            accepted: function() {
                root.seasonWanted = watched
                if (goOn) {
                    store.continueSeason()
                } else {
                    store.markSeason(watched)
                }
            }
        })
    }
    // Built the first time it is asked, and kept: most visits never ask.
    Loader {
        id: seasonQuestionHolder
        active: false
        sourceComponent: ConfirmSheet {
            objectName: "seasonQuestion"
            parent: root.sheetHolder !== null ? root.sheetHolder : Overlay.overlay
        }
    }

    // ---- the "…" menu ----

    Ask {
        id: allowing
        failWords: "Could not allow them again."
        limit: root.askLimit
        onFinished: function(ok, result) {
            if (ok) {
                root.toast("Hidden episodes are allowed again", root.name, { tone: "good" })
            }
        }
    }
    readonly property var menuItems: {
        var out = []
        if (!loaded) {
            return out
        }
        if (!isSeries && title.watchKnown === true && title.watchResume >= 30) {   // watched or not
            out.push({ id: "start-over", text: "Start from the beginning", enabled: !marking.busy })
        }
        if (title.canAllowHidden === true) {
            out.push({ id: "allow-hidden", text: "Allow hidden episodes again", enabled: !allowing.busy })
        }
        if (title.canDelete === true) {
            out.push({ id: "delete", text: "Delete…", destructive: true })
        }
        return out
    }
    function pick(id) {
        if (title === null) {
            return
        }
        var store = title
        if (id === "start-over") {
            sendMark("reset", false)
        } else if (id === "allow-hidden") {
            allowing.run(function() { store.allowHidden() })
        } else if (id === "delete") {
            deleteSheetHolder.active = true
            deleteSheetHolder.item.ask()
        }
    }
    property int askLimit: 60000            // how long a mark, an allow or a delete is waited for
    // Built the first time Delete is picked, and kept with its requests and words. Until then
    // it has nothing to pass on: it passes on only a deletion that its own sheet led to.
    Loader {
        id: deleteSheetHolder
        active: false
        sourceComponent: DeleteTitleSheet {
            title: root.title
            askLimit: root.askLimit
            sheetParent: root.sheetHolder
            onDeleted: function(message) { root.deleted(message) }
        }
    }

    // ---- what is drawn ----

    ArtMask { id: posterMask; width: root.posterW; height: root.posterH }
    Item {
        id: poster
        objectName: "headerPoster"
        width: root.posterW; height: root.posterH
        Art {
            anchors.fill: parent
            source: root.title !== null ? root.title.posterUrl : ""
            title: root.name
            mask: posterMask
            decodeWidth: 400
        }
        Rectangle {   // hairline frame: keeps dark artwork from melting into the page
            anchors.fill: parent; radius: Tokens.rCard; color: "transparent"
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
        }
    }

    // The facts and the buttons: one block beside the poster, centred on it while it is shorter.
    Column {
        id: facts
        x: root.textX
        y: Math.max(0, Math.round((root.posterH - height) / 2))
        width: Math.max(0, root.width - root.textX)
        spacing: 0
        Txt {
            objectName: "headerKind"
            width: parent.width
            text: root.title !== null ? root.title.kindWords : ""
            font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Qt.rgba(1, 1, 1, 0.78)
        }
        Item { width: 1; height: 4 }
        Txt {
            objectName: "headerTitle"
            width: parent.width
            text: root.name
            font.pixelSize: 42; font.weight: Font.Bold; font.letterSpacing: -0.7
        }
        Item { width: 1; height: 8 }
        Txt {
            objectName: "headerMeta"
            width: parent.width
            visible: text !== ""
            text: root.title !== null ? root.title.metaWords : ""
            font.pixelSize: Tokens.fsControl; color: Qt.rgba(1, 1, 1, 0.76)
        }
        Item { width: 1; height: 12 }
        Txt {
            objectName: "headerDescription"
            width: Math.min(560, parent.width)
            visible: !root.firstLoading && text !== ""
            text: root.title !== null ? root.title.description : ""
            wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight; lineHeight: 1.35
            font.pixelSize: Tokens.fsBody; color: Qt.rgba(1, 1, 1, 0.88)
        }
        Txt {
            objectName: "headerLoading"
            visible: root.firstLoading
            text: root.title !== null ? root.title.loadingWords : ""
            font.pixelSize: Tokens.fsBody; color: Tokens.text3
        }
        Item { width: 1; height: 24 }
        Settings.LoadNotice {
            objectName: "headerLoadNotice"
            width: Math.min(560, facts.width)
            // Only after a failure: before it the quiet words in place of the description say it.
            loading: root.failed && root.title.loading === true
            failed: root.failed
            failedWords: root.title !== null ? root.title.failedWords : ""
            detail: root.title !== null ? root.title.failure : ""
            onAgain: if (root.title !== null) root.title.load()
        }
        // One big blue action; everything else is the same frosted button.
        Row {
            id: buttons
            objectName: "headerButtons"
            visible: !root.failed
            height: 44; spacing: 8
            Btn {
                id: playButton
                objectName: "headerPlay"
                anchors.verticalCenter: parent.verticalCenter
                variant: "primary"; size: "large"; icon: "play"; glow: true
                text: root.title !== null ? root.title.playWords : "Play"
                detail: root.title !== null ? root.title.playDetail : ""
                busy: playing.busy
                onClicked: root.play()
            }
            Item { width: 6; height: 1 }
            Btn {
                objectName: "headerMark"
                anchors.verticalCenter: parent.verticalCenter
                visible: root.loaded && !root.isSeries && root.title.watchKnown === true
                onArt: true; icon: "check"
                text: root.title !== null ? root.title.markWords : ""
                sizeFor: "Mark as not watched"
                busy: marking.busy
                onClicked: root.sendMark(root.title.watched === true ? "unwatched" : "watched", false)
            }
            Btn {
                objectName: "headerSeasonMark"
                anchors.verticalCenter: parent.verticalCenter
                visible: root.seasonShown
                onArt: true; icon: "check"
                text: root.season !== null && root.season.seasonBusy
                      ? "Marking " + root.season.seasonStep + " of " + root.season.seasonTotal
                      : root.seasonWantsWatched ? "Mark season as watched…" : "Mark season as not watched…"
                sizeFor: "Mark season as not watched…"
                busy: root.season !== null && root.season.seasonBusy === true
                done: root.season !== null && root.season.seasonDone === true
                enabled: busy || root.seasonCount > 0
                onClicked: root.askSeason(false)
            }
            Btn {
                objectName: "headerGetMissing"
                anchors.verticalCenter: parent.verticalCenter
                visible: root.isSeries && root.season !== null && root.season.gettableCount > 0
                // not while another season's rows are still on screen: the count is theirs
                enabled: root.season !== null && root.season.showsChosen === true
                onArt: true; icon: "download"
                text: "Get missing episodes"
                onClicked: root.getMissing()
            }
            MoreMenu {
                id: more
                objectName: "headerMore"
                anchors.verticalCenter: parent.verticalCenter
                visible: root.loaded && root.menuItems.length > 0
                variant: "onArt"; size: 32; iconSize: 17; color: Tokens.text
                label: "More for " + root.name
                items: root.menuItems
                onPicked: function(id) { root.pick(id) }
            }
        }
    }

    // What went wrong with a press, under the row of buttons. Kept out of the block above so
    // that a problem appearing does not move the buttons.
    Column {
        id: problems
        objectName: "headerProblems"
        // From the words, not from the lines' visibility: a line inside a hidden column reads as hidden.
        readonly property bool shown: !root.failed && (playProblem.words !== "" || markProblem.words !== ""
                                                     || watchProblem.words !== "" || allowProblem.words !== ""
                                                     || seasonProblem.words !== "")
        visible: shown
        x: root.textX
        y: facts.y + facts.height + 10
        width: Math.min(560, facts.width)
        spacing: 6
        ProblemLine { id: playProblem; objectName: "headerPlayProblem"; words: playing.error }
        ProblemLine { id: markProblem; objectName: "headerMarkProblem"; words: marking.error }
        // A film whose watched state could not be read: the mark stays hidden until it is.
        ProblemLine {
            id: watchProblem
            objectName: "headerWatchProblem"
            readonly property string why: root.title !== null ? Plain.reason(root.title.watchFailure) : ""
            words: root.loaded && !root.isSeries && root.title.watchFailed === true && root.title.watchKnown !== true
                   ? "Could not find out whether you have watched this." + (why !== "" ? " " + why : "") : ""
            retryable: true
            againWords: "Try again"
            againBusy: root.title !== null && root.title.watchTicket !== 0
            onRetry: if (root.title !== null) root.title.loadWatch()
        }
        ProblemLine { id: allowProblem; objectName: "headerAllowProblem"; words: allowing.error }
        ProblemLine {
            id: seasonProblem
            objectName: "headerSeasonProblem"
            words: root.season !== null && root.isSeries ? String(root.season.seasonProblem || "") : ""
            retryable: true
            onRetry: root.askSeason(true)
        }
    }

    // A line is built only while it has words, and its button only when it offers to try again:
    // on a good day none of them shows.
    component ProblemLine: Item {
        id: line
        property string words: ""
        property bool retryable: false
        property string againWords: "Try again…"   // "…" when trying again asks first
        property bool againBusy: false
        signal retry()
        visible: words !== ""
        width: parent ? parent.width : 0
        height: visible && said.item !== null ? said.item.implicitHeight : 0
        Loader {
            id: said
            active: line.words !== ""
            width: parent.width
            sourceComponent: Item {
                implicitHeight: Math.max(wordsText.implicitHeight, again.active ? again.height : 0)
                Icon { x: 0; y: line.retryable ? 8 : 2; name: "warning"; size: 15; color: Tokens.redText; strokeWidth: 2.0 }
                Txt {
                    id: wordsText
                    objectName: line.objectName + "Words"
                    x: 24; y: line.retryable ? 6 : 0
                    width: parent.width - 24 - (again.active ? again.width + 12 : 0)
                    text: line.words
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                    font.pixelSize: Tokens.fsControl; color: Tokens.text
                }
                Loader {
                    id: again
                    active: line.retryable
                    visible: active
                    anchors.right: parent.right
                    sourceComponent: Btn {
                        objectName: line.objectName + "Again"
                        onArt: true
                        text: line.againWords
                        busy: line.againBusy
                        onClicked: line.retry()
                    }
                }
            }
        }
    }
}
