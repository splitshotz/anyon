pragma Singleton
import QtQuick

QtObject {
    readonly property bool dark: Backend.theme ? Backend.theme === "dark" : Application.styleHints.colorScheme === Qt.Dark
    readonly property color window: dark ? "#1b1c1b" : "#f7f7f5"
    readonly property color surface: dark ? "#262726" : "#ffffff"
    readonly property color field: dark ? "#202120" : "#ffffff"
    readonly property color hover: dark ? "#2b2d2b" : "#ecece8"
    readonly property color pressed: dark ? "#353735" : "#e1e1dc"
    readonly property color line: dark ? "#3b3d3b" : "#dcdcd6"
    // An outline that alone shows where a control is needs more contrast than a divider
    readonly property color outline: dark ? "#7a7d79" : "#85867f"
    readonly property color text: dark ? "#ecece9" : "#1c1d1b"
    readonly property color faint: dark ? "#a6a8a3" : "#62635d"
    readonly property color accent: dark ? "#5cc4ae" : "#0b6e5f"
    readonly property color accentHover: dark ? "#72d0bc" : "#095c50"
    readonly property color accentInk: dark ? "#0b1f1b" : "#ffffff"
    readonly property color danger: dark ? "#ff9a8f" : "#b3261e"
    readonly property color shade: dark ? "#99000000" : "#59000000"

    readonly property int radius: 8
    readonly property int small: 12
    readonly property int body: 14
    readonly property int title: 20
}
