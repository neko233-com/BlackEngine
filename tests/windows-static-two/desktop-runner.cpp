// Own exactly one process on a desktop that is created but never switched to.
#include <windows.h>
#include <iostream>
#include <string>
int wmain(int argc,wchar_t** argv) {
    if(argc!=3) return 2;
    DEVMODEW before{}; before.dmSize=sizeof(before);
    if(!EnumDisplaySettingsW(nullptr,ENUM_CURRENT_SETTINGS,&before)) return 5;
    wchar_t name[96]; swprintf_s(name,L"StaticTwoAdaptive-%lu-%llu",GetCurrentProcessId(),GetTickCount64());
    HDESK desk=CreateDesktopW(name,nullptr,nullptr,0,GENERIC_ALL,nullptr);
    if(!desk) { std::cerr<<"CreateDesktop failed "<<GetLastError()<<"\n"; return 3; }
    STARTUPINFOW start{}; start.cb=sizeof(start); start.lpDesktop=name;
    start.dwFlags=STARTF_USESHOWWINDOW|STARTF_USESTDHANDLES; start.wShowWindow=SW_SHOWNOACTIVATE;
    start.hStdInput=GetStdHandle(STD_INPUT_HANDLE); start.hStdOutput=GetStdHandle(STD_OUTPUT_HANDLE); start.hStdError=GetStdHandle(STD_ERROR_HANDLE);
    PROCESS_INFORMATION child{}; std::wstring command=L"\""+std::wstring(argv[1])+L"\"";
    if(!CreateProcessW(argv[1],command.data(),nullptr,nullptr,TRUE,0,nullptr,argv[2],&start,&child)) {
        std::cerr<<"CreateProcess failed "<<GetLastError()<<"\n"; CloseDesktop(desk); return 4;
    }
    CloseHandle(child.hThread);
    if(WaitForSingleObject(child.hProcess,60000)!=WAIT_OBJECT_0) {
        TerminateProcess(child.hProcess,98); WaitForSingleObject(child.hProcess,10000);
        std::cerr<<"Owned child timed out\n";
    }
    DWORD code=99; GetExitCodeProcess(child.hProcess,&code); CloseHandle(child.hProcess); CloseDesktop(desk);
    DEVMODEW after{}; after.dmSize=sizeof(after);
    if(!EnumDisplaySettingsW(nullptr,ENUM_CURRENT_SETTINGS,&after) || before.dmPelsWidth!=after.dmPelsWidth ||
       before.dmPelsHeight!=after.dmPelsHeight || before.dmBitsPerPel!=after.dmBitsPerPel ||
       before.dmDisplayFrequency!=after.dmDisplayFrequency || before.dmDisplayOrientation!=after.dmDisplayOrientation) {
        std::cerr<<"Display mode changed during test\n"; return 6;
    }
    std::cerr<<"ADAPT display-mode-unchanged\n";
    return static_cast<int>(code);
}
