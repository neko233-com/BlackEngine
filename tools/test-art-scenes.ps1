#requires -Version 7.7
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
$be="$PSScriptRoot/be.ps1"
$run=New-BeRunCache
$dir=$run.FullName
function Expect([bool]$Ok,[string]$ErrorText){if(!$Ok){throw $ErrorText}}
function Write-Source([string]$Rel,[string]$Text){[IO.File]::WriteAllText("$dir/$Rel",$Text)}
function Add-TestTar($Writer,[string]$Entry,[string]$Body){
    $file=[System.Formats.Tar.UstarTarEntry]::new([System.Formats.Tar.TarEntryType]::RegularFile,$Entry)
    $file.DataStream=[IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($Body))
    try{$Writer.WriteEntry($file)}finally{$file.DataStream.Dispose()}
}
try{
    $game="$dir/game";$godot="$dir/Godot";$unity="$dir/Unity/Assets"
    foreach($folder in "$game/assets",$godot,$unity){[void][IO.Directory]::CreateDirectory($folder)}
    Write-Source game/blackengine.project.json '{"format":"blackengine.project/1"}'
    $prefab=@'
%YAML 1.1
%TAG !u! tag:unity3d.com,2011:
--- !u!1 &10001
GameObject:
  m_Name: Room
  m_IsActive: 1
--- !u!4 &10002
Transform:
  m_GameObject: {fileID: 10001}
  m_Father: {fileID: 0}
  m_LocalPosition: {x: 1, y: 0, z: 3}
  m_LocalRotation: {x: 0, y: 0, z: 0, w: 1}
--- !u!1 &20001
GameObject:
  m_Name: Chair
--- !u!4 &20002
Transform:
  m_GameObject: {fileID: 20001}
  m_Father: {fileID: 10002}
  m_LocalPosition: {x: 0, y: 1, z: 0}
  m_LocalScale: {x: 1, y: 2, z: 1}
--- !u!33 &30000
MeshFilter:
  m_GameObject: {fileID: 20001}
  m_Mesh: {fileID: 10202, guid: 0000000000000000e000000000000000, type: 0}
--- !u!23 &30001
MeshRenderer:
  m_GameObject: {fileID: 20001}
  m_Materials:
  - {fileID: 2100000, guid: bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb, type: 2}
--- !u!114 &50001
MonoBehaviour:
  m_Script: {fileID: 123, guid: cccccccccccccccccccccccccccccccc, type: 3}
'@
    $material=@'
%YAML 1.1
--- !u!21 &2100000
Material:
  m_Name: Red
  m_SavedProperties:
    m_Colors:
    - _Color: {r: 1, g: 0, b: 0, a: 1}
'@
    Write-Source Unity/Assets/Room.prefab $prefab
    Write-Source Unity/Assets/Room.prefab.meta 'guid: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
    Write-Source Unity/Assets/Red.mat $material
    Write-Source Unity/Assets/Red.mat.meta 'guid: bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
    Write-Source Unity/Assets/Ignore.cs 'not code'
    Write-Source Unity/Assets/Broken.prefab 'malformed unselected item'
    $list=& $be art list $unity --filter prefab --take 1 | ConvertFrom-Json
    Expect ($list.total -eq 2 -and $list.more -and $list.files.Count -eq 1) 'Pagination'
    $item=& $be art list $unity --filter Room | ConvertFrom-Json
    $id=$item.files[0].id
    $result=& $be art import $unity rooms $game --select $id |ConvertFrom-Json
    Expect ($result.accepted -eq 2 -and $result.library.entries -eq 2 -and $id -ceq 'uaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa') 'Unity dependency selection'
    $out=& $be art scene $game rooms $id assets/unity.scene |ConvertFrom-Json
    $nodes=(Get-Content "$game/assets/unity.scene" -Raw|ConvertFrom-Json).nodes
    Expect ($nodes.Count -eq 2 -and $nodes[0].position[2] -eq -3 -and $nodes[1].parent -eq $nodes[0].id -and $nodes[1].rgb -ceq 'FF0000') 'Unity hierarchy or material'
    $stream=[IO.File]::Create("$dir/Rooms.unitypackage")
    $compress=[IO.Compression.GZipStream]::new($stream,[IO.Compression.CompressionMode]::Compress)
    $writer=[System.Formats.Tar.TarWriter]::new($compress,[System.Formats.Tar.TarEntryFormat]::Ustar,$false)
    try{
        Add-TestTar $writer 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/pathname' 'Assets/Room.prefab'
        Add-TestTar $writer 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/asset' $prefab
        Add-TestTar $writer 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb/pathname' 'Assets/Red.mat'
        Add-TestTar $writer 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb/asset' $material
        Add-TestTar $writer 'dddddddddddddddddddddddddddddddd/pathname' 'Assets/Unused.png'
        Add-TestTar $writer 'dddddddddddddddddddddddddddddddd/asset' 'invalid unselected image'
    }finally{$writer.Dispose();$compress.Dispose();$stream.Dispose()}
    $archive=& $be art list "$dir/Rooms.unitypackage" |ConvertFrom-Json
    Expect ($archive.total -eq 3) 'Unity package listing'
    $subset=& $be art import "$dir/Rooms.unitypackage" archive $game --select Assets/Room.prefab | ConvertFrom-Json
    Expect ($subset.accepted -eq 2 -and $subset.library.entries -eq 2) 'Unity package selection'
    Write-Source Godot/project.godot 'config_version=5'
    Write-Source Godot/Island.tscn @'
[gd_scene load_steps=3 format=3]
[ext_resource type="PackedScene" path="res://Prop.tscn" id="1_prop"]
[ext_resource type="Script" path="res://ignored.gd" id="2_script"]
[node name="Island" type="Node3D"]
script = ExtResource("2_script")
[node name="Prop" parent="." instance=ExtResource("1_prop")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 10, 2, -1)
'@
    Write-Source Godot/Prop.tscn @'
[gd_scene load_steps=3 format=3]
[sub_resource type="StandardMaterial3D" id="green"]
albedo_color = Color(0, 1, 0, 1)
[sub_resource type="BoxMesh" id="box"]
size = Vector3(2, 1, 3)
material = SubResource("green")
[node name="Door" type="MeshInstance3D"]
mesh = SubResource("box")
position = Vector3(2, 0, 0)
'@
    Write-Source Godot/broken.png 'skipped'
    $godotResult=& $be art import "$godot/project.godot" rooms $game --select Island.tscn | ConvertFrom-Json
    Expect ($godotResult.accepted -eq 2 -and $godotResult.library.entries -eq 4) 'Nested scene or prior selection lost'
    $godotId=($godotResult.files|Where-Object path -eq Island.tscn).id
    $null=& $be art scene $game rooms $godotId assets/island.scene
    $scene=(Get-Content "$game/assets/island.scene" -Raw|ConvertFrom-Json).nodes
    Expect ($scene.Count -eq 3 -and $scene[2].rgb -ceq '00FF00' -and $scene[1].position[0] -eq 10 -and $scene[2].scale[2] -eq 3) 'Godot transforms'
    $stamp=[IO.File]::GetLastWriteTimeUtc("$game/assets/libraries/rooms/art.tsv")
    $warm=& $be art import $godot rooms $game --select $godotId |ConvertFrom-Json
    Expect (!$warm.processed -and !$warm.library.changed -and $stamp -eq [IO.File]::GetLastWriteTimeUtc("$game/assets/libraries/rooms/art.tsv")) 'Unchanged selection wrote index'
    $bad=$false
    try{$null=& $be art import $godot rooms $game --select '../Island.tscn'}catch{$bad=$_.Exception.Message.Contains('Unknown art selection')}
    Expect $bad 'Unknown selector accepted'
    $null=& $be asset ensure $game
    $null=& $be asset verify $game
    [ordered]@{ok=$true;unityNodes=$nodes.Count;godotNodes=$scene.Count;archiveSelected=$subset.accepted;merged=$warm.library.entries;warmProcessed=$warm.processed}|ConvertTo-Json -Compress
}finally{Close-BeRunCache $run}
