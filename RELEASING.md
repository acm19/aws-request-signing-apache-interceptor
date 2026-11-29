# Releasing

There are no hard rules about when to release `aws-request-signing-apache-interceptor`. Release bug fixes frequently, features not so frequently and breaking API changes rarely.

### For Maintainers

To release manually run the [Prepare Release](https://github.com/acm19/aws-request-signing-apache-interceptor/actions/workflows/prepare-release.yml) workflow in the `master` branch. Make sure no commits are pushed to `master` during the time this job is running to avoid race conditions. This workflow will automatically trigger [Publish Release](https://github.com/acm19/aws-request-signing-apache-interceptor/actions/workflows/publish-release.yml).

#### Versioning

This project follows [Semantic Versioning 2.0.0 (semver)](https://semver.org/spec/v2.0.0.html).

> **_NOTE:_** It's responsibility of the committer to update the version number within the same pull request where the change was introduced when the changes affect `minor` or `major` as follows:

Given a version number `MAJOR.MINOR.PATCH`, increment the:

* `MAJOR` version when you make incompatible API changes,
* `MINOR` version when you add functionality in a backwards compatible manner, and
* `PATCH` version when you make backwards compatible bug fixes.

#### GPG Signing Key

Release artifacts are signed in [Publish Release](.github/workflows/publish-release.yml) using `maven-gpg-plugin` (configured in [pom.xml](pom.xml)).

* **Current key:** `E677C3CCB427D9B153B4250F230D3E04ACF2B793` (expires `2030-11-28` — update this line when renewing or rotating).

**Option A: Renew the existing key (recommended)**

If you still have the private key locally, extending its expiration keeps the fingerprint, passphrase, and workflow unchanged. Extend the primary key and all non-expired subkeys (e.g. by `2y`):

```bash
gpg --quick-set-expire <FINGERPRINT> 2y
gpg --quick-set-expire <FINGERPRINT> 2y '*'
```

Then continue with **Publish the public key** and **Back up and update GitHub Secrets** below — both are still required so keyservers and CI receive the updated expiration.

**Option B: Create a new key (if the old key is lost or compromised)**

1. Generate a strong random passphrase (32 random bytes, base64-encoded) and save it in your password manager (optional for GPG/Maven Central, but protects the key if the secret is ever exposed):

   ```bash
   openssl rand -base64 32
   ```

2. Run interactive key generation, choose `RSA and RSA` (`3072` or `4096` bits), set an expiration (e.g. `2y` or `4y`), use `acm19` and `acm19@users.noreply.github.com`, and paste the passphrase when prompted:

   ```bash
   gpg --full-generate-key
   ```

3. List your secret keys in long format to copy the 40-character fingerprint shown under `sec`:

   ```bash
   gpg --list-secret-keys --keyid-format=long
   ```

4. Continue with the two steps below, and also update `-Dgpg.keyname=<FINGERPRINT>` in [.github/workflows/publish-release.yml](.github/workflows/publish-release.yml) (plus the current key line above).

**Publish the public key to the keyserver**

Upload the public key so anyone (including Maven Central) can fetch it:

```bash
gpg --keyserver keyserver.ubuntu.com --send-keys <FINGERPRINT>
```

You don't need to upload anything to Maven Central itself — Central has no GPG key setting in its portal. When `mvn deploy` uploads signed artifacts, Maven Central reads the key ID from the `.asc` signatures and fetches the matching public key from `keyserver.ubuntu.com`. Publishing access to `io.github.acm19` is controlled separately by your Central Portal token (`CENTRAL_TOKEN_USERNAME` / `CENTRAL_TOKEN_PASSWORD`).

**Back up and update GitHub Secrets**

Export the private key as ASCII-armored text (`--armor` outputs copy-pasteable text; `--export-secret-keys` exports the private key) and store it alongside the passphrase in your password manager:

```bash
gpg --armor --export-secret-keys <FINGERPRINT>
```

In the GitHub repository, go to **Settings → Secrets and variables → Actions → Repository secrets** (these must be **Secrets**, not Variables) and update:

* `MAVEN_GPG_PRIVATE_KEY` — the full exported private key block (`-----BEGIN PGP PRIVATE KEY BLOCK-----` through `-----END PGP PRIVATE KEY BLOCK-----`).
* `MAVEN_GPG_PASSPHRASE` — if you created a new key or changed the passphrase.

*(Leave `CENTRAL_TOKEN_USERNAME` and `CENTRAL_TOKEN_PASSWORD` unchanged.)*

