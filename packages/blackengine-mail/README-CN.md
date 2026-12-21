# BlackEngine-Mail

[English](README.md) | **中文**

BlackEngine 邮件系统：按 owner 隔离的收件箱（最新在前）、未读统计、附件一次性领取、过期与清理、删除、事件日志与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`wjson`）。

## 特性

- 邮件字段：`Id`、`Owner`、`Sender`、`Subject`、`Body`、`CreatedAt`、`ExpiresAt`（0 表示永不过期）、`Read`、`Claimed`、`Attachments`
- `Send(owner, sender, subject, body, createdAt, expiresAt, attachments)` 校验 owner/subject/过期时间/附件（`bad_owner`、`bad_subject`、`bad_expires`、`bad_attachment`）
- `Inbox(owner, now)` 返回未过期邮件，最新在前；`UnreadCount(owner, now)` 不计过期邮件
- `MarkRead(id, now)` 幂等；`Claim(id, now)` 仅成功领取一次并返回附件列表，同时标记已读（`unknown_mail`、`expired`、`already_claimed`）；无附件邮件初始即为已领取
- `Delete(id)`、`PurgeExpired(now)`（返回清理数量）、`Find`、`Has`、`TotalAttachmentCount`、`DrainEvents`
- `LoadConfig` 读取 `mails[]` 并复用 `Send` 的校验逻辑

## 目录结构

```
BlackEngine-Mail/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # manifest/config 校验（wjson）
│   └── resources/        # 库自带的默认资源
│       ├── manifest.json
│       └── default-mails.json
└── tests/
    ├── Mail.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试用夹具（不随默认资源发布）
        └── sample-mails.json
```

## API 概览

- `New`、`Send`、`Find`、`Has`、`Inbox`、`UnreadCount`
- `MarkRead`、`Claim`、`TotalAttachmentCount`、`Delete`、`PurgeExpired`
- `DrainEvents`、`LoadConfig(box, json)`

## 资源与测试

- 默认资源：`src/resources/manifest.json`、`src/resources/default-mails.json`；测试夹具：`tests/resources/sample-mails.json`
- 测试：`Mail.test.wang`（3）、`Resources.test.wang`（1）、`Fixture.test.wang`（1）
- 全部测试在 VM 与 native 模式均通过（`wang test` / `wang test --native`）
- 在库根目录执行：

```bash
wang test tests/Mail.test.wang
wang test --native tests/Mail.test.wang
```

## 许可证

见 `LICENSE`。
