#requires -Version 7.5
# Glue only. The project owns all state, input interpretation and simulation.
param([Parameter(Mandatory)][string]$Unit,[string]$HotSchema)
$ErrorActionPreference='Stop'
if ($PSBoundParameters.ContainsKey('HotSchema') -and $HotSchema -cnotmatch '\A[a-f0-9]{64}\z') {
    throw 'Invalid gameplay reload schema'
}
# This historical host ABI expects an array return. A frame-v2 Player must
# consume the Session outputs and cannot be exported by this older emitter.
if (Select-String -LiteralPath $Unit -SimpleMatch 'fn_m0__project_frame_api(' -Quiet) {
    throw 'Frame API 2 requires a Session-aware Wang Player. This legacy WValue export only supports list-returning projects.'
}
foreach ($name in 'project_create','project_frame','project_speed') {
    if (!(Select-String -LiteralPath $Unit -SimpleMatch "static WValue fn_m0__${name}(" -Quiet)) {
        throw "Missing project game entry: $name"
    }
}
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

#define BE_PROJECT_GAME 1
extern "C" void* BEGameCreate(void) {
    try {
        auto state = fn_m0__project_create({});
        if (!state.obj) return nullptr;
        return new WValue(std::move(state));
    } catch (...) { return nullptr; }
}
extern "C" void BEGameDestroy(void* game) {
    delete static_cast<WValue*>(game);
}
// On the simulation thread at activation. No frame is consumed here.
extern "C" int32_t BEGameSpeed(void* game, int32_t speed) {
    if (!game || speed < 0 || speed > 4) return 0;
    try {
        const auto result = fn_m0__project_speed({*static_cast<WValue*>(game),WValue::integer(speed)});
        return result.i >= 1 && result.i <= 4 ? 1 : 0;
    } catch (...) { return 0; }
}
extern "C" int32_t BEGameFrame(void* game, int32_t ticks, int32_t buttons, float* out68) {
    if (!game || !out68 || ticks < 0 || ticks > 8 || buttons < 0 || buttons > 255) return 0;
    try {
        auto result = fn_m0__project_frame({*static_cast<WValue*>(game),
            WValue::integer(ticks), WValue::integer(buttons)});
        if (!result.arr || result.arr->size() != 68) return 0;
        float scratch[68];
        for (int i=0; i<68; ++i) {
            const auto& item = (*result.arr)[i];
            if (!item.is_number()) return 0;
            const double n = item.number();
            if (!std::isfinite(n) || std::abs(n) > 16777215.0) return 0;
            scratch[i] = float(n);
        }
        std::memcpy(out68, scratch, sizeof(scratch));
        return 1;
    } catch (...) { return 0; }
}
'@

if (Select-String -LiteralPath $Unit -SimpleMatch 'static WValue fn_m0__project_sprites(' -Quiet) {
    Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'
#define BE_PROJECT_SPRITES 1
extern "C" int32_t BEGameSprites(void* game, int32_t width, int32_t height, float* out8192) {
    if (!game || !out8192 || width < 1 || width > 65536 || height < 1 || height > 65536) return -1;
    try {
        auto result = fn_m0__project_sprites({*static_cast<WValue*>(game),
            WValue::integer(width), WValue::integer(height)});
        if (!result.arr) return -1;
        const auto n = result.arr->size();
        if (!n || n > 8192 || n % 8) return -1;
        float batch[8192];
        for (size_t i=0; i<n; ++i) {
            const auto& item = (*result.arr)[i];
            if (!item.is_number()) return -1;
            const double v = item.number();
            if (!std::isfinite(v)) return -1;
            switch (i % 8) {
                case 4: if (v < 0 || v > 4159 || v != std::floor(v) || (v >= 256 && v < 4096)) return -1; break;
                case 5: if (v < 0 || v > 16777215 || v != std::floor(v)) return -1; break;
                case 6: if (v < 0 || v > 1) return -1; break;
                case 2: if (!v) return -1; break;
                case 3: if (v <= 0) return -1; break;
            }
            if ((i%8 < 4 || i%8 == 7) && std::abs(v)>65536) return -1;
            batch[i] = float(v);
        }
        std::memcpy(out8192, batch, n*sizeof(float));
        return int32_t(n/8);
    } catch (...) { return -1; }
}
'@
}
if ($HotSchema) {
    Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value ('#define BE_HOT_SCHEMA "' + $HotSchema + '"')
    & "$PSScriptRoot/game-snapshot.ps1" -Unit $Unit
}
