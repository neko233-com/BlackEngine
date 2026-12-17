#requires -Version 7.7
# Build real Wang translation units, using the same opt-in bridge as preview.
param([string]$SpritesProject,[string]$WorldProject,[switch]$Web)
$ErrorActionPreference='Stop'
if (!$IsWindows) { throw 'MSVC x64 required for this probe' }
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/windows/msvc.ps1"
$wang = Get-Wang
$root = Split-Path $PSScriptRoot
$out = [IO.Directory]::CreateDirectory("$root/build/game-snapshot/$([guid]::NewGuid().ToString('N'))").FullName
$probe = @'
#include <limits>
#define CHECK(expression) do { if (!(expression)) { std::cerr << "FAIL line " << __LINE__ << ": " << #expression << "\n"; std::exit(1); } } while (0)
using Blob = std::vector<unsigned char>;
static int rejected = 0;
static Blob save(WValue& state) {
    int n = BEGameSnapshot(&state,nullptr,0);
    CHECK(n>0 && n<=4194304);
    Blob out(n+1,0x7f);
    CHECK(BEGameSnapshot(&state,out.data(),n)==n && out.back()==0x7f);
    out.pop_back();
    return out;
}
static void bad(Blob v, bool fix=true) {
    if (fix) {
        uint32_t h=2166136261u;
        for (size_t i=0;i<v.size()-4;i++) h=(h^v[i])*16777619u;
        for (int i=0;i<4;i++) v[v.size()-4+i]=static_cast<unsigned char>(h>>(8*i));
    }
    CHECK(!BEGameRestore(v.data(),int(v.size())));
    ++rejected;
}
static void invalid(WValue& state) {
    CHECK(!BEGameSnapshot(&state,nullptr,0));
    ++rejected;
}
int main() {
    w_register_interfaces();
    w_register_readonly_fields();
    w_init_globals();
    auto p=static_cast<WValue*>(BEGameCreate());
    CHECK(p && BEGameSpeed(p,3));
    float frame[68], other[68];
    for (int i=0;i<12;i++) CHECK(BEGameFrame(p,3,2,frame));
#ifdef BE_PROJECT_SPRITES
    float sprites[8192], copy[8192];
    int count=BEGameSprites(p,960,540,sprites);
    CHECK(count>0);
#endif
    const Blob original=save(*p);
    CHECK(original==save(*p));
    // Editor Play uses one codec, but a P1 save must never be accepted as
    // migration data (or vice versa), even for a structurally identical game.
    const int size=BEGameProfileSnapshot(p,nullptr,0);
    CHECK(size==int(original.size()));
    Blob profile(size);
    CHECK(BEGameProfileSnapshot(p,profile.data(),size)==size);
    CHECK(!BEGameRestore(profile.data(),size));
    CHECK(!be_snapshot::restore(original.data(),size,BE_PROFILE_SCHEMA));
    auto saved=static_cast<WValue*>(be_snapshot::restore(profile.data(),size,BE_PROFILE_SCHEMA));
    CHECK(saved && save(*saved)==original);
    BEGameDestroy(saved);
    CHECK(!BEGameSnapshot(nullptr,nullptr,0) && !BEGameSnapshot(p,nullptr,1));
    Blob shortBuf(original.size(),0xaa);
    CHECK(!BEGameSnapshot(p,shortBuf.data(),int(shortBuf.size())-1));
    CHECK(shortBuf==Blob(original.size(),0xaa));
    CHECK(!BEGameSnapshot(p,shortBuf.data(),-1) && !BEGameSnapshot(p,shortBuf.data(),4194305));
    CHECK(!BEGameRestore(nullptr,1) && !BEGameRestore(original.data(),-1) && !BEGameRestore(original.data(),4194305));
    auto q=static_cast<WValue*>(BEGameRestore(original.data(),int(original.size())));
    CHECK(q && p->obj!=q->obj && q->obj->at("speed").i==3 && save(*q)==original);
    CHECK(p->obj->at("state").obj!=q->obj->at("state").obj);
    for (int i=0;i<24;i++) {
        CHECK(BEGameFrame(p,1,1,frame) && BEGameFrame(q,1,1,other));
        CHECK(!std::memcmp(frame,other,sizeof(frame)));
    }
#ifdef BE_PROJECT_SPRITES
    count=BEGameSprites(p,960,540,sprites);
    CHECK(count>0 && BEGameSprites(q,960,540,copy)==count && !std::memcmp(sprites,copy,32*count));
#endif
    CHECK(save(*p)==save(*q));
    BEGameDestroy(q);
    BEGameDestroy(p);

    // Valid checksums on malformed bodies exercise the decoder, not just the digest.
    for (size_t at : {0u,4u,5u,69u,70u,74u,81u,85u}) {
        Blob changed=original;
        changed.at(at)=0xff;
        bad(changed);
    }
    Blob tail=original;
    tail.insert(tail.end()-4,1);
    bad(tail);
    tail=original;
    tail.back()^=1;
    bad(tail,false);
    for (size_t n=0;n<original.size();n+=std::max<size_t>(1,original.size()/128)) {
        CHECK(!BEGameRestore(original.data(),int(n)));
        ++rejected;
    }
    Blob ref(original.begin(),original.begin()+69);
    ref.insert(ref.end(),{8,0,0,0,0,0,0,0,0});
    bad(ref);
    auto state=fn_m0__project_create({});
    auto& speed=state.obj->at("speed");
    for (int i : {-1,0,5}) { speed=WValue::integer(i); invalid(state); }
    speed=WValue::floating(1.0);
    invalid(state);
    speed=WValue::integer(2);
    state.cls="NotSession";
    invalid(state);
    state.cls="Session";
    state.obj->erase("speed");
    invalid(state);
    auto fresh=fn_m0__project_create({});
    auto& fields=*fresh.obj->at("state").obj;
    auto& score=fields.at("score");
    score=WValue::str("not an integer");
    invalid(fresh);
    // Bypass shape validation when crafting bad wire data. Restore must
    // independently reject a wrong field type with a correct checksum.
    auto malformed=[](const WValue& root) {
        be_snapshot::Writer w;
        w.append("BES1",4); w.append(&be_snapshot::Profile,1);
        w.append(BE_HOT_SCHEMA,64);
        w.write(root);
        w.u32(0);
        bad(w.bytes);
    };
    malformed(fresh);
    score=WValue::integer(INT64_MIN);
    auto& scalar=fields.at(
#ifdef BE_PROJECT_SPRITES
        "x"
#else
        "px"
#endif
    );
    scalar=WValue::floating(std::numeric_limits<double>::infinity());
    invalid(fresh);
    scalar=WValue::floating(std::numeric_limits<double>::quiet_NaN());
    invalid(fresh);
    scalar=WValue::floating(-0.0);
    auto& list=fresh.obj->at(
#ifdef BE_PROJECT_SPRITES
        "info"
#else
        "poses"
#endif
    );
    list.arr->at(0)=WValue::floating(std::numeric_limits<double>::denorm_min());
    list.arr->at(1)=WValue::floating(std::numeric_limits<double>::max());
#ifdef BE_PROJECT_SPRITES
    fresh.obj->at("batch")=list; // one observable shared list
    fields.at("status")=WValue::str(std::string("a\0b",3));
#else
    auto targets=fields.at("targets").arr;
    auto target=targets->at(0);
    targets->push_back(target);
#endif
    auto aliases=save(fresh);
    auto restored=static_cast<WValue*>(BEGameRestore(aliases.data(),int(aliases.size())));
    CHECK(restored && save(*restored)==aliases);
    auto& restoredFields=*restored->obj->at("state").obj;
    CHECK(restoredFields.at("score").i==INT64_MIN);
#ifdef BE_PROJECT_SPRITES
    CHECK(std::signbit(restoredFields.at("x").f));
    CHECK(restoredFields.at("status").s==std::string("a\0b",3));
    CHECK(restored->obj->at("batch").arr==restored->obj->at("info").arr);
    CHECK(restored->obj->at("batch").arr!=list.arr);
    restored->obj->at("batch").arr->at(0)=WValue::floating(17);
    CHECK(restored->obj->at("info").arr->at(0).f==17 && list.arr->at(0).f!=17);
#else
    CHECK(std::signbit(restoredFields.at("px").f));
    auto newTargets=restoredFields.at("targets").arr;
    CHECK(newTargets->front().obj==newTargets->back().obj && newTargets->front().obj!=target.obj);
    CHECK(newTargets->front().obj->at("taken").kind==WValue::Kind::Bool);
#endif
    BEGameDestroy(restored);
#ifdef BE_PROJECT_SPRITES
    auto& text=fields.at("status").s;
    text.resize(text.size()+4194304-aliases.size(),'x');
    auto maxBlob=save(fresh);
    CHECK(maxBlob.size()==4194304);
    auto maxGame=BEGameRestore(maxBlob.data(),int(maxBlob.size()));
    CHECK(maxGame);
    BEGameDestroy(maxGame);
    text.push_back('x');
    invalid(fresh);
    text.clear();
#endif
    list.arr->push_back(WValue::integer(3)); // List<float64> cannot become mixed
    invalid(fresh);
    malformed(fresh);
    list.arr->back()=WValue::nil();
    invalid(fresh);
    list.arr->back()=fresh;
    invalid(fresh); // list -> Session -> list
    list.arr->pop_back();
    list.arr->push_back(list);
    invalid(fresh);
    list.arr->pop_back();
    list.arr.reset();
    invalid(fresh);

    // Exercise graph bounds independently of the template field types.
    auto raw=[](const WValue& value) {
        be_snapshot::Writer w;
        w.write(value);
        be_snapshot::Reader r(w.bytes.data(),w.bytes.size());
        auto result=r.read();
        CHECK(!r.left);
        return result.value;
    };
    auto rejectGraph=[&](const WValue& value) {
        try { raw(value); CHECK(false); } catch (const be_snapshot::Invalid&) { ++rejected; }
    };
    auto chain=WValue::array();
    chain.arr->push_back(WValue::boolean(true));
    for (int i=2;i<64;i++) {
        auto next=WValue::array();
        next.arr->push_back(chain);
        chain=next;
    }
    CHECK(raw(chain).arr);
    auto deep=WValue::array();
    deep.arr->push_back(chain);
    rejectGraph(deep);
    // Serialized nesting is shallow, but each reference makes a longer path.
    auto links=WValue::array();
    for (int i=0;i<63;i++) {
        auto item=WValue::array();
        if (i) item.arr->push_back(links.arr->back());
        links.arr->push_back(item);
    }
    CHECK(raw(links).arr->size()==63);
    auto refNode=WValue::array();
    refNode.arr->push_back(links.arr->back());
    links.arr->push_back(refNode);
    rejectGraph(links);
    auto many=WValue::array();
    many.arr->assign(65535,WValue::boolean(false));
    CHECK(raw(many).arr->size()==65535);
    many.arr->push_back(WValue::boolean(true));
    rejectGraph(many);
    // Check decoder bounds on both real nesting and postorder references.
    for (int mode=0;mode<2;++mode) {
        be_snapshot::Writer w;
        w.tag(be_snapshot::List); w.u32(mode?64:1);
        for (int i=0;i<64;i++) {
            w.tag(be_snapshot::List); w.u32(mode ? (i?1:0) : 1);
            if (mode && i) { w.tag(be_snapshot::Ref); w.u32(i-1); }
        }
        if (!mode) w.tag(be_snapshot::False);
        be_snapshot::Reader r(w.bytes.data(),w.bytes.size());
        try { r.read(); CHECK(false); } catch (const be_snapshot::Invalid&) { ++rejected; }
    }
    auto duplicate=WValue::object("Example");
    duplicate.obj->emplace("a",WValue::integer(0));
    duplicate.obj->emplace("b",WValue::integer(1));
    be_snapshot::Writer duplicateBytes;
    duplicateBytes.write(duplicate);
    auto& data=duplicateBytes.bytes;
    CHECK(data.at(data.size()-10)=='b');
    data[data.size()-10]='a';
    be_snapshot::Reader dup(data.data(),data.size());
    try { dup.read(); CHECK(false); } catch (const be_snapshot::Invalid&) { ++rejected; }
    std::cout<<"BES1 profile="<<int(be_snapshot::Profile)<<" bytes="<<original.size()
             <<" ticks=24 rejected="<<rejected<<"\n";
    return 0;
}
'@
foreach ($template in 'demo2d','demo3d') {
    $project = if ($template -eq 'demo2d') { $SpritesProject } else { $WorldProject }
    if (!$project) {
        $project="$out/$template"
        & "$PSScriptRoot/templates.ps1" -Action Create -Id $template -ScenePreset gameplay -Project $project
    }
    $project = (Get-Item -LiteralPath $project).FullName
    $work = [IO.Directory]::CreateTempSubdirectory('be-snapshot-')
    try {
        $stage = $work.FullName
        Copy-Item -LiteralPath "$root/wang.toml" -Destination $stage
        Copy-Item -LiteralPath "$root/src" -Destination $stage -Recurse
        $entry = "$stage/src/player_geometry.wang"
        & "$PSScriptRoot/stage-game.ps1" -Project $project -Stage $stage -Entry $entry -Speed 1 -GameplayOnly
        try { Invoke-BeProcess $wang @('build-cpp',$entry,'--mode','app','--no-plugins','--emit-cpp','-o',$stage) 600 }
        catch { throw "Wang generation failed: $_" }
        $unit = (Get-ChildItem -LiteralPath $stage -File -Filter '*.cpp').FullName
        $source = [IO.File]::ReadAllText($unit)
        $start = $source.LastIndexOf('int main(int argc, char** argv)')
        if ($start -lt 1) { throw 'Unexpected entry ABI' }
        [IO.File]::WriteAllText($unit,$source.Substring(0,$start))
        $schema = (& "$PSScriptRoot/reload-schema.ps1" -Source "$stage/src/project" -PackageRoot $stage).Schema
        $saveSchema=& "$PSScriptRoot/windows/profile-schema.ps1" -Source "$stage/src/project"
        Add-Content -LiteralPath $unit -Encoding ascii -Value ('#define BE_PROFILE_SCHEMA "'+$saveSchema+'"')
        & "$PSScriptRoot/emit-game.ps1" -Unit $unit -HotSchema $schema
        Add-Content -LiteralPath $unit -Value $probe -Encoding utf8NoBOM
        $exe = "$stage/probe.exe"
        $flags = @('/nologo','/std:c++17','/O2','/DNDEBUG','/DWANG_MODE_APP','/MT','/utf-8','/EHsc',
                   "/I$vc/include", "/I$include/ucrt", "/I$include/shared", "/I$include/um",
                   "/Fo$stage/probe.obj","/Fe$exe",$unit,'/link','/OPT:REF',
                   "/LIBPATH:$vc/lib/x64","/LIBPATH:$lib/ucrt/x64","/LIBPATH:$lib/um/x64")
        & "$vc/bin/Hostx64/x64/cl.exe" @flags
        if ($LASTEXITCODE) { throw 'Snapshot probe compile/link failed' }
        & $exe | Tee-Object -FilePath "$out/$template.log"
        if ($LASTEXITCODE) { throw "Snapshot probe failed: $template" }
        if ($Web) {
            # Exercise the exact same negative vectors with the optional local Web SDK.
            $sdkRoot = "$root/build/web/emsdk-4.0.23"
            $flags = @('-std=c++20','-fexceptions','-Wno-pragma-once-outside-header','-O1',
                       '-sENVIRONMENT=node','-sALLOW_MEMORY_GROWTH=1','-sMAXIMUM_MEMORY=268435456',
                       '-sSTACK_SIZE=2097152',$unit,'-o',"$stage/probe.js")
            if ($env:BE_EMXX) {
                & (Get-Item -LiteralPath $env:BE_EMXX).FullName @flags
            } else {
                $config,$node,$python = $env:EM_CONFIG,$env:EM_NODE_JS,$env:EMSDK_PYTHON
                try {
                    $env:EM_CONFIG="$sdkRoot/install/emscripten_config"
                    $env:EM_NODE_JS=(Get-Command node.exe -CommandType Application | Select-Object -First 1).Source
                    $env:EMSDK_PYTHON="$sdkRoot/py/python.exe"
                    & $env:EMSDK_PYTHON "$sdkRoot/install/emscripten/em++.py" @flags
                } finally {
                    $env:EM_CONFIG,$env:EM_NODE_JS,$env:EMSDK_PYTHON = $config,$node,$python
                }
            }
            if ($LASTEXITCODE) { throw 'Emscripten probe compilation failed' }
            & node.exe "$stage/probe.js" | Tee-Object -FilePath "$out/$template.web.log"
            if ($LASTEXITCODE) { throw "Emscripten snapshot probe failed: $template" }
            if ((Get-Content "$out/$template.log" -Raw) -cne (Get-Content "$out/$template.web.log" -Raw)) {
                throw "Different snapshot test results: $template"
            }
        }
    } finally { $work.Delete($true) }
}
"Snapshots passed: $out"
