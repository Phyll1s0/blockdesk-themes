// Native settings UI. Opt-in motion and hotspots; the default is static.
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts

ColumnLayout {
    id: root
    property int cfg_Look
    property bool cfg_Motion
    property bool cfg_Hotspots
    Controls.Label { text: "ScenePack · desktop scene" }
    Controls.ComboBox {
        model: ["Follow system palette", "Day", "Night"]
        currentIndex: root.cfg_Look
        onActivated: function(index) { root.cfg_Look = index }
        Layout.fillWidth: true
    }
    Controls.CheckBox {
        text: "Enable gentle motion (opt in)"
        checked: root.cfg_Motion
        onToggled: root.cfg_Motion = checked
    }
    Controls.CheckBox {
        text: "Enable local hotspot previews (opt in)"
        checked: root.cfg_Hotspots
        onToggled: root.cfg_Hotspots = checked
    }
    Controls.Label {
        text: "Light hotspots switch the scene; other hotspots preview an action only. No app launch. Disable motion for battery saving or reduced motion."
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }
}
