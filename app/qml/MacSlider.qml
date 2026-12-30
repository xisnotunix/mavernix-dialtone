// A Mac slider with tick marks: a sunken grey track, a white thumb that points down to them
// (measured in reference/vm/nibs/AVPreferencesView.png).

import QtQuick
import QtQuick.Controls.Basic

Slider {
    id: slider
    property int ticks: 12
    implicitWidth: 218
    implicitHeight: 25
    padding: 0
    background: Item {
        Rectangle {
            y: 4
            width: parent.width; height: 5
            radius: 2.5
            border.color: "#9a9a9a"
            gradient: Gradient {
                GradientStop { position: 0; color: "#747474" }
                GradientStop { position: 0.3; color: "#aaaaaa" }
                GradientStop { position: 0.7; color: "#cdcdcd" }
                GradientStop { position: 1; color: "#aeaeae" }
            }
        }
        Repeater {
            model: slider.ticks
            Rectangle {
                required property int index
                x: 7 + Math.round(index * (slider.width - 15) / (slider.ticks - 1)); y: 17
                width: 1; height: 5
                color: "#9b9b9b"
            }
        }
    }
    handle: Canvas {
        x: slider.visualPosition * (slider.width - width)
        width: 17; height: 20
        property bool down: slider.pressed
        onDownChanged: requestPaint()
        onPaint: {
            const c = getContext("2d")
            c.reset()
            c.beginPath()
            c.moveTo(3, 0.5); c.lineTo(14, 0.5); c.quadraticCurveTo(16.5, 0.5, 16.5, 3)
            c.lineTo(16.5, 10); c.lineTo(8.5, 18.5); c.lineTo(0.5, 10)
            c.lineTo(0.5, 3); c.quadraticCurveTo(0.5, 0.5, 3, 0.5)
            c.closePath()
            const shade = c.createLinearGradient(0, 0, 0, 18)
            shade.addColorStop(0, down ? "#e4e4e4" : "#ffffff")
            shade.addColorStop(0.35, down ? "#d6d6d6" : "#f4f4f4")
            shade.addColorStop(0.45, down ? "#cccccc" : "#ececec")
            shade.addColorStop(1, down ? "#d8d8d8" : "#f2f2f2")
            c.fillStyle = shade; c.fill()
            c.strokeStyle = "#7f7f7f"; c.lineWidth = 1; c.stroke()
        }
    }
}
