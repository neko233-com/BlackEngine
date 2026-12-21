# wang-mail

English | [简体中文](README-CN.md)

MIME message builder with RFC 2047 UTF-8 subject, 76-column base64 body, SMTP dot stuffing, SMTP command lines and reply parsing, plus a plaintext loopback-tested SMTP submission client (no TLS/AUTH).


Plaintext SMTP: `SmtpSend` (HELO) and `SmtpSendAuth` (EHLO multiline, AUTH PLAIN with AUTH LOGIN fallback). TLS/STARTTLS is not implemented.
