#requires -Version 7.7
param([switch]$Render)
$ErrorActionPreference='Stop'
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
. "$engine/scripts/guard.ps1"
. "$engine/tools/resolve-gui.ps1"
. "$engine/scripts/bmp.ps1"
. "$engine/editor/tools/resolve-compiler.ps1"
$wang=Resolve-EditorCompiler
$gui=Get-BeGuiRoot
$editor="$engine/editor"
$oldProfile=$env:LOCALAPPDATA
$run=New-BeRunCache
try {
    $project=[IO.Directory]::CreateDirectory("$($run.FullName)/fixture").FullName
    foreach($name in 'src','assets','other','web','docs'){[void][IO.Directory]::CreateDirectory("$project/$name")}
    $page=@'
<!doctype html>
<html lang="en">
<head>
    <title>Orbit · Control panel</title>
    <style>
        .orbit {
            display: grid;
            gap: 12px;
            color: #82bdff;
            background: #171a22;
        }
    </style>
</head>
<body>
    <!-- UI mockup -->
    <main class="orbit">
        <h1>Flight controls</h1>
        <button id="launch">Launch</button>
    </main>
    <script>
        const speed = 12;
        function accelerate(step) {
            return speed + step;
        }
    </script>
</body>
</html>
'@
    $guide=@'
# Orbit controls

## Inspector

Select **Orbit** in the scene and open the `Speed` field.
Read the [control panel](../web/index.html) source.

## Visual style

```css
.orbit {
    display: grid;
    color: #82bdff;
}
```

## Speed calculation

```js
function accelerate(step) {
    const speed = 12;
    return speed + step;
}
```
'@
    [IO.File]::WriteAllText("$project/README.md",$guide)
    [IO.File]::WriteAllText("$project/docs/guide.md",$guide)
    [IO.File]::WriteAllText("$project/docs/Chapter10.md",'# Ten')
    [IO.File]::WriteAllText("$project/docs/Chapter2.md",'# Two')
    [IO.File]::WriteAllText("$project/docs/README.md",'# Nested')
    [IO.File]::WriteAllText("$project/web/index.html",$page)
    [IO.File]::WriteAllText("$project/web/types.ts",@'
export interface Board<T> {
  readonly title: string
  readonly items: T[]
}

export type Phase = "ready" | "active" | "paused"

export enum Scale {
  Normal = 1,
  Fast = 2
}

export function count<T>(board: Board<T>): number {
  return board.items.length
}

const demo = { title: "Launch", items: [1, 2, 3] } satisfies Board<number>
const label = `Items: ${count(demo)}`
'@)
    [IO.File]::WriteAllText("$project/web/theme.css",'.orbit { color: #88aaff; }')
    [IO.File]::WriteAllText("$project/web/app.js",'throw new Error("data only");')
    [IO.File]::WriteAllText("$project/web/big.js",('x' * 262145))
    [IO.File]::WriteAllBytes("$project/web/bad.css",[byte[]]@(0,1,2,3))
    [IO.File]::WriteAllText("$project/other/private.md",'outside')
    $provider=[IO.Directory]::CreateDirectory("$project/Editor/BuildTargets/scene-pack")
    foreach ($file in 'Build.wang','target.json') {
        Copy-Item -LiteralPath "$engine/editor/examples/build-target/$file" -Destination $provider.FullName
    }
    [void](New-Item -ItemType HardLink -Path "$project/docs/alias.md" -Target "$project/other/private.md")
    [IO.File]::WriteAllText("$project/src/main.wang","// code QA fixture" + [char]13 + [char]10)
    [IO.File]::WriteAllText("$project/src/blank.wang",'')
    [IO.File]::WriteAllBytes("$project/src/invalid.wang",[byte[]]@(255,254,254))
    [IO.File]::WriteAllText("$project/other/main.wang",'// outside')
    [IO.File]::WriteAllText("$project/other/single.wang",'// outside')
    [IO.File]::WriteAllText("$project/src/oversize.wang",('x' * 262145))
    [void](New-Item -ItemType HardLink -Path "$project/src/alias.wang" -Target "$project/other/main.wang")
    [void](New-Item -ItemType SymbolicLink -Path "$project/src/linked" -Target "$project/other")
    Copy-Item -LiteralPath "$engine/templates/gameplay.wang.in" -Destination "$project/src/gameplay.wang"
    Push-Location -LiteralPath $editor
    try {
        $build=Invoke-BeBuildBin -Wang $wang -Entry 'tests/CodeProbe.wang' -Root $editor -LockedEditor -RequireOwnership -OutDir "$($run.FullName)/bin" -TimeoutSeconds 420 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
    } finally {Pop-Location}
    $mode='check'
    if($Render){
        $mode='render'
        $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$($run.FullName)/profile").FullName
        & "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project "$project/demo3d" | Out-Null
        $fonts=[IO.Directory]::CreateDirectory("$($build.Exe.DirectoryName)/fonts")
        Copy-Item -LiteralPath "$gui/fonts/private/NotoSansSC-Regular.ttf" -Destination $fonts.FullName
    }
    Push-Location -LiteralPath $project
    try { Invoke-BeProcess $build.Exe.FullName @($project,$mode,$engine) 90 -SlotWaitSeconds 30 }
    finally {Pop-Location}
    if($Render){
        $shots=[IO.Directory]::CreateDirectory("$engine/build/shots")
        foreach($name in 'window','engine','component','wang','compact','web','markdown','typescript'){
            $bmp="$project/$name.bmp"
            $frame=Read-BeBmpInfo $bmp
            if($frame.Width -lt 800 -or $frame.Height -lt 500 -or (Get-BeBmpSampleColors $frame 11) -lt 16){throw "Incomplete capture $name"}
            $png="$($shots.FullName)/editor-code-$name.png"
            if(!(Convert-BeBmpToPng $bmp $png)){throw "PNG conversion failed for $name"}
            $png
        }
    }
} finally {
    $env:LOCALAPPDATA=$oldProfile
    $src="$($run.FullName)/fixture/src"
    if([IO.Directory]::Exists("$src/linked")){[IO.Directory]::Delete("$src/linked")}
    [IO.File]::Delete("$src/alias.wang")
    [IO.File]::Delete("$($run.FullName)/fixture/docs/alias.md")
    Close-BeRunCache $run
}
