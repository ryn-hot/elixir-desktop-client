import QtQuick
import "../Plain.js" as Plain

// The words of Add-ons and of one add-on's page, and of their sheets. Not visual and keeps
// nothing: every function gives words from what it is handed, so the list's card and the
// add-on's own page can never say two things of the same add-on.
//
// This is the one place that turns what the server says into the app's words:
//   statusOf(item, ctx)       a status item → its word, tone, group and the card's one button
//   sentenceOf(item)          the item's sentence, in plain words where the app knows it
//   whatsWrongOf(item, page, removing, setName)  the page's "What's wrong", with its own sentences
//   pressFailed(kind, result) why a press did not work
//   summary(), engine(), engineSheet(), panel(), keySheet() and the rest
//
// The server's sentences are matched by their exact text, as the server writes them; anything
// the app does not know is shown as the server sent it, never guessed at. A status item comes
// as the client hands it in its list of statuses (camelCase); a catalogue row as in its list of
// installed add-ons (snake_case). Lists may be the client's own: they are read as lists, by
// their length, never asked whether they are arrays.
QtObject {
    id: root

    // ---- small helpers ----

    function words(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function listOf(value) {
        return value !== null && value !== undefined && typeof value === "object" && typeof value.length === "number" ? value : []
    }
    function isStoreId(id) {
        return words(id).indexOf("elx:") === 0
    }
    // "A", "A and B", "A, B and C".
    function joinNames(names) {
        var list = []
        var given = listOf(names)
        for (var i = 0; i < given.length; ++i) {
            var one = words(given[i]).trim()
            if (one !== "") {
                list.push(one)
            }
        }
        if (list.length <= 1) {
            return list.length === 1 ? list[0] : ""
        }
        return list.slice(0, list.length - 1).join(", ") + " and " + list[list.length - 1]
    }
    // The server's own words, in quotation marks, so nobody takes them for the app's.
    function serverSaid(said) {
        var plain = words(said).trim().replace(/[.\s]+$/, "")
        return plain === "" ? "" : "The server said: “" + plain + "”."
    }

    // ---- the status word and the card's button ----

    readonly property string checkingWords: "Checking…"
    // While "Turn off" or "Turn on" pressed from More is out, in the busy tone.
    readonly property string turningOffWords: "Turning off"
    readonly property string turningOnWords: "Turning on"
    // The busy word of a press of `kind` (turnOff or turnOn) from More; "" for any other kind.
    function turningWords(kind) {
        return kind === "turnOff" ? turningOffWords : kind === "turnOn" ? turningOnWords : ""
    }

    // The words of each group, as the status word says them.
    function groupOf(statusWords) {
        return statusWords === "Ready" ? "ready"
            : statusWords === "Needs you" ? "needs"
            : statusWords === "Not working" ? "notWorking"
            : statusWords === "Paused" ? "paused"
            : statusWords === "Starting" || statusWords === "Setting up" || statusWords === "Installing" ? "starting"
            : statusWords === "Not set up" ? "notSet"
            : statusWords === "Off" ? "off"
            : statusWords === "Removing" ? "removing"
            : "other"
    }

    // `ctx` is { removing, isLive, previousWords, turning }: the add-on is being removed; it gives
    // live TV; the button's words the card showed before (kept, greyed, while it starts); and,
    // optional, the kind of a press from More that is out (turnOff or turnOn), which the word
    // says in the busy tone while the add-on keeps its group and its button greyed.
    // Gives { words, tone, group, action, actionWords, actionStyle }:
    //   tone    good | attention | bad | quiet | busy (as StatusWord takes it)
    //   group   ready | needs | notWorking | paused | starting | notSet | off | removing | other,
    //           or "checking" when there is no item yet
    //   action  start | turnOn | retry | openPage | openLive | "" (nothing to press)
    //   actionStyle  primary | secondary | quiet | "" (no button)
    function statusOf(item, ctx) {
        if (item === null || item === undefined || typeof item !== "object") {
            return { words: checkingWords, tone: "quiet", group: "checking", action: "", actionWords: "", actionStyle: "" }
        }
        var removing = !!(ctx && ctx.removing === true)
        var isLive = !!(ctx && ctx.isLive === true)
        var previous = ctx ? words(ctx.previousWords) : ""
        if (removing) {
            return answer("Removing", "busy", "", "")
        }
        var turning = ctx ? turningWords(ctx.turning) : ""
        if (turning !== "") {
            var plain = statusOf(item, { removing: false, isLive: isLive, previousWords: previous })
            return { words: turning, tone: "busy", group: plain.group, action: "",
                     actionWords: plain.actionWords, actionStyle: plain.actionStyle }
        }
        var code = words(item.statusCode)
        var severity = words(item.severity)
        var id = words(item.extensionId)

        // Starting: nothing to press until it is done; the button it had stays, greyed.
        function starting(statusWords) {
            return { words: statusWords, tone: "busy", group: "starting", action: "",
                     actionWords: previous, actionStyle: previous !== "" ? "secondary" : "" }
        }
        // Off: "Turn on" only where the server can do it.
        function off() {
            return canTurnOn(item, false) ? answer("Off", "quiet", "turnOn", "Turn on") : answer("Off", "quiet", "", "")
        }

        // A card the engine could not check marks "ready" as needing attention (the server's
        // stale card once the engine is well again): the code says how it is.
        if (code === "ready") {
            return isLive ? answer("Ready", "good", "openLive", "Open live TV") : answer("Ready", "good", "", "")
        }
        if (code === "downstream_partial") {
            return answer("Ready", "good", "", "")
        }
        if (code === "missing_instance") {
            // The client puts the id into the address as it is, and a store add-on's id holds a
            // slash, so only an add-on that is neither from the store nor a set's set-up is
            // started from the card; any other is fixed on its own page.
            var startable = words(item.kind) !== "blueprint" && !isStoreId(id)
            return startable ? answer("Needs you", "attention", "start", "Start") : answer("Needs you", "attention", "openPage", "Fix")
        }
        if (code === "missing_required_secrets") {
            return answer("Needs you", "attention", "openPage", "Add key")
        }
        if (code === "vpn_config_required" || code === "waiting_for_app" || code === "waiting_for_dependency") {
            return answer("Needs you", "attention", "openPage", "Finish setting up")
        }
        if (code === "downstream_verification_failed" || code === "downstream_incomplete" || code === "bundle_part_attention") {
            return answer("Needs you", "attention", "openPage", "Fix")
        }
        if (code === "connection_issue" || code === "degraded_runtime") {
            return answer("Not working", "bad", "openPage", "Fix")
        }
        if (code === "stack_setup_failed") {
            return answer("Not working", "bad", "retry", "Try again")
        }
        if (code === "runtime_status_stale" || code === "runtime_status_recovering") {
            return answer("Paused", "quiet", "", "")
        }
        if (code === "provider_setup_required") {
            return words(item.primaryActionLabel) === "Add account" ? answer("Not set up", "quiet", "openPage", "Add account")
                : answer("Not set up", "quiet", "openPage", "Set up")
        }
        if (code === "optional_not_set_up") {
            return answer("Not set up", "quiet", "openPage", "Set up")
        }
        if (code === "instance_creation_pending") {
            return starting("Installing")
        }
        if (code === "stack_setup_running" || code === "bootstrap_in_progress") {
            return starting("Setting up")
        }
        if (code === "stack_setup_preparing" || code === "provider_registration_pending" || code === "provider_not_ready"
                || code === "runtime_starting" || code === "waiting_for_app_start" || code === "bundle_part_starting") {
            return starting("Starting")
        }
        if (code === "disabled") {
            return off()
        }
        if (code === "instances_disabled") {
            // Its copies are off, not the add-on: the card opens its page, where they are.
            return answer("Off", "quiet", "", "")
        }
        // A code the app does not know: by how serious the server says it is.
        if (severity === "ready") {
            return answer("Ready", "good", "", "")
        }
        if (severity === "attention") {
            return answer("Needs you", "attention", "openPage", "Fix")
        }
        if (severity === "available") {
            return answer("Not set up", "quiet", "openPage", "Set up")
        }
        if (severity === "progress") {
            return starting("Starting")
        }
        if (severity === "disabled") {
            return off()
        }
        return { words: words(item.label), tone: "quiet", group: "other", action: "", actionWords: "", actionStyle: "" }
    }
    function answer(statusWords, tone, action, actionWords) {
        // One blue button on a card that needs the person; live TV is a quiet way in.
        var style = actionWords === "" ? ""
            : statusWords === "Needs you" ? "primary"
            : actionWords === "Open live TV" ? "quiet"
            : "secondary"
        return { words: statusWords, tone: tone, group: groupOf(statusWords), action: action,
                 actionWords: actionWords, actionStyle: style }
    }

    // ---- turning off and on ----

    // The server turns off any add-on. It refuses to turn on one from the store and one it does
    // not trust, and the client cannot send a store add-on's id to either call; a set's parts
    // follow their set. Neither is offered while the add-on is being removed.
    function canTurnOff(item, removing) {
        if (item === null || item === undefined || removing === true) {
            return false
        }
        return item.enabled === true && !isStoreId(item.extensionId) && words(item.bundleId) === ""
    }
    function canTurnOn(item, removing) {
        if (item === null || item === undefined || removing === true) {
            return false
        }
        return item.enabled !== true && !isStoreId(item.extensionId) && words(item.trustLevel) !== "untrusted"
            && words(item.bundleId) === ""
    }

    // ---- the sentence ----

    readonly property string storeOffWords: "Turned off. It cannot be turned on from here yet."
    readonly property string copiesOffWords: "Everything in it is turned off. Turn it back on from its page."

    // The server's sentences, word for word, and the app's for each.
    readonly property var knownSentences: ({
        "Start this extension to use it.": "Not started yet. Start it to use it.",
        "This extension is still starting.": "It is still starting. This takes a moment.",
        "Elixir created the default instance and is registering its provider automatically.": "It is still starting. This takes a moment.",
        "Elixir is starting the Live provider and checking its connection.": "It is still starting. This takes a moment.",
        "The Live provider is reachable and Elixir is waiting for it to become ready.": "Connecting. This takes a moment.",
        "The Live provider is connected while Elixir finishes its managed setup.": "Finishing setting up.",
        "This extension is reachable and Elixir is still applying managed bootstrap.": "Finishing setting up.",
        "This extension runtime is reachable and Elixir is waiting for the app to finish starting.": "Its app is still starting.",
        "Elixir is creating the default extension instance automatically.": "Elixir is setting it up.",
        "Elixir is setting up this stack's apps and connecting them.": "Setting up its apps and connecting them.",
        "Elixir is preparing this stack's setup.": "Getting ready to set up its apps.",
        "This stack is installed and ready to use.": "Set up and ready to use.",
        "This stack is set up and ready to use.": "Set up and ready to use.",
        "This extension is installed and ready to use.": "Working normally.",
        "This connector is installed and ready for compatible apps.": "Ready for apps that work with it.",
        "This extension is installed. It has no services to set up.": "Installed. Nothing to set up.",
        "This extension is not responding normally right now.": "It is not responding normally.",
        "This extension has connection problems and is not working normally.": "It has connection problems and is not working normally.",
        "This extension has a broken connection that needs repair.": "One of its connections is broken.",
        "This extension is working, but it needs attention.": "It works, but something needs looking at.",
        "Add the 1 required secret is still missing.": "It needs a key before it can work.",
        "Install a compatible app to use this connector.": "It needs an app that works with it.",
        "Optional. Add a Usenet provider to download from Usenet.": "Optional. Add a Usenet server to download from Usenet.",
        "Optional. Turn on or add a Usenet provider to download from Usenet.": "Optional. Turn on or add a Usenet server to download from Usenet.",
        "Optional. Add a debrid account to download through debrid over HTTPS.": "Optional. Add a debrid account for instant downloads.",
        "This stack is installed but turned off.": "Turned off.",
        "This connector is installed but turned off.": "Turned off.",
        "This extension is installed but turned off.": "Turned off.",
        "All instances for this extension are turned off.": "Everything in it is turned off."
    })

    // The server's sentences that carry a number or a name, by the shape the server writes them.
    function plainSentence(said) {
        var text = words(said).trim()
        if (text === "") {
            return ""
        }
        if (Object.prototype.hasOwnProperty.call(knownSentences, text)) {
            return knownSentences[text]
        }
        var m
        if (/^Setting up this stack's apps stopped: /.test(text)) {
            return "Setting up its apps stopped."
        }
        if (/^\d+ instances? configured and working normally\.$/.test(text)
                || /^This connector is installed and managing \d+ downstream items?\.$/.test(text)) {
            return "Working normally."
        }
        if ((m = /^(\d+) of (\d+) public indexers are in Prowlarr\./.exec(text)) !== null) {
            return m[1] + " of " + m[2] + " public search sites are in use."
        }
        if ((m = /^Add the (\d+) required secrets are still missing\.$/.exec(text)) !== null) {
            return "It needs " + m[1] + " keys before it can work."
        }
        if (/^.+ downloads only through your VPN\./.test(text)) {
            return "It downloads only through your VPN. Add your VPN in Settings to start it."
        }
        if (/^Required dependencies are missing: /.test(text)) {
            return "Something it needs is missing."
        }
        if ((m = /^Waiting for (.+?) to start\./.exec(text)) !== null) {
            return "Waiting for " + m[1] + " to start."
        }
        if (/^Elixir could not verify this connector's downstream state yet: /.test(text)) {
            return "Elixir could not check what it set up."
        }
        if (/^Expected downstream items are missing: /.test(text)) {
            return "Some of what it set up is missing."
        }
        return text
    }

    // The card's sentence: the app's words where it knows the server's, else the server's as sent.
    function sentenceOf(item) {
        if (item === null || item === undefined || typeof item !== "object") {
            return ""
        }
        if (isStoreId(item.extensionId) && item.enabled === false) {
            return storeOffWords
        }
        var code = words(item.statusCode)
        var said = words(item.description).trim()
        // Its copies are all off. The card has no button for it: its page has "Turn on".
        if (code === "instances_disabled") {
            return copiesOffWords
        }
        // The engine's own reason is Docker's words: the card says what it means for the add-on.
        if (code === "runtime_status_stale") {
            return "Waiting for the add-on engine."
        }
        if (code === "runtime_status_recovering") {
            return "Starting again as the add-on engine comes back."
        }
        if (code === "bundle_part_attention" || code === "bundle_part_starting") {
            var m
            if ((m = /^(\d+) parts need attention: (.+)\.$/.exec(said)) !== null) {
                return m[1] + " of its parts need you: " + m[2] + "."
            }
            if ((m = /^(\d+) parts are still starting: (.+)\.$/.exec(said)) !== null) {
                return m[1] + " of its parts are still starting: " + m[2] + "."
            }
            // One part: "<part>: <the part's own sentence>".
            var at = said.indexOf(": ")
            if (at > 0) {
                return said.slice(0, at) + ": " + plainSentence(said.slice(at + 2))
            }
        }
        return plainSentence(said)
    }

    // ---- the tile ----

    function manifestOf(catalogRow) {
        if (catalogRow === null || catalogRow === undefined || typeof catalogRow !== "object") {
            return null
        }
        var manifest = catalogRow.manifest_json
        if (typeof manifest === "string") {
            try {
                manifest = JSON.parse(manifest)
            } catch (error) {
                return null
            }
        }
        return manifest !== null && typeof manifest === "object" ? manifest : null
    }
    function provides(catalogRow, capability) {
        var manifest = manifestOf(catalogRow)
        var list = manifest ? listOf(manifest.provides) : []
        for (var i = 0; i < list.length; ++i) {
            if (list[i] && words(list[i].capability) === capability) {
                return true
            }
        }
        return false
    }
    // The add-on's own line, as the catalogue has it; "" when there is none.
    function lineOf(catalogRow) {
        var manifest = manifestOf(catalogRow)
        return manifest ? words(manifest.description).trim() : ""
    }
    // It gives live TV.
    function isLiveOf(catalogRow) {
        return provides(catalogRow, "live.catalog_provider")
    }
    // { icon, tone }: the tone is the name of a colour of Tokens, read as Tokens[tone].
    function iconOf(catalogRow, item) {
        var manifest = manifestOf(catalogRow)
        if ((item && Number(item.bundleMemberCount) > 0) || (manifest && manifest.stack !== undefined && manifest.stack !== null)) {
            return { icon: "grid", tone: "indigo" }
        }
        if (provides(catalogRow, "live.catalog_provider")) {
            return { icon: "live", tone: "teal" }
        }
        if (provides(catalogRow, "downloader.torrent")) {
            return { icon: "download", tone: "accent" }
        }
        if (provides(catalogRow, "downloader.nzb")) {
            return { icon: "list", tone: "accent" }
        }
        if (provides(catalogRow, "debrid.resolver")) {
            return { icon: "globe", tone: "accent" }
        }
        if (provides(catalogRow, "acquisition.candidate_provider") || provides(catalogRow, "acquisition.stream_candidate_provider")
                || provides(catalogRow, "indexer.registry")) {
            return { icon: "search", tone: "purple" }
        }
        return { icon: "sliders", tone: "grey" }
    }

    // ---- a press that did not work ----

    readonly property string gaveUpWords: "No answer came. Check whether it happened before you try again."
    readonly property string resetGaveUpWords: "Could not reset the add-on engine. " + gaveUpWords
    // The client's own limit for a removal from the store ran out. The removal may still be
    // going on, so this is said alone, never as a failure and never as the server's words.
    readonly property string removalTimedOut: "No answer came in time. It may still be removing it; the list will show."
    // The client's own words when its limit runs out; never the server's.
    readonly property string clientTimedOut: "No answer in time."

    function failWordsOf(kind) {
        return kind === "start" ? "Could not start it."
            : kind === "turnOn" ? "Could not turn it on."
            : kind === "turnOnCopy" ? "Couldn't turn it on."
            : kind === "turnOff" ? "Could not turn it off."
            : kind === "retry" ? "Could not start setting it up again."
            : kind === "remove" ? "Could not remove it."
            : kind === "reset" ? "Could not reset the add-on engine."
            : "That did not work."
    }
    // The server's refusals that the app says in its own words, for a press of `kind`; null when
    // the message is not one of them.
    function refusalWords(kind, message) {
        if (Plain.refusal(message) === "owner") {
            return Plain.ownerOnlySentence
        }
        if (Plain.refusal(message) === "set-up") {
            return Plain.setUpSentence
        }
        // The server's answer for an add-on that is not there, to any press.
        if (message === "extension not found") {
            return "It is not installed any more."
        }
        if (kind === "remove") {
            // The store's removal answers the two refusals in its own words, which the client does
            // not rewrite.
            if (Plain.storeRefusal(message) === "owner") {
                return Plain.ownerOnlySentence
            }
            if (Plain.storeRefusal(message) === "set-up") {
                return Plain.setUpSentence
            }
            if (message.indexOf("The extension cannot be uninstalled right now:") === 0) {
                return "It is busy. Nothing was removed; try again in a moment."
            }
            if (message === "Uninstall failed and nothing was removed. The extension still works.") {
                return "Nothing was removed, and it still works."
            }
            if (message === "This extension is not installed from the marketplace.") {
                return "It is not installed any more."
            }
            if (message === "built-in extensions cannot be uninstalled; disable them instead") {
                return "It comes with Elixir and cannot be removed. You can turn it off instead."
            }
        }
        if (kind === "turnOn") {
            if (message.indexOf("missing required secrets:") === 0) {
                return "It needs a key first. Open it to add one."
            }
            if (message.indexOf("untrusted extensions are not allowed") === 0) {
                return "Elixir does not allow this add-on."
            }
        }
        // "Turn on" under "What's wrong" turns one copy on; the server names the copy's keys.
        if (kind === "turnOnCopy") {
            if (message.indexOf("missing required secrets:") === 0) {
                return "It needs a key first."
            }
            if (message === "instance not found") {
                return "Its copy is not there any more."
            }
        }
        if (kind === "start" && message === "instance already exists") {
            return "It was started already."
        }
        if (kind === "retry") {
            if (message === "this stack's setup is already running") {
                return "It is already setting up its apps."
            }
            if (message === "no stack setup belongs to this extension") {
                return "There is nothing to set up again."
            }
        }
        return null
    }
    // The add-on has no copy for "Turn on" to turn on.
    readonly property string noCopyWords: "Couldn't turn it on. It has no copy to turn on."

    // `kind` is start, turnOn, turnOnCopy, turnOff, retry, remove or reset; `result` the
    // finished ticket.
    // Gives "" for a press that was cut off by a sign-out or never sent: nothing to say.
    function pressFailed(kind, result) {
        if (result === null || result === undefined || result.cancelled === true || result.notSent === true) {
            return ""
        }
        var failWords = failWordsOf(kind)
        var message = Plain.firstMessage(result)
        if (message === clientTimedOut) {
            return kind === "remove" ? removalTimedOut : failWords + " The server did not answer."
        }
        var why = refusalWords(kind, message)
        if (why === null) {
            why = Plain.reason(message)
        }
        return why === "" ? failWords : failWords + " " + why
    }
    function resetFailed(result) {
        return pressFailed("reset", result)
    }

    // ---- the list's summary ----

    readonly property string noAddons: "No add-ons yet."
    readonly property string builtInsWords: "These come with Elixir."
    readonly property string listLoadingWords: "Checking your add-ons…"
    readonly property string listFailedWords: "Could not load your add-ons."

    // `counts` is { ready, needs, notWorking, paused, starting, notSet, off, removing, other }
    // over the cards shown. The headline is the number and the one thing that matters most;
    // the line under it the other groups, in a fixed order. Paused leads only while the add-on
    // engine is unwell. Gives { headline, detail }.
    function summary(counts, onlyBuiltIns, engineUnwell) {
        var c = counts || {}
        function n(key) {
            var v = Number(c[key])
            return v > 0 ? Math.floor(v) : 0
        }
        var total = n("ready") + n("needs") + n("notWorking") + n("paused") + n("starting") + n("notSet")
            + n("off") + n("removing") + n("other")
        if (total === 0) {
            return { headline: noAddons, detail: "" }
        }
        function needsWords(k) {
            return k + (k === 1 ? " needs you" : " need you")
        }
        var lead = ""
        if (engineUnwell === true && n("paused") > 0) {
            lead = "paused"
        } else if (n("needs") > 0) {
            lead = "needs"
        } else if (n("notWorking") > 0) {
            lead = "notWorking"
        }
        var headline = total + (total === 1 ? " add-on" : " add-ons")
        if (lead === "paused") {
            headline += " · " + n("paused") + " paused"
        } else if (lead === "needs") {
            headline += " · " + needsWords(n("needs"))
        } else if (lead === "notWorking") {
            headline += " · " + n("notWorking") + " not working"
        }
        var order = [
            ["needs", ""], ["notWorking", " not working"], ["starting", " starting"], ["ready", " ready"],
            ["notSet", " not set up"], ["off", " off"], ["paused", " paused"], ["removing", " being removed"],
            ["other", " other"]
        ]
        var parts = []
        for (var i = 0; i < order.length; ++i) {
            var key = order[i][0]
            if (key === lead || n(key) === 0) {
                continue
            }
            parts.push(key === "needs" ? needsWords(n(key)) : n(key) + order[i][1])
        }
        var detail = parts.join("  ·  ")
        if (onlyBuiltIns === true) {
            detail = detail === "" ? builtInsWords : builtInsWords + "  " + detail
        }
        return { headline: headline, detail: detail }
    }
    // The line under the summary when the last read did not work.
    function outOfDate(message) {
        return Plain.noAnswer(message) ? "May be out of date. Could not reach your server." : "May be out of date."
    }
    // The plain reason of a failed read, from its message or its finished ticket. The client's
    // own words when its limit runs out are said as no answer, never as the server's.
    function readReason(said) {
        var message = said !== null && typeof said === "object" ? Plain.firstMessage(said) : words(said)
        return message === clientTimedOut ? "The server did not answer." : Plain.reason(message)
    }
    // Under "Check again" when its read failed without a refusal. `message` is the failure's
    // message, or the finished ticket.
    function checkFailed(message) {
        var why = readReason(message)
        return why === "" ? "Could not check." : "Could not check. " + why
    }

    // ---- the add-on engine ----

    readonly property string seeWhatsWrong: "See what's wrong"
    readonly property string rebootWords: "Restart the server's computer, then open Elixir again."

    function engineEmpty(block) {
        if (block === null || block === undefined || typeof block !== "object") {
            return true
        }
        for (var key in block) {
            return false
        }
        return true
    }
    // The engine block says the engine is unwell (a block that says "healthy" only carries a
    // warning about the computer or add-ons held back).
    function engineUnwell(block) {
        return !engineEmpty(block) && words(block.state) !== "healthy"
    }
    // The banner: { shown, tone ("orange" | "calm" | ""), text, note, button }.
    function engine(block, follow) {
        if (engineEmpty(block)) {
            return { shown: false, tone: "", text: "", note: "", button: seeWhatsWrong }
        }
        var state = words(block.state)
        var out
        if (state === "degraded") {
            out = { tone: "orange", text: "The add-on engine on your server isn't working.", note: "Add-ons that run their own apps are paused." }
        } else if (state === "recovering") {
            out = { tone: "calm", text: "The add-on engine is coming back.", note: "Add-ons will start again by themselves." }
        } else if (state === "reboot_required" || block.rebootRecommended === true) {
            out = { tone: "orange", text: rebootWords, note: "" }
        } else if (state === "healthy") {
            out = { tone: "calm", text: "The add-on engine needs looking at.", note: "" }
        } else {
            out = { tone: "orange", text: "The add-on engine is not working as it should.", note: "" }
        }
        if (follow && follow.state === "following") {
            out.note = "Elixir is checking it again."
        }
        return { shown: true, tone: out.tone, text: out.text, note: out.note, button: seeWhatsWrong }
    }

    // What the server calls the parts of Elixir that wait for the engine.
    readonly property var subsystemNames: ({
        "extensions": "add-ons",
        "qbittorrent": "the torrent downloader",
        "nzbget": "the Usenet downloader",
        "arr_stack": "the Arr apps",
        "protected_downloader_networking": "protected downloads"
    })

    // The sheet "See what's wrong": { title, text, note, saysLabel, says (the server's words, each
    // a line), paused, heldBack, resets, reboot, result, resultBad, close, reset, resetting }.
    // A line with nothing to say is "".
    function engineSheet(block, follow) {
        var b = engineEmpty(block) ? {} : block
        var banner = engine(block, {})
        var says = []
        var description = words(b.description).trim()
        var warning = words(b.hostWarning).trim()
        if (description !== "") {
            says.push(serverSaid(description))
        }
        if (warning !== "" && description.indexOf(warning.replace(/[.\s]+$/, "")) < 0) {
            says.push(serverSaid(warning))
        }
        var paused = []
        var subsystems = listOf(b.affectedSubsystems)
        for (var i = 0; i < subsystems.length; ++i) {
            var one = subsystems[i]
            if (!one || words(one.status) === "ok") {
                continue
            }
            var id = words(one.id)
            var name = Object.prototype.hasOwnProperty.call(subsystemNames, id) ? subsystemNames[id] : words(one.label).trim()
            if (name !== "") {
                paused.push(name)
            }
        }
        var held = []
        var quarantined = listOf(b.quarantinedInstances)
        for (var q = 0; q < quarantined.length; ++q) {
            if (quarantined[q]) {
                held.push(words(quarantined[q].extensionName))
            }
        }
        var resets = ""
        var budget = b.autoResetBudget
        if (budget && typeof budget === "object" && Number(budget.attemptsAllowed) > 0) {
            var seconds = Number(budget.windowSeconds)
            var minutes = Math.round(seconds / 60)
            var span = seconds === 3600 ? "hour" : minutes === 1 ? "minute" : minutes + " minutes"
            resets = "Elixir has reset it by itself " + (Number(budget.attemptsUsed) || 0) + " of "
                + Number(budget.attemptsAllowed) + " times in the last " + span + "."
        }
        var state = follow ? words(follow.state) : ""
        var result = state === "resetting" ? "Resetting the add-on engine…"
            : state === "following" ? "Checking the add-on engine again. This can take a minute or two."
            : state === "back" ? "The add-on engine is working again."
            : state === "reboot" ? rebootWords
            : state === "gaveUp" ? ("The add-on engine is not back yet."
                                    + (serverSaid(follow.serverSaid) !== "" && says.indexOf(serverSaid(follow.serverSaid)) < 0
                                       ? " " + serverSaid(follow.serverSaid) : ""))
            : state === "failed" ? words(follow.words)
            : ""
        return {
            title: "The add-on engine",
            text: banner.text,
            note: banner.note,
            saysLabel: says.length > 0 ? serverSaysLabel : "",
            says: says,
            paused: paused.length > 0 ? "Paused for now: " + joinNames(paused) + "." : "",
            heldBack: held.length > 0 ? "Held back: " + joinNames(held) + "." : "",
            resets: resets,
            reboot: b.rebootRecommended === true && banner.text !== rebootWords ? rebootWords : "",
            result: result,
            resultBad: state === "failed",
            close: "Close",
            reset: "Reset the add-on engine",
            resetting: "Resetting…"
        }
    }
    readonly property var resetQuestion: ({
        title: "Reset the add-on engine?",
        message: "Elixir restarts the add-on engine and sets up every add-on's apps again. This can take a minute or two, and downloads pause while it runs. Your films, shows and downloads stay.",
        confirmText: "Reset",
        cancelText: "Cancel"
    })

    // ---- the panels ----

    // `kind` is notOwner, ownerNotTold or onlyBuiltIns. Gives { tone ("calm" | "orange"), icon,
    // tile (a colour of Tokens for the icon's tile), text, line, code (shown in a fixed-width
    // font), button, buttonIcon }.
    function panel(kind) {
        if (kind === "notOwner") {
            return { tone: "calm", icon: "lock", tile: "grey",
                     text: "Add-ons are looked after by the person who runs this server.",
                     line: "Ask them if you want something added.", code: "", button: "", buttonIcon: "" }
        }
        if (kind === "ownerNotTold") {
            return { tone: "orange", icon: "warning", tile: "orange",
                     text: "This server cannot tell yet who runs it.",
                     line: "The person who runs it names their home once, with a command on the server's computer. Then check again.",
                     code: "marketplace-owner-setup", button: checkAgain, buttonIcon: "refresh" }
        }
        if (kind === "onlyBuiltIns") {
            return { tone: "calm", icon: "grid", tile: "accent",
                     text: "Nothing from the add-on store yet.",
                     line: "Add-ons let Elixir find and download more.", code: "", button: getAddons, buttonIcon: "plus" }
        }
        return { tone: "", icon: "", tile: "", text: "", line: "", code: "", button: "", buttonIcon: "" }
    }

    // ---- the questions ----

    function removeQuestion(name, id) {
        return {
            title: "Remove " + words(name) + "?",
            message: isStoreId(id)
                ? "It is taken off this server with everything it set up, including its apps. Your films, shows and downloads stay."
                : "It is taken off this server. Your films, shows and downloads stay.",
            confirmText: "Remove",
            cancelText: "Cancel"
        }
    }

    // ---- every other word of the list ----

    readonly property string pageTitle: "Add-ons"
    readonly property string getMore: "Get more add-ons"
    readonly property string getAddons: "Get add-ons"
    readonly property string checkAgain: "Check again"
    readonly property string turnOffWords: "Turn off"
    readonly property string turnOnWords: "Turn on"
    readonly property string removeWords: "Remove…"
    function moreFor(name) {
        return "More for " + words(name)
    }
    function actionName(actionWords, name) {
        return words(actionWords) + " " + words(name)
    }
    function cardName(name, statusWords) {
        return words(name) + ", " + words(statusWords)
    }

    // ==== one add-on's page ====

    // ---- the header ----

    readonly property string openOwnPage: "Open its own page"
    readonly property string turnOffFailWords: "Could not turn it off."
    readonly property string turnOnFailWords: "Could not turn it on."
    readonly property string removeFailWords: "Could not remove it."
    readonly property string checkFailWords: "Could not check again."

    // ---- "What's wrong" ----

    readonly property string whatsWrongLabel: "What's wrong"

    // The server's words on its buttons that the app says its own way, on a card, in "What's
    // wrong" and on an extra's row. Any other is shown as sent.
    readonly property var labelTable: ({
        "Start": "Start",
        "Enable": "Turn on",
        "Activate": "Turn on",
        "Add provider": "Add a server…",
        "Add account": "Add account",
        "Add API key": "Add key",
        "Retry setup": "Try again",
        "Finish setup": "Finish setting up",
        "Fix": "Fix"
    })
    function labelWords(label) {
        var said = words(label)
        return Object.prototype.hasOwnProperty.call(labelTable, said) ? labelTable[said] : said
    }

    // The page's own sentences for some of the server's: the page has room to say more than
    // the card, so they are not the card's.
    function whatsWrongSentence(item) {
        var said = words(item.description).trim()
        if (isStoreId(item.extensionId) && item.enabled === false) {
            return { text: "It is turned off. It cannot be turned on from here yet.", line: "" }
        }
        if (said === "Start this extension to use it.") {
            return { text: "Not started yet. Start it to use it.", line: "" }
        }
        if (said === "Optional. Add a Usenet provider to download from Usenet.") {
            return { text: "Add a Usenet server to download from Usenet.",
                     line: "This is optional. You will need its address, your user name and your password." }
        }
        if (said === "This extension is not responding normally right now.") {
            return { text: "It is not responding normally.", line: "" }
        }
        if (said === "This extension is installed but turned off.") {
            return { text: "It is turned off.", line: "" }
        }
        if (words(item.statusCode) === "instances_disabled") {
            return { text: "Everything in it is turned off.", line: "Turn it back on to use it." }
        }
        return { text: sentenceOf(item), line: "" }
    }
    // The button of the server's own page whose words are the item's button words: its
    // top-level actions first, then each section's own. A row's own actions are not searched.
    function findAction(surface, label) {
        if (!surface || typeof surface !== "object" || label === "") {
            return null
        }
        var top = listOf(surface.actions)
        for (var i = 0; i < top.length; ++i) {
            if (top[i] && words(top[i].label) === label) {
                return { action: top[i], sectionId: "" }
            }
        }
        var sections = listOf(surface.sections)
        for (var s = 0; s < sections.length; ++s) {
            var own = sections[s] ? listOf(sections[s].actions) : []
            for (var a = 0; a < own.length; ++a) {
                if (own[a] && words(own[a].label) === label) {
                    return { action: own[a], sectionId: words(sections[s].id) }
                }
            }
        }
        return null
    }
    // `item` is the add-on's status item, `surface` its page as the server sent it (or null),
    // `removing` whether it is being removed, and `setName` (optional) the name of the set a
    // part belongs to. Gives { label, shown, tone ("orange" | "red" | "calm" | ""), text, line,
    // buttonWords, action, actionId, sectionId, surfaceAction }:
    //   action  turnOn | start | retry | surface (run surfaceAction, a copy of the page's
    //           action; actionId and sectionId say which, sectionId "" for the top)
    //           | turnOnCopy (turn the add-on's copy back on: the store picks which)
    //           | ""
    function whatsWrongOf(item, surface, removing, setName) {
        var none = { label: whatsWrongLabel, shown: false, tone: "", text: "", line: "", buttonWords: "",
                     action: "", actionId: "", sectionId: "", surfaceAction: null }
        if (item === null || item === undefined || typeof item !== "object") {
            return none
        }
        var status = statusOf(item, { removing: removing === true, isLive: false, previousWords: "" })
        var group = status.group
        var shown = group === "needs" || group === "notWorking" || group === "notSet" || group === "off"
        var said = whatsWrongSentence(item)
        var out = {
            label: whatsWrongLabel,
            shown: shown,
            tone: group === "needs" ? "orange" : group === "notWorking" ? "red" : group === "notSet" || group === "off" ? "calm" : "",
            text: said.text,
            line: said.line,
            buttonWords: "",
            action: "",
            actionId: "",
            sectionId: "",
            surfaceAction: null
        }
        if (!shown) {
            return out
        }
        var primary = words(item.primaryAction)
        var code = words(item.statusCode)
        if (primary === "enable") {
            if (canTurnOn(item, removing === true)) {
                out.buttonWords = "Turn on"
                out.action = "turnOn"
            } else if (words(item.bundleId) !== "") {
                // A part follows its set.
                var set = words(setName).trim()
                out.line = set !== "" ? "It is turned on and off with " + set + "."
                    : "It is turned on and off with the set it belongs to."
            } else if (!(isStoreId(item.extensionId) && item.enabled === false)) {
                // The store's own words already say it; any other says the card's.
                out.line = "It cannot be turned on from here yet."
            }
            return out
        }
        // Its copies are all off: "Turn on" turns one back on. A store add-on that is itself off
        // says the store's own words and offers nothing.
        if (code === "instances_disabled" && !(isStoreId(item.extensionId) && item.enabled === false)) {
            out.buttonWords = turnOnWords
            out.action = "turnOnCopy"
            return out
        }
        if (primary === "retry_setup") {
            out.buttonWords = "Try again"
            out.action = "retry"
            return out
        }
        if (primary === "finish_setup" && code === "missing_instance"
                && words(item.kind) !== "blueprint" && !isStoreId(item.extensionId)) {
            out.buttonWords = "Start"
            out.action = "start"
            return out
        }
        var found = findAction(surface, words(item.primaryActionLabel))
        if (found !== null) {
            out.buttonWords = labelWords(found.action.label)
            out.action = "surface"
            out.actionId = words(found.action.id)
            out.sectionId = found.sectionId
            out.surfaceAction = JSON.parse(JSON.stringify(found.action))
            return out
        }
        // Nothing on the page answers to the button: no button. The account kind is added one
        // service at a time, from the rows below.
        if (code === "provider_setup_required") {
            out.line = "Choose a service below to add your account."
        }
        return out
    }

    // ---- a set's extras ----

    // { words, tone } of an extra, by how serious the server says it is.
    function extraStatusOf(extra) {
        var severity = extra ? words(extra.severity) : ""
        return severity === "ready" ? { words: "Ready", tone: "good" }
            : severity === "attention" ? { words: "Needs you", tone: "attention" }
            : severity === "available" ? { words: "Not set up", tone: "quiet" }
            : severity === "progress" ? { words: "Starting", tone: "busy" }
            : severity === "disabled" ? { words: "Off", tone: "quiet" }
            : { words: extra ? words(extra.label) : "", tone: "quiet" }
    }
    // The extra's button; "" for one that opens its own page.
    function extraButton(extra) {
        if (!extra || words(extra.action) === "open") {
            return ""
        }
        return labelWords(extra.actionLabel)
    }

    // ---- saving and failing ----

    readonly property string savedWords: "Saved"
    readonly property string saveFailWords: "Could not save."
    readonly property string accountSavedWords: "Account details saved."
    readonly property string actionStillGoing: "Still working. This can take a minute or two."
    readonly property string changesSaveThemselves: "Changes are saved as you make them."
    readonly property string notReadyForAccount: "This add-on is not ready to connect an account yet."
    readonly property string renewingWords: "Your sign-in is being renewed. Try again in a moment."
    // Handed to the client when a sign-in that has run out cannot be renewed; the sign-in card
    // shows it.
    readonly property string sessionExpiredWords: "Session expired. Please sign in again."
    readonly property string loadingWords: "Loading this add-on…"
    readonly property string loadFailWords: "Could not load this add-on."
    readonly property string tryAgainWords: "Try again"
    readonly property string nothingHereWords: "This add-on has nothing to change here."
    readonly property string goneWords: "This add-on is not on this server any more."
    readonly property string extraUnavailableWords: "It is not available right now."
    readonly property string saveWords: "Save"
    function enterWords(label) {
        return "Enter " + words(label) + "."
    }
    // A required choice left empty.
    function chooseWords(label) {
        return "Choose " + words(label) + "."
    }
    // `configured`: a required field of the account already holds a value.
    function accountButton(configured) {
        return configured === true ? "Update account" : "Connect account"
    }
    function actionFailWords(label) {
        return words(label) + " did not work."
    }
    // The server's own sentence for a finished action, as sent.
    function actionDoneWords(message) {
        var said = words(message).trim()
        return said === "" ? "Done." : said
    }

    // ---- connecting an account in the browser ----

    readonly property string waitingWords: "Finish connecting in your browser."
    readonly property string connectedWords: "Account connected."
    readonly property string ranOutWords: "The time to connect ran out. Connect again."
    readonly property string connectFailWords: "Could not start connecting."
    readonly property string cancelWords: "Cancel"
    // The wait's check found no server.
    readonly property string unreachableConnectWords: "Could not reach your server. Connect again when it is back."
    // The wait's check failed for another reason. `message` is the failure's message, or the
    // finished ticket.
    function connectCheckFailed(message) {
        var why = readReason(message)
        return why === "" ? "Could not check the connection." : "Could not check the connection. " + why
    }
    // The words for a browser wait that ended because its check failed: no answer, the server's
    // answer that the wait is over, or any other failure.
    function connectWaitEnded(message) {
        var said = message !== null && typeof message === "object" ? Plain.firstMessage(message) : words(message)
        if (said === clientTimedOut || Plain.noAnswer(said)) {
            return unreachableConnectWords
        }
        if (said.indexOf("account setup session ") === 0) {
            return ranOutWords
        }
        return connectCheckFailed(said)
    }

    // ---- keys ----

    readonly property string keyHelper: "Kept on your server. It is never shown again."
    readonly property string revealLabel: "Show the key"
    readonly property string concealLabel: "Hide the key"
    readonly property string savingWords: "Saving…"
    readonly property string pasteKey: "Paste the key"
    readonly property string savedPlaceholder: "Saved — type to replace"
    readonly property string keyFailWords: "Could not save the key."
    readonly property string keyExistsWords: "A key is already saved for this. Replace it in Keys."
    readonly property string keysTitle: "Keys"

    // A key's name as a person reads it: the part after the last dot, underscores as spaces,
    // "api" as "API", the first letter capital.
    function readName(key) {
        var text = words(key).trim()
        var dot = text.lastIndexOf(".")
        if (dot >= 0) {
            text = text.slice(dot + 1)
        }
        var parts = text.replace(/_/g, " ").split(" ").filter(function(part) { return part !== "" })
        for (var i = 0; i < parts.length; ++i) {
            if (parts[i].toLowerCase() === "api") {
                parts[i] = "API"
            }
        }
        var said = parts.join(" ")
        return said === "" ? "" : said.charAt(0).toUpperCase() + said.slice(1)
    }
    // A field the server asks for, as its label.
    function fieldWords(field) {
        var name = words(field).trim()
        return name === "api_key" ? "Key" : name === "username" ? "User name" : name === "password" ? "Password" : readName(name)
    }
    // A saved key's name as its add-on names it. `from` may hold `item` (the page's status item),
    // `items` (any status items) and `surface` (the page as the server sent it): a set's extra
    // that names the key gives "Key for <extra>"; a secret field of the page gives its label.
    function keyName(key, from) {
        var wanted = words(key)
        if (wanted === "") {
            return ""
        }
        var items = []
        if (from && from.item) {
            items.push(from.item)
        }
        var more = from ? listOf(from.items) : []
        for (var m = 0; m < more.length; ++m) {
            items.push(more[m])
        }
        for (var i = 0; i < items.length; ++i) {
            var extras = items[i] ? listOf(items[i].optionalAddons) : []
            for (var e = 0; e < extras.length; ++e) {
                var keys = extras[e] ? listOf(extras[e].secretKeys) : []
                for (var k = 0; k < keys.length; ++k) {
                    if (words(keys[k]) === wanted) {
                        return "Key for " + words(extras[e].title)
                    }
                }
            }
        }
        var sections = from && from.surface ? listOf(from.surface.sections) : []
        for (var s = 0; s < sections.length; ++s) {
            var fields = sections[s] ? listOf(sections[s].fields) : []
            for (var f = 0; f < fields.length; ++f) {
                var field = fields[f]
                if (field && (field.secret === true || words(field.fieldType) === "password") && words(field.id) === wanted) {
                    return words(field.label)
                }
            }
        }
        return readName(wanted)
    }
    // The key sheet's words for one of its uses:
    //   "extra"    an extra's "Add key"          info { title, description, requiredFields }
    //   "action"   an action that needs keys     info { label, requiredFields }
    //   "replace"  "Replace…" on a saved key     info { name, extraTitle ("" when not an extra's) }
    //   "field"    a secret field of a section   info { label, description }
    // Gives { title, line, fields: [{ label, placeholder }], button, busyButton, cancel, helper,
    // reveal, conceal }.
    function keySheet(use, info) {
        var i = info || {}
        function asked(required) {
            var out = []
            var list = listOf(required)
            for (var n = 0; n < list.length; ++n) {
                var label = fieldWords(list[n])
                out.push({ label: label, placeholder: label === "Key" ? pasteKey : "" })
            }
            return out
        }
        var sheet
        if (use === "extra") {
            sheet = { title: "Add a key for " + words(i.title), line: words(i.description),
                      fields: asked(i.requiredFields), button: "Save and turn on" }
        } else if (use === "action") {
            sheet = { title: words(i.label), line: "Add what it needs first. It is kept on your server.",
                      fields: asked(i.requiredFields), button: words(i.label) }
        } else if (use === "replace") {
            sheet = { title: words(i.extraTitle) !== "" ? "Replace the key for " + words(i.extraTitle) : "Replace " + words(i.name),
                      line: "The new key takes the place of the old one.",
                      fields: [{ label: "Key", placeholder: pasteKey }], button: saveWords }
        } else if (use === "field") {
            sheet = { title: words(i.label), line: words(i.description),
                      fields: [{ label: words(i.label), placeholder: "" }], button: saveWords }
        } else {
            sheet = { title: "", line: "", fields: [], button: saveWords }
        }
        sheet.busyButton = savingWords
        sheet.cancel = cancelWords
        sheet.helper = keyHelper
        sheet.reveal = revealLabel
        sheet.conceal = concealLabel
        return sheet
    }
    // Under the key's field when storing it did not work.
    function keyFailed(result) {
        if (Plain.firstMessage(result) === "secret already exists") {
            return keyExistsWords
        }
        var why = Plain.reason(Plain.firstMessage(result))
        return why === "" ? keyFailWords : keyFailWords + " " + why
    }
    // The function an Ask keeps to word a key's failure. It is made here, apart from the press,
    // so that its scope holds nothing that was typed.
    function keyFailExplainer() {
        return function(result) { return root.keyFailed(result) }
    }
    // An extra's key was stored, but turning the extra on did not work.
    function keySavedNotOn(result) {
        var why = Plain.reason(Plain.firstMessage(result))
        return "The key is saved. Could not turn it on." + (why === "" ? "" : " " + why)
    }
    // `extraTitle` is "" for a key that is not a set's extra's; `addonName` the add-on's name.
    function keyRemoveQuestion(name, extraTitle, addonName) {
        var extra = words(extraTitle)
        return {
            title: extra !== "" ? "Remove the key for " + extra + "?" : "Remove " + words(name) + "?",
            message: extra !== "" ? extra + " stops working until a new key is added."
                : words(addonName) + " may stop working until a new key is added.",
            confirmText: "Remove",
            cancelText: "Cancel"
        }
    }
    readonly property var monthNames: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    // "Added 30 Nov", with the year when it is not this year. `now` is for tests.
    function addedWords(createdAt, now) {
        var said = words(createdAt).trim()
        if (said === "") {
            return ""
        }
        var day = new Date(said)
        if (isNaN(day.getTime())) {
            return ""
        }
        var today = now instanceof Date ? now : new Date()
        var out = "Added " + day.getDate() + " " + monthNames[day.getMonth()]
        return day.getFullYear() === today.getFullYear() ? out : out + " " + day.getFullYear()
    }

    // ---- groups, values and details ----

    // An empty section, by its id.
    function emptyWords(sectionId) {
        var id = words(sectionId)
        return id === "queue" ? "Nothing in the queue." : id === "servers" ? "No servers yet." : "Nothing here yet."
    }
    // A secret field's value is never sent: only whether one is saved.
    function secretValueWords(value) {
        return words(value) === "saved" ? "Saved" : "Not set"
    }
    function secretButton(value) {
        return words(value) === "saved" ? "Replace…" : "Add…"
    }
    // A value shown as it reads; a choice's value by its option's label.
    function valueWords(value, options) {
        if (value === undefined || value === null || value === "") {
            return "Not set"
        }
        var choices = listOf(options)
        for (var o = 0; o < choices.length; ++o) {
            if (choices[o] && String(choices[o].value) === String(value)) {
                return words(choices[o].label)
            }
        }
        if (typeof value === "boolean") {
            return value ? "On" : "Off"
        }
        if (typeof value === "number") {
            return String(value)
        }
        if (typeof value === "object") {
            if (typeof value.length === "number") {
                var items = []
                for (var i = 0; i < value.length; ++i) {
                    items.push(valueWords(value[i]))
                }
                return items.length === 0 ? "None" : items.join(", ")
            }
            var pairs = []
            for (var key in value) {
                pairs.push(key + ": " + valueWords(value[key]))
            }
            return pairs.length === 0 ? "None" : pairs.join(", ")
        }
        return String(value)
    }
    function kindWords(kind) {
        var k = words(kind)
        return k === "module" ? "Add-on" : k === "connector" ? "Connector for another add-on" : k === "blueprint" ? "Set-up of a set" : k
    }
    // How far the server trusts an add-on: the server's own word, shown as a word ("first_party"
    // reads "First party"). Nothing when the server gives none.
    function trustWords(level) {
        var t = words(level).trim().replace(/_/g, " ")
        return t === "" ? "" : t.charAt(0).toUpperCase() + t.slice(1)
    }
    // `coreIds` is the ids (or catalogue rows) of what Elixir brings itself. `bundleId` and
    // `bundleName` (optional) are the set a part came with: a part says its set.
    function cameFrom(id, coreIds, bundleId, bundleName) {
        var set = words(bundleId)
        if (set !== "") {
            var setName = words(bundleName).trim()
            if (isStoreId(set)) {
                return setName !== "" ? "The add-on store, with " + setName : "The add-on store"
            }
            return setName !== "" ? "With " + setName : "With its set"
        }
        var said = words(id)
        if (isStoreId(said)) {
            return "The add-on store"
        }
        if (said.indexOf("elixir.modules.") === 0) {
            return "Elixir"
        }
        var core = listOf(coreIds)
        for (var i = 0; i < core.length; ++i) {
            var one = core[i] !== null && typeof core[i] === "object" ? words(core[i].extension_id) : words(core[i])
            if (one === said) {
                return "Elixir"
            }
        }
        return "An add-on list"
    }
    function partsTitle(name) {
        return "Parts of " + words(name)
    }
    // "It also uses Torrent downloader and Usenet downloader."; "" when it uses nothing more.
    function usesWords(names) {
        var joined = joinNames(names)
        return joined === "" ? "" : "It also uses " + joined + "."
    }
    function versionWords(version) {
        return "Version " + words(version)
    }
    readonly property string extrasTitle: "Extras"
    readonly property string aboutTitle: "About it"
    readonly property string madeBy: "Made by"
    readonly property string cameFromLabel: "Came from"
    readonly property string partsLabel: "Parts"
    readonly property string partsNote: "Each part has its own page. Open one to see what it holds and change its settings."
    readonly property string rightNow: "Right now"
    readonly property string detailsWords: "Details for fixing problems"
    readonly property string versionLabel: "Version"
    readonly property string kindLabel: "Kind"
    readonly property string trustLabel: "Trust"
    readonly property string copiesLabel: "Copies"
    readonly property string noCopies: "No copies yet."
    readonly property string serverSaysLabel: "What the server says"
}
