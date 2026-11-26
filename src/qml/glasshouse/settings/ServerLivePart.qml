import QtQuick
import ".."

// Live TV, kept as it is until Live TV is rebuilt: a way into today's Live TV set-up, and
// today's block that says whether the server fetches Live TV streams through the VPN.
//
// The block does not load its own state; the classic screen did that for it, and so does this
// part: when it comes into sight, after signing in again and when the session changes, for the
// owner who may manage Live TV and change settings. The block is made only while the part is in
// sight. Both classic files are named here so that a test can hand in stand-ins.
SettingsPart {
    id: root
    property url liveSetupSource: Qt.resolvedUrl("../../views/LiveAdminView.qml")
    property url liveBlockSource: Qt.resolvedUrl("../../views/LiveNetworkSettingsView.qml")

    function loadLive() {
        if (protectRow.allowed) {
            apiClient.fetchLiveEgressStatus()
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
            Btn {
                objectName: "liveSetupOpen"
                text: "Set up…"
                enabled: root.page !== null && root.page.stackView !== null && root.page.stackView !== undefined
                // Pushed exactly as the classic screen pushes it.
                onClicked: root.page.stackView.push(root.liveSetupSource, { stackView: root.page.stackView })
            }
        }
        Setting {
            id: protectRow
            name: "server.live-protect"
            stacked: true
            // The classic block, in the frame every kept block has. It keeps its own look and its
            // own "Refresh" and messages, and is made only while the row is in sight.
            KeptBlock {
                id: frame
                objectName: "liveProtectFrame"
                width: protectRow.innerWidth
                active: root.showing && protectRow.shown
                block: root.liveBlockSource
                words: "This part still has the classic look. Its changes are saved with its own Save button."
            }
        }
    }
}
