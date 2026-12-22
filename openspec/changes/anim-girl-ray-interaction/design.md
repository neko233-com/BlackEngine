## Context

The existing full-body preview uses an animated rig, GL 2.1, cloth and post. The byte-array parser cannot hold an entire film asset.

## Goals / Non-Goals

Keep the full HD player interactive. Distinguish baked mesh visibility, live studio rays and click tests. Keep large containers on disk. Do not claim hardware path tracing or whole-file decoding of 100 GiB.

## Decisions

- BlackEngine asset-library owns file windows and section decoding. Preserve the bounded in-memory parser.
- Picking owns CPU skinning for nearest hit tests. Studio owns environment rays. The player owns camera, timeline, projected UI and mesh lighting.
- Keep input and camera independent from simulation ticks. Bake against the same ordering of material batches used by the VBO.

## Risks / Trade-offs

Rest pose visibility can diverge during motion. Projected dialogue needs frustum and edge handling. A synthetic high offset does not establish large disk throughput.
