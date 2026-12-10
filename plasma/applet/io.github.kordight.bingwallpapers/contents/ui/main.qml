/*
 * SPDX-FileCopyrightText: 2026 Kordight
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    readonly property string configuredLang: (statusData && statusData.config && statusData.config.language)
        ? statusData.config.language : "auto"
    readonly property bool isPl: configuredLang === "pl"
        || (configuredLang === "auto" && Qt.locale().name.toLowerCase().indexOf("pl") === 0)
    property var statusData: null
    property bool busy: false
    property string lastError: ""

    readonly property bool isPaused: !!(statusData && statusData.paused)
    readonly property var desktopList: (statusData && statusData.current && statusData.current.desktops)
        ? statusData.current.desktops : []
    readonly property var lockItem: (statusData && statusData.current && statusData.current.lock)
        ? statusData.current.lock : null
    readonly property var cacheInfo: (statusData && statusData.cache) ? statusData.cache : null

    switchWidth: Kirigami.Units.gridUnit * 18
    switchHeight: Kirigami.Units.gridUnit * 16

    function tr(en, pl) {
        return root.isPl ? pl : en;
    }

    function runCli(tag, args) {
        var cmd = "sh -c '\"${HOME}/.local/bin/plasma-bing-wallpapers\" " + args + "' # " + tag + ":" + Date.now();
        execSource.connectSource(cmd);
    }

    function refreshStatus() {
        runCli("status", "status --json");
    }

    function runAction(args) {
        if (root.busy) {
            return;
        }
        root.busy = true;
        root.lastError = "";
        runCli("action", args);
    }

    toolTipMainText: root.isPaused
        ? root.tr("Bing Wallpapers (Paused)", "Tapety Bing (wstrzymane)")
        : root.tr("Bing Dynamic Wallpapers", "Dynamiczne tapety Bing")

    toolTipSubText: {
        if (root.busy) {
            return root.tr("Updating wallpapers…", "Aktualizowanie tapet…");
        }
        if (root.desktopList.length > 0) {
            var lines = [];
            for (var i = 0; i < root.desktopList.length; i++) {
                var d = root.desktopList[i];
                lines.push((d.output_name || ("Screen " + (i + 1))) + ": " + (d.title || ""));
            }
            if (root.lockItem && root.lockItem.title) {
                lines.push(root.tr("Lock: ", "Blokada: ") + root.lockItem.title);
            }
            return lines.join("\n");
        }
        return root.tr("Click to manage daily Bing wallpapers", "Kliknij, aby zarządzać codziennymi tapetami Bing");
    }

    Plasma5Support.DataSource {
        id: execSource
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            var stdout = String(data["stdout"] || "").trim();
            var exitCode = data["exit code"] || 0;
            disconnectSource(sourceName);

            if (sourceName.indexOf("# status:") !== -1) {
                if (stdout.length > 0) {
                    try {
                        root.statusData = JSON.parse(stdout);
                    } catch (e) {
                        // Ignore malformed partial output
                    }
                }
            } else if (sourceName.indexOf("# action:") !== -1) {
                root.busy = false;
                if (exitCode !== 0) {
                    root.lastError = root.tr(
                        "Failed to update wallpapers. Check internet connection.",
                        "Nie udało się zaktualizować tapet. Sprawdź połączenie sieciowe."
                    );
                }
                root.refreshStatus();
            }
        }
    }

    onExpandedChanged: {
        if (expanded) {
            refreshStatus();
        }
    }

    Component.onCompleted: refreshStatus()

    Timer {
        interval: 300000
        running: true
        repeat: true
        onTriggered: root.refreshStatus()
    }

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: root.tr("Refresh Bing Wallpapers", "Odśwież tapety Bing")
            icon.name: "view-refresh"
            onTriggered: root.runAction("update --force --notify")
        },
        PlasmaCore.Action {
            text: root.tr("Shuffle Wallpapers", "Losuj inne tapety")
            icon.name: "media-playlist-shuffle"
            onTriggered: root.runAction("shuffle --notify")
        },
        PlasmaCore.Action {
            text: root.tr("Swap Monitor Wallpapers", "Zamień tapety na monitorach")
            icon.name: "object-flip-horizontal"
            visible: root.desktopList.length > 1
            onTriggered: root.runAction("swap")
        },
        PlasmaCore.Action {
            text: root.isPaused
                ? root.tr("Resume Automatic Updates", "Wznów automatyczne aktualizacje")
                : root.tr("Pause Automatic Updates", "Wstrzymaj automatyczne aktualizacje")
            icon.name: root.isPaused ? "media-playback-start" : "media-playback-pause"
            onTriggered: root.runAction(root.isPaused ? "resume" : "pause")
        },
        PlasmaCore.Action {
            text: root.isPl ? "Switch Language: English" : "Zmień język: Polski"
            icon.name: "preferences-desktop-locale"
            onTriggered: root.runAction("config --set language=" + (root.isPl ? "en" : "pl"))
        },
        PlasmaCore.Action {
            text: root.tr("Open Wallpaper Folder", "Otwórz folder tapet")
            icon.name: "document-open-folder"
            visible: !!(root.cacheInfo && root.cacheInfo.directory)
            onTriggered: Qt.openUrlExternally("file://" + root.cacheInfo.directory + "/images")
        }
    ]

    compactRepresentation: MouseArea {
        id: compactRoot
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: function(mouse) {
            if (mouse.button === Qt.MiddleButton) {
                root.runAction("shuffle --notify");
            } else {
                root.expanded = !root.expanded;
            }
        }

        Kirigami.Icon {
            id: trayIcon
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height)
            height: width
            source: "preferences-desktop-wallpaper"
            active: compactRoot.containsMouse
            opacity: root.isPaused ? 0.5 : 1.0
        }

        QQC2.BusyIndicator {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height)
            height: width
            running: root.busy
            visible: root.busy
        }
    }

    fullRepresentation: PlasmaExtras.Representation {
        id: fullRep
        implicitWidth: Kirigami.Units.gridUnit * 23
        implicitHeight: Kirigami.Units.gridUnit * 21
        collapseMarginsHint: true

        header: PlasmaExtras.PlasmoidHeading {
            contentItem: RowLayout {
                spacing: Kirigami.Units.smallSpacing

                Kirigami.Icon {
                    source: "preferences-desktop-wallpaper"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Kirigami.Heading {
                        level: 3
                        text: root.tr("Bing Wallpapers", "Tapety Bing")
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    PlasmaComponents.Label {
                        font: Kirigami.Theme.smallFont
                        opacity: 0.72
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        text: {
                            if (root.busy) {
                                return root.tr("Fetching wallpapers…", "Pobieranie tapet…");
                            }
                            if (root.isPaused) {
                                return root.tr("Automatic updates paused", "Aktualizacje wstrzymane");
                            }
                            if (root.statusData && root.statusData.updated_at) {
                                return root.tr("Updated ", "Zaktualizowano ") + String(root.statusData.updated_at).replace("T", " ").slice(0, 16);
                            }
                            return root.tr("Ready", "Gotowe");
                        }
                    }
                }

                PlasmaComponents.ToolButton {
                    icon.name: root.isPaused ? "media-playback-start" : "media-playback-pause"
                    enabled: !root.busy
                    onClicked: root.runAction(root.isPaused ? "resume" : "pause")
                    PlasmaComponents.ToolTip.visible: hovered
                    PlasmaComponents.ToolTip.text: root.isPaused
                        ? root.tr("Resume automatic updates", "Wznów automatyczne aktualizacje")
                        : root.tr("Pause automatic updates", "Wstrzymaj automatyczne aktualizacje")
                }

                PlasmaComponents.ToolButton {
                    icon.name: "object-flip-horizontal"
                    visible: root.desktopList.length > 1
                    enabled: !root.busy
                    onClicked: root.runAction("swap")
                    PlasmaComponents.ToolTip.visible: hovered
                    PlasmaComponents.ToolTip.text: root.tr("Swap monitor wallpapers", "Zamień tapety na monitorach")
                }

                PlasmaComponents.ToolButton {
                    icon.name: "media-playlist-shuffle"
                    enabled: !root.busy
                    onClicked: root.runAction("shuffle")
                    PlasmaComponents.ToolTip.visible: hovered
                    PlasmaComponents.ToolTip.text: root.tr("Shuffle to fresh wallpapers", "Wylosuj nowe tapety")
                }

                PlasmaComponents.ToolButton {
                    icon.name: "view-refresh"
                    enabled: !root.busy
                    onClicked: root.runAction("update --force")
                    PlasmaComponents.ToolTip.visible: hovered
                    PlasmaComponents.ToolTip.text: root.tr("Refresh now", "Odśwież teraz")
                }
            }
        }

        contentItem: PlasmaComponents.ScrollView {
            id: scrollView
            contentWidth: availableWidth

            ColumnLayout {
                width: scrollView.availableWidth
                spacing: Kirigami.Units.smallSpacing

                Item { Layout.preferredHeight: Kirigami.Units.smallSpacing }

                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.smallSpacing
                    Layout.rightMargin: Kirigami.Units.smallSpacing
                    visible: root.lastError.length > 0
                    type: Kirigami.MessageType.Error
                    text: root.lastError
                    showCloseButton: true
                    onVisibleChanged: {
                        if (!visible) {
                            root.lastError = "";
                        }
                    }
                }

                Repeater {
                    model: root.desktopList

                    delegate: WallpaperCard {
                        Layout.fillWidth: true
                        Layout.leftMargin: Kirigami.Units.smallSpacing
                        Layout.rightMargin: Kirigami.Units.smallSpacing
                        badgeText: (modelData.output_name || (root.tr("Monitor ", "Monitor ") + (index + 1)))
                            + " • " + (modelData.width || "?") + "×" + (modelData.height || "?")
                        marketText: modelData.market || ""
                        imagePath: modelData.path ? ("file://" + modelData.path) : ""
                        titleText: modelData.title || ""
                        authorText: modelData.author || ""
                        infoUrl: modelData.info_url || ""
                    }
                }

                WallpaperCard {
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.smallSpacing
                    Layout.rightMargin: Kirigami.Units.smallSpacing
                    visible: root.lockItem !== null
                    badgeText: root.tr("Lock Screen", "Ekran blokady")
                    marketText: (root.lockItem && root.lockItem.market) ? root.lockItem.market : ""
                    imagePath: (root.lockItem && root.lockItem.path) ? ("file://" + root.lockItem.path) : ""
                    titleText: (root.lockItem && root.lockItem.title) ? root.lockItem.title : ""
                    authorText: (root.lockItem && root.lockItem.author) ? root.lockItem.author : ""
                    infoUrl: (root.lockItem && root.lockItem.info_url) ? root.lockItem.info_url : ""
                }

                Kirigami.PlaceholderMessage {
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.largeSpacing * 2
                    visible: root.desktopList.length === 0 && !root.busy
                    icon.name: "preferences-desktop-wallpaper"
                    text: root.tr("No wallpapers synced yet", "Brak zsynchronizowanych tapet")
                    helpfulAction: Kirigami.Action {
                        icon.name: "view-refresh"
                        text: root.tr("Fetch Today's Wallpapers", "Pobierz dzisiejsze tapety")
                        onTriggered: root.runAction("update --force")
                    }
                }

                Item { Layout.preferredHeight: Kirigami.Units.smallSpacing }
            }
        }

        footer: PlasmaExtras.PlasmoidHeading {
            position: QQC2.ToolBar.Footer
            contentItem: RowLayout {
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    font: Kirigami.Theme.smallFont
                    opacity: 0.78
                    elide: Text.ElideRight
                    text: {
                        if (!root.cacheInfo) {
                            return "";
                        }
                        var mb = (root.cacheInfo.total_bytes / (1024 * 1024)).toFixed(1);
                        return root.tr(
                            root.cacheInfo.unique_images + " unique • " + mb + " MB • " + root.cacheInfo.duplicate_files + " dupes",
                            root.cacheInfo.unique_images + " unikalnych • " + mb + " MB • " + root.cacheInfo.duplicate_files + " dupl."
                        );
                    }
                }

                PlasmaComponents.ToolButton {
                    icon.name: "edit-clear-history"
                    enabled: !root.busy
                    onClicked: root.runAction("cleanup")
                    PlasmaComponents.ToolTip.visible: hovered
                    PlasmaComponents.ToolTip.text: root.tr("Clean old cache", "Wyczyść starą pamięć podręczną")
                }

                PlasmaComponents.ToolButton {
                    icon.name: "document-open-folder"
                    visible: !!(root.cacheInfo && root.cacheInfo.directory)
                    onClicked: Qt.openUrlExternally("file://" + root.cacheInfo.directory + "/images")
                    PlasmaComponents.ToolTip.visible: hovered
                    PlasmaComponents.ToolTip.text: root.tr("Open wallpaper folder", "Otwórz folder tapet")
                }
            }
        }
    }

    component WallpaperCard: Rectangle {
        id: card
        property string badgeText: ""
        property string marketText: ""
        property string imagePath: ""
        property string titleText: ""
        property string authorText: ""
        property string infoUrl: ""

        implicitHeight: cardRow.implicitHeight + Kirigami.Units.smallSpacing * 2
        radius: Kirigami.Units.cornerRadius
        color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05)
        border.width: 1
        border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12)

        RowLayout {
            id: cardRow
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.smallSpacing

            Rectangle {
                Layout.preferredWidth: 92
                Layout.preferredHeight: 58
                Layout.alignment: Qt.AlignVCenter
                radius: Math.max(2, Kirigami.Units.cornerRadius - 2)
                color: Kirigami.Theme.backgroundColor
                clip: true

                Image {
                    anchors.fill: parent
                    source: card.imagePath
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    cache: false
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: card.imagePath.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (card.imagePath.length > 0) {
                            Qt.openUrlExternally(card.imagePath);
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    PlasmaComponents.Label {
                        text: card.badgeText
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        font.bold: true
                        color: Kirigami.Theme.highlightColor
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    PlasmaComponents.Label {
                        visible: card.marketText.length > 0
                        text: card.marketText
                        font: Kirigami.Theme.smallFont
                        opacity: 0.65
                    }
                }

                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    text: card.titleText
                    font.bold: true
                    elide: Text.ElideRight
                    maximumLineCount: 2
                    wrapMode: Text.WordWrap
                }

                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    visible: card.authorText.length > 0
                    text: card.authorText
                    font: Kirigami.Theme.smallFont
                    opacity: 0.72
                    elide: Text.ElideRight
                }
            }

            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 0

                PlasmaComponents.ToolButton {
                    icon.name: "document-open"
                    visible: card.imagePath.length > 0
                    onClicked: Qt.openUrlExternally(card.imagePath)
                    PlasmaComponents.ToolTip.visible: hovered
                    PlasmaComponents.ToolTip.text: root.tr("Open image", "Otwórz obraz")
                }

                PlasmaComponents.ToolButton {
                    icon.name: "help-about-symbolic"
                    visible: card.infoUrl.length > 0
                    onClicked: Qt.openUrlExternally(card.infoUrl)
                    PlasmaComponents.ToolTip.visible: hovered
                    PlasmaComponents.ToolTip.text: root.tr("About this photo", "Informacje o zdjęciu")
                }
            }
        }
    }
}
