import QtQuick
import ".."

// The Library & folders group. The server gives this app no way to list or change the library's
// folders, so the group holds the one thing the app can do: ask the server to look through them
// again. The server looks at everything, not only at what is new, and that can take minutes; it
// answers only when it has finished, and does not say what it found.
SettingsPane {
    id: root
    groupId: "library"

    // After the app stopped waiting for a look, what the client still tells of looks is said in
    // words that are true whoever started the look: Home can start one too, and the client does
    // not say whose look ended.
    Connections {
        target: apiClient
        function onScanCompleted() {
            if (scanRow.gaveUp) {
                scanRow.gaveUp = false
                scanRow.stopped = false
                scanRow.ended = new Date().toLocaleTimeString(Qt.locale(), Locale.ShortFormat)
                scanRow.endedElsewhere = true
            }
        }
        // The request the app stopped waiting for is still out, and may yet fail.
        function onRequestFailedDetailed(endpoint, error) {
            if (scanRow.gaveUp && scanRow.stillOut && String(endpoint).indexOf("/api/v1/library/scan") === 0) {
                scanRow.gaveUp = false
                scanRow.stopped = true
            }
        }
    }

    SettingsSection {
        name: "your-library"
        Setting {
            id: scanRow
            name: "library.scan"
            ask: scanAsk
            ownProgress: true
            // When the look ended, or that the app gave up waiting while the server went on.
            property string ended: ""
            property bool endedElsewhere: false     // heard of after the app had stopped waiting
            property bool gaveUp: false
            property bool stillOut: false           // the app stopped waiting, and the request has not ended
            property bool stopped: false            // that request then failed
            detail: gaveUp ? (stillOut ? "The server is still looking; the app stopped waiting for it. New files show up in your library when it has finished."
                                       : "The connection ended before the server had finished. It may still be looking; new files show up in your library when it has finished.")
                  : stopped ? "A look for new files did not finish. You can look again."
                  : ended === "" ? ""
                  : endedElsewhere ? "A look for new files finished at " + ended + ". Anything new is in your library now."
                  : "Finished at " + ended + ". Anything new is in your library now."
            detailTone: gaveUp ? "" : stopped ? "attention" : "good"
            function start() {
                gaveUp = false
                stillOut = false
                stopped = false
                endedElsewhere = false
                ended = ""                          // the last look's time is not this one's
                scanAsk.run(function() { apiClient.runScan(false) })
            }
            Ask {
                id: scanAsk
                failWords: "Could not look for new files."
                doneFor: 4000
                // The server answers only when it has looked at everything, which can take many
                // minutes on a big library. After a minute the row says it is still going; the
                // button stays busy, since a second press would start a second look beside the
                // first. Only after half an hour does the app stop waiting.
                patience: 60000
                stillGoing: "Still looking. A big library can take a while."
                limit: 1800000
                onFinished: function(ok, result) {
                    scanRow.gaveUp = false
                    scanRow.stillOut = false
                    if (ok) {
                        scanRow.endedElsewhere = false
                        scanRow.ended = new Date().toLocaleTimeString(Qt.locale(), Locale.ShortFormat)
                        return
                    }
                    // The app stopped waiting, or the connection gave out while the server was
                    // still at work. That is not a failed look: the server goes on to the end.
                    // So no red line, and no "Try again" that would start a second look.
                    var failures = result && result.failures ? result.failures : []
                    var said = failures.length > 0 ? String(failures[0].message || "") : ""
                    if ((result && result.gaveUp === true) || /tim(ed|e)[ -]?out/i.test(said)) {
                        scanRow.gaveUp = true
                        scanRow.stillOut = result && result.gaveUp === true
                        scanAsk.clear()
                    }
                }
            }
            Btn {
                objectName: "scanNow"
                // While the last look may still be going, another is not started without asking:
                // the server would run the two side by side.
                text: scanAsk.busy ? "Looking…" : scanAsk.done ? "Done" : scanRow.gaveUp ? "Look now…" : "Look now"
                sizeFor: "Look now…"
                busy: scanAsk.busy
                done: scanAsk.done
                onClicked: {
                    if (!scanRow.gaveUp) {
                        scanRow.start()
                        return
                    }
                    root.page.confirm({
                        title: "Look again?",
                        message: "The last look may still be going on the server. Starting another runs the two side by side.",
                        confirmText: "Look again",
                        destructive: false,
                        accepted: function() { scanRow.start() }
                    })
                }
            }
        }
    }
}
