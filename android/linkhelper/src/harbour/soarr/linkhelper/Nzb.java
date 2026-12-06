package harbour.soarr.linkhelper;

import java.io.ByteArrayOutputStream;
import java.util.zip.Deflater;

// Packs an NZB the way Qt's qUncompress() reads it: 4-byte big-endian size, then zlib data.
final class Nzb {
    // null when the packed file would be larger than max
    static byte[] pack(byte[] data, int max) {
        Deflater z = new Deflater(Deflater.BEST_COMPRESSION);
        try {
            z.setInput(data);
            z.finish();
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            out.write(data.length >>> 24);
            out.write(data.length >>> 16);
            out.write(data.length >>> 8);
            out.write(data.length);
            byte[] buf = new byte[65536];
            while (!z.finished()) {
                out.write(buf, 0, z.deflate(buf));
                if (out.size() > max) return null;
            }
            return out.toByteArray();
        } finally {
            z.end();
        }
    }
}
