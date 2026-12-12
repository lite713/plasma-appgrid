/*
    SPDX-FileCopyrightText: 2026 App Grid contributors

    SPDX-License-Identifier: GPL-2.0-or-later

    The compact representation is the panel button. Clicking it (or activating
    the widget through Plasma's "Application Launcher" global shortcut) toggles
    the full-screen application grid window.
*/

import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid

import "i18n.js" as I18n

Item {
    id: root

    function tr(text) {
        return I18n.t(text, Qt.locale().name);
    }

    readonly property bool useCustomButtonImage: Plasmoid.configuration.useCustomButtonImage
        && Plasmoid.configuration.customButtonImage.length > 0

    // "file:" URL when the configured button image is a file on disk, an empty
    // string when an icon name from the icon theme should be used instead.
    readonly property string customImageSource: {
        if (!root.useCustomButtonImage) {
            return "";
        }

        const image = Plasmoid.configuration.customButtonImage;
        if (!image.startsWith("/")) {
            return "";
        }

        return "file:" + image.split("/").map(encodeURIComponent).join("/");
    }

    property Component launcherWindowComponent

    // The window must exist exactly once: creating it inside a property
    // binding would silently replace the object whenever the binding is
    // re-evaluated, and the panel button would then watch a stale window.
    property var launcherWindow: null

    onLauncherWindowComponentChanged: root.ensureLauncherWindow()

    Connections {
        target: root.launcherWindowComponent

        function onStatusChanged() {
            root.ensureLauncherWindow();
        }
    }

    function ensureLauncherWindow() {
        if (root.launcherWindow || !root.launcherWindowComponent
                || root.launcherWindowComponent.status !== Component.Ready) {
            return;
        }
        root.launcherWindow = root.launcherWindowComponent.createObject(root);
        if (root.launcherWindow) {
            root.launcherWindow.visibleChanged.connect(function() {
                root.launcherOpen = root.launcherWindow.visible;
            });
            root.launcherOpen = root.launcherWindow.visible;
        }
    }

    Component.onCompleted: root.ensureLauncherWindow()

    // Phase 0: plain Window; Qt6 Window.screen is read-only, so no screen
    // is pinned at creation (single-screen setups land on the right output;
    // multi-screen anchoring is a Phase 1 item).
    property bool launcherOpen: false

    // Only the built-in default icon gets the monochrome/colour treatment;
    // a user-chosen icon or image is shown as-is.
    readonly property bool hasCustomIcon: Plasmoid.configuration.useCustomButtonImage
        || (Plasmoid.configuration.icon.length > 0
            && Plasmoid.configuration.icon !== "start-here-kde")

    // Monochrome twin of the configured icon, used while the launcher is
    // closed; the coloured icon appears only while it is open.
    readonly property string symbolicIcon: {
        const icon = Plasmoid.configuration.icon;
        if (!icon || icon.startsWith("/") || icon.startsWith("file:")) {
            return Plasmoid.icon;
        }
        return icon + "-symbolic";
    }

    implicitWidth: Kirigami.Units.iconSizes.large
    implicitHeight: Kirigami.Units.iconSizes.large

    Layout.maximumWidth: Kirigami.Units.iconSizes.huge
    Layout.maximumHeight: Kirigami.Units.iconSizes.huge

    Kirigami.Icon {
        id: buttonIcon

        // Load the colour variant at a larger size: Breeze's 24px
        // start-here-kde is monochrome, only 64px/96px are colourful, and
        // thin panels would otherwise force the monochrome variant.
        width: 64
        height: 64
        anchors.centerIn: parent
        transformOrigin: Item.Center
        scale: Math.min(root.width, root.height) / 64
        source: Plasmoid.icon
        visible: !imageFallback.visible && (root.hasCustomIcon || root.launcherOpen)
    }

    Kirigami.Icon {
        anchors.fill: parent
        source: root.symbolicIcon
        color: Kirigami.Theme.textColor
        visible: !imageFallback.visible && !root.hasCustomIcon && !root.launcherOpen
    }

    Image {
        id: imageFallback

        anchors.fill: parent
        source: root.customImageSource
        visible: source !== "" && status === Image.Ready
        fillMode: Image.PreserveAspectFit
        mipmap: true
    }

    MouseArea {
        id: mouseArea

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        Accessible.name: Plasmoid.title
        Accessible.description: root.tr("Open the application grid")
        Accessible.role: Accessible.Button

        onClicked: root.toggleLauncher()
    }

    property double lastToggleAt: 0
    property bool lastToggleWasOpen: false

    function toggleLauncher() {
        const now = Date.now();
        const wantsOpen = !(launcherWindow && launcherWindow.visible);
        if (now - lastToggleAt < 300 && wantsOpen === lastToggleWasOpen) {
            return;
        }
        lastToggleAt = now;
        lastToggleWasOpen = wantsOpen;
        root.ensureLauncherWindow();
        if (launcherWindow) {
            // Already open: a second press must close it, not replay the
            // opening animation (that is what made closing need two clicks).
            if (launcherWindow.visible) {
                launcherWindow.close();
                return;
            }
            const center = mapToItem(null, width / 2, height / 2);
            if (launcherWindow.openFrom) {
                launcherWindow.openFrom(center);
            } else {
                launcherWindow.toggle();
            }
        }
    }

    Connections {
        target: Plasmoid

        function onActivated(): void {
            root.toggleLauncher();
        }

    }
}
