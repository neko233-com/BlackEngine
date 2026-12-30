# wang-fixed

English | [简体中文](README-CN.md)

Q16.16 fixed-point math, Vec2 and trig helpers in pure Wang.

## APIs

- `FromFloat/ToFloat`, `Add/Sub/Mul/Div` fixed-point arithmetic
- `Vec2` operations and deterministic `Sin/Cos` lookup helpers
- Pure integer math, suitable for lockstep simulation and replay

## Test

```bash
wang check packages/wang-fixed --ownership
wang test packages/wang-fixed --strict
wang test packages/wang-fixed --wbc --strict
wang test packages/wang-fixed --native --strict
```
