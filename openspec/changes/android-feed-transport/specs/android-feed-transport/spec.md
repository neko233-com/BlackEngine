## ADDED Requirements

### Requirement: Explicit signed Android update transport
Packaged Android apps MUST permit a cleartext resource origin only when the developer supplies an explicit HTTP URL and a valid signing public key. HTTPS MUST NOT fall back to HTTP. Default apps MUST NOT permit cleartext networking.

#### Scenario: Signed HTTP
- **WHEN** the developer selects HTTP and provides the verification key
- **THEN** emit one risk warning at build time, permit cleartext only to the chosen host and restrict update requests to the chosen base URL
- **AND** preserve the previous generation after an invalid update

#### Scenario: Secure default
- **WHEN** HTTPS or no endpoint is configured
- **THEN** no HTTP exception is packaged, redirects stay disabled and no custom TLS trust is used
