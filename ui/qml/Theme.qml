pragma Singleton
import QtQuick

// The colours and sizes of macOS 27. "Ink" is black on light and white on dark, at a strength.
QtObject {
    id: root
    readonly property bool dark: Backend.theme ? Backend.theme === "dark" : Application.styleHints.colorScheme === Qt.Dark
    function ink(strength) { return dark ? Qt.rgba(1, 1, 1, strength) : Qt.rgba(0, 0, 0, strength) }
    readonly property color window: dark ? "#1e1e1e" : "#ffffff"
    readonly property color plate: dark ? "#2c2c2e" : "#f4f4f6"
    readonly property color card: dark ? "#2a2a2b" : "#f5f5f6"
    readonly property color field: dark ? "#333335" : "#ffffff"
    readonly property color hover: ink(0.055)
    readonly property color pressed: ink(0.11)
    readonly property color button: ink(0.08)
    readonly property color buttonPressed: ink(0.19)
    readonly property color line: ink(0.10)
    readonly property color track: ink(dark ? 0.16 : 0.10)
    // An outline that alone shows where a control is needs more contrast than a divider
    readonly property color outline: ink(0.45)
    readonly property color text: ink(dark ? 0.92 : 0.86)
    readonly property color faint: ink(0.58)
    readonly property color accent: dark ? "#0091ff" : "#0088ff"
    readonly property color accentText: dark ? "#4db2ff" : "#0068cc" // small words in the accent colour
    readonly property color accentInk: "#ffffff"
    readonly property color danger: dark ? "#ff4245" : "#ff383c"
    readonly property color dangerText: dark ? "#ff8583" : "#c4161c"
    readonly property color warning: dark ? "#ffb340" : "#b35c00"
    readonly property color shade: dark ? "#66000000" : "#33000000"

    readonly property int corners: 12 // corners of a group of settings
    readonly property int small: 11
    readonly property int body: 13
    readonly property int title: 15

    // The system font of the Mac apps: what the engine has in place of Apple's
    readonly property FontLoader loader: FontLoader { source: Backend.font }
    readonly property bool ownFont: loader.status === FontLoader.Ready
    readonly property string family: ownFont ? loader.font.family : Application.font.family
}
