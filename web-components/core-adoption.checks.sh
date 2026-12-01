#!/usr/bin/env bash
# core-adoption.checks.sh
#
# Mechanical Tier-1 ([auto]) checks for core-adoption.checks.md:
# C-CA-1, 2, 4, 5, 8, 11, 13. Skips [semi] (C-CA-3, 6, 7, 9, 10) and [manual] (C-CA-12).
#
# Applicability gate (D-CA-1): web components only. A package with no custom element
# (no `extends BlissElement`, no `customElements.define`) is reported N/A (exit 0).
#
# Usage:
#   ./core-adoption.checks.sh <component-package-path>
#   (monorepo: the package folder, e.g. web-grid/packages/web-grid — not the repo root)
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
SRC="$TARGET/src"
[[ -d "$SRC" ]] || SRC="$TARGET"

PASS=0; FAIL=0; SKIP=0
if [[ -t 1 ]]; then
  C_PASS=$'\033[32m'; C_FAIL=$'\033[31m'; C_SKIP=$'\033[33m'
  C_INFO=$'\033[36m'; C_RESET=$'\033[0m'
else
  C_PASS='' C_FAIL='' C_SKIP='' C_INFO='' C_RESET=''
fi

record_pass() { echo "${C_PASS}✅ PASS${C_RESET} $1"; PASS=$((PASS+1)); }
record_fail() { echo "${C_FAIL}❌ FAIL${C_RESET} $1 — $2"; FAIL=$((FAIL+1)); }
record_skip() { echo "${C_SKIP}⏭  SKIP${C_RESET} $1 — $2"; SKIP=$((SKIP+1)); }

# Source files: shipped .ts — outside tests / dist / node_modules / src/dev (dev playgrounds).
src_grep() {
  grep -rnE "$1" "$SRC" --include=*.ts 2>/dev/null \
    | grep -v "/node_modules/" | grep -v "/dist/" | grep -v "/src/dev/" | grep -vE "\.test\.ts:|\.spec\.ts:" \
    | grep -vE "/(e2e|test|tests)/"  # test helpers (a monorepo root has no src/, so $SRC is the repo)
}

# The input row around a `file:line:` hit (rows often span several lines): 6 lines either side.
row_of() {
  local file="${1%%:*}" rest="${1#*:}"
  local line="${rest%%:*}"
  local from=$(( line > 6 ? line - 6 : 1 ))
  sed -n "${from},$(( line + 6 ))p" "$file"
}

# Keep the hits whose row does NOT match the pattern in $1.
rows_without() {
  local hit
  while IFS= read -r hit; do
    [[ -z "$hit" ]] && continue
    row_of "$hit" | grep -qE "$1" || echo "$hit"
  done
}

echo "${C_INFO}== core-adoption checks: $TARGET ==${C_RESET}"

# --- Gate (D-CA-1) -------------------------------------------------------------
if ! src_grep "extends BlissElement|customElements\.define|define\(" >/dev/null; then
  echo "${C_SKIP}N/A${C_RESET} no custom element found — Svelte / non-element package (D-CA-1 = B); see C-CA-12 (parity)."
  exit 0
fi

# --- C-CA-1 --------------------------------------------------------------------
if ! src_grep "extends BlissElement" >/dev/null; then
  record_fail "C-CA-1" "no class extends BlissElement"
else
  OWN=$(src_grep "static (get )?observedAttributes|attributeChangedCallback\s*\(")
  if [[ -n "$OWN" ]]; then record_fail "C-CA-1" "own attribute plumbing:"$'\n'"$OWN"
  else record_pass "C-CA-1 extends BlissElement, no own observedAttributes / attributeChangedCallback"; fi
fi

# --- C-CA-2 --------------------------------------------------------------------
BARE=$(src_grep "toBool\(\s*\)")
PRES=$(src_grep "toBool\('presence'\)" | rows_without "attribute: '(disabled|readonly|required)'")
if [[ -n "$BARE$PRES" ]]; then
  record_fail "C-CA-2" "toBool without a mode, or 'presence' outside disabled/readonly/required:"$'\n'"$BARE$PRES"
else
  record_pass "C-CA-2 every toBool names its mode; 'presence' only on disabled / readonly / required"
fi

# --- C-CA-4 --------------------------------------------------------------------
# A chained no-argument call (`state.tr.replaceSelectionWith(n).scrollIntoView()`) is
# ProseMirror's transaction method, not the DOM one.
SIV=$(src_grep "\.scrollIntoView\(" | grep -vE "\)\.scrollIntoView\(\)|core-adoption: allow")
if [[ -n "$SIV" ]]; then record_fail "C-CA-4" "scrollIntoView() — use scrollIntoContainer():"$'\n'"$SIV"
else record_pass "C-CA-4 no scrollIntoView() on inner elements"; fi

# --- C-CA-5 --------------------------------------------------------------------
COPY=$(src_grep "(function|private|#)\s*_?(findScrollableAncestor|findScrollContainer|scrollIntoContainer)\s*\(")
FUI=$(src_grep "from '@floating-ui/dom'")
if [[ -n "$COPY$FUI" ]]; then
  record_fail "C-CA-5" "private scroll helper or direct floating-ui import:"$'\n'"$COPY$FUI"
else
  record_pass "C-CA-5 no private scroll-container copy, no direct @floating-ui/dom import"
fi

# --- C-CA-8 --------------------------------------------------------------------
CON=$(src_grep "\bconsole\.(log|info|warn|error|debug)\(" | grep -v "core-adoption: allow")
if [[ -n "$CON" ]]; then record_fail "C-CA-8" "console.* in source — use the instance loggers:"$'\n'"$CON"
else record_pass "C-CA-8 no console.* in component source"; fi

# --- C-CA-11 -------------------------------------------------------------------
# Monorepo packages keep e2e/ + test/ at the repo root (two levels up).
E2E_ROOT="$TARGET"
[[ -d "$E2E_ROOT/e2e" ]] || { [[ -d "$TARGET/../../e2e" ]] && E2E_ROOT="$(cd "$TARGET/../.." && pwd)"; }
if [[ -d "$E2E_ROOT/e2e" ]]; then
  EX=$(grep -rnE "(goto\(|PAGE\s*=\s*)[^)]*examples-" "$E2E_ROOT/e2e" 2>/dev/null | grep -v "examples.spec.ts")
  if [[ -n "$EX" ]]; then record_fail "C-CA-11" "specs open example pages (use test/ fixtures):"$'\n'"$EX"
  elif ! compgen -G "$E2E_ROOT/test/*.html" >/dev/null && ! compgen -G "$E2E_ROOT/*/test/*.html" >/dev/null; then
    record_fail "C-CA-11" "no test/*.html fixture pages (looked in test/ and <site-root>/test/)"
  else record_pass "C-CA-11 e2e specs target test/ fixtures"; fi
else
  record_skip "C-CA-11" "no e2e/ folder"
fi

# --- C-CA-13 -------------------------------------------------------------------
if src_grep "formAssociated\s*=\s*true" >/dev/null; then
  NR=$(src_grep "attribute: 'disabled'" | rows_without "shouldReflect: true")
  if [[ -n "$NR" ]]; then record_fail "C-CA-13" "disabled does not reflect on a form-associated element:"$'\n'"$NR"
  else record_pass "C-CA-13 disabled reflects (form-associated)"; fi
else
  record_skip "C-CA-13" "not form-associated (D-CA-4 = B)"
fi

# --- C-CA-14 -------------------------------------------------------------------
BLISS_FILES=$(src_grep "extends BlissElement" | cut -d: -f1 | sort -u)
PUB=""
for f in $BLISS_FILES; do
  H=$(grep -nE "^\s*(public\s+)?(override\s+)?(async\s+)?(reinit|update|connect|disconnect|removedCallback|destroyCallback|environmentChanged|viewportChanged|sizeChanged|directionChanged|themeChanged|disabledChanged|setFormatError|getEngineConfig|createController|eventContext)\s*\(" "$f" | grep -vE "protected|private" | sed "s|^|$f:|")
  [[ -n "$H" ]] && PUB+="$H"$'
'
done
if [[ -n "$PUB" ]]; then record_fail "C-CA-14" "core hook overridden as public (keep it protected; batch writes = setProperties()):"$'
'"$PUB"
else record_pass "C-CA-14 core hooks stay protected"; fi

# --- C-CA-15 -------------------------------------------------------------------
# Custom CSS the one canonical way: both input rows + createCustomStyles(), no private slot code.
if src_grep "extends BlissElement" >/dev/null; then
  CS_FAIL=""
  src_grep "configKey: 'customStyles'" >/dev/null || CS_FAIL+="missing input row customStyles (attribute custom-styles)"$'\n'
  src_grep "configKey: 'getCustomStylesCallback'" >/dev/null || CS_FAIL+="missing input row getCustomStylesCallback"$'\n'
  src_grep "createCustomStyles(<.*>)?\(" >/dev/null || CS_FAIL+="no createCustomStyles() call"$'\n'
  SLOT=$(src_grep "createStyleElement\(|#applyCustomStyles.*createElement\('style'\)|data-[a-z]+-injected" | grep -v "core-adoption: allow")
  [[ -n "$SLOT" ]] && CS_FAIL+="private custom-CSS code (use createCustomStyles):"$'\n'"$SLOT"$'\n'
  # Every registered tag applies it: its class's file, or its direct base class's file (a shared
  # satellite base), calls createCustomStyles() — not just any one class in the package.
  NOCS=""
  while IFS= read -r reg; do
    [[ -z "$reg" ]] && continue
    tag=$(sed -nE "s/.*registerComponent\(\s*['\"]([a-z0-9-]+)['\"]\s*,\s*([A-Za-z0-9_]+).*/\1/p" <<<"$reg")
    cls=$(sed -nE "s/.*registerComponent\(\s*['\"]([a-z0-9-]+)['\"]\s*,\s*([A-Za-z0-9_]+).*/\2/p" <<<"$reg")
    [[ -z "$cls" ]] && continue
    def=$(src_grep "class $cls(<([^<>]|<[^<>]*>)*>)? extends [A-Za-z0-9_]+" | head -1)
    file=${def%%:*}
    [[ -z "$file" ]] && continue
    grep -qE "createCustomStyles(<.*>)?\(" "$file" && continue
    base=$(sed -nE "s/.*class $cls(<([^<>]|<[^<>]*>)*>)? extends ([A-Za-z0-9_]+).*/\3/p" <<<"$def" | head -1)
    if [[ -n "$base" && "$base" != "BlissElement" ]]; then
      bdef=$(src_grep "class $base(<([^<>]|<[^<>]*>)*>)? extends " | head -1)
      [[ -n "$bdef" ]] && grep -qE "createCustomStyles(<.*>)?\(" "${bdef%%:*}" && continue
    fi
    NOCS+="$tag ($cls): no createCustomStyles() in its class or its base class"$'
'
  done < <(src_grep "registerComponent\(\s*['\"][a-z0-9-]+['\"]\s*,\s*[A-Za-z0-9_]+")
  [[ -n "$NOCS" ]] && CS_FAIL+="$NOCS"
  POS=$(grep -rnE -A8 "createCustomStyles(<.*>)?\(" "$SRC" --include=*.ts 2>/dev/null | grep -vE "\.test\.ts|/node_modules/|/dist/" | grep -E "position:")
  [[ -n "$POS" ]] && CS_FAIL+="createCustomStyles with a position option (use core's default):"$'\n'"$POS"$'\n'
  if [[ -n "$CS_FAIL" ]]; then record_fail "C-CA-15" "$CS_FAIL"
  else record_pass "C-CA-15 custom CSS via createCustomStyles, the canonical way"; fi
else
  record_skip "C-CA-15" "no BlissElement"
fi

# --- C-CA-16 -------------------------------------------------------------------
# Input properties typed: `export interface <ElementClass>… extends <…Config…> {}` merged into the class.
CLASSES=$(src_grep "export (abstract )?class [A-Za-z0-9_]+(<([^<>]|<[^<>]*>)*>)? extends BlissElement" | sed -E 's/.*class ([A-Za-z0-9_]+).*/\1/' | sort -u)
if [[ -n "$CLASSES" ]]; then
  MISSING=""
  for c in $CLASSES; do
    src_grep "export interface $c(<[^{]*>)? extends [^{]*Config" >/dev/null || MISSING+="$c"$'\n'
  done
  if [[ -n "$MISSING" ]]; then record_fail "C-CA-16" "element class without the typed-inputs merge (export interface <Class> extends <ElementConfig> {}):"$'\n'"$MISSING"
  else record_pass "C-CA-16 input properties typed via the config-interface merge"; fi
else
  record_skip "C-CA-16" "no exported BlissElement class"
fi

# --- C-CA-17 -------------------------------------------------------------------
# Persisted UI state the one way: createStateStore() + storageKey / loadStateCallback / saveStateCallback rows;
# no own localStorage / sessionStorage code.
if src_grep "extends BlissElement|localStorage|sessionStorage" >/dev/null; then
  PS_FAIL=""
  OWN=$(src_grep "(localStorage|sessionStorage)\s*(\?\.|\.|\[)|typeof (localStorage|sessionStorage)" | grep -vE "^\S+:[0-9]+:\s*(//|\*|/\*)" | grep -v "core-adoption: allow")
  [[ -n "$OWN" ]] && PS_FAIL+="own localStorage / sessionStorage code (use createStateStore):"$'\n'"$OWN"$'\n'
  if src_grep "createStateStore(<.*>)?\(" >/dev/null; then
    src_grep "configKey: 'storageKey'" >/dev/null || PS_FAIL+="createStateStore without the input row storageKey (attribute storage-key)"$'\n'
    src_grep "configKey: 'loadStateCallback'" >/dev/null || PS_FAIL+="createStateStore without the input row loadStateCallback"$'\n'
    src_grep "configKey: 'saveStateCallback'" >/dev/null || PS_FAIL+="createStateStore without the input row saveStateCallback"$'\n'
  fi
  if [[ -n "$PS_FAIL" ]]; then record_fail "C-CA-17" "$PS_FAIL"
  else record_pass "C-CA-17 persisted UI state via createStateStore (or none)"; fi
else
  record_skip "C-CA-17" "no BlissElement, no storage code"
fi

# --- C-CA-18 -------------------------------------------------------------------
# A real listener (any quote), not a comment that mentions the event.
OWN_ANIM=$(src_grep 'addEventListener\(\s*.(animationend|transitionend)|on(animation|transition)end\b')
if [[ -n "$OWN_ANIM" ]]; then
  record_fail "C-CA-18" "own animationend / transitionend wait (use core animateOut):"$'
'"$OWN_ANIM"
else
  record_pass "C-CA-18 disappear animations via animateOut (or none)"
fi

# --- C-CA-19 -------------------------------------------------------------------
# Browser popups: a call (window.x( or a bare x( ), not a method of something else, not a comment line.
POPUPS=$(src_grep '(window\.|[^.a-zA-Z_])(prompt|confirm|alert)\(' | grep -vE '^[^:]+:[0-9]+:\s*(//|\*|/\*)')
if [[ -n "$POPUPS" ]]; then
  record_fail "C-CA-19" "window.prompt / confirm / alert (use core /dialog: promptDialog / confirmDialog):"$'
'"$POPUPS"
else
  record_pass "C-CA-19 no browser popups (questions via core /dialog)"
fi

# --- C-CA-20 -------------------------------------------------------------------
# Own hidden form inputs (core createFormInputs writes them). A hidden input that never submits
# (in the shadow root — an engine's value carrier) is marked `// not a form input` on its line.
HIDDEN=$(src_grep "\.type\s*=\s*['\"]hidden['\"]|setAttribute\(\s*['\"]type['\"],\s*['\"]hidden['\"]" | grep -vE '^[^:]+:[0-9]+:\s*(//|\*|/\*)' | grep -v 'not a form input')
if [[ -n "$HIDDEN" ]]; then
  record_fail "C-CA-20" "own hidden form inputs (use core createFormInputs + formatFormValue):"$'
'"$HIDDEN"
else
  record_pass "C-CA-20 form inputs via createFormInputs (or none)"
fi

# --- C-CA-36 -------------------------------------------------------------------
# Label keys: flat `<elementType>.<name>` in every DEFAULT_LABELS literal; createLabels passes `tag:`;
# no formatLabelCallback (renamed translateCallback).
LABEL_TYPES='buttons|tooltips|ariaLabels|placeholders|headers|labels|messages|errors|menuItems|columnHeaders'
LABEL_FILES=$(src_grep "DEFAULT_LABELS[^=(]*=[[:space:]]*(Object\.freeze\()?\{" | cut -d: -f1 | sort -u)
BAD_KEYS=""
for f in $LABEL_FILES; do
  BAD_KEYS+=$(awk -v types="^($LABEL_TYPES)\\.[a-z][A-Za-z0-9]*$" -v file="$f" '
    !inside && /DEFAULT_LABELS[^=(]*=[ \t]*(Object\.freeze\()?\{/ { inside = 1; depth = 0 }
    inside {
      line = $0
      sub(/\/\/.*$/, "", line)
      if (depth == 1 && match(line, /^[ \t]*["\x27]?[A-Za-z0-9_.$-]+["\x27]?[ \t]*:/)) {
        key = substr(line, RSTART, RLENGTH); sub(/:$/, "", key); gsub(/[ \t"\x27]/, "", key)
        rest = substr(line, RSTART + RLENGTH)
        if (rest ~ /^[ \t]*\{/) print file ":" NR ": nested group `" key "`"
        else if (key !~ types) print file ":" NR ": `" key "`"
      }
      tmp = line; opens = gsub(/\{/, "", tmp); tmp = line; closes = gsub(/\}/, "", tmp)
      depth += opens - closes
      if (depth <= 0 && opens + closes > 0) inside = 0
    }' "$f")$'\n'
done
BAD_KEYS=$(printf '%s' "$BAD_KEYS" | grep -v '^$')
NO_TAG=$(src_grep "createLabels(<[^>]*>)?\(" | grep -vE '^[^:]+:[0-9]+:\s*(//|\*|/\*)' | while IFS= read -r hit; do row_of "$hit" | grep -q "tag:" || echo "$hit"; done)
OLD_CB=$(src_grep "formatLabelCallback" | grep -vE '^[^:]+:[0-9]+:\s*(//|\*|/\*)')
if [[ -n "$BAD_KEYS$NO_TAG$OLD_CB" ]]; then
  record_fail "C-CA-36" "label keys must be flat <elementType>.<name> ($LABEL_TYPES); createLabels passes tag:; no formatLabelCallback:"$'\n'"$BAD_KEYS${BAD_KEYS:+$'\n'}$NO_TAG${NO_TAG:+$'\n'}$OLD_CB"
else
  record_pass "C-CA-36 label keys <elementType>.<name>, createLabels tag:, translateCallback"
fi

# --- C-CA-24 -------------------------------------------------------------------
# The browser language read directly (core resolveLocale / resolveLocaleSettings own the order).
LANG_HITS=$(src_grep "navigator\.languages?" | grep -vE '^[^:]+:[0-9]+:\s*(//|\*|/\*)')
if [[ -n "$LANG_HITS" ]]; then
  record_fail "C-CA-24" "navigator.language read directly (use core /locale resolveLocale / resolveLocaleSettings):"$'
'"$LANG_HITS"
else
  record_pass "C-CA-24 locale via core /locale (no navigator.language)"
fi

# --- C-CA-38 -------------------------------------------------------------------
# Every component has a `locale` input row, nullable (unset = page locale -> browser).
if [[ -n "$(src_grep "extends BlissElement")" ]]; then
  LOC_ROW=$(src_grep "configKey:\s*['\"]locale['\"]" | grep -vE '^[^:]+:[0-9]+:\s*(//|\*|/\*)')
  if [[ -z "$LOC_ROW" ]]; then
    record_fail "C-CA-38" "no \`locale\` input row (configKey: 'locale', toText({ isNullable: true }))"
  elif printf '%s' "$LOC_ROW" | grep -q "default: *['\"]auto['\"]"; then
    record_fail "C-CA-38" "\`locale\` defaults to 'auto' (use toText({ isNullable: true }) — unset = page locale):"$'
'"$LOC_ROW"
  else
    record_pass "C-CA-38 locale input row"
  fi
fi

# --- C-CA-39 -------------------------------------------------------------------
# A public engine takes settings one way: setOptions(partial) + getOptions(), no updateConfig()/update().
# Only engines the package exports (src/index.ts) — an internal engine (multiselect, grid) is not checked.
ENG_FILES=""
for ENG_NAME in $(grep -ohE "[A-Z][A-Za-z]*Engine\b" "$SRC/index.ts" 2>/dev/null | sort -u); do
  ENG_FILES+="$(src_grep "^export class $ENG_NAME\b" | cut -d: -f1 | sort -u)"$'\n'
done
ENG_FILES=$(printf '%s' "$ENG_FILES" | sed '/^$/d' | sort -u)
if [[ -n "$ENG_FILES" ]]; then
  ENG_BAD=""
  for f in $ENG_FILES; do
    grep -qE "^\s+setOptions\s*\(" "$f" || ENG_BAD+="$f: no setOptions(partial)"$'
'
    grep -qE "^\s+getOptions\s*\(" "$f" || ENG_BAD+="$f: no getOptions()"$'
'
    OLD=$(grep -nE "^\s+(public\s+)?(updateConfig|update)\s*\(" "$f")
    [[ -n "$OLD" ]] && ENG_BAD+="$f: $OLD (use setOptions)"$'
'
  done
  if [[ -n "$ENG_BAD" ]]; then
    record_fail "C-CA-39" "public engine settings API:"$'
'"$ENG_BAD"
  else
    record_pass "C-CA-39 engine setOptions/getOptions"
  fi
fi

# --- C-CA-40 -------------------------------------------------------------------
# A component that renders icons (core renderIcon) repaints them when the page hook changes: iconsChanged().
if [[ -n "$(src_grep "extends BlissElement")" ]]; then
  ICON_CALLS=$(src_grep "renderIcon\(" | grep -vE '^[^:]+:[0-9]+:\s*(//|\*|/\*)' | grep -vE "function\s+renderIcon")
  if [[ -n "$ICON_CALLS" ]]; then
    if [[ -z "$(src_grep "^\s+(protected\s+)?(override\s+)?iconsChanged\s*\(")" ]]; then
      record_fail "C-CA-40" "renderIcon() used but no iconsChanged() override (repaint when window.components.renderIconCallback changes)"
    else
      record_pass "C-CA-40 iconsChanged() repaints icons"
    fi
  fi
fi

# --- C-CA-42 -------------------------------------------------------------------
# A component that renders icons (core renderIcon) has an `icons` input row (icons work like labels; SPEC §12.33).
if [[ -n "$(src_grep "extends BlissElement")" ]]; then
  ICON_CALLS42=$(src_grep "renderIcon\(" | grep -vE '^[^:]+:[0-9]+:\s*(//|\*|/\*)' | grep -vE "function\s+renderIcon")
  if [[ -n "$ICON_CALLS42" ]]; then
    if [[ -z "$(src_grep "configKey:\s*['\"]icons['\"]" | grep -vE '^[^:]+:[0-9]+:\s*(//|\*|/\*)')" ]]; then
      record_fail "C-CA-42" "renderIcon() used but no \`icons\` input row (configKey: 'icons', toObject({ validate: isIconMap }), on: 'update')"
    else
      record_pass "C-CA-42 icons input row"
    fi
  fi
fi

# --- C-CA-41 -------------------------------------------------------------------
# A form-associated component has isRequired (core refreshRequired) and never calls internals.setValidity directly.
if [[ -n "$(src_grep "static formAssociated = true")" ]]; then
  SV_HITS=$(src_grep "internals[^.]*\.setValidity\(" | grep -vE '^[^:]+:[0-9]+:\s*(//|\*|/\*)')
  if [[ -z "$(src_grep "configKey: 'isRequired'")" ]]; then
    record_fail "C-CA-41" "form-associated but no isRequired input row (attribute required; core refreshRequired / isValueEmpty)"
  elif [[ -z "$(src_grep "^\s+(protected\s+)?(override\s+)?isValueEmpty\s*\(")" ]]; then
    record_fail "C-CA-41" "isRequired declared but no isValueEmpty() override"
  elif [[ -n "$SV_HITS" ]]; then
    record_fail "C-CA-41" "direct internals.setValidity() (use setValidityFlag / setFormatError):"$'
'"$SV_HITS"
  else
    record_pass "C-CA-41 isRequired + validity through core"
  fi
fi

# --- C-CA-25 -------------------------------------------------------------------
# Own aria-activedescendant writes (core /a11y createActiveDescendant owns it).
AD_HITS=$(src_grep "setAttribute\(\s*['\"]aria-activedescendant['\"]" | grep -vE '^[^:]+:[0-9]+:\s*(//|\*|/\*)')
if [[ -n "$AD_HITS" ]]; then
  record_fail "C-CA-25" "own aria-activedescendant writes (use core /a11y createActiveDescendant):"$'
'"$AD_HITS"
else
  record_pass "C-CA-25 active descendant via core /a11y (or none)"
fi

# --- C-CA-28 -------------------------------------------------------------------
# Own page-wide drag trackers (core observePageDrag).
PD_HITS=$(src_grep "(window|document)\.addEventListener\(\s*['\"]drag(enter|over)['\"]" | grep -vE '^[^:]+:[0-9]+:\s*(//|\*|/\*)')
if [[ -n "$PD_HITS" ]]; then
  record_fail "C-CA-28" "own page-wide drag tracker (use core observePageDrag / setDropActiveState):"$'
'"$PD_HITS"
else
  record_pass "C-CA-28 page drag via core observePageDrag (or none)"
fi

# --- C-CA-32 -------------------------------------------------------------------
# Own clipboard code (core copyText / readPasteText).
CB_HITS=$(src_grep "navigator\.clipboard|execCommand\(\s*['\"]copy|clipboardData\??\.getData" | grep -vE '^[^:]+:[0-9]+:\s*(//|\*|/\*)')
if [[ -n "$CB_HITS" ]]; then
  record_fail "C-CA-32" "own clipboard code (use core copyText / readPasteText):"$'
'"$CB_HITS"
else
  record_pass "C-CA-32 clipboard via core copyText / readPasteText (or none)"
fi

# --- Summary -------------------------------------------------------------------
echo
echo "${C_INFO}== Summary ==${C_RESET}"
echo "  ${C_PASS}Pass${C_RESET}:    $PASS"
echo "  ${C_FAIL}Fail${C_RESET}:    $FAIL"
echo "  ${C_SKIP}Skip${C_RESET}:    $SKIP"
echo
echo "  Semi / manual checks NOT run by this script:"
echo "    [semi]   C-CA-3  (no 'invalid input table' warning on a running page)"
echo "    [semi]   C-CA-6  (beforeScrollCallback when the component scrolls on its own)"
echo "    [semi]   C-CA-7  (before*Callbacks go through runBeforeCallback*)"
echo "    [semi]   C-CA-9  (loaders via renderLoader)"
echo "    [semi]   C-CA-10 (search via /search)"
echo "    [manual] C-CA-12 (parity copies recorded in docs/parity.md)"
echo "    [semi]   C-CA-19 (own Tab traps — modals via startModalSession)"
echo "    [semi]   C-CA-21 (async loading via createAsyncRunner)"
echo "    [semi]   C-CA-22 (announcements via announce)"
echo "    [semi]   C-CA-23 (a modal opened on a press passes isOpenedByPointer)"
echo "    [semi]   C-CA-24 (labels via createLabels, localeChanged re-renders)"
echo "    [semi]   C-CA-25 (arrow-key navigation via createActiveDescendant / createRovingFocus)"
echo "    [semi]   C-CA-26 (virtual lists via createVirtualWindow)"
echo "    [semi]   C-CA-27 (selection via createSelection)"
echo "    [semi]   C-CA-28 (touch drags via createPointerDrag)"
echo "    [semi]   C-CA-29 (portaled layers via createLayer, drawers via .km-drawer)"
echo "    [semi]   C-CA-30 (typed text via observeTextInput, Enter handlers check isImeEnter)"
echo "    [semi]   C-CA-31 (scrolling components call keepScrollAcrossMove)"
echo "    [semi]   C-CA-33 (icon strings via renderIcon)"
echo "    [semi]   C-CA-34 (createController returns createControllerFacade)"
echo "    [semi]   C-CA-35 (render*Callback results via renderSlot)"
echo "  Run the .checks.md prose for those."

[[ "$FAIL" -gt 0 ]] && exit 1
exit 0
