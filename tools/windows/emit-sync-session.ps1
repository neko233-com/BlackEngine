# Opt-in test session for Windows player profiles. The gameplay stays in Wang.
param([Parameter(Mandatory)][string]$Unit)
$ErrorActionPreference='Stop'
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

struct BeSyncSession {
    using Packet=BeSyncClient::Packet;
    BeSyncClient client;
    const bool mirror,first;
    bool started=false, pending=false;
    bool held=false, holdPending=false;
    int tick=0,last1=-1,last2=-1;
    Packet sent{};
    ULONGLONG since=GetTickCount64();
    explicit BeSyncSession(const PlayerProfile& p):
        client(p.syncMode,p.room,p.id,p.port),mirror(p.syncMode=="state"),first(p.id=="p1") {}

    static void require(bool ok) {
        if (!ok) throw std::runtime_error("sync: invalid gameplay packet");
    }
    // The relay accepts signed integers, not float tokens. Send exact IEEE
    // bits, not a player archive, object pointer or executable project data.
    static void checkPose(const float* poses) {
        for (int i=0;i<68;i++) require(std::isfinite(poses[i]) && std::abs(poses[i])<=1000000.f);
    }
    static uint32_t poseHash(const ProjectSession& project) {
        auto bytes=reinterpret_cast<const BYTE*>(project.poses);
        uint32_t hash=2166136261u;
        for (size_t i=0;i<sizeof(project.poses);i++) hash=(hash^bytes[i])*16777619u;
        return hash;
    }
    void observe(const ProjectSession& project,int p1,int p2) {
        if (!held && tick%30 && last1==p1 && last2==p2) return;
        last1=p1; last2=p2;
        auto hash=poseHash(project);
        char details[256]{};
        sprintf_s(details,"p1=%d p2=%d phase=%d pose=%08X x=%.3f z=%.3f",
                  p1,p2,project.phase,hash,project.poses[4],project.poses[6]);
#if defined(BE_PROJECT_DUO) && !defined(BE_PROJECT_SPRITES)
        if (!mirror) {
            auto n=std::strlen(details);
            sprintf_s(details+n,sizeof(details)-n," p2x=%.3f p2z=%.3f score=%.0f yaw=%.3f",
                      project.poses[8],project.poses[10],project.poses[1],project.poses[11]);
        }
#endif
        playerJournal.record(mirror?"sync-state":"sync-frame",tick,reinterpret_cast<const BYTE*>(details));
#ifdef BE_PARTICLES
        // Keep the pose record stable and below the journal's detail limit.
        sprintf_s(details,"vfx=%lld hash=%lld",static_cast<long long>(project.particles->tick),
                  static_cast<long long>(fn_m0__project_vfx_hash({project.particles->world}).i));
        playerJournal.record("sync-vfx",tick,reinterpret_cast<const BYTE*>(details));
#endif
    }
    void accept(ProjectSession& project,const Packet& msg) {
        require(!holdPending && tick<INT_MAX && msg.tick==tick+1);
        int p1=msg.p1,p2=msg.p2;
        if (mirror) {
            if (first) require(pending && !std::memcmp(msg.state,sent.state,sizeof(sent.state)));
            int fields=msg.state[0];
            require(fields>=0 && (fields&511)<360 && (fields>>9)<=255);
            p1=fields>>9;
            p2=0;
            float poses[68];
            static_assert(sizeof(poses)==sizeof(project.poses));
            std::memcpy(poses,msg.state+1,sizeof(poses));
            checkPose(poses);
            project.phase=fields&511;
            std::memcpy(project.poses,poses,sizeof(poses));
#ifdef BE_PARTICLES
            if (!first) project.particles->advance(1,unsigned(p1),project.selectedSpeed);
#endif
        } else {
            require(pending && p1>=0 && p1<=255 && p2>=0 && p2<=255 &&
                    (first ? p1==sent.p1 : p2==sent.p2));
#ifdef BE_PROJECT_DUO
            // Both clients call exactly the same compiled Wang entry. Never
            // infer local identity from the order in which messages arrived.
            auto result=fn_m0__project_duo({*static_cast<WValue*>(project.code.game),
                WValue::integer(msg.tick),WValue::integer(p1),WValue::integer(p2)});
            require(result.arr && result.arr->size()==68);
            float next[68];
            for (int i=0;i<68;++i) {
                const auto& value=(*result.arr)[i];
                require(value.is_number());
                const auto n=value.number();
                require(std::isfinite(n) && std::abs(n)<=16777215.0);
                next[i]=float(n);
            }
            std::memcpy(project.poses,next,sizeof(next));
            project.phase=msg.tick%360;
#ifdef BE_PARTICLES
            project.particles->advance(1,unsigned(p1),project.selectedSpeed);
#endif
#else
            project.step(1,unsigned(p1|p2));
#endif
        }
        tick=msg.tick;
        pending=false;
        since=GetTickCount64();
        observe(project,p1,p2);
        held=false;
    }
    void onHold(WindowInput& input,const ProjectSession& project,const Packet& msg) {
        // In frame mode P2 can be one input ahead. Keep pending and sent
        // intact: the relay will consume that input on the next real tick.
        require(msg.tick==tick && (!first || (holdPending && !pending)));
        holdPending=false;
        since=GetTickCount64();
        if (!held) {
            // Capture once on this tick's first acknowledgement, outside the
            // window procedure. Heartbeats and UI reads are then O(1).
            input.heldPose=poseHash(project);
#ifdef BE_PARTICLES
            const auto hash=fn_m0__project_vfx_hash({project.particles->world}).i;
            require(hash>=0 && hash<2147483647LL);
            input.heldVfx=static_cast<int32_t>(hash);
#endif
            char details[32]{};
            sprintf_s(details,"pose=%08X",input.heldPose);
            playerJournal.record("sync-hold",tick,reinterpret_cast<const BYTE*>(details));
            held=true;
        }
        // A step/resume can overtake a five-second heartbeat on the wire.
        // Never publish an old confirmation after accepting that command.
        if (!first || (input.linkPause && !input.linkStep)) input.heldTick=tick;
    }
    void update(HWND win,WindowInput& input,ProjectSession& project) {
        const bool online=client.ready();
        if (!started && online) {
            started=true;
            since=GetTickCount64();
            playerJournal.record("sync-ready");
        }
        if (GetTickCount64()-since>30000) throw std::runtime_error("sync: session timeout");
        if (!started) return;
        Packet msg;
        const bool wasHeld=held;
        if (client.poll(msg)) {
            if (msg.hold) onHold(input,project,msg);
            else {
                accept(project,msg);
                input.heldTick=-1;
            }
        }
        // Flush on both edges, including events queued immediately before
        // P2 receives the first hold. Held buttons are sampled on step.
        if (wasHeld || held || input.linkPause) { input.clearTaps(); input.count=0; }
        if (first && !pending && (holdPending || (input.linkPause && !input.linkStep))) {
            if (!holdPending && (!held || GetTickCount64()-since>=5000)) {
                Packet hold{};
                hold.hold=true;
                hold.tick=tick;
                client.send(hold);
                holdPending=true;
            }
            project.reflect(win,input,false,0,0);
            return;
        }
        auto buttons=input.buttons()|input.pad.held()|input.pendingTaps();
        if (!pending && (!mirror || first)) {
            require(tick<INT_MAX && buttons<=255);
            sent.tick=tick+1;
            if (mirror) {
                project.step(1,buttons);
                checkPose(project.poses);
                sent.state[0]=project.phase|int(buttons<<9);
                std::memcpy(sent.state+1,project.poses,sizeof(project.poses));
            } else if (first) sent.p1=int(buttons);
            else sent.p2=int(buttons);
            client.send(sent);
            pending=true;
            input.linkStep=false;
            input.clearTaps();
        }
        if (mirror && !first) input.clearTaps();
        project.reflect(win,input,false,0,buttons);
    }
};
'@
