# Xcode Cloud

An alternative to the [GitHub Actions `TestFlight` workflow](../.github/workflows/testflight.yml).
Both can coexist; this is being trialled before retiring the Actions path.

## Why consider it

- **Managed signing** — Apple owns the distribution certificate and profiles,
  so none of the `DIST_CERT_P12_BASE64` / `.p12` / Admin-role-API-key handling
  from [`ci/README.md`](../ci/README.md) is needed.
- **25 free compute hours/month** with a paid developer account; these small
  builds should stay within it (vs. GitHub billing macOS minutes at 10×).
- Auto build-number increment and native TestFlight distribution.

## The in-repo half (done)

`ci_scripts/ci_post_clone.sh` runs automatically on every Xcode Cloud build,
after the repo is cloned:

1. `brew install xcodegen` — the runner has Homebrew preinstalled.
2. Stamps `CI_BUILD_NUMBER` into `CURRENT_PROJECT_VERSION` in `project.yml`, so
   each upload gets a unique, increasing build number (mirrors the old run-number
   behavior).
3. `xcodegen generate` — rebuilds `VO2Max.xcodeproj` from `project.yml`, the
   source of truth, so the cloud build can never use a stale committed project.

No secrets live in the repo for this path — signing is Apple-managed.

## The App Store Connect half (one-time, must be done in the UI)

These steps require signing in with the account's Apple ID and granting GitHub
access, so they can't be scripted:

1. In **Xcode → Product → Xcode Cloud → Create Workflow** (or App Store Connect
   → your app → **Xcode Cloud**), pick the `VO2Max` project.
2. When prompted, **grant Xcode Cloud access to the GitHub repo**
   (`Kornvalles/volo-cardio`). This installs the Xcode Cloud GitHub app.
3. Configure the workflow:
   - **Archive** action, scheme **`VO2 Max`**, platform **iOS**.
   - Start condition: manual, or a branch/tag rule (e.g. tag `v*`) to match how
     the Actions workflow was triggered.
   - Post-action: **TestFlight (Internal)** distribution.
4. Let Xcode Cloud manage signing when it offers (this is the whole point — the
   Admin-role API key and exported cert are no longer needed).
5. Run it once. First build registers the App IDs / profiles automatically.

## Notes

- The four bundle ids: `com.kornval.volo`, `com.kornval.volo.widget`,
  `com.kornval.volo.watchkitapp`, `com.kornval.volo.watchkitapp.cfitwidget`.
- `MARKETING_VERSION` (the user-facing version string) still lives in
  `project.yml` — bump it there for a new version, same as before.
- Once a cloud build has shipped to TestFlight successfully, the GitHub Actions
  workflow and its `DIST_CERT_*` / `ASC_*` secrets can be removed.
