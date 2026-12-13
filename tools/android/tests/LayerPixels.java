import java.awt.image.BufferedImage;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import javax.imageio.ImageIO;

/** Compare all readback pixels against the static layer-2 triangles projected from the cooked mesh. */
public final class LayerPixels {
    private static boolean covered(List<double[]> triangles, double px, double py) {
        for (double[] points : triangles) {
            boolean pos = false, neg = false;
            for (int i = 0; i < 6; i += 2) {
                int j = (i + 2) % 6;
                double dx = points[j] - points[i], dy = points[j+1] - points[i+1];
                double side = dx * (py - points[i+1]) - dy * (px - points[i]);
                // Permit one pixel around projected edges for rasterization rounding.
                double eps = Math.hypot(dx, dy);
                if (side > eps) pos = true;
                if (side < -eps) neg = true;
            }
            if (!pos || !neg) return true;
        }
        return false;
    }

    public static void main(String[] args) throws Exception {
        byte[] bytes = Files.readAllBytes(Path.of(args[0]));
        float[] mesh = new float[bytes.length/4];
        ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer().get(mesh);
        BufferedImage a = ImageIO.read(Path.of(args[1]).toFile());
        BufferedImage b = ImageIO.read(Path.of(args[2]).toFile());
        int w = a.getWidth(), h = a.getHeight();
        if (w != b.getWidth() || h != b.getHeight()) throw new AssertionError("viewport mismatch");
        List<double[]> triangles = new ArrayList<>();
        for (int i=21; i<mesh.length; i+=33) {
            if (mesh[i+10] != 264) continue;
            double[] triangle = new double[6];
            for (int k=0; k<3; ++k) {
                int p=i+11*k;
                double x=mesh[p], y=mesh[p+1], z=mesh[p+2];
                double clipX=mesh[0]*x+mesh[4]*y+mesh[8]*z+mesh[12];
                double clipY=mesh[1]*x+mesh[5]*y+mesh[9]*z+mesh[13];
                double clipW=mesh[3]*x+mesh[7]*y+mesh[11]*z+mesh[15];
                triangle[2*k] = (w + h*clipX/clipW) * 0.5;
                triangle[2*k+1] = (h - h*clipY/clipW) * 0.5;
            }
            triangles.add(triangle);
        }
        int changed=0, outside=0, minX=w, minY=h, maxX=-1, maxY=-1;
        for (int y=0; y<h; ++y) for (int x=0; x<w; ++x) {
            if (a.getRGB(x,y) == b.getRGB(x,y)) continue;
            ++changed;
            if (!covered(triangles, x+0.5, y+0.5)) ++outside;
            minX=Math.min(minX,x); minY=Math.min(minY,y);
            maxX=Math.max(maxX,x); maxY=Math.max(maxY,y);
        }
        System.out.printf("viewport=%dx%d layer2Triangles=%d changed=%d outside=%d bounds=%d,%d..%d,%d%n",
                w,h,triangles.size(),changed,outside,minX,minY,maxX,maxY);
        if (triangles.size()!=6 || changed<w*h/1000 || outside>0) throw new AssertionError("layer isolation");
    }
}
