import QtQuick
import ".."

// The VPN check-up in Advanced: the results of the checks that downloads are really protected,
// the last few changes to the VPN, the repair of the built-in VPN, and the port for faster
// torrents. Everything here comes from one store, asked for each time the part comes into sight.
// The repair and the port match are owned by the store: the rows bind to them as to their own.
SettingsPart {
    id: root
    readonly property Item store: page !== null ? page.protection : null
    // Only someone who may see the check-up has it asked for, or sees that it is loading.
    readonly property bool allowed: page !== null && page.can(page.index.row("advanced.checks").who)
    readonly property bool ready: store !== null && store.loaded
    // Each binding below checks the store itself too: while the page is taken down the store
    // can go before `ready` has followed.
    onShown: if (store !== null && allowed) store.load()
    onAllowedChanged: if (store !== null && allowed && showing) store.load()
    // An earlier change of the VPN got no answer and may still be going on: nothing is shut
    // because of it, the rows say so, and the changes here ask first.
    readonly property bool unsettled: store !== null && store.unsettled

    // "Match now…" while an earlier change may still be going on, and "Try again" after a
    // failed match then, ask first.
    function askMatch() {
        if (store === null || page === null || store.vpnBusy || !store.portMatchReady) {
            return
        }
        var question = store.confirmation(store.matchQuestion, true)
        question.accepted = function() { root.store.matchPort() }
        page.confirm(question)
    }
    function pressMatch() {
        if (store === null) {
            return
        }
        if (store.unsettled) {
            askMatch()
        } else {
            store.matchPort()
        }
    }
    Connections {
        target: root.store
        ignoreUnknownSignals: true
        function onMatchAskFirst() { if (root.showing) root.askMatch() }
    }

    LoadNotice {
        loading: root.allowed && root.store !== null && root.store.loading
        failed: root.allowed && root.store !== null && root.store.failed && !root.store.loaded
        loadingWords: root.store !== null ? root.store.loadingWords : "Loading…"
        failedWords: root.store !== null ? root.store.failedWords : "Could not load these settings."
        detail: root.store !== null ? root.store.failure : ""
        onAgain: root.store.load()
    }

    SettingsSection {
        name: "vpn-check-up"

        Setting {
            id: checksRow
            name: "advanced.checks"
            when: root.ready
            stacked: true
            detail: root.ready && root.store !== null ? root.store.checksWords : ""
            detailTone: !root.ready || root.store === null ? "" : root.store.checksFailed > 0 ? "bad" : root.store.checksWarned > 0 ? "attention" : "good"
            Column {
                objectName: "checksList"
                width: checksRow.innerWidth
                Txt {
                    objectName: "checksNone"
                    visible: root.store !== null && root.store.checks.count === 0
                    width: parent.width
                    text: "No checks have been run yet."
                    font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                }
                Repeater {
                    model: root.store !== null ? root.store.checks : null
                    SubRow {
                        id: check
                        required property int index
                        required property string code
                        required title                 // what is checked, in words
                        required property string resultWords
                        required property string tone
                        required detail                // a line under it ("The server could not tell."), or ""
                        objectName: "check:" + code
                        width: checksRow.innerWidth
                        first: index === 0
                        StatusWord { objectName: "checkResult"; text: check.resultWords; tone: check.tone }
                    }
                }
            }
        }

        Setting {
            id: changesRow
            name: "advanced.changes"
            when: root.ready
            stacked: true
            Column {
                objectName: "changesList"
                width: changesRow.innerWidth
                Txt {
                    objectName: "changesNone"
                    visible: root.store !== null && root.store.changes.count === 0
                    width: parent.width
                    text: "No changes yet."
                    font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                }
                Repeater {
                    model: root.store !== null ? root.store.changes : null
                    SubRow {
                        id: change
                        required property int index
                        required property string words
                        required property string resultWords
                        required property string tone
                        required property string when
                        objectName: "change:" + index
                        width: changesRow.innerWidth
                        first: index === 0
                        title: words
                        detail: when
                        StatusWord {
                            objectName: "changeResult"
                            visible: change.resultWords !== ""
                            text: change.resultWords; tone: change.tone
                        }
                    }
                }
            }
        }

        Setting {
            id: repairRow
            name: "advanced.repair"
            when: root.ready && root.store !== null && root.store.repairShown
            ask: root.store !== null ? root.store.repairing : null
            ownProgress: true
            // The last repair brought the VPN back. Said until another repair starts, while the
            // built-in VPN is still the one in use.
            property bool back: false
            readonly property Item repairing: root.store !== null ? root.store.repairing : null
            readonly property bool busy: repairing !== null && repairing.busy
            // The reset says "done" for a moment before the switch back is sent; only the switch
            // back says whether the VPN came back.
            readonly property bool cameBack: repairing !== null && root.store !== null && repairing.done && root.store.repairStep === "switch"
            detail: root.store === null ? "" : busy ? root.store.repairingWords
                  : root.unsettled ? root.store.unsettledWords
                  : back && root.store.builtInInUse ? root.store.repairedWords : ""
            detailTone: busy || root.unsettled ? "" : "good"
            Connections {
                target: repairRow.repairing
                function onBusyChanged() { if (repairRow.busy) repairRow.back = false }
                function onDoneChanged() { if (repairRow.cameBack) repairRow.back = true }
                // A switch the server refused is a good answer the store turns into a problem.
                function onErrorChanged() { if (repairRow.repairing.error !== "") repairRow.back = false }
            }
            Btn {
                objectName: "repairVpn"
                text: repairRow.busy ? "Repairing…" : repairRow.cameBack ? "Repaired" : "Repair…"
                sizeFor: "Repairing…"
                busy: repairRow.busy
                done: repairRow.cameBack
                // Another change of the VPN is under way (a switch, a new way, a VPN just added).
                enabled: repairRow.busy || (root.store !== null && !root.store.vpnBusy)
                onClicked: {
                    if (root.store.vpnBusy) {
                        return
                    }
                    var question = root.store.confirmation(root.store.repairQuestion, true)
                    question.accepted = function() { root.store.repair() }
                    root.page.confirm(question)
                }
            }
        }

        Setting {
            id: portRow
            name: "advanced.port"
            when: root.ready
            detail: root.ready && root.store !== null ? root.store.portWords : ""
        }

        Setting {
            id: matchRow
            name: "advanced.port-match"
            readonly property Item matching: root.store !== null ? root.store.matching : null
            // Shown whenever a port is known. When the server is not ready to set it, the button
            // rests and the row says why; a match that just failed keeps the row so that what
            // went wrong is still said beside it.
            readonly property bool settling: matching !== null && (matching.busy || matching.error !== "")
            when: root.ready && root.store !== null && (root.store.portMatchShown || settling)
            ask: matching
            ownProgress: true
            detail: {
                if (root.store === null || matching === null) return ""
                if (matching.busy) return matching.slow ? root.store.matchingWords : ""
                var why = matching.error !== "" || root.store.portMatchReady ? "" : root.store.planWords(root.store.plan)
                if (root.unsettled) return root.store.unsettledWords + (why !== "" ? " " + why : "")
                return why
            }
            Btn {
                objectName: "matchPort"
                sizeFor: "Match now…"
                // None while a change of the VPN is under way: it replaces the downloader.
                enabled: root.store !== null && root.store.portMatchReady && (!root.store.vpnBusy || matchRow.matching.busy)
                text: matchRow.matching !== null && matchRow.matching.busy ? "Matching…"
                    : root.store !== null && matchRow.matching !== null && matchRow.matching.done ? root.store.matchedWords
                    : root.unsettled ? "Match now…" : "Match now"
                busy: matchRow.matching !== null && matchRow.matching.busy
                done: matchRow.matching !== null && matchRow.matching.done
                onClicked: root.pressMatch()
            }
        }
    }
}
