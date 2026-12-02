import QtQuick
import ".."

// The Downloads & privacy group: how downloads stay private, two rules for what is downloaded,
// and Elixir's own download apps. Its sections are parts with files of their own.
SettingsPane {
    groupId: "privacy"
    PrivacyProtectionPart {}        // the VPN: whether it is up, which way is in use, the person's own VPNs
    PrivacyDownloadsPart {}         // which saved streams go through the VPN; the language of downloads
    PrivacyDownloadAppsPart {}      // the download apps' speed and how each is doing, for the owner
}
