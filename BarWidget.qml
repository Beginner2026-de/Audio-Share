import QtQuick
import Quickshell.Io
import qs.Ui as Ui
import qs.Commons as Commons
import "i18n.js" as I18n

Ui.Panel {
    id: root

    moduleName: "io.github.beginner2026-de.audio-share"
    manageIpc: false

    property string localeName: Qt.locale().name
    property bool virtualActive: false
    property int selectedCount: 0
    property int masterVolume: 100
    property bool masterMute: false
    property string scriptPath: Qt.resolvedUrl("scripts/audio-share.sh").toString().replace("file://", "")

    readonly property bool vertical: bar ? bar.vertical : false
    readonly property real barSize: bar ? bar.barSize : Commons.Style.bar.sizeHorizontal
    readonly property real slotSize: Commons.Style.bar && Commons.Style.bar.iconSlot
        ? Commons.Style.bar.iconSlot
        : barSize

    implicitWidth: vertical ? barSize : slotSize
    implicitHeight: vertical ? slotSize : barSize

    function t(key, vars) {
        return I18n.tr(root.localeName, key, vars)
    }

    function refreshStatus() {
        if (!statusProc.running) {
            statusProc.command = ["bash", root.scriptPath, "status"]
            statusProc.running = true
        }
    }

    onOpenedChanged: {
        if (opened) {
            panel.onPanelOpened()
        }
    }

    Component.onCompleted: refreshStatus()

    Timer {
        interval: 3000
        running: true
        repeat: true
        onTriggered: root.refreshStatus()
    }

    Process {
        id: statusProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(this.text)
                    root.virtualActive = Boolean(data.virtualActive)
                    root.masterVolume = Number(data.virtualVolume ?? 100)
                    root.masterMute = Boolean(data.virtualMute)
                    const sinks = Array.isArray(data.sinks) ? data.sinks : []
                    root.selectedCount = sinks.filter(s => s.selected).length
                } catch (e) {
                    // Ignoriere unvollstaendige Ausgaben beim Shell-Start
                }
            }
        }
    }

    Ui.WidgetButton {
        id: barButton
        anchors.fill: parent
        bar: root.bar
        text: root.t("widgetTitle")
        tooltipText: root.virtualActive
            ? root.t("widgetSubtitleActive", { count: root.selectedCount })
            : root.t("widgetSubtitleIdle")
        labelVisible: false
        hasVisualContent: true
        fixedWidth: root.vertical ? root.barSize : root.slotSize
        fixedHeight: root.vertical ? root.slotSize : root.barSize
        onPressed: root.toggle()

        Canvas {
            id: dualHeadphonesIcon
            width: 15
            height: 15
            anchors.centerIn: parent

            property color iconColor: root.virtualActive
                ? Commons.Color.accent
                : (barButton.foreground ?? Commons.Color.bar.text)

            onIconColorChanged: requestPaint()
            Component.onCompleted: requestPaint()

            function drawHeadphone(ctx, ox, oy, alpha) {
                ctx.save()
                ctx.globalAlpha = alpha
                ctx.strokeStyle = iconColor.toString()
                ctx.fillStyle = iconColor.toString()
                ctx.lineWidth = 1.35
                ctx.lineCap = "round"
                ctx.lineJoin = "round"

                // Kopfbuegel
                ctx.beginPath()
                ctx.arc(ox + 5.0, oy + 5.4, 4.0, Math.PI, 0, false)
                ctx.stroke()

                // Linke und rechte Ohrmuschel
                ctx.beginPath()
                ctx.roundedRect(ox + 0.8, oy + 5.2, 1.9, 3.4, 0.85, 0.85)
                ctx.roundedRect(ox + 7.3, oy + 5.2, 1.9, 3.4, 0.85, 0.85)
                ctx.fill()
                ctx.restore()
            }

            onPaint: {
                var ctx = getContext("2d")
                if (!ctx) return
                ctx.clearRect(0, 0, width, height)
                // Hinterer Kopfhoerer (leicht nach rechts oben versetzt)
                drawHeadphone(ctx, 4.0, 1.0, 0.58)
                // Vorderer Kopfhoerer (leicht nach links unten versetzt)
                drawHeadphone(ctx, 1.0, 4.2, 1.0)
            }
        }
    }

    Panel {
        id: panel
        anchorItem: barButton
        owner: root
        bar: root.bar
        open: root.opened
        hostWidget: root
        onDismissRequested: root.close()
    }
}
