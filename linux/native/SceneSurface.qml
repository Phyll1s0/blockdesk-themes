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
    // All clocks are local wall time, not elapsed animation frames.
    property bool clockDriven: false
    property int previewMinute: -1 // test/lab override, no host clock changes.
    property int localMinute: minuteNow()
    function minuteNow() {
        let now = new Date()
        return now.getHours() * 60 + now.getMinutes()
    }
    readonly property int scheduleMinute: previewMinute >= 0 && previewMinute < 1440 ? previewMinute : localMinute
    readonly property string clockPhase: scheduleMinute >= designData.clockSchedule.night ? "night"
                                        : scheduleMinute >= designData.clockSchedule.dusk ? "dusk"
                                        : scheduleMinute >= designData.clockSchedule.day ? "day"
                                        : scheduleMinute >= designData.clockSchedule.dawn ? "dawn" : "night"
    readonly property string phaseName: localOverride >= 0 ? (localOverride === 1 ? "night" : "day")
                                        : clockDriven ? clockPhase : night ? "night" : "day"
    readonly property bool effectiveNight: phaseName === "night" || phaseName === "dusk"
    readonly property bool fadeEnabled: clockDriven && motionEnabled && !suspended
    property bool initialized: false
    onFadeEnabledChanged: if (!fadeEnabled) { fade.stop(); art.opacity = 1 }
    function setFrame() {
        if (!initialized) return
        previousArt.source = art.source
        art.opacity = fadeEnabled ? 0 : 1
        art.source = Qt.resolvedUrl("../assets/" + phaseName + ".png")
        if (art.status === Image.Ready && fadeEnabled) fade.restart()
    }
    onPhaseNameChanged: setFrame()
    onClockPhaseChanged: if (clockDriven) localOverride = -1
    onClockDrivenChanged: { localOverride = -1; localMinute = minuteNow() }
    onVisibleChanged: if (visible) localMinute = minuteNow()
    onSuspendedChanged: if (!suspended) localMinute = minuteNow()
    Timer {
        interval: 1000
        running: scene.clockDriven && scene.previewMinute < 0 && scene.visible && !scene.suspended
        repeat: true
        onTriggered: scene.localMinute = scene.minuteNow()
    }
    property real phase: 0
    property int quality: 1 // 0: battery saver, 1: balanced, 2: fluid
    property bool suspended: false
    readonly property int tickInterval: quality === 0 ? 200 : quality === 2 ? 50 : 83
    property real rippleX: -200
    property real rippleY: -200
    property real rippleTime: 2
    readonly property bool imageReady: art.status === Image.Ready
    readonly property bool animateNow: motionEnabled && !suspended && visible && width > 0 && height > 0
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
        id: previousArt
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        cache: true
        asynchronous: false
        visible: art.opacity < 1
    }
    Image {
        id: art
        objectName: "sceneArt"
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        horizontalAlignment: Image.AlignHCenter
        verticalAlignment: Image.AlignVCenter
        source: ""
        onStatusChanged: {
            if (status === Image.Ready && scene.fadeEnabled && opacity < 1)
                fade.restart()
        }
        asynchronous: true
        cache: true
        smooth: true
    }
    NumberAnimation {
        id: fade
        target: art
        property: "opacity"
        from: 0.0
        to: 1.0
        duration: 650
        easing.type: Easing.InOutCubic
    }
    Component.onCompleted: {
        art.source = Qt.resolvedUrl("../assets/" + phaseName + ".png")
        initialized = true
    }
    // A bounded, opt-in effect. No shaders, native video, or theme-provided code.
    Timer {
        objectName: "sceneTicker"
        interval: scene.tickInterval
        repeat: true
        running: scene.animateNow && art.status === Image.Ready
        onTriggered: {
            // Integrate elapsed time rather than frame-count so saver mode does not slow motion.
            scene.phase = (scene.phase + interval / 83.0) % 12000
            scene.rippleTime = Math.min(2, scene.rippleTime + interval / 500.0)
        }
    }
    Repeater {
        model: scene.animateNow && art.status === Image.Ready ? designData.particleCount : 0
        delegate: Item {
            id: particle
            readonly property bool star: designData.style === "stars" || (designData.style === "mixed" && index % 2 === 0)
            property real angle: scene.phase * designData.motionSpeed * 0.08 + index * 1.17
            x: scene.width * (0.14 + ((index * 0.173) % 0.72)) + 12 * Math.sin(angle)
            y: scene.height * (0.14 + ((index * 0.119) % 0.66)) + 16 * Math.cos(angle)
            width: particle.star ? 22 : 32
            height: width
            opacity: 0.18 + 0.22 * (0.5 + 0.5 * Math.sin(angle * 0.73))
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: designData.accent
                opacity: designData.glow ? 0.18 : 0
            }
            Rectangle {
                anchors.centerIn: parent
                width: particle.star ? 5 : 18
                height: width
                radius: particle.star ? 1 : width / 2
                rotation: particle.star ? 45 : 0
                color: particle.star ? designData.accent : "transparent"
                border.width: particle.star ? 0 : 1
                border.color: designData.accent
                opacity: 0.85
            }
        }
    }
    Rectangle {
        visible: scene.animateNow && designData.ripple && scene.rippleTime < 1.0
        x: scene.rippleX - width / 2
        y: scene.rippleY - height / 2
        width: 12 + scene.rippleTime * 86
        height: width
        radius: width / 2
        color: "transparent"
        border.color: designData.accent
        border.width: 2
        opacity: 1.0 - scene.rippleTime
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
                onClicked: function(mouse) {
                    if (scene.animateNow && designData.ripple) {
                        let at = pointer.mapToItem(scene, mouse.x, mouse.y)
                        scene.rippleX = at.x
                        scene.rippleY = at.y
                        scene.rippleTime = 0
                    }
                    scene.activateHotspot(modelData.action)
                }
            }
        }
    }
}
