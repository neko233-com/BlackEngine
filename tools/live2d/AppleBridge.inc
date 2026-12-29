
private extension WangGameState {
    // The caller releases the returned child handle.
    func retainGameField(_ key:String) -> UInt64 {
        guard let e=engine else {return 0}
        var state:UInt64=0, value:UInt64=0
        guard wang_embed_value_retain_key(e,session,"game",4,&state)==Int32(WANG_OK.rawValue),state != 0 else {return 0}
        defer { _=wang_embed_value_release(e,state) }
        guard wang_embed_value_retain_key(e,state,key,key.utf8.count,&value)==Int32(WANG_OK.rawValue) else {return 0}
        return value
    }
    func live2D(_ setup:Data?,_ ticks:Int32,_ output:UnsafeMutablePointer<Float>) -> Int32 {
        guard let e=engine else {return -1}
        var h:UInt64=0
        if let setup {
            var s=WangValue();s.kind=Int32(WANG_KIND_HANDLE.rawValue);s.u=session
            var t=WangValue();t.kind=Int32(WANG_KIND_INT.rawValue);t.i=Int64(ticks)
            let ok=setup.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> Bool in
                var text=WangValue();text.kind=Int32(WANG_KIND_STR.rawValue)
                text.s=bytes.baseAddress?.assumingMemoryBound(to:CChar.self);text.s_len=bytes.count
                return call("", "project_live2d", [s,text,t]) != nil
            }
            guard ok else {return -1}
            h=wang_embed_result_handle(e)
        }else{
            let actor=retainGameField("avatar")
            guard actor != 0 else {return -1}
            defer { _=wang_embed_value_release(e,actor) }
            guard wang_embed_value_retain_key(e,actor,"packet",6,&h)==Int32(WANG_OK.rawValue) else {return -1}
        }
        guard h != 0 else {return -1}
        defer { _=wang_embed_value_release(e,h) }
        var n:Int=0
        guard wang_embed_value_len(e,h,&n)==Int32(WANG_OK.rawValue),n>=2,n<=32768 else {return -1}
        for i in 0..<n {
            var v=WangValue()
            guard wang_embed_value_get_index(e,h,i,&v)==Int32(WANG_OK.rawValue),
                  v.kind==Int32(WANG_KIND_FLOAT.rawValue),v.f.isFinite else {return -1}
            output[i]=Float(v.f)
        }
        return Int32(n)
    }
}
func beGameLive2D(_ game:UnsafeMutableRawPointer,_ setup:Data?,_ ticks:Int32,_ out:UnsafeMutablePointer<Float>)->Int32{
    guard let owner=WangGames.shared.lookup(game) else {return -1}
    return owner.sync { $0.live2D(setup,ticks,out) }
}
