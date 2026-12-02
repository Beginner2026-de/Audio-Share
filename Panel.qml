import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.Ui as Ui
import qs.Commons as Commons
import "i18n.js" as I18n

Ui.KeyboardPanel {
    id: panelRoot

    signal dismissRequested()

    property var hostWidget: null
    property bool scrollTopPending: false

    property string localeName: Qt.locale().name
    property bool virtualActive: false
    property int virtualVolume: 100
    property bool virtualMute: false
    property var sinks: []
    property bool busy: false
    property string statusMessage: ""
    property string scriptPath: Qt.resolvedUrl("scripts/audio-share.sh").toString().replace("file://", "")

    // Native Omarchy-Theme-Farben (qualifiziert ueber Commons.Color fuer Qt 6.12)
    readonly property color themeBg: Commons.Color.popups.background
    readonly property color themeFg: Commons.Color.popups.text
    readonly property color themeAccent: Commons.Color.accent
    readonly property color themeBorder: Commons.Color.popups.border
    readonly property color themeError: Commons.Color.urgent

    readonly property color themeCardBg: Qt.rgba(themeFg.r, themeFg.g, themeFg.b, 0.05)
    readonly property color themeCardSelectedBg: Qt.rgba(themeAccent.r, themeAccent.g, themeAccent.b, 0.12)
    readonly property color themeMutedFg: Qt.rgba(themeFg.r, themeFg.g, themeFg.b, 0.65)
    readonly property color themeTrackBg: Qt.rgba(themeFg.r, themeFg.g, themeFg.b, 0.18)

    focusTarget: keyCatcher
    contentWidth: panelRoot.fittedContentWidth(Commons.Style.space(390))
    contentHeight: panelRoot.fittedContentHeight(
        Math.min(
            Commons.Style.space(540),
            Math.max(Commons.Style.space(200), contentCol.implicitHeight)
        )
    )

    function t(key, vars) {
        return I18n.tr(panelRoot.localeName, key, vars)
    }

    function sortSinks(list) {
        return list.slice().sort((a, b) => {
            const selA = Boolean(a.selected)
            const selB = Boolean(b.selected)
            if (selA === selB) return 0
            return selA ? -1 : 1
        })
    }

    function onPanelOpened() {
        panelRoot.scrollTopPending = true
        panelRoot.runAction(["status"])
    }

    function runAction(args, forceRestart) {
        if (actionProc.running) {
            if (forceRestart) {
                actionProc.running = false
            } else {
                return
            }
        }
        panelRoot.busy = true
        actionProc.command = ["bash", panelRoot.scriptPath].concat(args)
        actionProc.running = true
    }

    function refreshSinks() {
        refreshAnim.restart()
        panelRoot.scrollTopPending = true
        panelRoot.runAction(["status"], true)
    }

    function applyState(rawJson) {
        try {
            const data = JSON.parse(rawJson)
            if (data.error) {
                panelRoot.statusMessage = data.error
                return
            }
            panelRoot.virtualActive = Boolean(data.virtualActive)
            panelRoot.virtualVolume = Number(data.virtualVolume ?? 100)
            panelRoot.virtualMute = Boolean(data.virtualMute)
            const rawSinks = Array.isArray(data.sinks) ? data.sinks : []
            panelRoot.sinks = panelRoot.sortSinks(rawSinks)
            panelRoot.statusMessage = ""
            if (panelRoot.scrollTopPending) {
                panelRoot.scrollTopPending = false
                Qt.callLater(() => {
                    if (sinksList) sinksList.positionViewAtBeginning()
                })
            }
            if (panelRoot.hostWidget) {
                panelRoot.hostWidget.virtualActive = panelRoot.virtualActive
                panelRoot.hostWidget.masterVolume = panelRoot.virtualVolume
                panelRoot.hostWidget.masterMute = panelRoot.virtualMute
                panelRoot.hostWidget.selectedCount = panelRoot.sinks.filter(s => s.selected).length
                if (panelRoot.hostWidget.refreshStatus) {
                    panelRoot.hostWidget.refreshStatus()
                }
            }
        } catch (e) {
            panelRoot.statusMessage = panelRoot.t("statusReadError")
        }
    }

    function selectedSinkNames() {
        return panelRoot.sinks.filter(s => s.selected).map(s => s.name)
    }

    function toggleSinkSelection(sinkName) {
        const updated = panelRoot.sortSinks(panelRoot.sinks.map(s => {
            if (s.name === sinkName) {
                return Object.assign({}, s, { selected: !s.selected })
            }
            return s
        }))
        panelRoot.sinks = updated
        Qt.callLater(() => {
            if (sinksList) sinksList.positionViewAtBeginning()
        })

        const chosen = updated.filter(s => s.selected).map(s => s.name)
        if (panelRoot.virtualActive) {
            if (chosen.length >= 2) {
                panelRoot.scrollTopPending = true
                panelRoot.runAction(["enable", chosen.join(",")])
            } else {
                panelRoot.scrollTopPending = true
                panelRoot.runAction(["disable"])
            }
        }
    }

    function toggleVirtualOutput() {
        if (panelRoot.virtualActive) {
            panelRoot.runAction(["disable"])
            return
        }
        const chosen = panelRoot.selectedSinkNames()
        if (chosen.length < 2) {
            panelRoot.statusMessage = panelRoot.t("needTwoDevices")
            return
        }
        panelRoot.runAction(["enable", chosen.join(",")])
    }

    function iconGlyph(kind) {
        switch (kind) {
            case "bluetooth": return "󰂯"
            case "headphones": return "󰋋"
            case "usb": return "󰕓"
            case "hdmi": return "󰍹"
            default: return "󰓃"
        }
    }

    // Wiederverwendbarer Slider im System-Theme
    component ThemeSlider: Item {
        id: sliderRoot
        property int value: 100
        property int maximum: 150
        property bool enabledControl: true
        readonly property bool dragging: sliderMouse.pressed
        signal valueChangedByUser(int newValue)
        signal valueCommitted(int newValue)

        implicitHeight: Commons.Style.space(22)

        Rectangle {
            id: track
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: Commons.Style.space(6)
            radius: Commons.Style.space(3)
            color: panelRoot.themeTrackBg
            opacity: sliderRoot.enabledControl ? 1.0 : 0.4

            Rectangle {
                width: Math.max(0, Math.min(parent.width, parent.width * (sliderRoot.value / sliderRoot.maximum)))
                height: parent.height
                radius: Commons.Style.space(3)
                color: panelRoot.themeAccent
            }
        }

        Rectangle {
            id: thumb
            width: Commons.Style.space(14)
            height: Commons.Style.space(14)
            radius: Commons.Style.space(7)
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(parent.width - width, (parent.width - width) * (sliderRoot.value / sliderRoot.maximum)))
            color: panelRoot.themeAccent
            border.width: 2
            border.color: panelRoot.themeBg
            opacity: sliderRoot.enabledControl ? 1.0 : 0.45
        }

        MouseArea {
            id: sliderMouse
            anchors.fill: parent
            enabled: sliderRoot.enabledControl
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            function updateFromX(mouseX) {
                var ratio = Math.max(0, Math.min(1, mouseX / Math.max(1, width)))
                var nextVal = Math.round(ratio * sliderRoot.maximum)
                sliderRoot.valueChangedByUser(nextVal)
                return nextVal
            }
            onPressed: (mouse) => updateFromX(mouse.x)
            onPositionChanged: (mouse) => {
                if (pressed) updateFromX(mouse.x)
            }
            onReleased: (mouse) => {
                var val = updateFromX(mouse.x)
                sliderRoot.valueCommitted(val)
            }
        }
    }

    Ui.PanelKeyCatcher {
        id: keyCatcher
        anchors.fill: parent
        onCloseRequested: panelRoot.dismissRequested()
        onTextKey: function(text, modifiers) {
            if (modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
            if (text === "q" || text === "Q") panelRoot.dismissRequested()
        }

        Process {
            id: actionProc
            stdout: StdioCollector {
                onStreamFinished: {
                    panelRoot.busy = false
                    panelRoot.applyState(this.text)
                }
            }
            stderr: StdioCollector {
                onStreamFinished: {
                    panelRoot.busy = false
                    if (this.text && this.text.trim().length > 0) {
                        panelRoot.statusMessage = this.text.trim()
                    }
                }
            }
        }

        ColumnLayout {
            id: contentCol
            width: parent.width
            spacing: Commons.Style.space(10)

            // Kopfzeile: Titel + Aktualisieren + Master-Switch
            RowLayout {
                Layout.fillWidth: true
                spacing: Commons.Style.space(10)

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Commons.Style.space(2)

                    Text {
                        text: panelRoot.t("widgetTitle")
                        font.family: Commons.Style.font.family
                        font.pixelSize: Commons.Style.font.title
                        font.weight: Font.Bold
                        color: panelRoot.themeFg
                    }

                    Text {
                        text: panelRoot.virtualActive
                            ? panelRoot.t("widgetSubtitleActive", { count: panelRoot.selectedSinkNames().length })
                            : panelRoot.t("widgetSubtitleIdle")
                        font.family: Commons.Style.font.family
                        font.pixelSize: Commons.Style.font.caption
                        color: panelRoot.virtualActive ? panelRoot.themeAccent : panelRoot.themeMutedFg
                    }
                }

                // Aktualisieren-Button
                Rectangle {
                    id: refreshBtn
                    width: Commons.Style.space(28)
                    height: Commons.Style.space(28)
                    radius: Commons.Style.space(7)
                    color: refreshMouse.containsMouse ? panelRoot.themeCardBg : "transparent"

                    Text {
                        id: refreshIcon
                        anchors.centerIn: parent
                        text: "↻"
                        font.pixelSize: Commons.Style.space(15)
                        color: (refreshMouse.containsMouse || panelRoot.busy)
                            ? panelRoot.themeAccent
                            : panelRoot.themeMutedFg
                    }

                    RotationAnimation {
                        id: refreshAnim
                        target: refreshIcon
                        from: 0
                        to: 360
                        duration: 420
                        easing.type: Easing.OutCubic
                    }

                    MouseArea {
                        id: refreshMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panelRoot.refreshSinks()
                    }
                }

                // Custom Theme Switch
                Rectangle {
                    id: masterSwitch
                    property bool canToggle: panelRoot.virtualActive || panelRoot.selectedSinkNames().length >= 2
                    width: Commons.Style.space(44)
                    height: Commons.Style.space(24)
                    radius: Commons.Style.space(12)
                    opacity: canToggle ? 1.0 : 0.4
                    color: panelRoot.virtualActive ? panelRoot.themeAccent : panelRoot.themeTrackBg

                    Rectangle {
                        width: Commons.Style.space(18)
                        height: Commons.Style.space(18)
                        radius: Commons.Style.space(9)
                        anchors.verticalCenter: parent.verticalCenter
                        x: panelRoot.virtualActive ? parent.width - width - 3 : 3
                        color: panelRoot.virtualActive ? panelRoot.themeBg : panelRoot.themeFg

                        Behavior on x {
                            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: masterSwitch.canToggle
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panelRoot.toggleVirtualOutput()
                    }
                }
            }

            // Master-Lautstaerke fuer den virtuellen Ausgang
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: masterCol.implicitHeight + Commons.Style.space(18)
                radius: Commons.Style.cornerRadius
                color: panelRoot.virtualActive ? panelRoot.themeCardSelectedBg : panelRoot.themeCardBg
                border.width: 1
                border.color: panelRoot.virtualActive ? panelRoot.themeAccent : panelRoot.themeBorder

                ColumnLayout {
                    id: masterCol
                    anchors.fill: parent
                    anchors.margins: Commons.Style.space(10)
                    spacing: Commons.Style.space(6)

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            Layout.fillWidth: true
                            text: panelRoot.t("masterVolume")
                            font.family: Commons.Style.font.family
                            font.pixelSize: Commons.Style.font.body
                            font.weight: Font.DemiBold
                            color: panelRoot.themeFg
                        }

                        Text {
                            text: panelRoot.virtualMute ? panelRoot.t("mute") : (panelRoot.virtualVolume + " %")
                            font.family: Commons.Style.font.family
                            font.pixelSize: Commons.Style.font.caption
                            color: panelRoot.themeMutedFg
                        }

                        Rectangle {
                            width: Commons.Style.space(28)
                            height: Commons.Style.space(26)
                            radius: Commons.Style.space(6)
                            color: masterMuteMouse.containsMouse ? panelRoot.themeTrackBg : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: panelRoot.virtualMute ? "󰖁" : "󰕾"
                                font.pixelSize: Commons.Style.space(14)
                                color: panelRoot.virtualMute ? panelRoot.themeError : panelRoot.themeFg
                            }

                            MouseArea {
                                id: masterMuteMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: panelRoot.runAction(["toggle-master-mute"])
                            }
                        }
                    }

                    ThemeSlider {
                        Layout.fillWidth: true
                        value: panelRoot.virtualVolume
                        enabledControl: !panelRoot.virtualMute
                        onValueChangedByUser: (val) => {
                            panelRoot.virtualVolume = val
                        }
                        onValueCommitted: (val) => {
                            panelRoot.runAction(["set-master-volume", String(val)])
                        }
                    }
                }
            }

            Text {
                text: panelRoot.t("outputsHeading")
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.caption
                font.weight: Font.DemiBold
                color: panelRoot.themeMutedFg
            }

            // Liste aller Ausgabegeraete mit Auswahl + eigenem Lautstaerke-Slider
            ListView {
                id: sinksList
                Layout.fillWidth: true
                Layout.preferredHeight: sinksList.contentHeight > 0
                    ? Math.min(Commons.Style.space(290), sinksList.contentHeight)
                    : Math.min(Commons.Style.space(290), Math.max(Commons.Style.space(84), panelRoot.sinks.length * Commons.Style.space(84)))
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: panelRoot.sinks
                spacing: Commons.Style.space(8)

                delegate: Rectangle {
                    id: deviceCard
                    required property var modelData
                    property int liveVolume: Number(modelData.volume ?? 100)

                    onModelDataChanged: {
                        if (!deviceSlider.dragging) {
                            deviceCard.liveVolume = Number(modelData.volume ?? 100)
                        }
                    }

                    width: ListView.view ? ListView.view.width : sinksList.width
                    implicitHeight: deviceCol.implicitHeight + Commons.Style.space(18)
                    radius: Commons.Style.cornerRadius
                    color: modelData.selected ? panelRoot.themeCardSelectedBg : panelRoot.themeCardBg
                    border.width: 1
                    border.color: modelData.selected ? panelRoot.themeAccent : panelRoot.themeBorder

                    ColumnLayout {
                        id: deviceCol
                        anchors.fill: parent
                        anchors.margins: Commons.Style.space(10)
                        spacing: Commons.Style.space(6)

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Commons.Style.space(8)

                            // Custom Theme CheckBox
                            Item {
                                width: Commons.Style.space(22)
                                height: Commons.Style.space(22)

                                Rectangle {
                                    width: Commons.Style.space(18)
                                    height: Commons.Style.space(18)
                                    anchors.centerIn: parent
                                    radius: Commons.Style.space(5)
                                    color: modelData.selected ? panelRoot.themeAccent : "transparent"
                                    border.width: 1.5
                                    border.color: modelData.selected ? panelRoot.themeAccent : panelRoot.themeMutedFg

                                    Text {
                                        visible: Boolean(modelData.selected)
                                        anchors.centerIn: parent
                                        text: "✓"
                                        font.pixelSize: Commons.Style.space(11)
                                        font.bold: true
                                        color: panelRoot.themeBg
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: panelRoot.toggleSinkSelection(modelData.name)
                                }
                            }

                            Text {
                                text: panelRoot.iconGlyph(modelData.icon)
                                font.pixelSize: Commons.Style.space(15)
                                color: modelData.selected ? panelRoot.themeAccent : panelRoot.themeMutedFg
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.description
                                elide: Text.ElideRight
                                font.family: Commons.Style.font.family
                                font.pixelSize: Commons.Style.font.body
                                font.weight: modelData.selected ? Font.DemiBold : Font.Normal
                                color: panelRoot.themeFg
                            }

                            Text {
                                text: modelData.mute ? panelRoot.t("mute") : (deviceCard.liveVolume + " %")
                                font.family: Commons.Style.font.family
                                font.pixelSize: Commons.Style.font.caption
                                color: panelRoot.themeMutedFg
                            }

                            Rectangle {
                                width: Commons.Style.space(28)
                                height: Commons.Style.space(26)
                                radius: Commons.Style.space(6)
                                color: devMuteMouse.containsMouse ? panelRoot.themeTrackBg : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.mute ? "󰖁" : "󰕾"
                                    font.pixelSize: Commons.Style.space(14)
                                    color: modelData.mute ? panelRoot.themeError : panelRoot.themeFg
                                }

                                MouseArea {
                                    id: devMuteMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: panelRoot.runAction(["toggle-mute", modelData.name])
                                }
                            }
                        }

                        ThemeSlider {
                            id: deviceSlider
                            Layout.fillWidth: true
                            value: deviceCard.liveVolume
                            enabledControl: !modelData.mute
                            onValueChangedByUser: (val) => {
                                deviceCard.liveVolume = val
                            }
                            onValueCommitted: (val) => {
                                panelRoot.runAction(["set-volume", modelData.name, String(val)])
                            }
                        }
                    }
                }
            }

            // Status / Hinweiszeile
            Text {
                visible: panelRoot.statusMessage.length > 0 || panelRoot.selectedSinkNames().length < 2
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.caption
                color: panelRoot.statusMessage.length > 0 ? panelRoot.themeError : panelRoot.themeMutedFg
                text: panelRoot.statusMessage.length > 0
                    ? panelRoot.statusMessage
                    : panelRoot.t("hintMinTwo")
            }
        }

        // Eigener Hover-Tooltip fuer den Aktualisieren-Button im Omarchy-Theme
        Rectangle {
            id: refreshTooltipBox
            visible: refreshMouse.containsMouse
            z: 100
            width: Commons.Style.space(250)
            height: refreshTipLabel.implicitHeight + Commons.Style.space(14)
            anchors.top: contentCol.top
            anchors.topMargin: Commons.Style.space(34)
            anchors.right: contentCol.right
            anchors.rightMargin: Commons.Style.space(44)
            radius: Commons.Style.space(8)
            color: panelRoot.themeBg
            border.width: 1
            border.color: panelRoot.themeBorder

            Text {
                id: refreshTipLabel
                x: Commons.Style.space(9)
                y: Commons.Style.space(7)
                width: parent.width - Commons.Style.space(18)
                text: panelRoot.t("refreshTooltip")
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.caption
                color: panelRoot.themeFg
                wrapMode: Text.WordWrap
            }
        }
    }
}
