import QtQuick
import ".."

// "Add your own VPN…": three steps on a sheet. First the VPN company, then the settings text it
// gave, a name and, for OpenVPN, the user name and password; then what the server's checks found,
// and the choice to start using the VPN.
//
// Everything typed is kept in the store's draft, and each field shows what the draft says. The
// store clears the password as it sends it and the settings text once the VPN is added, so the
// fields follow and empty themselves. Closing the sheet forgets the whole draft; Cancel, Escape
// or the x while something entered has not been sent asks first.
//
// The same sheet corrects a saved VPN whose settings cannot be used, when the store is set to
// correct one: the company step is skipped, the box starts empty (the saved settings are secret
// and never shown) and "Save" replaces that VPN's settings instead of adding a new VPN.
Sheet {
    id: root
    objectName: "addVpnSheet"
    property Item store: null              // the page's VpnImportStore
    property Item page: null               // for the question asked before switching

    property int chosenStep: 1
    property bool editing: false           // back on the settings after a VPN that cannot be used
    property bool triedCompany: false      // "Next" was pressed with no company chosen
    property bool tried: false             // "Add" was pressed while something was missing
    property bool more: false              // the faster-torrents settings are open
    readonly property var result: store !== null ? store.result : null
    readonly property bool checked: result !== null && result.state !== "refused"
    readonly property int step: checked && !editing ? 3 : correcting ? 2 : chosenStep
    // How a switch went, and whether one is under way, only for the VPN this sheet just added:
    // a switch started from here for an earlier one is not about it.
    readonly property bool switchIsThis: store !== null && result !== null && result.id !== undefined && store.switchTarget === result.id
    readonly property var useResult: store !== null && store.useResult !== null && result !== null && store.useResult.id === result.id ? store.useResult : null
    readonly property bool inUse: useResult !== null && useResult.state === "in-use"
    readonly property bool switchingThis: switchIsThis && store.switching.busy
    readonly property var chosen: store !== null ? store.chosen : null
    readonly property bool correcting: store !== null && store.correcting
    readonly property string kindName: store !== null && store.draftKind === "openvpn" ? "OpenVPN" : "WireGuard"

    title: correcting ? "Correct " + store.correctName : "Add your own VPN"
    subtitle: correcting ? (step === 3 ? "Step 2 of 2: what Elixir found" : "Step 1 of 2: its settings")
            : step === 1 ? "Step 1 of 3: your VPN company"
            : step === 2 ? "Step 2 of 3: its settings"
            : "Step 3 of 3: what Elixir found"
    // A switch that has said it is still going can be left to finish: the sheet can close then,
    // and the switch goes on and stays busy.
    busy: store !== null && (store.importing.busy || (store.switching.busy && !store.switching.waiting))
    // Something entered and not sent yet, which closing would throw away.
    // While correcting, the company and the name are filled in already and count only if changed.
    readonly property bool hasDraft: store !== null && step < 3
        && ((!correcting && (store.draftCompany !== "" || store.draftName !== ""))
            || (correcting && store.draftName.trim() !== store.correctName)
            || store.draftText !== "" || store.draftUser !== "" || store.draftPassword !== "" || store.draftPort !== "")
    property bool leaving: false           // closed on purpose ("Done"): nothing to ask

    // A field's problem, once the person has typed in it or tried to add.
    function problem(field, typed) {
        return store !== null && (tried || typed) ? store.missingFor(field) : ""
    }
    function next() {
        if (chosen === null) {
            triedCompany = true
            return
        }
        chosenStep = 2
    }
    function add() {
        if (store.importing.busy) {
            return                              // one request per press
        }
        if (!store.ready) {
            tried = true
            return
        }
        editing = false
        store.add()
    }
    function useNow() {
        var question = store.switchQuestion
        if (question === null || page === null || store.vpnBusy) {
            return
        }
        // While an earlier change may still be going on, the question says so first.
        var asked = store.confirmation(question)
        asked.accepted = function() { root.store.useAdded() }
        page.confirm(asked)
    }
    function forget() {
        leaving = false
        if (store !== null) store.clearDraft()
        chosenStep = 1
        editing = false
        triedCompany = false
        tried = false
        more = false
    }
    function leave() {
        leaving = true
        close()
    }
    // The list of companies is asked for again when the sheet opens without it, so that a list
    // that did not come can still come while the person is choosing.
    onOpened: if (store !== null && !store.loaded) store.load()
    // Cancel, Escape and the x close the sheet at once; what was entered is kept until the
    // person says whether to throw it away, and "Keep editing" brings the sheet back as it was.
    onClosed: {
        if (!leaving && hasDraft && page !== null) {
            page.confirm({
                title: "Discard what you entered?",
                message: "The settings you pasted and typed for this VPN are forgotten.",
                confirmText: "Discard",
                cancelText: "Keep editing",
                destructive: true,
                accepted: function() { root.forget() },
                rejected: function() { root.open() }
            })
            return
        }
        forget()
    }

    // ---- step 1: the company ----
    Column {
        width: root.innerWidth
        visible: root.step === 1
        spacing: 8
        Txt {
            width: parent.width
            text: "Which company is your VPN from?"
            font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
        }
        Select {
            objectName: "vpnCompany"
            width: parent.width
            label: "Your VPN company"
            placeholder: "Choose…"
            options: root.store !== null ? root.store.companyOptions : []
            value: root.store !== null ? root.store.draftCompany : ""
            onPicked: function(wanted) { root.store.chooseCompany(wanted) }
        }
        Txt {
            objectName: "vpnCompanyProblem"
            visible: text !== ""
            width: parent.width
            text: root.triedCompany && root.store !== null ? root.store.missingFor("company") : ""
            font.pixelSize: Tokens.fsSmall; color: Tokens.redText
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
        Txt {
            objectName: "vpnCompanyHelp"
            visible: text !== ""
            width: parent.width
            text: root.chosen !== null ? root.chosen.help + (root.chosen.portWords !== "" ? " " + root.chosen.portWords : "") : ""
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Txt {
            objectName: "vpnCompaniesNotLoaded"
            visible: root.store !== null && root.store.failed && !root.store.loaded
            width: parent.width
            text: "Could not load the list of VPN companies. You can still add yours with Another company."
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
        Item { width: 1; height: 8 }
    }

    // ---- step 2: its settings ----
    Column {
        width: root.innerWidth
        visible: root.step === 2
        spacing: 14
        Txt {
            objectName: "vpnCorrectKind"
            visible: root.correcting
            width: parent.width
            text: "Paste this VPN's " + root.kindName + " settings again, corrected."
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Column {
            visible: !root.correcting && root.chosen !== null && root.chosen.kinds.length > 1
            width: parent.width
            spacing: 6
            Txt { text: "Kind of settings"; font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2 }
            Segmented {
                objectName: "vpnKind"
                label: "Kind of settings"
                options: root.store !== null ? root.store.kindOptions : []
                index: root.store !== null && root.store.draftKind === "openvpn" ? 1 : 0
                onPicked: function(i) { root.store.chooseKind(root.store.kindOptions[i].value) }
            }
            Txt {
                objectName: "vpnKindProblem"
                visible: text !== ""
                width: parent.width
                text: root.store !== null ? root.store.missingFor("kind") : ""
                font.pixelSize: Tokens.fsSmall; color: Tokens.redText
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
        }
        TextBox {
            objectName: "vpnText"
            width: parent.width
            secret: true
            label: root.kindName + " settings"
            placeholder: "Paste the settings text your VPN company gave you."
            text: root.store !== null ? root.store.draftText : ""
            error: root.problem("text", root.store !== null && root.store.draftText !== "")
            onEdited: function(text) { if (root.store !== null) root.store.setText(text) }
        }
        Field {
            objectName: "vpnName"
            width: parent.width
            label: "Name"
            placeholder: root.store !== null ? root.store.nameHint : ""
            text: root.store !== null ? root.store.draftName : ""
            onEdited: function(text) { if (root.store !== null) root.store.draftName = text }
        }
        Row {
            visible: root.store !== null && root.store.loginApplies
            width: parent.width
            spacing: 12
            Field {
                objectName: "vpnUser"
                width: (parent.width - 12) / 2
                label: "VPN user name"
                text: root.store !== null ? root.store.draftUser : ""
                error: root.problem("user", root.store !== null && (root.store.draftUser !== "" || root.store.draftPassword !== ""))
                onEdited: function(text) { if (root.store !== null) root.store.draftUser = text }
            }
            Field {
                objectName: "vpnPassword"
                width: (parent.width - 12) / 2
                label: "VPN password"
                echoMode: TextInput.Password
                text: root.store !== null ? root.store.draftPassword : ""
                error: root.problem("password", root.store !== null && (root.store.draftUser !== "" || root.store.passwordUsed))
                onEdited: function(text) { if (root.store !== null) root.store.setPassword(text) }
            }
        }
        // The list of VPNs does not carry a port that was saved before, so a correction cannot
        // show it, and what is sent now takes its place: the person is told to enter it again.
        Txt {
            objectName: "vpnPortAgain"
            visible: root.correcting && root.store !== null && root.store.portOffered
            width: parent.width
            text: "If this VPN has a port for faster torrents, enter it again under More options. Elixir cannot show the one saved before."
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
        Btn {
            objectName: "vpnMoreOptions"
            visible: root.store !== null && root.store.portOffered
            variant: "quiet"; size: "small"
            text: root.more ? "Fewer options" : "More options"
            onClicked: root.more = !root.more
        }
        Column {
            objectName: "vpnPortOptions"
            visible: root.more && root.store !== null && root.store.portOffered
            width: parent.width
            spacing: 10
            Txt {
                width: parent.width
                text: "For faster torrents. Leave the port empty if your VPN company did not give you one."
                font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Field {
                objectName: "vpnPort"
                width: 160
                label: "Port number"
                text: root.store !== null ? root.store.draftPort : ""
                error: root.problem("port", root.store !== null && root.store.draftPort !== "")
                onEdited: function(text) { if (root.store !== null) root.store.draftPort = text }
            }
            Row {
                spacing: 12
                Column {
                    spacing: 6
                    Txt { text: "Connection type"; font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2 }
                    Select {
                        objectName: "vpnPortProtocol"
                        width: 190
                        label: "Connection type"
                        options: root.store !== null ? root.store.portProtocolOptions : []
                        value: root.store !== null ? root.store.draftPortProtocol : "tcp"
                        onPicked: function(wanted) { root.store.draftPortProtocol = wanted }
                    }
                }
                Column {
                    spacing: 6
                    Txt { text: "Where the number comes from"; font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2 }
                    Select {
                        objectName: "vpnPortSource"
                        width: 280
                        label: "Where the number comes from"
                        options: root.store !== null ? root.store.portSourceOptions : []
                        value: root.store !== null ? root.store.draftPortSource : "manual"
                        onPicked: function(wanted) { root.store.draftPortSource = wanted }
                    }
                }
            }
        }
        Txt {
            objectName: "vpnSaveProblem"
            visible: text !== ""
            width: parent.width
            text: root.correcting && root.store !== null ? root.store.missingFor("save") : ""
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Txt {
            objectName: "vpnAddProblem"
            visible: text !== ""
            width: parent.width
            text: root.store !== null ? root.store.importing.error : ""
            font.pixelSize: Tokens.fsSmall; color: Tokens.redText
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Item { width: 1; height: 4 }
    }

    // ---- step 3: what the checks found ----
    Column {
        width: root.innerWidth
        visible: root.step === 3
        spacing: 10
        Txt {
            objectName: "vpnResult"
            width: parent.width
            text: root.result !== null ? root.result.words : ""
            font.pixelSize: Tokens.fsControl
            color: root.result !== null && root.result.canUse ? Tokens.text : Tokens.orange
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Column {
            width: parent.width
            Repeater {
                model: root.checked ? root.result.checks : []
                SubRow {
                    id: checkLine
                    required property var modelData
                    required property int index
                    objectName: "vpnCheck:" + modelData.code
                    width: parent.width
                    first: index === 0
                    title: modelData.words
                    StatusWord {
                        anchors.verticalCenter: parent.verticalCenter
                        // A check that could not be run needs a look too; its line says so.
                        text: checkLine.modelData.status === "pass" ? "Passed" : checkLine.modelData.status === "fail" ? "Failed" : "Needs a look"
                        tone: checkLine.modelData.status === "pass" ? "good" : checkLine.modelData.status === "fail" ? "bad" : "attention"
                    }
                }
            }
        }
        Txt {
            objectName: "vpnChangeNote"
            visible: root.result !== null && !root.result.canUse
            width: parent.width
            text: "These settings could not be used. Correct them, or add the VPN again."
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Txt {
            objectName: "vpnUseLater"
            visible: root.store !== null && root.result !== null && root.result.canUse && !root.inUse
                     && root.store.vpnBusy && !(root.switchIsThis && root.store.changing)
            width: parent.width
            text: "Another change to the VPN is under way. You can start using this one when it is done."
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Txt {
            objectName: "vpnUseWords"
            visible: text !== ""
            width: parent.width
            text: {
                if (root.store === null) return ""
                if (!root.switchIsThis) return ""
                if (root.store.switching.busy) return root.store.switching.waiting ? root.store.switching.stillGoing : ""
                if (root.store.switching.error !== "") return root.store.switching.error
                return root.useResult !== null ? root.useResult.words : ""
            }
            font.pixelSize: Tokens.fsSmall
            color: root.switchingThis ? Tokens.text2 : root.inUse ? Tokens.green
                 : root.useResult !== null && root.useResult.state === "unknown" ? Tokens.orange : Tokens.redText
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Txt {
            objectName: "vpnUnsettled"
            visible: root.store !== null && root.store.unsettled && root.result !== null && root.result.canUse && !root.inUse
                     && !root.switchingThis
            width: parent.width
            text: root.store !== null ? root.store.unsettledWords : ""
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Item { width: 1; height: 4 }
    }

    footer: [
        Btn {
            objectName: "vpnCancel"
            visible: root.step === 1 || (root.step === 2 && root.correcting)
            text: "Cancel"
            onClicked: root.close()             // asks first when something was entered
        },
        Btn {
            objectName: "vpnNext"
            visible: root.step === 1
            variant: "primary"; text: "Next"
            onClicked: root.next()
        },
        Btn {
            objectName: "vpnBack"
            visible: root.step === 2 && !root.correcting
            text: "Back"
            enabled: root.store !== null && !root.store.importing.busy
            onClicked: root.chosenStep = 1
        },
        Btn {
            objectName: "vpnAdd"
            visible: root.step === 2
            variant: "primary"
            text: root.store !== null && root.store.importing.busy ? (root.correcting ? "Saving…" : "Adding…")
                                                                  : (root.correcting ? "Save" : "Add")
            busy: root.store !== null && root.store.importing.busy
            onClicked: root.add()
        },
        Btn {
            objectName: "vpnChange"
            visible: root.step === 3 && root.result !== null && !root.result.canUse && !root.store.inUseNow(root.result.id)
            text: "Correct…"
            // Corrects the VPN just saved, in place, instead of making a second one.
            onClicked: {
                if (root.store.correctAdded()) {
                    root.tried = false
                    root.editing = true
                    root.chosenStep = 2
                }
            }
        },
        Btn {
            objectName: "vpnDone"
            visible: root.step === 3
            variant: root.result !== null && root.result.canUse && !root.inUse ? "secondary" : "primary"
            text: "Done"
            enabled: root.store !== null && (!root.store.switching.busy || root.store.switching.waiting)
            onClicked: root.leave()
        },
        Btn {
            objectName: "vpnUseNow"
            visible: root.step === 3 && root.result !== null && root.result.canUse && !root.inUse
            variant: "primary"
            text: root.switchingThis ? "Switching…" : "Use this VPN now…"
            sizeFor: "Use this VPN now…"
            busy: root.switchingThis
            // One change of the VPN at a time, wherever it was started.
            enabled: root.store !== null && (root.switchingThis || !root.store.vpnBusy)
            onClicked: root.useNow()
        }
    ]
}
