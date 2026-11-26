import QtQuick
import ".."

// One row of the Settings screen, by its name in the index. Its title and help line come from
// there, and it shows only to the people it is for. `when` adds the row's own condition
// ("only while the built-in VPN is in use").
SettingsRow {
    id: root
    property string name: ""
    property bool when: true
    property Item pane: null               // the group the row is in; found when the row is ready
    readonly property Item page: pane !== null ? pane.page : null
    readonly property var entry: page !== null ? page.index.row(name) : ({ title: "", help: "", who: "nobody" })
    readonly property bool allowed: page !== null && page.can(entry.who)
    shown: allowed && when
    objectName: "setting:" + name
    width: parent ? parent.width : implicitWidth
    title: entry.title
    help: entry.help
    Component.onCompleted: {
        var above = parent
        while (above && above.settingsPane === undefined) {
            above = above.parent
        }
        pane = above ? above.settingsPane : null
    }
}
