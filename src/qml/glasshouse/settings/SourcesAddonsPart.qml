import QtQuick
import ".."

// The add-ons and the sources of the Add-ons & sources group: the way to the Add-ons place (the
// server's owner's), a look for new add-ons, and the list of sources with a switch for each.
//
// An add-on is a thing you install; a source is a place inside it that finds titles. The
// sources come from the same answer the page asks for its own list, so they are often there
// already when the group opens. When Elixir last looked for new add-ons is asked for each time
// the part comes into sight, but never while the row's own look is under way: the client keeps
// only the newest of the two answers, and the older one would win. The page's find store is
// told while the look is out, so that it does not ask for the list of add-ons either. The other
// way round, "Look now" cannot be pressed while the list is on its way, so the two are never
// out together.
SettingsPart {
    id: root
    readonly property Item store: page !== null ? page.sources : null
    readonly property bool ready: store !== null && store.loaded
    // A source is turned on and off by the person who runs the server only; anyone else sees how
    // each one is, and the store's one line under the list.
    readonly property bool mayChange: page !== null && page.can("owner")
    // The frame of the page's stack, which opens the Add-ons place: the add-ons are looked after
    // there, not on a page over Settings.
    readonly property var frame: page !== null && page.stackView && page.stackView.frame !== undefined
                                 && page.stackView.frame !== null && typeof page.stackView.frame.open === "function"
                                 ? page.stackView.frame : null
    // The store is read through the pane here: the first time the part comes into sight,
    // `showing` turns true before `page` has caught up with the pane.
    onShown: {
        var now = pane !== null && pane.page !== null ? pane.page.sources : null
        if (now === null) {
            return
        }
        now.load()
        if (!lookAsk.busy) {
            now.loadLastLook()
        }
    }

    // "Done." on the end of a line the store words without a full stop.
    function sentence(words) {
        var said = String(words || "")
        return said === "" || /[.!?]$/.test(said) ? said : said + "."
    }
    // The server's own words about a source, marked as its words, for a small grey line.
    function serverWords(words) {
        var said = String(words || "").trim().replace(/[.\s]+$/, "")
        return said === "" ? "" : "The server said: \u201C" + said + "\u201D."
    }
    // While "Look now" is out, the find store must not ask for the list of add-ons.
    function tellLook(busy) {
        var now = pane !== null && pane.page !== null ? pane.page.find : null
        if (now !== null && now !== undefined) {
            now.lookBusy = busy
        }
    }
    Component.onDestruction: if (lookAsk.busy) tellLook(false)
    readonly property bool lookOpen: store !== null && store.lookTicket === 0
                                     && (page === null || page.find === null || page.find === undefined || page.find.catalogTicket === 0)
                                     && (!store.lookLoaded || store.hasLists)

    SettingsSection {
        name: "add-ons"
        Setting {
            id: manageRow
            name: "sources.manage"
            Btn {
                objectName: "manageAddOns"
                text: "Open…"
                enabled: root.frame !== null
                onClicked: root.frame.open("extensions")
            }
        }
        Setting {
            id: checkRow
            name: "sources.check"
            ask: lookAsk
            ownProgress: true
            detail: {
                if (root.store === null) {
                    return ""
                }
                if (root.store.lookLoaded) {
                    // With no lists, a look that just found that out says it as the row's
                    // problem, so it is not said here too.
                    if (!root.store.hasLists && lookAsk.error !== "") {
                        return ""
                    }
                    // An earlier look that failed is said here; this press's own failure is said
                    // as the row's problem instead, so it is not said twice.
                    var failedBefore = root.store.lastLookFailed && lookAsk.error === ""
                    return root.sentence(root.store.lastLookWords) + (failedBefore ? " " + root.store.lastLookProblem : "")
                }
                // A refusal is said once: after a press refused the same way, by the row's problem.
                if (root.store.lookRefused && lookAsk.error.indexOf(root.store.lookFailedLine) >= 0) {
                    return ""
                }
                return root.store.lookFailedLine
            }
            detailTone: root.store !== null && ((root.store.lookLoaded && root.store.lastLookFailed) || (!root.store.lookLoaded && root.store.lookFailed))
                        ? "attention" : ""
            Ask {
                id: lookAsk
                objectName: "lookAsk"
                failWords: root.store !== null ? root.store.lookFailWords : "Could not look for new add-ons."
                patience: root.store !== null ? root.store.lookPatience : 0
                stillGoing: root.store !== null ? root.store.lookStillGoing : ""
                doneFor: 4000
                // With no lists to look in, looking again would find the same.
                canRetry: root.store === null || root.store.hasLists
                onBusyChanged: root.tellLook(busy)
                // The server answers well even when no add-on list could be reached. Said in
                // the store's words alone: the server's are an address and a time.
                judge: function(result) {
                    // The look's own answer is an answer, even when none of the times changed:
                    // with no lists the server sends none, and the client may hold none already.
                    if (result && result.ok === true) {
                        root.store.lookAnswered()
                    }
                    if (!root.store.lookLoaded) {
                        return ""
                    }
                    if (!root.store.hasLists) {
                        return root.store.lastLookWords
                    }
                    if (root.store.lastLookFailed) {
                        return root.store.lastLookProblem
                    }
                    return ""
                }
            }
            Btn {
                objectName: "lookNow"
                sizeFor: "Looking…"
                text: lookAsk.busy ? "Looking…" : lookAsk.done ? "Done" : "Look now"
                busy: lookAsk.busy
                done: lookAsk.done
                // Not while the list of add-ons is on its way (the client would keep only the
                // newer answer), and not when there is no list to look in.
                enabled: root.lookOpen
                onClicked: if (root.lookOpen) lookAsk.run(function() { root.store.lookForAddOns() })
            }
        }
    }

    LoadNotice {
        loading: root.store !== null && root.store.loading
        failed: root.store !== null && root.store.failed && !root.store.loaded
        loadingWords: root.store !== null ? root.store.loadingWords : "Loading…"
        failedWords: root.store !== null ? root.store.failedWords : "Could not load these settings."
        detail: root.store !== null ? root.store.failure : ""
        onAgain: root.store.load()
    }

    SettingsSection {
        name: "your-sources"
        Setting {
            id: listRow
            name: "sources.list"
            when: root.ready
            stacked: true
            detail: root.mayChange || root.store === null ? "" : root.store.ownerOnlyWords
            Column {
                objectName: "sourceLines"
                width: listRow.innerWidth
                Txt {
                    objectName: "sourcesEmpty"
                    visible: root.store !== null && root.store.isEmpty
                    width: parent.width; topPadding: 4; bottomPadding: 4
                    text: root.store !== null ? root.store.emptyWords : ""
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
                Repeater {
                    model: root.store !== null ? root.store.sources : null
                    // One source. The wrapper holds the model's values, since a SubRow has its
                    // own `detail` and `problem`.
                    Item {
                        id: line
                        required property int index
                        required property string instanceId
                        required property string name
                        required property string addOn
                        required property string finds
                        required property string parts
                        required property bool isOn
                        required property string tone
                        required property string stateWords
                        required property string problem
                        required property string detail
                        required property bool canSwitch
                        required property string switchWhy
                        // What the last press asked for, for "Try again".
                        property bool lastWanted: false
                        // The ticket the switch went out under, kept past the Ask's give-up.
                        property double sentUnder: 0
                        readonly property string about: {
                            var said = [finds, parts, addOn !== "" ? "Part of " + addOn : ""].filter(function(one) { return one !== "" })
                            var first = said.join(" · ")
                            // The way to turn its add-on on is the owner's: not pointed at for anyone else.
                            var why = root.mayChange ? switchWhy : ""
                            return why !== "" ? (first !== "" ? first + "\n" : "") + why : first
                        }
                        objectName: "sourceLine:" + instanceId
                        width: parent ? parent.width : 0
                        height: sub.height

                        // Asks the server to turn this source on or off. The values are read
                        // when the person decides, not while the model is changing.
                        // Not while a save of the shared record is out: see SourcesStore.setSourceOn.
                        function send(id, wanted) {
                            if (!root.mayChange || switchAsk.busy || root.store.switchHeld) {
                                return
                            }
                            lastWanted = wanted
                            switchAsk.failWords = wanted ? root.store.switchOnFailWords : root.store.switchOffFailWords
                            if (switchAsk.run(function() { root.store.setSourceOn(id, wanted, switchAsk.ticket) })) {
                                sentUnder = switchAsk.ticket
                            }
                        }
                        // The switch is counted down on every way it can end: its answer (the
                        // store sees that too, and counts it once), the Ask giving up, or the
                        // line going away while it waits.
                        function over(gaveUp) {
                            var ticket = sentUnder
                            sentUnder = 0
                            if (ticket !== 0 && root.store && typeof root.store.switchFinished === "function") {
                                root.store.switchFinished(ticket, gaveUp)
                            }
                        }
                        Component.onDestruction: if (sentUnder !== 0) over(true)
                        function asked(wanted) {
                            if (!root.mayChange || switchAsk.busy || root.store.switchHeld) {
                                return
                            }
                            var id = instanceId
                            if (wanted) {
                                send(id, true)
                                return
                            }
                            var called = name
                            // "Finds downloads of movies" becomes "find downloads of movies".
                            var what = /^Finds /.test(finds) ? finds.replace(/^Finds /, "find ") : "find titles"
                            root.page.confirm({
                                title: "Turn off " + called + "?",
                                message: "Elixir will stop using " + called + " to " + what
                                         + ", for everyone on this server. You can turn it back on here at any time.",
                                confirmText: "Turn off",
                                destructive: false,
                                accepted: function() { line.send(id, false) }
                            })
                        }

                        Ask {
                            id: switchAsk
                            failWords: "Could not save."
                            // The app's own words first, then the reason.
                            explain: function(result) {
                                var why = root.store.plainRefusal(result)
                                return why === "" ? "" : switchAsk.failWords + " " + why
                            }
                            // Turning a source off asks first, and so does trying it again.
                            retryVia: function() { line.asked(line.lastWanted) }
                            onFinished: function(ok, result) { line.over(result !== undefined && result !== null && result.gaveUp === true) }
                        }
                        SubRow {
                            id: sub
                            width: parent.width
                            first: line.index === 0
                            title: line.name
                            detail: line.about
                            problem: line.problem
                            fine: root.serverWords(line.detail)
                            ask: switchAsk
                            StatusWord {
                                objectName: "sourceState"
                                anchors.verticalCenter: parent.verticalCenter
                                text: line.stateWords
                                tone: line.tone
                            }
                            Toggle {
                                objectName: "sourceSwitch:" + line.instanceId
                                anchors.verticalCenter: parent.verticalCenter
                                label: "Use " + line.name
                                checked: line.isOn
                                enabled: line.canSwitch && root.mayChange
                                busy: switchAsk.busy || root.store.switchHeld; working: switchAsk.slow
                                onAsked: function(wanted) { line.asked(wanted) }
                            }
                        }
                    }
                }
            }
        }
    }
}
