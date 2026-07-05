# TestFlight CI

The [`TestFlight` workflow](../.github/workflows/testflight.yml) archives the
`VO2 Max` scheme (iPhone app + embedded watch app + complication) on a macOS
runner and uploads the build to App Store Connect / TestFlight.

It runs when you either:

- click **Run workflow** on the *TestFlight* workflow in the **Actions** tab
  (optionally overriding the build number), or
- push a tag matching `v*` (e.g. `git tag v1.0.3 && git push origin v1.0.3`).

The **build number** defaults to the GitHub Actions run number, so every run
gets a unique, increasing build number for the current marketing version
(`MARKETING_VERSION` in `project.yml`, currently `1.0`). Bump
`MARKETING_VERSION` there when you want a new version string in TestFlight.

## One-time setup: repository secrets

Add these under **Settings → Secrets and variables → Actions → New repository
secret**. All are required.

| Secret | What it is |
| --- | --- |
| `ASC_KEY_ID` | App Store Connect API key ID (short alphanumeric, e.g. `2X9R4HXF34`) |
| `ASC_ISSUER_ID` | API key issuer ID (a UUID) |
| `ASC_KEY_P8_BASE64` | base64 of the `AuthKey_XXXX.p8` file |
| `DIST_CERT_P12_BASE64` | base64 of your Apple Distribution certificate **plus private key**, exported as `.p12` |
| `DIST_CERT_PASSWORD` | the password you set when exporting that `.p12` |

### 1. App Store Connect API key (`ASC_*`)

App Store Connect → **Users and Access → Integrations → App Store Connect
API** → **+** to generate a key. Give it the **Admin** role. (App Manager is
*not* enough: the export step uses Xcode cloud-managed signing, and access to
the cloud distribution certificate is gated to Admin / Account Holder keys —
an App Manager key fails export with "Cloud signing permission error".)

- Copy the **Key ID** → `ASC_KEY_ID`.
- Copy the **Issuer ID** shown above the key list → `ASC_ISSUER_ID`.
- Download the `AuthKey_XXXX.p8` (**you can only download it once**), then:

  ```sh
  base64 -i AuthKey_XXXX.p8 | pbcopy   # paste into ASC_KEY_P8_BASE64
  ```

### 2. Apple Distribution certificate (`DIST_CERT_*`)

The API key can create *provisioning profiles* but not the *signing
certificate's private key*, so CI needs your Apple Distribution cert exported
with its key.

On a Mac that already has the certificate (or after creating one in Xcode via
**Settings → Accounts → Manage Certificates → + → Apple Distribution**):

1. Open **Keychain Access**, find **Apple Distribution: … (MP6E8CFUU7)**.
2. Expand it, select both the certificate and its private key, right-click →
   **Export 2 items…**, save as `dist.p12`, set a password.
3. Encode and copy it:

   ```sh
   base64 -i dist.p12 | pbcopy       # paste into DIST_CERT_P12_BASE64
   ```

4. Put the export password into `DIST_CERT_PASSWORD`.

## First run

Once the secrets are in place, open **Actions → TestFlight → Run workflow**.
The first run will let Xcode register the three App IDs / distribution profiles
automatically (`-allowProvisioningUpdates`). After the upload, the build appears
in App Store Connect under **TestFlight** within a few minutes (it goes through
Apple's processing first).

## Notes

- No secrets are printed in logs; the signing cert is imported into a throwaway
  keychain that lives only for the job.
- If Apple emails about an **ITMS** validation issue after upload, it's usually
  an Info.plist/entitlement mismatch — the archive is kept as a build artifact
  (`Volo-xcarchive`) for 7 days to help debug.
- Bundle ids handled: `com.kornval.volo`, `com.kornval.volo.watchkitapp`,
  `com.kornval.volo.watchkitapp.cfitwidget`.
