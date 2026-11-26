import QtQuick
import ".."
import "../Plain.js" as Plain

// "Where each download goes", in Advanced: for each kind of download, which app takes it and
// which folder it goes to, and the default app for torrents and Usenet.
//
// Both rows wait for the server's list. Every change asks first: it can take a kind of download
// off the VPN, and the default normally follows "How downloads are protected". So "Try again"
// asks again too. A change keeps the kind's folder and VPN (the store sends them back), and the
// folder is shown, not changed.
SettingsPart {
    id: root
    objectName: "part:where-each-download-goes"
    readonly property Item store: page !== null ? page.routes : null
    readonly property bool ready: store !== null && store.loaded
    // Only the people the rows are for make the server look. Who they are, and the store, may be
    // known a moment after the part first comes into sight, so those ask too, while in sight.
    // The store asks once at a time, so a second call meanwhile sends nothing.
    readonly property bool allowed: routesRow.allowed || defaultRow.allowed
    function ask() {
        if (showing && allowed && store !== null) {
            store.load()
        }
    }
    onShown: ask()
    onAllowedChanged: ask()
    onStoreChanged: ask()
    // A list a change still wants is asked for only while the rows can be seen.
    Binding {
        target: root.store
        when: root.store !== null
        property: "inSight"
        value: root.showing && root.allowed
    }

    // A kind in a few words for a question: "torrents", "Usenet", "Torrentio's torrents".
    // Usenet is a name and keeps its capital.
    function kindWords(addOn, name, kind) {
        var word = String(kind) === "Usenet" ? "Usenet" : String(kind).toLowerCase()
        return addOn ? name + "'s " + word : word
    }
    function capital(words) {
        return words.charAt(0).toUpperCase() + words.slice(1)
    }
    // A choice as it reads inside a sentence: "your own download apps".
    function choiceWords(options, value) {
        for (var i = 0; i < options.length; ++i) {
            if (String(options[i].value) === String(value)) {
                return String(options[i].phrase || store.choicePhrase(value))
            }
        }
        return store.choicePhrase(value)
    }

    // "Try again" on the default row asks the question again before anything is sent.
    Connections {
        target: root.store
        function onRetryWanted(binding) { defaultRow.change(binding, true) }
    }

    LoadNotice {
        loading: root.allowed && root.store !== null && root.store.loading
        failed: root.allowed && root.store !== null && root.store.failed && !root.store.loaded
        loadingWords: root.store !== null ? root.store.loadingWords : "Loading…"
        failedWords: root.store !== null ? root.store.failedWords : ""
        detail: root.store !== null ? root.store.failure : ""
        onAgain: root.store.load()
    }

    SettingsSection {
        name: "where-each-download-goes"

        Setting {
            id: routesRow
            name: "advanced.routes"
            when: root.ready
            stacked: true
            Column {
                objectName: "routeLines"
                width: routesRow.innerWidth
                Repeater {
                    model: root.store !== null ? root.store.kinds : null
                    Item {
                        id: line
                        required property int index
                        required property string key
                        required property bool addOn
                        required property string name
                        required property string kind
                        required property string title
                        required property string app
                        required property string folder
                        required property bool follows
                        required property string settingWords
                        required property var choices
                        required property string choice
                        required property bool putBack
                        required property bool onDebrid
                        required property bool throughVpn
                        required property var problems
                        readonly property var failWords: problems.filter(function(p) { return p.tone === "fail" }).map(function(p) { return p.words })
                        readonly property var warnWords: problems.filter(function(p) { return p.tone !== "fail" }).map(function(p) { return p.words })
                        objectName: "routeLine:" + key
                        width: parent ? parent.width : 0
                        height: sub.height

                        // Asks first, then sends. What the question says is read when the person
                        // presses, and the key and choice are kept with it. "Try again" asks the
                        // same question again.
                        property var lastQuestion: null
                        function change(wanted) {
                            lastQuestion = function() { line.change(wanted) }
                            var key = line.key
                            var what = root.kindWords(line.addOn, line.name, line.kind)
                            var label = root.choiceWords(line.choices, wanted)
                            var offVpn = line.throughVpn && wanted !== "managed_protected"
                            var message = root.capital(what) + " will use " + label + "."
                            if (offVpn) {
                                message += " These downloads will no longer go through the VPN."
                            }
                            if (line.follows) {
                                message += " From now on they no longer follow the default."
                            }
                            message += " Their folder stays the same. You can change this back here."
                            root.page.confirm({
                                title: "Change the app for " + what + "?",
                                message: message,
                                confirmText: "Change",
                                destructive: offVpn,
                                accepted: function() { line.send(wanted, function() { root.store.setApp(key, wanted) }) }
                            })
                        }
                        function putBackNow() {
                            lastQuestion = function() { line.putBackNow() }
                            var key = line.key
                            var message = "Downloads that need a debrid service will go to your debrid service again."
                            // The change gives this kind a choice of its own, as change() says.
                            if (line.follows) {
                                message += " From now on they no longer follow the default."
                            }
                            message += " The folder stays the same."
                            root.page.confirm({
                                title: line.addOn ? "Use your debrid service for " + line.name + "'s debrid downloads again?"
                                                  : "Use your debrid service for debrid downloads again?",
                                message: message,
                                confirmText: "Use again",
                                destructive: false,
                                accepted: function() { line.send("debrid", function() { root.store.putBackDebrid(key) }) }
                            })
                        }

                        // What the last press asked for, how the kind looked when it was pressed,
                        // and the list that will settle what it could not say: "may be out of
                        // date" after a change whose list did not come, or the words of a change
                        // whose answer could not be read or never came, which go once a list
                        // differs from how the kind looked and shows what was asked for.
                        property string asked: ""
                        property string before: ""
                        property int behind: 0
                        property bool unsure: false
                        function send(wanted, sender) {
                            if (lineAsk.busy) {
                                return
                            }
                            line.asked = wanted
                            line.before = root.store.lookOf(line.key)
                            line.behind = 0
                            line.unsure = false
                            lineAsk.run(sender)
                        }
                        Connections {
                            target: root.store
                            function onCaughtUp(serial) {
                                if (lineAsk.busy || line.behind === 0 || serial < line.behind) {
                                    return
                                }
                                if (lineAsk.stale) {
                                    lineAsk.stale = false
                                    line.behind = 0
                                } else if (line.unsure && root.store.lookOf(line.key) !== line.before
                                           && root.store.shows(line.key, line.asked)) {
                                    lineAsk.clear()
                                    line.unsure = false
                                    line.behind = 0
                                }
                            }
                        }

                        Ask {
                            id: lineAsk
                            failWords: root.store !== null ? root.store.saveFailWords : "Could not change the app."
                            explain: function(result) { return root.store !== null ? root.store.plainRefusal(result, lineAsk.failWords) : "" }
                            retryVia: function() {
                                if (typeof line.lastQuestion !== "function") {
                                    return false
                                }
                                line.lastQuestion()
                                return true
                            }
                            // The change worked but the list after it did not come, or its answer
                            // could not be read, or no answer came: ask for the list again in the
                            // background, so the line catches up and says how it stands.
                            onFinished: function(ok, result) {
                                if (root.store === null || (result && result.cancelled === true)) {
                                    return
                                }
                                var unsure = !ok && result && (result.gaveUp === true || Plain.unreadable(Plain.firstMessage(result)))
                                if ((ok && lineAsk.stale) || unsure) {
                                    line.unsure = unsure
                                    line.behind = root.store.catchUp()
                                }
                            }
                        }

                        SubRow {
                            id: sub
                            objectName: "routeSubRow"
                            width: parent.width
                            first: line.index === 0
                            title: line.title
                            detail: [line.app, line.settingWords].concat(line.warnWords).filter(function(w) { return w !== "" }).join(" · ")
                            problem: line.failWords.join(" ")
                            ask: lineAsk

                            StatusWord {
                                objectName: "routeNeedsLook"
                                visible: line.warnWords.length > 0 && line.failWords.length === 0 && !lineAsk.slow && !lineAsk.done
                                text: "Needs a look"; tone: "attention"
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            // A third of the line at most, so that the words beside it still read;
                            // on a narrow line the controls go under the words.
                            FolderLabel {
                                objectName: "routeFolder"
                                path: line.folder
                                maxWidth: Math.round(line.width * 0.3)
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Select {
                                objectName: "routeChoice"
                                visible: line.choices.length > 0
                                width: 200
                                label: line.title
                                options: line.choices
                                value: line.choice
                                busy: lineAsk.busy
                                anchors.verticalCenter: parent.verticalCenter
                                onPicked: function(wanted) { line.change(wanted) }
                            }
                            Btn {
                                objectName: "routePutBack"
                                // only when pressing it would change what is used
                                visible: line.putBack
                                text: "Use the debrid service again…"
                                busy: lineAsk.busy
                                anchors.verticalCenter: parent.verticalCenter
                                onClicked: line.putBackNow()
                            }
                        }
                    }
                }
                Txt {
                    objectName: "routesEmpty"
                    visible: root.ready && root.store.isEmpty
                    width: parent.width; topPadding: 4; bottomPadding: 4
                    text: root.store !== null ? root.store.emptyWords : ""
                    font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
            }
        }

        Setting {
            id: defaultRow
            name: "advanced.default-app"
            when: root.ready
            ask: root.store !== null ? root.store.defaultSaving : null
            // When torrents and Usenet differ, the choice marks neither and this says what each uses.
            detail: root.ready ? root.store.defaultWords : ""
            readonly property var options: root.store !== null ? root.store.defaultOptions.filter(function(o) { return o.value !== "mixed" }) : []
            readonly property string mixedWords: {
                var all = root.store !== null ? root.store.defaultOptions : []
                for (var i = 0; i < all.length; ++i) {
                    if (all[i].value === "mixed") {
                        return String(all[i].label)
                    }
                }
                return ""
            }
            // `again` is "Try again" after a change that did not all go through: the same question,
            // and then only what did not change is sent.
            function change(wanted, again) {
                var label = root.choiceWords(options, wanted)
                var offVpn = root.store.defaultThroughVpn && wanted !== "managed_protected"
                var message = "Torrents and Usenet will both use " + label + "."
                if (offVpn) {
                    message += " They will no longer go through the VPN."
                }
                message += " Their folders stay the same. You can change this back here."
                root.page.confirm({
                    title: "Change the default app for torrents and Usenet?",
                    message: message,
                    confirmText: "Change",
                    destructive: offVpn,
                    accepted: function() { if (again === true) root.store.retryDefault(); else root.store.setDefaultApp(wanted) }
                })
            }
            Select {
                objectName: "defaultChoice"
                width: 210
                label: defaultRow.title
                options: defaultRow.options
                value: root.ready ? root.store.defaultApp : undefined
                placeholder: defaultRow.mixedWords
                busy: root.store !== null && root.store.defaultSaving.busy
                onPicked: function(wanted) { defaultRow.change(wanted) }
            }
        }
    }
}
