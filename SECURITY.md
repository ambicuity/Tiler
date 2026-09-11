# Security Policy

Tiler holds the macOS Accessibility permission, which lets it control other apps'
windows. So we take reports about how that access could be misused seriously.

## Supported versions

Security fixes are made on the `main` branch and included in the next release.

## Reporting a vulnerability

**Please don't open a public issue.** Report privately through GitHub instead:

1. Open the repository's **Security** tab.
2. Choose **Report a vulnerability**.

Please include:
- the Tiler version or commit
- your macOS version
- steps to reproduce
- what an attacker could achieve

We'll acknowledge the report, keep you informed as we investigate, and credit you in
the release notes unless you'd rather stay anonymous.

## Scope

In scope, for example:
- Tiler being made to act on windows or apps it shouldn't
- configuration import that can be abused, such as crafted JSON causing a crash or
  unexpected behavior
- window titles or app information leaving the Mac
- a weakness in how Tiler runs with the Accessibility permission

Out of scope:
- problems that need an attacker who already has administrator access or control of
  your user account
- the self-signed local signing identity that `Scripts/setup-signing.sh` creates for
  development builds
