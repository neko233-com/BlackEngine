import Foundation
import Metal

// A single producer, a single consumer and three reusable snapshots. All VM
// calls still execute through the game's owner thread. The semaphore publishes
// the completed snapshot before the renderer can read any of its arrays.
private final class LiveSnapshot: @unchecked Sendable {
    var poses=[Float](repeating:0,count:68)
    var values=[Float](repeating:0,count:32768)
    var sprites=[Float](repeating:0,count:8192)
    var labels=[Float](repeating:0,count:10240)
    var count:Int32=0,items:Int32=0,texts:Int32=0,ticks:Int32=0
    let done=DispatchSemaphore(value:0)
    func sample(_ token:UInt,_ input:InputBatch,_ w:Int32,_ h:Int32){
        defer {done.signal()}
        guard let game=UnsafeMutableRawPointer(bitPattern:token) else {count = -1;return}
        ticks=input.ticks
        let ok=input.submit { steps,mask in BEGameFrame(game,steps,mask,&poses)==1 }
        if !ok {count = -1;return}
        count=beGameLive2D(game,nil,0,&values)
        if w>0 {
            items=BEGameSprites(game,w,h,&sprites)
            texts=BEGameTexts(game,w,h,&labels,10240)
            if items<=0 || items>1024 || texts<0 || texts>1024 {count = -1}
        }
    }
}

// Part of the existing Metal render pass. GPU buffers rotate with BE's
// command slots, never written while a previous frame is using them.
@MainActor
final class Live2DView {
    private let gpu: MTLDevice
    private var scene: OpaquePointer?
    private var setup: Data?
    private var packet = [Float](repeating: 0, count: 32768)
    private var length: Int32 = 0
    private(set) var indirect: Float?
    private var start:UInt64=0,frames:UInt64=0
    func presented(_ now:UInt64){
        if start==0 {start=now}
        frames+=1
        if frames==121 || frames==601 {
            NSLog("Live2D Metal frames=%llu avgFrameUs=%llu",frames-1,(now-start)/(frames-1)/1000)
        }
    }
    private var images = [MTLTexture]()
    private var buffers: [MTLBuffer?]
    private var passes = [MTLRenderPipelineState]()
    private var depth = [MTLDepthStencilState]()
    private let worker=DispatchQueue(label:"BE.Live2D.frames",qos:.userInteractive)
    private var previous=LiveSnapshot(),current=LiveSnapshot(),next=LiveSnapshot()
    private var pending=false
    private var received:UInt64=0
    private var fraction:Float=1
    private var tickCount:UInt64=0

    func drain(){
        if pending {next.done.wait();pending=false}
        received=0
    }
    func pump(_ game:UnsafeMutableRawPointer,_ now:UInt64,_ carry:inout UInt64,_ uniforms:inout [Float],
              _ w:Int32,_ h:Int32,_ sampleInput:(Int32)->InputBatch)->Bool {
        if pending && next.done.wait(timeout:.now()) == .success {
            pending=false
            guard next.count>=2 && next.count<=32768 else {return false}
            let old=previous;previous=current;current=next;next=old
            if received==0 {previous.count=0}
            received=now;tickCount+=UInt64(current.ticks)
        }
        if !pending && carry>=1_000_000_000 {
            let ticks=Int32(min(8,carry/1_000_000_000))
            carry%=1_000_000_000
            let token=UInt(bitPattern:game),batch=sampleInput(ticks),output=next
            pending=true
            worker.async {output.sample(token,batch,w,h)}
        }
        guard received>0 else {return true}
        let dt=Float(now-received)*0.00000006
        fraction=previous.count==current.count ? min(1,(dt+0.75)/Float(max(1,current.ticks))) : 1
        let n=Int(current.count)
        for i in 0..<n {packet[i]=current.values[i]}
        length=current.count
        if packet[0] == -10 {length-=1;indirect=packet[Int(length)]}
        if fraction<1 {
            if packet[0] == -10 {
                var p=2
                while p+16<=n {
                    guard current.values[p+15].isFinite,current.values[p+15]>=6,current.values[p+15]<=8192 else {return false}
                    let size=Int(current.values[p+15])
                    if p+16+size>n || previous.values[p+15] != current.values[p+15] {break}
                    if current.values[p]==previous.values[p] && current.values[p+1]==previous.values[p+1] {
                        blend(p+6,p+15);blend(p+17,p+16+size)
                    }
                    p+=16+size
                }
            }else{blend(1,n)}
        }
        for i in 0..<68 {
            let x=previous.poses[i],y=current.poses[i]
            uniforms[28+i]=(w==0 && (i==0 || i>=4) && abs(x-y)<1) ? x+(y-x)*fraction : y
        }
        return true
    }
    private func blend(_ start:Int,_ end:Int){
        for i in start..<end {let x=previous.values[i];packet[i]=x+(packet[i]-x)*fraction}
    }
    func copySprites(_ out:UnsafeMutablePointer<Float>)->Int32?{
        guard received>0 else {return nil}
        let count=Int(current.items)
        current.sprites.withUnsafeBufferPointer {out.update(from:$0.baseAddress!,count:count*8)}
        if fraction<1 {
            for i in 0..<min(Int(previous.items),count){
                let p=i*8
                if previous.sprites[p+4] != out[p+4]{continue}
                for k in p...p+1 {
                    let x=previous.sprites[k]
                    if abs(x-out[k])<0.05 {out[k]=x+(out[k]-x)*fraction}
                }
            }
        }
        return current.items
    }
    func copyLabels(_ out:UnsafeMutablePointer<Float>,_ limit:Int)->Int32?{
        guard received>0 else {return nil}
        let n=Int(current.texts)*10
        if n>limit{return -1}
        current.labels.withUnsafeBufferPointer {out.update(from:$0.baseAddress!,count:n)}
        return current.texts
    }

    init(_ gpu:MTLDevice, _ queue:MTLCommandQueue, _ library:MTLLibrary?, _ format:MTLPixelFormat, _ slots:Int) throws {
        self.gpu=gpu
        buffers=Array(repeating:nil,count:slots)
        guard let library,
              let url=Bundle.main.url(forResource:"live2d",withExtension:"belive"),
              let index=Bundle.main.url(forResource:"live2d",withExtension:"json") else {throw PlayerError.geometry}
        setup=try Data(contentsOf:index)
        let raw=try Data(contentsOf:url,options:.mappedIfSafe)
        guard let command=queue.makeCommandBuffer(),let blit=command.makeBlitCommandEncoder() else {throw PlayerError.metal}
        try raw.withUnsafeBytes { buf in
            guard let stage=be_stage_open(buf.bindMemory(to:UInt8.self).baseAddress,buf.count) else {throw PlayerError.geometry}
            scene=stage
            for i in 0..<be_sheet_count(stage) {
                var w:Int32=0,h:Int32=0
                guard let bytes=be_sheet(stage,i,&w,&h) else {throw PlayerError.geometry}
                let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:Int(w),height:Int(h),mipmapped:true)
                d.storageMode = .shared
                d.usage = .shaderRead
                guard let sheet=gpu.makeTexture(descriptor:d) else {throw PlayerError.metal}
                sheet.replace(region:MTLRegionMake2D(0,0,Int(w),Int(h)),mipmapLevel:0,withBytes:bytes,bytesPerRow:Int(w)*4)
                blit.generateMipmaps(for:sheet)
                images.append(sheet)
            }
        }
        blit.endEncoding()
        command.commit()
        for mode in 0...3 {
            let d=MTLRenderPipelineDescriptor()
            d.vertexFunction=library.makeFunction(name:"liveVertex")
            d.fragmentFunction=library.makeFunction(name:"liveFragment")
            d.depthAttachmentPixelFormat = .depth32Float_stencil8
            d.stencilAttachmentPixelFormat = .depth32Float_stencil8
            let color=d.colorAttachments[0]!
            color.pixelFormat=format
            color.isBlendingEnabled=true
            color.sourceRGBBlendFactor = mode==2 ? .destinationColor : .one
            color.destinationRGBBlendFactor = mode==1 ? .one : .oneMinusSourceAlpha
            color.sourceAlphaBlendFactor = mode==0 ? .one : .zero
            color.destinationAlphaBlendFactor = mode==0 ? .oneMinusSourceAlpha : .one
            if mode==3 {color.writeMask=[]}
            passes.append(try gpu.makeRenderPipelineState(descriptor:d))
        }
        for i in 0..<8 {
            let d=MTLDepthStencilDescriptor()
            let clip=i%4
            let world=i>=4 && clip != 1
            d.depthCompareFunction = world ? .lessEqual : .always
            d.isDepthWriteEnabled=false
            if clip != 0 {
                let mask=MTLStencilDescriptor()
                mask.stencilCompareFunction = clip==2 ? .equal : (clip==3 ? .notEqual : .always)
                mask.depthStencilPassOperation = clip==1 ? .replace : .keep
                mask.writeMask=clip==1 ? 255 : 0
                d.frontFaceStencil=mask;d.backFaceStencil=mask
            }
            guard let state=gpu.makeDepthStencilState(descriptor:d) else {throw PlayerError.metal}
            depth.append(state)
        }
        NSLog("BlackEngine Live2D Metal scene ready")
    }
    func step(_ game:UnsafeMutableRawPointer,_ ticks:Int32) -> Bool {
        length = packet.withUnsafeMutableBufferPointer {beGameLive2D(game,setup,ticks,$0.baseAddress!)}
        setup=nil
        if length>=3 && packet[0] == -10 {length-=1;indirect=packet[Int(length)]}
        return length>=2 && length<=32768
    }
    func encode(_ encoder:MTLRenderCommandEncoder,_ slot:Int,_ w:Int,_ h:Int,_ uniforms:[Float],
                _ sprites:Int,_ drawSprites:(Int,Int)->Void) -> Bool {
        guard let scene else {return false}
        let n=length==0 ? 0 : packet.withUnsafeBufferPointer {
            be_prepare(scene,Int32(w),Int32(h),$0.baseAddress,length,sprites>0 ? 1 : 0,uniforms,uniforms[28])
        }
        guard n>=0 else {return false}
        if n==0 {if sprites>0 {encoder.setDepthStencilState(depth[0]);drawSprites(0,sprites)};return true}
        let bytes=Int(be_vertex_bytes(scene))
        if (buffers[slot]?.length ?? 0)<bytes {
            buffers[slot]=gpu.makeBuffer(length:max(1048576,bytes+bytes/2),options:.storageModeShared)
        }
        guard let buffer=buffers[slot],let src=be_vertices(scene),let rows=be_draws(scene) else {return false}
        buffer.contents().copyMemory(from:src,byteCount:bytes)
        var start=0
        var bind=true
        for i in 0..<Int(n) {
            let row=rows[i]
            let end=min(sprites,Int(row.cut))
            if end>start {encoder.setDepthStencilState(depth[0]);drawSprites(start,end-start);start=end;bind=true}
            if bind {
                encoder.setVertexBuffer(buffer,offset:0,index:0)
                uniforms.withUnsafeBytes {encoder.setVertexBytes($0.baseAddress!,length:$0.count,index:1)}
                bind=false
            }
            encoder.setRenderPipelineState(passes[row.clip==1 ? 3 : Int(row.blend)])
            encoder.setDepthStencilState(depth[Int(row.world)*4+Int(row.clip)])
            encoder.setStencilReferenceValue(UInt32(row.reference))
            encoder.setFragmentTexture(images[Int(row.sheet)],index:0)
            encoder.drawPrimitives(type:.triangle,vertexStart:Int(row.first),vertexCount:Int(row.count))
        }
        if start<sprites {encoder.setDepthStencilState(depth[0]);drawSprites(start,sprites-start)}
        return true
    }
    func close(){drain();if let scene {be_stage_close(scene);self.scene=nil}}
    deinit {if let scene {be_stage_close(scene)}}
}
