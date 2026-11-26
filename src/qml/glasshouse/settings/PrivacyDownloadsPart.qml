import QtQuick
import ".."

// The Downloads section of Downloads & privacy: which files saved from streams go through the
// VPN, and which spoken language to look for when Elixir picks a download.
//
// Both are kept in one record on the server with where new titles come from (FindStore). The
// rows show once that record is in. The store owns both saves, one at a time, since the answer
// to each is the whole record. The language is sent with the whole record, so a failed save of
// it is told to every row it touched, here and in Add-ons & sources.
SettingsPart {
    id: root
    readonly property Item store: page !== null ? page.find : null
    readonly property bool ready: store !== null && store.loaded
    // Someone who may see neither row asks for nothing and is shown no notice.
    readonly property bool wanted: streamsRow.allowed || languageRow.allowed
    // Asked for each time the part comes into sight. The first time, `shown()` can come before
    // the part and its rows have learnt of the page (and so of the store and of who may see the
    // rows), so each of those arriving is a time to ask too.
    // The record only: these rows show no add-on names.
    function ask() { if (store !== null && wanted && showing) store.loadRecord() }
    onShown: ask()
    onStoreChanged: ask()
    onWantedChanged: ask()

    LoadNotice {
        loading: root.wanted && root.store !== null && root.store.loading
        failed: root.wanted && root.store !== null && root.store.failed && !root.store.loaded
        loadingWords: "Loading the rules for downloads…"
        failedWords: "Could not load the rules for downloads."
        detail: root.store !== null ? root.store.failure : ""
        onAgain: root.store.loadRecord()
    }
    // Asking for the record again after a save did not get an answer: the rows wait meanwhile.
    LoadNotice {
        objectName: "checkNotice"
        loading: root.store !== null && root.store.checkFailed && root.store.loadTicket !== 0
        failed: root.wanted && root.store !== null && root.store.loaded && root.store.checkFailed
        failedWords: root.store !== null ? root.store.checkFailedWords : ""
        detail: root.store !== null ? root.store.checkFailure : ""
        onAgain: root.store.refresh()
    }

    SettingsSection {
        name: "downloads"
        Setting {
            id: streamsRow
            name: "privacy.streams"
            when: root.ready
            ask: root.store !== null ? root.store.streamsSaving : null
            Select {
                objectName: "streamsChoice"
                width: 300
                label: streamsRow.title
                options: root.store !== null ? root.store.streamOptions : []
                value: root.store !== null ? root.store.streams : undefined
                busy: root.store !== null && root.store.recordBusy
                onPicked: function(wanted) { root.store.setStreams(wanted) }
            }
        }
        Setting {
            id: languageRow
            name: "privacy.language"
            when: root.ready
            stacked: true
            ask: root.store !== null ? root.store.languageSaving : null
            // A failed save of the shared record that this row did not make.
            detail: root.store !== null ? root.store.recordProblems.language : ""
            detailTone: "bad"
            // The ticks count only while one of the two "Prefer" choices is in use.
            readonly property bool anyLanguage: root.store !== null && root.store.languageMode === "off"
            // The choice can be opened only when there is something else it may change to.
            readonly property bool modeOpen: {
                if (root.store === null) {
                    return false
                }
                var options = root.store.languageModeOptions
                for (var i = 0; i < options.length; ++i) {
                    if (options[i].value !== root.store.languageMode && root.store.canChooseMode(options[i].value)) {
                        return true
                    }
                }
                return false
            }
            Column {
                objectName: "languageChoices"
                width: languageRow.innerWidth
                spacing: 14
                Row {
                    spacing: 12
                    Select {
                        id: modeChoice
                        objectName: "languageMode"
                        // The choices are long; a pop-up keeps them whole at every window width.
                        width: Math.min(languageRow.innerWidth, 390)
                        label: languageRow.title
                        options: root.store !== null ? root.store.languageModeOptions : []
                        value: root.store !== null ? root.store.languageMode : undefined
                        enabled: languageRow.modeOpen
                        busy: root.store !== null && root.store.recordBusy
                        onPicked: function(wanted) { root.store.setLanguageMode(wanted) }
                    }
                    Txt {
                        objectName: "languageModeWhy"
                        visible: root.store !== null && root.store.tickCount === 0
                        width: Math.max(0, languageRow.innerWidth - modeChoice.width - 12)
                        anchors.verticalCenter: modeChoice.verticalCenter
                        text: root.store !== null ? root.store.tickFirstWords : ""
                        font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                    }
                }
                Column {
                    objectName: "languageTicks"
                    width: parent.width
                    spacing: 10
                    // Dimmed, not hidden, under "Any language": the person sees what they would
                    // be choosing, and can tick one before choosing "Prefer these".
                    opacity: languageRow.anyLanguage ? 0.55 : 1
                    Txt {
                        objectName: "languageTicksIdle"
                        visible: languageRow.anyLanguage
                        width: parent.width
                        text: "These are used once you choose Prefer these."
                        font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                    }
                    Repeater {
                        model: root.store !== null ? root.store.tickChoices : []
                        Row {
                            id: tickLine
                            required property var modelData
                            readonly property string key: String(modelData.key)
                            readonly property bool locked: root.store !== null && !root.store.canUntick(key)
                            spacing: 12
                            Check {
                                id: tick
                                objectName: "languageTick:" + tickLine.key
                                text: String(tickLine.modelData.label)
                                checked: root.store !== null && root.store.ticks[tickLine.key] === true
                                enabled: !tickLine.locked
                                busy: root.store !== null && root.store.recordBusy
                                onAsked: function(wanted) { root.store.setTick(tickLine.key, wanted) }
                            }
                            Txt {
                                objectName: "languageTickWhy:" + tickLine.key
                                visible: tickLine.locked
                                anchors.verticalCenter: tick.verticalCenter
                                text: root.store !== null ? root.store.keepOneWords : ""
                                font.pixelSize: Tokens.fsSmall; color: Tokens.text2; elide: Text.ElideNone
                            }
                        }
                    }
                }
            }
        }
    }
}
