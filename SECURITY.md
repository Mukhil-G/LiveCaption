# Security and privacy

Security fixes target the latest version on `main`. For a suspected vulnerability, use GitHub’s **Report a vulnerability** action on the repository’s Security tab when available. If private reporting is unavailable, open a minimal issue requesting a private contact channel. Keep vulnerability details private until a fix is available.

Include the LiveCaption version or commit, macOS and Hex versions, and a reproduction using synthetic audio. Never attach Hex discovery files, tokens, recordings of conversations, or personal transcripts.

## Data handling

- System audio includes every app playing sound on the Mac. LiveCaption uses an audio tap and sends samples to Hex over authenticated loopback connections. It requests no microphone input or screen images.
- Live-only mode limits display context to a draft and two finalized segments. Preview processing uses a short rolling audio window. Stopping clears LiveCaption’s text and requests cancellation from Hex. The policy covers LiveCaption’s own state. It cannot guarantee forensic erasure or control how other software handles data.
- Saving requires a per-session opt-in and a file destination. Copy sends text to the macOS clipboard. Clear removes the in-memory transcript. Exported files, backups and clipboard history are outside LiveCaption’s control.
- LiveCaption persists display and performance preferences. It does not store a transcript library or send analytics. The optional developer benchmarks download public fixtures and can log their transcripts in the ignored build folder.
