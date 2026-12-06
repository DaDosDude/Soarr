package android.net;
// Desktop stand-in for the parser test (only what Torrent.java uses).
public class Uri {
    public static String encode(String s) {
        try { return java.net.URLEncoder.encode(s, "UTF-8").replace("+", "%20"); }
        catch (Exception e) { throw new RuntimeException(e); }
    }
}
