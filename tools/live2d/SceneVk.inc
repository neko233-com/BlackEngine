// Included inside Renderer only for a game with an explicit Live2D binding.
    BEStage *live{};
    std::vector<Image> atlases;
    std::vector<VkDescriptorSet> atlasSets[2];
    std::vector<float> livePacket;
    Buffer liveBuffer[2]{};
    int liveCapacity[2]{};
    VkPipeline livePipes[2][4][3]{};
    void openLive(){
        std::unique_ptr<AAsset,decltype(&AAsset_close)> file(
            AAssetManager_open(assets,"live2d.belive",AASSET_MODE_BUFFER),AAsset_close);
        require(bool(file),"Missing Live2D scene");
        live=be_stage_open((const uint8_t*)AAsset_getBuffer(file.get()),AAsset_getLength64(file.get()));
        require(live,"Invalid Live2D scene");
        int n=be_sheet_count(live);
        atlases.resize(n);
        for(int i=0;i<n;i++){
            Image &t=atlases[i];int w=0,h=0;
            auto data=be_sheet(live,i,&w,&h);
            require(data,"Invalid Live2D sheet");
            t.w=w;t.h=h;t.layers=1;
            buffer(t.staging,w*h*4,VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
            memcpy(t.staging.map,data,w*h*4);
            create(t,VK_FORMAT_R8G8B8A8_UNORM,{t.w,t.h},VK_IMAGE_USAGE_TRANSFER_DST_BIT|VK_IMAGE_USAGE_SAMPLED_BIT);
        }
        for(auto &sets:atlasSets){
            sets.resize(n);
            std::vector<VkDescriptorSetLayout> layouts(n,bindings);
            VkDescriptorSetAllocateInfo ai{VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO};
            ai.descriptorPool=descriptors;ai.descriptorSetCount=n;ai.pSetLayouts=layouts.data();
            VK(vkAllocateDescriptorSets(device,&ai,sets.data()));
        }
    }
    void clearLivePipelines(){
        for(auto &modes:livePipes)for(auto &row:modes)for(auto &pipe:row){
            vkDestroyPipeline(device,pipe,nullptr);pipe={};
        }
    }
    void closeLive(){
        for(auto &i:atlases)drop(i);
        for(auto &b:liveBuffer)drop(b);
        be_stage_close(live);live=nullptr;
    }
    void uploadLive(){
        for(auto &t:atlases)if(t.staging.buffer){
            // Every transfer must live through this frame's fence.
            if(slot().staging.buffer){slot().retiredBuffers.push_back(slot().staging);slot().staging={};}
            upload(t);
        }
    }
    void liveDraw(uint32_t count,const Uniforms &u){
        auto &s=slot();unsigned first=0;
        auto spritesUntil=[&](unsigned end){
            end=std::min(end,count);
            if(end<=first)return;
            vkCmdBindDescriptorSets(s.cmd,VK_PIPELINE_BIND_POINT_GRAPHICS,layout,0,1,&s.scene,0,nullptr);
            VkDeviceSize offset=first*32;
            vkCmdBindPipeline(s.cmd,VK_PIPELINE_BIND_POINT_GRAPHICS,scenePipe);
            vkCmdBindVertexBuffers(s.cmd,0,1,&s.sprites.buffer,&offset);
            vkCmdDraw(s.cmd,6,end-first,0,0);first=end;
        };
        int n=livePacket.empty()?0:be_prepare(live,extent.width,extent.height,livePacket.data(),livePacket.size(),sprites,u.constants,u.poses[0]);
        require(n>=0,"Invalid Live2D scene packet or draw budget exceeded");
        if(!n){spritesUntil(count);return;}
        int bytes=be_vertex_bytes(live);
        auto &vb=liveBuffer[index];
        if(bytes>liveCapacity[index]){
            drop(vb);liveCapacity[index]=std::max(1048576,bytes+bytes/2);
            buffer(vb,liveCapacity[index],VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
        }
        memcpy(vb.map,be_vertices(live),bytes);
        auto *rows=be_draws(live);
        bool used[256]={};
        for(int i=0;i<n;i++){
            auto &d=rows[i];
            spritesUntil(d.cut);
            int mode=d.clip==1?0:d.blend;
            require(mode>=0&&mode<3,"Invalid Live2D blending mode");
            auto &pipe=livePipes[d.world][d.clip][mode];
            if(!pipe)pipe=pipeline("live2d",false,false,d.world,false,d.clip,mode);
            auto &set=atlasSets[index][d.sheet];
            if(!used[d.sheet]){bind(set,atlases[d.sheet].view,linear);used[d.sheet]=true;}
            else vkCmdBindDescriptorSets(s.cmd,VK_PIPELINE_BIND_POINT_GRAPHICS,layout,0,1,&set,0,nullptr);
            vkCmdBindPipeline(s.cmd,VK_PIPELINE_BIND_POINT_GRAPHICS,pipe);
            vkCmdSetStencilReference(s.cmd,VK_STENCIL_FACE_FRONT_AND_BACK,d.reference);
            VkDeviceSize zero=0;
            vkCmdBindVertexBuffers(s.cmd,0,1,&vb.buffer,&zero);
            vkCmdDraw(s.cmd,d.count,1,d.first,0);
        }
        spritesUntil(count);
        vkCmdBindDescriptorSets(s.cmd,VK_PIPELINE_BIND_POINT_GRAPHICS,layout,0,1,&s.scene,0,nullptr);
    }
