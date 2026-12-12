/*
    SPDX-FileCopyrightText: 2026 App Grid contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.iconthemes as KIconThemes
import org.kde.kcmutils as KCMUtils
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.plasmoid

import "../i18n.js" as I18n

KCMUtils.SimpleKCM {
    id: page

    function tr(text) {
        return I18n.t(text, Qt.locale().name);
    }

    property string cfg_icon: Plasmoid.configuration.icon
    property bool cfg_useCustomButtonImage: Plasmoid.configuration.useCustomButtonImage
    property string cfg_customButtonImage: Plasmoid.configuration.customButtonImage
    property int cfg_powerButtonStyle: Plasmoid.configuration.powerButtonStyle
    property alias cfg_showLabels: showLabelsCheck.checked
    property alias cfg_enableAnimations: animationsCheck.checked
    property string cfg_folders: Plasmoid.configuration.folders
    property int cfg_columns
    property int cfg_rows
    property int cfg_folderColumns
    property int cfg_folderRows
    property alias cfg_backgroundOpacity: opacitySlider.value

    // Plasma sets the per-key defaults as initial properties; declare them so
    // the config dialog does not warn about missing properties.
    property string cfg_iconDefault
    property bool cfg_useCustomButtonImageDefault
    property string cfg_customButtonImageDefault
    property int cfg_powerButtonStyleDefault
    property bool cfg_showLabelsDefault
    property bool cfg_enableAnimationsDefault
    property string cfg_foldersDefault
    property int cfg_columnsDefault
    property int cfg_rowsDefault
    property int cfg_folderColumnsDefault
    property int cfg_folderRowsDefault
    property int cfg_backgroundOpacityDefault

    // KCMUtils pushes every schema key onto every page; declare the ones
    // this page does not own so the loader stays quiet.
    property var cfg_gridOrder
    property var cfg_gridOrderDefault
    // Panel applets receive these from the containment; declare them so the
    // KCM loader does not warn about unknown initial properties.
    property var cfg_expanding
    property var cfg_length

    Kirigami.FormLayout {
        anchors.left: parent.left
        anchors.right: parent.right

        QQC2.Button {
            id: iconButton

            Kirigami.FormData.label: page.tr("Panel icon:")

            implicitWidth: previewFrame.width + Kirigami.Units.smallSpacing * 2
            implicitHeight: previewFrame.height + Kirigami.Units.smallSpacing * 2

            checkable: true
            checked: iconMenu.opened
            onPressed: iconMenu.opened ? iconMenu.close() : iconMenu.open()

            KIconThemes.IconDialog {
                id: iconDialog

                onAccepted: {
                    if (iconDialog.iconName.length > 0) {
                        page.cfg_icon = iconDialog.iconName;
                    }
                }
            }

            Rectangle {
                id: previewFrame

                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.large + Kirigami.Units.smallSpacing * 2
                height: width
                radius: Kirigami.Units.cornerRadius
                color: Kirigami.Theme.alternateBackgroundColor

                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: Kirigami.Units.iconSizes.large
                    height: width
                    source: page.cfg_icon
                }
            }

            QQC2.Menu {
                id: iconMenu

                y: parent.height
                onClosed: iconButton.checked = false

                QQC2.MenuItem {
                    text: page.tr("Choose…")
                    icon.name: "document-open-folder"
                    onClicked: iconDialog.open()
                }

                QQC2.MenuItem {
                    text: page.tr("Reset to default icon")
                    icon.name: "edit-undo"
                    onClicked: page.cfg_icon = "start-here-kde"
                }
            }
        }

        Item {
            Kirigami.FormData.isSection: true
        }

        RowLayout {
            Kirigami.FormData.label: page.tr("Columns:")

            QQC2.CheckBox {
                id: autoColumns

                text: page.tr("Auto")
                onClicked: page.cfg_columns = checked ? 0 : columnsSpin.value
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: 500
            QQC2.ToolTip.text: page.tr("Fits the grid to the available space. Uncheck to pick a fixed count.")
            }

            QQC2.SpinBox {
                id: columnsSpin

                enabled: !autoColumns.checked
                from: 2
                to: 12

                value: page.cfg_columns > 0 ? page.cfg_columns : 8
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: 500
            QQC2.ToolTip.text: page.tr("Fits the grid to the available space. Uncheck to pick a fixed count.")
                onValueModified: {
                    if (!autoColumns.checked) {
                        page.cfg_columns = value;
                    }
                }
            }

            Binding {
                target: autoColumns
                property: "checked"
                value: page.cfg_columns === 0
                restoreMode: Binding.RestoreBindingOrValue
            }
        }

        RowLayout {
            Kirigami.FormData.label: page.tr("Rows:")

            QQC2.CheckBox {
                id: autoRows

                text: page.tr("Auto")
                onClicked: page.cfg_rows = checked ? 0 : rowsSpin.value
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: 500
            QQC2.ToolTip.text: page.tr("Fits the grid to the available space. Uncheck to pick a fixed count.")
            }

            QQC2.SpinBox {
                id: rowsSpin

                enabled: !autoRows.checked
                from: 2
                to: 12

                value: page.cfg_rows > 0 ? page.cfg_rows : 5
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: 500
            QQC2.ToolTip.text: page.tr("Fits the grid to the available space. Uncheck to pick a fixed count.")
                onValueModified: {
                    if (!autoRows.checked) {
                        page.cfg_rows = value;
                    }
                }
            }

            Binding {
                target: autoRows
                property: "checked"
                value: page.cfg_rows === 0
                restoreMode: Binding.RestoreBindingOrValue
            }
        }

        RowLayout {
            Kirigami.FormData.label: page.tr("Folder columns:")

            QQC2.CheckBox {
                id: autoFolderColumns

                text: page.tr("Auto")
                onClicked: page.cfg_folderColumns = checked ? 0 : folderColumnsSpin.value
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: 500
            QQC2.ToolTip.text: page.tr("Fits the folder panel to its contents. Uncheck to pick a fixed count.")
            }

            QQC2.SpinBox {
                id: folderColumnsSpin

                enabled: !autoFolderColumns.checked
                from: 2
                to: 8

                value: page.cfg_folderColumns > 0 ? page.cfg_folderColumns : 5
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: 500
            QQC2.ToolTip.text: page.tr("Fits the folder panel to its contents. Uncheck to pick a fixed count.")
                onValueModified: {
                    if (!autoFolderColumns.checked) {
                        page.cfg_folderColumns = value;
                    }
                }
            }

            Binding {
                target: autoFolderColumns
                property: "checked"
                value: page.cfg_folderColumns === 0
                restoreMode: Binding.RestoreBindingOrValue
            }
        }

        RowLayout {
            Kirigami.FormData.label: page.tr("Folder rows:")

            QQC2.CheckBox {
                id: autoFolderRows

                text: page.tr("Auto")
                onClicked: page.cfg_folderRows = checked ? 0 : folderRowsSpin.value
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: 500
            QQC2.ToolTip.text: page.tr("Fits the folder panel to its contents. Uncheck to pick a fixed count.")
            }

            QQC2.SpinBox {
                id: folderRowsSpin

                enabled: !autoFolderRows.checked
                from: 2
                to: 8

                value: page.cfg_folderRows > 0 ? page.cfg_folderRows : 3
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: 500
            QQC2.ToolTip.text: page.tr("Fits the folder panel to its contents. Uncheck to pick a fixed count.")
                onValueModified: {
                    if (!autoFolderRows.checked) {
                        page.cfg_folderRows = value;
                    }
                }
            }

            Binding {
                target: autoFolderRows
                property: "checked"
                value: page.cfg_folderRows === 0
                restoreMode: Binding.RestoreBindingOrValue
            }
        }

        Item {
            Kirigami.FormData.isSection: true
        }

        RowLayout {
            Kirigami.FormData.label: page.tr("Background opacity:")

            QQC2.Slider {
                id: opacitySlider

                Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                from: 0
                to: 100
                stepSize: 10
                snapMode: QQC2.Slider.SnapAlways
            }

            PlasmaComponents3.Label {
                text: Math.round(opacitySlider.value) + "%"
            }
        }

        Item {
            Kirigami.FormData.isSection: true
        }

        QQC2.Button {
            Kirigami.FormData.label: page.tr("Reset:")
            text: page.tr("Reset all settings")
            onClicked: {
                page.cfg_folders = "[]";
                page.cfg_gridOrder = "[]";
                page.cfg_columns = 0;
                page.cfg_rows = 0;
                page.cfg_folderColumns = 5;
                page.cfg_folderRows = 3;
                page.cfg_showLabels = true;
                page.cfg_backgroundOpacity = 50;
                page.cfg_powerButtonStyle = 0;
                page.cfg_icon = "start-here-kde";
                page.cfg_useCustomButtonImage = false;
                page.cfg_customButtonImage = "";
                page.cfg_enableAnimations = true;
            }
        }

        QQC2.ComboBox {
            id: powerButtonStyleCombo

            Kirigami.FormData.label: page.tr("Power buttons:")
            model: [page.tr("Icons only"), page.tr("Icons and text")]
            currentIndex: page.cfg_powerButtonStyle
            onActivated: page.cfg_powerButtonStyle = index
        }

        QQC2.CheckBox {
            id: showLabelsCheck

            Kirigami.FormData.label: page.tr("Appearance:")

            text: page.tr("Show application names")
        }

        QQC2.CheckBox {
            id: animationsCheck

            text: page.tr("Animate the grid when it opens")
        }
    }
}
