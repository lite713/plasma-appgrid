/*
    SPDX-FileCopyrightText: 2026 App Grid contributors

    SPDX-License-Identifier: GPL-2.0-or-later

    Lightweight translation layer: the source strings stay English (for
    translators and for a future gettext catalog), and this table supplies the
    Simplified Chinese translation when the session language is Chinese.
*/

.pragma library

const zh_CN = {
    "App Grid": "应用网格",
    "General": "通用",
    "Show all applications": "显示所有应用",
    "Open the application grid": "打开应用网格",

    "Type to search applications…": "输入以搜索应用…",
    "No applications found": "没有找到匹配的应用",

    "Folder": "文件夹",
    "Rename folder": "重命名文件夹",
    "Rename Folder…": "重命名文件夹…",
    "Delete Folder": "删除文件夹",
    "Remove from Folder": "从文件夹中移出",

    "Columns:": "列数：",
    "Rows:": "行数：",
    "Fits the grid to the available space. Uncheck to pick a fixed count.":
        "自动适配可用空间；取消勾选可指定固定数量。",
    "Fits the folder panel to its contents. Uncheck to pick a fixed count.":
        "自动适配文件夹面板；取消勾选可指定固定数量。",
    "Folder columns:": "文件夹列数：",
    "Folder rows:": "文件夹行数：",
    "Auto": "自动",
    "Background opacity:": "背景透明度：",
    "Move to": "移动到",

    "Panel icon:": "面板图标：",
    "Appearance:": "外观：",
    "Show application names": "显示应用名称",
    "Animate the grid when it opens": "打开时播放动画",
    "Sort Applications by Name": "按名称排序应用",
    "Reset all settings": "重置全部设置",
    "All Applications": "全部应用",
    "New Folder": "新建文件夹",
    "Engineering": "工程",
    "Science": "科学",
    "Accessibility": "辅助功能",
    "Settings": "设置",
    "Utilities": "工具",
    "System": "系统",
    "Education": "教育",
    "Games": "游戏",
    "Internet": "互联网",
    "Sound & Video": "影音",
    "Graphics": "图像",
    "Development": "开发",
    "Office": "办公",
    "Icons and text": "图标和文字",
    "Icons only": "仅图标",
    "Power buttons:": "电源按钮：",
    "Shut Down": "关机",
    "Reboot": "重启",
    "Suspend": "睡眠",
    "Switch User": "切换用户",
    "Reset:": "重置：",
    "Choose…": "选择…",
    "Reset to default icon": "恢复默认图标"
};

/**
 * Translate an English source string for the given locale.
 * @param text English source string.
 * @param localeName Locale name such as "zh_CN".
 * @returns the translation when available, otherwise the source string.
 */
function t(text, localeName) {
    if (typeof localeName === "string" && localeName.substring(0, 2) === "zh"
            && zh_CN.hasOwnProperty(text)) {
        return zh_CN[text];
    }
    return text;
}
