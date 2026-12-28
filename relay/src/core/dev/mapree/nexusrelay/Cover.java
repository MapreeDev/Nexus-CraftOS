package dev.mapree.nexusrelay;

import javax.imageio.ImageIO;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.IOException;

/** The still picture of a clip without video: the cover, whole and centered, as one frame for the Encoder. */
final class Cover {
    private static final byte BACK = 0x11;

    /** w, h: cells. No image, or one Java cannot read: an empty frame */
    static byte[] frame(byte[] image, int w, int h) {
        int W = w * 2, H = h * 3;
        byte[] out = new byte[W * H * 3];
        java.util.Arrays.fill(out, BACK);
        BufferedImage from = null;
        try {
            ImageIO.setUseCache(false);
            if (image != null) from = ImageIO.read(new ByteArrayInputStream(image));
        } catch (IOException | RuntimeException | LinkageError e) {
            // the music matters more than its cover (a server's Java may even come without images)
        }
        if (from == null) return out;
        int iw = from.getWidth(), ih = from.getHeight();
        double scale = Math.min(W / (double) iw, H / (double) ih);
        int cw = Math.max(1, (int) Math.round(iw * scale)), ch = Math.max(1, (int) Math.round(ih * scale));
        int left = (W - cw) / 2, top = (H - ch) / 2;
        for (int y = 0; y < ch; y++) {
            for (int x = 0; x < cw; x++) {
                // the mean of what the dot covers
                int x0 = x * iw / cw, x1 = Math.max(x0 + 1, (x + 1) * iw / cw), y0 = y * ih / ch, y1 = Math.max(y0 + 1, (y + 1) * ih / ch);
                long r = 0, g = 0, b = 0;
                for (int j = y0; j < y1; j++) {
                    for (int i = x0; i < x1; i++) {
                        int c = from.getRGB(i, j);
                        r += c >> 16 & 255;
                        g += c >> 8 & 255;
                        b += c & 255;
                    }
                }
                int n = (x1 - x0) * (y1 - y0), at = ((top + y) * W + left + x) * 3;
                out[at] = (byte) (r / n);
                out[at + 1] = (byte) (g / n);
                out[at + 2] = (byte) (b / n);
            }
        }
        return out;
    }
}
