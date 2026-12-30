// Standalone Qt Quick demo, not an SDDM greeter.
import QtQuick 2.15
import QtQuick.Window 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15

Window {
    id: window
    width: 960
    height: 600
    visible: true
    title: "ScenePack · Login background laboratory (not a login manager)"
    GreeterBackground {
        id: background
        anchors.fill: parent
        night: nightSwitch.checked
        clockDriven: clockSwitch.checked
        motionEnabled: motionSwitch.checked
    }
    Rectangle {
        anchors.centerIn: parent
        radius: 16
        width: Math.min(parent.width - 32, 420)
        height: 150
        color: "#D91B293B"
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 7
            Label { text: "景匣 · Login background preview"; color: "#EFF6FA"; font.pixelSize: 19; Layout.alignment: Qt.AlignHCenter }
            Label { text: "No authentication. No password entry."; color: "#DCE8F0"; Layout.alignment: Qt.AlignHCenter }
            Label { text: "The real system greeter remains responsible for login."; color: "#DCE8F0"; Layout.alignment: Qt.AlignHCenter }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                Switch { id: clockSwitch; objectName: "clockSwitch"; Accessible.name: "Auto clock"; checked: false }
                Label { text: "Clock"; color: "#EFF6FA" }
                Switch { id: nightSwitch; objectName: "nightSwitch"; Accessible.name: "Night"; checked: true; enabled: !clockSwitch.checked }
                Label { text: "Night"; color: "#EFF6FA" }
                Switch { id: motionSwitch; objectName: "motionSwitch"; Accessible.name: "Motion"; checked: false }
                Label { text: "Motion"; color: "#EFF6FA" }
            }
        }
    }
}
