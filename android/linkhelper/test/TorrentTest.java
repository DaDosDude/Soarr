import java.nio.file.Files;
import java.nio.file.Paths;

// Prints the magnet link for a .torrent file: java TorrentTest <file> [embed]
public class TorrentTest {
    public static void main(String[] a) throws Exception {
        byte[] data = Files.readAllBytes(Paths.get(a[0]));
        Class<?> c = Class.forName("harbour.soarr.linkhelper.Torrent");
        java.lang.reflect.Method parse = c.getDeclaredMethod("parse", byte[].class);
        parse.setAccessible(true);
        Object t = parse.invoke(null, (Object) data);
        java.lang.reflect.Method magnet = c.getDeclaredMethod("magnet", byte[].class);
        magnet.setAccessible(true);
        java.lang.reflect.Field p = c.getDeclaredField("isPrivate");
        p.setAccessible(true);
        System.out.println("private=" + p.get(t));
        System.out.println(magnet.invoke(t, (Object) (a.length > 1 ? data : null)));
    }
}
