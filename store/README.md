# Store assets

Everything Google Play asks for that is an image, at the exact size the listing
requires. Files here are inputs to the listing, not part of the app.

| File | Size | Where it goes |
| --- | --- | --- |
| `icon-512.png` | 512 × 512, no transparency | Play Console → Store listing → App icon |
| `feature-graphic-1024x500.png` | 1024 × 500 | Play Console → Store listing → Feature graphic |

Still to produce before the listing can be submitted:

- **Phone screenshots.** At least 2, at most 8, each at least 1080 px on the
  short side. Take them from the real app: the teacher's grading queue, a
  lecture, a quiz in progress, the honor roll.
- **Tablet screenshots**, only if the listing claims tablet support.

## The launcher icon

The launcher icon lives in `edu_platform/android/app/src/main/res`:

- `mipmap-anydpi-v26/ic_launcher.xml` — the adaptive icon: a flat brand colour
  behind, the meem mark in front. The foreground is drawn at about 60% of the
  108dp canvas so it stays inside the 66dp safe zone every launcher crops to.
- `mipmap-*/ic_launcher_foreground.png` — the mark, transparent, 108dp at each
  density.
- `mipmap-*/ic_launcher.png` — the flat icon for launchers older than Android 8.
- `values/colors.xml` — `ic_launcher_background`, the deep end of the gradient.

The mark is the Arabic letter meem in Cairo Black, white, with the amber accent
rule the app already uses under headings. It is drawn from the same font the app
ships, so the icon and the interface belong to the same family.
