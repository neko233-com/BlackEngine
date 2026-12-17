# Shared by the gamepad and keyboard probes. Only the hidden player receives input.
function Build-DirectPreview {
    # Exercise the lower-level route used by native performance probes.
    $stage=[IO.Directory]::CreateDirectory("$session/stage").FullName
    Copy-Item -LiteralPath "$root/wang.toml","$root/src" -Destination $stage -Recurse
    $entry="$stage/src/windows_player.wang"
    $plan=(& "$root/tools/project-graph.ps1" -Project $project).Selected
    & "$root/tools/stage-game.ps1" -Project $project -Stage $stage -Entry $entry -Speed 1
    $asset=@{BaseScene="$stage/base.bemesh";BaseTexture="$stage/base.betex";BaseAudio="$stage/base.beaudio"}
    & "$root/tools/cook-audio.ps1" -Audio $plan.audio -OutFile $asset.BaseAudio
    & "$root/tools/cook-texture.ps1" -Texture $plan.texture -OutFile $asset.BaseTexture
    & "$root/tools/cook-scene.ps1" -Scene $plan.scene -Tint $plan.rgb -OutFile $asset.BaseScene
    $identity=& "$root/tools/player-identity.ps1" -Project $project -RequireGraph
    $options=@{Game=$true;Project=$project;Identity=$identity;Entry=$entry;PreviewOnly=$true
               OutDir="$session/native";GraphicsBackend=$GraphicsBackend;Sprites=$sprites}
    $stale=& "$root/tools/gamepad-map.ps1" -Map $null
    $stale[0]=127
    try {
        & "$PSScriptRoot/build.ps1" @options @asset -GamepadMap $stale
        throw 'Stale explicit gamepad map was accepted'
    } catch {
        if ($_.Exception.Message -cne 'Project gamepad bindings changed during staging') { throw }
    }
    if ([IO.Path]::Exists($options.OutDir)) { throw 'Stale map created native output' }
    $keys=& "$root/tools/keyboard-map.ps1" -Project $project -Sprites:$sprites
    $keys[0]=$keys[0] -bxor 1
    try {
        & "$PSScriptRoot/build.ps1" @options @asset -KeyboardMap $keys
        throw 'Stale explicit keyboard map was accepted'
    } catch {
        if ($_.Exception.Message -cne 'Project keyboard bindings changed during staging') { throw }
    }
    if ([IO.Path]::Exists($options.OutDir)) { throw 'Stale keyboard map created native output' }
    # No explicit maps: the build must still read and apply project settings.
    & "$PSScriptRoot/build.ps1" @options @asset
}
function Send-Pad([int]$Buttons=0,[int16]$X=0,[int16]$Y=0,[byte]$Slot=2,[byte]$Authority=3,
                  [byte]$LeftTrigger=0,[byte]$RightTrigger=0,[int16]$RX=0,[int16]$RY=0) {
    # X, connected slot (255 = unplugged), focus/foreground flags, then
    # raw XInput wButtons and signed sThumbLX/sThumbLY. Little endian.
    $data=[byte[]]@(88,$Slot,$Authority)+[BitConverter]::GetBytes([uint16]$Buttons)+
        [BitConverter]::GetBytes($X)+[BitConverter]::GetBytes($Y)
    if ($LeftTrigger -or $RightTrigger -or $RX -or $RY) {
        # Y extends the X probe with LT, RT and signed right-stick axes.
        $data[0]=89
        $data+=@($LeftTrigger,$RightTrigger)+[BitConverter]::GetBytes($RX)+[BitConverter]::GetBytes($RY)
    }
    $pipe=$proc.StandardInput.BaseStream
    $pipe.Write($data,0,$data.Length)
    $pipe.Flush()
    $null=Read-Frame "sample-$($metrics.Count)" 0
}
