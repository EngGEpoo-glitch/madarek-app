# The Gemini key in the app: what to do about it

The app calls the Gemini API straight from the phone, with the key compiled into
the binary through `--dart-define=GEMINI_API_KEY`. Anyone who downloads the APK
can pull that string out and spend the quota behind it.

Two things fix it, and they are not equal. This is the comparison, with the
facts each claim rests on.

## What the current setup exposes

- The key is a string inside the app bundle. `strings app-release.apk`, or any
  APK scanner, finds it in seconds.
- Nothing binds a request to the app that made it, so the key works from
  anywhere: a laptop, a script, a bot farm.
- The damage is bounded by whatever billing and quotas sit behind the key. On
  the free tier that is someone else's rate limit being burned; on a paid key it
  is money.

Google's own Gemini documentation says this plainly: *"Never expose keys
client-side in production: Do not hardcode API keys directly in web or mobile
apps. Keys compiled in client-side code can be extracted by users. To secure
client-side apps, run a backend proxy server to make the actual API calls."*

## Option A: restrict the key to the package name and signing certificate

What it is: in Google Cloud, the key gets an Android application restriction
pinned to `com.madarek.edu` and the SHA-1 of the certificate that signs the
release build.

**What it actually does.** Google's enforcement is a header comparison. The
client sends `X-Android-Package` and `X-Android-Cert`; the server compares those
strings to the values stored on the key and rejects a mismatch. Both values are
readable from any APK (`apksigner verify --print-certs` prints the certificate
hash). So anyone who extracts the key can also set the two headers and get
through. Guardsquare's write-up on this (February 2026) puts it bluntly:
restrictions of this kind are easy to bypass and do not meaningfully prevent
request spoofing.

**What it does buy.** Automated scanners that harvest keys from thousands of
APKs and test them with plain requests will fail against this key and move on to
a weaker one. That is real: it removes the cheapest, most common attack, which
is the one that actually happens at scale.

**What it needs from the owner.** The release keystore, because the restriction
is pinned to the certificate. Restricting today would pin it to the debug
certificate and have to be redone at release.

**Cost.** Nothing. Minutes of console work, once the keystore exists.

**Verdict.** Worth doing as a floor, not as the answer. It is the difference
between "found by a scanner" and "targeted on purpose".

## Option B: a small backend proxy

What it is: a Cloud Function (or Cloud Run service) that holds the key server
side. The app sends the chat message to the function along with the user's
Firebase ID token; the function verifies the token, calls Gemini, returns the
reply. The key never leaves the server.

**What it actually does.** The key stops being distributable, so extraction
stops being the attack. Abuse now has to come through the function, which means
it has to present a valid Firebase account. That can be rate-limited per user,
and the quota can be cut off without shipping a new app.

**What it needs from the owner.**

1. **The Blaze plan.** Cloud Functions for Firebase requires it, which means a
   payment method on the project. This is a money decision, and it is his.
2. **A deploy.** Functions and any secret config go to the live project.
3. Optional but recommended: **App Check** with Play Integrity, so only the
   real app binary gets through, not a script with a valid login.

**What it costs.** On Blaze, the no-cost monthly allowance is 2 million function
invocations, then $0.40 per million, plus a small charge for compute time and
egress, and a few cents a month for the container image. A chat message is one
invocation lasting a couple of seconds. For a school-sized user base, this sits
inside the free allowance; the realistic bill is cents, not dollars. Two honest
caveats:

- Budget alerts on Firebase do **not** stop spending. A spend cap on Cloud Run
  functions does, and Cloud Functions runs on Cloud Run, so that is the cap to
  set on day one.
- The Gemini API itself keeps billing as it does today. The proxy moves the key,
  not the quota. Whatever he pays for Gemini now, he still pays.

**Verdict.** This is the fix. It is a day of work, plus two decisions that are
his: the Blaze plan and the deploy.

## The honest comparison

| | Option A: app restriction | Option B: proxy |
| --- | --- | --- |
| Key extractable from the APK | Yes, still | No |
| Stops automated key scanners | Yes | Yes |
| Stops someone who targets this app | No, headers can be forged | Yes, they have no key |
| Needs the release keystore first | Yes | No |
| Needs a billing account | No | Yes (Blaze) |
| Needs a deploy | No | Yes |
| Recurring cost | None | Cents per month at this scale |
| Rate-limit or cut off an abuser | Only by rotating the key and shipping an update | Per user, server side, immediately |

## What I would do, in order

1. **Now, nothing.** No code changes until the release keystore exists; a
   restriction pinned to the debug certificate is wasted work.
2. **At release:** create the keystore, then apply Option A the same day. It is
   free and it closes the scanner path.
3. **Before the app is publicly downloadable, or as soon as the first sign of
   key abuse appears:** build Option B. It needs the Blaze plan and a deploy,
   both his calls.
4. When the proxy exists, the key in the app binary is deleted, not merely
   restricted.

The order matters because Option A costs nothing and needs the keystore anyway,
while Option B needs two decisions only he can make. Doing A first does not make
B unnecessary; it just means the cheapest attack is closed before the more
expensive one is built.

## Sources

- Gemini API key documentation, "Never expose keys client-side in production" —
  <https://ai.google.dev/gemini-api/docs/api-key/>
- Google Cloud, adding restrictions to API keys (package name plus 20-byte
  SHA-1) — <https://docs.cloud.google.com/api-keys/docs/add-restrictions-api-keys>
- Guardsquare, "Google API Key Restrictions and Mobile App Security", February
  2026 — the `X-Android-Package` / `X-Android-Cert` header mechanism and why it
  is bypassable — <https://www.guardsquare.com/blog/google-api-key-restirctions-mobile-app-security>
- Firebase pricing, Cloud Functions: 2M invocations per month no-cost on Blaze,
  then $0.40 per million — <https://firebase.google.com/pricing>
- Cloud Functions quotas and pricing notes, Blaze requirement and spend caps —
  <https://firebase.google.com/docs/functions/quotas>
