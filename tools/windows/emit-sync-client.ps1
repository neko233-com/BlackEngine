# Append the opt-in, loopback-only Windows transport to a temporary host.
param([Parameter(Mandatory)][string]$Unit)
$ErrorActionPreference='Stop'
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

#include <windows.h>
#include <winhttp.h>
#include <atomic>
#include <cstdint>
#include <cstring>
#include <memory>
#include <stdexcept>
#include <string>
#include <thread>
#pragma comment(lib,"winhttp.lib")

struct BeSyncClient final {
    struct Packet {
        int tick=0,p1=0,p2=0;
        int32_t state[69]{};
        bool hold=false;
    };
private:
    struct Event {
        HANDLE h=CreateEventW(nullptr,FALSE,FALSE,nullptr);
        Event(){ if (!h) throw std::runtime_error("sync: event creation failed"); }
        Event(const Event&)=delete;
        ~Event(){ CloseHandle(h); }
        void signal() noexcept { SetEvent(h); }
    };
    // One producer/consumer in each direction. The UI never calls WinHTTP,
    // waits for a server, or reads data still owned by the network worker.
    struct Mail {
        Event stop,done,sendNow,consumed;
        std::atomic<bool> online{false},inFull{false},outFull{false};
        std::atomic<const char*> error{nullptr};
        Packet in,out;
        const std::string mode,room,seat;
        const unsigned short port;
        Mail(const std::string& m,const std::string& r,const std::string& s,unsigned short p)
            :mode(m),room(r),seat(s),port(p){}
    };
    std::shared_ptr<Mail> mail;
    struct Internet {
        HINTERNET h;
        explicit Internet(HINTERNET handle):h(handle) {
            if (!h) throw "sync: connection failed";
        }
        Internet(const Internet&)=delete;
        ~Internet(){ WinHttpCloseHandle(h); }
    };
    // Closing an asynchronous WinHTTP handle cancels pending I/O but its
    // callback can run later. Keep both buffers alive through HANDLE_CLOSING.
    struct IO {
        Event complete,received,failed;
        std::shared_ptr<IO> pin;
        WINHTTP_WEB_SOCKET_STATUS packet{};
        char bytes[4097]{};
        std::string sending;
        static void CALLBACK notify(HINTERNET,DWORD_PTR ctx,DWORD status,void* info,DWORD n) noexcept {
            if (!ctx) return;
            auto* io=reinterpret_cast<IO*>(ctx);
            switch (status) {
            case WINHTTP_CALLBACK_STATUS_HANDLE_CLOSING:
                io->pin.reset();
                break;
            case WINHTTP_CALLBACK_STATUS_REQUEST_ERROR:
                io->failed.signal();
                break;
            case WINHTTP_CALLBACK_STATUS_SENDREQUEST_COMPLETE:
            case WINHTTP_CALLBACK_STATUS_HEADERS_AVAILABLE:
            case WINHTTP_CALLBACK_STATUS_WRITE_COMPLETE:
                io->complete.signal();
                break;
            case WINHTTP_CALLBACK_STATUS_READ_COMPLETE:
                if (!info || n<sizeof(io->packet)) { io->failed.signal(); break; }
                std::memcpy(&io->packet,info,sizeof(io->packet));
                io->received.signal();
                break;
            }
        }
        static void attach(HINTERNET h,const std::shared_ptr<IO>& io) {
            auto ctx=reinterpret_cast<DWORD_PTR>(io.get());
            if (!WinHttpSetOption(h,WINHTTP_OPTION_CONTEXT_VALUE,&ctx,sizeof(ctx)) ||
                WinHttpSetStatusCallback(h,notify,WINHTTP_CALLBACK_FLAG_ALL_COMPLETIONS|WINHTTP_CALLBACK_FLAG_HANDLES,0)
                    ==WINHTTP_INVALID_STATUS_CALLBACK) throw "sync: notification setup failed";
            io->pin=io;
        }
        void wait(Mail& m) {
            HANDLE events[]={m.stop.h,failed.h,complete.h};
            auto r=WaitForMultipleObjects(3,events,FALSE,20000);
            if (r==WAIT_TIMEOUT) throw "sync: timeout";
            if (r!=WAIT_OBJECT_0+2) throw "sync: disconnected";
        }
        void write(Mail& m,HINTERNET socket,std::string text) {
            sending=std::move(text);
            auto err=WinHttpWebSocketSend(socket,WINHTTP_WEB_SOCKET_UTF8_MESSAGE_BUFFER_TYPE,
                                         sending.data(),DWORD(sending.size()));
            if (err && err!=ERROR_IO_PENDING) throw "sync: disconnected";
            wait(m);
        }
    };

    // serve-sync.ps1 emits compact, ordered JSON. Accept exactly its integer
    // grammar (including INT32_MIN), with no dynamic keys, floats or tails.
    struct Reader {
        const char* p;
        const char* end;
        void expect(const char* token) {
            size_t n=std::strlen(token);
            if (size_t(end-p)<n || std::memcmp(p,token,n)) throw "sync: invalid packet";
            p+=n;
        }
        int32_t integer() {
            bool neg=p<end && *p=='-';
            if (neg) ++p;
            if (p==end || *p<'0' || *p>'9') throw "sync: invalid packet";
            if (*p=='0') {
                if (neg) throw "sync: invalid packet";
                ++p;
                return 0;
            }
            int64_t value=0;
            do {
                value=value*10+(*p++-'0');
                if (value>2147483647LL+int(neg)) throw "sync: invalid packet";
            } while (p!=end && *p>='0' && *p<='9');
            return int32_t(neg ? -value : value);
        }
    };
    static Packet decode(bool frame,const std::string& text) {
        Reader r{text.data(),text.data()+text.size()};
        Packet result;
        result.hold=text.find(R"({"op":"hold",)")==0;
        if (result.hold) r.expect(R"({"op":"hold","tick":)");
        else r.expect(frame ? R"({"op":"frame","tick":)" : R"({"op":"state","tick":)");
        result.tick=r.integer();
        if (result.hold) {
            if (result.tick<0) throw "sync: invalid tick";
            r.expect("}");
            if (r.p!=r.end) throw "sync: invalid packet";
            return result;
        }
        if (result.tick<1) throw "sync: invalid tick";
        if (frame) {
            r.expect(R"(,"p1":)"); result.p1=r.integer();
            r.expect(R"(,"p2":)"); result.p2=r.integer();
            if (unsigned(result.p1)>255 || unsigned(result.p2)>255) throw "sync: invalid buttons";
        } else {
            r.expect(R"(,"state":[)");
            for (int i=0;i<69;++i) {
                if (i) r.expect(",");
                result.state[i]=r.integer();
            }
            r.expect("]");
        }
        r.expect("}");
        if (r.p!=r.end) throw "sync: invalid packet";
        return result;
    }
    static std::string encode(const Mail& m,const Packet& p) {
        if (p.hold) return R"({"op":"hold","tick":)"+std::to_string(p.tick)+"}";
        if (m.mode=="frame")
            return R"({"op":"input","tick":)"+std::to_string(p.tick)+R"(,"buttons":)"+
                std::to_string(m.seat=="p1"?p.p1:p.p2)+"}";
        std::string s=R"({"op":"state","tick":)"+std::to_string(p.tick)+R"(,"state":[)";
        for (int i=0;i<69;++i) {
            if (i) s+=',';
            s+=std::to_string(p.state[i]);
        }
        return s+"]}";
    }
    static void run(Mail& m) {
        Internet session(WinHttpOpen(L"BlackEngine-Local/1",WINHTTP_ACCESS_TYPE_NO_PROXY,
            WINHTTP_NO_PROXY_NAME,WINHTTP_NO_PROXY_BYPASS,WINHTTP_FLAG_ASYNC));
        if (!WinHttpSetTimeouts(session.h,5000,5000,20000,20000)) throw "sync: timeout setup failed";
        Internet connection(WinHttpConnect(session.h,L"127.0.0.1",m.port,0));
        const auto io=std::make_shared<IO>();
        HINTERNET upgraded=nullptr;
        {
            auto handshake=std::make_shared<IO>();
            Internet request(WinHttpOpenRequest(connection.h,L"GET",L"/sync",nullptr,
                WINHTTP_NO_REFERER,WINHTTP_DEFAULT_ACCEPT_TYPES,0));
            DWORD off=WINHTTP_DISABLE_COOKIES|WINHTTP_DISABLE_REDIRECTS|WINHTTP_DISABLE_AUTHENTICATION;
            DWORD never=WINHTTP_OPTION_REDIRECT_POLICY_NEVER;
            if (!WinHttpSetOption(request.h,WINHTTP_OPTION_DISABLE_FEATURE,&off,sizeof(off)) ||
                !WinHttpSetOption(request.h,WINHTTP_OPTION_REDIRECT_POLICY,&never,sizeof(never)) ||
                !WinHttpSetOption(request.h,WINHTTP_OPTION_UPGRADE_TO_WEB_SOCKET,nullptr,0))
                throw "sync: request setup failed";
            IO::attach(request.h,handshake);
            if (!WinHttpSendRequest(request.h,WINHTTP_NO_ADDITIONAL_HEADERS,0,WINHTTP_NO_REQUEST_DATA,0,0,
                    reinterpret_cast<DWORD_PTR>(handshake.get()))) throw "sync: connection failed";
            handshake->wait(m);
            if (!WinHttpReceiveResponse(request.h,nullptr)) throw "sync: handshake failed";
            handshake->wait(m);
            DWORD code=0,size=sizeof(code);
            if (!WinHttpQueryHeaders(request.h,WINHTTP_QUERY_STATUS_CODE|WINHTTP_QUERY_FLAG_NUMBER,
                    WINHTTP_HEADER_NAME_BY_INDEX,&code,&size,WINHTTP_NO_HEADER_INDEX) || code!=101)
                throw "sync: upgrade refused";
            upgraded=WinHttpWebSocketCompleteUpgrade(request.h,reinterpret_cast<DWORD_PTR>(io.get()));
        }
        Internet ws(upgraded);
        IO::attach(ws.h,io);
        const auto fields=R"(,"room":")"+m.room+R"(","seat":")"+m.seat+R"(","mode":")"+m.mode+R"("})";
        io->write(m,ws.h,R"({"op":"join")"+fields);
        bool joined=false,reading=false;
        DWORD used=0;
        auto deadline=GetTickCount64()+20000;
        for (;;) {
            // Do not issue another read while a state is waiting for the
            // slower renderer. Let the socket provide ordered backpressure.
            if (!reading && !m.inFull.load()) {
                auto err=WinHttpWebSocketReceive(ws.h,io->bytes+used,DWORD(sizeof(io->bytes)-used),nullptr,nullptr);
                if (err && err!=ERROR_IO_PENDING) throw "sync: disconnected";
                reading=true;
            }
            auto now=GetTickCount64();
            DWORD timeout=deadline ? (deadline>now ? DWORD(deadline-now) : 0) : INFINITE;
            HANDLE events[]={m.stop.h,io->failed.h,io->received.h,m.sendNow.h,m.consumed.h};
            auto event=WaitForMultipleObjects(5,events,FALSE,timeout);
            if (event==WAIT_OBJECT_0) {
                WinHttpWebSocketClose(ws.h,WINHTTP_WEB_SOCKET_SUCCESS_CLOSE_STATUS,nullptr,0);
                return;
            }
            if (event==WAIT_TIMEOUT) throw "sync: timeout";
            if (event==WAIT_OBJECT_0+4) continue;
            if (event==WAIT_OBJECT_0+3) {
                auto packet=m.out;
                m.outFull.store(false);
                io->write(m,ws.h,encode(m,packet));
                continue;
            }
            if (event!=WAIT_OBJECT_0+2) throw "sync: disconnected";
            reading=false;
            const auto kind=io->packet.eBufferType;
            if (kind==WINHTTP_WEB_SOCKET_CLOSE_BUFFER_TYPE) throw "sync: disconnected";
            if ((kind!=WINHTTP_WEB_SOCKET_UTF8_FRAGMENT_BUFFER_TYPE && kind!=WINHTTP_WEB_SOCKET_UTF8_MESSAGE_BUFFER_TYPE)
                || io->packet.dwBytesTransferred>4096-used) throw "sync: invalid packet";
            used+=io->packet.dwBytesTransferred;
            if (kind==WINHTTP_WEB_SOCKET_UTF8_FRAGMENT_BUFFER_TYPE) {
                if (!io->packet.dwBytesTransferred) throw "sync: invalid packet";
                if (!deadline) deadline=GetTickCount64()+20000;
                continue;
            }
            std::string text(io->bytes,used);
            used=0;
            deadline=0; // An idle, paused room has no outstanding frame deadline.
            if (text.find(R"({"op":"reset",)")==0) throw "sync: reset";
            if (text.find(R"({"op":"error",)")==0) throw "sync: server error";
            if (!joined) {
                if (text!=R"({"op":"joined")"+fields) throw "sync: invalid join";
                joined=true;
            } else if (!m.online.load()) {
                if (text!=R"({"op":"ready","tick":0})") throw "sync: invalid ready";
                m.online.store(true);
            } else {
                m.in=decode(m.mode=="frame",text);
                m.inFull.store(true);
            }
        }
    }
public:
    BeSyncClient(const std::string& mode,const std::string& room,const std::string& seat,unsigned short port) {
        if ((mode!="frame" && mode!="state") || (seat!="p1" && seat!="p2") || port<1024 ||
            room.empty() || room.size()>32 || room.find_first_not_of(
                "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-")!=std::string::npos)
            throw std::runtime_error("sync: invalid configuration");
        mail=std::make_shared<Mail>(mode,room,seat,port);
        std::thread([m=mail] {
            try { run(*m); }
            catch (const char* reason) { m->error.store(reason); }
            catch (...) { m->error.store("sync: worker failed"); }
            m->done.signal();
        }).detach();
    }
    BeSyncClient(const BeSyncClient&)=delete;
    ~BeSyncClient() {
        mail->stop.signal();
        // Worker and callbacks own their lifetimes; no UI-thread blocking I/O.
        WaitForSingleObject(mail->done.h,150);
    }
    bool ready() {
        if (auto e=mail->error.load()) throw std::runtime_error(e);
        return mail->online.load();
    }
    bool poll(Packet& out) {
        if (!ready() || !mail->inFull.load()) return false;
        out=mail->in;
        mail->inFull.store(false);
        mail->consumed.signal();
        return true;
    }
    void send(const Packet& data) {
        if (!ready() || data.tick<(data.hold ? 0 : 1) || mail->outFull.load()) throw std::runtime_error("sync: invalid send");
        if ((data.hold || mail->mode=="state") && mail->seat!="p1") throw std::runtime_error("sync: not authority");
        if (mail->mode=="frame" && unsigned(mail->seat=="p1" ? data.p1 : data.p2)>255)
            throw std::runtime_error("sync: invalid buttons");
        mail->out=data;
        mail->outFull.store(true);
        mail->sendNow.signal();
    }
};
'@
