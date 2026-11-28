import QtQuick
import ".."

// The sheet "Add <title>": how much of a show to add, in the words of a ScopeStore that the
// page hands in. It is shown while the store is open and closes through the store, so Cancel,
// Escape and the x all leave the person's choices with the store for the next time.
//
// Everything shown is the store's: the choices, the season, the ticks, the run, the dub and the
// add-on that downloads. A press only asks the store to change them; this sheet holds none.
//
// The add is one request in the blue button's own Ask: busy on that button, the choices and
// ticks greyed (once), and the sheet cannot be closed while it is out. A failure is said under
// the summary and the button offers "Try again", which is safe: the server takes the same scope
// sent twice as one request. When it worked, the store closes the sheet and tells the page. The
// summary and the failure stay in sight between the choices and the buttons, however short the
// window. Return in a field of the run sends, when the button could.
//
// One list at a time: while the store has one out (`reloading`), "Try again" and "Downloads
// through" show that they are busy and take no press. "Open Settings" and "Open Add-ons" still
// work then: closing the sheet lets the list go.
//
// A field of the run is marked as not an episode only once the keyboard has left it or Return
// was pressed in it: on the way to S2E8, "S2" is not yet wrong, and the sheet keeps its height
// while the person types.
//
// The two reasons it cannot be added that the page must act on (Settings, Add-ons) are handed
// to the page as signals, after the sheet has closed.
Sheet {
    id: root
    objectName: "addSheet"
    property Item store: null               // the ScopeStore
    property int askLimit: 60000            // how long the add is waited for
    readonly property alias adding: adding
    signal settingsWanted()
    signal addOnsWanted()

    readonly property string phase: store !== null ? store.phase : "closed"
    readonly property bool ready: phase === "ready"
    readonly property bool working: adding.busy
    readonly property string how: store !== null ? store.how : ""
    // A part shown with the list is dimmed while a newer list is on its way or the add is out.
    // The parts do not dim themselves, so this is the only dimming.
    readonly property real faded: working ? 0.45 : store !== null && store.reloading ? 0.55 : 1
    readonly property bool listOut: store !== null && store.reloading
    // Words the store has no name for.
    readonly property string filterWords: "Filter episodes"
    readonly property string clearAllWords: "Clear all"
    readonly property string notEpisodeWords: "Not an episode"
    // What can still become an episode as the store reads one: 8, E8, S2E8, A13. A key that
    // cannot is not taken.
    readonly property var runPattern: /^\s*(S\d{0,4}(E\d{0,5})?|A\d{0,6}|E?\d{0,6})\s*$/i
    // That field of the run is being typed in: typed since it last took the keyboard, or since
    // Return. Until then a mark it has stays, so it neither goes nor shrinks the field on a click;
    // while it is typed in, half of an episode is not called wrong, and neither is the summary.
    property bool fromTyping: false
    property bool toTyping: false
    readonly property bool fromHalf: store !== null && store.runFromBad && fromTyping
    readonly property bool toHalf: store !== null && store.runToBad && toTyping
    // The summary is the reason the button is off only once each field it may be about is
    // marked: not while every field that cannot be read is still being typed in.
    readonly property bool summaryWarns: store !== null && store.summaryOff
        && !((fromHalf || toHalf) && (!store.runFromBad || fromHalf) && (!store.runToBad || toHalf))
    // The failure, split into the app's words and the reason, as drawn.
    readonly property string failText: adding.error
    readonly property string failHead: store !== null && failText.indexOf(store.addFailWords) === 0 ? store.addFailWords : failText
    readonly property string failReason: failHead === failText ? "" : failText.slice(failHead.length).trim()

    title: store !== null ? store.heading : ""
    subtitle: store !== null ? store.subWords : ""
    busy: adding.busy
    width: 600

    // The sheet follows the store: it is shown while the store is open.
    function follow() {
        if (store !== null && store.opened) {
            if (!opened) {
                if (!adding.busy) {
                    adding.clear()
                }
                open()
            }
        } else if (opened || visible) {
            close()
        }
    }
    function send() {
        var keeper = store
        if (keeper === null || adding.busy || !keeper.canAdd) {
            return false
        }
        if (adding.error !== "" && adding.offersRetry) {
            return adding.retry()
        }
        return adding.run(function() { keeper.add() })
    }
    function blockerPressed() {
        var keeper = store
        if (keeper === null) {
            return
        }
        var action = keeper.blockerAction
        if (action === "retry") {
            if (!keeper.reloading) {
                keeper.reload()
            }
            return
        }
        keeper.close()
        if (action === "settings") {
            settingsWanted()
        } else if (action === "addons") {
            addOnsWanted()
        }
    }
    // A field of the run was typed in: the store is told when it could read what is there, and
    // the field shows what the store holds, so a key it could not read is taken back.
    function typedRun(field, value, first) {
        var keeper = store
        if (keeper === null) {
            return
        }
        if (runPattern.test(value)) {
            if (first) {
                keeper.setRunFrom(value)
            } else {
                keeper.setRunTo(value)
            }
        }
        field.text = Qt.binding(function() { return first ? keeper.runFrom : keeper.runTo })
        if (first) {
            fromTyping = true
        } else {
            toTyping = true
        }
    }
    // The filter was typed in or emptied by its x. The x writes the field's text itself, which
    // would cut the field loose from the store; so the field is tied to the store again.
    function typedFilter(value) {
        var keeper = store
        if (keeper === null) {
            return
        }
        keeper.setFilter(value)
        filter.text = Qt.binding(function() { return keeper.filterText })
    }
    function takeKeyboard() {
        if (ready) {
            choices.forceActiveFocus()
        } else {
            cancelButton.forceActiveFocus()
        }
    }

    Component.onCompleted: follow()
    onStoreChanged: follow()
    onOpened: takeKeyboard()
    // Escape and the x close the popup; the store is told, so its choices are kept.
    onClosed: if (store !== null && store.opened && !adding.busy) store.close()

    Connections {
        target: root.store
        function onOpenedChanged() { root.follow() }
        function onPhaseChanged() {
            if (root.opened && root.ready && cancelButton.activeFocus) {
                choices.forceActiveFocus()
            }
        }
        // Another choice after a failure: the button is named for the deed again.
        function onSummaryWordsChanged() { if (!adding.busy) adding.clear() }
        function onButtonWordsChanged() { if (!adding.busy) adding.clear() }
        function onDubChanged() { if (!adding.busy) adding.clear() }
        function onSourceIdChanged() { if (!adding.busy) adding.clear() }
    }

    Ask {
        id: adding
        failWords: root.store !== null ? root.store.addFailWords : "Could not add them."
        limit: root.askLimit
        onFinished: function(ok, result) { if (root.store !== null) root.store.addEnded(ok, result) }
    }

    Item { width: 1; height: 4 }

    // ── Loading ───────────────────────────────────────────────────────────
    Item {
        objectName: "addLoading"
        visible: root.phase === "loading"
        width: root.innerWidth; height: 96
        Rectangle { anchors.fill: parent; radius: Tokens.rGroup; color: Tokens.group; border.width: 1; border.color: Tokens.groupBorder }
        Row {
            anchors.centerIn: parent; spacing: 10
            Spinner { size: 16; color: Tokens.text2; running: parent.visible; anchors.verticalCenter: parent.verticalCenter }
            Txt {
                objectName: "addLoadingWords"
                anchors.verticalCenter: parent.verticalCenter
                text: root.store !== null ? root.store.loadingWords : ""
                font.pixelSize: Tokens.fsControl; color: Tokens.text2; elide: Text.ElideNone
            }
        }
    }

    // ── Could not load ────────────────────────────────────────────────────
    Item {
        objectName: "addLoadFailed"
        visible: root.phase === "failed"
        width: root.innerWidth; height: failedColumn.implicitHeight + 36
        Rectangle { anchors.fill: parent; radius: Tokens.rGroup; color: Tokens.group; border.width: 1; border.color: Tokens.groupBorder }
        Column {
            id: failedColumn
            anchors.centerIn: parent; spacing: 4
            width: parent.width - 40
            Txt {
                objectName: "addLoadFailedWords"
                width: parent.width; horizontalAlignment: Text.AlignHCenter
                text: root.store !== null ? root.store.loadFailedWords : ""
                font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.redText
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Txt {
                objectName: "addLoadReason"
                visible: text !== ""
                width: parent.width; horizontalAlignment: Text.AlignHCenter
                text: root.store !== null ? root.store.loadReason : ""
                font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Item { width: 1; height: 6 }
            Item {
                width: parent.width; height: 26
                Btn {
                    objectName: "addLoadRetry"
                    anchors.horizontalCenter: parent.horizontalCenter
                    size: "small"; icon: "refresh"
                    text: root.store !== null ? root.store.tryAgainWords : "Try again"
                    busy: root.listOut
                    onClicked: if (root.store !== null) root.store.reload()
                }
            }
        }
    }

    // ── It cannot be added: the reason in plain words, and the way to fix it ──
    Item {
        objectName: "addBlocked"
        visible: root.phase === "blocked"
        width: root.innerWidth; height: blockedColumn.implicitHeight + 40
        Rectangle {
            anchors.fill: parent; radius: Tokens.rGroup
            color: Qt.rgba(1.0, 0.62, 0.04, 0.10); border.width: 1; border.color: Qt.rgba(1.0, 0.62, 0.04, 0.30)
        }
        Column {
            id: blockedColumn
            anchors.centerIn: parent; spacing: 12
            width: parent.width - 40
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                Icon { name: "warning"; size: 14; strokeWidth: 2.2; color: "#FFB340"; anchors.verticalCenter: parent.verticalCenter }
                Txt {
                    objectName: "addBlockedWords"
                    width: Math.min(implicitWidth, blockedColumn.width - 22)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.store !== null ? root.store.blockerWords : ""
                    font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: "#FFB340"
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
            }
            // Any further reason, said once each, more quietly.
            Repeater {
                model: root.store !== null ? root.store.blockers.slice(1) : []
                Txt {
                    objectName: "addBlockedMore"
                    required property var modelData
                    width: blockedColumn.width; horizontalAlignment: Text.AlignHCenter
                    text: String(modelData.words || "")
                    font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
            }
            Item {
                visible: root.store !== null && root.store.blockerActionWords !== ""
                width: parent.width; height: 26
                Btn {
                    objectName: "addBlockedAction"
                    anchors.horizontalCenter: parent.horizontalCenter
                    size: "small"
                    icon: root.store !== null && root.store.blockerAction === "retry" ? "refresh" : ""
                    text: root.store !== null ? root.store.blockerActionWords : ""
                    busy: root.listOut && root.store.blockerAction === "retry"
                    onClicked: root.blockerPressed()
                }
            }
        }
    }

    // ── Nothing to add ────────────────────────────────────────────────────
    Item {
        visible: root.phase === "empty"
        width: root.innerWidth; height: 96
        Rectangle { anchors.fill: parent; radius: Tokens.rGroup; color: Tokens.group; border.width: 1; border.color: Tokens.groupBorder }
        Txt {
            objectName: "addEmpty"
            anchors.centerIn: parent; width: parent.width - 40; horizontalAlignment: Text.AlignHCenter
            text: root.store !== null ? root.store.emptyWords : ""
            font.pixelSize: Tokens.fsControl; color: Tokens.text2; wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
    }

    // ── How much ──────────────────────────────────────────────────────────
    Txt {
        objectName: "addHowMuch"
        visible: root.ready
        text: "How much"; font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
    }
    Item { visible: root.ready; width: 1; height: 6 }
    ChoiceList {
        id: choices
        objectName: "addChoices"
        visible: root.ready
        width: root.innerWidth
        label: "How much"
        options: root.store !== null ? root.store.choices : []
        chosen: root.how
        busy: root.working
        opacity: root.faded
        onAsked: function(id) { if (root.store !== null) root.store.choose(id) }
    }

    // ── The season, with the quick picks and the count for "Some episodes" ──
    Item { visible: seasonRow.visible; width: 1; height: 12 }
    Item {
        id: seasonRow
        // The quick picks share the season's line while both fit, else they take their own.
        readonly property bool oneLine: !seasonPick.visible || !quickPicks.visible
                                        || seasonPick.width + 16 + quickPicks.width <= width
        visible: root.ready && (root.store.showSeasons || root.how === "some")
        width: root.innerWidth
        height: oneLine ? 32 : 32 + 8 + quickPicks.height
        opacity: root.faded
        Segmented {
            id: seasonPick
            objectName: "addSeasons"
            visible: root.store !== null && root.store.showSeasons
            label: "Season"
            busy: root.working
            options: root.store !== null ? root.store.seasons.map(function(one) { return one.text }) : []
            index: {
                var list = root.store !== null ? root.store.seasons : []
                for (var i = 0; i < list.length; ++i) {
                    if (list[i].number === root.store.season) return i
                }
                return -1
            }
            onPicked: function(i) {
                if (root.store !== null && i >= 0 && i < root.store.seasons.length) root.store.chooseSeason(root.store.seasons[i].number)
            }
        }
        Row {
            id: quickPicks
            objectName: "addQuickPicks"
            visible: root.how === "some"
            anchors.right: parent.right; spacing: 4
            y: seasonRow.oneLine ? Math.round((32 - height) / 2) : 32 + 8
            Btn {
                objectName: "addAllInSeason"
                visible: text !== ""
                anchors.verticalCenter: parent.verticalCenter
                size: "small"; variant: "quiet"
                enabled: !root.working
                text: root.store !== null ? root.store.allInSeasonWords : ""
                onClicked: if (root.store !== null) root.store.tickAllInSeason()
            }
            Btn {
                objectName: "addNone"
                anchors.verticalCenter: parent.verticalCenter
                size: "small"; variant: "quiet"
                enabled: !root.working
                text: root.store !== null ? root.store.noneWords : "None"
                onClicked: if (root.store !== null) root.store.tickNone()
            }
            // Ticks lie in other seasons too: one press takes them all off.
            Btn {
                objectName: "addClearAll"
                visible: root.store !== null && root.store.clearAllShown
                anchors.verticalCenter: parent.verticalCenter
                size: "small"; variant: "quiet"
                enabled: !root.working
                text: root.clearAllWords
                onClicked: if (root.store !== null) root.store.clearAll()
            }
            Item { width: 8; height: 1 }
            Txt {
                objectName: "addTicked"
                anchors.verticalCenter: parent.verticalCenter
                text: root.store !== null ? root.store.tickedWords : ""
                font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.text2; elide: Text.ElideNone
            }
        }
    }

    // ── A long season: a quiet filter above the ticks ────────────────────
    Item { visible: filter.visible; width: 1; height: 10 }
    Field {
        id: filter
        objectName: "addFilter"
        visible: root.ready && root.how === "some" && root.store.filterShown
        width: 240
        icon: "search"
        placeholder: root.filterWords
        name: root.filterWords
        clearable: true
        text: root.store !== null ? root.store.filterText : ""
        enabled: !root.working
        opacity: root.faded
        onEdited: function(text) { root.typedFilter(text) }
    }

    // ── Some episodes: their own window, their own scrollbar ─────────────
    Item { visible: ticks.visible; width: 1; height: 10 }
    EpisodeTicks {
        id: ticks
        objectName: "addEpisodes"
        visible: root.ready && root.how === "some"
        width: root.innerWidth
        model: root.store !== null ? root.store.episodes : []
        busy: root.working
        opacity: root.faded
        onAsked: function(key, wanted) { if (root.store !== null) root.store.setTicked(key, wanted) }
    }
    // A filter that lets no episode through says so where the rows would be.
    Item {
        objectName: "addFilterEmpty"
        property alias text: filterEmptyWords.text
        visible: ticks.visible && text !== ""
        width: root.innerWidth; height: 64
        opacity: root.faded
        Rectangle { anchors.fill: parent; radius: Tokens.rGroup; color: Tokens.group; border.width: 1; border.color: Tokens.groupBorder }
        Txt {
            id: filterEmptyWords
            anchors.centerIn: parent; width: parent.width - 40; horizontalAlignment: Text.AlignHCenter
            text: root.store !== null ? root.store.filterEmptyWords : ""
            font.pixelSize: Tokens.fsControl; color: Tokens.text2; wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
    }

    // ── A run of episodes ─────────────────────────────────────────────────
    Item { visible: runRow.visible; width: 1; height: 14 }
    Row {
        id: runRow
        visible: root.ready && root.how === "run"
        spacing: 12
        opacity: root.faded
        Field {
            id: runFrom
            objectName: "addRunFrom"
            width: 96
            label: root.store !== null ? root.store.fromWords : ""
            text: root.store !== null ? root.store.runFrom : ""
            error: root.store !== null && root.store.runFromBad && !root.fromHalf ? root.notEpisodeWords : ""
            enabled: !root.working
            onFocusedChanged: root.fromTyping = false
            onEdited: function(text) { root.typedRun(runFrom, text, true) }
            onAccepted: {
                root.fromTyping = false
                root.send()
            }
        }
        Field {
            id: runTo
            objectName: "addRunTo"
            width: 96
            label: root.store !== null ? root.store.toWords : ""
            text: root.store !== null ? root.store.runTo : ""
            error: root.store !== null && root.store.runToBad && !root.toHalf ? root.notEpisodeWords : ""
            enabled: !root.working
            onFocusedChanged: root.toTyping = false
            onEdited: function(text) { root.typedRun(runTo, text, false) }
            onAccepted: {
                root.toTyping = false
                root.send()
            }
        }
        Txt {
            objectName: "addRunHint"
            y: 22 + 8
            text: root.store !== null ? root.store.runHintWords : ""
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2; elide: Text.ElideNone
        }
    }

    // ── Anime: the dub ────────────────────────────────────────────────────
    Item { visible: dub.visible; width: 1; height: 16 }
    Check {
        id: dub
        objectName: "addDub"
        visible: root.ready && root.store.showDub
        text: root.store !== null ? root.store.dubWords : ""
        checked: root.store !== null && root.store.dub
        busy: root.working
        opacity: root.working ? 0.45 : 1
        onAsked: function(wanted) { if (root.store !== null) root.store.setDub(wanted) }
    }

    // ── Downloads through, only when there is more than one; also when blocked, so that
    // another add-on can be chosen. With only one, its name, quietly. ──
    Item { visible: sourceRow.visible; width: 1; height: 14 }
    Row {
        id: sourceRow
        visible: (root.ready || root.phase === "blocked") && root.store.showSources
        spacing: 12
        opacity: root.working ? 0.45 : 1
        Txt {
            objectName: "addSourceLabel"
            anchors.verticalCenter: parent.verticalCenter
            text: root.store !== null ? root.store.sourceWords : ""
            font.pixelSize: Tokens.fsControl; color: Tokens.text2; elide: Text.ElideNone
        }
        Select {
            objectName: "addSource"
            anchors.verticalCenter: parent.verticalCenter
            width: 210
            label: root.store !== null ? root.store.sourceWords : ""
            options: root.store !== null ? root.store.sourceChoices.map(function(one) { return { value: one.id, label: one.text } }) : []
            value: root.store !== null ? root.store.sourceId : undefined
            busy: root.working || root.listOut
            onPicked: function(value) { if (root.store !== null) root.store.setSource(value) }
        }
    }
    Item { visible: singleSource.visible; width: 1; height: 14 }
    Txt {
        id: singleSource
        objectName: "addSingleSource"
        visible: root.ready && text !== ""
        width: root.innerWidth
        text: root.store !== null ? root.store.singleSourceWords : ""
        font.pixelSize: Tokens.fsControl; color: Tokens.text2
        wrapMode: Text.WordWrap; elide: Text.ElideNone
    }
    Item { width: 1; height: 12 }

    // ── The summary, always what will be added, and why it did not work: between the choices and the buttons, never scrolled away ──
    summary: [
        Item { visible: root.ready; width: 1; height: 16 },
        Rectangle { visible: root.ready; width: root.innerWidth; height: 1; color: Tokens.hairline },
        Item { visible: root.ready; width: 1; height: 14 },
        // Said once, after a new list dropped ticks.
        Row {
            visible: root.ready && root.store.noticeWords !== ""
            width: root.innerWidth; spacing: 8
            Icon { name: "info"; size: 14; strokeWidth: 2.0; color: Tokens.text3; y: 1 }
            Txt {
                objectName: "addNotice"
                width: parent.width - 22
                text: root.store !== null ? root.store.noticeWords : ""
                font.pixelSize: Tokens.fsControl; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
        },
        Item { visible: root.ready && root.store.noticeWords !== ""; width: 1; height: 8 },
        Row {
            visible: root.ready
            width: root.innerWidth; spacing: 8
            Icon {
                objectName: "addSummaryIcon"
                name: summaryText.warn ? "warning" : "info"; size: 14; strokeWidth: summaryText.warn ? 2.2 : 2.0
                color: summaryText.warn ? "#FFB340" : Tokens.text3; y: 1
            }
            Txt {
                id: summaryText
                objectName: "addSummary"
                // Orange when it is the reason the button is off.
                readonly property bool warn: root.summaryWarns
                width: parent.width - 22
                text: root.store !== null ? root.store.summaryWords : ""
                font.pixelSize: Tokens.fsControl; font.weight: warn ? Font.Medium : Font.Normal
                color: warn ? "#FFB340" : Tokens.text
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
        },

        // ── It did not work: under the summary, the reason in quieter words ──
        Item { visible: failure.visible; width: 1; height: 10 },
        Row {
            id: failure
            objectName: "addFailure"
            visible: root.ready && root.failText !== "" && !adding.busy
            width: root.innerWidth; spacing: 8
            Icon { name: "warning"; size: 14; strokeWidth: 2.2; color: Tokens.redText; y: 1 }
            Txt {
                id: failWords
                objectName: "addFailureWords"
                width: Math.min(implicitWidth, failure.width - 22)
                text: root.failHead
                font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.redText
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Txt {
                objectName: "addFailureReason"
                visible: text !== ""
                width: Math.max(0, failure.width - 22 - failWords.width - 8)
                text: root.failReason
                font.pixelSize: Tokens.fsControl; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
        },
        Item { visible: root.ready; width: 1; height: 12 }
    ]

    footer: [
        Btn {
            id: cancelButton
            objectName: "addCancel"
            width: 120
            text: root.store !== null ? root.store.cancelWords : "Cancel"
            enabled: !adding.busy
            onClicked: if (root.store !== null) root.store.close()
        },
        Btn {
            objectName: "addConfirm"
            readonly property bool again: root.failText !== "" && !adding.busy
            visible: root.phase === "loading" || root.ready
            width: Math.max(150, implicitWidth)
            variant: "primary"
            text: adding.busy ? (root.store !== null ? root.store.addingWords : "Adding")
                : again ? (root.store !== null ? root.store.tryAgainWords : "Try again")
                : root.store !== null ? root.store.buttonWords : "Add"
            icon: again ? "refresh" : ""
            busy: adding.busy
            enabled: root.ready && root.store.canAdd
            Accessible.description: root.title
            onClicked: root.send()
        }
    ]
}
