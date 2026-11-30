import QtQuick
import ".."

// "See what's wrong" for the add-on engine: what the banner says, what the server says about it,
// what waits for it, how often Elixir reset it by itself, and "Reset the add-on engine", which
// the page asks about first. Under them, in the part that never scrolls, how the reset is going.
//
// The store keeps the reset, not the sheet: it can be closed while the reset runs, and opened
// again to see how it went. The sheet shows the lines it is handed (AddonsText.engineSheet) and
// says when its reset button is pressed (resetAsked). Each thing is said once: the result line is
// left out when it repeats a line above it. Once the engine works again there is nothing above
// the result and nothing to reset: the sheet says the result and offers only "Close".
Sheet {
    id: root

    // The words; the page hands in its own, else the sheet keeps its own.
    property var text: null
    AddonsText { id: ownWords }
    // The sheet's own lines when it is handed none: its title and its buttons' words.
    readonly property var blank: (text !== null && text !== undefined ? text : ownWords).engineSheet(null, null)
    // AddonsText.engineSheet(block, follow), as the store works it out.
    property var lines: ({})
    property bool resetting: false             // the reset's request is out
    property bool following: false             // the reset is done and the engine is watched
    signal resetAsked()

    function line(name) {
        var said = root.lines ? root.lines[name] : undefined
        return said === undefined || said === null ? "" : String(said)
    }
    // A line, or the sheet's own when it was handed none.
    function lineOr(name) {
        var said = line(name)
        return said !== "" ? said : String(root.blank[name] || "")
    }
    readonly property var says: root.lines && root.lines.says ? root.lines.says : []
    // Something is wrong with the engine: the banner's line is there.
    readonly property bool unwell: line("text") !== ""
    // The result, unless a line above already says it.
    readonly property string result: {
        var said = line("result")
        return said !== "" && said !== line("text") && said !== line("reboot") ? said : ""
    }

    title: lineOr("title")

    Column {
        width: root.innerWidth
        spacing: 10
        Column {
            visible: root.unwell
            width: parent.width
            spacing: 4
            Txt {
                objectName: "addonsEngineText"
                visible: text !== ""
                width: parent.width
                text: root.line("text")
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold
            }
            Txt {
                objectName: "addonsEngineNote"
                visible: text !== ""
                width: parent.width
                text: root.line("note")
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                font.pixelSize: Tokens.fsControl; color: Tokens.text2
            }
        }
        Column {
            visible: root.line("saysLabel") !== ""
            width: parent.width
            spacing: 4
            Txt {
                objectName: "addonsEngineSaysLabel"
                text: root.line("saysLabel")
                font.pixelSize: Tokens.fsCaption; font.weight: Font.DemiBold; color: Tokens.text3
            }
            Repeater {
                model: root.says.length
                Txt {
                    required property int index
                    objectName: "addonsEngineSays"
                    width: parent.width
                    text: String(root.says[index])
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                }
            }
        }
        Txt {
            objectName: "addonsEnginePaused"
            visible: text !== ""
            width: parent.width
            text: root.line("paused")
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            font.pixelSize: Tokens.fsControl
        }
        Txt {
            objectName: "addonsEngineHeldBack"
            visible: text !== ""
            width: parent.width
            text: root.line("heldBack")
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            font.pixelSize: Tokens.fsControl
        }
        Txt {
            objectName: "addonsEngineResets"
            visible: text !== ""
            width: parent.width
            text: root.line("resets")
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            font.pixelSize: Tokens.fsControl; color: Tokens.text2
        }
        Txt {
            objectName: "addonsEngineReboot"
            visible: text !== ""
            width: parent.width
            text: root.line("reboot")
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            font.pixelSize: Tokens.fsControl
        }
        Item { visible: root.unwell; width: 1; height: 4 }
    }

    summary: [
        Txt {
            objectName: "addonsEngineResult"
            visible: text !== ""
            width: root.innerWidth
            topPadding: 4; bottomPadding: 12
            text: root.result
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            font.pixelSize: Tokens.fsControl
            color: root.lines && root.lines.resultBad === true ? Tokens.redText : Tokens.text2
        }
    ]

    footer: [
        Btn {
            objectName: "addonsEngineClose"
            text: root.lineOr("close")
            onClicked: root.close()
        },
        Btn {
            objectName: "addonsEngineReset"
            readonly property string resetWords: root.lineOr("reset")
            text: root.resetting ? root.lineOr("resetting") : resetWords
            sizeFor: resetWords
            // Nothing to reset while the engine works, unless a reset is still out.
            visible: root.unwell || root.resetting
            busy: root.resetting
            enabled: !root.following
            onClicked: root.resetAsked()
        }
    ]
}
