// ScenePack original renderer. The exporter emits only validated data literals.
import QtQuick 2.15
import QtQuick.Window 2.15

Item {
    id: scene
    objectName: "sceneSurface"
    clip: true
    property bool night: true
    property bool motionEnabled: false
    property bool hotspotsEnabled: false
    property int localOverride: -1
    readonly property bool effectiveNight: localOverride < 0 ? night : localOverride === 1
    property int phase: 0
    readonly property bool imageReady: art.status === Image.Ready
    readonly property bool animateNow: motionEnabled && visible && width > 0 && height > 0
                                       && !!Window.window && Window.window.visible
                                       && Window.window.visibility !== Window.Minimized
    signal actionPreview(string action)
    // Changing the image temporarily removes the hotspot delegate; complete
    // the action from the stable root rather than its short-lived delegate.
    function activateHotspot(action) {
        actionPreview(action)
        if (action === "light")
            localOverride = effectiveNight ? 0 : 1
    }
    onNightChanged: localOverride = -1

    SceneData { id: designData }

    Rectangle {
        anchors.fill: parent
        color: scene.effectiveNight ? designData.nightFallback : designData.dayFallback
    }
    Image {
        id: art
        objectName: "sceneArt"
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        horizontalAlignment: Image.AlignHCenter
        verticalAlignment: Image.AlignVCenter
        source: Qt.resolvedUrl(scene.effectiveNight ? "../assets/night.png" : "../assets/day.png")
        asynchronous: true
        cache: true
        smooth: true
    }
    // A bounded, opt-in effect. No shaders, native video, or theme-provided code.
    Timer {
        objectName: "sceneTicker"
        interval: 83
        repeat: true
        running: scene.animateNow && art.status === Image.Ready
        onTriggered: scene.phase = (scene.phase + 1) % 12000
    }
    Repeater {
        model: scene.animateNow && art.status === Image.Ready ? designData.particleCount : 0
        delegate: Item {
            property real angle: scene.phase * designData.motionSpeed * 0.08 + index * 1.17
            x: scene.width * (0.14 + ((index * 0.173) % 0.72)) + 12 * Math.sin(angle)
            y: scene.height * (0.14 + ((index * 0.119) % 0.66)) + 16 * Math.cos(angle)
            width: 22
            height: 22
            opacity: 0.18 + 0.22 * (0.5 + 0.5 * Math.sin(angle * 0.73))
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: designData.accent
                opacity: 0.18
            }
            Rectangle {
                anchors.centerIn: parent
                width: 7
                height: 7
                radius: width / 2
                color: designData.accent
                opacity: 0.85
            }
        }
    }
    // Local rectangles use the same center-crop mapping as the background.
    // There is deliberately no fullscreen MouseArea and no typed input.
    Repeater {
        model: scene.hotspotsEnabled && art.status === Image.Ready ? designData.hotspots : []
        delegate: Rectangle {
            x: (art.width - art.paintedWidth) / 2 + modelData.rect[0] * art.paintedWidth
            y: (art.height - art.paintedHeight) / 2 + modelData.rect[1] * art.paintedHeight
            width: modelData.rect[2] * art.paintedWidth
            height: modelData.rect[3] * art.paintedHeight
            color: pointer.containsMouse ? "#35344466" : "transparent"
            border.color: pointer.containsMouse ? designData.accent : "transparent"
            border.width: 1
            radius: 8
            MouseArea {
                id: pointer
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton
                onClicked: scene.activateHotspot(modelData.action)
            }
        }
    }
}
