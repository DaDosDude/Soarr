import QtQuick 2.0
// cancelNext: the next execute() is cancelled (tests), else its callback runs at once
Item { property bool cancelNext: false; signal canceled()
       function execute(t, cb) { if (cancelNext) { cancelNext = false; canceled() } else cb() } }
