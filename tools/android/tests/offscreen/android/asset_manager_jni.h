#include <jni.h>
#include <stdio.h>
using AAsset = FILE;
using AAssetManager = int;
#define AASSET_MODE_BUFFER 1
AAssetManager *AAssetManager_fromJava(JNIEnv *, jobject) { return nullptr; }
AAsset *AAssetManager_open(AAssetManager *, const char *name, int) { return fopen(name, "rb"); }
void AAsset_close(AAsset *f) { fclose(f); }
long AAsset_getLength(AAsset *f) {
    fseek(f, 0, SEEK_END);
    long n = ftell(f);
    rewind(f);
    return n;
}
long AAsset_read(AAsset *f, void *p, size_t n) { return fread(p, 1, n, f); }
