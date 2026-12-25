#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.bun/bin:$HOME/.local/bin:$PATH"
trap 'echo "verify: RED. The failing check is printed above. Fix the code, never the check." >&2' ERR

# The Linux half runs on Antigravity cloud VMs and Amp orbs. The app half needs a Mac;
# on Linux it skips automatically (or with VERIFY_SKIP_APP=1) as long as no Swift file changed.
failures=0
fail() { printf 'verify: %s\n' "$1" >&2; failures=$((failures + 1)); }

# Every shell script parses.
while IFS= read -r f; do
  [ -f "$f" ] || continue
  case $(head -1 "$f") in '#!'*sh*) bash -n "$f" || fail "$f does not parse" ;; esac
done < <(git ls-files --cached --others --exclude-standard .agents .githooks scripts)

# Install: the frozen lockfile, offline.
bun install --frozen-lockfile --offline >/dev/null 2>&1 \
  || fail "bun install --frozen-lockfile --offline failed; run .agents/setup once online"

# Supply: Bun pinned, exact versions, a 3-day cooldown, and no install scripts.
grep -qx 'exact = true' bunfig.toml || fail "bunfig.toml must set exact = true under [install]"
grep -qx 'minimumReleaseAge = 259200' bunfig.toml || fail "bunfig.toml must keep the 3-day cooldown, minimumReleaseAge = 259200"
jq -e '.packageManager | test("^bun@[0-9]+\\.[0-9]+\\.[0-9]+$")' package.json >/dev/null \
  || fail "package.json must pin packageManager to bun@<exact version>"
jq -e '.trustedDependencies == []' package.json >/dev/null \
  || fail "package.json trustedDependencies must be [] until a named package needs its install script"

# Agent files: CLAUDE.md holds only @AGENTS.md, every harness runs .agents/setup, and skills live in .agents/skills.
[ -f CLAUDE.md ] && [ ! -L CLAUDE.md ] && [ "$(cat CLAUDE.md)" = "@AGENTS.md" ] \
  || fail "CLAUDE.md must be a regular file holding only the line @AGENTS.md"
grep -q 'bash .agents/setup' .agents/environment.json || fail ".agents/environment.json must run bash .agents/setup"
grep -q 'bash .agents/setup' .cursor/environment.json || fail ".cursor/environment.json must run bash .agents/setup"
grep -q '.agents/setup' .claude/settings.json || fail ".claude/settings.json must run .agents/setup on a remote session start"
[ -L .claude/skills ] && [ "$(readlink .claude/skills)" = "../.agents/skills" ] \
  || fail ".claude/skills must be a symlink to ../.agents/skills"

# Swift: the maker's Swift rules, held by a lint that needs no toolchain, plus hardened runtime in bundle.sh.
scripts/swift-lint >/dev/null || fail "scripts/swift-lint found code that breaks the Swift rules; its findings are above"
grep -q -- '--options runtime' scripts/bundle.sh || fail "scripts/bundle.sh must sign with --options runtime"

# Dependencies: none. A third-party package needs a dependency audit rung in scripts/score first.
if grep -q '\.package(' apps/app/Package.swift; then
  fail "apps/app/Package.swift adds a third-party package; add an audit rung to scripts/score before it lands"
fi

# Ship: every sub-package manifest is named by the gate, and native Swift changes must be built on a Mac before landing.
gate_text=$(cat scripts/* package.json 2>/dev/null | grep -vE '^[[:space:]]*#' || true)
for manifest in $(git ls-files -- ':(glob)*/**/package.json' ':(glob)*/**/Cargo.toml' ':(glob)*/**/go.mod' \
  ':(glob)*/**/pyproject.toml' ':(glob)*/**/Package.swift' ':(glob)*/**/settings.gradle*'); do
  dir=$(dirname "$manifest") named=0
  while [ "$dir" != . ]; do
    if grep -qF -- "$dir" <<<"$gate_text"; then named=1 && break; fi
    dir=$(dirname "$dir")
  done
  [ "$named" = 1 ] || fail "$manifest is a package the gate never names; check $(dirname "$manifest") in scripts/verify.sh"
done
if upstream=$(git rev-parse -q --verify '@{u}' 2>/dev/null); then ahead=("$upstream..HEAD"); else ahead=(HEAD --not --remotes); fi
changed=$(git log --name-only --format= "${ahead[@]}"; git diff --name-only HEAD; git ls-files --others --exclude-standard)
if grep -qE '\.swift$|(^|/)Package\.swift$' <<<"$(git ls-files)"; then
  grep -qE 'swift build' <<<"$gate_text" || fail "this repo has Swift code but the gate never runs swift build"
  if [ "$(uname)" != Darwin ] && grep -qE '\.swift$|(^|/)Package\.swift$' <<<"$changed"; then
    fail "Swift code changed and this machine is not macOS; build and test it on a Mac before landing"
  fi
fi

# Supply tail: no download piped into a shell, no moving latest URL, SHA-256 checks on downloads, and no deploy workflows.
setup_paths=(.agents .github scripts ':(glob)**/Dockerfile*' ':(glob)**/*.sh' ':!scripts/verify.sh')
piped='(curl|wget)[^|#]*\|[[:space:]]*(sudo[[:space:]]+)?(ba|z)?sh([[:space:]]|$)'
substituted='(ba|z)?sh[[:space:]]+(-c[[:space:]]+)?["'\'']?(<\(|\$\()[[:space:]]*(curl|wget)'
if git grep --untracked -nIE -e "$piped" -e "$substituted" -- "${setup_paths[@]}" >&2; then
  fail "a download is piped into a shell; save it, check its SHA-256, then run it"
fi
if git grep --untracked -nIE 'https?://[^[:space:]"'\'']*latest' -- "${setup_paths[@]}" >&2; then
  fail "a download comes from a moving latest URL; pin the release"
fi
for file in $(git grep --untracked -lIE '(curl[^|#]*(-[A-Za-z]*[oO][[:space:]]|--output)|wget[[:space:]])' -- .agents ':(glob)**/Dockerfile*'); do
  grep -qE 'sha256sum|shasum -a 256' "$file" || fail "$file downloads a file with no SHA-256 check"
done
workflows=$(git ls-files --cached --others --exclude-standard '.github/workflows/*.yml' '.github/workflows/*.yaml')
if [ -n "$workflows" ]; then
  fail "native Apple apps keep no GitHub Actions workflows (found: $workflows); release from the owner's Mac with scripts/release.sh --publish"
fi

# Advisories: no lockfile this push changes locks a package with a known advisory in OSV. A lockfile counts when it, or
# the osv-scanner.toml beside it, differs from where the branch left origin/main. ADVISORIES=all, or no origin/main,
# scans every one. The owner's daily run finds a warning published later against an unchanged lockfile.
landed=
[ "${ADVISORIES:-}" = all ] || landed=$(git merge-base HEAD refs/remotes/origin/main 2>/dev/null) || landed=
lockfiles=()
while IFS= read -r -d '' lockfile; do
  if [ -z "$landed" ] || ! git --literal-pathspecs diff --quiet "$landed" -- "$lockfile" "$(dirname "$lockfile")/osv-scanner.toml"; then
    lockfiles+=(-L "$lockfile")
  fi
done < <(git ls-files -z -- ':(glob)**/bun.lock' ':(glob)**/package-lock.json' \
  ':(glob)**/pnpm-lock.yaml' ':(glob)**/yarn.lock' ':(glob)**/Cargo.lock' ':(glob)**/go.mod' ':(glob)**/uv.lock' \
  ':(glob)**/poetry.lock' ':(glob)**/Package.resolved' ':(glob)**/Gemfile.lock' ':(glob)**/pubspec.lock')
if [ "${#lockfiles[@]}" -gt 0 ]; then
  if ! command -v osv-scanner >/dev/null; then
    fail "install osv-scanner (https://github.com/google/osv-scanner); run bash .agents/setup"
  else
    osv_exit=0
    osv=$(osv-scanner scan source "${lockfiles[@]}" 2>&1) || osv_exit=$?
    case $osv_exit in
      0) ;;
      1) printf '%s\n' "$osv" >&2; fail "a locked package has a known advisory in OSV; bump it, or accept it in an osv-scanner.toml next to its lockfile" ;;
      *) printf '%s\n' "$osv" | grep -i error >&2 || true; fail "osv-scanner exited $osv and checked nothing; it needs api.osv.dev" ;;
    esac
  fi
fi

skip_app=${VERIFY_SKIP_APP:-}
if [ -z "$skip_app" ] && [ "$(uname)" != Darwin ]; then
  skip_app=1
fi
if [ "$skip_app" = 1 ]; then
  echo "verify: app not built (needs Mac)"
  # The core imports only Foundation, so any machine with a Swift 6.2 toolchain proves the switching rules.
  if [ "$(uname)" != Darwin ] && command -v swift >/dev/null; then
    swift test --package-path apps/app 2>&1 | tail -1 || fail "swift test --package-path apps/app failed"
  fi
else
  swift test --package-path apps/app 2>&1 | tail -1 || fail "swift test --package-path apps/app failed"
  swift build --package-path apps/app -c release --arch arm64 >/dev/null || fail "the arm64 release build failed"
fi

if [ "$failures" -gt 0 ]; then
  echo "verify: $failures check(s) failed" >&2
  false
fi

# Privacy: no tracked file names this computer or its home folder.
privacy=(-e "$HOME/")
if [ "$(uname)" = Darwin ]; then privacy+=(-e "$(scutil --get LocalHostName)"); fi
if git grep -nIF "${privacy[@]}" -- . >&2; then
  echo "verify: a tracked file names this computer or its home folder" >&2
  exit 1
fi

# Agents: no commit missing from the upstream names an agent as author, committer or Co-authored-by trailer.
# An Amp-Thread-ID trailer is fine; it names no one.
agent='(^|[^a-z])(amp|antigravity|claude|codex|copilot|cursor|devin|agent|bot)([^a-z]|$)|ampcode\.com|anthropic\.com|openai\.com|\[bot\]'
if upstream=$(git rev-parse -q --verify '@{u}' 2>/dev/null); then unpushed=("$upstream..HEAD"); else unpushed=(HEAD --not --remotes); fi
who=$(git log --format='%h %an <%ae> | %cn <%ce> | %(trailers:key=Co-authored-by,valueonly,separator=%x20)' "${unpushed[@]}")
if printf '%s\n' "$who" | grep -iE "$agent" >&2; then
  echo "verify: an unpushed commit names an agent; recommit it as the owner with the goal guide's scripts/commit-as-owner.sh" >&2
  exit 1
fi

# Secrets: none in any commit or in the changes not yet committed.
# A secret found in history stays a leak after the line is gone: rotate it,
# then add its fingerprint to .gitleaksignore.
if ! command -v gitleaks >/dev/null; then
  echo "verify: install gitleaks (https://github.com/gitleaks/gitleaks) to scan for secrets" >&2
  exit 1
fi
gitleaks git --no-banner --redact .
git diff HEAD | gitleaks stdin --no-banner --redact
# git diff skips new files until they are added, so scan each untracked, unignored file too.
git ls-files -z --others --exclude-standard | xargs -0 -r -n1 gitleaks dir --no-banner --redact --log-level warn

echo "verify: green"
