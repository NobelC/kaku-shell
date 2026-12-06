import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import "../../services"
import "../common"

PanelWindow {
    id: popupWindow

    readonly property bool hasPopups: Notifications.popups.length > 0
    readonly property int panelWidth: 340
    readonly property int shadowSize: 4

    anchors {
        top: true
        right: true
    }

    margins {
        top: 46
        right: 14
    }

    implicitWidth: panelWidth + shadowSize
    implicitHeight: Math.max(1, listCol.implicitHeight + shadowSize)
    color: "transparent"
    visible: hasPopups
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-notifications"

    ColumnLayout {
        id: listCol
        anchors.top: parent.top
        anchors.left: parent.left
        width: popupWindow.panelWidth + popupWindow.shadowSize
        spacing: 12

        Repeater {
            model: Notifications.popups

            delegate: Item {
                id: toastItem
                required property var modelData
                readonly property bool isCritical: modelData.urgency === NotificationUrgency.Critical
                readonly property color accentCol: Notifications.colorFor(modelData)
                readonly property int toastDuration: isCritical ? 8000 : 5000

                property real slideX: popupWindow.panelWidth + 24
                property real cardOpacity: 0.0
                property real collapseFactor: 1.0
                property real lifeProgress: 1.0
                property bool dismissing: false

                Layout.fillWidth: true
                implicitHeight: Math.round((cardBox.implicitHeight + popupWindow.shadowSize) * collapseFactor)
                clip: dismissing

                function startDismiss() {
                    if (dismissing) return;
                    dismissing = true;
                    enterAnim.stop();
                    lifeAnim.stop();
                    exitAnim.restart();
                }

                Component.onCompleted: enterAnim.restart()

                // Mechanical slide-in on spawn
                ParallelAnimation {
                    id: enterAnim
                    NumberAnimation { target: toastItem; property: "slideX"; from: popupWindow.panelWidth + 24; to: 0; duration: 190; easing.type: Easing.OutExpo }
                    NumberAnimation { target: toastItem; property: "cardOpacity"; from: 0.0; to: 1.0; duration: 120; easing.type: Easing.OutCubic }
                }

                // Expiration countdown synced with bottom bar (pauses on hover)
                NumberAnimation {
                    id: lifeAnim
                    target: toastItem
                    property: "lifeProgress"
                    from: 1.0
                    to: 0.0
                    duration: toastItem.toastDuration
                    running: true
                    paused: lifeAnim.running && (cardHover.containsMouse || toastItem.dismissing)
                    onFinished: {
                        if (!toastItem.dismissing && toastItem.lifeProgress <= 0.001) {
                            toastItem.startDismiss();
                        }
                    }
                }

                // Slide-out and vertical collapse before removing from model
                ParallelAnimation {
                    id: exitAnim
                    NumberAnimation { target: toastItem; property: "slideX"; to: popupWindow.panelWidth + 24; duration: 140; easing.type: Easing.InExpo }
                    NumberAnimation { target: toastItem; property: "cardOpacity"; to: 0.0; duration: 110; easing.type: Easing.InCubic }
                    NumberAnimation { target: toastItem; property: "collapseFactor"; to: 0.0; duration: 160; easing.type: Easing.InOutCubic }
                    onFinished: Notifications.dismissPopup(toastItem.modelData.id)
                }

                Item {
                    id: cardWrap
                    x: toastItem.slideX
                    y: 0
                    width: popupWindow.panelWidth + popupWindow.shadowSize
                    height: cardBox.implicitHeight + popupWindow.shadowSize
                    opacity: toastItem.cardOpacity

                    // Hard offset shadow
                    Rectangle {
                        x: popupWindow.shadowSize
                        y: popupWindow.shadowSize
                        width: popupWindow.panelWidth
                        height: cardBox.height
                        radius: Theme.radius
                        color: toastItem.accentCol
                    }

                    // Toast card body
                    Rectangle {
                        id: cardBox
                        x: 0
                        y: 0
                        width: popupWindow.panelWidth
                        implicitHeight: cardCol.implicitHeight + (Theme.borderWidth * 2) + 3
                        radius: Theme.radius
                        color: cardHover.containsMouse ? Theme.card : Theme.bg
                        border.width: Theme.borderWidth
                        border.color: (toastItem.isCritical || cardHover.containsMouse) ? toastItem.accentCol : Theme.border
                        clip: true

                        HazardStripe {
                            visible: toastItem.isCritical
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 22
                            stripeColor: Theme.warn
                            stripeOpacity: 0.22
                        }

                        HankoStamp {
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 10
                            kanji: toastItem.isCritical ? "緊急" : "通知"
                            stampColor: toastItem.isCritical ? Theme.warn : Theme.accent
                            stampSize: 24
                            stampRotation: -6
                        }

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

                        // Left click to focus source app, right click to dismiss with exit animation
                        MouseArea {
                            id: cardHover
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton)
                                    toastItem.startDismiss();
                                else
                                    Notifications.activate(toastItem.modelData.id);
                            }
                        }

                        ColumnLayout {
                            id: cardCol
                            x: Theme.borderWidth
                            y: Theme.borderWidth
                            width: parent.width - (Theme.borderWidth * 2)
                            spacing: 0

                            // Top status banner
                            Rectangle {
                                id: surfBg_1
                                Layout.fillWidth: true
                                Layout.preferredHeight: 24
                                color: toastItem.accentCol

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 6

                                    Text {
                                        text: toastItem.isCritical ? "NTF-99 // 警告 CRITICAL" : (toastItem.modelData.urgency === NotificationUrgency.Low ? "NTF-00 // 記録 LOW" : "NTF-01 // 通知 NOTIF")
                                        color: Theme.contrastOn(surfBg_1.color)
                                        font.family: Theme.cjkFont
                                        font.pixelSize: 10
                                        font.bold: true
                                        font.capitalization: Font.AllUppercase
                                        font.letterSpacing: Theme.trackingWide
                                    }

                                    Item { Layout.fillWidth: true }

                                    Text {
                                        text: toastItem.modelData.time
                                        color: Theme.contrastOn(surfBg_1.color)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    Text {
                                        text: "󰅖"
                                        color: Theme.textOnAccent
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: toastItem.startDismiss()
                                        }
                                    }
                                }
                            }

                            // Notification body content
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.margins: 10
                                spacing: 4

                                Text {
                                    Layout.fillWidth: true
                                    text: toastItem.modelData.appName.toUpperCase()
                                    color: Theme.contrastOn(cardBox.color)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                    font.letterSpacing: Theme.trackingNormal
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: text !== ""
                                    Layout.fillWidth: true
                                    text: toastItem.modelData.summary
                                    color: Theme.contrastOn(cardBox.color)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.bold: true
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: text !== ""
                                    Layout.fillWidth: true
                                    text: toastItem.modelData.body
                                    color: Theme.contrastOn(cardBox.color)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        // Bottom live expiration bar
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: Theme.borderWidth
                            anchors.rightMargin: Theme.borderWidth
                            anchors.bottomMargin: Theme.borderWidth
                            height: 3
                            color: Theme.cardAlt

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: Math.round(parent.width * toastItem.lifeProgress)
                                color: toastItem.accentCol
                            }
                        }
                    }
                }
            }
        }
    }
}
