# Skill arena / 技能训练场

Move with WASD, orbit with Q/E, reset with R. Use Space to collect nearby targets on press.
At spawn, hold Space until you float (24 simulation ticks), then release to dash right. Press again to collect.
Tap for a short hop, hold 9–23 ticks for a higher hop. Press S, D, Space in sequence within 30 ticks for a longer burst.

移动 WASD，旋转视角 Q/E，重置 R。空格按下拾取，短按松开小跳，按住 9–23 tick 松开大跳。
出生点按住空格至浮起（24 tick），松开向右冲刺，再按一次拾取。30 tick 内依次按 S、D、空格可向右突进更远。

Edit bindings and TimelineX in `src/gameplay.wang`. Run `wang test tests/skill_game.test.wang -j 1` after changes.
For the full suite, run `pwsh -NoProfile -File tools/templates.ps1 -Action Test -Project <path>` from BlackEngine to generate replay fixtures first.
