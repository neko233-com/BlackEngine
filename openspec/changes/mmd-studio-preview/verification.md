# Model Studio local verification

The following measurements came from an Apple M4 Mac. The source model, source digests, local file names, images and captures stay outside the repository. Replace the sample path with an authorized local PMX. The [viewer guide](../../../examples/ModelStudio/README.md) explains the controls and the [import guide](../../../docs/mmd-models.md) includes the separate Inspector probe.

```powershell
pwsh -NoProfile -File ./tools/be.ps1 model check './Characters/Actor.pmx'
pwsh -NoProfile -File ./tools/be.ps1 model proof './Characters/Actor.pmx'
```

The CPU check and the native OpenGL proof ran without a visible window. The Full desktop stage also passed the prebuilt check. Only the proof used a GPU. Its `report.offscreen` value was true and its framebuffer measured 1920 × 1080. No explicit VMD was supplied for this character.

| Observation | Recorded result |
| --- | --- |
| Geometry | 116,537 source vertices, 117,039 after splitting material seams, 167,896 triangles |
| Palette plan | 219 joints, 49 materials, 25 draws |
| Diffuse textures | 10 PNG maps, 1 face and 2 detail matches by name |
| RGB changes versus the rest frame | 175,764 pixels with textures disabled, 85,548 in the procedural idle and 7,423 with edge filtering disabled |
| Framebuffer CRC32 | Rest 576991894, pose 2124342673, portrait 2963047982 |
| Upload staging | One mesh allocation peaking at 2,107,360 bytes, one texture allocation peaking at 2,097,152 bytes |
| CPU image references detached after upload | 306,743,296 bytes |

The three pixel comparisons use the same full-body camera. The portrait changes the camera and is excluded from those comparisons. CRCs describe local readbacks only. The allocation counters cover upload scratch space, and the detached byte count measures released references. Neither metric measures driver or physical memory reclamation.

The separate [Inspector probe](../../../editor/tests/MmdStudioProbe.wang) rendered a 320 × 400 CPU surface, checked that an unchanged refresh caused no extra image reads and rotated the view. Coverage after rotation was 11,618 pixels with framebuffer checksum 1060558948. Five focused Inspector tests passed in both VM and native modes. [Earlier map and VMD checks](../../../docs/mmd-models.md#贴图增量复验) cover numbered groups, failed updates, recovery and bone-driven movement on original fixtures.

## Outstanding checks

Keep the project GUID test with a complete named directory separate from read-only Studio inspection. The dense GPU sample used procedural motion. Explicit VMD GPU fidelity, interactive controls, Windows and Linux preview, and installation were outside this measurement. There is no verification of IK, morphs, physics, exact SDEF/QDEF, sorted transparency, display timing or sustained frame rate.
