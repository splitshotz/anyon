import QtQuick

// Pictures of `source` for the glass above it: as it is, blurred, and washed out over a wide area. `source` must not contain the glass that uses them.
Item {
    id: root
    required property Item source
    property bool live: true
    readonly property var sharp: whole
    readonly property var soft: second
    readonly property var wash: fourth
    readonly property size small: Qt.size(Math.max(1, Math.ceil(source.width / 4)), Math.max(1, Math.ceil(source.height / 4)))
    readonly property size tiny: Qt.size(Math.max(1, Math.ceil(small.width / 4)), Math.max(1, Math.ceil(small.height / 4)))
    visible: false

    ShaderEffectSource { id: whole; sourceItem: root.source; live: root.live }
    ShaderEffectSource { id: quarter; sourceItem: root.source; live: root.live; smooth: true; textureSize: root.small }
    Pass { id: across; from: quarter; size: root.small; stride: Qt.point(1 / width, 0) }
    ShaderEffectSource { id: first; sourceItem: across; live: root.live; smooth: true; textureSize: root.small }
    Pass { id: down; from: first; size: root.small; stride: Qt.point(0, 1 / height) }
    ShaderEffectSource { id: second; sourceItem: down; live: root.live; smooth: true; textureSize: root.small }
    Pass { id: farAcross; from: second; size: root.tiny; stride: Qt.point(1 / width, 0) }
    ShaderEffectSource { id: third; sourceItem: farAcross; live: root.live; smooth: true; textureSize: root.tiny }
    Pass { id: farDown; from: third; size: root.tiny; stride: Qt.point(0, 1 / height) }
    ShaderEffectSource { id: fourth; sourceItem: farDown; live: root.live; smooth: true; textureSize: root.tiny }

    component Pass: ShaderEffect {
        property var from
        property size size
        property point stride
        width: size.width; height: size.height
        fragmentShader: "shaders/blur.frag.qsb"
    }
}
