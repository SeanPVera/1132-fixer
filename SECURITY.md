# Security Policy

## Supported Versions

Only the **latest release** of 1132 Fixer receives security updates.

Users are strongly encouraged to always download the newest version from the official releases page.

| Version | Supported |
| ------- | --------- |
| Latest  | ✅ |
| Older versions | ❌ |

Security fixes will be released as soon as possible in a new version.

## Known Design Limits

### The Zoom sandbox profile is a denylist, not a deny-by-default sandbox

Zoom is launched through `sandbox-exec` with a profile whose base is
`(allow default)`. Zoom is closed source and spawns its own capture helpers, so a
`(deny default)` profile could not be kept working across Zoom and macOS updates
— and because sandbox mode is the app's only launch path, a single missing allow
rule would leave users unable to start Zoom at all.

The profile therefore denies specific things rather than permitting specific
things. It closes the channels that expose stable hardware identity (IOKit
platform properties, the unique `sysctl` identifiers, the command-line tools that
report them, and the plists recording network identity), and it blocks the
sandboxed session from reading private user data such as SSH keys, browser
profiles, and other accounts' home directories.

The user's keychain files remain accessible because macOS's Security framework
reads the database and writes lock/temporary files from the client process.
Blocking these files prevents Zoom from using the login keychain at startup.
Keychain item access still follows macOS unlock requirements and access controls;
the reset does not delete, reset, or unlock keychains. System keychains remain
readable for Keychain and trust operations, but direct writes to them are denied.

Anything not named in the profile is still allowed. Treat it as identity and
privacy containment for the Zoom session, not as a general confinement boundary
for untrusted code.

### Screen Recording permission is granted to 1132 Fixer

Zoom runs as a child of this app, so macOS checks Screen Recording permission
against 1132 Fixer. The app asks for it so Zoom can share your screen; 1132 Fixer
does not capture the screen itself. While it is granted, the sandboxed Zoom can
record the screen. It is optional: leave it off, or turn it off in System
Settings, and Zoom still launches without screen sharing.

### On iOS, Zoom runs as a web page

The iOS app opens Zoom's web client in a web view, inside this app's own iOS
sandbox. Web pages have no access to the vendor identifier, keychain or device
checks that an installed app can use. Links that would open the Zoom app or the App
Store are refused, and camera and microphone access is granted to `zoom.us` pages only.

Zoom still sees the internet address, what a browser normally reveals, and any
account you sign in to. The web view sends Safari's browser name, because Zoom
serves an old web client to browsers it does not recognise. Sign-in pages from
other companies can open in the same container, and they see Safari too. The reset
removes all website data and refuses to launch if any remains.

### No elevated privileges

The app never requests administrator access. Clearing Zoom's local state runs as
the current user, since every path it touches is inside the user's own home
directory.

## Reporting a Vulnerability

If you discover a security vulnerability in **1132 Fixer**, please report it responsibly.

Do **not** open a public GitHub issue for security vulnerabilities.

Instead, open a **private security advisory** on GitHub

Please include:

- A description of the vulnerability
- Steps to reproduce the issue
- The affected version
- Any proof-of-concept or screenshots (if applicable)

## Response Process

After a vulnerability report is received:

1. You will receive an acknowledgement within **72 hours**
2. The issue will be investigated and reproduced
3. If confirmed, a fix will be prepared and released
4. Credit may be given to the reporter if they wish

Critical vulnerabilities will be prioritized and fixed as quickly as possible.

## Responsible Disclosure

Please allow reasonable time for the issue to be resolved before publicly disclosing it.

Public disclosure before a fix is available may put users at risk.
