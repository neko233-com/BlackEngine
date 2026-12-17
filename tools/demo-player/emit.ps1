# Emit only the Win32 ABI and transient allocation scopes. The compiler's
# freestanding runtime and the Cranelift object are built with the same ABI.
param([string]$Stage,[string]$TitleUnits,[int]$Kind,[int]$Speed,[int]$Palette,[int]$Width,[int]$Height)
$ErrorActionPreference='Stop'
Set-Content -LiteralPath "$Stage/arena.c" -Encoding utf8NoBOM -Value @'
// Resolve CRT-owned symbols with the platform linker. Keep the official
// runtime source unmodified and give its bump allocator explicit lifetimes.
#define _fltused demo_fltused
#define __ImageBase demo_image_base
#define mainCRTStartup demo_unused_entry
#include <runtime.c>

// The Win32 GUI entry bypasses mainCRTStartup. Cranelift emits global
// initializers in main, not in the individual wang_m0__* functions.
int be_initialize(void) { return main(0, (char **)0); }

// Single render thread. Slots: persistent view; two complete snapshots;
// scratch. Never transfer a reference from scratch into another slot.
static void *slots[4];
static fs_size_t sizes[4] = {16<<20, 2<<20, 2<<20, 16<<20};
static int selected=-1;
int be_begin(int i) {
    if (selected>=0 && fs_arena!=slots[selected]) return 0;
    if (!slots[i]) slots[i]=VirtualAlloc(0,sizes[i],FS_MEM_COMMIT|FS_MEM_RESERVE,FS_PAGE_READWRITE);
    if (!slots[i]) return 0;
    selected=i;
    fs_arena=slots[i];
    fs_arena_len=sizes[i];
    fs_arena_used=0;
    fs_obj_list=0;
    for (int j=0;j<FS_FREELIST_CLASSES;j++) fs_buf_list[j]=0;
    return 1;
}
fs_size_t be_bytes(void) { return fs_arena==slots[selected] ? fs_arena_used : 0; }
'@
Set-Content -LiteralPath "$Stage/host.cpp" -Encoding utf8NoBOM -Value @"
static constexpr int gameKind=$Kind, speed=$Speed, palette=$Palette;
static constexpr int outputW=$Width, outputH=$Height;
static constexpr wchar_t gameTitle[]={$TitleUnits,0};
"@
Add-Content -LiteralPath "$Stage/host.cpp" -Encoding utf8NoBOM -Value @'
#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdint>
#include <stdexcept>
#include <thread>
#include <vector>

using Handle=int64_t;
extern "C" {
    int be_initialize();
    int be_begin(int);
    size_t be_bytes();
    Handle wang_m0__initial();
    Handle wang_m0__tick(Handle,int64_t,int64_t,int64_t,int64_t);
    Handle wang_m0__view(int64_t);
    Handle wang_m0__pixels(Handle,Handle);
    int64_t wang_m0__mode(Handle);
    int64_t wang_m0__option(Handle,int64_t);
    int64_t wang_m0__pilot(Handle);
    int64_t wang_m0__score(Handle);
    double wang_m0__position(Handle);
    int64_t wang_list_len(Handle);
    int64_t wang_list_get(Handle,int64_t);
}
static void require(bool ok,const char* what) {
    if (!ok) throw std::runtime_error(what);
}
static void scope(int slot) {
    require(be_begin(slot)!=0,"Wang snapshot exceeded its allocation budget");
}
constexpr int W=gameKind==2 ? 160 : 320, H=gameKind==2 ? 90 : 240;

struct Surface {
    HDC dc{};
    HBITMAP bmp{};
    HGDIOBJ old{};
    DWORD* bits{};
    Surface(int w,int h) {
        BITMAPINFO info{};
        info.bmiHeader.biSize=sizeof(BITMAPINFOHEADER);
        info.bmiHeader.biWidth=w;
        info.bmiHeader.biHeight=-h;
        info.bmiHeader.biPlanes=1;
        info.bmiHeader.biBitCount=32;
        dc=CreateCompatibleDC(nullptr);
        bmp=CreateDIBSection(dc,&info,DIB_RGB_COLORS,(void**)&bits,nullptr,0);
        require(dc && bmp && bits && (old=SelectObject(dc,bmp)),"Game framebuffer unavailable");
    }
    ~Surface(){ SelectObject(dc,old); DeleteObject(bmp); DeleteDC(dc); }
};
struct Input {
    bool held[256]{};
    bool focused=false,paused=false,reset=false,resumeClock=true;
    int action=0;
    void suspend(){
        focused=false; resumeClock=true; action=0;
        std::fill_n(held,256,false);
    }
    void key(unsigned k,bool down,bool repeat) {
        if (k>=256 || !focused || repeat) return;
        held[k]=down;
        if (!down) return;
        if (k=='R') { reset=true; paused=false; resumeClock=true; action=0; }
        if (k=='P') { paused=!paused; resumeClock=true; action=0; }
        if (paused) return;
        if (k>='1' && k<='3') action=int(k-'0');
        if (k>=VK_NUMPAD1 && k<=VK_NUMPAD3) action=int(k-VK_NUMPAD0);
        if (k==VK_SPACE) action=4;
    }
};
struct Player {
    Input input;
    Surface src{W,H};
    Handle views[2]{}, state{};
    int slot=1, mode=0, style=palette;
    int64_t points=0,choices[3]{};
    size_t renderBytes=0,stateBytes=0;
    Player() {
        // Globals share the lifetime of the persistent view arena.
        scope(0);
        require(be_initialize()==0,"Wang global initialization failed");
        views[0]=wang_m0__view(0); views[1]=wang_m0__view(1);
        require(views[0] && views[1],"Missing Wang view");
        restart();
        render();
    }
    void restart() {
        scope(slot); state=wang_m0__initial(); input.reset=false;
        require(state!=0,"Missing initial state");
    }
    void advance(int ticks) {
        if (input.reset) restart();
        if (!input.focused || input.paused) return;
        const auto& k=input.held;
        const int x=int(k['D']||k[VK_RIGHT])-int(k['A']||k[VK_LEFT]);
        const int z=int(k['W']||k[VK_UP])-int(k['S']||k[VK_DOWN]);
        const int orbit=int(k['E'])-int(k['Q']);
        for (int i=0;i<ticks;++i) {
            int next=3-slot;
            scope(next);
            auto candidate=wang_m0__tick(state,x,z,orbit,input.action);
            require(candidate && candidate!=state,"Step must return a fresh snapshot");
            stateBytes=std::max(stateBytes,be_bytes());
            state=candidate; slot=next; input.action=0;
        }
    }
    void render() {
        scope(3);
        const Handle rgb=wang_m0__pixels(state,views[style]);
        require(rgb && wang_list_len(rgb)==3*W*H,"Unexpected Wang RGB size");
        mode=int(wang_m0__mode(state)); points=wang_m0__score(state);
        for (int j=0;j<3;++j) choices[j]=wang_m0__option(state,j);
        renderBytes=std::max(renderBytes,be_bytes());
        GdiFlush();
        for (int p=0;p<W*H;++p) {
            int at=p*3;
            src.bits[p]=(DWORD(wang_list_get(rgb,at))<<16) |
                        (DWORD(wang_list_get(rgb,at+1))<<8) | DWORD(wang_list_get(rgb,at+2));
        }
    }
};
static const wchar_t* upgrade(int64_t i) {
    static const wchar_t* names[]={L"—",L"环绕",L"连发",L"回复",L"加速",L"生命",L"补给"};
    return names[(i>=1 && i<=6) ? i : 0];
}
static void text(HDC dc,RECT area,const wchar_t* s,COLORREF color) {
    SetTextColor(dc,color);
    SetBkMode(dc,TRANSPARENT);
    DrawTextW(dc,s,-1,&area,DT_CENTER|DT_SINGLELINE|DT_VCENTER|DT_END_ELLIPSIS|DT_NOPREFIX);
}
static RECT viewport(int w,int h) {
    const auto scale=std::min(double(w)/W,double(h)/H);
    const int dx=std::max(1,int(std::round(W*scale))),dy=std::max(1,int(std::round(H*scale)));
    const int x=(w-dx)/2,y=(h-dy)/2;
    return {x,y,x+dx,y+dy};
}
static bool draw(HDC dc,int w,int h,Player& p) {
    if (w<1 || h<1) return true;
    RECT game=viewport(w,h);
    RECT all{0,0,w,h};
    SetDCBrushColor(dc,RGB(16,18,29));
    auto brush=static_cast<HBRUSH>(GetStockObject(DC_BRUSH));
    // Paint only the bars. A full clear before each stretch causes a dark
    // flash on screen, especially on high-refresh displays.
    const int saved=SaveDC(dc);
    if (!saved) return false;
    ExcludeClipRect(dc,game.left,game.top,game.right,game.bottom);
    FillRect(dc,&all,brush);
    RestoreDC(dc,saved);
    // COLORONCOLOR selects source texels without averaging adjacent pixels.
    SetStretchBltMode(dc,COLORONCOLOR);
    if (!StretchBlt(dc,game.left,game.top,game.right-game.left,game.bottom-game.top,p.src.dc,0,0,W,H,SRCCOPY)) return false;
    static auto uiFont=CreateFontW(-18,0,0,0,FW_MEDIUM,FALSE,FALSE,FALSE,DEFAULT_CHARSET,
        OUT_DEFAULT_PRECIS,CLIP_DEFAULT_PRECIS,CLEARTYPE_QUALITY,DEFAULT_PITCH,L"Microsoft YaHei UI");
    static auto compactFont=CreateFontW(-14,0,0,0,FW_MEDIUM,FALSE,FALSE,FALSE,DEFAULT_CHARSET,
        OUT_DEFAULT_PRECIS,CLIP_DEFAULT_PRECIS,CLEARTYPE_QUALITY,DEFAULT_PITCH,L"Microsoft YaHei UI");
    auto font=SelectObject(dc,w<720 ? compactFont : uiFont);
    wchar_t line[256]{};
    if (game.top>=30) {
        SIZE extent{};
        GetTextExtentPoint32W(dc,gameTitle,int(wcslen(gameTitle)),&extent);
        if (extent.cx+240>w) {
            if (game.top>=60) text(dc,{8,game.top-60,w-8,game.top-32},gameTitle,RGB(183,177,255));
            swprintf_s(line,L"%d×   ·   SCORE  %lld",speed,p.points);
        } else swprintf_s(line,L"%s   /   %d×      ·      SCORE  %lld",gameTitle,speed,p.points);
        text(dc,{8,game.top-32,w-8,game.top},line,RGB(220,220,255));
        const wchar_t* guide=gameKind==2 ? L"WASD 移动   ·   1 / 2 / 3 升级" : L"WASD 移动   ·   Q/E 环绕   ·   空格拾取";
        const wchar_t* keys=L"P 暂停   ·   R 重开   ·   Esc 退出";
        COLORREF muted=RGB(181,184,219);
        if (w>=640) {
            swprintf_s(line,L"%s   ·   %s",guide,keys);
            text(dc,{8,game.bottom,w-8,game.bottom+32},line,muted);
        } else if (h-game.bottom>=60) {
            text(dc,{4,game.bottom,w-4,game.bottom+32},guide,muted);
            text(dc,{4,game.bottom+28,w-4,game.bottom+56},keys,muted);
        } else {
            text(dc,{4,game.bottom,w-4,game.bottom+30},gameKind==2 ?
                L"WASD · 1/2/3 · P · R · Esc" : L"WASD · Q/E · 空格 · P · R · Esc",muted);
        }
    }
    if (p.input.paused || !p.input.focused || p.mode) {
        if (p.input.paused || !p.input.focused) wcscpy_s(line,p.input.paused ? L"暂停中  ·  按 P 继续" : L"已暂停  ·  返回窗口继续");
        else if (p.mode==2) wcscpy_s(line,L"游戏结束  ·  按 R 重新开始");
        else swprintf_s(line,L"1 %s   ·   2 %s   ·   3 %s",upgrade(p.choices[0]),upgrade(p.choices[1]),upgrade(p.choices[2]));
        RECT row{game.left,game.bottom-28,game.right,game.bottom};
        SetDCBrushColor(dc,RGB(52,45,108)); FillRect(dc,&row,brush);
        text(dc,row,line,RGB(248,246,255));
    }
    SelectObject(dc,font);
    return true;
}
static LRESULT CALLBACK window(HWND hwnd,UINT msg,WPARAM key,LPARAM info) {
    auto player=reinterpret_cast<Player*>(GetWindowLongPtrW(hwnd,GWLP_USERDATA));
    if (player) {
        auto& input=player->input;
        switch(msg) {
        case WM_KEYDOWN: case WM_KEYUP:
            if (key==VK_ESCAPE && msg==WM_KEYDOWN) { DestroyWindow(hwnd); return 0; }
            input.key(unsigned(key),msg==WM_KEYDOWN,msg==WM_KEYDOWN && (info&(1L<<30)));
            return 0;
        case WM_SETFOCUS: input.focused=true; input.resumeClock=true; return 0;
        case WM_KILLFOCUS: input.suspend(); break;
        case WM_POWERBROADCAST:
            if (key==PBT_APMSUSPEND) input.suspend();
            if (key==PBT_APMRESUMEAUTOMATIC) { input.focused=GetFocus()==hwnd; input.resumeClock=true; }
            break;
        case WM_SIZE: if (key==SIZE_MINIMIZED) input.suspend(); break;
        case WM_DPICHANGED: {
            auto r=reinterpret_cast<RECT*>(info);
            SetWindowPos(hwnd,nullptr,r->left,r->top,r->right-r->left,r->bottom-r->top,SWP_NOZORDER|SWP_NOACTIVATE);
            return 0;
        }
        case WM_ERASEBKGND: return 1;
        case WM_DESTROY: PostQuitMessage(0); return 0;
        }
    }
    return DefWindowProcW(hwnd,msg,key,info);
}
'@
& "$PSScriptRoot/entry.ps1" -Unit "$Stage/host.cpp"
