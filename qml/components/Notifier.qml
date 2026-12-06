import QtQuick 2.0
import Nemo.Notifications 1.0

// Transient system banner: toast.show("text")
Notification {
    id: notification
    isTransient: true
    appName: "Soarr"
    expireTimeout: 3000

    function show(text) {
        notification.replacesId = 0
        notification.previewBody = text
        notification.body = text
        notification.publish()
    }
}
