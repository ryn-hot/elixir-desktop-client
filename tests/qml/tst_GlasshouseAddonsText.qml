import QtQuick
import QtTest
import "../../src/qml/glasshouse/addons" as Addons

// The words of Add-ons and of one add-on's page (glasshouse/addons/AddonsText.qml). What
// matters: every status code and action the server sends turns into the word, tone, group and
// button the tables give; every server sentence the app knows (matched by its exact text, as the
// server writes it) turns into the app's plain sentence, and anything else is shown as sent;
// "Turn off", "Turn on" and "Start" are offered only where the server can do them; a press that
// failed says why in plain words, and a removal that ran out of time never quotes the client's
// own words as the server's; and none of the words a person must not see is ever given by the
// app itself.
TestCase {
    id: testCase
    name: "GlasshouseAddonsText"
    when: windowShown

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: textComponent; Addons.AddonsText {} }
    // The add-on store's words: the one sweep below holds them too.
    Component { id: storeTextComponent; Addons.StoreText {} }

    property var text: null

    function init() {
        text = createTemporaryObject(textComponent, host)
        verify(text !== null)
    }

    // ---- what the client hands over ----

    // One status item as the client hands it in its list of statuses (camelCase). Frozen, so a
    // write into it fails as it does on the client's own (nothing is written into it).
    function item(fields) {
        var out = {
            extensionId: "elixir.modules.qbittorrent", name: "Torrent downloader", version: "1.0.0",
            kind: "module", trustLevel: "verified", enabled: true, severity: "ready",
            statusCode: "ready", label: "Ready", description: "1 instance configured and working normally.",
            primaryAction: "open", primaryActionLabel: "Open", canUninstall: false
        }
        for (var key in fields) {
            out[key] = fields[key]
        }
        return Object.freeze(out)
    }
    function ctx(removing, isLive, previousWords) {
        return { removing: removing === true, isLive: isLive === true, previousWords: previousWords || "" }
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
    // A finished request ticket, as the client's requestFinished hands it over.
    function failed(message, followUp) {
        return { ticket: 7, ok: false, requests: 1, failed: 1, cancelled: false, notSent: false,
                 failures: [{ endpoint: "/api/v1/extensions/x", message: message, followUp: followUp === true }] }
    }

    // ---- statusOf: every status code the server sends ----

    function test_every_status_code_data() {
        return [
            { tag: "removing comes first", code: "ready", severity: "ready", removing: true,
              words: "Removing", tone: "busy", group: "removing", action: "", actionWords: "", style: "" },
            { tag: "ready, a live add-on", code: "ready", severity: "ready", live: true,
              words: "Ready", tone: "good", group: "ready", action: "openLive", actionWords: "Open live TV", style: "quiet" },
            { tag: "ready", code: "ready", severity: "ready",
              words: "Ready", tone: "good", group: "ready", action: "", actionWords: "", style: "" },
            { tag: "ready, though marked for attention", code: "ready", severity: "attention", live: true,
              words: "Ready", tone: "good", group: "ready", action: "openLive", actionWords: "Open live TV", style: "quiet" },
            { tag: "downstream_partial", code: "downstream_partial", severity: "ready", live: true,
              words: "Ready", tone: "good", group: "ready", action: "", actionWords: "", style: "" },
            { tag: "missing_instance", code: "missing_instance", severity: "attention",
              primaryAction: "finish_setup", primaryActionLabel: "Start",
              words: "Needs you", tone: "attention", group: "needs", action: "start", actionWords: "Start", style: "primary" },
            { tag: "missing_instance from the store", code: "missing_instance", severity: "attention",
              id: "elx:standinpublisher/torrentio-source", primaryAction: "finish_setup", primaryActionLabel: "Start",
              words: "Needs you", tone: "attention", group: "needs", action: "openPage", actionWords: "Fix", style: "primary" },
            { tag: "missing_instance of a set's set-up", code: "missing_instance", severity: "attention", kind: "blueprint",
              primaryAction: "finish_setup", primaryActionLabel: "Start",
              words: "Needs you", tone: "attention", group: "needs", action: "openPage", actionWords: "Fix", style: "primary" },
            { tag: "missing_required_secrets", code: "missing_required_secrets", severity: "attention",
              primaryActionLabel: "Add details",
              words: "Needs you", tone: "attention", group: "needs", action: "openPage", actionWords: "Add key", style: "primary" },
            { tag: "vpn_config_required", code: "vpn_config_required", severity: "attention",
              words: "Needs you", tone: "attention", group: "needs", action: "openPage", actionWords: "Finish setting up", style: "primary" },
            { tag: "waiting_for_app", code: "waiting_for_app", severity: "attention",
              words: "Needs you", tone: "attention", group: "needs", action: "openPage", actionWords: "Finish setting up", style: "primary" },
            { tag: "waiting_for_dependency", code: "waiting_for_dependency", severity: "attention",
              words: "Needs you", tone: "attention", group: "needs", action: "openPage", actionWords: "Finish setting up", style: "primary" },
            { tag: "downstream_verification_failed", code: "downstream_verification_failed", severity: "attention",
              words: "Needs you", tone: "attention", group: "needs", action: "openPage", actionWords: "Fix", style: "primary" },
            { tag: "downstream_incomplete", code: "downstream_incomplete", severity: "attention",
              words: "Needs you", tone: "attention", group: "needs", action: "openPage", actionWords: "Fix", style: "primary" },
            { tag: "bundle_part_attention", code: "bundle_part_attention", severity: "attention",
              words: "Needs you", tone: "attention", group: "needs", action: "openPage", actionWords: "Fix", style: "primary" },
            { tag: "connection_issue", code: "connection_issue", severity: "attention",
              primaryAction: "fix", primaryActionLabel: "Fix",
              words: "Not working", tone: "bad", group: "notWorking", action: "openPage", actionWords: "Fix", style: "secondary" },
            { tag: "degraded_runtime", code: "degraded_runtime", severity: "attention",
              primaryAction: "fix", primaryActionLabel: "Fix",
              words: "Not working", tone: "bad", group: "notWorking", action: "openPage", actionWords: "Fix", style: "secondary" },
            { tag: "stack_setup_failed", code: "stack_setup_failed", severity: "attention",
              primaryAction: "retry_setup", primaryActionLabel: "Retry setup",
              words: "Not working", tone: "bad", group: "notWorking", action: "retry", actionWords: "Try again", style: "secondary" },
            { tag: "runtime_status_stale", code: "runtime_status_stale", severity: "attention",
              words: "Paused", tone: "quiet", group: "paused", action: "", actionWords: "", style: "" },
            { tag: "runtime_status_recovering", code: "runtime_status_recovering", severity: "attention",
              words: "Paused", tone: "quiet", group: "paused", action: "", actionWords: "", style: "" },
            { tag: "provider_setup_required, Debrid", code: "provider_setup_required", severity: "available",
              primaryActionLabel: "Add account",
              words: "Not set up", tone: "quiet", group: "notSet", action: "openPage", actionWords: "Add account", style: "secondary" },
            { tag: "provider_setup_required, Usenet, Add provider", code: "provider_setup_required", severity: "available",
              primaryActionLabel: "Add provider",
              words: "Not set up", tone: "quiet", group: "notSet", action: "openPage", actionWords: "Set up", style: "secondary" },
            { tag: "provider_setup_required, Usenet, Manage providers", code: "provider_setup_required", severity: "available",
              primaryActionLabel: "Manage providers",
              words: "Not set up", tone: "quiet", group: "notSet", action: "openPage", actionWords: "Set up", style: "secondary" },
            { tag: "optional_not_set_up", code: "optional_not_set_up", severity: "available",
              words: "Not set up", tone: "quiet", group: "notSet", action: "openPage", actionWords: "Set up", style: "secondary" },
            { tag: "instance_creation_pending", code: "instance_creation_pending", severity: "progress", previous: "Start",
              words: "Installing", tone: "busy", group: "starting", action: "", actionWords: "Start", style: "secondary" },
            { tag: "stack_setup_running", code: "stack_setup_running", severity: "progress", previous: "Try again",
              words: "Setting up", tone: "busy", group: "starting", action: "", actionWords: "Try again", style: "secondary" },
            { tag: "bootstrap_in_progress", code: "bootstrap_in_progress", severity: "progress",
              words: "Setting up", tone: "busy", group: "starting", action: "", actionWords: "", style: "" },
            { tag: "stack_setup_preparing", code: "stack_setup_preparing", severity: "progress",
              words: "Starting", tone: "busy", group: "starting", action: "", actionWords: "", style: "" },
            { tag: "provider_registration_pending", code: "provider_registration_pending", severity: "progress",
              words: "Starting", tone: "busy", group: "starting", action: "", actionWords: "", style: "" },
            { tag: "provider_not_ready", code: "provider_not_ready", severity: "progress", previous: "Start",
              words: "Starting", tone: "busy", group: "starting", action: "", actionWords: "Start", style: "secondary" },
            { tag: "runtime_starting", code: "runtime_starting", severity: "progress",
              words: "Starting", tone: "busy", group: "starting", action: "", actionWords: "", style: "" },
            { tag: "waiting_for_app_start", code: "waiting_for_app_start", severity: "progress",
              words: "Starting", tone: "busy", group: "starting", action: "", actionWords: "", style: "" },
            { tag: "bundle_part_starting", code: "bundle_part_starting", severity: "progress",
              words: "Starting", tone: "busy", group: "starting", action: "", actionWords: "", style: "" },
            { tag: "disabled", code: "disabled", severity: "disabled", enabled: false,
              primaryAction: "enable", primaryActionLabel: "Enable",
              words: "Off", tone: "quiet", group: "off", action: "turnOn", actionWords: "Turn on", style: "secondary" },
            { tag: "disabled, from the store", code: "disabled", severity: "disabled", enabled: false,
              id: "elx:standinpublisher/arr-stack", primaryAction: "enable", primaryActionLabel: "Enable",
              words: "Off", tone: "quiet", group: "off", action: "", actionWords: "", style: "" },
            { tag: "disabled, untrusted", code: "disabled", severity: "disabled", enabled: false, trust: "untrusted",
              primaryAction: "enable", primaryActionLabel: "Enable",
              words: "Off", tone: "quiet", group: "off", action: "", actionWords: "", style: "" },
            { tag: "disabled, a set's part", code: "disabled", severity: "disabled", enabled: false,
              id: "stack.98a1d7b3.radarr", bundleId: "elx:standinpublisher/arr-stack",
              words: "Off", tone: "quiet", group: "off", action: "", actionWords: "", style: "" },
            { tag: "instances_disabled", code: "instances_disabled", severity: "disabled",
              primaryAction: "finish_setup", primaryActionLabel: "Open",
              words: "Off", tone: "quiet", group: "off", action: "", actionWords: "", style: "" },
            { tag: "an unknown code, ready", code: "something_new", severity: "ready",
              words: "Ready", tone: "good", group: "ready", action: "", actionWords: "", style: "" },
            { tag: "an unknown code, attention", code: "something_new", severity: "attention",
              words: "Needs you", tone: "attention", group: "needs", action: "openPage", actionWords: "Fix", style: "primary" },
            { tag: "an unknown code, available", code: "something_new", severity: "available",
              words: "Not set up", tone: "quiet", group: "notSet", action: "openPage", actionWords: "Set up", style: "secondary" },
            { tag: "an unknown code, progress", code: "something_new", severity: "progress", previous: "Set up",
              words: "Starting", tone: "busy", group: "starting", action: "", actionWords: "Set up", style: "secondary" },
            { tag: "an unknown code, disabled", code: "something_new", severity: "disabled", enabled: false,
              words: "Off", tone: "quiet", group: "off", action: "turnOn", actionWords: "Turn on", style: "secondary" },
            { tag: "an unknown severity", code: "something_new", severity: "sleeping", label: "Asleep for now",
              words: "Asleep for now", tone: "quiet", group: "other", action: "", actionWords: "", style: "" }
        ]
    }
    function test_every_status_code(data) {
        var fields = { statusCode: data.code, severity: data.severity }
        if (data.id !== undefined) fields.extensionId = data.id
        if (data.kind !== undefined) fields.kind = data.kind
        if (data.enabled !== undefined) fields.enabled = data.enabled
        if (data.trust !== undefined) fields.trustLevel = data.trust
        if (data.bundleId !== undefined) fields.bundleId = data.bundleId
        if (data.label !== undefined) fields.label = data.label
        if (data.primaryAction !== undefined) fields.primaryAction = data.primaryAction
        if (data.primaryActionLabel !== undefined) fields.primaryActionLabel = data.primaryActionLabel
        var got = text.statusOf(item(fields), ctx(data.removing, data.live, data.previous))
        compare(got.words, data.words, "words")
        compare(got.tone, data.tone, "tone")
        compare(got.group, data.group, "group")
        compare(got.action, data.action, "action")
        compare(got.actionWords, data.actionWords, "actionWords")
        compare(got.actionStyle, data.style, "actionStyle")
    }

    // No item yet: the page's header says it is checking.
    function test_status_of_nothing_yet() {
        var got = text.statusOf(null, ctx())
        compare(got.words, "Checking…")
        compare(got.tone, "quiet")
        compare(got.group, "checking")
        compare(got.action, "")
        // and no ctx at all is a plain card
        compare(text.statusOf(item({}), undefined).words, "Ready")
    }

    // ---- canTurnOff and canTurnOn, by kind of id ----

    function test_can_turn_off_and_on_data() {
        return [
            { tag: "an add-on of Elixir's, on", fields: {}, off: true, on: false },
            { tag: "an add-on of Elixir's, off", fields: { enabled: false }, off: false, on: true },
            { tag: "from a list of add-ons, off", fields: { extensionId: "community.subtitles", enabled: false }, off: false, on: true },
            { tag: "from the store, on", fields: { extensionId: "elx:standinpublisher/torrentio-source" }, off: false, on: false },
            { tag: "from the store, off", fields: { extensionId: "elx:standinpublisher/torrentio-source", enabled: false }, off: false, on: false },
            { tag: "untrusted, on", fields: { trustLevel: "untrusted" }, off: true, on: false },
            { tag: "untrusted, off", fields: { trustLevel: "untrusted", enabled: false }, off: false, on: false },
            { tag: "a set's part, on", fields: { extensionId: "stack.98a1d7b3.radarr", bundleId: "elx:standinpublisher/arr-stack" }, off: false, on: false },
            { tag: "a set's part, off", fields: { extensionId: "stack.98a1d7b3.radarr", bundleId: "elx:standinpublisher/arr-stack", enabled: false }, off: false, on: false },
            { tag: "being removed, on", fields: {}, removing: true, off: false, on: false },
            { tag: "being removed, off", fields: { enabled: false }, removing: true, off: false, on: false }
        ]
    }
    function test_can_turn_off_and_on(data) {
        var it = item(data.fields)
        compare(text.canTurnOff(it, data.removing === true), data.off, "canTurnOff")
        compare(text.canTurnOn(it, data.removing === true), data.on, "canTurnOn")
    }
    function test_can_turn_off_and_on_of_nothing() {
        compare(text.canTurnOff(null, false), false)
        compare(text.canTurnOn(undefined, false), false)
    }

    // ---- an add-on from the store that is off ----

    function test_a_store_add_on_that_is_off() {
        var off = item({ extensionId: "elx:standinpublisher/arr-stack", name: "Arr Stack", enabled: false,
                         severity: "disabled", statusCode: "disabled", label: "Disabled",
                         description: "This stack is installed but turned off.", primaryAction: "enable", primaryActionLabel: "Enable" })
        var got = text.statusOf(off, ctx())
        compare(got.words, "Off")
        compare(got.action, "")
        compare(got.actionWords, "")
        compare(text.sentenceOf(off), "Turned off. It cannot be turned on from here yet.")
        // whatever its sentence
        var other = item({ extensionId: "elx:standinpublisher/torrentio-source", enabled: false, severity: "disabled",
                           statusCode: "instances_disabled", description: "All instances for this extension are turned off." })
        compare(text.sentenceOf(other), "Turned off. It cannot be turned on from here yet.")
        verify(!text.canTurnOn(off, false))
        verify(!text.canTurnOff(off, false))
    }

    // ---- sentenceOf: the server's sentences the app knows, exactly as the server writes them ----

    function test_every_known_sentence_data() {
        return [
            { tag: "start this add-on", said: "Start this extension to use it.", plain: "Not started yet. Start it to use it." },
            { tag: "still starting", said: "This extension is still starting.", plain: "It is still starting. This takes a moment." },
            { tag: "registering its provider", said: "Elixir created the default instance and is registering its provider automatically.", plain: "It is still starting. This takes a moment." },
            { tag: "starting the live provider", said: "Elixir is starting the Live provider and checking its connection.", plain: "It is still starting. This takes a moment." },
            { tag: "waiting for the live provider", said: "The Live provider is reachable and Elixir is waiting for it to become ready.", plain: "Connecting. This takes a moment." },
            { tag: "live provider finishing set-up", said: "The Live provider is connected while Elixir finishes its managed setup.", plain: "Finishing setting up." },
            { tag: "applying managed bootstrap", said: "This extension is reachable and Elixir is still applying managed bootstrap.", plain: "Finishing setting up." },
            { tag: "waiting for the app to finish starting", said: "This extension runtime is reachable and Elixir is waiting for the app to finish starting.", plain: "Its app is still starting." },
            { tag: "creating the default copy", said: "Elixir is creating the default extension instance automatically.", plain: "Elixir is setting it up." },
            { tag: "setting up a set", said: "Elixir is setting up this stack's apps and connecting them.", plain: "Setting up its apps and connecting them." },
            { tag: "preparing a set", said: "Elixir is preparing this stack's setup.", plain: "Getting ready to set up its apps." },
            { tag: "setting up a set stopped", said: "Setting up this stack's apps stopped: Prowlarr did not answer", plain: "Setting up its apps stopped." },
            { tag: "a set ready to use", said: "This stack is installed and ready to use.", plain: "Set up and ready to use." },
            { tag: "the sample server's set", said: "This stack is set up and ready to use.", plain: "Set up and ready to use." },
            { tag: "one copy working", said: "1 instance configured and working normally.", plain: "Working normally." },
            { tag: "two copies working", said: "2 instances configured and working normally.", plain: "Working normally." },
            { tag: "ready to use", said: "This extension is installed and ready to use.", plain: "Working normally." },
            { tag: "a connector managing one item", said: "This connector is installed and managing 1 downstream item.", plain: "Working normally." },
            { tag: "a connector managing many items", said: "This connector is installed and managing 12 downstream items.", plain: "Working normally." },
            { tag: "a connector ready for apps", said: "This connector is installed and ready for compatible apps.", plain: "Ready for apps that work with it." },
            { tag: "nothing to set up", said: "This extension is installed. It has no services to set up.", plain: "Installed. Nothing to set up." },
            { tag: "some public search sites", said: "9 of 12 public indexers are in Prowlarr. Not available right now: A, B, C (their sites are offline, behind Cloudflare protection, or no longer supported by Prowlarr).",
              plain: "9 of 12 public search sites are in use." },
            { tag: "not responding", said: "This extension is not responding normally right now.", plain: "It is not responding normally." },
            { tag: "connection problems", said: "This extension has connection problems and is not working normally.", plain: "It has connection problems and is not working normally." },
            { tag: "a broken connection", said: "This extension has a broken connection that needs repair.", plain: "One of its connections is broken." },
            { tag: "working, needs attention", said: "This extension is working, but it needs attention.", plain: "It works, but something needs looking at." },
            { tag: "one key missing", said: "Add the 1 required secret is still missing.", plain: "It needs a key before it can work." },
            { tag: "three keys missing", said: "Add the 3 required secrets are still missing.", plain: "It needs 3 keys before it can work." },
            { tag: "only through the VPN", said: "Torrent downloader downloads only through your VPN. Add your VPN details in Settings → Network Protection so it can start.",
              plain: "It downloads only through your VPN. Add your VPN in Settings to start it." },
            { tag: "a connector with no app", said: "Install a compatible app to use this connector.", plain: "It needs an app that works with it." },
            { tag: "something it needs is missing", said: "Required dependencies are missing: elixir.modules.prowlarr.", plain: "Something it needs is missing." },
            { tag: "waiting for another add-on", said: "Waiting for Prowlarr to start. Its card shows what it needs.", plain: "Waiting for Prowlarr to start." },
            { tag: "a connector that could not check", said: "Elixir could not verify this connector's downstream state yet: timed out", plain: "Elixir could not check what it set up." },
            { tag: "a connector missing items", said: "Expected downstream items are missing: indexer:1337x.", plain: "Some of what it set up is missing." },
            { tag: "Usenet, add a server", said: "Optional. Add a Usenet provider to download from Usenet.", plain: "Optional. Add a Usenet server to download from Usenet." },
            { tag: "Usenet, turn on or add a server", said: "Optional. Turn on or add a Usenet provider to download from Usenet.", plain: "Optional. Turn on or add a Usenet server to download from Usenet." },
            { tag: "debrid, add an account", said: "Optional. Add a debrid account to download through debrid over HTTPS.", plain: "Optional. Add a debrid account for instant downloads." },
            { tag: "a set turned off", said: "This stack is installed but turned off.", plain: "Turned off." },
            { tag: "a connector turned off", said: "This connector is installed but turned off.", plain: "Turned off." },
            { tag: "an add-on turned off", said: "This extension is installed but turned off.", plain: "Turned off." },
            { tag: "copies all off", said: "All instances for this extension are turned off.", plain: "Everything in it is turned off." },
            { tag: "instances_disabled: the card points to the page", code: "instances_disabled",
              said: "All instances for this extension are turned off.",
              plain: "Everything in it is turned off. Turn it back on from its page." },
            { tag: "runtime_status_stale, the engine's reason", code: "runtime_status_stale",
              said: "Docker daemon is unavailable from Elixir. Is the docker daemon running?", plain: "Waiting for the add-on engine." },
            { tag: "runtime_status_stale, the engine unwell", code: "runtime_status_stale",
              said: "Docker is unhealthy, so Elixir cannot verify this extension's live status yet.", plain: "Waiting for the add-on engine." },
            { tag: "runtime_status_recovering", code: "runtime_status_recovering",
              said: "Docker recovered recently and Elixir is restoring extension runtimes gradually.", plain: "Starting again as the add-on engine comes back." },
            { tag: "bundle_part_attention, parts need attention", code: "bundle_part_attention",
              said: "2 parts need attention: Radarr, Sonarr.", plain: "2 of its parts need you: Radarr, Sonarr." },
            { tag: "bundle_part_starting, parts still starting", code: "bundle_part_starting",
              said: "3 parts are still starting: Prowlarr, Radarr, Sonarr.", plain: "3 of its parts are still starting: Prowlarr, Radarr, Sonarr." },
            { tag: "bundle_part_attention, one part", code: "bundle_part_attention",
              said: "Radarr: This extension is not responding normally right now.", plain: "Radarr: It is not responding normally." },
            { tag: "bundle_part_starting, one part with a sentence the app does not know", code: "bundle_part_starting",
              said: "Sonarr: Something brand new.", plain: "Sonarr: Something brand new." },
            { tag: "an unknown sentence is shown as sent", said: "Optional. Add your NZBGeek account. Add it from the Arr Stack card when you want it.",
              plain: "Optional. Add your NZBGeek account. Add it from the Arr Stack card when you want it." },
            { tag: "an empty sentence", said: "", plain: "" }
        ]
    }
    function test_every_known_sentence(data) {
        var fields = { description: data.said }
        if (data.code !== undefined) {
            fields.statusCode = data.code
        }
        compare(text.sentenceOf(item(fields)), data.plain)
    }

    function test_unknown_code_and_sentence_are_shown_as_sent() {
        var odd = item({ severity: "sleeping", statusCode: "napping", label: "Napping", description: "It sleeps until dawn." })
        compare(text.statusOf(odd, ctx()).words, "Napping")
        compare(text.statusOf(odd, ctx()).tone, "quiet")
        compare(text.sentenceOf(odd), "It sleeps until dawn.")
        compare(text.sentenceOf(null), "")
        // an unknown code falls to its severity's row
        compare(text.statusOf(item({ severity: "attention", statusCode: "napping" }), ctx()).words, "Needs you")
    }

    // ---- iconOf ----

    function test_icon_of_data() {
        function row(provides, extra) {
            var manifest = { description: "x", provides: provides.map(function(c) { return { capability: c } }) }
            if (extra) {
                manifest.stack = {}
            }
            return { extension_id: "x", name: "X", kind: "module", enabled: true, trust_level: "verified", manifest_json: manifest }
        }
        return [
            { tag: "a set, by its parts' count", row: null, fields: { bundleMemberCount: 4 }, icon: "grid", tone: "indigo" },
            { tag: "a set, by the catalogue", row: row([], true), fields: {}, icon: "grid", tone: "indigo" },
            { tag: "live TV", row: row(["live.catalog_provider"]), fields: {}, icon: "live", tone: "teal" },
            { tag: "a torrent downloader", row: row(["downloader.torrent"]), fields: {}, icon: "download", tone: "accent" },
            { tag: "a Usenet downloader", row: row(["downloader.nzb"]), fields: {}, icon: "list", tone: "accent" },
            { tag: "debrid", row: row(["debrid.resolver"]), fields: {}, icon: "globe", tone: "accent" },
            { tag: "finds copies", row: row(["acquisition.candidate_provider"]), fields: {}, icon: "search", tone: "purple" },
            { tag: "finds streams", row: row(["acquisition.stream_candidate_provider"]), fields: {}, icon: "search", tone: "purple" },
            { tag: "search sites", row: row(["indexer.registry"]), fields: {}, icon: "search", tone: "purple" },
            { tag: "anything else", row: row(["subtitles.provider"]), fields: {}, icon: "sliders", tone: "grey" },
            { tag: "before the catalogue", row: null, fields: {}, icon: "sliders", tone: "grey" },
            { tag: "no catalogue row at all", row: undefined, fields: {}, icon: "sliders", tone: "grey" }
        ]
    }
    function test_icon_of(data) {
        var got = text.iconOf(data.row, item(data.fields))
        compare(got.icon, data.icon)
        compare(got.tone, data.tone)
    }
    // The catalogue's provides come as one of the client's lists.
    function test_icon_of_a_list_from_the_client() {
        var row = { extension_id: "x", manifest_json: { provides: cppList([{ capability: "downloader.torrent" }]) } }
        compare(text.iconOf(row, null).icon, "download")
        verify(text.isLiveOf({ manifest_json: { provides: cppList([{ capability: "live.catalog_provider" }]) } }))
        verify(!text.isLiveOf(null))
        compare(text.lineOf({ manifest_json: { description: "  qBittorrent, behind the VPN " } }), "qBittorrent, behind the VPN")
        compare(text.lineOf({ manifest_json: {} }), "")
        compare(text.lineOf(null), "")
    }

    // ---- a press that did not work ----

    function test_press_failures_join_the_reason_data() {
        return [
            { tag: "start, a sentence the app does not know", kind: "start", message: "something broke",
              words: "Could not start it. The server said: “something broke”." },
            { tag: "start, already started", kind: "start", message: "instance already exists",
              words: "Could not start it. It was started already." },
            { tag: "turn on, a key missing", kind: "turnOn", message: "missing required secrets: api_key",
              words: "Could not turn it on. It needs a key first. Open it to add one." },
            { tag: "turn on, untrusted", kind: "turnOn", message: "untrusted extensions are not allowed ('community.x')",
              words: "Could not turn it on. Elixir does not allow this add-on." },
            { tag: "turn off, not the owner", kind: "turnOff", message: "Only the person who runs this server can do that.",
              words: "Could not turn it off. Only the person who runs this server can do that." },
            { tag: "turn off, the server not set up (the client's sentence)", kind: "turnOff",
              message: "This server needs setting up on its own computer before this can be changed. Ask the person who runs it.",
              words: "Could not turn it off. This server needs setting up on its own computer before this can be changed. Ask the person who runs it." },
            { tag: "try again, already running", kind: "retry", message: "this stack's setup is already running",
              words: "Could not start setting it up again. It is already setting up its apps." },
            { tag: "try again, nothing to set up", kind: "retry", message: "no stack setup belongs to this extension",
              words: "Could not start setting it up again. There is nothing to set up again." },
            { tag: "remove, a built-in", kind: "remove", message: "built-in extensions cannot be uninstalled; disable them instead",
              words: "Could not remove it. It comes with Elixir and cannot be removed. You can turn it off instead." },
            { tag: "remove, not found", kind: "remove", message: "extension not found",
              words: "Could not remove it. It is not installed any more." },
            { tag: "remove from the store, not installed", kind: "remove", message: "This extension is not installed from the marketplace.",
              words: "Could not remove it. It is not installed any more." },
            { tag: "remove from the store, not the owner", kind: "remove", message: "current server owner authorization is required",
              words: "Could not remove it. Only the person who runs this server can do that." },
            { tag: "remove from the store, the server not set up", kind: "remove", message: "marketplace owner setup is ambiguous; trusted local setup is required",
              words: "Could not remove it. This server needs setting up on its own computer before this can be changed. Ask the person who runs it." },
            { tag: "remove from the store, busy", kind: "remove",
              message: "The extension cannot be uninstalled right now: a download is running. Nothing was removed; try again shortly.",
              words: "Could not remove it. It is busy. Nothing was removed; try again in a moment." },
            { tag: "remove from the store, failed", kind: "remove", message: "Uninstall failed and nothing was removed. The extension still works.",
              words: "Could not remove it. Nothing was removed, and it still works." },
            { tag: "remove, ran out of the client's own time: said alone", kind: "remove", message: "No answer in time.",
              words: "No answer came in time. It may still be removing it; the list will show." },
            { tag: "turn on, ran out of the client's own time", kind: "turnOn", message: "No answer in time.",
              words: "Could not turn it on. The server did not answer." },
            { tag: "any, cut off by Qt", kind: "turnOn", message: "Operation canceled",
              words: "Could not turn it on. The server did not answer." },
            { tag: "a refusal kept for another press is not used", kind: "start", message: "no stack setup belongs to this extension",
              words: "Could not start it. The server said: “no stack setup belongs to this extension”." },
            { tag: "start, not installed any more", kind: "start", message: "extension not found",
              words: "Could not start it. It is not installed any more." },
            { tag: "turn on, not installed any more", kind: "turnOn", message: "extension not found",
              words: "Could not turn it on. It is not installed any more." },
            { tag: "turn off, not installed any more", kind: "turnOff", message: "extension not found",
              words: "Could not turn it off. It is not installed any more." },
            { tag: "try again, not installed any more", kind: "retry", message: "extension not found",
              words: "Could not start setting it up again. It is not installed any more." },
            { tag: "reset", kind: "reset", message: "Internal Server Error",
              words: "Could not reset the add-on engine. Something went wrong on the server." },
            { tag: "no reason", kind: "remove", message: "",
              words: "Could not remove it." },
            { tag: "turn a copy on, a key missing", kind: "turnOnCopy",
              message: "missing required secrets: instance:7d1c4b2e-0000-4000-8000-000000000001:api_key",
              words: "Couldn't turn it on. It needs a key first." },
            { tag: "turn a copy on, the copy gone", kind: "turnOnCopy", message: "instance not found",
              words: "Couldn't turn it on. Its copy is not there any more." },
            { tag: "turn a copy on, the server's own reason", kind: "turnOnCopy", message: "database is locked",
              words: "Couldn't turn it on. The server said: “database is locked”." },
            { tag: "turn a copy on, not the owner", kind: "turnOnCopy", message: "Only the person who runs this server can do that.",
              words: "Couldn't turn it on. Only the person who runs this server can do that." },
            { tag: "turn a copy on, no answer", kind: "turnOnCopy", message: "No answer in time.",
              words: "Couldn't turn it on. The server did not answer." },
            { tag: "turn a copy on, no reason", kind: "turnOnCopy", message: "",
              words: "Couldn't turn it on." }
        ]
    }
    function test_press_failures_join_the_reason(data) {
        compare(text.pressFailed(data.kind, failed(data.message)), data.words)
    }
    function test_a_removal_that_ran_out_of_time_never_quotes_the_client() {
        var said = text.pressFailed("remove", failed("No answer in time."))
        compare(said, "No answer came in time. It may still be removing it; the list will show.")
        verify(said.indexOf("“") < 0)
        verify(said.indexOf("The server said") < 0)
        verify(said.indexOf("No answer in time.") < 0)
        compare(text.removalTimedOut, said)
    }
    function test_a_press_that_was_not_sent_or_was_cut_off_says_nothing() {
        compare(text.pressFailed("remove", { ok: false, cancelled: true, notSent: false, failures: [] }), "")
        compare(text.pressFailed("remove", { ok: false, cancelled: false, notSent: true, failures: [] }), "")
        compare(text.pressFailed("remove", null), "")
        // the reset's own words
        compare(text.resetFailed(failed("Operation canceled")), "Could not reset the add-on engine. The server did not answer.")
        compare(text.gaveUpWords, "No answer came. Check whether it happened before you try again.")
        compare(text.resetGaveUpWords, "Could not reset the add-on engine. No answer came. Check whether it happened before you try again.")
    }
    // The press's own failure counts, not one of the lists fetched after it.
    function test_press_failure_reads_its_own_failure_first() {
        var result = { ok: false, cancelled: false, notSent: false, failures: [
            { endpoint: "/api/v1/extensions/catalog", message: "Operation canceled", followUp: true },
            { endpoint: "/api/v1/extensions/x/enable", message: "missing required secrets: api_key", followUp: false }] }
        compare(text.pressFailed("turnOn", result), "Could not turn it on. It needs a key first. Open it to add one.")
    }

    // ---- the summary line ----

    function counts(fields) {
        var out = { ready: 0, needs: 0, notWorking: 0, paused: 0, starting: 0, notSet: 0, off: 0, removing: 0, other: 0 }
        for (var key in fields) {
            out[key] = fields[key]
        }
        return out
    }
    function test_summary_words_data() {
        return [
            { tag: "the calm drawing", counts: { ready: 4, needs: 1, notSet: 1 }, unwell: false,
              headline: "6 add-ons · 1 needs you", detail: "4 ready  ·  1 not set up" },
            { tag: "the engine drawing", counts: { paused: 5, needs: 1 }, unwell: true,
              headline: "6 add-ons · 5 paused", detail: "1 needs you" },
            { tag: "the busy drawing", counts: { notWorking: 1, starting: 1, ready: 3, notSet: 1 }, unwell: false,
              headline: "6 add-ons · 1 not working", detail: "1 starting  ·  3 ready  ·  1 not set up" },
            { tag: "a fresh server", counts: { needs: 1, ready: 1, notSet: 1 }, builtIns: true, unwell: false,
              headline: "3 add-ons · 1 needs you", detail: "These come with Elixir.  1 ready  ·  1 not set up" },
            { tag: "two need you", counts: { needs: 2, notWorking: 1, ready: 3 }, unwell: false,
              headline: "6 add-ons · 2 need you", detail: "1 not working  ·  3 ready" },
            { tag: "paused while the engine is well goes under", counts: { paused: 2, ready: 1 }, unwell: false,
              headline: "3 add-ons", detail: "1 ready  ·  2 paused" },
            { tag: "paused with needs you, engine well", counts: { paused: 1, needs: 1 }, unwell: false,
              headline: "2 add-ons · 1 needs you", detail: "1 paused" },
            { tag: "one add-on", counts: { ready: 1 }, unwell: false, headline: "1 add-on", detail: "1 ready" },
            { tag: "none of the three", counts: { ready: 2, off: 1, starting: 1 }, unwell: false,
              headline: "4 add-ons", detail: "1 starting  ·  2 ready  ·  1 off" },
            { tag: "being removed", counts: { ready: 2, removing: 1 }, unwell: false,
              headline: "3 add-ons", detail: "2 ready  ·  1 being removed" },
            { tag: "something the app does not know counts in the number", counts: { ready: 1, other: 1 }, unwell: false,
              headline: "2 add-ons", detail: "1 ready  ·  1 other" },
            { tag: "an unknown severity is named last", counts: { ready: 2, other: 1 }, unwell: false,
              headline: "3 add-ons", detail: "2 ready  ·  1 other" },
            { tag: "only built-ins, nothing else to say", counts: { needs: 1 }, builtIns: true, unwell: false,
              headline: "1 add-on · 1 needs you", detail: "These come with Elixir." },
            { tag: "no add-ons", counts: {}, unwell: false, headline: "No add-ons yet.", detail: "" }
        ]
    }
    function test_summary_words(data) {
        var got = text.summary(counts(data.counts), data.builtIns === true, data.unwell)
        compare(got.headline, data.headline)
        compare(got.detail, data.detail)
    }
    function test_out_of_date_and_loading_words() {
        compare(text.outOfDate("Connection refused"), "May be out of date. Could not reach your server.")
        compare(text.outOfDate("Internal Server Error"), "May be out of date.")
        compare(text.outOfDate(""), "May be out of date.")
        compare(text.listLoadingWords, "Checking your add-ons…")
        compare(text.listFailedWords, "Could not load your add-ons.")
        compare(text.checkFailed("Connection refused"), "Could not check. The server did not answer.")
    }

    // ---- the engine's banner and sheet ----

    // The sample server's unwell engine, as its status answer sends it.
    readonly property var degraded: ({
        state: "degraded", severity: "attention", code: "docker_runtime_unavailable", label: "Docker runtime unhealthy",
        description: "Docker daemon is unavailable from Elixir. Docker may still be starting, stopped, or unreachable from the current host session. docker daemon unavailable after waiting 90s: Cannot connect to the Docker daemon. Is the docker daemon running?",
        rebootRecommended: false,
        autoResetBudget: { attemptsUsed: 0, attemptsAllowed: 1, windowSeconds: 3600, cooldownSeconds: 600 },
        autoResetAttemptsInWindow: 0,
        affectedSubsystems: [
            { id: "extensions", label: "Extensions", status: "blocked", detail: "Container-backed extension runtimes are paused while Docker is degraded." },
            { id: "qbittorrent", label: "qBittorrent", status: "blocked", detail: "x" },
            { id: "nzbget", label: "NZBGet", status: "blocked", detail: "x" },
            { id: "arr_stack", label: "Arr stack", status: "blocked", detail: "x" },
            { id: "protected_downloader_networking", label: "Protected downloader networking", status: "blocked", detail: "x" }
        ]
    })

    function test_engine_banner_words_data() {
        return [
            { tag: "degraded", block: { state: "degraded" }, shown: true, tone: "orange",
              text: "The add-on engine on your server isn't working.", note: "Add-ons that run their own apps are paused." },
            { tag: "recovering", block: { state: "recovering" }, shown: true, tone: "calm",
              text: "The add-on engine is coming back.", note: "Add-ons will start again by themselves." },
            { tag: "reboot required", block: { state: "reboot_required" }, shown: true, tone: "orange",
              text: "Restart the server's computer, then open Elixir again.", note: "" },
            { tag: "reboot recommended", block: { state: "something", rebootRecommended: true }, shown: true, tone: "orange",
              text: "Restart the server's computer, then open Elixir again.", note: "" },
            { tag: "healthy with a warning", block: { state: "healthy", hostWarning: "Low disk space" }, shown: true, tone: "calm",
              text: "The add-on engine needs looking at.", note: "" },
            { tag: "a state the app does not know", block: { state: "odd" }, shown: true, tone: "orange",
              text: "The add-on engine is not working as it should.", note: "" },
            { tag: "being checked again after a reset", block: { state: "degraded" }, follow: { state: "following" }, shown: true, tone: "orange",
              text: "The add-on engine on your server isn't working.", note: "Elixir is checking it again." },
            { tag: "well: no banner", block: {}, shown: false, tone: "", text: "", note: "" },
            { tag: "nothing from the client", block: null, shown: false, tone: "", text: "", note: "" }
        ]
    }
    function test_engine_banner_words(data) {
        var got = text.engine(data.block, data.follow || {})
        compare(got.shown, data.shown)
        compare(got.tone, data.tone)
        compare(got.text, data.text)
        compare(got.note, data.note)
        compare(got.button, "See what's wrong")
        compare(text.engineUnwell(data.block), data.shown && data.block.state !== "healthy")
    }

    function test_engine_sheet_words() {
        var sheet = text.engineSheet(degraded, {})
        compare(sheet.title, "The add-on engine")
        compare(sheet.text, "The add-on engine on your server isn't working.")
        compare(sheet.note, "Add-ons that run their own apps are paused.")
        compare(sheet.saysLabel, "What the server says")
        compare(sheet.says.length, 1)
        compare(sheet.says[0], "The server said: “Docker daemon is unavailable from Elixir. Docker may still be starting, stopped, or unreachable from the current host session. docker daemon unavailable after waiting 90s: Cannot connect to the Docker daemon. Is the docker daemon running?”.")
        compare(sheet.paused, "Paused for now: add-ons, the torrent downloader, the Usenet downloader, the Arr apps and protected downloads.")
        compare(sheet.heldBack, "")
        compare(sheet.resets, "Elixir has reset it by itself 0 of 1 times in the last hour.")
        compare(sheet.reboot, "")
        compare(sheet.result, "")
        compare(sheet.resultBad, false)
        compare(sheet.close, "Close")
        compare(sheet.reset, "Reset the add-on engine")
        compare(sheet.resetting, "Resetting…")
    }
    function test_engine_sheet_lines_that_come_and_go() {
        // an empty description and no warning: no line of the server's, and no label
        var quiet = text.engineSheet({ state: "recovering", description: "", affectedSubsystems: [
            { id: "qbittorrent", status: "ok" }, { id: "new_thing", label: "New thing", status: "deferred" }] }, {})
        compare(quiet.saysLabel, "")
        compare(quiet.says.length, 0)
        compare(quiet.paused, "Paused for now: New thing.")
        compare(quiet.resets, "")
        // the warning, said as the server's, when the description does not hold it
        var warned = text.engineSheet({ state: "degraded", description: "All good.", hostWarning: "Low disk space.",
                                        quarantinedInstances: [{ extensionName: "Radarr" }, { extensionName: "Sonarr" }],
                                        rebootRecommended: true,
                                        autoResetBudget: { attemptsUsed: 1, attemptsAllowed: 3, windowSeconds: 1800 } }, {})
        compare(warned.says.length, 2)
        compare(warned.says[1], "The server said: “Low disk space”.")
        compare(warned.heldBack, "Held back: Radarr and Sonarr.")
        compare(warned.reboot, "Restart the server's computer, then open Elixir again.")
        compare(warned.resets, "Elixir has reset it by itself 1 of 3 times in the last 30 minutes.")
        // a restart the banner already asks for is not asked twice
        var restart = text.engineSheet({ state: "healthy", rebootRecommended: true }, {})
        compare(restart.text, "Restart the server's computer, then open Elixir again.")
        compare(restart.reboot, "")
        var once = text.engineSheet({ state: "degraded", description: "Low disk space.", hostWarning: "Low disk space" }, {})
        compare(once.says.length, 1)
        // the list of what is paused comes as one of the client's lists
        var fromClient = text.engineSheet({ state: "degraded", affectedSubsystems: cppList([{ id: "nzbget", status: "blocked" }]) }, {})
        compare(fromClient.paused, "Paused for now: the Usenet downloader.")
    }
    function test_engine_sheet_follow_lines_data() {
        return [
            { tag: "resetting", follow: { state: "resetting" }, result: "Resetting the add-on engine…", bad: false },
            { tag: "following", follow: { state: "following" }, result: "Checking the add-on engine again. This can take a minute or two.", bad: false },
            { tag: "back", follow: { state: "back" }, result: "The add-on engine is working again.", bad: false },
            { tag: "reboot", follow: { state: "reboot" }, result: "Restart the server's computer, then open Elixir again.", bad: false },
            { tag: "gave up", follow: { state: "gaveUp", serverSaid: "Docker is still down." },
              result: "The add-on engine is not back yet. The server said: “Docker is still down”.", bad: false },
            { tag: "gave up with nothing said", follow: { state: "gaveUp", serverSaid: "" },
              result: "The add-on engine is not back yet.", bad: false },
            { tag: "failed", follow: { state: "failed", words: "Could not reset the add-on engine. The server did not answer." },
              result: "Could not reset the add-on engine. The server did not answer.", bad: true },
            { tag: "nothing", follow: {}, result: "", bad: false }
        ]
    }
    function test_engine_sheet_follow_lines(data) {
        var sheet = text.engineSheet(degraded, data.follow)
        compare(sheet.result, data.result)
        compare(sheet.resultBad, data.bad)
    }
    // The server's sentence already shown under "What the server says" is not said again when
    // the page gives up; another sentence still is.
    function test_engine_sheet_gave_up_says_the_servers_sentence_once() {
        var block = { state: "degraded", description: "Docker is still down." }
        var sheet = text.engineSheet(block, { state: "gaveUp", serverSaid: "Docker is still down." })
        compare(sheet.says.length, 1)
        compare(sheet.says[0], "The server said: “Docker is still down”.")
        compare(sheet.result, "The add-on engine is not back yet.")
        var other = text.engineSheet(block, { state: "gaveUp", serverSaid: "The network is gone." })
        compare(other.result, "The add-on engine is not back yet. The server said: “The network is gone”.")
    }
    function test_reset_question() {
        compare(text.resetQuestion.title, "Reset the add-on engine?")
        compare(text.resetQuestion.message, "Elixir restarts the add-on engine and sets up every add-on's apps again. This can take a minute or two, and downloads pause while it runs. Your films, shows and downloads stay.")
        compare(text.resetQuestion.confirmText, "Reset")
        compare(text.resetQuestion.cancelText, "Cancel")
    }

    // ---- the panels, the questions, the page's other words ----

    function test_panel_words_data() {
        return [
            { tag: "not the owner", kind: "notOwner", tone: "calm", icon: "lock", tile: "grey",
              text: "Add-ons are looked after by the person who runs this server.", line: "Ask them if you want something added.",
              code: "", button: "", buttonIcon: "" },
            { tag: "the server cannot tell who runs it", kind: "ownerNotTold", tone: "orange", icon: "warning", tile: "orange",
              text: "This server cannot tell yet who runs it.",
              line: "The person who runs it names their home once, with a command on the server's computer. Then check again.",
              code: "marketplace-owner-setup", button: "Check again", buttonIcon: "refresh" },
            { tag: "only what comes with Elixir", kind: "onlyBuiltIns", tone: "calm", icon: "grid", tile: "accent",
              text: "Nothing from the add-on store yet.", line: "Add-ons let Elixir find and download more.",
              code: "", button: "Get add-ons", buttonIcon: "plus" }
        ]
    }
    function test_panel_words(data) {
        var got = text.panel(data.kind)
        compare(got.tone, data.tone)
        compare(got.icon, data.icon)
        compare(got.tile, data.tile)
        compare(got.text, data.text)
        compare(got.line, data.line)
        compare(got.code, data.code)
        compare(got.button, data.button)
        compare(got.buttonIcon, data.buttonIcon)
    }
    function test_remove_question() {
        var store = text.removeQuestion("Arr Stack", "elx:standinpublisher/arr-stack")
        compare(store.title, "Remove Arr Stack?")
        compare(store.message, "It is taken off this server with everything it set up, including its apps. Your films, shows and downloads stay.")
        compare(store.confirmText, "Remove")
        compare(store.cancelText, "Cancel")
        var plain = text.removeQuestion("Subtitles", "community.subtitles")
        compare(plain.title, "Remove Subtitles?")
        compare(plain.message, "It is taken off this server. Your films, shows and downloads stay.")
    }
    function test_every_other_word_of_the_list() {
        compare(text.pageTitle, "Add-ons")
        compare(text.getMore, "Get more add-ons")
        compare(text.checkAgain, "Check again")
        // No row at the foot of the list leads to a page of tools any more: its words are gone.
        verify(text.rarelyNeeded === undefined)
        verify(text.forFixing === undefined)
        verify(text.forFixingLine === undefined)
        compare(text.turnOffWords, "Turn off")
        compare(text.turnOnWords, "Turn on")
        compare(text.removeWords, "Remove…")
        compare(text.noAddons, "No add-ons yet.")
        compare(text.seeWhatsWrong, "See what's wrong")
        compare(text.moreFor("Debrid"), "More for Debrid")
        compare(text.actionName("Start", "Debrid"), "Start Debrid")
        compare(text.cardName("Debrid", "Needs you"), "Debrid, Needs you")
    }

    // ---- one add-on's page: "What's wrong" ----

    // The server's page for an add-on (its control surface), cut down to what is searched.
    function surface(topActions, sections) {
        return { extensionId: "x", name: "X", actions: topActions || [], sections: sections || [] }
    }

    function test_whats_wrong_table_data() {
        return [
            { tag: "missing_instance, a plain add-on", fields: { severity: "attention", statusCode: "missing_instance",
              description: "Start this extension to use it.", primaryAction: "finish_setup", primaryActionLabel: "Start" },
              shown: true, tone: "orange", text: "Not started yet. Start it to use it.", line: "", button: "Start", action: "start" },
            { tag: "provider_setup_required, Usenet's add a server", fields: { severity: "available", statusCode: "provider_setup_required",
              description: "Optional. Add a Usenet provider to download from Usenet.", primaryAction: "open", primaryActionLabel: "Add provider" },
              surface: surface([], [{ id: "servers", actions: [{ id: "add_provider", label: "Add provider" }] }]),
              shown: true, tone: "calm", text: "Add a Usenet server to download from Usenet.",
              line: "This is optional. You will need its address, your user name and your password.",
              button: "Add a server…", action: "surface", actionId: "add_provider", sectionId: "servers" },
            { tag: "connection_issue, not responding", fields: { severity: "attention", statusCode: "connection_issue",
              description: "This extension is not responding normally right now.", primaryAction: "fix", primaryActionLabel: "Fix" },
              surface: surface([{ id: "repair", label: "Fix" }]),
              shown: true, tone: "red", text: "It is not responding normally.", line: "", button: "Fix", action: "surface", actionId: "repair", sectionId: "" },
            { tag: "disabled, off", fields: { severity: "disabled", statusCode: "disabled", enabled: false,
              description: "This extension is installed but turned off.", primaryAction: "enable", primaryActionLabel: "Enable" },
              shown: true, tone: "calm", text: "It is turned off.", line: "", button: "Turn on", action: "turnOn" },
            { tag: "disabled, off, from the store", fields: { extensionId: "elx:standinpublisher/m3u-xmltv-live", severity: "disabled",
              statusCode: "disabled", enabled: false, description: "This extension is installed but turned off.",
              primaryAction: "enable", primaryActionLabel: "Enable" },
              shown: true, tone: "calm", text: "It is turned off. It cannot be turned on from here yet.", line: "", button: "", action: "" },
            { tag: "disabled, a set from the store that is off", fields: { extensionId: "elx:standinpublisher/arr-stack", severity: "disabled",
              statusCode: "disabled", enabled: false, description: "This stack is installed but turned off.",
              primaryAction: "enable", primaryActionLabel: "Enable" },
              shown: true, tone: "calm", text: "It is turned off. It cannot be turned on from here yet.", line: "", button: "", action: "" },
            { tag: "an untrusted add-on that is off has no button", fields: { trustLevel: "untrusted", severity: "disabled",
              statusCode: "disabled", enabled: false, description: "This extension is installed but turned off.",
              primaryAction: "enable", primaryActionLabel: "Enable" },
              shown: true, tone: "calm", text: "It is turned off.", line: "It cannot be turned on from here yet.", button: "", action: "" },
            { tag: "a set's part that is off, with the set's name", fields: { extensionId: "stack.98a1d7b3.radarr",
              bundleId: "elx:standinpublisher/arr-stack", severity: "disabled", statusCode: "disabled", enabled: false,
              description: "This extension is installed but turned off.", primaryAction: "enable", primaryActionLabel: "Enable" },
              setName: "Arr Stack",
              shown: true, tone: "calm", text: "It is turned off.", line: "It is turned on and off with Arr Stack.", button: "", action: "" },
            { tag: "a set's part that is off, without the set's name", fields: { extensionId: "stack.98a1d7b3.radarr",
              bundleId: "elx:standinpublisher/arr-stack", severity: "disabled", statusCode: "disabled", enabled: false,
              description: "This extension is installed but turned off.", primaryAction: "enable", primaryActionLabel: "Enable" },
              shown: true, tone: "calm", text: "It is turned off.", line: "It is turned on and off with the set it belongs to.",
              button: "", action: "" },
            { tag: "instances_disabled, copies all off", fields: { severity: "disabled", statusCode: "instances_disabled",
              description: "All instances for this extension are turned off.", primaryAction: "finish_setup", primaryActionLabel: "Open" },
              surface: surface([{ id: "open", label: "Open" }]),
              shown: true, tone: "calm", text: "Everything in it is turned off.",
              line: "Turn it back on to use it.", button: "Turn on", action: "turnOnCopy" },
            { tag: "instances_disabled, from the store and itself on", fields: { extensionId: "elx:standinpublisher/torrentio-source",
              severity: "disabled", statusCode: "instances_disabled", enabled: true,
              description: "All instances for this extension are turned off.", primaryAction: "finish_setup", primaryActionLabel: "Open" },
              shown: true, tone: "calm", text: "Everything in it is turned off.",
              line: "Turn it back on to use it.", button: "Turn on", action: "turnOnCopy" },
            { tag: "instances_disabled, from the store and off", fields: { extensionId: "elx:standinpublisher/torrentio-source",
              severity: "disabled", statusCode: "instances_disabled", enabled: false,
              description: "All instances for this extension are turned off.", primaryAction: "finish_setup", primaryActionLabel: "Open" },
              shown: true, tone: "calm", text: "It is turned off. It cannot be turned on from here yet.", line: "", button: "", action: "" },
            { tag: "Start is never offered for an add-on from the store", fields: { extensionId: "elx:standinpublisher/torrentio-source",
              severity: "attention", statusCode: "missing_instance", description: "Start this extension to use it.",
              primaryAction: "finish_setup", primaryActionLabel: "Start" },
              surface: surface([{ id: "create_default_instance", label: "Start" }]),
              shown: true, tone: "orange", text: "Not started yet. Start it to use it.", line: "", button: "Start",
              action: "surface", actionId: "create_default_instance", sectionId: "" },
            { tag: "nor for a set's set-up, and no match means no button", fields: { kind: "blueprint", severity: "attention",
              statusCode: "missing_instance", description: "Start this extension to use it.",
              primaryAction: "finish_setup", primaryActionLabel: "Start" },
              shown: true, tone: "orange", text: "Not started yet. Start it to use it.", line: "", button: "", action: "" },
            { tag: "retry", fields: { severity: "attention", statusCode: "stack_setup_failed",
              description: "Setting up this stack's apps stopped: Radarr did not answer", primaryAction: "retry_setup", primaryActionLabel: "Retry setup" },
              shown: true, tone: "red", text: "Setting up its apps stopped.", line: "", button: "Try again", action: "retry" },
            { tag: "Debrid after Start: only entity actions, so no button", fields: { extensionId: "elixir.modules.debrid",
              severity: "available", statusCode: "provider_setup_required",
              description: "Optional. Add a debrid account to download through debrid over HTTPS.",
              primaryAction: "open", primaryActionLabel: "Add account" },
              surface: surface([], [{ id: "services", actions: [], entities: [{ id: "real_debrid", actions: [{ id: "add_account", label: "Add account" }] }] }]),
              shown: true, tone: "calm", text: "Optional. Add a debrid account for instant downloads.",
              line: "Choose a service below to add your account.", button: "", action: "" },
            { tag: "a sentence the table does not hold falls back", fields: { severity: "attention", statusCode: "missing_required_secrets",
              description: "Add the 2 required secrets are still missing.", primaryAction: "open", primaryActionLabel: "Add details" },
              surface: surface([], [{ id: "keys", actions: [{ id: "add_details", label: "Add details" }] }]),
              shown: true, tone: "orange", text: "It needs 2 keys before it can work.", line: "", button: "Add details",
              action: "surface", actionId: "add_details", sectionId: "keys" },
            { tag: "ready: not shown", fields: {}, shown: false, tone: "", text: "Working normally.", line: "", button: "", action: "" },
            { tag: "paused: not shown", fields: { severity: "attention", statusCode: "runtime_status_stale", description: "Docker is down" },
              shown: false, tone: "", text: "Waiting for the add-on engine.", line: "", button: "", action: "" }
        ]
    }
    function test_whats_wrong_table(data) {
        var got = data.setName !== undefined
            ? text.whatsWrongOf(item(data.fields), data.surface || null, false, data.setName)
            : text.whatsWrongOf(item(data.fields), data.surface || null, false)
        compare(got.label, "What's wrong")
        compare(got.shown, data.shown, "shown")
        compare(got.tone, data.tone, "tone")
        compare(got.text, data.text, "text")
        compare(got.line, data.line, "line")
        compare(got.buttonWords, data.button, "buttonWords")
        compare(got.action, data.action, "action")
        compare(got.actionId, data.actionId || "", "actionId")
        compare(got.sectionId, data.sectionId || "", "sectionId")
    }
    // The surface's lists come as the client's lists; the action found is handed over as a copy.
    function test_whats_wrong_reads_the_clients_lists_and_hands_a_copy() {
        var found = { id: "add_provider", label: "Add provider", params: { kind: "nzb" } }
        var page = { actions: cppList([]), sections: cppList([{ id: "servers", actions: cppList([found]) }]) }
        var got = text.whatsWrongOf(item({ severity: "available", statusCode: "provider_setup_required",
                                           description: "Optional. Add a Usenet provider to download from Usenet.",
                                           primaryActionLabel: "Add provider" }), page, false)
        compare(got.buttonWords, "Add a server…")
        compare(got.surfaceAction.params.kind, "nzb")
        got.surfaceAction.params.kind = "changed"
        compare(found.params.kind, "nzb")
    }
    // Being removed: nothing to do from here, and "Turn on" is not offered.
    function test_whats_wrong_while_removing() {
        var off = item({ severity: "disabled", statusCode: "disabled", enabled: false, primaryAction: "enable",
                         description: "This extension is installed but turned off." })
        compare(text.whatsWrongOf(off, null, true).shown, false)
        compare(text.whatsWrongOf(off, null, true).buttonWords, "")
        compare(text.whatsWrongOf(null, null, false).shown, false)
    }

    function test_label_words_data() {
        return [
            { tag: "Start", label: "Start", words: "Start" },
            { tag: "Enable", label: "Enable", words: "Turn on" },
            { tag: "Activate", label: "Activate", words: "Turn on" },
            { tag: "Add provider", label: "Add provider", words: "Add a server…" },
            { tag: "Add account", label: "Add account", words: "Add account" },
            { tag: "Add API key", label: "Add API key", words: "Add key" },
            { tag: "Retry setup", label: "Retry setup", words: "Try again" },
            { tag: "Finish setup", label: "Finish setup", words: "Finish setting up" },
            { tag: "Fix", label: "Fix", words: "Fix" },
            { tag: "anything else", label: "Test connection", words: "Test connection" }
        ]
    }
    function test_label_words(data) {
        compare(text.labelWords(data.label), data.words)
    }

    // ---- a set's extras ----

    function test_extra_status_of_data() {
        return [
            { tag: "ready", severity: "ready", label: "Active", words: "Ready", tone: "good" },
            { tag: "attention", severity: "attention", label: "Needs attention", words: "Needs you", tone: "attention" },
            { tag: "available", severity: "available", label: "Not set up", words: "Not set up", tone: "quiet" },
            { tag: "progress", severity: "progress", label: "Starting up", words: "Starting", tone: "busy" },
            { tag: "disabled", severity: "disabled", label: "Not active", words: "Off", tone: "quiet" },
            { tag: "another", severity: "sleeping", label: "Asleep", words: "Asleep", tone: "quiet" }
        ]
    }
    function test_extra_status_of(data) {
        var got = text.extraStatusOf({ extensionId: "stack.98a1d7b3.nzbgeek", title: "NZBGeek", severity: data.severity, label: data.label })
        compare(got.words, data.words)
        compare(got.tone, data.tone)
    }
    function test_extra_button() {
        compare(text.extraButton({ action: "activate", actionLabel: "Add API key" }), "Add key")
        compare(text.extraButton({ action: "activate", actionLabel: "Add account" }), "Add account")
        compare(text.extraButton({ action: "activate", actionLabel: "Activate" }), "Turn on")
        compare(text.extraButton({ action: "open", actionLabel: "Open" }), "")
        compare(text.extraButton(null), "")
    }

    // ---- keys ----

    // The set's item as the server sends it: its extra NZBGeek names its key.
    readonly property var arrStack: ({
        extensionId: "elx:standinpublisher/arr-stack", name: "Arr Stack", bundleMemberCount: 4,
        optionalAddons: [{ extensionId: "stack.98a1d7b3.nzbgeek", title: "NZBGeek", actionLabel: "Add API key",
                           requiredFields: ["api_key"], secretKeys: ["indexer.nzbgeek.api_key"] }]
    })

    function test_key_name_data() {
        return [
            { tag: "an extra's key", key: "indexer.nzbgeek.api_key", from: { item: arrStack }, name: "Key for NZBGeek" },
            { tag: "an extra's key, from any status item", key: "indexer.nzbgeek.api_key", from: { items: [arrStack] }, name: "Key for NZBGeek" },
            { tag: "a secret field of the page", key: "debrid_token_real_debrid",
              from: { surface: { sections: [{ id: "account", fields: [{ id: "debrid_token_real_debrid", label: "Real-Debrid key", secret: true }] }] } },
              name: "Real-Debrid key" },
            { tag: "underscores as spaces", key: "subtitle_service_key", from: null, name: "Subtitle service key" },
            { tag: "the part after the last dot", key: "indexer.other.api_key", from: { item: arrStack }, name: "API key" },
            { tag: "a name in small letters", key: "qbittorrent_password", from: {}, name: "Qbittorrent password" },
            { tag: "nothing", key: "", from: {}, name: "" }
        ]
    }
    function test_key_name(data) {
        compare(text.keyName(data.key, data.from), data.name)
    }
    function test_field_words() {
        compare(text.fieldWords("api_key"), "Key")
        compare(text.fieldWords("username"), "User name")
        compare(text.fieldWords("password"), "Password")
        compare(text.fieldWords("account_email"), "Account email")
        compare(text.fieldWords("api_secret"), "API secret")
    }

    // The key sheet's words in each of its uses.
    function test_key_sheet_words_data() {
        return [
            { tag: "an extra's Add key", use: "extra",
              info: { title: "NZBGeek", description: "Add your NZBGeek account to Prowlarr for more Usenet search results.", requiredFields: ["api_key"] },
              title: "Add a key for NZBGeek", line: "Add your NZBGeek account to Prowlarr for more Usenet search results.",
              labels: ["Key"], placeholders: ["Paste the key"], button: "Save and turn on" },
            { tag: "an extra that needs an account", use: "extra",
              info: { title: "Some Indexer", description: "", requiredFields: ["username", "password"] },
              title: "Add a key for Some Indexer", line: "",
              labels: ["User name", "Password"], placeholders: ["", ""], button: "Save and turn on" },
            { tag: "an action that needs keys", use: "action",
              info: { label: "Connect Prowlarr", requiredFields: ["api_key"] },
              title: "Connect Prowlarr", line: "Add what it needs first. It is kept on your server.",
              labels: ["Key"], placeholders: ["Paste the key"], button: "Connect Prowlarr" },
            { tag: "Replace… on an extra's key", use: "replace", info: { name: "Key for NZBGeek", extraTitle: "NZBGeek" },
              title: "Replace the key for NZBGeek", line: "The new key takes the place of the old one.",
              labels: ["Key"], placeholders: ["Paste the key"], button: "Save" },
            { tag: "Replace… on another key", use: "replace", info: { name: "Subtitle service key", extraTitle: "" },
              title: "Replace Subtitle service key", line: "The new key takes the place of the old one.",
              labels: ["Key"], placeholders: ["Paste the key"], button: "Save" },
            { tag: "a secret field of a section", use: "field", info: { label: "Real-Debrid key", description: "From your account page." },
              title: "Real-Debrid key", line: "From your account page.",
              labels: ["Real-Debrid key"], placeholders: [""], button: "Save" }
        ]
    }
    function test_key_sheet_words(data) {
        var sheet = text.keySheet(data.use, data.info)
        compare(sheet.title, data.title)
        compare(sheet.line, data.line)
        compare(sheet.fields.length, data.labels.length)
        for (var i = 0; i < data.labels.length; ++i) {
            compare(sheet.fields[i].label, data.labels[i])
            compare(sheet.fields[i].placeholder, data.placeholders[i])
        }
        compare(sheet.button, data.button)
        compare(sheet.busyButton, "Saving…")
        compare(sheet.cancel, "Cancel")
        compare(sheet.helper, "Kept on your server. It is never shown again.")
        compare(sheet.reveal, "Show the key")
        compare(sheet.conceal, "Hide the key")
    }
    // The required fields come as one of the client's lists.
    function test_key_sheet_reads_the_clients_list() {
        var sheet = text.keySheet("extra", { title: "NZBGeek", description: "", requiredFields: cppList(["api_key"]) })
        compare(sheet.fields.length, 1)
        compare(sheet.fields[0].label, "Key")
    }
    function test_key_failures() {
        compare(text.keyFailed(failed("secret already exists")), "A key is already saved for this. Replace it in Keys.")
        compare(text.keyFailed(failed("Connection refused")), "Could not save the key. The server did not answer.")
        compare(text.keySavedNotOn(failed("missing required secrets: api_key")),
                "The key is saved. Could not turn it on. The server said: “missing required secrets: api_key”.")
        compare(text.keyFailWords, "Could not save the key.")
        compare(text.keyExistsWords, "A key is already saved for this. Replace it in Keys.")
    }
    function test_key_rows_and_the_remove_question() {
        compare(text.keysTitle, "Keys")
        compare(text.savedWords, "Saved")
        var extra = text.keyRemoveQuestion("Key for NZBGeek", "NZBGeek", "Arr Stack")
        compare(extra.title, "Remove the key for NZBGeek?")
        compare(extra.message, "NZBGeek stops working until a new key is added.")
        compare(extra.confirmText, "Remove")
        compare(extra.cancelText, "Cancel")
        var other = text.keyRemoveQuestion("Subtitle service key", "", "Subtitles")
        compare(other.title, "Remove Subtitle service key?")
        compare(other.message, "Subtitles may stop working until a new key is added.")
    }
    function test_added_words() {
        var now = new Date(2026, 10, 30, 15, 0, 0)
        compare(text.addedWords("2026-11-30T12:00:00Z", now), "Added 30 Nov")
        compare(text.addedWords("2026-01-05T12:00:00Z", now), "Added 5 Jan")
        compare(text.addedWords("2025-10-30T12:00:00Z", now), "Added 30 Oct 2025")
        compare(text.addedWords("", now), "")
        compare(text.addedWords("not a day", now), "")
    }

    // ---- values, sections and details ----

    function test_value_words_data() {
        return [
            { tag: "on", value: true, words: "On" },
            { tag: "off", value: false, words: "Off" },
            { tag: "a number", value: 42, words: "42" },
            { tag: "text", value: "Balanced", words: "Balanced" },
            { tag: "empty", value: "", words: "Not set" },
            { tag: "nothing", value: null, words: "Not set" },
            { tag: "a list", value: ["Movies", "Shows"], words: "Movies, Shows" },
            { tag: "an empty list", value: [], words: "None" },
            { tag: "a map", value: { host: "nzb.example", port: 563 }, words: "host: nzb.example, port: 563" },
            { tag: "a choice's label", value: 3, options: [{ value: 1, label: "1 day" }, { value: 3, label: "3 days" }], words: "3 days" }
        ]
    }
    function test_value_words(data) {
        compare(text.valueWords(data.value, data.options), data.words)
    }
    function test_value_words_of_a_list_from_the_client() {
        var list = cppList(["Movies", "Shows"])
        verify(list instanceof Array)
        verify(!Array.isArray(list))
        compare(text.valueWords(list), "Movies, Shows")
        compare(text.valueWords(cppList([])), "None")
        compare(text.valueWords(3, cppList([{ value: 3, label: "3 days" }])), "3 days")
    }
    function test_came_from() {
        compare(text.cameFrom("elx:standinpublisher/arr-stack"), "The add-on store")
        compare(text.cameFrom("elixir.modules.debrid"), "Elixir")
        compare(text.cameFrom("community.qbittorrent", ["community.qbittorrent"]), "Elixir")
        compare(text.cameFrom("community.qbittorrent", cppList([{ extension_id: "community.qbittorrent" }])), "Elixir")
        compare(text.cameFrom("community.subtitles", []), "An add-on list")
        // a part of a set says the set it came with
        compare(text.cameFrom("stack.98a1d7b3.prowlarr", [], "elx:standinpublisher/arr-stack", "Arr Stack"), "The add-on store, with Arr Stack")
        compare(text.cameFrom("stack.98a1d7b3.prowlarr", [], "elx:standinpublisher/arr-stack", ""), "The add-on store")
        compare(text.cameFrom("stack.98a1d7b3.prowlarr", [], "elx:standinpublisher/arr-stack"), "The add-on store")
        compare(text.cameFrom("community.part", [], "community.set", "Home Set"), "With Home Set")
        compare(text.cameFrom("community.part", [], "community.set", ""), "With its set")
        compare(text.cameFrom("community.subtitles", [], "", "Arr Stack"), "An add-on list")
        compare(text.cameFrom("community.subtitles", [], null, null), "An add-on list")
    }
    function test_kind_words() {
        compare(text.kindWords("module"), "Add-on")
        compare(text.kindWords("connector"), "Connector for another add-on")
        compare(text.kindWords("blueprint"), "Set-up of a set")
    }
    // How far the server trusts an add-on, in the details: the server's own word, as a word.
    function test_trust_words() {
        compare(text.trustLabel, "Trust")
        compare(text.trustWords("verified"), "Verified")
        compare(text.trustWords("community"), "Community")
        compare(text.trustWords("untrusted"), "Untrusted")
        compare(text.trustWords("first_party"), "First party")
        compare(text.trustWords(""), "")
        compare(text.trustWords(null), "")
    }
    function test_section_words() {
        compare(text.emptyWords("queue"), "Nothing in the queue.")
        compare(text.emptyWords("servers"), "No servers yet.")
        compare(text.emptyWords("other"), "Nothing here yet.")
        compare(text.secretValueWords("saved"), "Saved")
        compare(text.secretValueWords(null), "Not set")
        compare(text.secretValueWords(""), "Not set")
        compare(text.secretValueWords(undefined), "Not set")
        compare(text.secretValueWords("saved "), "Not set")
        compare(text.secretButton("saved"), "Replace…")
        compare(text.secretButton(null), "Add…")
        compare(text.savedPlaceholder, "Saved — type to replace")
    }
    function test_set_page_and_details_words() {
        compare(text.partsTitle("Arr Stack"), "Parts of Arr Stack")
        compare(text.extrasTitle, "Extras")
        compare(text.usesWords(["Torrent downloader", "Usenet downloader"]), "It also uses Torrent downloader and Usenet downloader.")
        compare(text.usesWords(cppList(["A", "B", "C"])), "It also uses A, B and C.")
        compare(text.usesWords([]), "")
        compare(text.aboutTitle, "About it")
        compare(text.madeBy, "Made by")
        compare(text.cameFromLabel, "Came from")
        compare(text.partsLabel, "Parts")
        compare(text.partsNote, "Each part has its own page. Open one to see what it holds and change its settings.")
        compare(text.rightNow, "Right now")
        compare(text.detailsWords, "Details for fixing problems")
        compare(text.versionWords("2.1.0"), "Version 2.1.0")
        compare(text.versionLabel, "Version")
        compare(text.kindLabel, "Kind")
        compare(text.copiesLabel, "Copies")
        compare(text.noCopies, "No copies yet.")
        compare(text.serverSaysLabel, "What the server says")
    }
    // The words of the page's header, its saving and its browser wait.
    function test_page_words() {
        compare(text.whatsWrongLabel, "What's wrong")
        compare(text.openOwnPage, "Open its own page")
        compare(text.turnOffFailWords, "Could not turn it off.")
        compare(text.turnOnFailWords, "Could not turn it on.")
        compare(text.removeFailWords, "Could not remove it.")
        compare(text.checkFailWords, "Could not check again.")
        compare(text.saveFailWords, "Could not save.")
        compare(text.enterWords("Host"), "Enter Host.")
        compare(text.accountButton(false), "Connect account")
        compare(text.accountButton(true), "Update account")
        compare(text.accountSavedWords, "Account details saved.")
        compare(text.actionFailWords("Test connection"), "Test connection did not work.")
        compare(text.actionStillGoing, "Still working. This can take a minute or two.")
        compare(text.actionDoneWords("qBittorrent is reachable."), "qBittorrent is reachable.")
        compare(text.actionDoneWords(""), "Done.")
        compare(text.changesSaveThemselves, "Changes are saved as you make them.")
        compare(text.notReadyForAccount, "This add-on is not ready to connect an account yet.")
        compare(text.renewingWords, "Your sign-in is being renewed. Try again in a moment.")
        compare(text.sessionExpiredWords, "Session expired. Please sign in again.")
        compare(text.loadingWords, "Loading this add-on…")
        compare(text.loadFailWords, "Could not load this add-on.")
        compare(text.tryAgainWords, "Try again")
        compare(text.nothingHereWords, "This add-on has nothing to change here.")
        compare(text.goneWords, "This add-on is not on this server any more.")
        compare(text.extraUnavailableWords, "It is not available right now.")
        compare(text.waitingWords, "Finish connecting in your browser.")
        compare(text.connectedWords, "Account connected.")
        compare(text.ranOutWords, "The time to connect ran out. Connect again.")
        compare(text.connectFailWords, "Could not start connecting.")
        compare(text.cancelWords, "Cancel")
    }

    // ---- a press from More, the check, connecting, keys, a choice ----

    // While "Turn off" or "Turn on" pressed from More is out, the card says so in the busy tone;
    // it keeps the group it is in, so the summary does not jump, and offers nothing to press.
    function test_turning_off_and_on_from_more() {
        compare(text.turningOffWords, "Turning off")
        compare(text.turningOnWords, "Turning on")
        compare(text.turningWords("turnOff"), "Turning off")
        compare(text.turningWords("turnOn"), "Turning on")
        compare(text.turningWords("start"), "")
        var on = item({})
        var turningOff = text.statusOf(on, { removing: false, isLive: false, previousWords: "", turning: "turnOff" })
        compare(turningOff.words, "Turning off")
        compare(turningOff.tone, "busy")
        compare(turningOff.group, "ready")
        compare(turningOff.action, "")
        var off = item({ enabled: false, severity: "disabled", statusCode: "disabled", primaryAction: "enable" })
        var turningOn = text.statusOf(off, { turning: "turnOn" })
        compare(turningOn.words, "Turning on")
        compare(turningOn.tone, "busy")
        compare(turningOn.group, "off")
        compare(turningOn.action, "")
        compare(turningOn.actionWords, "Turn on")
        compare(turningOn.actionStyle, "secondary")
        // removing comes first; no turning is the plain card
        compare(text.statusOf(on, { removing: true, turning: "turnOff" }).words, "Removing")
        compare(text.statusOf(on, { turning: "" }).words, "Ready")
    }

    // "Check again" whose read failed without a refusal says why in plain words, never the
    // client's own words as the server's.
    function test_check_failed_words_data() {
        return [
            { tag: "no answer", message: "Connection refused", words: "Could not check. The server did not answer." },
            { tag: "the client's own limit ran out", message: "No answer in time.", words: "Could not check. The server did not answer." },
            { tag: "cut off by Qt", message: "Operation canceled", words: "Could not check. The server did not answer." },
            { tag: "the server failed", message: "Internal Server Error", words: "Could not check. Something went wrong on the server." },
            { tag: "a sentence the app does not know", message: "something broke", words: "Could not check. The server said: “something broke”." },
            { tag: "nothing said", message: "", words: "Could not check." },
            { tag: "nothing at all", message: null, words: "Could not check." }
        ]
    }
    function test_check_failed_words(data) {
        compare(text.checkFailed(data.message), data.words)
    }
    function test_check_failed_takes_a_finished_ticket_too() {
        compare(text.checkFailed(failed("Connection refused")), "Could not check. The server did not answer.")
        compare(text.checkFailed(failed("No answer in time.")), "Could not check. The server did not answer.")
    }

    // The browser wait for an account, when its check did not work.
    function test_connect_wait_words_data() {
        return [
            { tag: "no answer", message: "Connection refused", words: "Could not reach your server. Connect again when it is back." },
            { tag: "the client's own limit ran out", message: "No answer in time.", words: "Could not reach your server. Connect again when it is back." },
            { tag: "the session expired", message: "account setup session expired", words: "The time to connect ran out. Connect again." },
            { tag: "the session is not found", message: "account setup session not found", words: "The time to connect ran out. Connect again." },
            { tag: "the server failed", message: "internal server error", words: "Could not check the connection. Something went wrong on the server." },
            { tag: "a sentence the app does not know", message: "something broke", words: "Could not check the connection. The server said: “something broke”." },
            { tag: "nothing said", message: "", words: "Could not check the connection." }
        ]
    }
    function test_connect_wait_words(data) {
        compare(text.connectWaitEnded(data.message), data.words)
    }
    function test_connect_sentences() {
        compare(text.unreachableConnectWords, "Could not reach your server. Connect again when it is back.")
        compare(text.connectCheckFailed("internal server error"), "Could not check the connection. Something went wrong on the server.")
        compare(text.connectCheckFailed(""), "Could not check the connection.")
        compare(text.connectWaitEnded(failed("Connection refused")), "Could not reach your server. Connect again when it is back.")
    }

    // The function the key's Ask keeps words a failure as keyFailed does; it is made here, so its
    // scope holds nothing typed.
    function test_key_fail_explainer() {
        var explain = text.keyFailExplainer()
        compare(typeof explain, "function")
        compare(explain(failed("secret already exists")), text.keyFailed(failed("secret already exists")))
        compare(explain(failed("Connection refused")), "Could not save the key. The server did not answer.")
        compare(explain(failed("")), "Could not save the key.")
    }

    function test_choose_and_save_words() {
        compare(text.chooseWords("Quality"), "Choose Quality.")
        compare(text.chooseWords(null), "Choose .")
        compare(text.saveWords, "Save")
    }

    // ---- never on screen ----

    function forbiddenWords() {
        // Its own list, never the app's, so that a word dropped from the app's list is still caught.
        return /extension|marketplace|instance|blueprint|reconcile|runtime|container|manifest|capabilit|provider|endpoint|token|payload|plugin|shop/i
    }

    // Every string the add-on store's words can give, handed to `take` as the sweep below takes
    // the add-on pages' own: its string properties and tables, and every function over many
    // inputs, with the server's words it passes through as sent named, to be taken out.
    function takeStoreWords(take) {
        var store = createTemporaryObject(storeTextComponent, host)
        verify(store !== null)
        for (var name in store) {
            var v = store[name]
            if (name === "addons" || name === "parent") {
                continue
            }
            if (typeof v === "string" || (v !== null && typeof v === "object")) {
                take(v, "StoreText." + name)
            }
        }
        function keysOf(table) {
            var out = []
            for (var key in table) {
                out.push(key)
            }
            return out
        }
        // The page.
        take(store.byWords("Harbour Labs"), "byWords", ["Harbour Labs"]); take(store.byWords(""), "byWords")
        take(store.filterShowing("Indexer connectors"), "filterShowing", ["Indexer connectors"])
        take(store.filterShowing(""), "filterShowing")
        take(store.rowName("Subtitle Finder", store.installedWords), "rowName", ["Subtitle Finder"])
        take(store.installFor("Subtitle Finder"), "installFor", ["Subtitle Finder"])
        take(store.seeStepsFor("Subtitle Finder"), "seeStepsFor", ["Subtitle Finder"])
        var kinds = ["notSetUp", "notConnected", "connecting", "retrying", "couldNotConnect", "searching", "searchFailed", "x"]
        var minutes = [-1, 1, 5, null]
        for (var k = 0; k < kinds.length; ++k) {
            for (var m = 0; m < minutes.length; ++m) {
                take(store.status(kinds[k], { minutes: minutes[m], why: store.searchFailed(failed("Connection refused")) }), "status")
            }
        }
        for (var t = 0; t < store.tagLabels.length; ++t) {
            take(store.nothingFound("subtitles", store.tagLabels[t]), "nothingFound", ["subtitles"])
            take(store.nothingFound("", store.tagLabels[t]), "nothingFound")
        }
        // Every sentence the store's words know, the refusals, and some they do not.
        var messages = keysOf(store.storeSentences).concat(keysOf(store.settingsSentences), keysOf(store.noticeKinds), [
            "No answer in time.", "current server owner authorization is required",
            "marketplace owner setup is ambiguous; trusted local setup is required", "principal lacks the required capability",
            "Connection refused", "something broke", "invalid signed direct reference", "invalid marketplace preferences or disclosure version",
            "marketplace settings are unavailable", "Downloader profile is required.", "Downloader profile response was not an object.",
            "Installation targets were not supported. Refresh before choosing a target.",
            "Installation status was not confirmed. The server operation may still be running.", ""])
        for (var s = 0; s < messages.length; ++s) {
            var msg = messages[s]
            var served = [msg, msg.replace(/[.\s]+$/, "")]
            take(store.storeReason(msg), "storeReason", served)
            take(store.readReason(msg), "readReason", served)
            take(store.readReason(failed(msg)), "readReason", served)
            take(store.searchFailed(failed(msg)), "searchFailed", served)
            take(store.fileFailed(failed(msg)), "fileFailed", served)
            take(store.storeFailure(msg), "storeFailure", served)
            take(store.installNotice(msg), "installNotice", served)
        }
        take(store.filePreviewTitle({ name: "Subtitle Finder", version: "2.3.1" }), "filePreviewTitle", ["Subtitle Finder"])
        // About this add-on.
        var rows = [
            { source: "store", id: "elx:harbour-labs/subtitles", name: "Subtitle Finder", publisher: "Harbour Labs", version: "2.3.1",
              description: "Finds subtitles.", tags: ["movies", "tv", "anime", "live"], supporters: 4096, capped: true, score: 4,
              state: "install", canInstall: true, dimmed: false },
            { source: "store", id: "elx:harbour-labs/subtitles", name: "Subtitle Finder", publisher: "Harbour Labs", version: "2.3.1",
              description: "Finds subtitles.", tags: [], supporters: 1, capped: false, score: null, state: "install", canInstall: false, dimmed: true },
            { source: "store", id: "elx:harbour-labs/subtitles", name: "Subtitle Finder", publisher: "", version: "", description: "",
              state: "waiting", canInstall: false },
            { source: "list", id: "standin.registry.trailers", name: "Trailers", version: "1.4.0", trust: "community", isSet: false,
              state: "install", canInstall: true },
            { source: "list", id: "standin.sets.media_kit", name: "Media kit", version: "", trust: "first_party", isSet: true,
              state: "installing", canInstall: false },
            { source: "list", id: "standin.sets.media_kit", name: "Media kit", version: "", trust: "first_party", isSet: true,
              state: "setUp", canInstall: false },
            { source: "elixir", id: "elixir.modules.nzbget", name: "Usenet downloader", version: "1.0.0", isSet: false,
              state: "install", canInstall: true }
        ]
        for (var r = 0; r < rows.length; ++r) {
            take(store.about(rows[r]), "about", [rows[r].name, rows[r].publisher || "~", rows[r].description || "~", rows[r].id])
        }
        take(store.about(null), "about")
        take(store.nameFromId("elixir.connectors.prowlarr_public_indexers"), "nameFromId")
        take(store.nameFromId("standin.registry.trailers"), "nameFromId")
        take(store.listLine({ id: "standin.registry.trailers", version: "1.4.0" }), "listLine")
        take(store.listLine({ id: "x", isSet: true }), "listLine")
        // Installing: the steps, every phase, every permission, every stage, every line.
        for (var n = 0; n <= 5; ++n) {
            var marks = ["todo", "done", "busy", "wait", "fail", "x"]
            for (var mk = 0; mk < marks.length; ++mk) {
                take(store.stepSpoken(n, marks[mk]), "stepSpoken")
            }
            take(store.failWordsOf(n), "failWordsOf")
            take(store.turnedDown(n), "turnedDown")
        }
        var phases = keysOf(store.phaseSentences).concat(["preparing", "awaiting_approval", "cancelled", "stopped", "recovery_required", "odd_phase"])
        var preparations = keysOf(store.preparationSentences).concat(["cancelled", "failed", "cleanup_failed", "warming_caches", ""])
        var permissions = keysOf(store.permissionTable).concat(["telepathy.read"])
        var full = { scope: { runtime_profile: "source-js-v1", permissions: permissions, secret_keys: ["subtitle_service_key"],
                              runtime: { memory_bytes: 536870912, cpu_millicores: 250, state_bytes: 1048576,
                                         temporary_mounts: [{ path: "/tmp", bytes: 1048576 }] } },
                     stack: [{ member: "sonarr", name: "Sonarr", image: "ghcr.io/example/sonarr@sha256:0123456789abcdef", folders: ["{downloads}", "{media}/tv", "{config}"], web_port: 8989 },
                             { member: "helper", name: "Helper", image: "docker.io/library/helper", folders: [], web_port: null }] }
        var detailServed = ["telepathy.read", "warming_caches", "odd_phase", "Sonarr", "Helper", "ghcr.io/example/sonarr", "docker.io/library/helper", "2.3.1"]
        for (var p = 0; p < phases.length; ++p) {
            for (var q = 0; q < preparations.length; ++q) {
                var view = { phase: phases[p], preparation: preparations[q] === "" ? null : { phase: preparations[q] },
                             available_actions: [], initial_request: q % 2 === 0 ? { direct_reference: { x: 1 } } : {}, review: full }
                take(store.phaseWords(view), "phaseWords", detailServed)
                take(store.detailsOf(view, { version: "2.3.1", previewId: "" }), "detailsOf", detailServed)
            }
        }
        for (var pw = 0; pw < permissions.length; ++pw) {
            take(store.permissionWords(permissions[pw]), "permissionWords")
            for (var step = 1; step <= 4; ++step) {
                var installKinds = ["store", "direct", "list", "listSet"]
                for (var ik = 0; ik < installKinds.length; ++ik) {
                    take(store.doneLineOf(step, { kind: installKinds[ik], abilities: [store.permissionWords(permissions[pw])],
                                                  keysAsked: pw % 3, keysTyped: pw % 2 }), "doneLineOf")
                }
            }
        }
        take(store.keyLabel("subtitle_service_key"), "keyLabel")
        take(store.detailsLine("2.3.1"), "detailsLine"); take(store.detailsLine(""), "detailsLine")
        take(store.keysLine("Subtitle Finder", 0), "keysLine", ["Subtitle Finder"])
        take(store.keysLine("Subtitle Finder", 1), "keysLine", ["Subtitle Finder"])
        take(store.keysLine("Subtitle Finder", 3), "keysLine", ["Subtitle Finder"])
        take(store.setSettingUp("Media kit"), "setSettingUp", ["Media kit"])
        take(store.setByItself("Media kit"), "setByItself", ["Media kit"])
        var stages = keysOf(store.stageTable).concat(["tune_antenna"])
        for (var st = 0; st < stages.length; ++st) {
            take(store.stageWords(stages[st]), "stageWords")
            take(store.stageLine(st + 1, stages.length, stages[st]), "stageLine")
            take(store.setStopped(stages[st]), "setStopped")
        }
        take(store.stageLine(0, 0, ""), "stageLine")
        take(store.blockedReason("missing_required_secrets"), "blockedReason")
        take(store.blockedReason("port_taken"), "blockedReason")
        take(store.planCount(1, 1), "planCount"); take(store.planCount(12, 8), "planCount")
        take(store.planNeedKey("NZBGeek"), "planNeedKey", ["NZBGeek"])
        take(store.installedTitle("Subtitle Finder"), "installedTitle", ["Subtitle Finder"])
        take(store.setUpTitle("Subtitle Finder"), "setUpTitle", ["Subtitle Finder"])
        take(store.inPlaceOf("Subtitles"), "inPlaceOf", ["Subtitles"])
        take(store.copyWords("Subtitles", "3f9a1c2e-77aa", true), "copyWords", ["Subtitles", "3f9a1c2e"])
        take(store.copyWords("Subtitles", "3f9a1c2e-77aa", false), "copyWords", ["Subtitles"])
        take(store.copyWords("", "3f9a1c2e-77aa", true), "copyWords", ["3f9a1c2e"])
        take(store.setUpFor("Media kit"), "setUpFor", ["Media kit"])
        take(store.rowName("Media kit", store.notSetUpRowWords), "rowName", ["Media kit"])
        var states = ["opening", "readying", "starting", "working", "stopping", "setRun", "waiting", "choosing", "failed",
                      "installed", "stopped", "ended", "notReady", "lost", "refused", "unavailable", "idle"]
        for (var ls = 0; ls < states.length; ++ls) {
            take(store.lineOf({ unfinished: true, endUnseen: false, state: states[ls], name: "Subtitle Finder" }), "lineOf", ["Subtitle Finder"])
            take(store.lineOf({ unfinished: false, endUnseen: true, state: states[ls], name: "Subtitle Finder" }), "lineOf", ["Subtitle Finder"])
            take(store.lineOf({ unfinished: true, endUnseen: false, state: states[ls], name: "Subtitle Finder", setUpOnly: true }),
                 "lineOf", ["Subtitle Finder"])
            take(store.lineOf({ unfinished: false, endUnseen: true, state: states[ls], name: "Subtitle Finder", setUpOnly: true }),
                 "lineOf", ["Subtitle Finder"])
            take(store.lineOf({ unfinished: true, endUnseen: false, state: states[ls], name: "Subtitle Finder", setFailed: true }),
                 "lineOf", ["Subtitle Finder"])
            take(store.lineOf({ unfinished: true, endUnseen: false, state: states[ls], name: "Subtitle Finder", mayStillGo: true }),
                 "lineOf", ["Subtitle Finder"])
            take(store.lineOf({ unfinished: true, endUnseen: false, state: states[ls], name: "Subtitle Finder", mayStillGo: true,
                                setUpOnly: true }), "lineOf", ["Subtitle Finder"])
        }
        var refusals = ["owner", "setUp", "set-up", "x"]
        for (var rf = 0; rf < refusals.length; ++rf) {
            take(store.refusedWords(refusals[rf]), "refusedWords", ["marketplace-owner-setup"])
        }
        // Settings and the first start.
        var runnings = ["running", "starting", "applying", "waiting_for_protection", "not_connected", "stopping", "stopped", "failed", "unknown"]
        var catalogs = ["refreshing", "waiting", "paused", "not_started", "unavailable", "unsupported", "odd"]
        for (var rn = 0; rn < runnings.length; ++rn) {
            var startups = [null, { configured: true, retry_owner_present: true, retry_after_seconds: 90 },
                            { configured: true, retry_owner_present: true, retry_after_seconds: null },
                            { configured: true, retry_owner_present: false, retry_after_seconds: null }]
            for (var su = 0; su < startups.length; ++su) {
                take(store.connectionWords({ fresh: true, configured: true, running: runnings[rn], startup: startups[su], revision: su }), "connectionWords")
            }
            take(store.connectionWords({ fresh: false, configured: true, running: runnings[rn], startup: null, revision: 1 }), "connectionWords")
            take(store.connectionWords({ fresh: true, configured: false, running: runnings[rn], startup: null, revision: 1 }), "connectionWords")
            take(store.vpnStatus({ vpnOn: rn % 2 === 0, vpnAgreed: rn % 3 === 0, running: runnings[rn], fresh: rn !== 8 }), "vpnStatus")
            var runtime = { participation: { applied_roles: { consumer: true, catalog: rn % 2 === 0, routing: false },
                                             package_sharing_active: rn % 3 === 0,
                                             catalog: { phase: catalogs[rn % catalogs.length], observed_seconds: rn * 5, last_peer_page_seconds: rn } } }
            take(store.helpStatus({ contribution: "auto", applied: true, runtime: runtime, fresh: true }), "helpStatus")
            take(store.detailsRows({ runtime: runtime, applied: rn % 2 === 0, fresh: true }), "detailsRows")
        }
        take(store.detailsRows({ runtime: { participation: null }, applied: false, fresh: true }), "detailsRows")
        take(store.detailsRows({ runtime: null, applied: false, fresh: false }), "detailsRows")
        var agreement = "The server's own agreement about the extension marketplace."
        var uses = ["vpn", "help", "paid", "x"]
        for (var u = 0; u < uses.length; ++u) {
            take(store.termsSheet(uses[u], agreement), "termsSheet", [agreement])
        }
        verify(store.kindsWords(["movies", "tv", "anime", "live"]) !== "")
        take(store.kindsWords(["movies", "tv", "anime", "live"]), "kindsWords")
        take(store.supportWords(1, false), "supportWords"); take(store.supportWords(4096, true), "supportWords")
        take(store.scoreWords(4), "scoreWords")
        take(store.tryAgainWithin(1), "tryAgainWithin"); take(store.tryAgainWithin(-1), "tryAgainWithin")
    }

    // Every string the file can give, worked out from many inputs; the server's own words that it
    // passes through as sent (and the command's name) are taken out before the check.
    function test_no_forbidden_word_in_the_apps_own_words() {
        var all = []
        function take(value, where, served) {
            if (value === null || value === undefined) {
                return
            }
            if (typeof value === "string") {
                all.push([value, where, served || []])
                return
            }
            if (typeof value === "object") {
                for (var key in value) {
                    // the page's own action, handed back as data for the page to run, not words
                    if (key === "surfaceAction") {
                        continue
                    }
                    take(value[key], where + "." + key, served)
                }
            }
        }
        // every string property, and the questions
        for (var name in text) {
            var v = text[name]
            if (typeof v === "string" || (v !== null && typeof v === "object" && name !== "parent")) {
                take(v, name)
            }
        }
        // statusOf and sentenceOf over every table row, with sentences of the server's
        var statusRows = test_every_status_code_data()
        var sentenceRows = test_every_known_sentence_data()
        for (var s = 0; s < statusRows.length; ++s) {
            var d = statusRows[s]
            for (var w = 0; w < sentenceRows.length; ++w) {
                var it = item({ statusCode: d.code, severity: d.severity, label: d.label || "Ready",
                                extensionId: d.id || "elixir.modules.x", kind: d.kind || "module",
                                enabled: d.enabled !== false, description: sentenceRows[w].said,
                                primaryAction: d.primaryAction || "open", primaryActionLabel: d.primaryActionLabel || "Open" })
                var served = [sentenceRows[w].said, d.label || "Ready", d.primaryActionLabel || "Open"]
                var parts = String(sentenceRows[w].said).split(": ")
                served = served.concat(parts)
                take(text.statusOf(it, ctx(d.removing, d.live, d.previous)), "statusOf", served)
                take(text.sentenceOf(it), "sentenceOf", served)
                take(text.whatsWrongOf(it, surface([{ id: "a", label: d.primaryActionLabel || "Open" }]), false), "whatsWrongOf", served)
                take(text.whatsWrongOf(it, null, d.removing === true), "whatsWrongOf", served)
            }
        }
        // a press's failure over every kind and every message
        var pressRows = test_press_failures_join_the_reason_data()
        var kinds = ["start", "turnOn", "turnOnCopy", "turnOff", "retry", "remove", "reset", "other"]
        for (var p = 0; p < pressRows.length; ++p) {
            for (var k = 0; k < kinds.length; ++k) {
                var msg = pressRows[p].message
                take(text.pressFailed(kinds[k], failed(msg)), "pressFailed", [msg, msg.replace(/[.\s]+$/, "")])
            }
        }
        take(text.resetFailed(failed("Operation canceled")), "resetFailed")
        // the summary over many counts
        var sumRows = test_summary_words_data()
        for (var r = 0; r < sumRows.length; ++r) {
            take(text.summary(counts(sumRows[r].counts), true, true), "summary")
            take(text.summary(counts(sumRows[r].counts), false, false), "summary")
        }
        take(text.outOfDate("Connection refused"), "outOfDate")
        take(text.outOfDate("Bad"), "outOfDate")
        take(text.checkFailed("Connection refused"), "checkFailed")
        // the engine
        var bannerRows = test_engine_banner_words_data()
        var follows = test_engine_sheet_follow_lines_data()
        for (var b = 0; b < bannerRows.length; ++b) {
            for (var f = 0; f < follows.length; ++f) {
                take(text.engine(bannerRows[b].block, follows[f].follow), "engine")
            }
        }
        for (var f2 = 0; f2 < follows.length; ++f2) {
            var engineServed = [degraded.description, "Low disk space", "Radarr", "Docker is still down"]
            take(text.engineSheet(degraded, follows[f2].follow), "engineSheet", engineServed)
            take(text.engineSheet({ state: "healthy", hostWarning: "Low disk space", quarantinedInstances: [{ extensionName: "Radarr" }] },
                                  follows[f2].follow), "engineSheet", engineServed)
        }
        // panels and questions
        var panels = ["notOwner", "ownerNotTold", "onlyBuiltIns", "x"]
        for (var n = 0; n < panels.length; ++n) {
            take(text.panel(panels[n]), "panel", ["marketplace-owner-setup"])
        }
        take(text.removeQuestion("Arr Stack", "elx:a/b"), "removeQuestion", ["Arr Stack"])
        take(text.removeQuestion("Subtitles", "community.subtitles"), "removeQuestion", ["Subtitles"])
        take(text.moreFor("Debrid"), "moreFor"); take(text.actionName("Start", "Debrid"), "actionName")
        take(text.cardName("Debrid", "Ready"), "cardName")
        // one add-on's page
        var labels = test_label_words_data()
        for (var l = 0; l < labels.length; ++l) {
            take(text.labelWords(labels[l].label), "labelWords", [labels[l].label])
        }
        var extras = test_extra_status_of_data()
        for (var e = 0; e < extras.length; ++e) {
            take(text.extraStatusOf({ severity: extras[e].severity, label: extras[e].label }), "extraStatusOf", [extras[e].label])
            take(text.extraButton({ action: "activate", actionLabel: extras[e].label }), "extraButton", [extras[e].label])
        }
        var keyRows = test_key_name_data()
        for (var kn = 0; kn < keyRows.length; ++kn) {
            take(text.keyName(keyRows[kn].key, keyRows[kn].from), "keyName", ["Real-Debrid key"])
        }
        var sheets = test_key_sheet_words_data()
        for (var ks = 0; ks < sheets.length; ++ks) {
            take(text.keySheet(sheets[ks].use, sheets[ks].info), "keySheet",
                 [sheets[ks].info.description || "~", sheets[ks].info.label || "~", sheets[ks].info.name || "~"])
        }
        take(text.keySheet("other", {}), "keySheet")
        take(text.keyFailed(failed("secret already exists")), "keyFailed")
        take(text.keySavedNotOn(failed("Connection refused")), "keySavedNotOn")
        take(text.keyRemoveQuestion("Key for NZBGeek", "NZBGeek", "Arr Stack"), "keyRemoveQuestion", ["NZBGeek", "Arr Stack"])
        take(text.keyRemoveQuestion("Subtitle service key", "", "Subtitles"), "keyRemoveQuestion", ["Subtitles"])
        take(text.addedWords("2026-11-30T12:00:00Z", new Date(2026, 10, 30)), "addedWords")
        var values = test_value_words_data()
        for (var vw = 0; vw < values.length; ++vw) {
            take(text.valueWords(values[vw].value, values[vw].options), "valueWords", ["Balanced", "Movies", "Shows", "nzb.example", "3 days"])
        }
        take(text.cameFrom("elx:a/b"), "cameFrom"); take(text.cameFrom("elixir.modules.x"), "cameFrom")
        take(text.cameFrom("community.x"), "cameFrom")
        take(text.kindWords("module"), "kindWords"); take(text.kindWords("connector"), "kindWords")
        take(text.kindWords("blueprint"), "kindWords")
        take(text.trustLabel, "trustLabel"); take(text.trustWords("verified"), "trustWords"); take(text.trustWords("untrusted"), "trustWords")
        take(text.emptyWords("queue"), "emptyWords"); take(text.emptyWords("servers"), "emptyWords"); take(text.emptyWords("x"), "emptyWords")
        take(text.secretValueWords("saved"), "secretValueWords"); take(text.secretValueWords(null), "secretValueWords")
        take(text.secretButton("saved"), "secretButton"); take(text.secretButton(null), "secretButton")
        take(text.partsTitle("Arr Stack"), "partsTitle", ["Arr Stack"])
        take(text.usesWords(["Torrent downloader"]), "usesWords", ["Torrent downloader"])
        take(text.versionWords("1.0"), "versionWords")
        take(text.enterWords("Host"), "enterWords", ["Host"])
        take(text.accountButton(true), "accountButton"); take(text.accountButton(false), "accountButton")
        take(text.actionFailWords("Test connection"), "actionFailWords", ["Test connection"])
        take(text.actionDoneWords(""), "actionDoneWords")
        take(text.statusOf(null, ctx()), "statusOf")
        take(text.statusOf(item({}), { turning: "turnOff" }), "statusOf")
        take(text.statusOf(item({ enabled: false }), { turning: "turnOn" }), "statusOf")
        take(text.cameFrom("stack.x.y", [], "elx:a/b", "Arr Stack"), "cameFrom", ["Arr Stack"])
        take(text.cameFrom("community.x", [], "community.set", ""), "cameFrom")
        var offPart = item({ extensionId: "stack.x.y", bundleId: "elx:a/b", enabled: false, severity: "disabled",
                             statusCode: "disabled", primaryAction: "enable" })
        take(text.whatsWrongOf(offPart, null, false, "Arr Stack"), "whatsWrongOf", ["Arr Stack"])
        take(text.whatsWrongOf(offPart, null, false), "whatsWrongOf")
        var connectRows = test_connect_wait_words_data()
        for (var cw = 0; cw < connectRows.length; ++cw) {
            take(text.connectWaitEnded(connectRows[cw].message), "connectWaitEnded", ["something broke"])
        }
        var checkRows = test_check_failed_words_data()
        for (var cf = 0; cf < checkRows.length; ++cf) {
            take(text.checkFailed(checkRows[cf].message), "checkFailed", ["something broke"])
        }
        take(text.keyFailExplainer()(failed("Connection refused")), "keyFailExplainer")
        take(text.chooseWords("Quality"), "chooseWords", ["Quality"])
        take(text.sessionExpiredWords, "sessionExpiredWords")
        takeStoreWords(take)

        verify(all.length > 2000, "only " + all.length + " strings")
        for (var a = 0; a < all.length; ++a) {
            var said = all[a][0]
            var cut = all[a][2]
            for (var c = 0; c < cut.length; ++c) {
                if (cut[c] !== "") {
                    said = said.split(cut[c]).join("")
                }
            }
            verify(!forbiddenWords().test(said), all[a][1] + " gives: " + all[a][0])
        }
    }

    // The part has no state: the same question always gives the same answer.
    function test_it_keeps_nothing() {
        var it = item({ severity: "attention", statusCode: "missing_instance", primaryAction: "finish_setup", primaryActionLabel: "Start" })
        var one = text.statusOf(it, ctx())
        text.statusOf(item({}), ctx(true))
        var two = text.statusOf(it, ctx())
        compare(JSON.stringify(one), JSON.stringify(two))
    }
}
