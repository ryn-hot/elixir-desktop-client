import QtQuick
import ".."

// The Protection section of Downloads & privacy: whether downloads go through the VPN right now,
// which of the four ways protects them, the VPNs the person added, and adding one more.
//
// Every row here waits for the protection store's full answer before it shows, so nothing is
// claimed before the server has said it. Each change asks the person first and moves the control
// only when the server says the change was made.
SettingsPart {
    id: root
    readonly property Item store: page !== null ? page.protection : null
    readonly property Item vpnImport: page !== null ? page.vpnImport : null
    readonly property bool ready: store !== null && store.loaded
    // The person picked "My own VPN". It sends nothing by itself, so the two rows under it open
    // and the choice takes effect once a VPN is picked there.
    property bool ownPicked: false
    readonly property bool ownOpen: ready && (store.way === "own-vpn" || ownPicked)
    // The VPN whose "Use…" was pressed, so only its line shows busy.
    property string switchingId: ""
    // How long "Check again" waits before saying the check is slow.
    property int checkPatience: 2000
    // How long "Check again" waits before it lets go.
    property int checkLimit: 120000
    // A change of the VPN is under way, from here, from Advanced or from adding a VPN: no
    // other can start until it is done.
    readonly property bool vpnBusy: store !== null && store.vpnBusy
    // An earlier change of the VPN got no answer and may still be going on. Nothing is shut
    // because of it; the rows say so quietly and every change asks first.
    readonly property bool unsettled: store !== null && store.unsettled
    // A switch started from the add-a-VPN sheet was still out when the sheet closed: Your VPNs
    // says it is under way and then how it went, until another change starts or the sheet opens.
    property bool reportingAdded: false
    readonly property string addedWords: {
        if (!reportingAdded || vpnImport === null) return ""
        var s = vpnImport.switching
        if (s.busy) return "Switching to " + vpnImport.switchName + ". This can take a few minutes…"
        if (s.error !== "") return s.error
        return vpnImport.useResult !== null ? vpnImport.useResult.words : ""
    }
    readonly property string addedTone: {
        if (!reportingAdded || vpnImport === null || vpnImport.switching.busy) return ""
        var r = vpnImport.useResult
        if (r === null) return vpnImport.switching.error !== "" ? "bad" : ""
        return r.state === "in-use" ? "good" : r.state === "unknown" ? "attention" : "bad"
    }
    // The stores are read through the pane here: the first time the part comes into sight,
    // `showing` turns true before `page` has caught up with the pane.
    onShown: {
        var now = pane !== null ? pane.page : null
        if (now === null) {
            return
        }
        now.protection.load()
        now.vpnImport.load()
    }

    function pickWay(wanted) {
        if (wanted === "own-vpn") {
            ownPicked = true
            // Bring the next step into sight once it has opened.
            var next = store.vpnCount > 0 ? "privacy.vpns" : "privacy.add-vpn"
            Qt.callLater(function() { if (root.pane !== null) root.pane.reveal(next) })
            return
        }
        if (vpnBusy) {
            return                              // nothing is asked while another change runs
        }
        var question = store.confirmation(store.wayQuestion(wanted), wanted === "none" || wanted === "own-apps")
        question.accepted = function() {
            root.ownPicked = false
            if (root.store.choose(wanted)) {
                root.reportingAdded = false
            }
        }
        page.confirm(question)
    }
    function useVpn(id) {
        if (vpnBusy) {
            return
        }
        var question = store.confirmation(store.vpnQuestion(id), false)
        question.accepted = function() {
            if (root.store.useVpn(id)) {
                root.switchingId = id
                root.reportingAdded = false
            }
        }
        page.confirm(question)
    }

    // Opens the add-a-VPN sheet to correct a saved VPN whose settings cannot be used.
    function correctVpn(id) {
        if (vpnImport === null || !vpnImport.startCorrecting(id)) {
            return
        }
        reportingAdded = false                  // the sheet says how its own switch goes
        addSheet.open()
    }

    LoadNotice {
        loading: root.store !== null && root.store.loading
        failed: root.store !== null && root.store.failed && !root.store.loaded
        loadingWords: root.store !== null ? root.store.loadingWords : "Loading…"
        failedWords: root.store !== null ? root.store.failedWords : ""
        detail: root.store !== null ? root.store.failure : ""
        onAgain: root.store.load()
    }

    SettingsSection {
        name: "protection"

        Setting {
            id: statusRow
            name: "privacy.status"
            when: root.ready
            ask: checkAsk
            ownProgress: true
            detail: {
                if (!root.ready) return ""
                var more = root.store.statusReason !== "" ? root.store.statusReason : root.store.coverWords
                return root.store.statusWords + (more !== "" ? " " + more : "")
            }
            detailTone: root.ready && root.store.stateTone === "attention" ? "attention" : ""
            // The server's check can take half a minute: the row says so while it waits, and lets
            // go after two minutes. A good answer counts as the server's word on how downloads
            // stand, for the store too.
            Ask {
                id: checkAsk
                failWords: "Could not check."
                patience: root.checkPatience
                limit: root.checkLimit
                gaveUpWords: "Could not check. The server did not answer."
                stillGoing: root.store !== null ? root.store.checkingWords : ""
                onFinished: function(ok, result) { if (ok && root.store !== null) root.store.checkedAgain() }
            }
            StatusWord {
                objectName: "protectionStatus"
                anchors.verticalCenter: parent.verticalCenter
                text: root.ready ? root.store.stateWord : ""
                tone: root.ready ? root.store.stateTone : "quiet"
            }
            Btn {
                objectName: "checkAgain"
                text: checkAsk.busy || (root.store !== null && root.store.checking) ? "Checking…" : "Check again"
                sizeFor: "Checking…"
                busy: checkAsk.busy || (root.store !== null && root.store.checking)
                done: checkAsk.done
                onClicked: checkAsk.run(function() { root.store.checkAgain() })
            }
        }

        Setting {
            id: wayRow
            name: "privacy.way"
            when: root.ready
            stacked: true
            ask: root.store !== null ? root.store.choosing : null
            detail: {
                if (!root.ready) return ""
                if (root.store.choosing.busy) return root.store.choosing.slow ? root.store.choosingWords : ""
                if (root.store.wayOther) return root.store.wayOtherWords
                if (root.ownPicked && root.store.way !== "own-vpn") {
                    return root.store.vpnCount > 0 ? "Pick one of your VPNs below to start using it."
                                                   : "Add your VPN below to start using it."
                }
                return ""
            }
            detailTone: root.ready && root.store.wayOther && !root.store.choosing.busy ? "attention" : ""
            Column {
                width: wayRow.innerWidth
                spacing: 12
                Txt {
                    objectName: "wayUnsettled"
                    visible: root.unsettled
                    width: parent.width
                    text: root.store !== null ? root.store.unsettledWords : ""
                    font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
                }
                Repeater {
                    model: root.store !== null ? root.store.wayOptions : []
                    Column {
                        id: way
                        required property var modelData
                        width: parent.width
                        spacing: 3
                        Check {
                            objectName: "way:" + way.modelData.value
                            radio: true
                            width: parent.width
                            text: way.modelData.label
                            checked: root.ready && root.store.way === way.modelData.value
                            busy: root.store !== null && root.store.choosing.busy
                            enabled: !root.vpnBusy || (root.store !== null && root.store.choosing.busy)
                            onAsked: root.pickWay(way.modelData.value)
                        }
                        Txt {
                            x: 26; width: parent.width - 26
                            text: way.modelData.help
                            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
                        }
                    }
                }
            }
        }

        Setting {
            id: vpnsRow
            name: "privacy.vpns"
            when: root.ownOpen && root.store.vpnCount > 0
            stacked: true
            ask: root.store !== null ? root.store.switching : null
            detail: {
                if (root.store === null) return ""
                if (root.store.switching.busy) return root.store.switching.slow ? root.store.switchingWords : ""
                return root.addedWords
            }
            detailTone: root.store !== null && !root.store.switching.busy ? root.addedTone : ""
            Column {
                width: vpnsRow.innerWidth
                Txt {
                    objectName: "vpnsUnsettled"
                    visible: root.unsettled
                    width: parent.width
                    bottomPadding: 6
                    text: root.store !== null ? root.store.unsettledWords : ""
                    font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
                }
                Repeater {
                    model: root.store !== null ? root.store.vpns : null
                    SubRow {
                        id: line
                        required property int index
                        required property string name
                        required property string kindWords
                        required property bool inUse
                        required property string note
                        objectName: "vpn:" + root.store.vpns.keyAt(index)
                        width: vpnsRow.innerWidth
                        first: index === 0
                        title: name
                        detail: kindWords
                        readonly property bool correctable: !inUse && note !== "" && root.vpnImport !== null
                                                            && root.vpnImport.canCorrect(root.store.vpns.keyAt(index))
                        problem: correctable ? "These settings could not be used. Correct them, or add the VPN again."
                               : !inUse && note !== "" ? note : ""
                        StatusWord {
                            objectName: "vpnInUse"
                            visible: line.inUse
                            anchors.verticalCenter: parent.verticalCenter
                            text: "In use"; tone: "good"
                        }
                        Btn {
                            objectName: "vpnUse"
                            visible: !line.inUse
                            size: "small"
                            text: "Use…"
                            sizeFor: "Use…"
                            busy: root.store.switching.busy && root.switchingId === root.store.vpns.keyAt(line.index)
                            enabled: !root.vpnBusy || busy
                            onClicked: root.useVpn(root.store.vpns.keyAt(line.index))
                        }
                        // Only for a VPN whose settings cannot be used and that is not in use.
                        Btn {
                            objectName: "vpnCorrect"
                            visible: line.correctable
                            size: "small"
                            text: "Correct…"
                            enabled: !root.vpnBusy
                            onClicked: root.correctVpn(root.store.vpns.keyAt(line.index))
                        }
                    }
                }
            }
        }

        Setting {
            id: addRow
            name: "privacy.add-vpn"
            when: root.ownOpen
            Btn {
                objectName: "addVpn"
                text: "Add…"
                onClicked: {
                    root.reportingAdded = false     // the sheet says how its own switch goes
                    addSheet.open()
                }
            }
        }
    }

    AddVpnSheet {
        id: addSheet
        store: root.vpnImport
        page: root.page
        onClosed: {
            if (root.vpnImport !== null && root.vpnImport.changing) {
                root.reportingAdded = true
            }
        }
    }
}
