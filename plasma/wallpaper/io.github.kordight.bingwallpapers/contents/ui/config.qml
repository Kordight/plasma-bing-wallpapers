/*
 * SPDX-FileCopyrightText: 2026 Kordight
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.kquickcontrols as KQC2
import org.kde.plasma.plasma5support as Plasma5Support

Kirigami.FormLayout {
    id: root
    twinFormLayouts: parentLayout

    property var configDialog
    property var wallpaperConfiguration

    property string cfg_Image
    property string cfg_ImageDefault
    property int cfg_FillMode
    property int cfg_FillModeDefault
    property alias cfg_Color: colorButton.color
    property color cfg_ColorDefault
    property string cfg_Title
    property string cfg_TitleDefault
    property string cfg_Author
    property string cfg_AuthorDefault
    property string cfg_Copyright
    property string cfg_CopyrightDefault
    property string cfg_InfoUrl
    property string cfg_InfoUrlDefault
    property string cfg_Market
    property string cfg_MarketDefault
    property string cfg_StartDate
    property string cfg_StartDateDefault
    property string cfg_CanonicalId
    property string cfg_CanonicalIdDefault
    property string cfg_OutputName
    property string cfg_OutputNameDefault
    property int cfg_ScreenIndex
    property int cfg_ScreenIndexDefault
    property string cfg_Language
    property string cfg_LanguageDefault
    property int cfg_Revision
    property int cfg_RevisionDefault

    property alias formLayout: root

    property string activeLanguage: cfg_Language || "auto"
    readonly property bool isPl: activeLanguage === "pl"
        || (activeLanguage === "auto" && Qt.locale().name.toLowerCase().indexOf("pl") === 0)
    property bool busy: false
    property var serviceStatus: null
    property bool loadingConfig: false

    readonly property var currentScreenData: {
        if (!serviceStatus || !serviceStatus.current || !serviceStatus.current.desktops) {
            return null;
        }
        var desks = serviceStatus.current.desktops;
        if (cfg_ScreenIndex >= 0 && cfg_ScreenIndex < desks.length) {
            return desks[cfg_ScreenIndex];
        }
        return desks.length > 0 ? desks[0] : null;
    }

    readonly property string effectiveImage: (currentScreenData && currentScreenData.path)
        ? ("file://" + currentScreenData.path) : (cfg_Image || "")
    readonly property string effectiveTitle: (currentScreenData && currentScreenData.title)
        ? currentScreenData.title : (cfg_Title || "")
    readonly property string effectiveAuthor: (currentScreenData && currentScreenData.author)
        ? currentScreenData.author : (cfg_Author || "")

    readonly property var marketsModel: [
        { code: "pl-PL", label: "Polska (pl-PL)" },
        { code: "en-US", label: "United States (en-US)" },
        { code: "en-GB", label: "United Kingdom (en-GB)" },
        { code: "ja-JP", label: "Japan (ja-JP)" },
        { code: "de-DE", label: "Deutschland (de-DE)" },
        { code: "fr-FR", label: "France (fr-FR)" },
        { code: "es-ES", label: "España (es-ES)" },
        { code: "it-IT", label: "Italia (it-IT)" },
        { code: "en-CA", label: "Canada (en-CA)" },
        { code: "en-AU", label: "Australia (en-AU)" },
        { code: "zh-CN", label: "China (zh-CN)" },
        { code: "pt-BR", label: "Brasil (pt-BR)" }
    ]

    function tr(en, pl) {
        return root.isPl ? pl : en;
    }

    function runCli(tag, args) {
        var cmd = '"$HOME/.local/bin/plasma-bing-wallpapers" ' + args + ' # ' + tag + ':' + Date.now();
        execSource.connectSource(cmd);
    }

    function fetchStatus() {
        runCli("status", "status --json");
    }

    function setConfigKey(key, value) {
        if (root.loadingConfig) {
            return;
        }
        var safeVal = String(value).replace(/'/g, "");
        runCli("config", "config --json --set '" + key + "=" + safeVal + "'");
    }

    function findMarketIndex(code) {
        for (var i = 0; i < marketsModel.length; i++) {
            if (marketsModel[i].code === code) {
                return i;
            }
        }
        return 0;
    }

    function showBanner(type, text) {
        statusBanner.type = type;
        statusBanner.text = text;
        statusBanner.visible = true;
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
                        var parsed = JSON.parse(stdout);
                        root.serviceStatus = parsed;
                        root.loadingConfig = true;
                        var cfg = parsed.config || {};
                        desktopMarketCombo.currentIndex = root.findMarketIndex(cfg.desktop_market || "pl-PL");
                        lockMarketCombo.currentIndex = root.findMarketIndex(cfg.lock_market || "ja-JP");
                        portraitCombo.currentIndex = (cfg.portrait_mode === "uhd") ? 1 : 0;
                        var lang = cfg.language || "auto";
                        root.activeLanguage = lang;
                        languageCombo.currentIndex = (lang === "en") ? 1 : ((lang === "pl") ? 2 : 0);
                        syncLockCheck.checked = cfg.sync_lock_screen !== false;
                        pausedCheck.checked = !!cfg.paused;
                        keepDaysSpin.value = cfg.keep_days || 14;
                        root.loadingConfig = false;
                    } catch (e) {
                        root.loadingConfig = false;
                    }
                }
            } else if (sourceName.indexOf("# action:") !== -1) {
                root.busy = false;
                if (exitCode === 0) {
                    root.showBanner(
                        Kirigami.MessageType.Positive,
                        root.tr("Wallpapers updated without duplicates.", "Tapety zostały zaktualizowane bez duplikatów.")
                    );
                } else {
                    root.showBanner(
                        Kirigami.MessageType.Error,
                        root.tr("Update failed. Check network connection.", "Aktualizacja nie powiodła się. Sprawdź połączenie z internetem.")
                    );
                }
                root.fetchStatus();
            } else if (sourceName.indexOf("# config:") !== -1) {
                if (exitCode === 0) {
                    root.showBanner(
                        Kirigami.MessageType.Information,
                        root.tr("Service settings saved.", "Zapisano ustawienia usługi.")
                    );
                }
            }
        }
    }

    Component.onCompleted: {
        resizeComboBox.setMethod();
        fetchStatus();
    }

    onCfg_FillModeChanged: resizeComboBox.setMethod()

    QQC2.ComboBox {
        id: resizeComboBox
        Kirigami.FormData.label: root.tr("Positioning:", "Pozycjonowanie:")
        model: [
            { label: root.tr("Scaled and cropped", "Przeskalowane i przycięte"), fillMode: Image.PreserveAspectCrop },
            { label: root.tr("Scaled", "Rozciągnięte"), fillMode: Image.Stretch },
            { label: root.tr("Scaled, keep proportions", "Przeskalowane z zachowaniem proporcji"), fillMode: Image.PreserveAspectFit },
            { label: root.tr("Centered", "Wyśrodkowane"), fillMode: Image.Pad },
            { label: root.tr("Tiled", "Kafelki"), fillMode: Image.Tile }
        ]
        textRole: "label"
        onActivated: cfg_FillMode = model[currentIndex].fillMode

        function setMethod() {
            for (var i = 0; i < model.length; i++) {
                if (model[i].fillMode === cfg_FillMode) {
                    currentIndex = i;
                    return;
                }
            }
            currentIndex = 0;
        }
    }

    KQC2.ColorButton {
        id: colorButton
        Kirigami.FormData.label: root.tr("Background color:", "Kolor tła:")
        dialogTitle: root.tr("Select Background Color", "Wybierz kolor tła")
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: root.tr("Bing Dynamic Service", "Usługa dynamicznych tapet Bing")
    }

    QQC2.ComboBox {
        id: languageCombo
        Kirigami.FormData.label: root.tr("Plugin language:", "Język wtyczki:")
        model: [
            root.tr("Automatic (System locale)", "Automatyczny (język systemu)"),
            "English",
            "Polski"
        ]
        onActivated: {
            var code = currentIndex === 1 ? "en" : (currentIndex === 2 ? "pl" : "auto");
            root.activeLanguage = code;
            cfg_Language = code;
            root.setConfigKey("language", code);
        }
    }

    QQC2.ComboBox {
        id: desktopMarketCombo
        Kirigami.FormData.label: root.tr("Desktop market:", "Region pulpitu:")
        model: root.marketsModel
        textRole: "label"
        onActivated: root.setConfigKey("desktop_market", root.marketsModel[currentIndex].code)
    }

    QQC2.ComboBox {
        id: lockMarketCombo
        Kirigami.FormData.label: root.tr("Lock screen market:", "Region ekranu blokady:")
        model: root.marketsModel
        textRole: "label"
        enabled: syncLockCheck.checked
        onActivated: root.setConfigKey("lock_market", root.marketsModel[currentIndex].code)
    }

    QQC2.ComboBox {
        id: portraitCombo
        Kirigami.FormData.label: root.tr("Vertical monitors:", "Monitory pionowe:")
        model: [
            root.tr("Native portrait crop (1080×1920)", "Natywny kadr pionowy (1080×1920)"),
            root.tr("Always 4K UHD (cropped)", "Zawsze 4K UHD (przycinane)")
        ]
        onActivated: root.setConfigKey("portrait_mode", currentIndex === 1 ? "uhd" : "auto")
    }

    QQC2.SpinBox {
        id: keepDaysSpin
        Kirigami.FormData.label: root.tr("Keep cache (days):", "Przechowuj pamięć podręczną (dni):")
        from: 1
        to: 90
        value: 14
        onValueModified: root.setConfigKey("keep_days", value)
    }

    QQC2.CheckBox {
        id: syncLockCheck
        text: root.tr("Assign a distinct wallpaper to the lock screen", "Ustawiaj inną tapetę na ekranie blokady")
        checked: true
        onToggled: root.setConfigKey("sync_lock_screen", checked ? "true" : "false")
    }

    QQC2.CheckBox {
        id: pausedCheck
        text: root.tr("Pause automatic scheduled updates", "Wstrzymaj automatyczne aktualizacje")
        checked: false
        onToggled: root.setConfigKey("paused", checked ? "true" : "false")
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: root.tr("Current Wallpaper", "Bieżąca tapeta")
    }

    Rectangle {
        id: previewCard
        Kirigami.FormData.label: root.tr("Preview:", "Podgląd:")
        implicitWidth: 280
        implicitHeight: 158
        radius: Kirigami.Units.cornerRadius
        color: cfg_Color || "#111317"
        border.width: 1
        border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.2)
        clip: true

        Image {
            anchors.fill: parent
            anchors.margins: 1
            source: root.effectiveImage
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            cache: false
        }

        QQC2.BusyIndicator {
            anchors.centerIn: parent
            running: root.busy
            visible: root.busy
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: root.effectiveImage ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: {
                if (root.effectiveImage && root.effectiveImage.length > 0) {
                    Qt.openUrlExternally(root.effectiveImage);
                }
            }
        }
    }

    Kirigami.SelectableLabel {
        Kirigami.FormData.label: root.tr("Title:", "Tytuł:")
        Layout.fillWidth: true
        Layout.maximumWidth: 360
        font.bold: true
        wrapMode: Text.WordWrap
        text: root.effectiveTitle || root.tr("Not yet fetched", "Jeszcze nie pobrano")
    }

    Kirigami.SelectableLabel {
        Kirigami.FormData.label: root.tr("Author:", "Autor:")
        Layout.fillWidth: true
        Layout.maximumWidth: 360
        wrapMode: Text.WordWrap
        visible: root.effectiveAuthor.length > 0
        text: root.effectiveAuthor
    }

    QQC2.Label {
        Kirigami.FormData.label: root.tr("Cache:", "Pamięć podręczna:")
        Layout.fillWidth: true
        opacity: 0.8
        text: {
            if (!root.serviceStatus || !root.serviceStatus.cache) {
                return root.tr("Loading…", "Wczytywanie…");
            }
            var c = root.serviceStatus.cache;
            var mb = (c.total_bytes / (1024 * 1024)).toFixed(1);
            return root.tr(
                c.unique_images + " unique images • " + mb + " MB • " + c.duplicate_files + " duplicates",
                c.unique_images + " unikalnych obrazów • " + mb + " MB • " + c.duplicate_files + " duplikatów"
            );
        }
    }

    Flow {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        QQC2.Button {
            icon.name: "view-refresh"
            text: root.tr("Refresh Now", "Odśwież teraz")
            enabled: !root.busy
            onClicked: {
                root.busy = true;
                root.runCli("action", "update --force");
            }
        }

        QQC2.Button {
            icon.name: "media-playlist-shuffle"
            text: root.tr("Shuffle", "Losuj")
            enabled: !root.busy
            onClicked: {
                root.busy = true;
                root.runCli("action", "shuffle");
            }
        }

        QQC2.Button {
            icon.name: "object-flip-horizontal"
            text: root.tr("Swap Monitors", "Zamień monitory")
            enabled: !root.busy
            onClicked: {
                root.busy = true;
                root.runCli("action", "swap");
            }
        }

        QQC2.Button {
            icon.name: "document-open-folder"
            text: root.tr("Open Folder", "Otwórz folder")
            onClicked: {
                if (root.serviceStatus && root.serviceStatus.cache && root.serviceStatus.cache.directory) {
                    Qt.openUrlExternally("file://" + root.serviceStatus.cache.directory + "/images");
                }
            }
        }
    }

    Kirigami.InlineMessage {
        id: statusBanner
        Kirigami.FormData.isSection: true
        Layout.fillWidth: true
        showCloseButton: true
        visible: false
    }
}
