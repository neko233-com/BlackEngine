// Android Vulkan 1.0 presentation. A single RHI owner serializes all device access.
// Two fenced CPU slots, one render-finished semaphore per acquired image.
#define VK_USE_PLATFORM_ANDROID_KHR
#include <algorithm>
#include <android/asset_manager_jni.h>
#include <android/native_window_jni.h>
#include <array>
#include <cmath>
#include <cstring>
#include <memory>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <vector>
#include <vulkan/vulkan.h>
#include "../GeometryPages.h"
#ifdef BE_LIVE2D
#include "Live2DDraw.h"
#endif

namespace {
void require(bool ok, const char *msg) {
    if (!ok)
        throw std::runtime_error(msg);
}
void check(VkResult r, const char *call) {
    if (r != VK_SUCCESS)
        throw std::runtime_error(std::string(call) + " VkResult=" + std::to_string(r));
}
#define VK(call) check((call), #call)
struct Buffer {
    VkBuffer buffer{};
    VkDeviceMemory memory{};
    void *map{};
};
struct Image {
    VkImage image{};
    VkDeviceMemory memory{};
    VkImageView view{};
    Buffer staging{};
    uint32_t w{}, h{}, layers{};
};
struct Mesh {
    struct Page {
        BeGeometryPage bounds;
        Buffer vertices{};
        uint32_t cold{};
    };
    std::vector<float> source;
    std::vector<Page> pages;
    float constants[20]{};
    void index() {
        uint32_t total = uint32_t(source.size()/11);
        for (uint32_t i=0; i<total; i+=BE_PAGE_VERTICES)
            pages.push_back({beGeometryPage(source.data()+i*11, std::min<uint32_t>(BE_PAGE_VERTICES, total-i))});
    }
};
struct Uniforms {
    float constants[20], frame[4], poses[68], options[4], bounce[4];
};
static_assert(sizeof(Uniforms) == 400);
struct Slot {
    VkCommandBuffer cmd{};
    VkFence fence{};
    VkSemaphore acquired{};
    VkDescriptorSet scene{}, post{};
    Buffer uniform, sprites, particles, staging;
    std::vector<Buffer> retiredBuffers;
    std::vector<Image> retiredImages;
};
struct Target {
    Image output, depth, color;
    VkFramebuffer scene{}, post{};
    VkSemaphore done{};
};
struct Renderer {
    ANativeWindow *window{};
    AAssetManager *assets{};
    bool sprites{}, particles{}, post{}, probe{}, dirty = true, active{}, filtered{}, acquired{};
    VkInstance instance{};
    VkSurfaceKHR surface{};
    VkPhysicalDevice gpu{};
    bool astcAvailable{};
    VkDevice device{};
    uint32_t family{};
    VkQueue queue{};
    VkCommandPool pool{};
    VkPhysicalDeviceMemoryProperties memory{};
    VkPhysicalDeviceProperties properties{};
    VkDescriptorPool descriptors{};
    VkDescriptorSetLayout bindings{};
    VkPipelineLayout layout{};
    VkSampler linear{}, nearest{};
    VkSwapchainKHR chain{};
    VkExtent2D extent{}, requested{};
    VkFormat format{}, depth{};
    VkRenderPass scenePass{}, postPass{};
    VkPipeline scenePipe{}, worldFx{}, canvasFx{}, postPipe{};
    Slot slots[2]{};
    uint32_t index{}, image{};
    std::vector<Target> targets;
    std::unordered_map<int, Mesh> meshes;
    std::unordered_map<int, Image> textures;
    int next = 1;
    Buffer readback{};
    size_t capacity{};
    Slot &slot() { return slots[index]; }
    Target &target() { return targets[image]; }
#ifdef BE_LIVE2D
#include "SceneVk.inc"
#endif

    uint32_t type(uint32_t flags, uint32_t needed) {
        for (uint32_t i = 0; i < memory.memoryTypeCount; ++i)
            if ((flags & (1u << i)) && (memory.memoryTypes[i].propertyFlags & needed) == needed)
                return i;
        throw std::runtime_error("No compatible Vulkan memory type");
    }
    void allocate(VkMemoryRequirements req, uint32_t flags, VkDeviceMemory &mem) {
        VkMemoryAllocateInfo info{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO};
        info.allocationSize = req.size;
        info.memoryTypeIndex = type(req.memoryTypeBits, flags);
        VK(vkAllocateMemory(device, &info, nullptr, &mem));
    }
    void buffer(Buffer &b, size_t bytes, VkBufferUsageFlags usage) {
        VkBufferCreateInfo info{VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO};
        info.size = bytes;
        info.usage = usage;
        VK(vkCreateBuffer(device, &info, nullptr, &b.buffer));
        VkMemoryRequirements req;
        vkGetBufferMemoryRequirements(device, b.buffer, &req);
        allocate(req, VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT, b.memory);
        VK(vkBindBufferMemory(device, b.buffer, b.memory, 0));
        VK(vkMapMemory(device, b.memory, 0, VK_WHOLE_SIZE, 0, &b.map));
    }
    void drop(Buffer &b) {
        if (b.map)
            vkUnmapMemory(device, b.memory);
        vkDestroyBuffer(device, b.buffer, nullptr);
        vkFreeMemory(device, b.memory, nullptr);
        b = {};
    }
    void drop(Image &i) {
        drop(i.staging);
        vkDestroyImageView(device, i.view, nullptr);
        if (i.memory) {
            vkDestroyImage(device, i.image, nullptr);
            vkFreeMemory(device, i.memory, nullptr);
        }
        i = {};
    }
    void view(Image &i, VkFormat fmt, VkImageAspectFlags aspect, uint32_t layers, bool array) {
        VkImageViewCreateInfo info{VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO};
        info.image = i.image;
        info.format = fmt;
        info.viewType = array ? VK_IMAGE_VIEW_TYPE_2D_ARRAY : VK_IMAGE_VIEW_TYPE_2D;
        info.subresourceRange = {aspect, 0, 1, 0, layers};
        VK(vkCreateImageView(device, &info, nullptr, &i.view));
    }
    void create(Image &i, VkFormat fmt, VkExtent2D size, VkImageUsageFlags usage, uint32_t layers = 1,
                bool array = false) {
        VkImageCreateInfo info{VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO};
        info.format = fmt;
        info.imageType = VK_IMAGE_TYPE_2D;
        info.extent = {size.width, size.height, 1};
        info.mipLevels = 1;
        info.arrayLayers = layers;
        info.samples = VK_SAMPLE_COUNT_1_BIT;
        info.usage = usage;
        VK(vkCreateImage(device, &info, nullptr, &i.image));
        try {
            VkMemoryRequirements req;
            vkGetImageMemoryRequirements(device, i.image, &req);
            allocate(req, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT, i.memory);
            VK(vkBindImageMemory(device, i.image, i.memory, 0));
            view(i, fmt,
                 usage & VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT ? VK_IMAGE_ASPECT_DEPTH_BIT
#ifdef BE_LIVE2D
                     | VK_IMAGE_ASPECT_STENCIL_BIT
#endif
                                                                     : VK_IMAGE_ASPECT_COLOR_BIT,
                 layers, array);
        } catch (...) {
            if (!i.memory) {
                vkDestroyImage(device, i.image, nullptr);
                i.image = {};
            }
            throw;
        }
    }
    void transition(VkCommandBuffer cmd, VkImage im, VkImageLayout from, VkImageLayout to, VkAccessFlags src,
                    VkAccessFlags dst, VkPipelineStageFlags a, VkPipelineStageFlags b, uint32_t layers = 1) {
        VkImageMemoryBarrier barrier{VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER};
        barrier.oldLayout = from;
        barrier.newLayout = to;
        barrier.image = im;
        barrier.srcAccessMask = src;
        barrier.dstAccessMask = dst;
        barrier.srcQueueFamilyIndex = barrier.dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED;
        barrier.subresourceRange = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, layers};
        vkCmdPipelineBarrier(cmd, a, b, 0, 0, nullptr, 0, nullptr, 1, &barrier);
    }
    void start(VkCommandBuffer cmd) {
        VkCommandBufferBeginInfo info{VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO};
        info.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT;
        VK(vkBeginCommandBuffer(cmd, &info));
    }
    void recycle(Slot &s) {
        drop(s.staging);
        for (auto &b : s.retiredBuffers)
            drop(b);
        for (auto &i : s.retiredImages)
            drop(i);
        s.retiredBuffers.clear();
        s.retiredImages.clear();
    }
    // Transfer in the first frame that samples the texture. The frame fence
    // covers both the staging allocation and any retired resources.
    void upload(Image &dst) {
        if (!dst.staging.buffer)
            return;
        auto cmd = slot().cmd;
        auto &src = slot().staging;
        src = dst.staging;
        dst.staging = {};
        auto width = dst.w, height = dst.h, layers = dst.layers;
        transition(cmd, dst.image, VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 0,
                   VK_ACCESS_TRANSFER_WRITE_BIT, VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT,
                   VK_PIPELINE_STAGE_TRANSFER_BIT, layers);
        VkBufferImageCopy region{};
        region.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, layers};
        region.imageExtent = {width, height, 1};
        vkCmdCopyBufferToImage(cmd, src.buffer, dst.image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &region);
        transition(cmd, dst.image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
                   VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK_ACCESS_TRANSFER_WRITE_BIT,
                   VK_ACCESS_SHADER_READ_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT,
                   VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, layers);
    }

    void init() {
        VkApplicationInfo app{VK_STRUCTURE_TYPE_APPLICATION_INFO};
        app.apiVersion = VK_API_VERSION_1_0;
        app.pEngineName = "BlackEngine";
        const char *extensions[] = {VK_KHR_SURFACE_EXTENSION_NAME, VK_KHR_ANDROID_SURFACE_EXTENSION_NAME};
        VkInstanceCreateInfo ci{VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO};
        ci.pApplicationInfo = &app;
        ci.enabledExtensionCount = 2;
        ci.ppEnabledExtensionNames = extensions;
        VK(vkCreateInstance(&ci, nullptr, &instance));
        VkAndroidSurfaceCreateInfoKHR si{VK_STRUCTURE_TYPE_ANDROID_SURFACE_CREATE_INFO_KHR};
        si.window = window;
        VK(vkCreateAndroidSurfaceKHR(instance, &si, nullptr, &surface));
        uint32_t count = 0;
        VK(vkEnumeratePhysicalDevices(instance, &count, nullptr));
        std::vector<VkPhysicalDevice> devices(count);
        VK(vkEnumeratePhysicalDevices(instance, &count, devices.data()));
        for (auto d : devices) {
            uint32_t n = 0;
            vkGetPhysicalDeviceQueueFamilyProperties(d, &n, nullptr);
            std::vector<VkQueueFamilyProperties> families(n);
            vkGetPhysicalDeviceQueueFamilyProperties(d, &n, families.data());
            for (uint32_t f = 0; f < n; ++f) {
                VkBool32 canPresent{};
                VK(vkGetPhysicalDeviceSurfaceSupportKHR(d, f, surface, &canPresent));
                if (canPresent && (families[f].queueFlags & VK_QUEUE_GRAPHICS_BIT)) {
                    gpu = d;
                    family = f;
                    break;
                }
            }
            if (gpu)
                break;
        }
        require(gpu, "Vulkan graphics + presentation queue unavailable");
        vkGetPhysicalDeviceMemoryProperties(gpu, &memory);
        vkGetPhysicalDeviceProperties(gpu, &properties);
#ifdef BE_LIVE2D
        for (auto f : {VK_FORMAT_D32_SFLOAT_S8_UINT,VK_FORMAT_D24_UNORM_S8_UINT}) {
#else
        for (auto f : {VK_FORMAT_D32_SFLOAT, VK_FORMAT_X8_D24_UNORM_PACK32, VK_FORMAT_D24_UNORM_S8_UINT}) {
#endif
            VkFormatProperties p;
            vkGetPhysicalDeviceFormatProperties(gpu, f, &p);
            if (p.optimalTilingFeatures & VK_FORMAT_FEATURE_DEPTH_STENCIL_ATTACHMENT_BIT) {
                depth = f;
                break;
            }
        }
        require(depth != VK_FORMAT_UNDEFINED, "Vulkan requires at least 24-bit depth");
        float priority = 1;
        VkDeviceQueueCreateInfo q{VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO};
        q.queueFamilyIndex = family;
        q.queueCount = 1;
        q.pQueuePriorities = &priority;
        const char *swap = VK_KHR_SWAPCHAIN_EXTENSION_NAME;
        VkDeviceCreateInfo di{VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO};
        VkPhysicalDeviceFeatures supported{}, enabled{};
        vkGetPhysicalDeviceFeatures(gpu, &supported);
        VkFormatProperties astc{};
        vkGetPhysicalDeviceFormatProperties(gpu,VK_FORMAT_ASTC_4x4_UNORM_BLOCK,&astc);
        constexpr VkFormatFeatureFlags required=VK_FORMAT_FEATURE_SAMPLED_IMAGE_BIT |
                                                 VK_FORMAT_FEATURE_SAMPLED_IMAGE_FILTER_LINEAR_BIT;
        astcAvailable=supported.textureCompressionASTC_LDR && (astc.optimalTilingFeatures & required)==required;
        enabled.textureCompressionASTC_LDR=astcAvailable;
        di.pEnabledFeatures=&enabled;
        di.queueCreateInfoCount = 1;
        di.pQueueCreateInfos = &q;
        di.enabledExtensionCount = 1;
        di.ppEnabledExtensionNames = &swap;
        VK(vkCreateDevice(gpu, &di, nullptr, &device));
        vkGetDeviceQueue(device, family, 0, &queue);
        VkCommandPoolCreateInfo pi{VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO};
        pi.queueFamilyIndex = family;
        pi.flags = VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT;
        VK(vkCreateCommandPool(device, &pi, nullptr, &pool));
        VkDescriptorSetLayoutBinding b[] = {
            {0, VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, 1, VK_SHADER_STAGE_VERTEX_BIT, nullptr},
            {1, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, 1, VK_SHADER_STAGE_FRAGMENT_BIT, nullptr}};
        VkDescriptorSetLayoutCreateInfo bi{VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO};
        bi.bindingCount = 2;
        bi.pBindings = b;
        VK(vkCreateDescriptorSetLayout(device, &bi, nullptr, &bindings));
        VkPipelineLayoutCreateInfo li{VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO};
        li.setLayoutCount = 1;
        li.pSetLayouts = &bindings;
        const VkPushConstantRange postWords{VK_SHADER_STAGE_FRAGMENT_BIT, 0, 11 * sizeof(int32_t)};
        if (post) {
            li.pushConstantRangeCount = 1;
            li.pPushConstantRanges = &postWords;
        }
        VK(vkCreatePipelineLayout(device, &li, nullptr, &layout));
        VkDescriptorPoolSize sizes[] = {{VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, 4},
                                        {VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, 4}};
        VkDescriptorPoolCreateInfo poolInfo{VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO};
        poolInfo.maxSets = 4;
#ifdef BE_LIVE2D
        poolInfo.maxSets+=512;
        for(auto &p:sizes)p.descriptorCount+=512;
#endif
        poolInfo.poolSizeCount = 2;
        poolInfo.pPoolSizes = sizes;
        VK(vkCreateDescriptorPool(device, &poolInfo, nullptr, &descriptors));
        VkSamplerCreateInfo sampler{VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO};
        sampler.minFilter = sampler.magFilter = VK_FILTER_LINEAR;
        VK(vkCreateSampler(device, &sampler, nullptr, &linear));
        sampler.minFilter = sampler.magFilter = VK_FILTER_NEAREST;
        sampler.addressModeU = sampler.addressModeV = sampler.addressModeW =
            VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
        VK(vkCreateSampler(device, &sampler, nullptr, &nearest));
        for (auto &s : slots) {
            VkCommandBufferAllocateInfo ai{VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO};
            ai.commandPool = pool;
            ai.commandBufferCount = 1;
            VK(vkAllocateCommandBuffers(device, &ai, &s.cmd));
            VkFenceCreateInfo fi{VK_STRUCTURE_TYPE_FENCE_CREATE_INFO};
            fi.flags = VK_FENCE_CREATE_SIGNALED_BIT;
            VK(vkCreateFence(device, &fi, nullptr, &s.fence));
            VkSemaphoreCreateInfo sem{VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO};
            VK(vkCreateSemaphore(device, &sem, nullptr, &s.acquired));
            VkDescriptorSetAllocateInfo set{VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO};
            set.descriptorPool = descriptors;
            set.descriptorSetCount = 1;
            set.pSetLayouts = &bindings;
            VK(vkAllocateDescriptorSets(device, &set, &s.scene));
            if (post)
                VK(vkAllocateDescriptorSets(device, &set, &s.post));
            buffer(s.uniform, sizeof(Uniforms), VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT);
            if (sprites)
                buffer(s.sprites, 1024 * 32, VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
            if (particles)
                buffer(s.particles, 4096 * 32, VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
        }
    }
    VkShaderModule shader(const std::string &file) {
        std::unique_ptr<AAsset, decltype(&AAsset_close)> asset(
            AAssetManager_open(assets, file.c_str(), AASSET_MODE_BUFFER), AAsset_close);
        require(bool(asset), "Missing Vulkan shader");
        auto n = AAsset_getLength(asset.get());
        require(n >= 20 && n < 4194304 && n % 4 == 0, "Invalid SPIR-V size");
        std::vector<uint32_t> words(n / 4);
        require(AAsset_read(asset.get(), words.data(), n) == n && words[0] == 0x07230203,
                "Corrupt SPIR-V asset");
        VkShaderModuleCreateInfo info{VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO};
        info.codeSize = n;
        info.pCode = words.data();
        VkShaderModule module;
        VK(vkCreateShaderModule(device, &info, nullptr, &module));
        return module;
    }
    VkPipeline pipeline(const char *name, bool mesh, bool fx, bool test, bool filter, int clip=-1, int mode=0) {
        VkShaderModule vert = shader(std::string(name) + ".vert.spv"), frag{};
        VkPipeline output{};
        try {
            frag = shader(std::string(name) + ".frag.spv");
            VkPipelineShaderStageCreateInfo stages[2] = {{VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO},
                                                         {VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO}};
            stages[0].module = vert;
            stages[0].stage = VK_SHADER_STAGE_VERTEX_BIT;
            stages[0].pName = "main";
            stages[1].module = frag;
            stages[1].stage = VK_SHADER_STAGE_FRAGMENT_BIT;
            stages[1].pName = "main";
            VkVertexInputBindingDescription binding{
                0, mesh ? 44u : 32u, mesh ? VK_VERTEX_INPUT_RATE_VERTEX : VK_VERTEX_INPUT_RATE_INSTANCE};
            VkVertexInputAttributeDescription attributes[] = {{0, 0, VK_FORMAT_R32G32B32_SFLOAT, 0},
                                                              {1, 0, VK_FORMAT_R32G32B32_SFLOAT, 12},
                                                              {2, 0, VK_FORMAT_R32_SFLOAT, 24},
                                                              {3, 0, VK_FORMAT_R32G32B32_SFLOAT, 28},
                                                              {4, 0, VK_FORMAT_R32_SFLOAT, 40}};
            if (!mesh) {
                attributes[0].format = attributes[1].format = VK_FORMAT_R32G32B32A32_SFLOAT;
                attributes[1].offset = 16;
            }
            VkPipelineVertexInputStateCreateInfo vertex{
                VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO};
            if (!filter) {
                vertex.vertexBindingDescriptionCount = 1;
                vertex.pVertexBindingDescriptions = &binding;
                vertex.vertexAttributeDescriptionCount = mesh ? 5 : 2;
                vertex.pVertexAttributeDescriptions = attributes;
            }
            VkPipelineInputAssemblyStateCreateInfo assembly{
                VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO};
            assembly.topology = fx ? VK_PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP : VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST;
            VkPipelineViewportStateCreateInfo viewport{VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO};
            viewport.viewportCount = viewport.scissorCount = 1;
            VkPipelineRasterizationStateCreateInfo raster{
                VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO};
            raster.lineWidth = 1;
            raster.cullMode = mesh ? VK_CULL_MODE_BACK_BIT : VK_CULL_MODE_NONE;
            raster.frontFace = VK_FRONT_FACE_COUNTER_CLOCKWISE;
            VkPipelineMultisampleStateCreateInfo samples{
                VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO};
            samples.rasterizationSamples = VK_SAMPLE_COUNT_1_BIT;
            VkPipelineDepthStencilStateCreateInfo ds{
                VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO};
            ds.depthTestEnable = test;
            ds.depthWriteEnable = mesh;
            ds.depthCompareOp = fx ? VK_COMPARE_OP_LESS_OR_EQUAL : VK_COMPARE_OP_LESS;
            VkPipelineColorBlendAttachmentState blend{};
            blend.colorWriteMask = 15;
            blend.blendEnable = !mesh && !filter;
            blend.srcColorBlendFactor = VK_BLEND_FACTOR_SRC_ALPHA;
            blend.srcAlphaBlendFactor = VK_BLEND_FACTOR_ONE;
            blend.dstColorBlendFactor = blend.dstAlphaBlendFactor = VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA;
            VkPipelineColorBlendStateCreateInfo color{VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO};
            color.attachmentCount = 1;
            color.pAttachments = &blend;
            VkDynamicState dynamic[] = {VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR,VK_DYNAMIC_STATE_STENCIL_REFERENCE};
            VkPipelineDynamicStateCreateInfo dyn{VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO};
            dyn.dynamicStateCount = 2;
#ifdef BE_LIVE2D
            if(clip>=0){
                dyn.dynamicStateCount=3;
                binding.stride=64;binding.inputRate=VK_VERTEX_INPUT_RATE_VERTEX;
                vertex.vertexAttributeDescriptionCount=4;
                for(uint32_t i=0;i<4;i++)attributes[i]={i,0,VK_FORMAT_R32G32B32A32_SFLOAT,i*16};
                ds.depthTestEnable=test&&clip!=1;
                ds.depthWriteEnable=false;
                ds.depthCompareOp=VK_COMPARE_OP_LESS_OR_EQUAL;
                ds.stencilTestEnable=clip!=0;
                ds.front.compareOp=clip==2?VK_COMPARE_OP_EQUAL:clip==3?VK_COMPARE_OP_NOT_EQUAL:VK_COMPARE_OP_ALWAYS;
                ds.front.compareMask=255;ds.front.writeMask=clip==1?255:0;
                ds.front.passOp=clip==1?VK_STENCIL_OP_REPLACE:VK_STENCIL_OP_KEEP;
                ds.back=ds.front;
                if(clip==1)blend.colorWriteMask=0;
                blend.srcColorBlendFactor=mode==2?VK_BLEND_FACTOR_DST_COLOR:VK_BLEND_FACTOR_ONE;
                if(mode==1)blend.dstColorBlendFactor=VK_BLEND_FACTOR_ONE;
                if(mode){blend.srcAlphaBlendFactor=VK_BLEND_FACTOR_ZERO;blend.dstAlphaBlendFactor=VK_BLEND_FACTOR_ONE;}
            }
#endif
            dyn.pDynamicStates = dynamic;
            VkGraphicsPipelineCreateInfo info{VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO};
            info.layout = layout;
            info.renderPass = filter ? postPass : scenePass;
            info.stageCount = 2;
            info.pStages = stages;
            info.pVertexInputState = &vertex;
            info.pInputAssemblyState = &assembly;
            info.pViewportState = &viewport;
            info.pRasterizationState = &raster;
            info.pMultisampleState = &samples;
            info.pDepthStencilState = &ds;
            info.pColorBlendState = &color;
            info.pDynamicState = &dyn;
            VK(vkCreateGraphicsPipelines(device, VK_NULL_HANDLE, 1, &info, nullptr, &output));
        } catch (...) {
            vkDestroyShaderModule(device, vert, nullptr);
            vkDestroyShaderModule(device, frag, nullptr);
            throw;
        }
        vkDestroyShaderModule(device, vert, nullptr);
        vkDestroyShaderModule(device, frag, nullptr);
        return output;
    }
    VkRenderPass resumeScene{}, resumePost{};
    VkRenderPass pass(bool filter, bool resume) {
        VkAttachmentDescription desc[2]{};
        for (int i = 0; i < 2; ++i) {
            auto &a = desc[i];
            a.format = i ? depth : format;
            a.samples = VK_SAMPLE_COUNT_1_BIT;
            a.loadOp = resume ? VK_ATTACHMENT_LOAD_OP_LOAD : VK_ATTACHMENT_LOAD_OP_CLEAR;
            a.storeOp = (!i || probe) ? VK_ATTACHMENT_STORE_OP_STORE : VK_ATTACHMENT_STORE_OP_DONT_CARE;
            a.stencilLoadOp = VK_ATTACHMENT_LOAD_OP_DONT_CARE;
#ifdef BE_LIVE2D
            if(i)a.stencilLoadOp=VK_ATTACHMENT_LOAD_OP_CLEAR;
#endif
            a.stencilStoreOp = VK_ATTACHMENT_STORE_OP_DONT_CARE;
            a.finalLayout =
                i ? VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL : VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL;
            a.initialLayout = resume ? a.finalLayout : VK_IMAGE_LAYOUT_UNDEFINED;
        }
        VkAttachmentReference color{0, desc[0].finalLayout}, z{1, desc[1].finalLayout};
        VkSubpassDescription sub{};
        sub.pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS;
        sub.colorAttachmentCount = 1;
        sub.pColorAttachments = &color;
        if (!filter)
            sub.pDepthStencilAttachment = &z;
        VkSubpassDependency dep{};
        dep.srcSubpass = VK_SUBPASS_EXTERNAL;
        dep.dstSubpass = 0;
        dep.srcStageMask = dep.dstStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT |
                                              VK_PIPELINE_STAGE_EARLY_FRAGMENT_TESTS_BIT |
                                              VK_PIPELINE_STAGE_LATE_FRAGMENT_TESTS_BIT;
        dep.srcAccessMask = VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT | VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
        dep.dstAccessMask = dep.srcAccessMask | VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_READ_BIT |
                            VK_ACCESS_COLOR_ATTACHMENT_READ_BIT;
        VkRenderPassCreateInfo info{VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO};
        info.attachmentCount = filter ? 1 : 2;
        info.pAttachments = desc;
        info.subpassCount = 1;
        info.pSubpasses = &sub;
        info.dependencyCount = 1;
        info.pDependencies = &dep;
        VkRenderPass p;
        VK(vkCreateRenderPass(device, &info, nullptr, &p));
        return p;
    }
    VkFramebuffer framebuffer(Target &t, bool filter) {
        VkImageView attachments[] = {post && !filter ? t.color.view : t.output.view, t.depth.view};
        VkFramebufferCreateInfo info{VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO};
        info.renderPass = filter ? postPass : scenePass;
        info.attachmentCount = filter ? 1 : 2;
        info.pAttachments = attachments;
        info.width = extent.width;
        info.height = extent.height;
        info.layers = 1;
        VkFramebuffer fb;
        VK(vkCreateFramebuffer(device, &info, nullptr, &fb));
        return fb;
    }
    void resetTargets() {
        for (auto &t : targets) {
            vkDestroyFramebuffer(device, t.scene, nullptr);
            vkDestroyFramebuffer(device, t.post, nullptr);
            vkDestroySemaphore(device, t.done, nullptr);
            drop(t.output);
            drop(t.color);
            drop(t.depth);
        }
        targets.clear();
        vkDestroySwapchainKHR(device, chain, nullptr);
        chain = {};
    }
    void clearPipelines() {
#ifdef BE_LIVE2D
        clearLivePipelines();
#endif
        for (auto p : {scenePipe, worldFx, canvasFx, postPipe})
            vkDestroyPipeline(device, p, nullptr);
        scenePipe = worldFx = canvasFx = postPipe = {};
        for (auto p : {scenePass, postPass, resumeScene, resumePost})
            vkDestroyRenderPass(device, p, nullptr);
        scenePass = postPass = resumeScene = resumePost = {};
    }
    void preparePipelines(VkFormat chosen) {
        if (format == chosen)
            return;
        clearPipelines();
        format = chosen;
        scenePass = pass(false, false);
        if (probe)
            resumeScene = pass(false, true);
        scenePipe = pipeline(sprites ? "sprite" : "player", !sprites, false, !sprites, false);
        if (particles) {
            worldFx = pipeline("particle", false, true, true, false);
            canvasFx = pipeline("particle", false, true, false, false);
        }
        if (post) {
            postPass = pass(true, false);
            if (probe)
                resumePost = pass(true, true);
            postPipe = pipeline("post", false, false, false, true);
        }
    }
    static VkExtent2D drawableExtent(const VkSurfaceCapabilitiesKHR &caps, uint32_t w, uint32_t h) {
        if (!w || !h) return {};
        if (caps.currentExtent.width != UINT32_MAX) return caps.currentExtent;
        return {std::clamp(w, caps.minImageExtent.width, caps.maxImageExtent.width),
                std::clamp(h, caps.minImageExtent.height, caps.maxImageExtent.height)};
    }
    bool resize(uint32_t w, uint32_t h) {
        VkSurfaceCapabilitiesKHR caps;
        VK(vkGetPhysicalDeviceSurfaceCapabilitiesKHR(gpu, surface, &caps));
        auto size = drawableExtent(caps,w,h);
        if (!size.width || !size.height) return false;
        uint32_t n = 0;
        VK(vkGetPhysicalDeviceSurfaceFormatsKHR(gpu, surface, &n, nullptr));
        std::vector<VkSurfaceFormatKHR> formats(n);
        VK(vkGetPhysicalDeviceSurfaceFormatsKHR(gpu, surface, &n, formats.data()));
        VkFormat chosen = VK_FORMAT_UNDEFINED;
        for (auto f : formats)
            if (f.colorSpace == VK_COLOR_SPACE_SRGB_NONLINEAR_KHR) {
                if (f.format == VK_FORMAT_R8G8B8A8_UNORM || f.format == VK_FORMAT_UNDEFINED) {
                    chosen = VK_FORMAT_R8G8B8A8_UNORM;
                    break;
                }
                if (f.format == VK_FORMAT_B8G8R8A8_UNORM)
                    chosen = f.format;
            }
        require(chosen != VK_FORMAT_UNDEFINED, "Expected RGBA8/BGRA8 Vulkan surface");
        VK(vkDeviceWaitIdle(device));
        resetTargets();
        extent = size;
        preparePipelines(chosen);
        VkSwapchainCreateInfoKHR info{VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR};
        info.surface = surface;
        info.minImageCount = std::max(3u, caps.minImageCount);
        if (caps.maxImageCount)
            info.minImageCount = std::min(info.minImageCount, caps.maxImageCount);
        info.imageFormat = format;
        info.imageColorSpace = VK_COLOR_SPACE_SRGB_NONLINEAR_KHR;
        info.imageExtent = extent;
        info.imageArrayLayers = 1;
        info.imageUsage = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | (probe ? VK_IMAGE_USAGE_TRANSFER_SRC_BIT : 0);
        require((caps.supportedUsageFlags & info.imageUsage) == info.imageUsage,
                "Unsupported Vulkan surface usage for readback");
        info.preTransform = (caps.supportedTransforms & VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR)
                                ? VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR
                                : caps.currentTransform;
        info.compositeAlpha = (caps.supportedCompositeAlpha & VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR)
                                  ? VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR
                                  : VK_COMPOSITE_ALPHA_INHERIT_BIT_KHR;
        info.presentMode = VK_PRESENT_MODE_FIFO_KHR;
        info.clipped = !probe;
        VK(vkCreateSwapchainKHR(device, &info, nullptr, &chain));
        VK(vkGetSwapchainImagesKHR(device, chain, &n, nullptr));
        std::vector<VkImage> images(n);
        VK(vkGetSwapchainImagesKHR(device, chain, &n, images.data()));
        targets.resize(n);
        for (uint32_t i = 0; i < n; ++i) {
            auto &t = targets[i];
            t.output.image = images[i];
            view(t.output, format, VK_IMAGE_ASPECT_COLOR_BIT, 1, false);
            create(t.depth, depth, extent, VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT);
            if (post)
                create(t.color, format, extent,
                       VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_SAMPLED_BIT |
                           (probe ? VK_IMAGE_USAGE_TRANSFER_SRC_BIT : 0));
            t.scene = framebuffer(t, false);
            if (post)
                t.post = framebuffer(t, true);
            VkSemaphoreCreateInfo sem{VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO};
            VK(vkCreateSemaphore(device, &sem, nullptr, &t.done));
        }
        dirty = false;
        requested = {w,h};
        return true;
    }
    uint64_t drawableSize(uint32_t w, uint32_t h) {
        if ((dirty || w != requested.width || h != requested.height) && !resize(w,h)) return 0;
        return (uint64_t(extent.width) << 32) | extent.height;
    }
    void bind(VkDescriptorSet set, VkImageView view, VkSampler sampler) {
        VkDescriptorBufferInfo uniform{slot().uniform.buffer, 0, sizeof(Uniforms)};
        VkDescriptorImageInfo texture{sampler, view, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL};
        VkWriteDescriptorSet writes[2] = {{VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET},
                                          {VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET}};
        for (int i = 0; i < 2; ++i) {
            writes[i].dstSet = set;
            writes[i].dstBinding = i;
            writes[i].descriptorCount = 1;
        }
        writes[0].descriptorType = VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER;
        writes[0].pBufferInfo = &uniform;
        writes[1].descriptorType = VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER;
        writes[1].pImageInfo = &texture;
        vkUpdateDescriptorSets(device, 2, writes, 0, nullptr);
        vkCmdBindDescriptorSets(slot().cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, layout, 0, 1, &set, 0, nullptr);
    }
    void beginPass(bool resume) {
        VkClearValue clear[2]{};
        clear[0].color = {{21.f / 255, 33.f / 255, 56.f / 255, 1.f}};
        clear[1].depthStencil = {1, 0};
        VkRenderPassBeginInfo info{VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO};
        info.renderPass = filtered ? (resume ? resumePost : postPass) : (resume ? resumeScene : scenePass);
        info.framebuffer = filtered ? target().post : target().scene;
        info.renderArea.extent = extent;
        info.clearValueCount = filtered ? 1 : 2;
        info.pClearValues = clear;
        auto cmd = slot().cmd;
        vkCmdBeginRenderPass(cmd, &info, VK_SUBPASS_CONTENTS_INLINE);
        VkViewport viewport{0, 0, float(extent.width), float(extent.height), 0, 1};
        vkCmdSetViewport(cmd, 0, 1, &viewport);
        vkCmdSetScissor(cmd, 0, 1, &info.renderArea);
    }
    void draw(VkPipeline pipe, Buffer &src, uint32_t vertices, uint32_t count) {
        VkDeviceSize zero = 0;
        auto cmd = slot().cmd;
        vkCmdBindPipeline(cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, pipe);
        vkCmdBindVertexBuffers(cmd, 0, 1, &src.buffer, &zero);
        vkCmdDraw(cmd, vertices, count, 0, 0);
    }
    bool begin(uint32_t w, uint32_t h, int mesh, int texture, Uniforms &data, const void *instances,
               uint32_t count, const float *camera = nullptr) {
        require(!active && w && h, "Invalid Vulkan frame");
        if ((dirty || w != extent.width || h != extent.height) && !resize(w, h))
            return false;
        auto &s = slot();
        VK(vkWaitForFences(device, 1, &s.fence, VK_TRUE, UINT64_MAX));
        recycle(s);
        auto r = vkAcquireNextImageKHR(device, chain, 100000000, s.acquired, VK_NULL_HANDLE, &image);
        if (r == VK_ERROR_OUT_OF_DATE_KHR) {
            dirty = true;
            return false;
        }
        if (r == VK_TIMEOUT || r == VK_NOT_READY)
            return false;
        if (r == VK_SUBOPTIMAL_KHR)
            dirty = true;
        else
            VK(r);
        active = acquired = true;
        filtered = false;
        start(s.cmd);
        upload(textures.at(texture));
#ifdef BE_LIVE2D
        uploadLive();
#endif
        beginPass(false);
        bind(s.scene, textures.at(texture).view, linear);
        if (sprites) {
            require(count <= 1024 && (!count || instances), "Invalid sprite batch");
            if (count) {
                memcpy(s.sprites.map, instances, count * 32);
#ifndef BE_LIVE2D
                draw(scenePipe, s.sprites, 6, count);
#endif
            }
        } else {
            auto &m = meshes.at(mesh);
            memcpy(data.constants, m.constants, sizeof(m.constants));
            if (camera) {
                memcpy(data.constants, camera, 16 * sizeof(float));
                data.poses[0] = 0; // The authored view replaces the gameplay view yaw.
            }
            size_t offset = 0;
            for (auto &page : m.pages) {
                auto &vb = page.vertices;
                size_t bytes = page.bounds.count * 44;
                if (bePageVisible(page.bounds, data.constants, data.poses, data.frame[1], data.options[1],
                                  data.frame[2], data.options[0])) {
                    if (!vb.buffer) {
                        buffer(vb, bytes, VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
                        memcpy(vb.map, m.source.data() + offset, bytes);
                    }
                    page.cold = 0;
                    draw(scenePipe, vb, page.bounds.count, 1);
                } else if (vb.buffer && ++page.cold >= BE_PAGE_GRACE) {
                    s.retiredBuffers.push_back(vb);
                    vb = {};
                }
                offset += bytes / 4;
            }
        }
        memcpy(s.uniform.map, &data, sizeof(data));
#ifdef BE_LIVE2D
        liveDraw(sprites?count:0,data);
#endif
        return true;
    }
    void emit(const void *src, uint32_t count, bool canvas) {
        require(active && particles && !filtered && count <= 4096 && (!count || src),
                "Invalid Vulkan particles");
        if (!count)
            return;
        memcpy(slot().particles.map, src, count * 32);
        draw(canvas ? canvasFx : worldFx, slot().particles, 4, count);
    }
    void filter(const int32_t *words = nullptr) {
        require(active && post && !filtered, "Unexpected Vulkan post pass");
        auto cmd = slot().cmd;
        vkCmdEndRenderPass(cmd);
        transition(cmd, target().color.image, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
                   VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT,
                   VK_ACCESS_SHADER_READ_BIT, VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT,
                   VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT);
        filtered = true;
        beginPass(false);
        bind(slot().post, target().color.view, nearest);
        vkCmdBindPipeline(cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, postPipe);
        if (words) vkCmdPushConstants(cmd, layout, VK_SHADER_STAGE_FRAGMENT_BIT, 0, 11 * sizeof(int32_t), words);
        vkCmdDraw(cmd, 3, 1, 0, 0);
    }
    void submit(bool final) {
        auto &s = slot();
        VK(vkEndCommandBuffer(s.cmd));
        VkPipelineStageFlags stage = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
        VkSubmitInfo info{VK_STRUCTURE_TYPE_SUBMIT_INFO};
        if (acquired) {
            info.waitSemaphoreCount = 1;
            info.pWaitSemaphores = &s.acquired;
            info.pWaitDstStageMask = &stage;
        }
        info.commandBufferCount = 1;
        info.pCommandBuffers = &s.cmd;
        if (final) {
            info.signalSemaphoreCount = 1;
            info.pSignalSemaphores = &target().done;
        }
        VK(vkResetFences(device, 1, &s.fence));
        VK(vkQueueSubmit(queue, 1, &info, s.fence));
        acquired = false;
    }
    // Synchronous readback is restricted to explicit probes. Restart a compatible
    // LOAD pass so a particle comparison can keep both scene depth and color.
    void read(uint32_t x, uint32_t y, uint32_t w, uint32_t h, uint8_t *out) {
        require(active && probe && w && h && x <= extent.width && y <= extent.height && w <= extent.width - x &&
                    h <= extent.height - y,
                "Invalid Vulkan probe");
        size_t bytes = size_t(w) * h * 4;
        if (capacity < bytes) {
            drop(readback);
            buffer(readback, bytes, VK_BUFFER_USAGE_TRANSFER_DST_BIT);
            capacity = bytes;
        }
        auto &s = slot();
        vkCmdEndRenderPass(s.cmd);
        VkImage im = (post && !filtered ? target().color : target().output).image;
        transition(s.cmd, im, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
                   VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT, VK_ACCESS_TRANSFER_READ_BIT,
                   VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT);
        VkBufferImageCopy region{};
        region.imageOffset = {int32_t(x), int32_t(extent.height - y - h), 0};
        region.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1};
        region.imageExtent = {w, h, 1};
        vkCmdCopyImageToBuffer(s.cmd, im, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, readback.buffer, 1, &region);
        transition(s.cmd, im, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
                   VK_ACCESS_TRANSFER_READ_BIT,
                   VK_ACCESS_COLOR_ATTACHMENT_READ_BIT | VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT,
                   VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT);
        VkMemoryBarrier visible{VK_STRUCTURE_TYPE_MEMORY_BARRIER};
        visible.srcAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT;
        visible.dstAccessMask = VK_ACCESS_HOST_READ_BIT;
        vkCmdPipelineBarrier(s.cmd, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_HOST_BIT, 0, 1, &visible,
                             0, nullptr, 0, nullptr);
        submit(false);
        VK(vkWaitForFences(device, 1, &s.fence, VK_TRUE, UINT64_MAX));
        for (uint32_t row = 0; row < h; ++row) {
            auto *dst = out + size_t(row) * w * 4;
            memcpy(dst, static_cast<uint8_t *>(readback.map) + size_t(h - 1 - row) * w * 4, w * 4);
            if (format == VK_FORMAT_B8G8R8A8_UNORM)
                for (uint32_t j = 0; j < w; ++j)
                    std::swap(dst[4 * j], dst[4 * j + 2]);
        }
        start(s.cmd);
        beginPass(true);
    }
    void end() {
        require(active && filtered == post, "Incomplete Vulkan frame");
        auto cmd = slot().cmd;
        vkCmdEndRenderPass(cmd);
        transition(cmd, target().output.image, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
                   VK_IMAGE_LAYOUT_PRESENT_SRC_KHR, VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT, 0,
                   VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT, VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT);
        submit(true);
        VkPresentInfoKHR info{VK_STRUCTURE_TYPE_PRESENT_INFO_KHR};
        info.waitSemaphoreCount = 1;
        info.pWaitSemaphores = &target().done;
        info.swapchainCount = 1;
        info.pSwapchains = &chain;
        info.pImageIndices = &image;
        auto r = vkQueuePresentKHR(queue, &info);
        if (r == VK_ERROR_OUT_OF_DATE_KHR || r == VK_SUBOPTIMAL_KHR)
            dirty = true;
        else
            VK(r);
        index ^= 1;
        active = false;
    }
    ~Renderer() {
        if (device) {
            vkDeviceWaitIdle(device);
            resetTargets();
            clearPipelines();
#ifdef BE_LIVE2D
            closeLive();
#endif
            vkDestroyCommandPool(device, pool, nullptr);
            vkDestroyDescriptorPool(device, descriptors, nullptr);
            for (auto &s : slots) {
                vkDestroyFence(device, s.fence, nullptr);
                vkDestroySemaphore(device, s.acquired, nullptr);
                recycle(s);
                drop(s.uniform);
                drop(s.sprites);
                drop(s.particles);
            }
            for (auto &m : meshes)
                for (auto &page : m.second.pages) drop(page.vertices);
            for (auto &i : textures)
                drop(i.second);
            drop(readback);
            vkDestroySampler(device, linear, nullptr);
            vkDestroySampler(device, nearest, nullptr);
            vkDestroyPipelineLayout(device, layout, nullptr);
            vkDestroyDescriptorSetLayout(device, bindings, nullptr);
            vkDestroyDevice(device, nullptr);
        }
        if (surface)
            vkDestroySurfaceKHR(instance, surface, nullptr);
        if (instance)
            vkDestroyInstance(instance, nullptr);
        if (window)
            ANativeWindow_release(window);
    }
};
Renderer &context(jlong id) {
    require(id != 0, "Vulkan context closed");
    return *reinterpret_cast<Renderer *>(id);
}
void *direct(JNIEnv *env, jobject data, uint64_t size) {
    if (!size)
        return nullptr;
    require(data && env->GetDirectBufferCapacity(data) >= 0 &&
                uint64_t(env->GetDirectBufferCapacity(data)) >= size,
            "Short Vulkan direct buffer");
    auto p = env->GetDirectBufferAddress(data);
    require(p, "Missing Vulkan buffer");
    return p;
}
void error(JNIEnv *env, const char *message) {
    if (!env->ExceptionCheck())
        env->ThrowNew(env->FindClass("java/lang/IllegalStateException"), message);
}
} // namespace
#define JNIENTRY(type, fn) extern "C" JNIEXPORT type JNICALL Java_com_blackengine_player_Vulkan_##fn
#define FAIL(value)                                                                                            \
    catch (const std::exception &e) {                                                                          \
        error(env, e.what());                                                                                  \
        return value;                                                                                          \
    }
JNIENTRY(jlong, open)(JNIEnv *env, jclass, jobject surface, jobject assets, jboolean sprites,
                      jboolean particles, jboolean post, jboolean probe) try {
    auto r = std::make_unique<Renderer>();
    r->window = ANativeWindow_fromSurface(env, surface);
    r->assets = AAssetManager_fromJava(env, assets);
    require(r->window && r->assets, "Missing Vulkan surface or assets");
    r->sprites = sprites;
    r->particles = particles;
    r->post = post;
    r->probe = probe;
    r->init();
#ifdef BE_LIVE2D
    r->openLive();
#endif
    return reinterpret_cast<jlong>(r.release());
}
FAIL(0)
JNIENTRY(void, close)(JNIEnv *, jclass, jlong id) { delete reinterpret_cast<Renderer *>(id); }
JNIENTRY(jstring, name)(JNIEnv *env, jclass, jlong id) try {
    return env->NewStringUTF(context(id).properties.deviceName);
}
FAIL(nullptr)
JNIENTRY(jint, mesh)(JNIEnv *env, jclass, jlong id, jfloatArray data, jint start) try {
    auto &r = context(id);
    int n = env->GetArrayLength(data);
    require(!r.active && start >= 20 && start < n && (n - start) % 33 == 0, "Invalid Vulkan triangle array");
    Mesh m{};
    require((n-start)/33 <= 1048576, "Vulkan mesh limit");
    m.source.resize(n-start);
    env->GetFloatArrayRegion(data, 0, 20, m.constants);
    env->GetFloatArrayRegion(data, start, n-start, m.source.data());
    require(!env->ExceptionCheck(), "Vulkan geometry transfer failed");
    m.index();
    r.meshes.emplace(r.next, std::move(m));
    return r.next++;
}
FAIL(0)
JNIENTRY(jint, texture)(JNIEnv *env, jclass, jlong id, jint w, jint h, jint layers, jbyteArray data,
                        jint offset) try {
    auto &r = context(id);
    require(!r.active && w > 0 && h > 0 && layers > 0 && offset >= 0 && w <= 32768 && h <= 32768 &&
                layers <= 2048,
            "Invalid texture dimensions");
    bool astc=false;
    if(offset==12 && env->GetArrayLength(data)>=12) {
        jbyte tag[4];
        env->GetByteArrayRegion(data,0,4,tag);
        require(!env->ExceptionCheck(), "Vulkan texture header unavailable");
        astc=tag[0]=='B' && tag[1]=='T' && tag[2]=='A' && tag[3]=='4';
    }
    require(!astc || r.astcAvailable,"GPU lacks ASTC 4x4 support. Set Android texture format to rgba8.");
    int64_t bytes = astc ? int64_t((w+3)/4)*((h+3)/4)*layers*16 : int64_t(w)*h*layers*4;
    require(bytes + offset <= env->GetArrayLength(data), "Short texture array");
    Image dst{};
    Buffer staging{};
    try {
        r.buffer(staging, bytes, VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        env->GetByteArrayRegion(data, offset, bytes, static_cast<jbyte *>(staging.map));
        require(!env->ExceptionCheck(), "Vulkan texture transfer failed");
        r.create(dst, astc ? VK_FORMAT_ASTC_4x4_UNORM_BLOCK : VK_FORMAT_R8G8B8A8_UNORM, {uint32_t(w), uint32_t(h)},
                 VK_IMAGE_USAGE_TRANSFER_DST_BIT | VK_IMAGE_USAGE_SAMPLED_BIT, layers, true);
        dst.staging = staging;
        staging = {};
        dst.w = w;
        dst.h = h;
        dst.layers = layers;
        r.textures.emplace(r.next, dst);
        return r.next++;
    } catch (...) {
        r.drop(staging);
        r.drop(dst);
        throw;
    }
}
FAIL(0)
JNIENTRY(void, release)(JNIEnv *env, jclass, jlong id, jint key) try {
    auto &r = context(id);
    require(!r.active, "Resource release inside Vulkan frame");
    // The most recent submission on this queue covers all earlier draws.
    auto &last = r.slots[r.index ^ 1];
    if (auto it = r.meshes.find(key); it != r.meshes.end()) {
        for (auto &page : it->second.pages)
            if (page.vertices.buffer) last.retiredBuffers.push_back(page.vertices);
        r.meshes.erase(it);
    }
    if (auto it = r.textures.find(key); it != r.textures.end()) {
        last.retiredImages.push_back(it->second);
        r.textures.erase(it);
    }
}
FAIL()
JNIENTRY(jlong, drawableSize)(JNIEnv *env, jclass, jlong id, jint w, jint h) try {
    if(w<=0 || h<=0)return 0;
    return static_cast<jlong>(context(id).drawableSize(w,h));
}
FAIL(0)
JNIENTRY(jboolean, begin)(JNIEnv *env, jclass, jlong id, jint w, jint h, jint mesh, jint texture,
                          jfloatArray poses, jfloat ambient, jfloat ratio, jfloat angle, jfloat tint,
                          jfloat lift, jfloat fit, jint indirect, jobject sprites, jint count, jfloatArray camera) try {
    auto &r = context(id);
    require(w > 0 && h > 0 && count >= 0 && count <= 1024 && poses && env->GetArrayLength(poses) >= 68,
            "Invalid Vulkan frame packet");
    Uniforms u{{}, {ambient, ratio, angle, tint}, {}, {lift, fit, float(w), float(h)}, {float(indirect)}};
    env->GetFloatArrayRegion(poses, 0, 68, u.poses);
    float authored[16];
    if (camera) {
        require(!r.sprites && env->GetArrayLength(camera) == 16, "Invalid Vulkan cinematic view");
        env->GetFloatArrayRegion(camera, 0, 16, authored);
        for (float value : authored) require(std::isfinite(value), "Invalid Vulkan camera matrix");
    }
    require(!env->ExceptionCheck(), "Vulkan frame transfer failed");
    return r.begin(w, h, mesh, texture, u, direct(env, sprites, count * 32), count, camera ? authored : nullptr);
}
FAIL(false)
JNIENTRY(void, particles)(JNIEnv *env, jclass, jlong id, jobject data, jint count, jboolean canvas) try {
    require(count >= 0 && count <= 4096, "Particle limit exceeded");
    context(id).emit(direct(env, data, count * 32), count, canvas);
}
FAIL()
JNIENTRY(void, post)(JNIEnv *env, jclass, jlong id) try { context(id).filter(); }
FAIL()
JNIENTRY(void, postPresentation)(JNIEnv *env, jclass, jlong id, jintArray values) try {
    require(values && env->GetArrayLength(values) == 11, "Invalid Vulkan post packet");
    jint words[11];
    env->GetIntArrayRegion(values, 0, 11, words);
    const jint low[] = {-128,0,0,0,0,0,0,0,0,0,0};
    const jint high[] = {128,512,256,256,256,255,256,1,1,16777215,256};
    for (size_t i = 0; i < 11; ++i) require(words[i] >= low[i] && words[i] <= high[i], "Invalid Vulkan post values");
    require(!env->ExceptionCheck(), "Vulkan post transfer failed");
    context(id).filter(words);
}
FAIL()
JNIENTRY(void, read)(JNIEnv *env, jclass, jlong id, jint x, jint y, jint w, jint h, jobject out) try {
    require(w > 0 && h > 0, "Invalid Vulkan readback size");
    context(id).read(x, y, w, h, static_cast<uint8_t *>(direct(env, out, uint64_t(w) * h * 4)));
}
FAIL()
JNIENTRY(void, end)(JNIEnv *env, jclass, jlong id) try { context(id).end(); }
FAIL()
#ifdef BE_LIVE2D
extern "C" JNIEXPORT void JNICALL
Java_com_blackengine_player_Live2DView_submit(JNIEnv *env,jclass,jlong id,jobject packet,jint n) try {
    auto &r=context(id);
    require(n>=0 && n<=32768,"Invalid Live2D frame length");
    r.livePacket.resize(n);
    if(n)memcpy(r.livePacket.data(),direct(env,packet,n*sizeof(float)),n*sizeof(float));
}
FAIL()
#endif
