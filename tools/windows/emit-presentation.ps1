#requires -Version 7.7
# Appends the existing Win32 Player's BEPRES1 boundary. Only the bundled Wang
# interpreter module decodes the Timeline, Director and post settings.
param([Parameter(Mandatory)][string]$Unit,[System.Collections.IDictionary]$Presentation,[switch]$CoreOnly)
$ErrorActionPreference='Stop'
if($CoreOnly -eq [bool]$Presentation){throw 'Choose packaged Windows presentation options or the interpreter-only test boundary'}
if($Presentation){
    $uri=$null
    if($Presentation.applicationId -cnotmatch '\A[a-z][a-z0-9]{0,31}(?:\.[a-z][a-z0-9]{0,31}){2,}\z' -or
        $Presentation.applicationId.Length -gt 96 -or $Presentation.channel -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z' -or
        $Presentation.url -cnotmatch '\Ahttps://[^\x00-\x20\x7f\\?#]+\z' -or $Presentation.url.Length -gt 2048 -or
        ![uri]::TryCreate($Presentation.url,[UriKind]::Absolute,[ref]$uri) -or !$uri.Host -or $uri.UserInfo -or $uri.Query -or $uri.Fragment -or
        $Presentation.key -isnot [byte[]] -or $Presentation.key.Length -ne 91 -or
        ![Convert]::ToHexString($Presentation.key).StartsWith('3059301306072A8648CE3D020106082A8648CE3D03010703420004',[StringComparison]::Ordinal)){
        throw 'Invalid packaged Windows presentation trust settings'
    }
}
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

#define BE_PRESENTATION 1
#include <array>
#include <iterator>
#include <limits>

struct BePresentationFrame {
    bool active=false,finished=true;
    float camera[16]{};
    int32_t grade[9]{};
    uint32_t fadeColor=0;
    int32_t fadeOpacity=0;
    std::string caption;
};

// The render owner calls the bundled interpreter. Remote content only
// supplies UTF-8 document arguments to its narrow presentation exports.
class BePresentationRuntime {
    BeEmbed embed;
    uint64_t active=0;
    uint32_t revision=0;
    BePresentationFrame current,scratch;
    std::string language;

    static int32_t checkedWord(double value,int32_t low,int32_t high) {
        if (value<low || value>high || value!=std::floor(value))
            throw std::runtime_error("Invalid Wang presentation numeric result");
        return int32_t(value);
    }
    std::string readText(const char* method,uint64_t session) {
        const auto value=embed.call(method,{embed.handle(session)});
        if (value.kind!=WANG_KIND_STR || value.s_len>4096 || (value.s_len && !value.s))
            throw std::runtime_error("Invalid Wang presentation string");
        return value.s_len ? std::string(value.s,value.s_len) : std::string{};
    }
    void sample(uint64_t handle,int ticks,int signals,int64_t score,BePresentationFrame& frame) {
        std::array<double,19> numbers{};
        const auto count=embed.numbers("presentation_frame",{embed.handle(handle),embed.integer(ticks),
            embed.integer(signals),embed.integer(score),embed.text(language)},numbers.size(),
            [&](size_t i,double value){numbers[i]=value;});
        if (count!=numbers.size()) throw std::runtime_error("Invalid Wang presentation frame size");
        frame.finished=checkedWord(numbers[0],0,1)!=0;
        frame.fadeColor=uint32_t(checkedWord(numbers[1],0,0xffffff));
        frame.fadeOpacity=checkedWord(numbers[2],0,256);
        for (size_t i=0;i<16;++i) {
            if (std::abs(numbers[i+3])>(std::numeric_limits<float>::max)())
                throw std::runtime_error("Invalid Wang presentation camera matrix");
            frame.camera[i]=float(numbers[i+3]);
        }
        frame.caption=readText("presentation_caption",handle);
        frame.active=true;
    }
public:
    struct Prepared {
        BeEmbed& embed;
        uint64_t handle=0;
        BePresentationFrame frame;
        explicit Prepared(BeEmbed& owner) : embed(owner) {}
        Prepared(const Prepared&)=delete;
        ~Prepared(){embed.release(handle);}
    };
    ~BePresentationRuntime(){embed.release(active);}
    void load(const uint8_t* bytes,size_t size,const char* locale) {
        language=locale ? locale : "en";
        if (language!="zh-TW" && language!="zh-CN") language="en";
        embed.load(bytes,size);
        active=embed.start("presentation_create");
    }
    uint32_t version() const noexcept{return revision;}
    template<class Persist> bool accept(uint32_t version,const std::array<std::string,3>& docs,Persist persist) {
        if (!active || version<=revision) return false;
        Prepared candidate(embed);
        candidate.handle=embed.start("presentation_prepare",{embed.handle(active),embed.text(docs[0]),
            embed.text(docs[1]),embed.text(docs[2])});
        if (!readText("presentation_error",candidate.handle).empty()) return false;
        const std::array<int32_t,9> low={0,-128,0,0,0,0,0,0,0};
        const std::array<int32_t,9> high={1,128,512,256,256,256,255,256,1};
        const auto count=embed.numbers("presentation_grade",{embed.handle(candidate.handle)},9,
            [&](size_t i,double value){candidate.frame.grade[i]=checkedWord(value,low[i],high[i]);});
        if (count!=9) return false;
        sample(candidate.handle,0,0,0,candidate.frame);
        if (!persist()) return false;
        std::swap(active,candidate.handle);
        current=std::move(candidate.frame);
        revision=version;
        return true;
    }
    const BePresentationFrame& frame(int ticks,int signals,int64_t score) {
        if (!current.active || current.finished || ticks<=0 || ticks>8) return current;
        try {
            std::copy(std::begin(current.grade),std::end(current.grade),std::begin(scratch.grade));
            sample(active,ticks,signals&3,score,scratch);
            std::swap(current,scratch);
        } catch (...) {
            current.active=false;
            std::cerr<<"Presentation sampling failed at revision "<<revision<<'\n';
        }
        return current;
    }
};
'@
if($CoreOnly){return}

$url=(([uri]$Presentation.url).AbsoluteUri.TrimEnd('/').ToCharArray() | ForEach-Object { [int]$_ }) -join ','
$application=($Presentation.applicationId.ToCharArray() | ForEach-Object { [int]$_ }) -join ','
$channel=($Presentation.channel.ToCharArray() | ForEach-Object { [int]$_ }) -join ','
$key=$Presentation.key -join ','
Add-Content -LiteralPath $Unit -Encoding ascii -Value @"
static constexpr wchar_t bePresentationUrl[]={$url,0};
static constexpr char bePresentationApplication[]={$application,0};
static constexpr char bePresentationChannel[]={$channel,0};
static constexpr uint8_t bePresentationSpki[]={$key};
"@
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

#include <bcrypt.h>
#include <wincrypt.h>
#include <winhttp.h>
#include <shlobj.h>

using BePresentationDigest=std::array<uint8_t,32>;

class BePresentationTrust {
    BCRYPT_ALG_HANDLE hash=nullptr,curve=nullptr;
    BCRYPT_KEY_HANDLE key=nullptr;
public:
    BePresentationTrust() {
        if (BCryptOpenAlgorithmProvider(&hash,BCRYPT_SHA256_ALGORITHM,nullptr,0)!=0 ||
            BCryptOpenAlgorithmProvider(&curve,BCRYPT_ECDSA_P256_ALGORITHM,nullptr,0)!=0) return;
        std::array<uint8_t,sizeof(BCRYPT_ECCKEY_BLOB)+64> raw{};
        const BCRYPT_ECCKEY_BLOB descriptor{BCRYPT_ECDSA_PUBLIC_P256_MAGIC,32};
        std::memcpy(raw.data(),&descriptor,sizeof(descriptor));
        std::memcpy(raw.data()+sizeof(descriptor),bePresentationSpki+27,64);
        if (BCryptImportKeyPair(curve,nullptr,BCRYPT_ECCPUBLIC_BLOB,&key,raw.data(),ULONG(raw.size()),0)!=0)
            key=nullptr;
    }
    BePresentationTrust(const BePresentationTrust&)=delete;
    ~BePresentationTrust() {
        if (key) BCryptDestroyKey(key);
        if (curve) BCryptCloseAlgorithmProvider(curve,0);
        if (hash) BCryptCloseAlgorithmProvider(hash,0);
    }
    bool valid() const{return hash && key;}
    bool digest(const uint8_t* bytes,size_t count,BePresentationDigest& value) const {
        if (!hash || count>2u*1048576+8192u) return false;
        BCRYPT_HASH_HANDLE context=nullptr;
        if(BCryptCreateHash(hash,&context,nullptr,0,nullptr,0,0)!=0) return false;
        // CNG reads the input buffer. Its C signature predates const input.
        const bool ok=BCryptHashData(context,const_cast<PUCHAR>(bytes),ULONG(count),0)==0 &&
            BCryptFinishHash(context,value.data(),ULONG(value.size()),0)==0;
        BCryptDestroyHash(context);
        return ok;
    }
    bool verify(const std::string& scope,const std::string& encoded) const {
        if (!key || encoded.size()!=88 || encoded[86]!='=' || encoded[87]!='=' ||
            std::string("AQgw").find(encoded[85])==std::string::npos ||
            encoded.find_first_not_of("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/",0)<86)
            return false;
        std::array<BYTE,64> signature{};
        DWORD length=DWORD(signature.size());
        BePresentationDigest message{};
        return CryptStringToBinaryA(encoded.data(),DWORD(encoded.size()),CRYPT_STRING_BASE64|CRYPT_STRING_STRICT,
            signature.data(),&length,nullptr,nullptr) && length==signature.size() &&
            digest(reinterpret_cast<const uint8_t*>(scope.data()),scope.size(),message) &&
            BCryptVerifySignature(key,nullptr,message.data(),ULONG(message.size()),
                signature.data(),ULONG(signature.size()),0)==0;
    }
};

static std::string bePresentationHex(const BePresentationDigest& bytes) {
    static constexpr char digits[]="0123456789abcdef";
    std::string text(bytes.size()*2,'0');
    for (size_t i=0;i<bytes.size();++i) {
        text[2*i]=digits[bytes[i]>>4];
        text[2*i+1]=digits[bytes[i]&15];
    }
    return text;
}

struct BePresentationHead {
    uint32_t revision=0;
    std::array<size_t,3> sizes{};
    std::array<std::string,3> hashes;
};

static uint32_t bePresentationPositive(const std::string& text,uint32_t limit) {
    if (text.empty() || text.size()>10 || text[0]=='0') return 0;
    uint64_t result=0;
    for (const char ch:text) {
        if (ch<'0' || ch>'9') return 0;
        result=result*10+uint64_t(ch-'0');
    }
    return result<=limit ? uint32_t(result) : 0;
}

static bool bePresentationHead(const BePresentationTrust& trust,const std::string& text,BePresentationHead& head) {
    if (text.empty() || text.size()>512) return false;
    std::array<std::string,10> parts;
    size_t begin=0;
    for (size_t i=0;i<parts.size();++i) {
        const auto end=text.find(':',begin);
        if ((end==std::string::npos)!=(i+1==parts.size())) return false;
        parts[i]=text.substr(begin,end==std::string::npos ? end : end-begin);
        if (end!=std::string::npos) begin=end+1;
    }
    if (parts[0]!="BEPRES1" || parts[1]!=bePresentationChannel) return false;
    head.revision=bePresentationPositive(parts[2],0x7fff'ffff);
    if (!head.revision) return false;
    for (size_t i=0;i<3;++i) {
        head.sizes[i]=bePresentationPositive(parts[3+i*2],i==2 ? 4096 : 1048576);
        head.hashes[i]=std::move(parts[4+i*2]);
        if (!head.sizes[i] || head.hashes[i].size()!=64 ||
            head.hashes[i].find_first_not_of("0123456789abcdef")!=std::string::npos) return false;
    }
    const auto domain=std::string("BEP1:")+bePresentationApplication+":"+text.substr(0,begin-1);
    return trust.verify(domain,parts[9]);
}

struct BePresentationOffer {
    std::string head;
    std::array<std::string,3> documents;
};

static bool bePresentationDocuments(const BePresentationTrust& trust,const BePresentationHead& head,
        const BePresentationOffer& offer) {
    for (size_t i=0;i<3;++i) {
        const auto& text=offer.documents[i];
        if (text.size()!=head.sizes[i] || text.find('\0')!=std::string::npos ||
            !MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,text.data(),int(text.size()),nullptr,0))
            return false;
        BePresentationDigest digest{};
        if (!trust.digest(reinterpret_cast<const uint8_t*>(text.data()),text.size(),digest) ||
            bePresentationHex(digest)!=head.hashes[i]) return false;
    }
    return true;
}

class BePresentationInternet {
    HINTERNET handle;
public:
    explicit BePresentationInternet(HINTERNET value):handle(value){}
    BePresentationInternet(const BePresentationInternet&)=delete;
    ~BePresentationInternet(){if(handle) WinHttpCloseHandle(handle);}
    HINTERNET get() const{return handle;}
};

static std::string bePresentationDownload(const std::wstring& leaf,size_t maximum,const std::atomic<bool>& stop,
        const std::chrono::steady_clock::time_point deadline) {
    const auto expired=[&]{return stop.load() || std::chrono::steady_clock::now()>=deadline;};
    if(expired()) return {};
    const auto url=std::wstring(bePresentationUrl)+L"/"+leaf;
    URL_COMPONENTS pieces{};
    pieces.dwStructSize=sizeof(pieces);
    pieces.dwSchemeLength=pieces.dwHostNameLength=pieces.dwUrlPathLength=pieces.dwExtraInfoLength=
        pieces.dwUserNameLength=pieces.dwPasswordLength=DWORD(-1);
    if(!WinHttpCrackUrl(url.c_str(),DWORD(url.size()),ICU_REJECT_USERPWD,&pieces) ||
        pieces.nScheme!=INTERNET_SCHEME_HTTPS || !pieces.dwHostNameLength || !pieces.dwUrlPathLength ||
        pieces.dwExtraInfoLength || pieces.dwUserNameLength || pieces.dwPasswordLength) return {};
    const std::wstring host(pieces.lpszHostName,pieces.dwHostNameLength),path(pieces.lpszUrlPath,pieces.dwUrlPathLength);
    BePresentationInternet internet(WinHttpOpen(L"BlackEngine-Presentation/1",WINHTTP_ACCESS_TYPE_NO_PROXY,
        WINHTTP_NO_PROXY_NAME,WINHTTP_NO_PROXY_BYPASS,0));
    if(!internet.get() || !WinHttpSetTimeouts(internet.get(),4000,4000,4000,4000) || expired()) return {};
    BePresentationInternet connection(WinHttpConnect(internet.get(),host.c_str(),pieces.nPort,0));
    if(!connection.get() || expired()) return {};
    BePresentationInternet request(WinHttpOpenRequest(connection.get(),L"GET",path.c_str(),nullptr,WINHTTP_NO_REFERER,
        WINHTTP_DEFAULT_ACCEPT_TYPES,WINHTTP_FLAG_SECURE));
    if(!request.get() || expired()) return {};
    DWORD disabled=WINHTTP_DISABLE_COOKIES|WINHTTP_DISABLE_AUTHENTICATION|WINHTTP_DISABLE_REDIRECTS;
    DWORD autoLogon=WINHTTP_AUTOLOGON_SECURITY_LEVEL_HIGH,redirect=WINHTTP_OPTION_REDIRECT_POLICY_NEVER,headers=32768;
    if(!WinHttpSetOption(request.get(),WINHTTP_OPTION_DISABLE_FEATURE,&disabled,sizeof(disabled)) ||
        !WinHttpSetOption(request.get(),WINHTTP_OPTION_AUTOLOGON_POLICY,&autoLogon,sizeof(autoLogon)) ||
        !WinHttpSetOption(request.get(),WINHTTP_OPTION_REDIRECT_POLICY,&redirect,sizeof(redirect)) ||
        !WinHttpSetOption(request.get(),WINHTTP_OPTION_MAX_RESPONSE_HEADER_SIZE,&headers,sizeof(headers)) ||
        !WinHttpSendRequest(request.get(),WINHTTP_NO_ADDITIONAL_HEADERS,0,WINHTTP_NO_REQUEST_DATA,0,0,0) ||
        expired() || !WinHttpReceiveResponse(request.get(),nullptr)) return {};
    DWORD status=0,length=sizeof(status);
    if(!WinHttpQueryHeaders(request.get(),WINHTTP_QUERY_STATUS_CODE|WINHTTP_QUERY_FLAG_NUMBER,
        WINHTTP_HEADER_NAME_BY_INDEX,&status,&length,WINHTTP_NO_HEADER_INDEX) || status!=200) return {};
    std::array<char,16384> buffer{};
    std::string body;
    while(!expired()) {
        DWORD count=0;
        if(!WinHttpReadData(request.get(),buffer.data(),DWORD(buffer.size()),&count) || count>buffer.size() ||
            count>maximum-body.size() || expired()) return {};
        if(!count) return body;
        body.append(buffer.data(),count);
    }
    return {};
}

class BePresentationFile {
    HANDLE handle=INVALID_HANDLE_VALUE;
public:
    BePresentationFile()=default;
    explicit BePresentationFile(HANDLE h):handle(h){}
    BePresentationFile(const BePresentationFile&)=delete;
    ~BePresentationFile(){close();}
    HANDLE get() const{return handle;}
    bool close(){
        if(handle==INVALID_HANDLE_VALUE) return true;
        const auto old=handle;
        handle=INVALID_HANDLE_VALUE;
        return CloseHandle(old)!=0;
    }
    void take(BePresentationFile& other){close();std::swap(handle,other.handle);}
    bool regular() const {
        FILE_ATTRIBUTE_TAG_INFO info{};
        return handle!=INVALID_HANDLE_VALUE && GetFileType(handle)==FILE_TYPE_DISK &&
            GetFileInformationByHandleEx(handle,FileAttributeTagInfo,&info,sizeof(info)) &&
            !(info.FileAttributes&(FILE_ATTRIBUTE_DIRECTORY|FILE_ATTRIBUTE_REPARSE_POINT));
    }
};

static std::wstring bePresentationDirectory(const BePresentationTrust& trust) {
    const HRESULT com=CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
    if(FAILED(com) && com!=RPC_E_CHANGED_MODE) throw std::runtime_error("Cannot open Windows presentation state");
    struct ComLease {bool release; ~ComLease(){if(release) CoUninitialize();}} apartment{SUCCEEDED(com)};
    PWSTR location=nullptr;
    struct Release {PWSTR& p; ~Release(){CoTaskMemFree(p);}} release{location};
    if(FAILED(SHGetKnownFolderPath(FOLDERID_LocalAppData,0,nullptr,&location)) || !location || !*location)
        throw std::runtime_error("Windows LocalAppData unavailable for presentation");
    auto scope=std::string("BEPRES1:")+bePresentationApplication+":"+bePresentationChannel+":";
    scope.append(reinterpret_cast<const char*>(bePresentationSpki),sizeof(bePresentationSpki));
    BePresentationDigest key{};
    if(!trust.digest(reinterpret_cast<const uint8_t*>(scope.data()),scope.size(),key))
        throw std::runtime_error("Cannot bind the presentation cache to its publisher");
    const auto hex=bePresentationHex(key);
    const std::wstring names[]={L"BlackEngine",L"Presentation",L"feed-"+std::wstring(hex.begin(),hex.end())};
    std::wstring directory(location);
    const auto root=GetFileAttributesW(directory.c_str());
    if(root==INVALID_FILE_ATTRIBUTES || !(root&FILE_ATTRIBUTE_DIRECTORY) || (root&FILE_ATTRIBUTE_REPARSE_POINT))
        throw std::runtime_error("Invalid Windows LocalAppData directory");
    for(const auto& name:names) {
        directory.append(L"\\").append(name);
        if(!CreateDirectoryW(directory.c_str(),nullptr) && GetLastError()!=ERROR_ALREADY_EXISTS)
            throw std::runtime_error("Cannot create Windows presentation state directory");
        const auto attributes=GetFileAttributesW(directory.c_str());
        if(attributes==INVALID_FILE_ATTRIBUTES || !(attributes&FILE_ATTRIBUTE_DIRECTORY) ||
            (attributes&FILE_ATTRIBUTE_REPARSE_POINT) || directory.size()>30000)
            throw std::runtime_error("Invalid Windows presentation state directory");
    }
    return directory;
}

// One bounded, self-authenticating receipt. An interrupted write leaves the
// previous generation selected. The writer holds the channel lock from load
// to shutdown, including while it reads the initially accepted revision.
static constexpr char bePresentationReceiptMagic[]="BEPWIN1";
static constexpr size_t bePresentationReceiptLimit=7+16+512+2u*1048576u+4096u;

static std::vector<uint8_t> bePresentationReadReceipt(const std::wstring& path) {
    const auto handle=CreateFileW(path.c_str(),GENERIC_READ,FILE_SHARE_READ|FILE_SHARE_WRITE|FILE_SHARE_DELETE,
        nullptr,OPEN_EXISTING,FILE_FLAG_OPEN_REPARSE_POINT,nullptr);
    if(handle==INVALID_HANDLE_VALUE && GetLastError()==ERROR_FILE_NOT_FOUND) return {};
    BePresentationFile file(handle);
    LARGE_INTEGER size{};
    if(!file.regular() || !GetFileSizeEx(file.get(),&size) || size.QuadPart<23 ||
        uint64_t(size.QuadPart)>bePresentationReceiptLimit)
        throw std::runtime_error("Invalid Windows presentation receipt");
    std::vector<uint8_t> contents(size_t(size.QuadPart),0);
    DWORD read=0;
    if(!ReadFile(file.get(),contents.data(),DWORD(contents.size()),&read,nullptr) || read!=contents.size())
        throw std::runtime_error("Cannot read Windows presentation receipt");
    return contents;
}

static bool bePresentationReadOffer(const std::vector<uint8_t>& receipt,BePresentationOffer& offer) {
    constexpr size_t magic=sizeof(bePresentationReceiptMagic)-1;
    if(receipt.size()<magic+16 || std::memcmp(receipt.data(),bePresentationReceiptMagic,magic)!=0) return false;
    std::array<std::string*,4> fields={&offer.head,&offer.documents[0],&offer.documents[1],&offer.documents[2]};
    const size_t caps[]={512,1048576,1048576,4096};
    size_t at=magic+16;
    for(size_t i=0;i<fields.size();++i){
        const auto p=receipt.data()+magic+i*4;
        const auto count=uint32_t(p[0])|(uint32_t(p[1])<<8)|(uint32_t(p[2])<<16)|(uint32_t(p[3])<<24);
        if(!count || count>caps[i] || count>receipt.size()-at) return false;
        fields[i]->assign(reinterpret_cast<const char*>(receipt.data()+at),count);
        at+=count;
    }
    return at==receipt.size();
}

static bool bePresentationPersist(const std::wstring& path,const BePresentationOffer& offer) {
    std::vector<uint8_t> receipt(bePresentationReceiptMagic,
        bePresentationReceiptMagic+sizeof(bePresentationReceiptMagic)-1);
    const std::array<const std::string*,4> fields={&offer.head,&offer.documents[0],&offer.documents[1],&offer.documents[2]};
    for(const auto* field:fields) {
        const auto length=uint32_t(field->size());
        for(int i=0;i<4;++i) receipt.push_back(uint8_t(length>>(i*8)));
    }
    for(const auto* field:fields) receipt.insert(receipt.end(),field->begin(),field->end());
    if(receipt.size()>bePresentationReceiptLimit) return false;
    for(unsigned i=0;i<16;++i) {
        const auto temp=path+L".tmp-"+std::to_wstring(GetCurrentProcessId())+L"-"+
            std::to_wstring(GetTickCount64())+L"-"+std::to_wstring(i);
        BePresentationFile output(CreateFileW(temp.c_str(),GENERIC_WRITE,0,nullptr,CREATE_NEW,
            FILE_ATTRIBUTE_NORMAL|FILE_FLAG_OPEN_REPARSE_POINT,nullptr));
        if(output.get()==INVALID_HANDLE_VALUE) {
            if(GetLastError()==ERROR_FILE_EXISTS) continue;
            return false;
        }
        DWORD wrote=0;
        bool ok=output.regular() && WriteFile(output.get(),receipt.data(),DWORD(receipt.size()),&wrote,nullptr) &&
            wrote==receipt.size() && FlushFileBuffers(output.get());
        if(!output.close()) ok=false;
        if(ok && MoveFileExW(temp.c_str(),path.c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH))
            return true;
        DeleteFileW(temp.c_str());
        return false;
    }
    return false;
}

class BeWindowsPresentation {
    BePresentationRuntime runtime;
    BePresentationTrust trust;
    BePresentationFile lease;
    std::wstring receipt;
    std::atomic<uint32_t> floor{0};
    std::atomic<bool> stop{false};
    std::thread worker;
    std::mutex handoff;
    std::condition_variable wake;
    BePresentationOffer pending;

    void receive(){
        BePresentationTrust verifier;
        for(;;) {
            if(stop.load()) return;
            try {
                const auto deadline=std::chrono::steady_clock::now()+std::chrono::seconds(25);
                BePresentationOffer offer;
                offer.head=bePresentationDownload(L"presentation.txt",512,stop,deadline);
                BePresentationHead head;
                if(bePresentationHead(verifier,offer.head,head) && head.revision>floor.load()){
                    for(size_t i=0;i<3 && !stop.load();++i){
                        std::wstring leaf(head.hashes[i].begin(),head.hashes[i].end());
                        offer.documents[i]=bePresentationDownload(leaf+L".bepres",head.sizes[i],stop,deadline);
                        if(offer.documents[i].size()!=head.sizes[i]) break;
                    }
                    if(!stop.load() && bePresentationDocuments(verifier,head,offer)) {
                        std::lock_guard<std::mutex> guard(handoff);
                        pending=std::move(offer);
                    }
                }
            } catch(...) {
                // Network and parsing failures must never replace the rendered state.
            }
            std::unique_lock<std::mutex> guard(handoff);
            wake.wait_for(guard,std::chrono::minutes(1),[this]{return stop.load();});
        }
    }
    bool accept(const BePresentationOffer& offer,bool persist){
        BePresentationHead head;
        if(!bePresentationHead(trust,offer.head,head) || head.revision<=runtime.version() ||
            !bePresentationDocuments(trust,head,offer)) return false;
        if(!runtime.accept(head.revision,offer.documents,[&]{
            return !persist || (lease.regular() && bePresentationPersist(receipt,offer));
        })) return false;
        floor.store(head.revision);
        std::cerr<<"Presentation accepted revision "<<head.revision<<'\n';
        return true;
    }
public:
    ~BeWindowsPresentation(){
        {std::lock_guard<std::mutex> guard(handoff);stop.store(true);}
        wake.notify_one();
        if(worker.joinable()) worker.join();
    }
    void load(bool online,const char* language) {
        if(!trust.valid()) throw std::runtime_error("Windows presentation verification unavailable");
        beLoadResource(runtime,315,language);
        try {
            const auto directory=bePresentationDirectory(trust);
            receipt=directory+L"\\accepted";
            const auto lockPath=directory+L"\\channel.lock";
            BePresentationFile candidate(CreateFileW(lockPath.c_str(),GENERIC_READ|GENERIC_WRITE,0,nullptr,
                OPEN_ALWAYS,FILE_ATTRIBUTE_NORMAL|FILE_FLAG_OPEN_REPARSE_POINT,nullptr));
            if(candidate.regular()) lease.take(candidate);
            const auto accepted=bePresentationReadReceipt(receipt);
            if(!accepted.empty()){
                BePresentationOffer offer;
                if(!bePresentationReadOffer(accepted,offer) || !accept(offer,false)){
                    lease.close();
                    std::cerr<<"Windows presentation receipt rejected; updates unavailable\n";
                    return;
                }
            }
            if(online && lease.regular()) worker=std::thread([this]{receive();});
        } catch(const std::exception& error) {
            lease.close();
            std::cerr<<"Windows presentation updates unavailable: "<<error.what()<<'\n';
        }
    }
    const BePresentationFrame& frame(int ticks,int signals,int64_t score){
        if(ticks>0 && ticks<=8){
            BePresentationOffer offer;
            {
                std::unique_lock<std::mutex> guard(handoff,std::try_to_lock);
                if(guard) std::swap(offer,pending);
            }
            if(!offer.head.empty()){
                try {
                    if(!accept(offer,true)) std::cerr<<"Windows presentation candidate rejected\n";
                } catch(const std::exception& error) {
                    std::cerr<<"Windows presentation candidate rejected: "<<error.what()<<'\n';
                }
            }
        }
        return runtime.frame(ticks,signals,score);
    }
};
'@
