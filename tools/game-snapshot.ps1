#requires -Version 7.5
# Append only to an opt-in, generated Wang preview unit. No runtime objects
# or allocator ownership cross modules; even shared lists travel as local IDs.
param([Parameter(Mandatory)][string]$Unit)
$ErrorActionPreference='Stop'
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

#if !BE_PROJECT_GAME || !defined(BE_HOT_SCHEMA)
#error Missing staged game or preview schema
#endif
namespace {
namespace be_snapshot {
using Kind = WValue::Kind;
using Byte = unsigned char;
constexpr int32_t Limit = 4194304;
constexpr uint32_t Nodes = 65536, Depth = 64;
#ifdef BE_PROJECT_SPRITES
constexpr Byte Profile = 2;
#else
constexpr Byte Profile = 3;
#endif
static_assert(sizeof(BE_HOT_SCHEMA) == 65 && sizeof(long long) == 8 && sizeof(double) == 8,
              "Invalid preview ABI");
// BES1 + profile + schema ASCII + value + little-endian FNV-1a checksum.
// The checksum catches accidental damage. It is NOT authentication.
enum Tag : Byte { False=1, True, Integer, Float, String, List, Object, Ref };
struct Invalid {};
void require(bool ok) { if (!ok) throw Invalid{}; }
uint32_t checksum(const Byte* bytes, size_t n) {
    uint32_t h = 2166136261u;
    while (n--) h = (h ^ *bytes++) * 16777619u;
    return h;
}

// The metadata comes from this receiving Wang translation unit. Validate
// list element types even when the freshly created game has an empty list.
// A shared list must have the same declared type at every use site.
struct Shape {
    std::unordered_map<const void*,std::string> checked;
    std::map<std::string,std::map<std::string,std::string>> classes;
    void visit(const WValue& v, const std::string& type) {
        switch (v.kind) {
            case Kind::Int:
                require(type == "int64" || type == "int" ||
                        (type == "int32" && v.i >= INT32_MIN && v.i <= INT32_MAX) ||
                        (type == "int16" && v.i >= INT16_MIN && v.i <= INT16_MAX) ||
                        (type == "int8" && v.i >= INT8_MIN && v.i <= INT8_MAX) ||
                        (type == "byte" && v.i >= 0 && v.i <= 255));
                return;
            case Kind::Float: require(type == "float64" || type == "float32"); return;
            case Kind::Bool: require(type == "bool"); return;
            case Kind::Str: require(type == "string"); return;
            case Kind::Array: case Kind::Object: break;
            default: throw Invalid{};
        }
        const void* key = v.obj ? static_cast<const void*>(v.obj.get()) : static_cast<const void*>(v.arr.get());
        auto check = checked.emplace(key,type);
        if (!check.second) { require(check.first->second == type); return; }
        if (v.arr) {
            require(type.size() > 6 && type.compare(0,5,"List<") == 0 && type.back() == '>');
            const auto element = type.substr(5,type.size()-6);
            for (const auto& item : *v.arr) visit(item,element);
            return;
        }
        require(v.cls == type);
        auto shape = classes.try_emplace(type);
        auto& fields = shape.first->second;
        if (shape.second) {
            require(w_meta_kind(type) == "type");
            auto names = w_meta_fields(type);
            require(bool(names.arr));
            for (const auto& name : *names.arr) fields.emplace(name.s,w_meta_field_type(type,name.s));
        }
        require(fields.size() == v.obj->size());
        for (const auto& field : *v.obj) {
            auto found = fields.find(field.first);
            require(found != fields.end());
            visit(field.second,found->second);
        }
    }
};

void checkSession(const WValue& v) {
    require(v.kind == Kind::Object && v.obj && v.cls == "Session");
    auto key = v.obj->find("speed");
    require(key != v.obj->end());
    const auto& speed = key->second;
    require(speed.kind == Kind::Int && speed.i >= 1 && speed.i <= 4);
    Shape{}.visit(v,"Session");
    const WValue fresh = fn_m0__project_create({});
    require(fresh.kind == Kind::Object && fresh.obj && fresh.cls == v.cls &&
            fresh.obj->size() == v.obj->size());
    for (const auto& field : *fresh.obj) {
        auto found = v.obj->find(field.first);
        require(found != v.obj->end());
        const auto& item = found->second;
        require(item.kind == field.second.kind && item.cls == field.second.cls);
    }
}

// IDs are assigned in completion order. A node being visited cannot be a
// reference target. Track subtree height too, so alias chains cannot bypass
// the depth bound and overflow the stack during destruction.
struct Seen { uint32_t id, height; const WValue* value; };
struct Writer {
    std::vector<Byte> bytes;
    std::unordered_map<const void*,Seen> seen;
    uint32_t remaining = Nodes, finished = 0;
    void append(const void* src, size_t n) {
        require(n <= Limit - bytes.size());
        auto p = static_cast<const Byte*>(src);
        bytes.insert(bytes.end(),p,p+n);
    }
    void tag(Tag t) { append(&t,1); }
    void u32(uint32_t x) {
        const Byte le[] = {Byte(x),Byte(x>>8),Byte(x>>16),Byte(x>>24)};
        append(le,4);
    }
    void scalar(const void* p) {
        uint64_t bits;
        std::memcpy(&bits,p,8);
        u32(uint32_t(bits));
        u32(uint32_t(bits>>32));
    }
    void text(const std::string& s, bool name=false) {
        require(s.size() <= Limit && (!name || (!s.empty() && s.size() <= 255 && s.find('\0') == std::string::npos)));
        u32(uint32_t(s.size()));
        append(s.data(),s.size());
    }
    uint32_t write(const WValue& v, uint32_t depth=1) {
        require(depth <= Depth && remaining);
        --remaining;
        require(bool(v.arr) == (v.kind == Kind::Array) && bool(v.obj) == (v.kind == Kind::Object));
        switch (v.kind) {
            case Kind::Bool: tag(v.b ? True : False); return 1;
            case Kind::Int: tag(Integer); scalar(&v.i); return 1;
            case Kind::Float: require(std::isfinite(v.f)); tag(Float); scalar(&v.f); return 1;
            case Kind::Str: tag(String); text(v.s); return 1;
            case Kind::Array: require(v.cls == "List"); break;
            case Kind::Object: break;
            default: throw Invalid{};
        }
        const void* key = v.obj ? static_cast<const void*>(v.obj.get()) : static_cast<const void*>(v.arr.get());
        auto entry = seen.emplace(key,Seen{0,0,&v});
        Seen& node = entry.first->second;
        if (!entry.second) {
            require(node.height && node.value->kind == v.kind && node.value->cls == v.cls &&
                    depth + node.height - 1 <= Depth);
            tag(Ref);
            u32(node.id);
            return node.height;
        }
        uint32_t height = 1;
        if (v.obj) {
            require(v.obj->size() <= remaining);
            tag(Object);
            text(v.cls,true);
            u32(uint32_t(v.obj->size()));
            for (const auto& field : *v.obj) {
                text(field.first,true);
                height = std::max(height,1u + write(field.second,depth+1));
            }
        } else {
            require(v.arr->size() <= remaining);
            tag(List);
            u32(uint32_t(v.arr->size()));
            for (const auto& item : *v.arr) height = std::max(height,1u + write(item,depth+1));
        }
        node.height = height;
        node.id = finished++;
        return height;
    }
    void encode(const WValue& game,const char (&schema)[65]) {
        append("BES1",4);
        append(&Profile,1);
        append(schema,64);
        write(game);
        checkSession(game);
        u32(checksum(bytes.data(),bytes.size()));
    }
};

struct Completed { WValue value; uint32_t height; };
struct Reader {
    const Byte* cursor;
    size_t left;
    uint32_t remaining = Nodes;
    std::vector<Completed> done;
    Reader(const Byte* data, size_t n) : cursor(data), left(n) {}
    const Byte* take(size_t n) {
        require(n <= left);
        auto p = cursor;
        cursor += n;
        left -= n;
        return p;
    }
    uint32_t u32() {
        const auto p = take(4);
        return uint32_t(p[0]) | uint32_t(p[1])<<8 | uint32_t(p[2])<<16 | uint32_t(p[3])<<24;
    }
    template<typename T> T scalar() {
        uint64_t bits = u32();
        bits |= uint64_t(u32())<<32;
        T x;
        std::memcpy(&x,&bits,8);
        return x;
    }
    std::string text(bool name=false) {
        const auto n = u32();
        require(!name || (n && n <= 255));
        auto p = take(n);
        require(!name || !std::memchr(p,0,n));
        return std::string(reinterpret_cast<const char*>(p),n);
    }
    Completed read(uint32_t depth=1) {
        require(depth <= Depth && remaining);
        --remaining;
        const Byte tag = *take(1);
        switch (tag) {
            case False: case True: return {WValue::boolean(tag == True),1};
            case Integer: return {WValue::integer(scalar<long long>()),1};
            case Float: {
                auto x = scalar<double>();
                require(std::isfinite(x));
                return {WValue::floating(x),1};
            }
            case String: return {WValue::str(text()),1};
            case Ref: {
                auto id = u32();
                require(id < done.size() && depth + done[id].height - 1 <= Depth);
                return done[id];
            }
            case List: case Object: break;
            default: throw Invalid{};
        }
        WValue v = tag == List ? WValue::array() : WValue::object(text(true));
        const uint32_t count = u32();
        require(count <= remaining && count <= left);
        uint32_t height = 1;
        for (uint32_t i=0; i<count; ++i) {
            std::string key;
            if (v.obj) {
                key = text(true);
                require(!i || v.obj->rbegin()->first < key);
            }
            auto child = read(depth+1);
            height = std::max(height,1u + child.height);
            if (v.obj) v.obj->emplace(std::move(key),std::move(child.value));
            else v.arr->push_back(std::move(child.value));
        }
        done.push_back({std::move(v),height});
        return done.back();
    }
    WValue decode(const char (&schema)[65]) {
        require(left >= 74);
        left -= 4;
        Reader trailer(cursor+left,4);
        require(trailer.u32() == checksum(cursor,left));
        require(!std::memcmp(take(4),"BES1",4) && *take(1) == Profile &&
                !std::memcmp(take(64),schema,64));
        auto root = read();
        require(!left);
        checkSession(root.value);
        return std::move(root.value);
    }
};
int32_t snapshot(void* game, unsigned char* out, int32_t capacity,const char (&schema)[65]) {
    if (!game || capacity < 0 || capacity > be_snapshot::Limit || (!out && capacity)) return 0;
    try {
        be_snapshot::Writer writer;
        writer.encode(*static_cast<const WValue*>(game),schema);
        if (out) {
            if (writer.bytes.size() > size_t(capacity)) return 0;
            std::memcpy(out,writer.bytes.data(),writer.bytes.size());
        }
        return int32_t(writer.bytes.size());
    } catch (...) { return 0; }
}
void* restore(const unsigned char* bytes, int32_t size,const char (&schema)[65]) {
    if (!bytes || size <= 0 || size > be_snapshot::Limit) return nullptr;
    try {
        be_snapshot::Reader reader(bytes,size_t(size));
        return new WValue(reader.decode(schema));
    } catch (...) { return nullptr; }
}
} // namespace be_snapshot
} // internal linkage

extern "C" int32_t BEGameSnapshot(void* game, unsigned char* out, int32_t capacity) {
    return be_snapshot::snapshot(game,out,capacity,BE_HOT_SCHEMA);
}
extern "C" void* BEGameRestore(const unsigned char* bytes, int32_t size) {
    return be_snapshot::restore(bytes,size,BE_HOT_SCHEMA);
}
#ifdef BE_PROFILE_SCHEMA
// Editor Play only. Serialize with this module's exact source fingerprint,
// never the less restrictive in-memory migration schema.
extern "C" int32_t BEGameProfileSnapshot(void* game, unsigned char* out, int32_t capacity) {
    return be_snapshot::snapshot(game,out,capacity,BE_PROFILE_SCHEMA);
}
#endif
'@
