---
paths:
  - "**/*{[Aa]uth,[Ss]ession,[Tt]oken,[Cc]ookie,[Ll]ogin,[Ss]ign[Ii]n,[Ss]ign[Uu]p,[Oo][Aa]uth,[Cc][Ss][Rr][Ff],[Rr][Bb][Aa][Cc],[Ww]ebhook,[Cc]rypto,[Jj][Ww][Tt],[Pp]assword,[Cc]redential,[Mm]iddleware,[Gg]uard,[Pp]roxy,[Pp]asskey,[Ww]eb[Aa]uthn}*.{ts,tsx,js,jsx,mts,cts,mjs,cjs,rs}"
  - "**/*{[Aa]uth,[Ss]ession,[Tt]oken,[Cc]ookie,[Ll]ogin,[Ss]ign[Ii]n,[Ss]ign[Uu]p,[Oo][Aa]uth,[Cc][Ss][Rr][Ff],[Rr][Bb][Aa][Cc],[Ww]ebhook,[Cc]rypto,[Jj][Ww][Tt],[Pp]assword,[Cc]redential,[Mm]iddleware,[Gg]uard,[Pp]roxy,[Pp]asskey,[Ww]eb[Aa]uthn}*/**/*.{ts,tsx,js,jsx,mts,cts,mjs,cjs,rs}"
---

# Security (auth, sessions, tokens)

- Trace the caller and resource through each changed read and write. Check server-side ownership or tenant enforcement, including indirect access.
- Check which library verifies the session or token before use. Inspect signature, algorithm, expiry, issuer and audience checks applicable to this flow.
- For cookie-authenticated mutations, check cookie scope, transport flags and CSRF defenses. Trace secrets into URLs, logs, browser storage and responses.
- For OAuth, trace request binding, callback validation and PKCE. For passkeys, verify the challenge and relying party checks in the actual verification path.
- Follow user-controlled redirects and server fetches through parsing and subsequent redirects. Establish which destinations are reachable.
- Check for bypasses of existing password hashing, secure randomness and secret comparison routines. Compare observable login and reset responses for account disclosure.
