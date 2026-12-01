# Core Adoption — Web Component Guideline

What a Keenmate web component must take from **`@keenmate/web-components-core`** instead of
writing its own. Core exists because five components re-implemented the same plumbing and drifted
apart; every private copy is a future inconsistency. This guideline is the "behaviour" sibling of
the CSS / naming / docs guidelines: it says *which shared machinery a component wires in*, and
which component-level hooks (callbacks, options) it must expose on top.

The source of truth for core's behaviour is core's `docs/SPEC.md` (section numbers below); this
file only says what a component must do with it.

Cross-references:
- [naming-conventions.md](./naming-conventions.md) — names of callbacks / events / booleans
  (`before*Callback`, `is*` / `should*`, the `ctx` rules). This file says *when* a component needs
  them; that one says *how they're named*.
- [component-structure.md](./component-structure.md) — the Element layer is the `BlissElement`
  subclass described here.
- [responsive-overlay.md](./responsive-overlay.md) — the phone presentation of a panel; core's
  `resolvePresentation` / `lockBodyScroll` / `fitToVisibleViewport` implement its mechanics.
- [example-pages.md](./example-pages.md) — example pages; the e2e rule here (fixtures, not
  examples) is about tests.

**Svelte components** don't depend on core (light DOM, no custom element). They keep their own
copies — but each copy must follow core's algorithm exactly, and the pairing is recorded in the
component's `docs/parity.md`. The checks below are web-component only unless marked.

---

## TL;DR

> **Extend `BlissElement` and declare every public input in its one `static inputs` table. Use
> core for everything it already does — before-callbacks, actions, menus, positioning, loaders,
> scrolling, logging, search, forms, responsive rules, theme. Never `scrollIntoView()`, never a
> bare `toBool()`, never `console.*`, never a private floating-ui wrapper. If the component
> scrolls on its own, it offers `beforeScrollCallback`. Tests run on `test/` fixture pages.**

---

## The map: need → core API

| The component needs to… | Use (core) | Component adds | SPEC |
|---|---|---|---|
| Expose attributes / properties / callbacks | `BlissElement` + `static inputs` (`InputDef` rows, `to*` converters) | nothing else — no own `observedAttributes` / `attributeChangedCallback` / parse switch | §4–§6 |
| Rebuild vs patch on a change | `on: 'reinit' \| 'update' \| 'none'` per row; `reinit()` / `update(partial)` hooks | the two hooks | §6, §11.3 |
| Start / stop live resources | `connect()` / `disconnect()`; `destroy()` / `destroyCallback()` | the hooks | §6.5 |
| Hold the first build | `defer` / `release()` / `whenReady()` (built in) | nothing | §6.3 |
| Read back after a write | `whenSettled()` (async), `this.flush()` at the top of imperative methods | `flush()` calls | §12.7 |
| Fire events | `this.emit()` + the event table (`on<Name>` twins) | the event table | §12.5 |
| Let the app veto / adjust an operation | `runBeforeCallback` / `…Eager` / `…Sync` (`false` cancels, a value replaces) | the `before*Callback` input + its `ctx` | §12.12 |
| Buttons, toolbars, `data-action` triggers | `/actions` — `runAction`, `resolveActionItem`, `normalizeActionItems` | the item list input | §12.12 |
| Context / dropdown menus | `/menu` — `openMenu(entries, ctx, opts)` | the entries | §12.13 |
| Tooltips, popovers, anchored panels | `/positioning` — `createTooltip`, `createPopover`, `anchor` (never import `@floating-ui/dom` yourself) | placement options | §12.2 |
| Phone / tablet presentation of a panel | `resolvePresentation`, `lockBodyScroll`, `fitToVisibleViewport` | the `presentation` input | §12.9 |
| Device / viewport / own-size reactions | `getEnvironment`, `observeEnvironment`, `observeViewport`, `observeElementSize`, `environmentChanged()` | the reaction | §12.9 |
| Per-device config | Responsive rules (`responsive`, `responsiveCallback`, page / per-tag maps) — automatic for every input | nothing (don't add own breakpoint inputs) | §6.7 |
| Dark / light | `data-context-theme` on the host (automatic), `theme-source` | CSS on `:host([data-context-theme=…])` | §12.10 |
| Loading states | `renderLoader(host, container, context, { label, prefix })` | `renderLoadingCallback` input + `.<prefix>-loader` CSS | §12.14 |
| **Bring an inner element into view** | **`scrollIntoContainer(el, opts)` / `findScrollContainer(el)`** | **`beforeScrollCallback` when the component scrolls on its own** | §12.15 |
| Search box / filtering / highlight | `/search` — `normalizeSearchText`, `prepareSearchTerm`, `matchesSearchTerm`, `findHighlightRanges` | `search-behavior` / `search-match` inputs | §12.11 |
| Logging | Instance loggers (`createLoggers`, `registerComponent`), core's `coreLog` | categories | §12.1 |
| Form participation | `static formAssociated`, `el.form`, `isEffectivelyDisabled`, `disabledChanged()`, `setFormatError()`, validity | light-DOM hidden inputs for the value | §6.4, §6.6 |
| Shadow-root CSS | `adoptStyles`, `createStyleElement` (for `getCustomStylesCallback`) | the CSS | §12.8 |
| Page-wide registration | `registerComponent()` (`window.components[tag]`) | the call | §12.3 |
| Editor metadata | `/cem` analyzer plugins (`blissAnalyzerConfig`, `withCoreDeclared`) | JSDoc on inputs | §12.6 |

---

## Inputs: one table, explicit converters

- Every public input is one `InputDef` row. A new input type is a new converter, never a branch
  in a switch.
- **`toBool(mode)` always names its mode** (core requires it since 1.0.0-rc16):
  - `'default-false'` — the usual flag; `x="false"` is `false`.
  - `'default-true'` — on unless switched off.
  - `'tristate'` — `null` = not set, the engine decides (null-clear contract).
  - `'presence'` — the native-HTML rule, ANY value is `true` (`x="false"` too). **Only for
    `disabled` / `readonly` / `required`**, the native form attributes read by presence (`required` added 2026-11-22, C-CA-41).
- A row's `default` must agree with what the converter returns for a missing attribute (or the
  converter returns `undefined` / `null`). Core warns `invalid input table: … the default never
  applies` otherwise — a page that logs it is failing C-CA-3.
- `isDisabled` (attribute `disabled`) **reflects** on a form-associated component.

## Scrolling: one container, never the page

`Element.scrollIntoView()` scrolls every scrollable ancestor, the page included — a search jump
or an arrow key makes the whole page jump. Components reveal inner elements (a row, an option, a
day) with core's **`scrollIntoContainer(el, { block, inline, behavior, container?,
shouldRevealContainer? })`**: it scrolls only the nearest real scroll container (across shadow roots and
slots), honours `scroll-padding` / `scroll-margin` (so a sticky header is a CSS matter), and with
no container hands the same request to the page.

- **Keyboard moves:** `block: 'nearest'`, `behavior` from the component's
  `--<prefix>-scroll-behavior` token (instant under reduced motion).
- **Jumps** (search hit, `scrollToX()`, reveal-on-open): `block: 'center'` and
  `shouldRevealContainer: true`, so a component further down the page is brought into view too.
- **Virtual lists** scroll by index themselves; the helper is for real DOM elements.
- **`beforeScrollCallback`** — a component that scrolls *on its own initiative* (keyboard,
  search, paste, reveal-on-open, `scrollTo*()` methods) exposes it:
  `beforeScrollCallback(ctx)` with the component's own vocabulary (the item / node / option,
  `source: 'keyboard' | 'search' | …`), the `container` core found (`null` = the page) and the
  options it is about to use. Run it through `runBeforeCallbackSync`: `false` skips the scroll,
  returned options replace the defaults. It does not exist in core — `ctx` is component vocabulary.

## Before-callbacks, actions, menus

- Every `before*Callback` runs through core's `runBeforeCallback*` — never a hand-rolled
  `if (cb(ctx) === false)`. Same cancel / replace / async semantics everywhere.
- Buttons and toolbars are `ActionItem`s through `/actions` (`runAction` order:
  `beforeActionCallback` → item `onClick` → built-in → `action` event).
- Context and dropdown menus are `openMenu()`; the component supplies entries, not a menu.

## Loading, logging, search, forms

- Loading states call `renderLoader()` with a per-state `context`; the component exposes
  `renderLoadingCallback` and draws `.<prefix>-loader` from the shared `--base-loader-*` tokens.
- No `console.*` in component source — loggers only, so `window.components.logging` and
  `disableLogging()` silence everything.
- A search box uses `/search`; never a private `toLowerCase()` + `includes()`.
- A form value is submitted through light-DOM hidden inputs (not `setFormValue`); `el.form`,
  disabled and validity come from core.

## Tests: fixtures, not examples

e2e specs drive dedicated minimal pages under `test/` (one per feature area, styled by a
`test-fixtures.css`, no example chrome). Example pages are for humans; the only spec allowed to
open them is a smoke test (pages load, elements defined). A `test/COVERAGE.md` maps features to
specs. Use `whenSettled()` (or core's `/testing` helpers) instead of timeouts for read-after-write.
The suite's shape — base test, ready signal, page hooks, shared helpers — is [testing.md](./testing.md).

---

## Rules of the road

### Always
- Extend `BlissElement`; declare inputs in `static inputs`; react in `reinit()` / `update()`.
- Define the tag through core's `registerComponent(tag, Class, { config, … })` — no own guarded
  `customElements.define` (the rulebook's tag checks recognise either; C-CST-2 / C-NC-1 / C-TC-15 / C-CEM).
- Name the `toBool` mode; keep `default` consistent with the converter.
- Reveal with `scrollIntoContainer()`; offer `beforeScrollCallback` if you scroll on your own.
- Route `before*Callback`s through `runBeforeCallback*`.
- Use `/positioning`, `/menu`, `/actions`, `/search`, `renderLoader` for what they cover.
- A data-input component (the user enters / changes data — value, selection, files, text, cells, a
  tree's checks / edits / moves) has the pair `isDisabled` + `isReadonly` (`disabled` / `readonly`,
  `toBool('presence')`, reflect), native semantics: disabled = no interaction, not focusable; readonly =
  no data change, still focusable / navigable / copyable (core SPEC §6.4). A readonly text surface
  (editor, code view) needs focus + select + copy; a moving caret is optional. A show / launch component
  (command palette) has neither.
- Type the input properties with the one-line merge `export interface <Class> extends <ElementConfig> {}`
  (core `docs/usage.md`, C-CA-16).
- Offer custom CSS through `createCustomStyles()` exactly as core `docs/usage.md` shows (the two
  input rows, one handle, no `position`) — one implementation everywhere (C-CA-15). Every registered
  tag applies it (its class or its shared base class), not just one class of the package.
- Persist user-arranged UI state (a popover size, column widths / order) through core `createStateStore()`
  with the input rows `storageKey` (`storage-key`, unset = off), `loadStateCallback`, `saveStateCallback`
  (whole state) — core `docs/usage.md` → "Persisted UI state", SPEC §12.17. No own `localStorage` /
  `sessionStorage` code (C-CA-17).
- Something that disappears with an animation (a row on collapse, a closing panel) goes through core
  `animateOut(elements, { className, doneCallback })`: the closing class runs a `@keyframes` timed by the
  motion tokens, `doneCallback` removes / collapses after it (at once when motion is off). Appearing needs no
  JS (a keyframe plays on insert). No own `animationend` / `transitionend` waits or duration timers
  (core `docs/usage.md` → "Animating something out", C-CA-18).
- A modal panel the component renders itself (a centered picker, a dialog, a phone full-screen sheet) runs
  through core `startModalSession(panel, { backdrop, dismissCallback })` — inert page, Tab trap, focus in / back,
  Escape / Back / backdrop → `dismissCallback`, one `end()`; its `z-index` is the modal tier (`Z_INDEX.modal`). A
  question to the user (confirm, a text value) is core `/dialog` (`confirmDialog`, `promptDialog`,
  `openDialog`), labels from the component's `labels`. No `window.prompt` / `confirm` / `alert`, no own Tab-key
  trap (core `docs/usage.md` → "Modal session", SPEC §12.19, C-CA-19). A modal opened on a PRESS
  (`pointerdown` / `mousedown`, to keep the soft keyboard down) passes `isOpenedByPointer: true` — the tap's own
  trailing click would land on the new panel or backdrop (C-CA-23).
- Form submission: core `createFormInputs(host)` writes the light-DOM hidden inputs (`name`, or one `name[]` per
  item; no `id`), `formatFormValue(values, format, { separator, callback })` formats `json` / `text` / `array`
  (a domain serializer like dates keeps its own and still writes through `createFormInputs`). No own
  `<input type="hidden">` code (core `docs/usage.md` → "Form submission", SPEC §12.21, C-CA-20).
- Async loading (search-as-you-type, lazy options, pipelines): core `createAsyncRunner({ debounceMs,
  loaderDelayMs, loadingChangeCallback, errorCallback })` — `run(task(signal), onResult)`, `cancel()` on close /
  disconnect. No own AbortController + "is this still the latest" bookkeeping (SPEC §12.22, C-CA-21).
- What a screen reader should hear without focus moving (a result count, a validation error, "3 files added")
  goes through core `announce(text, { politeness })` — one page-wide live region. No own `aria-live` region;
  a visible toast / message stays the component's (SPEC §12.23, C-CA-22).
- UI strings and locale (D-NC-24): core `/locale` — `createLabels(this, DEFAULT_LABELS, () => this.config.labels,
  { tag: '<component name>' })` resolves instance (short or full key) → the page-wide flat dictionary
  `window.components.locale.labels['<component>.<elementType>.<name>']` (or `translateCallback` — the element's own
  input row first, then the page-wide one) → English;
  keys are flat `<elementType>.<name>` (C-CA-36); `.text(key, params)` for `textContent` / attributes,
  `.html(key, params)` for `innerHTML` (escaping per `security.shouldEscapeLabels`). The locale and its settings come from `resolveLocale` / `resolveLocaleSettings`
  (month / weekday names `getMonthNames` / `getWeekdayNames`, numbers `formatNumber` / `parseNumber`); the
  component overrides `localeChanged()` to re-render its texts. No own `{name}` formatter, no
  `navigator.language`, no week-start table (core `docs/usage.md` → "Labels and locale", SPEC §12.24, C-CA-24).
- Keyboard navigation over items: a combobox / search list uses core `/a11y` `createActiveDescendant(input,
  listbox, { getItems, activeChangeCallback, activateCallback })` (focus stays in the input, `aria-activedescendant` is
  core's); a toolbar / tree / grid / tab list uses `createRovingFocus(container, { getItems, orientation, columns,
  hasTypeahead })` (one tab stop). Roles, `aria-selected` and the highlight stay the component's; extra keys (tree
  expand / collapse, month jumps) run first and `preventDefault()`. No own arrow-key index bookkeeping, no own
  `aria-activedescendant` writes (core `docs/usage.md` → "Keyboard navigation", SPEC §12.25, C-CA-25).
- A virtual list (fixed row height) runs on core `createVirtualWindow(scroller, { getCount, rowHeight, render })` —
  range, spacer + window, resize, `scrollToIndex`, `indexAt`; a table passes `hasStructure: false`. No own
  `scrollTop / rowHeight` range math or spacer bookkeeping (core `docs/usage.md` → "Virtual lists", SPEC §12.26,
  C-CA-26).
- Selecting rows / options / nodes / files: core `createSelection({ mode, getOrderedKeys, isSelectable, changeCallback })`
  owns the selected set, the anchor and the click / Ctrl / Shift / Ctrl + Shift rules (`click(key, event)`,
  `extendTo` for Shift + Arrow, `set(keys, { isSilent })` for the value input). Cascades / cell ranges / limits
  stay the component's. No own anchor + range code (core `docs/usage.md` → "Selection", SPEC §12.27, C-CA-27).
- Drag: an in-page drag (reorder rows / columns / nodes) runs on core `createPointerDrag` (mouse + touch, long
  press, auto-scroll, Escape); a drop target that lights up while files are dragged over the page uses
  `observePageDrag` + `setDropActiveState`. No own window `dragenter` tracker, no own touch-event drag (core
  `docs/usage.md` → "Drag", SPEC §12.28, C-CA-28).
- A styled panel outside the component that isn't anchored to a trigger (drag ghost, drop pads, a cover overlay) is
  core `createLayer(host, { css, className })` (`/positioning`) — no own `document.body.append`, no CSS variables
  copied inline. An edge drawer is the core preset `.km-drawer km-drawer--start|end|top|bottom` (`SHEET_CHROME_CSS`)
  + `startModalSession` (or `startPanelSession` for a non-modal drawer the page stays usable around) — not a
  popover with no anchor (core `docs/usage.md` → "Layers and drawers", SPEC §12.29,
  C-CA-29).
- Typed text (a search field, a filter, an inline editor) is read through core `observeTextInput(input, cb)` — never a
  bare `input` listener — and every keydown handler that acts on Enter / arrows returns on `isImeEnter(e)`
  (core `docs/usage.md` → "Typed text", SPEC §12.30, C-CA-30).
- Every component with its own scroll container calls core `keepScrollAcrossMove(this, () => [scrollers])` in
  its constructor, so a DOM move (keyed reorder, re-parent) keeps the scroll position like it keeps the state
  (core `docs/usage.md` → "Scroll kept across a DOM move", SPEC §12.31, C-CA-31).
- Clipboard: copy through core `copyText(text)` (fallback included, `false` = not copied), read a paste through
  `readPasteText(event)`. No own `navigator.clipboard` / `execCommand('copy')` / `clipboardData.getData` (core
  `docs/usage.md` → "Clipboard", SPEC §12.32, C-CA-32).
- Icon strings (an item's / option's / node's `icon`) render through core `renderIcon(icon, { prefix, host: this })` +
  `ICON_CSS` — markup raw → the icon maps (C-CA-42) → a built-in name (`BUILT_IN_ICON_NAMES`) masked from `--base-icon-<name>` → the element's
  `renderIconCallback` → the page-wide `window.components.renderIconCallback` → other class names as an icon font
  (`<i class="<prefix>__icon fa-solid fa-folder">`) → text. The component has a `renderIconCallback` input row
  (`toFunction`, `(name, ctx) → markup | null`; `ctx` = `{ component, element, prefix }` + its extras via
  `renderIcon(…, { context: { node } })`) and its `__icon` rule carries `flex: none`. No own "starts with `<`" /
  class-name rules (core `docs/usage.md` → "Icons", SPEC §12.33, C-CA-33).
  A component that renders icons implements core's opt-in `iconsChanged()` hook (re-render the icons, keep state):
  the page may set `window.components.renderIconCallback` after the component rendered (2026-11-21, C-CA-40).
- **Icons work like labels: an `icons` row + named icons** (2026-11-23, C-CA-42): every component that renders icons
  (`renderIcon(`) declares `{ configKey: 'icons', attribute: 'icons', converter: toObject({ validate: isIconMap }),
  on: 'update' }` and lists its icon names in the row's description. Icons the component draws itself (a row's delete
  button, a toolbar's bold) get a NAME (`rowDelete`, or a built-in name like `delete` — fine, a map still replaces it) and keep
  their look as `renderIcon(name, { prefix, host: this, defaults: DEFAULT_ICONS })` — never markup rendered directly. Order
  (maps first): markup → `el.icons` → page-wide flat `window.components.icons` (`'<tag>.<name>'` before `'<name>'`) →
  built-in → the element's / page-wide `renderIconCallback` → `defaults` → class names → text; a name not in a map
  falls through, a map value is an icon string read by the same rules. `iconsChanged()` (C-CA-40) also fires on a map change (core `docs/usage.md` →
  "Icons", SPEC §12.33).
- **Required + count constraints** (2026-11-22, C-CA-41): a form-associated data-input component has `isRequired`
  (attribute `required`, `toBool('presence')`, reflects) and implements core's `isValueEmpty()` (+ `getRequiredMessage()`
  = its `errors.required` label, `getValidityAnchor()`), calling `refreshRequired()` on a value change — core sets
  `valueMissing` / `aria-required` / `:state(required)`. A min / max count → `rangeUnderflow` / `rangeOverflow` through
  `setValidityFlag()` (messages = `errors.*` labels with `{ctx.*}`). Never `internals.setValidity()` directly — it
  replaces every flag core keeps (SPEC §6.6).
- **Every page-wide hook has an instance twin** (2026-11-19): the same name and signature as an input row, asked
  FIRST; `null` = not mine → the page-wide one. One element on a page needs no `window.components` setup:
  `renderLoadingCallback`, `renderIconCallback`, `translateCallback` (core reads `host.<name>`; `createLabels` /
  `renderIcon` / `renderLoader` do the chaining), `customStyles`, `responsive`, `motion`, `locale`, `labels`.
  Page-only by design: `window.components.security` and `logging`.
- **Every component has a `locale` input** (2026-11-21, C-CA-38): `{ configKey: 'locale', attribute: 'locale',
  converter: toText({ isNullable: true }), on: 'update' }` — unset (or `'auto'`) = the page-wide
  `window.components.locale.locale`, else the browser language (core `resolveLocale`). It feeds `createLabels`
  (`getLocale`, the `{ctx.count}` numbers) and every number / date the component formats; a public engine takes it as
  an option (C-CA-37). Also when the component formats nothing itself today — one switch, the same everywhere.
  **Exempt (2026-11-23):** a satellite element that is always bound to a main element and shows the main element's
  data (web-dropzone `-picker` / `-list` / `-indicator` / `-progress`, bound to one store) takes the main element's
  locale — no own `locale` row (an own one could only make the two disagree). The main element has the row.
- **A callback context exposes labels as `ctx.labels.text(key, params)` / `ctx.labels.html(key, params)`**
  (2026-11-21): core `createLabelsView(labels)` — the whole chain incl. both `translateCallback`s, numbers
  locale-formatted; `.html()` for markup (params escaped), `.text()` for attributes / text. Never a plain labels
  object (`labels.all()` skips the translate callbacks — an i18next app sees a translated built-in render and an
  untranslated custom one).
- **A public engine is a seam for your own UI** (2026-11-20, C-CA-37): a component exports a class behind its
  element ONLY when it lets an app build its own UI on it (headless logic, or a pluggable renderer) — e.g.
  `DropzoneEngine` (React / Vue renderers), `TreeViewEngine` (custom renderer), `EditorEngine` (headless editor),
  `CommandPaletteEngine` (DOM-free palette). It is named `<Component>Engine`, documented in a "Build your own UI"
  section (what it does, what you draw, a minimal example), and takes every per-element hook / setting the element
  has as an option with the same name AND the same default (one source — the engine must not render differently
  because a default lives only in the element's input table — build the engine defaults with core
  `getInputDefaults(INPUTS, ENGINE_KEYS)`, never a stub `AttrReader` + `resolveFromAttribute` or a hand-kept table) (`translateCallback`, `labels`, `locale`, `renderIconCallback` when it draws
  icons, …; the element passes its values through). An engine that only draws the same UI without the custom
  element (multiselect, daterangepicker, grid) is INTERNAL: not exported, not documented — the element is the API.
- **A public engine takes settings one way** (2026-11-21, C-CA-39): `new <Component>Engine(target, options)` (missing
  keys from the one engine-defaults object, C-CA-37) → `engine.setOptions(partial)` (merges into the current options,
  applies the change — in place where cheap, a full redraw is fine) → `engine.getOptions()` (the merged options, read-only — the live object typed `Readonly<…>` is fine). The element calls
  `setOptions(partial)` from its `update(partial)`. No `updateConfig()` / `update()` / writable setting properties /
  host functions per setting — a host object keeps only hooks that are not settings (`context`, `element`, `error`).
  The settings type is `<Component>EngineOptions` (constructor, `setOptions`, `getOptions` all use it; no
  `*Config` / `*Settings` alias) — the element's own config type keeps its name. The same applies to every PUBLIC
  settings-taking class under the engine (a headless state, e.g. `TreeViewState` → `setOptions` / `getOptions` /
  `TreeViewStateOptions`).
- `createController()` returns core `createControllerFacade(() => engine, { methods, state, writable, emptyResults })`
  — frozen, forwards to the current engine, empty answers before the first build. No hand-built forwarding
  object / `call()` map (core `docs/usage.md` → "The controller", SPEC §12.34, C-CA-34).
- Every `render*Callback` that RETURNS content is applied with core `renderSlot(container, () => cb(ctx), {
  renderDefault, memoKey })` — string = HTML, node = mounted, `null` = default, `false` = hidden, memoized. Hooks
  that fill a given element (+ optional cleanup) keep that shape; rows built as one HTML string use
  `renderSlotHtml(result, renderDefault)` (markup-only slot). Document the four results in the callback's
  description (core `docs/usage.md` → "Render callbacks", SPEC §12.35, C-CA-35).
- Record the svelte-side copy of any core algorithm in `docs/parity.md`.

### Never
- `scrollIntoView()` on an inner element.
- `toBool()` without a mode; `'presence'` on anything but `disabled` / `readonly` / `required`.
- `console.log/warn/error` in component source.
- `import … from '@floating-ui/dom'` in a component.
- A private copy of a core helper ("just a small `findScrollableAncestor`").
- Own `observedAttributes` / `attributeChangedCallback` / attribute parse switch.
- A core hook made public (`reinit()`, `update()`, `connect()`, `disconnect()`, `destroyCallback()`, the
  `*Changed()` hooks, …): overrides stay `protected`. Writing many inputs at once is core's public
  `el.setProperties(props)` / `el.batch()`, never a component's own `el.update(props)` — that bypasses
  parsing, validation and `this.config`, so the next flush restores the old values (C-CA-14).
- e2e specs against `examples-*.html` (except the smoke spec).

When core lacks something, **surface the gap** (core issue / SPEC section) instead of working
around it in the component.

---

## Reference implementations

| Component | Shows |
|---|---|
| web-multiselect | inputs table, `/search`, `/positioning`, virtual scroll, form hidden inputs |
| web-daterangepicker | presentation (`resolvePresentation`, `lockBodyScroll`, keyboard inset), before-callbacks, actions |
| web-treeview | `/menu`, null-clear tristate inputs, scrolling (`scrollIntoContainer` + `beforeScrollCallback`, in progress) |
| web-components-core `examples-scroll.html` | native `scrollIntoView` vs `scrollIntoContainer`, sticky header, shadow / slot search, `shouldRevealContainer` |
