import QtQuick 2.0
Item { id: cm; default property list<QtObject> items; property bool active; signal closed(); function close() { active = false; closed() } }
