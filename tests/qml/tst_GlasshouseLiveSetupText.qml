import QtQuick
import QtTest
import "../../src/qml/glasshouse/live" as Live

// The words of Live TV set-up (glasshouse/live/LiveSetupText.qml). What matters: every heading,
// line, button, sentence, question, note and foot line is exactly the one the page is drawn with;
// the words it shares with Live TV are quoted from Live TV's own words, never written twice; every row word comes
// with its tone from one table; times of a playback read right against a clock the test sets
// (built in the computer's own zone, so it holds in any zone); an address reads as it was typed;
// every rule the address sheet and the key sheet check has its one sentence, shown under its own
// field; the folds hold the raw values only under their own labels; and none of the words a
// person must not see is ever given by the app itself.
TestCase {
    id: testCase
    name: "GlasshouseLiveSetupText"
    when: windowShown

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: wordsComponent; Live.LiveSetupText {} }

    property var words: null

    function init() {
        words = createTemporaryObject(wordsComponent, host)
        verify(words !== null)
    }

    // A list made as the client's C++ makes one: it works as a list and `instanceof Array` is
    // true, but the engine's own "is this an array" question answers false for it.
    function cppList(values) {
        var out = Object.create(Array.prototype)
        for (var i = 0; i < values.length; ++i) {
            Object.defineProperty(out, String(i), { enumerable: true, value: values[i] })
        }
        Object.defineProperty(out, "length", { enumerable: false, value: values.length })
        return Object.freeze(out)
    }
    function flat(rows) {
        var out = []
        for (var i = 0; i < rows.length; ++i) {
            out.push(rows[i].label + "=" + rows[i].value)
        }
        return out.join("|")
    }

    // The test's clock: Wednesday 2 December 2026, 6:00 PM, in the computer's own zone.
    function at(month, day, hour, minute) {
        return new Date(2026, month - 1, day, hour, minute || 0).getTime()
    }
    readonly property real now: at(12, 2, 18, 0)

    // ---- the fixed words ----

    function test_every_word_of_the_tables_data() {
        return [
            // Headings and grey lines.
            { tag: "pageTitle", words: "Live TV set-up" },
            { tag: "pageLine", words: "Where Live TV comes from, who can watch it and who is watching now" },
            { tag: "sourcesHeading", words: "Where Live TV comes from" },
            { tag: "whoHeading", words: "Who can watch" },
            { tag: "watchingHeading", words: "Watching now" },
            { tag: "faultsHeading", words: "Stopped with a fault" },
            { tag: "protectHeading", words: "Protect Live TV" },
            { tag: "advancedHeading", words: "Rarely needed" },
            { tag: "addressesHeading", words: "Allowed addresses" },
            { tag: "addressesLine", words: "Where the server may fetch Live TV from." },
            { tag: "keysHeading", words: "Security keys" },
            { tag: "keysLine", words: "Keys for stream addresses, sign-in links and the record of changes. Elixir never shows a key." },
            { tag: "hostExample", words: "channels.example.com" },
            { tag: "notTrustedLine", words: "Not trusted, so turned off" },
            { tag: "whoNote", words: "Only your own profiles and your household's profiles can be listed here." },
            { tag: "savedAsChanged", words: "Changes are saved as you make them." },
            { tag: "listsOffLine", words: "Live TV's lists are switched off on this server." },
            // Empty and failed.
            { tag: "sourcesEmpty", words: "No add-on brings Live TV yet." },
            { tag: "watchingEmpty", words: "Nobody is watching Live TV." },
            { tag: "addressesEmpty", words: "No allowed addresses." },
            { tag: "readFailed", words: "Couldn't read this part." },
            { tag: "notAllowedLine", words: "You can't change this part on this server." },
            { tag: "openStore", words: "Open the add-on store" },
            // Rows of where Live TV comes from.
            { tag: "addonWord", words: "Add-on" },
            { tag: "nameUnknown", words: "Elixir couldn't read its name." },
            { tag: "offEveryone", words: "Turned off for everyone" },
            { tag: "offInAddons", words: "Turned off in Add-ons" },
            { tag: "offOther", words: "Turned off" },
            { tag: "openAddon", words: "Open add-on" },
            { tag: "turnOffItem", words: "Turn off for everyone…" },
            { tag: "turnOn", words: "Turn on" },
            // Rows of who can watch.
            { tag: "ownerAlways", words: "Owner · can always watch" },
            { tag: "adminAlways", words: "Admin · can always watch" },
            { tag: "cantShow", words: "Elixir can't show what is set." },
            { tag: "change", words: "Change…" },
            // Rows of watching now.
            { tag: "someoneElse", words: "Someone on another account" },
            { tag: "stop", words: "Stop…" },
            // Protect Live TV.
            { tag: "whomLabel", words: "For whom" },
            { tag: "everyone", words: "Everyone" },
            { tag: "modeHeading", words: "When to use the VPN" },
            { tag: "modeOff", words: "Off" },
            { tag: "modePrefer", words: "Use the VPN when it works" },
            { tag: "modeRequire", words: "Always use the VPN" },
            { tag: "vpnHeading", words: "VPN to use" },
            { tag: "vpnNotReady", words: "Not ready right now" },
            { tag: "fallback", words: "If the VPN is down, play without it" },
            { tag: "fallbackHelp", words: "When this is off, Live TV doesn't play while the VPN is down." },
            { tag: "strictest", words: "The strictest rule that applies always wins." },
            { tag: "addonRule", words: "One add-on has a rule of its own, set outside the app." },
            { tag: "addonRules", words: "Some add-ons have rules of their own, set outside the app." },
            { tag: "noVpn", words: "No VPN is set up on this server." },
            { tag: "saved", words: "Saved" },
            { tag: "savedNotRead", words: "Saved, but Elixir couldn't read it back." },
            // Allowed addresses.
            { tag: "addAddress", words: "Add an address…" },
            { tag: "edit", words: "Edit…" },
            { tag: "remove", words: "Remove…" },
            // The calm panel for nobody.
            { tag: "noneText", words: "You can't change Live TV on this server." },
            { tag: "back", words: "Back" },
            // Spoken names.
            { tag: "refreshName", words: "Refresh Live TV set-up" },
            { tag: "loadingName", words: "Loading Live TV set-up" },
            // The who sheet.
            { tag: "whoTitle", words: "Change who can watch" },
            { tag: "addonLabel", words: "Add-on" },
            { tag: "whoWatch", words: "Can watch" },
            { tag: "whoWatchLine", words: "Sees what's on and can play it." },
            { tag: "whoBrowse", words: "Can only browse" },
            { tag: "whoBrowseLine", words: "Sees what's on, but can't play it." },
            { tag: "whoNone", words: "Can't see Live TV" },
            { tag: "cancel", words: "Cancel" },
            { tag: "save", words: "Save" },
            // The address sheet.
            { tag: "addressAddTitle", words: "Add an address" },
            { tag: "addressEditTitle", words: "Edit an address" },
            { tag: "kindLabel", words: "Kind of address" },
            { tag: "placeLabel", words: "Where it is" },
            { tag: "hostLabel", words: "Address" },
            { tag: "portLabel", words: "Port" },
            { tag: "pathLabel", words: "Path starts with" },
            { tag: "fetchTick", words: "The server may fetch from here" },
            { tag: "signInTick", words: "Send the add-on's sign-in to this address" },
            { tag: "directTick", words: "Let apps play from this address directly" },
            { tag: "addAddressButton", words: "Add address" },
            // The key sheet.
            { tag: "keyStopsAll", words: "Everyone watching Live TV through the server is stopped when this key changes." },
            { tag: "keyNameLabel", words: "Name of a key already set up on the server" },
            { tag: "keyHelp", words: "Keys are added to the server by whoever installs it. Elixir never shows a key." },
            { tag: "useKey", words: "Use this key" },
            // Notes after a change, and the other fixed sentences.
            { tag: "turnedOn", words: "Turned on just now." },
            { tag: "keyChanged", words: "Key changed just now." },
            { tag: "nothingChanged", words: "Nothing changed." },
            { tag: "changedMeanwhile", words: "This changed meanwhile. Look and try once more." },
            { tag: "stopRefusedTwice", words: "It changed on the server each time Elixir tried to stop it, so it wasn't stopped. This is how it is now." },
            { tag: "waitOther", words: "Wait a moment: another change is still being saved." },
            { tag: "noAnswerSaved", words: "Elixir didn't get an answer, so it can't tell whether this was saved." },
            { tag: "addonUnread", words: "Elixir couldn't read this add-on's details. Refresh and try again." },
            { tag: "addressGone", words: "This address isn't there any more." },
            // The fold of the keys.
            { tag: "keyFoldChange", words: "Change number of the keys" }
        ]
    }
    function test_every_word_of_the_tables(data) {
        compare(typeof words[data.tag], "string", data.tag + " is not a word")
        compare(words[data.tag], data.words)
    }

    // Live TV's own words are quoted, not written twice, so the two pages say them alike.
    function test_live_tvs_own_words_are_quoted() {
        verify(words.text !== null && words.text !== undefined)
        compare(words.text.vpnWords, "Live TV must use the VPN, and the VPN isn't ready.")
        compare(words.text.panel("off", { isOwner: true }).text, "Live TV is switched off on this server.")
        compare(words.text.panel("off", { isOwner: true }).line, "It is switched on in the server's own settings, not from the app.")
        compare(words.text.panel("off", { isOwner: false }).line, "")
        compare(words.text.askOwnerWords, "Ask the owner of the server.")
        compare(words.text.tryAgainWords, "Try again")
        compare(words.text.foldWords, "Details for fixing problems")
        compare(words.text.noAnswerWords, "Elixir didn't get an answer from the server.")
        compare(words.text.unknownAnswerWords, "The server answered in a way Elixir doesn't understand.")
        compare(words.text.addonWords, "Add-on")
        // The words that set-up shares with Live TV's pages are the same text.
        compare(words.changedMeanwhile, words.text.reasonOf({ code: "LIVE_REVISION_CONFLICT" }, "setup", "who").words)
        compare(words.stopRefusedTwice, words.text.reasonOf({ code: "LIVE_REVISION_CONFLICT" }, "setup", "stop").words)
        compare(words.addonWord, words.text.addonWords)
        compare(words.notTrustedLine, words.text.addonReason({ readiness: "disabled", disabledReason: "provider_untrusted" }, null))
    }

    // ---- the words that are worked out ----

    function test_words_of_a_row() {
        compare(words.watchingWords(0), "")
        compare(words.watchingWords(1), "1 watching now")
        compare(words.watchingWords(3), "3 watching now")
        compare(words.watchingWords(undefined), "")
        compare(words.more("Local Channels"), "More for Local Channels")
        compare(words.more("Add-on"), "More for Add-on")
        compare(words.showAll(7), "Show all (7)")
        compare(words.loadingGroupName("Who can watch"), "Loading Who can watch")
        compare(words.setJustNow("watch", ""), "Set just now: can watch")
        compare(words.setJustNow("browse", ""), "Set just now: can only browse")
        compare(words.setJustNow("none", ""), "Set just now: can't see Live TV")
        compare(words.setJustNow("watch", "Local Channels"), "Set just now on Local Channels: can watch")
        compare(words.setJustNow("browse", "Local Channels"), "Set just now on Local Channels: can only browse")
        compare(words.setJustNow("none", "Metro Sports"), "Set just now on Metro Sports: can't see Live TV")
        compare(words.setJustNow("", ""), "")
        compare(words.setJustNow("something", "Local Channels"), "")
    }

    function test_sheet_words() {
        compare(words.whoIntro("Kids"), "Elixir can't show what is set for Kids now. What you choose here takes its place.")
        compare(words.whoNoneLine("Kids"), "Live TV is hidden for Kids.")
        compare(words.whoStops("Kids"), "If Kids is watching Live TV now, it stops.")
        // The add-on the change is for, when the sheet names one: a narrowing stops only that one.
        compare(words.whoStops("Kids", "Local Channels"), "If Kids is watching Local Channels now, it stops.")
        compare(words.whoStops("Kids", ""), "If Kids is watching Live TV now, it stops.")
        // Nameless add-ons are numbered in the server's order when there are two or more.
        compare(words.addonNumbered(1, 1), "Add-on")
        compare(words.addonNumbered(1, 0), "Add-on")
        compare(words.addonNumbered(1, 2), "Add-on 1")
        compare(words.addonNumbered(2, 2), "Add-on 2")
        compare(words.addonNumbered(3, 5), "Add-on 3")
        compare(words.addressFor("Local Channels"), "For Local Channels")
        compare(words.addressFor(""), "For this add-on")
        compare(words.addressFor(undefined), "For this add-on")
        compare(words.keySheetTitle("envelope"), "Use another key for locking stream addresses")
        compare(words.keySheetTitle("token_hash"), "Use another key for protecting sign-in links")
        compare(words.keySheetTitle("audit"), "Use another key for signing the record of changes")
        compare(words.keySheetInUse("live-2026"), "In use now: live-2026")
        compare(words.keyChangedStopped(0), "Key changed just now. No playback was stopped.")
        compare(words.keyChangedStopped(1), "Key changed just now. 1 playback was stopped.")
        compare(words.keyChangedStopped(4), "Key changed just now. 4 playbacks were stopped.")
    }

    function test_protect_words() {
        compare(words.modeHeadingFor("Kids"), "When Kids uses the VPN")
        compare(words.modeWords("off"), "Off")
        compare(words.modeWords("prefer_protected"), "Use the VPN when it works")
        compare(words.modeWords("require_protected"), "Always use the VPN")
        compare(words.modeWords("something_new"), "")
        // The server's "ready" says only that a VPN is set up: no "Ready" before the numbers.
        compare(words.vpnReady(1, 3), "1 in use, 3 free")
        compare(words.vpnReady(0, 0), "0 in use, 0 free")
        // The grey line under a choice weaker than the server's own default.
        compare(words.serverAsksLine("Always use the VPN"),
                "This server's own settings ask for at least “Always use the VPN”. That is changed in the server's settings, not from the app.")
        compare(words.serverAsksLineFor("prefer_protected"),
                "This server's own settings ask for at least “Use the VPN when it works”. That is changed in the server's settings, not from the app.")
        compare(words.serverAsksLineFor("require_protected"), words.serverAsksLine(words.modeRequire))
        compare(words.serverAsksLineFor("off"), "")
        compare(words.serverAsksLineFor("something_new"), "")
        compare(words.ownRule("Kids", "require_protected"), "Kids has its own rule: Always use the VPN. The strictest rule that applies always wins.")
        compare(words.ownRule("Sam", "off"), "Sam has its own rule: Off. The strictest rule that applies always wins.")
        compare(words.forEveryone("prefer_protected"), "For everyone: Use the VPN when it works. The strictest rule that applies always wins.")
        compare(words.forEveryone("off"), "For everyone: Off. The strictest rule that applies always wins.")
        // Under "Everyone", the persons' own rules, and the sentence about the strictest rule said
        // once after them all.
        compare(words.ownRuleAlone("Sam", "require_protected"), "Sam has its own rule: Always use the VPN.")
        compare(words.ownRulesLine([{ name: "Sam", mode: "require_protected" }, { name: "Kids", mode: "off" }]),
                "Sam has its own rule: Always use the VPN. Kids has its own rule: Off. The strictest rule that applies always wins.")
        compare(words.ownRulesLine(cppList([{ name: "Kids", mode: "require_protected" }])), words.ownRule("Kids", "require_protected"),
                "one person: as today")
        compare(words.ownRulesLine([]), "The strictest rule that applies always wins.", "nobody: the sentence alone")
        compare(words.ownRulesLine(null), "The strictest rule that applies always wins.")
        // Five persons, handed as the C++ hands a list: each one's rule in order, the sentence
        // once and last.
        var five = [{ name: "Sam", mode: "off" }, { name: "Kids", mode: "require_protected" },
                    { name: "Riley", mode: "prefer_protected" }, { name: "Profile 4", mode: "off" },
                    { name: "Profile 5", mode: "require_protected" }]
        var line = words.ownRulesLine(cppList(five))
        compare(line, five.map(function(one) { return words.ownRuleAlone(one.name, one.mode) }).join(" ")
                      + " The strictest rule that applies always wins.")
        compare(line.split(words.strictest).length, 2, "five persons: said once")
        verify(line.indexOf(words.strictest) === line.length - words.strictest.length, "and last")
        compare(words.vpnLineFor(cppList(["Kids"])), "Live TV must use the VPN for Kids, and the VPN isn't ready.")
        compare(words.vpnLineFor(cppList(["Kids", "Sam"])), "Live TV must use the VPN for Kids and Sam, and the VPN isn't ready.")
        compare(words.vpnLineFor(cppList(["Kids", "Sam", "Ana"])), "Live TV must use the VPN for 3 profiles, and the VPN isn't ready.")
        compare(words.vpnLineFor(["Kids", "Sam", "Ana", "Bo"]), "Live TV must use the VPN for 4 profiles, and the VPN isn't ready.")
        compare(words.vpnLineFor([]), "")
        compare(words.vpnLineFor(null), "")
    }

    // ---- the rule in force, chosen as the server chooses it ----

    // The server takes the strongest of its own settings' default, the row saved for everyone, a
    // row for the add-on and the person's own row (Off < Use the VPN when it works < Always use
    // the VPN); of two equally strong, the later in that list, with its fall-back and its VPN.
    readonly property var modes: ["off", "prefer_protected", "require_protected"]
    function serverDefault(mode) {
        return Object.freeze({ mode: mode, policyId: "vpn-server", allowFallback: true })
    }
    function savedRow(scopeType, scopeKey, mode, policyId, fallback, revision) {
        return Object.freeze({ scopeType: scopeType, scopeKey: scopeKey, mode: mode, policyId: policyId,
                               allowFallback: fallback, revision: revision })
    }
    function rank(mode) {
        return mode === "require_protected" ? 2 : mode === "prefer_protected" ? 1 : 0
    }

    function test_strength_of_a_mode() {
        compare(words.modeStrength("off"), 0)
        compare(words.modeStrength("prefer_protected"), 1)
        compare(words.modeStrength("require_protected"), 2)
        compare(words.modeStrength(""), 0)
        compare(words.modeStrength(undefined), 0)
        compare(words.modeStrength("something_new"), 0)
    }

    // Every pair of strengths, and no saved row: the stronger stands; equally strong, the saved row.
    function test_rule_for_everyone_data() {
        var rows = []
        for (var s = 0; s < modes.length; ++s) {
            rows.push({ tag: "server " + modes[s] + ", nothing saved", server: modes[s], saved: null,
                        mode: modes[s], policyId: "vpn-server", fallback: true, fromServer: true, isSaved: false, revision: 0 })
            for (var r = 0; r < modes.length; ++r) {
                var serverWins = rank(modes[s]) > rank(modes[r])
                rows.push({ tag: "server " + modes[s] + ", saved " + modes[r], server: modes[s], saved: modes[r],
                            mode: serverWins ? modes[s] : modes[r], policyId: serverWins ? "vpn-server" : "vpn-row",
                            fallback: serverWins, fromServer: serverWins, isSaved: true, revision: 7 })
            }
        }
        return rows
    }
    function test_rule_for_everyone(data) {
        var row = data.saved === null ? null : savedRow("server_default", "server", data.saved, "vpn-row", false, 7)
        var rule = words.everyoneRule(serverDefault(data.server), row)
        compare(rule.mode, data.mode)
        compare(rule.policyId, data.policyId)
        compare(rule.allowFallback, data.fallback)
        compare(rule.fromServer, data.fromServer)
        compare(rule.saved, data.isSaved)
        // The saved row's own number, whichever stands: a change for everyone is sent with it.
        compare(rule.revision, data.revision)
        compare(Object.keys(rule).sort().join(","), "allowFallback,fromServer,mode,policyId,revision,saved")
        // The same from the whole status, as the client hands it: a list read by length and index.
        var status = Object.freeze({ defaultPolicy: serverDefault(data.server), ready: true,
                                     assignments: cppList(row === null ? [savedRow("profile", "p-kids", "require_protected", "vpn-kids", false, 3)]
                                                                       : [savedRow("profile", "p-kids", "require_protected", "vpn-kids", false, 3), row]) })
        compare(JSON.stringify(words.everyoneRuleOf(status)), JSON.stringify(rule))
    }
    function test_rule_for_everyone_from_less() {
        // The server's own default without a VPN: "" for its VPN.
        var rule = words.everyoneRule({ mode: "off", policyId: null, allowFallback: false }, null)
        compare([rule.mode, rule.policyId, rule.allowFallback, rule.fromServer, rule.saved, rule.revision].join(","), "off,,false,true,false,0")
        // Nothing known of the server's own default: it is "Off" (the server's own when none is set).
        rule = words.everyoneRule(null, savedRow("server_default", "server", "prefer_protected", "vpn-row", true, 2))
        compare([rule.mode, rule.policyId, rule.allowFallback, rule.fromServer, rule.saved, rule.revision].join(","),
                "prefer_protected,vpn-row,true,false,true,2")
        rule = words.everyoneRule(undefined, undefined)
        compare([rule.mode, rule.fromServer, rule.saved].join(","), "off,true,false")
        // A status with nothing in it.
        compare(words.everyoneRuleOf(null).mode, "off")
        compare(words.everyoneRuleOf({}).mode, "off")
        // A plain list is read too.
        compare(words.everyoneRuleOf({ defaultPolicy: serverDefault("off"),
                                       assignments: [savedRow("server_default", "server", "require_protected", "vpn-row", false, 4)] }).mode,
                "require_protected")
    }

    // Whether a choice for everyone is weaker than what the server's own settings ask for.
    function test_weaker_than_the_server_data() {
        var rows = []
        for (var c = 0; c < modes.length; ++c) {
            for (var s = 0; s < modes.length; ++s) {
                rows.push({ tag: modes[c] + " under " + modes[s], choice: modes[c], server: modes[s], weaker: rank(modes[c]) < rank(modes[s]) })
            }
        }
        return rows
    }
    function test_weaker_than_the_server(data) {
        compare(words.weakerThanServer(data.choice, data.server), data.weaker)
        // The server's default as the client hands it, or as its mode alone.
        compare(words.weakerThanServer(data.choice, serverDefault(data.server)), data.weaker)
        compare(words.weakerThanServer(data.choice, Object.freeze({ defaultPolicy: serverDefault(data.server) })), data.weaker)
    }
    function test_weaker_than_nothing_known() {
        compare(words.weakerThanServer("off", null), false)
        compare(words.weakerThanServer("off", undefined), false)
        compare(words.weakerThanServer("off", ""), false)
    }

    // The rule in force for one person on one add-on, from all four: every combination.
    function test_rule_in_force_for_a_person_on_an_addon() {
        var choices = [null, "off", "prefer_protected", "require_protected"]
        var checked = 0
        for (var s = 0; s < modes.length; ++s) {
            for (var e = 0; e < choices.length; ++e) {
                for (var a = 0; a < choices.length; ++a) {
                    for (var p = 0; p < choices.length; ++p) {
                        var everyone = choices[e] === null ? null : savedRow("server_default", "server", choices[e], "vpn-everyone", false, 2)
                        var addon = choices[a] === null ? null : savedRow("provider", "prov-local", choices[a], "vpn-addon", true, 3)
                        var person = choices[p] === null ? null : savedRow("profile", "p-kids", choices[p], "vpn-person", false, 4)
                        // The expected answer, worked out the slow way: the later of the strongest.
                        var held = { mode: modes[s], source: "server", policyId: "vpn-server", allowFallback: true }
                        var later = [[everyone, "everyone"], [addon, "addon"], [person, "person"]]
                        for (var l = 0; l < later.length; ++l) {
                            if (later[l][0] !== null && rank(later[l][0].mode) >= rank(held.mode)) {
                                held = { mode: later[l][0].mode, source: later[l][1], policyId: later[l][0].policyId,
                                         allowFallback: later[l][0].allowFallback }
                            }
                        }
                        var tag = [modes[s], choices[e], choices[a], choices[p]].join(" / ")
                        var rule = words.ruleInForce(serverDefault(modes[s]), everyone, addon, person)
                        compare(rule.mode, held.mode, tag)
                        compare(rule.source, held.source, tag)
                        compare(rule.policyId, held.policyId, tag)
                        compare(rule.allowFallback, held.allowFallback, tag)
                        compare(Object.keys(rule).sort().join(","), "allowFallback,mode,policyId,source")
                        // The same from the whole status: rows of other add-ons and other people
                        // never count, however strong.
                        var list = [savedRow("provider", "prov-other", "require_protected", "vpn-x", false, 1),
                                    savedRow("profile", "p-sam", "require_protected", "vpn-y", false, 1)]
                        if (person !== null) list.push(person)
                        if (addon !== null) list.push(addon)
                        if (everyone !== null) list.push(everyone)
                        var status = Object.freeze({ defaultPolicy: serverDefault(modes[s]), ready: false, assignments: cppList(list) })
                        compare(JSON.stringify(words.ruleInForceOf(status, "prov-local", "p-kids")), JSON.stringify(rule), tag)
                        ++checked
                    }
                }
            }
        }
        compare(checked, 3 * 4 * 4 * 4)
    }
    function test_rule_in_force_by_hand() {
        // Equals: the later stands, with its fall-back and its VPN.
        var rule = words.ruleInForce(serverDefault("prefer_protected"), savedRow("server_default", "server", "prefer_protected", "vpn-e", false, 1),
                                     savedRow("provider", "a", "prefer_protected", "vpn-a", true, 1), null)
        compare([rule.mode, rule.source, rule.policyId, rule.allowFallback].join(","), "prefer_protected,addon,vpn-a,true")
        // A weaker later row never loosens a stronger one.
        rule = words.ruleInForce(serverDefault("require_protected"), null, null, savedRow("profile", "p", "off", "", false, 1))
        compare([rule.mode, rule.source].join(","), "require_protected,server")
        // The add-on's own rule alone asks for the VPN.
        rule = words.ruleInForce(serverDefault("off"), savedRow("server_default", "server", "off", "", false, 1),
                                 savedRow("provider", "a", "require_protected", "vpn-a", false, 1), savedRow("profile", "p", "off", "", false, 1))
        compare([rule.mode, rule.source].join(","), "require_protected,addon")
        // Nothing known: "Off".
        rule = words.ruleInForce(null, null, null, null)
        compare([rule.mode, rule.source, rule.policyId, rule.allowFallback].join(","), "off,server,,false")
        compare(words.ruleInForceOf(null, "a", "p").mode, "off")
        // No add-on or no person asked: their rows do not count.
        var status = { defaultPolicy: serverDefault("off"),
                       assignments: [savedRow("provider", "a", "require_protected", "vpn-a", false, 1),
                                     savedRow("profile", "p", "prefer_protected", "vpn-p", false, 1)] }
        compare(words.ruleInForceOf(status, "", "").mode, "off")
        compare(words.ruleInForceOf(status, "a", "").mode, "require_protected")
        compare(words.ruleInForceOf(status, "", "p").mode, "prefer_protected")
    }

    // ---- the questions asked first: one table ----

    function test_each_question_data() {
        var off = "This turns off the whole add-on, not only its Live TV. Anyone watching it now is stopped."
        return [
            { tag: "turn off, the owner", kind: "turnOff", ctx: { addonName: "Local Channels", isOwner: true },
              q: ["Turn off Local Channels for everyone?", off + " You can turn it on again here.", "Turn off", "warning"] },
            { tag: "turn off, the owner, nameless", kind: "turnOff", ctx: { addonName: "", isOwner: true },
              q: ["Turn off this add-on for everyone?", off + " You can turn it on again here.", "Turn off", "warning"] },
            { tag: "turn off, the owner, offered here", kind: "turnOff", ctx: { addonName: "Local Channels", isOwner: true, turnOnHere: true },
              q: ["Turn off Local Channels for everyone?", off + " You can turn it on again here.", "Turn off", "warning"] },
            { tag: "turn off, the owner, no Turn on here", kind: "turnOff", ctx: { addonName: "Local Channels", isOwner: true, turnOnHere: false },
              q: ["Turn off Local Channels for everyone?", off + " You can turn it on again in Add-ons.", "Turn off", "warning"] },
            { tag: "turn off, not the owner, no Turn on here", kind: "turnOff", ctx: { addonName: "", isOwner: false, turnOnHere: false },
              q: ["Turn off this add-on for everyone?", off + " Only the owner of the server can turn it on again.", "Turn off", "warning"] },
            { tag: "turn off, not the owner", kind: "turnOff", ctx: { addonName: "Local Channels", isOwner: false },
              q: ["Turn off Local Channels for everyone?", off + " Only the owner of the server can turn it on again.", "Turn off", "warning"] },
            { tag: "turn off, not the owner, nameless", kind: "turnOff", ctx: { addonName: "", isOwner: false },
              q: ["Turn off this add-on for everyone?", off + " Only the owner of the server can turn it on again.", "Turn off", "warning"] },
            { tag: "stop", kind: "stop", ctx: { name: "Kids" },
              q: ["Stop this playback?", "This stops what Kids is watching.", "Stop", "close"] },
            { tag: "stop, someone on another account", kind: "stop", ctx: { name: "" },
              q: ["Stop this playback?", "This playback stops.", "Stop", "close"] },
            { tag: "change an address", kind: "changeAddress", ctx: { addonName: "Local Channels" },
              q: ["Change this address?", "People watching Local Channels now are stopped.", "Change", "warning"] },
            { tag: "change an address, nameless", kind: "changeAddress", ctx: { addonName: "" },
              q: ["Change this address?", "People watching this add-on now are stopped.", "Change", "warning"] },
            { tag: "remove an address", kind: "removeAddress", ctx: { addonName: "Local Channels" },
              q: ["Remove this address?", "People watching Local Channels now are stopped.", "Remove", "warning"] },
            { tag: "remove an address, nameless", kind: "removeAddress", ctx: { addonName: "" },
              q: ["Remove this address?", "People watching this add-on now are stopped.", "Remove", "warning"] },
            { tag: "VPN off, everyone", kind: "vpnOff", ctx: { name: "" },
              q: ["Stop using the VPN for Live TV?", "Live TV may then play without the VPN, unless a stricter rule applies.", "Stop using it", "warning"] },
            { tag: "VPN off, a profile", kind: "vpnOff", ctx: { name: "Kids" },
              q: ["Stop using the VPN for Kids?", "The rule for Kids alone is turned off. The rule for everyone still applies.", "Stop using it", "warning"] },
            { tag: "play without the VPN", kind: "fallbackOn", ctx: {},
              q: ["Play without the VPN while it's down?", "If the VPN fails for a playback, Live TV plays it without the VPN, unless a stricter rule applies.", "Play without it", "warning"] }
        ]
    }
    function test_each_question(data) {
        var q = words.question(data.kind, Object.freeze(data.ctx))
        compare(q.title, data.q[0])
        compare(q.message, data.q[1])
        compare(q.confirmText, data.q[2])
        compare(q.icon, data.q[3])
        compare(q.cancelText, "Cancel")
        compare(q.destructive, true)
        compare(Object.keys(q).sort().join(","), "cancelText,confirmText,destructive,icon,message,title")
    }
    // No sentence hangs "'s" on a name a person or an add-on was given: "Kids's" reads wrong.
    function test_no_name_takes_an_s() {
        var names = ["Kids", "Sam", "Local Channels"]
        var kinds = ["turnOff", "stop", "changeAddress", "removeAddress", "vpnOff", "fallbackOn"]
        var said = []
        for (var n = 0; n < names.length; ++n) {
            var name = names[n]
            for (var k = 0; k < kinds.length; ++k) {
                var owners = [true, false]
                for (var o = 0; o < owners.length; ++o) {
                    var q = words.question(kinds[k], { name: name, addonName: name, isOwner: owners[o] })
                    said.push(q.title, q.message)
                }
            }
            said.push(words.whoIntro(name), words.whoNoneLine(name), words.whoStops(name), words.whoStops(name, name),
                      words.ownRule(name, "off"), words.modeHeadingFor(name), words.setJustNow("watch", name),
                      words.addressFor(name), words.more(name), words.vpnLineFor([name]), words.playbackLine(name, "since 5:55 PM"),
                      words.foldAddonId(name), words.foldAddonChange(name), words.foldSharingChange(name), words.foldReason(name),
                      words.keyInUse(name), words.keySheetInUse(name))
            for (var i = 0; i < said.length; ++i) {
                verify(said[i].indexOf(name + "'s") < 0 && said[i].indexOf(name + "’s") < 0, said[i])
            }
        }
    }

    function test_no_question_for_what_takes_nothing_away() {
        var kinds = ["turnOn", "addAddress", "who", "useKey", "", "something"]
        for (var i = 0; i < kinds.length; ++i) {
            var q = words.question(kinds[i], {})
            compare(q.title, "", kinds[i])
            compare(q.message, "", kinds[i])
            compare(q.confirmText, "", kinds[i])
        }
        // A missing ctx reads as the nameless forms.
        compare(words.question("stop").message, "This playback stops.")
        compare(words.question("turnOff", null).title, "Turn off this add-on for everyone?")
    }

    // ---- row words and tones: one table ----

    function test_row_words_and_tones_data() {
        return [
            { tag: "add-on ready", where: "sources", state: "ready", word: "Ready", tone: "good" },
            { tag: "add-on needs you", where: "sources", state: "needsAccount", word: "Needs you", tone: "attention" },
            { tag: "add-on not working", where: "sources", state: "notWorking", word: "Not working", tone: "bad" },
            { tag: "add-on off", where: "sources", state: "off", word: "Off", tone: "quiet" },
            { tag: "add-on turning off", where: "sources", state: "turningOff", word: "Turning off…", tone: "busy" },
            { tag: "add-on turning on", where: "sources", state: "turningOn", word: "Turning on…", tone: "busy" },
            { tag: "add-on not trusted", where: "sources", state: "untrusted", word: "Off", tone: "quiet" },
            { tag: "add-on starting", where: "sources", state: "starting", word: "Starting", tone: "quiet" },
            { tag: "playing", where: "watching", state: "playing", word: "Playing", tone: "good" },
            { tag: "starting", where: "watching", state: "starting", word: "Starting", tone: "quiet" },
            { tag: "picking up again", where: "watching", state: "pickingUp", word: "Picking up again", tone: "quiet" },
            { tag: "rule off", where: "protect", state: "off", word: "Off", tone: "quiet" },
            { tag: "rule prefer", where: "protect", state: "prefer_protected", word: "Use the VPN when it works", tone: "good" },
            { tag: "rule require", where: "protect", state: "require_protected", word: "Always use the VPN", tone: "good" },
            { tag: "Settings row off", where: "keeper", state: "off", word: "Off", tone: "quiet" },
            { tag: "Settings row prefer", where: "keeper", state: "prefer_protected", word: "Use the VPN when it works", tone: "good" },
            { tag: "Settings row require", where: "keeper", state: "require_protected", word: "Always use the VPN", tone: "good" },
            { tag: "Settings row reading", where: "keeper", state: "reading", word: "Checking…", tone: "busy" },
            { tag: "a fault has no word", where: "faults", state: "failed", word: "", tone: "" },
            { tag: "a state the app does not know", where: "watching", state: "paused", word: "", tone: "" },
            { tag: "group 4 is never checking", where: "protect", state: "reading", word: "", tone: "" }
        ]
    }
    function test_row_words_and_tones(data) {
        var w = words.rowWord(data.where, data.state)
        compare(w.word, data.word)
        compare(w.tone, data.tone)
        compare(Object.keys(w).sort().join(","), "tone,word")
    }

    // The precedence of an add-on's row: its own change, then not trusted, then off, then its
    // account, then starting, then not working, then ready. The last two arguments are the reason
    // Live TV's lists give and the reason the administration list gives; a caller of three reads
    // as before.
    function test_state_of_an_addon_row_data() {
        return [
            { tag: "turning off wins", changing: "turnOff", readiness: "degraded", needsAccount: true, state: "turningOff" },
            { tag: "turning on wins", changing: "turnOn", readiness: "disabled", needsAccount: false, state: "turningOn" },
            { tag: "turning on wins over not trusted", changing: "turnOn", readiness: "disabled", needsAccount: false,
              browseReason: "provider_untrusted", state: "turningOn" },
            { tag: "off", changing: "", readiness: "disabled", needsAccount: true, state: "off" },
            { tag: "needs you", changing: "", readiness: "unavailable", needsAccount: true, state: "needsAccount" },
            { tag: "degraded", changing: "", readiness: "degraded", needsAccount: false, state: "notWorking" },
            { tag: "unavailable", changing: "", readiness: "unavailable", needsAccount: false, state: "notWorking" },
            { tag: "ready", changing: "", readiness: "ready", needsAccount: false, state: "ready" },
            { tag: "nothing said", changing: "", readiness: "", needsAccount: false, state: "ready" },
            { tag: "not trusted, the server's list says ready", changing: "", readiness: "ready", needsAccount: false,
              browseReason: "provider_untrusted", adminReason: "", state: "untrusted" },
            { tag: "not trusted wins over off", changing: "", readiness: "disabled", needsAccount: false,
              browseReason: "provider_untrusted", adminReason: "instance_disabled", state: "untrusted" },
            { tag: "not trusted wins over its account", changing: "", readiness: "ready", needsAccount: true,
              browseReason: "provider_untrusted", state: "untrusted" },
            { tag: "starting", changing: "", readiness: "unavailable", needsAccount: false,
              browseReason: "", adminReason: "driver_not_ready", state: "starting" },
            { tag: "starting, its account first", changing: "", readiness: "unavailable", needsAccount: true,
              adminReason: "driver_not_ready", state: "needsAccount" },
            { tag: "off wins over starting", changing: "", readiness: "disabled", needsAccount: false,
              adminReason: "driver_not_ready", state: "off" },
            { tag: "another reason is not working", changing: "", readiness: "unavailable", needsAccount: false,
              browseReason: "provider_unhealthy", adminReason: "provider_unhealthy", state: "notWorking" },
            { tag: "another reason of the lists, the server's list ready", changing: "", readiness: "ready", needsAccount: false,
              browseReason: "provider_degraded", state: "ready" }
        ]
    }
    function test_state_of_an_addon_row(data) {
        if (data.browseReason === undefined && data.adminReason === undefined) {
            compare(words.sourcesStateOf(data.changing, data.readiness, data.needsAccount), data.state)
        }
        compare(words.sourcesStateOf(data.changing, data.readiness, data.needsAccount, data.browseReason, data.adminReason), data.state)
    }

    function test_state_of_a_playback_data() {
        return [
            { tag: "playing", raw: "playing", state: "playing" },
            { tag: "resolving", raw: "resolving", state: "starting" },
            { tag: "planning", raw: "planning", state: "starting" },
            { tag: "provisioning", raw: "provisioning_egress", state: "starting" },
            { tag: "starting remux", raw: "starting_remux", state: "starting" },
            { tag: "ready", raw: "ready", state: "starting" },
            { tag: "reconnecting", raw: "reconnecting", state: "pickingUp" },
            { tag: "refreshing", raw: "refreshing", state: "pickingUp" },
            { tag: "failing over", raw: "failing_over", state: "pickingUp" },
            { tag: "unknown", raw: "paused", state: "" },
            { tag: "nothing", raw: undefined, state: "" }
        ]
    }
    function test_state_of_a_playback(data) {
        compare(words.watchingStateOf(data.raw), data.state)
    }

    // A note's tone: done is good, a wait or a moved-on refusal calm, something the person can do
    // orange, every other refusal, no answer and an answer the app cannot read a fault.
    function test_tone_of_a_note() {
        var text = words.text
        compare(words.noteToneOf(words.turnedOn, null), "good")
        compare(words.noteToneOf(words.keyChanged, null), "good")
        compare(words.noteToneOf(words.keyChangedStopped(0), null), "good")
        compare(words.noteToneOf(words.keyChangedStopped(3), null), "good")
        compare(words.noteToneOf(words.saved, null), "good")
        compare(words.noteToneOf(words.waitOther, null), "calm")
        compare(words.noteToneOf(words.changedMeanwhile, text.reasonOf({ code: "LIVE_REVISION_CONFLICT" }, "setup", "who")), "calm")
        compare(words.noteToneOf(words.stopRefusedTwice, text.reasonOf({ code: "LIVE_REVISION_CONFLICT" }, "setup", "stop")), "calm")
        compare(words.noteToneOf(words.nothingChanged, null), "calm")
        var account = text.reasonOf({ code: "bad_request" }, "setup", "turnOn")
        compare(words.noteToneOf(account.words, account), "attention")
        compare(words.noteToneOf(words.savedNotRead, null), "attention")
        var refused = text.reasonOf({ code: "LIVE_CAPABILITY_REQUIRED" }, "setup", "who")
        compare(words.noteToneOf(refused.words, refused), "bad")
        compare(words.noteToneOf(words.noAnswerSaved, null), "bad")
        var unread = text.reasonOf({ code: "LIVE_CLIENT_UNKNOWN_ANSWER", retryable: true }, "setup", "turnOff")
        compare(words.noteToneOf(unread.words, unread), "bad")
    }

    // ---- times of a row ----

    function test_times_of_a_row() {
        compare(words.sinceWords(at(12, 2, 17, 55), now), "since 5:55 PM")
        compare(words.sinceWords(at(12, 2, 0, 5), now), "since 12:05 AM")
        compare(words.sinceWords(at(12, 1, 17, 55), now), "since Dec 1, 5:55 PM")
        compare(words.sinceWords(at(11, 28, 9, 0), now), "since Nov 28, 9:00 AM")
        compare(words.sinceWords(-1, now), "")
        compare(words.sinceWords(NaN, now), "")
        compare(words.sinceWords(undefined, now), "")
        // Midnight: a start just before it, seen just after.
        compare(words.sinceWords(at(12, 2, 23, 55), at(12, 3, 0, 5)), "since Dec 2, 11:55 PM")

        compare(words.spanWords(at(12, 2, 16, 0), at(12, 2, 16, 36), now), "4:00 to 4:36 PM")
        compare(words.spanWords(at(12, 2, 11, 50), at(12, 2, 12, 20), now), "11:50 AM to 12:20 PM")
        compare(words.spanWords(at(12, 2, 9, 0), at(12, 2, 9, 45), now), "9:00 to 9:45 AM")
        compare(words.spanWords(at(12, 2, 23, 50), at(12, 3, 0, 20), at(12, 3, 9, 0)), "Dec 2, 11:50 PM to Dec 3, 12:20 AM")
        compare(words.spanWords(at(12, 1, 16, 0), at(12, 1, 16, 36), now), "Dec 1, 4:00 to 4:36 PM")
        compare(words.spanWords(at(12, 1, 11, 50), at(12, 1, 12, 20), now), "Dec 1, 11:50 AM to 12:20 PM")
        compare(words.spanWords(at(12, 2, 16, 0), -1, now), "from 4:00 PM")
        compare(words.spanWords(at(12, 1, 16, 0), -1, now), "from Dec 1, 4:00 PM")
        compare(words.spanWords(-1, at(12, 2, 16, 36), now), "")
        compare(words.spanWords(NaN, NaN, now), "")

        compare(words.playbackLine("Local Channels", "since 5:55 PM"), "Local Channels · since 5:55 PM")
        compare(words.playbackLine("", "since 5:55 PM"), "Since 5:55 PM")
        compare(words.playbackLine("", "4:00 to 4:36 PM"), "4:00 to 4:36 PM")
        compare(words.playbackLine("", "from 4:00 PM"), "From 4:00 PM")
        compare(words.playbackLine("Local Channels", ""), "Local Channels")
        compare(words.playbackLine("", ""), "")
        compare(words.playbackLine(undefined, undefined), "")
    }

    // ---- addresses ----

    function test_address_words() {
        compare(words.kindChoices.length, 4)
        compare(JSON.stringify(words.kindChoices), JSON.stringify([{ value: "http", label: "Web" }, { value: "https", label: "Secure web" },
                                                                   { value: "rtmp", label: "RTMP" }, { value: "srt", label: "SRT" }]))
        compare(JSON.stringify(words.placeChoices), JSON.stringify([{ value: "public", label: "On the internet" },
                                                                    { value: "private_lan", label: "On your home network" }]))
        compare(words.kindWords("http"), "Web")
        compare(words.kindWords("https"), "Secure web")
        compare(words.kindWords("rtmp"), "RTMP")
        compare(words.kindWords("srt"), "SRT")
        compare(words.kindWords("ftp"), "")
        compare(words.placeWords("public"), "on the internet")
        compare(words.placeWords("private_lan"), "on your home network")
        compare(words.placeWords("elsewhere"), "")

        compare(words.whatWords(true, true, true), "fetched by the server, with the add-on's sign-in; apps may play from it directly")
        compare(words.whatWords(true, true, false), "fetched by the server, with the add-on's sign-in")
        compare(words.whatWords(true, false, true), "fetched by the server; apps may play from it directly")
        compare(words.whatWords(true, false, false), "the server may fetch from here")
        compare(words.whatWords(false, false, false), "the server doesn't fetch from here")

        compare(words.lineOf("https", "public", true, true, false), "Secure web · on the internet · fetched by the server, with the add-on's sign-in")
        compare(words.lineOf("http", "private_lan", true, false, false), "Web · on your home network · the server may fetch from here")
        compare(words.lineOf("srt", "public", true, false, false), "SRT · on the internet · the server may fetch from here")

        compare(words.addressOf("http", "192.0.2.40", 5004, "/tuner/channel-101.ts"), "192.0.2.40:5004/tuner/channel-101.ts")
        compare(words.addressOf("https", "cdn.local-channels.example.test", 443, "/live/news/index.m3u8"),
                "cdn.local-channels.example.test/live/news/index.m3u8")
        compare(words.addressOf("http", "tuner.example.test", 80, "/"), "tuner.example.test/")
        compare(words.addressOf("https", "tuner.example.test", "8443", "/a"), "tuner.example.test:8443/a")
        compare(words.addressOf("http", "tuner.example.test", 443, "/a"), "tuner.example.test:443/a")
        // An RTMP or SRT address always shows its port.
        compare(words.addressOf("rtmp", "ingest.example.test", 1935, "/live"), "ingest.example.test:1935/live")
        compare(words.addressOf("srt", "ingest.example.test", 9000, "/"), "ingest.example.test:9000/")
        // No port: none shown.
        compare(words.addressOf("https", "tuner.example.test", "", "/a"), "tuner.example.test/a")
    }

    // Every rule the address sheet checks before sending: one sentence, under its own field, the
    // first broken of the table's order. Each row is broken on its own here.
    function goodDraft(fields) {
        var d = { ruleId: "", kind: "https", place: "public", host: "cdn.example.test", port: "443", path: "/live",
                  fetch: true, signIn: false, direct: false, touched: { host: true } }
        for (var key in fields) {
            d[key] = fields[key]
        }
        return Object.freeze(d)
    }
    function test_draft_rules_data() {
        return [
            { tag: "address empty", draft: { host: "   " }, field: "host", words: "Give the address." },
            { tag: "address with a slash", draft: { host: "cdn.example.test/live" }, field: "host", words: "Give only the address, without /, ?, # or @." },
            { tag: "address with a question mark", draft: { host: "cdn?x" }, field: "host", words: "Give only the address, without /, ?, # or @." },
            { tag: "address with a hash", draft: { host: "cdn#x" }, field: "host", words: "Give only the address, without /, ?, # or @." },
            { tag: "address with an at", draft: { host: "me@cdn" }, field: "host", words: "Give only the address, without /, ?, # or @." },
            { tag: "address too long", draft: { host: new Array(255).join("a") }, field: "host", words: "This address is too long." },
            // The server refuses a host longer than 255 bytes as typed: letters outside English count twice.
            { tag: "address too long in bytes", draft: { host: new Array(129).join("é") }, field: "host", words: "This address is too long." },
            { tag: "address with a port", draft: { host: "cdn.example.com:8443" }, field: "host", words: "Give the port in its own field." },
            { tag: "address with a colon at the end", draft: { host: "cdn.example.com:" }, field: "host", words: "Give the port in its own field." },
            { tag: "IPv6 address with a port", draft: { host: "[2001:db8::1]:8443" }, field: "host", words: "Give the port in its own field." },
            { tag: "IPv6 address with a zone", draft: { host: "fe80::1%en0" }, field: "host", words: "This IPv6 address isn't written right." },
            { tag: "IPv6 address with three colons", draft: { host: "2001:db8:::1" }, field: "host", words: "This IPv6 address isn't written right." },
            { tag: "IPv6 address with nine groups", draft: { host: "1:2:3:4:5:6:7:8:9" }, field: "host", words: "This IPv6 address isn't written right." },
            { tag: "IPv6 address, eight groups and ::", draft: { host: "1:2:3:4:5:6:7:8::" }, field: "host", words: "This IPv6 address isn't written right." },
            { tag: "IPv6 address, :: for no group", draft: { host: "1:2:3:4:5:6::192.0.2.1" }, field: "host", words: "This IPv6 address isn't written right." },
            { tag: "IPv6 address, a group of five", draft: { host: "2001:0db80::1" }, field: "host", words: "This IPv6 address isn't written right." },
            { tag: "IPv6 address, a nought before a number", draft: { host: "::ffff:192.0.2.01" }, field: "host", words: "This IPv6 address isn't written right." },
            { tag: "IPv6 address half in brackets", draft: { host: "[::1" }, field: "host", words: "This IPv6 address isn't written right." },
            { tag: "address with an underscore", draft: { host: "my_host.example.com" }, field: "host", words: "An address has only letters, numbers, dots and dashes." },
            { tag: "address with a space inside", draft: { host: "cdn example.com" }, field: "host", words: "An address has only letters, numbers, dots and dashes." },
            { tag: "address with a backslash", draft: { host: "cdn\\x" }, field: "host", words: "An address has only letters, numbers, dots and dashes." },
            { tag: "address with a star", draft: { host: "*.example.com" }, field: "host", words: "An address has only letters, numbers, dots and dashes." },
            { tag: "address with a control character", draft: { host: "cdn\u0007.example.com" }, field: "host", words: "An address has only letters, numbers, dots and dashes." },
            { tag: "address with a hidden character", draft: { host: "cdn\u0085.example.com" }, field: "host", words: "An address has only letters, numbers, dots and dashes." },
            { tag: "address in brackets that is no IP address", draft: { host: "[cdn.example.com]" }, field: "host", words: "An address has only letters, numbers, dots and dashes." },
            { tag: "address with a percent", draft: { host: "cdn%41.example.com" }, field: "host", words: "An address has only letters, numbers, dots and dashes." },
            { tag: "address with two dots together", draft: { host: "cdn..example.com" }, field: "host", words: "Each part between dots has 1 to 63 characters and can't start or end with a dash." },
            { tag: "address starting with a dot", draft: { host: ".example.com" }, field: "host", words: "Each part between dots has 1 to 63 characters and can't start or end with a dash." },
            { tag: "address of dots alone", draft: { host: "..." }, field: "host", words: "Each part between dots has 1 to 63 characters and can't start or end with a dash." },
            { tag: "part starting with a dash", draft: { host: "-cdn.example.com" }, field: "host", words: "Each part between dots has 1 to 63 characters and can't start or end with a dash." },
            { tag: "part ending with a dash", draft: { host: "cdn-.example.com" }, field: "host", words: "Each part between dots has 1 to 63 characters and can't start or end with a dash." },
            { tag: "part of 64", draft: { host: new Array(65).join("a") + ".example.com" }, field: "host", words: "Each part between dots has 1 to 63 characters and can't start or end with a dash." },
            { tag: "port empty", draft: { port: "" }, field: "port", words: "Give a port from 1 to 65535." },
            { tag: "port zero", draft: { port: "0" }, field: "port", words: "Give a port from 1 to 65535." },
            { tag: "port too large", draft: { port: "65536" }, field: "port", words: "Give a port from 1 to 65535." },
            { tag: "port not digits", draft: { port: "44 3" }, field: "port", words: "Give a port from 1 to 65535." },
            { tag: "port with a sign", draft: { port: "+443" }, field: "port", words: "Give a port from 1 to 65535." },
            { tag: "port with a point", draft: { port: "443.0" }, field: "port", words: "Give a port from 1 to 65535." },
            { tag: "path empty", draft: { path: "  " }, field: "path", words: "The path must start with /." },
            { tag: "path without a slash", draft: { path: "live" }, field: "path", words: "The path must start with /." },
            { tag: "path with a question mark", draft: { path: "/live?x=1" }, field: "path", words: "The path can't have ? or #." },
            { tag: "path with a hash", draft: { path: "/live#x" }, field: "path", words: "The path can't have ? or #." },
            { tag: "path too long", draft: { path: "/" + new Array(2049).join("a") }, field: "path", words: "This path is too long." },
            { tag: "path too long in bytes", draft: { path: "/" + new Array(1025).join("é") }, field: "path", words: "This path is too long." },
            { tag: "path with a space", draft: { path: "/a b" }, field: "path", words: "The path can't have spaces, \\ or *." },
            { tag: "path with a backslash", draft: { path: "/a\\b" }, field: "path", words: "The path can't have spaces, \\ or *." },
            { tag: "path with a star", draft: { path: "/x*" }, field: "path", words: "The path can't have spaces, \\ or *." },
            { tag: "path with a control character", draft: { path: "/a\u0001b" }, field: "path", words: "The path can't have spaces, \\ or *." },
            { tag: "path with a hidden character", draft: { path: "/a\u009fb" }, field: "path", words: "The path can't have spaces, \\ or *." },
            { tag: "path with a lone percent", draft: { path: "/a%" }, field: "path", words: "Each % in the path needs two of 0 to 9 or A to F after it." },
            { tag: "path with a percent and one", draft: { path: "/a%4" }, field: "path", words: "Each % in the path needs two of 0 to 9 or A to F after it." },
            { tag: "path with a percent and no number", draft: { path: "/a%zz/b" }, field: "path", words: "Each % in the path needs two of 0 to 9 or A to F after it." },
            { tag: "path with a percent for a slash", draft: { path: "/a%2Fb" }, field: "path", words: "A % in the path can't stand for /, \\, a dot or a hidden character." },
            { tag: "path with a percent for a dot", draft: { path: "/a%2e%2e/b" }, field: "path", words: "A % in the path can't stand for /, \\, a dot or a hidden character." },
            { tag: "path with a percent for a backslash", draft: { path: "/a%5c" }, field: "path", words: "A % in the path can't stand for /, \\, a dot or a hidden character." },
            { tag: "path with a percent for nothing", draft: { path: "/a%00" }, field: "path", words: "A % in the path can't stand for /, \\, a dot or a hidden character." },
            { tag: "path with a percent for a control", draft: { path: "/a%1F" }, field: "path", words: "A % in the path can't stand for /, \\, a dot or a hidden character." },
            { tag: "path with a percent for delete", draft: { path: "/a%7f" }, field: "path", words: "A % in the path can't stand for /, \\, a dot or a hidden character." },
            { tag: "RTMP not fetched", draft: { kind: "rtmp", port: "1935", fetch: false }, field: "fetch",
              words: "RTMP and SRT addresses can only be fetched by the server." },
            { tag: "SRT with the sign-in", draft: { kind: "srt", port: "9000", signIn: true }, field: "fetch",
              words: "RTMP and SRT addresses can only be fetched by the server." },
            { tag: "SRT played directly", draft: { kind: "srt", port: "9000", direct: true }, field: "fetch",
              words: "RTMP and SRT addresses can only be fetched by the server." },
            { tag: "sign-in on plain web", draft: { kind: "http", port: "80", signIn: true }, field: "signIn",
              words: "Sending the sign-in needs a secure web address the server may fetch from." },
            { tag: "sign-in not fetched", draft: { signIn: true, fetch: false }, field: "signIn",
              words: "Sending the sign-in needs a secure web address the server may fetch from." },
            { tag: "played directly at home", draft: { place: "private_lan", direct: true }, field: "direct",
              words: "An address on your home network can't be played from directly." },
            { tag: "played directly from plain web", draft: { kind: "http", port: "80", direct: true }, field: "direct",
              words: "Playing straight from here needs a secure web address the server may fetch from." },
            { tag: "played directly, not fetched", draft: { direct: true, fetch: false }, field: "direct",
              words: "Playing straight from here needs a secure web address the server may fetch from." },
            { tag: "played directly with the sign-in", draft: { signIn: true, direct: true }, field: "direct",
              words: "Letting apps play directly can't go with sending the sign-in." }
        ]
    }
    // Drafts the server takes: nothing said, ready to send.
    function test_drafts_the_server_takes_data() {
        return [
            { tag: "an IPv4 address", draft: { host: "192.0.2.40" } },
            { tag: "an IPv4 address in brackets", draft: { host: "[192.0.2.40]" } },
            { tag: "numbers that are no IPv4 address", draft: { host: "999.1.1.1" } },
            { tag: "an IPv6 address", draft: { host: "2001:db8::1" } },
            { tag: "an IPv6 address in brackets", draft: { host: "[2001:db8::1]" } },
            { tag: "the IPv6 loopback", draft: { host: "::1" } },
            { tag: "the IPv6 nothing", draft: { host: "::" } },
            { tag: "IPv6, eight groups", draft: { host: "2001:0db8:0000:0000:0000:ff00:0042:8329" } },
            { tag: "IPv6, seven groups and ::", draft: { host: "1:2:3:4:5:6:7::" } },
            { tag: "IPv6, :: and seven groups", draft: { host: "::2:3:4:5:6:7:8" } },
            { tag: "IPv6 with an IPv4 end", draft: { host: "::ffff:192.0.2.1" } },
            { tag: "IPv6, six groups and an IPv4 end", draft: { host: "1:2:3:4:5:6:192.0.2.1" } },
            { tag: "IPv6 in capitals", draft: { host: "2001:DB8::ABCD" } },
            { tag: "a host with a dash", draft: { host: "my-cdn.example.test" } },
            { tag: "a host in capitals", draft: { host: "CDN.Example.TEST" } },
            { tag: "a host ending with a dot", draft: { host: "cdn.example.test." } },
            { tag: "a host ending with dots", draft: { host: "cdn.example.test.." } },
            { tag: "one word", draft: { host: "tuner" } },
            { tag: "a part of 63", draft: { host: new Array(64).join("a") + ".example.test" } },
            { tag: "a host of 253", draft: { host: [new Array(64).join("a"), new Array(64).join("b"), new Array(64).join("c"), new Array(62).join("d")].join(".") } },
            { tag: "a host in another alphabet", draft: { host: "bücher.example.test" } },
            { tag: "a path with a %-escape", draft: { path: "/live%20news/a%41" } },
            { tag: "a path with a %-escape of a letter outside English", draft: { path: "/caf%C3%A9" } },
            { tag: "a path with a %-escape of a percent", draft: { path: "/a%2541" } },
            { tag: "a path with dot parts", draft: { path: "/a/./b/../c" } },
            { tag: "a path in another alphabet", draft: { path: "/été" } },
            { tag: "a path of 2048", draft: { path: "/" + new Array(2048).join("a") } },
            { tag: "a path of 2048 bytes", draft: { path: "/" + new Array(1024).join("é") + "a" } },
            { tag: "the sign-in, fetched over secure web", draft: { signIn: true } },
            { tag: "played directly, fetched over secure web", draft: { direct: true } },
            { tag: "the sign-in at home", draft: { signIn: true, place: "private_lan" } }
        ]
    }
    function test_drafts_the_server_takes(data) {
        var d = goodDraft(data.draft)
        compare(JSON.stringify(words.draftProblemsOf(d)), "{}")
        compare(words.draftBroken(d), false)
    }
    function test_draft_rules(data) {
        var d = goodDraft(data.draft)
        var problems = words.draftProblemsOf(d)
        compare(Object.keys(problems).join(","), data.field)
        compare(problems[data.field], data.words)
        compare(words.draftBroken(d), true)
    }
    function test_draft_rules_as_a_table() {
        // One row per rule, in the order they are checked, each with its field and sentence.
        var fields = []
        for (var i = 0; i < words.draftRules.length; ++i) {
            fields.push(words.draftRules[i].field)
            verify(words.draftRules[i].words !== "", words.draftRules[i].rule)
        }
        compare(fields.join(","), "host,host,host,host,host,host,host,port,path,path,path,path,path,path,fetch,signIn,direct,direct,direct")
    }
    function test_draft_rules_together() {
        // A draft that breaks nothing.
        var good = goodDraft({})
        compare(Object.keys(words.draftProblemsOf(good)).length, 0)
        compare(words.draftBroken(good), false)
        // Each good kind and place: nothing said.
        compare(words.draftBroken(goodDraft({ kind: "rtmp", port: "1935" })), false)
        compare(words.draftBroken(goodDraft({ kind: "https", signIn: true })), false)
        compare(words.draftBroken(goodDraft({ kind: "https", direct: true })), false)
        // The server never takes the sign-in and apps playing directly together.
        compare(words.draftBroken(goodDraft({ kind: "https", signIn: true, direct: true })), true)
        compare(words.draftBroken(goodDraft({ kind: "http", port: "80", place: "private_lan" })), false)
        compare(words.draftBroken(goodDraft({ kind: "http", port: "80", fetch: false })), false)
        // Spaces round the texts are not a rule: they are trimmed when sent.
        compare(words.draftBroken(goodDraft({ host: "  cdn.example.test ", port: " 443 ", path: " /live " })), false)
        // An empty address not yet touched says nothing, but is still not ready.
        var untouched = goodDraft({ host: "", touched: {} })
        compare(Object.keys(words.draftProblemsOf(untouched)).length, 0)
        compare(words.draftBroken(untouched), true)
        compare(words.draftProblemsOf(goodDraft({ host: "" })).host, "Give the address.")
        // One sentence per field, the first broken; several fields at once.
        var many = words.draftProblemsOf(goodDraft({ host: "a/b" + new Array(260).join("c"), port: "x", path: "live?",
                                                     kind: "http", signIn: true, direct: true, place: "private_lan" }))
        compare(many.host, "Give only the address, without /, ?, # or @.")
        compare(many.port, "Give a port from 1 to 65535.")
        compare(many.path, "The path must start with /.")
        compare(many.signIn, "Sending the sign-in needs a secure web address the server may fetch from.")
        compare(many.direct, "An address on your home network can't be played from directly.")
        compare(many.fetch, undefined)
        // A stream address takes the fetch rule and not the two web ones.
        var stream = words.draftProblemsOf(goodDraft({ kind: "rtmp", port: "1935", signIn: true, direct: true }))
        compare(Object.keys(stream).join(","), "fetch")
        // Nothing handed: nothing said, nothing ready.
        compare(Object.keys(words.draftProblemsOf(null)).length, 0)
        compare(words.draftBroken(null), true)
    }

    function test_key_rules() {
        compare(JSON.stringify(words.keyRules.map(function (r) { return r.rule })), JSON.stringify(["empty", "shape", "inUse"]))
        compare(words.keyProblemOf("", "live-2026"), "Give the name of a key.")
        compare(words.keyProblemOf("   ", "live-2026"), "Give the name of a key.")
        compare(words.keyProblemOf("live 2027", "live-2026"), "A key's name has at most 32 letters, numbers, dots, dashes, tildes or underscores.")
        compare(words.keyProblemOf(new Array(34).join("a"), "live-2026"), "A key's name has at most 32 letters, numbers, dots, dashes, tildes or underscores.")
        compare(words.keyProblemOf("live/2027", "live-2026"), "A key's name has at most 32 letters, numbers, dots, dashes, tildes or underscores.")
        compare(words.keyProblemOf("live-2026", "live-2026"), "That key is already in use.")
        compare(words.keyProblemOf(" live-2026 ", "live-2026"), "That key is already in use.")
        compare(words.keyProblemOf("live-2027", "live-2026"), "")
        compare(words.keyProblemOf("A.b_c~d-9", ""), "")
        compare(words.keyProblemOf(new Array(33).join("a"), "live-2026"), "")
        compare(words.keyProblemOf(undefined, "live-2026"), "Give the name of a key.")
    }

    // ---- keys ----

    function test_key_words() {
        compare(words.keyTitle("envelope"), "Locks stream addresses")
        compare(words.keyTitle("token_hash"), "Protects sign-in links")
        compare(words.keyTitle("audit"), "Signs the record of changes")
        compare(words.keyTitle("other"), "")
        compare(words.keyPurpose("envelope"), "locking stream addresses")
        compare(words.keyPurpose("token_hash"), "protecting sign-in links")
        compare(words.keyPurpose("audit"), "signing the record of changes")
        compare(words.keyInUse("live-2026"), "Key in use: live-2026")
    }

    // A key the server names with nothing says so in a sentence, never "Key in use:" with
    // nothing after it.
    function test_a_key_named_with_nothing() {
        compare(words.keyInUse(""), "The server names no key in use.")
        compare(words.keyInUse("   "), "The server names no key in use.")
        compare(words.keyInUse(undefined), "The server names no key in use.")
        compare(words.keyInUse(null), "The server names no key in use.")
        compare(words.noKeyNamed, "The server names no key in use.")
        compare(words.keyInUse("live-2026"), "Key in use: live-2026")
    }

    // ---- the heading's line, by what the person sees ----

    function test_page_line_by_person_data() {
        var all = "Where Live TV comes from, who can watch it and who is watching now"
        var keys = "The keys that protect Live TV"
        return [
            { tag: "the owner with every right", r: { isOwner: true, mayList: true, mayProtect: true, mayKeys: true }, line: all },
            { tag: "an admin with the Live right and secrets", r: { mayList: true, mayKeys: true }, line: all },
            { tag: "an admin with the Live right alone", r: { mayList: true }, line: all },
            { tag: "the owner without the Live right", r: { isOwner: true, mayKeys: true }, line: keys },
            { tag: "the right for secrets alone", r: { mayKeys: true }, line: keys },
            { tag: "the store's own mark of the keys alone", r: { keysAlone: true }, line: keys },
            { tag: "nobody", r: {}, line: all },
            { tag: "nothing handed", r: null, line: all }
        ]
    }
    function test_page_line_by_person(data) {
        compare(words.pageLineOf(data.r === null ? undefined : Object.freeze(data.r)), data.line)
        compare(words.pageLineKeys, "The keys that protect Live TV")
        // The line of everyone who sees more than the keys is today's line, unchanged.
        compare(words.pageLine, "Where Live TV comes from, who can watch it and who is watching now")
    }

    // ---- an add-on whose name cannot be read ----

    function test_nameless_addon_line_says_who_is_watching() {
        compare(words.nameUnknownLine(0), "Elixir couldn't read its name.")
        compare(words.nameUnknownLine(undefined), "Elixir couldn't read its name.")
        compare(words.nameUnknownLine(1), "Elixir couldn't read its name. 1 watching now.")
        compare(words.nameUnknownLine(3), "Elixir couldn't read its name. 3 watching now.")
        compare(words.nameUnknownLine("2"), "Elixir couldn't read its name. 2 watching now.")
        compare(words.nameUnknown, "Elixir couldn't read its name.")
    }

    // ---- the fold under a note ----

    // A note's fold has a title of its own, so a row or a group never carries two folds of one
    // name; every other fold keeps "Details for fixing problems".
    function test_the_fold_under_a_note_has_its_own_title() {
        compare(words.noteFoldTitle, "What the server answered")
        compare(words.text.noteFoldWords, "What the server answered")
        compare(words.text.foldWords, "Details for fixing problems")
        verify(words.noteFoldTitle !== words.text.foldWords)
    }

    // ---- folds ----

    function test_folds() {
        compare(words.failureFold("", "anything").length, 0)
        compare(flat(words.failureFold("LIVE_NOT_YET_KNOWN", "A Live answer this app does not know.")),
                "Code=LIVE_NOT_YET_KNOWN|The server said=A Live answer this app does not know.")
        compare(flat(words.failureFold("LIVE_CAPABILITY_REQUIRED", "")), "Code=LIVE_CAPABILITY_REQUIRED")
        compare(words.failureFold(undefined, undefined).length, 0)

        var playing = { foldCode: "", foldNumber: "5c1d9a2e-1111-4222-8333-944455556666", foldWay: "server_relay",
                        foldState: "playing", foldRevision: 4, foldFailovers: 0, foldRenewals: 2 }
        compare(flat(words.playbackFold(Object.freeze(playing))),
                ["Playback number=5c1d9a2e-1111-4222-8333-944455556666", "How it reaches them=Through the server · server_relay",
                 "State=playing · change 4", "Other pictures tried=0", "Renewals=2"].join("|"))
        var fault = { foldCode: "LIVE_UPSTREAM_STALLED", foldNumber: "s-2", foldWay: "client_direct", foldState: "failed",
                      foldRevision: 9, foldFailovers: 2, foldRenewals: 0, faulted: true }
        compare(flat(words.playbackFold(Object.freeze(fault))),
                ["Code=LIVE_UPSTREAM_STALLED", "Playback number=s-2", "How it reached them=Not through the server · client_direct",
                 "State=failed · change 9", "Other pictures tried=2", "Renewals=0"].join("|"))
        var faultNoCode = { foldCode: "", foldNumber: "s-3", foldWay: "server_remux", foldState: "failed",
                            foldRevision: 1, foldFailovers: 0, foldRenewals: 0, faulted: true }
        compare(flat(words.playbackFold(faultNoCode)),
                ["Playback number=s-3", "How it reached them=Through the server, made playable · server_remux",
                 "State=failed · change 1", "Other pictures tried=0", "Renewals=0"].join("|"))

        compare(words.wayWords("client_direct"), "Not through the server · client_direct")
        compare(words.wayWords("server_relay"), "Through the server · server_relay")
        compare(words.wayWords("server_remux"), "Through the server, made playable · server_remux")
        compare(words.wayWords("something_new"), "something_new")

        compare(words.foldAddonId("Local Channels"), "Local Channels: add-on's number")
        compare(words.foldAddonChange("Local Channels"), "Local Channels: change number of the add-on")
        compare(words.foldSharingChange("Local Channels"), "Local Channels: change number of who can watch")
        compare(words.foldReason("Local Channels"), "Local Channels: why it's off")
        compare(words.foldAddressId("192.0.2.40:5004/tuner"), "192.0.2.40:5004/tuner: number")
        compare(words.foldAddressChange("192.0.2.40:5004/tuner"), "192.0.2.40:5004/tuner: change number")
    }

    // ---- the foot ----

    function rights(fields) {
        var r = { isOwner: false, mayList: false, mayChangeWho: false, mayTurnOff: false, mayProtect: false, mayKeys: false }
        for (var key in fields) {
            r[key] = fields[key]
        }
        return Object.freeze(r)
    }
    function footKeys(lines) {
        var out = []
        for (var i = 0; i < lines.length; ++i) {
            out.push(lines[i].key)
        }
        return out.join(",")
    }
    function test_foot_by_person_data() {
        var sources = "Where Live TV comes from, who can watch it and who is watching are for people the owner lets manage Live TV."
        var who = "Changing who can watch needs a right the owner can give you."
        var turnOff = "Turning an add-on off for everyone needs a right the owner can give you."
        var protectOther = "Protecting Live TV and its allowed addresses are for the owner of this server."
        var protectOwner = "Protecting Live TV and its allowed addresses need the rights to manage Live TV and to change settings."
        var keys = "Changing the security keys needs a right the owner can give you."
        return [
            { tag: "the owner with every right", r: { isOwner: true, mayList: true, mayChangeWho: true, mayTurnOff: true, mayProtect: true, mayKeys: true },
              lines: [] },
            { tag: "an admin with every right but the owner's", r: { mayList: true, mayChangeWho: true, mayTurnOff: true, mayKeys: true },
              lines: [["protect", protectOther]] },
            { tag: "an admin with the Live right alone", r: { mayList: true },
              lines: [["who", who], ["turnOff", turnOff], ["protect", protectOther], ["keys", keys]] },
            { tag: "an admin with the Live right and sharing", r: { mayList: true, mayChangeWho: true },
              lines: [["turnOff", turnOff], ["protect", protectOther], ["keys", keys]] },
            { tag: "the right for secrets alone", r: { mayKeys: true },
              lines: [["sources", sources], ["protect", protectOther]] },
            { tag: "the owner without the Live right", r: { isOwner: true, mayKeys: true },
              lines: [["sources", sources], ["protect", protectOwner]] },
            { tag: "the owner without the settings right", r: { isOwner: true, mayList: true, mayChangeWho: true, mayTurnOff: true, mayKeys: true },
              lines: [["protect", protectOwner]] },
            { tag: "nobody", r: {},
              lines: [["sources", sources], ["protect", protectOther], ["keys", keys]] }
        ]
    }
    function test_foot_by_person(data) {
        var lines = words.footLines(rights(data.r))
        compare(lines.length, data.lines.length)
        for (var i = 0; i < data.lines.length; ++i) {
            compare(lines[i].key, data.lines[i][0])
            compare(lines[i].words, data.lines[i][1])
            compare(Object.keys(lines[i]).sort().join(","), "key,words")
        }
    }

    // ---- never on screen ----

    function forbiddenWords() {
        // Its own list, never the app's, so that a word dropped from the app's list is still caught.
        return /provider|catalog|egress|session|lease|relay|remux|failover|manifest|upstream|endpoint|token|payload|capabilit|grant|revision/i
    }

    // Every string the file can give, from every input of the tests above, and every answer of
    // reasonOf for set-up; a fold's raw values (and the names the tests hand in) are taken out:
    // they are grey, inside "Details for fixing problems".
    function test_no_forbidden_word() {
        var all = []
        function take(value, where) {
            if (value === null || value === undefined) {
                return
            }
            if (typeof value === "string") {
                all.push([value, where])
                return
            }
            if (typeof value === "object") {
                for (var key in value) {
                    // A choice's value is what is sent, never shown.
                    if (key !== "value") {
                        take(value[key], where + "." + key)
                    }
                }
            }
        }
        for (var name in words) {
            var v = words[name]
            if (name !== "parent" && name !== "objectName" && name !== "text" && (typeof v === "string" || (v !== null && typeof v === "object"))) {
                take(v, name)
            }
        }
        take(words.watchingWords(2), "watchingWords")
        take(words.more("X"), "more")
        take(words.showAll(9), "showAll")
        take(words.loadingGroupName("X"), "loadingGroupName")
        var choices = ["watch", "browse", "none"]
        for (var c = 0; c < choices.length; ++c) {
            take(words.setJustNow(choices[c], ""), "setJustNow")
            take(words.setJustNow(choices[c], "X"), "setJustNow")
        }
        take(words.whoIntro("X"), "whoIntro")
        take(words.whoNoneLine("X"), "whoNoneLine")
        take(words.whoStops("X"), "whoStops")
        take(words.addressFor(""), "addressFor")
        var domains = ["envelope", "token_hash", "audit"]
        for (var k = 0; k < domains.length; ++k) {
            take(words.keyTitle(domains[k]), "keyTitle")
            take(words.keyPurpose(domains[k]), "keyPurpose")
            take(words.keySheetTitle(domains[k]), "keySheetTitle")
        }
        take(words.keyInUse("X"), "keyInUse")
        take(words.keyInUse(""), "keyInUse")
        take(words.keySheetInUse("X"), "keySheetInUse")
        take(words.pageLineOf({ mayKeys: true }), "pageLineOf")
        take(words.pageLineOf({ mayList: true }), "pageLineOf")
        take(words.nameUnknownLine(2), "nameUnknownLine")
        take(words.text.noteFoldWords, "noteFoldWords")
        for (var n = 0; n < 3; ++n) {
            take(words.keyChangedStopped(n), "keyChangedStopped")
            take(words.vpnLineFor(["X", "Y", "Z"].slice(0, n + 1)), "vpnLineFor")
        }
        var modes = ["off", "prefer_protected", "require_protected"]
        for (var m = 0; m < modes.length; ++m) {
            take(words.modeWords(modes[m]), "modeWords")
            take(words.ownRule("X", modes[m]), "ownRule")
            take(words.ownRuleAlone("X", modes[m]), "ownRuleAlone")
            take(words.ownRulesLine([{ name: "X", mode: modes[m] }, { name: "Y", mode: modes[m] }]), "ownRulesLine")
            take(words.forEveryone(modes[m]), "forEveryone")
            take(words.rowWord("protect", modes[m]), "rowWord")
        }
        take(words.modeHeadingFor("X"), "modeHeadingFor")
        take(words.vpnReady(1, 2), "vpnReady")
        for (var sm = 0; sm < modes.length; ++sm) {
            take(words.serverAsksLineFor(modes[sm]), "serverAsksLineFor")
        }
        take(words.serverAsksLine("X"), "serverAsksLine")
        take(words.whoStops("X", "Y"), "whoStops")
        take(words.addonNumbered(1, 1), "addonNumbered")
        take(words.addonNumbered(2, 3), "addonNumbered")
        var taken = test_drafts_the_server_takes_data()
        for (var tk = 0; tk < taken.length; ++tk) {
            take(words.draftProblemsOf(goodDraft(taken[tk].draft)), "draftProblemsOf")
        }
        var questions = test_each_question_data()
        for (var q = 0; q < questions.length; ++q) {
            var asked = words.question(questions[q].kind, questions[q].ctx)
            take(asked.title, "question")
            take(asked.message, "question")
            take(asked.confirmText, "question")
        }
        var rows = test_row_words_and_tones_data()
        for (var r = 0; r < rows.length; ++r) {
            take(words.rowWord(rows[r].where, rows[r].state).word, "rowWord")
        }
        var feet = test_foot_by_person_data()
        for (var f = 0; f < feet.length; ++f) {
            take(words.footLines(rights(feet[f].r)), "footLines")
        }
        var drafts = test_draft_rules_data()
        for (var d = 0; d < drafts.length; ++d) {
            take(words.draftProblemsOf(goodDraft(drafts[d].draft)), "draftProblemsOf")
        }
        take(words.keyProblemOf("", "a"), "keyProblemOf")
        take(words.keyProblemOf("a b", "a"), "keyProblemOf")
        take(words.keyProblemOf("a", "a"), "keyProblemOf")
        take(words.sinceWords(at(12, 2, 17, 55), now), "sinceWords")
        take(words.sinceWords(at(12, 1, 17, 55), now), "sinceWords")
        take(words.spanWords(at(12, 2, 16, 0), at(12, 2, 16, 36), now), "spanWords")
        take(words.spanWords(at(12, 1, 23, 0), at(12, 2, 1, 0), now), "spanWords")
        take(words.spanWords(at(12, 1, 23, 0), -1, now), "spanWords")
        take(words.playbackLine("", "since 5:55 PM"), "playbackLine")
        var schemes = ["http", "https", "rtmp", "srt"]
        var places = ["public", "private_lan"]
        for (var s = 0; s < schemes.length; ++s) {
            for (var p = 0; p < places.length; ++p) {
                for (var bits = 0; bits < 8; ++bits) {
                    take(words.lineOf(schemes[s], places[p], (bits & 1) !== 0, (bits & 2) !== 0, (bits & 4) !== 0), "lineOf")
                }
            }
        }
        // A fold's labels are the app's own; its values are what was sent, and may hold anything.
        var folds = [words.failureFold("LIVE_X", "said"),
                     words.playbackFold({ foldCode: "C", foldNumber: "N", foldWay: "server_relay", foldState: "S", foldRevision: 1,
                                          foldFailovers: 0, foldRenewals: 0, faulted: true }),
                     words.playbackFold({ foldCode: "", foldNumber: "N", foldWay: "client_direct", foldState: "S", foldRevision: 1,
                                          foldFailovers: 0, foldRenewals: 0 })]
        for (var g = 0; g < folds.length; ++g) {
            for (var h = 0; h < folds[g].length; ++h) {
                take(folds[g][h].label, "fold.label")
            }
        }
        take(words.foldAddonId(""), "foldAddonId")
        take(words.foldAddonChange(""), "foldAddonChange")
        take(words.foldSharingChange(""), "foldSharingChange")
        take(words.foldReason(""), "foldReason")
        take(words.foldAddressId(""), "foldAddressId")
        take(words.foldAddressChange(""), "foldAddressChange")

        // Every answer of reasonOf for set-up, every code and every place.
        var wheres = ["read", "rulesRead", "turnOff", "turnOn", "who", "stop", "address", "addressHome", "addressStream", "key", "protect", "profiles"]
        var codes = ["", "LIVE_PROVIDER_FORBIDDEN", "LIVE_CLIENT_NETWORK", "timed_out", "LIVE_CLIENT_UNKNOWN_ANSWER", "LIVE_NOT_YET_KNOWN", "LIVE_CLIENT_CONTRACT_INVALID",
                     "LIVE_CLIENT_RESPONSE_TOO_LARGE", "LIVE_CLIENT_INVALID_REQUEST", "LIVE_AUTH_REQUIRED", "LIVE_CLIENT_AUTH_QUEUE_FULL",
                     "LIVE_CLIENT_AUTH_UNAVAILABLE", "LIVE_CLIENT_BASE_URL_INVALID", "LIVE_CLIENT_ENDPOINT_INVALID", "LIVE_PROVIDER_NOT_FOUND",
                     "LIVE_CAPABILITY_REQUIRED", "LIVE_REVISION_CONFLICT", "LIVE_SESSION_CONFLICT", "LIVE_SESSION_NOT_FOUND",
                     "LIVE_DESTINATION_RULE_CONFLICT", "LIVE_KEY_NOT_CONFIGURED", "LIVE_KEY_ROTATION_INCOMPLETE", "LIVE_INVALID_REQUEST",
                     "LIVE_RATE_LIMITED", "LIVE_PROVIDER_UNAVAILABLE", "LIVE_CSRF_REQUIRED", "bad_request", "owner_only", "not_found",
                     "forbidden", "unauthorized", "conflict", "LIVE_INTERNAL_ERROR", "LIVE_ACCOUNT_REQUIRED"]
        var messages = ["The Live request could not be completed.", "The Live request failed with HTTP 302."]
        for (var a = 0; a < codes.length; ++a) {
            for (var b = 0; b < wheres.length; ++b) {
                for (var e = 0; e < messages.length; ++e) {
                    take(words.text.reasonOf({ code: codes[a], message: messages[e], retryable: true }, "setup", wheres[b]).words, "reasonOf setup")
                }
            }
        }
        take(words.text.reasonOf(null, "setup", "read").words, "reasonOf setup")

        verify(all.length > 900, "only " + all.length + " strings")
        for (var i = 0; i < all.length; ++i) {
            var said = all[i][0].replace(/\bX\b|\bY\b|\bZ\b/g, "")
            verify(!forbiddenWords().test(said), all[i][1] + " gives: " + all[i][0])
            // No code and no id on the open page: nothing in capitals joined by underscores.
            verify(!/[A-Z]+_[A-Z_]+/.test(said), all[i][1] + " gives a code: " + all[i][0])
        }
    }

    // The part has no state: the same question always gives the same answer, and nothing handed
    // in is written into.
    function test_it_keeps_nothing() {
        var draft = Object.freeze({ kind: "http", place: "public", host: "a/b", port: "x", path: "", fetch: true, signIn: true,
                                    direct: false, touched: Object.freeze({ host: true }) })
        var one = JSON.stringify(words.draftProblemsOf(draft))
        words.draftProblemsOf(goodDraft({}))
        compare(JSON.stringify(words.draftProblemsOf(draft)), one)
        var first = words.footLines(rights({ mayList: true }))
        first.push({ key: "x", words: "y" })
        compare(words.footLines(rights({ mayList: true })).length, 4)
        var choices = words.kindChoices
        compare(words.kindChoices.length, 4)
        compare(choices.length, 4)
    }
}
