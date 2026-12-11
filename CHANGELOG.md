# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/).

## [1.3.0] - 2026-12-11

### Added

- `pass upgrade-key` upgrades an existing password store to a hybrid ML-KEM-768 and X25519 key. It requires `age` and `age-keygen` 1.3 or later, confirms the upgrade with the user, and verifies all re-encrypted entries before switching keys. If the upgrade is interrupted, the next command that accesses the store recovers it before proceeding.
- `pass version` and `pass --version` report the installed age-pass version, even before the password store is initialized.

### Changed

- Both READMEs link to Git tags for released versions and document the new commands. The installation and migration guide includes `upgrade-key` in its usage example.

## [1.2.0] - 2026-12-04

### Added

- `pass rm`, `pass remove`, and `pass delete` can remove categories at any depth. Deleting a nonempty category requires confirmation.
- An installation and GPG migration guide for agents, linked from both READMEs.

## [1.1.0] - 2026-05-30

### Added
- `pass-migrate` script to copy passwords from original GPG pass to age-pass
- `--dry-run` flag for previewing migration without writing
- `--force` flag for overwriting existing entries
- Auto-detect or prompt for both original pass and age-pass paths
- Install path saved to `~/.age/install-info.txt` for auto-detection
- Migration test suite with mock original pass

### Fixed
- `get_entries` now works with original GPG pass (no `--flat` support)
- Tree structure comparison strips ANSI color codes

## [1.0.0] - 2026-05-30

### Added
- Core `pass` script with `show`, `insert`, `list`, `rm`, `delete`, and `help` commands
- `ls` and `remove` as aliases for `list` and `rm`
- `install.sh` with dependency checking and custom bin/store directories
- `uninstall.sh`
- OS detection for Termux (Android), macOS, and Linux
- `PASS_AGE_DIR` environment variable support
- Bilingual documentation (English/Chinese)

### Fixed
- `sed -i` portability across macOS and Linux
- Password input prompt in `cmd_insert`
- `list` command output (root node, double slash, secrets path)

### Changed
- Project structure: source in `src/`, tests in `tests/`, docs in `docs/`

## [0.1.0] - 2026-05-30

### Added
- Initial implementation of `pass` script
- Test framework with 7 test cases (6 passing)
- Plan and handoff documents
