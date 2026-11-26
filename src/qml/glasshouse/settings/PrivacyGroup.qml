import QtQuick
import ".."

// The Downloads & privacy group: how downloads stay private, and two rules for what is
// downloaded. Its sections are parts with files of their own.
SettingsPane {
    groupId: "privacy"
    PrivacyProtectionPart {}        // the VPN: whether it is up, which way is in use, the person's own VPNs
    PrivacyDownloadsPart {}         // which saved streams go through the VPN; the language of downloads
}
