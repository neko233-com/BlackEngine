# wang-mail

[English](README.md) | 简体中文

MIME 消息构造器，支持 RFC 2047 UTF-8 主题、76 列 base64 正文、SMTP dot stuffing、SMTP 命令与应答解析，以及经过回环测试的明文 SMTP 提交客户端（无 TLS/AUTH）。

明文 SMTP：`SmtpSend`（HELO）和 `SmtpSendAuth`（EHLO 多行、AUTH PLAIN 并回退 AUTH LOGIN）。未实现 TLS/STARTTLS。
