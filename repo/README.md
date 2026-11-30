# Cerberus package repository

This is a `reprepro` repository for packages that are specific to Cerberus
(policy packages, branding, agents, configuration). Keep it small: most
software should come from the upstream archive so you inherit security updates.

## Setup

1. Generate a dedicated signing key (ideally an offline subkey) and put its
   key ID in `conf/distributions` (`SignWith`).
2. Add one or more packages:

   ```sh
   reprepro -b repo includedeb trixie ../packages/cerberus-policy_1.0_all.deb
   reprepro -b repo export
   ```

3. Publish `repo/dists/`, `repo/pool/`, and the armored public key over HTTPS
   at `https://repo.example.invalid/cerberus/`.
4. Point installed systems at it via
   `overlay/etc/apt/sources.list.d/cerberus.sources` and install the public key
   at `overlay/usr/share/keyrings/cerberus-archive-keyring.gpg.asc` before
   building the ISO.

Never commit private keys. The placeholder `.asc` file is the **public** key
slot for the image build.
