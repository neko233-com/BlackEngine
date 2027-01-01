// Linux x64 native boundary. The Wang child owns the game-facing state.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <linux/input.h>
#include <linux/hidraw.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/ioctl.h>
#include <sys/prctl.h>
#include <sys/wait.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>
#include "../../hardware/wire.h"
#include "BlueZ.h"

enum Mode { PAD, HID, USB, SERIAL, STREAM, BLE };
static enum Mode mode;
static int device = -1, child_in = -1, child_out = -1, feedback;
static pid_t child;
static volatile sig_atomic_t exiting;
static struct termios saved;
static int restore_tty;
static Snapshot state;
static int effect = -1;
static sd_bus *outbus;

static int64_t now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC,&ts);
    return (int64_t)ts.tv_sec*1000 + ts.tv_nsec/1000000;
}
static void stop(int sig) { (void)sig; exiting = 1; }
static int send_input(const char *s, size_t n) {
    ssize_t written;
    do { written = write(child_in,s,n); } while (written < 0 && errno == EINTR);
    if (written != (ssize_t)n) { exiting = 1; return 0; }
    return 1;
}
static int forward_report(const unsigned char *data) {
    char line[15];
    return !report(data,line) || send_input(line,sizeof line);
}

static int spawn_game(char **command) {
    char path[PATH_MAX], *monitor[] = {path,NULL};
    if (!command) {
        ssize_t n = readlink("/proc/self/exe",path,sizeof path-1);
        if (n <= 0 || n >= (ssize_t)sizeof path-1) return 0;
        path[n] = 0;
        char *leaf = strrchr(path,'/');
        if (!leaf || (size_t)(leaf-path)+sizeof "/Monitor" > sizeof path) return 0;
        strcpy(leaf,"/Monitor");
        command = monitor;
    }
    int input[2], output[2];
    if (pipe2(input,O_CLOEXEC) || pipe2(output,O_CLOEXEC)) return 0;
    const pid_t parent = getpid();
    child = fork();
    if (child < 0) return 0;
    if (!child) {
        if (prctl(PR_SET_PDEATHSIG,SIGTERM) || getppid() != parent ||
            dup2(input[0],STDIN_FILENO) < 0 || dup2(output[1],STDOUT_FILENO) < 0) _exit(126);
        execv(command[0],command);
        _exit(127);
    }
    close(input[0]); close(output[1]);
    child_in = input[1]; child_out = output[0];
    return fcntl(child_in,F_SETFL,O_NONBLOCK) == 0;
}

#define HAS(array,bit) (((array)[(bit)/8] >> ((bit)%8)) & 1)
static struct input_absinfo axes[ABS_CNT];
static unsigned char keys[(KEY_CNT+7)/8], abs_bits[(ABS_CNT+7)/8];
static int sync_pad(void) {
    if (ioctl(device,EVIOCGKEY(sizeof keys),keys) < 0) return 0;
    for (int i=0; i<ABS_CNT; i++)
        if (HAS(abs_bits,i) && ioctl(device,EVIOCGABS(i),&axes[i]) < 0) return 0;
    return 1;
}
static int stick(int code) {
    const struct input_absinfo *a = &axes[code];
    return axis(a->value,a->minimum,a->maximum);
}
static void emit_pad(int force) {
    unsigned char buttons = 0;
    if (HAS(keys,BTN_DPAD_LEFT) || axes[ABS_HAT0X].value < 0) buttons |= 1;
    if (HAS(keys,BTN_DPAD_RIGHT) || axes[ABS_HAT0X].value > 0) buttons |= 2;
    if (HAS(keys,BTN_DPAD_UP) || axes[ABS_HAT0Y].value < 0) buttons |= 4;
    if (HAS(keys,BTN_DPAD_DOWN) || axes[ABS_HAT0Y].value > 0) buttons |= 8;
    if (HAS(keys,BTN_WEST) || HAS(keys,BTN_TL) || HAS(keys,BTN_THUMB)) buttons |= 16;
    if (HAS(keys,BTN_NORTH) || HAS(keys,BTN_TR) || HAS(keys,BTN_THUMB2)) buttons |= 32;
    if (HAS(keys,BTN_SOUTH) || HAS(keys,BTN_TRIGGER)) buttons |= 64;
    char line[15];
    if (sample(&state,buttons,stick(ABS_X),stick(ABS_Y),force,line)) send_input(line,sizeof line);
}

static int evdev(int vendor, int product) {
    struct input_id id;
    unsigned char caps[(KEY_CNT+7)/8] = {0};
    if (ioctl(device,EVIOCGID,&id) < 0 || (vendor >= 0 && (vendor != id.vendor || product != id.product)) ||
        ioctl(device,EVIOCGBIT(EV_KEY,sizeof caps),caps) < 0 ||
        (!HAS(caps,BTN_SOUTH) && !HAS(caps,BTN_TRIGGER) && !HAS(caps,BTN_DPAD_UP)) ||
        ioctl(device,EVIOCGBIT(EV_ABS,sizeof abs_bits),abs_bits) < 0 || !sync_pad()) return 0;
    unsigned char ff[(FF_CNT+7)/8] = {0};
    if (ioctl(device,EVIOCGBIT(EV_FF,sizeof ff),ff) < 0 || !HAS(ff,FF_RUMBLE)) feedback = 0;
    return 1;
}

static int usb_v1(int vendor, int product) {
    struct hidraw_devinfo id;
    int size;
    struct hidraw_report_descriptor d = {0};
    if (ioctl(device,HIDIOCGRAWINFO,&id) < 0 || id.bustype != BUS_USB ||
        (uint16_t)id.vendor != vendor || (uint16_t)id.product != product ||
        ioctl(device,HIDIOCGRDESCSIZE,&size) < 0 || size < 5 || size > HID_MAX_DESCRIPTOR_SIZE) return 0;
    d.size = size;
    if (ioctl(device,HIDIOCGRDESC,&d) < 0) return 0;
    // Accept a simple, unnumbered, vendor-page application collection only.
    unsigned page=0, bits=0, count=0, input=0, output=0, apps=0, depth=0;
    for (int off=0; off<size;) {
        unsigned tag=d.value[off++], len=tag&3u, v=0;
        if (len==3) len=4;
        if (tag==0xfe || len > (unsigned)(size-off)) return 0;
        for (unsigned i=0; i<len; i++) v |= (unsigned)d.value[off++] << (8*i);
        switch (tag & 0xfc) {
        case 0x04: page=v; break;
        case 0xa0:
            if (!depth && (page!=0xff00 || v!=1 || ++apps!=1)) return 0;
            depth++; break;
        case 0xc0: if (!depth) return 0; depth--; break;
        case 0x84: case 0xa4: case 0xb4: return 0;
        case 0x74: if (v>32) return 0; bits=v; break;
        case 0x94: if (v>64) return 0; count=v; break;
        case 0x80: if (!depth) return 0; input+=bits*count; break;
        case 0x90: if (!depth) return 0; output+=bits*count; break;
        }
    }
    if (output!=32) feedback=0;
    return apps==1 && !depth && input==40;
}

static int numbered(const char *path, const char *prefix) {
    size_t n=strlen(prefix);
    return !strncmp(path,prefix,n) && path[n] && strspn(path+n,"0123456789")==strlen(path+n);
}

static int open_input(const char *arg, int vendor, int product) {
    if (mode==BLE) {
        if (!blue_open(&blue,arg)) return 0;
        if (feedback && (!blue.output[0] || sd_bus_open_system(&outbus)<0)) feedback=0;
        device=sd_bus_get_fd(blue.bus);
        return device>=0;
    }
    if (mode==STREAM) { device=STDIN_FILENO; return 1; }
    const int flags=O_NONBLOCK|O_CLOEXEC|O_NOFOLLOW;
    if (mode==SERIAL) {
        if (!numbered(arg,"/dev/ttyACM") && !numbered(arg,"/dev/ttyUSB")) return 0;
        device=open(arg,O_RDWR|O_NOCTTY|flags);
        if (device<0 || tcgetattr(device,&saved)) return 0;
        struct termios config=saved;
        cfmakeraw(&config);
        config.c_cflag |= CLOCAL|CREAD;
        config.c_cflag &= ~CRTSCTS;
        if (cfsetspeed(&config,B115200) || tcsetattr(device,TCSANOW,&config)) return 0;
        restore_tty=1;
        return 1;
    }
    if (mode==PAD && !numbered(arg,"/dev/input/event")) return 0;
    for (int i=0;i<(mode==PAD ? 1 : 256);i++) {
        char path[64];
        snprintf(path,sizeof path,mode==USB ? "/dev/hidraw%d" : "/dev/input/event%d",i);
        const char *candidate = mode==PAD ? arg : path;
        // Identify the matching device before requesting write access.
        device=open(candidate,flags|O_RDONLY);
        if (device<0) continue;
        int ok=mode==USB ? usb_v1(vendor,product) : evdev(vendor,product);
        if (ok && feedback) {
            close(device);
            device=open(candidate,flags|O_RDWR);
            if (device<0) return 0;
            ok=mode==USB ? usb_v1(vendor,product) : evdev(vendor,product);
        }
        if (ok) return 1;
        close(device); device=-1;
    }
    return 0;
}

static int rumble(Pulse p) {
    if (mode==PAD || mode==HID) {
        if (p.ms) {
            struct ff_effect f={0};
            f.type=FF_RUMBLE; f.id=effect;
            f.u.rumble.strong_magnitude=p.low*257u;
            f.u.rumble.weak_magnitude=p.high*257u;
            f.replay.length=p.ms;
            if (ioctl(device,EVIOCSFF,&f)<0) return 0;
            effect=f.id;
        }
        if (effect<0) return 1;
        struct input_event e={0};
        e.type=EV_FF; e.code=effect; e.value=p.ms ? 1 : 0;
        return write(device,&e,sizeof e)==sizeof e;
    }
    unsigned char data[5]={0};
    output_bytes(p,data+1);
    if (mode==BLE) return blue_write(outbus,blue.output,data+1);
    if (mode==USB) return write(device,data,5)==5;
    char text[9];
    hex_bytes(text,data+1,4); text[8]='\n';
    return write(mode==STREAM ? STDOUT_FILENO : device,text,9)==9;
}

// Only this worker touches force feedback. An incoming burst occupies at
// most one replaceable slot and never holds the lock during device I/O.
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t wake = PTHREAD_COND_INITIALIZER;
static int dirty, quitting;
static int errors[2];
static Pulse next;
static int64_t deadline;
static void enqueue(Pulse p) {
    pthread_mutex_lock(&lock);
    if (!dirty || next.ms || !p.ms) {
        next=p; deadline=now_ms()+p.ms; dirty=1;
        pthread_cond_signal(&wake);
    }
    pthread_mutex_unlock(&lock);
}
static void *motor(void *unused) {
    (void)unused;
    int used=0;
    for (;;) {
        pthread_mutex_lock(&lock);
        while (!dirty && !quitting) pthread_cond_wait(&wake,&lock);
        Pulse p=next;
        int64_t due=deadline;
        int stop_now=quitting;
        dirty=0;
        pthread_mutex_unlock(&lock);
        if (stop_now) break;
        int64_t left=due-now_ms();
        if (left<=0) p=(Pulse){0};
        else if (left < p.ms) p.ms=((unsigned)left+9)/10*10;
        used=1;
        if (!rumble(p)) {
            char flag=1;
            if (write(errors[1],&flag,1)<0) perror("feedback");
            break;
        }
    }
    if (used) rumble((Pulse){0});
    if (effect>=0) ioctl(device,EVIOCRMFF,effect);
    return NULL;
}

static int read_input(void) {
    static Line line;
    static int dropped;
    if (mode==PAD || mode==HID) {
        struct input_event events[32];
        ssize_t n=read(device,events,sizeof events);
        if (n<=0) return n<0 && (errno==EAGAIN || errno==EINTR);
        for (size_t i=0;i<(size_t)n/sizeof *events;i++) {
            const struct input_event *e=&events[i];
            if (e->type==EV_SYN && e->code==SYN_DROPPED) dropped=1;
            if (e->type==EV_SYN && e->code==SYN_REPORT) {
                if (dropped && !sync_pad()) return 0;
                dropped=0;
                emit_pad(0);
            } else if (!dropped && e->type==EV_KEY && e->code<KEY_CNT) {
                unsigned char bit=(unsigned char)(1u<<(e->code%8));
                if (e->value) keys[e->code/8]|=bit;
                else keys[e->code/8]&=(unsigned char)~bit;
            } else if (!dropped && e->type==EV_ABS && e->code<ABS_CNT) axes[e->code].value=e->value;
        }
        return 1;
    }
    unsigned char buf[512];
    ssize_t n=read(device,buf,sizeof buf);
    if (n<=0) return n<0 && (errno==EAGAIN || errno==EINTR);
    if (mode==USB) return n!=5 || forward_report(buf);
    for (ssize_t i=0;i<n;i++) {
        const char *record=consume(&line,buf[i]);
        unsigned char bytes[5];
        if (record && packet(record,bytes) && !forward_report(bytes)) return 0;
    }
    return 1;
}

static int loop(const char *kind) {
    pthread_t thread;
    const int output=feedback;
    if (output && (pipe2(errors,O_CLOEXEC) || pthread_create(&thread,NULL,motor,NULL))) return 1;
    char greeting[40];
    int len=snprintf(greeting,sizeof greeting,"+ 1 %s %d\n",kind,feedback);
    send_input(greeting,(size_t)len);
    const int mapped=mode==PAD || mode==HID;
    if (mapped) emit_pad(1);
    int64_t beat=now_ms()+250;
    Line reply={0};
    int result=0;
    while (!exiting) {
        int64_t delay=beat-now_ms();
        if (delay<=0) {
            if (mapped) emit_pad(1); else send_input(".\n",2);
            beat=now_ms()+250;
            delay=250;
        }
        struct pollfd fds[]={{device,POLLIN,0},{child_out,POLLIN,0},{feedback?errors[0]:-1,POLLIN,0}};
        if (mode==BLE) {
            int rc;
            while ((rc=sd_bus_process(blue.bus,NULL))>0 && !blue.disconnected && !exiting) {}
            if (rc<0 || blue.disconnected) { result=1; break; }
            fds[0].events=sd_bus_get_events(blue.bus);
        }
        if (poll(fds,3,(int)delay)<0) { if (errno==EINTR) continue; result=1; break; }
        if (fds[0].revents && mode!=BLE && !read_input()) { result=mode!=STREAM; break; }
        if (fds[2].revents) { feedback=0; send_input("! 1\n",4); }
        if (fds[1].revents) {
            unsigned char buf[512];
            ssize_t n=read(child_out,buf,sizeof buf);
            if (n<=0) break;
            for (ssize_t i=0;i<n;i++) {
                const char *record=consume(&reply,buf[i]);
                Pulse p;
                if (feedback && record && command(record,&p)) enqueue(p);
            }
        }
    }
    if (output) {
        pthread_mutex_lock(&lock);
        quitting=1;
        pthread_cond_signal(&wake);
        pthread_mutex_unlock(&lock);
        pthread_join(thread,NULL);
    }
    return result;
}

int main(int argc, char **argv) {
    if (argc==2 && !strcmp(argv[1],"--status")) {
        puts("linux-x64 evdev FF_RUMBLE hidraw BlueZ USB-CDC");
        return 0;
    }
    if (argc==2 && !strcmp(argv[1],"--list-ble")) {
        int ok=blue_open(&blue,NULL);
        blue_close(&blue);
        if (!ok) fprintf(stderr,"BlueZ system bus unavailable\n");
        return !ok;
    }
    int i=1, vendor=-1, product=-1;
    if (i<argc && !strcmp(argv[i],"--allow-rumble")) { feedback=1; i++; }
    const char *kind=NULL, *arg=NULL;
    if (i<argc) {
        const char *opt=argv[i++];
        if (!strcmp(opt,"--stream")) { mode=STREAM; kind="serial"; }
        else if (i<argc) {
            arg=argv[i++];
            if (!strcmp(opt,"--pad")) { mode=PAD; kind="pad"; }
            if (!strcmp(opt,"--serial")) { mode=SERIAL; kind="serial"; }
            if (!strcmp(opt,"--ble")) { mode=BLE; kind="ble"; }
            if (i<argc && (!strcmp(opt,"--hid") || !strcmp(opt,"--usb"))) {
                vendor=device_id(arg); product=device_id(argv[i++]);
                if (vendor>0 && product>=0) {
                    mode=!strcmp(opt,"--usb") ? USB : HID;
                    kind=mode==USB ? "usb" : "hid";
                }
            }
        }
    }
    if (!kind || (i<argc && (strcmp(argv[i],"--") || i+1>=argc || argv[i+1][0]!='/'))) {
        fprintf(stderr,"HardwareHost [--allow-rumble] --pad /dev/input/eventN | --hid VID PID | --usb VID PID | --serial /dev/ttyACMN | --ble BLUEZ_PATH | --stream [-- /absolute/game args...]\n");
        return 2;
    }
    signal(SIGPIPE,SIG_IGN); signal(SIGINT,stop); signal(SIGTERM,stop);
    if (!open_input(arg,vendor,product)) { fprintf(stderr,"Device unavailable or incompatible: %s\n",kind); return 1; }
    if (mode==HID && feedback) kind="pad";
    int rc=1, status=0;
    if (spawn_game(i==argc ? NULL : argv+i+1)) {
        rc=loop(kind);
        send_input("- 1\n",4);
        close(child_in);
        for (int n=0;n<100 && waitpid(child,&status,WNOHANG)==0;n++) {
            if (n==99) { kill(child,SIGKILL); waitpid(child,&status,0); }
            else usleep(10000);
        }
        if (!WIFEXITED(status) || WEXITSTATUS(status)!=0) rc=1;
    } else perror("game launch");
    if (restore_tty) tcsetattr(device,TCSANOW,&saved);
    if (mode==BLE) { sd_bus_flush_close_unref(outbus); blue_close(&blue); }
    else if (device>=0 && device!=STDIN_FILENO) close(device);
    return rc;
}
