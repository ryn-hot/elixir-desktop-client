import QtQuick
import ".."

// The add-on store's own connection, kept as today's block until add-ons are rebuilt. The block
// asks the server again every five seconds while it can be seen, so it is made only while this
// part is in sight and its row is shown, and it is let go as soon as either stops. It sits in the
// frame for kept classic blocks, since it is drawn in the classic style.
SettingsPart {
    id: root
    // Said above the block. Its buttons act at once (one of them disconnects the store's VPN),
    // and only its choices wait for its own Save button.
    readonly property string keptWords: "This part still has the classic look and works as it did: its buttons act at once, and its choices are saved with its own Save button."
    readonly property string notAllowedWords: "This account cannot change the add-on store's connection."
    // The classic block: a file's address, or a Component a test hands in.
    property var storeBlock: Qt.resolvedUrl("../../views/MarketplaceSettingsView.qml")

    SettingsSection {
        name: "the-add-on-store"
        Setting {
            id: storeRow
            name: "sources.store"
            stacked: true
            KeptBlock {
                objectName: "storeFrame"
                width: storeRow.innerWidth
                block: root.storeBlock
                active: root.showing && storeRow.shown
                words: root.keptWords
                refusedWords: root.notAllowedWords
            }
        }
    }
}
