// BlueZ GATT client. Only use a connected device explicitly selected by
// its BlueZ path. No discovery, pairing or system configuration changes.
#include <systemd/sd-bus.h>

#define BLUEZ "org.bluez"
#define GATT "org.bluez.GattCharacteristic1"
#define SERVICE "org.bluez.GattService1"
#define PROPERTIES "org.freedesktop.DBus.Properties"
#define BASE "-4f57-4e47-8000-6e656b6f3233"
typedef struct {
    sd_bus *bus;
    char input[512], output[512];
    int subscribed, disconnected;
} Blue;
static Blue blue;
static int forward_report(const unsigned char *bytes);

static int under(const char *path, const char *root) {
    size_t n = strlen(root);
    return !strncmp(path, root, n) && path[n] == '/';
}

// Walk the real object identifiers instead of guessing attribute handles.
static int collect(Blue *b, const char *device, const char *service, char *found) {
    sd_bus_message *objects = NULL;
    int rc = sd_bus_call_method(b->bus,BLUEZ,"/","org.freedesktop.DBus.ObjectManager",
                                "GetManagedObjects",NULL,&objects,NULL);
    if (rc < 0) return rc;
    rc = sd_bus_message_enter_container(objects,'a',"{oa{sa{sv}}}");
    if (rc <= 0) goto done;
    while ((rc = sd_bus_message_enter_container(objects,'e',"oa{sa{sv}}")) > 0) {
        const char *path = NULL;
        if ((rc = sd_bus_message_read(objects,"o",&path)) <= 0) break;
        if ((rc = sd_bus_message_skip(objects,"a{sa{sv}}")) < 0) break;
        if ((rc = sd_bus_message_exit_container(objects)) < 0) break;
        if (strlen(path) >= 512) continue;
        if (service) {
            if (!under(path,service) || !strstr(path,"/char")) continue;
        } else {
            if (device && !under(path,device)) continue;
            const char *leaf = strrchr(path,'/');
            if (!leaf || strncmp(leaf,"/service",8)) continue;
        }
        char *uuid = NULL;
        if (sd_bus_get_property_string(b->bus,BLUEZ,path,service ? GATT : SERVICE,"UUID",NULL,&uuid) < 0) continue;
        if (!service && !strcasecmp(uuid,"b1ac0001" BASE)) {
            if (device) strcpy(found,path);
            else printf("%.*s\n",(int)(strrchr(path,'/')-path),path);
        } else if (service) {
            if (!strcasecmp(uuid,"b1ac0002" BASE)) strcpy(b->input,path);
            if (!strcasecmp(uuid,"b1ac0003" BASE)) strcpy(b->output,path);
        }
        free(uuid);
    }
done:
    sd_bus_message_unref(objects);
    return rc;
}

static int changed(sd_bus_message *m, void *context, sd_bus_error *error) {
    (void)error;
    Blue *b = context;
    const char *iface;
    if (sd_bus_message_read(m,"s",&iface) <= 0 ||
        sd_bus_message_enter_container(m,'a',"{sv}") <= 0) return 0;
    while (sd_bus_message_enter_container(m,'e',"sv") > 0) {
        const char *key;
        if (sd_bus_message_read(m,"s",&key) <= 0) break;
        if (!strcmp(iface,GATT) && !strcmp(key,"Value")) {
            const void *data;
            size_t size;
            if (sd_bus_message_enter_container(m,'v',"ay") <= 0 ||
                sd_bus_message_read_array(m,'y',&data,&size) <= 0) break;
            if (size == 5 && !forward_report(data)) b->disconnected = 1;
            if (sd_bus_message_exit_container(m) < 0) break;
        } else if ((!strcmp(iface,"org.bluez.Device1") && !strcmp(key,"Connected")) ||
                   (!strcmp(iface,GATT) && !strcmp(key,"Notifying"))) {
            int enabled;
            if (sd_bus_message_read(m,"v","b",&enabled) <= 0) break;
            if (!enabled) b->disconnected = 1;
        } else if (sd_bus_message_skip(m,"v") < 0) break;
        if (sd_bus_message_exit_container(m) < 0) break;
    }
    return 0;
}

static int blue_open(Blue *b, const char *device) {
    if (sd_bus_open_system(&b->bus) < 0) return 0;
    sd_bus_set_method_call_timeout(b->bus,5000000);
    if (!device) return collect(b,NULL,NULL,NULL) >= 0;
    if (strncmp(device,"/org/bluez/hci",14) || !strstr(device,"/dev_") || !sd_bus_object_path_is_valid(device)) return 0;
    int connected = 0;
    char root[512] = {0};
    if (sd_bus_get_property_trivial(b->bus,BLUEZ,device,"org.bluez.Device1","Connected",NULL,'b',&connected) < 0 ||
        !connected || collect(b,device,NULL,root) < 0 || !root[0] ||
        collect(b,device,root,NULL) < 0 || !b->input[0]) return 0;
    if (sd_bus_match_signal(b->bus,NULL,BLUEZ,device,PROPERTIES,"PropertiesChanged",changed,b) < 0 ||
        sd_bus_match_signal(b->bus,NULL,BLUEZ,b->input,PROPERTIES,"PropertiesChanged",changed,b) < 0 ||
        sd_bus_call_method(b->bus,BLUEZ,b->input,GATT,"StartNotify",NULL,NULL,NULL) < 0) return 0;
    b->subscribed = 1;
    return 1;
}

static void blue_close(Blue *b) {
    if (b->subscribed && !b->disconnected)
        sd_bus_call_method(b->bus,BLUEZ,b->input,GATT,"StopNotify",NULL,NULL,NULL);
    sd_bus_flush_close_unref(b->bus);
}

// Output has a separate connection so a write never blocks notifications.
static int blue_write(sd_bus *bus, const char *path, const uint8_t data[4]) {
    sd_bus_message *m = NULL;
    if (sd_bus_message_new_method_call(bus,&m,BLUEZ,path,GATT,"WriteValue") < 0) return 0;
    int ok = sd_bus_message_append_array(m,'y',data,4) >= 0 &&
             sd_bus_message_open_container(m,'a',"{sv}") >= 0 &&
             sd_bus_message_close_container(m) >= 0 &&
             sd_bus_call(bus,m,500000,NULL,NULL) >= 0;
    sd_bus_message_unref(m);
    return ok;
}
