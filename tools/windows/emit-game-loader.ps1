# Development only. Appended to the temporary opt-in LivePlayer unit, never to
# an ordinary preview, installed player, release build or a candidate DLL.
param([Parameter(Mandatory)][string]$Unit)
$ErrorActionPreference='Stop'
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

#ifndef BE_HOT_SCHEMA
#error Missing gameplay snapshot ABI
#endif
namespace liveCode {
using File = std::unique_ptr<void,decltype(&CloseHandle)>;
static File regular(const std::wstring& path, DWORD limit, DWORD& size) {
    // Pin the exact bytes through verification, LoadLibraryEx and the trial.
    HANDLE raw=CreateFileW(path.c_str(),GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,
                           FILE_FLAG_OPEN_REPARSE_POINT,nullptr);
    File file(raw==INVALID_HANDLE_VALUE ? nullptr : raw,CloseHandle);
    BY_HANDLE_FILE_INFORMATION meta{};
    if (!file || GetFileType(raw)!=FILE_TYPE_DISK || !GetFileInformationByHandle(raw,&meta) ||
        meta.dwFileAttributes&(FILE_ATTRIBUTE_REPARSE_POINT|FILE_ATTRIBUTE_DIRECTORY|FILE_ATTRIBUTE_DEVICE) ||
        meta.nNumberOfLinks!=1 || meta.nFileSizeHigh || !meta.nFileSizeLow || meta.nFileSizeLow>limit)
        file.reset();
    size=meta.nFileSizeLow;
    return file;
}
struct Folder {
    std::wstring path;
    std::vector<File> pinned;
    Folder() {
        wchar_t name[32768]{};
        DWORD n=GetModuleFileNameW(nullptr,name,32768);
        if (!n || n>=32768 || name[1]!=L':' || name[2]!=L'\\' ||
            GetDriveTypeW(std::wstring(name,3).c_str())!=DRIVE_FIXED)
            throw std::runtime_error("Code preview requires a local drive");
        path.assign(name,n);
        // No CWD, environment variable, remote URL or catalog chooses this
        // path. Refuse junctions and pin every directory against replacement.
        for (auto at=path.find(L'\\',3);at!=std::wstring::npos;at=path.find(L'\\',at+1)) {
            HANDLE h=CreateFileW(path.substr(0,at).c_str(),FILE_READ_ATTRIBUTES,FILE_SHARE_READ|FILE_SHARE_WRITE,
                nullptr,OPEN_EXISTING,FILE_FLAG_BACKUP_SEMANTICS|FILE_FLAG_OPEN_REPARSE_POINT,nullptr);
            if (h==INVALID_HANDLE_VALUE) throw std::runtime_error("Cannot pin preview folder");
            File dir(h,CloseHandle);
            BY_HANDLE_FILE_INFORMATION meta{};
            if (!GetFileInformationByHandle(h,&meta) || !(meta.dwFileAttributes&FILE_ATTRIBUTE_DIRECTORY) ||
                meta.dwFileAttributes&FILE_ATTRIBUTE_REPARSE_POINT) throw std::runtime_error("Linked preview folder");
            pinned.push_back(std::move(dir));
        }
        path.resize(path.rfind(L'\\')+1);
    }
    bool publish(const std::string& text) const {
        auto target=path+L"code.status";
        auto tmp=target+L"."+std::to_wstring(GetCurrentProcessId())+L".tmp";
        auto file=CreateFileW(tmp.c_str(),GENERIC_WRITE,0,nullptr,CREATE_NEW,FILE_ATTRIBUTE_NORMAL,nullptr);
        if (file==INVALID_HANDLE_VALUE) return false;
        DWORD n=0;
        bool written=WriteFile(file,text.data(),DWORD(text.size()),&n,nullptr) && n==text.size();
        CloseHandle(file);
        if (written && MoveFileExW(tmp.c_str(),target.c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH))
            return true;
        DeleteFileW(tmp.c_str());
        return false;
    }
};

// One opaque handle belongs to exactly one table of functions. No WValue,
// allocator or C++ ownership is shared between statically linked runtimes.
struct Module {
    HMODULE library{};
    void* game{};
    decltype(&BEGameDestroy) destroy=&BEGameDestroy;
    decltype(&BEGameFrame) frame=&BEGameFrame;
    decltype(&BEGameSpeed) speed=&BEGameSpeed;
    decltype(&BEGameSnapshot) snapshot=&BEGameSnapshot;
#ifdef BE_EDITOR_PLAY
    decltype(&BEGameProfileSnapshot) profileSnapshot=&BEGameProfileSnapshot;
#endif
#ifdef BE_PROJECT_SPRITES
    decltype(&BEGameSprites) sprites=&BEGameSprites;
#endif
    template<class Call> bool resolve(Call& target,const char* name) {
        auto address=GetProcAddress(library,name);
        HMODULE owner{};
        // Reject forwarded exports. All entry points must belong to this DLL.
        if (!address || !GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|
            GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,reinterpret_cast<LPCWSTR>(address),&owner) || owner!=library)
            return false;
        target=reinterpret_cast<Call>(address);
        return true;
    }
};
struct Owner : Module {
    Owner()=default;
    Owner(const Owner&)=delete;
    ~Owner() {
        if (game) destroy(game);
        if (library) FreeLibrary(library);
    }
};
static bool digest(HANDLE file,DWORD size,const char* expected) {
    std::vector<BYTE> data(size);
    BYTE sha[32];
    DWORD n;
    if (!ReadFile(file,data.data(),size,&n,nullptr) || n!=size ||
        BCryptHash(BCRYPT_SHA256_ALG_HANDLE,nullptr,0,data.data(),size,sha,32)<0) return false;
    for (BYTE b : sha) {
        constexpr char digits[]="0123456789abcdef";
        if (*expected++!=digits[b>>4] || *expected++!=digits[b&15]) return false;
    }
    return true;
}
} // liveCode

struct ProjectCode : liveCode::Owner {
    liveCode::Folder folder;
    std::string last, pending;
    unsigned high{};
    ProjectCode() { game=BEGameCreate(); }
    const char* activate(unsigned generation,const char* expected,HWND win) {
        auto path=folder.path+L"game-"+std::to_wstring(generation)+L".dll";
        DWORD size=0;
        auto pinned=liveCode::regular(path,64*1024*1024,size);
        if (!pinned) return "file";
        if (!liveCode::digest(pinned.get(),size,expected)) return "digest";
        liveCode::Owner next;
        if (GetModuleHandleW(path.c_str())) return "already loaded";
        DWORD mode;
        if (!SetThreadErrorMode(SEM_FAILCRITICALERRORS|SEM_NOOPENFILEERRORBOX,&mode)) return "error mode";
        next.library=LoadLibraryExW(path.c_str(),nullptr,LOAD_LIBRARY_SEARCH_SYSTEM32);
        SetThreadErrorMode(mode,nullptr);
        if (!next.library) return "load";
        int32_t (*init)(){};
        decltype(&BEGameRestore) restore{};
        decltype(&BEGameCreate) create{};
        if (!next.resolve(init,"BEGameInit") || !next.resolve(create,"BEGameCreate") ||
            !next.resolve(next.destroy,"BEGameDestroy") || !next.resolve(next.frame,"BEGameFrame") ||
            !next.resolve(next.speed,"BEGameSpeed") || !next.resolve(next.snapshot,"BEGameSnapshot") ||
            !next.resolve(restore,"BEGameRestore")) return "exports";
#ifdef BE_EDITOR_PLAY
        if (!next.resolve(next.profileSnapshot,"BEGameProfileSnapshot")) return "profile export";
#endif
#ifdef BE_PROJECT_SPRITES
        if (!next.resolve(next.sprites,"BEGameSprites")) return "sprites export";
#else
        if (GetProcAddress(next.library,"BEGameSprites")) return "profile";
#endif
        if (init()!=1) return "init";
        const int length=snapshot(game,nullptr,0);
        if (length<1 || length>4194304) return "snapshot size";
        std::vector<BYTE> bytes(length);
        if (snapshot(game,bytes.data(),length)!=length) return "snapshot";
        next.game=restore(bytes.data(),length);
        if (!next.game) return "restore";
        float poses[68];
        if (next.frame(next.game,0,0,poses)!=1) return "trial frame";
#ifdef BE_PROJECT_SPRITES
        RECT r{};
        if (!GetClientRect(win,&r)) return "viewport";
        float instances[8192];
        int count=next.sprites(next.game,r.right,r.bottom,instances);
        if (count<1 || count>1024) return "trial sprites";
#endif
        // A zero-step call may still mutate scratch buffers. Commit a fresh
        // restore, never the trial instance. Nothing else changes beforehand.
        next.destroy(next.game);
        next.game=nullptr;
        next.game=restore(bytes.data(),length);
        if (!next.game) return "commit restore";
        std::swap<liveCode::Module>(*this,next);
        return nullptr; // next now destroys the former game before unloading
    }
    void poll(HWND win) {
        if (!pending.empty()) {
            if (!folder.publish(pending)) return;
            pending.clear();
        }
        auto path=folder.path+L"code.ready";
        DWORD n=0,size=0;
        auto marker=liveCode::regular(path,128,size);
        if (!marker) return;
        char buffer[128];
        if (!ReadFile(marker.get(),buffer,size,&n,nullptr) || n!=size) return;
        marker.reset();
        std::string line(buffer,n);
        if (last==line) return;
        last=line;
        if (line.compare(0,5,"BEC1:") || line[5]<'1' || line[5]>'9') return;
        size_t i=5;
        uint64_t parsed=0;
        while (i<n && line[i]>='0' && line[i]<='9') {
            if (i>=15) return;
            parsed=parsed*10+line[i++]-'0';
        }
        if (!parsed || parsed>2147483647u || line[i]!=':') return;
        unsigned gen=unsigned(parsed);
        const char* failure="stale";
        // A malformed token must not consume a (possibly huge) generation.
        if (n!=i+65 || line.find_first_not_of("0123456789abcdef",i+1)!=std::string::npos) {
            failure="marker";
        } else if (gen>high) {
            high=gen;
            try {
                failure=activate(gen,line.c_str()+i+1,win);
            } catch (...) { failure="exception"; }
        }
        pending=(failure ? "rejected:" : "accepted:")+std::to_string(gen);
        auto trace="CODE "+pending+(failure ? std::string(" ")+failure : "")+"\n";
        std::cerr<<trace;
        OutputDebugStringA(trace.c_str());
        if (folder.publish(pending)) pending.clear();
    }
};
'@
