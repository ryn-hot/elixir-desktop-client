import QtQuick
import ".."

// The inside of "Protect Live TV": the rule for using the VPN, for everyone or for one profile,
// saved as it is changed. It draws only what the store says and asks it for every change:
//   - "For whom": Everyone, then each profile the app can list; choosing only shows that rule
//     and sends nothing. Segments while they fit, else a choice list. Under it, the grey sentence
//     that says the other rule and that the strictest rule that applies always wins.
//   - "When to use the VPN": three choices, the one checked the rule in force (for everyone, the
//     stronger of the server's own default and the rule saved for everyone). "Off" takes the VPN
//     away, so the page's question comes first; the other two are sent at once. With no VPN set
//     up on the server only "Off" can be chosen, and the sentence under the choices says why.
//     Under "Everyone", a choice weaker than the server's own default is greyed and never sent,
//     with one grey line under the choices saying the server's own settings ask for more.
//   - "VPN to use", for a rule that uses one; another VPN is sent at once. Greyed while the store
//     says no VPN can be chosen.
//   - "If the VPN is down, play without it", for "Use the VPN when it works" only; switching it
//     on asks first, switching it off is sent at once. It names the rule's own VPN: while the
//     server does not list that VPN (none set up, said by the sentence under the choices) it is
//     greyed as the VPN choices are, and asks nothing.
//   - the group's last word on a change, at the foot ("Saved", a wait, a refusal), with the
//     server's own code in a closed fold.
// While a change is out its control is busy and the others wait, greyed: the store takes one
// change of the rule at a time. Nothing is drawn before the rule was first read, nor while the
// store says the rule is not drawn (a refusal); while the group's read has failed after a good
// one, what was read stays and the controls wait, greyed: a change needs the number the read gives.
//
//     LiveSetupProtect { store: store; page: page }      page: anything with confirm(question)
Column {
    id: root
    objectName: "liveSetupProtect"
    property var store: null
    property var page: null
    // The choice of "When to use the VPN" whose change is out, and for whom, for its busy mark:
    // the mark stands only on the rule it was asked for, while another person's rule is looked at
    // it is not shown there.
    property string modeAsked: ""
    property string whomAsked: ""

    readonly property var words: store !== null ? store.words : null
    readonly property bool known: store !== null && store.egress !== null && store.egress !== undefined
                                  && Object.keys(store.egress).length > 0
    // Anything of the rule is drawn: it was read, and the store does not leave it out (a refusal).
    readonly property bool drawsRule: known && store.ruleDrawn === true
    // The VPN to use and the switch for playing without it can be changed, by the store's say.
    readonly property bool vpnChoosable: store !== null && store.vpnChoosable === true
    readonly property bool fallbackChoosable: store !== null && store.fallbackChoosable === true
    // The rule was read and the group's read stands: a change can be sent.
    readonly property bool ready: known && store.protectState === "shown"
    readonly property string busyControl: store !== null ? store.protectBusy : ""
    readonly property var rule: store !== null && store.rule ? store.rule : ({ mode: "off", policyId: "", allowFallback: false })
    readonly property var note: store !== null && store.protectNote ? store.protectNote : ({})
    readonly property string noteWords: note.words !== undefined && note.words !== null ? String(note.words) : ""

    // A control may be pressed when a change can be sent and no other change of the rule is out.
    function mayPress(control) {
        return ready && (busyControl === "" || busyControl === control)
    }
    function ask(kind, ctx, then) {
        if (page === null || typeof page.confirm !== "function") {
            return
        }
        var q = words.question(kind, ctx)
        q.accepted = then
        page.confirm(q)
    }
    // A choice for everyone weaker than the server's own default: it could not take effect.
    function weaker(mode) {
        return store !== null && store.weakerModes !== undefined && store.weakerModes !== null
               && store.weakerModes.indexOf(mode) >= 0
    }
    function chooseMode(mode) {
        if (!mayPress("") || rule.mode === mode || weaker(mode)) {
            return
        }
        if (store.weakens("mode", mode)) {
            var listed = store.whomOptions
            var name = store.whom === "" || store.whomIndex >= listed.length ? "" : String(listed[store.whomIndex].label)
            ask("vpnOff", { name: name }, function() { root.sendMode(mode) })
            return
        }
        sendMode(mode)
    }
    function sendMode(mode) {
        modeAsked = mode
        whomAsked = store.whom
        if (!store.setMode(mode)) {
            modeAsked = ""
        }
    }
    function chooseFallback(on) {
        if (!mayPress("") || !fallbackChoosable) {
            return
        }
        if (store.weakens("fallback", on)) {
            ask("fallbackOn", {}, function() { root.store.setFallback(true) })
            return
        }
        store.setFallback(on)
    }

    visible: drawsRule
    width: 376
    height: drawsRule ? implicitHeight : 0
    spacing: 0

    Connections {
        target: root.store
        ignoreUnknownSignals: true
        function onProtectBusyChanged() {
            if (root.store.protectBusy !== "mode") {
                root.modeAsked = ""
            }
        }
    }

    // ---- for whom ----
    Item {
        width: parent.width
        height: whomCol.implicitHeight + 30
        Column {
            id: whomCol
            x: 18; y: 15
            width: parent.width - 36
            spacing: 0
            Txt {
                width: parent.width
                text: root.words ? root.words.whomLabel : ""
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
            }
            Item { width: 1; height: 10 }
            Item {
                width: parent.width
                height: 32
                Segmented {
                    id: whomSegments
                    objectName: "liveSetupWhom"
                    readonly property bool fits: implicitWidth <= parent.width
                    visible: fits
                    options: root.store !== null ? root.store.whomOptions : []
                    index: root.store !== null ? root.store.whomIndex : 0
                    label: root.words ? root.words.whomLabel : ""
                    onPicked: function(i) { root.store.chooseWhom(root.store.whomOptions[i].value) }
                }
                Select {
                    objectName: "liveSetupWhomChoice"
                    visible: !whomSegments.fits
                    width: Math.min(implicitWidth, parent.width)
                    options: root.store !== null ? root.store.whomOptions : []
                    value: root.store !== null ? root.store.whom : ""
                    label: root.words ? root.words.whomLabel : ""
                    menuEdge: "left"
                    keyboardBack: true
                    onPicked: function(value) { root.store.chooseWhom(value) }
                }
            }
            Item { width: 1; height: 10 }
            Txt {
                objectName: "liveSetupWhomSentence"
                width: parent.width
                text: root.store !== null ? root.store.protectLine : ""
                wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
                font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            }
        }
    }

    // ---- when to use the VPN ----
    Item {
        width: parent.width
        height: modeCol.implicitHeight + 26
        Rectangle { x: 18; width: parent.width - 36; height: 1; color: Tokens.hairline }
        Column {
            id: modeCol
            x: 18; y: 15
            width: parent.width - 36
            spacing: 0
            Txt {
                objectName: "liveSetupModeTitle"
                width: parent.width
                text: root.store !== null ? root.store.modeTitle : ""
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
            }
            Item { width: 1; height: 6 }
            Repeater {
                model: [{ mode: "off", name: "off" }, { mode: "prefer_protected", name: "prefer" },
                        { mode: "require_protected", name: "require" }]
                Item {
                    id: choiceRow
                    required property var modelData
                    readonly property bool asking: root.busyControl === "mode" && root.modeAsked === modelData.mode
                                                   && root.store !== null && root.store.whom === root.whomAsked
                    width: modeCol.width
                    height: 32
                    Check {
                        id: choice
                        objectName: "liveSetupMode_" + choiceRow.modelData.name
                        anchors.verticalCenter: parent.verticalCenter
                        radio: true
                        text: !root.words ? "" : choiceRow.modelData.name === "off" ? root.words.modeOff
                            : choiceRow.modelData.name === "prefer" ? root.words.modePrefer : root.words.modeRequire
                        checked: root.rule.mode === choiceRow.modelData.mode
                        busy: choiceRow.asking
                        // Only "Off" can be chosen while no VPN is set up on the server, and no
                        // choice weaker than the server's own default for everyone.
                        enabled: (choiceRow.modelData.mode === "off" || (root.store !== null && !root.store.noVpn))
                                 && !root.weaker(choiceRow.modelData.mode)
                                 && (choiceRow.asking || root.mayPress(""))
                        onAsked: root.chooseMode(choiceRow.modelData.mode)
                    }
                    Spinner {
                        objectName: "liveSetupModeBusy"
                        visible: choiceRow.asking
                        running: visible
                        x: choice.width + 10
                        anchors.verticalCenter: parent.verticalCenter
                        size: 12; color: Tokens.text2
                    }
                }
            }
            Txt {
                objectName: "liveSetupNoVpn"
                visible: root.store !== null && root.store.noVpn
                width: parent.width
                topPadding: 4
                text: root.words ? root.words.noVpn : ""
                wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
                font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            }
            // Why some choices for everyone are greyed: the server's own settings ask for more.
            Txt {
                objectName: "liveSetupServerAsks"
                visible: text !== ""
                width: parent.width
                topPadding: 4
                text: root.store !== null && root.store.serverAsksLine ? root.store.serverAsksLine : ""
                wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
                font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            }
        }
    }

    // ---- the VPN to use ----
    Item {
        visible: root.rule.mode !== "off" && root.store !== null && !root.store.noVpn
        width: parent.width
        height: visible ? vpn.y + vpn.height + 18 : 0
        Rectangle { x: 18; width: parent.width - 36; height: 1; color: Tokens.hairline }
        Column {
            id: vpnWords
            x: 18; y: 15
            width: parent.width - 36
            spacing: 3
            Txt {
                width: parent.width
                text: root.words ? root.words.vpnHeading : ""
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
            }
            // A real server says its VPN is not ready only while none is set up, and then this
            // part is not drawn: the line says only how a VPN that is there stands.
            Txt {
                objectName: "liveSetupVpnLine"
                visible: root.store !== null && root.store.vpnLine !== "" && root.store.vpnLineTone !== "attention"
                width: parent.width
                text: root.store !== null ? root.store.vpnLine : ""
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            }
        }
        Select {
            id: vpn
            objectName: "liveSetupVpn"
            x: 18
            y: Math.max(66, vpnWords.y + vpnWords.height + 12)
            width: Math.min(200, parent.width - 36)
            options: root.store !== null ? root.store.vpns : []
            value: root.rule.policyId
            busy: root.busyControl === "vpn"
            enabled: busy || (root.mayPress("") && root.vpnChoosable)
            label: root.words ? root.words.vpnHeading : ""
            menuEdge: "left"
            keyboardBack: true
            onPicked: function(value) {
                if (root.mayPress("") && root.vpnChoosable) {
                    root.store.setVpn(value)
                }
            }
        }
    }

    // ---- playing without the VPN while it is down ----
    Item {
        visible: root.rule.mode === "prefer_protected"
        width: parent.width
        height: visible ? Math.max(72, fallbackWords.implicitHeight + 26) : 0
        Rectangle { x: 18; width: parent.width - 36; height: 1; color: Tokens.hairline }
        Column {
            id: fallbackWords
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 36 - fallback.width - 16
            spacing: 3
            Txt {
                width: parent.width
                text: root.words ? root.words.fallback : ""
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
            }
            Txt {
                objectName: "liveSetupFallbackHelp"
                width: parent.width
                text: root.words ? root.words.fallbackHelp : ""
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            }
        }
        Toggle {
            id: fallback
            objectName: "liveSetupFallback"
            anchors.right: parent.right; anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            checked: root.rule.allowFallback === true
            busy: root.busyControl === "fallback"
            enabled: busy || (root.mayPress("") && root.fallbackChoosable)
            label: root.words ? root.words.fallback : ""
            onAsked: function(wanted) { root.chooseFallback(wanted) }
        }
    }

    // ---- the last word on a change ----
    Item {
        visible: root.noteWords !== ""
        width: parent.width
        height: visible ? protectNote.height + 26 : 0
        Rectangle { x: 18; width: parent.width - 36; height: 1; color: Tokens.hairline }
        LiveSetupWarning.Note {
            id: protectNote
            objectName: "liveSetupProtectNote"
            x: 18; y: 13
            width: parent.width - 36
            words: root.noteWords
            tone: root.note.tone ? String(root.note.tone) : "calm"
            foldRows: root.note.foldRows ? root.note.foldRows : []
            foldWords: root.store !== null ? root.store.text : null
            textName: "liveSetupProtectNoteText"
            toggleName: "liveSetupProtectNoteFold"
        }
    }
}
