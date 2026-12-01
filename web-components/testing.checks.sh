#!/usr/bin/env bash
# testing.checks.sh
#
# Mechanical Tier-1 ([auto]) checks for testing.checks.md.
# Runs C-TE-1 … C-TE-8, C-TE-10, C-TE-13 and C-TE-16 … C-TE-19; lists C-TE-11 (literal viewports) and C-TE-14
# (fakes of attachInternals) for review.
# Skips [semi] C-TE-9 (browser projects), [manual] C-TE-12 and C-TE-15 (tool versions — kmwc doctor
# runs it, since it needs the devkit's peerDependencies).
#
# Applicability: the e2e checks (C-TE-1 … C-TE-11) are N/A without a playwright.config.* at the
# package root; the unit checks (C-TE-13, C-TE-14, C-TE-16) without vitest. N/A (exit 0) with neither.
#
# Usage:
#   ./testing.checks.sh <component-package-path>
#
# Exit codes:
#   0   all auto checks passed (or triad N/A)
#   1   one or more auto checks failed
#   2   bad usage / target not found

set -u

TARGET="${1:-}"

if [[ -z "$TARGET" ]]; then
  echo "Usage: $0 <component-package-path>" >&2
  exit 2
fi
if [[ ! -d "$TARGET" ]]; then
  echo "ERROR: target directory not found: $TARGET" >&2
  exit 2
fi
TARGET="$(cd "$TARGET" && pwd)"

PASS=0; FAIL=0; SKIP=0
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C_PASS=$'\033[32m'; C_FAIL=$'\033[31m'; C_SKIP=$'\033[33m'
  C_INFO=$'\033[36m'; C_RESET=$'\033[0m'
else
  C_PASS='' C_FAIL='' C_SKIP='' C_INFO='' C_RESET=''
fi

record_pass() { echo "${C_PASS}✅ PASS${C_RESET} $1"; PASS=$((PASS+1)); }
record_fail() { echo "${C_FAIL}❌ FAIL${C_RESET} $1 — $2"; FAIL=$((FAIL+1)); }
record_skip() { echo "${C_SKIP}⏭  SKIP${C_RESET} $1 — $2"; SKIP=$((SKIP+1)); }

print_summary() {
  echo
  echo "${C_INFO}== Summary ==${C_RESET}"
  echo "  ${C_PASS}Pass${C_RESET}:    $PASS"
  echo "  ${C_FAIL}Fail${C_RESET}:    $FAIL"
  echo "  ${C_SKIP}Skip${C_RESET}:    $SKIP"
}

# Indents grep output under a finding, capped so a big suite stays readable.
indent_list() { head -n 20 | sed 's/^/      /'; }

echo "${C_INFO}Component target:${C_RESET} $TARGET"
echo

shopt -s nullglob
CONFIGS=("$TARGET"/playwright.config.*)
FIXTURE_PAGES=("$TARGET"/test/*.html)
SPECS=("$TARGET"/e2e/*.spec.ts "$TARGET"/e2e/*.spec.js)
VITEST_CONFIGS=("$TARGET"/vitest.config.* "$TARGET"/packages/*/vitest.config.*)
shopt -u nullglob

# Unit tests: a vitest config, or vitest declared in a package.json (root or workspace package).
HAS_UNIT_TESTS=0
if [[ ${#VITEST_CONFIGS[@]} -gt 0 ]] || grep -qsE '"vitest"[[:space:]]*:' "$TARGET/package.json" "$TARGET"/packages/*/package.json; then
  HAS_UNIT_TESTS=1
fi

if [[ ${#CONFIGS[@]} -eq 0 && "$HAS_UNIT_TESTS" -eq 0 ]]; then
  record_skip "C-TE-*" "no playwright.config.* and no vitest — triad N/A"
  print_summary
  exit 0
fi

E2E_DIR="$TARGET/e2e"
TEST_DIR="$TARGET/test"

# Paths in findings are relative to the target.
relative() { sed "s|^$TARGET/||"; }

# -----------------------------------------------------------------------------
# C-TE-1 — suite layout
# -----------------------------------------------------------------------------

MISSING=""
[[ -f "$E2E_DIR/fixtures.ts" ]] || MISSING+="e2e/fixtures.ts "
[[ ${#FIXTURE_PAGES[@]} -gt 0 ]] || MISSING+="test/*.html "
[[ -f "$TEST_DIR/COVERAGE.md" ]] || MISSING+="test/COVERAGE.md "
[[ -f "$TEST_DIR/NOTES.md" ]] || MISSING+="test/NOTES.md "
if [[ -z "$MISSING" ]]; then
  record_pass "C-TE-1  suite layout (e2e/fixtures.ts, test/*.html, COVERAGE.md, NOTES.md)"
else
  record_fail "C-TE-1" "missing: $MISSING"
fi

if [[ ${#CONFIGS[@]} -eq 0 ]]; then
  record_skip "C-TE-1 … C-TE-11" "no playwright.config.* — e2e checks N/A"
else

# A value import from @playwright/test (type-only imports are fine).
PLAYWRIGHT_VALUE_IMPORT="^[[:space:]]*import[[:space:]]+[^t].*from[[:space:]]+['\"]@playwright/test['\"]|^[[:space:]]*import[[:space:]]+t[^y].*from[[:space:]]+['\"]@playwright/test['\"]"

# -----------------------------------------------------------------------------
# C-TE-2 — e2e/fixtures.ts extends the shared base test
# -----------------------------------------------------------------------------

FIXTURES_FILE="$E2E_DIR/fixtures.ts"
if [[ ! -f "$FIXTURES_FILE" ]]; then
  record_skip "C-TE-2" "no e2e/fixtures.ts (C-TE-1)"
elif ! grep -qE "from[[:space:]]+['\"]@keenmate/web-components-devkit/playwright['\"]" "$FIXTURES_FILE"; then
  record_fail "C-TE-2" "e2e/fixtures.ts doesn't import the shared base test from @keenmate/web-components-devkit/playwright"
elif grep -qE "$PLAYWRIGHT_VALUE_IMPORT" "$FIXTURES_FILE"; then
  record_fail "C-TE-2" "e2e/fixtures.ts still imports a value from @playwright/test (extend the devkit's test instead)"
else
  record_pass "C-TE-2  e2e/fixtures.ts extends the shared base test"
fi

# -----------------------------------------------------------------------------
# C-TE-3 — specs import from ./fixtures
# -----------------------------------------------------------------------------

if [[ ${#SPECS[@]} -eq 0 ]]; then
  record_skip "C-TE-3" "no e2e/*.spec.ts"
else
  DIRECT=$(grep -lE "$PLAYWRIGHT_VALUE_IMPORT" "${SPECS[@]}" 2>/dev/null | relative)
  if [[ -z "$DIRECT" ]]; then
    record_pass "C-TE-3  specs import test / expect from ./fixtures"
  else
    N=$(printf '%s\n' "$DIRECT" | grep -c .)
    record_fail "C-TE-3" "$N spec(s) import from @playwright/test (no page-error guard):
$(printf '%s\n' "$DIRECT" | indent_list)"
  fi
fi

# -----------------------------------------------------------------------------
# C-TE-4 — fixture pages signal ready; specs wait for it
# -----------------------------------------------------------------------------

if [[ ${#FIXTURE_PAGES[@]} -eq 0 ]]; then
  record_skip "C-TE-4" "no test/*.html (C-TE-1)"
else
  UNSIGNALLED=$(grep -L "markFixtureReady(" "${FIXTURE_PAGES[@]}" 2>/dev/null | relative)
  BARE_GOTO=""
  if [[ ${#SPECS[@]} -gt 0 ]]; then
    BARE_GOTO=$(grep -nE "\.goto\([[:space:]]*['\"\`][^'\"\`]*/?test/" "${SPECS[@]}" 2>/dev/null | relative)
    # A PAGE constant pointing at a fixture, then goto(PAGE).
    BARE_GOTO+=$(grep -nE "=[[:space:]]*['\"\`]/test/[^'\"\`]+\.html" "${SPECS[@]}" 2>/dev/null | relative)
  fi
  if [[ -z "$UNSIGNALLED" && -z "$BARE_GOTO" ]]; then
    record_pass "C-TE-4  fixture pages call markFixtureReady(); specs open them with loadFixture"
  else
    DETAIL=""
    if [[ -n "$UNSIGNALLED" ]]; then
      DETAIL+="$(printf '%s\n' "$UNSIGNALLED" | grep -c .) page(s) without markFixtureReady():
$(printf '%s\n' "$UNSIGNALLED" | indent_list)
"
    fi
    if [[ -n "$BARE_GOTO" ]]; then
      DETAIL+="$(printf '%s\n' "$BARE_GOTO" | grep -c .) bare navigation(s) to /test/ (use loadFixture):
$(printf '%s\n' "$BARE_GOTO" | indent_list)"
    fi
    record_fail "C-TE-4" "$DETAIL"
  fi
fi

# -----------------------------------------------------------------------------
# C-TE-5 — no page globals besides window.fixture
# -----------------------------------------------------------------------------

# Lower-case only: an upper-case window.__NAME__ is a library's published global (the devkit
# kit's __KMWC__ page config) that a spec reads, not a hook the fixture page invented.
GLOBALS=$(grep -rnE "window(\)| as any\))?\.__[a-z]" "$TEST_DIR" "$E2E_DIR" \
            --include='*.html' --include='*.ts' --include='*.js' 2>/dev/null | relative)
# A fixture page assigning its own window.x (window.tree, window.make): a hook outside window.fixture.
# The platform's and the library's globals are not hooks (window.components is core's page config).
PAGE_GLOBALS=$(grep -rnE "(^|[^.[:alnum:]_\$])window\.[a-zA-Z_\$][[:alnum:]_\$]*[[:space:]]*=[^=]" "$TEST_DIR" \
                 --include='*.html' --include='*.js' 2>/dev/null \
               | grep -vE "window\.(fixture|components|location|name|onerror|onload|onunhandledrejection|requestIdleCallback|requestAnimationFrame|scrollTo|scrollBy|matchMedia|open|alert|confirm|prompt|fetch|setTimeout|setInterval|getComputedStyle|dispatchEvent|addEventListener|removeEventListener|ResizeObserver|IntersectionObserver|MutationObserver|customElements)[[:space:]]*=" \
               | grep -vE "window\.__[A-Z]" | relative)
GLOBALS=$(printf '%s\n%s' "$GLOBALS" "$PAGE_GLOBALS" | sed '/^$/d')
if [[ -z "$GLOBALS" ]]; then
  record_pass "C-TE-5  no page globals besides window.fixture (hooks live under it)"
else
  N=$(printf '%s\n' "$GLOBALS" | grep -c .)
  record_fail "C-TE-5" "$N line(s) use window.__* or set a page global — move page hooks under window.fixture:
$(printf '%s\n' "$GLOBALS" | indent_list)"
fi

# -----------------------------------------------------------------------------
# C-TE-6 — no fixed sleeps
# -----------------------------------------------------------------------------

if [[ ! -d "$E2E_DIR" ]]; then
  record_skip "C-TE-6" "no e2e/"
else
  SLEEPS=$(grep -rnE "waitForTimeout\(|new Promise[^;]*setTimeout\(" "$E2E_DIR" --include='*.ts' --include='*.js' 2>/dev/null              | grep -vE "^[^:]+:[0-9]+:[[:space:]]*(//|\*)" | relative)
  if [[ -z "$SLEEPS" ]]; then
    record_pass "C-TE-6  no fixed sleeps (waitForTimeout, setTimeout promises)"
  else
    N=$(printf '%s
' "$SLEEPS" | grep -c .)
    record_fail "C-TE-6" "$N fixed sleep(s) — wait for the state, waitForAnimations, expectUnchanged for an absence, or page.clock:
$(printf '%s
' "$SLEEPS" | sed -E 's/[[:space:]]+/ /g' | indent_list)"
  fi
fi

# -----------------------------------------------------------------------------
# C-TE-7 — no local copy of a shared helper
# -----------------------------------------------------------------------------

COPIES=$(grep -rnE "function[[:space:]]+(relativeLuminance|contrastRatio|compositeOver|composite|parseColor)[[:space:]]*\(|(const|let)[[:space:]]+(relativeLuminance|contrastRatio|parseColor)[[:space:]]*=|\.on\([[:space:]]*['\"]pageerror['\"]" \
           "$E2E_DIR" --include='*.ts' --include='*.js' 2>/dev/null | relative)
if [[ -z "$COPIES" ]]; then
  record_pass "C-TE-7  no local copy of a shared helper (contrast maths, page-error guard)"
else
  N=$(printf '%s\n' "$COPIES" | grep -c .)
  record_fail "C-TE-7" "$N local copy(ies) of a shared helper — use the devkit's:
$(printf '%s\n' "$COPIES" | indent_list)"
fi

# -----------------------------------------------------------------------------
# C-TE-8 — standard scripts
# -----------------------------------------------------------------------------

PACKAGE_JSON="$TARGET/package.json"
if [[ ! -f "$PACKAGE_JSON" ]]; then
  record_skip "C-TE-8" "no package.json"
else
  E2E_SCRIPT=$(grep -E '"test:e2e"[[:space:]]*:' "$PACKAGE_JSON" | head -n 1)
  HAS_ALL=$(grep -cE '"test:e2e:all"[[:space:]]*:' "$PACKAGE_JSON")
  PROBLEMS=""
  [[ "$E2E_SCRIPT" == *"--project=chromium"* ]] || PROBLEMS+="test:e2e doesn't run --project=chromium; "
  [[ "$HAS_ALL" -gt 0 ]] || PROBLEMS+="no test:e2e:all; "
  if [[ "$HAS_UNIT_TESTS" -eq 1 ]] && ! grep -qE '"test:unit"[[:space:]]*:' "$PACKAGE_JSON"; then
    PROBLEMS+="vitest unit tests but no test:unit; "
  fi
  if [[ -z "$PROBLEMS" ]]; then
    record_pass "C-TE-8  test:e2e (chromium), test:e2e:all (and test:unit) scripts"
  else
    record_fail "C-TE-8" "${PROBLEMS%; }"
  fi
fi

# -----------------------------------------------------------------------------
# C-TE-10 — no pixel snapshots
# -----------------------------------------------------------------------------

SNAPSHOTS=$(grep -rnE "toHaveScreenshot|toMatchSnapshot" "$E2E_DIR" --include='*.ts' --include='*.js' 2>/dev/null | relative)
if [[ -z "$SNAPSHOTS" ]]; then
  record_pass "C-TE-10 no pixel snapshots"
else
  record_fail "C-TE-10" "pixel snapshots — assert computed style or geometry instead:
$(printf '%s\n' "$SNAPSHOTS" | indent_list)"
fi

# -----------------------------------------------------------------------------
# C-TE-11 — literal viewports (listed for review, not a failure)
# -----------------------------------------------------------------------------

LITERAL_VIEWPORTS=$(grep -rnE "setViewportSize\([[:space:]]*\{[[:space:]]*width:[[:space:]]*[0-9]|viewport:[[:space:]]*\{[[:space:]]*width:[[:space:]]*[0-9]" \
                      "$E2E_DIR" --include='*.spec.ts' --include='*.spec.js' 2>/dev/null | relative)
if [[ -n "$LITERAL_VIEWPORTS" ]]; then
  N=$(printf '%s\n' "$LITERAL_VIEWPORTS" | grep -c .)
  echo "${C_INFO}   info${C_RESET}  C-TE-11 [semi]: $N literal viewport size(s) — use VIEWPORTS.* unless the size is a breakpoint edge:"
  printf '%s\n' "$LITERAL_VIEWPORTS" | indent_list
fi

fi  # end of the e2e checks

# Unit test files: test/unit/**, src/**/*.test.*, and the same inside workspace packages.
UNIT_FILES=()
if [[ "$HAS_UNIT_TESTS" -eq 1 ]]; then
  while IFS= read -r unitFile; do UNIT_FILES+=("$unitFile"); done < <(
    find "$TARGET" \( -name node_modules -o -name dist -o -name e2e -o -name .git \) -prune -o \
         -type f \( -name '*.test.ts' -o -name '*.test.js' -o -name '*.test.mts' -o -path '*/test/unit/*.ts' \) -print 2>/dev/null)
fi

# -----------------------------------------------------------------------------
# C-TE-13 — the unit-test environment is chosen; a switch says why
# -----------------------------------------------------------------------------

if [[ "$HAS_UNIT_TESTS" -eq 0 ]]; then
  record_skip "C-TE-13" "no vitest — unit checks N/A"
elif [[ ${#VITEST_CONFIGS[@]} -eq 0 ]]; then
  record_fail "C-TE-13" "vitest is declared but no vitest.config.* sets the environment (D-TE-5)"
else
  PROBLEMS=""
  for vitestConfig in "${VITEST_CONFIGS[@]}"; do
    CONFIG_PATH=$(printf '%s\n' "$vitestConfig" | relative)
    ENVIRONMENT_LINE=$(grep -nE "environment[[:space:]]*:" "$vitestConfig" | head -n 1)
    if [[ -z "$ENVIRONMENT_LINE" ]]; then
      PROBLEMS+="$CONFIG_PATH sets no environment (vitest's implicit default is node); "
      continue
    fi
    LINE_NUMBER=${ENVIRONMENT_LINE%%:*}
    ENVIRONMENT=$(printf '%s\n' "$ENVIRONMENT_LINE" | sed -nE "s/.*environment[[:space:]]*:[[:space:]]*['\"]([a-z-]+)['\"].*/\1/p")
    [[ "$ENVIRONMENT" == "happy-dom" ]] && continue
    PREVIOUS_LINE=$(sed -n "$((LINE_NUMBER - 1))p" "$vitestConfig")
    if [[ "$ENVIRONMENT_LINE" != *"//"* ]] && ! printf '%s\n' "$PREVIOUS_LINE" | grep -qE '^[[:space:]]*(//|\*|/\*)'; then
      PROBLEMS+="$CONFIG_PATH:$LINE_NUMBER environment '${ENVIRONMENT:-?}' without a comment saying why; "
    fi
  done
  BARE_SWITCHES=""
  if [[ ${#UNIT_FILES[@]} -gt 0 ]]; then
    BARE_SWITCHES=$(grep -nE "@vitest-environment[[:space:]]+[a-z-]+[[:space:]]*(\*/)?[[:space:]]*$" "${UNIT_FILES[@]}" 2>/dev/null | relative)
  fi
  if [[ -z "$PROBLEMS" && -z "$BARE_SWITCHES" ]]; then
    record_pass "C-TE-13 unit-test environment chosen (happy-dom, or another with its reason)"
  else
    DETAIL="${PROBLEMS%; }"
    if [[ -n "$BARE_SWITCHES" ]]; then
      DETAIL+="
      per-file switch(es) without a reason (// @vitest-environment jsdom — <why>):
$(printf '%s\n' "$BARE_SWITCHES" | indent_list)"
    fi
    record_fail "C-TE-13" "$DETAIL"
  fi
fi
# -----------------------------------------------------------------------------
# C-TE-14 — fakes of attachInternals (listed for review, not a failure)
# -----------------------------------------------------------------------------

# A grep can't tell a fake that records calls (setValidity) from one whose return value the test
# asserts back (el.form === form) — so these are listed, and a reviewer reads each.
if [[ "$HAS_UNIT_TESTS" -eq 1 && ${#UNIT_FILES[@]} -gt 0 ]]; then
  INTERNALS_FAKES=$(grep -nE "\.attachInternals[[:space:]]*=[^=]|spyOn\([^)]*['\"]attachInternals['\"]\)[[:space:]]*\.mock(ReturnValue|Implementation)" "${UNIT_FILES[@]}" 2>/dev/null | relative)
  if [[ -n "$INTERNALS_FAKES" ]]; then
    N=$(printf '%s\n' "$INTERNALS_FAKES" | grep -c .)
    echo "${C_INFO}   info${C_RESET}  C-TE-14 [semi]: $N fake(s) of attachInternals — fine if it records calls; not if the test asserts what the fake returns (use jsdom for the file, or e2e):"
    printf '%s\n' "$INTERNALS_FAKES" | indent_list
  fi
fi

# -----------------------------------------------------------------------------
# C-TE-16 — unit tests use core /testing, no hand-written copies
# -----------------------------------------------------------------------------

# Core's own src/testing/** implements the helpers — exempt. A line marked
# `// testing: allow — <reason>` does it on purpose.
if [[ "$HAS_UNIT_TESTS" -eq 0 ]]; then
  record_skip "C-TE-16" "no vitest — unit checks N/A"
elif [[ ${#UNIT_FILES[@]} -eq 0 ]]; then
  record_pass "C-TE-16 no unit test files to check"
else
  CHECKED_FILES=()
  for unitFile in "${UNIT_FILES[@]}"; do
    [[ "$unitFile" == */src/testing/* ]] && continue
    CHECKED_FILES+=("$unitFile")
  done
  COPY_PATTERN="document\.body\.innerHTML[[:space:]]*=[[:space:]]*(''|\"\"|\`\`)|document\.body\.replaceChildren\(\)|vi\.spyOn\([[:space:]]*console\b|window\.components(\.[A-Za-z_\$][A-Za-z0-9_\$]*|\[[^]]+\])+[[:space:]]*=[[:space:]]*(null|undefined)\b|localStorage\.clear\(\)|(^|[^A-Za-z0-9_\$])(window\.|globalThis\.)?(matchMedia|ResizeObserver|requestAnimationFrame)[[:space:]]*=[^=>]|stubGlobal\([[:space:]]*['\"](matchMedia|ResizeObserver|requestAnimationFrame)['\"]|defineProperty\([[:space:]]*(window|globalThis)[[:space:]]*,[[:space:]]*['\"](matchMedia|innerWidth|innerHeight)['\"]|defineProperty\([[:space:]]*navigator[[:space:]]*,[[:space:]]*['\"]clipboard['\"]|\.attachInternals[[:space:]]*=[^=]|^[[:space:]]*(export[[:space:]]+)?(async[[:space:]]+)?function[[:space:]]+(mount|tick|flush|nextTick|nextFrame)[[:space:]]*\(|^[[:space:]]*(export[[:space:]]+)?const[[:space:]]+(mount|tick|flush|nextTick|nextFrame)[[:space:]]*="
  COPIES=""
  if [[ ${#CHECKED_FILES[@]} -gt 0 ]]; then
    COPIES=$(grep -nE "$COPY_PATTERN" "${CHECKED_FILES[@]}" 2>/dev/null | grep -v "testing: allow" | relative)
  fi
  if [[ -z "$COPIES" ]]; then
    record_pass "C-TE-16 unit tests use core /testing (no hand-written mount / reset / console spy / stub)"
  else
    N=$(printf '%s\n' "$COPIES" | grep -c .)
    record_fail "C-TE-16" "$N hand-written cop(ies) of a core /testing helper (use it, or mark the line // testing: allow — <reason>):
$(printf '%s\n' "$COPIES" | indent_list)"
  fi
fi

# -----------------------------------------------------------------------------
# C-TE-17 — a provoked error is named, never emptied out
# -----------------------------------------------------------------------------

if [[ ! -d "$E2E_DIR" ]]; then
  record_skip "C-TE-17" "no e2e/"
else
  EMPTIED=$(grep -rnE "(pageErrors|consoleErrors)[[:space:]]*(\.length[[:space:]]*=[[:space:]]*0|\.splice\()" "$E2E_DIR" --include='*.ts' --include='*.js' 2>/dev/null \
            | grep -vE "^[^:]+:[0-9]+:[[:space:]]*(//|\*)" | relative)
  if [[ -z "$EMPTIED" ]]; then
    record_pass "C-TE-17 provoked errors are named (expectConsoleErrors / expectPageErrors), never emptied out"
  else
    N=$(printf '%s\n' "$EMPTIED" | grep -c .)
    record_fail "C-TE-17" "$N emptied error list(s) — name what the test provoked with expectConsoleErrors / expectPageErrors:
$(printf '%s\n' "$EMPTIED" | sed -E 's/[[:space:]]+/ /g' | indent_list)"
  fi
fi

# -----------------------------------------------------------------------------
# C-TE-18 — ignored*Errors: a browser's noise, with a comment why
# -----------------------------------------------------------------------------

if [[ ! -d "$E2E_DIR" ]]; then
  record_skip "C-TE-18" "no e2e/"
else
  IGNORE_FINDINGS=""
  while IFS= read -r hit; do
    [[ -z "$hit" ]] && continue
    hitFile="${hit%%:*}"; hitRest="${hit#*:}"; hitLine="${hitRest%%:*}"; hitText="${hitRest#*:}"
    previousText=""
    [[ "$hitLine" -gt 1 ]] && previousText=$(sed -n "$((hitLine - 1))p" "$hitFile")
    if [[ "$hitText" != *"//"* && ! "$previousText" =~ ^[[:space:]]*(//|\*|/\*) ]]; then
      IGNORE_FINDINGS+="$(printf '%s' "$hit" | relative) — no comment saying why"$'\n'
    fi
    # A logger tag ([PREFIX:CATEGORY]) is the component's own log line, not a browser's noise.
    if printf '%s' "$hitText" | grep -qE "[A-Z][A-Z_]+\\\\?:[A-Z][A-Z_]+"; then
      IGNORE_FINDINGS+="$(printf '%s' "$hit" | relative) — the component's own log (name it with expectConsoleErrors in the test)"$'\n'
    fi
  done < <(grep -rnE "ignored(Page|Console)Errors[[:space:]]*:" "$E2E_DIR" --include='*.ts' --include='*.js' 2>/dev/null)
  if [[ -z "$IGNORE_FINDINGS" ]]; then
    record_pass "C-TE-18 ignoredPageErrors / ignoredConsoleErrors: a browser's noise, each with a comment why"
  else
    N=$(printf '%s' "$IGNORE_FINDINGS" | grep -c .)
    record_fail "C-TE-18" "$N ignored-error entr(ies) to fix:
$(printf '%s' "$IGNORE_FINDINGS" | sed -E 's/[[:space:]]+/ /g' | indent_list)"
  fi
fi

# -----------------------------------------------------------------------------
# C-TE-19 — made-up URLs use reserved hosts; nothing requests the internet
# -----------------------------------------------------------------------------

# A request in a spec or fixture page (src / srcset / poster / <link href> / url() / fetch / goto /
# import) to a host other than localhost, 127.0.0.1, [::1], *.test or *.invalid. A plain <a href>
# is a link, not a request — not checked.
URL_ROOTS=()
[[ -d "$E2E_DIR" ]] && URL_ROOTS+=("$E2E_DIR")
[[ -d "$TEST_DIR" ]] && URL_ROOTS+=("$TEST_DIR")
if [[ ${#URL_ROOTS[@]} -eq 0 ]]; then
  record_skip "C-TE-19" "no e2e/ or test/"
else
  REQUEST_PATTERN="((src|srcset|poster)[[:space:]]*[=:][[:space:]]*['\"\`]|<link[^>]*href=['\"]|url\([[:space:]]*['\"]?|fetch\([[:space:]]*['\"\`]|goto\([[:space:]]*['\"\`]|import\([[:space:]]*['\"\`])https?://[^/'\"\` )>]+"
  ALLOWED_HOST_PATTERN="https?://(localhost|127\.0\.0\.1|\[::1\]|[A-Za-z0-9.-]+\.(test|invalid))(:[^/]*)?$"
  REQUESTS=$(grep -rnoE "$REQUEST_PATTERN" "${URL_ROOTS[@]}" --include='*.ts' --include='*.js' --include='*.html' --include='*.css' 2>/dev/null \
             | grep -vE "$ALLOWED_HOST_PATTERN" | relative)
  if [[ -z "$REQUESTS" ]]; then
    record_pass "C-TE-19 made-up URLs use .test / .invalid hosts; nothing requests the internet"
  else
    N=$(printf '%s\n' "$REQUESTS" | grep -c .)
    record_fail "C-TE-19" "$N request(s) to a real host — a made-up URL takes .test (loads) or .invalid (fails); a real asset is a local file:
$(printf '%s\n' "$REQUESTS" | indent_list)"
  fi
fi

print_summary
echo
echo "  Checks NOT run by this script:"
echo "    [semi]   C-TE-9   (browser projects — read the config's projects)"
echo "    [semi]   C-TE-11  (literal viewports — listed above for review)"
echo "    [semi]   C-TE-14  (fakes of attachInternals — listed above for review)"
echo "    [manual] C-TE-12  (specs / COVERAGE.md / NOTES.md kept up)"
echo "    [auto]   C-TE-15  (tool versions — run by kmwc doctor, deps step)"
echo "  Run the .checks.md prose for those."

[[ "$FAIL" -gt 0 ]] && exit 1
exit 0
