// Private pipe framing shared by the two optional native OS transports.
// One selected device per process. Wang owns mapping, edges and priority.
#ifndef BE_HARDWARE_WIRE_H
#define BE_HARDWARE_WIRE_H
#include <stdint.h>
#include <stddef.h>
#include <string.h>

typedef struct { unsigned char low, high; unsigned ms; } Pulse;
typedef struct { unsigned char seq, buttons; int x, y, valid; } Snapshot;
typedef struct { char data[65]; unsigned size; int bad, pending_cr; } Line;
static const char digits[] = "0123456789abcdef";

static int hex_digit(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static int device_id(const char *s) {
    unsigned n = 0;
    if (!*s || strlen(s) > 4) return -1;
    for (; *s; ++s) {
        int d = hex_digit(*s);
        if (d < 0) return -1;
        n = n * 16 + (unsigned)d;
    }
    return (int)n;
}

static void hex_bytes(char *to, const unsigned char *src, unsigned count) {
    for (unsigned i = 0; i < count; ++i) {
        *to++ = digits[src[i] >> 4];
        *to++ = digits[src[i] & 15];
    }
}

static int packet(const char *s, unsigned char *bytes) {
    if (strlen(s) != 10) return 0;
    for (int i = 0; i < 5; ++i) {
        int a = hex_digit(s[i*2]), b = hex_digit(s[i*2+1]);
        if (a < 0 || b < 0) return 0;
        bytes[i] = (unsigned char)(16*a + b);
    }
    return 1;
}

static int report(const unsigned char *p, char line[15]) {
    if (p[0] != 1 || p[2] > 127 || p[3] == 0 || p[4] == 0) return 0;
    memcpy(line, "= 1 ", 4);
    hex_bytes(line+4, p, 5);
    line[14] = '\n';
    return 1;
}

// A heartbeat repeats an OS state, but never invents a fresh custom report.
static int sample(Snapshot *s, unsigned char mask, int x, int y, int force, char line[15]) {
    if (!force && s->valid && mask == s->buttons && x == s->x && y == s->y) return 0;
    s->valid = 1;
    s->buttons = mask; s->x = x; s->y = y;
    unsigned char p[] = {1, s->seq++, mask, (unsigned char)(128+x), (unsigned char)(128+y)};
    return report(p,line);
}

static int axis(int64_t value, int64_t lo, int64_t hi) {
    if (hi <= lo || value < lo || value > hi) return 0;
    return (int)(((value-lo)*254 + (hi-lo)/2)/(hi-lo)) - 127;
}

// Drop a malformed line in full, never accept a suffix as a command.
static const char *consume(Line *line, unsigned char c) {
    if (c == '\n') {
        int valid = !line->bad && line->size > 0;
        line->data[line->size] = 0;
        line->size = 0; line->bad = 0; line->pending_cr = 0;
        return valid ? line->data : NULL;
    }
    if (c == '\r') {
        if (line->pending_cr) line->bad = 1;
        line->pending_cr = 1;
    } else if (line->pending_cr || line->size == 64 || c < 32 || c > 126) {
        line->bad = 1;
    } else line->data[line->size++] = (char)c;
    return NULL;
}

static int command(const char *s, Pulse *p) {
    if (strncmp(s, "R 1 ", 4)) return 0;
    s += 4;
    unsigned v[3] = {0};
    for (int i = 0; i < 3; ++i) {
        if (*s < '0' || *s > '9') return 0;
        do {
            v[i] = v[i]*10 + (unsigned)(*s++ - '0');
            if (v[i] > (i == 2 ? 1000u : 255u)) return 0;
        } while (*s >= '0' && *s <= '9');
        if (*s != (i == 2 ? 0 : ' ')) return 0;
        ++s;
    }
    if (v[2]%10 || ((v[0]+v[1] == 0) != (v[2] == 0))) return 0;
    p->low = (unsigned char)v[0]; p->high = (unsigned char)v[1]; p->ms = v[2];
    return 1;
}

static void output_bytes(Pulse p, unsigned char *data) {
    data[0] = 1; data[1] = 1;
    data[2] = p.low > p.high ? p.low : p.high;
    data[3] = (unsigned char)(p.ms / 10);
}
#endif
