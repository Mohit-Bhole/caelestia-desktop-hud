import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import qs.components
import qs.services

ColumnLayout {
    id: root

    required property string title
    readonly property alias dividerItem: divider

    spacing: 0

    Text {
        text: root.title.toUpperCase()
        color: Colours.palette.m3primary
        font.family: "Rubik"
        font.pixelSize: 12
        font.weight: Font.Bold
        font.letterSpacing: 2.4
        renderType: Text.NativeRendering
        Behavior on color { CAnim {} }
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.65)
            shadowVerticalOffset: 1
            shadowBlur: 0.45
        }
    }

    Rectangle {
        id: divider
        Layout.fillWidth: true
        Layout.topMargin: 6
        Layout.bottomMargin: 14
        height: 1
        color: Qt.rgba(Colours.palette.m3primary.r, Colours.palette.m3primary.g, Colours.palette.m3primary.b, 0.35)
        Behavior on color { CAnim {} }
    }
}
