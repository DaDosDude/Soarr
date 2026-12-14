pragma Singleton
import QtQuick 2.0
// Stub of Sailfish.WebEngine's WebEngineSettings: remembers the preferences set
QtObject { property var prefs: ({})
           function setPreference(key, value) { var p = {}; for (var k in prefs) p[k] = prefs[k]; p[key] = value; prefs = p } }
