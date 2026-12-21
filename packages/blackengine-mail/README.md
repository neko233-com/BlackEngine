# BlackEngine-Mail

**English** | [中文](README-CN.md)

Engine mail system for BlackEngine: per-owner inbox (newest first), unread tracking, attachments with one-shot claim, expiry and purge, deletion, event log, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`wjson`) for JSON parsing and resource validation.

## Features

- Mail fields: `Id`, `Owner`, `Sender`, `Subject`, `Body`, `CreatedAt`, `ExpiresAt` (0 = never expires), `Read`, `Claimed`, `Attachments`
- `Send(owner, sender, subject, body, createdAt, expiresAt, attachments)` validates owner/subject/expiry/attachments (`bad_owner`, `bad_subject`, `bad_expires`, `bad_attachment`)
- `Inbox(owner, now)` returns live mails newest first; `UnreadCount(owner, now)` excludes expired mails
- `MarkRead(id, now)` is idempotent; `Claim(id, now)` returns claimed `Attachment` list once and marks the mail read (`unknown_mail`, `expired`, `already_claimed`); mails with no attachments start claimed
- `Delete(id)`, `PurgeExpired(now)` (returns removed count), `Find`, `Has`, `TotalAttachmentCount`, `DrainEvents`
- `LoadConfig` reads `mails[]` and runs the same `Send` validation

## Directory Layout

```
BlackEngine-Mail/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # manifest/config validators (wjson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
│       └── default-mails.json
└── tests/
    ├── Mail.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (never shipped as defaults)
        └── sample-mails.json
```

## API Overview

- `New`, `Send`, `Find`, `Has`, `Inbox`, `UnreadCount`
- `MarkRead`, `Claim`, `TotalAttachmentCount`, `Delete`, `PurgeExpired`
- `DrainEvents`, `LoadConfig(box, json)`

## Resources and Testing

- Default resources: `src/resources/manifest.json`, `src/resources/default-mails.json`; test fixture `tests/resources/sample-mails.json`
- Tests: `Mail.test.wang` (3), `Resources.test.wang` (1), `Fixture.test.wang` (1)
- All tests pass in both VM and native modes (`wang test` / `wang test --native`)
- Run from the library root:

```bash
wang test tests/Mail.test.wang
wang test --native tests/Mail.test.wang
```

## License

See `LICENSE`.
