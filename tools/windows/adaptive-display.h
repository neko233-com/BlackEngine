// Adaptive Win32 game-window support. All coordinates are physical
// pixels after Per-Monitor V2 DPI awareness is selected. No display mode is
// changed: fullscreen is a reversible borderless window on one monitor.
#include <windows.h>

#if defined(BE_PROJECT_GAME) && defined(BE_ADAPTIVE_DISPLAY) && !defined(BE_EDITOR_PLAY)
static bool BeEnableAdaptiveDpi() {
    using SetDpiContext = BOOL (WINAPI*)(HANDLE);
    using GetDpiContext = HANDLE (WINAPI*)();
    using EqualDpiContext = BOOL (WINAPI*)(HANDLE, HANDLE);
    HMODULE user = GetModuleHandleW(L"user32.dll");
    auto set = user ? reinterpret_cast<SetDpiContext>(GetProcAddress(user, "SetProcessDpiAwarenessContext")) : nullptr;
    auto get = user ? reinterpret_cast<GetDpiContext>(GetProcAddress(user, "GetThreadDpiAwarenessContext")) : nullptr;
    auto equal = user ? reinterpret_cast<EqualDpiContext>(GetProcAddress(user, "AreDpiAwarenessContextsEqual")) : nullptr;
    // DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 == (HANDLE)-4. Looking up
    // the function dynamically keeps the existing fallback on older systems.
    HANDLE wanted = reinterpret_cast<HANDLE>(static_cast<INT_PTR>(-4));
    if (set && set(wanted)) return true;
    if (get && equal && equal(get(), wanted)) return true;
    // This may fail if another host already fixed the process DPI context.
    if (SetProcessDPIAware()) OutputDebugStringW(L"BlackEngine: Per-Monitor V2 DPI unavailable; system DPI fallback.\n");
    else OutputDebugStringW(L"BlackEngine: unable to change DPI context; retaining existing awareness.\n");
    return false;
}

static void BeWarnDpiFallback() {
    const LANGID language = GetUserDefaultUILanguage();
    const bool chinese = PRIMARYLANGID(language) == LANG_CHINESE;
    const bool traditional = chinese && (SUBLANGID(language) == SUBLANG_CHINESE_TRADITIONAL ||
        SUBLANGID(language) == SUBLANG_CHINESE_HONGKONG || SUBLANGID(language) == SUBLANG_CHINESE_MACAU);
    MessageBoxW(nullptr,
        traditional ? L"無法啟用逐螢幕 DPI 模式。跨螢幕縮放時畫面可能不夠清晰。" :
        chinese ? L"无法启用逐屏 DPI 模式。跨屏缩放时画面可能不够清晰。" :
                  L"Per-monitor DPI awareness could not be enabled. Display scaling may reduce clarity.",
        traditional ? L"顯示設定" : chinese ? L"显示设置" : L"Display", MB_OK | MB_ICONWARNING);
}

static bool BeAdaptiveClientSize(int workW, int workH, int extraW, int extraH, int& clientW, int& clientH) {
    // The existing HUD view packet reserves 14 bits per axis. Do not silently
    // downscale unsupported desktops: report failure to the owning Player.
    clientW = workW-extraW; clientH = workH-extraH;
    return extraW >= 0 && extraH >= 0 && clientW > 0 && clientH > 0 && clientW < 16384 && clientH < 16384;
}

static bool BeAdaptiveInitialWindow(HWND win, const RECT& work) {
    // Auto mode uses the entire primary work area in physical client pixels,
    // not the 4K design dimensions as a hidden cap. Fullscreen uses the
    // current monitor's complete bounds.
    const int workW = work.right-work.left, workH = work.bottom-work.top;
    if (workW <= 0 || workH <= 0) return false;
    // Measure the newly created window's actual non-client border at its
    // current DPI instead of assuming system-DPI AdjustWindowRect metrics.
    RECT outer{}, client{};
    if (!GetWindowRect(win, &outer) || !GetClientRect(win, &client)) return false;
    const int extraW = (outer.right-outer.left)-(client.right-client.left);
    const int extraH = (outer.bottom-outer.top)-(client.bottom-client.top);
    int clientW=0, clientH=0;
    if (!BeAdaptiveClientSize(workW,workH,extraW,extraH,clientW,clientH)) return false;
    const int width = clientW+extraW, height = clientH+extraH;
    const int left = work.left+(workW-width)/2, top = work.top+(workH-height)/2;
    return SetWindowPos(win, nullptr, left, top, width, height,
                        SWP_NOACTIVATE | SWP_NOOWNERZORDER | SWP_NOZORDER) != FALSE;
}

struct BeAdaptiveDisplay {
    bool fullscreen = false;
    bool changing = false;
    bool automatic = true;
    bool inSizeMove = false;
    bool pendingRefresh = false;
    bool pendingDpiRect = false;
    RECT savedDpiRect{};
    HMONITOR lastMonitor = nullptr;
    LONG_PTR savedStyle = 0;
    WINDOWPLACEMENT savedPlacement{sizeof(WINDOWPLACEMENT)};

    void bind(HWND win) { lastMonitor = MonitorFromWindow(win, MONITOR_DEFAULTTONEAREST); }

    static void reportFailure(HWND win) {
        OutputDebugStringW(L"BlackEngine: unable to adapt display dimensions.\n");
        const LANGID language = GetUserDefaultUILanguage();
        const bool chinese = PRIMARYLANGID(language) == LANG_CHINESE;
        const bool traditional = chinese && (SUBLANGID(language) == SUBLANG_CHINESE_TRADITIONAL ||
            SUBLANGID(language) == SUBLANG_CHINESE_HONGKONG || SUBLANGID(language) == SUBLANG_CHINESE_MACAU);
        MessageBoxW(win,
            traditional ? L"無法適配顯示器。顯示器或視窗尺寸可能超過支援範圍。" :
            chinese ? L"无法适配显示器。显示器或窗口尺寸可能超过支持范围。" :
                      L"Unable to adapt to the display. The monitor or window may exceed supported dimensions.",
            traditional ? L"顯示設定" : chinese ? L"显示设置" : L"Display", MB_OK | MB_ICONWARNING);
    }

    static bool monitorRect(HWND win, RECT& rect) {
        MONITORINFO mi{sizeof(MONITORINFO)};
        HMONITOR monitor = MonitorFromWindow(win, MONITOR_DEFAULTTONEAREST);
        if (!monitor || !GetMonitorInfoW(monitor, &mi)) return false;
        rect = mi.rcMonitor;
        return rect.right > rect.left && rect.bottom > rect.top;
    }

    static bool validSuggested(const RECT* rect) {
        if (!rect) return false;
        const long long width=static_cast<long long>(rect->right)-rect->left;
        const long long height=static_cast<long long>(rect->bottom)-rect->top;
        return width>0 && height>0 && width<=2147483647LL && height<=2147483647LL;
    }

    bool placeFullscreen(HWND win) {
        RECT rect{};
        if (!monitorRect(win, rect)) return false;
        if (rect.right-rect.left >= 16384 || rect.bottom-rect.top >= 16384) return false;
        return SetWindowPos(win, nullptr, rect.left, rect.top, rect.right - rect.left,
                            rect.bottom - rect.top,
                            SWP_NOACTIVATE | SWP_NOOWNERZORDER | SWP_NOZORDER | SWP_FRAMECHANGED) != FALSE;
    }

    static bool fitWindow(HWND win) {
        // Preserve user sizing if it already fits; after a resolution change,
        // shrink proportionally and bring the top-level window on-screen.
        if (IsIconic(win) || IsZoomed(win)) return true;
        MONITORINFO mi{sizeof(MONITORINFO)};
        HMONITOR monitor = MonitorFromWindow(win, MONITOR_DEFAULTTONEAREST);
        RECT old{};
        if (!monitor || !GetMonitorInfoW(monitor, &mi) || !GetWindowRect(win, &old)) return false;
        const int workW = mi.rcWork.right-mi.rcWork.left, workH = mi.rcWork.bottom-mi.rcWork.top;
        int width = old.right-old.left, height = old.bottom-old.top;
        if (workW <= 0 || workH <= 0 || width <= 0 || height <= 0) return false;
        if (width > workW || height > workH) {
            if (static_cast<long long>(workW)*height <= static_cast<long long>(workH)*width) {
                height = int(static_cast<long long>(height)*workW/width);
                width = workW;
            } else {
                width = int(static_cast<long long>(width)*workH/height);
                height = workH;
            }
            if (width < 1 || height < 1) return false;
        }
        int left = old.left, top = old.top;
        if (left < mi.rcWork.left) left = mi.rcWork.left;
        if (top < mi.rcWork.top) top = mi.rcWork.top;
        if (left+width > mi.rcWork.right) left = mi.rcWork.right-width;
        if (top+height > mi.rcWork.bottom) top = mi.rcWork.bottom-height;
        if (left == old.left && top == old.top && width == old.right-old.left && height == old.bottom-old.top) return true;
        return SetWindowPos(win, nullptr, left, top, width, height,
                            SWP_NOACTIVATE | SWP_NOOWNERZORDER | SWP_NOZORDER) != FALSE;
    }

    bool autoFit(HWND win, HMONITOR preferred = nullptr) {
        if (IsIconic(win) || IsZoomed(win)) return true;
        MONITORINFO mi{sizeof(MONITORINFO)};
        HMONITOR monitor = preferred ? preferred : MonitorFromWindow(win, MONITOR_DEFAULTTONEAREST);
        if (!monitor || !GetMonitorInfoW(monitor, &mi)) {
            monitor = MonitorFromWindow(win, MONITOR_DEFAULTTONEAREST);
            if (!monitor || !GetMonitorInfoW(monitor, &mi)) return false;
        }
        // The first move can change DPI. Re-measure the realized frame once
        // on the destination monitor before considering the fit complete.
        changing = true;
        bool ok = BeAdaptiveInitialWindow(win, mi.rcWork);
        if (ok) ok = BeAdaptiveInitialWindow(win, mi.rcWork);
        changing = false;
        if (ok) lastMonitor = MonitorFromWindow(win, MONITOR_DEFAULTTONEAREST);
        return ok;
    }

    bool toggle(HWND win) {
        // Embedded editor children remain controlled by their parent.
        if (changing || inSizeMove || GetParent(win) || IsIconic(win)) return false;
        changing = true;
        if (!fullscreen) {
            WINDOWPLACEMENT placement{sizeof(WINDOWPLACEMENT)};
            RECT monitor{};
            if (!GetWindowPlacement(win, &placement) || !monitorRect(win, monitor)) { changing = false; return false; }
            // GetWindowPlacement may report SW_SHOWNORMAL for an invisible
            // window. Preserve visibility when restoring the placement.
            if (!IsWindowVisible(win)) placement.showCmd = SW_HIDE;
            SetLastError(0);
            LONG_PTR style = GetWindowLongPtrW(win, GWL_STYLE);
            if (!style && GetLastError()) { changing = false; return false; }
            SetLastError(0);
            LONG_PTR previous = SetWindowLongPtrW(win, GWL_STYLE,
                (style & ~LONG_PTR(WS_OVERLAPPEDWINDOW | WS_MAXIMIZE | WS_MINIMIZE)) | WS_POPUP);
            if (!previous && GetLastError()) { changing = false; return false; }
            savedStyle = style;
            savedPlacement = placement;
            fullscreen = true;
            if (!placeFullscreen(win)) {
                fullscreen = false;
                SetWindowLongPtrW(win, GWL_STYLE, savedStyle);
                SetWindowPlacement(win, &savedPlacement);
                SetWindowPos(win, nullptr, 0, 0, 0, 0,
                             SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOOWNERZORDER | SWP_NOZORDER | SWP_FRAMECHANGED);
                changing = false;
                return false;
            }
        } else {
            // Capture the fullscreen monitor before restoring the old window
            // placement. In auto mode that placement may belong to a
            // different display and must not select the destination.
            HMONITOR exitMonitor = automatic ? MonitorFromWindow(win, MONITOR_DEFAULTTONEAREST) : nullptr;
            SetLastError(0);
            LONG_PTR previous = SetWindowLongPtrW(win, GWL_STYLE, savedStyle);
            if (!previous && GetLastError()) { changing = false; return false; }
            if (!SetWindowPlacement(win, &savedPlacement)) {
                SetWindowLongPtrW(win, GWL_STYLE, previous);
                changing = false;
                return false;
            }
            const BOOL adjusted = SetWindowPos(win, nullptr, 0, 0, 0, 0,
                         SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOOWNERZORDER | SWP_NOZORDER | SWP_FRAMECHANGED);
            fullscreen = false;
            // The saved monitor may have disappeared or shrunk while the
            // window was fullscreen. Preserve placement when it still fits,
            // otherwise recover into the nearest monitor's work area.
            // autoFit owns the reentrancy guard; this transition has finished.
            changing = false;
            const bool fitted = automatic ? autoFit(win, exitMonitor) : fitWindow(win);
            if (!adjusted || !fitted) { changing = false; return false; }
        }
        changing = false;
        return true;
    }

    bool handle(HWND win, UINT msg, WPARAM key, LPARAM data) {
        // Parent-owned editor children keep their existing keyboard and DPI handling.
        if (GetParent(win)) return false;
        if (msg == WM_KEYDOWN && key == VK_F11) {
            if (!(data & (1LL << 30)) && !IsIconic(win) && !inSizeMove && !toggle(win)) {
                reportFailure(win);
            }
            return true; // Reserve F11, including held-key repeats.
        }
        if (msg == WM_KEYUP && key == VK_F11) return true;
        if (changing) return false;
        if (msg == WM_SYSCOMMAND && (key & 0xfff0) == SC_MAXIMIZE) { automatic = false; return false; }
        if (IsIconic(win)) {
            if (msg == WM_DPICHANGED) {
                // WM_DPICHANGED's pointer is valid only for this callback.
                // Copy the latest valid suggestion, never retain the pointer.
                const RECT* suggested = reinterpret_cast<const RECT*>(data);
                pendingDpiRect = validSuggested(suggested);
                if (pendingDpiRect) savedDpiRect = *suggested;
                pendingRefresh = true;
            } else if (msg == WM_DISPLAYCHANGE) {
                // Topology may have changed since an earlier DPI suggestion.
                pendingDpiRect = false;
                pendingRefresh = true;
            } else if (msg == WM_SETTINGCHANGE && key == SPI_SETWORKAREA) pendingRefresh = true;
            return false;
        }
        if (msg == WM_ENTERSIZEMOVE) { inSizeMove = true; return false; }
        if (msg == WM_SIZING && inSizeMove) { automatic = false; return false; }
        if (msg == WM_EXITSIZEMOVE) {
            inSizeMove = false;
            HMONITOR monitor = MonitorFromWindow(win, MONITOR_DEFAULTTONEAREST);
            const bool hadPendingRefresh = pendingRefresh;
            bool needsFit = automatic && !fullscreen && (hadPendingRefresh || (lastMonitor && monitor != lastMonitor));
            pendingRefresh = false;
            if (needsFit && !autoFit(win)) reportFailure(win);
            else if (!needsFit) {
                if (hadPendingRefresh && !automatic && !fullscreen && !fitWindow(win)) reportFailure(win);
                lastMonitor = MonitorFromWindow(win, MONITOR_DEFAULTTONEAREST);
            }
            return false;
        }
        if (msg == WM_WINDOWPOSCHANGED && automatic && !fullscreen && !inSizeMove) {
            HMONITOR monitor = MonitorFromWindow(win, MONITOR_DEFAULTTONEAREST);
            if (lastMonitor && monitor && monitor != lastMonitor && !autoFit(win)) reportFailure(win);
            else if (!lastMonitor) lastMonitor = monitor;
            return false;
        }
        if (msg == WM_SIZE && key != SIZE_MINIMIZED && fullscreen) {
            changing = true;
            bool ok = placeFullscreen(win);
            changing = false;
            if (ok) { pendingRefresh = false; pendingDpiRect = false; }
            if (!ok) reportFailure(win);
            return false; // Preserve the existing input/audio WM_SIZE path.
        }
        if (msg == WM_SIZE && key == SIZE_RESTORED && pendingRefresh && !inSizeMove) {
            // Consume before SetWindowPos so a synchronous WM_SIZE cannot
            // recurse through the same pending restoration.
            pendingRefresh = false;
            const bool hadDpiRect = pendingDpiRect;
            const RECT dpiRect = savedDpiRect;
            pendingDpiRect = false;
            bool ok;
            if (automatic) ok = autoFit(win);
            else {
                changing = true;
                ok = !hadDpiRect || SetWindowPos(win, nullptr, dpiRect.left, dpiRect.top,
                    dpiRect.right-dpiRect.left, dpiRect.bottom-dpiRect.top,
                    SWP_NOACTIVATE | SWP_NOOWNERZORDER | SWP_NOZORDER) != FALSE;
                if (ok) ok = fitWindow(win);
                changing = false;
            }
            if (!ok) { pendingRefresh = true; pendingDpiRect = hadDpiRect; reportFailure(win); }
            return false;
        }
        if (msg == WM_DISPLAYCHANGE || (msg == WM_SETTINGCHANGE && key == SPI_SETWORKAREA)) {
            if (inSizeMove) { pendingRefresh = true; return false; }
            if (!fullscreen && automatic) {
                bool ok = autoFit(win);
                if (!ok) reportFailure(win);
                return ok;
            }
            changing = true;
            bool ok = fullscreen ? placeFullscreen(win) : fitWindow(win);
            changing = false;
            if (!ok) reportFailure(win);
            return ok;
        }
        if (msg == WM_DPICHANGED) {
            if (fullscreen) {
                changing = true;
                bool ok = placeFullscreen(win);
                changing = false;
                if (!ok) reportFailure(win);
                return true;
            }
            const RECT* suggested = reinterpret_cast<const RECT*>(data);
            if (!validSuggested(suggested)) return false;
            changing = true;
            BOOL ok = SetWindowPos(win, nullptr, suggested->left, suggested->top,
                                   suggested->right - suggested->left, suggested->bottom - suggested->top,
                                   SWP_NOACTIVATE | SWP_NOOWNERZORDER | SWP_NOZORDER);
            changing = false;
            if (ok && automatic && !inSizeMove) ok = autoFit(win);
            if (!ok) reportFailure(win);
            return ok != FALSE;
        }
        return false;
    }
};
#endif
