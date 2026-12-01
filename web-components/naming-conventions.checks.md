# Naming Conventions — Post-Implementation Checks

Run every check below **after** finishing or refactoring a component's
public API surface and internal identifiers, and **before** declaring
the work done.

Each check: what to look for, how to verify, what failure looks like.
Failing any check means the work is not complete. Mark each as ✅
pass, ❌ fail, ⚠️ exception (with reason), or N/A in the PR description.

Read [naming-conventions.md](./naming-conventions.md) for rationale
and [naming-conventions.decisions.md](./naming-conventions.decisions.md)
for the matching decision tags.

Each check is tagged **`[auto]`**, **`[semi]`**, or **`[manual]`** — see
[css-structure.checks.md](./css-structure.checks.md) for the meaning of
each tier.

**Libraries.** A package with TypeScript sources but no custom element (a
headless store such as `web-dropzone-core`, a runtime library) is checked as a
**library**: the API checks (C-NC-3, 4, 6, 9, 11, 13) run, the element checks
(C-NC-1, C-NC-2) are N/A, and C-NC-8 runs only if it ships component CSS. A
package with no TypeScript sources at all (a CSS-only token library) has
nothing to check — the script reports that and exits 0.

---

## C-NC-1 — Custom-element tag is hyphenated and prefixed

**Tier:** `[auto]` (N/A for Svelte and for libraries)

**What:** The custom-element tag passed to `customElements.define`
contains a hyphen and starts with the family prefix.

**How to verify:**
```bash
grep -n "customElements.define" packages/<component>/src/**.ts
```

**Pass:** The string argument matches `^[a-z]+(-[a-z]+)+$` and starts
with `web-` (or another agreed family prefix).

**Failure mode:** Single-word tag fails to register (browser rejects).
Wrong prefix means the component doesn't read as part of the family.

**Exception:** N/A for Svelte components.

**Tag:** D-NC-1.

---

## C-NC-2 — CustomEvent names are bare and short

**Tier:** `[auto]` (N/A for Svelte)

**What:** Every dispatched event — `new CustomEvent('name', …)`, core's
`this.emit('name', …)` — uses a
bare, present-tense, lowercase name with no `on*` prefix or `Event`
suffix, and is not a composed native event name.

**How to verify:**
```bash
grep -rEn "(new CustomEvent|\.emit)\(['\"]" packages/<component>/src/
```

**Pass:** Every dispatched event name matches `^[a-z]+(-[a-z]+)*$`.
None starts with `on`. None ends with `Event` or `Evt`. The last
segment doesn't end in `-ed` (past tense: `node-clicked`,
`tree-changed`) unless it's an adjective on the allow-list (`checked`,
`selected`, `expanded`, `collapsed`, `focused`, `disabled`, `enabled`).
None is a composed native (`click`, `dblclick`, `auxclick`,
`contextmenu`, `focus`, `blur`, `focusin`, `focusout`, `keydown`,
`keyup`, `keypress`, `input`, `beforeinput`, `copy`, `cut`, `paste`,
`drop`, `wheel`, `pointer*`, `mouse*`, `touch*`, `drag*`,
`composition*`).

With the CSS prefix argument, none starts with `<prefix>-` (`cp-select`).
Names built at runtime (`dispatch(name)`) aren't visible to the grep —
review those by hand.

**Failure mode:** Non-standard event names; consumers reach for
`addEventListener('onSelect', …)` and silently miss the event. A
composed-native name delivers two different events to one listener.

**Exception:** N/A for Svelte components (they don't dispatch
`CustomEvent`s in the Svelte-prop world).

**Tag:** D-NC-5, D-NC-6.

---

## C-NC-3 — Boolean config fields use `is*` / `should*` prefix

**Tier:** `[auto]`

**What:** Every boolean field on the component's **public `Config` /
Svelte `Props`** interface uses the `is*`, `has*`, `can*`, or `should*`
prefix.

**Exception — data-model interfaces.** Boolean fields on interfaces
that describe **data items** the consumer passes in (e.g.,
`MultiSelectOption`, `LTreeNode`, `GridRow`) follow HTML / DOM
convention and use bare `disabled` / `selected` / `checked` / `hidden`
/ `required` / `readonly` / `visible` / `expanded` etc. The HTML spec
itself doesn't prefix these (`<input disabled>` not `<input
isDisabled>`) and forcing a prefix would diverge from consumer
expectations of the data shape.

The distinction is: a config field controls *the component*; a data-
model field describes *one item*. Config gets the prefix; data-model
fields don't.

**How to verify:**
```bash
# Find all boolean fields on the Config / Props interfaces specifically.
# Restrict the grep to lines following an `interface *Config` or `Props`
# declaration; bare scans of types.ts pick up data-model booleans too.
grep -En "^\s+\w+\??:\s+boolean" packages/<component>/src/types.ts \
                                  packages/<component>/src/lib/**/*.svelte \
                                  packages/<component>/src/lib/**/*.svelte.ts
```

When auditing by eye, ignore matches inside data-model interfaces
(those whose name matches `Option`, `Node`, `Item`, `Row`, `Entry`,
`Record`).

**Pass:** Every boolean Config / Props field starts with `is`, `has`,
`can`, or `should`. Data-model boolean fields are exempt. (Function
fields ending in `Callback` are also exempt — they're functions, not
booleans, even if they return boolean.)

**Failure mode:** Inconsistent boolean naming; consumers can't tell at
a glance whether a Config field is a flag or a value.

**Tag:** D-NC-9, D-NC-10.

---

## C-NC-4 — Events use `on*`, callbacks use `*Callback` (the return-value test)

**Tier:** `[semi]` — the void-returning-`*Callback` half is mechanical (and run by `.checks.sh`); the `on*`-returns-a-value half needs return-type reading

**What:** The suffix matches the **semantics**, not the host framework.
The seam is whether the component uses the return value:

| The function's return value is… | It's a… | Name |
|---------------------------------|---------|------|
| Ignored (fire-and-forget) | **event** | `on*` field (Svelte prop *or* JS config field) and/or bare `CustomEvent` |
| Consumed by the component | **callback** | `before*Callback` / `get*Callback` / plain `*Callback` |

`*Callback` is reserved for functions whose return the component uses, or
that do part of the component's job it relies on (D-NC-26, revised
2026-11-28: `dismissCallback`, `afterExitCallback`). A void-returning
field named `*Callback` that nothing waits on is an event wearing the
wrong suffix — rename to `on*`. An `on*` field that returns a value the component reads is the
inverse error — rename to the matching `*Callback`. A content provider
that writes into the element it's given (`render*Callback`, or a
`*Callback` taking an `HTMLElement`) has its result used too; it isn't
an event (naming-conventions.md → "Filling an element counts as a used
result").

**How to verify:**
```bash
# (a) [auto] Fields named *Callback that return void → should be on* events.
#     before*Callback is exempt — its return (false / modified args) IS consumed.
#     So are render*Callback and *Callback taking an HTMLElement (content providers).
#     .checks.sh reads the FIELD name only and the return type after the parameter
#     list's own `)` — this grep also hits `…Callback` inside a type name and a
#     returned function (`=> () => void`); drop those by hand.
grep -rEn "^\s+[a-z][a-zA-Z0-9]*Callback\??:\s*\(.*\)\s*=>\s*(void|Promise<void>)" \
    packages/<component>/src/types.ts \
    packages/<component>/src/lib/**/*.svelte \
    packages/<component>/src/lib/**/*.svelte.ts \
  | grep -vE "\bbefore[A-Z]"

# (b) [semi] on* fields — confirm each returns void (events don't consume returns)
grep -rEn "^\s+on[A-Z]\w*\??:\s*\(" \
    packages/<component>/src/types.ts \
    packages/<component>/src/lib/**/*.svelte \
    packages/<component>/src/lib/**/*.svelte.ts
```

(a) must return **no matches**, except a job handed to the caller (the
component relies on the work — `dismissCallback`, `afterExitCallback`);
list each such field in `VALIDATION-NOTES.md` under C-NC-4 with the job. For each match in (b), read the return
type: anything other than `void` / `Promise<void>` means the function
consumes its return and is a callback mis-named `on*` — rename it to the
matching `before*Callback` / `get*Callback` / plain `*Callback`.

**Pass:** Query (a) returns nothing but noted handed-over jobs. Every
`on*` field in (b) returns void. The `Callback` suffix appears only on
functions whose return is used or whose work is relied on; events
(return ignored, nothing waits) are `on*` and/or a bare `CustomEvent`.

**Failure mode:** A fire-and-forget event named `*Callback`
(`selectCallback`, `clickCallback`, `placedCallback`) tells readers the
function must do something when nothing depends on it; the inverse — an
`on*` the component relies on (`onDismiss` that has to close the panel)
— hides a required step.

**Tag:** D-NC-5.

---

## C-NC-5 — Interceptor callbacks use `before*Callback`

**Tier:** `[semi]` — identifying cancellation-capable fields requires return-type heuristic; the name-pattern check is mechanical

**What:** Any function field that runs before an action and can cancel
or modify it uses the `before*Callback` shape.

**How to verify:**
```bash
# Find every field whose return type allows cancellation (boolean | object | void)
grep -En "Callback\??:\s+\(.*\)\s*=>\s*(boolean|false|.*\|\s*false)" \
    packages/<component>/src/types.ts \
    packages/<component>/src/lib/**/*.svelte \
    packages/<component>/src/lib/**/*.svelte.ts
```

**Pass:** Every cancellation-capable field starts with `before` and
ends with `Callback`. None named `validate*`, `check*`, `on*`, or just
`<verb>Callback`.

**Failure mode:** Interceptor surface inconsistent across components;
consumer can't find the cancel hook.

**Exception:** N/A if D-NC-8 = B (no interceptors).

**Tag:** D-NC-8.

---

## C-NC-6 — Data extractors use `get*Callback` + `*Member` pair

**Tier:** `[auto]` (grep both, set intersect/diff)

**What:** Every data-extractor field comes in two shapes — a string
`*Member` field for the property-name shortcut and a function
`get*Callback` field for computed values.

**How to verify:**
```bash
# Member fields
grep -En "^\s+\w+Member\??:\s+string" packages/<component>/src/types.ts \
                                       packages/<component>/src/lib/**/*.svelte \
                                       packages/<component>/src/lib/**/*.svelte.ts

# Paired get*Callback fields
grep -En "^\s+get\w+Callback\??:\s+\(" packages/<component>/src/types.ts \
                                        packages/<component>/src/lib/**/*.svelte \
                                        packages/<component>/src/lib/**/*.svelte.ts
```

**Pass:** For every `<thing>Member` field, a matching
`get<Thing>Callback` field exists. Both are optional. The function
field's return type matches what the member-property lookup would
return.

**Failure mode:** Asymmetric surface — consumer can use member
shortcut for some properties but not others, and the rule for which is
which is invisible.

**Exception:** N/A if D-NC-7 = D (no data extraction). Allowed to ship
function-only (D-NC-7 = B) or member-only (D-NC-7 = C) with
justification.

**Tag:** D-NC-7.

---

## C-NC-7 — `ATTRIBUTE_TABLE` single source of truth (web-components only)

**Tier:** `[semi]` — existence of the constant is a grep; "drives observedAttributes / parsing / attributeChangedCallback" requires reading the implementation

**What:** A constant named `ATTRIBUTE_TABLE` (or equivalent) exists in
the Element file, drives `observedAttributes`, drives initial parsing,
and drives `attributeChangedCallback`.

**How to verify:**
```bash
grep -n "ATTRIBUTE_TABLE\|observedAttributes\|attributeChangedCallback" \
    packages/<component>/src/web-component.ts
```

**Pass:** Exactly one `ATTRIBUTE_TABLE` constant exists.
`observedAttributes` is computed from it (e.g.,
`ATTRIBUTE_TABLE.map(spec => spec.attr)`). Initial parsing and
`attributeChangedCallback` iterate the same table.

**Failure mode:** Three independent lists of attribute names; one gets
updated and the others don't.

**Exception:** D-NC-9 = No with explicit justification. N/A for Svelte
components.

**Tag:** D-NC-9.

---

## C-NC-8 — CSS classes use BEM with component prefix

**Tier:** `[auto]` (requires component prefix as input)

**What:** Every CSS class emitted by the component (in stylesheet and
in TS render code) starts with the component's prefix (`<prefix>__`)
and follows BEM (at most two underscore-levels).

**How to verify:**
```bash
# Find every class string in CSS
grep -hEon "\.[a-z][a-z0-9_-]*" packages/<component>/src/css/*.css | sort -u | head -50

# Find every class string in TS (rendered DOM)
grep -hEon "className\s*=\s*['\"][^'\"]+['\"]|class=['\"][^'\"]+['\"]" \
    packages/<component>/src/*.ts | sort -u | head -50
```

Every match (other than CSS pseudo-classes like `:host`, `:focus`,
`:hover`) should start with `<prefix>__`, optionally followed by
`--modifier`.

Exception (2026-11-21): core-shared classes `.km-<name>[__el][--mod]` (core `ICON_CSS` `.km-icon`,
`SHEET_CHROME_CSS` `.km-drawer`) — core adoption requires them, the component doesn't own their names.
C-CSS-7 uses the same regex.

**Pass:** Every class is `<prefix>__element` or
`<prefix>__element--modifier`. No `<prefix>__element__sub-element`.

**Failure mode:** Class collisions with consumer stylesheets; loss of
component identity in DOM inspection.

**Tag:** D-NC-2.

---

## C-NC-9 — Internal methods use `handle*`, stored references use `*Handler`

**Tier:** `[auto]`

**What:** Internal DOM event handler methods on the Logic class are
named `handle*`. Stored references to listener functions (held so
they can be removed or invoked later) are named `*Handler`.

**How to verify:**
```bash
# Methods with the handle prefix
grep -En "private\s+handle\w+\(" packages/<component>/src/<logic-file>.ts

# Stored handler fields
grep -En "private\s+\w+Handler\??:" packages/<component>/src/<logic-file>.ts
```

**Pass:** Every internal DOM handler method starts with `handle`.
Every stored listener field ends with `Handler`. No `*Listener` /
`*Fn` / `*Cb` suffixes.

**Failure mode:** Inconsistent internal vocabulary; harder to navigate
the codebase.

**Tag:** Per `naming-conventions.md` — "internal halves" rule.

---

## C-NC-10 — No `validate*` where `check*` belongs (and vice versa)

**Tier:** `[manual]` (requires reading function bodies to judge gate-input vs read-only-inspection semantics)

**What:** `validate*` is used at the I/O boundary to gate input;
`check*` is used for read-only state inspection. They're not
interchangeable.

**How to verify:**
```bash
grep -En "(validate|check)[A-Z]\w*\s*\(" packages/<component>/src/*.ts
```

For each match, judge:

- `validate*` should throw, return a Result, or return an errors
  array. It's gating input from outside the trust boundary.
- `check*` should return a boolean or detail object, with no
  mutation, no throw.

**Pass:** Every `validate*` call site matches the gate-input
semantics; every `check*` call site matches the read-only inspection
semantics.

**Failure mode:** Consumer reads `validateFoo()` and expects it to
throw on bad input but it just returns false (or vice versa).

**Tag:** General Bliss verb registry (see public manifesto).

---

## C-NC-11 — TS interface suffixes match closed set

**Tier:** `[auto]` (same as C-CST-8 — run once and cite here)

**What:** Every exported TS interface / type uses a suffix from
[D-NC-10 / D-CST-7], and avoids forbidden suffixes.

**Same check as C-CST-8.** Run once and cite here.

**Tag:** D-NC-10, D-CST-7.

---

## C-NC-12 — No magic strings inline

**Tier:** `[semi]` — duplicate detection is mechanical; deciding what counts as a "magic string" worth extracting is judgment

**What:** Repeated string literals (event names, attribute names,
log-category names) are consolidated into top-of-file constants, not
inlined at every call site.

**How to verify:**

Pick suspected magic strings and grep for duplicates:

```bash
# Example: event names
grep -rEn "new CustomEvent\(['\"][a-z-]+['\"]" packages/<component>/src/ | \
    awk -F"'" '{print $2}' | sort | uniq -c | sort -rn

# Example: attribute names
grep -rEn "\.dataset\.[a-zA-Z]+|getAttribute\(['\"]" packages/<component>/src/ | head
```

**Pass:** No string literal that looks like a public identifier
(`'select'`, `'change'`, `'multiple'`, `'show-checkboxes'`) appears
more than twice inline. The third use should pull from a constant.

**Failure mode:** Renaming an event or attribute requires touching
every site; one gets missed.

**Exception:** `'true'` / `'false'` for attribute parsing, single-use
debug strings, and similar tiny literals are fine inline.

**Tag:** General Bliss DRY rule.

---

## C-NC-13 — A message's kind is `variant`, with the contract's role names

**Tier:** `[auto]`

**What:** A component with `showMessage()` declares the message kind as
`variant?: MessageVariant` — `'info' | 'success' | 'warning' | 'danger'`,
the status roles of the `--base-*` contract and pure-admin's toast
variants. Fails on a `type` / `severity` / `level` / `kind` field typed
`Message*`, and on a status union that says `'error'` (it is `'danger'`).
Skipped when the component shows no messages.

**Tag:** D-NC-23.

---

## C-NC-14 — Svelte: lowercase `on*` props are native events only

**Tier:** `[auto]` (Svelte only; N/A for web components)

**What:** In a Svelte component's `Props`, an `on*` prop is lowercase
only when its name (minus `on`) is an event the browser dispatches
(`click`, `input`, `keydown`, `change`, `focus`, `blur`, `drag*`,
`pointer*`, …) and the handler receives that native `Event`. Every
event the component defines is `on` + PascalCase.

**How to verify:**
```bash
grep -rEn "^\s*on[a-z]+\??\s*:\s*\(" packages/<component>/src/lib --include=*.svelte --include=*.svelte.ts
```

**Pass:** every hit's name is a native DOM event name. The script also
skips object-literal values (`onclick: (ctx) => {`).

**Not covered by the script (review by hand):** a native name whose
handler is re-shaped (`onclick?: (ev, previousValue) => void`,
`onchange?: (value: string) => void`) — it should be the native `Event`,
or become a camelCase component event (`onChange({ value })`).

**Failure mode:** Consumers can't tell which handlers get a browser
`Event` and which get a ctx; long component events become unreadable
(`onselectedoptionschange`).

**Tag:** D-NC-29.

---

## Summary checklist

Paste into PR description:

```
Naming conventions
[ ] C-NC-1  [auto]   custom-element tag hyphenated + prefixed     (N/A Svelte)
[ ] C-NC-2  [auto]   CustomEvent names bare and short              (N/A Svelte)
[ ] C-NC-3  [auto]   boolean config fields use is*/should*/has*/can*
[ ] C-NC-4  [semi]   events use on* / callbacks use *Callback (return-value test)
[ ] C-NC-5  [semi]   interceptors use before*Callback
[ ] C-NC-6  [auto]   data extractors use get*Callback + *Member pair
[ ] C-NC-7  [semi]   ATTRIBUTE_TABLE single source of truth        (N/A Svelte)
[ ] C-NC-8  [auto]   CSS classes are <prefix>__element--modifier (BEM)
[ ] C-NC-9  [auto]   internal: handle* methods, *Handler stored refs
[ ] C-NC-10 [manual] validate* vs check* used per their semantics
[ ] C-NC-11 [auto]   TS interface suffixes from closed set
[ ] C-NC-12 [semi]   no magic strings inline
[ ] C-NC-13 [auto]   message kind is variant: info | success | warning | danger
[ ] C-NC-14 [auto]   Svelte: lowercase on* props are native events only  (N/A WC)
[ ] C-NC-15 [auto]   motion is CSS: no animation switches, no literal durations
[ ] C-NC-16 [semi]   internal verbs: no emit/sync/mirror/calculate/project/begin/finish/engage/apply/_on*; notify* reviewed
[ ] C-NC-17 [manual] no bare positional booleans; find* only for walks

Tier totals: 11 auto, 5 semi, 2 manual
```

---

## C-NC-15 — Motion is CSS: no animation switches, no literal durations

**Tier:** `[auto]`

**How to verify:**
```bash
# 1. no on/off property for an animation (core `motion` is the one switch)
grep -rnE "(configKey|attribute): ?'((is|should|has|can|enable|disable)[^']*([Aa]nimat|[Mm]otion|[Tt]ransition)|[^']*([Aa]nimat|[Mm]otion|[Tt]ransition)[^']*[Ee]nabled)[^']*'|(^|\s)(is|should|has|can|enable)[A-Za-z]*(Animation|Animated|Motion|Transitions?)(Enabled|Disabled)?\??\s*:" src/ --include=*.ts --include=*.svelte
# 2. animation / transition times come from tokens, never a literal (var() fallbacks are fine)
grep -rnE "(animation|transition)(-duration)?\s*:" src/ --include=*.css --include=*.svelte | sed -E 's/var\([^()]*(\([^()]*\)[^()]*)*\)//g' | grep -E "[ :,(][0-9]*\.?[0-9]+m?s\b" | grep -vE "[ :,]0m?s\b"
```

Skipped: tests, `dist/`, `src/dev/`, example routes, vendored core. A limit (`rowAnimationLimit`) or a
duration is not a switch.

**Pass:** both empty. Switch one animation off with its `--<prefix>-<what>-animation-duration: 0s`
(core SPEC §12.16); its default is `var(--<prefix>-transition-*)`.

---

## C-NC-16 — Internal verbs come from the registry

**Tier:** `[semi]`

**What:** no function or method — private ones included — is named
`emit*`, `sync*`, `mirror*`, `calculate*`, `project*`, `begin*`,
`finish*`, `engage*`, `apply*` or `_on*` (D-NC-30). `notify*` is listed
for review: it is right only for a visible user message.

**How to verify:** `naming-conventions.checks.sh` runs a perl scanner
over every `.ts` / `.js` / `.svelte` file under `src/` (and
`packages/*/src`). It reads each file whole, so it finds:

- methods: `[private|protected|static|async|…] [#]name<T>(params): Type {`,
  with the signature on one line or split over several;
- functions: `[export] [async] function name`;
- arrow functions bound to a name: `const name = (…) =>`,
  `private name = async (…) =>`.

A call (`syncFoo(x);`, `this.syncFoo()`) reaches `;` before `{` and
isn't a declaration. The same scan with `notify` lists the review
names. Without perl the check is skipped.

Skipped: tests, `dist/`, example routes, vendored core.

**Pass:** no declaration listed; every `notify*` hit shows a message to
the user. A name kept on purpose goes into `VALIDATION-NOTES.md` under
`## C-NC-16 — …`. Mirrored code that keeps a sibling's name (e.g. a kit
copy of a component function) is renamed when the sibling is.

**Tag:** D-NC-30.

---

## C-NC-17 — Parameters and lookups

**Tier:** `[manual]`

**What:** no public or private function takes a bare positional
boolean (`removeBranch(path, true)`) — it takes an options object with
`is*` / `should*` keys; no parameter is accepted and ignored; a keyed
lookup is `get*By*`, and `find*` is only a walk whose result may be
absent (D-NC-30).

**How to verify:** read the public API (`types.ts`, the element, the
controller) and the call sites of boolean literals:
`grep -rnE "\((\w+, )+(true|false)\)" src/` — every hit's parameter
should be an options key instead.

**Tag:** D-NC-30.
