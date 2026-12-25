## Decisions

All values are `vec4`. This removes implicit conversions and overload resolution while still covering colour, UV, time and scalar broadcasts. `Constant` uses an RGB24 integer and `Scalar` uses thousandths so JSON only needs bounded non-negative integers. `Output` combines base RGB with optional emissive RGB and clamps base alpha.

The compiler scans the original JSON with `jsonwire` before `Json.Parse`: duplicate keys are rejected before the object representation can collapse them. Nodes are parsed by kind with an exact field set, then checked for missing/self/output references. Kahn's algorithm chooses the earliest declared ready node, which gives a deterministic topological order. Reachability is traced back from the single Output; unreachable nodes are not emitted. The graph hash covers the name, reachable emitted nodes and Output ports, so declaration order and dead nodes do not change it.

Each target has one self-contained fragment template. WGSL uses group 0 bindings 0/1/2 and location 0/1 inputs. GLSL 1.20 uses `materialParams`, `materialTexture`, `graphUv`, `graphColor` and `gl_FragColor`. MSL uses `MaterialParams` at buffer 0, texture 0, sampler 0 and `fragment_main`. `Saturate` becomes `clamp` on every target because GLSL 1.20 lacks `saturate`. Divide adds `0.000001` to the denominator on every channel.

## Risks / Trade-offs

A fragment-only graph cannot express vertex animation, custom lighting models, compute work or render-pipeline state. Values are untyped `vec4`, so the compiler cannot catch semantic misuse such as sampling with a colour. Hosts must keep the binding and varying names in sync with their vertex stage. The node set is intentionally smaller than Unity Shader Graph or Unreal Material Editor; missing nodes are an explicit scope boundary rather than generated GLSL hacks.
