# WGL implementation only, appended after the Windows player journal.
param([Parameter(Mandatory)][string]$Unit,[switch]$Sprites)
$ErrorActionPreference = 'Stop'
$pipeline=if ($Sprites) { 'sprite' } else { 'player' }
foreach ($stage in 'vert','frag') {
    # Desktop GLSL and the Android player share the exact vertex ABI and lighting.
    $shader = Get-Content -LiteralPath "$PSScriptRoot/../android/shaders/$pipeline.$stage" -Raw
    $shader = $shader.Replace('uniform highp ','uniform ')
    $shader = $shader.Replace('#version 300 es','#version 330 core') -replace '(?m)^precision highp \w+;',''
    Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value ('static const char* '+$stage+'Source = R"glsl('+$shader+')glsl";')
}
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

#include <windows.h>
#include <commctrl.h>
#include <GL/gl.h>
#pragma comment(lib, "opengl32.lib")
#pragma comment(lib, "comctl32.lib")
template<class T> static T gl_entry(const char* name) {
    auto p = wglGetProcAddress(name);
    if (uintptr_t(p) <= 3 || uintptr_t(p)==UINTPTR_MAX)
        throw std::runtime_error(std::string("WGL entry unavailable: ")+name);
    return reinterpret_cast<T>(p);
}
// The Windows OpenGL 1.1 header does not expose the array API.
static constexpr GLenum GL_TEXTURE_2D_ARRAY = 0x8C1A;
static constexpr GLenum GL_TEXTURE_DEPTH = 0x8071;

#ifdef BE_PROFILE_IDS
// Optional, context-local GL timestamps. Only successfully swapped frames
// enter the FIFO. A full FIFO drops instrumentation, never a draw.
class BeWGLTimer {
    static constexpr GLenum timestamp=0x8E28; // GL_TIMESTAMP
    static constexpr unsigned capacity=8;
    GLuint queries[2*capacity]{};
    uint64_t sequences[capacity]{},session{};
    unsigned head{},pending{};
    bool attempted{},enabled{};
    void (APIENTRY* glDeleteQueries)(GLsizei,const GLuint*){};
    void (APIENTRY* glQueryCounter)(GLuint,GLenum){};
    void (APIENTRY* glGetQueryObjectiv)(GLuint,GLenum,GLint*){};
    void (APIENTRY* glGetQueryObjectui64v)(GLuint,GLenum,uint64_t*){};

    bool init() noexcept {
        try {
            auto bits=gl_entry<void(APIENTRY*)(GLenum,GLenum,GLint*)>("glGetQueryiv");
            auto generate=gl_entry<void(APIENTRY*)(GLsizei,GLuint*)>("glGenQueries");
            glDeleteQueries=gl_entry<decltype(glDeleteQueries)>("glDeleteQueries");
            glQueryCounter=gl_entry<decltype(glQueryCounter)>("glQueryCounter");
            glGetQueryObjectiv=gl_entry<decltype(glGetQueryObjectiv)>("glGetQueryObjectiv");
            glGetQueryObjectui64v=gl_entry<decltype(glGetQueryObjectui64v)>("glGetQueryObjectui64v");
            GLint width=0;
            bits(timestamp,0x8864 /* QUERY_COUNTER_BITS */,&width);
            if (glGetError()!=GL_NO_ERROR || width<30) return false;
            generate(2*capacity,queries);
            if (glGetError()!=GL_NO_ERROR) return false;
            for (GLuint id : queries) if (!id) return false;
            return true;
        } catch (...) { return false; } // Missing WGL entry: CPU metrics still work.
    }
    unsigned tail() const { return (head+pending)%capacity; }
    bool poll(BePerformanceStream& perf) {
        // ARB_timer_query: availability of the later timestamp guarantees
        // availability of every earlier timestamp on this context.
        const auto pair=queries+2*head;
        GLint ready=0;
        glGetQueryObjectiv(pair[1],0x8867 /* QUERY_RESULT_AVAILABLE */,&ready);
        if (glGetError()!=GL_NO_ERROR) return false;
        if (!ready) return true;
        uint64_t start=0,stop=0;
        glGetQueryObjectui64v(pair[0],0x8866 /* QUERY_RESULT */,&start);
        glGetQueryObjectui64v(pair[1],0x8866,&stop);
        if (glGetError()!=GL_NO_ERROR) return false;
        if (stop>start) perf.gpuSample(sequences[head],stop-start);
        head=(head+1)%capacity;
        --pending;
        return true;
    }
public:
    bool attached() const { return attempted; }
    void release() noexcept {
        if (queries[0]) {
            glDeleteQueries(2*capacity,queries);
            glGetError(); // Do not leak an optional query error to presentation.
        }
        *this={};
    }
    bool begin(BePerformanceStream* perf) {
        if (!perf || perf->replaying()) {
            if (attempted) release();
            return false;
        }
        if (!attempted || session!=perf->generation()) {
            release();
            session=perf->generation();
            attempted=true;
            enabled=init();
        }
        if (enabled && pending) enabled=poll(*perf);
        if (!enabled || pending==capacity) return false;
        glQueryCounter(queries[2*tail()],timestamp);
        enabled=glGetError()==GL_NO_ERROR;
        return enabled;
    }
    bool end() {
        glQueryCounter(queries[2*tail()+1],timestamp);
        enabled=glGetError()==GL_NO_ERROR;
        return enabled;
    }
    void presented(uint64_t seq) {
        sequences[tail()]=seq;
        ++pending;
    }
};
#endif

class BeWGL final {
#ifdef BE_PROFILE_IDS
    BeWGLTimer timer;
#endif
    HWND win{};
    HDC dc{};
    HGLRC context{};
    bool hooked{}, printing{}, captured{};
    int presentedWidth{}, presentedHeight{};
    std::vector<BYTE> printPixels;
    bool printClient(HDC target) {
        if (!target || !presentedWidth || !IsWindowVisible(win) || IsIconic(GetAncestor(win,GA_ROOT)) ||
            wglGetCurrentContext()!=context || wglGetCurrentDC()!=dc) return false;
        const DWORD kind=GetObjectType(target);
        if (kind!=OBJ_DC && kind!=OBJ_MEMDC && kind!=OBJ_ENHMETADC) return false;
        RECT bounds{};
        if (!GetClientRect(win,&bounds)) return false;
        const int w=bounds.right,h=bounds.bottom;
        if (w!=presentedWidth || h!=presentedHeight || w<1 || h<1 ||
            w>8192 || h>8192 || size_t(w)*h>16777216) return false;
        GLint read=0,pack=0,fbo=0;
        glGetIntegerv(0x88ED /* PIXEL_PACK_BUFFER_BINDING */,&pack);
        glGetIntegerv(0x8CAA /* READ_FRAMEBUFFER_BINDING */,&fbo);
        glGetIntegerv(GL_READ_BUFFER,&read);
        if (pack || fbo || !read) return false;
        // No game tick, scene replay or desktop DC. The only CPU copy is on
        // demand, with the same bottom-up BGRA convention as the GPU probe.
        printPixels.assign(size_t(w)*h*4,0);
        if (glGetError()!=GL_NO_ERROR) return false;
        glPushClientAttrib(GL_CLIENT_PIXEL_STORE_BIT);
        if (glGetError()!=GL_NO_ERROR) return false;
        glPixelStorei(GL_PACK_ALIGNMENT,4);
        glPixelStorei(GL_PACK_ROW_LENGTH,0);
        glPixelStorei(GL_PACK_SKIP_PIXELS,0);
        glPixelStorei(GL_PACK_SKIP_ROWS,0);
        glReadBuffer(GL_FRONT);
        glReadPixels(0,0,w,h,0x80E1 /* BGRA */,GL_UNSIGNED_BYTE,printPixels.data());
        glReadBuffer(read);
        glPopClientAttrib();
        if (glGetError()!=GL_NO_ERROR) return false;
        BITMAPINFO bi{};
        bi.bmiHeader.biSize=sizeof(BITMAPINFOHEADER);
        bi.bmiHeader.biWidth=w;
        bi.bmiHeader.biHeight=h;
        bi.bmiHeader.biPlanes=1;
        bi.bmiHeader.biBitCount=32;
        bi.bmiHeader.biCompression=BI_RGB;
        return SetDIBitsToDevice(target,0,0,w,h,0,0,0,h,printPixels.data(),&bi,DIB_RGB_COLORS)>0;
    }
    static LRESULT CALLBACK capture(HWND hwnd,UINT msg,WPARAM key,LPARAM data,UINT_PTR id,DWORD_PTR ref) {
        auto& self=*reinterpret_cast<BeWGL*>(ref);
        // On this WGL driver cross-process PrintWindow(PW_RENDERFULLCONTENT)
        // redirects a synchronous WM_PAINT instead of sending WM_PRINTCLIENT.
        // With SetParent, Windows can also queue a full invalidation to the
        // sibling in the attached input queue. Do not infer that every paint
        // was sent. No invalidation is generated by our presentation loop.
        bool redirected=false;
        if (msg==WM_PAINT && !key && self.presentedWidth) {
            RECT region{};
            redirected=(InSendMessageEx(nullptr)&ISMEX_SEND) ||
                ((GetWindowLongPtrW(hwnd,GWL_STYLE)&WS_CHILD) && GetUpdateRect(hwnd,&region,FALSE)
                 && !region.left && !region.top && region.right==self.presentedWidth
                 && region.bottom==self.presentedHeight);
        }
        if (msg==WM_NCDESTROY) {
            RemoveWindowSubclass(hwnd,capture,id);
            self.hooked=false;
        } else if ((redirected || msg==WM_PRINTCLIENT) && !self.printing) {
            self.printing=true;
            PAINTSTRUCT ps{};
            HDC target=redirected ? BeginPaint(hwnd,&ps) : reinterpret_cast<HDC>(key);
            bool ok=false;
            try { ok=self.printClient(target); } catch (...) {}
            if (redirected && target) EndPaint(hwnd,&ps);
            self.printing=false;
            if (ok) {
                if (!self.captured) { self.captured=true; playerJournal.record("wgl-print",self.presentedWidth); }
                return 0;
            }
            if (redirected && target) return 0; // BeginPaint consumed the update.
        }
        // DefWindowProc forwards WM_PRINT/PRF_CLIENT as WM_PRINTCLIENT with
        // a translated DC, preserving nonclient painting and child offsets.
        return DefSubclassProc(hwnd,msg,key,data);
    }
    GLuint program{}, currentMesh{}, currentTexture{};
    GLint viewport{}, frame{}, sun{}, vp{}, lift{}, poses{}, gameFit{};
    GLuint instances{};
    GLuint hdTexture{};
    GLint hdSampler{};
    void (APIENTRY* glActiveTexture)(GLenum){};
    void (APIENTRY* glDeleteProgram)(GLuint){};
    void (APIENTRY* glTexImage3D)(GLenum,GLint,GLint,GLsizei,GLsizei,GLsizei,GLint,GLenum,GLenum,const void*){};
    void (APIENTRY* glUniformMatrix4fv)(GLint,GLsizei,GLboolean,const GLfloat*){};
    void (APIENTRY* glUniform4fv)(GLint,GLsizei,const GLfloat*){};
    void (APIENTRY* glUniform1f)(GLint,GLfloat){};
    void (APIENTRY* glGenBuffers)(GLsizei,GLuint*){};
    void (APIENTRY* glDeleteBuffers)(GLsizei,const GLuint*){};
    void (APIENTRY* glBindBuffer)(GLenum,GLuint){};
    void (APIENTRY* glBufferData)(GLenum,ptrdiff_t,const void*,GLenum){};
    void (APIENTRY* glEnableVertexAttribArray)(GLuint){};
    void (APIENTRY* glVertexAttribPointer)(GLuint,GLint,GLenum,GLboolean,GLsizei,const void*){};
#if defined(BE_PROJECT_SPRITES) || defined(BE_PARTICLES)
    void (APIENTRY* glVertexAttribDivisor)(GLuint,GLuint){};
    void (APIENTRY* glUniform2f)(GLint,GLfloat,GLfloat){};
    void (APIENTRY* glBufferSubData)(GLenum,ptrdiff_t,ptrdiff_t,const void*){};
    void (APIENTRY* glDrawArraysInstanced)(GLenum,GLint,GLsizei,GLsizei){};
#endif
#if defined(BE_PARTICLES) || defined(BE_POST)
    void (APIENTRY* glBindVertexArray)(GLuint){};
    void (APIENTRY* glDeleteVertexArrays)(GLsizei,const GLuint*){};
    void (APIENTRY* useProgram)(GLuint){};
#endif
#ifdef BE_POST
    GLuint postProgram{}, postVao{}, postColor{};
    int postWidth{}, postHeight{};
    void drawPost(int w,int h) {
        // Unit 0 holds the scene array. Bind a separate 2D target on that
        // same unit, leaving the array and the main VAO's attributes intact.
        GLint previous=0;
        glGetIntegerv(GL_TEXTURE_BINDING_2D,&previous);
        if (glGetError()!=GL_NO_ERROR) throw std::runtime_error("WGL draw before post failed");
        glPushAttrib(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT | GL_POLYGON_BIT | GL_PIXEL_MODE_BIT);
        if (glGetError()!=GL_NO_ERROR) throw std::runtime_error("WGL post state save failed");
        glBindTexture(GL_TEXTURE_2D,postColor);
        if (w!=postWidth || h!=postHeight)
            glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA8,w,h,0,GL_RGBA,GL_UNSIGNED_BYTE,nullptr);
        // Snapshot the composed back buffer on the GPU; never sample the
        // active draw target. GL_PIXEL_MODE_BIT restores the read buffer.
        glReadBuffer(GL_BACK);
        glCopyTexSubImage2D(GL_TEXTURE_2D,0,0,0,0,0,w,h);
        glDisable(GL_DEPTH_TEST);
        glDisable(GL_CULL_FACE);
        glDisable(GL_BLEND);
        glDisable(GL_DITHER);
        useProgram(postProgram);
        glBindVertexArray(postVao);
        glDrawArrays(GL_TRIANGLES,0,3);
        glBindVertexArray(0);
        useProgram(program);
        glBindTexture(GL_TEXTURE_2D,GLuint(previous));
        glPopAttrib();
        if (glGetError()!=GL_NO_ERROR) {
            postWidth=postHeight=0;
            throw std::runtime_error("WGL post processing failed");
        }
        postWidth=w;
        postHeight=h;
    }
#endif
#ifdef BE_PARTICLES
    GLuint particleProgram{}, particleVao{}, particleBuffer{};
    void (APIENTRY* glBlendFuncSeparate)(GLenum,GLenum,GLenum,GLenum){};
    void drawParticles(const BeParticleBatch& fx) {
        if (!fx.count) return;
        if (fx.count>4096) throw std::runtime_error("Invalid particle batch");
        // This compatibility context owns program and VAO 0 for both main
        // pipelines. ARRAY_BUFFER is global, not part of VAO state.
        GLint buffer=0;
        glGetIntegerv(0x8894 /* ARRAY_BUFFER_BINDING */,&buffer);
        glPushAttrib(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT | GL_POLYGON_BIT);
        if (glGetError()!=GL_NO_ERROR) throw std::runtime_error("WGL scene or particle state error");
        useProgram(particleProgram);
        glBindVertexArray(particleVao);
        glBindBuffer(0x8892,particleBuffer);
        glBufferSubData(0x8892,0,fx.count*32,fx.data);
        glDisable(GL_CULL_FACE);
        glDepthMask(GL_FALSE);
        glDepthFunc(GL_LEQUAL);
        if (fx.canvas) glDisable(GL_DEPTH_TEST); else glEnable(GL_DEPTH_TEST);
        glEnable(GL_BLEND);
        glBlendFuncSeparate(GL_SRC_ALPHA,GL_ONE_MINUS_SRC_ALPHA,GL_ONE,GL_ONE_MINUS_SRC_ALPHA);
        glDrawArraysInstanced(GL_TRIANGLE_STRIP,0,4,GLsizei(fx.count));
        glBindVertexArray(0);
        glBindBuffer(0x8892,GLuint(buffer));
        useProgram(program);
        glPopAttrib();
    }
#endif

    void init(bool probe) {
        dc = GetDC(win);
        PIXELFORMATDESCRIPTOR fmt{};
        fmt.nSize = sizeof(fmt);
        fmt.nVersion = 1;
        fmt.dwFlags = PFD_DRAW_TO_WINDOW | PFD_SUPPORT_OPENGL | PFD_DOUBLEBUFFER;
        fmt.iPixelType = PFD_TYPE_RGBA;
        fmt.cColorBits = 32;
        fmt.cDepthBits = 24;
        int index = ChoosePixelFormat(dc, &fmt);
        if (!index || !DescribePixelFormat(dc,index,sizeof(fmt),&fmt) || (fmt.dwFlags & PFD_GENERIC_FORMAT)
            || !SetPixelFormat(dc,index,&fmt)) throw std::runtime_error("platform: WGL hardware pixel format unavailable");
        context = wglCreateContext(dc);
        if (!context || !wglMakeCurrent(dc,context)) throw std::runtime_error("platform: WGL context unavailable");
        if (probe) std::cerr << "WGL renderer: " << glGetString(GL_RENDERER) << " " << glGetString(GL_VERSION) << std::endl;
        playerJournal.record("wgl",0,glGetString(GL_RENDERER));
        #define LOAD(name,ret,...) auto name = gl_entry<ret(APIENTRY*)(__VA_ARGS__)>(#name)
        LOAD(glCreateShader,GLuint,GLenum);
        LOAD(glShaderSource,void,GLuint,GLsizei,const char* const*,const GLint*);
        LOAD(glCompileShader,void,GLuint);
        LOAD(glGetShaderiv,void,GLuint,GLenum,GLint*);
        LOAD(glGetShaderInfoLog,void,GLuint,GLsizei,GLsizei*,char*);
        LOAD(glCreateProgram,GLuint);
        LOAD(glAttachShader,void,GLuint,GLuint);
        LOAD(glLinkProgram,void,GLuint);
        LOAD(glGetProgramiv,void,GLuint,GLenum,GLint*);
        LOAD(glUseProgram,void,GLuint);
        LOAD(glGetUniformLocation,GLint,GLuint,const char*);
        LOAD(glUniform1i,void,GLint,GLint);
        LOAD(glDeleteShader,void,GLuint);
        #undef LOAD
        glDeleteProgram = gl_entry<decltype(glDeleteProgram)>("glDeleteProgram");
        glTexImage3D = gl_entry<decltype(glTexImage3D)>("glTexImage3D");
        glUniformMatrix4fv = gl_entry<decltype(glUniformMatrix4fv)>("glUniformMatrix4fv");
        glUniform4fv = gl_entry<decltype(glUniform4fv)>("glUniform4fv");
        glUniform1f = gl_entry<decltype(glUniform1f)>("glUniform1f");
        glGenBuffers = gl_entry<decltype(glGenBuffers)>("glGenBuffers");
        glDeleteBuffers = gl_entry<decltype(glDeleteBuffers)>("glDeleteBuffers");
        glBindBuffer = gl_entry<decltype(glBindBuffer)>("glBindBuffer");
        glBufferData = gl_entry<decltype(glBufferData)>("glBufferData");
        glEnableVertexAttribArray = gl_entry<decltype(glEnableVertexAttribArray)>("glEnableVertexAttribArray");
        glVertexAttribPointer = gl_entry<decltype(glVertexAttribPointer)>("glVertexAttribPointer");
#if defined(BE_PROJECT_SPRITES) || defined(BE_PARTICLES)
        glVertexAttribDivisor = gl_entry<decltype(glVertexAttribDivisor)>("glVertexAttribDivisor");
        glUniform2f = gl_entry<decltype(glUniform2f)>("glUniform2f");
        glBufferSubData = gl_entry<decltype(glBufferSubData)>("glBufferSubData");
        glDrawArraysInstanced = gl_entry<decltype(glDrawArraysInstanced)>("glDrawArraysInstanced");
#endif
#ifdef BE_PROJECT_SPRITES
        glActiveTexture = gl_entry<decltype(glActiveTexture)>("glActiveTexture");
#endif
        program = glCreateProgram();
        auto attach = [&](GLuint target, GLenum kind, const char* source) {
            GLuint shader = glCreateShader(kind);
            glShaderSource(shader,1,&source,nullptr);
            glCompileShader(shader);
            GLint ok = 0;
            glGetShaderiv(shader,0x8B81,&ok);
            if (!ok) {
                char log[2048]{};
                glGetShaderInfoLog(shader,sizeof(log),nullptr,log);
                throw std::runtime_error(log);
            }
            glAttachShader(target,shader);
            glDeleteShader(shader);
        };
        attach(program,0x8B31,vertSource);
        attach(program,0x8B30,fragSource);
        glLinkProgram(program);
        GLint linked=0;
        glGetProgramiv(program,0x8B82,&linked);
        if (!linked) throw std::runtime_error("OpenGL 3.3 program link failed");
#if defined(BE_PARTICLES) || defined(BE_POST)
        useProgram=glUseProgram;
        auto genArrays=gl_entry<void(APIENTRY*)(GLsizei,GLuint*)>("glGenVertexArrays");
        glBindVertexArray=gl_entry<decltype(glBindVertexArray)>("glBindVertexArray");
        glDeleteVertexArrays=gl_entry<decltype(glDeleteVertexArrays)>("glDeleteVertexArrays");
#endif
#ifdef BE_POST
        postProgram=glCreateProgram();
        attach(postProgram,0x8B31,bePostVertex);
        attach(postProgram,0x8B30,bePostFragment);
        glLinkProgram(postProgram);
        glGetProgramiv(postProgram,0x8B82,&linked);
        if (!linked) throw std::runtime_error("WGL post program link failed");
        glUseProgram(postProgram);
        // A constant grade can optimize sourceColor away (location -1).
        glUniform1i(glGetUniformLocation(postProgram,"sourceColor"),0);
        genArrays(1,&postVao);
        glGenTextures(1,&postColor);
        if (!postVao || !postColor) throw std::runtime_error("WGL post resources unavailable");
        glBindTexture(GL_TEXTURE_2D,postColor);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_NEAREST);
        glBindTexture(GL_TEXTURE_2D,0);
        if (glGetError()!=GL_NO_ERROR) throw std::runtime_error("WGL post setup failed");
#endif
#ifdef BE_PARTICLES
        particleProgram=glCreateProgram();
        attach(particleProgram,0x8B31,R"glsl(#version 330 core
layout(location=0) in vec4 centerClip;
layout(location=1) in vec4 style; // clip half extents, RGB24, opacity
out vec2 corner;
flat out vec4 tint;
void main() {
    corner = vec2(gl_VertexID & 1, gl_VertexID >> 1) * 2.0 - 1.0;
    gl_Position = centerClip + vec4(corner * style.xy, 0.0, 0.0);
    uint rgb = uint(style.z);
    tint = vec4(vec3(rgb >> 16u, (rgb >> 8u) & 255u, rgb & 255u) / 255.0, style.w);
}
)glsl");
        attach(particleProgram,0x8B30,R"glsl(#version 330 core
in vec2 corner;
flat in vec4 tint;
out vec4 color;
void main() {
    color = vec4(tint.rgb, tint.a * max(0.0, 1.0-dot(corner,corner)));
}
)glsl");
        glLinkProgram(particleProgram);
        glGetProgramiv(particleProgram,0x8B82,&linked);
        if (!linked) throw std::runtime_error("WGL particle program link failed");
        glBlendFuncSeparate=gl_entry<decltype(glBlendFuncSeparate)>("glBlendFuncSeparate");
        genArrays(1,&particleVao);
        glGenBuffers(1,&particleBuffer);
        if (!particleVao || !particleBuffer) throw std::runtime_error("WGL particle buffer unavailable");
        glBindVertexArray(particleVao);
        glBindBuffer(0x8892,particleBuffer);
        glBufferData(0x8892,4096*32,nullptr,0x88E0); // STREAM_DRAW
        for (GLuint i=0;i<2;++i) {
            glEnableVertexAttribArray(i);
            glVertexAttribPointer(i,4,GL_FLOAT,GL_FALSE,32,reinterpret_cast<void*>(uintptr_t(i*16)));
            glVertexAttribDivisor(i,1);
        }
        glBindVertexArray(0);
        glBindBuffer(0x8892,0);
        if (glGetError()!=GL_NO_ERROR) throw std::runtime_error("WGL particle setup failed");
#endif
        glUseProgram(program);
        GLint sampler = glGetUniformLocation(program,"detailMap");
#ifdef BE_PROJECT_SPRITES
        viewport=glGetUniformLocation(program,"viewport");
        if (sampler<0 || viewport<0) throw std::runtime_error("Missing sprite uniforms");
        glGenBuffers(1,&instances);
        glBindBuffer(0x8892,instances);
        glBufferData(0x8892,1024*32,nullptr,0x88E0); // GL_STREAM_DRAW
        for (GLuint i=0;i<2;++i) {
            glEnableVertexAttribArray(i);
            glVertexAttribPointer(i,4,GL_FLOAT,GL_FALSE,32,reinterpret_cast<void*>(uintptr_t(i*16)));
            glVertexAttribDivisor(i,1);
        }
        if (!instances || glGetError()!=GL_NO_ERROR) throw std::runtime_error("Sprite instance buffer allocation failed");
#else
        frame = glGetUniformLocation(program,"frame");
        sun = glGetUniformLocation(program,"sun");
        vp = glGetUniformLocation(program,"vp");
        lift = glGetUniformLocation(program,"lift");
        poses = glGetUniformLocation(program,"poses[0]");
        if (frame<0 || sun<0 || vp<0 || sampler<0 || lift<0 || poses<0) throw std::runtime_error("Missing GPU uniforms");
#ifdef BE_PROJECT_GAME
        gameFit = glGetUniformLocation(program,"gameFit");
        if (gameFit<0) throw std::runtime_error("Missing project projection uniform");
#else
        const GLfloat identity[68]{};
        glUniform4fv(poses,17,identity);
#endif
#endif
        glUniform1i(sampler,0); // WGL context starts with GL_TEXTURE0 active.
#ifdef BE_PROJECT_SPRITES
        hdSampler = glGetUniformLocation(program,"hdMap");
        if (hdSampler >= 0) glUniform1i(hdSampler,1);
        // Optional full-resolution HD art layers beside the executable/cwd: "HDA1", u32 layers, w, h, RGBA8...
        if (hdSampler >= 0 && glActiveTexture) {
            HANDLE hf = CreateFileW(L"hd.bin",GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,FILE_ATTRIBUTE_NORMAL,nullptr);
            if (hf != INVALID_HANDLE_VALUE) {
                DWORD sz = GetFileSize(hf,nullptr);
                if (sz > 16 && sz < 420u*1024u*1024u) {
                    std::vector<BYTE> data(sz);
                    DWORD got = 0;
                    if (ReadFile(hf,data.data(),sz,&got,nullptr) && got == sz && !std::memcmp(data.data(),"HDA1",4)) {
                        uint32_t layers = 0, w = 0, h = 0;
                        std::memcpy(&layers,data.data()+4,4);
                        std::memcpy(&w,data.data()+8,4);
                        std::memcpy(&h,data.data()+12,4);
                        if (layers >= 1 && layers <= 64 && w > 0 && h > 0 && w <= 4096 && h <= 4096 &&
                            size_t(sz) == 16 + size_t(w) * h * layers * 4) {
                            glActiveTexture(0x84C1u);
                            glGenTextures(1,&hdTexture);
                            glBindTexture(GL_TEXTURE_2D_ARRAY,hdTexture);
                            glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_MIN_FILTER,GL_LINEAR);
                            glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
                            glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_WRAP_S,0x812Fu);
                            glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_WRAP_T,0x812Fu);
                            glTexImage3D(GL_TEXTURE_2D_ARRAY,0,GL_RGBA8,w,h,layers,0,GL_RGBA,GL_UNSIGNED_BYTE,data.data()+16);
                            glActiveTexture(0x84C0u);
                            if (glGetError() != GL_NO_ERROR) hdTexture = 0;
                        }
                    }
                }
                CloseHandle(hf);
            }
        }
#endif
#ifdef BE_PROJECT_SPRITES
        glDisable(GL_DEPTH_TEST);
        glDisable(GL_CULL_FACE);
        glEnable(GL_BLEND);
        glBlendFunc(GL_SRC_ALPHA,GL_ONE_MINUS_SRC_ALPHA);
#else
        glEnable(GL_DEPTH_TEST);
        glEnable(GL_CULL_FACE);
#endif
        glClearColor(21.f/255,33.f/255,56.f/255,1);
        if (glGetError()!=GL_NO_ERROR) throw std::runtime_error("WGL initialization failed");
        if (!probe) {
            hooked=SetWindowSubclass(win,capture,1,reinterpret_cast<DWORD_PTR>(this))!=FALSE;
            if (!hooked) throw std::runtime_error("WGL print handler unavailable");
        }
    }
    void release() noexcept {
        if (hooked) RemoveWindowSubclass(win,capture,1);
        if (context) {
            if (wglGetCurrentContext()==context) {
#ifdef BE_PROFILE_IDS
                timer.release();
#endif
#ifdef BE_POST
                if (postColor) glDeleteTextures(1,&postColor);
                if (postVao) glDeleteVertexArrays(1,&postVao);
                if (postProgram) glDeleteProgram(postProgram);
#endif
#ifdef BE_PARTICLES
                if (particleVao) glDeleteVertexArrays(1,&particleVao);
                if (particleBuffer) glDeleteBuffers(1,&particleBuffer);
                if (particleProgram) glDeleteProgram(particleProgram);
#endif
                if (instances) glDeleteBuffers(1,&instances);
                if (hdTexture) glDeleteTextures(1,&hdTexture);
                if (program) glDeleteProgram(program);
                wglMakeCurrent(nullptr,nullptr);
            }
            wglDeleteContext(context);
        }
        if (dc) ReleaseDC(win,dc);
    }
public:
    BeWGL(HWND hwnd, bool probe) : win(hwnd) {
        try { init(probe); } catch (...) { release(); throw; }
    }
    ~BeWGL() { release(); }
    BeWGL(const BeWGL&) = delete;
    BeWGL& operator=(const BeWGL&) = delete;

    unsigned texture(unsigned w,unsigned h,unsigned layers,const BYTE* pixels,bool bc7=false) {
        if (!pixels || !w || !h || !layers || w>2048 || h>2048 || layers>64 || w*h>4194304u/layers) return 0;
        GLuint next = 0;
        glGenTextures(1,&next);
        if (!next) { glGetError(); return 0; }
        glBindTexture(GL_TEXTURE_2D_ARRAY,next);
        glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_MIN_FILTER,GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_WRAP_S,GL_REPEAT);
        glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_WRAP_T,GL_REPEAT);
        if (bc7) {
            using Upload=void(APIENTRY*)(GLenum,GLint,GLenum,GLsizei,GLsizei,GLsizei,GLint,GLsizei,const void*);
            const auto compressed=gl_entry<Upload>("glCompressedTexImage3D");
            compressed(GL_TEXTURE_2D_ARRAY,0,0x8E8C,w,h,layers,0,((w+3)/4)*((h+3)/4)*16*layers,pixels);
        } else glTexImage3D(GL_TEXTURE_2D_ARRAY,0,GL_RGBA8,w,h,layers,0,GL_RGBA,GL_UNSIGNED_BYTE,pixels);
        GLint depth=0;
        glGetTexLevelParameteriv(GL_TEXTURE_2D_ARRAY,0,GL_TEXTURE_DEPTH,&depth);
        if (glGetError()!=GL_NO_ERROR || depth!=GLint(layers)) {
            glDeleteTextures(1,&next);
            glBindTexture(GL_TEXTURE_2D_ARRAY,currentTexture);
            return 0;
        }
        currentTexture=next;
        return next;
    }
    unsigned mesh(const float* data,size_t bytes) {
#ifdef BE_PROJECT_SPRITES
        return 0; // The atlas pass submits only a per-frame instance buffer.
#else
        if (!data || !bytes || bytes%132 || bytes>65536u*132u) return 0;
        GLuint id=0;
        glGenBuffers(1,&id);
        if (!id) { glGetError(); return 0; }
        glBindBuffer(0x8892,id);
        glBufferData(0x8892,ptrdiff_t(bytes),data,0x88E4);
        if (glGetError()!=GL_NO_ERROR) {
            glDeleteBuffers(1,&id);
            return 0;
        }
        return id;
#endif
    }
    void dropMesh(unsigned id) {
        if (!id) return;
        glDeleteBuffers(1,&id);
        if (currentMesh==id) currentMesh=0;
    }
    void dropTexture(unsigned id) {
        if (!id) return;
        glDeleteTextures(1,&id);
        if (currentTexture==id) currentTexture=0;
    }
    void restoreTexture(unsigned id) {
        if (!id) return;
        glBindTexture(GL_TEXTURE_2D_ARRAY,id);
        currentTexture=id;
    }
    bool bind(unsigned meshId,unsigned textureId,const float* uniforms21) {
        if (!textureId) return false;
#ifndef BE_PROJECT_SPRITES
        if (!meshId || !uniforms21) return false;
        glBindBuffer(0x8892,meshId);
        int sizes[] = {3,3,1,3,1};
        for (int i=0,offset=0; i<5; ++i) {
            glEnableVertexAttribArray(i);
            glVertexAttribPointer(i,sizes[i],GL_FLOAT,GL_FALSE,44,reinterpret_cast<void*>(uintptr_t(offset)));
            offset += 4*sizes[i];
        }
        glUniformMatrix4fv(vp,1,GL_FALSE,uniforms21);
        glUniform4fv(sun,1,uniforms21+16);
#endif
        restoreTexture(textureId);
        if (glGetError()!=GL_NO_ERROR) {
            currentMesh=currentTexture=0;
            return false;
        }
        currentMesh=meshId;
        return true;
    }
    bool draw(int w,int h,unsigned textureId,unsigned meshId,int count,const float* constants96,
              const float* instancesOrNull,void* bgraBottomUpOrNull
#ifdef BE_PARTICLES
              ,const BeParticleBatch& fx
#endif
#ifdef BE_PROFILE_IDS
              ,BePerformanceStream* perf
#endif
              ) {
#ifdef BE_PROFILE_IDS
        const bool mainPass=!perf || perf->drawMain();
#ifdef BE_PARTICLES
        const bool particlePass=!perf || perf->drawParticles();
#endif
        if (perf) perf->beginDraw(mainPass ? count : 0);
#else
        constexpr bool mainPass=true,particlePass=true;
#endif
        if (w<=0 || h<=0 || !constants96 || count<=0 || !textureId)
            throw std::runtime_error("Invalid WGL draw");
        if ((meshId!=currentMesh || textureId!=currentTexture) && !bind(meshId,textureId,constants96))
            throw std::runtime_error("WGL draw binding failed");
        glViewport(0,0,w,h);
#ifdef BE_PROFILE_IDS
        // Keep renderer errors separate from optional query failures.
        if ((perf || timer.attached()) && glGetError()!=GL_NO_ERROR)
            throw std::runtime_error("WGL presentation failed");
        bool timed=timer.begin(perf);
#endif
        glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
        if (mainPass) {
#ifdef BE_PROJECT_SPRITES
            if (count>1024 || !instancesOrNull) throw std::runtime_error("Invalid Wang sprite batch");
            if (hdTexture && glActiveTexture) {
                glActiveTexture(0x84C1u);
                glBindTexture(GL_TEXTURE_2D_ARRAY,hdTexture);
                glActiveTexture(0x84C0u);
            }
            glUniform2f(viewport,constants96[94],constants96[95]);
            glBufferSubData(0x8892,0,count*32,instancesOrNull);
            glDrawArraysInstanced(GL_TRIANGLES,0,6,count);
#else
            if (!meshId) throw std::runtime_error("Missing WGL mesh");
#ifdef BE_PROJECT_GAME
            glUniform4fv(poses,17,constants96+24);
            glUniform1f(gameFit,constants96[93]);
#endif
            glUniform1f(lift,constants96[92]);
            glUniform4fv(frame,1,constants96+20);
            glDrawArrays(GL_TRIANGLES,0,count);
#endif
        }
#ifdef BE_PARTICLES
        if (particlePass) drawParticles(fx);
#endif
#ifdef BE_POST
#ifdef BE_PROFILE_IDS
        if (!perf || perf->drawPost())
#endif
            drawPost(w,h);
#endif
#ifdef BE_PROFILE_IDS
        if (timed) {
            if (glGetError()!=GL_NO_ERROR) throw std::runtime_error("WGL presentation failed");
            timed=timer.end();
        }
#ifdef BE_PARTICLES
        if (perf && particlePass) perf->particleBatch(fx);
#endif
#endif
#ifdef BE_FRAME_COUNT
        glFinish();
#endif
        if (bgraBottomUpOrNull) glReadPixels(0,0,w,h,0x80E1 /* BGRA */,GL_UNSIGNED_BYTE,bgraBottomUpOrNull);
        if (glGetError()!=GL_NO_ERROR) throw std::runtime_error("WGL presentation failed");
#ifdef BE_PROFILE_IDS
        if (perf) perf->presentStart=std::chrono::steady_clock::now();
#endif
        if (!SwapBuffers(dc)) throw std::runtime_error("WGL presentation failed");
#ifdef BE_PROFILE_IDS
        if (perf) {
            perf->presentEnd=std::chrono::steady_clock::now();
            if (timed) timer.presented(perf->nextSequence());
        }
#endif
        presentedWidth=w;
        presentedHeight=h;
        return true;
    }
};
'@
