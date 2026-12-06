import QtQuick 2.0
// Like Silica: openMenu() creates the menu from its Component; a remorse closes (destroys)
// the menu and runs the callback later, so callbacks that rely on the menu's context fail here too.
Item {
    id: li; width: 540; property real contentHeight: 80; height: contentHeight
    property var menu; property var menuItem: null
    property bool highlighted: down; property bool down; property bool menuOpen
    signal clicked()
    property var _pending: null
    function openMenu() {
        if (menu && menu.createObject) menuItem = menu.createObject(li)
        menuOpen = true
    }
    function _closeMenu() { if (menuItem) { menuItem.destroy(); menuItem = null } menuOpen = false }
    function remorseAction(t, cb) { _closeMenu(); _pending = cb; remorseTimer.restart() }
    function remorseDelete(cb) { remorseAction("", cb) }
    Timer { id: remorseTimer; interval: 150; onTriggered: { var cb = li._pending; li._pending = null; if (cb) cb() } }
}
