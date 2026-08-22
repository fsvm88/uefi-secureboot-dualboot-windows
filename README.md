# UEFI Secure Boot Dual-Boot (Windows) Key Lists

A small helper script that generates a personal UEFI Secure Boot key hierarchy
(PK, KEK, db) and produces `.esl`/`.auth` signature list files ready to enroll
into your motherboard's BIOS/UEFI firmware — while preserving the existing
Microsoft/OEM `db` and `dbx` entries so that Windows (and other pre-signed
bootloaders/drivers) keeps booting alongside your self-signed kernel.

This is intended for setups where you want to run **custom Secure Boot keys**
(e.g. for a self-signed Linux kernel) in a **dual-boot** configuration with
Windows, without breaking Windows' own Secure Boot chain.

Based on / follows the same approach as
[Sakaki's EFI Install Guide — Configuring Secure Boot](https://wiki.gentoo.org/wiki/User:Sakaki/Sakaki%27s_EFI_Install_Guide/Configuring_Secure_Boot).

## What it does

1. **Reads the current firmware key store** (`PK`, `KEK`, `db`, `dbx`) via
   `efi-readvar` and saves each as `old_<TYPE>.esl`, so the existing
   (OEM/Microsoft) entries are preserved. Existing dumps are never
   overwritten.
2. **Generates new RSA-4096 key pairs** for `PK`, `KEK`, and `db` using
   `openssl`, each as a self-signed X.509 certificate valid for 10 years.
3. **Builds EFI signature lists** (`.esl`) from the new certificates and
   signs them (`.auth`) with the appropriate parent key, using
   `cert-to-efi-sig-list` / `sign-efi-sig-list`:
   - `PK` is self-signed.
   - `KEK` is signed by `PK`.
   - `db` is signed by `KEK`.
   - The old `dbx` dump is re-signed by `KEK` as well.
4. **Builds compound lists** that combine your new `KEK`/`db` with the
   existing (`old_KEK`/`old_db`) entries, so both your new keys and the
   original OEM/Microsoft keys are enrolled together.
5. **Copies the final files** into `for_bios/`, numbered in the recommended
   enrollment order (`dbx` → `db` → `KEK` → `PK`) for use with your
   motherboard's UEFI "enroll key" firmware setup screen (or `efi-updatevar`/
   `KeyTool`).

## Requirements

- `efitools` (`efi-readvar`, `cert-to-efi-sig-list`, `sign-efi-sig-list`)
- `openssl`
- `uuidgen`
- Root privileges (writes to `/etc/efikeys` and reads firmware variables)

## Usage

By default the generated certificates use the Common Name `<your name>` —
**change this** before running, either by editing `KEY_OWNER` at the top of
the script or by passing it as an environment variable:

```sh
sudo KEY_OWNER="Jane Doe" ./generate_uefi_secureboot_dualboot_lists.sh
```

or simply:

```sh
sudo ./generate_uefi_secureboot_dualboot_lists.sh
```

(using whatever `KEY_OWNER` is set to in your environment, or the
`<your name>` placeholder if unset).

Generated files are written under `/etc/efikeys`, with the firmware-ready
copies placed in `/etc/efikeys/for_bios/`:

| File            | Purpose                                      |
|-----------------|-----------------------------------------------|
| `1_dbx.esl/.auth` | Revoked signatures list (existing, preserved) |
| `2_db.esl/.auth`  | Allowed signatures: your new key + existing   |
| `3_KEK.esl/.auth` | Key Exchange Key: your new key + existing     |
| `4_PK.esl/.auth`  | Platform Key: your new self-signed key        |

Enroll them into your firmware's Secure Boot key management screen in the
order given by the filename prefix (`dbx`, `db`, `KEK`, `PK`), or via
`efi-updatevar`/`KeyTool` from a pre-boot environment.

After enrolling, use your new `db.key`/`db.crt` to sign your kernel and any
other EFI binaries you boot directly (e.g. with `sbsign`).

## Security notes

- **Keep the generated `*.key` files private.** The script `chmod`s them to
  `0400` automatically, but treat `/etc/efikeys` as sensitive — anyone with
  your `PK.key`/`KEK.key`/`db.key` can sign arbitrary bootloaders that your
  firmware will trust.
- Nothing in this repository itself contains private keys or secrets — all
  key material is generated locally under `/etc/efikeys` when you run the
  script, and is excluded from version control via `.gitignore`.
- Back up `/etc/efikeys` (especially the `old_*` dumps and your new private
  keys) somewhere safe before enrolling, in case you need to restore the
  original firmware keys.

## License

No license specified yet — all rights reserved by default. Open an issue if
you'd like this released under a specific license (e.g. MIT/GPL).
