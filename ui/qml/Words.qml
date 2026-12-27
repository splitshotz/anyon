import QtQuick

Text {
    // The engine's font has every weight in one file, and Qt would thicken the regular one instead of asking for them
    property int weight: Font.Normal
    color: Theme.text
    textFormat: Text.PlainText
    font.family: Theme.family
    font.pixelSize: Theme.body
    font.weight: Theme.ownFont ? Font.Normal : weight
    font.variableAxes: Theme.ownFont ? { "wght": weight } : {}
}
