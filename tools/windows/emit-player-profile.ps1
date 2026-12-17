# Bound local save slots for the native project player. Game state is the
# checked Wang Session, not a replacement game implemented in the Win32 host.
param([Parameter(Mandatory)][string]$Unit)
$ErrorActionPreference='Stop'
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

#include <shellapi.h>
#pragma comment(lib,"shell32.lib")
struct PlayerProfile {
    using Handle=std::unique_ptr<void,decltype(&CloseHandle)>;
    std::vector<Handle> directories;
    Handle lock{nullptr,&CloseHandle};
    std::wstring dir;
    std::string id;
    std::string syncMode,room;
    unsigned short port=17841;
    DWORD revision{};
    static void require(bool ok,const char* reason="Invalid player profile") {
        if (!ok) throw std::runtime_error(reason);
    }
    static Handle checked(HANDLE file,bool folder) {
        require(file!=INVALID_HANDLE_VALUE,"Player profile path inaccessible or in use");
        Handle owner(file,&CloseHandle);
        BY_HANDLE_FILE_INFORMATION info{};
        require(GetFileType(file)==FILE_TYPE_DISK && GetFileInformationByHandle(file,&info) &&
            !(info.dwFileAttributes&FILE_ATTRIBUTE_REPARSE_POINT) &&
            ((info.dwFileAttributes&FILE_ATTRIBUTE_DIRECTORY)!=0)==folder &&
            (folder || info.nNumberOfLinks==1),"Unsafe player profile path");
        return owner;
    }
    void enter(const std::wstring& name,bool create) {
        require(!name.empty() && name.back()!=L'.' && name.back()!=L' ' &&
                name.find_first_of(L"<>:\"|?*")==std::wstring::npos);
        dir+=L"\\"+name;
        if (create) require(CreateDirectoryW(dir.c_str(),nullptr) || GetLastError()==ERROR_ALREADY_EXISTS);
        // Pin each visited directory without following junctions. No delete
        // sharing until the session lock and all other handles are released.
        directories.push_back(checked(CreateFileW(dir.c_str(),FILE_READ_ATTRIBUTES,
            FILE_SHARE_READ|FILE_SHARE_WRITE,nullptr,OPEN_EXISTING,
            FILE_FLAG_BACKUP_SEMANTICS|FILE_FLAG_OPEN_REPARSE_POINT,nullptr),true));
    }
    void open(bool& probe) {
        int argc=0;
        auto argv=CommandLineToArgvW(GetCommandLineW(),&argc);
        require(argv!=nullptr);
        std::unique_ptr<void,decltype(&LocalFree)> args(argv,&LocalFree);
        probe=argc==6 && !wcscmp(argv[1],L"--verify");
        int i=probe ? 2 : 1;
        bool network=!probe && (argc==i+8 || argc==i+10);
        require((argc==i+4 || network) && !wcscmp(argv[i],L"--player-id") &&
            (!wcscmp(argv[i+1],L"p1") || !wcscmp(argv[i+1],L"p2")) &&
            !wcscmp(argv[i+2],L"--profile-root"),"Expected --player-id p1|p2 --profile-root <local directory>");
        std::wstring player=argv[i+1],root=argv[i+3];
#ifdef BE_EDITOR_PLAY
        require(!network && player==L"p1","Editor Play requires a local P1 profile");
#endif
        id.assign(player.begin(),player.end());
        if (network) {
            require(!wcscmp(argv[i+4],L"--sync") && !wcscmp(argv[i+6],L"--room"));
            if (!wcscmp(argv[i+5],L"frame")) syncMode="frame";
#ifndef BE_PROJECT_SPRITES
            else if (!wcscmp(argv[i+5],L"state")) syncMode="state";
#endif
            else require(false,"Unsupported sync mode");
            for (auto p=argv[i+7];*p;++p) {
                auto c=*p;
                require(room.size()<32 && ((c>='a' && c<='z') || (c>='A' && c<='Z') ||
                    (c>='0' && c<='9') || c=='_' || c=='-'),"Invalid sync room");
                room+=char(c);
            }
            require(!room.empty(),"Missing sync room");
            if (argc==i+10) {
                require(!wcscmp(argv[i+8],L"--port"));
                unsigned value=0;
                for (auto p=argv[i+9];*p;++p) {
                    require(*p>='0' && *p<='9' && p-argv[i+9]<5,"Invalid sync port");
                    value=value*10+unsigned(*p-'0');
                }
                require(value>=1024 && value<=65535,"Invalid sync port");
                port=static_cast<unsigned short>(value);
            }
        }
        std::replace(root.begin(),root.end(),L'/',L'\\');
        require(root.size()>3 && root[1]==L':' && root[2]==L'\\' &&
            GetDriveTypeW(root.substr(0,3).c_str())==DRIVE_FIXED,"Expected a local absolute profile root");
        dir=root.substr(0,2);
        for (size_t start=3;;) {
            auto end=root.find(L'\\',start);
            enter(root.substr(start,end-start),false);
            if (end==std::wstring::npos) break;
            start=end+1;
        }
        std::string app=BE_APP_ID;
        enter(std::wstring(app.begin(),app.end()),true);
        enter(player,true);
        lock=checked(CreateFileW((dir+L"\\session.lock").c_str(),GENERIC_READ|GENERIC_WRITE,0,
            nullptr,OPEN_ALWAYS,FILE_FLAG_OPEN_REPARSE_POINT,nullptr),false);
#ifndef BE_EDITOR_PLAY
        require(SetEnvironmentVariableW(L"LOCALAPPDATA",dir.c_str())!=FALSE);
#endif
    }
    std::string read(const wchar_t* leaf,DWORD limit) {
        auto raw=CreateFileW((dir+leaf).c_str(),GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,
            FILE_FLAG_OPEN_REPARSE_POINT,nullptr);
        if (raw==INVALID_HANDLE_VALUE && GetLastError()==ERROR_FILE_NOT_FOUND) return {};
        auto file=checked(raw,false);
        LARGE_INTEGER size{};
        require(GetFileSizeEx(file.get(),&size) && size.QuadPart>0 && size.QuadPart<=limit);
        std::string data(size.LowPart,0);
        DWORD n=0;
        require(ReadFile(file.get(),data.data(),size.LowPart,&n,nullptr) && n==size.LowPart);
        return data;
    }
    void write(const wchar_t* leaf,const std::string& data) {
        auto final=dir+leaf;
        auto temp=final+L"."+std::to_wstring(GetCurrentProcessId())+L"."+std::to_wstring(GetTickCount64())+L".tmp";
        auto handle=checked(CreateFileW(temp.c_str(),GENERIC_WRITE,0,nullptr,CREATE_NEW,
            FILE_ATTRIBUTE_NORMAL|FILE_FLAG_OPEN_REPARSE_POINT,nullptr),false);
        DWORD n=0;
        bool ok=WriteFile(handle.get(),data.data(),DWORD(data.size()),&n,nullptr) &&
            n==data.size() && FlushFileBuffers(handle.get());
        handle.reset();
        if (!ok || !MoveFileExW(temp.c_str(),final.c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH)) {
            DeleteFileW(temp.c_str());
            throw std::runtime_error("Cannot replace player profile");
        }
    }
    std::string prefix() const { return "BEPF1:" BE_APP_ID ":"+id+":"; }
    void metadata(bool active) {
        write(L"\\player.json","{\"format\":\"be.profile/1\",\"applicationId\":\"" BE_APP_ID
            "\",\"playerId\":\""+id+"\",\"revision\":"+std::to_string(revision)+
            ",\"pid\":"+std::to_string(active ? GetCurrentProcessId() : 0)+"}");
    }
    static std::string digest(const std::string& data) {
        auto hash=AudioBank::digest(reinterpret_cast<const BYTE*>(data.data()),DWORD(data.size()));
        require(hash.size()==64);
        return hash;
    }
    void restore(ProjectSession& session) {
        if (!lock) return;
        session.playerTag=id=="p1" ? L"[p1] " : L"[p2] ";
        if (!syncMode.empty()) return;
        read(L"\\player.json",1024); // Metadata is derived, never authoritative.
        auto header=prefix();
        auto data=read(L"\\state.bin",be_snapshot::Limit+256);
        if (!data.empty()) {
            size_t start=header.size()+8;
            require(data.size()>start+64 && !data.compare(0,header.size(),header));
            auto checksum=data.substr(data.size()-64);
            data.resize(data.size()-64);
            require(digest(data)==checksum,"Player save checksum mismatch");
            auto ptr=reinterpret_cast<const BYTE*>(data.data());
            revision=AudioBank::u32(ptr+header.size());
            auto phase=AudioBank::u32(ptr+header.size()+4);
            require(revision>0 && revision<MAXDWORD && phase<360);
#ifdef BE_EDITOR_PLAY
            // Restoration only happens at startup, before any DLL is active.
            void* game=be_snapshot::restore(ptr+start,int32_t(data.size()-start),BE_PROFILE_SCHEMA);
#else
            void* game=BEGameRestore(ptr+start,int32_t(data.size()-start));
#endif
            require(game!=nullptr,"Incompatible player save; select another profile root");
            BEGameDestroy(session.code.game);
            session.code.game=game;
            session.phase=int(phase);
            require(session.speed(0)); // the current install or active BEP3 controls speed
        }
        require(session.code.profileSnapshot(session.code.game,nullptr,0)>0,"Session cannot be saved");
        metadata(true);
    }
    void save(ProjectSession& session) {
        if (!lock || !syncMode.empty()) return;
        int size=session.code.profileSnapshot(session.code.game,nullptr,0);
        require(size>0,"Session cannot be saved");
        std::string data=prefix();
        ++revision;
        data.append(reinterpret_cast<const char*>(&revision),4);
        data.append(reinterpret_cast<const char*>(&session.phase),4);
        size_t start=data.size();
        data.resize(start+size);
        require(session.code.profileSnapshot(session.code.game,reinterpret_cast<BYTE*>(data.data()+start),size)==size);
        data+=digest(data);
        write(L"\\state.bin",data);
        metadata(false);
    }
};
'@
