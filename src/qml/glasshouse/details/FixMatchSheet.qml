import QtQuick
import ".."

// The sheet "Fix match…" on a file of a title's page: the file, what it is matched to now, what
// it could be (each row with the store's mark: "Matched to now" or "Best guess"), one sentence on
// what using a title does, and two buttons named for the deed, in the words of the FixStore it
// holds. It keeps the face of
// the classic dialog it replaces: the page hands in the title (mediaId, kind, and the title's
// name as `mediaTitle`, since a sheet's own `title` is its heading), opens it with
// openForEntry(entry) and hears applied(words). The page also hands in `active`, the title's
// year and its number of files.
//
// The sheet is shown while the store is open and closes through it, so "Leave it", Escape and
// the x leave the person's choice with the store for the next time. Choosing only asks the
// store; nothing is chosen for the person.
//
// "Use this title" ("Keep this title" for the title it is matched to now) is one press in its own
// Ask: busy on that button, the list greyed, and the sheet cannot be closed while it is out. A
// failure is said under the list and the button offers "Try again". When it worked the store
// closes the sheet and tells the page. The list builds only the rows in sight and scrolls in its
// own window; the failure and the sentence on what using a title does stay in sight between it
// and the buttons.
Sheet {
    id: root
    objectName: "fixMatchSheet"

    // ---- what the page hands in ----
    property bool active: false             // the page is in sight
    property string mediaId: ""
    property string kind: ""
    property string mediaTitle: ""
    property int year: 0
    property int fileCount: 0               // 0 when the page does not know
    property int loadLimit: 60000           // how long the detail is waited for
    property int askLimit: 60000            // how long the press is waited for

    readonly property alias store: store
    readonly property alias applying: applying
    // applied(words): a title was used; words is the notice, such as "The Long Tide is now
    // taken to be Lighthouse Road.". The sheet has closed itself by then.
    signal applied(string words)

    readonly property string stage: store.stage
    readonly property bool ready: stage === "ready"
    // The sentence above the buttons: what will happen, or, for a file filed under nothing,
    // that there is nothing here to change (also when nothing else was found for it).
    readonly property bool effectShown: ready || (stage === "empty" && !store.linked)
    readonly property bool working: applying.busy

    title: store.headWords
    subtitle: store.fileWords
    busy: applying.busy
    width: 480

    function openForEntry(entry) {
        if (!applying.busy) {
            applying.clear()
        }
        store.openForEntry(entry)
        follow()
    }
    // The sheet follows the store: it is shown while the store is open.
    function follow() {
        if (store.isOpen) {
            if (!opened) {
                open()
            }
        } else if (opened || visible) {
            close()
        }
    }
    function send() {
        if (applying.busy || !store.canApply) {
            return false
        }
        if (applying.error !== "" && applying.offersRetry) {
            return applying.retry()
        }
        return applying.run(function() { store.apply() })
    }
    function takeKeyboard() {
        if (ready) {
            choices.forceActiveFocus()
        } else {
            leaveButton.forceActiveFocus()
        }
    }

    onOpened: takeKeyboard()
    // Escape, the x, or the page closing it: the store is told, so the choice is kept.
    onClosed: if (store.isOpen) store.close()

    FixStore {
        id: store
        active: root.active
        mediaId: root.mediaId
        kind: root.kind
        title: root.mediaTitle
        year: root.year
        fileCount: root.fileCount
        loadLimit: root.loadLimit
        applyLimit: root.askLimit
        onIsOpenChanged: root.follow()
        onApplied: function(words) { root.applied(words) }
        // Another choice after a failure: the button is named for the deed again.
        onChosenKeyChanged: if (!applying.busy) applying.clear()
        // Read from the store itself: the sheet's own flags may not have followed yet.
        onStageChanged: {
            if (root.opened && store.stage === "ready" && leaveButton.activeFocus) {
                choices.forceActiveFocus()
            }
        }
    }
    Ask {
        id: applying
        failWords: store.applyFailWords
        limit: store.applyLimit
        explain: function(result) { return store.explainApply(result) }
        onFinished: function(ok, result) { store.applyEnded(ok, result) }
    }

    Item { width: 1; height: 4 }

    // ── Loading what it could be ─────────────────────────────────────────
    Item {
        objectName: "fixLoading"
        visible: root.stage === "loading"
        width: root.innerWidth; height: 96
        Rectangle { anchors.fill: parent; radius: Tokens.rGroup; color: Tokens.group; border.width: 1; border.color: Tokens.groupBorder }
        Row {
            anchors.centerIn: parent; spacing: 10
            Spinner { size: 16; color: Tokens.text2; running: parent.visible; anchors.verticalCenter: parent.verticalCenter }
            Txt {
                objectName: "fixLoadingWords"
                anchors.verticalCenter: parent.verticalCenter
                text: store.loadingWords
                font.pixelSize: Tokens.fsControl; color: Tokens.text2; elide: Text.ElideNone
            }
        }
    }

    // ── The list could not be loaded ─────────────────────────────────────
    Item {
        objectName: "fixLoadFailed"
        visible: root.stage === "failed"
        width: root.innerWidth; height: failedColumn.implicitHeight + 36
        Rectangle { anchors.fill: parent; radius: Tokens.rGroup; color: Tokens.group; border.width: 1; border.color: Tokens.groupBorder }
        Column {
            id: failedColumn
            anchors.centerIn: parent; spacing: 4
            width: parent.width - 40
            Txt {
                objectName: "fixLoadFailedWords"
                width: parent.width; horizontalAlignment: Text.AlignHCenter
                text: store.detailFailedWords
                font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.redText
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Txt {
                objectName: "fixLoadReason"
                visible: text !== ""
                width: parent.width; horizontalAlignment: Text.AlignHCenter
                text: store.detailReason
                font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Item { visible: store.canRetryDetail; width: 1; height: 6 }
            Item {
                visible: store.canRetryDetail
                width: parent.width; height: 26
                Btn {
                    objectName: "fixLoadRetry"
                    anchors.horizontalCenter: parent.horizontalCenter
                    size: "small"; icon: "refresh"
                    text: store.tryAgainWords
                    onClicked: store.loadDetail()
                }
            }
        }
    }

    // ── The file no longer waits for a choice ────────────────────────────
    Item {
        objectName: "fixGone"
        visible: root.stage === "gone"
        width: root.innerWidth; height: 96
        Rectangle { anchors.fill: parent; radius: Tokens.rGroup; color: Tokens.group; border.width: 1; border.color: Tokens.groupBorder }
        Txt {
            objectName: "fixGoneWords"
            anchors.centerIn: parent; width: parent.width - 40; horizontalAlignment: Text.AlignHCenter
            text: store.goneWords
            font.pixelSize: Tokens.fsControl; color: Tokens.text2; wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
    }

    // ── What it is matched to now ────────────────────────────────────────
    Row {
        id: matchedRow
        objectName: "fixMatchedRow"
        visible: (root.stage === "ready" || root.stage === "empty") && store.matchedWords !== ""
        width: root.innerWidth; spacing: 8
        Txt {
            id: matchedLabel
            objectName: "fixMatchedLabel"
            // A file matched to nothing says so by itself: "Matched to now" would contradict it.
            visible: store.linked
            text: store.matchedLabel
            font.pixelSize: Tokens.fsControl; color: Tokens.text2; elide: Text.ElideNone
        }
        Txt {
            objectName: "fixMatched"
            width: Math.max(0, matchedRow.width - (matchedLabel.visible ? matchedLabel.width + 8 : 0))
            text: store.matchedWords
            font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold
        }
    }
    Item { visible: matchedRow.visible; width: 1; height: 18 }

    // ── Nothing else found ───────────────────────────────────────────────
    Item {
        visible: root.stage === "empty"
        width: root.innerWidth; height: 96
        Rectangle { anchors.fill: parent; radius: Tokens.rGroup; color: Tokens.group; border.width: 1; border.color: Tokens.groupBorder }
        Txt {
            objectName: "fixEmpty"
            anchors.centerIn: parent; width: parent.width - 40; horizontalAlignment: Text.AlignHCenter
            text: store.emptyWords
            font.pixelSize: Tokens.fsControl; color: Tokens.text2; wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
    }

    // ── What it could be ─────────────────────────────────────────────────
    Txt {
        objectName: "fixListLabel"
        visible: root.ready
        text: store.listLabel; font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
    }
    Item { visible: root.ready; width: 1; height: 6 }
    ChoiceList {
        id: choices
        objectName: "fixChoices"
        visible: root.ready
        width: root.innerWidth
        stacked: true
        label: store.listLabel
        options: store.rows
        chosen: store.chosenKey
        idRole: "key"
        detailRole: "kindWords"
        reasonRole: "reasonWords"
        badgeRole: "markWords"
        rows: 5.5
        busy: root.working
        opacity: root.working ? 0.45 : 1
        onAsked: function(key) { store.choose(key) }
    }

    // ── Between the list and the buttons, never scrolled away: why it did not work, and what
    // using a title does ──
    summary: [
        Item { visible: failure.visible; width: 1; height: 12 },
        Row {
            id: failure
            objectName: "fixFailure"
            visible: root.ready && applying.error !== "" && !applying.busy
            width: root.innerWidth; spacing: 8
            Icon { name: "warning"; size: 14; strokeWidth: 2.2; color: Tokens.redText; y: 1 }
            Txt {
                objectName: "fixFailureWords"
                width: parent.width - 22
                text: applying.error
                font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.redText
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
        },
        Item { visible: root.effectShown; width: 1; height: 18 },
        Rectangle { visible: root.effectShown; width: root.innerWidth; height: 1; color: Tokens.hairline },
        Item { visible: root.effectShown; width: 1; height: 14 },
        Row {
            visible: root.effectShown
            width: root.innerWidth; spacing: 8
            Icon { objectName: "fixEffectIcon"; name: "info"; size: 14; strokeWidth: 2.0; color: Tokens.text3; y: 1 }
            Txt {
                objectName: "fixEffect"
                width: parent.width - 22
                // A file filed under nothing cannot be changed here: that is said instead.
                text: store.linked ? store.effectWords : store.unlinkedWords
                font.pixelSize: Tokens.fsSmall; color: Tokens.text2; wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
            }
        },
        Item { visible: root.effectShown; width: 1; height: 12 }
    ]
    Item { width: 1; height: 12 }

    footer: [
        Btn {
            id: leaveButton
            objectName: "fixLeave"
            width: 120
            text: store.leaveWords
            enabled: !applying.busy
            onClicked: store.close()
        },
        Btn {
            objectName: "fixUse"
            readonly property bool again: applying.error !== "" && !applying.busy
            visible: root.stage === "loading" || root.ready
            width: Math.max(140, implicitWidth)
            variant: "primary"
            text: again ? store.tryAgainWords : store.buttonWords
            icon: again ? "refresh" : ""
            busy: applying.busy
            enabled: root.ready && store.canApply
            Accessible.description: root.title
            onClicked: root.send()
        }
    ]
}
