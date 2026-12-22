## Boundaries

The example entry and measurement live in examples/ChronoArena. Combat owns integral rules. Input adapts physical keys and replay tokens to Actions. FixedTick advances the 120 Hz outer tick, preserving fractional time. The world and enemy advance with distinct integer clocks. Input edges survive frames without steps and are consumed once. Hit stop expires on outer ticks. The global and local abilities consume outer ticks except during hit stop.

Arena submits a retained stage and animated fighter geometry to the depth buffer. The effect pass consumes unscaled hit age before HUD submission. The HUD uses unscaled time and reads gameplay state. No wall-clock reads in Combat. UI controls and accessibility settings must not affect combat hashes.

## Risks

The software PostVolume and GPU post probe do not present arbitrary native window frames. Use the pinned GUI context and a sample-local post pass. Test identity, monotonic decay, bounded capture and cleanup. Record separately the window, native keyboard path, scripted input and frame cost. No physical device or refresh-rate claims from the host measurement.
