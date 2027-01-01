// Windows x64 adapter. Keep Win32 callbacks, kernel handles and the optional
// feedback worker outside the Wang renderer and simulation.
#define _WIN32_WINNT 0x0A00
#define WINVER 0x0A00
#define NTDDI_VERSION 0x0A000006
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <wchar.h>
#include <stdio.h>
#include <stdlib.h>
#include "../../hardware/wire.h"

enum Mode { PAD, HID, USB, SERIAL, STREAM, BLE };
static enum Mode mode;
static int feedback, vendor, product;
static HANDLE device=INVALID_HANDLE_VALUE, quit, ready, motor_wake, motor_error;
static HANDLE child_in, child_out, game;
static SRWLOCK ring_lock=SRWLOCK_INIT, pulse_lock=SRWLOCK_INIT, pipe_lock=SRWLOCK_INIT;
static char ring[128][15];
static unsigned head, used;
static volatile LONG broken;
static LARGE_INTEGER frequency;

static ULONGLONG milliseconds(void) {
    LARGE_INTEGER value;
    QueryPerformanceCounter(&value);
    return (ULONGLONG)value.QuadPart*1000/frequency.QuadPart;
}

static void lost(void) {
    InterlockedExchange(&broken,1);
    SetEvent(quit);
}

static int send_input(const char *text,DWORD size);

// Direct nonblocking delivery for the dedicated reader thread. GATT callbacks
// can arrive during setup and use a bounded FIFO instead. Never lose just a
// release edge if the consumer stops reading.
static int publish(const char *line) {
    if (mode!=BLE) return send_input(line,15);
    AcquireSRWLockExclusive(&ring_lock);
    if (used==128) {
        ReleaseSRWLockExclusive(&ring_lock);
        lost();
        return 0;
    }
    memcpy(ring[(head+used)%128],line,15);
    used++;
    ReleaseSRWLockExclusive(&ring_lock);
    SetEvent(ready);
    return 1;
}

#include "Devices.h"

static int send_input(const char *text,DWORD size) {
    DWORD sent=0;
    AcquireSRWLockExclusive(&pipe_lock);
    BOOL ok=WriteFile(child_in,text,size,&sent,NULL);
    ReleaseSRWLockExclusive(&pipe_lock);
    if (!ok || sent!=size) { lost(); return 0; }
    return 1;
}

static BOOL WINAPI cancel(DWORD code) {
    (void)code;
    SetEvent(quit);
    return TRUE;
}

static int serial_open(const WCHAR *port) {
    if (wcsncmp(port,L"COM",3) || !port[3] || port[3]=='0' || wcslen(port)>7 ||
        wcsspn(port+3,L"0123456789")!=wcslen(port+3)) return 0;
    WCHAR path[32];
    swprintf(path,32,L"\\\\.\\%ls",port);
    device=CreateFileW(path,GENERIC_READ|GENERIC_WRITE,0,NULL,OPEN_EXISTING,FILE_FLAG_OVERLAPPED,NULL);
    if (device==INVALID_HANDLE_VALUE) return 0;
    DCB dcb={0};
    dcb.DCBlength=sizeof dcb;
    if (!GetCommState(device,&dcb)) return 0;
    dcb.BaudRate=CBR_115200; dcb.ByteSize=8; dcb.StopBits=ONESTOPBIT; dcb.Parity=NOPARITY;
    dcb.fBinary=TRUE; dcb.fParity=FALSE; dcb.fOutxCtsFlow=FALSE; dcb.fOutxDsrFlow=FALSE;
    dcb.fOutX=FALSE; dcb.fInX=FALSE; dcb.fAbortOnError=FALSE;
    COMMTIMEOUTS t={MAXDWORD,MAXDWORD,250,0,150};
    return SetCommState(device,&dcb) && SetCommTimeouts(device,&t);
}

static int transfer(int writing,unsigned char *data,DWORD count,DWORD *actual,HANDLE event) {
    OVERLAPPED io={0};
    io.hEvent=event;
    ResetEvent(event);
    BOOL ok=writing ? WriteFile(device,data,count,actual,&io) : ReadFile(device,data,count,actual,&io);
    if (ok) return 1;
    if (GetLastError()!=ERROR_IO_PENDING) return 0;
    HANDLE wait[]={event,quit};
    DWORD status;
    do {
        status=WaitForMultipleObjects(2,wait,FALSE,writing ? 200 : mode==HID ? 250 : INFINITE);
        if (status==WAIT_TIMEOUT && !writing && mode==HID) emit_hid();
    } while (status==WAIT_TIMEOUT && !writing && mode==HID);
    if (status!=WAIT_OBJECT_0) {
        CancelIoEx(device,&io);
        GetOverlappedResult(device,&io,actual,TRUE);
        return 0;
    }
    return GetOverlappedResult(device,&io,actual,FALSE);
}

static DWORD WINAPI input_worker(void *arg) {
    (void)arg;
    SetThreadPriority(GetCurrentThread(),THREAD_PRIORITY_ABOVE_NORMAL);
    if (mode==PAD) {
        if (!xinput_loop()) lost();
        return 0;
    }
    Line record={0};
    HANDLE event=CreateEventW(NULL,TRUE,FALSE,NULL);
    unsigned char buffer[4096];
    if (!event) { lost(); return 1; }
    while (WaitForSingleObject(quit,0)==WAIT_TIMEOUT) {
        DWORD size=0;
        if (mode==STREAM) {
            if (!ReadFile(GetStdHandle(STD_INPUT_HANDLE),buffer,sizeof buffer,&size,NULL) || !size) {
                SetEvent(quit); break;
            }
        } else if (!transfer(0,buffer,mode==SERIAL ? 512 : input_size,&size,event)) {
            if (WaitForSingleObject(quit,0)!=WAIT_OBJECT_0) lost();
            break;
        }
        if (mode==HID || mode==USB) {
            hid_report(buffer,size);
        } else {
            for (DWORD i=0;i<size;i++) {
                const char *s=consume(&record,buffer[i]);
                unsigned char bytes[5];
                char line[15];
                if (s && packet(s,bytes) && report(bytes,line)) publish(line);
            }
        }
    }
    CloseHandle(event);
    return 0;
}

static int play(Pulse p) {
    if (mode==PAD) return xinput_motor(p);
    unsigned char data[5]={0};
    output_bytes(p,data+1);
    if (mode==USB) return HidD_SetOutputReport(raw_out,data,sizeof data);
    if (mode==BLE) return ble_write(data+1);
    unsigned char text[9];
    hex_bytes((char *)text,data+1,4); text[8]='\n';
    DWORD sent=0;
    if (mode==STREAM) return WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),text,9,&sent,NULL) && sent==9;
    HANDLE event=CreateEventW(NULL,TRUE,FALSE,NULL);
    if (!event) return 0;
    int ok=transfer(1,text,9,&sent,event);
    CloseHandle(event);
    return ok && sent==9;
}

static Pulse pending;
static int dirty;
static ULONGLONG deadline;
static volatile LONG writable;

static DWORD WINAPI feedback_reader(void *arg) {
    (void)arg;
    Line parser={0};
    unsigned char buf[512];
    DWORD count;
    while (ReadFile(child_out,buf,sizeof buf,&count,NULL) && count) {
        if (!InterlockedCompareExchange(&writable,0,0)) continue;
        for (DWORD i=0;i<count;i++) {
            const char *s=consume(&parser,buf[i]);
            Pulse p;
            if (!s || !command(s,&p)) continue;
            AcquireSRWLockExclusive(&pulse_lock);
            if (!dirty || pending.ms || !p.ms) {
                pending=p;
                dirty=1;
                deadline=milliseconds()+p.ms;
                SetEvent(motor_wake);
            }
            ReleaseSRWLockExclusive(&pulse_lock);
        }
    }
    SetEvent(quit);
    return 0;
}

static DWORD WINAPI motor_worker(void *arg) {
    (void)arg;
    HANDLE wait[]={quit,motor_wake};
    ULONGLONG stop_at=0;
    int active=0;
    for (;;) {
        ULONGLONG now=milliseconds();
        DWORD delay=stop_at ? (stop_at>now ? (DWORD)(stop_at-now) : 0) : INFINITE;
        DWORD status=WaitForMultipleObjects(2,wait,FALSE,delay);
        if (status==WAIT_OBJECT_0 || status==WAIT_FAILED) break;
        Pulse p={0};
        if (status==WAIT_OBJECT_0+1) {
            AcquireSRWLockExclusive(&pulse_lock);
            p=pending;
            ULONGLONG due=deadline;
            dirty=0;
            ReleaseSRWLockExclusive(&pulse_lock);
            now=milliseconds();
            if (due<=now) p=(Pulse){0};
            else p.ms=(unsigned)((due-now+9)/10)*10;
        }
        if (!play(p)) {
            InterlockedExchange(&writable,0);
            SetEvent(motor_error);
            break;
        }
        active=p.ms!=0;
        stop_at=mode==PAD && active ? now+p.ms : 0;
    }
    if (active) play((Pulse){0});
    return 0;
}

// Quote arguments for CreateProcessW without passing through a shell.
static int quote(WCHAR *cmd, size_t *used_chars, const WCHAR *s) {
    size_t n=*used_chars;
    if (n+2*wcslen(s)+4>=32768) return 0;
    if (n) cmd[n++]=L' ';
    cmd[n++]=L'"';
    unsigned slash=0;
    for (;*s;s++) {
        if (*s==L'\\') { slash++; continue; }
        if (*s==L'"') slash=slash*2+1;
        while (slash) { cmd[n++]=L'\\'; slash--; }
        cmd[n++]=*s;
    }
    while (slash) { cmd[n++]=L'\\'; cmd[n++]=L'\\'; slash--; }
    cmd[n++]=L'"'; cmd[n]=0;
    *used_chars=n;
    return 1;
}

static int spawn_game(WCHAR **command) {
    WCHAR path[32768], cmd[32768];
    WCHAR *monitor[]={path,NULL};
    size_t size=0;
    if (!command) {
        DWORD n=GetModuleFileNameW(NULL,path,32768);
        if (!n || n>=32750) return 0;
        WCHAR *leaf=wcsrchr(path,L'\\');
        if (!leaf) return 0;
        wcscpy(leaf,L"\\Monitor.exe");
        command=monitor;
    }
    if (wcslen(command[0])<3 || command[0][1]!=L':' || command[0][2]!=L'\\') return 0;
    for (int i=0;command[i];i++) if (!quote(cmd,&size,command[i])) return 0;
    SECURITY_ATTRIBUTES sa={sizeof sa,NULL,TRUE};
    STARTUPINFOW si={0};
    si.cb=sizeof si; si.dwFlags=STARTF_USESTDHANDLES;
    if (!CreatePipe(&si.hStdInput,&child_in,&sa,16384) ||
        !CreatePipe(&child_out,&si.hStdOutput,&sa,16384) ||
        !SetHandleInformation(child_in,HANDLE_FLAG_INHERIT,0) ||
        !SetHandleInformation(child_out,HANDLE_FLAG_INHERIT,0)) return 0;
    // Backpressure must fail closed, not leave input or shutdown stuck
    // indefinitely behind a game that stopped reading.
    DWORD pipe_mode=PIPE_NOWAIT;
    if (!SetNamedPipeHandleState(child_in,&pipe_mode,NULL,NULL)) return 0;
    si.hStdError=GetStdHandle(STD_ERROR_HANDLE);
    PROCESS_INFORMATION pi={0};
    if (!CreateProcessW(command[0],cmd,NULL,NULL,TRUE,0,NULL,NULL,&si,&pi)) return 0;
    game=pi.hProcess;
    CloseHandle(pi.hThread);
    CloseHandle(si.hStdInput);
    CloseHandle(si.hStdOutput);
    return 1;
}

static int pump(const char *kind) {
    char line[64];
    int n=snprintf(line,sizeof line,"+ 1 %s %d\n",kind,feedback);
    if (!send_input(line,(DWORD)n)) return 1;
    InterlockedExchange(&writable,feedback);
    HANDLE reader=CreateThread(NULL,0,feedback_reader,NULL,0,NULL);
    HANDLE motor=feedback ? CreateThread(NULL,0,motor_worker,NULL,0,NULL) : NULL;
    HANDLE input=mode==BLE ? NULL : CreateThread(NULL,0,input_worker,NULL,0,NULL);
    if (!reader || (feedback && !motor) || (mode!=BLE && !input)) lost();
    HANDLE wait[]={ready,quit,game,motor_error};
    ULONGLONG beat=milliseconds()+250;
    for (;;) {
        ULONGLONG now=milliseconds();
        DWORD result=WaitForMultipleObjects(4,wait,FALSE,beat>now ? (DWORD)(beat-now) : 0);
        if (result==WAIT_OBJECT_0+1 || result==WAIT_OBJECT_0+2 || result==WAIT_FAILED) break;
        if (result==WAIT_OBJECT_0+3) send_input("! 1\n",4);
        if (result==WAIT_OBJECT_0) {
            for (int i=0;i<128;i++) {
                AcquireSRWLockExclusive(&ring_lock);
                if (!used) { ReleaseSRWLockExclusive(&ring_lock); break; }
                memcpy(line,ring[head],15); head=(head+1)%128; used--;
                ReleaseSRWLockExclusive(&ring_lock);
                if (!send_input(line,15)) break;
            }
        }
        if (WaitForSingleObject(quit,0)==WAIT_OBJECT_0) break;
        if (milliseconds()>=beat) {
            if (mode!=PAD && mode!=HID) send_input(".\n",2);
            beat=milliseconds()+250;
        }
    }
    SetEvent(quit);
    if (input) { CancelSynchronousIo(input); WaitForSingleObject(input,500); }
    if (motor) WaitForSingleObject(motor,1000);
    if (WaitForSingleObject(game,0)==WAIT_TIMEOUT) send_input("- 1\n",4);
    CloseHandle(child_in);
    if (WaitForSingleObject(game,1500)==WAIT_TIMEOUT) TerminateProcess(game,1);
    if (reader) WaitForSingleObject(reader,500);
    DWORD code=1;
    GetExitCodeProcess(game,&code);
    return broken || code ? 1 : 0;
}

static int parse_id(const WCHAR *id) {
    char buf[8];
    if (WideCharToMultiByte(CP_UTF8,0,id,-1,buf,sizeof buf,NULL,NULL)<=0) return -1;
    return device_id(buf);
}

int wmain(int argc, WCHAR **argv) {
    if (argc==2 && !wcscmp(argv[1],L"--status")) {
        puts("windows-x64 XInput HID USB-CDC BluetoothGATT");
        return 0;
    }
    if (argc==2 && !wcscmp(argv[1],L"--list-ble")) {
        interfaces(&service_id,present);
        return 0;
    }
    int i=1;
    if (i<argc && !wcscmp(argv[i],L"--allow-rumble")) { feedback=1; i++; }
    const char *kind=NULL;
    const WCHAR *arg=NULL;
    if (i<argc) {
        const WCHAR *opt=argv[i++];
        if (!wcscmp(opt,L"--stream")) { mode=STREAM; kind="serial"; }
        else if (i<argc) {
            arg=argv[i++];
            if (!wcscmp(opt,L"--pad") && wcslen(arg)==1 && arg[0]>=L'0' && arg[0]<=L'3') {
                mode=PAD; kind="pad"; slot=arg[0]-L'0';
            }
            if (!wcscmp(opt,L"--serial")) { mode=SERIAL; kind="serial"; }
            if (!wcscmp(opt,L"--ble")) { mode=BLE; kind="ble"; }
            if (i<argc && (!wcscmp(opt,L"--hid") || !wcscmp(opt,L"--usb"))) {
                vendor=parse_id(arg); product=parse_id(argv[i++]);
                if (vendor>0 && product>=0) {
                    mode=!wcscmp(opt,L"--usb") ? USB : HID;
                    kind=mode==USB ? "usb" : "hid";
                }
            }
        }
    }
    if (!kind || (i<argc && (wcscmp(argv[i],L"--") || i+1>=argc))) {
        fprintf(stderr,"HardwareHost [--allow-rumble] --pad 0..3 | --hid VID PID | --usb VID PID | --serial COMn | --ble SERVICE_PATH | --stream [-- absolute-game args...]\n");
        return 2;
    }
    QueryPerformanceFrequency(&frequency);
    quit=CreateEventW(NULL,TRUE,FALSE,NULL);
    ready=CreateEventW(NULL,FALSE,FALSE,NULL);
    motor_wake=CreateEventW(NULL,FALSE,FALSE,NULL);
    motor_error=CreateEventW(NULL,FALSE,FALSE,NULL);
    if (!quit || !ready || !motor_wake || !motor_error) return 1;
    SetConsoleCtrlHandler(cancel,TRUE);
    GUID hid;
    HidD_GetHidGuid(&hid);
    int ok=mode==STREAM || (mode==PAD && xinput_open()) ||
        ((mode==USB || mode==HID) && interfaces(&hid,hid_device)) ||
        (mode==SERIAL && serial_open(arg)) || (mode==BLE && ble_open(arg));
    int rc=1;
    if (!ok) fprintf(stderr,"Device unavailable or incompatible: %s\n",kind);
    else if (!spawn_game(i==argc ? NULL : argv+i+1)) fprintf(stderr,"Cannot start Wang child (%lu)\n",GetLastError());
    else rc=pump(kind);
    if (subscription) ble_UnregisterEvent(subscription,0);
    if (descriptor) HidD_FreePreparsedData(descriptor);
    if (raw_out!=INVALID_HANDLE_VALUE) CloseHandle(raw_out);
    if (device!=INVALID_HANDLE_VALUE) CloseHandle(device);
    return rc;
}
