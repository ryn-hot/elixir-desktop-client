import QtQuick
import ".."

// What this server's own hardware can do: use its graphics card to keep playback smooth, and
// run its own AI to pick the right anime episodes. Both are what the server reports; the one
// thing a person can change is "Use it anyway", the anime AI on a server too slow for it.
//
// Each row shows once the server has answered for it, and asks only while this part is in
// sight. The detail of every graphics card is in Advanced.
SettingsPart {
    id: root
    readonly property Item store: page !== null ? page.abilities : null

    // Asks for what the rows show, for the rows this person may see.
    function load() {
        if (store === null) {
            return
        }
        if (graphicsRow.allowed) {
            store.loadGraphics()
        }
        if (animeRow.allowed) {
            store.loadAnime()
        }
    }
    // The first time the part comes into sight, `shown()` arrives before `page` and the rows'
    // `allowed` have caught up with the pane, so the asking waits for the next turn.
    onShown: Qt.callLater(root.load)
    // Rights to the graphics card that arrive while the part is in sight (signing in again,
    // another profile) ask then: the session's change can come after the sign-in's.
    readonly property bool graphicsAllowed: graphicsRow.allowed
    onGraphicsAllowedChanged: if (graphicsAllowed && showing && store !== null) store.loadGraphics()
    // As on the classic screen: after signing in again, everything again; when the session
    // changes (another profile, other rights), the anime state again.
    Connections {
        target: apiClient
        enabled: root.showing
        function onAuthTokenChanged() { if (String(apiClient.authToken || "") !== "") root.load() }
        function onSessionStateChanged() { if (root.store !== null && animeRow.allowed) root.store.loadAnime() }
    }

    LoadNotice {
        objectName: "graphicsLoadNotice"
        loading: graphicsRow.allowed && root.store !== null && root.store.graphicsLoading
        failed: graphicsRow.allowed && root.store !== null && root.store.graphicsFailed && !root.store.graphicsLoaded
        loadingWords: "Checking the server's graphics card…"
        failedWords: "Could not check the server's graphics card."
        detail: root.store !== null ? root.store.graphicsFailure : ""
        onAgain: root.store.loadGraphics()
    }
    LoadNotice {
        objectName: "animeLoadNotice"
        loading: animeRow.allowed && root.store !== null && root.store.animeLoading
        failed: animeRow.allowed && root.store !== null && root.store.animeFailed && !root.store.animeLoaded
        loadingWords: "Checking smarter anime matching…"
        failedWords: "Could not check smarter anime matching."
        detail: root.store !== null ? root.store.animeFailure : ""
        onAgain: root.store.loadAnime()
    }

    SettingsSection {
        name: "what-this-server-can-do"
        Setting {
            id: graphicsRow
            name: "server.graphics"
            when: root.store !== null && root.store.graphicsLoaded
            ask: checkAsk
            ownProgress: true
            // A status of a word or two sits beside the button. A whole sentence would squeeze the
            // row's own words into a narrow column, so it goes under them, before what to fix.
            readonly property string status: root.store !== null ? String(root.store.graphicsStatus || "") : ""
            readonly property string fix: root.store !== null ? String(root.store.graphicsFix || "") : ""
            readonly property bool shortStatus: status.length <= 24
            detail: shortStatus ? fix : fix !== "" ? status + ". " + fix : status + "."
            detailTone: root.store !== null && root.store.graphicsTone === "attention" ? "attention"
                      : root.store !== null && root.store.graphicsTone === "good" && !shortStatus ? "good" : ""
            // The server runs a few commands to answer, which can take some seconds. It reads
            // again what it found when it started; it does not test its cards again.
            Ask {
                id: checkAsk
                failWords: "Could not check."
                patience: 8000
                stillGoing: "The server is still checking its graphics card."
            }
            StatusWord {
                objectName: "graphicsStatus"
                y: 7
                visible: text !== "" && graphicsRow.shortStatus
                text: graphicsRow.status
                tone: root.store !== null ? root.store.graphicsTone : "quiet"
            }
            Btn {
                objectName: "graphicsCheckAgain"
                text: checkAsk.busy ? "Checking…" : "Check again"
                sizeFor: "Checking…"
                busy: checkAsk.busy
                done: checkAsk.done
                onClicked: checkAsk.run(function() { root.store.checkGraphics() })
            }
        }
        Setting {
            id: animeRow
            name: "server.anime"
            when: root.store !== null && root.store.animeLoaded && !root.store.animeRefused
            detail: root.store !== null ? root.store.animeDetail : ""
            StatusWord {
                objectName: "animeStatus"
                visible: text !== ""
                text: root.store !== null ? root.store.animeStatus : ""
                tone: root.store !== null ? root.store.animeTone : "quiet"
            }
        }
        Setting {
            id: anywayRow
            name: "server.anime-anyway"
            when: root.store !== null && root.store.animeLoaded && !root.store.animeRefused && root.store.anywayShown
            ask: anywayAsk
            // The server's own warning, and a note when the switch makes no difference.
            detail: root.store === null ? ""
                    : root.store.anywayNote !== "" ? root.store.anywayWarning + " " + root.store.anywayNote
                    : root.store.anywayWarning
            // What was asked for, to tell a refusal inside a good answer from a change.
            property bool wanted: false
            // The server starts or puts away its AI before it answers.
            Ask {
                id: anywayAsk
                failWords: "Could not save."
                patience: 8000
                stillGoing: "The server is still switching it. This can take a while."
                judge: function(result) {
                    return root.store !== null && root.store.anywayOn !== anywayRow.wanted ? "The server did not change it." : ""
                }
            }
            Toggle {
                objectName: "animeAnywaySwitch"
                label: anywayRow.title
                checked: root.store !== null && root.store.anywayOn
                busy: anywayAsk.busy; working: anywayAsk.slow
                onAsked: function(wanted) {
                    anywayRow.wanted = wanted
                    anywayAsk.run(function() { root.store.setUseAnyway(wanted) })
                }
            }
        }
    }
}
