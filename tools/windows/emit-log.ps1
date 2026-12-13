# Bounded, best effort Win32 diagnostics. Never log paths, arguments, keys
# or project content. No per-frame polling and no logging in frame benchmarks.
param([Parameter(Mandatory)][string]$Unit)
$ErrorActionPreference='Stop'
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

struct PlayerJournal {
#ifdef BE_FRAME_COUNT
    void begin() {}
    void record(const char*,int=0,const unsigned char* = nullptr) {}
#else
    using Handle=std::unique_ptr<void,decltype(&CloseHandle)>;
    std::wstring folder;
    std::vector<Handle> pins;
    static constexpr DWORD Limit=5u*1024u*1024u;
    static bool regular(HANDLE handle,BY_HANDLE_FILE_INFORMATION& meta) {
        return handle!=INVALID_HANDLE_VALUE && GetFileType(handle)==FILE_TYPE_DISK &&
            GetFileInformationByHandle(handle,&meta) && meta.nNumberOfLinks==1 &&
            !(meta.dwFileAttributes&(FILE_ATTRIBUTE_DIRECTORY|FILE_ATTRIBUTE_REPARSE_POINT));
    }
    void begin() noexcept try {
        wchar_t buffer[32768];
        DWORD n=GetEnvironmentVariableW(L"LOCALAPPDATA",buffer,32768);
        if (n<4 || n>=32768 || buffer[1]!=L':' || buffer[2]!=L'\\') return;
        std::wstring path=std::wstring(buffer)+BE_LOG_SUFFIX;
        if (GetDriveTypeW(path.substr(0,3).c_str())!=DRIVE_FIXED) return;
        std::vector<Handle> held;
        for (size_t i=3;;) {
            size_t end=path.find(L'\\',i);
            auto piece=path.substr(i,end-i);
            if (!piece.empty()) {
                if (piece.back()==L'.' || piece.back()==L' ' || piece.find(L':')!=std::wstring::npos) return;
                auto prefix=path.substr(0,end);
                // Never create the arbitrary root supplied via LOCALAPPDATA.
                if (i>n) {
                    if (!CreateDirectoryW(prefix.c_str(),nullptr) && GetLastError()!=ERROR_ALREADY_EXISTS) return;
                }
                HANDLE raw=CreateFileW(prefix.c_str(),FILE_READ_ATTRIBUTES,FILE_SHARE_READ|FILE_SHARE_WRITE,
                    nullptr,OPEN_EXISTING,FILE_FLAG_BACKUP_SEMANTICS|FILE_FLAG_OPEN_REPARSE_POINT,nullptr);
                if (raw==INVALID_HANDLE_VALUE) return;
                Handle holder(raw,&CloseHandle);
                BY_HANDLE_FILE_INFORMATION info{};
                if (!GetFileInformationByHandle(raw,&info) ||
                    (info.dwFileAttributes&(FILE_ATTRIBUTE_DIRECTORY|FILE_ATTRIBUTE_REPARSE_POINT))!=FILE_ATTRIBUTE_DIRECTORY) return;
                held.push_back(std::move(holder));
            }
            if (end==std::wstring::npos) break;
            i=end+1;
        }
        pins=std::move(held);
        folder=path+L"\\";
        record("start");
    } catch (...) {}
    std::wstring path(int n) const {
        return folder+(n ? L"player."+std::to_wstring(n)+L".log" : std::wstring(L"player.log"));
    }
    void record(const char* event,int value=0,const unsigned char* detail=nullptr) noexcept try {
        if (folder.empty()) return;
        // Avoid interleaving rotations between ordinary concurrent launches.
        // Profile accounts are already in separate folders.
        Handle lock(CreateFileW((folder+L"writer.lock").c_str(),GENERIC_WRITE|FILE_READ_ATTRIBUTES,0,nullptr,OPEN_ALWAYS,
            FILE_FLAG_OPEN_REPARSE_POINT,nullptr),&CloseHandle);
        BY_HANDLE_FILE_INFORMATION info{};
        if (!regular(lock.get(),info)) return;
        SYSTEMTIME now{};
        GetLocalTime(&now);
        char gpu[128]{},line[320];
        if (detail) for (size_t i=0;i<sizeof(gpu)-1 && detail[i];++i)
            gpu[i]=(detail[i]>=32 && detail[i]<=126) ? char(detail[i]) : '?';
        int bytes=sprintf_s(line,"%04d-%02d-%02d %02d:%02d:%02d.%03d pid=%lu event=%s value=%d%s%s\r\n",
            now.wYear,now.wMonth,now.wDay,now.wHour,now.wMinute,now.wSecond,now.wMilliseconds,
            GetCurrentProcessId(),event,value,gpu[0] ? " renderer=" : "",gpu);
        if (bytes<=0) return;
        auto open=[&](DWORD mode) {
            return CreateFileW(path(0).c_str(),FILE_APPEND_DATA|FILE_READ_ATTRIBUTES,FILE_SHARE_READ,
                nullptr,mode,FILE_FLAG_OPEN_REPARSE_POINT,nullptr);
        };
        Handle file(open(OPEN_ALWAYS),&CloseHandle);
        if (!regular(file.get(),info)) return;
        SYSTEMTIME utc{},date{};
        if (!FileTimeToSystemTime(&info.ftLastWriteTime,&utc) ||
            !SystemTimeToTzSpecificLocalTime(nullptr,&utc,&date)) return;
        bool newDay=now.wYear!=date.wYear || now.wMonth!=date.wMonth || now.wDay!=date.wDay;
        if (info.nFileSizeHigh || info.nFileSizeLow>Limit-DWORD(bytes) || (newDay && info.nFileSizeLow)) {
            file.reset();
            for (int i=7;i>=1;--i) {
                if (!MoveFileExW(path(i-1).c_str(),path(i).c_str(),MOVEFILE_REPLACE_EXISTING) &&
                    GetLastError()!=ERROR_FILE_NOT_FOUND) return;
            }
            file.reset(open(CREATE_NEW));
            if (!regular(file.get(),info)) return;
        }
        DWORD written=0;
        WriteFile(file.get(),line,DWORD(bytes),&written,nullptr);
    } catch (...) {}
#endif
};
static PlayerJournal playerJournal;
'@
