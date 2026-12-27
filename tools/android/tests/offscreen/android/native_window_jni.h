#include <vulkan/vulkan.h>
ANativeWindow *ANativeWindow_fromSurface(JNIEnv *, jobject) { return nullptr; }
void ANativeWindow_release(ANativeWindow *) {}
#undef VK_KHR_ANDROID_SURFACE_EXTENSION_NAME
#define VK_KHR_ANDROID_SURFACE_EXTENSION_NAME "VK_EXT_headless_surface"
VkResult headless(VkInstance i, const VkAndroidSurfaceCreateInfoKHR *, void *, VkSurfaceKHR *s) {
    auto fn = (PFN_vkCreateHeadlessSurfaceEXT)vkGetInstanceProcAddr(i, "vkCreateHeadlessSurfaceEXT");
    if (!fn)
        return VK_ERROR_EXTENSION_NOT_PRESENT;
    VkHeadlessSurfaceCreateInfoEXT ci{VK_STRUCTURE_TYPE_HEADLESS_SURFACE_CREATE_INFO_EXT};
    return fn(i, &ci, nullptr, s);
}
#define vkCreateAndroidSurfaceKHR headless
