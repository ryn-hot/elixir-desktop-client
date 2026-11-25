import QtQuick

// Text with the Glasshouse defaults (system font, primary colour, body size).
Text {
    color: Tokens.text
    font.family: Tokens.fontFamily
    font.pixelSize: Tokens.fsBody
    elide: Text.ElideRight
    textFormat: Text.PlainText
    renderType: Tokens.textRender
}
