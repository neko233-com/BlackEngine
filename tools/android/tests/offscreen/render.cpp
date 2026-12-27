#include "Vulkan.cpp"
#include <cassert>
int main() try {
    for (int mode = 0; mode < 16; ++mode) {
        Renderer r;
        r.sprites = mode & 1;
        r.post = mode & 2;
        r.particles = mode & 4;
        r.probe = mode < 8;
        r.init();
        VkSurfaceCapabilitiesKHR cap{};
        VK(vkGetPhysicalDeviceSurfaceCapabilitiesKHR(r.gpu, r.surface, &cap));
        fprintf(stderr, "mode=%d extent %d x %d usage %x\n", mode, cap.currentExtent.width,
                cap.currentExtent.height, cap.supportedUsageFlags);
        Buffer tmp;
        r.buffer(tmp, 512 * 512 * 4, VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        memset(tmp.map, 255, 512 * 512 * 4);
        auto &tex = r.textures[1];
        r.create(tex, VK_FORMAT_R8G8B8A8_UNORM, {512, 512},
                 VK_IMAGE_USAGE_TRANSFER_DST_BIT | VK_IMAGE_USAGE_SAMPLED_BIT, 1, true);
        tex.staging = tmp;
        tex.w = tex.h = 512;
        tex.layers = 1;
        Mesh &m = r.meshes[1];
        float data[33] = {-1,       -1, 0, 0, 1, 0, 16711680, 0, 0, 0, 0, 1,        -1, 0, 0, 1, 0,
                          16711680, 0,  0, 0, 0, 0, 1,        0, 0, 1, 0, 16711680, 0,  0, 0, 0};
        // The first, completely offscreen page must never be uploaded.
        m.source.resize(BE_PAGE_VERTICES * 11);
        for (int i=0; i<BE_PAGE_VERTICES; ++i) m.source[i*11]=5;
        m.source.insert(m.source.end(), data, data+33);
        m.index();
        for (int i = 0; i < 4; ++i)
            m.constants[i * 5] = 1;
        for (int frame = 0; frame < 6; ++frame) {
            int w = frame < 3 ? 128 : 192, h = 256;
            Uniforms u{};
            bool sampleGi = !r.sprites && frame == 1;
            u.frame[0] = sampleGi ? 0 : 1;
            if (sampleGi) u.bounce[0] = 0xff0000;
            u.frame[1] = 1;
            u.frame[3] = -1;
            u.options[2] = w;
            u.options[3] = h;
            float sprite[] = {.5, .5, .6, .6, 0, 16711680, 1, 0};
            float fx[] = {0, 0, -.2, 1, .3, .3, 65280, 1};
            assert(r.begin(w, h, 1, 1, u, sprite, 1));
            if (!r.sprites) {
                assert(m.pages.size()==2 && !m.pages[0].vertices.buffer);
                assert(m.pages[1].vertices.buffer && m.pages[1].bounds.count==3);
            }
            if (!r.probe) {
                if (r.particles)
                    r.emit(fx, 1, frame % 2);
                if (r.post)
                    r.filter();
                r.end();
                continue;
            }
            unsigned char pixel[4];
            r.read(w / 2, h / 2, 1, 1, pixel);
            fprintf(stderr, "frame %d middle=%d %d %d\n", frame, pixel[0], pixel[1], pixel[2]);
            assert(pixel[0] == (sampleGi ? 32 : 255) && pixel[1] == 0);
            if (r.particles) {
                r.emit(fx, 1, frame % 2);
                r.read(w / 2, h / 2, 1, 1, pixel);
                assert(pixel[1] > 240);
            }
            if (r.post) {
                r.filter();
                r.read(1, h - 2, 1, 1, pixel);
                fprintf(stderr, "post %d %d %d\n", pixel[0], pixel[1], pixel[2]);
                assert(pixel[2] == 68);
            }
            r.end();
        }
    }
    return 0;
} catch (const std::exception &e) {
    fprintf(stderr, "%s\n", e.what());
    return 1;
}
