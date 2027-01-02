// Test-only code injected after a D3D12 draw on a never-switched desktop.
{
    static int stage=0;
    static RECT beforeFull{};
    static int expectedW=0,expectedH=0;
    auto require=[](bool ok,const char* message) { if(!ok) throw std::runtime_error(message); };
    auto outer=[](HWND window) { RECT r{}; if(!GetWindowRect(window,&r)) throw std::runtime_error("GetWindowRect failed"); return r; };
    auto equal=[](const RECT& a,const RECT& b) { return a.left==b.left && a.top==b.top && a.right==b.right && a.bottom==b.bottom; };
    auto recordClient=[&](int& ew,int& eh) { RECT r{}; require(GetClientRect(win,&r)!=FALSE,"GetClientRect failed"); ew=r.right; eh=r.bottom; };
    if(stage==0) {
        RECT work{}; require(SystemParametersInfoW(SPI_GETWORKAREA,0,&work,0)!=FALSE,"Get work area failed");
        require(equal(outer(win),work),"Initial window did not fit work area");
        require(scene.vertices/3==2,"Unexpected test scene");
        std::cerr<<"ADAPT initial="<<w<<"x"<<h<<" triangles="<<scene.vertices/3<<" presented="<<presented<<"\n";
        RECT manual=outer(win); manual.right=manual.left+1000; manual.bottom=manual.top+700;
        SendMessageW(win,WM_ENTERSIZEMOVE,0,0);
        SendMessageW(win,WM_SIZING,WMSZ_BOTTOMRIGHT,reinterpret_cast<LPARAM>(&manual));
        require(SetWindowPos(win,nullptr,manual.left,manual.top,1000,700,SWP_NOACTIVATE|SWP_NOZORDER)!=FALSE,"Manual resize failed");
        SendMessageW(win,WM_EXITSIZEMOVE,0,0); recordClient(expectedW,expectedH); ++stage;
    } else if(stage==1) {
        require(w==expectedW && h==expectedH,"Manual client/GPU size mismatch");
        std::cerr<<"ADAPT manual="<<w<<"x"<<h<<" presented="<<presented<<"\n";
        RECT dpi=outer(win); dpi.right=dpi.left+800; dpi.bottom=dpi.top+600;
        SendMessageW(win,WM_DPICHANGED,MAKELONG(144,144),reinterpret_cast<LPARAM>(&dpi));
        require(equal(outer(win),dpi),"Synthetic DPI suggestion not applied");
        recordClient(expectedW,expectedH); ++stage;
    } else if(stage==2) {
        require(w==expectedW && h==expectedH,"DPI client/GPU size mismatch");
        std::cerr<<"ADAPT synthetic-dpi="<<w<<"x"<<h<<" presented="<<presented<<"\n";
        beforeFull=outer(win); SendMessageW(win,WM_KEYDOWN,VK_F11,0); SendMessageW(win,WM_KEYUP,VK_F11,0);
        recordClient(expectedW,expectedH); ++stage;
    } else if(stage==3) {
        MONITORINFO mi{sizeof(mi)};
        require(GetMonitorInfoW(MonitorFromWindow(win,MONITOR_DEFAULTTONEAREST),&mi)!=FALSE,"GetMonitorInfo failed");
        require(equal(outer(win),mi.rcMonitor),"F11 window did not fit monitor");
        require(w==expectedW && h==expectedH,"Fullscreen client/GPU size mismatch");
        std::cerr<<"ADAPT fullscreen="<<w<<"x"<<h<<" presented="<<presented<<"\n";
        SendMessageW(win,WM_KEYDOWN,VK_F11,0); SendMessageW(win,WM_KEYUP,VK_F11,0);
        recordClient(expectedW,expectedH); ++stage;
    } else if(stage==4) {
        require(equal(outer(win),beforeFull),"F11 failed to restore placement");
        require(w==expectedW && h==expectedH,"Restored client/GPU size mismatch");
        SendMessageW(win,WM_DISPLAYCHANGE,32,MAKELPARAM(w,h));
        require(equal(outer(win),beforeFull),"Synthetic display event moved window");
        std::cerr<<"ADAPT restored="<<w<<"x"<<h<<" presented="<<presented<<"\n";
        DestroyWindow(win); ++stage;
    }
}
