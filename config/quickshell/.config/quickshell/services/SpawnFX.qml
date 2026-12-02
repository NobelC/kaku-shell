pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    property real angleDeg: 0
    property int openSeq: 0
    property int closeSeq: 0
    property bool active: false

    function trigger() {
        root.angleDeg = Math.random() * 360.0;
        root.active = true;
        root.openSeq += 1;
        return root.angleDeg;
    }

    function release() {
        root.active = false;
        root.closeSeq += 1;
    }
}
