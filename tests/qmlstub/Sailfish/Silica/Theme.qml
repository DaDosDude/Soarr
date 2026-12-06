pragma Singleton
import QtQuick 2.0
QtObject {
  enum ColorScheme { LightOnDark, DarkOnLight }
  property int colorScheme: 0
  property int horizontalPageMargin: 24; property int paddingSmall: 6; property int paddingMedium: 12; property int paddingLarge: 24
  property int fontSizeTiny: 16; property int fontSizeExtraSmall: 20; property int fontSizeSmall: 24; property int fontSizeMedium: 28; property int fontSizeLarge: 34; property int fontSizeHuge: 60
  property int itemSizeExtraSmall: 70; property int itemSizeSmall: 80; property int itemSizeMedium: 100; property int itemSizeLarge: 120; property int itemSizeExtraLarge: 160; property int itemSizeHuge: 200; property int startDragDistance: 20; property int fontSizeExtraLarge: 44
  property int buttonWidthSmall: 234; property int buttonWidthMedium: 292; property int buttonWidthLarge: 444
  property int iconSizeSmall: 32; property int iconSizeSmallPlus: 48; property int iconSizeMedium: 64; property int iconSizeLarge: 96
  property color primaryColor: "white"; property color secondaryColor: "gray"; property color highlightColor: "cyan"; property color secondaryHighlightColor: "teal"
  property color errorColor: "red"; property color highlightBackgroundColor: "blue"; property color highlightDimmerColor: "navy"; property color overlayBackgroundColor: "black"
  function rgba(c, a) { var k = Qt.darker(c, 1.0); return Qt.rgba(k.r, k.g, k.b, a) }
}
