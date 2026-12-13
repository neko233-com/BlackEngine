# Only validated integers enter the temporary Windows gameplay translation unit.
param([Parameter(Mandatory)][string]$Unit, [Parameter(Mandatory)][int[]]$KeyboardMap, [switch]$Sprites)
$ErrorActionPreference='Stop'
$loader="$PSScriptRoot/../keyboard-map.ps1"
$bindings=(& $loader -Map $KeyboardMap -Sprites:$Sprites) -join ','
$standard=(& $loader -Map $null -Sprites:$Sprites) -join ','
$source=@'

struct ProjectKeyboard {
    // be.keyboard/1 declaration order, followed by the reserved R key.
    static constexpr BYTE project[]={@KEYS@,128};
    static constexpr BYTE standard[]={@STANDARD@,128};
    static constexpr bool custom=@CUSTOM@;
    static_assert(sizeof(project)==51 && sizeof(standard)==51);
    const BYTE* map=project;
    bool pressed[51]{};
    unsigned down{}, taps{};
    static int slot(WPARAM key) {
        if (key=='R') return 50;
        if (key>='A' && key<='Z') return int(key-'A')-(key>'R');
        if (key>='0' && key<='9') return 25+int(key-'0');
        if (key>=VK_NUMPAD0 && key<=VK_NUMPAD9) return 35+int(key-VK_NUMPAD0);
        switch (key) {
            case VK_LEFT: return 45;
            case VK_RIGHT: return 46;
            case VK_UP: return 47;
            case VK_DOWN: return 48;
            case VK_SPACE: return 49;
            default: return -1;
        }
    }
    void clear() {
        for (auto& key:pressed) key=false;
        down=taps=0;
    }
    unsigned held() const {
#ifdef BE_PROJECT_SPRITES
        return down & 15u; // choices and restart are edges
#else
        return down & 127u;
#endif
    }
    BYTE update(WPARAM key,bool press) {
        const int index=slot(key);
        if (index<0 || pressed[index]==press) return 0;
        pressed[index]=press;
        if (!press) {
            // Rebuild only on transitions, never on the rendering hot path.
            // Releasing one alias cannot clear another source of the same bit.
            down=0;
            for (int i=0;i<51;++i) if (pressed[i]) down|=map[i];
            return 0;
        }
        const unsigned edge=map[index] & ~down;
        down|=map[index];
        taps|=edge;
#ifdef BE_PROJECT_SPRITES
        if (edge&112) return 1;
#else
        if (edge&64) return 1;
        // Unassigned 2 keeps the independent secondary scene/audio cue.
        if (!map[index] && (key=='2' || key==VK_NUMPAD2)) return 2;
#endif
        return 0;
    }
};
'@
Add-Content -LiteralPath $Unit -Encoding ascii -Value $source.Replace('@KEYS@',$bindings).Replace(
    '@STANDARD@',$standard).Replace('@CUSTOM@',([int]($bindings -cne $standard)).ToString())
