/*
    SPDX-FileCopyrightText: 2026 App Grid contributors

    SPDX-License-Identifier: GPL-2.0-or-later

    Application grid shown in a frameless maximized window owned by the
    plasmoid; the window stays below the panels and asks KWin for blur.
*/

import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQml.Models

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.private.sessions as Sessions
import org.kde.ksvg as KSvg
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasmoid

import "i18n.js" as I18n

// Phase 0 prototype (branch phase0-plain-window): a plain frameless
// maximized Window replaces Kicker.DashboardWindow. Maximized respects
// panel struts in KWin, so the real desktop panel stays visible above
// the grid - the way GNOME's overview leaves its bar alone. Roll back:
// git checkout master && redeploy.
Window {
    id: window

    // Expand-from-the-panel animation: content grows out of the panel icon.
    property point openOrigin: Qt.point(width / 2, height / 2)
    property real openAnim: 1

    Behavior on openAnim {
        NumberAnimation {
            duration: Plasmoid.configuration.enableAnimations ? 260 : 0
            easing.type: Easing.OutCubic
        }
    }

    function openFrom(origin) {
        if (!visible) {
            window.openOrigin = origin ?? Qt.point(window.width / 2, window.height / 2);
            window.openAnim = 0;
            window.toggle();
            Qt.callLater(function() {
                window.openAnim = 1;
            });
        } else {
            window.toggle();
        }
    }

    function toggle() {
        // Drive visibility alone: assigning it shows/hides the window, and
        // mixing imperative visible/visibility assignments trips Qt's
        // conflicting-properties warning.
        if (window.visible) {
            window.visibility = Window.Hidden;
        } else {
            window.visibility = Window.Maximized;
            window.requestActivate();
        }
    }

    flags: Qt.Window | Qt.FramelessWindowHint
    visibility: Window.Hidden

    function tr(text) {
        return I18n.t(text, Qt.locale().name);
    }

    required property var appsModel

    // ----- application data -------------------------------------------------
    property var appList: []
    property var menuGroupModel: []
    property var menuGroupsByIndex: []
    property int activeCategoryIndex: -1
    property var folderList: []
    // Manual grid order: ids of grid applications, empty = alphabetical.
    property var gridOrder: []

    property var pages: []
    property var searchResults: []
    property string query: ""

    // ----- transient UI state ----------------------------------------------
    property var openFolder: null
    // Leaving the folder view always drops any in-progress inline rename.
    onOpenFolderChanged: {
        if (window.openFolder === null) {
            window.renameEntry = null;
        }
        if (!window.visible) {
            return;
        }
        if (window.openFolder !== null) {
            folderGrid.forceActiveFocus();
        } else {
            searchField.forceActiveFocus();
        }
    }
    property var folderApps: []
    property var renameEntry: null
    property string renameText: ""
    // When inline rename ends, hand focus back to the panel grid, so stray
    // keystrokes never drift into the search field behind.
    onRenameEntryChanged: {
        if (window.renameEntry === null && window.openFolder !== null) {
            folderGrid.forceActiveFocus();
        }
    }
    property bool wasActive: false

    // Custom drag state (the platform drag is unreliable inside a
    // DashboardWindow on Wayland, so the grid draws its own drag ghost).
    property var dragEntry: null
    property point dragPos: Qt.point(0, 0)
    // Ghost position: identical to dragPos while dragging, but a finished drop
    // can fly it to the landing cell (settle) before hiding.
    property point ghostPos: Qt.point(0, 0)
    property var settleEntry: null
    property bool settleActive: false
    readonly property var ghostEntry: window.dragEntry !== null ? window.dragEntry : window.settleEntry
    readonly property string movingId: window.dragEntry !== null ? window.dragEntry.id
        : (window.settleEntry !== null ? window.settleEntry.id : "")

    Behavior on ghostPos {
        enabled: window.settleActive
        NumberAnimation {
            duration: 150
            easing.type: Easing.OutCubic
        }
    }
    property string dropTargetId: ""
    property bool dragEdgeLeft: false
    property bool dragEdgeRight: false
    property int folderScrollDir: 0
    // Live gap reflow (GNOME): flat cell index the drag came from and the
    // gap index in the "source removed" array the ghost will land in.
    property int dragSrcFlat: -1
    property int dragGap: -1
    // Folder-aware preview: old flat cell index -> landing cell index,
    // computed with the same rules the committed layout will use.
    // null = naive flat shift (correct for folder sources, which re-pin).
    property var previewMap: null
    property int folderSrcIdx: -1
    property int folderGap: -1
    // Which side the folder gap currently hangs on (hysteresis state).
    property bool folderGapGoLeft: true
    // Velocity tilt of the drag ghost.
    property real dragTilt: 0
    property real lastMoveAt: 0
    property real lastMoveX: 0

    property bool pagesDirty: false
    property bool slotsConverted: false
    property int folderSeq: 0
    property var menuItems: []
    property var menuTargetEntry: null
    property string menuTargetFolderId: ""
    // True while a context-menu action is running: those must not dismiss
    // the launcher by themselves.
    property bool menuActionActive: false


    readonly property bool searching: window.query.length > 0
    // GNOME semantics: starting a search leaves the folder view behind.
    onSearchingChanged: {
        if (window.searching && window.openFolder !== null) {
            window.openFolder = null;
        }
    }
    readonly property string folderDefaultName: window.tr("Folder")


    // ----- layout -----------------------------------------------------------
    // GNOME's adaptive grid: try 96 -> 64 -> 48 -> 32 and keep the largest
    // size that still fits at least 3x3 cells in the available area.
    readonly property var iconSizeCandidates: [96, 64, 48, 32]
    readonly property int gridSpacing: Math.round(Kirigami.Units.gridUnit * 2.6)
    readonly property int labelSpace: Plasmoid.configuration.showLabels
        ? Math.round(Kirigami.Units.gridUnit * 2.6) : 0

    function gnomeGrid(availableWidth, availableHeight) {
        const spacing = window.gridSpacing;
        const minColumns = 3;
        const minRows = 3;
        let fallback = null;

        for (const size of window.iconSizeCandidates) {
            const columns = Math.floor((availableWidth + spacing) / (size + spacing));
            const rows = Math.floor((availableHeight + spacing) / (size + spacing + window.labelSpace));
            fallback = { size: size, columns: columns, rows: rows };
            if (columns >= minColumns && rows >= minRows) {
                break;
            }
        }

        return fallback;
    }
    readonly property var gridMetrics: window.gnomeGrid(window.availableGridWidth, window.availableGridHeight)
    readonly property int iconSize: window.gridMetrics.size
    readonly property bool useCustomButtonImage: Plasmoid.configuration.useCustomButtonImage
        && Plasmoid.configuration.customButtonImage.length > 0

    readonly property int configuredColumns: Plasmoid.configuration.columns
    readonly property int configuredRows: Plasmoid.configuration.rows

    // Natural cell size: the grid keeps this size and is centred as a block
    // instead of stretching its columns across the whole screen. The width
    // leaves real breathing room around the icon so labels rarely wrap, and
    // the height reserves two full label lines - one-line reservation made
    // wrapped rows collide with the row below.
    readonly property int columns: configuredColumns > 0
        ? Math.max(1, Math.min(24, configuredColumns))
        : Math.max(1, Math.min(7, window.gridMetrics.columns))
    readonly property int rows: configuredRows > 0
        ? Math.max(1, Math.min(12, configuredRows))
        : Math.max(1, Math.min(4, window.gridMetrics.rows))
    readonly property int cellWidth: Math.max(window.iconSize + Kirigami.Units.smallSpacing * 2,
        Math.floor(pageArea.width / window.columns))
    readonly property int cellHeight: Math.max(window.iconSize + window.labelSpace + window.gridSpacing,
        Math.floor(pageArea.height / window.rows))

    // ---- panel-aware insets -------------------------------------------------
    // Panels that "can cover windows" reserve no strut: the maximized window
    // spans the full screen and the edge columns sit underneath them. Use the
    // containment's available rect, but apply the correction per axis: if the
    // window is already shorter than the screen (top/bottom struts did their
    // job) we must still inset horizontally for a side panel, and vice versa.
    property var panelSource: null

    readonly property var panelInsets: {
        const none = { left: 0, top: 0, right: 0, bottom: 0 };

        if (!panelSource) {
            return none;
        }

        const avail = panelSource.availableScreenRect;
        const full = panelSource.screenGeometry;
        if (!avail || !full || full.width <= 0 || avail.width <= 0) {
            return none;
        }

        // Avoid side panels and a bottom panel; the top bar is intentionally
        // left alone (the user does not want the grid pushed down for it).
        const needHorizontal = window.width >= full.width - 4;
        const needVertical = window.height >= full.height - 4;

        return {
            left: needHorizontal ? Math.max(0, avail.x - full.x) : 0,
            top: 0,
            right: needHorizontal ? Math.max(0, (full.x + full.width) - (avail.x + avail.width)) : 0,
            bottom: needVertical
                ? Math.max(0, (full.y + full.height) - (avail.y + avail.height)) : 0
        };
    }
    readonly property int availableGridWidth: pageArea.width
    readonly property int availableGridHeight: pageArea.height
    readonly property int gridWidth: window.columns * window.cellWidth
    // Left offset of the centred grid block inside the page area, used to
    // align the search field with the first grid column.
    readonly property bool powerButtonsWithText: Plasmoid.configuration.powerButtonStyle === 1
        && content.width > Kirigami.Units.gridUnit * 55
    readonly property int gridLeftInset: Math.max(0,
        Math.round((pageArea.width - Math.min(window.availableGridWidth, window.gridWidth)) / 2))
    readonly property int gridRightInset: Math.max(0,
        Math.round((pageArea.width - Math.min(window.availableGridWidth, window.gridWidth)) / 2))
    readonly property int gridHeight: window.rows * window.cellHeight
    readonly property int pageCapacity: Math.max(1, window.columns * window.rows)

    // Transparent window: the scrim below paints a translucent theme-colored
    // layer; KWin blur behind arrives in Phase 2 via the C++ plugin.
    color: "transparent"

    onVisibleChanged: {
        if (visible) {
            // Re-assert blur behind on every show (upstream does the same);
            // the request needs a live platform surface.
            if (syncHelpers.item) { syncHelpers.item.adopt(window); }
            window.wasActive = false;
            window.requestActivate();
            window.openFolder = null;
            window.renameEntry = null;
            searchField.text = "";
            searchField.forceActiveFocus();
            // Keep the page the user was on; only clamp if it disappeared.
            if (pager.count > 0 && pager.currentIndex >= pager.count) {
                pager.currentIndex = pager.count - 1;
            }
            // GNOME shows no selection until the grid is used; clear any
            // highlight left over from the previous session.
            for (let i = 0; i < pager.count; ++i) {
                const item = pager.itemAt(i);
                if (item && item.clearSelection) {
                    item.clearSelection();
                }
            }
        }
    }


    onActiveChanged: {
        if (active) {
            window.wasActive = true;
        } else if (window.wasActive && visible && !contextMenu.visible) {
            // Panel clicks can briefly take focus away right after the window
            // opens; wait a moment and only close if focus stayed elsewhere.
            closeGuard.restart();
        }
    }

    Timer {
        id: closeGuard

        interval: 220
        repeat: false
        onTriggered: {
            if (!window.active && window.wasActive && window.visible && !contextMenu.visible) {
                window.wasActive = false;
                window.close();
            }
        }
    }

    // =======================================================================
    //  Application data helpers
    // =======================================================================
    function rebuildMenuGroups() {
        const present = {};
        for (const app of window.appList) {
            present[app.id] = true;
        }

        // Localised labels for the categories that have one; unknown
        // categories still show up with their raw name.
        const labels = {
            "Office": window.tr("Office"),
            "Development": window.tr("Development"),
            "Graphics": window.tr("Graphics"),
            "AudioVideo": window.tr("Sound & Video"),
            "Network": window.tr("Internet"),
            "Game": window.tr("Games"),
            "Education": window.tr("Education"),
            "System": window.tr("System"),
            "Utility": window.tr("Utilities"),
            "Settings": window.tr("Settings"),
            "Accessibility": window.tr("Accessibility"),
            "Science": window.tr("Science"),
            "Engineering": window.tr("Engineering"),
            "X-Wine": "Wine",
            "X-WayDroid-App": "Waydroid"
        };
        const icons = {
            "Office": "applications-office-symbolic",
            "Development": "applications-development-symbolic",
            "Graphics": "applications-graphics-symbolic",
            "AudioVideo": "applications-multimedia-symbolic",
            "Network": "applications-internet-symbolic",
            "Game": "applications-games-symbolic",
            "Education": "applications-education-symbolic",
            "System": "applications-system-symbolic",
            "Utility": "applications-utilities-symbolic",
            "Settings": "preferences-system-symbolic",
            "Accessibility": "preferences-desktop-accessibility-symbolic",
            "Science": "applications-science-symbolic",
            "Engineering": "applications-engineering-symbolic",
            "X-Wine": "wine",
            "X-WayDroid-App": "waydroid"
        };
        const ignored = ["Qt", "KDE", "GTK", "GNOME", "Plasma", "Core", "ConsoleOnly"];

        const categoriesById = syncHelpers.item ? syncHelpers.item.categoryMap() : ({});
        const buckets = {};
        const order = [];

        for (const app of window.appList) {
            if (!present[app.id]) {
                continue;
            }
            for (const category of (categoriesById[app.id] ?? [])) {
                if (!category || ignored.indexOf(category) !== -1) {
                    continue;
                }
                // Only top-level categories: the spec's main set plus the
                // Wine/Waydroid markers. Sub-categories such as 2DGraphics,
                // BoardGame or Calculator would flood the list.
                if (labels[category] === undefined) {
                    continue;
                }
                const bucket = buckets[category];
                if (bucket === undefined) {
                    buckets[category] = [app.id];
                    order.push(category);
                } else if (bucket.indexOf(app.id) === -1) {
                    bucket.push(app.id);
                }
            }
        }

        order.sort((a, b) => {
            const nameA = labels[a] ?? a;
            const nameB = labels[b] ?? b;
            return nameA.localeCompare(nameB);
        });

        const byIndex = [];
        const names = [window.tr("All Applications")];
        for (const category of order) {
            byIndex.push({
                key: category,
                name: labels[category] ?? category,
                icon: icons[category] ?? "application-x-executable",
                ids: buckets[category]
            });
            names.push(labels[category] ?? category);
        }

        window.menuGroupsByIndex = byIndex;
        window.menuGroupModel = names;

        if (window.activeCategoryIndex >= byIndex.length) {
            window.activeCategoryIndex = -1;
        }
    }

    function rebuildAppList() {
        const items = appItems.items;
        const list = [];

        for (let i = 0; i < items.count; ++i) {
            const entry = items.get(i);
            const data = entry.model;
            if (!data) {
                continue;
            }

            let id = data.favoriteId ? String(data.favoriteId) : "";
            if (id.length === 0) {
                id = data.url ? String(data.url) : ("row-" + entry.index);
            }

            let actions = [];
            try {
                actions = data.actionList ?? [];
            } catch (error) {
                actions = [];
            }

            list.push({
                row: i,
                id: id,
                name: (data.display ?? "").toString(),
                icon: (data.decoration ?? "").toString(),
                description: (data.description ?? "").toString(),
                actions: actions
            });
        }

        window.appList = list;
        window.rebuildMenuGroups();
        window.rebuildPages();
    }


    function freshActions(entry) {
        const items = appItems.items;
        if (entry && entry.row >= 0 && entry.row < items.count) {
            const data = items.get(entry.row).model;
            if (data && data.actionList) {
                return data.actionList;
            }
        }
        return (entry && entry.actions) ? entry.actions : [];
    }

    function rowForEntryId(id) {
        const items = appItems.items;
        for (let i = 0; i < items.count; ++i) {
            const data = items.get(i).model;
            if (!data) {
                continue;
            }
            const currentId = data.favoriteId
                ? String(data.favoriteId)
                : (data.url ? String(data.url) : ("row-" + i));
            if (currentId === id) {
                return i;
            }
        }
        return -1;
    }

    function appById(id) {
        for (const app of window.appList) {
            if (app.id === id) {
                return app;
            }
        }
        return null;
    }

    function appEntry(app) {
        return {
            kind: "app",
            id: app.id,
            row: app.row,
            name: app.name,
            icon: app.icon,
            description: app.description,
            actions: app.actions ?? []
        };
    }

    function folderEntry(folder) {
        const previews = [];
        for (const id of folder.apps) {
            const app = window.appById(id);
            if (app) {
                previews.push(app.icon);
            }
            if (previews.length === 4) {
                break;
            }
        }

        return {
            kind: "folder",
            id: folder.id,
            name: folder.name,
            icon: previews.length > 0 ? previews[0] : "folder",
            previewIcons: previews
        };
    }

    function rebuildPages() {
        // Rebuilding the pages destroys the delegates, which would cancel the
        // drag and leave the ghost stuck. Defer until the drop is finished.
        if (window.dragEntry !== null) {
            window.pagesDirty = true;
            return;
        }

        if (window.appList.length === 0) {
            return;
        }

        // Before the first layout pass pageArea is 0x0, which would make the
        // page capacity one and produce one page (and one dot) per app. Wait
        // for a real geometry; onPageCapacityChanged rebuilds afterwards.
        if (pageArea.width <= 0 || pageArea.height <= 0) {
            return;
        }

        const memberIds = {};
        for (const folder of window.folderList) {
            for (const id of folder.apps) {
                memberIds[id] = true;
            }
        }

        let apps = window.appList
            .filter(app => !memberIds[app.id])
            .sort((a, b) => a.name.localeCompare(b.name));
        let folders = window.folderList.slice()
            .sort((a, b) => a.name.localeCompare(b.name));

        if (window.activeCategoryIndex >= 0) {
            const group = window.menuGroupsByIndex[window.activeCategoryIndex];
            const allowed = {};
            for (const id of (group ? group.ids : [])) {
                allowed[id] = true;
            }
            apps = apps.filter(app => allowed[app.id]);
            folders = [];
        }

        // One-shot migration from the old model (folders pinned to absolute
        // slots): recreate the current flat order and store it as the unified
        // gridOrder, then forget the slots.
        if (window.activeCategoryIndex < 0 && !window.slotsConverted
                && window.folderList.some(folder => Number.isFinite(folder.slot))) {
            const appById = {};
            for (const app of apps) {
                appById[app.id] = app;
            }

            const legacyCells = new Array(apps.length + folders.length).fill(null);
            const ranked = window.gridOrder.length > 0
                ? apps.slice().sort((a, b) => {
                    const ia = window.gridOrder.indexOf(a.id);
                    const ib = window.gridOrder.indexOf(b.id);
                    if (ia === -1 && ib === -1) return a.name.localeCompare(b.name);
                    if (ia === -1) return 1;
                    if (ib === -1) return -1;
                    return ia - ib;
                })
                : apps;

            for (const folder of folders) {
                let slot = Number.isFinite(folder.slot)
                    ? Math.max(0, Math.min(folder.slot, legacyCells.length - 1))
                    : legacyCells.length - 1;
                while (slot < legacyCells.length && legacyCells[slot] !== null) {
                    ++slot;
                }
                if (slot >= legacyCells.length) {
                    slot = legacyCells.findIndex(cell => cell === null);
                    if (slot === -1) continue;
                }
                legacyCells[slot] = folder;
            }

            let appIndex = 0;
            for (let i = 0; i < legacyCells.length; ++i) {
                if (legacyCells[i] === null && appIndex < ranked.length) {
                    legacyCells[i] = ranked[appIndex++];
                }
            }

            window.gridOrder = legacyCells.filter(Boolean).map(entry => entry.id);
            window.saveGridOrder();
            window.folderList = window.folderList.map(folder => ({
                id: folder.id,
                name: folder.name,
                apps: folder.apps,
                anchor: folder.anchor
            }));
            window.saveFolders();
            window.slotsConverted = true;
        }

        // GNOME's model: apps and folders live in one manual order list.
        // Entries that were never placed (or arrived later) are appended
        // alphabetically at the end.
        const folderById = {};
        for (const folder of folders) {
            folderById[folder.id] = folder;
        }
        const appById = {};
        for (const app of apps) {
            appById[app.id] = app;
        }

        const listed = {};
        const entries = [];

        if (window.gridOrder.length > 0) {
            for (const id of window.gridOrder) {
                if (listed[id]) {
                    continue;
                }

                if (folderById[id]) {
                    listed[id] = true;
                    entries.push(window.folderEntry(folderById[id]));
                } else if (appById[id]) {
                    listed[id] = true;
                    entries.push(window.appEntry(appById[id]));
                }
            }
        }

        for (const app of apps) {
            if (!listed[app.id]) {
                entries.push(window.appEntry(app));
            }
        }
        for (const folder of folders) {
            if (!listed[folder.id]) {
                entries.push(window.folderEntry(folder));
            }
        }

        if (window.gridOrder.length === 0) {
            entries.sort((a, b) => a.name.localeCompare(b.name));
        }

        const result = [];
        if (entries.length === 0) {
            result.push([]);
        }
        for (let i = 0; i < entries.length; i += window.pageCapacity) {
            result.push(entries.slice(i, i + window.pageCapacity));
        }

        const keep = Math.max(0, Math.min(pager.currentIndex, result.length - 1));
        window.pages = result;
        Qt.callLater(() => {
            if (pager.count > 0) {
                pager.currentIndex = Math.min(keep, pager.count - 1);
            }
            pager.refreshCurrentItem();
        });

    }






    function applySearch(text) {
        window.query = text.trim();
        if (window.query.length === 0) {
            window.searchResults = [];
            return;
        }

        const needle = window.query.toLowerCase();
        let pool = window.appList;

        if (window.activeCategoryIndex >= 0) {
            const group = window.menuGroupsByIndex[window.activeCategoryIndex];
            const allowed = {};
            for (const id of (group ? group.ids : [])) {
                allowed[id] = true;
            }
            pool = pool.filter(app => allowed[app.id]);
        }

        window.searchResults = pool
            .filter(app => app.name.toLowerCase().indexOf(needle) !== -1
                || app.description.toLowerCase().indexOf(needle) !== -1)
            .map(window.appEntry);
    }

    // =======================================================================
    //  Favorites and folders
    // =======================================================================
    function saveFolders() {
        Plasmoid.configuration.folders = JSON.stringify(window.folderList);
    }

    function loadFolders() {
        try {
            const parsed = JSON.parse(Plasmoid.configuration.folders ?? "[]");
            window.folderList = Array.isArray(parsed) ? parsed : [];
        } catch (error) {
            window.folderList = [];
        }
        window.rebuildPages();
    }

    function loadGridOrder() {
        try {
            const parsed = JSON.parse(Plasmoid.configuration.gridOrder ?? "[]");
            window.gridOrder = Array.isArray(parsed) ? parsed : [];
        } catch (error) {
            window.gridOrder = [];
        }
    }

    function saveGridOrder() {
        Plasmoid.configuration.gridOrder = JSON.stringify(window.gridOrder);
    }

    // Move any cell (folder or application) to a flat position in the grid.
    // Both kinds share one order list, so the committed layout equals exactly
    // what the live gap preview showed.
    function commitLayoutMove(id, gap) {
        const flat = [];
        for (let p = 0; p < window.pages.length; ++p) {
            const cells = window.pages[p];
            if (!Array.isArray(cells)) {
                continue;
            }
            for (const c of cells) {
                if (c) {
                    flat.push(c);
                }
            }
        }

        const from = flat.findIndex(e => e && e.id === id);
        if (from === -1) {
            return;
        }

        const moved = flat.splice(from, 1)[0];
        const to = gap < 0 ? flat.length : Math.max(0, Math.min(gap, flat.length));
        flat.splice(to, 0, moved);

        window.gridOrder = flat.map(entry => entry.id);
        window.saveGridOrder();
        window.pagesDirty = true;
    }

    function moveWithinFolder(folderId, sourceId, targetId, before) {
        const folder = window.folderList.find(f => f.id === folderId);
        if (!folder) {
            return;
        }

        const apps = folder.apps.slice();
        const from = apps.indexOf(sourceId);
        if (from === -1) {
            return;
        }
        apps.splice(from, 1);

        let to = apps.length;
        if (targetId) {
            const ti = apps.indexOf(targetId);
            if (ti !== -1) {
                to = before ? ti : ti + 1;
            }
        }
        apps.splice(to, 0, sourceId);

        window.folderList = window.folderList.map(f => f.id === folderId
            ? { id: f.id, name: f.name, apps: apps, anchor: f.anchor }
            : f);
        window.saveFolders();

        // Deferred to the settle timer while the drop animation flies.
        if (window.dragEntry === null && window.settleEntry === null) {
            window.refreshFolderView();
        }
    }

    function removeFromFolders(id) {
        let changed = false;
        const next = [];

        for (const folder of window.folderList) {
            if (folder.apps.indexOf(id) !== -1) {
                changed = true;
                const apps = folder.apps.filter(x => x !== id);
                if (apps.length > 0) {
                    next.push({ id: folder.id, name: folder.name, apps: apps, anchor: folder.anchor });
                }
            } else {
                next.push(folder);
            }
        }

        if (changed) {
            window.folderList = next;
            window.saveFolders();
        }
    }

    function createFolder(idA, idB) {
        if (idA === idB) {
            return;
        }

        window.removeFromFolders(idA);
        window.removeFromFolders(idB);

        const flat = window.flatCells();
        const targetIndex = flat.findIndex(entry => entry.id === idB);

        let order = window.gridOrder.length > 0
            ? window.gridOrder.slice()
            : flat.map(entry => entry.id);
        order = order.filter(id => id !== idA && id !== idB);

        const folderId = "folder-" + Date.now().toString(36) + "-" + (++window.folderSeq);
        const insertAt = targetIndex < 0
            ? order.length
            : Math.max(0, Math.min(targetIndex, order.length));
        order.splice(insertAt, 0, folderId);

        window.folderList = window.folderList.concat([{
            id: folderId,
            name: window.folderDefaultName,
            apps: [idA, idB],
            anchor: idB
        }]);
        window.gridOrder = order;
        window.saveGridOrder();
        window.saveFolders();
    }

    function createFolderFromApp(appId) {
        window.removeFromFolders(appId);

        const flat = window.flatCells();
        const appIndex = flat.findIndex(entry => entry.id === appId);
        let order = window.gridOrder.length > 0
            ? window.gridOrder.slice()
            : flat.map(entry => entry.id);
        order = order.filter(id => id !== appId);

        const folderId = "folder-" + Date.now().toString(36) + "-" + (++window.folderSeq);
        const insertAt = appIndex < 0
            ? order.length
            : Math.max(0, Math.min(appIndex, order.length));
        order.splice(insertAt, 0, folderId);

        window.folderList = window.folderList.concat([{
            id: folderId,
            name: window.folderDefaultName,
            apps: [appId],
            anchor: appId
        }]);
        window.gridOrder = order;
        window.saveGridOrder();
        window.saveFolders();
        window.rebuildPages();
    }

    function addToFolder(folderId, appId) {
        window.removeFromFolders(appId);

        window.folderList = window.folderList.map(folder => {
            if (folder.id !== folderId) {
                return folder;
            }
            return {
                id: folder.id,
                name: folder.name,
                apps: folder.apps.concat([appId]),
                anchor: folder.anchor
            };
        });
        window.saveFolders();

        if (window.gridOrder.length > 0) {
            window.gridOrder = window.gridOrder.filter(id => id !== appId);
            window.saveGridOrder();
        }
    }

    function removeFromFolder(folderId, appId) {
        window.folderList = window.folderList.map(folder => {
            if (folder.id !== folderId) {
                return folder;
            }
            return {
                id: folder.id,
                name: folder.name,
                apps: folder.apps.filter(id => id !== appId),
                anchor: folder.anchor
            };
        }).filter(folder => folder.apps.length > 0);
        window.saveFolders();

        if (window.gridOrder.length > 0) {
            const order = window.gridOrder.filter(id => id !== appId);
            const index = order.indexOf(folderId);
            order.splice(index >= 0 ? index + 1 : order.length, 0, appId);
            window.gridOrder = order;
            window.saveGridOrder();
        }

        // While a drop settle flight is running the refresh waits for the
        // settle timer, so the shuffle happens after the ghost lands.
        if (window.dragEntry === null && window.settleEntry === null
                && window.openFolder && window.openFolder.id === folderId) {
            window.refreshFolderView();
        }
        // A freed application must return to the grid. rebuildPages() defers
        // itself (pagesDirty) while a drag is still in flight, so calling it
        // straight from endDrag is safe.
        window.rebuildPages();
    }

    function deleteFolder(folderId) {
        window.folderList = window.folderList.filter(folder => folder.id !== folderId);
        window.saveFolders();

        if (window.gridOrder.length > 0) {
            window.gridOrder = window.gridOrder.filter(id => id !== folderId);
            window.saveGridOrder();
        }
        if (window.openFolder && window.openFolder.id === folderId) {
            window.openFolder = null;
        }
    }

    function renameFolder(folderId, name) {
        const trimmed = name.trim();
        if (trimmed.length === 0) {
            return;
        }

        window.folderList = window.folderList.map(folder => {
            if (folder.id !== folderId) {
                return folder;
            }
            return {
                id: folder.id,
                name: trimmed,
                apps: folder.apps,
                anchor: folder.anchor
            };
        });
        window.saveFolders();

        // openFolder references the previous object; re-point it so the
        // panel header shows the new name at once.
        if (window.openFolder && window.openFolder.id === folderId) {
            window.refreshFolderView();
        }
    }

    function refreshFolderView() {
        if (!window.openFolder) {
            window.folderApps = [];
            return;
        }

        const folder = window.folderList.find(f => f.id === window.openFolder.id);
        if (!folder) {
            window.openFolder = null;
            window.folderApps = [];
            return;
        }

        window.openFolder = folder;
        window.folderApps = folder.apps.map(window.appById).filter(Boolean).map(window.appEntry);
    }

    function openFolderView(folder) {
        // GNOME blurs the overview behind the folder card; the launcher window
        // already has KWin blur behind it, so fade the grid out and let the
        // compositor do the blur.
        window.openFolder = folder;
        window.refreshFolderView();
    }

    // =======================================================================
    //  Actions
    // =======================================================================
    function activateEntry(entry) {
        if (!entry) {
            return;
        }

        if (entry.kind === "folder") {
            window.openFolderView(entry);
            return;
        }

        const row = window.rowForEntryId(entry.id);
        window.appsModel.trigger(row >= 0 ? row : entry.row, "", null);
        if (!window.menuActionActive) {
            window.close();
        }
    }

    function activateResult(row) {
        window.appsModel.trigger(row, "", null);
        window.close();
    }

    function beginDrag(entry) {
        window.dragEntry = entry;
        window.dropTargetId = "";
        window.dragEdgeLeft = false;
        window.dragEdgeRight = false;
        // A fresh grab interrupts any in-flight settle from the previous drop.
        window.settleEntry = null;
        window.settleActive = false;
        settleTimer.stop();
        window.dragTilt = 0;
        window.lastMoveAt = Date.now();
        window.lastMoveX = -1;
        window.dragGap = -1;
        window.folderGap = -1;
        window.folderGapGoLeft = true;
        window.previewMap = null;

        if (window.openFolder !== null) {
            window.folderSrcIdx = window.folderApps.findIndex(e => e && e.id === entry.id);
            window.dragSrcFlat = -1;
        } else {
            window.dragSrcFlat = window.flatIndexOf(entry.id);
            window.folderSrcIdx = -1;
        }
    }

    function flatIndexOf(id) {
        let i = 0;
        for (let p = 0; p < window.pages.length; ++p) {
            const cells = window.pages[p];
            if (!Array.isArray(cells)) {
                continue;
            }
            for (const c of cells) {
                if (c && c.id === id) {
                    return i;
                }
                ++i;
            }
        }
        return -1;
    }

    function flatCellPos(f) {
        const local = f - Math.floor(f / window.pageCapacity) * window.pageCapacity;
        return Qt.point((local % window.columns) * window.cellWidth,
                        Math.floor(local / window.columns) * window.cellHeight);
    }

    function flatCells() {
        const flat = [];
        for (let p = 0; p < window.pages.length; ++p) {
            const cells = window.pages[p];
            if (!Array.isArray(cells)) {
                continue;
            }
            for (const c of cells) {
                if (c) {
                    flat.push(c);
                }
            }
        }
        return flat;
    }

    // Flat gap index (source-removed space) for a hit cell.
    function gapFromHit(hf, side) {
        const src = window.dragSrcFlat;
        return side === "left"
            ? (hf <= src ? hf : hf - 1)
            : (hf < src ? hf + 1 : hf);
    }

    // Clamp a gap to the number of remaining slots.
    function rankForGap(gap, src) {
        const length = Math.max(0, window.flatCells().length - 1);
        return Math.max(0, Math.min(gap, length));
    }

    // Preview map for application drags: folders slide aside too — the gap
    // re-pins them one cell over when it opens before them — and applications
    // land in the free cells in the new app order. The result equals exactly
    // what reorderGridToGap will produce on drop.
    function computePreviewMap() {
        if (window.dragGap < 0 || window.dragSrcFlat < 0) {
            return null;
        }

        const flat = window.flatCells();
        const src = window.dragSrcFlat;
        if (src >= flat.length) {
            return null;
        }

        // Unified model: remove the source, open the gap, then map every old
        // index to its new one. Apps and folders move with the same transform.
        const order = [];
        for (let j = 0; j < flat.length; ++j) {
            if (j !== src) {
                order.push(j);
            }
        }
        order.splice(window.rankForGap(window.dragGap, src), 0, src);

        const map = {};
        for (let newIndex = 0; newIndex < order.length; ++newIndex) {
            map[order[newIndex]] = newIndex;
        }
        return map;
    }


    // Commit a drop at a flat gap in the unified order.
    function reorderGridToGap(sourceId, gap) {
        window.commitLayoutMove(sourceId, gap);
    }


    // Slide amount for grid cell (index, pageIndex) while a gap is open.
    function gridOffset(index, pageIndex) {
        if (window.dragGap < 0 || window.dragSrcFlat < 0 || window.columns <= 0
                || window.openFolder !== null) {
            return Qt.point(0, 0);
        }

        const i = pageIndex * window.pageCapacity + index;
        if (i === window.dragSrcFlat) {
            return Qt.point(0, 0);
        }

        if (window.previewMap === null) {
            return Qt.point(0, 0);
        }

        const mapped = window.previewMap[i];
        const target = mapped === undefined ? i : mapped;

        if (target === i) {
            return Qt.point(0, 0);
        }

        // Never preview-slide an icon across a page boundary: the target
        // cell lives on another page and the position math would wrap it to
        // the opposite corner - the twitching. The committed layout may move
        // it there on drop; the preview just holds still.
        if (Math.floor(i / window.pageCapacity) !== Math.floor(target / window.pageCapacity)) {
            return Qt.point(0, 0);
        }

        const from = window.flatCellPos(i);
        const to = window.flatCellPos(target);
        return Qt.point(to.x - from.x, to.y - from.y);
    }

    // Same for cells inside the open folder panel.
    function folderOffset(index) {
        if (window.folderGap < 0 || window.folderSrcIdx < 0 || index === window.folderSrcIdx) {
            return Qt.point(0, 0);
        }

        let delta = 0;
        if (index < window.folderSrcIdx) {
            delta = (index < window.folderGap) ? 0 : 1;
        } else {
            delta = (index - 1 < window.folderGap) ? -1 : 0;
        }

        if (delta === 0) {
            return Qt.point(0, 0);
        }

        // The folder grid lays out by its own width, not the main grid's
        // column count (the panel is narrower by design). Using window
        // columns here mapped row-crossing shifts to wrong rows - the
        // probabilistic icon twitching.
        const c = Math.max(1, Math.floor(folderGrid.width / folderGrid.cellWidth));
        const fromCol = (index % c) * folderGrid.cellWidth;
        const fromRow = Math.floor(index / c) * folderGrid.cellHeight;
        const t = index + delta;
        const toCol = (t % c) * folderGrid.cellWidth;
        const toRow = Math.floor(t / c) * folderGrid.cellHeight;
        return Qt.point(toCol - fromCol, toRow - fromRow);
    }

    function folderCellCenter(index) {
        const c = Math.max(1, Math.floor(folderGrid.width / folderGrid.cellWidth));
        const corner = folderGrid.mapToItem(content,
            (index % c) * folderGrid.cellWidth,
            Math.floor(index / c) * folderGrid.cellHeight);
        return Qt.point(corner.x + folderGrid.cellWidth / 2, corner.y + folderGrid.cellHeight / 2);
    }

    function beginSettle(pos) {
        if (window.dragEntry === null) {
            return false;
        }
        window.settleEntry = window.dragEntry;
        window.dragEntry = null;
        window.dropTargetId = "";
        window.dragTilt = 0;

        // Clear the reflow preview AND commit the model in the very same
        // frame: cells must go straight from "gap open" to their final
        // layout. Collapsing the preview while the old model lingers one
        // timer tick makes the icons snap back before shuffling again.
        window.dragGap = -1;
        window.dragSrcFlat = -1;
        window.folderGap = -1;
        window.folderSrcIdx = -1;
        window.previewMap = null;

        if (window.pagesDirty) {
            window.pagesDirty = false;
            window.rebuildPages();
        }
        if (window.openFolder !== null) {
            window.refreshFolderView();
        }

        // Land on the source's post-rebuild cell, not on the hint taken from
        // the pre-drop layout.
        const landingId = window.settleEntry.id;
        let landing = pos;
        if (window.openFolder !== null) {
            const fi = window.folderApps.findIndex(e => e && e.id === landingId);
            if (fi >= 0) {
                landing = window.folderCellCenter(fi);
            }
        } else {
            const page = pager.currentItem;
            const li = page ? page.indexOfEntry(landingId) : -1;
            if (li >= 0) {
                landing = page.cellCenter(li);
            }
        }

        window.settleActive = true;
        window.ghostPos = landing;
        settleTimer.restart();
        return true;
    }

    function cellCenterInFolder(index) {
        if (index < 0) {
            return window.dragPos;
        }
        const cell = folderGrid.itemAtIndex(index);
        return cell ? cell.mapToItem(content, cell.width / 2, cell.height / 2) : window.dragPos;
    }

    // Recompute the live gap from the current pointer position. Called when
    // the pointer moves AND when the view shifts under a stationary pointer
    // (auto page switch, folder edge scroll), so the preview never goes stale.
    function refreshGap() {
        if (window.dragEntry === null) {
            return;
        }

        if (window.openFolder !== null) {
            const local = folderGrid.mapFromItem(content, window.dragPos.x, window.dragPos.y);
            const hi = folderGrid.indexAt(local.x, local.y);
            let newFolderGap = -1;

            if (hi >= 0 && hi < window.folderApps.length && window.folderSrcIdx >= 0
                    && hi !== window.folderSrcIdx) {
                const cell = folderGrid.itemAtIndex(hi);
                if (cell) {
                    // Same Schmitt idea: while a gap is open, the left/right
                    // call holds inside a +-8% dead band around the centre.
                    const rel = local.x - (cell.x + folderGrid.cellWidth / 2);
                    const band = window.folderGap >= 0 ? folderGrid.cellWidth * 0.08 : 0;
                    if (rel < -band) {
                        window.folderGapGoLeft = true;
                    } else if (rel > band) {
                        window.folderGapGoLeft = false;
                    }
                }
                newFolderGap = window.folderGapGoLeft
                    ? (hi <= window.folderSrcIdx ? hi : hi - 1)
                    : (hi < window.folderSrcIdx ? hi + 1 : hi);
            }

            if (newFolderGap !== window.folderGap) {
                window.folderGap = newFolderGap;
            }
            return;
        }

        const gridPage = pager.currentItem;
        const hit = gridPage ? gridPage.cellHit(window.dragPos.x, window.dragPos.y, window.dragGap >= 0) : null;
        let newGap = -1;

        if (hit && hit.entry && window.dragEntry && hit.entry.id !== window.dragEntry.id
                && window.dragSrcFlat >= 0) {
            const folderSource = window.dragEntry.kind === "folder";
            // Application sources open the gap on the sides of ANY cell -
            // folder cells included, the app lands in the nearest free slot;
            // the centre keeps merge / make-folder. Folders may be dropped
            // anywhere on a cell.
            const usable = folderSource || hit.side !== "center";

            if (usable) {
                const side = hit.side === "right" ? "right" : "left";
                const hf = pager.currentIndex * window.pageCapacity + hit.index;
                newGap = window.gapFromHit(hf, side);
            }
        }

        if (newGap !== window.dragGap) {
            window.dragGap = newGap;
            window.previewMap = window.computePreviewMap();
        }
    }

    function updateDrag(sceneX, sceneY) {
        if (window.dragEntry === null) {
            return;
        }

        window.dragPos = content.mapFromItem(null, sceneX, sceneY);
        window.ghostPos = window.dragPos;

        // Velocity tilt: horizontal speed bends the ghost, spring back at 0.
        const now = Date.now();
        const dt = Math.max(16, now - window.lastMoveAt);
        window.lastMoveAt = now;
        let vx = 0;
        if (window.lastMoveX >= 0) {
            vx = (sceneX - window.lastMoveX) / dt;
        }
        window.lastMoveX = sceneX;
        window.dragTilt = Math.max(-12, Math.min(12, vx * 6));

        if (window.openFolder !== null) {
            window.dragEdgeLeft = false;
            window.dragEdgeRight = false;

            const local = folderGrid.mapFromItem(content, window.dragPos.x, window.dragPos.y);
            const span = Math.max(0, folderGrid.contentHeight - folderGrid.height);
            const edge = 40;

            if (local.y >= 0 && local.y < edge && folderGrid.contentY > 0) {
                window.folderScrollDir = -1;
            } else if (local.y > folderGrid.height - edge && folderGrid.contentY < span) {
                window.folderScrollDir = 1;
            } else {
                window.folderScrollDir = 0;
            }

            if (window.folderScrollDir !== 0) {
                if (!folderScrollTimer.running) {
                    folderScrollTimer.start();
                }
            } else {
                folderScrollTimer.stop();
            }

            window.refreshGap();
            return;
        }

        window.dragEdgeLeft = window.dragPos.x < 64;
        window.dragEdgeRight = window.dragPos.x > content.width - 64;

        if (window.dragEdgeLeft || window.dragEdgeRight) {
            dragEdgeTimer.start();
        } else {
            dragEdgeTimer.stop();
        }

        window.updateDropTarget();

        // Live gap on the grid (shared with the page-switch and scroll timers).
        window.refreshGap();
    }

    function updateDropTarget() {
        if (window.dragEntry === null || !pager.currentItem) {
            window.dropTargetId = "";
            return;
        }

        const target = pager.currentItem.entryUnderPoint(window.dragPos.x, window.dragPos.y);
        window.dropTargetId = target ? target.id : "";
    }

    function endDrag() {
        if (window.dragEntry === null) {
            return;
        }

        if (window.openFolder !== null) {
            const entry = window.dragEntry;
            const folderId = window.openFolder.id;
            const origin = folderPanel.mapToItem(content, 0, 0);
            const inside = window.dragPos.x >= origin.x && window.dragPos.x <= origin.x + folderPanel.width
                && window.dragPos.y >= origin.y && window.dragPos.y <= origin.y + folderPanel.height;

            window.dragEdgeLeft = false;
            window.dragEdgeRight = false;
            window.folderScrollDir = 0;
            dragEdgeTimer.stop();
            folderScrollTimer.stop();

            let settled = false;

            if (!inside) {
                const page = pager.currentItem;
                const hit = page ? page.cellHit(window.dragPos.x, window.dragPos.y) : null;

                window.removeFromFolder(folderId, entry.id);

                // GNOME: leaving a folder closes it. With the grid now
                // fading back in, the freed icon must land on it visibly.
                window.openFolder = null;

                if (hit && hit.entry && hit.entry.kind === "folder" && hit.entry.id !== folderId) {
                    // Released straight onto another folder: merge into it
                    // there, GNOME-style, instead of only freeing to the grid.
                    window.addToFolder(hit.entry.id, entry.id);
                    settled = window.beginSettle(page.centerFor(hit.index));
                }
            } else {
                // Released back inside the panel: reorder the folder.
                const local = folderGrid.mapFromItem(content, window.dragPos.x, window.dragPos.y);
                const index = folderGrid.indexAt(local.x, local.y);

                if (index >= 0 && index < window.folderApps.length) {
                    const targetApp = window.folderApps[index];
                    if (targetApp && targetApp.id !== entry.id) {
                        const cell = folderGrid.itemAtIndex(index);
                        // Honour the hysteresis state so the committed side
                        // matches the gap the user actually saw.
                        const before = window.folderGap >= 0
                            ? window.folderGapGoLeft
                            : (cell ? local.x < cell.x + folderGrid.cellWidth / 2 : true);
                        window.moveWithinFolder(folderId, entry.id, targetApp.id, before);
                        settled = window.beginSettle(window.cellCenterInFolder(index));
                    }
                } else {
                    window.moveWithinFolder(folderId, entry.id, null, false);
                    settled = window.beginSettle(window.cellCenterInFolder(window.folderApps.length - 1));
                }
            }

            if (!settled) {
                window.dragEntry = null;
                window.dropTargetId = "";
                window.dragGap = -1;
                window.dragSrcFlat = -1;
                window.folderGap = -1;
                window.folderSrcIdx = -1;
                window.previewMap = null;
                window.dragTilt = 0;

                if (window.pagesDirty) {
                    window.pagesDirty = false;
                    window.rebuildPages();
                }
                if (window.openFolder !== null) {
                    window.refreshFolderView();
                }
            }
            return;
        }

        const entry = window.dragEntry;
        const pageIndex = pager.currentIndex;
        const page = pager.currentItem;
        const target = page ? page.entryUnderPoint(window.dragPos.x, window.dragPos.y) : null;

        window.dragEdgeLeft = false;
        window.dragEdgeRight = false;
        window.folderScrollDir = 0;
        dragEdgeTimer.stop();
        folderScrollTimer.stop();

        let settled = false;

        if (entry.kind === "folder" && page) {
            // A dragged folder re-pins itself: the drop cell decides where it
            // lands, applications flow around it.
            const hit = page.cellHit(window.dragPos.x, window.dragPos.y, window.dragGap >= 0);
            if (hit && hit.entry && hit.entry.id !== entry.id) {
                const hf = pageIndex * window.pageCapacity + hit.index;
                const side = hit.side === "right" ? "right" : "left";
                const g = window.gapFromHit(hf, side);
                window.commitLayoutMove(entry.id, g);
                settled = window.beginSettle(page.centerFor(hit.index));
            } else {
                // Self-drop or empty space: bounce back to its own slot.
                settled = window.beginSettle(page.centerFor(page.indexOfEntry(entry.id)));
            }
        } else if (page) {
            const hit = page.cellHit(window.dragPos.x, window.dragPos.y, window.dragGap >= 0);

            // Side of an application cell: reorder. Center or folder cells:
            // the old merge / make-folder behaviour.
            if (hit && hit.side !== "center" && hit.entry.id !== entry.id && window.dragSrcFlat >= 0) {
                const hf = pageIndex * window.pageCapacity + hit.index;
                const side = hit.side === "right" ? "right" : "left";
                window.reorderGridToGap(entry.id, window.gapFromHit(hf, side));
                settled = window.beginSettle(page.centerFor(hit.index));
            } else if (target && target.id !== entry.id) {
                window.handleDropOnId(entry.id, target);
                settled = window.beginSettle(hit ? page.centerFor(hit.index) : window.dragPos);
            } else {
                // No landing spot: bounce the ghost back to its own cell.
                settled = window.beginSettle(page.centerFor(page.indexOfEntry(entry.id)));
            }
        }

        if (!settled) {
            window.dragEntry = null;
            window.dropTargetId = "";
            window.dragGap = -1;
            window.dragSrcFlat = -1;
            window.folderGap = -1;
            window.folderSrcIdx = -1;
            window.previewMap = null;
            window.dragTilt = 0;
        }

        // While a settle flight is running the rebuild is deferred to the
        // settle timer so cells do not shuffle under the flying ghost.
        if (!window.settleActive && window.pagesDirty) {
            window.pagesDirty = false;
            window.rebuildPages();
        }
    }



    function handleDropOnId(sourceId, targetEntry) {
        if (!sourceId) {
            return;
        }

        if (!targetEntry) {
            return;
        }

        if (targetEntry.kind === "folder") {
            window.addToFolder(targetEntry.id, sourceId);
        } else if (targetEntry.kind === "app" && targetEntry.id !== sourceId) {
            window.createFolder(sourceId, targetEntry.id);
        }
    }

    function handleEscape() {
        if (window.renameEntry !== null) {
            window.renameEntry = null;
            return;
        }

        if (window.openFolder !== null) {
            window.openFolder = null;
            return;
        }

        if (searchField.text.length > 0) {
            searchField.text = "";
            searchField.forceActiveFocus();
            return;
        }

        window.close();
    }

    function prevPage() {
        if (pager.currentIndex > 0) {
            pager.currentIndex -= 1;
        }
    }

    function nextPage() {
        if (pager.currentIndex < pager.count - 1) {
            pager.currentIndex += 1;
        }
    }

    // =======================================================================
    //  Enumeration of the Kicker model: keeps one DelegateModel around so the
    //  application list can be read without a visible view.
    // =======================================================================
    Component.onCompleted: {
        window.loadGridOrder();
        window.loadFolders();
        window.rebuildAppList();

        // Plasma-shell integration (skip taskbar/switcher) + KWin blur,
        // the same adoption Kicker's DashboardWindow does in C++.
        if (syncHelpers.item) { syncHelpers.item.adopt(window); }
    }



    Loader {
        id: syncHelpers

        source: "SyncHelpers.qml"
        visible: false
        asynchronous: false
    }

    onPageCapacityChanged: rebuildTimer.restart()

    // =======================================================================
    //  Content
    // =======================================================================
    Item {
        id: content

        anchors.fill: parent

        // Replaces DashboardWindow's keyEventProxy: printable keys the
        // focused item does not consume fall through to the search field.
        Keys.enabled: true
        Keys.onPressed: event => {
            if (window.renameEntry !== null || window.openFolder !== null) {
                return;
            }
            if (event.text.length > 0
                    && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                searchField.text += event.text;
                searchField.forceActiveFocus();
                event.accepted = true;
            }
        }
        Keys.onEscapePressed: event => {
            window.handleEscape();
            event.accepted = true;
        }

        // Non-visual helpers live inside the content item: a DashboardWindow
        // only accepts QQuickItem children for its mainItem default property.
    DelegateModel {
        id: appItems

        model: window.appsModel

        delegate: Item {
            width: 1
            height: 1
        }
    }

    Timer {
        id: rebuildTimer

        interval: 50
        onTriggered: window.rebuildAppList()
    }

    // The Kicker model and the DelegateModel items are filled asynchronously;
    // keep retrying until the application list has been read once.
    // Same model as Plasma's icons-only task manager: pinned launchers plus
    // running windows.
    Timer {
        id: dragEdgeTimer

        interval: 550
        repeat: true
        onTriggered: {
            if (window.dragEntry === null) {
                stop();
                return;
            }

            if (window.dragEdgeLeft) {
                window.prevPage();
            } else if (window.dragEdgeRight) {
                window.nextPage();
            }

            window.updateDropTarget();
            // The page moved under a still pointer: re-aim the gap.
            window.refreshGap();
        }
    }

    Timer {
        id: folderScrollTimer

        interval: 60
        repeat: true

        onTriggered: {
            if (window.dragEntry === null || window.openFolder === null || window.folderScrollDir === 0) {
                stop();
                return;
            }

            const span = Math.max(0, folderGrid.contentHeight - folderGrid.height);
            const step = Math.max(16, window.cellHeight * 0.6);
            folderGrid.contentY = Math.max(0, Math.min(span, folderGrid.contentY + window.folderScrollDir * step));

            // The list scrolled under a still pointer: re-aim the gap.
            window.refreshGap();
        }
    }

    Timer {
        id: settleTimer

        interval: 180

        onTriggered: {
            window.settleActive = false;
            window.settleEntry = null;

            if (window.pagesDirty) {
                window.pagesDirty = false;
                window.rebuildPages();
            }
            if (window.openFolder !== null) {
                window.refreshFolderView();
            }
        }
    }

    Timer {
        id: initRetry

        interval: 200
        repeat: true
        running: true
        onTriggered: {
            window.rebuildAppList();
            if (window.appList.length > 0) {
                stop();
            }
        }
    }

    Connections {
        target: window.appsModel

        function onCountChanged() {
            rebuildTimer.restart();
        }
    }

    Connections {
        target: Plasmoid.configuration

        function onFoldersChanged() {
            window.loadFolders();
        }
    }


        opacity: window.visible ? (0.2 + 0.8 * window.openAnim) : 0
        transformOrigin: Item.TopLeft
        transform: Scale {
            origin.x: window.openOrigin.x
            origin.y: window.openOrigin.y
            xScale: 0.9 + 0.1 * window.openAnim
            yScale: 0.9 + 0.1 * window.openAnim
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Plasmoid.configuration.enableAnimations ? Kirigami.Units.longDuration : 0
                easing.type: Easing.OutCubic
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Plasmoid.configuration.enableAnimations ? Kirigami.Units.longDuration : 0
                easing.type: Easing.OutCubic
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onClicked: {
                if (contextMenu.visible) {
                    contextMenu.close();
                } else {
                    window.close();
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            visible: contextMenu.visible
            z: 150
            onClicked: contextMenu.close()
        }

        Rectangle {
            id: scrim

            anchors.fill: parent
            color: Kirigami.Theme.backgroundColor
            // Opacity follows the KDE convention: 100% is a solid backdrop,
            // 0% is fully transparent (KWin blurs what is behind the window).
            opacity: Math.max(0, Math.min(100, Plasmoid.configuration.backgroundOpacity)) / 100
        }

        ColumnLayout {
            id: mainLayout

            // The folder view is a separate level: everything of the app grid
            // (search row, grid, power actions) fades away while a folder is
            // open, leaving only the blurred backdrop and the folder card.
            opacity: window.openFolder !== null ? 0 : 1
            enabled: window.openFolder === null

            Behavior on opacity {
                NumberAnimation {
                    duration: Plasmoid.configuration.enableAnimations ? Kirigami.Units.longDuration : 0
                    easing.type: Easing.OutCubic
                }
            }

            anchors.fill: parent
            anchors.leftMargin: Kirigami.Units.gridUnit * 2 + window.panelInsets.left
            anchors.rightMargin: Kirigami.Units.gridUnit * 2 + window.panelInsets.right
            anchors.topMargin: Kirigami.Units.gridUnit * 1.5
            anchors.bottomMargin: Kirigami.Units.gridUnit * 0.75 + window.panelInsets.bottom

            spacing: Kirigami.Units.largeSpacing

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: window.gridLeftInset
                Layout.rightMargin: window.gridRightInset
                spacing: Kirigami.Units.largeSpacing

                PlasmaExtras.SearchField {
                    id: searchField

                    // Keep a comfortable width but allow shrinking down to a
                    // minimum on narrow screens; the spacer below absorbs the
                    // leftover so the power buttons stay on the right edge.
                    Layout.preferredWidth: Math.min(content.width * 0.6, Kirigami.Units.gridUnit * 34)
                    Layout.minimumWidth: Math.round(Kirigami.Units.gridUnit * 8)
                    Layout.preferredHeight: Math.round(Kirigami.Units.gridUnit * 2.1)

                    opacity: window.openFolder !== null ? 0 : 1
                    enabled: window.openFolder === null

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Plasmoid.configuration.enableAnimations ? Kirigami.Units.shortDuration : 0
                            easing.type: Easing.OutCubic
                        }
                    }

                    placeholderText: window.tr("Type to search applications…")
                    font.pointSize: Math.round(Kirigami.Theme.defaultFont.pointSize * 1.15)

                    onTextChanged: {
                        window.applySearch(text);
                        if (window.query.length > 0) {
                            resultsGrid.currentIndex = -1;
                        }
                    }

                    Keys.onDownPressed: {
                        if (window.searching) {
                            if (resultsGrid.count > 0) {
                                resultsGrid.forceActiveFocus();
                                resultsGrid.currentIndex = 0;
                            }
                            return;
                        }

                        if (!pager.currentItem) {
                            return;
                        }

                        if (pager.currentItem.gridCount === 0) {
                            window.nextPage();
                        } else {
                            pager.currentItem.gridFocus();
                        }
                    }
                    Keys.onReturnPressed: {
                        if (window.searching && resultsGrid.count > 0) {
                            window.activateResult(resultsGrid.model[0].row);
                        }
                    }
                    Keys.onEnterPressed: {
                        if (window.searching && resultsGrid.count > 0) {
                            window.activateResult(resultsGrid.model[0].row);
                        }
                    }
                    Keys.onEscapePressed: window.handleEscape()

                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_PageDown) {
                            window.nextPage();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_PageUp) {
                            window.prevPage();
                            event.accepted = true;
                        }
                    }
                }

                PlasmaComponents3.Button {
                    id: categoryButton

                    visible: window.menuGroupModel.length > 1

                    Layout.preferredWidth: Math.round(Kirigami.Units.gridUnit * 9)
                    Layout.preferredHeight: Math.round(Kirigami.Units.gridUnit * 2.1)
                    text: window.menuGroupModel.length > 0
                        ? window.menuGroupModel[Math.max(0, window.activeCategoryIndex + 1)] : ""
                    icon.name: window.activeCategoryIndex >= 0
                        && window.menuGroupsByIndex[window.activeCategoryIndex]
                        ? window.menuGroupsByIndex[window.activeCategoryIndex].icon
                        : "view-list-details"
                    icon.color: Kirigami.Theme.textColor
                    checkable: false

                    onClicked: {
                        if (window.menuGroupModel.length > 1) {
                            categoryMenu.opened ? categoryMenu.close() : categoryMenu.open();
                        }
                    }


                }

                Item {
                    Layout.fillWidth: true
                }

                PlasmaComponents3.Button {
                    icon.name: "system-suspend-symbolic"
                    text: window.powerButtonsWithText ? window.tr("Suspend") : ""
                    enabled: sessionManager.canSuspend
                    onClicked: sessionManager.suspend()

                    PlasmaComponents3.ToolTip {
                        text: window.tr("Suspend")
                    }
                }

                PlasmaComponents3.Button {
                    icon.name: "system-shutdown-symbolic"
                    text: window.powerButtonsWithText ? window.tr("Shut Down") : ""
                    enabled: sessionManager.canShutdown
                    onClicked: sessionManager.requestShutdown(Sessions.SessionManagement.Default)

                    PlasmaComponents3.ToolTip {
                        text: window.tr("Shut Down")
                    }
                }

                PlasmaComponents3.Button {
                    icon.name: "system-reboot-symbolic"
                    text: window.powerButtonsWithText ? window.tr("Reboot") : ""
                    enabled: sessionManager.canReboot
                    onClicked: sessionManager.requestReboot(Sessions.SessionManagement.Default)

                    PlasmaComponents3.ToolTip {
                        text: window.tr("Reboot")
                    }
                }

                PlasmaComponents3.Button {
                    icon.name: "system-switch-user-symbolic"
                    text: window.powerButtonsWithText ? window.tr("Switch User") : ""
                    enabled: sessionManager.canSwitchUser
                    onClicked: sessionManager.switchUser()

                    PlasmaComponents3.ToolTip {
                        text: window.tr("Switch User")
                    }
                }
            }

            Item {
                id: pageArea

                Layout.fillWidth: true
                Layout.fillHeight: true

                clip: true

                Item {
                    id: pager

                    anchors.fill: parent
                    visible: !window.searching
                    clip: true

                    // GNOME behaviour: the folder view replaces the grid.
                    // Fading the grid out reveals the KWin-blurred desktop
                    // behind the window - the very same frosted backdrop as
                    // the main page, from the very same compositor effect -
                    // instead of an in-window blur of the icons.

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Plasmoid.configuration.enableAnimations ? Kirigami.Units.longDuration : 0
                            easing.type: Easing.OutCubic
                        }
                    }

                    property int currentIndex: 0
                    readonly property int count: window.pages.length
                    property Item currentItem: null

                    function refreshCurrentItem() {
                        currentItem = pageRepeater.itemAt(currentIndex);
                    }

                    Component.onCompleted: refreshCurrentItem()

                    Connections {
                        target: pageRepeater

                        function onItemAdded(index, item) {
                            if (index === pager.currentIndex) {
                                pager.currentItem = item;
                            }
                        }

                        function onItemRemoved(index, item) {
                            if (pager.currentItem === item) {
                                pager.currentItem = null;
                            }
                        }
                    }

                    onCurrentIndexChanged: {
                        refreshCurrentItem();
                        // Paging dismisses an open context menu, like any
                        // other interaction outside it.
                        if (contextMenu.visible) {
                            contextMenu.close();
                        }
                        if (categoryMenu.opened) {
                            categoryMenu.close();
                        }
                    }

                    Item {
                        id: pagerTrack

                        width: pager.width
                        height: pager.height
                        x: -pager.currentIndex * pager.width

                        Behavior on x {
                            SpringAnimation {
                                spring: 3.2
                                damping: 0.55
                                mass: 1
                                epsilon: 0.005
                            }
                        }

                        Repeater {
                            id: pageRepeater

                            model: window.pages

                            delegate: Item {
                                id: page

                                x: index * pager.width
                                width: pager.width
                                height: pager.height

                                readonly property int pageIndex: index


                                readonly property var pageData: modelData

                                readonly property int gridCount: pageGrid.count

                                function entryUnderPoint(contentX, contentY) {
                                    const point = pageGrid.mapFromItem(content, contentX, contentY);
                                    const index = pageGrid.indexAt(point.x, point.y);
                                    return index >= 0 && index < page.pageData.length ? page.pageData[index] : null;
                                }

                                // { entry, side } where side is "center" for a merge
                                // drop or "left"/"right" for an insert-before/after.
                                // hold=true applies hysteresis: once a gap is
                                // open, it stays until the pointer retreats
                                // into the inner band (Schmitt trigger), so
                                // hovering the threshold line does not blink.
                                function cellHit(contentX, contentY, hold) {
                                    const point = pageGrid.mapFromItem(content, contentX, contentY);
                                    const index = pageGrid.indexAt(point.x, point.y);
                                    if (index < 0 || index >= page.pageData.length) {
                                        return null;
                                    }

                                    let side = "center";
                                    const cell = pageGrid.itemAtIndex(index);
                                    if (cell) {
                                        const offset = point.x - (cell.x + cell.width / 2);
                                        const t = hold ? 0.10 : 0.24;
                                        if (offset < -cell.width * t) {
                                            side = "left";
                                        } else if (offset > cell.width * t) {
                                            side = "right";
                                        }
                                    }

                                    return { index: index, entry: page.pageData[index], side: side };
                                }

                                // Content-space centre of the cell at index, for
                                // the drop settle animation.
                                function centerFor(index) {
                                    if (index < 0 || index >= pageGrid.count) {
                                        return window.dragPos;
                                    }
                                    const cell = pageGrid.itemAtIndex(index);
                                    if (!cell) {
                                        return window.dragPos;
                                    }
                                    return cell.mapToItem(content, cell.width / 2, cell.height / 2);
                                }

                                // Geometry-only cell centre: valid even for
                                // freshly rebuilt delegates.
                                function cellCenter(index) {
                                    const col = index % window.columns;
                                    const row = Math.floor(index / window.columns);
                                    const corner = pageGrid.mapToItem(content,
                                        col * pageGrid.cellWidth, row * pageGrid.cellHeight);
                                    return Qt.point(corner.x + pageGrid.cellWidth / 2,
                                                   corner.y + pageGrid.cellHeight / 2);
                                }

                                function indexOfEntry(entryId) {
                                    for (let i = 0; i < page.pageData.length; ++i) {
                                        const e = page.pageData[i];
                                        if (e && e.id === entryId) {
                                            return i;
                                        }
                                    }
                                    return -1;
                                }

                                function gridFocus() {
                                    pageGrid.forceActiveFocus();
                                    if (pageGrid.count > 0 && pageGrid.currentIndex < 0) {
                                        pageGrid.currentIndex = 0;
                                    }
                                }

                                function gridFocusIndex(index) {
                                    pageGrid.forceActiveFocus();
                                    if (pageGrid.count > 0) {
                                        pageGrid.currentIndex = Math.max(0, Math.min(index, pageGrid.count - 1));
                                    }
                                }

                                function clearSelection() {
                                    pageGrid.currentIndex = -1;
                                }

                                GridView {
                                    id: pageGrid

                                    anchors.top: parent.top
                                    x: Math.round((parent.width - width) / 2)
                                    width: Math.min(window.availableGridWidth, window.gridWidth)
                                    height: Math.min(window.availableGridHeight, window.gridHeight)
                                    cellWidth: window.cellWidth
                                    cellHeight: window.cellHeight
                                    model: page.pageData
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds
                                    interactive: false
                                    currentIndex: -1

                                    delegate: AppGridDelegate {
                                        width: pageGrid.cellWidth
                                        height: pageGrid.cellHeight
                                        entry: modelData
                                        dragActive: window.movingId !== ""
                                        enableDrag: window.openFolder === null
                                        interactive: window.openFolder === null
                                        isDragSource: window.movingId !== "" && window.movingId === modelData.id
                                        dragOffset: window.gridOffset(index, page.pageIndex)
                                        iconSize: window.iconSize
                                        showLabel: Plasmoid.configuration.showLabels
                                        dropTarget: window.dragEntry !== null && window.dropTargetId === modelData.id

                                        onActivated: window.activateEntry(entry)
                                        onContextRequested: (x, y) => window.showContextMenu(entry)
                                        onDragStarted: draggedEntry => window.beginDrag(draggedEntry)
                                        onDragMoved: (x, y) => window.updateDrag(x, y)
                                        onDragFinished: window.endDrag()
                                    }

                                    Keys.onLeftPressed: {
                                        if (pageGrid.count === 0 || pageGrid.currentIndex < 0) {
                                            return;
                                        }
                                        if (pageGrid.currentIndex % window.columns === 0) {
                                            if (pager.currentIndex > 0) {
                                                window.prevPage();
                                                Qt.callLater(function() {
                                                    if (pager.currentItem) {
                                                        pager.currentItem.gridFocusIndex(0x7fffffff);
                                                    }
                                                });
                                            }
                                        } else {
                                            pageGrid.currentIndex -= 1;
                                        }
                                    }
                                    Keys.onRightPressed: {
                                        if (pageGrid.count === 0 || pageGrid.currentIndex < 0) {
                                            return;
                                        }
                                        if (pageGrid.currentIndex % window.columns === window.columns - 1
                                                || pageGrid.currentIndex === pageGrid.count - 1) {
                                            if (pager.currentIndex < pager.count - 1) {
                                                window.nextPage();
                                                Qt.callLater(function() {
                                                    if (pager.currentItem) {
                                                        pager.currentItem.gridFocusIndex(0);
                                                    }
                                                });
                                            }
                                        } else {
                                            pageGrid.currentIndex += 1;
                                        }
                                    }
                                    Keys.onReturnPressed: {
                                        if (pageGrid.currentItem) {
                                            window.activateEntry(pageGrid.currentItem.entry);
                                        }
                                    }
                                    Keys.onEnterPressed: {
                                        if (pageGrid.currentItem) {
                                            window.activateEntry(pageGrid.currentItem.entry);
                                        }
                                    }
                                    Keys.onSpacePressed: {
                                        if (pageGrid.currentItem) {
                                            window.activateEntry(pageGrid.currentItem.entry);
                                            event.accepted = true;
                                        }
                                    }
                                    Keys.onUpPressed: {
                                        if (pageGrid.count === 0) {
                                            event.accepted = true;
                                            return;
                                        }
                                        if (pageGrid.currentIndex < window.columns) {
                                            // Top row: back to the search field.
                                            pageGrid.currentIndex = -1;
                                            searchField.forceActiveFocus();
                                        } else {
                                            pageGrid.currentIndex -= window.columns;
                                        }
                                        event.accepted = true;
                                    }
                                    Keys.onDownPressed: {
                                        if (pageGrid.count === 0) {
                                            event.accepted = true;
                                            return;
                                        }
                                        if (pageGrid.currentIndex < 0) {
                                            pageGrid.currentIndex = 0;
                                        } else if (pageGrid.currentIndex + window.columns < pageGrid.count) {
                                            pageGrid.currentIndex += window.columns;
                                        } else if (pager.currentIndex < pager.count - 1) {
                                            window.nextPage();
                                            Qt.callLater(function() {
                                                if (pager.currentItem) {
                                                    pager.currentItem.gridFocus();
                                                }
                                            });
                                        }
                                        event.accepted = true;
                                    }
                                    Keys.onEscapePressed: window.handleEscape()
                                    Keys.onPressed: event => {
                                        if (event.key === Qt.Key_PageDown) {
                                            window.nextPage();
                                            event.accepted = true;
                                        } else if (event.key === Qt.Key_PageUp) {
                                            window.prevPage();
                                            event.accepted = true;
                                        } else if (event.key === Qt.Key_Home) {
                                            pageGrid.currentIndex = 0;
                                            event.accepted = true;
                                        } else if (event.key === Qt.Key_End) {
                                            pageGrid.currentIndex = pageGrid.count - 1;
                                            event.accepted = true;
                                        }
                                    }
                                }

                            }
                        }
                    }

                }

                GridView {
                    id: resultsGrid

                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(parent.width, window.gridWidth)
                    height: parent.height
                    visible: window.searching
                    cellWidth: window.cellWidth
                    cellHeight: window.cellHeight
                    model: window.searchResults
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    currentIndex: -1

                    delegate: AppGridDelegate {
                        width: resultsGrid.cellWidth
                        height: resultsGrid.cellHeight
                        entry: modelData
                        iconSize: window.iconSize
                        showLabel: Plasmoid.configuration.showLabels
                        enableDrag: false

                        onActivated: window.activateEntry(entry)
                        onContextRequested: (x, y) => window.showContextMenu(entry)
                    }

                    Keys.onReturnPressed: {
                        if (resultsGrid.currentItem) {
                            window.activateEntry(resultsGrid.currentItem.entry);
                        }
                    }
                    Keys.onEnterPressed: {
                        if (resultsGrid.currentItem) {
                            window.activateEntry(resultsGrid.currentItem.entry);
                        }
                    }
                    Keys.onEscapePressed: window.handleEscape()
                    Keys.onUpPressed: {
                        if (resultsGrid.currentIndex < window.columns) {
                            searchField.forceActiveFocus();
                            resultsGrid.currentIndex = -1;
                        }
                    }
                }

                PlasmaComponents3.Label {
                    anchors.centerIn: parent
                    visible: window.searching && window.searchResults.length === 0
                    opacity: 0.6
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.1
                    text: window.tr("No applications found")
                }

                Item {
                    anchors.fill: parent
                    z: 40

                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => {
                            if (window.searching || window.openFolder) {
                                return;
                            }

                            const delta = Math.abs(event.angleDelta.y) >= Math.abs(event.angleDelta.x)
                                ? event.angleDelta.y
                                : event.angleDelta.x;

                            window.wheelAccumulator += delta;
                            if (Math.abs(window.wheelAccumulator) < 90) {
                                return;
                            }

                            if (window.wheelAccumulator > 0) {
                                window.prevPage();
                            } else {
                                window.nextPage();
                            }
                            window.wheelAccumulator = 0;
                        }
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    height: 68
                    radius: width / 2
                    z: 25
                    visible: window.dragEdgeLeft
                    color: Kirigami.Theme.backgroundColor
                    opacity: 0.7

                    PlasmaComponents3.Label {
                        anchors.centerIn: parent
                        text: "‹"
                        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.7
                    }
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    height: 68
                    radius: width / 2
                    z: 25
                    visible: window.dragEdgeRight
                    color: Kirigami.Theme.backgroundColor
                    opacity: 0.7

                    PlasmaComponents3.Label {
                        anchors.centerIn: parent
                        text: "›"
                        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.7
                    }
                }

                Row {
                    id: dots

                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Kirigami.Units.smallSpacing
                    spacing: Kirigami.Units.smallSpacing
                    visible: !window.searching && pager.count > 1 && window.openFolder === null
                    opacity: window.openFolder !== null ? 0 : 1
                        && pageArea.width > 0 && pageArea.height > 0

                    Repeater {
                        model: pager.count

                        Item {
                            width: 20
                            height: 20

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pager.currentIndex = index
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: index === pager.currentIndex ? 18 : 8
                                height: 8
                                radius: 4
                                color: Kirigami.Theme.textColor
                                opacity: index === pager.currentIndex ? 0.95 : 0.35

                                Behavior on width {
                                    NumberAnimation {
                                        duration: Kirigami.Units.shortDuration
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Kirigami.Units.shortDuration
                                    }
                                }
                            }

                            TapHandler {
                                onTapped: pager.currentIndex = index
                            }
                        }
                    }
                }
            }
        }



        QQC2.Popup {
            id: categoryMenu

            parent: categoryButton
            x: 0
            y: categoryButton.height + Kirigami.Units.smallSpacing
            width: Math.round(Kirigami.Units.gridUnit * 12)
            padding: Kirigami.Units.gridUnit * 0.6
            modal: false
            closePolicy: QQC2.Popup.CloseOnEscape | QQC2.Popup.CloseOnPressOutside

            background: Kirigami.ShadowedRectangle {
                radius: Kirigami.Units.cornerRadius
                color: Kirigami.Theme.backgroundColor
                border.width: 1
                border.color: Qt.rgba(Kirigami.Theme.textColor.r,
                    Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.16)
                shadow.size: Kirigami.Units.gridUnit / 2
                shadow.color: Qt.rgba(0, 0, 0, 0.45)
            }

            contentItem: Column {
                width: categoryMenu.availableWidth
                spacing: Kirigami.Units.smallSpacing

                Repeater {
                    model: window.menuGroupModel

                    delegate: PlasmaComponents3.MenuItem {
                        width: parent.width
                        text: modelData
                        icon.name: index > 0 && window.menuGroupsByIndex[index - 1]
                            ? window.menuGroupsByIndex[index - 1].icon : "view-list-details"
                        icon.color: Kirigami.Theme.textColor
                        highlighted: window.activeCategoryIndex + 1 === index
                        onClicked: {
                            window.activeCategoryIndex = index - 1;
                            categoryMenu.close();
                            window.rebuildPages();
                            if (window.searching) {
                                window.applySearch(searchField.text);
                            }
                        }
                    }
                }
            }
        }

        Sessions.SessionManagement {
            id: sessionManager
        }

        // Custom drag ghost: follows the pointer while an application is dragged.
        Item {
            id: dragGhost

            visible: window.dragEntry !== null || window.settleEntry !== null
            z: 200
            width: window.iconSize
            height: window.iconSize
            x: window.ghostPos.x - width / 2
            y: window.ghostPos.y - height / 2
            opacity: 1.0
            scale: (window.dragEntry !== null || window.settleEntry !== null) ? 1.0 : 0.82
            rotation: window.dragTilt

            Behavior on rotation {
                SpringAnimation {
                    spring: 12
                    damping: 0.7
                }
            }

            Behavior on scale {
                NumberAnimation {
                    duration: Kirigami.Units.shortDuration
                    easing.type: Easing.OutCubic
                }
            }

            readonly property bool ghostFolder: window.ghostEntry !== null && window.ghostEntry.kind === "folder"

            Kirigami.Icon {
                anchors.fill: parent
                visible: !parent.ghostFolder
                source: window.ghostEntry !== null ? (window.ghostEntry.icon ?? "") : ""
            }

            // Folders follow the pointer as the same 2x2 preview tile they
            // show in the grid, not as their first application's icon.
            Rectangle {
                id: ghostFolderTile

                anchors.fill: parent
                visible: dragGhost.ghostFolder
                readonly property var previews: dragGhost.ghostFolder
                    ? (window.ghostEntry.previewIcons ?? [])
                    : []
                radius: window.iconSize * 0.22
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
                    spacing: Math.max(2, window.iconSize * 0.06)

                    Repeater {
                        model: ghostFolderTile.previews

                        Kirigami.Icon {
                            width: window.iconSize * 0.36
                            height: width
                            source: modelData
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------
        //  Folder contents overlay
        // ---------------------------------------------------------------
        Item {
            id: folderOverlay

            anchors.fill: parent
            z: 50

            // Open/close transition: the scrim fades in and the panel pops
            // (see folderPanel scale). Stays visible only while there is
            // something to show, so a closed folder never eats clicks.
            opacity: window.openFolder !== null ? 1 : 0
            visible: opacity > 0 || window.openFolder !== null

            Behavior on opacity {
                NumberAnimation {
                    duration: Plasmoid.configuration.enableAnimations ? Kirigami.Units.longDuration : 0
                    easing.type: Easing.OutCubic
                }
            }

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.45)

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                    onClicked: window.openFolder = null
                }
            }

            Rectangle {
                id: folderPanel

                // Centre inside the area the panels leave usable, so the card
                // never sits under a side or bottom panel.
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: (window.panelInsets.left - window.panelInsets.right) / 2
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -window.panelInsets.bottom / 2

                // Pops in with the scrim fade; shrinks back on close.
                scale: window.openFolder !== null ? 1.0 : 0.92

                Behavior on scale {
                    NumberAnimation {
                        duration: Plasmoid.configuration.enableAnimations ? Kirigami.Units.longDuration : 0
                        easing.type: Easing.OutCubic
                    }
                }

                readonly property int margin2: Kirigami.Units.largeSpacing * 2
                // 0 means "auto": fit the available width / the content.
                readonly property int folderColumnsSetting: Math.max(0,
                    Math.min(8, Plasmoid.configuration.folderColumns))
                readonly property int folderRowsSetting: Math.max(0,
                    Math.min(8, Plasmoid.configuration.folderRows))
                readonly property int maxColumnsByWidth: Math.max(1,
                    Math.floor((parent.width * 0.82 - margin2) / window.cellWidth))
                // Whole columns only: no dead column on the right. Short
                // folders shrink, long ones scroll within the configured rows.
                // Manual column count wins even for small folders; auto mode
                // still shrinks to the number of apps.
                readonly property int panelColumns: Math.max(1,
                    folderColumnsSetting > 0
                        ? Math.min(folderColumnsSetting, maxColumnsByWidth)
                        : Math.min(maxColumnsByWidth, Math.max(1, window.folderApps.length)))
                readonly property int panelRows: Math.max(1,
                    folderRowsSetting > 0
                        ? folderRowsSetting
                        : Math.ceil(window.folderApps.length / panelColumns))

                width: Math.min(parent.width - window.panelInsets.left - window.panelInsets.right - margin2,
                    panelColumns * window.cellWidth + margin2)

                height: Math.min(parent.height - window.panelInsets.bottom - Kirigami.Units.gridUnit * 1.5,
                    panelRows * window.cellHeight + Kirigami.Units.gridUnit * 3.4)
                radius: Kirigami.Units.largeSpacing
                color: Kirigami.Theme.backgroundColor

                // KDE look: the Plasma theme's dialog background on top of the
                // solid colour, so translucent themes blend with the blurred
                // grid behind the folder.
                KSvg.FrameSvgItem {
                    anchors.fill: parent
                    imagePath: "dialogs/background"
                }

                // Swallow clicks on the panel background.
                MouseArea {
                    anchors.fill: parent
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.largeSpacing

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.max(folderTitle.implicitHeight, folderButtons.implicitHeight)

                        readonly property real buttonSpace: folderButtons.width + Kirigami.Units.largeSpacing

                        PlasmaComponents3.Label {
                            id: folderTitle

                            anchors.centerIn: parent
                            width: Math.max(0, parent.width - parent.buttonSpace * 2)
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            visible: window.renameEntry === null
                            text: window.openFolder !== null ? window.openFolder.name : ""
                            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3
                        }

                        // Inline rename: the centered title turns into a field.
                        // Enter commits, Escape cancels, no dialog anywhere.
                        QQC2.TextField {
                            id: folderRenameField

                            anchors.centerIn: parent
                            width: folderTitle.width
                            visible: window.renameEntry !== null

                            text: window.renameText
                            onTextChanged: window.renameText = text
                            onAccepted: window.commitRename()

                            Keys.onEscapePressed: event => {
                                window.renameEntry = null;
                                event.accepted = true;
                            }

                            onVisibleChanged: {
                                if (visible) {
                                    Qt.callLater(function() {
                                        folderRenameField.forceActiveFocus();
                                        folderRenameField.selectAll();
                                    });
                                }
                            }
                        }

                        RowLayout {
                            id: folderButtons

                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 0

                            PlasmaComponents3.Button {
                                icon.name: "edit-rename"
                                Accessible.name: window.tr("Rename folder")
                                visible: window.renameEntry === null
                                onClicked: {
                                    if (window.openFolder !== null) {
                                        window.startRename(window.openFolder);
                                    }
                                }
                            }
                        }
                    }

                    GridView {
                        id: folderGrid

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        interactive: false
                        clip: true
                        cellWidth: window.cellWidth
                        cellHeight: window.cellHeight
                        model: window.folderApps

                        delegate: AppGridDelegate {
                            width: folderGrid.cellWidth
                            height: folderGrid.cellHeight
                            entry: modelData
                            dragActive: window.movingId !== ""
                            isDragSource: window.movingId !== "" && window.movingId === modelData.id
                            dragOffset: window.folderOffset(index)
                            iconSize: window.iconSize
                            showLabel: Plasmoid.configuration.showLabels
                            enableDrag: true

                            onActivated: window.activateEntry(entry)
                            onContextRequested: (x, y) => window.showContextMenu(entry, window.openFolder.id)
                            onDragStarted: draggedEntry => window.beginDrag(draggedEntry)
                            onDragMoved: (x, y) => window.updateDrag(x, y)
                            onDragFinished: window.endDrag()
                        }

                        Keys.onEscapePressed: window.handleEscape()
                        Keys.onReturnPressed: {
                            const index = folderGrid.currentIndex;
                            if (index >= 0 && index < window.folderApps.length) {
                                window.activateEntry(window.folderApps[index]);
                            }
                        }
                        Keys.onSpacePressed: {
                            const index = folderGrid.currentIndex;
                            if (index >= 0 && index < window.folderApps.length) {
                                window.activateEntry(window.folderApps[index]);
                                event.accepted = true;
                            }
                        }
                        Keys.onPressed: event => {
                            const columns = Math.max(1, Math.floor(folderGrid.width / folderGrid.cellWidth));
                            const count = folderGrid.count;
                            if (count === 0) {
                                return;
                            }
                            if (folderGrid.currentIndex < 0) {
                                folderGrid.currentIndex = 0;
                            }
                            if (event.key === Qt.Key_Left) {
                                folderGrid.currentIndex = Math.max(0, folderGrid.currentIndex - 1);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Right) {
                                folderGrid.currentIndex = Math.min(count - 1, folderGrid.currentIndex + 1);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Up) {
                                folderGrid.currentIndex = Math.max(0, folderGrid.currentIndex - columns);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Down) {
                                folderGrid.currentIndex = Math.min(count - 1, folderGrid.currentIndex + columns);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Home) {
                                folderGrid.currentIndex = 0;
                                event.accepted = true;
                            } else if (event.key === Qt.Key_End) {
                                folderGrid.currentIndex = count - 1;
                                event.accepted = true;
                            }
                        }

                        // The flickable stays non-interactive so the delegates keep
                        // their pointer grabs; emulate the wheel by hand instead.
                        WheelHandler {
                            onWheel: event => {
                                const span = Math.max(0, folderGrid.contentHeight - folderGrid.height);
                                folderGrid.contentY = Math.max(0, Math.min(span, folderGrid.contentY - event.angleDelta.y));
                                event.accepted = true;
                            }
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------
        //  Context menu
        // ---------------------------------------------------------------
        QQC2.Menu {
            id: contextMenu
        }

        Component {
            id: menuItemComponent
            QQC2.MenuItem {}
        }

        Component {
            id: menuSeparatorComponent
            QQC2.MenuSeparator {}
        }
    }

    // The context menu is assembled from the action list that Kicker exposes
    // for each application (the same one Kickoff shows), plus our own
    // favorites/folder entries.

    function clearContextMenu() {
        for (let i = 0; i < window.menuItems.length; ++i) {
            contextMenu.removeItem(window.menuItems[i]);
            window.menuItems[i].destroy();
        }
        window.menuItems = [];
    }

    function addMenuSeparator() {
        const item = menuSeparatorComponent.createObject(contextMenu);
        if (item) {
            contextMenu.addItem(item);
            window.menuItems.push(item);
        }
    }

    function addMenuAction(text, iconName, enabled, checkable, checked, callback) {
        const item = menuItemComponent.createObject(contextMenu, {
            text: text,
            enabled: enabled ?? true,
            checkable: checkable ?? false,
            checked: checked ?? false
        });

        if (!item) {
            return;
        }

        if (iconName !== undefined && iconName.length > 0) {
            item.icon.name = iconName;
        }

        if (callback) {
            item.triggered.connect(() => {
                window.menuActionActive = true;
                callback();
                Qt.callLater(() => { window.menuActionActive = false; });
            });
        }

        contextMenu.addItem(item);
        window.menuItems.push(item);
    }

    function addKickerAction(entry, actionItem) {
        if (!actionItem) {
            return;
        }

        if (actionItem.type === "separator") {
            window.addMenuSeparator();
            return;
        }

        if (actionItem.type === "title") {
            window.addMenuAction(actionItem.text ?? "", "", false, false, false, null);
            return;
        }

        window.addMenuAction(
            actionItem.text ?? "",
            actionItem.icon ?? "",
            actionItem.enabled ?? true,
            actionItem.checkable ?? false,
            actionItem.checked ?? false,
            () => window.triggerKickerAction(entry, actionItem)
        );
    }

    function triggerKickerAction(entry, actionItem) {
        const actionId = actionItem.actionId ?? "";

        if (actionId.length === 0) {
            return;
        }

        const row = window.rowForEntryId(entry.id);
        window.appsModel.trigger(row >= 0 ? row : entry.row, actionId, actionItem.actionArgument);
        if (!window.menuActionActive) {
            window.close();
        }
    }

    function addFolderMoveActions(entry) {
        if (!entry || entry.kind !== "app") {
            return;
        }

        let added = 0;
        for (const folder of window.folderList) {
            if (folder.apps.indexOf(entry.id) !== -1) {
                continue;
            }

            window.addMenuAction(window.tr("Move to") + " " + folder.name, "folder", true, false, false,
                () => window.addToFolder(folder.id, entry.id));
            ++added;
        }
        return added;
    }


    function showContextMenu(entry, inFolderId) {
        if (contextMenu === undefined || !entry) {
            return;
        }

        window.clearContextMenu();
        window.menuTargetEntry = entry;
        window.menuTargetFolderId = inFolderId ?? "";

        if (entry.kind === "folder") {
            window.addMenuAction(window.tr("Rename Folder…"), "edit-rename", true, false, false,
                () => {
                    // Rename lives inline in the panel header now: open it first.
                    window.openFolderView(entry);
                    window.startRename(entry);
                });
            window.addMenuAction(window.tr("Delete Folder"), "edit-delete", true, false, false,
                () => window.deleteFolder(entry.id));
        } else {
            // Read the Kicker actions fresh on every right-click so system
            // state changes (e.g. pinned/unpinned) show up immediately.
            const actions = window.freshActions(entry);
            for (const actionItem of actions) {
                window.addKickerAction(entry, actionItem);
            }

            const hasRemoveFromFolder = window.menuTargetFolderId.length > 0;
            const hasFolderMoves = window.folderList.some(folder => folder.apps.indexOf(entry.id) === -1);
            if (actions.length > 0) {
                window.addMenuSeparator();
            }

            window.addMenuAction(window.tr("New Folder"), "folder-new", true, false, false,
                () => window.createFolderFromApp(entry.id));

            const folderMoves = window.addFolderMoveActions(entry);

            if (hasRemoveFromFolder) {
                if (actions.length > 0 || folderMoves > 0) {
                    window.addMenuSeparator();
                }
                window.addMenuAction(window.tr("Remove from Folder"), "edit-delete", true, false, false,
                    () => window.removeFromFolder(window.menuTargetFolderId, entry.id));
            }
        }

        contextMenu.popup();
    }

    function startRename(folderEntry) {
        window.renameEntry = folderEntry;
        window.renameText = folderEntry.name;
    }

    function commitRename() {
        if (window.renameEntry === null) {
            return;
        }

        window.renameFolder(window.renameEntry.id, window.renameText);
        window.renameEntry = null;
    }

    property real wheelAccumulator: 0
}
