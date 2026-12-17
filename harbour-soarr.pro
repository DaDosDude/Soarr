TARGET = harbour-soarr

CONFIG += sailfishapp c++11
QT += network qml quick dbus

# Shown on the About page; keep in step with Version in rpm/harbour-soarr.spec
VERSION = 0.6.0
DEFINES += APP_VERSION=\\\"$$VERSION\\\"
# A changed define doesn't rebuild an object: main.o (which uses APP_VERSION) depends on this file, so a new
# version always reaches the About page
versioned_main.target = main.o
versioned_main.depends = $$PWD/harbour-soarr.pro
QMAKE_EXTRA_TARGETS += versioned_main

# Soarr's TMDB key (Discover, opt-in): from the file tmdb.key (v4 read access token or v3 key), which is not
# in git. Without it the app still builds; users then enter their own key in Settings.
# A changed define doesn't rebuild an object: servicemanager.o (which uses the key) depends on tmdb.key.
TMDB_KEY = $$cat($$PWD/tmdb.key)
!isEmpty(TMDB_KEY): DEFINES += SOARR_TMDB_KEY=\\\"$$TMDB_KEY\\\"
exists($$PWD/tmdb.key) {
    keyed_manager.target = servicemanager.o
    keyed_manager.depends = $$PWD/tmdb.key
    QMAKE_EXTRA_TARGETS += keyed_manager
}

SOURCES += \
    src/main.cpp \
    src/apiclient.cpp \
    src/servicemanager.cpp \
    src/secretstore.cpp \
    src/networkfactory.cpp \
    src/mdnsresolver.cpp \
    src/linkhandler.cpp \
    src/appservice.cpp \
    src/logbuffer.cpp

HEADERS += \
    src/apiclient.h \
    src/servicemanager.h \
    src/secretstore.h \
    src/networkfactory.h \
    src/mdnsresolver.h \
    src/linkhandler.h \
    src/appservice.h \
    src/logbuffer.h

DISTFILES += \
    qml/harbour-soarr.qml \
    qml/cover/*.qml \
    qml/pages/*.qml \
    qml/pages/arr/*.qml \
    qml/pages/download/*.qml \
    qml/components/*.qml \
    qml/js/*.js \
    rpm/harbour-soarr.spec \
    harbour-soarr.desktop

SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172
