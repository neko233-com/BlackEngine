// Windows system DLLs only. No side-loaded XInput or Bluetooth libraries.
#include <setupapi.h>
#include <cfgmgr32.h>
#include <hidsdi.h>
#include <hidpi.h>
#include <xinput.h>
#include <bluetoothleapis.h>

#define PROC(module, name, fn) do { \
    union { FARPROC raw; __typeof__(fn) proc; } p; \
    p.raw=GetProcAddress(module,#name); if (!p.raw) return 0; fn=p.proc; \
} while (0)

static DWORD slot;
static __typeof__(&XInputGetState) get_state;
static __typeof__(&XInputSetState) set_state;
static int xinput_open(void) {
    HMODULE lib=LoadLibraryExW(L"xinput1_4.dll",NULL,LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!lib) lib=LoadLibraryExW(L"xinput9_1_0.dll",NULL,LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!lib) return 0;
    PROC(lib,XInputGetState,get_state);
    PROC(lib,XInputSetState,set_state);
    XINPUT_STATE state;
    return get_state(slot,&state)==ERROR_SUCCESS;
}

static int xinput_motor(Pulse p) {
    XINPUT_VIBRATION v={(WORD)(p.low*257u),(WORD)(p.high*257u)};
    return set_state(slot,&v)==ERROR_SUCCESS;
}

static int xinput_loop(void) {
    HANDLE clock=CreateWaitableTimerExW(NULL,NULL,CREATE_WAITABLE_TIMER_HIGH_RESOLUTION,TIMER_ALL_ACCESS);
    if (!clock) {
        fprintf(stderr,"High resolution timer unavailable; using system waitable timer\n");
        clock=CreateWaitableTimerW(NULL,FALSE,NULL);
    }
    LARGE_INTEGER first;
    first.QuadPart=-10000;
    if (!clock || !SetWaitableTimer(clock,&first,1,NULL,NULL,FALSE)) return 0;
    HANDLE wait[]={quit,clock};
    ULONGLONG beat=0;
    DWORD previous=0;
    Snapshot snapshot={0};
    while (WaitForMultipleObjects(2,wait,FALSE,INFINITE)==WAIT_OBJECT_0+1) {
        XINPUT_STATE s;
        if (get_state(slot,&s)!=ERROR_SUCCESS) { CloseHandle(clock); return 0; }
        ULONGLONG now=GetTickCount64();
        if (s.dwPacketNumber==previous && now<beat) continue;
        previous=s.dwPacketNumber;
        WORD bits=s.Gamepad.wButtons;
        unsigned char mask=0;
        if (bits&XINPUT_GAMEPAD_DPAD_LEFT) mask|=1;
        if (bits&XINPUT_GAMEPAD_DPAD_RIGHT) mask|=2;
        if (bits&XINPUT_GAMEPAD_DPAD_UP) mask|=4;
        if (bits&XINPUT_GAMEPAD_DPAD_DOWN) mask|=8;
        if (bits&(XINPUT_GAMEPAD_X|XINPUT_GAMEPAD_LEFT_SHOULDER)) mask|=16;
        if (bits&(XINPUT_GAMEPAD_Y|XINPUT_GAMEPAD_RIGHT_SHOULDER)) mask|=32;
        if (bits&XINPUT_GAMEPAD_A) mask|=64;
        char line[15];
        if (sample(&snapshot,mask,axis(s.Gamepad.sThumbLX,-32768,32767),
                   -axis(s.Gamepad.sThumbLY,-32768,32767),now>=beat,line)) {
            if (!publish(line)) break;
            beat=now+250;
        }
    }
    CloseHandle(clock);
    return 1;
}

static PHIDP_PREPARSED_DATA descriptor;
static DWORD input_size;
static HIDP_VALUE_CAPS caps[3];
static int have[3];
static HANDLE raw_out=INVALID_HANDLE_VALUE;

static int usb_parent(DEVINST child) {
    for (unsigned i=0;i<8;i++) {
        DEVINST parent;
        WCHAR instance[MAX_DEVICE_ID_LEN];
        if (CM_Get_Parent(&parent,child,0)!=CR_SUCCESS ||
            CM_Get_Device_IDW(parent,instance,MAX_DEVICE_ID_LEN,0)!=CR_SUCCESS) return 0;
        if (!_wcsnicmp(instance,L"USB\\VID_",8)) return 1;
        child=parent;
    }
    return 0;
}

// Enumerate a specific SetupAPI interface class. An explicit BLE path must
// match one of the currently present instances of the v1 service.
typedef int (*Visitor)(const WCHAR *);
static int interfaces(const GUID *guid,Visitor visit) {
    HDEVINFO list=SetupDiGetClassDevsW(guid,NULL,NULL,DIGCF_PRESENT|DIGCF_DEVICEINTERFACE);
    if (list==INVALID_HANDLE_VALUE) return 0;
    SP_DEVICE_INTERFACE_DATA item={0};
    item.cbSize=sizeof item;
    int selected=0;
    for (DWORD i=0;SetupDiEnumDeviceInterfaces(list,NULL,guid,i,&item);i++) {
        DWORD n=0;
        SetupDiGetDeviceInterfaceDetailW(list,&item,NULL,0,&n,NULL);
        if (n<sizeof(SP_DEVICE_INTERFACE_DETAIL_DATA_W) || n>65536) continue;
        SP_DEVICE_INTERFACE_DETAIL_DATA_W *detail=malloc(n);
        if (!detail) break;
        detail->cbSize=sizeof *detail;
        SP_DEVINFO_DATA info={0};
        info.cbSize=sizeof info;
        if (SetupDiGetDeviceInterfaceDetailW(list,&item,detail,n,NULL,&info) &&
            (mode!=USB || usb_parent(info.DevInst))) selected=visit(detail->DevicePath);
        free(detail);
        if (selected) break;
    }
    SetupDiDestroyDeviceInfoList(list);
    return selected;
}

static int hid_device(const WCHAR *path) {
    const DWORD share=FILE_SHARE_READ|FILE_SHARE_WRITE;
    HANDLE h=CreateFileW(path,0,share,NULL,OPEN_EXISTING,0,NULL);
    if (h==INVALID_HANDLE_VALUE) return 0;
    HIDD_ATTRIBUTES attr={0};
    attr.Size=sizeof attr;
    HIDP_CAPS info;
    PHIDP_PREPARSED_DATA pp=NULL;
    int match=HidD_GetAttributes(h,&attr) && attr.VendorID==vendor && attr.ProductID==product &&
              HidD_GetPreparsedData(h,&pp) && HidP_GetCaps(pp,&info)==HIDP_STATUS_SUCCESS;
    CloseHandle(h);
    if (match && mode==USB)
        match=info.UsagePage==0xff00 && info.InputReportByteLength==6;
    else if (match)
        match=info.UsagePage==1 && (info.Usage==4 || info.Usage==5 || info.Usage==8) &&
              info.InputReportByteLength>0 && info.InputReportByteLength<=4096;
    if (!match) { if (pp) HidD_FreePreparsedData(pp); return 0; }
    device=CreateFileW(path,GENERIC_READ,share,NULL,OPEN_EXISTING,FILE_FLAG_OVERLAPPED,NULL);
    if (device==INVALID_HANDLE_VALUE) { HidD_FreePreparsedData(pp); return 0; }
    descriptor=pp;
    input_size=info.InputReportByteLength;
    if (mode==USB && feedback && info.OutputReportByteLength==5)
        raw_out=CreateFileW(path,GENERIC_WRITE,share,NULL,OPEN_EXISTING,0,NULL);
    if (raw_out==INVALID_HANDLE_VALUE) feedback=0;
    const USAGE usage[]={0x30,0x31,0x39};
    for (int i=0;i<3;i++) {
        USHORT n=1;
        have[i]=HidP_GetSpecificValueCaps(HidP_Input,1,0,usage[i],&caps[i],&n,pp)==HIDP_STATUS_SUCCESS &&
                n==1 && caps[i].BitSize>0 && caps[i].BitSize<=32;
    }
    return 1;
}

static Snapshot hid_state;
static unsigned char buttons,hat;
static int axes[2];
static ULONGLONG hid_beat;
// Run exclusively on the HID reader thread, including during pending reads.
static void emit_hid(void) {
    ULONGLONG now=milliseconds();
    char line[15];
    if (sample(&hid_state,buttons|hat,axes[0],axes[1],now>=hid_beat,line)) {
        publish(line);
        hid_beat=now+250;
    }
}

static void hid_report(unsigned char *data,DWORD size) {
    if (size!=input_size) return;
    if (mode==USB) {
        char line[15];
        if (data[0]==0 && report(data+1,line)) publish(line);
        return;
    }
    USAGE pressed[128];
    ULONG count=128;
    if (HidP_GetUsages(HidP_Input,9,0,pressed,&count,descriptor,(PCHAR)data,size)==HIDP_STATUS_SUCCESS) {
        buttons=0;
        for (ULONG i=0;i<count;i++) {
            if (pressed[i]==1) buttons|=64;
            if (pressed[i]==3) buttons|=16;
            if (pressed[i]==4) buttons|=32;
        }
    }
    const USAGE usage[]={0x30,0x31,0x39};
    for (int i=0;i<3;i++) {
        ULONG raw=0;
        if (!have[i] || HidP_GetUsageValue(HidP_Input,1,0,usage[i],&raw,descriptor,(PCHAR)data,size)!=HIDP_STATUS_SUCCESS) continue;
        int64_t value=raw, lo=caps[i].LogicalMin, hi=caps[i].LogicalMax;
        if (lo<0 && (raw & (1u<<(caps[i].BitSize-1)))) value-=INT64_C(1)<<caps[i].BitSize;
        if (i<2) axes[i]=axis(value,lo,hi);
        else {
            static const unsigned char hats[]={4,6,2,10,8,9,1,5};
            int64_t index=value-lo;
            if (hi-lo==3) index*=2;
            hat=index>=0 && index<8 ? hats[index] : 0;
        }
    }
    emit_hid();
}

#define BTH(name) static __typeof__(&BluetoothGATT##name) ble_##name
BTH(GetCharacteristics);
BTH(GetDescriptors);
BTH(SetDescriptorValue);
BTH(SetCharacteristicValue);
BTH(RegisterEvent);
BTH(UnregisterEvent);
#define CUSTOM_UUID(id) {id,0x4f57,0x4e47,{0x80,0,0x6e,0x65,0x6b,0x6f,0x32,0x33}}
static const GUID service_id=CUSTOM_UUID(0xb1ac0001);
static const GUID rx_id=CUSTOM_UUID(0xb1ac0002);
static const GUID tx_id=CUSTOM_UUID(0xb1ac0003);
static const WCHAR *ble_path;
static BTH_LE_GATT_CHARACTERISTIC tx;
static BTH_LE_GATT_DESCRIPTOR cccd;
static BLUETOOTH_GATT_EVENT_HANDLE subscription;
static int present(const WCHAR *path) {
    if (!ble_path) { wprintf(L"%ls\n",path); return 0; }
    return !_wcsicmp(path,ble_path);
}
static void CALLBACK notification(BTH_LE_GATT_EVENT_TYPE type, PVOID raw, PVOID ctx) {
    (void)ctx;
    if (type!=CharacteristicValueChangedEvent || !raw) return;
    BLUETOOTH_GATT_VALUE_CHANGED_EVENT *event=raw;
    if (!event->CharacteristicValue || event->CharacteristicValueDataSize<sizeof(ULONG)+5 ||
        event->CharacteristicValue->DataSize!=5) return;
    char line[15];
    if (report(event->CharacteristicValue->Data,line)) publish(line);
}

static int ble_open(const WCHAR *path) {
    ble_path=path;
    if (!interfaces(&service_id,present)) return 0;
    HMODULE lib=LoadLibraryExW(L"BluetoothApis.dll",NULL,LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!lib) return 0;
#define LOAD(name) PROC(lib,BluetoothGATT##name,ble_##name)
    LOAD(GetCharacteristics);
    LOAD(GetDescriptors);
    LOAD(SetDescriptorValue);
    LOAD(SetCharacteristicValue);
    LOAD(RegisterEvent);
    LOAD(UnregisterEvent);
    device=CreateFileW(path,GENERIC_READ|GENERIC_WRITE,FILE_SHARE_READ|FILE_SHARE_WRITE,NULL,OPEN_EXISTING,0,NULL);
    if (device==INVALID_HANDLE_VALUE) return 0;
    USHORT count=0;
    BTH_LE_GATT_CHARACTERISTIC chars[64], *input=NULL;
    if (FAILED(ble_GetCharacteristics(device,NULL,64,chars,&count,0))) return 0;
    for (USHORT i=0;i<count;i++) {
        BTH_LE_UUID *uuid=&chars[i].CharacteristicUuid;
        if (uuid->IsShortUuid) continue;
        if (IsEqualGUID(&uuid->Value.LongUuid,&rx_id)) input=&chars[i];
        if (IsEqualGUID(&uuid->Value.LongUuid,&tx_id)) tx=chars[i];
    }
    if (!input || !(input->IsNotifiable || input->IsIndicatable)) return 0;
    if (!tx.IsWritable && !tx.IsWritableWithoutResponse) feedback=0;
    BTH_LE_GATT_DESCRIPTOR desc[32];
    if (FAILED(ble_GetDescriptors(device,input,32,desc,&count,0))) return 0;
    for (USHORT i=0;i<count;i++)
        if (desc[i].DescriptorType==ClientCharacteristicConfiguration) cccd=desc[i];
    if (!cccd.AttributeHandle) return 0;
    BLUETOOTH_GATT_VALUE_CHANGED_EVENT_REGISTRATION reg={0};
    reg.NumCharacteristics=1;
    reg.Characteristics[0]=*input;
    if (FAILED(ble_RegisterEvent(device,CharacteristicValueChangedEvent,&reg,notification,NULL,&subscription,0))) return 0;
    BTH_LE_GATT_DESCRIPTOR_VALUE enable={0};
    enable.DescriptorType=ClientCharacteristicConfiguration;
    enable.ClientCharacteristicConfiguration.IsSubscribeToNotification=input->IsNotifiable;
    enable.ClientCharacteristicConfiguration.IsSubscribeToIndication=!input->IsNotifiable;
    return SUCCEEDED(ble_SetDescriptorValue(device,&cccd,&enable,0));
}

static int ble_write(const unsigned char *packet) {
    union { BTH_LE_GATT_CHARACTERISTIC_VALUE value; unsigned char data[16]; } payload={0};
    payload.value.DataSize=4;
    memcpy(payload.data+offsetof(BTH_LE_GATT_CHARACTERISTIC_VALUE,Data),packet,4);
    return SUCCEEDED(ble_SetCharacteristicValue(device,&tx,&payload.value,0,
        tx.IsWritableWithoutResponse ? BLUETOOTH_GATT_FLAG_WRITE_WITHOUT_RESPONSE : 0));
}
