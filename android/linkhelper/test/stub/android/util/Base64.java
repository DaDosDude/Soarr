package android.util;
// Desktop stand-in for the parser test (only what Torrent.java uses).
public class Base64 {
    public static final int NO_PADDING = 1, NO_WRAP = 2, URL_SAFE = 8;
    public static String encodeToString(byte[] b, int flags) {
        return java.util.Base64.getUrlEncoder().withoutPadding().encodeToString(b);
    }
}
