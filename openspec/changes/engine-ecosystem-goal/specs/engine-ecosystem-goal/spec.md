## ADDED Requirements
### Requirement: 可追踪的跨仓目标
引擎 SHALL 在现有目标命令中按可验收行为列出未完成事项，区分离线与真实宿主验证。
#### Scenario: 继续开发
- **WHEN** 开发者执行 `pwsh -NoProfile -File ./tools/be.ps1 goals pending`
- **THEN** 可按 engine-ecosystem-goal 查到尚未验收的目标和文件位置
