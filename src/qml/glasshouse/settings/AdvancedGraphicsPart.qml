import QtQuick
import ".."

// The graphics card check, for when playback is not smooth: each graphics card the server
// tested, how it was tested, how it went and what to do about it, problems first. The short
// version is under This server; this is the same answer in full.
SettingsPart {
    id: root
    readonly property Item store: page !== null ? page.abilities : null

    function load() {
        if (store !== null && checkRow.allowed) {
            store.loadGraphics()
        }
    }
    // The first time the part comes into sight, `shown()` arrives before `page` and the row's
    // `allowed` have caught up with the pane, so the asking waits for the next turn.
    onShown: Qt.callLater(root.load)
    // Rights that arrive while the part is in sight (signing in, another profile) ask then.
    readonly property bool allowed: checkRow.allowed
    onAllowedChanged: if (allowed && showing) load()
    Connections {
        target: apiClient
        enabled: root.showing
        function onAuthTokenChanged() { if (String(apiClient.authToken || "") !== "") root.load() }
    }

    LoadNotice {
        objectName: "chipsLoadNotice"
        loading: checkRow.allowed && root.store !== null && root.store.graphicsLoading
        failed: checkRow.allowed && root.store !== null && root.store.graphicsFailed && !root.store.graphicsLoaded
        loadingWords: "Checking the server's graphics card…"
        failedWords: "Could not check the server's graphics card."
        detail: root.store !== null ? root.store.graphicsFailure : ""
        onAgain: root.store.loadGraphics()
    }

    SettingsSection {
        name: "graphics-card"
        Setting {
            id: checkRow
            name: "advanced.graphics-check"
            when: root.store !== null && root.store.graphicsLoaded
            stacked: true
            Column {
                objectName: "chipList"
                width: checkRow.innerWidth
                Txt {
                    objectName: "chipsEmpty"
                    visible: root.store !== null && root.store.chipCount === 0 && text !== ""
                    width: parent.width
                    text: root.store !== null ? root.store.chipsEmptyWords : ""
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
                Repeater {
                    model: root.store !== null ? root.store.chips : null
                    SubRow {
                        id: chip
                        required property int index
                        required property string key
                        required property string name
                        required property string how
                        required property string result
                        required property string tone
                        required property string advice
                        required property string driver
                        required property string checked
                        required property bool old
                        objectName: "chip:" + key
                        width: checkRow.innerWidth
                        first: index === 0
                        title: name
                        // What to do about it, and whether the result may be old, come first;
                        // how and when it was tested is a detail few people need.
                        detail: [advice, old ? "This result may be out of date." : ""].filter(function(one) { return one !== "" }).join(" ")
                        fine: [how, driver].filter(function(one) { return one !== "" }).join(" · ")
                        StatusWord {
                            objectName: "chipResult:" + chip.key
                            text: chip.result
                            tone: chip.tone
                        }
                    }
                }
            }
        }
    }
}
