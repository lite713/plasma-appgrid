#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 App Grid contributors
# SPDX-License-Identifier: GPL-2.0-or-later

set -euo pipefail

package="org.kde.plasma.appgrid"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mode="install"
with_plugin=1

usage() {
    cat <<USAGE
Usage: ./install.sh [options]

Installs (or upgrades) the App Grid Plasma widget for the current user and
builds the small C++ QML plugin that provides KWin blur and task-bar skipping.

Options:
  --no-plugin     Install the widget only (no blur, no task-bar skip).
  --uninstall     Remove the widget and the system-wide plugin.
  -h, --help      Show this help.

Build requirements (Fedora names): cmake gcc-c++ qt6-qtbase-devel
qt6-qtdeclarative-devel kf6-kwindowsystem-devel kf6-kservice-devel
USAGE
}

for arg in "$@"; do
    case "$arg" in
        --no-plugin) with_plugin=0 ;;
        --uninstall) mode="uninstall" ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $arg" >&2; usage >&2; exit 2 ;;
    esac
done

if ! command -v kpackagetool6 >/dev/null 2>&1; then
    echo "error: kpackagetool6 was not found. Install the Plasma SDK (plasma-workspace)." >&2
    exit 1
fi

SUDO="sudo"
if [ -n "${SUDO_ASKPASS:-}" ]; then
    SUDO="sudo -A"
fi

if command -v qtpaths6 >/dev/null 2>&1; then
    qml_dir="$(qtpaths6 --query QT_INSTALL_QML)"
else
    qml_dir=""
    for candidate in /usr/lib64/qt6/qml /usr/lib/qt6/qml /usr/lib/x86_64-linux-gnu/qt6/qml; do
        if [ -d "$candidate/org/kde/appgrid" ]; then
            qml_dir="$candidate"
            break
        fi
    done
    [ -n "$qml_dir" ] || qml_dir="/usr/lib64/qt6/qml"
fi
plugin="$qml_dir/org/kde/appgrid/libappgridsync.so"

cleanup_legacy_pin() {
    local script_dir="$HOME/.local/share/kwin/scripts/appgrid-pin"
    if [ -d "$script_dir" ]; then
        echo "Removing the legacy appgrid-pin KWin script ..."
        rm -rf "$script_dir"
        if command -v kwriteconfig6 >/dev/null 2>&1; then
            kwriteconfig6 --file kwinrc --group Plugins --key appgrid-pinEnabled --delete 2>/dev/null || true
        fi
    fi
}

cleanup_legacy_pin

if [ "$mode" = "uninstall" ]; then
    kpackagetool6 --type Plasma/Applet --remove "$package" || true
    if [ -f "$plugin" ]; then
        echo "Removing the QML plugin (needs sudo) ..."
        $SUDO rm -f "$plugin"
        $SUDO rm -f "$(dirname "$plugin")/qmldir"
        $SUDO rmdir --ignore-fail-on-non-empty "$(dirname "$plugin")" 2>/dev/null || true
    fi
    echo "Removed. Restart the shell if the panel still shows the old widget:"
    echo "  systemctl --user restart plasma-plasmashell.service"
    exit 0
fi

if kpackagetool6 --type Plasma/Applet --show "$package" >/dev/null 2>&1; then
    echo "Upgrading the widget ..."
    kpackagetool6 --type Plasma/Applet --upgrade "$here"
else
    echo "Installing the widget ..."
    kpackagetool6 --type Plasma/Applet --install "$here"
fi

if [ "$with_plugin" = "0" ]; then
    echo "Skipping the window-effects plugin (--no-plugin)."
else
    if ! command -v cmake >/dev/null 2>&1; then
        echo
        echo "WARNING: cmake was not found, so the window-effects plugin is missing."
        echo "The launcher still works, but without blur and task-bar skipping."
        echo "Install the build requirements listed by ./install.sh --help and re-run."
    else
        echo "Building the window-effects plugin ..."
        if ! cmake -S "$here/sync" -B "$here/sync/build" \
                -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release; then
            echo
            echo "error: configuring the plugin failed. On Fedora install:" >&2
            echo "  sudo dnf install cmake gcc-c++ qt6-qtbase-devel qt6-qtdeclarative-devel \\" >&2
            echo "      kf6-kwindowsystem-devel kf6-kservice-devel" >&2
            echo "On Arch: sudo pacman -S cmake base-devel qt6-base qt6-declarative kwin" >&2
            echo "On Debian/Ubuntu: sudo apt install cmake g++ qt6-base-dev qt6-declarative-dev libkf6windowsystem-dev libkf6service-dev" >&2
            exit 1
        fi
        cmake --build "$here/sync/build" -j"$(nproc)"
        echo "Installing the plugin (needs sudo) ..."
        $SUDO cmake --install "$here/sync/build"
    fi
fi

echo
echo "Done. Add the widget from the panel's \"Add Widgets...\" dialog (search for"
echo "\"App Grid\"), or restart the shell with:"
echo "  systemctl --user restart plasma-plasmashell.service"
