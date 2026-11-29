import QtQuick

// A stand-in for serverDiscovery in the tests of the Welcome page, with its two lists, written
// from src/backend/ServerDiscovery.cpp and .h and ServerListModel.cpp and .h. The session
// gives it the online account's address and token and how to reach the server (main.cpp).
//
// What it imitates, by the C++ function each part follows:
//   - mdnsModel and registryModel (CONSTANT): two lists read by count and get(i). get(i) gives a
//     fresh map at each call (ServerListModel::get): key, serverId, name, source, status,
//     lastSeenAt, lanAddresses (a list that fails Array.isArray), wanEndpoint, overlayEndpoint,
//     lanReachable, wanReachable, selectedEndpoint, selectedNetwork, selectedReachable,
//     selectedDetail; a write into it is lost; get() past the end gives an empty map.
//   - selected* (selectEndpoint): "lan" takes the first home address, else the internet one;
//     "wan" the other way round; "auto" an address that answered, home first, else home, else
//     internet. Only the first home address is ever checked or chosen. selectedDetail is ""
//     until that address was checked.
//   - The lists' signals, in the C++'s order: a list replaced whole (setEntries) and an emptied
//     list (clear, only when it had rows) tell modelAboutToBeReset, modelReset, then
//     countChanged (also when the count is the same); a new row rowsAboutToBeInserted,
//     rowsInserted, countChanged; a row found again (upsertEntry) dataChanged, its checks
//     forgotten; a check's answer (updateHealth) dataChanged; preferredNetworkType told and then
//     dataChanged over every row.
//   - refreshMdns: the home list emptied, the browse stopped (browsing false, told) and started
//     again (browsing true, told), statusMessage "mDNS browsing started.". The browse never
//     ends by itself. Without the system's service (bonjour false): only the message
//     "mDNS discovery requires a Bonjour/Avahi DNS-SD runtime.".
//   - A server found at home (onResolve): a row "mdns:<name>|_elixir-media._tcp.|local.",
//     source "mdns", status "discovered", one home address "<host>:<port>", checked at once.
//   - refreshRegistry: with no online account address, "Registry base URL is not set.";
//     otherwise a request out; its answer replaces the online list whole, says
//     "Found N registry server(s)." and checks every row of both lists; a failure says
//     "Registry fetch failed: <the body, or Qt's words>" and keeps the old rows.
//   - probeAll: a check of the first home address and of the internet address of every row,
//     home list first; it does not forget the old results first. A check that a row no longer
//     in a list answers changes nothing. A check's answer reaches both lists.
//   - statusMessage tells of a change only when the text differs: the same failure twice is one
//     signal. registryBaseUrl is tidied (http:// put in front, slashes at the end dropped).
//     preferredNetworkType "" reads "auto". These three and authToken are set by the session;
//     a page's write to them fails here.
//
// For the tests:
//   found(name, host, port)            a server found at home (its check goes out at once)
//   lost(name)                         it is gone from the home network
//   registryArrives(list)              the online account's answer, in the server's shape:
//                                      [{ server_id, device_name, status, last_seen_at,
//                                         lan_addresses: [...], wan_direct_endpoint, overlay_endpoint }]
//   registryFails(body, error)         its failure: the body, else Qt's words
//   probesOut()                        [{ key, endpointType, endpoint }] checks not yet answered
//   probeAnswers(key, endpointType, reachable, detail)   one check's answer ("OK", "HTTP 404",
//                                      "Connection refused"); endpointType "lan" or "wan"
//   probeTimesOut(key, endpointType)   its 1.5 seconds ran out: "Timeout"
//   answerProbes(reachable)            every check out answered the same way
//   setHealth(list, key, endpointType, reachable, detail)  a row's check result put by hand
//   bonjour                            false: this computer cannot look at home
//   calls / called(name)               every call made, in order
//   journal                            when a test gives one array to all four, every call goes there too
//
// Where it still differs from the real one, and so proves nothing:
//   - The lists are not models a view can show; read them as the C++'s are read by a store,
//     by count and get(i). The signals' indexes are { row } maps, not model indexes.
//   - get(i) is the only way in; the real list also hands a delegate each role.
QtObject {
    id: root

    property var journal: null
    property bool bonjour: true

    readonly property QtObject mdnsModel: homeList
    readonly property QtObject registryModel: accountList
    readonly property string registryBaseUrl: priv.registryBaseUrl
    readonly property string authToken: priv.authToken
    readonly property string preferredNetworkType: priv.preferred
    readonly property string statusMessage: priv.status
    readonly property bool browsing: priv.browsing

    property var calls: []

    property QtObject priv: QtObject {
        property string registryBaseUrl: ""
        property string authToken: ""
        property string preferred: "auto"
        property string status: ""
        property bool browsing: false
        property int registryOut: 0
        property var probes: []
    }

    component ServerList: QtObject {
        id: list
        property int count: 0
        property string preferredNetworkType: "auto"
        property var entries: []
        signal dataChanged(var topLeft, var bottomRight, var roles)
        signal modelAboutToBeReset()
        signal modelReset()
        signal rowsAboutToBeInserted(var parent, int first, int last)
        signal rowsInserted(var parent, int first, int last)
        signal rowsAboutToBeRemoved(var parent, int first, int last)
        signal rowsRemoved(var parent, int first, int last)

        function get(index) {
            if (index < 0 || index >= entries.length) {
                return root.foreign({})
            }
            var entry = entries[index]
            var chosen = select(entry)
            return root.foreign({
                key: entry.key, serverId: entry.serverId, name: entry.name, source: entry.source, status: entry.status,
                lastSeenAt: entry.lastSeenAt, lanAddresses: entry.lanAddresses, wanEndpoint: entry.wanEndpoint,
                overlayEndpoint: entry.overlayEndpoint, lanReachable: entry.lanReachable, wanReachable: entry.wanReachable,
                selectedEndpoint: chosen.endpoint, selectedNetwork: chosen.network,
                selectedReachable: chosen.reachable, selectedDetail: chosen.detail
            })
        }
        function select(entry) {
            var lan = entry.lanAddresses.length > 0 ? entry.lanAddresses[0] : ""
            var wan = entry.wanEndpoint
            var preferred = preferredNetworkType.toLowerCase()
            var asLan = { endpoint: lan, network: "lan", reachable: entry.lanReachable, detail: entry.lanDetail }
            var asWan = { endpoint: wan, network: "wan", reachable: entry.wanReachable, detail: entry.wanDetail }
            if (preferred === "lan") {
                if (lan !== "") return asLan
                if (wan !== "") return asWan
            } else if (preferred === "wan") {
                if (wan !== "") return asWan
                if (lan !== "") return asLan
            } else {
                if (lan !== "" && entry.lanReachable) return asLan
                if (wan !== "" && entry.wanReachable) return asWan
                if (lan !== "") return asLan
                if (wan !== "") return asWan
            }
            return { endpoint: "", network: "", reachable: false, detail: "" }
        }
        function indexOf(key) {
            for (var i = 0; i < entries.length; ++i) {
                if (entries[i].key === key) {
                    return i
                }
            }
            return -1
        }
        function told(length) {
            if (count !== length) {
                count = length
            } else {
                countChanged()
            }
        }
        function setEntries(all) {
            modelAboutToBeReset()
            entries = all
            modelReset()
            told(all.length)
        }
        function upsert(entry) {
            var at = indexOf(entry.key)
            if (at >= 0) {
                var some = entries.slice()
                some[at] = entry
                entries = some
                dataChanged({ row: at }, { row: at }, [])
                return
            }
            var row = entries.length
            rowsAboutToBeInserted(null, row, row)
            entries = entries.concat([entry])
            rowsInserted(null, row, row)
            told(entries.length)
        }
        function remove(key) {
            var at = indexOf(key)
            if (at < 0) {
                return
            }
            rowsAboutToBeRemoved(null, at, at)
            var some = entries.slice()
            some.splice(at, 1)
            entries = some
            rowsRemoved(null, at, at)
            told(entries.length)
        }
        function clear() {
            if (entries.length === 0) {
                return
            }
            modelAboutToBeReset()
            entries = []
            modelReset()
            told(0)
        }
        function updateHealth(key, endpointType, reachable, detail) {
            var at = indexOf(key)
            if (at < 0) {
                return false
            }
            var some = entries.slice()
            var entry = root.copy(some[at])
            if (endpointType === "wan") {
                entry.wanReachable = reachable
                entry.wanDetail = detail
            } else {
                entry.lanReachable = reachable
                entry.lanDetail = detail
            }
            some[at] = entry
            entries = some
            dataChanged({ row: at }, { row: at }, ["lanReachable", "wanReachable", "selectedEndpoint", "selectedNetwork",
                                                   "selectedReachable", "selectedDetail"])
            return true
        }
        function setPreferred(value) {
            if (preferredNetworkType === value) {
                return
            }
            preferredNetworkType = value
            if (entries.length > 0) {
                dataChanged({ row: 0 }, { row: entries.length - 1 }, ["selectedEndpoint", "selectedNetwork",
                                                                      "selectedReachable", "selectedDetail"])
            }
        }
    }
    property ServerList homeList: ServerList {}
    property ServerList accountList: ServerList {}

    // ---- what the session sets (main.cpp) ----
    function setRegistryBaseUrl(value) { priv.registryBaseUrl = tidyEndpoint(value) }
    function setAuthToken(value) { priv.authToken = String(value) }
    function setPreferredNetworkType(value) {
        var normalized = String(value || "").trim() === "" ? "auto" : String(value).trim()
        if (priv.preferred === normalized) {
            return
        }
        priv.preferred = normalized
        homeList.setPreferred(normalized)
        accountList.setPreferred(normalized)
    }

    // ---- the calls ----
    function refreshMdns() {
        note("refreshMdns", [])
        if (!bonjour) {
            priv.status = "mDNS discovery requires a Bonjour/Avahi DNS-SD runtime."
            return
        }
        homeList.clear()
        priv.browsing = false
        priv.browsing = true
        priv.status = "mDNS browsing started."
    }
    function refreshRegistry() {
        note("refreshRegistry", [])
        if (priv.registryBaseUrl.trim() === "") {
            priv.status = "Registry base URL is not set."
            return
        }
        priv.registryOut += 1
    }
    function probeAll() {
        note("probeAll", [])
        homeList.entries.forEach(probeEntry)
        accountList.entries.forEach(probeEntry)
    }
    function probeEntry(entry) {
        if (entry.lanAddresses.length > 0) {
            probe(entry.key, "lan", entry.lanAddresses[0])
        }
        if (entry.wanEndpoint !== "") {
            probe(entry.key, "wan", entry.wanEndpoint)
        }
    }
    function probe(key, endpointType, endpoint) {
        var tidy = tidyEndpoint(endpoint)
        if (tidy === "") {
            return
        }
        priv.probes = priv.probes.concat([{ key: key, endpointType: endpointType, endpoint: tidy }])
    }

    // ---- for the tests ----
    function found(name, host, port) {
        var entry = blank()
        entry.key = "mdns:" + name + "|_elixir-media._tcp.|local."
        entry.name = name
        entry.source = "mdns"
        entry.status = "discovered"
        entry.lanAddresses = [String(host).replace(/\.$/, "") + ":" + (port === undefined ? 44301 : port)]
        homeList.upsert(entry)
        probeEntry(entry)
        return entry.key
    }
    function lost(name) { homeList.remove("mdns:" + name + "|_elixir-media._tcp.|local.") }
    function registryArrives(list) {
        if (priv.registryOut <= 0) {
            return false
        }
        priv.registryOut -= 1
        var all = []
        for (var i = 0; i < list.length; ++i) {
            var item = list[i]
            var entry = blank()
            entry.serverId = String(item.server_id || "")
            entry.name = String(item.device_name || "")
            entry.status = String(item.status || "")
            entry.lastSeenAt = String(item.last_seen_at || "")
            entry.wanEndpoint = String(item.wan_direct_endpoint || "")
            entry.overlayEndpoint = String(item.overlay_endpoint || "")
            entry.source = "registry"
            entry.key = "registry:" + (entry.serverId !== "" ? entry.serverId : entry.name)
            entry.lanAddresses = (item.lan_addresses || []).map(String)
            all.push(entry)
        }
        accountList.setEntries(all)
        priv.status = "Found " + all.length + " registry server(s)."
        probeAll()
        return true
    }
    function registryFails(body, error) {
        if (priv.registryOut <= 0) {
            return false
        }
        priv.registryOut -= 1
        priv.status = "Registry fetch failed: " + (body ? String(body) : String(error || "Connection refused"))
        return true
    }
    function probesOut() { return copy(priv.probes) }
    function probeAnswers(key, endpointType, reachable, detail) {
        for (var i = 0; i < priv.probes.length; ++i) {
            var one = priv.probes[i]
            if (one.key === key && one.endpointType === endpointType) {
                var left = priv.probes.slice()
                left.splice(i, 1)
                priv.probes = left
                var words = detail !== undefined ? String(detail) : (reachable ? "OK" : "Connection refused")
                homeList.updateHealth(key, endpointType, reachable === true, words)
                accountList.updateHealth(key, endpointType, reachable === true, words)
                return true
            }
        }
        return false
    }
    function probeTimesOut(key, endpointType) { return probeAnswers(key, endpointType, false, "Timeout") }
    function answerProbes(reachable) {
        var all = priv.probes.slice()
        all.forEach(function(one) { root.probeAnswers(one.key, one.endpointType, reachable) })
        return all.length
    }
    function setHealth(list, key, endpointType, reachable, detail) { return list.updateHealth(key, endpointType, reachable, detail) }
    function rowsOf(list) { return copy(list.entries) }
    function registryWaiting() { return priv.registryOut }

    function blank() {
        return { key: "", serverId: "", name: "", source: "", status: "", lastSeenAt: "", lanAddresses: [],
                 wanEndpoint: "", overlayEndpoint: "", lanReachable: false, wanReachable: false, lanDetail: "", wanDetail: "" }
    }
    function tidyEndpoint(value) {
        var text = String(value === undefined || value === null ? "" : value).trim()
        if (text === "") {
            return ""
        }
        if (text.indexOf("http://") !== 0 && text.indexOf("https://") !== 0) {
            text = "http://" + text
        }
        return text.replace(/\/+$/, "")
    }
    function note(name, args) {
        calls = calls.concat([{ name: name, args: args }])
        if (journal) {
            journal.push({ who: "serverDiscovery", name: name, args: args })
        }
    }
    function called(name) { return calls.filter(function(one) { return one.name === name }).length }
    function copy(value) { return value === undefined ? undefined : JSON.parse(JSON.stringify(value)) }
    // As the C++ hands them out: lists fail Array.isArray, each read is fresh, writes are lost.
    function foreign(value) {
        if (value === null || value === undefined || typeof value !== "object") {
            return value
        }
        var kept = copy(value)
        return view(function() { return kept }, [])
    }
    function view(source, path) {
        var now = reach(source, path)
        var out
        if (now instanceof Array) {
            out = Object.create(Array.prototype)
            for (var i = 0; i < now.length; ++i) {
                lend(out, source, path, String(i))
            }
            Object.defineProperty(out, "length", { enumerable: false, get: function() {
                var list = root.reach(source, path)
                return list instanceof Array ? list.length : undefined
            } })
            Object.defineProperty(out, "toJSON", { enumerable: false, value: function() { return root.copy(root.reach(source, path)) } })
            Object.defineProperty(out, Symbol.isConcatSpreadable, { value: true })
        } else {
            out = ({})
            for (var key in now) {
                lend(out, source, path, key)
            }
        }
        return Object.preventExtensions(out)
    }
    function lend(to, source, path, name) {
        var where = path.concat([name])
        Object.defineProperty(to, name, { enumerable: true, configurable: false, get: function() {
            var value = root.reach(source, where)
            return value !== null && typeof value === "object" ? root.view(source, where) : value
        } })
    }
    function reach(source, path) {
        var value = source()
        for (var i = 0; i < path.length; ++i) {
            if (value === null || value === undefined || !(path[i] in Object(value))) {
                return undefined
            }
            value = value[path[i]]
        }
        return value
    }
}
