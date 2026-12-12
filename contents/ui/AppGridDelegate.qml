/*
    SPDX-FileCopyrightText: 2026 App Grid contributors

    SPDX-License-Identifier: GPL-2.0-or-later

    One cell of the application grid: either an application or a user-created
    folder. Dragging is tracked manually (the platform drag is unreliable in a
    compositor-managed full-screen window on Wayland), so this delegate only
    reports drag gestures and their scene positions.
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: cell

    // { kind: "app"|"folder", id, name, icon, row, previewIcons }
    property var entry

    property int iconSize: Kirigami.Units.iconSizes.large
    property bool showLabel: true
    property bool enableDrag: true
    property bool dropTarget: false
    property bool dragActive: false
    // Master input gate: while the folder panel is open, the grid behind it
    // must not hover-highlight, launch or show menus through the scrim.
    property bool interactive: true
    // The cell that is being dragged fades in place, so the moving ghost reads
    // as the icon itself leaving the grid (GNOME behaviour).
    property bool isDragSource: false
    // Live gap reflow: while a drag hovers this cell's neighbourhood, the
    // window tells each cell how far to slide aside.
    property point dragOffset: Qt.point(0, 0)

    transform: Translate {
        x: cell.dragOffset.x
        y: cell.dragOffset.y

        Behavior on x {
            NumberAnimation {
                duration: 160
                easing.type: Easing.OutCubic
            }
        }

        Behavior on y {
            NumberAnimation {
                duration: 160
                easing.type: Easing.OutCubic
            }
        }
    }

    signal activated()
    signal contextRequested(real x, real y)
    signal dragStarted(var entry)
    signal dragMoved(real sceneX, real sceneY)
    signal dragFinished()

    property bool dragArmed: false
    property bool dragStartedFlag: false

    readonly property bool current: GridView.isCurrentItem
    readonly property bool isFolder: cell.entry != null && cell.entry.kind === "folder"

    // While dragged the source cell is fully hidden: the live reflow assumes
    // the icon has left the grid, so any ghost-leftover in place would clash
    // with the sliding neighbours (GNOME: the cell simply reads as empty).
    opacity: cell.isDragSource ? 0 : 1.0

    Behavior on opacity {
        NumberAnimation {
            duration: Kirigami.Units.shortDuration
        }
    }

    Accessible.role: Accessible.Button
    Accessible.name: cell.entry != null ? cell.entry.name : ""

    HoverHandler {
        id: hover

        enabled: cell.interactive
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        radius: Kirigami.Units.cornerRadius
        color: Kirigami.Theme.highlightColor
        opacity: cell.dropTarget ? 0.35 : ((cell.current || hover.hovered) ? 0.18 : 0)
        Behavior on opacity {
            NumberAnimation {
                duration: Kirigami.Units.shortDuration
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        radius: Kirigami.Units.cornerRadius
        color: "transparent"
        border.width: 2
        border.color: Qt.rgba(Kirigami.Theme.highlightColor.r,
                              Kirigami.Theme.highlightColor.g,
                              Kirigami.Theme.highlightColor.b, 0.8)
        visible: cell.current && !cell.dropTarget

        Behavior on opacity {
            NumberAnimation {
                duration: Kirigami.Units.shortDuration
            }
        }
    }

    Item {
        id: iconArea

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: (parent.height - iconArea.height - label.implicitHeight) / 2
        width: cell.iconSize
        height: cell.iconSize

        scale: (pressHandler.pressed || touchLongPress.pressed) ? 0.96
            : (cell.dropTarget ? 1.14 : ((hover.hovered && !cell.dragActive) ? 1.05 : 1.0))

        Behavior on scale {
            NumberAnimation {
                duration: Kirigami.Units.shortDuration
                easing.type: Easing.OutCubic
            }
        }

        Kirigami.Icon {
            anchors.fill: parent
            visible: !cell.isFolder
            source: cell.entry != null ? (cell.entry.icon ?? "") : ""
        }

        // Folder tile: a soft translucent backdrop with up to four previews.
        Rectangle {
            anchors.fill: parent
            visible: cell.isFolder
            radius: cell.iconSize * 0.22
            color: Qt.rgba(Kirigami.Theme.backgroundColor.r,
                           Kirigami.Theme.backgroundColor.g,
                           Kirigami.Theme.backgroundColor.b, 0.65)
            border.width: 1
            border.color: Qt.rgba(Kirigami.Theme.textColor.r,
                                  Kirigami.Theme.textColor.g,
                                  Kirigami.Theme.textColor.b, 0.18)

            Grid {
                anchors.centerIn: parent
                columns: 2
                spacing: Math.max(2, cell.iconSize * 0.06)

                Repeater {
                    model: cell.isFolder ? (cell.entry.previewIcons ?? []) : []

                    Item {
                        required property string modelData

                        width: cell.iconSize * 0.36
                        height: width

                        Kirigami.Icon {
                            anchors.fill: parent
                            source: parent.modelData
                        }
                    }
                }
            }
        }
    }

    PlasmaComponents3.Label {
        id: label

        anchors.top: iconArea.bottom
        anchors.topMargin: Kirigami.Units.smallSpacing
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - Kirigami.Units.smallSpacing * 2, cell.iconSize * 2.2)
        horizontalAlignment: Text.AlignHCenter
        maximumLineCount: 2
        elide: Text.ElideRight
        wrapMode: Text.Wrap
        text: cell.entry != null ? cell.entry.name : ""
        visible: cell.showLabel
    }

    // Mouse / touchpad: press and drag starts immediately (GNOME style).
    TapHandler {
        id: pressHandler

        enabled: cell.interactive
        acceptedButtons: Qt.LeftButton
        acceptedDevices: PointerDevice.Mouse | PointerDevice.Stylus | PointerDevice.TouchPad
        onTapped: cell.activated()
    }

    // Touch: a long press arms dragging, because touch drag also means scroll.
    TapHandler {
        id: touchLongPress

        enabled: cell.interactive
        acceptedButtons: Qt.LeftButton
        acceptedDevices: PointerDevice.TouchScreen
        longPressThreshold: 0.5

        onTapped: cell.activated()

        onLongPressed: {
            cell.dragArmed = true;
            if (dragHandler.active) {
                dragHandler.tryStart();
            }
        }

        onPressedChanged: {
            if (!pressed && !dragHandler.active) {
                cell.dragArmed = false;
            }
        }
    }

    TapHandler {
        enabled: cell.interactive
        acceptedButtons: Qt.RightButton
        onTapped: point => cell.contextRequested(point.position.x, point.position.y)
    }

    // Tracks the press/move/release. The application draws its own drag ghost
    // and resolves the drop target, so no platform drag is started here.
    DragHandler {
        id: dragHandler

        target: null
        // Folders drag too: dropping one onto another cell re-pins it to the
        // resulting layout (commitLayoutMove), so isFolder is no excuse.
        enabled: cell.enableDrag

        function tryStart() {
            if (cell.dragStartedFlag) {
                return;
            }

            // Touch drags need the long press; mice and pens start at once.
            const device = centroid.device;
            const isTouch = device && device.type === PointerDevice.TouchScreen;
            if (isTouch && !cell.dragArmed) {
                return;
            }
            cell.dragStartedFlag = true;
            lastX = centroid.scenePosition.x;
            lastY = centroid.scenePosition.y;
            cell.dragStarted(cell.entry);
        }
        acceptedButtons: Qt.LeftButton
        grabPermissions: PointerHandler.CanTakeOverFromAnything

        property real lastX: 0
        property real lastY: 0

        onActiveChanged: {
            if (active) {
                tryStart();
            } else {
                if (cell.dragStartedFlag) {
                    cell.dragFinished();
                }
                cell.dragArmed = false;
                cell.dragStartedFlag = false;
            }
        }

        onCentroidChanged: {
            if (!active) {
                return;
            }

            if (cell.dragArmed && !cell.dragStartedFlag) {
                tryStart();
            }

            if (cell.dragStartedFlag) {
                lastX = centroid.scenePosition.x;
                lastY = centroid.scenePosition.y;
                cell.dragMoved(lastX, lastY);
            }
        }
    }

    PlasmaComponents3.ToolTip {
        id: cellTip

        text: cell.entry != null ? (cell.entry.description ?? "") : ""

        // Folders have no description, and an empty tooltip is worse than
        // none: only show it when there is something to say.
        visible: hover.hovered && !cell.dropTarget && !cell.dragActive
            && !cell.isFolder && cellTip.text.length > 0
    }
}
