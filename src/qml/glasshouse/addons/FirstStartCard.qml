import QtQuick
import QtQuick.Effects
import ".."

// The first start's card, in Welcome's glass over the hills: the Glass Drop, "Add-ons", one
// sentence, and then one of three forms. The choices: the safe connection (only where the server
// uses it), helping run the store, and the data limit, as Settings' rows, with "Nothing is
// installed without you.", Continue and Not now. The refused form: the add-on pages' panel for a
// server that cannot tell yet who runs it, with "Check again", and Not now. The failed form: what
// went wrong, "Try again", and Not now.
//
// It holds no state: what it shows and what its controls do are the page's (FirstStartPage).
Item {
    id: card
    objectName: "firstStartCard"
    property Item page: null
    property Item ground: null              // the page's hills: what the glass blurs
    readonly property var text: page.text
    readonly property string form: page.form
    readonly property Item store: page.store

    width: Math.min(560, parent.width - 32)
    height: body.implicitHeight + 34 + 26
    x: Math.round((parent.width - width) / 2)
    y: Math.max(24, Math.round((parent.height - height) / 2) - 6)

    // ---- the glass, as drawn ----
    Rectangle {
        anchors.fill: parent; radius: 24; color: "black"; opacity: 0.9
        // the shadow needs the graphics card
        layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: MultiEffect {
            shadowEnabled: true; shadowColor: "black"; shadowOpacity: 0.55; shadowBlur: 1.0
            blurMax: 64; shadowVerticalOffset: 24
        }
    }
    Glass {
        anchors.fill: parent; source: card.ground; radius: 24
        tint: Qt.rgba(0.085, 0.095, 0.125, 0.66); saturation: 0.6; downscale: 3
    }
    Rectangle {
        anchors.fill: parent; radius: 24
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.07) }
            GradientStop { position: 0.42; color: Qt.rgba(1, 1, 1, 0.0) }
        }
    }

    Column {
        id: body
        x: 32; y: 34
        width: parent.width - 64
        spacing: 0

        BrandMark { size: 56; anchors.horizontalCenter: parent.horizontalCenter }
        Item { width: 1; height: 12 }
        Txt {
            objectName: "firstStartTitle"
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: card.text.firstTitle
            font.pixelSize: 26; font.weight: Font.Bold; font.letterSpacing: -0.4
        }
        Item { width: 1; height: 8 }
        Txt {
            objectName: "firstStartLine"
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
            text: card.text.firstLine
            font.pixelSize: Tokens.fsBody; color: Tokens.text2
        }
        Item { width: 1; height: 22 }

        // ---- the choices ----
        Group {
            objectName: "firstStartChoices"
            visible: card.form === "card"
            width: parent.width
            SettingsRow {
                objectName: "firstStartVpn"
                width: parent.width
                shown: card.page.showVpn
                title: card.text.vpnTitle
                help: card.text.firstVpnHelp
                ask: card.page.vpnAsk
                Toggle {
                    id: vpnSwitch
                    objectName: "firstStartVpnSwitch"
                    label: card.text.vpnTitle
                    checked: card.page.draftVpn
                    busy: card.page.vpnAsk.busy || card.store.preparing
                    working: card.page.vpnAsk.slow
                    enabled: !card.page.saving || vpnSwitch.busy
                    onAsked: function(wanted) { card.page.askVpn(wanted) }
                }
            }
            SettingsRow {
                objectName: "firstStartHelp"
                width: parent.width
                title: card.text.helpTitle
                help: card.text.helpHelp
                detail: card.page.serverSaidOn ? card.text.alwaysOnLine : ""
                Column {
                    spacing: 4
                    Segmented {
                        objectName: "firstStartHelpChoice"
                        label: card.text.helpTitle
                        options: card.text.helpChoices
                        index: card.page.draftHelp
                        enabled: !card.page.saving
                        onPicked: function(i) { card.page.draftHelp = i }
                    }
                    Btn {
                        objectName: "firstStartHelpMeans"
                        anchors.right: parent.right
                        variant: "quiet"; size: "small"
                        text: card.text.whatThisMeans
                        Accessible.name: text
                        onClicked: card.page.offerTerms("help", true, "", null)
                    }
                }
            }
            SettingsRow {
                objectName: "firstStartLimit"
                width: parent.width
                last: true
                title: card.text.limitTitle
                help: card.text.limitHelp
                Segmented {
                    objectName: "firstStartLimitChoice"
                    label: card.text.limitTitle
                    options: card.text.limitChoices
                    padH: 11
                    index: card.page.draftLimit
                    enabled: !card.page.saving
                    onPicked: function(i) { card.page.draftLimit = i }
                }
            }
        }
        Item { visible: card.form === "card"; width: 1; height: 16 }
        Row {
            visible: card.form === "card"
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 7
            Icon { name: "shield-check"; size: 14; strokeWidth: 2.0; color: Tokens.text3; anchors.verticalCenter: parent.verticalCenter }
            Txt {
                objectName: "firstStartNothingInstalled"
                anchors.verticalCenter: parent.verticalCenter
                text: card.text.nothingInstalled
                font.pixelSize: Tokens.fsSmall; color: Tokens.text3
            }
        }
        Item { visible: card.form === "card"; width: 1; height: 20 }
        Btn {
            objectName: "firstStartContinue"
            visible: card.form === "card"
            width: parent.width
            variant: "primary"; size: "large"; glow: true
            text: card.page.continueAsk.busy || card.page.vpnAsk.busy || card.page.savedThen ? card.text.continueBusy
                : card.page.vpnFailed ? card.text.continueWithout : card.text.continueWords
            busy: card.page.saving
            onClicked: card.page.continueNow()
        }
        // Why Continue did not work; for a change made elsewhere, "Look again".
        Item { visible: card.form === "card" && foot.shown; width: 1; height: 10 }
        ActionLine {
            id: foot
            objectName: "firstStartFoot"
            visible: card.form === "card" && shown
            width: parent.width
            text: card.page.addonsText
            ask: card.page.conflict ? null : card.page.continueAsk
            words: card.page.conflict ? card.text.firstChangedElsewhere : ""
            tone: "attention"
            wordsBusy: card.page.lookingAgain
            buttonWords: card.page.lookingAgain ? "" : card.text.lookAgain
            buttonName: "firstStartLookAgain"
            onButtonPressed: card.page.lookAgain()
        }

        // ---- refused: the server cannot tell yet who runs it ----
        AddonsPanel {
            visible: card.form === "refused"
            width: parent.width
            kind: "ownerNotTold"
            text: card.page.addonsText
            buttonName: "firstStartPanelButton"
            busy: card.store.readTicket !== 0
            onClicked: card.page.checkAgain()
        }

        // ---- failed: the store could not be checked ----
        Column {
            visible: card.form === "failed"
            width: parent.width
            spacing: 0
            Txt {
                objectName: "marketplaceSetupFailure"
                width: parent.width; horizontalAlignment: Text.AlignHCenter
                text: card.text.failedWords
                font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Item { width: 1; height: 6 }
            Txt {
                objectName: "firstStartFailureReason"
                visible: text !== ""
                width: parent.width; horizontalAlignment: Text.AlignHCenter
                text: String(card.store.failure || "")
                font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
            }
            Item { width: 1; height: 16 }
            Btn {
                objectName: "marketplaceSetupRetry"
                anchors.horizontalCenter: parent.horizontalCenter
                variant: "secondary"
                text: card.page.addonsText.tryAgainWords
                busy: card.store.readTicket !== 0
                onClicked: card.store.checkAgain()
            }
        }

        Item { width: 1; height: card.form === "card" ? 8 : 16 }
        Btn {
            objectName: "marketplaceSetupLater"
            anchors.horizontalCenter: parent.horizontalCenter
            variant: "quiet"
            text: card.text.notNow
            enabled: !card.page.saving
            onClicked: card.page.notNow()
        }
    }
}
