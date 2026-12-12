# App Grid

[中文说明](README.zh-CN.md) · [Development notes](DEVELOPMENT-NOTES.md)

A GNOME Overview–style full-screen application launcher for KDE Plasma 6: click the
panel button and the whole screen becomes a paged, searchable grid of every
installed application. Plasma panels stay visible, KWin blurs the desktop
behind the grid, and the widget follows your Plasma theme.

## Features

- **Paged application grid** – all applications in a GNOME-style adaptive
  grid (icon size and columns follow the available space, up to 7×4 per
  page), with clickable page dots.
- **Folders** – drag one application onto another to create a folder, drag
  applications onto a folder tile to add them, click a tile to open it. The
  folder is a separate level of the launcher with its own grid size
  (default 5×3), rename and delete from the context menu.
- **Search** – the search field is focused when the grid opens; results
  update as you type and `Enter` launches the first match.
- **Category filter** – a dropdown next to the search field maps the
  application categories (Office, Development, Graphics, Multimedia,
  Internet, Games, Education, System, Utilities, Settings, Accessibility,
  Science, Engineering, Wine, Waydroid). Search is scoped to the selected category, and the list
  refreshes automatically when applications are installed or removed.
- **Power actions** – suspend, shut down, reboot and switch user are
  available on the right of the search row (icons only, or icon + text via
  the settings).
- **Keyboard control** – arrows move through the grid, `Enter`/`Space`
  launch, `PageUp`/`PageDown` switch pages, `Home`/`End` jump to the ends,
  `Esc` closes menus/folder/launcher. Down from the search field enters the
  grid; Up from the first row returns to it.
- **Context menus** – right-click an application for the standard Kicker
  actions (desktop, task manager, edit, uninstall), “New Folder”, “Move to”
  and, inside a folder, “Remove from Folder”.
- **KWin integration** – a small C++ plugin requests blur behind the window
  and skips the task bar/switcher, the same way Plasma's Application
  Dashboard does.
- **Plasma theming** – light/dark colors from `Kirigami.Theme`, configurable
  background opacity, and the default panel icon turns monochrome when
  closed and colorful while the launcher is open.

## Requirements

Runtime:

- KDE Plasma 6.2 or newer on Wayland or X11
- `kpackagetool6` (part of `plasma-workspace`)

Build requirements for the optional window-effects plugin:

- Fedora: `sudo dnf install cmake gcc-c++ qt6-qtbase-devel qt6-qtdeclarative-devel kf6-kwindowsystem-devel kf6-kservice-devel`
- Arch: `sudo pacman -S cmake base-devel qt6-base qt6-declarative`
- Debian/Ubuntu: `sudo apt install cmake g++ qt6-base-dev qt6-declarative-dev libkf6windowsystem-dev libkf6service-dev`

Without those the widget still installs and runs; it just falls back to a
flat translucent background without KWin blur, task-bar skipping or the
application-category filter. If you install the plugin later, restart
plasmashell so the running session picks it up.

## Install

```sh
git clone <this-repository> plasma-appgrid
cd plasma-appgrid
./install.sh
```

`install.sh` installs the widget for the current user and builds/installs the
QML plugin system-wide (it asks for `sudo`). Afterwards:

- restart the shell: `systemctl --user restart plasma-plasmashell.service`
- or add the widget: right-click the panel → *Add Widgets…* → search
  **App Grid** → drag it onto a panel.

The panel button opens the launcher. The panel's application-launcher
shortcut (usually `Meta`) also opens it.

### Options

```sh
./install.sh --no-plugin     # widget only, no KWin blur / task-bar skip
./install.sh --uninstall     # remove the widget and the plugin
```

## Usage

- **Open/close**: click the panel button; close with the button again, `Esc`,
  or a left click on empty space.
- **Search**: start typing; the search results grid replaces the paged view.
- **Category**: use the options dropdown right of the search field; “All
  Applications” clears the filter.
- **Create a folder**: drag an application icon onto another icon, or
  right-click an application → *New Folder*.
- **Add to a folder**: drag an application icon onto the folder icon, or
  right-click it → *Move to → Folder*.
- **Open a folder**: click its tile. It replaces the first-level UI with a
  blurred backdrop and its own grid.
- **Rename/delete a folder**: pencil button in the folder header, or
  right-click the folder tile.
- **Reorder**: drag applications and folders; the manual order is stored in
  the widget configuration.
- **Power options**: buttons on the right of the search row.

## Settings

The widget's *Configure App Grid…* dialog offers:

- custom panel icon or icon-name
- grid columns/rows (`Auto` or fixed) and folder grid columns/rows
  (default 5×3)
- background opacity (100 % solid, 0 % fully blurred desktop)
- animations on/off
- show application names
- power buttons: icons only / icons and text
- reset all settings

## Known limitations

- **Wayland + KWin**: blur relies on `KWin`'s window blur; compositors other
  than KWin will show a translucent background instead.
- The launcher is a maximized frameless window, not a Plasma popup. It cannot
  be pinned/moved with modifier keys, and a window can occasionally be
  restored unmaximized by the compositor.
- On X11 the Plasma-shell integration symbol is unavailable, so the window may
  show up in the task bar; KWin blur still works. On compositors other than
  KWin only the translucent background remains.
- Pinned task-manager launchers are **not** hidden from the grid (Plasma
  exposes no reliable live signal); unpin from the task manager itself.
- The **Sort by name** action is not in the context menu; “Reset all
  settings” clears the stored order.
- **Panel launcher shortcut**: the widget declares
  `org.kde.plasma.launchermenu` so Plasma's “Application Launcher” shortcut
  (usually `Meta`) can open it. If you also keep Kickoff or another launcher
  on a panel, Plasma decides which one the shortcut activates; remove the
  other launcher or change the shortcut under *System Settings → Shortcuts →
  Plasma* if it opens the wrong widget.
- Only one application grid window exists per panel button.

## Development note

Most of this code was written with the help of AI coding assistants
and then reviewed, tested and adjusted by the maintainer on real Plasma 6
systems.
AI-generated code can be plausible but wrong: bug reports, patches and
careful review are very welcome. No warranty is provided (see the licence).

## License

GPL-2.0-or-later. See [LICENSE](LICENSE).
