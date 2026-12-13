# Shared window loop and opt-in hidden probe. No global input, no files
# opened by the game. Probe output goes only to redirected stdout/stderr.
param([string]$Unit)
$ErrorActionPreference='Stop'
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

using Clock=std::chrono::steady_clock;
// For every viewport pixel the RGB must be an actual source texel. Even
// at a fractional viewport size GDI may not invent intermediate colors.
static void check_scale(const Surface& output,const Surface& src) {
    RECT box=viewport(outputW,outputH);
    std::vector<unsigned char> colors(1<<24);
    for (int i=0;i<W*H;++i) colors[src.bits[i]&0xffffff]=1;
    for (int y=box.top;y<box.bottom;++y) for (int x=box.left;x<box.right;++x)
        require(colors[output.bits[y*outputW+x]&0xffffff]!=0,"Unexpected filtered output color");
}
static void write_bytes(const void* data,DWORD n) {
    DWORD written=0;
    require(WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),data,n,&written,nullptr) && written==n,"Probe pipe failed");
}
static void inspect(HWND hwnd,Player& p) {
    wchar_t title[100]{};
    GetWindowTextW(hwnd,title,100);
    require(wcscmp(title,gameTitle)==0,"Title mismatch");
    auto key=[&](unsigned k,bool down) { SendMessageW(hwnd,down?WM_KEYDOWN:WM_KEYUP,k,0); };
    auto tap=[&](unsigned k) { key(k,true); key(k,false); };
    SendMessageW(hwnd,WM_SETFOCUS,0,0);
    using Frame=std::vector<DWORD>;
    Surface output(outputW,outputH);
    auto snap=[&]() {
        p.render();
        require(draw(output.dc,outputW,outputH,p),"GDI output failed");
        GdiFlush();
        write_bytes(p.src.bits,4*W*H);
        return Frame(p.src.bits,p.src.bits+W*H);
    };
    const double initial=wang_m0__position(p.state);
    const auto base=snap();
    check_scale(output,p.src);
    write_bytes(output.bits,4*outputW*outputH);
    p.advance(24);
    const auto idle=snap();
    tap('R'); p.advance(0);
    key('D',true);
    p.advance(24); key('D',false);
    const auto moved=snap();
    double x=wang_m0__position(p.state);
    require(x>initial && moved!=base && moved!=idle,"Keyboard did not move the game");
    tap('P'); p.advance(60);
    require(snap()==moved,"Pause changed pose");
    tap('P'); SendMessageW(hwnd,WM_KILLFOCUS,0,0);
    tap('A'); p.advance(60);
    require(snap()==moved,"Background input changed pose");
    SendMessageW(hwnd,WM_SETFOCUS,0,0);
    if (gameKind==3) { tap(VK_SPACE); key('E',true); }
    else key('S',true);
    p.advance(18); key('E',false); key('S',false);
    require(snap()!=moved,"Second input left the game unchanged");
    auto points=p.points;
    if (gameKind==3) require(points>0,"Pickup failed");
    tap('R'); p.advance(0);
    require(snap()==base,"Restart differed from launch");
    p.style=1-palette;
    require(snap()!=base,"Palette did not alter pixels");
    p.style=palette;
    if (gameKind==2) {
        // Run the template's own deterministic controller through WM_KEY*
        // and check the first real upgrade via the same keyboard path.
        for (int n=0;n<1200 && !wang_m0__mode(p.state);++n) {
            const int buttons=int(wang_m0__pilot(p.state));
            for (int j=0;j<4;++j) key("WSAD"[j],buttons&(1<<j));
            p.advance(1);
        }
        for (int j=0;j<4;++j) key("WSAD"[j],false);
        const auto offer=snap();
        points=p.points;
        require(p.mode==1 && points>0,"No upgrade offered after template replay");
        tap('1'); p.advance(1);
        require(snap()!=offer && p.mode==0,"Key 1 did not select the upgrade");
        tap('R'); p.advance(0);
    }
    key(VK_RIGHT,true);
    p.advance(speed); key(VK_RIGHT,false);
    const double delta=wang_m0__position(p.state)-initial;
    require(std::abs((x-initial)*speed/24.0-delta)<0.0001,"Speed scaling mismatch");
    const auto start=Clock::now();
    for (int frame=0;frame<120;++frame) {
        p.advance(speed);
        p.render();
    }
    const auto ms=std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now()-start).count();
    RECT box=viewport(outputW,outputH);
    fprintf(stderr,"demo%dD keyboard=ok score=%lld speed=%d stepX=%.5f palette=%d title=ok nearest=ok raster=%dx%d output=%dx%d viewport=%ld,%ld,%ld,%ld frames=120 ms=%lld drawBytes=%zu tickBytes=%zu\n",
            gameKind,points,speed,delta,palette,W,H,outputW,outputH,box.left,box.top,box.right,box.bottom,ms,p.renderBytes,p.stateBytes);
    tap(VK_ESCAPE); require(!IsWindow(hwnd),"Escape failed");
}

int WINAPI wWinMain(HINSTANCE inst,HINSTANCE,PWSTR args,int show) try {
    const bool verify=wcscmp(args,L"--verify")==0;
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    WNDCLASSW cls{};
    cls.style=CS_OWNDC;
    cls.hInstance=inst;
    cls.hIcon=LoadIconW(inst,MAKEINTRESOURCEW(1));
    require(cls.hIcon!=nullptr,"Missing game icon");
    cls.lpfnWndProc=window;
    cls.hCursor=LoadCursorW(nullptr,MAKEINTRESOURCEW(32512));
    cls.lpszClassName=L"BlackEngine.WangGame";
    require(RegisterClassW(&cls)!=0,"Window registration failed");
    Player p;
    RECT area{},border{};
    require(SystemParametersInfoW(SPI_GETWORKAREA,0,&area,0),"Cannot read monitor work area");
    const DWORD style=WS_OVERLAPPEDWINDOW;
    require(AdjustWindowRectEx(&border,style,FALSE,0),"Window sizing failed");
    int extraW=border.right-border.left, extraH=border.bottom-border.top;
    int availW=area.right-area.left-extraW,availH=area.bottom-area.top-extraH;
    const double scale=std::min({1.,double(availW)/outputW,double(availH)/outputH});
    int w=int(outputW*scale)+extraW,h=int(outputH*scale)+extraH;
    HWND hwnd=CreateWindowExW(0,cls.lpszClassName,gameTitle,style,
        (area.left+area.right-w)/2,(area.top+area.bottom-h)/2,w,h,nullptr,nullptr,inst,nullptr);
    require(hwnd!=nullptr,"Win32 window creation failed");
    SetWindowLongPtrW(hwnd,GWLP_USERDATA,LONG_PTR(&p));
    if (verify) { inspect(hwnd,p); return 0; }
    HDC dc=GetDC(hwnd);
    require(dc!=nullptr,"Window DC unavailable");
    ShowWindow(hwnd,show);
    auto last=Clock::now();
    int64_t carry=0;
    while (IsWindow(hwnd)) {
        MSG msg{};
        while (PeekMessageW(&msg,nullptr,0,0,PM_REMOVE)) {
            if (msg.message==WM_QUIT) return 0;
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
        if (!IsWindow(hwnd)) break;
        if (IsIconic(hwnd)) { p.input.resumeClock=true; WaitMessage(); continue; }
        auto now=Clock::now();
        int64_t ns=std::chrono::duration_cast<std::chrono::nanoseconds>(now-last).count();
        last=now;
        if (p.input.resumeClock || !p.input.focused || p.input.paused) ns=0;
        p.input.resumeClock=false;
        carry+=std::min<int64_t>(ns,100000000)*60;
        const int ticks=int(carry/1000000000);
        carry%=1000000000;
        if (p.input.reset || (p.input.focused && !p.input.paused && ticks)) {
            p.advance(ticks*speed);
            p.render();
        }
        RECT client{};
        require(GetClientRect(hwnd,&client) && draw(dc,client.right,client.bottom,p),"GDI presentation failed");
        if (!p.input.focused || p.input.paused) WaitMessage();
        else std::this_thread::sleep_until(now+std::chrono::microseconds(16666));
    }
    return 0;
} catch(const std::exception& e) {
    if (wcscmp(args,L"--verify")==0) fprintf(stderr,"%s\n",e.what());
    else MessageBoxA(nullptr,e.what(),"BlackEngine",MB_ICONERROR);
    return 1;
}
'@
