# Testing — Pre-Implementation Decisions

Answer these when you **set up or restructure** a component's Playwright suite. Each has a
recommended default; deviating requires a one-line justification in the PR description.

Read [testing.md](./testing.md) first if any of these questions don't make sense.

---

## D-TE-1 — Which projects the suite declares

**Question:** Which browsers and devices does `playwright.config.ts` run?

**Options:**

- **A — Chromium, Firefox, WebKit (default).** The preset's default; nothing to declare.
- **B — A + touch projects.** A phone device on Chromium and on WebKit for components with a phone
  presentation or touch input (responsive-overlay.md); touch-only specs run only there.
- **C — Chromium only.** A library whose code has no browser-specific paths. Say why.

**Default:** A; B for panel-opening components with a phone presentation.

**Your pick:** ____________

---

## D-TE-2 — Does the component need a fixed clock?

**Question:** Does any rendering depend on "today" or the current time?

**Options:**

- **A — No (default).**
- **B — Yes:** set the base test's fixed-clock option in `e2e/fixtures.ts` to one instant, used by
  every spec, so "today" never moves under a test.

**Default:** A; B for date / time components.

**Your pick:** ____________

---

## D-TE-3 — Fixture pages for a monorepo

**Question:** The repo has several packages. Where do `e2e/` and `test/` live?

**Options:**

- **A — Once, at the monorepo root (default).** One dev server, one config, specs per package
  area.
- **B — Per package.** Only when packages have separate dev servers.

**Default:** A.

**Your pick:** ____________

---

## D-TE-4 — Adopting the shape on an existing suite

**Question:** The suite predates this topic. In what order is it migrated?

**Default:** one pass per repo, in this order, each pass green before the next:

1. `e2e/fixtures.ts` extends the shared base; delete the local page-error guard (C-TE-2).
2. Fixture pages import the shared module and call `markFixtureReady()`; specs open them with
   `loadFixture` (C-TE-4). Delete the repo's own ready flag and local `load()` / `goto` helpers.
3. Page hooks move under `window.fixture`; events go through the shared recorder (C-TE-5). A
   hand-written event or callback log (`fixture.eventLog`, a counter a listener bumps) becomes
   `attachEventRecorder` / `createCallRecorder` — a renamed hook passes C-TE-5 but isn't migrated.
4. Local copies of shared helpers go (contrast, viewports, console, `logLines`) (C-TE-7).
5. Fixed sleeps become state waits, `waitForAnimations`, `expectUnchanged` or `page.clock`, one
   spec at a time (C-TE-6).
6. The error guards: a test that provokes an error names it with `expectConsoleErrors` /
   `expectPageErrors` (C-TE-17); a made-up URL moves to a `.test` (loads) or `.invalid` (fails) host
   (C-TE-19). What still fails after that is a real issue — fix it, don't mute it.

A migration is done when doctor is green **and** the suite uses the shared recorders — the checks
see the outward signs (`window.__*`, bare `goto`), not a page that kept its own log under a new name.

**Don't:** rewrite assertions while migrating — a migration pass changes how a spec gets to its
state, never what it asserts.

---

## D-TE-5 — The unit-test environment

**Question:** Which environment does the repo's vitest config set as its default?

**Options:**

- **A — happy-dom (default).** Files that need `ElementInternals`, adopted stylesheets or strict CSS
  values switch to jsdom on their first line, with the reason.
- **B — jsdom.** Most files need what happy-dom lacks (web-components-core). Say why in the config.
- **C — node.** The unit tests are pure logic with no DOM. Say why in the config.

**Default:** A.

**Your pick:** ____________

---

## 2026-11-27 — one testing topic, devkit-backed

**Decision (user, 2026-11-27):** the shared test shape goes into the rulebook first (this triad),
and `@keenmate/web-components-devkit` implements it (`/playwright` base test and helpers, `/fixtures`
page module). The ready signal must behave the same in Chromium, Firefox and WebKit — chosen:
`<html data-fixture-ready>` (DOM state, read by auto-waiting locators; no polled JS global).

---

## 2026-11-28 — after the first migration (web-multiselect)

**Decision (user, 2026-11-28):** "migrated" means doctor green **and** hand-written event / call logs
replaced by the shared recorders. C-TE-6 no longer accepts a commented `waitForTimeout`: absences go
through the shared `expectUnchanged(read, { duration })`, transitions through `waitForAnimations`.
`events` / `calls` / `clipboard` / `kit` under `window.fixture` are reserved — the shared module throws
and the page reports the key (multiselect had three pages whose `fixture.events` object silently
replaced the recorder's list). Hooks needed before load go through `attachFixtureInitScript`.

---

## 2026-11-30 — unit tests and tool versions

**Decision (user, 2026-11-30):** the topic covers vitest unit tests too, and both simulated DOMs
stay: happy-dom by default, jsdom per file (or per repo, with a reason) where happy-dom lacks the
API — measured on core, happy-dom was ~10 % faster and failed 76 tests, 12 of them on the missing
`attachInternals`. Test and build tool versions are settled once, in the devkit's
`peerDependencies` (and `engines.node`); a repo stays inside those ranges (C-TE-15). At the time:
vitest 5, happy-dom 21, jsdom 31, @playwright/test 1.65, Vite 7.3 (Vite 8 is its own step — it
changes the bundler under every component build), Node `^22.22.2 || >=24.15`.
