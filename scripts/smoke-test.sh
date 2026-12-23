#!/usr/bin/env bash
# Run inside the built image. Checks pinned tools exist and that no credentials
# are baked in. Exits non-zero on the first problem.
set -uo pipefail
fail=0
bad() { echo "FAIL: $*" >&2; fail=1; }

# shellcheck disable=SC1091
. /etc/worker-tool-versions

for c in kiro-cli opencode multica claude hermes gh git uv uvx github-mcp-server jq rg ps node python3; do
  command -v "$c" >/dev/null 2>&1 || bad "missing command: $c"
done

expect() { # name, version-string, expected
  case "$2" in *"$3"*) echo "ok   $1 -> $3" ;; *) bad "$1 version '$2' does not contain '$3'" ;; esac
}
expect kiro-cli          "$(kiro-cli --version 2>&1)"          "$KIRO_CLI_VERSION"
expect opencode          "$(opencode --version 2>&1)"          "$OPENCODE_VERSION"
expect multica           "$(multica --version 2>&1)"           "$MULTICA_VERSION"
expect claude            "$(claude --version 2>&1)"            "$CLAUDE_CODE_VERSION"
expect uv                "$(uv --version 2>&1)"                "$UV_VERSION"
expect github-mcp-server "$(github-mcp-server --version 2>&1)" "$GITHUB_MCP_SERVER_VERSION"
expect hermes-commit     "$(git -C /root/.hermes/hermes-agent rev-parse HEAD 2>&1)" "$HERMES_COMMIT"

# Entrypoint passes explicit commands through (used by `docker run IMAGE multica login`).
[ "$(/usr/local/bin/entrypoint.sh echo passthrough)" = "passthrough" ] || bad "entrypoint did not pass a command through"

# No credentials in the environment or on disk.
if env | grep -iE '(API_KEY|TOKEN|SECRET|PASSWORD)=' | grep -vE '^(PATH|DEBIAN)' >/dev/null; then
  bad "credential-like environment variable present (names only): $(env | grep -iE '(API_KEY|TOKEN|SECRET|PASSWORD)=' | cut -d= -f1 | tr '\n' ' ')"
fi
# Files that are credentials by their name.
found=$(find /root /home /etc /opt /usr/local /workspace -xdev \
  \( -name '.netrc' -o -name '.git-credentials' -o -name 'id_rsa' -o -name 'id_ed25519' -o -name 'credentials' \) \
  -not -path '*/node_modules/*' -not -path '*/site-packages/*' -not -path '*/hermes-agent/*' -not -path '*/ssl/*' 2>/dev/null)
[ -z "$found" ] || bad "credential-like files present: $found"

# .env files are allowed (the Hermes installer copies its public .env.example template),
# but none may assign a value to a credential-named variable. Names only are printed.
while IFS= read -r envfile; do
  hits=$(grep -hE '^[[:space:]]*(export[[:space:]]+)?[A-Za-z0-9_]*(API_KEY|TOKEN|SECRET|PASSWORD|PRIVATE_KEY)[A-Za-z0-9_]*=[^[:space:]#]+' "$envfile" 2>/dev/null | cut -d= -f1 | tr '\n' ' ')
  [ -z "$hits" ] || bad "$envfile assigns credential-named variables: $hits"
done < <(find /root /home /etc /opt /usr/local /workspace -xdev -name '.env' \
  -not -path '*/node_modules/*' -not -path '*/site-packages/*' 2>/dev/null)

[ "$fail" -eq 0 ] && echo "smoke test passed" || { echo "smoke test FAILED" >&2; exit 1; }
