import QtQuick

Canvas {
    id: root

    required property color dotColor
    property real dotAlpha: 0.45
    property real fadeRatio: 0.50

    anchors.fill: parent
    antialiasing: true
    renderStrategy: Canvas.Cooperative

    onDotColorChanged: requestPaint()
    onDotAlphaChanged: requestPaint()
    onFadeRatioChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.clearRect(0, 0, width, height);
        if (!visible || width <= 0 || height <= 0) return;

        const step = 4;
        const baseR = 1.15;
        const fadeLimit = width * root.fadeRatio;

        for (let y = step / 2; y < height; y += step) {
            const rowOffset = (Math.floor(y / step) % 2) * (step / 2);
            for (let x = step / 2 + rowOffset; x < fadeLimit; x += step) {
                const progress = Math.min(1.0, Math.max(0.0, x / fadeLimit));
                const factor = Math.pow(1.0 - progress, 1.5);
                if (factor <= 0.02) continue;

                const r = baseR * (0.35 + 0.65 * factor);
                ctx.fillStyle = Qt.rgba(
                    root.dotColor.r,
                    root.dotColor.g,
                    root.dotColor.b,
                    root.dotAlpha * factor
                ).toString();
                ctx.beginPath();
                ctx.arc(x, y, r, 0, Math.PI * 2);
                ctx.fill();
            }
        }
    }
}
