import QtQuick

Canvas {
    id: icon
    property string name: ""
    property color color: "#c8cdd6"
    implicitWidth: 18
    implicitHeight: 18
    onNameChanged: requestPaint()
    onColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        const c = getContext("2d")
        c.reset()
        c.scale(width / 24, height / 24)
        c.strokeStyle = color
        c.fillStyle = color
        c.lineWidth = 1.6
        c.lineJoin = "round"
        c.lineCap = "round"
        function line(x, y, a, b) { c.moveTo(x,y); c.lineTo(a,b) }
        c.beginPath()
        switch (name) {
        case "play": c.moveTo(8,5); c.lineTo(19,12); c.lineTo(8,19); c.closePath(); c.fill(); break
        case "pause": c.rect(7,5,3,14); c.rect(15,5,3,14); c.fill(); break
        case "plus": line(12,5,12,19); line(5,12,19,12); break
        case "close": line(6,6,18,18); line(6,18,18,6); break
        case "chevron": line(7,10,12,15); line(12,15,17,10); break
        case "search": c.arc(10,10,6,0,Math.PI*2); line(15,15,21,21); break
        case "screen": c.rect(3,4,18,13); line(12,17,12,21); line(8,21,16,21); break
        case "fullscreen": line(9,4,4,4); line(4,4,4,9); line(15,4,20,4); line(20,4,20,9); line(4,15,4,20); line(4,20,9,20); line(15,20,20,20); line(20,20,20,15); break
        case "window": c.rect(3,4,18,16); line(3,8,21,8); break
        case "restart": c.arc(12,12,7,-Math.PI*.75,Math.PI*.9); line(7,3,7,8); line(7,8,2,8); break
        case "loop": line(6,6,19,6); line(19,6,16,3); line(19,6,16,9); c.moveTo(19,6); c.quadraticCurveTo(22,12,19,17); line(18,18,5,18); line(5,18,8,15); line(5,18,8,21); c.moveTo(5,18); c.quadraticCurveTo(2,12,5,7); break
        case "folder": c.moveTo(3,6); c.lineTo(9,6); c.lineTo(11,8); c.lineTo(21,8); c.lineTo(21,19); c.lineTo(3,19); c.closePath(); break
        case "film": c.rect(3,4,18,16); line(7,4,7,20); line(17,4,17,20); for (let y=8;y<20;y+=4) {line(3,y,7,y);line(17,y,21,y)} break
        case "grid": c.rect(4,4,6,6); c.rect(14,4,6,6); c.rect(4,14,6,6); c.rect(14,14,6,6); break
        case "trash": line(5,6,19,6); line(9,3,15,3); c.moveTo(6,6); c.lineTo(7,21); c.lineTo(17,21); c.lineTo(18,6); line(10,10,10,17); line(14,10,14,17); break
        case "blackout": c.arc(12,12,8,0,Math.PI*2); line(6,18,18,6); break
        case "image": c.rect(3,4,18,16); c.moveTo(3,16); c.lineTo(9,10); c.lineTo(15,16); c.lineTo(18,12); c.lineTo(21,15); break
        }
        c.stroke()
    }
}
