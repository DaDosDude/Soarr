import java.nio.file.Files;
import java.nio.file.Paths;

// Writes the packed form of an NZB file: java NzbTest <in> <out>
public class NzbTest {
    public static void main(String[] a) throws Exception {
        Class<?> c = Class.forName("harbour.soarr.linkhelper.Nzb");
        java.lang.reflect.Method pack = c.getDeclaredMethod("pack", byte[].class, int.class);
        pack.setAccessible(true);
        Files.write(Paths.get(a[1]), (byte[]) pack.invoke(null, Files.readAllBytes(Paths.get(a[0])), 700 * 1024));
    }
}
