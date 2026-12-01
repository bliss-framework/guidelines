# Testing — Post-Implementation Checks

Run every check below **after** adding or changing specs, fixture pages or the suite's config, and
**before** declaring the work done. Mark each as ✅ pass, ❌ fail, ⚠️ exception (with reason), or
N/A in the PR description.

Read [testing.md](./testing.md) for rationale and [testing.decisions.md](./testing.decisions.md)
for the matching decision tags.

Each check is tagged **`[auto]`**, **`[semi]`**, or **`[manual]`** — see
[css-structure.checks.md](./css-structure.checks.md) for the meaning of each tier.
`testing.checks.sh` runs C-TE-1 … C-TE-10, C-TE-13 and C-TE-16 … C-TE-19, and lists C-TE-11 and C-TE-14 for review.
C-TE-15 needs the devkit's version ranges, so `kmwc doctor` runs it (its `deps` step).

> **Applicability.** C-TE-1 … C-TE-12 are N/A for a package with no `playwright.config.*` at its
> root; C-TE-13 and C-TE-14 for a package with no vitest unit tests.

```bash
bash testing.checks.sh <package-root>
```

---

## C-TE-1 — Suite layout

**Tier:** `[auto]`

**What:** `e2e/fixtures.ts`, at least one `test/*.html` fixture page, `test/COVERAGE.md` and
`test/NOTES.md` exist.

**Pass:** all four present.

**Failure mode:** specs with nowhere shared to get their base test, features nobody can map to a
spec, bugs found by tests that nobody wrote down.

---

## C-TE-2 — `e2e/fixtures.ts` extends the shared base test

**Tier:** `[auto]`

**What:** `e2e/fixtures.ts` imports from `@keenmate/web-components-devkit/playwright` and does not
import a value from `@playwright/test`.

**Pass:** the devkit import is there; `@playwright/test` appears at most in `import type`.

**Failure mode:** a local page-error guard (or none) — the copy drifts, and a page that throws stays
green.

---

## C-TE-3 — Specs import from `./fixtures`

**Tier:** `[auto]`

**What:** no `e2e/*.spec.ts` imports a value from `@playwright/test`.

**Pass:** every spec gets `test` / `expect` from `./fixtures` (`import type` from Playwright is fine).

**Failure mode:** that spec runs without the page-error guard and the repo's fixtures.

---

## C-TE-4 — Fixture pages signal ready; specs wait for it

**Tier:** `[auto]`

**What:** every `test/*.html` calls `markFixtureReady(`; no spec navigates to a fixture page with a
bare `page.goto('/test/…')` (use `loadFixture`).

**Pass:** no page without the call; no `goto` to `/test/`.

**Failure mode:** a spec races the page's setup — passes locally, flakes in CI or in another
browser.

**Tag:** D-TE-4.

---

## C-TE-5 — No page globals besides `window.fixture`

**Tier:** `[auto]`

**What:** no `window.__x` (or `(window as any).__x`) in `test/` or `e2e/`, and no fixture page (or
`test/*.js` helper) assigning its own `window.x = …` (`window.tree`, `window.make`). An upper-case
`window.__NAME__` is a library's published global (the devkit kit's `__KMWC__` page config) that
a spec reads, and is not flagged; neither are the platform's globals a page stubs
(`window.requestIdleCallback = …`) or core's page config (`window.components`). (Until 2026-11 only
`window.__*` was flagged — web-treeview's ~60 `window.tree` / `window.make` hooks passed.)

**Pass:** page hooks live under `window.fixture`.

**Failure mode:** every repo invents its own names; a reader can't find what a page exposes.

---

## C-TE-6 — No fixed sleeps

**Tier:** `[auto]`

**What:** no `waitForTimeout(` and no `new Promise(… setTimeout …)` sleep in `e2e/`.

**Pass:** none.

**Failure mode:** a sleep waiting for state — slow everywhere, flaky on a loaded machine. State is
asserted (`expect`, `expect.poll`, `waitForAnimations`), an absence goes through `expectUnchanged`
(one shared window instead of a guess per spec), time-driven behaviour through `page.clock`. (Until
2026-11 a sleep with a comment passed; migrations showed the comment became the escape — six in one
suite, each with its own duration.)

---

## C-TE-7 — No local copy of a shared helper

**Tier:** `[auto]`

**What:** `e2e/` defines none of the shared helpers: no `function relativeLuminance` /
`contrastRatio` / `compositeOver` / `parseColor`, no `page.on('pageerror'`.

**Pass:** none found.

**Failure mode:** four copies of the contrast maths, each with its own fixes; one handles `oklch()`,
the others report a wrong ratio.

---

## C-TE-8 — Standard scripts

**Tier:** `[auto]`

**What:** `package.json` has `test:e2e` running `--project=chromium` and `test:e2e:all`; a package
with vitest unit tests also has `test:unit`.

**Pass:** all present.

**Failure mode:** `npm run test:e2e` means a different browser set in every repo.

---

## C-TE-9 — Browser projects

**Tier:** `[semi]`

**What:** the config uses the preset's default projects, or its `projects` list names `chromium`,
`firefox` and `webkit` (D-TE-1 = C: say why).

**Pass:** all three engines, or a recorded exception.

**Failure mode:** a WebKit-only focus or layout bug ships.

**Tag:** D-TE-1.

---

## C-TE-10 — No pixel snapshots

**Tier:** `[auto]`

**What:** no `toHaveScreenshot` / `toMatchSnapshot` in `e2e/`.

**Pass:** none found.

**Failure mode:** baselines differ across OS, fonts and GPU; the suite goes red on the other machine.

---

## C-TE-11 — Viewports from the shared presets

**Tier:** `[semi]`

**What:** literal viewport sizes in specs (`setViewportSize({ width: 390 …`, `viewport: { width: …`)
are listed for review; each should be a `VIEWPORTS.*` preset unless the size itself is under test
(a breakpoint edge).

**Pass:** every literal size is a breakpoint edge, with a comment.

---

## C-TE-12 — Specs, coverage and notes kept up

**Tier:** `[manual]`

**What:**
- a new feature or bug fix has a spec and its `test/COVERAGE.md` row;
- a known component bug has a `test.fixme` spec and a `test/NOTES.md` entry;
- shadow-root `evaluate` only for what a locator can't read;
- a helper two specs share sits in `e2e/helpers.ts`, not redefined per spec.

**Pass:** a reviewer finds none of these missing.

---

## C-TE-13 — The unit-test environment is chosen, and a switch says why

**Tier:** `[auto]`

**What:** the vitest config (`vitest.config.*` at the root or in a workspace package) sets
`environment`; anything but `'happy-dom'` has a comment on that line or the line above (D-TE-5). A
`@vitest-environment` docblock in a test file names its reason on the same line.

**Pass:** happy-dom, or another environment with its reason; every per-file switch has one.

**Failure mode:** a repo on jsdom (or node) because it was created that way — the next file needing
happy-dom's speed, or jsdom's `attachInternals`, finds out by failing.

**Tag:** D-TE-5.

---

## C-TE-14 — No unit test asserts a fake `attachInternals`

**Tier:** `[semi]` — the script lists every fake; a reviewer reads each.

**What:** a unit test that replaces `attachInternals` (`… .attachInternals = `,
`spyOn(…, 'attachInternals').mockReturnValue(…)` / `.mockImplementation(…)`) only **records** what
the code does with it (`setValidity` calls) — it never asserts back what the fake returns
(`el.form === form`). A spy that only counts calls, and removing the method to test the fallback,
are fine.

**Pass:** every listed fake records; none is asserted back.

**Failure mode:** the test asserts that the fake returns what the fake was given, and can't fail;
the real form contract goes untested. Switch the file to jsdom, or test the form in e2e.

---

## C-TE-15 — Tool versions inside the devkit's ranges

**Tier:** `[auto]` — run by `kmwc doctor` (`deps`), not by `testing.checks.sh`.

**What:** every one of `vite`, `vitest`, `happy-dom`, `jsdom` and `@playwright/test` that the repo
(or a workspace package) declares has the same major as the devkit's `peerDependencies` range and
a minimum no lower than it; `engines.node` equals the devkit's.

**Pass:** all inside the ranges.

**Failure mode:** each repo keeps the versions it was created with — three vitest majors at once,
a critical happy-dom advisory nobody noticed in four repos.

---

## C-TE-16 — Unit tests use core `/testing`, no hand-written copies

**Tier:** `[auto]`

**What:** no `*.test.*` / `test/unit/**` file hand-writes what `@keenmate/web-components-core/testing`
provides: a body reset (`document.body.innerHTML = ''`, `document.body.replaceChildren()`), a
console spy (`vi.spyOn(console`), a page-state reset (`window.components.… = null`,
`localStorage.clear()`), its own `matchMedia` / `ResizeObserver` / `requestAnimationFrame` /
`navigator.clipboard` / `attachInternals` stub, or a local `mount` / `tick` / `flush` helper. A line
that does it on purpose carries `// testing: allow — <reason>` (a test of a raw `console` call, a
reset mid-test). Exempt: core's own `src/testing/**`, which implements the helpers.

`stubElementInternals` is the allowed form of an `attachInternals` fake; C-TE-14 still applies to
what the test asserts with it.

**Pass:** none found outside an allowed line.

**Failure mode:** each repo writes its own setup — the copies drift, leak elements between tests
and hide gaps the core helper would have exposed (2026-11-30: no repo used `/testing`).

**Tag:** testing.md → "Helpers: core `/testing`".

---

## C-TE-17 — A provoked error is named, never emptied out

**Tier:** `[auto]`

**What:** no spec empties the base test's error lists (`consoleErrors.length = 0`,
`pageErrors.length = 0`, `.splice(…)`). A test that provokes an error names it with
`expectConsoleErrors(consoleErrors, [/…/])` / `expectPageErrors(pageErrors, [/…/])`.

**Pass:** none found.

**Failure mode:** emptying the list mutes every error of the test — an unrelated real one too — and
proves nothing about the provoked one (the component may have stopped logging it).

**Tag:** testing.md → "Errors a test provokes, and made-up URLs".

---

## C-TE-18 — `ignored*Errors`: a browser's noise, with a comment why

**Tier:** `[auto]`

**What:** each `ignoredPageErrors` / `ignoredConsoleErrors` entry has a comment on its line or the
line above saying whose noise it is, and none names the component's own log (a logger tag,
`[PREFIX:CATEGORY]`).

**Pass:** every entry explained, none for the component's own log.

**Failure mode:** an option set for the whole suite hides the component's own error in every test.

**Tag:** testing.md → "The base test".

---

## C-TE-19 — Made-up URLs use `.test` / `.invalid`; nothing requests the internet

**Tier:** `[auto]`

**What:** a request in `e2e/` or `test/` — `src` / `srcset` / `poster`, `<link href>`, `url(…)`,
`fetch(…)`, `goto(…)`, `import(…)` — goes to `localhost`, `127.0.0.1`, `[::1]`, a `*.test` host
(fails uncounted, or loads with `shouldServeTestHosts`) or a `*.invalid` host (fails, uncounted). A plain `<a href>` is a link,
not a request.

**Pass:** none found to another host.

**Failure mode:** a made-up host outside the reserved names fails the console-error guard (or, in
the past, failed unseen), and a real one makes the suite depend on the network.

**Tag:** testing.md → "Errors a test provokes, and made-up URLs".
