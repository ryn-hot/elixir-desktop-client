import QtQuick
import ".."

// Live TV: two rows, each one button. "Set up Live TV…" opens Live TV set-up; "Protect Live TV"
// says the rule for everyone, in the words of its choice on that page, and opens the page there.
//
// The word of "Protect Live TV" comes from the Settings page's keeper of Live TV set-up. The part
// asks the keeper to read the protection's state when it comes into sight, after signing in again
// and when the session changes, for the owner who may manage Live TV and change settings: the
// only person the server tells it to. With Live TV switched off on the server both rows say so,
// in the words Live TV's own page uses, and "Protect Live TV" opens nothing.
SettingsPart {
    id: root
    readonly property var keeper: page !== null ? page.liveSetupKeeper : null
    readonly property bool liveOff: keeper !== null && keeper !== undefined && keeper.liveOff
    readonly property string offHelp: !liveOff ? ""
                                     : keeper.offLine !== "" ? keeper.offText + " " + keeper.offLine : keeper.offText
    // Whether "Protect Live TV" can be pressed. Kept here, not bound, so that the row can hand
    // the keyboard on BEFORE it stops being pressable: a row that holds the keyboard cannot
    // leave the Tab order, and would keep it with no ring and no key doing anything.
    property bool protectPressable: !liveOff
    onLiveOffChanged: {
        if (liveOff && protectRow.activeFocus && root.page !== null) {
            // As after Back: the Settings page itself, with no control ringed.
            root.page.forceActiveFocus()
        }
        protectPressable = !liveOff
    }

    function loadLive() {
        if (protectRow.allowed && root.page !== null) {
            root.page.liveSetupKeeper.read()
        }
    }
    // The first time the part comes into sight, `shown()` arrives before `page` and the row's
    // `allowed` have caught up with the pane, so the asking waits for the next turn.
    onShown: Qt.callLater(root.loadLive)
    Connections {
        target: apiClient
        enabled: root.showing
        function onAuthTokenChanged() { if (String(apiClient.authToken || "") !== "") root.loadLive() }
        function onSessionStateChanged() { root.loadLive() }
    }

    SettingsSection {
        name: "live-tv"
        Setting {
            id: setupRow
            name: "server.live-setup"
            pressable: true
            help: root.liveOff ? root.offHelp : entry.help
            onActivated: if (root.page !== null) root.page.openLiveSetup("")
        }
        Setting {
            id: protectRow
            name: "server.live-protect"
            pressable: root.protectPressable
            help: root.liveOff ? root.keeper.offText : entry.help
            status: root.keeper !== null && root.keeper !== undefined ? root.keeper.protectWord : ""
            statusTone: root.keeper !== null && root.keeper !== undefined && root.keeper.protectTone !== "" ? root.keeper.protectTone : "good"
            onActivated: if (root.page !== null) root.page.openLiveSetup("protect")
        }
    }
}
