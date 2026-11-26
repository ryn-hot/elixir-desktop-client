import QtQuick
import ".."

// The Advanced group: for when something needs fixing, and a few settings only experts change.
// Its sections are parts with files of their own.
SettingsPane {
    groupId: "advanced"
    AdvancedVpnPart {}              // the VPN's checks, its recent changes, the repair, the torrent port
    AdvancedDownloadsPart {}        // the app and folder each kind of download uses
    AdvancedPlayingPart {}          // the person's own videos playing now
    AdvancedGraphicsPart {}         // each graphics chip the server tested
    AdvancedAppPart {}              // the online account's address; what this computer can play
}
