# Install and migrate age-pass

Run these Bash examples from the root of an age-pass checkout. Keep the original GPG store and its keys available until verification is complete. Disable shell tracing before decrypting entries (`set +x`) and keep plaintext out of logs.

## 1. Install and verify

The installer supports macOS with Homebrew and Android with Termux `pkg`. It installs `age` and `tree` if missing.

```bash
bash install.sh                                   # ~/bin/pass, store at ~/.age
# Or choose a dedicated binary directory and store:
# bash install.sh "$HOME/.local/bin" "$HOME/.age-custom"
```

Choose one installation command. The installer writes `pass` into the chosen binary directory, so pick a directory that does not contain the original GPG `pass`. A default install reports:

```text
Installed pass to /Users/example/bin/pass
Password store: /Users/example/.age
Make sure /Users/example/bin is in your PATH.
```

Read `bin=` from the selected store's `install-info.txt` as data. A missing file does not rule out a manual installation. Check `type -a pass`, `$HOME/bin/pass`, or `$HOME/.local/bin/pass` for candidates and verify the executable's version output.

```bash
export PASS_AGE_DIR="$HOME/.age"                   # use the selected store path
age_bin=$(sed -n 's/^bin=//p' "$PASS_AGE_DIR/install-info.txt")
age_pass="$age_bin/pass"
test -n "$age_bin" && test -x "$age_pass" && "$age_pass" --version
```

Expect `age-pass <version>`. Run `"$age_pass" help` for the available commands. To make age-pass the interactive shell default, add `export PATH="$age_bin:$PATH"` to your current shell and the equivalent line with the actual directory to your shell startup file. Use absolute executable paths for migration so both versions remain addressable.

## 2. Identify the GPG source and preview

Migration needs the original [GPG pass](https://www.passwordstore.org/), its password store, and a working GPG setup with the keys needed to decrypt it. Find the original binary with `type -a pass`. Common locations include `/usr/bin/pass`, `/usr/local/bin/pass`, `/opt/homebrew/bin/pass`, and `$PREFIX/bin/pass` in Termux. Check `--version` for the original password-store banner and check decryption with an existing entry.

```bash
orig_pass=/opt/homebrew/bin/pass                   # substitute the verified path
export PASSWORD_STORE_DIR="${PASSWORD_STORE_DIR:-$HOME/.password-store}"
"$orig_pass" --version
"$orig_pass" show 'email/work' >/dev/null          # substitute a known entry
bash src/pass-migrate --orig-pass "$orig_pass" --age-pass "$age_pass" --dry-run
```

Without explicit paths, `src/pass-migrate` tries `/usr/bin/pass`, `/usr/local/bin/pass`, and `$HOME/.pass` for the source. For the destination, it tries `$HOME/bin/pass` and `$HOME/.local/bin/pass`. It prompts if no candidate works and does not read `install-info.txt`. Pass both paths for unattended runs.

With standard GPG pass, the migrator enumerates `.gpg` files and checks `$HOME/.password-store` before `PASSWORD_STORE_DIR`. If both directories exist and differ, resolve the source mismatch before migrating so enumeration and decryption use the same store.

A dry run decrypts each entry and leaves the destination untouched. Check the selected paths, entry names, count, and failure summary. Expect output like:

```text
Found 1 entries to migrate.
  [dry-run] would migrate: email/work
Migration complete. (0 failures)
```

## 3. Migrate and verify

Prefer an empty destination for the first run. `--force` runs `pass rm` before inserting each entry, so back up the destination store and its key before using it. Check for collisions first. A same-name empty category can be removed, and a nonempty category can prompt for recursive deletion.

```bash
bash src/pass-migrate --orig-pass "$orig_pass" --age-pass "$age_pass"
# Overwrite existing destination entries after reviewing collisions and backing up.
bash src/pass-migrate --orig-pass "$orig_pass" --age-pass "$age_pass" --force </dev/null
```

Check the exit status and output for `Migration complete. (0 failures)`, `Tree structure: MATCH`, and `All values: MATCH`. The tree can differ when the destination has extra entries. The built-in comparison can also skip entries when a read fails. Compare each expected entry directly and treat either failed read as a verification failure.

```bash
verify_entry() {
    local source_value destination_value
    source_value=$("$orig_pass" show "$1" && printf '.') || return 1
    destination_value=$("$age_pass" show "$1" && printf '.') || return 1
    [[ "$source_value" == "$destination_value" ]]
}
verify_entry 'email/work' && printf '%s\n' 'email/work: verified'
```

The appended marker preserves trailing newlines during the comparison. The migrator passes the decrypted value to `age-pass insert`, which reads one line. Check multiline and whitespace-sensitive entries explicitly. Keep the original store available for any entries that could not be copied exactly.

For a single source entry and a fresh destination path, use the same CLI interfaces with pipe failure checking:

```bash
set -o pipefail
"$orig_pass" show 'email/work' | "$age_pass" insert 'email/work'
verify_entry 'email/work'
```

## Recover from failures

| Symptom | Action |
| --- | --- |
| Wrong executable or path prompt | Verify both binaries and rerun with explicit paths. |
| Cannot find password store, or dry-run names differ | Check source directory precedence and inspect the intended store's `.gpg` files. |
| `SKIP: failed to read` | Check that the original binary can decrypt the entry with the current GPG key and agent. Retry the dry run before copying. |
| `FAIL: failed to insert` or an unexpected destination value | Check the destination path, write access, and collisions. Rerun against a fresh store or recover affected entries from the backup before retrying. |
| Tree mismatch or verification read fails | Compare the expected paths and entry values directly. Keep the source until each intended entry verifies. |
