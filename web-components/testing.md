# Testing — Playwright e2e and vitest unit suites

**Applies to every web-component package with a Playwright suite** (`playwright.config.*` at the
package root, or at the monorepo root) **or vitest unit tests**. Svelte packages: the same rules
where they have such a suite. The e2e suite drives the component in real browsers through small
fixture pages; the unit suite tests logic in Node against a simulated DOM. This topic fixes the
shape every suite shares, so a spec, a fixture page or a helper reads the same in every repo and a
fix to a shared helper reaches all of them.

Walk [testing.decisions.md](./testing.decisions.md) when you set up or restructure a suite, and run
[testing.checks.md](./testing.checks.md) (C-TE-1 … C-TE-16) before declaring a test change done.

Related: [core-adoption.md](./core-adoption.md) → "Tests: fixtures, not examples" (C-CA-11: specs
drive `test/` pages, never `examples-*.html`); [color-scheme.md](./color-scheme.md) → "Testing
strategy" (the contrast fixture and spec, C-CS-5 / C-CS-6).

**Implementation:** `@keenmate/web-components-devkit` ships the shared pieces —
`/playwright` (config preset, the base `test` with its fixtures, the Node-side helpers) and
`/fixtures` (the browser-side module fixture pages import). A rule here says *what*; the devkit is
*how*. Never copy a devkit helper into a repo: if it is wrong or missing something, fix the devkit.

---

## Why

Before this topic, eight repos each grew their own suite from the same seed: eight copies of the
page-error guard, four copies of the WCAG contrast maths, four page-side "fixture kits", five
`logLines`, seven different ways to wait for a page (`window.ready`, `window.__ready`,
`body[data-ready]`, a visible first row, a local `load()` redefined in 23 specs), about thirty
ad-hoc `window.__*` globals, and hundreds of fixed `waitForTimeout` sleeps. Each copy got its own
fixes. A spec moved between repos needed rewriting, and an agent had to relearn every suite.

---

## Layout

```
e2e/
  fixtures.ts            extends the shared base test; the repo's own fixtures (if any)
  helpers.ts             component-specific helpers only (locators, open/close, data)
  <area>.spec.ts         one spec per feature area
  examples.spec.ts       the only spec that opens examples-*.html (smoke, C-CA-11)
test/
  <area>.html            one fixture page per feature area
  test-fixtures.css      page layout of the repo's own (optional — the shared chrome is the default)
  COVERAGE.md            feature → spec → fixture map
  NOTES.md               component bugs found while testing (entry format below)
  unit/                  vitest unit tests (or src/**/*.test.ts) — see "Unit tests"
playwright.config.ts     the shared preset, overrides only
vitest.config.ts         the unit-test environment and its reason (see "Unit tests")
```

- **One fixture page per feature area**, named like its spec (`test/selection.html` ↔
  `e2e/selection.spec.ts`). A page holds several variants, each with its own `id`, each labelled.
- **Component-specific helpers** (the component's locators, opening its panel, its datasets) live in
  `e2e/helpers.ts` — never redefined inside a spec. A helper used by two specs belongs there; a
  helper any component could use belongs in the devkit.

## The base test

Every spec imports `test` and `expect` from `./fixtures`, and `e2e/fixtures.ts` builds on the shared
base test — never on `@playwright/test` directly:

```ts
// e2e/fixtures.ts
import { test as base } from '@keenmate/web-components-devkit/playwright';
export * from '@keenmate/web-components-devkit/playwright';
export * from './helpers';

export const test = base.extend<{ /* this repo's own fixtures */ }>({ /* … */ });
```

The base test carries the fixtures every suite needs:

| Fixture | Does |
|---|---|
| page-error guard (auto) | fails a test whose page threw an uncaught error — including at load. A test that throws one on purpose proves it with `expectPageErrors` (below); a browser's own noise (WebKit's `ResizeObserver loop …`) goes in the `ignoredPageErrors` option, with a comment why — never the component's own errors. |
| console-error guard (auto) | fails a test whose page logged a `console.error` or whose request failed (`HTTP 404: <url>`, `request failed: <url> (…)` — recorded the same in every browser) — including at load. A fixture page runs nothing of anyone else's, so an error is the component's and a failed request a missing asset. Not counted: warnings, a cancelled request, a made-up `*.test` / `*.invalid` host that doesn't answer (below) and Firefox's "Cross-Origin Request Blocked" line about it, Firefox's "The invalid form control … is not focusable" about a form-associated host that can't take focus itself (Firefox still focuses the validity anchor; Chromium's "An invalid form control …" means the anchor can't take focus — that one counts). A test that logs one on purpose proves it with `expectConsoleErrors`; a browser's own noise goes in the `ignoredConsoleErrors` option, with a comment why — never the component's own errors. |
| `shouldServeTestHosts` (option) | `https://<anything>.test/…` answers 200 with an empty body of the type its extension names (a 1×1 PNG / SVG, `{}` for JSON, empty CSS / JS) — for a test that needs the load to succeed. Off by default: a route turns the page's HTTP cache off. A test's own `page.route` for the same URL wins. |
| console capture | collects `console` warnings / errors for specs that assert on them (logging, deprecation warnings). |
| fixed clock (option) | `page.clock.setFixedTime(…)` before every page — for date-dependent components. It fixes `Date` only; a test of timers (debounce, retry, tooltip delay) installs `page.clock` and advances it instead of sleeping. |

### Errors a test provokes, and made-up URLs

The guards fail a test on any error it didn't ask for — so a test that provokes one says which:

```ts
// The callback throws on purpose: the component must log it, and nothing else may go wrong.
await expectConsoleErrors(consoleErrors, [/getValueFormatCallback threw/]);
await expectPageErrors(pageErrors, [/provoked/]);
```

Each pattern must match an error before the timeout (the test fails if the component stops
logging it), and only the matching errors are taken out — an unrelated error in the same test
still fails it. A pattern names the error in the component's own words (its log prefix, the text it
logs) — not a logged `Error`'s message, which WebKit leaves out (it prints just `Error`), nor the
stack Chromium appends. One that matches any text (`/.*/`) is refused. Never empty the list (`consoleErrors.length = 0`): that
mutes the unrelated error too.

A URL a test makes up uses a reserved host (RFC 6761 names, never resolvable): its request fails
and the guard doesn't count it. `.invalid` when the load must fail (an `<img onerror>` payload, an
unreachable data source); `.test` when it doesn't matter (an icon URL a CSS variable carries) — or,
with `test.use({ shouldServeTestHosts: true })`, when it must load (an image's `onload`, data the
component fetches). Any other URL is a real request: a local file that has to exist, never the
internet. One exception: a test that waits on the failed request itself (Resource Timing entries —
WebKit records none for a host that never resolves) uses a local missing file and names its 404
with `expectConsoleErrors` (`/^HTTP 404: .*/x-missing.png$/`).

So a red guard is a real issue until shown otherwise: an error no test asked for, or a request to a
file that isn't there.

## Fixture pages

A fixture page is a minimal HTML page: no example chrome, no kit, the component loaded from source.

```html
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>Test — selection</title>
</head>
<body>
  <h1>selection</h1>
  <p>Targeted by <code>e2e/selection.spec.ts</code></p>

  <div class="fixture">
    <div class="fixture-label">single</div>
    <web-multiselect id="single"></web-multiselect>
  </div>

  <script type="module">
    import '/src/index.ts';
    import '@keenmate/web-components-devkit/fixtures/style.css';
    import { markFixtureReady, attachEventRecorder } from '@keenmate/web-components-devkit/fixtures';

    document.getElementById('single').options = [/* … */];
    attachEventRecorder(document.getElementById('single'), ['change']);
    markFixtureReady();
  </script>
</body>
</html>
```

### The ready signal

**A fixture page tells the spec it is ready with one attribute: `<html data-fixture-ready>`.** The
page sets it — through the shared module's `markFixtureReady()` — after its own setup (data
fetched, options assigned, recorders attached), once every custom element on the page (and in open
shadow roots) is defined **and has settled** (`whenSettled()`, which every core element has — so
the first build is on screen, not just the class registered). The spec opens the page with the
shared `loadFixture(page, '<area>')`, which navigates and waits for the attribute; after a reload
it waits again with `waitForFixtureReady(page)`. A page that can't get ready says why instead
(`<html data-fixture-error="…">` after a timeout), and `loadFixture` fails with that message rather
than a bare timeout.

Why an attribute on `<html>`:

- It is plain DOM state, so Playwright's auto-waiting locator reads it identically in Chromium,
  Firefox and WebKit — no `waitForFunction` polling a JS global, no browser-specific timing.
- `<html>` exists before any script runs, so the signal never races the parser, and it can't collide
  with a component's own reflected `ready` attribute on its host.
- It is visible in trace snapshots and DOM dumps when a test fails.

**Async setup the page starts itself** — a fetch, an index built in batches, a timer — is the
page's to await before it calls `markFixtureReady()`: the shared module only knows about element
definitions and `whenSettled()`. A spec that sleeps after `loadFixture` "to let the page finish" is
the sign the page marks ready too early.

A page that tests something *before* the element upgrades (pre-upgrade properties, a defer gate)
still marks ready — after it has set up what it tests; an element with a `defer` attribute isn't
waited for (it settles only once released). A page that keeps an element undefined on purpose calls
`markFixtureReady({ shouldAwaitDefinitions: false })`.

### Page hooks

A fixture page exposes what a spec reads or drives under **one global: `window.fixture`** —
recorded events (`fixture.events`), callback calls (`fixture.calls`), pumps and stubs the page
installs. No `window.__x` globals, no per-repo names (`window.tree`, `window.ready`, `__wgEngineOf`):
a reader of any suite finds the hooks in one place. The shared module's recorders write there; a
page adds its own through `ensureFixtureHooks()` (`ensureFixtureHooks().tree = tree`) — never by
assigning `window.fixture = { … }`, which drops what an init script (the clipboard recorder) put
there; a classic script that runs before the module writes `(window.fixture ??= {}).x = …`.

`events`, `calls`, `clipboard` and `kit` are the shared module's: a page that puts its own value
there (an event log keyed by name in `fixture.events`, a counter in `fixture.calls`) fails to get
ready, and `loadFixture` names the key. A hook a spec needs **before** the page runs (a spy on a
prototype, a list the spy fills) goes through the shared `attachFixtureInitScript(page, (hooks, arg)
=> { … }, arg)`, which creates `window.fixture` for it — not a bare `page.addInitScript` that writes
to a `window.fixture` that doesn't exist yet.

### Events

Record a component's events on the page with the shared `attachEventRecorder(element, names)` —
it stores each event under `window.fixture.events` (name, `target`, `currentTarget`, the serialized
`detail`, `bubbles`, `composed`, `order`) and, when the page has a `<pre data-testid="<area>-log">`,
prints it there for a human. Specs read them with the shared `getRecordedEvents(page)`. A detail too
big to read, or a fact only true at dispatch time (the selection when `change` fired), goes through
the recorder's `mapDetail`; a page with several logs names one with `logTestId`. A listener only one
test needs — an element the test creates, `document` — is the same recorder attached from the spec
(`attachEventRecorder(locator | page, names)` from `/playwright`). Don't hand-roll
`addEventListener` inside `page.evaluate`, and don't keep a second event log per repo.

A callback property the spec asserts was called (`onBeforeX`, a renderer) is a
`createCallRecorder('<name>', implementation)` — calls land in `window.fixture.calls`, read with
`getRecordedCalls(page, '<name>')`; from a spec, `attachCallRecorder(locator, '<property>')`. A
spec-side recorder projects with `mapDetail` / `mapArgs` like the page's (a non-enumerable
`controller` doesn't survive serializing the detail). When a page recorder and a spec recorder hear
the same event, `getRecordedEvents(page, { currentTarget: '#id' })` keeps one of them. A plain
counter stays a counter where recording would cost more than it tells (a callback called 2000
times). Events and calls share one `order`, so "the callback, then the
event" is `getRecordedTimeline(page)`, not two lists compared by hand.

## Writing specs

- **Wait for state, never for time.** Use web-first assertions (`toBeVisible`, `toHaveAttribute`,
  `toHaveCSS`), `expect.poll`, or the component's own `whenSettled()`; a CSS transition or
  animation with the shared `waitForAnimations(locator)` (the element, its subtree and its shadow
  trees; endless ones are skipped); work deferred to `requestAnimationFrame` that leaves no state
  to wait for with the shared `waitForFrames(page)` — never a hand-written double-rAF promise. To
  prove something does **not** happen — the dropdown stays
  open, no second event — use the shared `expectUnchanged(read)`: it reads the value, keeps reading
  it for one shared window and fails on the first change. Time-driven behaviour (a debounce, a
  retry, a tooltip delay) runs on `page.clock` and is advanced, not slept through.
  `waitForTimeout` is never used — every fixed sleep is one of these three in disguise, each with
  its own guess at "long enough".
- **Reach the shadow DOM with locators.** Playwright locators pierce open shadow roots; use them.
  `el.shadowRoot.querySelector` inside `evaluate` only for what a locator can't read (scroll
  position, geometry, computed style, a property of an inner element).
- **Properties and methods** through the shared `getProperty` / `setProperty` / `setAttribute` /
  `callMethod` helpers, not a fresh `evaluate((el) => el.x)` each time. They carry what
  `page.evaluate` alone can't (`Set`, `Map`, `File`), and the setters await `whenSettled()`.
- **Clipboard** through the shared recorder (`attachClipboardRecorder`, with `shouldFail` for the
  error path) — never the OS clipboard, which parallel workers share and only Chromium grants.
- **Viewports** from the shared presets (`VIEWPORTS.phonePortrait`, `.phoneLandscape`,
  `.tabletPortrait`, `.desktop`), not literal sizes redeclared per spec.
- **Contrast** with the shared helpers: `getRenderedContrast(locator)` for an element's text
  against the backgrounds painted behind it (down to the page canvas — dark in dark mode), and
  `getRenderedColors(locator)` when the background itself is the assertion, `getContrastRatio` / `parseColor` /
  `getCompositeColor` / `getRgbaColors` for the parts. They convert `oklch()` / `color-mix()` /
  `color(srgb …)` to sRGB and composite translucent layers. Never a local copy of the WCAG maths.
- **No pixel snapshots.** `toHaveScreenshot` differs across OS, fonts and GPU, and the suite runs on
  Windows and Linux. Assert the computed style or the geometry that matters instead.
- **A known component bug** gets a `test.fixme` spec and a `test/NOTES.md` entry; the spec starts
  passing the day the bug is fixed.

## Browsers

The suite declares **Chromium, Firefox and WebKit** projects (the preset's default). Touch-only
specs (phone presentation, real touch input) are named `*.touch.spec.ts` and run only in touch
projects (a phone device on Chromium and on WebKit — the preset's `hasTouchProjects`); the desktop
projects skip them.

| Script | Runs | When |
|---|---|---|
| `test:e2e` | Chromium | while developing, and the `/publish` gate |
| `test:e2e:all` | every project (Firefox ≤ 2 workers) | before a release, and after a change in focus / keyboard / layout / events code |

WebKit on Windows can hang in a combined run; run it on its own there (`--project=webkit`).

## Unit tests

Unit tests run on **vitest**, under `test/unit/**` or next to the source as `src/**/*.test.ts`, with
the standard script `test:unit` (`vitest run`). They test what needs no real browser: an engine,
parsing and formatting, a converter, the state a method leaves behind, what a render writes.

### The environment

The environment is the `document` / `window` a test sees. There are two simulated DOMs, and they
differ in what they implement — so the choice is part of what a test proves:

| Environment | Use for | Lacks |
|---|---|---|
| **happy-dom** (default) | element render and state, events, most DOM work — it is the faster of the two | `ElementInternals` (`attachInternals` doesn't exist), adopted stylesheets, strict CSS value parsing |
| **jsdom** | a file that needs one of those: form association and validity, `adoptedStyleSheets`, CSS values | layout, like happy-dom |
| **node** (no DOM) | pure logic — dates, parsing, an engine with no DOM | the DOM |

- **The repo default is happy-dom.** A repo whose files mostly need jsdom (web-components-core: form
  validity, adopted styles) or no DOM at all (a pure-logic component) sets that as its default,
  with a comment in the vitest config saying why.
- **One file switches** with a docblock on its first line, naming the reason:
  `// @vitest-environment jsdom — attachInternals (form validity)`. Not the other way round: a
  whole repo moved to jsdom for two files pays for it in every file.

Measured on web-components-core (2026-11-30): happy-dom saved about 10 % of the run, not the 2–3×
its benchmarks promise (environment start-up per file dominates either way), and 76 of 1618 tests
failed on it — 12 of them because `attachInternals` doesn't exist. Speed is not a reason to force
one environment on every file.

### Helpers: core `/testing`

The setup every unit test needs comes from **`@keenmate/web-components-core/testing`** — core's own
tests use it too. The devkit's `/playwright` is the e2e kit; core's `/testing` is the unit kit.

```ts
import { afterEach } from 'vitest';
import { cleanup, mount, resetPageState } from '@keenmate/web-components-core/testing';

afterEach(() => { cleanup(); resetPageState(); });

const el = await mount('web-grid', { attrs: { 'page-size': '20' }, props: { items } });
```

- **`mount(tag | element, { attrs, props, parent })`** appends and awaits the first build.
  `onCleanup(fn)` registers any other teardown (an engine on a plain `<div>`).
- **`cleanup()`** removes everything the test added, destroys the elements, runs the `onCleanup`
  functions and restores every stub and capture below. **`resetPageState()`** resets all
  page-wide state core owns — `window.components.*`, per-tag settings, `km-state:*` storage,
  motion, icons, overlays, the scroll lock. Never reset those by hand.
- **`captureConsole()`** records core's logger output, instance loggers included, as
  `records` / `.lines()`. **`listen(el, names, { withTwins: true })`** records DOM events and their
  `on*` twins in one ordered log.
- **Waits:** `nextTick()` (microtask), `nextTask()` (macrotask), `wait(ms)`, `nextFrame()`,
  `afterRemovalCheck()` — or `el.whenSettled()` / `el.whenReady()`.
- **Stubs for what surrounds the code under test:** `stubMatchMedia`, `stubViewport`,
  `stubResizeObserver` + `setElementSize`, `stubAnimationFrames`, `stubClipboard`,
  `stubElementInternals` (records calls only — see the next section). `runConverter(converter, raw)`
  runs an input converter's attribute path.

**A helper that doesn't fit is fixed in core, never wrapped in the component.** A repo-local
`mount`, a reset helper or an adapter around a `/testing` helper is a copy waiting to drift — the
reason core's helpers exist. Repo-specific fixtures (test data, an engine harness for the
component's own host interface) stay in the repo.

### What a unit test can't prove

Neither simulated DOM does layout, real focus, the cascade or a real `<form>` submission. Geometry,
focus order and visibility, computed styles, contrast, and form association with a real form are
e2e tests. A unit test that fakes one of them proves only its own fake:

- **Never stub the API under test and assert what the stub returns.** dropzone and multiselect
  stubbed `attachInternals` to return the form, then asserted `el.form === form` — a test that
  can't fail, while the real contract (Phoenix LiveView reads `el.form`) had no browser test. When
  the environment lacks an API, switch the file to the environment that has it, or test it in e2e.
- A stub for something **around** the code under test (`matchMedia`, `ResizeObserver`, the
  clipboard, timers) is fine; restore it after each test.

## Tool versions

The test and build tools are **the ones the devkit is tested with**: `vite`, `vitest`, `happy-dom`,
`jsdom` and `@playwright/test` stay inside the ranges in the devkit's `peerDependencies`, and
`engines.node` is the devkit's. This topic names no version numbers — they would go stale here; the
devkit's `package.json` is the one place they are set, and a bump happens there first.

Why: on 2026-11-30 seven repos ran three vitest majors (2, 3, 4) and two happy-dom majors (15, 20);
four still had happy-dom 15, whose sandbox escape is a critical advisory fixed in 20. Nobody had
chosen those versions — each repo kept whatever it was created with.

Dev-only tools never reach a consumer's bundle, but they run with full rights on every developer's
machine and in CI. Install from the committed lockfile (`npm ci`), keep install scripts blocked
unless approved, and take a new major through the devkit, not one repo at a time.

## `test/NOTES.md` and `test/COVERAGE.md`

- `COVERAGE.md`: one row per feature — status (`✓` covered, `△` partial, `✗` none), spec, fixture.
  A new feature or a bug fix adds or updates its row.
- `NOTES.md`: one entry per component bug a test found — **Where** / **Symptom** / **Where it bites
  users** / **Possible fix**, then the fixing version once it is fixed.

## Rules of the road

### Always
- `import { test, expect } from './fixtures'` in every spec.
- Open fixture pages with `loadFixture`; mark them ready with `markFixtureReady()`.
- Page hooks under `window.fixture`; events through the shared recorder.
- Shared helpers for properties, viewports, contrast, console and events.
- Unit tests on vitest, happy-dom by default; a file that needs jsdom says why on its first line.
- Test and build tools inside the devkit's `peerDependencies` ranges; `engines.node` as the devkit's.

### Never
- A spec importing `@playwright/test` (types excepted: `import type`).
- A fixed sleep (`waitForTimeout`, a `setTimeout` promise) — wait for the state, use
  `expectUnchanged` for an absence, or drive `page.clock`.
- A page hook under `events`, `calls`, `clipboard` or `kit`.
- A local copy of a shared helper — fix the devkit instead.
- `window.__*` page globals.
- An emptied error list (`consoleErrors.length = 0`) — `expectConsoleErrors` / `expectPageErrors`
  name what was provoked; an `ignored*Errors` entry for the component's own log.
- A made-up URL outside `.test` / `.invalid`, or a request to the internet.
- Pixel snapshots.
- A unit test that stubs the API it tests (`attachInternals`) and asserts the stub.
- A tool version picked per repo.
