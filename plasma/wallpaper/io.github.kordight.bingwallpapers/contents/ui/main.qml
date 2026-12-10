/*
 * SPDX-FileCopyrightText: 2026 Kordight
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Window

import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.plasmoid

WallpaperItem {
    id: root

    readonly property string configuredLang: root.configuration.Language || "auto"
    readonly property bool isPl: configuredLang === "pl"
        || (configuredLang === "auto" && Qt.locale().name.toLowerCase().indexOf("pl") === 0)
    readonly property string imageUrl: root.configuration.Image || ""
    readonly property string titleText: root.configuration.Title || ""
    readonly property string infoUrl: root.configuration.InfoUrl || ""
    readonly property int revision: root.configuration.Revision || 0

    function tr(en, pl) {
        return root.isPl ? pl : en;
    }

    function runBingCli(args) {
        var cmd = '"$HOME/.local/bin/plasma-bing-wallpapers" ' + args + ' # ' + Date.now();
        execSource.connectSource(cmd);
    }

    Plasma5Support.DataSource {
        id: execSource
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            disconnectSource(sourceName);
        }
    }

    Component.onCompleted: {
        if (!root.imageUrl || root.imageUrl.length === 0) {
            bootstrapTimer.start();
        }
    }

    Timer {
        id: bootstrapTimer
        interval: 1200
        repeat: false
        onTriggered: {
            if (!root.imageUrl || root.imageUrl.length === 0) {
                root.runBingCli("update --force");
            }
        }
    }

    contextualActions: [
        PlasmaCore.Action {
            text: root.tr("Refresh Bing Wallpapers", "Odśwież tapety Bing")
            icon.name: "view-refresh"
            onTriggered: root.runBingCli("update --force --notify")
        },
        PlasmaCore.Action {
            text: root.tr("Shuffle Wallpapers", "Losuj inne tapety")
            icon.name: "media-playlist-shuffle"
            onTriggered: root.runBingCli("shuffle --notify")
        },
        PlasmaCore.Action {
            text: root.tr("Swap Monitor Wallpapers", "Zamień tapety na monitorach")
            icon.name: "object-flip-horizontal"
            onTriggered: root.runBingCli("swap")
        },
        PlasmaCore.Action {
            text: root.tr("Open Wallpaper Image", "Otwórz plik tapety")
            icon.name: "document-open"
            visible: root.imageUrl.length > 0
            onTriggered: Qt.openUrlExternally(root.imageUrl)
        },
        PlasmaCore.Action {
            text: root.titleText.length > 0
                ? root.tr("About \u201c" + root.titleText + "\u201d", "Informacje o \u201e" + root.titleText + "\u201d")
                : root.tr("About This Image", "Informacje o tym zdjęciu")
            icon.name: "help-about-symbolic"
            visible: root.infoUrl.length > 0
            onTriggered: Qt.openUrlExternally(root.infoUrl)
        }
    ]

    Rectangle {
        id: backgroundColor
        anchors.fill: parent
        color: root.configuration.Color || "#111317"
        Behavior on color {
            ColorAnimation { duration: Kirigami.Units.longDuration }
        }
    }

    QQC2.StackView {
        id: imageView
        anchors.fill: parent

        readonly property int fillMode: root.configuration.FillMode !== undefined
            ? root.configuration.FillMode
            : Image.PreserveAspectCrop
        readonly property size sourceSize: Qt.size(
            Math.max(1, Math.round(imageView.width * Screen.devicePixelRatio)),
            Math.max(1, Math.round(imageView.height * Screen.devicePixelRatio))
        )
        property Item pendingImage
        property bool doesSkipAnimation: true
        property string loadedSource: ""

        onFillModeChanged: Qt.callLater(imageView.loadImage)
        onSourceSizeChanged: Qt.callLater(imageView.loadImage)

        Connections {
            target: root
            function onImageUrlChanged() { Qt.callLater(imageView.loadImage); }
            function onRevisionChanged() { Qt.callLater(imageView.loadImage); }
        }

        Component.onCompleted: Qt.callLater(imageView.loadImage)

        function loadImage() {
            if (!root.imageUrl || root.imageUrl.length === 0) {
                return;
            }
            if (imageView.pendingImage) {
                imageView.pendingImage.statusChanged.disconnect(imageView.replaceWhenLoaded);
                imageView.pendingImage.destroy();
                imageView.pendingImage = null;
            }

            imageView.doesSkipAnimation = imageView.empty
                || (imageView.currentItem && imageView.loadedSource === root.imageUrl);

            imageView.pendingImage = imageComponent.createObject(imageView, {
                "source": root.imageUrl,
                "fillMode": imageView.fillMode,
                "opacity": imageView.doesSkipAnimation ? 1 : 0,
                "sourceSize": imageView.sourceSize,
                "width": imageView.width,
                "height": imageView.height
            });
            imageView.pendingImage.statusChanged.connect(imageView.replaceWhenLoaded);
            imageView.replaceWhenLoaded();
        }

        function replaceWhenLoaded() {
            if (!imageView.pendingImage || imageView.pendingImage.status === Image.Loading) {
                return;
            }
            imageView.pendingImage.statusChanged.disconnect(imageView.replaceWhenLoaded);
            if (imageView.pendingImage.status === Image.Error) {
                imageView.pendingImage.destroy();
                imageView.pendingImage = null;
                return;
            }
            imageView.loadedSource = root.imageUrl;
            imageView.replace(
                imageView.pendingImage,
                {},
                imageView.doesSkipAnimation ? QQC2.StackView.Immediate : QQC2.StackView.Transition
            );
            imageView.pendingImage = null;
        }

        Component {
            id: imageComponent

            Image {
                asynchronous: true
                cache: false
                autoTransform: true
                smooth: true

                QQC2.StackView.onActivated: root.accentColorChanged()
                QQC2.StackView.onDeactivated: destroy()
                QQC2.StackView.onRemoved: destroy()
            }
        }

        replaceEnter: Transition {
            OpacityAnimator {
                id: replaceEnterOpacityAnimator
                to: 1
                duration: Math.round(Kirigami.Units.veryLongDuration * 3)
            }
        }

        replaceExit: Transition {
            PauseAnimation {
                duration: replaceEnterOpacityAnimator.duration + 300
            }
        }
    }
}
