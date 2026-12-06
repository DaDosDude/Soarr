package harbour.soarr.linkhelper;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Intent;
import android.database.Cursor;
import android.net.Uri;
import android.provider.OpenableColumns;
import android.os.Bundle;
import android.util.Base64;
import android.widget.Toast;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;

// Hands the tapped magnet: link to Jolla's browser stub (com.jolla.nativeapp.browser). The stub
// passes any URL to the Sailfish side, where the system link handler opens it in Soarr
// (x-scheme-handler/magnet in harbour-soarr.desktop). A .torrent file is turned into a magnet link
// that also carries the file itself (x.soarr.torrent, base64url): Soarr uploads the file, so private
// torrents stay private; other apps just see a normal magnet link. An .nzb file travels the same way,
// compressed (x.soarr.nzb: base64url of a 4-byte big-endian size + zlib data, Qt's qCompress format),
// so the existing NativeCalls magnet entry covers it. Files too large for an intent (~1 MB) go by their path
// in shared storage instead (x.soarr.android). Finishes at once (Theme.NoDisplay).
public class Forward extends Activity {
    private static final String STUB_PACKAGE = "com.jolla.nativeapp.browser";
    private static final String STUB_ACTIVITY = "com.jolla.nativeapp.NativeAppLauncher";
    private static final int MAX_FILE = 64 * 1024 * 1024;      // read limit
    private static final int MAX_EMBED = 512 * 1024;           // larger torrents go as a plain magnet link
    private static final int MAX_NZB_PACKED = 700 * 1024;      // an intent carries about 1 MB

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        try {
            Uri uri = getIntent() != null ? getIntent().getData() : null;
            if (uri != null) {
                String scheme = uri.getScheme() == null ? "" : uri.getScheme().toLowerCase();
                forward(scheme.equals("magnet") ? uri : fromFile(uri));
            }
        } catch (Exception e) {
            toast(e.getMessage() != null ? e.getMessage() : e.toString());
        }
        finish();
    }

    private Uri fromFile(Uri file) throws Exception {
        byte[] data = read(file);
        String type = getIntent().getType();
        String name = displayName(file);
        boolean nzb = (type != null && type.contains("nzb")) || name.toLowerCase().endsWith(".nzb") || looksLikeNzb(data);
        return nzb ? fromNzb(file, data, name) : fromTorrent(file, data, name);
    }

    private Uri fromNzb(Uri file, byte[] data, String name) throws Exception {
        if (!name.toLowerCase().endsWith(".nzb")) name = name.length() > 0 ? name + ".nzb" : "download.nzb";
        byte[] packed = Nzb.pack(data, MAX_NZB_PACKED);
        if (packed == null) return byPath(file, name, "this NZB");
        return Uri.parse("magnet:?dn=" + Uri.encode(name) + "&x.soarr.nzb="
                         + Base64.encodeToString(packed, Base64.URL_SAFE | Base64.NO_WRAP | Base64.NO_PADDING));
    }

    private static boolean looksLikeNzb(byte[] data) {
        String head = new String(data, 0, Math.min(data.length, 4096)).toLowerCase();
        return head.contains("<nzb");
    }

    private String displayName(Uri uri) {
        String name = uri.getLastPathSegment() != null ? uri.getLastPathSegment() : "";
        if ("content".equals(uri.getScheme())) {
            Cursor c = null;
            try {
                c = getContentResolver().query(uri, new String[] { OpenableColumns.DISPLAY_NAME }, null, null, null);
                if (c != null && c.moveToFirst() && c.getString(0) != null) name = c.getString(0);
            } catch (Exception e) {
                // keep the path segment
            } finally {
                if (c != null) c.close();
            }
        }
        return name.substring(name.lastIndexOf('/') + 1);
    }

    private Uri fromTorrent(Uri file, byte[] data, String name) throws Exception {
        Torrent t = Torrent.parse(data);
        if (data.length <= MAX_EMBED) return Uri.parse(t.magnet(data));
        // Too large for an intent: Soarr reads it from shared storage if it is there; a public torrent can
        // still go as a plain magnet link, a private one must not (no private flag in a magnet link)
        try {
            return byPath(file, name, "this torrent");
        } catch (Exception e) {
            if (t.isPrivate) throw e;
            return Uri.parse(t.magnet(null));
        }
    }

    // A file too large to carry in the link: pass where it lies in shared storage (x.soarr.android, the Android
    // path); Soarr maps /storage/emulated/0 to ~/android_storage, which its Downloads permission covers.
    private Uri byPath(Uri file, String name, String what) throws Exception {
        String path = sharedPath(file);
        if (path == null)
            throw new Exception(what + " is too large to pass on; open it from Downloads in the Sailfish file manager");
        return Uri.parse("magnet:?dn=" + Uri.encode(name) + "&x.soarr.android=" + Uri.encode(path));
    }

    @SuppressWarnings("deprecation")
    private String sharedPath(Uri uri) {
        if ("file".equals(uri.getScheme())) return uri.getPath();
        Cursor c = null;
        try {
            c = getContentResolver().query(uri, new String[] { android.provider.MediaStore.MediaColumns.DATA },
                                           null, null, null);
            if (c != null && c.moveToFirst()) {
                String p = c.getString(0);
                if (p != null && p.startsWith("/storage/emulated/0/")) return p;
            }
        } catch (Exception e) {
            // not a MediaStore / download URI
        } finally {
            if (c != null) c.close();
        }
        return null;
    }

    private byte[] read(Uri uri) throws Exception {
        InputStream in = getContentResolver().openInputStream(uri);
        if (in == null) throw new Exception("can't open the file");
        try {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buf = new byte[16384];
            int n;
            while ((n = in.read(buf)) > 0) {
                out.write(buf, 0, n);
                if (out.size() > MAX_FILE) throw new Exception("file too large");
            }
            return out.toByteArray();
        } finally {
            in.close();
        }
    }

    private void forward(Uri uri) {
        Intent out = new Intent(Intent.ACTION_VIEW, uri);
        out.setComponent(new ComponentName(STUB_PACKAGE, STUB_ACTIVITY));
        out.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        try {
            startActivity(out);
        } catch (Exception e) {
            toast("can't reach Sailfish (" + e.getMessage() + ")");
        }
    }

    private void toast(String text) {
        Toast.makeText(this, "Soarr: " + text, Toast.LENGTH_LONG).show();
    }
}
