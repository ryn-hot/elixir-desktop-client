import QtQuick
import ".."

// "About this add-on": a sheet over the add-on store's page for a row that is not installed. Its
// name and who made it, what it does in full, what it is for, its version, how it is checked and
// how many people support it, then the long name that really says who signed it (selectable, to
// be copied), and its one button: "Install", or "See steps" while its install is under way.
//
//     about.show(text.about(row), id)     about: { title, subtitle, lines, idLabel, id, idNote,
//                                                   button, buttonEnabled }
//
// The sheet keeps a plain copy of what it is shown; the page shows it again with refresh(about)
// as its row changes. Its button closes it and then tells the page (acted(id)), which starts the
// install or shows its steps; the closing sheet gives the keyboard back to nobody, since the
// install's sheet opens over the page and takes it.
Sheet {
    id: root

    // The words: the page's StoreText. Read through say(), which gives "" while there are none.
    property var text: null
    function say(name) {
        return text !== null && text !== undefined && text[name] !== undefined ? String(text[name]) : ""
    }

    property string rowId: ""
    property var about: ({ title: "", subtitle: "", lines: [], idLabel: "", id: "", idNote: "", button: "", buttonEnabled: false })
    signal acted(string id)

    readonly property string monospace: Qt.platform.os === "osx" ? "Menlo" : Qt.platform.os === "windows" ? "Consolas" : "monospace"

    function plain(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function show(given, id) {
        refresh(given)
        rowId = plain(id)
        open()
    }
    // What is shown, taken again from a plain copy, without opening: the page calls it while the
    // sheet is open, as its row changes.
    function refresh(given) {
        var a = given !== null && given !== undefined ? JSON.parse(JSON.stringify(given)) : ({})
        var lines = []
        var said = a.lines || []
        for (var i = 0; i < said.length; ++i) {
            lines.push(plain(said[i]))
        }
        about = { title: plain(a.title), subtitle: plain(a.subtitle), lines: lines, idLabel: plain(a.idLabel), id: plain(a.id),
                  idNote: plain(a.idNote), button: plain(a.button), buttonEnabled: a.buttonEnabled === true }
    }

    title: about.title
    subtitle: about.subtitle

    Column {
        width: root.innerWidth
        spacing: 12
        Repeater {
            model: root.about.lines.length
            Txt {
                required property int index
                objectName: "storeAboutLine:" + index
                width: root.innerWidth
                text: root.about.lines[index] || ""
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                font.pixelSize: index === 0 ? Tokens.fsBody : Tokens.fsControl
                color: index === 0 ? Tokens.text : Tokens.text2
            }
        }
        // Who signed it: the long name, to be read and copied.
        Column {
            width: root.innerWidth
            topPadding: 6
            spacing: 6
            Txt {
                objectName: "storeAboutIdLabel"
                text: root.about.idLabel
                font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
            }
            TextEdit {
                objectName: "storeAboutId"
                width: root.innerWidth
                text: root.about.id
                readOnly: true
                selectByMouse: true
                activeFocusOnTab: true
                wrapMode: TextEdit.WrapAnywhere
                textFormat: TextEdit.PlainText
                color: Tokens.text; renderType: Tokens.textRender
                font.family: root.monospace
                font.pixelSize: Tokens.fsSmall
                selectionColor: Tokens.accent; selectedTextColor: "white"
                Accessible.role: Accessible.StaticText
                Accessible.name: root.about.idLabel
                Accessible.description: text
            }
            Txt {
                objectName: "storeAboutIdNote"
                visible: root.about.idNote !== ""
                width: root.innerWidth
                text: root.about.idNote
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                font.pixelSize: Tokens.fsSmall; color: Tokens.text3
            }
        }
    }

    footer: [
        Btn {
            objectName: "storeAboutClose"
            text: root.say("closeWords")
            onClicked: root.close()
        },
        Btn {
            objectName: "storeAboutInstall"
            variant: "primary"
            visible: root.about.button !== ""
            text: root.about.button
            enabled: root.about.buttonEnabled
            onClicked: {
                var id = root.rowId
                // The install's sheet opens over the page: the row behind its shade must not get
                // the keyboard back when this one has closed.
                root.cameFrom = null
                root.close()
                root.acted(id)
            }
        }
    ]
}
