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

    width: 380
    implicitHeight: col.implicitHeight

    readonly property string todoPath: `${Quickshell.env("HOME")}/.config/desktop-todo.txt`
    property var tasks: []

    function parseTodo(rawText: string): void {
        const lines = rawText.split("\n").map(l => l.trim()).filter(l => l.length > 0);
        const out = [];
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            const done = line.startsWith("x ");
            out.push({
                done: done,
                label: done ? line.slice(2).trim() : line
            });
        }
        root.tasks = out;
    }

    FileView {
        id: todoFile
        path: root.todoPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.parseTodo(text())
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
            title: "À FAIRE"
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 12

            Repeater {
                model: root.tasks

                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        width: 16
                        height: 16
                        radius: 8
                        color: modelData.done ? Colours.palette.m3primary : "transparent"
                        border.width: modelData.done ? 0 : 1.5
                        border.color: Qt.rgba(Colours.palette.m3onSurface.r, Colours.palette.m3onSurface.g, Colours.palette.m3onSurface.b, 0.75)
                        Behavior on color { CAnim {} }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: modelData.label
                        color: Colours.palette.m3onSurface
                        opacity: modelData.done ? 0.60 : 1.0
                        font.family: "Rubik"
                        font.pixelSize: 16
                        font.strikeout: modelData.done
                        elide: Text.ElideRight
                        renderType: Text.NativeRendering
                        Behavior on color { CAnim {} }
                    }
                }
            }
        }
    }
}
