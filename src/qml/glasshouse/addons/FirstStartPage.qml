import QtQuick
import ".."
import "../welcome"
import "../Plain.js" as Plain

// The first start, for the person who runs this server: three choices about the add-on store,
// Continue and Not now, over the whole window. It is shown only when the server runs the store and
// the choices are not made yet; otherwise it goes to the library at once. An answer that is not
// fresh cannot tell which: it says the store could not be checked, with "Try again" and "Not now".
// It starts no search and installs nothing.
//
// The frame makes it only for someone the client takes for the one who runs the server; the page
// still checks, and goes to the library for anyone else. It reads the store's settings once. The
// choices wait here as a draft until Continue: then they are saved in one request (after the
// server's agreement, when helping run the store is chosen and not yet agreed to), and the safe
// connection, when it was chosen, is turned on after them. Not now saves nothing; the page is
// offered again at the next start.
//
//     the frame's page source "setup", made with { stackView: <the place's stack> }
// The stack names its library page (`libraryPage`), says when it is busy, and is replaced.
FocusScope {
    id: root
    objectName: "marketplaceSetupView"
    property var stackView: null
    readonly property bool seeThrough: false

    readonly property alias store: store
    readonly property var text: store.text
    readonly property alias addonsText: addonsWords
    AddonsText { id: addonsWords }

    StoreSettingsStore {
        id: store
        repeats: false
        active: root.visible && String(apiClient ? apiClient.authToken || "" : "") !== ""
    }

    // ---- the draft: the choices wait here until Continue ----
    property bool draftVpn: false            // drawn off
    property int draftHelp: 1                // 0 Off, 1 Automatic
    property int draftLimit: 0               // 0 Not sure, 1 No, 2 Yes
    property bool serverSaidOn: false        // the server keeps "always on"
    property bool showVpn: false             // the safe connection's row: only where the server uses it, and it is not on

    // ---- where it stands ----
    property bool cardShown: false           // the card was drawn for this visit's answer
    property bool late: false                // waited long enough to say so
    property bool vpnFailed: false           // the choices are saved; the safe connection did not turn on
    property bool savedThen: false           // the choices were saved; the safe connection or the library follows
    property bool lookingAgain: false
    property bool setUpRefused: false        // a press was refused: the server cannot tell yet who runs it
    property bool notFresh: false            // the answer that was to decide was not fresh: the failed form
    property bool leaving: false
    property bool wentHome: false
    property string leavingFor: ""
    readonly property bool saving: continueAsk.busy || vpnAsk.busy || store.preparing || savedThen
    readonly property bool conflict: continueAsk.error !== "" && continueAsk.error === text.changedElsewhere
    // loading | card | refused | failed | "" (on its way to the library, or signed out)
    readonly property string form: store.phase === "ownerNotTold" || setUpRefused ? "refused"
        : store.phase === "failed" || (notFresh && store.showsChoices) ? "failed"
        : cardShown && store.showsChoices ? "card"
        : store.phase === "loading" ? "loading"
        : ""

    readonly property alias continueAsk: continueAsk
    readonly property alias vpnAsk: vpnAsk
    Ask {
        id: continueAsk
        failWords: root.text.couldNotSave
        limit: store.writeLimit
        patience: 15000
        stillGoing: root.text.stillSaving
        canRetry: false
        onFinished: function(ok, result) {
            if (ok) {
                root.savedThen = true
                Qt.callLater(root.afterSave)
                return
            }
            if (result && result.cancelled === true) {
                return
            }
            var kind = Plain.storeRefusal(Plain.firstMessage(result))
            if (kind === "owner") {
                root.goHome()
            } else if (kind === "set-up") {
                root.setUpRefused = true
            }
        }
    }
    Ask {
        id: vpnAsk
        failWords: root.text.vpnCouldNot
        limit: store.writeLimit
        patience: 15000
        stillGoing: root.text.stillSaving
        onFinished: function(ok) {
            if (ok) {
                root.goHome()
            } else {
                root.vpnFailed = true
            }
        }
        // The store's own step before the press says a failure without a request's end.
        onErrorChanged: if (error !== "") root.vpnFailed = true
    }

    // ---- what it does ----

    // The draft, from the store's newest copy.
    function setDraft() {
        serverSaidOn = store.contribution === "on"
        draftHelp = store.contribution === "off" ? 0 : 1
        draftLimit = store.limitIndex >= 0 ? store.limitIndex : 0
        showVpn = store.offersFreeVpn && !store.vpnAgreed
        if (!showVpn) {
            draftVpn = false
        }
    }
    // The card is wanted when the server runs the store and the choices are not made yet.
    function wanted() {
        return store.fresh && store.configured && !store.decisionSaved
    }
    function evaluate() {
        var phase = store.phase
        if (phase === "notForThisAccount" || phase === "notOwner") {
            goHome()
            return
        }
        if ((phase === "shown" || phase === "stale") && (!cardShown || notFresh) && !leaving && !wentHome) {
            decide()
        }
    }
    // What an answer decides. One that is not fresh cannot say whether the choices are made: the
    // failed form, with "Try again" and "Not now", never the library without a word. The reason of
    // a read that failed earlier is not this answer's, so it is not said.
    function decide() {
        if (!store.fresh) {
            notFresh = true
            store.failure = ""
            return
        }
        notFresh = false
        if (!wanted()) {
            goHome()
            return
        }
        setDraft()
        cardShown = true
    }
    // "Try again" on the failed form for an answer that was not fresh: its read's end decides.
    function afterTryAgain() {
        if (!notFresh || leaving || wentHome || store.readTicket !== 0 || !store.showsChoices) {
            return
        }
        decide()
    }
    function helpAgreed() {
        return store.agreement !== null && store.settings !== null
            && store.settings.preferences.contribution_disclosure_version === store.agreement.version
    }
    function continueNow() {
        if (saving || form !== "card") {
            return
        }
        if (vpnFailed) {
            goHome()
            return
        }
        continueAsk.clear()
        if (draftHelp === 1 && !helpAgreed()) {
            offerTerms("help", false, text.termsSheet("help", "").agreeFirst, root.sendChoices)
            return
        }
        sendChoices()
    }
    function sendChoices() {
        if (saving) {
            return
        }
        if (!store.saveFirst(continueAsk, { help: draftHelp, limit: draftLimit })) {
            continueAsk.fail(text.couldNotSave + " " + text.tryInAMoment)
        }
    }
    // After the choices were saved, and the store has taken the answer: the safe connection when
    // it was chosen, else the library.
    function afterSave() {
        if (!savedThen || store.writing) {
            return
        }
        savedThen = false
        if (draftVpn && showVpn) {
            if (!store.turnVpnOn(vpnAsk)) {
                vpnAsk.fail(text.vpnCouldNot + " " + text.tryInAMoment)
            }
            return
        }
        goHome()
    }
    function askVpn(wanted) {
        if (saving) {
            return
        }
        if (wanted) {
            offerTerms("vpn", false, text.termsSheet("vpn", "").agreeFirst, function() { root.draftVpn = true })
        } else {
            draftVpn = false
        }
    }
    function lookAgain() {
        if (lookingAgain) {
            return
        }
        // The store's own read after the failed save may still be out: its end is the look.
        if (store.readTicket !== 0 || store.checkAgain()) {
            lookingAgain = true
        }
    }
    function afterLookAgain() {
        if (!lookingAgain) {
            return
        }
        lookingAgain = false
        continueAsk.clear()
        if (!store.showsChoices) {
            return
        }
        decide()
    }
    // One read; the refused panel goes once it is sent, and the answer decides what shows.
    function checkAgain() {
        if (store.checkAgain()) {
            setUpRefused = false
        }
    }
    function notNow() {
        goHome()
    }

    // To the library: a turn later, once the stack is still, and only for the same person.
    function personKey() {
        return apiClient ? String(apiClient.activeProfileId || "") + "|" + String(apiClient.homeRole || "") : ""
    }
    function goHome() {
        if (leaving || wentHome) {
            return
        }
        leaving = true
        leavingFor = personKey()
        Qt.callLater(root.tryLeave)
    }
    function tryLeave() {
        if (!leaving || wentHome || stackView === null || stackView === undefined) {
            return
        }
        if (stackView.busy) {
            return                                  // heard again when the stack is still
        }
        if (personKey() !== leavingFor || !apiClient || String(apiClient.authToken || "") === "") {
            leaving = false
            return
        }
        var library = stackView.libraryPage
        if (library === undefined || library === null) {
            leaving = false
            return
        }
        wentHome = true
        leaving = false
        stackView.replace(library, { stackView: stackView, sectionFilter: "all" })
    }

    // ---- the sheet that asks first ----
    readonly property var termsSheet: termsLoader.item
    property var whenAgreed: null
    function offerTerms(use, readOnly, agreeWords, then) {
        termsLoader.active = true
        whenAgreed = readOnly ? null : then
        var said = use === "help" && store.agreement !== null ? store.agreement.text : ""
        termsLoader.item.offer({ use: use, readOnly: readOnly, serverText: said, agreeWords: agreeWords })
    }
    function agreed() {
        var then = whenAgreed
        whenAgreed = null
        if (typeof then === "function") {
            then()
        }
    }
    Loader {
        id: termsLoader
        active: false
        sourceComponent: StoreTermsSheet {
            words: root.text
            onAgreed: root.agreed()
        }
    }

    // ---- what it listens to ----
    Connections {
        target: store
        function onPhaseChanged() { root.evaluate() }
        function onReadTicketChanged() {
            if (store.readTicket === 0 && root.lookingAgain) {
                Qt.callLater(root.afterLookAgain)
            } else if (store.readTicket === 0 && root.notFresh) {
                Qt.callLater(root.afterTryAgain)
            }
        }
        function onWritingChanged() {
            if (!store.writing && root.savedThen) {
                Qt.callLater(root.afterSave)
            }
        }
        // No longer the one who runs the server (a change of rights): to the library. Any
        // other change of the session keeps the draft.
        function onCanAskChanged() {
            if (!store.canAsk && apiClient && String(apiClient.authToken || "") !== "") {
                root.goHome()
            }
        }
        function onForgetTyped() {
            root.whenAgreed = null
            if (root.termsSheet !== null && root.termsSheet.visible) {
                root.termsSheet.close()
            }
        }
    }
    Connections {
        target: root.stackView && typeof root.stackView === "object" ? root.stackView : null
        ignoreUnknownSignals: true
        function onBusyChanged() {
            if (!root.stackView.busy && root.leaving) {
                Qt.callLater(root.tryLeave)
            }
        }
    }

    // ---- the keyboard ----
    // The page takes it at opening, so no control is ringed until Tab is pressed. Return and
    // Escape on the page do nothing: leaving is "Not now". When the control that holds it goes
    // (the card turns into a panel), the page takes it back.
    Keys.onEscapePressed: function(event) { event.accepted = true }
    Keys.onReturnPressed: function(event) { event.accepted = true }
    Keys.onEnterPressed: function(event) { event.accepted = true }
    function holdsKeyboard(item) {
        for (var up = item; up !== null && up !== undefined; up = up.parent) {
            if (up === root) {
                return true
            }
        }
        return false
    }
    function rescueKeyboard() {
        var window = root.Window.window
        if (!window || !root.visible) {
            return
        }
        var at = window.activeFocusItem
        if (at === null || !at.visible || !holdsKeyboard(at)) {
            root.forceActiveFocus()
        }
    }
    onFormChanged: Qt.callLater(root.rescueKeyboard)
    Component.onCompleted: {
        root.forceActiveFocus()
        evaluate()
    }

    // ---- what is drawn ----
    HillsGround { id: ground; anchors.fill: parent }

    Timer {
        id: lateTimer
        objectName: "firstStartLate"
        interval: 800
        running: true
        repeat: false
        onTriggered: root.late = true
    }
    Row {
        objectName: "marketplaceSetupLoading"
        visible: root.form === "loading" && root.late
        anchors.centerIn: parent
        spacing: 8
        Spinner { size: 14; color: Tokens.text2; anchors.verticalCenter: parent.verticalCenter }
        Txt {
            objectName: "firstStartLoadingWords"
            anchors.verticalCenter: parent.verticalCenter
            text: root.text.loadingWords
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
        }
    }

    FirstStartCard {
        visible: root.form === "card" || root.form === "refused" || root.form === "failed"
        page: root
        ground: ground
    }
}
