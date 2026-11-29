pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.components
import qs.services

Item {
    id: root

    width: 430
    implicitHeight: col.implicitHeight

    readonly property string agendaPath: `${Quickshell.env("HOME")}/.config/desktop-agenda.txt`
    property var items: []

    function parseAgenda(rawText: string): void {
        const lines = rawText.split("\n").map(l => l.trim()).filter(l => l.length > 0);
        const out = [];
        for (let i = 0; i < lines.length; i++) {
            const parts = lines[i].split("|");
            if (parts.length >= 2) {
                out.push({
                    time: parts[0].trim(),
                    title: parts[1].trim(),
                    sub: parts.length >= 3 ? parts[2].trim() : ""
                });
            }
        }
        root.items = out;
    }

    FileView {
        id: agendaFile
        path: root.agendaPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.parseAgenda(text())
    }

    layer.enabled: true
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: Qt.rgba(0, 0, 0, 0.65)
        shadowVerticalOffset: 1
        shadowBlur: 0.45
    }

    ColumnLayout {
        id: col
        width: parent.width
        spacing: 0

        DesktopSectionHeader {
            Layout.fillWidth: true
            title: "AGENDA"
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 12

            Repeater {
                model: root.items

                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 16
                    Layout.alignment: Qt.AlignTop

                    Text {
                        Layout.alignment: Qt.AlignTop
                        text: modelData.time
                        color: Colours.palette.m3primary
                        font.family: "Rubik"
                        font.pixelSize: 16
                        font.weight: Font.Bold
                        renderType: Text.NativeRendering
                        Behavior on color { CAnim {} }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: modelData.title
                            color: Colours.palette.m3onSurface
                            font.family: "Rubik"
                            font.pixelSize: 16
                            elide: Text.ElideRight
                            renderType: Text.NativeRendering
                            Behavior on color { CAnim {} }
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: modelData.sub.length > 0
                            text: modelData.sub
                            color: Colours.palette.m3onSurfaceVariant
                            font.family: "Rubik"
                            font.pixelSize: 13
                            elide: Text.ElideRight
                            renderType: Text.NativeRendering
                            Behavior on color { CAnim {} }
                        }
                    }
                }
            }
        }
    }
}
