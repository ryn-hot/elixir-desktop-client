import QtQuick
import Elixir 1.0
import ".."
import "../addons"

// The add-on store's own settings, as rows: how it is connected, the safe connection, helping run
// the store, the data limit, paid support, a VPN file of your own, and details for fixing problems.
// Each change is sent at once, alone, by the row that was changed; the store reads again every ten
// seconds while the group is in sight.
//
// The store is the page's (StoreSettingsStore); it reads only while the group is open and in
// sight, and only for the person who runs the server. What it says, these rows show: a switch or
// a choice stays on its old value, busy, until the server has answered, and then says "Saved" or
// what went wrong on its own row. Turning the safe connection on, helping run the store, and paid
// support ask first in a sheet that shows what is agreed to; turning the safe connection off asks
// a question. While one change is out the other rows wait: the client keeps only the newest
// answer of a save. A press the store cannot take just then says so on its own row.
//
// The keyboard: the pressed control stays live through the end of its own change, and after it
// failed, so the keyboard stays on it. When a control that held the keyboard goes (its rows hide
// after a refusal, "Try connecting again" goes once it is not needed), the keyboard moves to the
// first control of this part that can take it, never to nothing.
SettingsPart {
    id: root
    objectName: "sourcesStorePart"
    readonly property Item store: page !== null ? page.storeSettings : null
    readonly property var text: store !== null ? store.text : ownWords
    readonly property var addonsText: text.addons
    StoreText { id: ownWords }

    // The rows are the owner's; nobody else is shown a notice for them either.
    readonly property bool wanted: statusRow.allowed
    readonly property string phase: store !== null ? store.phase : ""
    readonly property bool choices: store !== null && store.showsChoices
    readonly property bool refused: phase === "notOwner" || phase === "ownerNotTold"
    // Another screen's connection press is out: the client refuses one more meanwhile.
    readonly property bool connectionBusy: store !== null && store.connectionBusy
    readonly property var conn: store === null ? ({ word: "", tone: "quiet", line: "" })
        : text.connectionWords({ fresh: store.fresh, configured: store.configured, running: store.running,
                                 startup: store.startup, revision: store.settings !== null ? store.settings.revision : -1 })
    readonly property var vpnSaid: store === null ? ({ word: "", tone: "" })
        : text.vpnStatus({ vpnOn: store.vpnOn, vpnAgreed: store.vpnAgreed, running: store.running, fresh: store.fresh })
    readonly property var helpSaid: store === null ? ({ word: "", tone: "" })
        : text.helpStatus({ contribution: store.contribution, applied: store.applied, runtime: store.runtime, fresh: store.fresh })
    property bool detailsOpen: false
    readonly property bool agreeAgain: store !== null && store.vpnOn && !store.vpnAgreed

    // The pressed control stays live while its own change is ending and after it failed, so that
    // the keyboard stays on it; never while another row's change is out.
    function keepsLive(ask) {
        if (store === null) {
            return false
        }
        if (ask.busy) {
            return true
        }
        if (store.writing) {
            return store.writeTicket !== 0 && store.writeTicket === ask.sentTicket
        }
        return ask.error !== ""
    }
    // A change the store did not start is said on its own row.
    function changeOrSay(ask, what, value) {
        if (store === null || !store.change(ask, what, value)) {
            ask.fail(text.couldNotSave + " " + text.tryInAMoment)
        }
    }
    function vpnOrSay(on) {
        var started = store !== null && (on ? store.turnVpnOn(vpnAsk) : store.turnVpnOff(vpnAsk))
        if (!started) {
            vpnAsk.fail(text.vpnCouldNot + " " + text.tryInAMoment)
        }
    }

    // ---- the details: one row per value, changed in place ----
    KeyedListModel { id: detailList; keyFields: ["id"]; fields: ["id", "label", "value"] }
    function feedDetails() {
        if (store !== null) {
            detailList.setItems(text.detailsRows({ runtime: store.runtime, applied: store.applied, fresh: store.fresh }))
        }
    }
    onDetailsOpenChanged: if (detailsOpen) feedDetails()
    Component.onCompleted: feedDetails()

    // ---- the keyboard, when the control that held it goes ----
    property bool keyboardWasHere: false
    function holds(item) {
        for (var up = item; up !== null && up !== undefined; up = up.parent) {
            if (up === root) {
                return true
            }
        }
        return false
    }
    // The keyboard is on something that holds this part (a scope above it), not on a control, or
    // on a control of this part that is no longer in sight (a hidden item keeps the keyboard).
    function keyboardWithNobody() {
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        if (at === null || at === undefined) {
            return false
        }
        if (at !== root && holds(at)) {
            return !at.visible
        }
        for (var up = root.parent; up !== null && up !== undefined; up = up.parent) {
            if (up === at) {
                return true
            }
        }
        return false
    }
    function keyboardMoved() {
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        if (at === null || at === undefined) {
            return                              // the window lost the keyboard; it comes back by itself
        }
        if (at !== root && holds(at)) {
            keyboardWasHere = true
        } else if (keyboardWasHere && keyboardWithNobody()) {
            Qt.callLater(root.rescueKeyboard)
        } else {
            keyboardWasHere = false
        }
    }
    function liveNamed(item, name) {
        if (item === null || item === undefined) {
            return null
        }
        if (item.objectName === name) {
            return item.visible && item.enabled ? item : null
        }
        var kids = item.children
        for (var i = 0; i < kids.length; ++i) {
            var found = liveNamed(kids[i], name)
            if (found !== null) {
                return found
            }
        }
        return null
    }
    readonly property var keyboardOrder: ["storeRetryConnection", "storeSettingsPanelButton", "loadNoticeAgain",
                                          "storeVpnSwitch", "storeVpnAgreeAgain", "storeHelpChoice", "storeHelpMeans",
                                          "storeLimitChoice", "storePaidSwitch", "storePaidMeans", "storeVpnFileButton",
                                          "storeDetailsToggle"]
    function rescueKeyboard() {
        if (!keyboardWasHere || !showing || !keyboardWithNobody()) {
            return
        }
        for (var i = 0; i < keyboardOrder.length; ++i) {
            var next = liveNamed(root, keyboardOrder[i])
            if (next !== null) {
                keyboardWasHere = false
                next.forceActiveFocus()
                return
            }
        }
        // Nothing can take it yet (a change is ending): tried again when the store settles.
    }
    Connections {
        target: root.Window.window
        function onActiveFocusItemChanged() { root.keyboardMoved() }
    }

    // ---- the sheets: each made the first time it is asked for ----
    readonly property var termsSheet: termsLoader.item
    readonly property var fileSheet: fileLoader.item
    property var whenAgreed: null
    // Opens the sheet that asks first; `then` runs after "Agree…", once the sheet has closed.
    function offerTerms(use, readOnly, then) {
        if (store === null) {
            return
        }
        termsLoader.active = true
        whenAgreed = readOnly ? null : then
        var said = use === "help" && store.agreement !== null ? store.agreement.text
                 : use === "paid" && store.issuer !== null ? store.issuer.text : ""
        termsLoader.item.offer({ use: use, readOnly: readOnly, serverText: said })
    }
    function agreed() {
        var then = whenAgreed
        whenAgreed = null
        if (typeof then === "function") {
            then()
        }
    }
    function openFileSheet() {
        if (store === null || store.writing) {
            return
        }
        fileLoader.active = true
        fileLoader.item.open()
    }
    Loader {
        id: termsLoader
        active: false
        sourceComponent: StoreTermsSheet {
            words: root.text
            onAgreed: root.agreed()
        }
    }
    Loader {
        id: fileLoader
        active: false
        sourceComponent: StoreVpnFileSheet { store: root.store }
    }
    // A sign-out or another person: a sheet that asks first is put away with what it was for.
    Connections {
        target: root.store
        function onForgetTyped() {
            root.whenAgreed = null
            if (root.termsSheet !== null && root.termsSheet.visible) {
                root.termsSheet.close()
            }
        }
        function onTaken() { root.feedDetails() }
        function onWritingChanged() { if (root.keyboardWasHere) Qt.callLater(root.rescueKeyboard) }
        function onRefillingChanged() { if (root.keyboardWasHere) Qt.callLater(root.rescueKeyboard) }
        function onPhaseChanged() { if (root.keyboardWasHere) Qt.callLater(root.rescueKeyboard) }
    }

    LoadNotice {
        objectName: "storeSettingsNotice"
        loading: root.wanted && (root.phase === "loading" || (root.phase === "failed" && root.store.readTicket !== 0))
        failed: root.wanted && root.phase === "failed"
        loadingWords: root.text.loadingWords
        failedWords: root.text.failedWords
        detail: ""
        onAgain: root.store.checkAgain()
    }

    SettingsSection {
        name: "the-add-on-store"

        // How the store is connected, with "Try connecting again" when the server would try.
        Setting {
            id: statusRow
            name: "sources.store"
            stacked: root.refused
            ask: retryAsk
            ownProgress: true
            detail: root.phase === "failed" ? String(root.store.failure || "")
                  : root.phase === "notForThisAccount" ? root.text.notForThisAccount
                  : root.choices ? root.conn.line : ""
            Ask {
                id: retryAsk
                property double sentTicket: 0
                onBusyChanged: if (busy) sentTicket = ticket
                failWords: root.text.retryCouldNot
                patience: 15000
                stillGoing: root.text.stillSaving
                limit: root.store !== null ? root.store.writeLimit : 30000
                doneFor: 2200
            }
            Row {
                visible: !root.refused && (root.choices || root.phase === "loading" || root.phase === "failed")
                spacing: 12
                StatusWord {
                    objectName: "storeConnectionWord"
                    anchors.verticalCenter: parent.verticalCenter
                    // Nothing while the page's store is gone (the page is being taken down).
                    text: root.store === null ? ""
                        : root.choices ? root.conn.word : root.phase === "loading" ? root.addonsText.checkingWords : root.text.couldNotCheckWord
                    tone: root.choices ? root.conn.tone : "quiet"
                }
                Btn {
                    objectName: "storeRetryConnection"
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.choices && (root.store.retryOffered || retryAsk.busy)
                    text: retryAsk.busy ? root.text.tryingWords : root.text.tryConnectingAgain
                    sizeFor: root.text.tryConnectingAgain
                    busy: retryAsk.busy
                    done: retryAsk.done
                    enabled: root.store !== null && (root.store.canRetry || retryAsk.busy)
                    onVisibleChanged: if (!visible && activeFocus) Qt.callLater(root.rescueKeyboard)
                    onClicked: {
                        if (root.store === null || !root.store.retry(retryAsk)) {
                            retryAsk.fail(root.text.retryCouldNot + " " + root.text.tryInAMoment)
                        }
                    }
                }
            }
            AddonsPanel {
                visible: root.refused
                kind: root.refused ? root.phase : ""
                text: root.addonsText
                buttonName: "storeSettingsPanelButton"
                width: Math.min(statusRow.innerWidth, 560)
                busy: root.store !== null && root.store.readTicket !== 0
                onClicked: if (root.store !== null) root.store.checkAgain()
            }
        }

        // The store's own safe connection: on after Cloudflare's terms, off after a question.
        Setting {
            id: vpnRow
            name: "sources.store-vpn"
            when: root.choices && root.store.offersFreeVpn
            ask: vpnAsk
            Ask {
                id: vpnAsk
                property double sentTicket: 0
                onBusyChanged: if (busy) sentTicket = ticket
                failWords: root.text.vpnCouldNot
                patience: 15000
                stillGoing: root.text.stillSaving
                limit: root.store !== null ? root.store.writeLimit : 30000
                doneFor: 2200
            }
            StatusWord {
                objectName: "storeVpnWord"
                // "Agree again" is said by its own button in that state.
                visible: root.vpnSaid.word !== "" && !root.agreeAgain
                anchors.verticalCenter: parent.verticalCenter
                text: root.vpnSaid.word
                tone: root.vpnSaid.tone
            }
            Toggle {
                objectName: "storeVpnSwitch"
                anchors.verticalCenter: parent.verticalCenter
                label: vpnRow.title
                checked: root.store !== null && root.store.vpnOn
                busy: vpnAsk.busy || (root.store !== null && root.store.preparing)
                working: vpnAsk.slow
                enabled: root.store !== null && ((root.store.canWrite && !root.connectionBusy) || busy || root.keepsLive(vpnAsk))
                onAsked: function(wanted) {
                    if (!root.store.canWrite || root.connectionBusy) {
                        vpnAsk.fail(root.text.vpnCouldNot + " " + root.text.tryInAMoment)
                        return
                    }
                    if (wanted) {
                        root.offerTerms("vpn", false, function() { root.vpnOrSay(true) })
                        return
                    }
                    var question = Object.assign({}, root.text.vpnOffQuestion)
                    question.accepted = function() { root.vpnOrSay(false) }
                    root.page.confirm(question)
                }
            }
            // On, but the terms changed since they were agreed: agreeing again has its own button,
            // and the switch still turns the connection off.
            Btn {
                objectName: "storeVpnAgreeAgain"
                anchors.verticalCenter: parent.verticalCenter
                visible: root.agreeAgain
                variant: "quiet"; size: "small"
                text: root.text.agreeAgainWord
                Accessible.name: text
                enabled: root.store !== null && root.store.canWrite && !root.connectionBusy && !vpnAsk.busy
                onClicked: root.offerTerms("vpn", false, function() { root.vpnOrSay(true) })
            }
        }

        // Helping run the store for others: Off at once; Automatic after the server's agreement.
        Setting {
            id: helpRow
            name: "sources.store-help"
            when: root.choices
            ask: helpAsk
            // Said only when the agreement is recorded: until then the row shows Off.
            detail: root.store !== null && root.store.contribution === "on" && root.store.helpAgreed ? root.text.alwaysOnLine : ""
            Ask {
                id: helpAsk
                property double sentTicket: 0
                onBusyChanged: if (busy) sentTicket = ticket
                failWords: root.text.couldNotSave
                patience: 15000
                stillGoing: root.text.stillSaving
                limit: root.store !== null ? root.store.writeLimit : 30000
                doneFor: 2200
            }
            StatusWord {
                objectName: "storeHelpWord"
                visible: root.helpSaid.word !== ""
                y: 7
                text: root.helpSaid.word
                tone: root.helpSaid.tone
            }
            Column {
                spacing: 4
                Segmented {
                    objectName: "storeHelpChoice"
                    label: helpRow.title
                    options: root.text.helpChoices
                    index: root.store !== null ? root.store.helpIndex : -1
                    busy: helpAsk.busy
                    enabled: root.store !== null && (root.store.canWrite || helpAsk.busy || root.keepsLive(helpAsk))
                    onPicked: function(i) {
                        if (i === root.store.helpIndex) {
                            return
                        }
                        if (!root.store.canWrite) {
                            helpAsk.fail(root.text.couldNotSave + " " + root.text.tryInAMoment)
                        } else if (i === 0) {
                            root.changeOrSay(helpAsk, "help", "off")
                        } else {
                            // Automatic, from the Off shown until it is agreed: the agreement first.
                            root.offerTerms("help", false, function() { root.changeOrSay(helpAsk, "help", "auto") })
                        }
                    }
                }
                Btn {
                    objectName: "storeHelpMeans"
                    // at the right under the control; at the left when the control is under the words
                    x: helpRow.under ? 0 : parent.width - width
                    variant: "quiet"; size: "small"
                    text: root.text.whatThisMeans
                    Accessible.name: text
                    onClicked: root.offerTerms("help", true, null)
                }
            }
        }

        // The data limit: sent at once.
        Setting {
            id: limitRow
            name: "sources.store-limit"
            when: root.choices
            ask: limitAsk
            Ask {
                id: limitAsk
                property double sentTicket: 0
                onBusyChanged: if (busy) sentTicket = ticket
                failWords: root.text.couldNotSave
                patience: 15000
                stillGoing: root.text.stillSaving
                limit: root.store !== null ? root.store.writeLimit : 30000
                doneFor: 2200
            }
            Segmented {
                objectName: "storeLimitChoice"
                anchors.verticalCenter: parent.verticalCenter
                label: limitRow.title
                options: root.text.limitChoices
                padH: 11
                index: root.store !== null ? root.store.limitIndex : -1
                busy: limitAsk.busy
                enabled: root.store !== null && (root.store.canWrite || limitAsk.busy || root.keepsLive(limitAsk))
                onPicked: function(i) {
                    if (i !== root.store.limitIndex) {
                        root.changeOrSay(limitAsk, "limit", i)
                    }
                }
            }
        }

        // Paid support: on after the server's words on it; off at once (nothing is lost).
        Setting {
            id: paidRow
            name: "sources.store-paid"
            when: root.choices
            ask: paidAsk
            Ask {
                id: paidAsk
                property double sentTicket: 0
                onBusyChanged: if (busy) sentTicket = ticket
                failWords: root.text.couldNotSave
                patience: 15000
                stillGoing: root.text.stillSaving
                limit: root.store !== null ? root.store.writeLimit : 30000
                doneFor: 2200
            }
            Column {
                spacing: 4
                Toggle {
                    objectName: "storePaidSwitch"
                    x: paidRow.under ? 0 : parent.width - width
                    label: paidRow.title
                    checked: root.store !== null && root.store.paidOn
                    busy: paidAsk.busy
                    working: paidAsk.slow
                    enabled: root.store !== null && (root.store.canWrite || paidAsk.busy || root.keepsLive(paidAsk))
                    onAsked: function(wanted) {
                        if (!root.store.canWrite) {
                            paidAsk.fail(root.text.couldNotSave + " " + root.text.tryInAMoment)
                        } else if (wanted) {
                            root.offerTerms("paid", false, function() { root.changeOrSay(paidAsk, "paid", true) })
                        } else {
                            root.changeOrSay(paidAsk, "paid", false)
                        }
                    }
                }
                Btn {
                    objectName: "storePaidMeans"
                    x: paidRow.under ? 0 : parent.width - width
                    variant: "quiet"; size: "small"
                    text: root.text.whatThisMeans
                    Accessible.name: text
                    onClicked: root.offerTerms("paid", true, null)
                }
            }
        }

        // A VPN file of the person's own. "Saved" is said only for a save of this visit: the
        // server does not say later whether one is kept.
        Setting {
            id: fileRow
            name: "sources.store-file"
            when: root.choices && root.store.mayConnect
            detail: root.store !== null && root.store.fileSaved ? root.text.fileSavedLine : ""
            detailTone: "good"
            Btn {
                objectName: "storeVpnFileButton"
                anchors.verticalCenter: parent.verticalCenter
                text: root.store !== null && root.store.fileSaved ? root.text.replaceFileButton : root.text.useFileButton
                enabled: root.store !== null && !root.store.writing
                onClicked: root.openFileSheet()
            }
        }

        // What the store is doing on the server, closed at first and built only when opened.
        Setting {
            id: detailsRow
            name: "sources.store-details"
            when: root.choices && root.store.runtime !== null
            stacked: true
            actions: [
                Btn {
                    objectName: "storeDetailsToggle"
                    variant: "quiet"; size: "small"
                    text: root.detailsOpen ? root.text.detailsOpen : root.text.detailsClosed
                    Accessible.description: root.detailsOpen ? root.text.detailsOpenSpoken : root.text.detailsClosedSpoken
                    onClicked: root.detailsOpen = !root.detailsOpen
                }
            ]
            Column {
                visible: root.detailsOpen
                width: detailsRow.innerWidth
                spacing: 8
                Txt {
                    objectName: "storeDetailsStale"
                    visible: root.detailsOpen && root.store !== null && !root.store.fresh
                    width: parent.width
                    text: root.text.couldNotCheckNow
                    font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
                Loader {
                    active: root.detailsOpen
                    width: parent.width
                    sourceComponent: Group {
                        width: detailsRow.innerWidth
                        Repeater {
                            model: detailList
                            ValueRow {
                                required property var model
                                required property int index
                                objectName: "storeDetail:" + String(model.id)
                                width: parent ? parent.width : 0
                                valueId: String(model.id)
                                label: String(model.label)
                                value: model.value
                                words: root.addonsText
                                last: index === detailList.count - 1
                            }
                        }
                    }
                }
            }
        }
    }
}
