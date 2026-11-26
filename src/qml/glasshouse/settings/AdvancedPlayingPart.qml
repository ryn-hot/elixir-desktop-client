import QtQuick
import ".."

// Playing now, in Advanced: the signed-in person's own videos that are playing or that failed,
// to help fix playback problems, with "Stop…" (or "Clear…") on each and "Check again".
//
// The server names no title and no start time, so a video is named by its file and the time
// said is when it was last heard from. The list is asked for each time the part comes into
// sight, and never while it is hidden.
SettingsPart {
    id: root
    readonly property Item store: page !== null ? page.playing : null
    readonly property bool ready: store !== null && store.loaded
    // Read through the pane: when this is sent the first time, `page` and `store` may not have
    // caught up with the page the pane was just handed.
    onShown: if (pane !== null && pane.page !== null) pane.page.playing.load()
    // The store forgets the list when the profile changes. While this part is in sight it is
    // asked for again, for the new person, once the forgetting is done.
    function askAgain() {
        if (showing && store !== null && !store.loaded) {
            store.load()
        }
    }
    Connections {
        target: root.store
        enabled: root.showing
        function onLoadedChanged() { if (!root.store.loaded) Qt.callLater(root.askAgain) }
    }

    LoadNotice {
        loading: root.store !== null && root.store.loading
        failed: root.store !== null && root.store.failed && !root.store.loaded
        loadingWords: root.store !== null ? root.store.loadingWords : "Loading…"
        failedWords: root.store !== null ? root.store.failedWords : ""
        detail: root.store !== null ? root.store.failure : ""
        onAgain: root.store.load()
    }

    SettingsSection {
        name: "playing-now"
        Setting {
            id: playingRow
            name: "advanced.playing"
            when: root.ready
            stacked: true
            ask: checkAsk
            ownProgress: true
            // A video whose line has gone after a press on it: it had gone before its stop was
            // sent, or the stop worked and took the line, and its "Stopped", away with it.
            detail: root.store !== null ? root.store.endedNote : ""
            // A look at the list: let go as soon as the store lets go of one.
            Ask {
                id: checkAsk
                failWords: root.store !== null ? root.store.checkFailWords : "Could not check again."
                limit: root.store !== null ? root.store.loadLimit : 60000
                gaveUpWords: failWords + " The server did not answer."
            }
            actions: [
                Btn {
                    objectName: "checkAgain"
                    size: "small"
                    text: "Check again"
                    sizeFor: "Check again"
                    enabled: checkAsk.busy || (root.store !== null && !root.store.checking)
                    busy: checkAsk.busy
                    done: checkAsk.done
                    onClicked: checkAsk.run(function() { root.store.checkAgain() })
                }
            ]
            Column {
                objectName: "videoList"
                width: playingRow.innerWidth
                Txt {
                    objectName: "videosEmpty"
                    visible: root.ready && root.store.isEmpty
                    width: parent.width
                    text: root.store !== null ? root.store.emptyWords : ""
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                }
                Repeater {
                    model: root.store !== null ? root.store.videos : null
                    delegate: SubRow {
                        id: line
                        required property var model
                        required property int index
                        required property string name
                        required property bool playing
                        required property bool failed
                        required property string stateWords
                        required property string howWords
                        required property string graphicsWords
                        required property string whereWords
                        required property string qualityWords
                        required property string whenWords
                        required property bool hasProblem
                        required property string problemWords
                        required property string problemDetail
                        required property bool canStop
                        required property string stopQuestion
                        readonly property string videoId: String(model.id || "")
                        // The store's stop is for one video at a time; this line shows it when
                        // it is this one.
                        readonly property bool mine: root.store !== null && root.store.stoppingId === videoId && videoId !== ""
                        readonly property bool stopping: mine && root.store.stopping.busy
                        objectName: "video:" + videoId
                        width: playingRow.innerWidth
                        first: index === 0
                        title: name
                        detail: {
                            var how = [howWords, graphicsWords, whereWords].filter(function(part) { return part !== "" })
                            var lines = [how.join(" · "), qualityWords, whenWords].filter(function(part) { return part !== "" })
                            return lines.join("\n")
                        }
                        problem: hasProblem ? problemWords : ""
                        // The server's own words: only for the people who may change settings.
                        fine: root.page !== null && root.page.can("admin") ? problemDetail : ""
                        ask: mine ? root.store.stopping : null
                        savedWords: playing ? "Stopped" : "Cleared"

                        // Asks first, with the question as it stood when the button was pressed,
                        // then stops that one video. "Try again" comes back here, so a stop is
                        // never sent again without asking.
                        function askToStop() {
                            if (root.store === null || root.store.stopping.busy) {
                                return
                            }
                            var id = videoId
                            var question = stopQuestion
                            var stopNow = playing
                            var mark = question.indexOf("? ")
                            var again = askToStop
                            root.page.confirm({
                                title: mark >= 0 ? question.slice(0, mark + 1) : question,
                                message: mark >= 0 ? question.slice(mark + 2) : "",
                                confirmText: stopNow ? "Stop" : "Clear",
                                destructive: stopNow,
                                accepted: function() { root.store.stop(id, again) }
                            })
                        }

                        StatusWord {
                            objectName: "videoState"
                            anchors.verticalCenter: parent.verticalCenter
                            text: line.stateWords
                            tone: line.failed ? "bad" : line.playing ? "good" : "quiet"
                        }
                        Btn {
                            objectName: "videoStop"
                            visible: line.canStop
                            anchors.verticalCenter: parent.verticalCenter
                            size: "small"
                            variant: line.playing ? "destructive" : "secondary"
                            text: line.playing ? "Stop…" : "Clear…"
                            sizeFor: "Clear…"
                            busy: line.stopping
                            enabled: line.stopping || (root.store !== null && !root.store.stopping.busy)
                            onClicked: line.askToStop()
                        }
                    }
                }
            }
        }
    }
}
