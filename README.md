# proof

> Hardware-backed SSH agent and Git commit signer for Apple Secure Enclave and PIV SmartCards, enforcing Touch ID / PIN user verification.

`proof` binds OpenSSH authentication and Git commit signatures directly to cryptographic hardware. Private keys are generated on-chip inside the Apple Silicon Secure Enclave (SEP) or PIV SmartCards, isolated from host memory, and require physical User Verification (Touch ID biometric assertion or SmartCard PIN) for signing and authentication operations.

> [!WARNING]
> **Active Development (Pre-1.0):** CLI flags, JSON schemas, and internal IPC interfaces may introduce breaking changes before `v1.0.0`. Core Tier 1 functionality (Secure Enclave and PIV) is usable for daily workflows, but no independent third-party security audit has been conducted yet.

---

## Features

- **Apple Silicon Secure Enclave (SEP)**: Hardware-isolated NIST P-256 (`secp256r1`) key generation and signing via Apple's on-die Secure Processor.
- **CryptoTokenKit & PIV SmartCards**: First-class support for PIV hardware tokens (YubiKey, Nitrokey) over USB CCID (ISO/IEC 7816).
- **Drop-in Git Commit Signing**: Native compatibility with Git's `gpg.ssh.program` interface (`-Y sign`) and transparent proxying of verification subcommands to `/usr/bin/ssh-keygen`.
- **Enforced User Verification (UV)**: Requires biometric Touch ID or PIN entry; eliminates unattended background signing.
- **Headless Session Guard**: Intercepts inbound remote sessions (`SSH_CONNECTION` / `SSH_CLIENT`) to fail fast, preventing headless terminal deadlocks on Touch ID prompts.
- **Strict Stream Separation**: POSIX-compliant stream isolation (pure keys and signatures on `stdout`, status and interactive prompts on `stderr`).

---

## Installation

```bash
brew install --cask zx0r/tap/proof
```

*(Installs `Proof.app` and registers the background agent via macOS `SMAppService`).*

---

## Quick Start

### 1. Configure Git Commit Signing

Configure Git to invoke `proof` as its SSH signing program:

```bash
git config --global gpg.format ssh
git config --global gpg.ssh.program proof
```

### 2. Create a Hardware Key

Generate a hardware-isolated key inside the Apple Silicon Secure Enclave:

```bash
proof key create "GitHub Signing" --store enclave
```

*(For PIV SmartCards and YubiKeys, existing on-card keys provisioned via `ykman` or PIV tools are automatically discovered via CryptoTokenKit).*

### 3. Export Public Key for GitHub / GitLab

Export the public identity in OpenSSH format:

```bash
proof key export "GitHub Signing"
```

Copy the output (`ecdsa-sha2-nistp256 AAAA...`) and add it as a **Signing Key** in your GitHub/GitLab account settings.

### 4. Enable Automatic Signing in Git

Pass the exported key to Git using the literal `key::` prefix:

```bash
git config --global user.signingkey "key::$(proof key export "GitHub Signing")"
git config --global commit.gpgsign true
```

Every standard `git commit` will now trigger a native macOS Touch ID or SmartCard PIN prompt.

---

## CLI Reference

```text
USAGE
  proof <command> [options]
  proof -Y <subcommand> [args...]

COMMANDS
  sign        Sign data using OpenSSH signing format (Git commit signing bridge)
  key         Manage hardware-backed cryptographic keys
  agent       Manage and inspect background SSH agent
  env         Print environment configuration for shell integration
  version     Display version and hardware capabilities
  help        Show help for any command

GLOBAL OPTIONS
  -j, --json  Output results in structured JSON format
  -h, --help  Show help information
```

### Git & OpenSSH Protocol Bridge (`-Y`)

When configured as `gpg.ssh.program`, Git executes `proof` with OpenSSH flags directly:

- **`proof -Y sign [args...]`**: Intercepts Git signing invocations, injects the isolated `SSH_AUTH_SOCK`, and executes signing via `Darwin.execve` targeting `/usr/bin/ssh-keygen`.
- **All other `-Y` subcommands** (`verify`, `find-principals`, `check-novalidate`): Transparently proxied directly to `/usr/bin/ssh-keygen`.

### Key Management

```bash
proof key list                      # List all hardware-backed identities
proof key show <name>               # Display public identity details and fingerprint
proof key export <name>             # Export public key string (SSHSIG compatible)
proof key create <name> [options]   # Generate new hardware-isolated key in Secure Enclave
proof key delete <name> [--force]   # Permanently delete Secure Enclave key (or unlink SmartCard ref)
```

> [!CAUTION]
> For Secure Enclave keys, `proof key delete` permanently and irreversibly destroys the private key inside the hardware keybag.

### Shell Environment

Integrate the `proof` background agent socket into your shell profile:

```bash
# zsh / bash (~/.zshrc or ~/.bashrc)
eval "$(proof env)"

# fish (~/.config/fish/config.fish)
proof env --shell fish | source
```

---

## Architecture & Security Assurance

### Assurance Tiers

| Tier | Isolation Boundary | Key Storage | Private Key Memory Exposure | Status |
| :--- | :--- | :--- | :--- | :--- |
| **Tier 1 (Native Silicon)** | Apple SEP / PIV SmartCard | Hardware Keybag / Secure Element | **Zero.** Private key never enters host RAM. | **Current** |
| **Tier 2 (Post-Quantum)** | Hardware-Wrapped Host Memory | Encrypted at rest via Tier 1 Key | **Ephemeral.** Just-in-time in RAM with `mlock` and `memset_s`. | *Roadmap* |

### Threat Model & Invariants

1. **Host Compromise Resistance**: Tier 1 private keys are physically non-extractable from silicon, even under a compromised `root` account or kernel exploit.
2. **Mandatory User Verification (UV)**: Cryptographic operations require biometric assertion or physical PIN, as enforced by SEP access control and PIV slot PIN policy.
3. **Headless Deadlock Guard**: Fails fast on remote SSH sessions (`SSH_CONNECTION` / `SSH_CLIENT`) to prevent deadlocks waiting for an unreachable Touch ID sensor.

---

## Lineage

`proof` is an independent project originally forked from [Secretive](https://github.com/maxgoedjen/secretive), refocused around a CLI-first workflow, native Git commit signing, and PIV SmartCard support.

---

## License

MIT License. See [LICENSE](LICENSE) for details.
