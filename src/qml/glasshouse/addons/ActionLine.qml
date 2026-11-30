import QtQuick
import ".."

// A control's own line, under the control, on its own row: what its press is doing, how it
// went, and why it did not work, with "Try again". Nothing else on the page says it: no toast.
//
//     ActionLine { width: parent.width; ask: testing; doneWords: store.doneWordsFor("test_connection") }
//
// What it says, the first that applies (`showing`):
//   error   the Ask's error, in red, with "Try again" when the Ask can send it again
//   busy    while the Ask is out: its still-going words once it has waited long, else `busyWords`
//           (nothing is said while busy when both are empty: the button shows busy itself)
//   done    for the moment the Ask is done: `doneWords` (nothing when "")
//   words   a standing line the owner gives (`words`, in `tone`), with a spinner before it when
//           `wordsBusy`, and a small button after it (`buttonWords`, `buttonPressed`)
// With nothing to say it takes no room.
Item {
    id: root
    property Item ask: null
    property var text: ownWords             // the page's AddonsText
    property string busyWords: ""
    property string doneWords: ""
    property string words: ""
    property string tone: ""                // "" (quiet) | good | bad | attention
    property bool wordsBusy: false
    property string buttonWords: ""
    property string buttonName: "actionLineButton"
    property string tryAgainName: "actionLineTryAgain"
    signal buttonPressed()

    AddonsText { id: ownWords }

    readonly property bool hasAsk: ask !== null && ask !== undefined
    readonly property string problem: hasAsk ? String(ask.error || "") : ""
    readonly property bool asking: hasAsk && ask.busy === true
    readonly property string waitingWords: asking && ask.waiting === true ? String(ask.stillGoing || "") : ""
    // error | busy | done | words | "" (nothing to say)
    readonly property string showing: problem !== "" ? "error"
        : asking && (waitingWords !== "" || busyWords !== "") ? "busy"
        : !asking && hasAsk && ask.done === true && doneWords !== "" ? "done"
        : words !== "" ? "words"
        : ""
    readonly property bool shown: showing !== ""
    readonly property string said: showing === "error" ? problem
        : showing === "busy" ? (waitingWords !== "" ? waitingWords : busyWords)
        : showing === "done" ? doneWords
        : showing === "words" ? words
        : ""
    readonly property color ink: showing === "error" ? Tokens.redText
        : showing === "done" ? Tokens.green
        : showing === "words" && tone === "good" ? Tokens.green
        : showing === "words" && tone === "bad" ? Tokens.redText
        : showing === "words" && tone === "attention" ? Tokens.orange
        : Tokens.text2
    readonly property bool offersRetry: showing === "error" && ask.offersRetry === true
    readonly property bool hasButton: !offersRetry && showing === "words" && buttonWords !== ""
    // Gives the keyboard to "Try again" when the line offers it; false when it does not.
    function takeTryAgain() {
        if (!offersRetry || !againButton.visible || !againButton.enabled) {
            return false
        }
        againButton.forceActiveFocus()
        return againButton.activeFocus
    }

    visible: shown
    implicitWidth: 400
    implicitHeight: shown ? Math.max(lineText.y + lineText.implicitHeight, trailing.visible ? trailing.height : 0) + 2 : 0
    height: implicitHeight
    Accessible.role: Accessible.StaticText
    Accessible.name: said

    Item {
        id: mark
        width: 13; height: 13
        y: 4
        visible: root.showing === "error" || root.showing === "done" || root.showing === "busy"
                 || (root.showing === "words" && root.wordsBusy)
        Icon { visible: root.showing === "error"; name: "warning"; size: 13; color: Tokens.redText; strokeWidth: 2.0 }
        Icon { visible: root.showing === "done"; name: "check"; size: 13; strokeWidth: 2.4; color: Tokens.green }
        Spinner { visible: root.showing === "busy" || (root.showing === "words" && root.wordsBusy); size: 13; color: Tokens.text2 }
    }
    Txt {
        id: lineText
        objectName: "actionLineText"
        x: mark.visible ? 19 : 0
        y: 3
        width: Math.max(0, root.width - x - (trailing.visible ? trailing.width + 10 : 0))
        text: root.said
        font.pixelSize: Tokens.fsSmall
        color: root.ink
        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
    }
    Row {
        id: trailing
        visible: root.offersRetry || root.hasButton
        anchors.right: parent.right
        Btn {
            id: againButton
            objectName: root.tryAgainName
            visible: root.offersRetry
            size: "small"; variant: "quiet"
            text: root.text.tryAgainWords
            onClicked: if (root.ask) root.ask.retry()
        }
        Btn {
            objectName: root.buttonName
            visible: root.hasButton
            size: "small"; variant: "quiet"
            text: root.buttonWords
            onClicked: root.buttonPressed()
        }
    }
}
