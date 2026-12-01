# Core Adoption — Post-Implementation Checks

Run every check below **after** you finish the component's behaviour, and **before** declaring it
done. Mark each as ✅ pass or ❌ fail in the PR description.

Read [core-adoption.md](./core-adoption.md) for the rationale behind each check.

Each check is tagged **`[auto]`**, **`[semi]`**, or **`[manual]`** — see
[css-structure.checks.md](./css-structure.checks.md) for the tiers. The `[auto]` checks are in
[core-adoption.checks.sh](./core-adoption.checks.sh).

**Applicability:** web components (D-CA-1 = A). For a Svelte component only C-CA-12 (parity)
applies.

Paths assume the source lives in `src/` and the e2e specs in `e2e/`.

---

## C-CA-1 — The element extends `BlissElement`, no own attribute plumbing

**Tier:** `[auto]`

**How to verify:**
```bash
grep -rnE "extends BlissElement" src/
grep -rnE "static (get )?observedAttributes|attributeChangedCallback\s*\(" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** at least one `extends BlissElement`; no own `observedAttributes` /
`attributeChangedCallback`.

**Failure mode:** a second attribute pipeline that skips core's parse / validate / reactivity.

---

## C-CA-2 — Every `toBool` names its mode; `'presence'` only for `disabled` / `readonly` / `required`

**Tier:** `[auto]`

**How to verify:**
```bash
grep -rnE "toBool\(\s*\)" src/ --include=*.ts | grep -v "\.test\."
grep -rnE "toBool\('presence'\)" src/ --include=*.ts | grep -vE "attribute: '(disabled|readonly|required)'"
```

**Pass:** both empty.

**Failure mode:** `x="false"` turns a flag on (presence mode), surprising every framework that
renders `x={false}` as `x="false"`.

---

## C-CA-3 — No dead `default` (core's table check is silent)

**Tier:** `[semi]` — needs the page running

**How to verify:** open any example page with the component, console filter `invalid input table`.

**Pass:** no `invalid input table` warning (in particular none ending `the default never
applies`).

**Failure mode:** a documented default the element never takes.

---

## C-CA-4 — No `scrollIntoView()` on inner elements

**Tier:** `[auto]`

**How to verify:**
```bash
grep -rnE "\.scrollIntoView\(" src/ --include=*.ts | grep -v "\.test\." | grep -v "core-adoption: allow"
```

**Pass:** empty. (A justified exception carries a `// core-adoption: allow — <reason>` comment on
the same line.)

**Failure mode:** a keyboard move or a search jump scrolls the whole page.

---

## C-CA-5 — No private scroll-container / floating-ui copies

**Tier:** `[auto]`

**How to verify:**
```bash
grep -rnE "findScrollableAncestor|_?findScrollContainer\s*\(|_?scrollIntoContainer\s*\(" src/ --include=*.ts \
  | grep -v "from '@keenmate/web-components-core'" | grep -vE "^\S+:\s*(import|//|\*)" | grep -E "(function|private|#)\s*_?\w*[Ss]croll"
grep -rnE "from '@floating-ui/dom'" src/ --include=*.ts
```

**Pass:** both empty (core's `findScrollContainer` / `scrollIntoContainer` imported, not
re-declared; no direct floating-ui import).

**Failure mode:** a private copy drifts from core (scroll-padding, RTL, shadow walk).

---

## C-CA-6 — `beforeScrollCallback` when the component scrolls on its own

**Tier:** `[semi]`

**What:** if D-CA-5 = A or B, the input exists, its ctx carries the item, `source`, `container`
and the options, it runs through `runBeforeCallbackSync`, `false` skips the scroll, and it is
documented (`docs/usage.md`) and demoed (an example card) and covered by an e2e spec.

**How to verify:**
```bash
grep -rnE "beforeScrollCallback" src/ docs/ examples-*.html e2e/
grep -rnE "scrollIntoContainer\(" src/
```

**Pass:** D-CA-5 = C, or all of the above present.

---

## C-CA-7 — Before-callbacks go through core's runner

**Tier:** `[semi]`

**How to verify:**
```bash
grep -rnE "before\w+Callback" src/ --include=*.ts | grep -v "\.test\." | grep -vE "runBeforeCallback|configKey|type |interface |\*|//"
```

**Pass:** every invocation site uses `runBeforeCallback` / `…Eager` / `…Sync`; the remaining
hits are declarations, not calls.

---

## C-CA-8 — No `console.*` in component source

**Tier:** `[auto]`

**How to verify:**
```bash
grep -rnE "\bconsole\.(log|info|warn|error|debug)\(" src/ --include=*.ts | grep -v "\.test\." | grep -v "core-adoption: allow"
```

**Pass:** empty — logging goes through the instance loggers.

---

## C-CA-9 — Loaders go through `renderLoader`

**Tier:** `[semi]`

**How to verify:** `grep -rn "renderLoader\|renderLoadingCallback" src/` — every async state from
D-CA-8 calls it; no hand-drawn spinner element.

---

## C-CA-10 — Search uses `/search`

**Tier:** `[semi]` (D-CA-9 = A only)

**How to verify:**
```bash
grep -rnE "from '@keenmate/web-components-core/search'" src/
grep -rnE "toLowerCase\(\)[^;]*\.(includes|indexOf|startsWith)\(" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** the import exists; no private case-folding match on user search text.

---

## C-CA-11 — e2e specs target `test/` fixtures, not example pages

**Tier:** `[auto]`

**How to verify:**
```bash
grep -rnE "goto\([^)]*examples-" e2e/ | grep -v "examples.spec.ts"
ls test/*.html
```

**Pass:** no spec except the smoke spec opens an `examples-*.html`; fixture pages exist.

---

## C-CA-12 — Parity copies recorded *(Svelte, and any component with a copy)*

**Tier:** `[manual]`

**What:** every non-core copy of a core algorithm (scroll container, search normalization, …) has
a `docs/parity.md` row naming the core function and the differences (should be none).

---

## C-CA-13 — `disabled` reflects on a form-associated component

**Tier:** `[auto]` (D-CA-4 = A only)

**How to verify:**
```bash
grep -rnE "attribute: 'disabled'" src/ --include=*.ts | grep -v "shouldReflect: true"
```

**Pass:** empty (core also warns at runtime).

---

## C-CA-14 — Core hooks stay `protected`

**Tier:** `[auto]`

**What:** in a class that extends `BlissElement`, no override of a core hook is public. The public
way to write many inputs at once is core's `el.setProperties(props)` / `el.batch()`. A public
`update(props)` (web-treeview until 2026-11) skipped the input pipeline: no parse, no validation,
no `input-rejected`, `this.config` never written, so the next flush put the old values back.

**How to verify:**
```bash
grep -rlE "extends BlissElement" src/ --include=*.ts   | xargs grep -nE "^\s*(public\s+)?(override\s+)?(async\s+)?(reinit|update|connect|disconnect|removedCallback|destroyCallback|environmentChanged|viewportChanged|sizeChanged|directionChanged|themeChanged|disabledChanged|setFormatError|getEngineConfig|createController|eventContext)\s*\("   | grep -vE "protected|private"
```

**Pass:** empty.

---

## C-CA-15 — Custom CSS through `createCustomStyles()`, the canonical way

**Tier:** `[auto]`

**What:** every BlissElement component offers custom CSS the same way (core `docs/usage.md` →
"Style injection"): the input rows `customStyles` (`custom-styles`, `toText({ isNullable: true })`)
and `getCustomStylesCallback` (`toFunction()`), both `on: 'update'`; one `createCustomStyles()`
handle (`cssClass: '<prefix>-custom-styles'`, no `position` option) refreshed per build and on
those two keys, destroyed in `destroyCallback()`. No private custom-CSS code (`createStyleElement`,
own `<style>` / `<link>` injection). This also makes the page layer
`window.components[tag].customStyles` work — core warns when a page sets it for a component that
doesn't apply it.

**How to verify:**
```bash
grep -rn "configKey: 'customStyles'\|configKey: 'getCustomStylesCallback'\|createCustomStyles" src/ --include=*.ts
grep -rnE "createStyleElement\(|data-[a-z]+-injected" src/ --include=*.ts
grep -rnE -A8 "createCustomStyles(<.*>)?\(" src/ --include=*.ts | grep "position:"
```

**Pass:** both rows and the call exist; the last two greps are empty.

---

## C-CA-16 — Input properties typed on the element class

**Tier:** `[auto]`

**What:** core installs every input row's property on the instance at runtime, invisible to
TypeScript. Each exported `BlissElement` class gets the one-line declaration merge from core
`docs/usage.md` ("Typing the properties"): `export interface <Class><T> extends <ElementConfig><T> {}`,
where the config type lists exactly the input rows.

**How to verify:**
```bash
grep -rnE "export (abstract )?class [A-Za-z0-9_]+.* extends BlissElement" src/ --include=*.ts
grep -rnE "export interface <Class>(<[^{]*>)? extends [^{]*Config" src/ --include=*.ts
```

**Pass:** every exported BlissElement class has its merge.

---

## C-CA-18 — Disappear animations through `animateOut()`

**Tier:** `[auto]`

**How to verify:**
```bash
grep -rnE 'addEventListener\(\s*.(animationend|transitionend)|on(animation|transition)end\b' src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** no hits — a closing animation is waited for by core `animateOut()` (which also handles a
`0s` duration, a missing `animationend` and cancelling), not by the component.

## C-CA-19 — Modals through `startModalSession()` / `/dialog`, no browser popups

**Tier:** `[auto]` (the browser popups) + `[semi]` (an own Tab trap)

**How to verify:**
```bash
# browser popups (call sites, not a mention in a comment)
grep -rnE '(window\.|[^.a-zA-Z_])(prompt|confirm|alert)\(' src/ --include=*.ts | grep -v "\.test\." | grep -vE '^\S+:\s*(//|\*)'
# own focus traps: a Tab handler that moves focus by hand in a modal
grep -rnE "key === 'Tab'" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** no browser popups; every Tab hit is not a modal trap (a grid's cell navigation, an input's
autocomplete) or the modal runs through core `startModalSession()`. A question to the user is core
`confirmDialog` / `promptDialog` / `openDialog` (`/dialog`), labelled from the component's `labels`.

**Failure mode:** an unstyled, English-only browser popup that blocks the page's JS (web-editor's code
language / image URL prompts); a modal Tab can leave, with the page behind still clickable and read out.

## C-CA-20 — Form inputs through `createFormInputs()`

**Tier:** `[auto]`

**How to verify:**
```bash
grep -rnE "\.type\s*=\s*['\"]hidden['\"]|setAttribute\(\s*['\"]type['\"],\s*['\"]hidden['\"]" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** no hits — a hidden input that never submits (in the shadow root, e.g. an engine's value carrier)
carries `// not a form input` on the same line and is skipped. The hidden inputs a component submits through are written by core
`createFormInputs(host).write(name, value, { isDisabled })` (string = one `name`, array = one `name[]` per item,
no `id`), the value formatted by `formatFormValue()` or the component's own domain serializer.

**Failure mode:** each copy drifts — one sets `id = name` (duplicate ids), one forgets `disabled`, one rebuilds
every input on each change.

## C-CA-21 — Async loading through `createAsyncRunner()`

**Tier:** `[semi]`

**How to verify:**
```bash
grep -rnE "new AbortController\(" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** every hit is not a "latest request wins" loader (e.g. one listener-group `AbortController`), or it
is gone because the loading runs through core `createAsyncRunner` (`run(task(signal), onResult)`, `cancel()`).

**Failure mode:** a slow earlier answer overwrites a newer one, the loader sticks after an abort, an
`AbortError` is reported as a failure.

## C-CA-22 — Announcements through `announce()`

**Tier:** `[semi]`

**How to verify:**
```bash
grep -rnE "aria-live|role=['\"]?(status|alert)" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** no own hidden live region — what a screen reader should hear goes through core `announce(text, {
politeness })`; a hit is a VISIBLE toast / message (allowed, but its text is also announced). Check that a
message shown without moving focus (validation, result count) is announced at all.

**Failure mode:** a message only sighted users get (web-daterangepicker's message area had no ARIA); two live
regions read the same thing twice.

## C-CA-23 — A modal opened on a press guards the ghost click

**Tier:** `[semi]`

**How to verify:**
```bash
grep -rnE "addEventListener\(\s*.(pointerdown|mousedown|touchstart)" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** every handler that OPENS a modal / sheet passes `startModalSession({ isOpenedByPointer: true })` (or
calls `guardGhostClick`); handlers that only prevent focus / start a drag are fine.

**Failure mode:** on a phone the opening tap's own click lands on the new sheet — picks the option under the
finger or hits the backdrop and closes it at once.

## C-CA-24 — Labels and locale through core `/locale`

**Tier:** `[auto]` + `[semi]`

**How to verify:**
```bash
# [auto] the browser language read directly
grep -rnE "navigator\.languages?" src/ --include=*.ts | grep -v "\.test\."
# [semi] own {name} label formatters / label resolution
grep -rnF '\{(\w+)\}' src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** no `navigator.language` (the locale is core `resolveLocale` / `resolveLocaleSettings`: instance → page-wide
`window.components.locale` → browser); every UI string goes through core `createLabels` (`.text` / `.html`), so
the page-wide labels, `translateCallback` and `security.shouldEscapeLabels` apply; the component overrides
`localeChanged()` and re-renders its texts.

**Failure mode:** `window.components.locale` translates three components and not the fourth; a page-wide
`translateCallback` (i18next) is ignored; a page-wide locale change needs a reload.

## C-CA-36 — Label keys are flat `<elementType>.<name>`

**Tier:** `[auto]`

**How to verify:** `core-adoption.checks.sh` reads every `DEFAULT_LABELS` object literal: each top-level key
must be `<elementType>.<name>` with `elementType` one of `buttons`, `tooltips`, `ariaLabels`, `placeholders`,
`headers`, `labels`, `messages`, `errors`, `menuItems`, `columnHeaders` (no nested group objects); every
`createLabels(` call passes `tag:` (the component's own name — the key prefix); no `formatLabelCallback`.

**Pass:** the component's texts sit in the app's flat translation JSON as `<component>.<elementType>.<name>`;
a caption, its tooltip and its screen-reader name are separate keys sharing `<name>`; `[semi]` no `ariaLabels.x`
key for an element its visible text already names (a text button, an input with a visible caption →
`aria-labelledby`).

**Failure mode:** the app can't load its dictionary as is (a nested group, a `*Title` key that is sometimes a
heading and sometimes a tooltip); one string feeds both `aria-label` and `title`, so neither can change alone;
a custom tag (`my-select`) misses every page-wide translation.

## C-CA-25 — Keyboard navigation through core `/a11y`

**Tier:** `[auto]` + `[semi]`

**How to verify:**
```bash
# [auto] own aria-activedescendant writes
grep -rnE "setAttribute\(\s*['\"]aria-activedescendant['\"]" src/ --include=*.ts | grep -v "\.test\."
# [semi] own arrow-key navigation over items
grep -rnE "'Arrow(Up|Down|Left|Right)'" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** no own `aria-activedescendant` writes (core `createActiveDescendant` owns it); every arrow-key hit is a
component-specific key (tree expand / collapse, a month jump, a caret move, a slider) on top of core
`createActiveDescendant` / `createRovingFocus`, not its own "index ± 1 + focus / highlight" loop.

**Failure mode:** a screen reader hears nothing while the highlight moves (no `aria-activedescendant`); a
toolbar is ten tab stops; Left / Right go the wrong way in RTL; every list wraps, skips disabled items and
handles Home / End differently.

## C-CA-26 — Virtual lists through `createVirtualWindow()`

**Tier:** `[semi]`

**How to verify:**
```bash
grep -rnE "scrollTop\s*/\s*[A-Za-z_.]*([Hh]eight)|Math\.floor\([^)]*scrollTop" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** no own "first visible = scrollTop / rowHeight" range math — the list runs on core
`createVirtualWindow` (`render({ start, end, window })`, `refresh()`, `scrollToIndex`, `indexAt`).

**Failure mode:** three lists, three bugs — a hidden dropdown renders zero rows, a resize leaves a gap, an index
jump hides the row under a sticky header.

## C-CA-27 — Selection through `createSelection()`

**Tier:** `[semi]`

**How to verify:**
```bash
grep -rnE "\.shiftKey" src/ --include=*.ts | grep -v "\.test\."
grep -rniE "anchor(Key|Index|Id|Row)\b" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** every `shiftKey` hit that selects is a `createSelection` call (`click(key, event)`, `extendTo`); no own
selection anchor field.

**Failure mode:** Shift + click selects hidden (filtered / collapsed) rows in one component and not in the other;
Ctrl + Shift replaces instead of adding; Cmd does nothing on a Mac.

## C-CA-28 — Drag through `createPointerDrag()` / `observePageDrag()`

**Tier:** `[auto]` + `[semi]`

**How to verify:**
```bash
# [auto] own page-wide drag trackers
grep -rnE "(window|document)\.addEventListener\(\s*['\"]drag(enter|over)['\"]" src/ --include=*.ts | grep -v "\.test\."
# [semi] own touch drags
grep -rnE "addEventListener\(\s*['\"]touch(start|move)['\"]" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** no own window / document `dragenter` / `dragover` tracker (core `observePageDrag`); every `touchstart` /
`touchmove` hit is not a drag (a drag is core `createPointerDrag`).

**Failure mode:** rows can't be reordered on a phone; a drop zone stays highlighted after Escape on an external
file drag; the page scrolls under the finger while dragging.

## C-CA-29 — Layers through `createLayer()`, drawers through the `.km-drawer` preset

**Tier:** `[semi]`

**How to verify:**
```bash
grep -rnE "document\.body\.(append|appendChild|insertBefore)\(" src/ --include=*.ts | grep -v "\.test\."
grep -rnE "style\.setProperty\(\s*['\"]--" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** every `document.body` append is a core helper's (none in the component); every inline `--var` write is
a live value (a measured width), not a copy of the component's theme variables onto a portaled element.

**Failure mode:** an overlay on `<body>` renders under an open modal `<dialog>`, loses the dark theme, or misses a
variable the page changed after it was copied.

## C-CA-30 — Typed text through `observeTextInput()`, IME Enter ignored

**Tier:** `[semi]`

**How to verify:**
```bash
grep -rnE "addEventListener\(\s*['\"]input['\"]" src/ --include=*.ts | grep -v "\.test\."
grep -rnE "key\s*===\s*['\"]Enter['\"]" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** every `input` listener on a text field the user types into is core `observeTextInput` (a checkbox / range
`input` is fine); every Enter handler on a text field checks `isImeEnter(e)` first.

**Failure mode:** a Japanese user's search runs for "k", "か", "漢" before the word is done; the Enter that
confirms a kanji picks the highlighted option or submits the form.

## C-CA-31 — Scroll positions kept across a DOM move

**Tier:** `[semi]`

**How to verify:**
```bash
grep -rnE "overflow(-y|-x)?:\s*(auto|scroll)" src/ --include=*.ts --include=*.css -l
grep -rn "keepScrollAcrossMove" src/ --include=*.ts
```

**Pass:** a component with a scroll container of its own (list, tree body, grid body, editor pane) calls
`keepScrollAcrossMove(this, () => [scrollers])`.

**Failure mode:** a framework re-keys a list of panels and every grid / tree jumps back to the first row.

## C-CA-32 — Clipboard through `copyText()` / `readPasteText()`

**Tier:** `[auto]`

**How to verify:**
```bash
grep -rnE "navigator\.clipboard|execCommand\(\s*['\"]copy|clipboardData\??\.getData" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** no hits — copying is core `copyText`, reading a paste is core `readPasteText`.

**Failure mode:** "Copy" silently does nothing on an intranet served over plain `http://`; a block pasted from
Excel on Windows splits into rows with a trailing `\r` in every last cell.

## C-CA-33 — Icon strings through `renderIcon()`

**Tier:** `[semi]`

**How to verify:**
```bash
grep -rnE "\.icon\b[^;]*(innerHTML|startsWith\(\s*['\"]<)" src/ --include=*.ts | grep -v "\.test\."
grep -rnE "function\s+renderIcon|const\s+renderIcon" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** an icon string becomes markup only through core `renderIcon(icon, { prefix, host: this })`; the
component has a `renderIconCallback` input row with core's `(name, ctx) → markup | null` shape (no own icon-render
callback of another shape).

**Failure mode:** `icon: 'gear'` is a masked glyph in the palette, the word "gear" in the menu and a broken
class in the grid.

## C-CA-34 — The controller through `createControllerFacade()`

**Tier:** `[semi]`

**How to verify:**
```bash
grep -rn "createController()" -A6 src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** every `createController()` returns `createControllerFacade(...)`.

**Failure mode:** one controller leaks the engine (`controller.engine.rows`), one throws before the first build,
one is mutable and a consumer overwrote a method.

## C-CA-35 — Render-callback results through `renderSlot()`

**Tier:** `[semi]`

**How to verify:**
```bash
grep -rnE "render[A-Za-z]*Callback" src/ --include=*.ts | grep -vE "configKey|description|\.test\.|^\s*\*"
```

**Pass:** every call site of a content-returning `render*Callback` passes the result (or the thunk) to core
`renderSlot` (or `renderSlotHtml` where the row is an HTML string); its input-row description lists string / node / `null` / `false`.

**Failure mode:** `null` blanks a cell in one component and restores the default in another; a custom editor
loses focus on every repaint; returning an element appends a second copy.

## C-CA-37 — A public engine is a seam for your own UI

**Tier:** `[semi]`

**How to verify:**
```bash
grep -nE "^export \{[^}]*Engine|^export class [A-Za-z]*Engine|WebTreeView" src/index.ts
grep -rn "Build your own UI" README.md docs/ 2>/dev/null
```

**Pass:** either no engine class is exported, or the exported one is `<Component>Engine`, the docs have a "Build
your own UI" section, and every per-element hook / setting row (`translateCallback`, `labels`, `locale`,
`renderIconCallback` if it draws icons, `renderLoadingCallback` if it draws a loader) is also an engine option, with the same default as the input row. The defaults come from core `getInputDefaults(INPUTS, keys)`
(`grep -n "getInputDefaults\|NO_ATTRIBUTES\|resolveFromAttribute" src/` — a stub reader / `resolveFromAttribute` call fails).

**Failure mode:** an app builds on an engine that only redraws the element's UI and breaks on every internal
change; one engine takes `translateCallback`, the next silently ignores it.

## C-CA-38 — Every component has a `locale` input

**Tier:** `[auto]`

**How to verify:**
```bash
grep -rn "configKey: 'locale'" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** the input table has a `locale` row (`attribute: 'locale'`, `toText({ isNullable: true })`, unset = page
locale → browser; `'auto'` is accepted as unset by core `resolveLocale`), passed to `createLabels` (`getLocale`) and
to every number / date formatting; a public engine takes `locale` too.

**Failure mode:** `locale="de"` formats one component's numbers in German and is an unknown attribute on the next;
one component defaults to `'auto'`, another to `null`.

## C-CA-39 — A public engine takes settings one way

**Tier:** `[auto]`

**How to verify:**
```bash
grep -rlE "^export class [A-Za-z]*Engine\b" src/ --include=*.ts | grep -v "\.test\."
grep -nE "^\s+(setOptions|getOptions|updateConfig|update)\s*\(" <that file>
```

**Pass:** no exported `<Component>Engine`, or the engine class has `setOptions(partial)` and `getOptions()` and no
`updateConfig()` / `update()` method; constructor `(target, options)` with defaults from the one engine-defaults
object; settings are options, not writable properties or per-setting host functions; the settings type is
`<Component>EngineOptions` (`grep -nE "(setOptions|getOptions)\(" <file>` shows it).

**Failure mode:** an app that builds its own UI learns four APIs — `updateConfig()` on dropzone, `update()` on
treeview (the core hook's name), property writes on editor, host functions on commandpalette.

## C-CA-40 — A component that renders icons implements `iconsChanged()`

**Tier:** `[auto]`

**How to verify:**
```bash
grep -rln "renderIcon(" src/ --include=*.ts | grep -v "\.test\."
grep -rnE "^\s+(protected\s+)?(override\s+)?iconsChanged\s*\(" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** no `renderIcon(` call in `src/`, or the element overrides core's opt-in `iconsChanged()` (protected) and
re-renders its icons there through `renderIcon()` — keeping selection / scroll / open state (core `docs/usage.md` →
"Icons", SPEC §12.33).

**Failure mode:** the app assigns `window.components.renderIconCallback` after the components loaded (load order
can't be ensured) — every icon already on screen stays the icon-font / text fallback until something else repaints.

## C-CA-42 — A component that renders icons has an `icons` row and names its own icons

**Tier:** `[semi]`

**How to verify:**
```bash
grep -rln "renderIcon(" src/ --include=*.ts | grep -v "\.test\."
grep -rnE "configKey:\s*['\"]icons['\"]" src/ --include=*.ts | grep -v "\.test\."
grep -rnE "(ICONS?|_ICON)\b[^=]*=\s*\{" src/ --include=*.ts | grep -v "\.test\."   # own icon tables: rendered via defaults?
```

**Pass:** no `renderIcon(` call in `src/`, or an `icons` input row (`toObject({ validate: isIconMap })`, attribute `icons`,
`on: 'update'`) whose description lists the component's icon names. The component's own icons (an `ICONS` / `*_ICONS`
table of markup) reach the page only through `renderIcon(name, { …, defaults: TABLE })` under a name (a built-in name is fine) —
never `innerHTML = TABLE.x`. `iconsChanged()` repaints (C-CA-40).

**Failure mode:** an app on Font Awesome can swap every item icon through `renderIconCallback`, but the grid's row
delete button stays the bundled SVG — the only way out is CSS hacks or a fork. Two grids on one page can't differ.

## C-CA-41 — A form-associated component has `isRequired` and sets validity only through core

**Tier:** `[auto]`

**How to verify:**
```bash
grep -rn "static formAssociated = true" src/ --include=*.ts | grep -v "\.test\."
grep -rn "configKey: 'isRequired'" src/ --include=*.ts | grep -v "\.test\."
grep -rnE "^\s+(protected\s+)?(override\s+)?isValueEmpty\s*\(" src/ --include=*.ts | grep -v "\.test\."
grep -rnE "internals[^.]*\.setValidity\(" src/ --include=*.ts | grep -v "\.test\."
```

**Pass:** a form-associated element declares the `isRequired` row (attribute `required`, `toBool('presence')`,
`shouldReflect: true`) and overrides `isValueEmpty()`; it calls `refreshRequired()` where its value changes; no
`internals.setValidity(` call anywhere in `src/` (constraints go through `setValidityFlag()` / `setFormatError()`;
min / max counts → `rangeUnderflow` / `rangeOverflow`). Not form-associated → N/A.

**Failure mode:** a form field that can't be made required (apps bolt on their own submit checks); a direct
`internals.setValidity({ valueMissing })` wipes the `customError` core set for an unformattable value (or core's next
flag write wipes it) — the form submits an invalid value.
