# Cerberus — a security-first operating system for server VMs

> **Status: starter scaffold (v0.1).** Fill in the marked placeholders and test in a VM before deploying anywhere real. Nothing here is a turnkey "secure distro" — it is the build system, installer automation, and baseline configuration that let you *maintain* one. "Cerberus" is used consistently as the product name in the ISO label, hostname, repository, motd, and helper scripts.

## What this is (and what it isn't)

This project produces a **custom Cerberus installer ISO** that installs a minimal, hardened Cerberus server with:

- an automated (preseeded) installation — no interactive questions,
- your own branding, package repository, and configuration baked into the image,
- CIS-aligned hardening applied at install time and re-enforceable later with Ansible,
- automatic security updates from signed repositories,
- auditd + OpenSCAP/lynis-based verification.

It is **not** a fork of the upstream package base in the sense of maintaining your own kernel, libc, and package toolchain. You inherit the upstream security team and point releases, which is exactly what you want for a security-focused server platform. Your value-add is the *baseline*: what gets installed, how it is configured, and how fast you can rebuild and redeploy.

## Branding

Cerberus presents itself as its own operating system at the product layer while continuing to consume the upstream package archive:

| Surface | Cerberus value | File |
| --- | --- | --- |
| OS identity | `NAME="Cerberus"`, `PRETTY_NAME="Cerberus 1.0"`, `ID=cerberus` | `overlay/usr/lib/os-release` |
| Login banner | `Cerberus 1.0 — authorized access only` | `overlay/etc/issue` |
| MOTD | `Cerberus — security-first server platform` | `overlay/etc/motd` |
| ISO volume label | `Cerberus 1.0` | `VOLID_BASE` in `simple-cdd.conf` |
| Package repository | `Origin: Cerberus` / `Label: Cerberus` | `repo/conf/distributions` |
| Default hostname | `cerberus` | `profiles/cerberus.preseed` |

`ID_LIKE=debian`, `VERSION_CODENAME=trixie`, the mirror URLs, debconf question names, and the `simple-cdd`/`debian-cd` tooling deliberately keep their upstream names — they are functional interfaces, not branding. `unattended-upgrades` names the upstream origin explicitly so security updates keep working with `ID=cerberus`.

The `ansible/` role copies these files, so branding is re-enforceable on running VMs. A future `cerberus-release` package should own `/usr/lib/os-release`; until then a `base-files` upgrade can restore upstream branding.

## Architecture

```
Upstream trixie packages ─────────┐
Your signed APT repo (reprepro) ──┼──> simple-cdd ──> installer ISO (.iso)
Preseed + configuration overlay ──┘          │
                                             └──> (optional) Packer ──> qcow2 / VMDK / cloud image
                                                        │
                                             Ansible baseline (running VMs)
                                                        │
                                             OpenSCAP + lynis + auditd ──> compliance reports
```

The build host only needs a Debian 13 system, `simple-cdd` (which drives `debian-cd`), `reprepro`, and a GPG key.

## Prerequisites

On a Debian 13 build host (a privileged container works):

```sh
make deps
```

That installs `simple-cdd`, `debian-cd`, `xorriso`, `reprepro`, `qemu-utils`, `ansible-core`, `git`, `gnupg`, and `ca-certificates`. Budget roughly 15–25 GB of free disk space and a working internet connection — `simple-cdd` downloads a partial upstream package mirror on first build.

You also need:

1. A GPG signing key for your repository and release artifacts.
2. An SSH **public** key for the admin account (password SSH login is disabled).
3. A hostname/domain for your own APT repository (placeholder: `repo.example.invalid`).

## Quick start

1. Set your values:
   - `profiles/cerberus.preseed` — replace `CHANGE_ME` password hash and hostname/domain.
   - `overlay/etc/cerberus/authorized_keys` — replace the placeholder SSH public key.
   - `overlay/etc/apt/sources.list.d/cerberus.sources` — set your repo URL and key path, replace the placeholder keyring in `overlay/usr/share/keyrings/`, then change `Enabled: no` to `yes`. Leaving it disabled until the key is real avoids breaking `apt update` on first boot.
   - `simple-cdd.conf` — set `DISKINFO_DISTRO` / product name.
   - Export `GITHUB_TOKEN` with read access to `Cerberus-Security-Computing/CerberusTools` (see "CerberusTools security packages").
2. Build: `make iso`
3. Test in QEMU (see below) before touching a real hypervisor.
4. At the installer's **Select profiles** menu, press Enter for the hardened server-only baseline, then add optional components with Space: `cerberus-xfce` (XFCE + Xorg + LightDM) and/or `cerberus-fastfetch` (branded system summary).
5. Boot the VM, log in with `cerberusadmin` (console password you set, or SSH key), and run the checks in "Verification".
6. Sign and publish: `make release ISO="$(ls images/*.iso | head -n1)"` (the build renames it to `images/cerberus-1.0-amd64.iso`).

Generate the hashed password with:

```sh
mkpasswd -m sha-512        # from the 'whois' package
# or: openssl passwd -6
```

Test the ISO in QEMU (add `--serial-console` to the build command if you want `-nographic`):

```sh
qemu-img create -f qcow2 build/test.qcow2 20G
qemu-system-x86_64 -m 2048 -smp 2 \
  -cdrom "$(ls images/*.iso | head -n1)" \
  -drive file=build/test.qcow2,format=qcow2 \
  -netdev user,id=n0,hostfwd=tcp::2222-:22 -device virtio-net-pci,netdev=n0 \
  -display gtk
ssh -p 2222 cerberusadmin@localhost
```

## Phase 1 — the installer ISO (`simple-cdd`)

`simple-cdd` is the right tool here: it builds a real installer image with your preseed baked in, adds extra packages from your own repo, and handles both BIOS and UEFI boot. Key files:

| File | Purpose |
| --- | --- |
| `simple-cdd.conf` | Mirror URLs, profile selection, boot timeout, ISO label, overlay injection hook |
| `profiles/cerberus.preseed` | All d-i answers: locale, network, disk, users, packages, `late_command` |
| `profiles/cerberus.packages` | Extra packages installed at install time |
| `profiles/cerberus-*.packages` | Optional profiles (XFCE desktop, fastfetch summary) selected in the installer |
| `profiles/cerberus.downloads` | Custom packages copied to the ISO but not necessarily installed |
| `profiles/cerberus.postinst` | Small hook that runs inside the installed system |
| `overlay/` | Configuration files copied into the target by `late_command` |

`simple-cdd`'s `all_extras` only copies individual files into a flat directory, so it cannot place a directory tree. `scripts/install-overlay-hook.sh` is registered as debian-cd's `DISC_START_HOOK` and copies `overlay/` to `/simple-cdd/overlay` on the media. The preseed's `late_command` copies that tree into `/target` and runs `cerberus-firstboot`. `scripts/build-iso.sh` fails the build if the overlay is missing from the finished ISO, so this cannot silently regress. `VOLID_BASE="Cerberus 1.0"` brands the volume ID (otherwise debian-cd uses the upstream release label). Builds must run from the repository root, which `make iso` does.

### CerberusTools security packages

Security tools live in the private GitHub repo
`Cerberus-Security-Computing/CerberusTools`, each as a release `.deb` under
`packages/<name>/dist/`. `scripts/fetch-cerberus-tools.sh` runs at the start of
every build and:

1. discovers all `packages/*/dist/*.deb` artifacts on the configured ref,
2. downloads them with `GITHUB_TOKEN` (never baked into the VM), and
3. verifies each one against `profiles/cerberus-tools.sha256`.

An unpinned, changed, or missing artifact **fails the build**. To adopt a new
or updated tool, review the artifact and update the pin file via PR, then add
the package name to `profiles/cerberus.packages` so it installs automatically.

```sh
export GITHUB_TOKEN="$(gh auth token)"   # or a token with repo read access
# optional overrides:
export CERBERUSTOOLS_REPO="Cerberus-Security-Computing/CerberusTools"
export CERBERUSTOOLS_REF="main"
make iso
```

Fetched artifacts are staged in the gitignored `local-packages/` directory and
injected into the installer mirror via `local_packages` in `simple-cdd.conf`,
so installation works offline. Currently included: **sshfence 1.0.0-1**
(SSH brute-force blocker). Its Cerberus config switches it to the **nftables**
backend, because the baseline installs nftables but not iptables. Note that
reloading `nftables.service` flushes all rulesets, including sshfence's table;
sshfence restores its ban sets when its own service restarts. The conffile at
`/etc/sshfence/config.toml` is intentionally locally modified and may prompt
on future package upgrades.

### Disk layout

The default profile uses **unencrypted LVM** with the `server` recipe (separate `/var` and `/srv`), because an encrypted root with a passphrase prevents unattended VM boots. If you need full-disk encryption, switch `partman-auto/method` to `crypto` and add the `partman-crypto/passphrase` entries in the preseed — but then plan for remote unlocking (e.g. `dropbear-initramfs`) or accept console intervention after every reboot. A pragmatic middle ground is hypervisor-level encryption at rest plus encrypted swap inside the guest.

## Phase 2 — hardened defaults

Applied by `overlay/` at install time and re-enforceable via `ansible/`:

| Area | Setting | Rationale / CIS mapping |
| --- | --- | --- |
| SSH | No root login, no passwords, no forwarding, restricted KEX/MAC/host keys | CIS 5.x; removes the most common initial-access path |
| Accounts | Non-root admin with `sudo`, 14-char password policy via `libpam-pwquality` | CIS 5.x |
| Kernel | `rp_filter`, no redirects/source routing, `tcp_syncookies`, `ptrace_scope=1`, `dmesg_restrict`, protected symlinks/hardlinks | CIS 3.x network + 1.x kernel |
| Modules | Blacklist FireWire/Thunderbolt/USB storage; disable rare protocols (`dccp`, `sctp`, `rds`, …) | CIS 3.x unused filesystems/modules |
| MAC | AppArmor enabled via GRUB cmdline | CIS 1.x / mandatory access control |
| Firewall | `nftables` installed; ship a default-deny input ruleset before production | CIS 3.x |
| Services | tasksel disabled, recommends off; XFCE and fastfetch only if you select the optional profiles | Minimal attack surface by default; GUI and summary are opt-in |
| Files | Tight permissions on audit and SSH config; setuid review is a documented step | CIS 6.x file permissions |
| systemd | `NoNewPrivileges`, `ProtectSystem`, `PrivateTmp`, `LockPersonality` drop-in for sshd; LightDM drop-in without `ProtectHome`/`NoNewPrivileges` | Service-level isolation |

Two caveats: disabling `install-recommends` can occasionally omit a dependency you expected (notably the Xorg video/input drivers — see below), and aggressive SSH algorithm restrictions can lock out old clients. Test with the clients you actually use.

### Optional XFCE desktop

XFCE is **not** installed by default. `simple-cdd.conf` deliberately leaves `auto_profiles` unset so the installer shows a **Select profiles** menu; `default_profiles="cerberus"` pre-selects the server baseline, so pressing Enter gives you a headless server. Select `cerberus-xfce` with Space to add `xfce4`, `xfce4-terminal`, `xorg`, `lightdm`, and `lightdm-gtk-greeter`.

- `profiles/cerberus-xfce.packages` holds the desktop package list; those packages are included on the ISO but only installed if that profile is selected. It names the Xorg video/input drivers explicitly, because `install-recommends` is disabled and `xserver-xorg-video-all` is only a Recommends of `xserver-xorg`.
- `overlay/etc/systemd/system/lightdm.service.d/10-cerberus-hardening.conf` adds `PrivateTmp`, `RestrictNamespaces`, `LockPersonality`, and `SystemCallArchitectures`. It deliberately does **not** set `ProtectHome=yes` or `NoNewPrivileges=yes`: LightDM spawns the user session as a child of its unit, so those restrictions would be inherited by XFCE (empty `/home`, no `~/.Xauthority`, broken setuid/PAM helpers) and the session would exit immediately, producing a login loop.
- `cerberus-firstboot` enables LightDM only when it is actually installed. No autologin is configured.
- A GUI adds Xorg, D-Bus/polkit, and a much larger package set. Use it only on VMs that need it, and keep the browser/other network-facing desktop apps off hardened servers.

### Troubleshooting: XFCE shows a black screen and returns to the login screen

The credentials are usually fine — the graphical session is crashing. Work from a console (`Ctrl+Alt+F3`) or SSH with the admin key:

```sh
journalctl -u lightdm -b --no-pager | tail -100
cat /var/log/lightdm/lightdm.log
cat /var/log/lightdm/x-0.log 2>/dev/null
cat ~/.xsession-errors
ls /usr/share/xsessions/
df -h
```

- `no screens found` / `no usable driver` in `x-0.log` → a video driver is missing; install `xserver-xorg-video-all` (and add `nomodeset` to the GRUB kernel line when testing in a VM).
- Session exits with permission errors on `~/.Xauthority` or `~/.config` → check `ProtectHome` in the LightDM drop-in and fix ownership with `sudo chown -R cerberusadmin:cerberusadmin /home/cerberusadmin`.
- No sessions listed in `/usr/share/xsessions/` → install `xfce4-session`.
- Confirm console login with `cerberusadmin` first; if that fails, the password hash in `profiles/cerberus.preseed` was changed from the lab default.

### Optional fastfetch system summary

`fastfetch` is **not** installed by default. Select `cerberus-fastfetch` with Space in the **Select profiles** menu to add it; pressing Enter alone still gives you the headless server baseline.

- `profiles/cerberus-fastfetch.packages` contains just `fastfetch` (2.40 in trixie), so the package is on the ISO but only installed when the profile is selected.
- `overlay/etc/fastfetch/config.jsonc` becomes `/etc/fastfetch/config.jsonc` and shows the host, kernel, uptime, package count, shell, CPU, and memory next to the Cerberus logo.
- `overlay/usr/share/cerberus/fastfetch/logo.txt` is a 37×32-character reduction of the supplied 90×64 artwork; the original is kept in `logo-full.txt`. fastfetch does not rescale text logos, so the compact copy is what keeps the output readable in an 80-column terminal. On a wide terminal, point `"logo".source` at `logo-full.txt` instead.
- The configuration and both logo files are copied by `overlay/` even when the profile is not selected. They are inert without the `fastfetch` binary and mean a later `apt install fastfetch` is branded immediately.
- A user's own `~/.config/fastfetch/config.jsonc` takes precedence over the system-wide file.

## Phase 3 — update and patching story

This is what makes a derived distro sustainable:

- `overlay/etc/apt/apt.conf.d/99cerberus-security` enables `unattended-upgrades` for **security, updates, and your signed repo only**, with autoclean and 7-day retention. Automatic reboot is deliberately off — reboot on your own schedule after reviewing `needrestart`.
- `overlay/etc/apt/sources.list.d/cerberus.sources` uses deb822 format and `Signed-By` so your repo cannot be substituted.
- Put your own packages (agent, banner, policy, config packages) in `repo/` and publish with `reprepro`; sign the Release file with a dedicated, offline signing subkey.
- Rebuild the ISO on every upstream point release and whenever your baseline changes. Treat images as **immutable artifacts** — patch running VMs via Ansible/apt, and replace them from a fresh image for major changes.
- `make release` produces SHA256 checksums and detached GPG signatures for the ISO and the checksum file. Publish all three; verify them in your deployment automation.

For reproducible builds, set `SOURCE_DATE_EPOCH` in CI and record tool versions in the image (`/etc/cerberus-release`).

## Phase 4 — compliance and auditing

- **auditd** rules in `overlay/etc/audit/rules.d/99-cerberus.rules` watch identity files, sudo policy, audit config, and systemd units, with a failure limit of 1 and immutable rules (`-e 2`).
- **OpenSCAP**: SCAP Security Guide ships CIS Level 2 profiles for the trixie base (`xccdf_org.ssgproject.content_profile_cis_level2_server`). `make verify HOST=...` runs a scan plus lynis against a running VM and writes reports you can archive as evidence. It installs the scanner packages temporarily and removes them afterwards; for production, use a dedicated audit runner.
- **lynis** gives a quick secondary posture check.
- `systemd-analyze security` scores individual units; use it when adding your own services.
- Store scan results per image version next to the signed artifact so you can answer "was this VM compliant when it was built?"

## Phase 5 — turning the ISO into VM images

Once the installer is stable, add a second stage: Packer boots the ISO unattended, then exports `qcow2` for KVM/Proxmox, `vmdk` for vSphere, or a cloud-init image. Keep the ISO as the single source of truth; generate all image formats from it so hardening is identical everywhere. Add a cloud-init datasource so first-boot hostname/keys come from your orchestration layer rather than the image.

## Verification checklist

- [ ] Boot the ISO in QEMU with no interaction; confirm it reaches a login prompt.
- [ ] SSH in with your key; confirm password auth and root login are refused.
- [ ] If you selected `cerberus-xfce`, confirm LightDM starts, no autologin is enabled (`systemctl status lightdm`, `/etc/lightdm/lightdm.conf`), and a GUI login reaches the XFCE desktop without returning to the greeter.
- [ ] `sysctl --system` shows no errors; `aa-status` reports AppArmor active.
- [ ] `systemctl is-enabled auditd unattended-upgrades apt-daily-upgrade.timer`.
- [ ] `journalctl -b` shows no hardening-related unit failures.
- [ ] `make verify HOST=...` produces an OpenSCAP report; review remaining failures.
- [ ] Confirm `apt-get update` succeeds against **your signed** repo.
- [ ] Confirm `make release` signatures verify on a second machine.

## Trade-offs and gotchas

- Preseeding is **not a security boundary**: anyone who can modify the ISO can run arbitrary commands during install. Sign and verify ISOs.
- The optional XFCE profile intentionally trades attack surface for convenience. It is off by default; enabling it pulls in Xorg, D-Bus/polkit, audio and desktop libraries, all of which need patching.
- A known d-i quirk (upstream bug 1141181) means some preseed values are ignored if the debconf question's owner is not what you assumed. When a value is ignored, run `debconf-get-selections --installer` inside the installer and fix the owner (`d-i` vs. package name).
- `HTTP 404` for `installer-i386/.../SHA256SUMS`: the trixie archive dropped i386 installer images while `simple-cdd` still requests them for amd64 builds. `scripts/build-iso.sh` creates an empty local stub and `simple-cdd.conf` sets `ignore_missing_checksums="true"` to work around this.
- `error: Cannot find a question for passwd/user-password-crypted` followed by `WARNING preseed file invalid` during the build: a false positive from `debconf-set-selections --checkonly` running on the build host, where d-i templates are not registered. The question is defined in `user-setup-udeb` and works in the installer; `--force-preseed` bypasses the host-side check. The same applies to other `d-i`/`passwd/*` questions.
- `which_deb: can't find binary file(s) for tasksel-data` / `task-desktop` during the `debian-cd` phase: `update_tasks` needs those packages in the local mirror even when tasksel is disabled. They are listed in `profiles/cerberus.downloads` (download-only, not installed).
- `cannot stat .../installer-i386/.../debian-cd_info.tar.gz`: `simple-cdd.conf` exports `DISABLE_UEFI_32=1` so `debian-cd` skips 32-bit UEFI boot files, which no longer exist for trixie. The `file:/.../trixie Release is not signed` line from the local mirror is only a warning.
- `unable to install zstd` during installation: `initramfs-tools-core` recommends `zstd` in trixie, and the installer wants it when installing the kernel. It is now listed in `profiles/cerberus.packages` so it is present in the local mirror.
- XFCE login loop (black screen, back to greeter): caused either by Xorg having no video driver because `xserver-xorg-video-all` is only a Recommends dropped by `install-recommends false`, or by `ProtectHome=yes`/`NoNewPrivileges=yes` on the LightDM unit being inherited by the spawned user session. Both are addressed in `profiles/cerberus-xfce.packages` and the LightDM hardening drop-in.
- Full-disk encryption protects data at rest but breaks unattended boots; decide deliberately.
- `overlay/etc/sudo` group membership is granted in `cerberus-firstboot` — change the admin username consistently in the preseed, firstboot script, and Ansible defaults.
- Replace `repo.example.invalid` and the placeholder key before building. Never commit private signing keys.
- CIS Level 2 is a baseline, not a guarantee. Document every exception you make and why.

## Next steps / roadmap

- Packer template for qcow2/VMDK/OVA plus cloud-init.
- SBOM generation (`syft`) and CVE scanning (`grype`/`trivy`) of each image in CI.
- STIG/ANSSI profile alongside CIS for stricter environments.
- Secure Boot with your own signing key and a signed kernel/UKI.
- Reproducible ISO builds with `SOURCE_DATE_EPOCH` and published build provenance.
