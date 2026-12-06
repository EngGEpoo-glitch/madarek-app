# Pages Play asks for

Two static pages, written to be served as-is:

| Folder | What it is |
| --- | --- |
| `delete-account/` | The web page where someone can ask for their account to be deleted. Play requires a public URL for this when an app lets people create accounts. |
| `privacy-policy/` | The privacy policy, in Arabic. Play requires a public URL for it too. |

Both are plain HTML with no build step and no dependencies. **Where they are
hosted is the owner's decision and is not configured here.** If he chooses
GitHub Pages on this repository, the URLs become
`https://<user>.github.io/madarek-app/delete-account/` and
`.../privacy-policy/`, and the app's deletion screen already points at the
first one through `AppLinks.deleteAccountWebUrl`.

Both pages contain `[contact email]`, which is a placeholder until the owner
supplies the address.
