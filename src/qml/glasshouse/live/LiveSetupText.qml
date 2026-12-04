import QtQuick

// The words of Live TV set-up. Not visual and keeps nothing: every function gives words from what
// it is handed, so the page, its sheets and its store say each thing one way.
//
// What the server says is turned into words in one place only, `text.reasonOf(error, "setup",
// where)` of Live TV's own words, which this part holds as `text` and quotes where Live TV already
// has the words (the VPN line, Live TV switched off, "Try again", the fold's title, no answer, an
// answer Elixir could not read), so the two pages always agree.
//
//   the headings, lines, buttons, sheets' words and fixed sentences  readonly properties
//   question(kind, ctx)              a question asked before a change, for the page's confirm
//   rowWord(where, state)            a row's status word and its tone, from one table
//   sourcesStateOf, watchingStateOf  which row state an add-on or a playback is in
//   modeStrength, everyoneRule(Of), weakerThanServer, ruleInForce(Of)  the VPN rule in force,
//                                    chosen as the server chooses it
//   noteToneOf(words, reason)        the tone of a note left on a row, a sheet or the VPN group
//   sinceWords, spanWords, playbackLine  the times of a playback
//   kindWords, placeWords, whatWords, lineOf, addressOf  an allowed address
//   draftProblemsOf(draft), draftBroken(draft)  the rules the address sheet checks before sending
//   keyProblemOf(name, inUse)        the rules the key sheet checks before sending
//   failureFold, playbackFold, fold… the rows of "Details for fixing problems"
//   footLines(rights)                what this person cannot do here, and who can
//   pageLineOf(rights)               the heading's line, naming only what this person sees
//   nameUnknownLine(n), keyInUse(name)  a row's line with nothing to name
//
// Codes and numbers appear only in the folds, in grey. Lists may be the client's own: they are
// read by their length, never asked whether they are arrays.
QtObject {
    id: root

    // Live TV's own words, quoted where set-up says the same thing.
    readonly property LiveText text: LiveText {}

    // ---- small helpers ----

    function words(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function listOf(value) {
        return value !== null && value !== undefined && typeof value === "object" && typeof value.length === "number" ? value : []
    }
    function upperFirst(said) {
        return said === "" ? "" : said.charAt(0).toUpperCase() + said.slice(1)
    }

    // ---- headings and grey lines ----

    readonly property string pageTitle: "Live TV set-up"
    readonly property string pageLine: "Where Live TV comes from, who can watch it and who is watching now"
    // The heading's line of a person who sees the keys alone.
    readonly property string pageLineKeys: "The keys that protect Live TV"
    // The heading's line, naming only what this person sees. `rights` is the store's { mayList,
    // mayProtect, mayKeys } (as footLines takes them), or { keysAlone }: the keys alone read
    // pageLineKeys; everyone who sees more than the keys, and nothing handed, reads pageLine.
    function pageLineOf(rights) {
        var r = rights || {}
        var keysAlone = r.keysAlone === true || (r.mayKeys === true && r.mayList !== true && r.mayProtect !== true)
        return keysAlone ? pageLineKeys : pageLine
    }
    readonly property string sourcesHeading: "Where Live TV comes from"
    readonly property string whoHeading: "Who can watch"
    readonly property string watchingHeading: "Watching now"
    readonly property string faultsHeading: "Stopped with a fault"
    readonly property string protectHeading: "Protect Live TV"
    readonly property string advancedHeading: "Rarely needed"
    readonly property string addressesHeading: "Allowed addresses"
    readonly property string addressesLine: "Where the server may fetch Live TV from."
    readonly property string keysHeading: "Security keys"
    readonly property string keysLine: "Keys for stream addresses, sign-in links and the record of changes. Elixir never shows a key."
    readonly property string whoNote: "Only your own profiles and your household's profiles can be listed here."
    readonly property string savedAsChanged: "Changes are saved as you make them."
    readonly property string listsOffLine: "Live TV's lists are switched off on this server."

    // ---- empty and failed groups ----

    readonly property string sourcesEmpty: "No add-on brings Live TV yet."
    readonly property string watchingEmpty: "Nobody is watching Live TV."
    readonly property string addressesEmpty: "No allowed addresses."
    readonly property string readFailed: "Couldn't read this part."
    readonly property string notAllowedLine: "You can't change this part on this server."
    // The owner's button of an empty first group.
    readonly property string openStore: "Open the add-on store"

    // ---- rows of "Where Live TV comes from" ----

    readonly property string addonWord: text.addonWords
    readonly property string nameUnknown: "Elixir couldn't read its name."
    // The line of an add-on whose name cannot be read: the sentence about its name, then how many
    // are watching it ("Elixir couldn't read its name. 3 watching now."); the sentence alone for
    // nobody.
    function nameUnknownLine(n) {
        var watching = watchingWords(n)
        return watching !== "" ? nameUnknown + " " + watching + "." : nameUnknown
    }
    readonly property string offEveryone: "Turned off for everyone"
    readonly property string offInAddons: "Turned off in Add-ons"
    readonly property string offOther: "Turned off"
    readonly property string openAddon: "Open add-on"
    readonly property string turnOffItem: "Turn off for everyone…"
    readonly property string turnOn: "Turn on"
    // The line of an add-on the server holds as not trusted, in Live TV's own words.
    readonly property string notTrustedLine: text.addonReason({ readiness: "disabled", disabledReason: "provider_untrusted" }, null)

    // The title of an add-on whose name cannot be read: "Add-on" alone, or numbered in the
    // server's order ("Add-on 1", "Add-on 2") when `count` add-ons have no name, so that two never
    // read the same. `number` counts from 1.
    function addonNumbered(number, count) {
        return Number(count) > 1 ? addonWord + " " + words(number) : addonWord
    }

    // "" for nobody, "1 watching now", "3 watching now".
    function watchingWords(n) {
        var count = Number(n)
        if (!(count > 0)) {
            return ""
        }
        return count + " watching now"
    }
    // The spoken name of a row's More button.
    function more(title) {
        return "More for " + words(title)
    }

    // ---- rows of "Who can watch" ----

    readonly property string ownerAlways: "Owner · can always watch"
    readonly property string adminAlways: "Admin · can always watch"
    readonly property string cantShow: "Elixir can't show what is set."
    readonly property string change: "Change…"

    // A change made here, said on the person's row. `choice` is "watch", "browse" or "none";
    // `addon` names the add-on when two or more bring Live TV, else "".
    function setJustNow(choice, addon) {
        var c = words(choice)
        var said = c === "watch" ? "can watch" : c === "browse" ? "can only browse" : c === "none" ? "can't see Live TV" : ""
        if (said === "") {
            return ""
        }
        var name = words(addon)
        return name !== "" ? "Set just now on " + name + ": " + said : "Set just now: " + said
    }

    // ---- rows of "Watching now" and "Stopped with a fault" ----

    readonly property string someoneElse: "Someone on another account"
    readonly property string stop: "Stop…"

    function showAll(n) {
        return "Show all (" + words(n) + ")"
    }
    // A day and a clock: "Dec 2, 5:55 PM".
    function dayClock(ms) {
        return Qt.formatDateTime(new Date(ms), "MMM d") + ", " + text.clock(ms)
    }
    // "since 5:55 PM" today, "since Dec 2, 5:55 PM" another day; "" with no start.
    function sinceWords(ms, nowMs) {
        if (!text.has(ms)) {
            return ""
        }
        return "since " + (text.dayDiff(ms, nowMs) === 0 ? text.clock(ms) : dayClock(ms))
    }
    // A playback that stopped: "4:00 to 4:36 PM" within one half of today, "11:50 AM to 12:20 PM"
    // across noon, with the day first on another day ("Dec 1, 4:00 to 4:36 PM"), both days when it
    // ran over midnight ("Dec 2, 11:50 PM to Dec 3, 12:20 AM"), and "from 4:00 PM" with no end.
    function spanWords(startMs, endMs, nowMs) {
        if (!text.has(startMs)) {
            return ""
        }
        var today = text.dayDiff(startMs, nowMs) === 0
        if (!text.has(endMs)) {
            return "from " + (today ? text.clock(startMs) : dayClock(startMs))
        }
        if (text.dayDiff(endMs, startMs) !== 0) {
            return dayClock(startMs) + " to " + dayClock(endMs)
        }
        var span = (text.sameHalf(startMs, endMs) ? text.bareClock(startMs) : text.clock(startMs)) + " to " + text.clock(endMs)
        return today ? span : Qt.formatDateTime(new Date(startMs), "MMM d") + ", " + span
    }
    // "<add-on> · <when>"; with no name, the time alone with a capital ("Since 5:55 PM").
    function playbackLine(addonName, when) {
        var name = words(addonName)
        var time = words(when)
        if (name === "") {
            return upperFirst(time)
        }
        return time === "" ? name : name + " · " + time
    }

    // ---- "Protect Live TV" ----

    readonly property string whomLabel: "For whom"
    readonly property string everyone: "Everyone"
    readonly property string modeHeading: "When to use the VPN"
    readonly property string modeOff: "Off"
    readonly property string modePrefer: "Use the VPN when it works"
    readonly property string modeRequire: "Always use the VPN"
    readonly property string vpnHeading: "VPN to use"
    readonly property string vpnNotReady: "Not ready right now"
    readonly property string fallback: "If the VPN is down, play without it"
    readonly property string fallbackHelp: "When this is off, Live TV doesn't play while the VPN is down."
    readonly property string strictest: "The strictest rule that applies always wins."
    readonly property string addonRule: "One add-on has a rule of its own, set outside the app."
    readonly property string addonRules: "Some add-ons have rules of their own, set outside the app."
    readonly property string noVpn: "No VPN is set up on this server."
    readonly property string saved: "Saved"
    readonly property string savedNotRead: "Saved, but Elixir couldn't read it back."

    function modeHeadingFor(name) {
        return "When " + words(name) + " uses the VPN"
    }
    // A rule's mode in the choice's own words; "" for a mode the app does not know.
    function modeWords(mode) {
        var m = words(mode)
        return m === "off" ? modeOff : m === "prefer_protected" ? modePrefer : m === "require_protected" ? modeRequire : ""
    }
    // What the server says of its VPNs while one is set up. No "Ready": the server's own word says
    // only that a VPN is set up, not that it works now.
    function vpnReady(inUse, free) {
        return words(inUse) + " in use, " + words(free) + " free"
    }
    // The grey line under the choices for everyone while some are weaker than the server's own
    // default: `choiceWords` is that default in the choice's own words.
    function serverAsksLine(choiceWords) {
        return "This server's own settings ask for at least “" + words(choiceWords) + "”. That is changed in the server's settings, not from the app."
    }
    // The same from the server's own default mode; "" while it asks for nothing ("off") or for a
    // mode the app does not know.
    function serverAsksLineFor(mode) {
        return modeStrength(mode) > 0 && modeWords(mode) !== "" ? serverAsksLine(modeWords(mode)) : ""
    }

    // ---- the rule in force, chosen as the server chooses it ----

    // The server takes the strongest of its own settings' default, the row saved for everyone, a
    // row for the add-on and the person's own row; of two equally strong, the later in that list,
    // with its fall-back and its VPN. A row is { mode, policyId, allowFallback, revision } as the
    // client hands it (an item of `assignments`, or `defaultPolicy`), or null when there is none.
    // Nothing handed in is written into; every answer is a plain new object.

    // 0 for "off" and for a mode the app does not know, 1 for "prefer_protected", 2 for
    // "require_protected".
    function modeStrength(mode) {
        var m = words(mode)
        return m === "require_protected" ? 2 : m === "prefer_protected" ? 1 : 0
    }
    function isRow(value) {
        return value !== null && value !== undefined && typeof value === "object"
    }
    // A mode from a mode, a rule ({ mode }) or a status ({ defaultPolicy }).
    function modeOfValue(value) {
        if (!isRow(value)) {
            return words(value)
        }
        if (isRow(value.defaultPolicy)) {
            return words(value.defaultPolicy.mode)
        }
        return words(value.mode)
    }
    // The rows of a status's `assignments` of one kind and key ("server_default" takes any key).
    function assignmentOf(status, scopeType, scopeKey) {
        var list = isRow(status) ? listOf(status.assignments) : []
        for (var i = 0; i < list.length; ++i) {
            var row = list[i]
            if (isRow(row) && words(row.scopeType) === scopeType
                    && (scopeType === "server_default" || (words(scopeKey) !== "" && words(row.scopeKey) === words(scopeKey)))) {
                return row
            }
        }
        return null
    }
    // { mode, policyId, allowFallback } of the strongest of `rows` in order, the later of equals;
    // with `index` the place in `rows` of the one that stands. A missing row is passed over; with
    // none, "Off" from the first place.
    function strongestOf(rows) {
        var held = { mode: "off", policyId: "", allowFallback: false, index: 0 }
        var first = true
        for (var i = 0; i < rows.length; ++i) {
            var row = rows[i]
            if (!isRow(row)) {
                continue
            }
            var mode = words(row.mode) !== "" ? words(row.mode) : "off"
            if (first || modeStrength(mode) >= modeStrength(held.mode)) {
                held = { mode: mode, policyId: words(row.policyId), allowFallback: row.allowFallback === true, index: i }
            }
            first = false
        }
        return held
    }
    // The rule for everyone: the stronger of the server's own default (`serverDefault`, its
    // `defaultPolicy`) and the row saved for everyone (`savedRow`, its "server_default" row);
    // equally strong, the saved row. Gives { mode, policyId, allowFallback, fromServer, saved,
    // revision }: `fromServer` is true when the server's own default stands (also when nothing is
    // saved); `saved` whether a row for everyone is saved, and `revision` that row's number (0 for
    // none), which a change for everyone is sent with, whichever rule stands.
    function everyoneRule(serverDefault, savedRow) {
        var held = strongestOf([serverDefault, savedRow])
        var saved = isRow(savedRow)
        return { mode: held.mode, policyId: held.policyId, allowFallback: held.allowFallback,
                 fromServer: !saved || held.index === 0, saved: saved, revision: saved ? Number(savedRow.revision) || 0 : 0 }
    }
    // The same from the status as the client hands it ({ defaultPolicy, assignments }).
    function everyoneRuleOf(status) {
        return everyoneRule(isRow(status) ? status.defaultPolicy : null, assignmentOf(status, "server_default", ""))
    }
    // Whether a choice for everyone is weaker than the server's own default: such a choice cannot
    // take effect, so it is greyed and never sent. `serverDefault` is that default's mode, its
    // `defaultPolicy` or the whole status; nothing known asks for nothing.
    function weakerThanServer(mode, serverDefault) {
        return modeStrength(mode) < modeStrength(modeOfValue(serverDefault))
    }
    // The rule in force for one person on one add-on, from all four rows. Gives { mode, policyId,
    // allowFallback, source }, `source` "server", "everyone", "addon" or "person": the row that
    // stands.
    function ruleInForce(serverDefault, everyoneRow, addonRow, personRow) {
        var held = strongestOf([serverDefault, everyoneRow, addonRow, personRow])
        var sources = ["server", "everyone", "addon", "person"]
        return { mode: held.mode, policyId: held.policyId, allowFallback: held.allowFallback, source: sources[held.index] }
    }
    // The same from the status as the client hands it, for the add-on `providerId` and the
    // profile `profileId` ("" for none: its rows do not count).
    function ruleInForceOf(status, providerId, profileId) {
        return ruleInForce(isRow(status) ? status.defaultPolicy : null, assignmentOf(status, "server_default", ""),
                           assignmentOf(status, "provider", providerId), assignmentOf(status, "profile", profileId))
    }
    // One person's own rule with the sentence about the strictest rule after it.
    function ownRule(name, mode) {
        return ownRuleAlone(name, mode) + " " + strictest
    }
    // One person's own rule, without that sentence.
    function ownRuleAlone(name, mode) {
        return words(name) + " has its own rule: " + modeWords(mode) + "."
    }
    // The line under "Everyone": each person's own rule in order (`rules` a list of { name, mode }),
    // then the sentence about the strictest rule, said once; the sentence alone for nobody.
    function ownRulesLine(rules) {
        var given = listOf(rules)
        var said = []
        for (var i = 0; i < given.length; ++i) {
            said.push(ownRuleAlone(given[i].name, given[i].mode))
        }
        said.push(strictest)
        return said.join(" ")
    }
    function forEveryone(mode) {
        return "For everyone: " + modeWords(mode) + ". " + strictest
    }
    // The orange line naming the profiles whose rule needs the VPN while it is not ready; "" for
    // none.
    function vpnLineFor(names) {
        var given = listOf(names)
        if (given.length === 0) {
            return ""
        }
        var who = given.length === 1 ? words(given[0])
                : given.length === 2 ? words(given[0]) + " and " + words(given[1])
                : given.length + " profiles"
        return "Live TV must use the VPN for " + who + ", and the VPN isn't ready."
    }

    // ---- "Allowed addresses" ----

    readonly property string addAddress: "Add an address…"
    readonly property string edit: "Edit…"
    readonly property string remove: "Remove…"
    readonly property var kindChoices: [{ value: "http", label: "Web" }, { value: "https", label: "Secure web" },
                                        { value: "rtmp", label: "RTMP" }, { value: "srt", label: "SRT" }]
    readonly property var placeChoices: [{ value: "public", label: "On the internet" },
                                         { value: "private_lan", label: "On your home network" }]

    function kindWords(scheme) {
        var s = words(scheme)
        return s === "http" ? "Web" : s === "https" ? "Secure web" : s === "rtmp" ? "RTMP" : s === "srt" ? "SRT" : ""
    }
    function placeWords(scope) {
        var s = words(scope)
        return s === "public" ? "on the internet" : s === "private_lan" ? "on your home network" : ""
    }
    // What the server does with an address.
    function whatWords(fetch, signIn, direct) {
        if (signIn === true && direct === true) {
            return "fetched by the server, with the add-on's sign-in; apps may play from it directly"
        }
        if (signIn === true) {
            return "fetched by the server, with the add-on's sign-in"
        }
        if (direct === true) {
            return "fetched by the server; apps may play from it directly"
        }
        return fetch === true ? "the server may fetch from here" : "the server doesn't fetch from here"
    }
    // An address's line: "Secure web · on the internet · the server may fetch from here".
    function lineOf(scheme, networkScope, fetch, signIn, direct) {
        var parts = []
        var kind = kindWords(scheme)
        var place = placeWords(networkScope)
        if (kind !== "") {
            parts.push(kind)
        }
        if (place !== "") {
            parts.push(place)
        }
        parts.push(whatWords(fetch, signIn, direct))
        return parts.join(" · ")
    }
    // An address as it was typed: the host, its port unless it is the web's usual one (80 for
    // plain web, 443 for secure web; an RTMP or SRT address always shows it), then the path.
    function addressOf(scheme, hostName, port, path) {
        var s = words(scheme)
        var p = words(port).trim()
        var usual = s === "http" ? 80 : s === "https" ? 443 : -1
        var shown = p !== "" && Number(p) !== usual ? ":" + p : ""
        return words(hostName) + shown + words(path)
    }

    // ---- "Security keys" ----

    function keyTitle(domain) {
        var d = words(domain)
        return d === "envelope" ? "Locks stream addresses" : d === "token_hash" ? "Protects sign-in links"
             : d === "audit" ? "Signs the record of changes" : ""
    }
    function keyPurpose(domain) {
        var d = words(domain)
        return d === "envelope" ? "locking stream addresses" : d === "token_hash" ? "protecting sign-in links"
             : d === "audit" ? "signing the record of changes" : ""
    }
    // A key the server names with nothing.
    readonly property string noKeyNamed: "The server names no key in use."
    function keyInUse(name) {
        var n = words(name)
        return n.trim() === "" ? noKeyNamed : "Key in use: " + n
    }

    // ---- the calm panel for nobody, and spoken names ----

    readonly property string noneText: "You can't change Live TV on this server."
    readonly property string back: "Back"
    readonly property string refreshName: "Refresh Live TV set-up"
    readonly property string loadingName: "Loading Live TV set-up"
    function loadingGroupName(title) {
        return "Loading " + words(title)
    }

    // ---- the questions asked first: one table ----

    // `kind` is turnOff, stop, changeAddress, removeAddress, vpnOff or fallbackOn; `ctx` is
    // { name, addonName, isOwner, turnOnHere }, a name of "" taking the nameless form.
    // `turnOnHere` is false when the add-on's row will not offer "Turn on" after it is turned off
    // (the app does not know the add-on's copy): the owner is then sent to Add-ons. Gives { title, message,
    // confirmText, cancelText, icon, destructive } for the page's confirm; a kind that asks
    // nothing gives empty words.
    function question(kind, ctx) {
        var c = ctx || {}
        var name = words(c.name)
        var addon = words(c.addonName)
        var addonInside = addon !== "" ? addon : "this add-on"
        function out(title, message, confirmText, icon) {
            return { title: title, message: message, confirmText: confirmText, cancelText: cancel, icon: icon, destructive: true }
        }
        if (kind === "turnOff") {
            return out("Turn off " + addonInside + " for everyone?",
                       "This turns off the whole add-on, not only its Live TV. Anyone watching it now is stopped. "
                       + (c.isOwner !== true ? "Only the owner of the server can turn it on again."
                          : c.turnOnHere === false ? "You can turn it on again in Add-ons." : "You can turn it on again here."),
                       "Turn off", "warning")
        }
        if (kind === "stop") {
            return out("Stop this playback?", name !== "" ? "This stops what " + name + " is watching." : "This playback stops.", "Stop", "close")
        }
        if (kind === "changeAddress" || kind === "removeAddress") {
            var editing = kind === "changeAddress"
            return out(editing ? "Change this address?" : "Remove this address?",
                       "People watching " + addonInside + " now are stopped.", editing ? "Change" : "Remove", "warning")
        }
        if (kind === "vpnOff") {
            return name !== ""
                ? out("Stop using the VPN for " + name + "?", "The rule for " + name + " alone is turned off. The rule for everyone still applies.",
                      "Stop using it", "warning")
                : out("Stop using the VPN for Live TV?", "Live TV may then play without the VPN, unless a stricter rule applies.",
                      "Stop using it", "warning")
        }
        if (kind === "fallbackOn") {
            return out("Play without the VPN while it's down?",
                       "If the VPN fails for a playback, Live TV plays it without the VPN, unless a stricter rule applies.", "Play without it", "warning")
        }
        return { title: "", message: "", confirmText: "", cancelText: cancel, icon: "", destructive: true }
    }

    // ---- the sheets ----

    readonly property string cancel: "Cancel"
    readonly property string save: "Save"

    // "Change who can watch".
    readonly property string whoTitle: "Change who can watch"
    readonly property string addonLabel: "Add-on"
    readonly property string whoWatch: "Can watch"
    readonly property string whoWatchLine: "Sees what's on and can play it."
    readonly property string whoBrowse: "Can only browse"
    readonly property string whoBrowseLine: "Sees what's on, but can't play it."
    readonly property string whoNone: "Can't see Live TV"
    function whoIntro(name) {
        return "Elixir can't show what is set for " + words(name) + " now. What you choose here takes its place."
    }
    function whoNoneLine(name) {
        return "Live TV is hidden for " + words(name) + "."
    }
    // Shown before the buttons while "Can only browse" or "Can't see Live TV" is chosen. A narrowing
    // stops only the playbacks of the add-on it is for: `addonName` names it ("" says Live TV).
    function whoStops(name, addonName) {
        var addon = words(addonName)
        return "If " + words(name) + " is watching " + (addon !== "" ? addon : "Live TV") + " now, it stops."
    }

    // The address sheet.
    readonly property string addressAddTitle: "Add an address"
    readonly property string addressEditTitle: "Edit an address"
    readonly property string kindLabel: "Kind of address"
    readonly property string placeLabel: "Where it is"
    readonly property string hostLabel: "Address"
    // The example shown in the empty address field.
    readonly property string hostExample: "channels.example.com"
    readonly property string portLabel: "Port"
    readonly property string pathLabel: "Path starts with"
    readonly property string fetchTick: "The server may fetch from here"
    readonly property string signInTick: "Send the add-on's sign-in to this address"
    readonly property string directTick: "Let apps play from this address directly"
    readonly property string addAddressButton: "Add address"
    function addressFor(addonName) {
        var name = words(addonName)
        return name !== "" ? "For " + name : "For this add-on"
    }

    // "Use another key".
    readonly property string keyStopsAll: "Everyone watching Live TV through the server is stopped when this key changes."
    readonly property string keyNameLabel: "Name of a key already set up on the server"
    readonly property string keyHelp: "Keys are added to the server by whoever installs it. Elixir never shows a key."
    readonly property string useKey: "Use this key"
    function keySheetTitle(domain) {
        return "Use another key for " + keyPurpose(domain)
    }
    function keySheetInUse(name) {
        return "In use now: " + words(name)
    }

    // ---- notes after a change, and the other fixed sentences ----

    readonly property string turnedOn: "Turned on just now."
    readonly property string keyChanged: "Key changed just now."
    readonly property string nothingChanged: "Nothing changed."
    readonly property string changedMeanwhile: text.setupChangedWords
    readonly property string stopRefusedTwice: "It changed on the server each time Elixir tried to stop it, so it wasn't stopped. This is how it is now."
    readonly property string waitOther: "Wait a moment: another change is still being saved."
    readonly property string noAnswerSaved: "Elixir didn't get an answer, so it can't tell whether this was saved."
    readonly property string addonUnread: "Elixir couldn't read this add-on's details. Refresh and try again."
    readonly property string addressGone: "This address isn't there any more."

    // After the key that protects sign-in links changed, with how many playbacks it stopped.
    function keyChangedStopped(n) {
        var count = Number(n)
        return keyChanged + (count === 1 ? " 1 playback was stopped."
                             : count > 1 ? " " + count + " playbacks were stopped."
                             : " No playback was stopped.")
    }

    // ---- row words and tones: one table ----

    // Status words take StatusWord's tones: good, attention, bad, busy (a spinner) and quiet
    // (grey). "keeper" is the Settings row, which says the rule for everyone as group 4 does and
    // "Checking…" while it reads with nothing known yet. Starting and picking up again are quiet:
    // the list is not read by the clock, so a spinner would never stop.
    readonly property var rowWords: [
        { where: "sources", state: "ready", word: "Ready", tone: "good" },
        { where: "sources", state: "needsAccount", word: "Needs you", tone: "attention" },
        { where: "sources", state: "notWorking", word: "Not working", tone: "bad" },
        { where: "sources", state: "off", word: "Off", tone: "quiet" },
        { where: "sources", state: "turningOff", word: "Turning off…", tone: "busy" },
        { where: "sources", state: "turningOn", word: "Turning on…", tone: "busy" },
        { where: "sources", state: "untrusted", word: "Off", tone: "quiet" },
        { where: "sources", state: "starting", word: "Starting", tone: "quiet" },
        { where: "watching", state: "playing", word: "Playing", tone: "good" },
        { where: "watching", state: "starting", word: "Starting", tone: "quiet" },
        { where: "watching", state: "pickingUp", word: "Picking up again", tone: "quiet" },
        { where: "protect", state: "off", word: "Off", tone: "quiet" },
        { where: "protect", state: "prefer_protected", word: "Use the VPN when it works", tone: "good" },
        { where: "protect", state: "require_protected", word: "Always use the VPN", tone: "good" },
        { where: "keeper", state: "reading", word: "Checking…", tone: "busy" }
    ]
    // { word, tone } of a row in a state; { "", "" } when the table has none.
    function rowWord(where, state) {
        var w = words(where)
        var s = words(state)
        for (var pass = 0; pass < 2; ++pass) {
            // The Settings row says the rule for everyone as group 4 does.
            var place = pass === 0 ? w : w === "keeper" ? "protect" : ""
            for (var i = 0; place !== "" && i < rowWords.length; ++i) {
                if (rowWords[i].where === place && rowWords[i].state === s) {
                    return { word: rowWords[i].word, tone: rowWords[i].tone }
                }
            }
        }
        return { word: "", tone: "" }
    }
    // An add-on's row state: its own change while it is out, then not trusted, then off, then its
    // account, then starting, then not working, then ready. `changing` is "turnOff", "turnOn" or
    // "". `browseReason` is the add-on's `disabledReason` in Live TV's lists and `adminReason` its
    // `disabledReason` in the administration list, each "" or left out when not known.
    // "untrusted" (the lists' "provider_untrusted") reads "Off" with `notTrustedLine` and is
    // offered no "Turn on"; "starting" (the administration list's "driver_not_ready") reads a quiet
    // "Starting".
    function sourcesStateOf(changing, readiness, needsAccount, browseReason, adminReason) {
        var r = words(readiness)
        if (changing === "turnOff") {
            return "turningOff"
        }
        if (changing === "turnOn") {
            return "turningOn"
        }
        if (words(browseReason) === "provider_untrusted") {
            return "untrusted"
        }
        if (r === "disabled") {
            return "off"
        }
        if (needsAccount === true) {
            return "needsAccount"
        }
        if (words(adminReason) === "driver_not_ready") {
            return "starting"
        }
        if (r === "degraded" || r === "unavailable") {
            return "notWorking"
        }
        return "ready"
    }
    // A playback's row state from the server's own state; "" for one the app does not know.
    function watchingStateOf(state) {
        switch (words(state)) {
        case "playing":
            return "playing"
        case "resolving":
        case "planning":
        case "provisioning_egress":
        case "starting_remux":
        case "ready":
            return "starting"
        case "reconnecting":
        case "refreshing":
        case "failing_over":
            return "pickingUp"
        }
        return ""
    }
    // A note's tone: "good" for a change done, "calm" for a wait or a change refused because the
    // state moved on, "attention" for something the person can do (an add-on's account or key, a
    // rule saved but not read back), "bad" for every other refusal, no answer and an answer the app
    // cannot read. `reason` is the reasonOf answer the words came from, or null.
    function noteToneOf(said, reason) {
        var s = words(said)
        if (s === turnedOn || s === saved || s.indexOf(keyChanged) === 0) {
            return "good"
        }
        if (s === waitOther || s === changedMeanwhile || s === stopRefusedTwice || s === nothingChanged) {
            return "calm"
        }
        if (s === savedNotRead || (reason !== null && reason !== undefined && reason.needsAccount === true)) {
            return "attention"
        }
        return "bad"
    }

    // ---- every rule the app checks before sending ----

    // The address sheet's rules, in the order they are checked; each field shows the first it
    // breaks. The texts are read trimmed, as they are sent. The empty address is shown only once
    // its field was touched, but keeps the sheet from sending before that too. The rules are the
    // server's own check of an allowed address, nowhere stricter and nowhere laxer, with two
    // exceptions: an address longer than 253 is refused, as the app's client refuses to send it;
    // and an address with letters outside English is turned into its international form by the
    // server, which the app cannot work out, so only the checks that do not need that form are
    // made on it.
    readonly property var draftRules: [
        { rule: "hostEmpty", field: "host", words: "Give the address." },
        { rule: "hostShape", field: "host", words: "Give only the address, without /, ?, # or @." },
        { rule: "hostPort", field: "host", words: "Give the port in its own field." },
        { rule: "hostIp", field: "host", words: "This IPv6 address isn't written right." },
        { rule: "hostChars", field: "host", words: "An address has only letters, numbers, dots and dashes." },
        { rule: "hostLength", field: "host", words: "This address is too long." },
        { rule: "hostLabel", field: "host", words: "Each part between dots has 1 to 63 characters and can't start or end with a dash." },
        { rule: "port", field: "port", words: "Give a port from 1 to 65535." },
        { rule: "pathStart", field: "path", words: "The path must start with /." },
        { rule: "pathShape", field: "path", words: "The path can't have ? or #." },
        { rule: "pathChars", field: "path", words: "The path can't have spaces, \\ or *." },
        { rule: "pathEscape", field: "path", words: "Each % in the path needs two of 0 to 9 or A to F after it." },
        { rule: "pathEscapeKind", field: "path", words: "A % in the path can't stand for /, \\, a dot or a hidden character." },
        { rule: "pathLength", field: "path", words: "This path is too long." },
        { rule: "streamFetchOnly", field: "fetch", words: "RTMP and SRT addresses can only be fetched by the server." },
        { rule: "signInSecure", field: "signIn", words: "Sending the sign-in needs a secure web address the server may fetch from." },
        { rule: "directHome", field: "direct", words: "An address on your home network can't be played from directly." },
        { rule: "directSecure", field: "direct", words: "Playing straight from here needs a secure web address the server may fetch from." },
        { rule: "directSignIn", field: "direct", words: "Letting apps play directly can't go with sending the sign-in." }
    ]
    // The length of a text in UTF-8 bytes, as the server measures it.
    function byteLength(said) {
        var n = 0
        for (var i = 0; i < said.length; ++i) {
            var c = said.charCodeAt(i)
            if (c < 0x80) {
                n += 1
            } else if (c < 0x800) {
                n += 2
            } else if (c >= 0xD800 && c <= 0xDBFF && i + 1 < said.length) {
                // A pair of halves is one character of four bytes.
                n += 4
                ++i
            } else {
                n += 3
            }
        }
        return n
    }
    // An IPv4 address as the server reads one: four numbers from 0 to 255, no nought before a number.
    function isIpv4(said) {
        var parts = said.split(".")
        if (parts.length !== 4) {
            return false
        }
        for (var i = 0; i < parts.length; ++i) {
            if (!/^(0|[1-9][0-9]{0,2})$/.test(parts[i]) || Number(parts[i]) > 255) {
                return false
            }
        }
        return true
    }
    // An IPv6 address as the server reads one: eight groups of 1 to 4 hex digits, an IPv4 address
    // standing for the last two, and "::" once for one group or more.
    function isIpv6(said) {
        function groupsOf(part) {
            if (part === "") {
                return 0
            }
            var groups = part.split(":")
            var count = 0
            for (var i = 0; i < groups.length; ++i) {
                if (i === groups.length - 1 && groups[i].indexOf(".") >= 0) {
                    if (!isIpv4(groups[i])) {
                        return -1
                    }
                    count += 2
                } else if (/^[0-9A-Fa-f]{1,4}$/.test(groups[i])) {
                    count += 1
                } else {
                    return -1
                }
            }
            return count
        }
        var halves = said.split("::")
        if (halves.length > 2) {
            return false
        }
        if (halves.length === 1) {
            return groupsOf(said) === 8
        }
        var head = groupsOf(halves[0])
        var tail = groupsOf(halves[1])
        // An IPv4 address only at the very end.
        if (head < 0 || tail < 0 || halves[0].indexOf(".") >= 0) {
            return false
        }
        return head + tail <= 7
    }
    // Whether the server reads the address as an IP address, with or without brackets.
    function isIpAddress(host) {
        var bare = host.length >= 2 && host.charAt(0) === "[" && host.charAt(host.length - 1) === "]" ? host.slice(1, -1) : host
        return bare.indexOf(":") >= 0 ? isIpv6(bare) : isIpv4(bare)
    }
    // A port typed after the address: "host:8443", "[2001:db8::1]:8443", "host:".
    function looksLikePort(host) {
        return /^[^:\[\]]*:[0-9]*$/.test(host) || /^\[[^\]]*\]:[0-9]*$/.test(host)
    }
    // A character the server never takes in an address: a hidden one, a space, \ or *; and in an
    // address of English letters alone, anything but letters, numbers, dots and dashes.
    function hostCharsBroken(host) {
        if (/[\u0000-\u0020\u007F-\u009F\\*]/.test(host)) {
            return true
        }
        // Letters outside English are the server's to turn into their international form.
        var plain = host.replace(/[^\u0000-\u007F]/g, "a")
        return !/^[A-Za-z0-9.-]*$/.test(plain)
    }
    // Each part between dots, of an address of English letters alone, once the dots at its end are
    // taken off: 1 to 63 characters, not starting or ending with a dash.
    function hostLabelsBroken(host) {
        if (/[^\u0000-\u007F]/.test(host)) {
            return false
        }
        var labels = host.replace(/\.+$/, "").split(".")
        for (var i = 0; i < labels.length; ++i) {
            var label = labels[i]
            if (label.length === 0 || label.length > 63 || label.charAt(0) === "-" || label.charAt(label.length - 1) === "-") {
                return true
            }
        }
        return false
    }
    // A %-escape that stands for /, \, a dot or a hidden character.
    function pathEscapeKindBroken(path) {
        var found = path.match(/%[0-9A-Fa-f]{2}/g) || []
        for (var i = 0; i < found.length; ++i) {
            var code = parseInt(found[i].slice(1), 16)
            if (code === 0x2F || code === 0x5C || code === 0x2E || code < 0x20 || code === 0x7F) {
                return true
            }
        }
        return false
    }
    function breaksRule(rule, d) {
        var stream = d.kind === "rtmp" || d.kind === "srt"
        var secureFetched = d.kind === "https" && d.fetch === true
        var ip = isIpAddress(d.host)
        switch (rule) {
        case "hostEmpty":
            return d.host === ""
        case "hostShape":
            return /[\/?#@]/.test(d.host)
        case "hostPort":
            return !ip && d.host.indexOf(":") >= 0 && looksLikePort(d.host)
        case "hostIp":
            return !ip && d.host.indexOf(":") >= 0 && !looksLikePort(d.host)
        case "hostChars":
            return !ip && hostCharsBroken(d.host)
        case "hostLength":
            return d.host.length > 253 || byteLength(d.host) > 255
        case "hostLabel":
            return !ip && d.host !== "" && hostLabelsBroken(d.host)
        case "port":
            return !/^[0-9]+$/.test(d.port) || Number(d.port) < 1 || Number(d.port) > 65535
        case "pathStart":
            return d.path === "" || d.path.charAt(0) !== "/"
        case "pathShape":
            return /[?#]/.test(d.path)
        case "pathChars":
            return /[\u0000-\u0020\u007F-\u009F\\*]/.test(d.path)
        case "pathEscape":
            return /%(?![0-9A-Fa-f]{2})/.test(d.path)
        case "pathEscapeKind":
            return pathEscapeKindBroken(d.path)
        case "pathLength":
            return byteLength(d.path) > 2048
        case "streamFetchOnly":
            return stream && (d.fetch !== true || d.signIn === true || d.direct === true)
        case "signInSecure":
            return d.signIn === true && !stream && !secureFetched
        case "directHome":
            return d.direct === true && d.place === "private_lan"
        case "directSecure":
            return d.direct === true && !stream && d.place !== "private_lan" && !secureFetched
        case "directSignIn":
            return d.direct === true && d.signIn === true && !stream
        }
        return false
    }
    // The draft as the rules read it: texts trimmed, ticks as booleans.
    function draftFacts(draft) {
        var d = draft || {}
        return { kind: words(d.kind), place: words(d.place), host: words(d.host).trim(), port: words(d.port).trim(),
                 path: words(d.path).trim(), fetch: d.fetch === true, signIn: d.signIn === true, direct: d.direct === true }
    }
    // { field: sentence } of the rules the draft breaks that are shown: at most one per field.
    function draftProblemsOf(draft) {
        var out = {}
        if (draft === null || draft === undefined || typeof draft !== "object") {
            return out
        }
        var d = draftFacts(draft)
        var touched = draft.touched && draft.touched.host === true
        for (var i = 0; i < draftRules.length; ++i) {
            var r = draftRules[i]
            if (out[r.field] !== undefined || (r.rule === "hostEmpty" && !touched)) {
                continue
            }
            if (breaksRule(r.rule, d)) {
                out[r.field] = r.words
            }
        }
        return out
    }
    // Whether the draft breaks any rule, shown or not: the sheet's button waits while it does.
    function draftBroken(draft) {
        if (draft === null || draft === undefined || typeof draft !== "object") {
            return true
        }
        var d = draftFacts(draft)
        for (var i = 0; i < draftRules.length; ++i) {
            if (breaksRule(draftRules[i].rule, d)) {
                return true
            }
        }
        return false
    }

    // The key sheet's rules, on the name trimmed, in the order they are checked.
    readonly property var keyRules: [
        { rule: "empty", words: "Give the name of a key." },
        { rule: "shape", words: "A key's name has at most 32 letters, numbers, dots, dashes, tildes or underscores." },
        { rule: "inUse", words: "That key is already in use." }
    ]
    // The first rule the name breaks, "" when none. `inUse` is the name of the key in use.
    function keyProblemOf(name, inUse) {
        var n = words(name).trim()
        for (var i = 0; i < keyRules.length; ++i) {
            var r = keyRules[i].rule
            var broken = r === "empty" ? n === ""
                       : r === "shape" ? !/^[A-Za-z0-9._~-]{1,32}$/.test(n)
                       : n === words(inUse).trim()
            if (broken) {
                return keyRules[i].words
            }
        }
        return ""
    }

    // ---- "Details for fixing problems" ----

    // The title of the fold under a note, in Live TV's own words: "What the server answered". The
    // other folds keep text.foldWords, "Details for fixing problems".
    readonly property string noteFoldTitle: text.noteFoldWords

    // The rows under a note or a failed group: the server's own code and words, as sent.
    function failureFold(code, said) {
        var c = words(code)
        if (c === "") {
            return []
        }
        var rows = [{ label: "Code", value: c }]
        if (words(said) !== "") {
            rows.push({ label: "The server said", value: words(said) })
        }
        return rows
    }
    // How a playback reaches the person, with the server's own word after it.
    function wayWords(mode) {
        var m = words(mode)
        return m === "client_direct" ? "Not through the server · " + m
             : m === "server_relay" ? "Through the server · " + m
             : m === "server_remux" ? "Through the server, made playable · " + m
             : m
    }
    // A playback's fold, from the row's own fields; `faulted` is true for one that stopped with a
    // fault.
    function playbackFold(row) {
        var r = row || {}
        var faulted = r.faulted === true
        var rows = []
        if (faulted && words(r.foldCode) !== "") {
            rows.push({ label: "Code", value: words(r.foldCode) })
        }
        rows.push({ label: "Playback number", value: words(r.foldNumber) })
        rows.push({ label: faulted ? "How it reached them" : "How it reaches them", value: wayWords(r.foldWay) })
        rows.push({ label: "State", value: words(r.foldState) + " · change " + words(r.foldRevision) })
        rows.push({ label: "Other pictures tried", value: words(r.foldFailovers) })
        rows.push({ label: "Renewals", value: words(r.foldRenewals) })
        return rows
    }
    // The labels of the first group's fold, by the add-on's title.
    function foldAddonId(title) {
        return words(title) + ": add-on's number"
    }
    function foldAddonChange(title) {
        return words(title) + ": change number of the add-on"
    }
    function foldSharingChange(title) {
        return words(title) + ": change number of who can watch"
    }
    function foldReason(title) {
        return words(title) + ": why it's off"
    }
    // The labels of the addresses' fold, by the address as shown.
    function foldAddressId(address) {
        return words(address) + ": number"
    }
    function foldAddressChange(address) {
        return words(address) + ": change number"
    }
    readonly property string keyFoldChange: "Change number of the keys"

    // ---- the foot ----

    // What this person cannot do here and who can, in the page's order. `rights` is { isOwner,
    // mayList, mayChangeWho, mayTurnOff, mayProtect, mayKeys }. Gives [{ key, words }], [] when
    // nothing is held back.
    function footLines(rights) {
        var r = rights || {}
        var mayList = r.mayList === true
        var lines = []
        if (!mayList) {
            lines.push({ key: "sources", words: "Where Live TV comes from, who can watch it and who is watching are for people the owner lets manage Live TV." })
        }
        if (mayList && r.mayChangeWho !== true) {
            lines.push({ key: "who", words: "Changing who can watch needs a right the owner can give you." })
        }
        if (mayList && r.mayTurnOff !== true) {
            lines.push({ key: "turnOff", words: "Turning an add-on off for everyone needs a right the owner can give you." })
        }
        if (r.mayProtect !== true) {
            lines.push({ key: "protect", words: r.isOwner === true
                ? "Protecting Live TV and its allowed addresses need the rights to manage Live TV and to change settings."
                : "Protecting Live TV and its allowed addresses are for the owner of this server." })
        }
        if (r.mayKeys !== true) {
            lines.push({ key: "keys", words: "Changing the security keys needs a right the owner can give you." })
        }
        return lines
    }
}
