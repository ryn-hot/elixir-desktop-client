import QtQuick
import ".."
import "../addons"

// The Download apps section of Downloads & privacy, for the person who runs the server: how hard
// Elixir's own download apps work (the server's own speed choices, sent at once), and how each of
// them is doing. The page's store reads while the group is in sight, again every fifteen seconds.
// Someone who does not run the server is told so in one line on both rows, with no control. A
// server that cannot tell yet who runs it shows the same orange panel as the add-on store's rows,
// with the command and "Check again", in place of the rows.
//
// The speed is also on each download app's own page, where the server keeps it as well.
SettingsPart {
    id: root
    objectName: "privacyDownloadAppsPart"
    readonly property Item store: page !== null ? page.downloadApps : null
    readonly property bool wanted: speedRow.allowed
    readonly property string phase: store !== null ? store.phase : ""
    readonly property bool refused: phase === "notOwner" || phase === "ownerNotTold"
    readonly property bool ownerNotTold: phase === "ownerNotTold"
    readonly property bool shows: store !== null && store.showing
    // Someone who does not run the server: the words of the add-on pages' panel, as one line.
    readonly property string refusedWords: phase === "notOwner" ? addonsWords.panel(phase).text : ""
    AddonsText { id: addonsWords }

    // The page's store reads only while this part is in sight.
    Binding {
        target: root.page
        when: root.page !== null
        property: "downloadAppsInSight"
        value: root.showing
        restoreMode: Binding.RestoreBindingOrValue
    }

    readonly property string loadingWords: store !== null ? store.loadingWords : ""

    LoadNotice {
        objectName: "downloadAppsNotice"
        loading: root.wanted && (root.phase === "loading" || (root.phase === "failed" && root.store.readTicket !== 0))
        failed: root.wanted && root.phase === "failed"
        loadingWords: root.loadingWords
        // The store has put the reason in plain words already.
        failedWords: root.store === null ? "" : root.store.failure !== "" ? root.store.failedWords + " " + root.store.failure
                                                                           : root.store.failedWords
        detail: ""
        onAgain: root.store.checkAgain()
    }

    SettingsSection {
        name: "download-apps"
        Setting {
            id: speedRow
            name: "privacy.speed"
            when: root.shows || root.refused
            stacked: root.ownerNotTold
            ask: speedAsk
            detail: root.ownerNotTold ? ""
                  : root.refused ? root.refusedWords
                  : root.store === null ? ""
                  : [root.store.speedLine(root.store.profile), root.store.pending > 0 ? root.store.pendingLine : ""]
                        .filter(function(one) { return one !== "" }).join(" ")
            Ask {
                id: speedAsk
                failWords: root.store !== null ? root.store.couldNotChange : ""
                patience: 15000
                limit: root.store !== null ? root.store.writeLimit : 30000
                doneFor: 2200
            }
            Segmented {
                objectName: "downloadSpeedChoice"
                visible: !root.refused
                anchors.verticalCenter: parent.verticalCenter
                label: speedRow.title
                options: root.store !== null ? root.store.labels : []
                index: root.store !== null ? root.store.index : -1
                busy: speedAsk.busy
                enabled: root.shows && (!root.store.writing || speedAsk.busy)
                onPicked: function(i) {
                    if (i !== root.store.index && i >= 0 && i < root.store.options.length) {
                        root.store.setSpeed(speedAsk, root.store.options[i].id)
                    }
                }
            }
            AddonsPanel {
                visible: root.ownerNotTold
                kind: root.ownerNotTold ? root.phase : ""
                text: addonsWords
                buttonName: "downloadAppsPanelButton"
                width: Math.min(speedRow.innerWidth, 560)
                busy: root.store !== null && root.store.readTicket !== 0
                onClicked: if (root.store !== null) root.store.checkAgain()
            }
        }
        Setting {
            id: appsRow
            name: "privacy.download-apps"
            when: root.shows || root.phase === "notOwner"
            stacked: !root.refused
            detail: root.refusedWords
            Column {
                objectName: "downloadAppsList"
                visible: !root.refused
                width: appsRow.innerWidth
                Txt {
                    objectName: "downloadAppsEmpty"
                    visible: root.store !== null && root.store.count === 0
                    width: parent.width; topPadding: 4; bottomPadding: 4
                    text: root.store !== null ? root.store.emptyWords : ""
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
                Repeater {
                    model: root.store !== null ? root.store.apps : null
                    // One download app. The wrapper holds the model's values, since a SubRow has
                    // its own `detail`.
                    Item {
                        id: app
                        required property int index
                        required property string instanceId
                        required property string name
                        required property string word
                        required property string tone
                        required property string line
                        objectName: "downloadApp:" + instanceId
                        width: parent ? parent.width : 0
                        height: sub.height
                        SubRow {
                            id: sub
                            width: parent.width
                            first: app.index === 0
                            title: app.name
                            detail: app.line
                            StatusWord {
                                anchors.verticalCenter: parent.verticalCenter
                                text: app.word
                                tone: app.tone
                            }
                        }
                    }
                }
            }
        }
    }
}
