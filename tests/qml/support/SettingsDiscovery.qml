import QtQuick

// A stand-in for serverDiscovery in the tests of the rebuilt Settings screen: the two lists of
// other servers, and a note of what was asked of it. Declare it with the id serverDiscovery.
// A server is added the way discovery lists one:
//     serverDiscovery.add(serverDiscovery.home, "Den", "192.168.1.30:44301", "lan", true, "OK")
// `detail` is "" until the server has been checked.
QtObject {
    id: root
    property ListModel home: ListModel {}
    property ListModel account: ListModel {}
    readonly property var mdnsModel: home
    readonly property var registryModel: account
    property bool browsing: false
    property string statusMessage: ""
    property string registryBaseUrl: "https://control.example.test"
    property var calls: []
    function noteCall(name) { var all = calls.slice(); all.push(name); calls = all }
    function refreshMdns() { noteCall("refreshMdns") }
    function refreshRegistry() { noteCall("refreshRegistry") }
    function probeAll() { noteCall("probeAll") }
    function count(name) { return calls.filter(function(one) { return one === name }).length }
    function add(model, name, endpoint, network, reachable, detail, wan) {
        model.append({ key: "k:" + name, name: name, selectedEndpoint: endpoint, selectedNetwork: network,
                       selectedReachable: reachable, selectedDetail: detail, wanEndpoint: wan || "" })
        return model.get(model.count - 1)
    }
    function reset() {
        home.clear()
        account.clear()
        browsing = false
        statusMessage = ""
        registryBaseUrl = "https://control.example.test"
        calls = []
    }
}
