/*
    SPDX-FileCopyrightText: 2026 App Grid contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.plasma.plasmoid
import org.kde.plasma.private.kicker as Kicker

import "i18n.js" as I18n

PlasmoidItem {
    id: root

    function tr(text) {
        return I18n.t(text, Qt.locale().name);
    }

    Plasmoid.icon: Plasmoid.configuration.useCustomButtonImage && Plasmoid.configuration.customButtonImage.length > 0
        ? Plasmoid.configuration.customButtonImage
        : Plasmoid.configuration.icon

    toolTipMainText: root.tr("App Grid")
    toolTipSubText: root.tr("Show all applications")

    // Kicker's RootModel exposes the flattened "All Applications" model as the
    // child model of its first row; that is the exact list the application
    // dashboard uses, without any category grouping.
    readonly property var appsModel: appsModelInstance.count > 0 ? appsModelInstance.modelForRow(0) : null

    switchWidth: 0
    switchHeight: 0

    // The global shortcut asks Plasma to expand the applet, which pops up the
    // (empty) full representation. Swallow that and toggle the launcher window
    // instead, so the shortcut behaves like the panel button.
    onExpandedChanged: {
        if (!root.expanded) {
            return;
        }
        root.expanded = false;
        if (compactRepresentationItem) {
            compactRepresentationItem.toggleLauncher();
        }
    }

    compactRepresentation: CompactRepresentation {
        launcherWindowComponent: dashboardComponent
    }

    // Plasma keeps newly added applets in the expanded state unless a full
    // representation exists; a minimal placeholder keeps the panel button
    // visible while never showing a popup.
    fullRepresentation: Item {
        implicitWidth: 1
        implicitHeight: 1
    }

    Component {
        id: dashboardComponent

        Dashboard {
            appsModel: root.appsModel
            // The containment knows the panels on our screen; use its visible
            // screen rect to keep the grid clear of panels that do not reserve
            // window struts.
            panelSource: root.plasmoid ? root.plasmoid.containment : null
        }
    }

    Kicker.RootModel {
        id: appsModelInstance

        appletInterface: root
        autoPopulate: true
        flat: false
        sorted: true
        showSeparators: false
        showTopLevelItems: false

        showAllApps: true
        showAllAppsCategorized: false
        showRecentApps: false
        showRecentDocs: false
        showRecentFolders: false
        showPowerSession: false
        showFavoritesPlaceholder: false
        showRootSeparator: false
    }

    Component.onCompleted: {
        // The panel button toggles our own full-screen window. Plasma must not
        // open an (empty) popup representation at the same time.
        root.activationTogglesExpanded = false;
        root.expanded = false;
    }
}
