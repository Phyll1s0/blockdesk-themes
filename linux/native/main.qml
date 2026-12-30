// ScenePack Plasma 6 entry point. Theme data never supplies QML.
import QtQuick
import org.kde.plasma.plasmoid

WallpaperItem {
    id: wallpaper
    SystemPalette { id: systemPalette; colorGroup: SystemPalette.Active }
    readonly property bool systemNight: 0.2126 * systemPalette.window.r
                                         + 0.7152 * systemPalette.window.g
                                         + 0.0722 * systemPalette.window.b < 0.5
    SceneSurface {
        id: surface
        anchors.fill: parent
        night: wallpaper.configuration.Look === 2 ||
               (wallpaper.configuration.Look === 0 && wallpaper.systemNight)
        clockDriven: wallpaper.configuration.Look === 3
        quality: wallpaper.configuration.Quality
        motionEnabled: wallpaper.configuration.Motion === true
        hotspotsEnabled: wallpaper.configuration.Hotspots === true
        onActionPreview: function(action) {
            notice.text = action === "light" ? "ScenePack · switched appearance" :
                          "ScenePack hotspot preview: " + action + " (no app launched)"
            noticeTimer.restart()
        }
    }
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        color: "#DA172331"
        radius: 8
        width: Math.max(80, notice.implicitWidth + 24)
        height: 34
        visible: noticeTimer.running
        Text { id: notice; anchors.centerIn: parent; color: "#FFFFFF"; font.pixelSize: 13 }
    }
    Timer { id: noticeTimer; interval: 1800; repeat: false }
}
