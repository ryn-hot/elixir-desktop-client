import QtQuick
import ".."

// The sheet "Get episodes" on a title's page: how much of the season shown to ask for, the
// episodes that can be asked for with why, what downloads them, and the summary, in the words of
// the GetStore it holds. It keeps the face of the classic dialog it replaces, so the page hands
// in the same things (mediaId, details, kind, seasons, seasonId, seasonNumber, episodes), opens
// it the same way (openForEpisode, openForSeason) and hears the same signals (requested,
// finished). The page also hands in `active`, its own in-sight flag.
//
// Everything shown is the store's: the choices, the ticks, the run, the dub and the add-on that
// downloads. A press only asks the store to change them; this sheet holds none of them.
//
// What can download is asked for once each time it opens; until it is in, the sheet says it is
// loading and the blue button waits. The request is one press in the blue button's own Ask:
// busy on that button, the choices and ticks greyed (once, as in "Add <title>"), and the sheet
// cannot be closed while it is out. A failure is said under the summary and the button offers
// "Try again", which sends the same again and is safe on the server. So is an answer that
// refused every episode asked for (the store's refusedWords); its "Try again" is a fresh press,
// as nothing failed for the Ask. When it worked the sheet closes and the page is told. The
// summary and the failure stay in sight between the choices and the buttons, however short the
// window. Return in a field of the run sends, when the button could. A field of the run is
// marked as not an episode only once the keyboard has left it or Return was pressed in it: on the
// way to S2E8, "S2" is not yet wrong, and the sheet keeps its height while the person types.
Sheet {
    id: root
    objectName: "getEpisodesSheet"

    // ---- what the page hands in, as it did to the classic dialog ----
    property bool active: false             // the page is in sight
    property string mediaId: ""
    property var details: null
    property string kind: ""
    property var seasons: []
    property string seasonId: ""
    property int seasonNumber: 0
    property var episodes: []
    property int askLimit: 60000            // how long the press is waited for
    property int loadLimit: 60000           // how long what can download is waited for

    readonly property alias store: store
    readonly property alias sending: sending
    // requested(episodeIds): the episodes the press that just went out asks for.
    signal requested(var episodeIds)
    // finished(ok, words): how the press went, in words; not said for a press a sign-out cut off.
    signal finished(bool ok, string words)
    // "Open Add-ons" was pressed: the sheet has closed itself, and the page opens Add-ons.
    signal addOnsWanted()

    readonly property string stage: store.sourcesState
    readonly property bool ready: stage === "ready"
    readonly property bool working: sending.busy
    readonly property bool hasChoices: store.choices.count > 0
    readonly property real faded: working ? 0.45 : 1
    // The failure, split into the app's words and the reason, as drawn: the press's own, or the
    // server's refusal of every episode it asked for.
    readonly property string failText: sending.error !== "" ? sending.error : sending.busy ? "" : store.refusedWords
    readonly property string failHead: failText.indexOf(store.failWords) === 0 ? store.failWords : failText
    readonly property string failReason: failHead === failText ? "" : failText.slice(failHead.length).trim()
    // Words the store has no name for.
    readonly property string tryAgainWords: "Try again"
    readonly property string notEpisodeWords: "Not an episode"
    // What can still become an episode of the season as the store reads one: 8, E8, S2E8. A key
    // that cannot is not taken.
    readonly property var runPattern: /^\s*(S\d{0,3}\s*(E\d{0,4})?|E?\d{0,4})\s*$/i
    // Return was pressed in that field of the run since it was last typed in.
    property bool fromReturned: false
    property bool toReturned: false

    title: store.titleWords
    subtitle: store.subtitleWords
    busy: sending.busy
    width: 600

    function openForEpisode(episode) {
        var ok = store.openForEpisode(episode)
        show()
        return ok
    }
    function openForSeason() {
        var ok = store.openForSeason()
        show()
        return ok
    }
    // A new opening forgets an old failure, unless a press is still out.
    function show() {
        if (!sending.busy) {
            sending.clear()
        }
        if (!opened) {
            open()
        }
    }
    function send() {
        if (sending.busy || !store.canSend) {
            return false
        }
        if (sending.error !== "" && sending.offersRetry) {
            return sending.retry()
        }
        return sending.run(function() { store.send() })
    }
    // A field of the run was typed in: the store is told when it could read what is there, and
    // the field shows what the store holds, so a key it could not read is taken back.
    function typedRun(field, value, first) {
        if (runPattern.test(value)) {
            if (first) {
                store.setRun(value, store.rangeTo)
            } else {
                store.setRun(store.rangeFrom, value)
            }
        }
        field.text = Qt.binding(function() { return first ? store.rangeFrom : store.rangeTo })
        if (first) {
            fromReturned = false
        } else {
            toReturned = false
        }
    }
    function takeKeyboard() {
        if (ready && hasChoices) {
            choices.forceActiveFocus()
        } else {
            cancelButton.quiet = true
            cancelButton.forceActiveFocus()
        }
    }
    // "Could not check what can download episodes. The server did not answer.", in two.
    function headOf(words) {
        var at = words.indexOf(". ")
        return at < 0 ? words : words.slice(0, at + 1)
    }
    function reasonOf(words) {
        var at = words.indexOf(". ")
        return at < 0 ? "" : words.slice(at + 2)
    }

    onOpened: takeKeyboard()

    GetStore {
        id: store
        active: root.active
        mediaId: root.mediaId
        details: root.details
        kind: root.kind
        seasons: root.seasons
        seasonId: root.seasonId
        seasonNumber: root.seasonNumber
        episodes: root.episodes
        loadLimit: root.loadLimit
        onRequested: function(episodeIds) { root.requested(episodeIds) }
        onFinished: function(ok, words) {
            root.finished(ok, words)
            if (ok) {
                root.close()
            }
        }
        // Another choice after a failure: the button is named for the deed again.
        onScopeChanged: if (!sending.busy) sending.clear()
        onSummaryWordsChanged: if (!sending.busy) sending.clear()
        onButtonWordsChanged: if (!sending.busy) sending.clear()
        onPreferDubChanged: if (!sending.busy) sending.clear()
        onSourceIdChanged: if (!sending.busy) sending.clear()
        // Read from the store itself: the sheet's own flags may not have followed yet.
        onSourcesStateChanged: {
            if (root.opened && store.sourcesState === "ready" && store.choices.count > 0 && cancelButton.activeFocus) {
                choices.forceActiveFocus()
            }
        }
    }
    Ask {
        id: sending
        failWords: store.failWords
        limit: root.askLimit
        onFinished: function(ok, result) { store.answered(ok, result) }
    }
    // Signing out or another server: what the sheet shows was the last person's.
    Connections {
        target: apiClient
        function onAuthTokenChanged() {
            if (String(apiClient.authToken || "") === "") root.close()
        }
        function onBaseUrlChanged() { root.close() }
    }

    Item { width: 1; height: 4 }

    // ── Why the episode it was opened from is not offered ────────────────
    Row {
        objectName: "getNote"
        visible: root.ready && store.noteWords !== ""
        width: root.innerWidth; spacing: 8
        Icon { name: "info"; size: 14; strokeWidth: 2.0; color: Tokens.text3; y: 1 }
        Txt {
            objectName: "getNoteWords"
            width: parent.width - 22
            text: store.noteWords
            font.pixelSize: Tokens.fsControl; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
    }
    Item { visible: root.ready && store.noteWords !== ""; width: 1; height: 14 }

    // ── Loading what can download ─────────────────────────────────────────
    Item {
        objectName: "getLoading"
        visible: root.stage === "loading"
        width: root.innerWidth; height: 96
        Rectangle { anchors.fill: parent; radius: Tokens.rGroup; color: Tokens.group; border.width: 1; border.color: Tokens.groupBorder }
        Row {
            anchors.centerIn: parent; spacing: 10
            Spinner { size: 16; color: Tokens.text2; running: parent.visible; anchors.verticalCenter: parent.verticalCenter }
            Txt {
                objectName: "getLoadingWords"
                anchors.verticalCenter: parent.verticalCenter
                text: store.loadingWords
                font.pixelSize: Tokens.fsControl; color: Tokens.text2; elide: Text.ElideNone
            }
        }
    }

    // ── Could not check what can download ────────────────────────────────
    Item {
        objectName: "getLoadFailed"
        visible: root.stage === "failed"
        width: root.innerWidth; height: failedColumn.implicitHeight + 36
        Rectangle { anchors.fill: parent; radius: Tokens.rGroup; color: Tokens.group; border.width: 1; border.color: Tokens.groupBorder }
        Column {
            id: failedColumn
            anchors.centerIn: parent; spacing: 4
            width: parent.width - 40
            Txt {
                objectName: "getLoadFailedWords"
                width: parent.width; horizontalAlignment: Text.AlignHCenter
                text: root.headOf(store.sourcesFailedWords)
                font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.redText
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Txt {
                objectName: "getLoadReason"
                visible: text !== ""
                width: parent.width; horizontalAlignment: Text.AlignHCenter
                text: root.reasonOf(store.sourcesFailedWords)
                font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Item { width: 1; height: 6 }
            Item {
                width: parent.width; height: 26
                Btn {
                    objectName: "getLoadRetry"
                    anchors.horizontalCenter: parent.horizontalCenter
                    size: "small"; icon: "refresh"
                    text: root.tryAgainWords
                    onClicked: store.loadSources()
                }
            }
        }
    }

    // ── Nothing can download episodes yet ────────────────────────────────
    Item {
        objectName: "getNone"
        visible: root.stage === "none"
        width: root.innerWidth; height: noneColumn.implicitHeight + 40
        Rectangle {
            anchors.fill: parent; radius: Tokens.rGroup
            color: Qt.rgba(1.0, 0.62, 0.04, 0.10); border.width: 1; border.color: Qt.rgba(1.0, 0.62, 0.04, 0.30)
        }
        Column {
            id: noneColumn
            anchors.centerIn: parent; spacing: 12
            width: parent.width - 40
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                Icon { name: "warning"; size: 14; strokeWidth: 2.2; color: "#FFB340"; anchors.verticalCenter: parent.verticalCenter }
                Txt {
                    objectName: "getNoneWords"
                    width: Math.min(implicitWidth, noneColumn.width - 22)
                    anchors.verticalCenter: parent.verticalCenter
                    text: store.noneWords
                    font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: "#FFB340"
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
            }
            Item {
                width: parent.width; height: 26
                Btn {
                    objectName: "getNoneAction"
                    anchors.horizontalCenter: parent.horizontalCenter
                    size: "small"
                    text: store.noneActionWords
                    onClicked: {
                        root.close()
                        root.addOnsWanted()
                    }
                }
            }
        }
    }

    // ── How much ──────────────────────────────────────────────────────────
    Txt {
        objectName: "getHowMuch"
        visible: root.ready && root.hasChoices
        text: store.howMuchWords; font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
    }
    Item { visible: root.ready && root.hasChoices; width: 1; height: 6 }
    ChoiceList {
        id: choices
        objectName: "getChoices"
        visible: root.ready && root.hasChoices
        width: root.innerWidth
        label: store.howMuchWords
        options: store.choices
        chosen: store.scope
        busy: root.working
        opacity: root.faded
        onAsked: function(id) { store.choose(id) }
    }

    // ── The episodes, with the small picks for "Some episodes" ───────────
    Item { visible: episodesHead.visible; width: 1; height: 14 }
    Item {
        id: episodesHead
        visible: root.ready && store.showRows && store.rows.count > 0
        width: root.innerWidth; height: 26
        opacity: root.faded
        Txt {
            objectName: "getEpisodesLabel"
            anchors.verticalCenter: parent.verticalCenter
            text: store.episodesWords; font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
        }
        Row {
            objectName: "getPicks"
            visible: store.scope === "selected_targets"
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 4
            Repeater {
                model: store.picks
                Btn {
                    objectName: "getPick"
                    required property var modelData
                    readonly property string pickId: String(modelData.id)
                    anchors.verticalCenter: parent.verticalCenter
                    size: "small"; variant: "quiet"
                    enabled: !root.working
                    text: String(modelData.text)
                    onClicked: store.pick(pickId)
                }
            }
            Item { width: 8; height: 1 }
            Txt {
                objectName: "getTicked"
                anchors.verticalCenter: parent.verticalCenter
                text: store.tickedWords
                font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.text2; elide: Text.ElideNone
            }
        }
    }
    Item { visible: ticks.visible; width: 1; height: 6 }
    EpisodeTicks {
        id: ticks
        objectName: "getEpisodes"
        visible: episodesHead.visible
        width: root.innerWidth
        label: store.episodesWords
        model: store.rows
        keyRole: "id"
        asideRole: "whyWords"
        busy: root.working
        opacity: root.faded
        onAsked: function(key, wanted) { store.setTicked(key, wanted) }
    }

    // ── A run of episodes ─────────────────────────────────────────────────
    Item { visible: runRow.visible; width: 1; height: 14 }
    Row {
        id: runRow
        visible: root.ready && store.scope === "range"
        spacing: 12
        opacity: root.faded
        Field {
            id: runFrom
            objectName: "getRunFrom"
            width: 96
            label: "From"
            text: store.rangeFrom
            error: store.runFromBad && (!focused || root.fromReturned) ? root.notEpisodeWords : ""
            enabled: !root.working
            onEdited: function(text) { root.typedRun(runFrom, text, true) }
            onAccepted: {
                root.fromReturned = true
                root.send()
            }
        }
        Field {
            id: runTo
            objectName: "getRunTo"
            width: 96
            label: "To"
            text: store.rangeTo
            error: store.runToBad && (!focused || root.toReturned) ? root.notEpisodeWords : ""
            enabled: !root.working
            onEdited: function(text) { root.typedRun(runTo, text, false) }
            onAccepted: {
                root.toReturned = true
                root.send()
            }
        }
        Txt {
            objectName: "getRunHint"
            y: 22 + 8
            text: store.runHintWords
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2; elide: Text.ElideNone
        }
    }
    Item { visible: runWords.visible; width: 1; height: 8 }
    Txt {
        id: runWords
        objectName: "getRunWords"
        visible: runRow.visible && text !== ""
        width: root.innerWidth
        text: store.runWords
        font.pixelSize: Tokens.fsSmall; color: Tokens.text2
        wrapMode: Text.WordWrap; elide: Text.ElideNone
    }

    // ── Anime: the dub ────────────────────────────────────────────────────
    Item { visible: dub.visible; width: 1; height: 16 }
    Check {
        id: dub
        objectName: "getDub"
        visible: root.ready && store.showDub && root.hasChoices
        text: store.dubWords
        checked: store.preferDub
        busy: root.working
        opacity: root.faded
        onAsked: function(wanted) { store.setPreferDub(wanted) }
    }

    // ── Downloads through, only when there is more than one; with one, its name, quietly ──
    Item { visible: sourceRow.visible; width: 1; height: 14 }
    Row {
        id: sourceRow
        visible: root.ready && store.showSourceChoice && root.hasChoices
        spacing: 12
        opacity: root.faded
        Txt {
            objectName: "getSourceLabel"
            anchors.verticalCenter: parent.verticalCenter
            text: store.sourceLabelWords
            font.pixelSize: Tokens.fsControl; color: Tokens.text2; elide: Text.ElideNone
        }
        Select {
            objectName: "getSource"
            anchors.verticalCenter: parent.verticalCenter
            width: 210
            label: store.sourceLabelWords
            options: store.sourceChoices.map(function(one) { return { value: one.id, label: one.text } })
            value: store.sourceId
            busy: root.working
            onPicked: function(value) { store.chooseSource(value) }
        }
    }
    Item { visible: singleSource.visible; width: 1; height: 14 }
    Txt {
        id: singleSource
        objectName: "getSingleSource"
        visible: root.ready && root.hasChoices && text !== ""
        width: root.innerWidth
        text: store.singleSourceWords
        font.pixelSize: Tokens.fsControl; color: Tokens.text2
        wrapMode: Text.WordWrap; elide: Text.ElideNone
    }
    Item { width: 1; height: 12 }

    // ── The summary, always what will be asked for, and why it did not work: between the choices and the buttons, never scrolled away ──
    summary: [
        Item { visible: root.ready && root.hasChoices; width: 1; height: 16 },
        Rectangle { visible: root.ready && root.hasChoices; width: root.innerWidth; height: 1; color: Tokens.hairline },
        Item { visible: root.ready && root.hasChoices; width: 1; height: 14 },
        Row {
            visible: root.ready && root.hasChoices
            width: root.innerWidth; spacing: 8
            Icon {
                objectName: "getSummaryIcon"
                name: summaryText.warn ? "warning" : "info"; size: 14; strokeWidth: summaryText.warn ? 2.2 : 2.0
                color: summaryText.warn ? "#FFB340" : Tokens.text3; y: 1
            }
            Txt {
                id: summaryText
                objectName: "getSummary"
                // Orange when it is the reason the button is off.
                readonly property bool warn: store.summaryTone === "attention"
                width: parent.width - 22
                text: store.summaryWords
                font.pixelSize: Tokens.fsControl; font.weight: warn ? Font.Medium : Font.Normal
                color: warn ? "#FFB340" : Tokens.text
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
        },

        // ── It did not work: under the summary, the reason in quieter words ──
        Item { visible: failure.visible; width: 1; height: 10 },
        Row {
            id: failure
            objectName: "getFailure"
            visible: root.ready && root.failText !== "" && !sending.busy
            width: root.innerWidth; spacing: 8
            Icon { name: "warning"; size: 14; strokeWidth: 2.2; color: Tokens.redText; y: 1 }
            Txt {
                id: failWords
                objectName: "getFailureWords"
                width: Math.min(implicitWidth, failure.width - 22)
                text: root.failHead
                font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.redText
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Txt {
                objectName: "getFailureReason"
                visible: text !== ""
                width: Math.max(0, failure.width - 22 - failWords.width - 8)
                text: root.failReason
                font.pixelSize: Tokens.fsControl; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
        },
        Item { visible: root.ready && root.hasChoices; width: 1; height: 12 }
    ]

    footer: [
        Btn {
            id: cancelButton
            objectName: "getCancel"
            // The sheet gives it the keyboard as it opens with nothing to choose, only so that
            // Escape and Tab work: no ring then, until a key is used on it or it is left and
            // the keyboard comes back.
            property bool quiet: false
            width: 120
            text: "Cancel"
            enabled: !sending.busy
            focused: activeFocus && !quiet
            onActiveFocusChanged: if (!activeFocus) quiet = false
            Keys.onPressed: function(event) {
                quiet = false
                event.accepted = false
            }
            onClicked: root.close()
        },
        Btn {
            objectName: "getConfirm"
            readonly property bool again: root.failText !== "" && !sending.busy
            visible: root.stage === "loading" || root.ready
            width: Math.max(150, implicitWidth)
            variant: "primary"
            text: again ? root.tryAgainWords : store.buttonWords
            icon: again ? "refresh" : ""
            busy: sending.busy
            enabled: root.ready && store.canSend
            Accessible.description: root.title
            onClicked: root.send()
        }
    ]
}
