import QtQuick 2.0
Page { signal accepted(); signal rejected(); signal acceptBlocked(); property bool canAccept: true; function accept() { if (canAccept) accepted(); else acceptBlocked() } function reject() { rejected() } }
