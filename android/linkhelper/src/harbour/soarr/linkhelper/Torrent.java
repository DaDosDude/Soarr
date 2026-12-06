package harbour.soarr.linkhelper;

import android.net.Uri;
import android.util.Base64;

import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

// Just enough bencode to build a magnet link: info hash (v1 SHA-1 and/or v2 SHA-256 of the raw
// info dictionary), name, trackers, private flag.
final class Torrent {
    String name = "";
    String btih;                // v1, hex
    String btmh;                // v2, multihash hex (1220 + sha256)
    boolean isPrivate;
    final LinkedHashSet<String> trackers = new LinkedHashSet<String>();

    static Torrent parse(byte[] data) throws Exception {
        Parser p = new Parser(data);
        Object root = p.value(0);
        if (!(root instanceof Map) || p.infoStart < 0)
            throw new Exception("not a torrent file");
        Map<?, ?> top = (Map<?, ?>) root;
        Map<?, ?> info = (Map<?, ?>) top.get("info");
        Torrent t = new Torrent();
        byte[] raw = new byte[p.infoEnd - p.infoStart];
        System.arraycopy(data, p.infoStart, raw, 0, raw.length);
        if (info.get("pieces") != null) t.btih = hex(MessageDigest.getInstance("SHA-1").digest(raw));
        Object version = info.get("meta version");
        if (version instanceof Long && (Long) version == 2)
            t.btmh = "1220" + hex(MessageDigest.getInstance("SHA-256").digest(raw));
        if (t.btih == null && t.btmh == null) throw new Exception("not a torrent file (no pieces)");
        Object n = info.get("name.utf-8") != null ? info.get("name.utf-8") : info.get("name");
        if (n instanceof byte[]) t.name = new String((byte[]) n, "UTF-8");
        Object pr = info.get("private");
        t.isPrivate = pr instanceof Long && (Long) pr == 1;
        Object a = top.get("announce");
        if (a instanceof byte[]) t.trackers.add(new String((byte[]) a, "UTF-8"));
        Object al = top.get("announce-list");
        if (al instanceof List)
            for (Object tier : (List<?>) al)
                if (tier instanceof List)
                    for (Object u : (List<?>) tier)
                        if (u instanceof byte[]) t.trackers.add(new String((byte[]) u, "UTF-8"));
        return t;
    }

    String magnet(byte[] embed) {
        StringBuilder s = new StringBuilder("magnet:?");
        List<String> parts = new ArrayList<String>();
        if (btih != null) parts.add("xt=urn:btih:" + btih);
        if (btmh != null) parts.add("xt=urn:btmh:" + btmh);
        if (name.length() > 0) parts.add("dn=" + Uri.encode(name));
        for (String tr : trackers) parts.add("tr=" + Uri.encode(tr));
        if (embed != null)
            parts.add("x.soarr.torrent="
                      + Base64.encodeToString(embed, Base64.URL_SAFE | Base64.NO_WRAP | Base64.NO_PADDING));
        for (int i = 0; i < parts.size(); i++) s.append(i == 0 ? "" : "&").append(parts.get(i));
        return s.toString();
    }

    private static String hex(byte[] b) {
        StringBuilder s = new StringBuilder();
        for (byte x : b) s.append(String.format("%02x", x & 0xff));
        return s.toString();
    }

    // Values: Map<String,Object>, List<Object>, Long, byte[]. Records the raw span of the
    // top-level "info" value.
    private static final class Parser {
        final byte[] b;
        int pos;
        int infoStart = -1, infoEnd = -1;

        Parser(byte[] b) { this.b = b; }

        Object value(int depth) throws Exception {
            if (depth > 64 || pos >= b.length) throw new Exception("not a torrent file");
            byte c = b[pos];
            if (c == 'i') {
                int e = find('e');
                long v = Long.parseLong(new String(b, pos + 1, e - pos - 1, "US-ASCII"));
                pos = e + 1;
                return v;
            }
            if (c == 'l') {
                pos++;
                List<Object> l = new ArrayList<Object>();
                while (peek() != 'e') l.add(value(depth + 1));
                pos++;
                return l;
            }
            if (c == 'd') {
                pos++;
                Map<String, Object> m = new TreeMap<String, Object>();
                while (peek() != 'e') {
                    String key = new String(bytes(), "UTF-8");
                    int start = pos;
                    Object v = value(depth + 1);
                    if (depth == 0 && key.equals("info") && v instanceof Map) {
                        infoStart = start;
                        infoEnd = pos;
                    }
                    m.put(key, v);
                }
                pos++;
                return m;
            }
            return bytes();
        }

        private byte[] bytes() throws Exception {
            int colon = find(':');
            int len = Integer.parseInt(new String(b, pos, colon - pos, "US-ASCII"));
            if (len < 0 || colon + 1 + len > b.length) throw new Exception("not a torrent file");
            byte[] out = new byte[len];
            System.arraycopy(b, colon + 1, out, 0, len);
            pos = colon + 1 + len;
            return out;
        }

        private byte peek() throws Exception {
            if (pos >= b.length) throw new Exception("not a torrent file");
            return b[pos];
        }

        private int find(char ch) throws Exception {
            for (int i = pos; i < b.length && i < pos + 32; i++)
                if (b[i] == ch) return i;
            throw new Exception("not a torrent file");
        }
    }
}
