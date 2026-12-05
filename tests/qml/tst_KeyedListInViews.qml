import QtQuick
import QtTest
import Elixir 1.0

// The keyed list model in a ListView and a Repeater: a refresh keeps each row's item, a moved row
// keeps its item, and small changes reach the views. It lived in a test of retired pages; it
// lives alone here because every list of the app stands on it.
TestCase {
    id: testCase
    name: "KeyedListInViews"
    when: windowShown

    Window {
        id: testWindow
        width: 1280
        height: 720
        visible: true

        Item {
            id: host
            anchors.fill: parent
        }
    }

    Component {
        id: keyedListComponent
        Item {
            anchors.fill: parent
            property alias rows: rows
            property alias list: list
            property alias plain: plain
            property alias repeated: repeated

            KeyedListModel {
                id: rows
                fields: ["id", "title", "status"]
            }

            ListView {
                id: list
                width: parent.width
                height: 200
                orientation: ListView.Horizontal
                model: rows
                delegate: Item {
                    required property string id
                    required property string title
                    required property string status
                    required property int index
                    width: 150
                    height: 100
                }
            }

            // A delegate written for a plain list reads `modelData`. It works on the keyed model too.
            ListView {
                id: plain
                y: 220
                width: parent.width
                height: 120
                orientation: ListView.Horizontal
                model: rows
                delegate: Text {
                    required property var modelData
                    width: 150
                    text: modelData.title + " / " + modelData.status
                }
            }

            Row {
                y: 360
                Repeater {
                    id: repeated
                    model: rows
                    delegate: Text {
                        required property string title
                        width: 150
                        text: title
                    }
                }
            }
        }
    }

    function test_keyed_model_keeps_a_lists_items() {
        var view = createTemporaryObject(keyedListComponent, host)
        verify(view !== null)
        compare(view.rows.count, 0)
        view.rows.setItems([
            { id: "a", title: "Alpha", status: "queued" },
            { id: "b", title: "Beta", status: "queued" },
            { id: "c", title: "Gamma", status: "done" }
        ])
        tryCompare(view.list, "count", 3)
        view.list.forceLayout()
        var a = view.list.itemAtIndex(0)
        var b = view.list.itemAtIndex(1)
        var c = view.list.itemAtIndex(2)
        compare(b.title, "Beta")
        compare(view.plain.itemAtIndex(1).text, "Beta / queued")
        var repeatedB = view.repeated.itemAt(1)
        compare(repeatedB.text, "Beta")

        // A refresh with one changed value: the same items, one new value.
        view.rows.setItems([
            { id: "a", title: "Alpha", status: "queued" },
            { id: "b", title: "Beta", status: "running" },
            { id: "c", title: "Gamma", status: "done" }
        ])
        verify(view.list.itemAtIndex(1) === b)
        compare(b.status, "running")
        compare(view.plain.itemAtIndex(1).text, "Beta / running")
        verify(view.repeated.itemAt(1) === repeatedB)

        // A row moves to the front, one leaves and one arrives: the kept rows keep their items.
        view.rows.setItems([
            { id: "c", title: "Gamma", status: "done" },
            { id: "a", title: "Alpha", status: "queued" },
            { id: "d", title: "Delta", status: "queued" }
        ])
        compare(view.list.count, 3)
        view.list.forceLayout()   // a view takes up row changes when it next lays out
        verify(view.list.itemAtIndex(0) === c)
        verify(view.list.itemAtIndex(1) === a)
        compare(c.index, 0)
        compare(view.list.itemAtIndex(2).title, "Delta")
        compare(view.rows.keyed, true)
        compare(view.rows.indexOfKey("d"), 2)
        compare(view.rows.get(1).title, "Alpha")

        // Small changes from a screen.
        verify(view.rows.patch("a", { status: "done" }))
        compare(a.status, "done")
        verify(view.rows.upsert({ id: "e", title: "Epsilon", status: "queued" }))
        compare(view.list.count, 4)
        verify(view.rows.removeKey("c"))
        compare(view.list.count, 3)
        view.list.forceLayout()
        verify(view.list.itemAtIndex(0) === a)
    }
}
