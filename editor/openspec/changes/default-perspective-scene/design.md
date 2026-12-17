## Context
Scene and Game both create navigation state, and low-level geometry fixtures also use it.

## Goals / Non-Goals
Change the initial editable 3D Scene view only. Do not change authored cameras, sprite rendering or stored preferences.

## Decisions
Apply the existing projection transition once when constructing the workspace. This normalizes the perspective basis, preserves Natural and keeps screenView independent. Reset retains the chosen projection. Orthographic fixtures choose their lens explicitly.

## Risks / Trade-offs
Screen positions change with perspective. Compare actual Scene and Game captures while toggling and test picking in both projections.
