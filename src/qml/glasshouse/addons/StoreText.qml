import QtQuick
import "../Plain.js" as Plain

// The words of the add-on store's page, its sheets and the first start. It keeps nothing: every
// function gives words from what it is handed. Words that the add-on pages share are taken from
// AddonsText and not written twice. The server's own sentences are matched by their exact text;
// one the app does not know is shown as the server sent it, unless it holds a word a person must
// never read (Plain.neverSaid), when only the app's own words are said.
//
// It serves four places: the add-on store's page, the sheet that installs an add-on, the store's
// rows in Settings, and the first start. Each word has one name here, used by all of them. Lists
// may be the client's own: they are read by their length, never asked whether they are arrays.
QtObject {
    id: root

    // The words the add-on pages and the store share: panels, refusals, keys, "Try again".
    readonly property AddonsText addons: AddonsText { }

    // ==== the store's page ====

    readonly property string pageTitle: "Add-on store"
    readonly property string searchPlaceholder: "Search add-ons"
    // The name of the kinds' switch, for a screen reader.
    readonly property string tagsLabel: "Kind of add-on"
    readonly property var tagLabels: ["All", "Movies", "TV shows", "Anime", "Live"]
    // Each kind's label as it reads inside a sentence, in the same order as tagLabels.
    readonly property var tagInSentence: ["", "movies", "TV shows", "anime", "live TV"]
    readonly property string fromElixir: "From Elixir"
    readonly property string fromLists: "From your lists"
    readonly property string fromOthers: "From other people"

    // "by <publisher>", the publisher's own word; "" when there is none. Also the install
    // sheet's subtitle.
    function byWords(publisher) {
        var who = addons.words(publisher).trim()
        return who === "" ? "" : "by " + who
    }

    // A row's button and state words.
    readonly property string installWords: "Install"
    readonly property string installedWords: "Installed"
    readonly property string seeStepsWords: "See steps"
    readonly property string installingRowWords: "Installing…"
    readonly property string waitingRowWords: "Waiting for you"
    // A set from a list that the server has got and that is not set up yet: the row's button,
    // and its state words (beside the button, and for a screen reader).
    readonly property string setUpRowWords: "Set it up"
    readonly property string notSetUpRowWords: "Not set up yet"

    // The side note.
    readonly property string beforeTitle: "Before you install"
    readonly property string nothingWithoutYou: "Nothing is installed without you."
    readonly property string checkedWhenInstalled: "Checked against its public source when you install it."
    readonly property string popularNotSafe: "Popular is not the same as safe."
    readonly property var notes: [
        { icon: "check-circle", text: nothingWithoutYou + " You see what it will be able to do first." },
        { icon: "shield-check", text: checkedWhenInstalled },
        { icon: "info", text: popularNotSafe }
    ]
    // The side note in one line, for a narrow window.
    readonly property string narrowNote: nothingWithoutYou + " It is checked against its public source when you install it. "
                                         + popularNotSafe
    readonly property string fileLink: "Have a file from a developer?"

    readonly property string loadingWords: "Checking the add-on store…"
    readonly property string failedWords: "Could not check the add-on store."
    readonly property string othersWaitingWords: "Add-ons from other people show here once the store is connected."
    // The same row on a server where the store is not set up: it cannot connect until it is.
    readonly property string othersNotSetUpWords: "Add-ons from other people show here once the store is set up."
    readonly property string moreResultsWords: "More results"
    readonly property string storeOrderWords: "Show in the store's order"
    readonly property string showAllWords: "Show all"
    readonly property string filterNothingWords: "Nothing on your server's lists matches this."

    // The chip of a filter handed in: its label as sent, or plain words when there is none.
    function filterShowing(label) {
        var said = addons.words(label).trim()
        return said === "" ? "Showing: add-ons for this" : "Showing: " + said
    }
    // A row as a screen reader says it.
    function rowName(name, stateWords) {
        return addons.words(name) + ", " + addons.words(stateWords)
    }
    // The row's button, as a screen reader says it; "Install <name>" is also the install sheet's
    // title.
    function installFor(name) {
        return "Install " + addons.words(name)
    }
    function seeStepsFor(name) {
        return "See the steps of " + addons.words(name)
    }
    // The "Set it up" button, as a screen reader says it.
    function setUpFor(name) {
        return "Set up " + addons.words(name)
    }

    // ---- the status line ----

    readonly property string setItUpWords: "Set it up"
    readonly property string seeSettingsWords: "See settings"

    // "the server will try again", on the store's page and in Settings alike. `minutes` is a
    // whole number of minutes, or -1 when the server gives no time.
    function tryAgainWithin(minutes) {
        var n = Number(minutes)
        if (minutes === null || minutes === undefined || !(n >= 1)) {
            return "It will try again."
        }
        n = Math.ceil(n)
        return "It tries again within " + n + (n === 1 ? " minute." : " minutes.")
    }
    // The whole minutes until the server tries to connect the store again, from the runtime's
    // status and its start-up block; -1 when no time is to be said. A time is said only while the
    // store failed or stopped and the server waits no more than five minutes. The store's page and
    // Settings both count with this, so the same state reads the same in both.
    function retryMinutes(runtimeStatus, startup) {
        var status = addons.words(runtimeStatus)
        var s = startup !== null && startup !== undefined && typeof startup === "object" ? startup.retry_after_seconds : undefined
        if ((status !== "failed" && status !== "stopped") || typeof s !== "number" || !(s >= 0 && s <= 300)) {
            return -1
        }
        return Math.max(1, Math.ceil(s / 60))
    }
    // `kind` is notSetUp, notConnected, connecting, retrying, couldNotConnect, searching or
    // searchFailed; `info` is { minutes, why }. Gives { tone (busy | quiet | orange | red),
    // mark ("" for the tone's own, or "search"), text, button ("" for none) }. A running
    // install's line is lineOf(installs), not a kind of this.
    function status(kind, info) {
        var i = info || {}
        function line(tone, mark, text, button) {
            return { tone: tone, mark: mark, text: text, button: button }
        }
        if (kind === "notSetUp") {
            return line("quiet", "", "The add-on store can't be used on this server. That is set up on the server's computer.", "")
        }
        if (kind === "notConnected") {
            return line("quiet", "", "The add-on store is not connected yet.", setItUpWords)
        }
        if (kind === "connecting") {
            return line("busy", "", "Connecting to the add-on store. This usually takes a minute or two.", "")
        }
        if (kind === "retrying") {
            return line("busy", "", "The add-on store could not connect yet. " + tryAgainWithin(i.minutes), "")
        }
        if (kind === "couldNotConnect") {
            return line("red", "", "The add-on store could not connect.", seeSettingsWords)
        }
        if (kind === "searching") {
            return line("quiet", "search", "Searching…", "")
        }
        if (kind === "searchFailed") {
            return line("red", "", addons.words(i.why), addons.tryAgainWords)
        }
        return line("", "", "", "")
    }

    // ---- search: empty and failed ----

    // A kind's label inside a sentence: lower case, but "TV" keeps its capitals.
    function labelInSentence(label) {
        return addons.words(label).trim().split(" ").map(function(word) {
            return word.length > 1 && word === word.toUpperCase() ? word : word.toLowerCase()
        }).join(" ")
    }
    // `tagLabel` is the label of the kind searched; "All" or "" is no kind.
    function nothingFound(words, tagLabel) {
        var asked = addons.words(words).trim()
        var tag = addons.words(tagLabel).trim()
        if (tag === tagLabels[0]) {
            tag = ""
        }
        var known = tagLabels.indexOf(tag)
        var kind = tag === "" ? "" : known > 0 ? tagInSentence[known] : labelInSentence(tag)
        if (asked !== "" && kind !== "") {
            return "Nothing found for “" + asked + "” in " + kind + "."
        }
        if (asked !== "") {
            return "Nothing found for “" + asked + "”."
        }
        if (kind !== "") {
            return "Nothing in " + kind + " yet."
        }
        return "The add-on store has nothing to show yet."
    }
    readonly property string searchUnavailableWords: "Could not search the add-on store right now."
    readonly property string tooLongWords: "That is too long to search for."
    readonly property string unreadableWords: "The server's answer could not be read."

    // The add-on store's own sentences, word for word, and the app's for each.
    readonly property var storeSentences: ({
        "Protected marketplace search is not connected.": "The add-on store is not connected right now.",
        "Marketplace search checks are unavailable.": "The add-on store did not answer in time.",
        "Marketplace search was replaced, expired, stopped or is busy. Retry the search.": "The search ran out.",
        "invalid marketplace search request": "The add-on store could not take that search.",
        // The install's routes and the developer's file.
        "Target choices are busy, unmanaged, changed or need recovery. Refresh before installing.":
            "Your server is busy with another install, or the copy to install over changed. Check again in a moment.",
        "Action input, owner, original mutation or current operation changed. Poll the original operation before retrying.":
            "It changed on your server meanwhile.",
        "The reference could not be verified against protected networking and retained security state. Nothing was installed.":
            "Your server could not reach the add-on store safely just now. Nothing was installed."
    })
    // The plain reason of a failure on the store's routes; "" when there is no message, and when
    // the only reason left would quote a server sentence holding a word a person must not see.
    function storeReason(message) {
        var said = addons.words(message).trim()
        if (Object.prototype.hasOwnProperty.call(storeSentences, said)) {
            return storeSentences[said]
        }
        if (said === "Marketplace settings were not a supported response. Reload before editing.") {
            return unreadableWords
        }
        if (said === addons.clientTimedOut) {
            return "The server did not answer."
        }
        var plain = Plain.reason(said)
        return plain.indexOf("The server said:") === 0 && Plain.neverSaid.test(said) ? "" : plain
    }
    // `result` is the finished ticket of a search.
    function searchFailed(result) {
        var why = storeReason(Plain.firstMessage(result))
        return why === "" ? "Could not search." : "Could not search. " + why
    }
    // The plain reason of a failed read, from its message or its finished ticket.
    function readReason(said) {
        var message = said !== null && typeof said === "object" ? Plain.firstMessage(said) : addons.words(said)
        return storeReason(message)
    }

    // ---- the developer's file ----

    readonly property string fileTitle: "Install from a developer's file"
    readonly property string fileIntro: "Paste the file the developer gave you (publication.json). Elixir checks its signature, but a signature does not make it safe."
    readonly property string fileBoxLabel: "The developer's file"
    readonly property string filePlaceholder: "Paste it here"
    readonly property string fileCheckWords: "Check it"
    readonly property string fileClearWords: "Clear"
    readonly property string fileSlowWords: "Still checking. This can take up to two and a half minutes."
    readonly property string fileEmptyWords: "Paste the file first."
    readonly property string fileTooBigWords: "That is too long. A developer's file is at most 64 KB."
    readonly property string fileNotFileWords: "That is not a developer's file. Paste the whole file, not a link."
    readonly property string fileNotStartedWords: "Could not start the check. Try again in a moment."
    readonly property string fileUnreadableWords: "Its check could not be read. Nothing was installed."
    readonly property string fileExpiredWords: "This check has run out. Check it again."
    readonly property string fileSignedWords: "Signature checked. Not reviewed by anyone yet."
    readonly property string fileTestVersionWords: "This is a test version, not a finished one."
    readonly property string fileNotWatchedWords: "Nobody watches this one for safety problems."
    readonly property string serverSaysLabel: addons.serverSaysLabel
    readonly property string fileInstallWords: installWords

    // `result` is the finished ticket of the file's check.
    function fileFailed(result) {
        var message = Plain.firstMessage(result)
        if (message === "invalid signed direct reference") {
            return "Could not check it. The signature or the file is not right."
        }
        var why = storeReason(message)
        return why === "" ? "Could not check it." : "Could not check it. " + why
    }
    // `p` is the file's preview: its name and version.
    function filePreviewTitle(p) {
        if (p === null || p === undefined || typeof p !== "object") {
            return ""
        }
        return (addons.words(p.name) + " " + addons.words(p.version)).trim()
    }

    // ---- about this add-on ----

    readonly property string whoSignedLabel: "Who signed it"
    readonly property string fullNameLabel: "Its full name"
    readonly property string whoSignedNote: "The name above is the publisher's own word. This long name is what really says who signed it."
    readonly property string fromAListWords: "From a list your server uses"
    readonly property string comesWithElixir: "It comes with Elixir."
    readonly property string setOfAddons: "A set of add-ons"
    readonly property string setPlanFirst: setOfAddons + ". Its plan is shown before anything is set up."
    readonly property string aboutNotNowWords: "Search again to install it."
    // About a set that the server has got and that is not set up yet.
    readonly property string notSetUpLine: "It is on your server, but not set up yet."

    // The kinds an add-on is for, from its tags: "For movies, TV shows and anime."; "" for none.
    function kindsWords(tags) {
        var given = addons.listOf(tags)
        var has = {}
        for (var i = 0; i < given.length; ++i) {
            has[addons.words(given[i])] = true
        }
        var order = [["movies", "movies"], ["tv", "TV shows"], ["anime", "anime"], ["live", "live TV"]]
        var names = []
        for (var k = 0; k < order.length; ++k) {
            if (has[order[k][0]] === true) {
                names.push(order[k][1])
            }
        }
        return names.length === 0 ? "" : "For " + addons.joinNames(names) + "."
    }
    // How many people pay for it; `capped` when the count stopped at its limit.
    function supportWords(n, capped) {
        var count = Number(n)
        if (capped === true) {
            return "Supported by " + count + " or more people who pay for it."
        }
        return count === 1 ? "Supported by 1 person who pays for it." : "Supported by " + count + " people who pay for it."
    }
    function scoreWords(score) {
        return "Its support score is " + score + ". It counts only the servers the store reached."
    }
    // `row` is the store's plain copy of a row: { source (store | list | elixir), id, name,
    // publisher, version, description, tags, supporters, score, capped, trust, isSet, state
    // (install | installed | installing | waiting | setUp), canInstall, dimmed }. setUp is a set
    // the server has got and that is not set up yet: its button is "Set it up".
    // Gives { title, subtitle, lines, idLabel, id, idNote, button, buttonEnabled }.
    function about(row) {
        if (row === null || row === undefined || typeof row !== "object") {
            return { title: "", subtitle: "", lines: [], idLabel: "", id: "", idNote: "", button: "", buttonEnabled: false }
        }
        var source = addons.words(row.source)
        var fromStore = source === "store"
        var isSet = row.isSet === true
        var lines = []
        function add(line) {
            if (line !== "" && lines.indexOf(line) < 0) {
                lines.push(line)
            }
        }
        if (fromStore) {
            add(addons.words(row.description).trim())
        } else if (!isSet) {
            add(listLine(row))
        }
        add(kindsWords(row.tags))
        if (addons.words(row.version).trim() !== "") {
            add(addons.versionWords(row.version))
        }
        if (fromStore) {
            add(checkedWhenInstalled)
            if (typeof row.supporters === "number") {
                add(supportWords(row.supporters, row.capped === true))
            }
            if (typeof row.score === "number") {
                add(scoreWords(row.score))
            }
        } else {
            if (addons.words(row.trust).trim() !== "") {
                add(addons.trustLabel + ": " + addons.trustWords(row.trust))
            }
            if (isSet) {
                add(setPlanFirst)
            }
        }
        var state = addons.words(row.state)
        if (source === "elixir" && state !== "installed") {
            add(comesWithElixir)
        }
        var seeSteps = state === "installing" || state === "waiting"
        var setUp = state === "setUp"
        if (setUp) {
            add(notSetUpLine)
        }
        var enabled = seeSteps || setUp || row.canInstall === true
        if (!enabled && row.dimmed === true) {
            add(aboutNotNowWords)
        }
        return {
            title: addons.words(row.name),
            subtitle: fromStore ? byWords(row.publisher) : source === "list" ? fromAListWords : "",
            lines: lines,
            idLabel: fromStore ? whoSignedLabel : fullNameLabel,
            id: addons.words(row.id),
            idNote: fromStore ? whoSignedNote : "",
            button: seeSteps ? seeStepsWords : setUp ? setUpRowWords : installWords,
            buttonEnabled: enabled
        }
    }

    // ---- small helpers ----

    // A name from an id, for a list's entry that carries none: the part after the last "." or
    // "/", "_" and "-" read as spaces, the first letter capital.
    function nameFromId(id) {
        var said = addons.words(id).trim()
        var cut = Math.max(said.lastIndexOf("."), said.lastIndexOf("/"))
        var part = said.slice(cut + 1).replace(/[_-]+/g, " ").replace(/\s+/g, " ").trim()
        return part === "" ? "" : part.charAt(0).toUpperCase() + part.slice(1)
    }
    // A set's id, as the server names its sets.
    function isSetId(id) {
        var said = addons.words(id)
        return said.indexOf(".blueprints.") >= 0 || said.indexOf("blueprint.") === 0
    }
    // The line of a list's entry: a set says so; else its version; else "".
    function listLine(entry) {
        if (entry === null || entry === undefined || typeof entry !== "object") {
            return ""
        }
        if (entry.isSet === true || isSetId(entry.id)) {
            return setOfAddons
        }
        return addons.words(entry.version).trim() === "" ? "" : addons.versionWords(entry.version)
    }
    // The length of `s` in bytes of UTF-8. Words that cannot be sent (a lone half of a pair)
    // count as too long to search for.
    function byteCount(s) {
        var said = s === undefined || s === null ? "" : String(s)
        try {
            return encodeURIComponent(said).replace(/%[0-9A-F]{2}/g, "x").length
        } catch (error) {
            return 257
        }
    }

    // ==== installing ====

    // ---- the head and the steps ----

    readonly property var stepNames: ["Get and check it", "Allow what it needs", "Set it up", "Turn it on"]
    // A step as a screen reader says it; `mark` is todo, done, busy, wait or fail.
    function stepSpoken(n, mark) {
        var name = n >= 1 && n <= stepNames.length ? stepNames[n - 1] : ""
        if (name === "") {
            return ""
        }
        var how = mark === "done" ? ", done"
            : mark === "busy" ? ", working"
            : mark === "wait" ? ", waits for you"
            : mark === "fail" ? ", did not work"
            : mark === "todo" ? ", to come"
            : ""
        return name + how
    }

    // ---- the step in progress ----

    readonly property string openingWords: "Your server is checking this add-on. This takes a moment."
    readonly property string stillWorking: "Still working. This can take a while."
    readonly property string canClose: "You can close this. The install carries on."
    readonly property string gettingItWords: "Getting it from another server and checking it. This can take a few minutes."
    readonly property string allowedReadyWords: "Allowed. Getting it ready to set up."
    readonly property string readyToSetUpWords: "Getting it ready to set up."
    readonly property string stoppingWords: "Stopping the install."
    readonly property string workingOnAStep: "Working on a step. This can take a few minutes."

    // The server's names of the install's phases, and the app's sentence for each.
    readonly property var phaseSentences: ({
        "queued": "Waiting its turn. This can take a few minutes.",
        "capturing_target": "Getting ready. This can take a few minutes.",
        "selecting_source": "Finding a server that shares it. This can take a few minutes.",
        "staging": readyToSetUpWords,
        "awaiting_setup": "Saving what you gave it.",
        "installing": "Checking the install.",
        "awaiting_commit": "Getting it ready to turn on.",
        "activating": "Turning it on.",
        "activated": "It is on.",
        "cancelling": stoppingWords
    })
    // The server's names of the steps of getting it ready, and the app's sentence for each.
    readonly property var preparationSentences: ({
        "preparing": gettingItWords,
        "waiting_for_resources": "Waiting until your server has room for it. This can take a few minutes.",
        "downloading": "Getting it from another server. This can take a few minutes.",
        "checking_source": "Checking it against its public source.",
        "checking_manifest": "Checking what it says it needs.",
        "awaiting_approval": "Almost ready for you to look at.",
        "approving": allowedReadyWords,
        "permission_granted": allowedReadyWords,
        "archiving": readyToSetUpWords,
        "source_archived": readyToSetUpWords,
        "cancelling": stoppingWords
    })
    readonly property string signatureCheckWords: "Checking its signature."

    function isDirectView(view) {
        var first = view && view.initial_request && typeof view.initial_request === "object" ? view.initial_request : null
        return first !== null && first.direct_reference !== undefined && first.direct_reference !== null
    }
    function preparationPhaseOf(view) {
        var preparation = view && view.preparation && typeof view.preparation === "object" ? view.preparation : null
        return preparation === null ? "" : addons.words(preparation.phase)
    }
    // The sentence of the step in progress, from the install as the server shows it. "" while a
    // step waits for the person (the sheet shows its question then) and when there is no install.
    function phaseWords(view) {
        if (view === null || view === undefined || typeof view !== "object") {
            return ""
        }
        var offered = addons.listOf(view.available_actions)
        for (var i = 0; i < offered.length; ++i) {
            var action = addons.words(offered[i])
            if (action === "approve" || action === "setup" || action === "activate") {
                return ""
            }
        }
        var phase = addons.words(view.phase)
        var preparing = preparationPhaseOf(view)
        if (phase === "cancelling" || preparing === "cancelling") {
            return stoppingWords
        }
        if (phase === "cancelled" || phase === "stopped") {
            return stoppedWords
        }
        if (phase === "recovery_required") {
            return serverWentWrong
        }
        if (phase === "preparing" || phase === "awaiting_approval") {
            var step = preparing === "" ? phase : preparing
            if (step === "checking_source" && isDirectView(view)) {
                return signatureCheckWords
            }
            if (step === "cancelled") {
                return stoppedWords
            }
            if (step === "failed" || step === "cleanup_failed") {
                return failWordsOf(1)
            }
            return Object.prototype.hasOwnProperty.call(preparationSentences, step) ? preparationSentences[step] : workingOnAStep
        }
        return Object.prototype.hasOwnProperty.call(phaseSentences, phase) ? phaseSentences[phase] : workingOnAStep
    }

    // ---- done lines ----

    // The grey line of a done step. `ctx` is { kind (store | direct | list | listSet), abilities
    // (what it was allowed, each { words }), keysAsked, keysTyped (numbers, never values) }.
    function doneLineOf(step, ctx) {
        var c = ctx || {}
        var kind = addons.words(c.kind)
        if (step === 1) {
            return kind === "direct" ? "Signature checked"
                : kind === "list" || kind === "listSet" ? "Got it"
                : "Checked against its public source"
        }
        if (step === 2) {
            if (kind === "listSet") {
                return "Allowed"
            }
            var abilities = addons.listOf(c.abilities)
            if (abilities.length === 1) {
                var words = abilities[0] && typeof abilities[0] === "object" ? addons.words(abilities[0].words) : addons.words(abilities[0])
                // A thing the app has no words for does not read as a sentence after "Allowed to".
                if (words === noWordsFor || words.trim() === "") {
                    return "Allowed"
                }
                return "Allowed to " + words.charAt(0).toLowerCase() + words.slice(1)
            }
            return abilities.length > 1 ? "Allowed" : "Nothing to allow"
        }
        if (step === 3) {
            if (kind === "listSet") {
                return "Its apps are set up"
            }
            var asked = Number(c.keysAsked) || 0
            var typed = Number(c.keysTyped) || 0
            if (asked <= 0) {
                return "Nothing to set up"
            }
            if (typed >= asked) {
                return asked === 1 ? "Key saved" : "Keys saved"
            }
            return typed <= 0 ? "No key given" : "Some keys saved"
        }
        return step === 4 ? "On" : ""
    }

    // ---- what it will be able to do, and what it asks for ----

    readonly property string ableToLabel: "It will be able to:"
    readonly property string asksForLabel: "It asks for:"
    readonly property string nothingMore: "Nothing more than any add-on can do."
    readonly property string asksForNothing: "Nothing."
    readonly property string noWordsFor: "Something Elixir has no words for"
    // The server's names of what an add-on may do, and the app's words and icon for each.
    readonly property var permissionTable: ({
        "network.egress": { words: "Reach the internet", icon: "globe" },
        "runtime.manage_containers": { words: "Run its own apps on your server", icon: "grid" },
        "drivers.configure.downloader.torrent": { words: "Set up Elixir's torrent downloader", icon: "download" },
        "drivers.configure.downloader.nzb": { words: "Set up Elixir's Usenet downloader", icon: "download" },
        "drivers.configure.indexer.registry": { words: "Choose the sites Elixir searches for downloads", icon: "search" },
        "drivers.configure.media.manager.movies": { words: "Look after your film library", icon: "film" },
        "drivers.configure.media.manager.tv": { words: "Look after your TV library", icon: "tv" },
        "live.catalog.read": { words: "Read live TV listings", icon: "live" },
        "live.stream.resolve": { words: "Find live TV streams", icon: "live" },
        "live.artwork.fetch": { words: "Get channel pictures", icon: "live" },
        "live.network.private": { words: "Reach devices on your home network", icon: "home" }
    })
    // { words, icon } of one thing an add-on may do.
    function permissionWords(name) {
        var said = addons.words(name)
        if (Object.prototype.hasOwnProperty.call(permissionTable, said)) {
            return { words: permissionTable[said].words, icon: permissionTable[said].icon }
        }
        return { words: noWordsFor, icon: "warning" }
    }
    function keyLabel(key) {
        return addons.readName(key)
    }
    readonly property string autoUpdates: "Update it by itself when there is a new version"
    readonly property string allowButton: "Allow and continue"
    readonly property string noKeysPermission: "Your account cannot save keys on this server, so it cannot allow this add-on."
    readonly property string detailsWords: "Details"
    readonly property string detailsFoot: "The limits are what it asks for, not what it uses."
    function detailsLine(version) {
        var v = addons.words(version).trim()
        return v === "" ? "The limits it asks for" : addons.versionWords(v) + " · the limits it asks for"
    }

    readonly property var profileWords: ({
        "declarative-v1": "Settings only, no code of its own",
        "source-js-v1": "Runs its own code",
        "reproducible-v1": "Runs its own code, built from its public source"
    })
    readonly property var folderNames: ({ "downloads": "Downloads", "media": "Media library" })
    function megabytes(bytes) {
        return Math.round(Number(bytes) / 1048576)
    }
    // The processor an add-on asks for, from thousandths of a core: "Up to 0.5 of one core",
    // "Up to 1 core", "Up to 2 cores".
    function coresWords(millicores) {
        var cores = Math.round(Number(millicores) / 10) / 100
        return cores < 1 ? "Up to " + cores + " of one core"
            : cores === 1 ? "Up to 1 core"
            : "Up to " + cores + " cores"
    }
    // A folder an app of a set uses: "{downloads}" reads "Downloads", "{media}/tv" reads
    // "Media library: tv".
    function folderWords(folder) {
        var said = addons.words(folder).trim()
        var m = /^\{([^}]+)\}(?:\/(.*))?$/.exec(said)
        if (m === null) {
            return said
        }
        var name = Object.prototype.hasOwnProperty.call(folderNames, m[1]) ? folderNames[m[1]] : addons.readName(m[1])
        return m[2] === undefined || m[2] === "" ? name : name + ": " + m[2]
    }
    // One app of a set, in a line.
    function appWords(app) {
        var image = addons.words(app.image).trim()
        var at = image.indexOf("@sha256:")
        var out = at >= 0 ? image.slice(0, at) + " · fingerprint " + image.slice(at + 8, at + 20) + "…" : image
        var folders = addons.listOf(app.folders)
        var named = []
        for (var i = 0; i < folders.length; ++i) {
            named.push(folderWords(folders[i]))
        }
        out += named.length > 0 ? " · folders: " + named.join(", ") : " · no folders"
        if (app.web_port !== null && app.web_port !== undefined) {
            out += " · its own web page, through Elixir"
        }
        return out
    }
    // The rows of Details: [{ id, label, value }]. `view` is the install as the server shows it;
    // `listing` what was pressed ({ version, previewId }).
    function detailsOf(view, listing) {
        var rows = []
        if (view === null || view === undefined || typeof view !== "object") {
            return rows
        }
        var l = listing || {}
        var version = addons.words(l.version).trim()
        if (version !== "") {
            rows.push({ id: "version", label: addons.versionLabel, value: version })
        }
        var review = view.review && typeof view.review === "object" ? view.review : {}
        var scope = review.scope && typeof review.scope === "object" ? review.scope : null
        if (scope !== null) {
            var profile = addons.words(scope.runtime_profile)
            rows.push({ id: "kind", label: "What it is",
                        value: Object.prototype.hasOwnProperty.call(profileWords, profile) ? profileWords[profile] : noWordsFor })
            var limits = scope.runtime && typeof scope.runtime === "object" ? scope.runtime : null
            if (limits !== null) {
                if (typeof limits.memory_bytes === "number") {
                    rows.push({ id: "memory", label: "Memory", value: "Up to " + megabytes(limits.memory_bytes) + " MB" })
                }
                if (typeof limits.cpu_millicores === "number") {
                    rows.push({ id: "processor", label: "Processor", value: coresWords(limits.cpu_millicores) })
                }
                if (limits.state_bytes !== undefined && limits.state_bytes !== null) {
                    rows.push({ id: "savedData", label: "Saved data", value: "Up to " + megabytes(limits.state_bytes) + " MB" })
                }
                var mounts = addons.listOf(limits.temporary_mounts)
                if (mounts.length > 0) {
                    var total = 0
                    for (var m = 0; m < mounts.length; ++m) {
                        total += mounts[m] ? Number(mounts[m].bytes) || 0 : 0
                    }
                    rows.push({ id: "scratch", label: "Scratch space", value: "Up to " + megabytes(total) + " MB" })
                }
            }
        }
        var direct = isDirectView(view) || addons.words(l.previewId) !== ""
        rows.push({ id: "source", label: "Where it came from", value: direct ? "A developer's file" : "The add-on store" })
        if (scope !== null) {
            var permissions = addons.listOf(scope.permissions)
            for (var p = 0; p < permissions.length; ++p) {
                var name = addons.words(permissions[p])
                if (!Object.prototype.hasOwnProperty.call(permissionTable, name)) {
                    rows.push({ id: "unknown:" + name, label: "Your server calls it", value: name })
                }
            }
        }
        var apps = addons.listOf(review.stack)
        for (var a = 0; a < apps.length; ++a) {
            if (apps[a] && typeof apps[a] === "object") {
                rows.push({ id: "app:" + addons.words(apps[a].member), label: addons.words(apps[a].name), value: appWords(apps[a]) })
            }
        }
        return rows
    }

    // ---- setting up, turning on, a set's apps ----

    function keysLine(name, n) {
        var count = Number(n) || 0
        if (count <= 0) {
            return "Nothing needs setting up."
        }
        return count === 1 ? addons.words(name) + " asks for one key." : addons.words(name) + " asks for " + count + " keys."
    }
    readonly property string keyPlaceholderNew: "Leave empty to skip"
    readonly property string keyPlaceholderKeep: "Leave empty to keep the saved key"
    readonly property string continueWords: "Continue"
    readonly property string keyTooLong: "A key is too long. Paste it again."
    readonly property string readyWords: "Ready to turn on."
    readonly property string readyLine: "Nothing runs until you turn it on."
    readonly property string turnOnWords: addons.turnOnWords
    function setSettingUp(name) {
        return addons.words(name) + " is setting up its apps."
    }
    // The server's names of a set's stages, and the app's words for each.
    readonly property var stageTable: ({
        "plan_validation": "checking what it needs",
        "install_packages": "getting its parts",
        "create_instances": "making its apps",
        "start_runtimes": "starting its apps",
        "register_providers": "joining its apps to Elixir",
        "wait_transport": "waiting for its apps to answer",
        "bootstrap_managed_providers": "giving its apps their first settings",
        "wait_runtime_health": "checking its apps are well",
        "apply_wiring": "joining its apps to each other"
    })
    function stageWords(id) {
        var said = addons.words(id)
        return Object.prototype.hasOwnProperty.call(stageTable, said) ? stageTable[said] : "a step"
    }
    // "3 of 8: starting its apps"; "Getting started." before the server says how far it is.
    function stageLine(at, of, id) {
        var total = Number(of)
        if (!(total > 0)) {
            return "Getting started."
        }
        return Number(at) + " of " + total + ": " + stageWords(id)
    }
    readonly property string setNote: "This can take a few minutes. You can close this."
    readonly property string setFailed: "Could not set up its apps."
    function setStopped(stage) {
        return "It stopped at " + stageWords(stage) + "."
    }
    // The reason a set's run stopped, from the code of the stage it stopped at; "" for a code the
    // app has no words for. The server's own detail of that stage is never shown: it is not a
    // sentence for a person.
    readonly property var blockedReasons: ({
        "missing_required_secrets": "A key it needs is missing."
    })
    function blockedReason(code) {
        var said = addons.words(code)
        return Object.prototype.hasOwnProperty.call(blockedReasons, said) ? blockedReasons[said] : ""
    }
    function setByItself(name) {
        return addons.words(name) + " sets up its apps by itself. Its card on Add-ons shows how it goes."
    }
    readonly property string planApps: "It will set up these apps:"
    readonly property string planThen: "Then it starts them and joins them to Elixir and to each other."
    function planCount(n, m) {
        var steps = Number(n) || 0
        var stages = Number(m) || 0
        return steps + (steps === 1 ? " step" : " steps") + " in " + stages + (stages === 1 ? " stage" : " stages")
    }
    readonly property string planNeeds: "It needs these first:"
    function planNeedKey(app) {
        return "A key for " + addons.words(app)
    }
    readonly property string planNeedOther: "Something it needs"
    readonly property string planNeedsLine: "Add them on its page, then try again."
    readonly property string openItsPage: "Open its page"

    // ---- failed steps, refusals, and the client's own sentences ----

    // The red words of a failed step, 1 to 4.
    function failWordsOf(step) {
        return step === 1 ? "Could not get it."
            : step === 2 ? "Could not allow it."
            : step === 3 ? "Could not set it up."
            : step === 4 ? "Could not turn it on."
            : ""
    }
    readonly property string downloadFailedLine: "No server that shares it could be reached, or the copy did not match its public source. Nothing was installed."
    // Worded as the app says an error of the server everywhere, so the sheet never shows two.
    readonly property string serverWentWrong: "Something went wrong on the server."
    readonly property string stopThenRetry: serverWentWrong + " Stop the install, then try again."
    readonly property string mayStillWork: "It may still work. Turn it on, or stop the install."
    readonly property string tryThisStep: "Try this step again"
    readonly property string startFailed: "Could not start the install."
    readonly property string stopFailed: "Could not stop the install."
    readonly property string notTaking: "Your server is not taking installs right now."
    readonly property string notTakingLine: "It may be busy with another one, or its add-on store has stopped until the server restarts."
    readonly property string stillYou: "Your server could not confirm it is still you."
    readonly property string stillYouLine: "Check again. If this stays, close this and open the install again from the add-on store."
    readonly property string typeAgain: "Type the key again, then press Continue."
    // A step the server turned down; the key step asks for the key again.
    function turnedDown(step) {
        return "Your server turned that down. " + (step === 3 ? typeAgain : "Try again.")
    }
    readonly property string movedOn: "That step has moved on."
    readonly property string notSentWords: "Could not send that. Try again."
    readonly property string notReady: "Your server is not ready to install this."
    readonly property string notReadyLine: "It may need a minute more, or it is not set up to install from the add-on store."
    readonly property string listChanged: "The store's list has changed since."
    readonly property string listChangedLine: "Search again, then press Install."
    readonly property string noSource: "It cannot be installed from here."
    readonly property string noSourceLine: "The list gives no place to get it from."
    readonly property string lostWords: "Your server no longer has this install."
    readonly property string lostLine: "It may have restarted. Look at Add-ons to see what it holds."
    // Both ends that turned nothing on: stopped by the person and stopped by the server.
    readonly property string stoppedWords: "This install was stopped."
    readonly property string stoppedLine: "Nothing new was turned on."

    // The client's own sentences about an install, word for word, and what each is.
    readonly property var noticeKinds: ({
        "Only the current server owner can manage an installation.": "owner",
        "Installation review is not enabled for this checked listing on this server.": "notReady",
        "Check or retry the original installation before starting another request.": "oneAtATime",
        "Refresh and choose an available target with a name of at most 128 UTF-8 bytes.": "name",
        "Search again and choose a checked listing before inspecting installation targets.": "listChanged",
        "Review the exact developer reference and explicitly accept its unqualified adoption before installing.": "consent",
        "Reconnect to the original operation before retrying.": "checkFirst",
        "Reconnect to the original operation before retrying an action.": "checkFirst",
        "Poll the original permission review before approving.": "moved",
        "Secret-management permission is required to approve this extension.": "keys",
        "Setup needs bounded inputs and current secret-management permission.": "keys",
        "A setup key is outside the original permission review.": "moved",
        "Each setup value must be a string of at most 64 KiB.": "tooLong",
        "Setup exceeds the 1 MiB request bound.": "tooLong",
        "Setup is not available. Poll the original operation.": "moved",
        "This action is not currently available. Poll the original operation.": "moved",
        "Retry the original decision or cancel before changing its input.": "retryFirst",
        "Check status, or re-enter the exact original setup values to retry. Secret values are not cached.": "typeAgain"
    })
    readonly property string chooseAgainWords: "Choose where to install it again."
    readonly property string tickFirstWords: "Tick “" + consentWords + "” first."
    readonly property string checkFirstWords: "Check again first."
    readonly property string retryFirstWords: "Try the last step again first, or stop the install."
    // The client's notice about an install → { kind, words }. This is the one place its
    // sentences are matched; they carry no code. `words` is "" where the ticket's own reason is
    // to be said instead (kind failed or other).
    function installNotice(notice) {
        var said = addons.words(notice).trim()
        if (said === "") {
            return { kind: "", words: "" }
        }
        var kind = Object.prototype.hasOwnProperty.call(noticeKinds, said) ? noticeKinds[said]
            : /\b(was|were) not supported\./.test(said) ? "unreadable"
            : /\b(was|were) not confirmed\./.test(said) ? "failed"
            : "other"
        var words = kind === "owner" ? Plain.ownerOnlySentence
            : kind === "notReady" ? notReady
            : kind === "oneAtATime" ? oneAtATime
            : kind === "name" ? chooseAgainWords
            : kind === "listChanged" ? listChanged
            : kind === "consent" ? tickFirstWords
            : kind === "checkFirst" ? checkFirstWords
            : kind === "moved" ? movedOn
            : kind === "keys" ? noKeysPermission
            : kind === "tooLong" ? keyTooLong
            : kind === "retryFirst" ? retryFirstWords
            : kind === "typeAgain" ? typeAgain
            : kind === "unreadable" ? unreadableWords
            : ""
        return { kind: kind, words: words }
    }

    // ---- the question, the buttons, the choosing, the lines ----

    readonly property string cancelInstall: "Cancel install"
    readonly property var stopQuestion: ({
        title: "Stop this install?",
        message: "Anything already turned on stays.",
        cancelText: "Keep installing",
        confirmText: "Stop install",
        destructive: true
    })
    // Also the button that closes "About this add-on" and the agreements' sheet.
    readonly property string closeWords: "Close"
    readonly property string doneWords: "Done"
    readonly property string openIt: "Open it"
    function installedTitle(name) {
        return addons.words(name) + " is installed."
    }
    // The end of a set opened by "Set it up": it was already got, so it was only set up.
    function setUpTitle(name) {
        return addons.words(name) + " is set up."
    }
    readonly property string installedLine: "It shows with your other add-ons."
    // An add-on from a list that still needs setting up, when its card gives no sentence of its own.
    readonly property string needsSetUpLine: "It needs setting up. Open it to finish."
    readonly property string whereLabel: "Where to install it"
    readonly property string asNew: "As a new add-on"
    function inPlaceOf(name) {
        return "In place of " + addons.words(name)
    }
    // A copy to install over, as the choice names it: its name alone, or, when `tellApart` is
    // true (another copy has the same name), its name and the first eight characters of its id,
    // so that two copies of one name can be told apart. A copy with no name says its id's part.
    function copyWords(name, id, tellApart) {
        var said = addons.words(name).trim()
        var part = addons.words(id).slice(0, 8)
        if (tellApart !== true || part === "") {
            return said
        }
        return said === "" ? part : said + " · " + part
    }
    readonly property string nameLabel: "Name"
    readonly property string nameEmpty: "Give it a name."
    readonly property string nameLong: "Use a shorter name."
    readonly property string nameOdd: "Use letters, numbers and spaces."
    readonly property string moreCopies: "More copies"
    readonly property string firstCopies: "First copies"
    readonly property string consentWords: "I understand this version is not reviewed."
    readonly property string consentLine: "A signature says who made it. It does not say the code is safe."
    readonly property string oneAtATime: "One install at a time. This one is still going."
    readonly property string installCouldNotCheck: "Could not check."
    readonly property string trying: installCouldNotCheck + " Trying again."

    // ---- the one line of a running install, on the store's page and on Add-ons ----

    // `installs` is the install's store; only its unfinished, endUnseen, state, name, setUpOnly,
    // setFailed and mayStillGo are read. Gives { text, tone }: tone busy while the server works,
    // needs while a step waits for the person, bad while a step failed or a set's run stopped,
    // good for an install that ended well and was not seen, quiet for one that ended without
    // being installed; "" when there is no line. A set opened by "Set it up" (setUpOnly) was
    // already got, so its line says it is set up, not installed. A failed step says it could not
    // be installed, or set up on that road; a set's run that stopped keeps the state "setRun" and
    // says it could not be set up. A fail where the install may still be going on (mayStillGo)
    // keeps its usual words, in red.
    function lineOf(installs) {
        if (installs === null || installs === undefined || typeof installs !== "object") {
            return { text: "", tone: "" }
        }
        var name = addons.words(installs.name)
        var state = addons.words(installs.state)
        var setUp = installs.setUpOnly === true
        if (installs.unfinished === true) {
            var setStopped = state === "setRun" && installs.setFailed === true
            if ((state === "failed" && installs.mayStillGo !== true) || setStopped) {
                return { text: (setUp || setStopped ? "Could not set up " : "Could not install ") + name, tone: "bad" }
            }
            var tone = state === "waiting" || state === "choosing" ? "needs"
                : state === "failed" ? "bad"
                : ["opening", "readying", "starting", "working", "stopping", "setRun"].indexOf(state) >= 0 ? "busy"
                : ""
            if (tone !== "") {
                return { text: (setUp ? "Setting up " : "Installing ") + name, tone: tone }
            }
        } else if (installs.endUnseen === true) {
            if (state === "installed") {
                return { text: name + (setUp ? " is set up" : " is installed"), tone: "good" }
            }
            if (state === "stopped" || state === "ended") {
                return { text: name + " was not installed", tone: "quiet" }
            }
        }
        return { text: "", tone: "" }
    }

    // ---- refused in the middle ----

    // `kind` is owner, or setUp (also set-up). Gives the add-on pages' panel words
    // { text, line, code }.
    function refusedWords(kind) {
        var panel = kind === "owner" ? addons.panel("notOwner")
            : kind === "setUp" || kind === "set-up" ? addons.panel("ownerNotTold")
            : addons.panel("")
        return { text: panel.text, line: panel.line, code: panel.code }
    }

    // ==== Settings: the add-on store's rows ====

    readonly property string vpnTitle: "Connect the store safely"
    readonly property string firstVpnHelp: "Uses Cloudflare's free VPN, only for the add-on store. You agree to Cloudflare's terms when you turn it on."
    readonly property string helpTitle: "Help run the store for others"
    readonly property string helpHelp: "Your server shares add-ons with other servers when your internet allows it."
    readonly property string limitTitle: "Your internet has a data limit"
    readonly property string limitHelp: "With a limit, or if you are not sure, your server never helps by itself."
    readonly property string paidTitle: "Optional paid support"
    readonly property string whatThisMeans: "What this means"
    readonly property var helpChoices: ["Off", "Automatic"]
    readonly property var limitChoices: ["Not sure", "No", "Yes"]
    readonly property string alwaysOnLine: "Set to always on at the server."
    readonly property string connectedWord: "Connected"
    readonly property string connectingWord: "Connecting"
    readonly property string agreeAgainWord: "Agree again"
    readonly property string helpingNowWord: "Helping now"
    readonly property string useFileButton: "Use your own VPN file…"
    readonly property string replaceFileButton: "Replace…"
    readonly property string fileSavedLine: "Your VPN file is saved."
    readonly property string tryConnectingAgain: "Try connecting again"
    readonly property string tryingWords: "Trying…"
    readonly property string detailsOpen: "Hide details"
    readonly property string detailsClosed: "Show details"
    // The details' toggle, as a screen reader says its state.
    readonly property string detailsOpenSpoken: "Open"
    readonly property string detailsClosedSpoken: "Closed"
    readonly property string notForThisAccount: "This account cannot change the add-on store's settings."
    readonly property string couldNotCheckNow: "Could not check just now. This shows what it last knew."
    readonly property string couldNotSave: addons.saveFailWords
    readonly property string stillSaving: "Still saving. This can take a moment."
    readonly property string tryInAMoment: "Try again in a moment."
    readonly property string changedElsewhere: "These choices were changed somewhere else. They show as they are now; change it again if you still want to."
    readonly property string vpnCouldNot: "Could not change the safe connection."
    readonly property string vpnNotConfirmed: "The server did not confirm the change. It shows as it is now."
    readonly property string retryCouldNot: "Could not ask the server to connect again."
    readonly property string retryNotConfirmed: "The server did not say whether it will try."
    readonly property string nothingToRetry: "Nothing on the server is set to connect it right now. Check the server's computer."
    readonly property string fileCouldNot: "Could not save the VPN file."
    readonly property string fileNotConfirmed: "The server did not confirm the file. Check the server before you try again."
    readonly property string fileEmpty: "Paste the VPN file first."
    readonly property string fileTooLarge: "This file is too large to be a VPN file."
    readonly property string fileCannotUse: "This file cannot be used."
    // The status row's word while it knows nothing because its first read failed.
    readonly property string couldNotCheckWord: "Could not check"

    // The status row: `view` is { fresh, configured, running, startup, revision }, the store's
    // copies. Gives { word, tone (as StatusWord takes it), line }.
    function connectionWords(view) {
        var v = view || {}
        var startup = v.startup && typeof v.startup === "object" ? v.startup : {}
        function said(word, tone, line) {
            return { word: word, tone: tone, line: line }
        }
        if (v.configured === false) {
            return said("Not set up here", "quiet", "This server is not set up to run the add-on store. That is done on the server's computer.")
        }
        if (v.fresh === false) {
            return said("Could not check", "quiet", couldNotCheckNow)
        }
        var running = addons.words(v.running)
        if (running === "running") {
            return said(connectedWord, "good", "")
        }
        if (v.revision === 0) {
            return said("Not connected", "quiet", "It connects once your choices below are saved.")
        }
        var retrying = (running === "not_connected" || running === "failed" || running === "stopped")
            && startup.retry_owner_present === true
        if (running === "starting" || running === "applying" || running === "waiting_for_protection" || retrying) {
            // Minutes are counted as the store's page counts them.
            var minutes = retryMinutes(running, startup)
            var line = minutes !== -1 ? tryAgainWithin(minutes)
                : retrying ? tryAgainWithin(-1)
                : "Connecting to the other servers."
            return said(connectingWord, "busy", line)
        }
        if (running === "not_connected") {
            return said("Not connected", "quiet", "Nothing on the server is trying to connect it. Check the server's computer.")
        }
        if (running === "stopping" || running === "stopped") {
            return said("Stopped", "quiet", "The add-on store has stopped on the server.")
        }
        if (running === "failed") {
            return said("Not working", "bad", "The add-on store could not start its safe connection.")
        }
        return said("Not known", "quiet", "")
    }
    // The safe connection's word: `view` is { vpnOn, vpnAgreed, running, fresh }.
    function vpnStatus(view) {
        var v = view || {}
        if (v.fresh !== true) {
            return { word: "", tone: "quiet" }
        }
        if (v.vpnAgreed === true && addons.words(v.running) === "running") {
            return { word: connectedWord, tone: "good" }
        }
        if (v.vpnAgreed === true) {
            return { word: connectingWord, tone: "busy" }
        }
        if (v.vpnOn === true) {
            return { word: agreeAgainWord, tone: "attention" }
        }
        return { word: "", tone: "" }
    }
    // Whether the server helps others now: `view` is { contribution, applied, runtime, fresh }.
    function helpStatus(view) {
        var v = view || {}
        var runtime = v.runtime && typeof v.runtime === "object" ? v.runtime : {}
        var part = runtime.participation && typeof runtime.participation === "object" ? runtime.participation : null
        var roles = part !== null && part.applied_roles && typeof part.applied_roles === "object" ? part.applied_roles : {}
        var helping = v.fresh === true && addons.words(v.contribution) !== "" && addons.words(v.contribution) !== "off"
            && v.applied === true && part !== null
            && (roles.catalog === true || roles.routing === true || part.package_sharing_active === true)
        return helping ? { word: helpingNowWord, tone: "good" } : { word: "", tone: "" }
    }
    readonly property string notKnown: "Not known"
    readonly property string notRunning: "Not running"
    readonly property string notReported: "Not reported"
    // "Details for fixing problems": `view` is { runtime, applied, fresh }. Gives
    // [{ id, label, value }] in a fixed order.
    function detailsRows(view) {
        var v = view || {}
        var ids = ["getting", "sharingList", "passing", "sharingFiles", "inUse", "list", "lastNews"]
        var labels = ["Getting add-ons from other servers", "Sharing the list of add-ons", "Passing on requests",
                      "Sharing add-on files", "Your choices in use", "The list of add-ons", "Last news from other servers"]
        var runtime = v.runtime && typeof v.runtime === "object" ? v.runtime : null
        var part = runtime !== null && runtime.participation && typeof runtime.participation === "object" ? runtime.participation : null
        var values
        if (runtime === null) {
            values = [notKnown, notKnown, notKnown, notKnown, notKnown, notKnown, notKnown]
        } else if (part === null) {
            values = [notRunning, notRunning, notRunning, notRunning, notRunning, notRunning, notRunning]
        } else {
            var roles = part.applied_roles && typeof part.applied_roles === "object" ? part.applied_roles : null
            function onOff(value) {
                return typeof value === "boolean" ? (value ? "On" : "Off") : notKnown
            }
            var catalog = part.catalog && typeof part.catalog === "object" ? part.catalog : null
            values = [
                roles === null ? notKnown : onOff(roles.consumer),
                roles === null ? notKnown : onOff(roles.catalog),
                roles === null ? notKnown : onOff(roles.routing),
                onOff(part.package_sharing_active),
                v.applied === true ? "Yes" : "Not yet",
                catalogWords(catalog),
                lastNewsWords(catalog)
            ]
        }
        var rows = []
        for (var i = 0; i < ids.length; ++i) {
            rows.push({ id: ids[i], label: labels[i], value: values[i] })
        }
        return rows
    }
    function catalogWords(catalog) {
        if (catalog === null) {
            return notReported
        }
        var phase = addons.words(catalog.phase)
        var seen = catalog.observed_seconds
        var lately = typeof seen === "number" && seen <= 30
        if ((phase === "refreshing" || phase === "waiting") && !lately) {
            return "Not known right now"
        }
        return phase === "refreshing" ? "Being brought up to date"
            : phase === "waiting" ? "Up to date, waiting for the next look"
            : phase === "paused" ? "Paused for now"
            : phase === "not_started" ? "Not started yet"
            : phase === "unsupported" ? "Not looked after here"
            : "Not known right now"
    }
    function lastNewsWords(catalog) {
        if (catalog === null) {
            return notReported
        }
        var seconds = catalog.last_peer_page_seconds
        if (typeof seconds !== "number") {
            return "None yet"
        }
        return seconds === 1 ? "1 second ago" : seconds + " seconds ago"
    }

    // ---- failures on the store's settings ----

    readonly property var settingsSentences: ({
        "marketplace preferences changed; reload before retrying": changedElsewhere,
        "The server has not selected customer marketplace provider setup.": "This server does not use Cloudflare's VPN for the add-on store.",
        "Provider setup configuration is unavailable.": "The server could not get the store's VPN settings just now.",
        "Marketplace provider setup is unavailable. Reload before making changes.": "The server could not get the store's VPN settings just now.",
        "Provider choice was not confirmed. Reload current owner/settings before retrying.": "The server could not say whether it worked. This shows how it is now.",
        "Provider choice outcome is unconfirmed. Reload before retrying.": "The server could not say whether it worked. This shows how it is now.",
        "marketplace settings commit outcome is unknown; reload before retrying": "The server could not say whether it worked. This shows how it is now.",
        "Marketplace settings were not a supported response. Reload before editing.": unreadableWords,
        "Save was not confirmed. Reload before retrying.": unreadableWords,
        "Reload valid marketplace settings and review the disclosures before saving.": tryInAMoment
    })
    // The plain sentence of a failure on the store's settings, or "" when only the app's own
    // words should show. The server's sentence is never quoted when it holds a word a person
    // must not see.
    function storeFailure(message) {
        var said = addons.words(message).trim()
        if (Object.prototype.hasOwnProperty.call(settingsSentences, said)) {
            return settingsSentences[said]
        }
        var plain = Plain.reason(said)
        return plain.indexOf("The server said:") === 0 && Plain.neverSaid.test(said) ? "" : plain
    }

    // ---- the sheets and the question ----

    readonly property string agreeTurnOnWords: "Agree and turn on"
    readonly property string agreeOnlyWords: "Agree"
    readonly property string agreeContinueWords: "Agree and continue"
    readonly property string serversOwnWords: "In the server's own words"
    // The sheet that asks before something is turned on. `use` is vpn, help or paid; `serverText`
    // the server's own agreement, shown as sent (not used for vpn). Gives { title, line, heading,
    // body, links: [{ words, address }], agree (Settings' button), agreeFirst (the first start's
    // button, which sends nothing), close, busy }.
    function termsSheet(use, serverText) {
        var sheet
        if (use === "vpn") {
            sheet = { title: vpnTitle,
                      line: "Elixir gets a Cloudflare identity of its own for the add-on store, apart from your downloads.",
                      heading: whatThisMeans,
                      body: "Cloudflare can see your internet address and when the store connects. The company that gives you your internet can see that a VPN is used. It does not hide public accounts for code, or details kept with code. When the safe connection is not there, the store does not connect at all. Cloudflare does not promise that it is always there or fast. By turning it on you agree to Cloudflare's terms and privacy policy.",
                      links: [{ words: "Cloudflare's terms", address: "https://www.cloudflare.com/application/terms/" },
                              { words: "Cloudflare's privacy policy", address: "https://www.cloudflare.com/application/privacypolicy/" }],
                      agree: agreeTurnOnWords, agreeFirst: agreeOnlyWords }
        } else if (use === "help") {
            sheet = { title: helpTitle,
                      line: "Your server helps only when your internet has no data limit and its checks pass. You can turn it off at any time; your own searches and downloads go on.",
                      heading: serversOwnWords, body: addons.words(serverText), links: [],
                      agree: agreeTurnOnWords, agreeFirst: agreeContinueWords }
        } else if (use === "paid") {
            sheet = { title: paidTitle,
                      line: "Paid accounts are not active here yet. Turning this on records that you would like it, and confirms that Elixir would see which account asks, and for which add-on.",
                      heading: serversOwnWords, body: addons.words(serverText), links: [],
                      agree: agreeTurnOnWords, agreeFirst: "" }
        } else {
            sheet = { title: "", line: "", heading: "", body: "", links: [], agree: "", agreeFirst: "" }
        }
        sheet.close = closeWords
        sheet.busy = addons.savingWords
        return sheet
    }
    readonly property var vpnOffQuestion: ({
        title: "Turn off the store's safe connection?",
        message: "The add-on store stops until it is turned on again.",
        confirmText: "Turn off",
        destructive: false
    })
    readonly property var fileSheet: ({
        title: "Use your own VPN file",
        line: "For the add-on store only. Your downloads keep their own VPN. It is used when your server is set up for your own file.",
        // What kind of file the server takes, and what else it needs from it.
        kind: "Use a WireGuard file made only for the store, not one your downloads or add-ons already use. It must send all IPv4 traffic through the VPN, to a VPN server at a public IP address.",
        needs: "This is for people who run their own VPN. It does not set up the free VPN. Website names are looked up in the store's own safe way.",
        label: "VPN file",
        placeholder: "Paste the WireGuard file",
        save: addons.saveWords,
        busy: addons.savingWords,
        cancel: addons.cancelWords,
        helper: addons.keyHelper
    })

    // ==== the first start ====

    readonly property string firstTitle: "Add-ons"
    readonly property string firstLine: "Elixir can find and download more with add-ons. Choose how the add-on store works for you. You can change this later in Settings."
    readonly property string nothingInstalled: nothingWithoutYou
    readonly property string continueBusy: addons.savingWords
    readonly property string continueWithout: "Continue without it"
    readonly property string notNow: "Not now"
    readonly property string lookAgain: "Look again"
    readonly property string firstChangedElsewhere: "Your choices were changed somewhere else. Look again before saving."
}
