#!/usr/bin/env bash
set -euo pipefail

PASS_SCRIPT="$(cd "$(dirname "$0")" && pwd)/../src/pass"
INSTALL_SCRIPT="$(cd "$(dirname "$0")" && pwd)/../install.sh"
TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0
CURRENT_TEST=""
PASS_EXIT=0
PASS_STDOUT=""
PASS_STDERR=""

# --- Test helpers ---

setup() {
    TEST_HOME="$(mktemp -d)"
    export HOME="$TEST_HOME"
    unset PASS_AGE_DIR
    export AGE_DIR="$HOME/.age"
    export SECRETS_DIR="$AGE_DIR/secrets"
    export KEY_FILE="$AGE_DIR/keys.txt"
}

teardown() {
    rm -rf "$TEST_HOME"
}

setup_classic_store() {
    mkdir -p "$SECRETS_DIR/team/empty"
    age-keygen -pq=false -o "$KEY_FILE" 2>/dev/null
    local recipient
    recipient=$(age-keygen -y "$KEY_FILE")
    printf '%s\n' 'original value' |
        age -r "$recipient" -o "$SECRETS_DIR/team/token.age" 2>/dev/null
    cp "$KEY_FILE" "$TEST_HOME/old-key"
    cp "$SECRETS_DIR/team/token.age" "$TEST_HOME/old-ciphertext"
}

run_pass() {
    local stdout_file stderr_file
    stdout_file="$(mktemp)"
    stderr_file="$(mktemp)"
    
    PASS_EXIT=0
    bash "$PASS_SCRIPT" "$@" >"$stdout_file" 2>"$stderr_file" || PASS_EXIT=$?
    
    PASS_STDOUT="$(cat "$stdout_file")"
    PASS_STDERR="$(cat "$stderr_file")"
    rm -f "$stdout_file" "$stderr_file"
}

# --- Assertions ---

assert_exit_code() {
    local expected=$1
    if [[ "$PASS_EXIT" -ne "$expected" ]]; then
        echo "  FAIL: expected exit code $expected, got $PASS_EXIT"
        echo "  stderr: $PASS_STDERR"
        return 1
    fi
}

assert_stdout_contains() {
    local pattern="$1"
    if [[ "$PASS_STDOUT" != *"$pattern"* ]]; then
        echo "  FAIL: stdout does not contain '$pattern'"
        echo "  stdout: $PASS_STDOUT"
        return 1
    fi
}

assert_stdout_equals() {
    local expected="$1"
    if [[ "$PASS_STDOUT" != "$expected" ]]; then
        echo "  FAIL: stdout does not match"
        echo "  expected: $expected"
        echo "  got:      $PASS_STDOUT"
        return 1
    fi
}

assert_stderr_contains() {
    local pattern="$1"
    if [[ "$PASS_STDERR" != *"$pattern"* ]]; then
        echo "  FAIL: stderr does not contain '$pattern'"
        echo "  stderr: $PASS_STDERR"
        return 1
    fi
}

assert_file_exists() {
    local path="$1"
    if [[ ! -f "$path" ]]; then
        echo "  FAIL: file does not exist: $path"
        return 1
    fi
}

assert_file_not_exists() {
    local path="$1"
    if [[ -f "$path" ]]; then
        echo "  FAIL: file should not exist: $path"
        return 1
    fi
}

assert_dir_exists() {
    local path="$1"
    if [[ ! -d "$path" ]]; then
        echo "  FAIL: dir does not exist: $path"
        return 1
    fi
}

# --- Test runner ---

begin_test() {
    CURRENT_TEST="$1"
    TESTS_RUN=$((TESTS_RUN + 1))
    setup
}

pass_test() {
    TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  PASS"
}

fail_test() {
    TESTS_FAILED=$((TESTS_FAILED + 1))
}

end_test() {
    teardown
}

# --- Summary ---

summary() {
    echo ""
    echo "=============================="
    echo "Results: $TESTS_PASSED passed, $TESTS_FAILED failed, $TESTS_RUN total"
    if [[ "$TESTS_FAILED" -gt 0 ]]; then
        echo "SOME TESTS FAILED"
        return 1
    else
        echo "ALL TESTS PASSED"
        return 0
    fi
}

# --- Run tests ---

echo "=== pass-test.sh ==="
echo ""

# --- RED→GREEN #1: first insert auto-generates keypair ---

begin_test "first insert auto-generates keypair and encrypts"
    run_pass insert test-key <<< "my-secret-123"
    assert_exit_code 0
    assert_file_exists "$KEY_FILE"
    assert_file_exists "$SECRETS_DIR/test-key.age"
    run_pass show test-key
    assert_exit_code 0
    assert_stdout_equals "my-secret-123"
    pass_test
end_test

# --- RED→GREEN #2: insert + show basic flow (multiple entries) ---

begin_test "insert and show multiple entries"
    run_pass insert entry-a <<< "password-aaa"
    assert_exit_code 0
    run_pass insert entry-b <<< "password-bbb"
    assert_exit_code 0
    assert_file_exists "$SECRETS_DIR/entry-a.age"
    assert_file_exists "$SECRETS_DIR/entry-b.age"
    run_pass show entry-a
    assert_exit_code 0
    assert_stdout_equals "password-aaa"
    run_pass show entry-b
    assert_exit_code 0
    assert_stdout_equals "password-bbb"
    pass_test
end_test

# --- RED→GREEN #3: list displays entries ---

begin_test "list shows all entries"
    run_pass insert alpha <<< "pw1"
    run_pass insert beta <<< "pw2"
    run_pass insert gamma <<< "pw3"
    run_pass list
    assert_exit_code 0
    assert_stdout_contains "alpha"
    assert_stdout_contains "beta"
    assert_stdout_contains "gamma"
    pass_test
end_test

# --- RED→GREEN #4: rm deletes entry ---

begin_test "rm deletes entry"
    run_pass insert to-delete <<< "secret"
    assert_exit_code 0
    assert_file_exists "$SECRETS_DIR/to-delete.age"
    run_pass rm to-delete
    assert_exit_code 0
    assert_file_not_exists "$SECRETS_DIR/to-delete.age"
    run_pass show to-delete
    assert_exit_code 1
    pass_test
end_test

begin_test "remove deletes an empty category without confirmation"
    mkdir -p "$SECRETS_DIR/api-kyes"
    run_pass remove api-kyes </dev/null
    assert_exit_code 0
    [[ -z "$PASS_STDERR" && ! -e "$SECRETS_DIR/api-kyes" ]]
    assert_dir_exists "$SECRETS_DIR"
    pass_test
end_test

begin_test "rm preserves a nonempty category without explicit confirmation"
    mkdir -p "$SECRETS_DIR/work/api-kyes/child"
    touch "$SECRETS_DIR/work/api-kyes/.token.age"
    for answer in n N "" yes; do
        run_pass rm work/api-kyes <<< "$answer"
        assert_exit_code 0
        assert_stderr_contains 'Delete "work/api-kyes" and all its contents? [y/N]'
        assert_dir_exists "$SECRETS_DIR/work/api-kyes/child"
        assert_file_exists "$SECRETS_DIR/work/api-kyes/.token.age"
    done
    run_pass rm work/api-kyes </dev/null
    assert_exit_code 0
    assert_stderr_contains '[y/N]'
    assert_dir_exists "$SECRETS_DIR/work/api-kyes/child"
    assert_file_exists "$SECRETS_DIR/work/api-kyes/.token.age"
    pass_test
end_test

begin_test "delete removes a confirmed nested category and preserves siblings"
    mkdir -p "$SECRETS_DIR/work/api-kyes/child"
    touch "$SECRETS_DIR/work/api-kyes/child/token.age" "$SECRETS_DIR/work/keep.age"
    run_pass delete work/api-kyes <<< Y
    assert_exit_code 0
    assert_stderr_contains '[y/N]'
    [[ ! -e "$SECRETS_DIR/work/api-kyes" ]]
    assert_file_exists "$SECRETS_DIR/work/keep.age"
    pass_test
end_test

begin_test "trailing slash selects a category with a matching entry"
    mkdir -p "$SECRETS_DIR/work/api-kyes"
    touch "$SECRETS_DIR/work/api-kyes.age" "$SECRETS_DIR/work/api-kyes/token.age"
    run_pass rm work/api-kyes </dev/null
    assert_exit_code 0
    assert_file_not_exists "$SECRETS_DIR/work/api-kyes.age"
    assert_file_exists "$SECRETS_DIR/work/api-kyes/token.age"
    touch "$SECRETS_DIR/work/api-kyes.age"
    run_pass rm work/api-kyes/ <<< y
    assert_exit_code 0
    [[ ! -e "$SECRETS_DIR/work/api-kyes" ]]
    assert_file_exists "$SECRETS_DIR/work/api-kyes.age"
    pass_test
end_test

begin_test "rm rejects the store root, traversal, and symlink targets"
    mkdir -p "$SECRETS_DIR" "$AGE_DIR/outside/category"
    touch "$AGE_DIR/outside/category/token.age"
    ln -s "$AGE_DIR/outside" "$SECRETS_DIR/link"
    ln -s "$AGE_DIR/outside/category/token.age" "$SECRETS_DIR/token.age"
    for target in . ./ / ../outside/category /outside/category link link/category token; do
        run_pass rm "$target" <<< y
        assert_exit_code 1
    done
    assert_file_exists "$AGE_DIR/outside/category/token.age"
    [[ -L "$SECRETS_DIR/link" && -L "$SECRETS_DIR/token.age" ]]
    pass_test
end_test

begin_test "rekey migrates nested entries without changing their bytes"
    setup_classic_store
    printf ' leading space \n\000binary\377\n\n' > "$TEST_HOME/expected"
    binary_path=$'team/.binary\nentry'
    age -r "$(age-keygen -y "$KEY_FILE")" -o "$SECRETS_DIR/$binary_path.age" \
        < "$TEST_HOME/expected" 2>/dev/null
    run_pass upgrade-key <<< Y
    assert_exit_code 0
    assert_stderr_contains 'Upgrade to a post-quantum key and re-encrypt 2 entries'
    assert_stdout_contains 're-encrypted 2 entries'
    [[ "$(age-keygen -y "$KEY_FILE")" == age1pq1* ]]
    [[ ! -e "$AGE_DIR/.pass-rekey" && ! -e "$AGE_DIR/.pass-rekey-finished" ]]
    assert_dir_exists "$SECRETS_DIR/team/empty"
    bash "$PASS_SCRIPT" show "$binary_path" | cmp -s - "$TEST_HOME/expected"
    run_pass show team/token
    assert_exit_code 0
    assert_stdout_equals 'original value'
    LC_ALL=C grep -a -m 1 -q '^-> mlkem768x25519 ' "$SECRETS_DIR/team/token.age"
    run_pass insert team/new <<< 'new value'
    assert_exit_code 0
    LC_ALL=C grep -a -m 1 -q '^-> mlkem768x25519 ' "$SECRETS_DIR/team/new.age"
    run_pass show team/new
    assert_exit_code 0
    assert_stdout_equals 'new value'
    pass_test
end_test

begin_test "cancelled rekey keeps the original key and ciphertext"
    setup_classic_store
    run_pass upgrade-key <<< n
    assert_exit_code 0
    assert_stderr_contains '[y/N]'
    run_pass upgrade-key </dev/null
    assert_exit_code 0
    cmp -s "$KEY_FILE" "$TEST_HOME/old-key"
    cmp -s "$SECRETS_DIR/team/token.age" "$TEST_HOME/old-ciphertext"
    [[ ! -e "$AGE_DIR/.pass-rekey" ]]
    pass_test
end_test

begin_test "rekey rejects age tools older than 1.3"
    setup_classic_store
    mkdir "$TEST_HOME/bin"
    printf '%s\n' '#!/bin/sh' 'printf "%s\n" v1.2.1' > "$TEST_HOME/bin/age"
    chmod +x "$TEST_HOME/bin/age"
    PATH="$TEST_HOME/bin:$PATH" run_pass upgrade-key <<< y
    assert_exit_code 1
    assert_stderr_contains '1.3 or later'
    cmp -s "$KEY_FILE" "$TEST_HOME/old-key"
    cmp -s "$SECRETS_DIR/team/token.age" "$TEST_HOME/old-ciphertext"
    pass_test
end_test

begin_test "an unreadable ciphertext aborts rekey before the switch"
    setup_classic_store
    printf '%s\n' 'not an age file' > "$SECRETS_DIR/team/damaged.age"
    run_pass upgrade-key <<< y
    assert_exit_code 1
    assert_stderr_contains 'could not re-encrypt and verify'
    cmp -s "$KEY_FILE" "$TEST_HOME/old-key"
    cmp -s "$SECRETS_DIR/team/token.age" "$TEST_HOME/old-ciphertext"
    assert_file_exists "$SECRETS_DIR/team/damaged.age"
    [[ ! -e "$AGE_DIR/.pass-rekey" ]]
    pass_test
end_test

begin_test "an encryption write failure preserves the old store"
    setup_classic_store
    mkdir "$TEST_HOME/bin"
    cat > "$TEST_HOME/bin/age" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == -r && "$*" == *'/.pass-rekey/new-secrets/'* ]]; then
    exit 1
fi
exec "$TEST_REAL_AGE" "$@"
EOF
    chmod +x "$TEST_HOME/bin/age"
    TEST_REAL_AGE="$(command -v age)" PATH="$TEST_HOME/bin:$PATH" run_pass upgrade-key <<< y
    assert_exit_code 1
    assert_stderr_contains 'could not re-encrypt and verify'
    cmp -s "$KEY_FILE" "$TEST_HOME/old-key"
    cmp -s "$SECRETS_DIR/team/token.age" "$TEST_HOME/old-ciphertext"
    [[ ! -e "$AGE_DIR/.pass-rekey" ]]
    pass_test
end_test

begin_test "rekey rejects a verification read that emits bytes and then fails"
    setup_classic_store
    mkdir "$TEST_HOME/bin"
    cat > "$TEST_HOME/bin/age" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == -d && "$3" == */.pass-rekey/new-key ]]; then
    "$TEST_REAL_AGE" "$@"
    exit 1
fi
exec "$TEST_REAL_AGE" "$@"
EOF
    chmod +x "$TEST_HOME/bin/age"
    TEST_REAL_AGE="$(command -v age)" PATH="$TEST_HOME/bin:$PATH" run_pass upgrade-key <<< y
    assert_exit_code 1
    assert_stderr_contains 'could not re-encrypt and verify'
    cmp -s "$KEY_FILE" "$TEST_HOME/old-key"
    cmp -s "$SECRETS_DIR/team/token.age" "$TEST_HOME/old-ciphertext"
    pass_test
end_test

begin_test "the next command recovers a rekey killed before or after commit"
    setup_classic_store
    mkdir "$TEST_HOME/bin"
    cat > "$TEST_HOME/bin/mv" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
"$TEST_REAL_MV" "$@"
if [[ "$2" == "$TEST_STOP_AFTER" ]]; then
    kill -KILL "$PPID"
fi
EOF
    chmod +x "$TEST_HOME/bin/mv"
    TEST_STOP_AFTER="$AGE_DIR/.pass-rekey/new-key" TEST_REAL_MV="$(command -v mv)" \
        PATH="$TEST_HOME/bin:$PATH" run_pass upgrade-key <<< y
    assert_exit_code 137
    assert_dir_exists "$AGE_DIR/.pass-rekey/old-secrets"
    run_pass show team/token
    assert_exit_code 0
    assert_stdout_equals 'original value'
    cmp -s "$KEY_FILE" "$TEST_HOME/old-key"
    cmp -s "$SECRETS_DIR/team/token.age" "$TEST_HOME/old-ciphertext"
    [[ ! -e "$AGE_DIR/.pass-rekey" && ! -e "$AGE_DIR/.pass-rekey-finished" ]]

    TEST_STOP_AFTER="$AGE_DIR/.pass-rekey" TEST_REAL_MV="$(command -v mv)" \
        PATH="$TEST_HOME/bin:$PATH" run_pass upgrade-key <<< y
    assert_exit_code 137
    assert_dir_exists "$AGE_DIR/.pass-rekey-finished"
    run_pass show team/token
    assert_exit_code 0
    assert_stdout_equals 'original value'
    [[ "$(age-keygen -y "$KEY_FILE")" == age1pq1* && ! -e "$AGE_DIR/.pass-rekey-finished" ]]
    pass_test
end_test

begin_test "rekey blocks other pass commands until it releases the store"
    setup_classic_store
    mkfifo "$TEST_HOME/confirmation"
    exec 8<>"$TEST_HOME/confirmation"
    bash "$PASS_SCRIPT" upgrade-key <&8 >"$TEST_HOME/rekey.out" 2>"$TEST_HOME/rekey.err" &
    rekey_pid=$!
    for attempt in {1..100}; do
        if grep -Fq '[y/N]' "$TEST_HOME/rekey.err"; then
            break
        fi
        sleep 0.05
    done
    run_pass show team/token
    printf 'n\n' >&8
    exec 8>&-
    wait "$rekey_pid"
    assert_exit_code 1
    assert_stderr_contains 'cannot lock the password store'
    run_pass show team/token
    assert_exit_code 0
    assert_stdout_equals 'original value'
    pass_test
end_test

# --- RED→GREEN #5: missing args error handling ---

begin_test "show with no args prints usage and exits non-zero"
    run_pass show
    assert_exit_code 1
    assert_stderr_contains "Usage"
    pass_test
end_test

begin_test "insert with no args prints usage and exits non-zero"
    run_pass insert
    assert_exit_code 1
    assert_stderr_contains "Usage"
    pass_test
end_test

# --- RED→GREEN #6: insert existing entry prompts overwrite ---

begin_test "insert existing entry prompts overwrite"
    run_pass insert dup-key <<< "first"
    assert_exit_code 0
    run_pass insert dup-key <<< $'y\nsecond'
    assert_exit_code 0
    run_pass show dup-key
    assert_stdout_equals "second"
    pass_test
end_test

begin_test "insert existing entry with 'n' cancels"
    run_pass insert cancel-key <<< "keep-me"
    assert_exit_code 0
    run_pass insert cancel-key <<< $'n\nnew-val'
    run_pass show cancel-key
    assert_stdout_equals "keep-me"
    pass_test
end_test

# --- RED→GREEN #7: help + delete alias + empty list ---

begin_test "help prints usage and exits zero"
    run_pass help
    assert_exit_code 0
    assert_stdout_contains "Usage"
    assert_stdout_contains "Upgrade to a post-quantum key and re-encrypt the store"
    assert_stdout_contains "version, --version"
    pass_test
end_test

begin_test "both version commands print the age-pass version without a store"
    for version_arg in version --version; do
        run_pass "$version_arg"
        assert_exit_code 0
        assert_stdout_equals "age-pass 1.3.0"
    done
    if [[ -e "$AGE_DIR" ]]; then
        echo "  FAIL: version command created a password store"
        exit 1
    fi
    pass_test
end_test

begin_test "delete is alias for rm"
    run_pass insert to-delete2 <<< "gone"
    assert_exit_code 0
    assert_file_exists "$SECRETS_DIR/to-delete2.age"
    run_pass delete to-delete2
    assert_exit_code 0
    assert_file_not_exists "$SECRETS_DIR/to-delete2.age"
    pass_test
end_test

begin_test "empty list does not error"
    run_pass list
    assert_exit_code 0
    pass_test
end_test

# --- Install tests ---

begin_test "install with defaults creates pass and age dir"
    _thome="$(mktemp -d)"
    _tbin="$_thome/bin"
    mkdir -p "$_tbin"
    bash "$INSTALL_SCRIPT" "$_tbin" "$_thome/.age" >/dev/null 2>&1
    assert_file_exists "$_tbin/pass"
    assert_dir_exists "$_thome/.age"
    rm -rf "$_thome"
    pass_test
end_test

begin_test "installed pass has correct age dir baked in"
    _thome="$(mktemp -d)"
    _tbin="$_thome/bin"
    _adir="$_thome/custom-store"
    mkdir -p "$_tbin"
    bash "$INSTALL_SCRIPT" "$_tbin" "$_adir" >/dev/null 2>&1
    if ! grep -q "PASS_AGE_DIR:-$_adir" "$_tbin/pass"; then
        echo "  FAIL: age dir not baked into installed pass"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    else
        pass_test
    fi
    rm -rf "$_thome"
end_test

begin_test "age store dir has correct permissions"
    _thome="$(mktemp -d)"
    _tbin="$_thome/bin"
    _adir="$_thome/.age"
    mkdir -p "$_tbin"
    bash "$INSTALL_SCRIPT" "$_tbin" "$_adir" >/dev/null 2>&1
    _perms="$(stat -c '%a' "$_adir" 2>/dev/null || stat -f '%Lp' "$_adir" 2>/dev/null)"
    if [[ "$_perms" != "700" ]]; then
        echo "  FAIL: age dir perms $_perms, expected 700"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    else
        pass_test
    fi
    rm -rf "$_thome"
end_test

begin_test "installed pass is executable"
    _thome="$(mktemp -d)"
    _tbin="$_thome/bin"
    mkdir -p "$_tbin"
    bash "$INSTALL_SCRIPT" "$_tbin" "$_thome/.age" >/dev/null 2>&1
    if [[ ! -x "$_tbin/pass" ]]; then
        echo "  FAIL: pass is not executable"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    else
        pass_test
    fi
    rm -rf "$_thome"
end_test

begin_test "installed pass works end-to-end"
    _thome="$(mktemp -d)"
    _tbin="$_thome/bin"
    _adir="$_thome/.age"
    mkdir -p "$_tbin"
    bash "$INSTALL_SCRIPT" "$_tbin" "$_adir" >/dev/null 2>&1
    HOME="$_thome" "$_tbin/pass" insert e2e <<< "secret123" 2>/dev/null
    _out="$(HOME="$_thome" "$_tbin/pass" show e2e)"
    if [[ "$_out" != "secret123" ]]; then
        echo "  FAIL: e2e show got '$_out', expected 'secret123'"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    else
        pass_test
    fi
    rm -rf "$_thome"
end_test

summary
