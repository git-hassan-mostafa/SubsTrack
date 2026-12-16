# Build, Test & Release

Running the apps, `tests/`, OTA/EAS releases. CRLF trap: `docs/ota-fingerprint-mismatch.md`.

## Stack + commands — full text (AGENTS.md §4 short form)

**Stack**: RN 0.86.3 + Expo SDK 57 (React 19.2, Hermes v1, New Architecture only) · Expo Router 57 (file-based, typed routes; never import `@react-navigation/*` — use `expo-router/react-navigation`) · Zustand 5.0.12 + immer · NativeWind 4.2.3 · Supabase (PostgreSQL + RLS + Auth) · TS 6 strict · i18next (en/ar, RTL) · native sheets via `@expo/ui` (Material 3 Android, SwiftUI iOS, RN `Modal` web; gotcha #45) · alias `@/*` → repo root. `react-native-gesture-handler` intentionally **3.x**, ahead of the SDK 57 pin (2.32), guarded by `expo.install.exclude` (gotcha #140). SubsTrack tsconfig `paths` pins `i18next` + `@supabase/supabase-js` to its own `node_modules` (gotcha #188).

Commands: `npm install` → `npx expo run:android` — **dev client required, Expo Go redboxes** (native keyboard-controller module). OTA: `npm run ota-prod`. Rebuild only when something **native** changed. Each app's `.env`: `EXPO_PUBLIC_SUPABASE_URL` + `EXPO_PUBLIC_SUPABASE_ANON_KEY` — local dev only; EAS Build + `eas update` read the EAS environment's variables, never `.env` (gotcha #187).

## Running the Apps

Both apps share one Supabase backend; each has its own `.env`.

```bash
# SubsTrack (main app)
cd SubsTrack
yarn install
yarn start          # Expo dev server (scan QR with Expo Go)
yarn android        # Android emulator
yarn ios            # iOS simulator
yarn deploy-create-user-edge-function    # Deploy Supabase Edge Function
yarn deploy-create-tenant-edge-function  # tenant creation, service-role callers only (--no-verify-jwt, key checked in code)
yarn deploy-whatsapp-functions           # the five whatsapp-* functions (docs/whatsapp.md)
```

**SubsTrack needs a dev client — NOT Expo Go** (redboxes: native `react-native-keyboard-controller`). Local dev: `npx expo run:android` / `npx expo run:ios` (or add `expo-dev-client`, build once); distributables: EAS profiles `npm run build-preview` / `build-prod`. After pulling run `npm install` first — project uses `package-lock.json`; `yarn` labels above are legacy, map 1:1 to `npm`.

**Env vars** (`.env` in each app folder; local dev only — EAS Build + `eas update` read the EAS environment's variables, #187):

```
EXPO_PUBLIC_SUPABASE_URL=<your-supabase-url>
EXPO_PUBLIC_SUPABASE_ANON_KEY=<your-anon-key>
```

### Upgrading the Expo SDK (SubsTrack)

One SDK changelog per SDK crossed (expo.dev/changelog/sdk-NN, "Breaking changes" + "Deprecations"). AV blocks `npx` + install scripts on the dev laptop → run every CLI through `node`:

```bash
npm install expo@^NN.0.0 --ignore-scripts --no-audit --no-fund
node node_modules/expo/bin/cli install --fix -- --ignore-scripts --no-audit --no-fund   # args after -- go to npm
node <tmp>/node_modules/expo-doctor/bin/expo-doctor.js                                    # npm install expo-doctor into a temp folder first
node node_modules/typescript/bin/tsc --noEmit -p .
node node_modules/eslint/bin/eslint.js .
node node_modules/expo/bin/cli export -p android --no-bytecode --clear --output-dir <tmp>  # hermesc blocked by AV
```

`--fix` skips `react-native-gesture-handler` (`expo.install.exclude`) → bump it by hand to the newest 3.x (#140). `--fix` may add config plugins to `app.json` `plugins`. SDK upgrade = native → new EAS build, never OTA. SDK 57 state: RN 0.86.3, React 19.2.3, TS 6.0.3, Reanimated 4.5 / worklets 0.10, `eslint-config-expo` 57 (`eslint-plugin-react-hooks` 7 → React Compiler lint rules on, #52).

### Web (`Web/`)

Staff desktop web app (React + Vite 8 + React Router + MUI v9 + MUI X). Own package like Portal — never add anything to `SubsTrack/package.json` for it (#53).

```bash
cd Shared && npm install --ignore-scripts   # once: tsc resolves Shared's own imports from here
cd Web
npm install --ignore-scripts
cp .env.example .env.local                  # VITE_SUPABASE_URL + VITE_SUPABASE_ANON_KEY
npm run dev                                 # http://localhost:5173
npm run build                               # tsc -b + vite build
npm run lint                                # oxlint; on this laptop "Access is denied" → node node_modules/oxlint/bin/oxlint
```

- Startup (`src/main.tsx`): `configureWeb()` (Supabase client on `localStorage`, WebCrypto ids, `createSupabaseRepositories()` — no offline layer) → English i18n init → `auth.restoreSession()` → render.
- Aliases: `@/` → `Web/src/`, `@shared/`, `@edge/` (as Portal). `resolve.dedupe` = Shared's `peerDependencies` → bundle holds ONE copy of each library, all from `Web/node_modules`.
- `tsconfig.app.json` also maps `@supabase/supabase-js` to Web's copy: Shared's editor copy is pinned to phone's older version, so its `SupabaseClient` class type wouldn't match the web client passed to `configureShared()`. Add same mapping for any other peer whose types clash.
- Pages + access: one list `src/app/routes/appPages.ts` (path, title, access, icon, nav section), access = Shared `PAGE_ACCESS` (`Shared/src/modules/authentication/auth/utils/pageAccess.ts`, `canOpen`/`canOpenPage`/`landingPage`; phone admin menu, tabs, route redirects, landing read it too); web `access.ts` only maps landing → path; fed by Shared `useAuth()`. Left nav (`app/layout/SideNav.tsx`) + header title (`usePageTitle`, from each route's `handle.titleKey`) both read it → new page = one entry there.
- Shell (`app/layout/AppFrame.tsx`): permanent left nav from `md` up, drawer below; header = page title + `BranchSelector` (start side), then quick actions (`QuickActions.tsx` over Shared `quickActionItems`: `money` group = labelled contained button, `create` group = one "Add new" menu `AddNewMenuButton`, rest = icons; labels from `lg` up, icons below — a row shows only once its handler is given, so add it in the phase whose dialog/page works; its dialog goes in `QuickActionDialogs.tsx`, keyed by Shared `uiStore`); `BranchSelector` same hide rules as phone; `UserMenu` (profile, My Wallet, Log Out w/ confirm).
- Dialogs: `ConfirmDialogHost` mounted once in `App.tsx`, answers every Shared `confirm()`. `FormDialog` (`shared/components/`) = the one form popup: X / Cancel / Esc go through Shared `useUnsavedChangesGuard` when `dirty` (feed it `useDirtyForm`); `useBeforeUnload` prompts browser reload/close when dirty; open dialogs register in `formDialogRegistry` (`src/state/`), where the single app-level `useNavigationBlocker` in `AppFrame` blocks menu links and browser Back while any dialog is dirty; backdrop click never closes; Enter submits; Save spins while `onSubmit`'s promise runs; `error` shows in `ErrorBanner` at top.
- Lists: every web list = `DataTable` (`shared/table/`, free MUI Data Grid: server paging up to 100 rows/page, no column sorting) fed by a `createPagedStore()` store (`src/state/`), whose `(query, window)` reader calls a Shared service method reading `I*Repository.findPage(query) → { rows, total }`. **Both** repository classes implement `findPage` (rule 5b). `BranchesPage` (`modules/admin/branches/`) = reference page, copy its shape. Rules: `docs/ui-patterns.md` → Web tables.
- Log out = `endWebSession()` (`src/state/webSession.ts`): Shared `endSession()`, then every web-only store under `src/state/` (each new one adds its reset to `WEB_STORE_RESETS`). Never call `endSession()` directly from a web page.
- Edge bundle: `npm run build-edge` writes the Shared code `customer-status` runs into `SubsTrack/supabase/functions/customer-status/_generated/` (committed — rebuild + commit after a month-rule change); `npm run deploy-customer-status` (in `Web/`) builds + deploys; `yarn deploy-customer-status-edge-function` (in `SubsTrack/`, also in `deploy-all-functions`) uses the committed bundle. Details + no-CLI route: docs/edge-functions.md → `customer-status`.
- Deploy: `Web/vercel.json` (installs Web + Shared dev deps, SPA rewrite). Vercel **preview** project until switch-over phase (H2); real address stays on Expo web until then.

### SuperAdminWeb (`SuperAdminWeb/`)

SaaS-owner page (tenants + options), plain JS + Vite 8 + `vite-plugin-singlefile` 2.3.x (Vite 8 support since 2.3.1; plugin sets Rolldown `codeSplitting: false` itself). Own package — never add anything to `SubsTrack/package.json` for it (#53). The one built file is the whole app: Vercel serves it (phones need a URL), or double-click it on a laptop.

```bash
cd SuperAdminWeb
npm install --ignore-scripts
cp .env.example .env      # VITE_SUPABASE_URL only — never a key
npm run build             # = node node_modules/vite/bin/vite.js build → dist/index.html, JS + CSS inlined, nothing else in dist/
npm run dev               # http://localhost:3100
```

- Open: double-click `dist/index.html` (file://, no server). First open shows one field "Paste service role key" → saved in that browser's `localStorage`; header **Forget key** clears it; 401 / bad key → cleared + asked again with a message (#10). Supabase REST answers file:// (origin `null`) with `Access-Control-Allow-Origin: *` — checked headless Chrome 2026-10-30. **Phones:** use the Vercel URL — opening the file from phone storage is unreliable (iPhone Files often runs no JavaScript).
- Key must be the **legacy `service_role` JWT** (`eyJ…`): Supabase 401s new `sb_secret_…` keys sent from a browser (User-Agent check); the page refuses `sb_secret_`, `sb_publishable_` and anon keys before any call.
- `vite.config.js` guards: missing / non-https / trailing-slash `VITE_SUPABASE_URL` → stop; any key-shaped `.env` value → stop; built page holding a key (`eyJ….eyJ…`, `sb_secret_…`) → deleted + build fails; a Shared file importing any package (i18next, React…) → build fails, because Vite would quietly bundle `Shared/node_modules`.
- Deploy: Vercel project, **Root Directory `SuperAdminWeb`**, keep "Include files outside the Root Directory" ON (build reads `../Shared/src`, as Web + Portal do); env var `VITE_SUPABASE_URL` (Production + Preview) — never a key. `vercel.json`: `npm install --include=dev` only (no Shared install: only package-free Shared files are imported, the guard stays honest), `npm run build`, `dist`, all paths → `/`. Headers: CSP `default-src 'none'`, inline script + style only (`'unsafe-inline'`: singlefile inlines everything, a hash would change every build), `connect-src https://*.supabase.co` (a pasted key can only travel to Supabase), `img-src data:`, `frame-ancestors 'none'` + `X-Frame-Options DENY`, `Referrer-Policy no-referrer`, `X-Robots-Tag noindex`, `Cache-Control no-store` (phones always get the latest build). Checked 2026-10-30: full UI flow under these headers, zero CSP reports; a fetch to any other host is blocked. New external resource (font, CDN, image host) → add it to the CSP or it silently fails.
- Layers: `modules/<m>/repository` (only Supabase caller, maps rows via Shared mappers, `BaseRepository.fail()` → friendly `AppError`, 401 → `InvalidKeyError`) → `services` (all rules; `tenantForm.js` = pure form rules) → `store` (`core/createStore.js`, write patches the store) → `ui` (DOM only, native `<dialog>`). Phone layout ≤ 640px (`main.css` media query): lists = `DataTable` rows shown as cards (each `td` carries `data-label`), form + details dialogs full screen, 16px inputs (no iOS zoom), 44px tap targets. `createTenant` order + rollback (#30); accept = one RPC call (#146).

### Website (`Website/`)
Marketing site, plain JS + Vite 8, multi-page (`index.html`, `privacy/`, `terms/`, `delete-account/` → `vite.config.js` `rollupOptions.input`). Own package, imports nothing from `Shared/`. Build stops if any of the 4 `VITE_*` vars in `.env.example` is missing (HTML `%VITE_X%` would ship as raw text). Site address is NOT a var: `siteUrlPlugin()` (`transformIndexHtml`, `order: "pre"`) swaps `%SITE_URL%` in `index.html` (og:image, og:url, hreflang, JSON-LD — crawlers run no JS, so it must be baked in) for `https://$VERCEL_PROJECT_PRODUCTION_URL` (Vercel system var, build time, shortest custom production domain else `.vercel.app`, same value on preview builds); off Vercel → `http://localhost:3000`. App links use the `WebsiteUrl` option — keep it equal to the live domain.
- Deploy: Vercel project, **Root Directory `Website`**; set the 4 env vars (Production + Preview); keep "Automatically expose System Environment Variables" ON (default). `vercel.json`: `npm install --include=dev`, `npm run build`, `dist`, `trailingSlash: false` (`/privacy/` → `/privacy`, one URL per page for search engines). **No catch-all rewrite** — real pages per folder, unknown path = 404. Headers: CSP `default-src 'self'`, `script-src 'self' 'unsafe-inline'` (inline theme/lang script in `index.html` `<head>`), `style-src` + `fonts.googleapis.com`, `font-src fonts.gstatic.com` (`main.css` `@import`), `connect-src https://*.supabase.co` (`packagePrices.js` reads `app_options`), `frame-ancestors 'none'` + `X-Frame-Options DENY`, `nosniff`, `Referrer-Policy strict-origin-when-cross-origin`. `wa.me` links are navigation, not CSP-bound. New external resource (font, CDN, image host, analytics) → add it to the CSP or it silently fails.

### Tests (`tests/`)

```bash
cd tests
npm install --ignore-scripts   # --ignore-scripts is required on the dev laptop
npm test                       # ~3s; `npm test -- suites/waterfall.test.ts` for one
npm run typecheck              # tsc over the suites + the app types they assert against
```

Jest + Babel over **money** code: waterfall, `buildMonthGrid`, customer badge, pay/void order rules, `ChargeService` / `CollectionService` / `LedgerService` / `SaleService`, custody, end-to-end money-conservation invariants. Services run for real against in-memory ledger (`helpers/fakeLedger.ts`) following the two repositories' documented contract; native modules = one-file stubs in `stubs/`. **A stub may fake a platform, never a rule.** Own `tsconfig.json` (none at repo root → IDE can't resolve any import without it); aliases `@shared/*` → `../Shared/src/*`, `@edge/*` → `../SubsTrack/supabase/functions/_shared/*`, `@/*` → `../SubsTrack/*` (offline-layer suites). `helpers/configureRuntime.ts` (Jest `setupFiles` entry) calls `configureShared()` once: phone's own ids adapter over node-crypto stub, memory storage, `helpers/fakeRepositories.ts` (in-memory `charge` / `collection` / `sale` fakes; any other repository key throws). `suites/sharedBoundary.test.ts` = guard keeping `Shared/src` free of React Native, Expo, app imports.

Separate package, never inside `SubsTrack/`: AGENTS.md §1.3 (#53). Jest not Vitest b/c laptop AV blocks spawning vendored tool binaries (esbuild can't run; Babel is pure JS). _Access is denied_ → `node node_modules/jest/bin/jest.js`.

Case numbering, invariants, do-not-delete regression list: `QA/money-unit-tests.md`. Everything else (screens, Supabase query layer, SQLite mirror, RLS) verified manually via the running app against `QA/`.

### Shared (`Shared/`)

```bash
cd Shared
npm install --ignore-scripts   # types for tsc and the editor only — no app loads Shared/node_modules
npx tsc --noEmit
```

Source only — nothing builds/publishes it. SubsTrack's Metro bundles straight from `../Shared/src` (Shared change ships OTA like any `src/` change); Vite does same for Portal + `Web/`. **Adding a library Shared imports:** list it in `Shared/package.json` `peerDependencies` **and** `devDependencies` (pinned to SubsTrack's version), install it in every app reaching that file. Metro resolves bare imports only from `SubsTrack/node_modules` and blocks `Shared/node_modules`; Vite dedupes the peer list → each app gets ONE copy. `tsc` has no blockList: each app's tsconfig `paths` pins `i18next` + `@supabase/supabase-js` to its own `node_modules` (#188). Never make `Shared/` an npm workspace — hoisting changes OTA fingerprint (#53). NOT fingerprint inputs: `Shared/package.json` (outside Expo project), `metro.config.js`, `babel.config.js`, `tsconfig.json`.

### Releasing SubsTrack — OTA updates (EAS Update)

Default to OTA publish; build only when something **native** changed.

```bash
npm run ota-prod                        # publish JS to the production channel (prompts for a message)
npm run ota-prod -- -m "fix debt tile"  # …or pass the message
npm run ota-preview                     # same, to the preview channel
npm run ota-fingerprint                 # print the local runtime fingerprint
npm run build-preview / build-prod      # full rebuild — only when the table below says so
npm run build-prod-apk                  # production as an installable APK (profile production-apk = production + android.buildType apk, same channel)
```

|Ships OTA ✅|Needs rebuild + reinstall ❌|
|-|-|
|anything in `src/`, `app/`, `../Shared/src/`, locale JSON, Tailwind styles, bundled `assets/`|new/upgraded **native** library or config plugin|
|additive columns in SQLite mirror `tables.ts` (`applySchema.ts` `ALTER`s them in)|Expo SDK / React Native upgrade|
|new Supabase queries + edge-function call sites|app icon, splash, permissions, `android.package`|

Both OTA scripts pass `--environment` (= channel name; required since SDK 55) → the update inlines ONLY that EAS environment's variables, never `.env`. Empty EAS environment = app throws at start on every phone (#187).

Postgres changes are server-side, unrelated — but run `script.sql` **before** publishing an update that reads a new column. Non-additive local-schema changes still not reconciled on either side.

`runtimeVersion` = `{ policy: "fingerprint" }`: only matching builds receive an update → forgotten rebuild = "no update arrives", never a crash. **Main trap**: `package.json` → `scripts` + raw bytes of `eas.json` / `.gitignore` feed it; repo-root `.gitattributes` (`* text=auto eol=lf`) stops CRLF drift (→ #53b). Read #53 / #53b before changing scripts or native deps, or if an update never arrives. Channels on `eas.json` build profiles (`development` / `preview` / `production`); a build w/ no channel can never receive an update. Rollback `eas update:rollback`; promote preview → production `eas update:republish`.

### Auto deploy (GitHub Actions)

`.github/workflows/deploy.yml`. PR → master: money tests only. Push/merge to master: tests → then ONLY what the diff (last successful master run's `head_sha`..sha, via `gh api …/runs?status=success`, `actions: read`) touched — a failed run's changes carry to the next push — in this order: `sql scripts/migration.sql` or `script.sql` → psql runs migration then script (`ON_ERROR_STOP`) → edge fns if `SubsTrack/supabase/`, `Shared/src/` or `Web/scripts/build-edge.mjs` → `node scripts/build-edge.mjs` in `Web/` + `supabase functions deploy` (all; per-fn `verify_jwt` from `SubsTrack/supabase/config.toml` — new fn = new `[functions.x]` entry, public fn `verify_jwt = false`) → OTA if `SubsTrack/` (not `supabase/`) or `Shared/src/`. A failed step stops the later ones. `supabase functions deploy --remote=<ref> --yes` (new CLI refuses to prompt in CI). Manual run (Actions → Run workflow) / no earlier success / last success not an ancestor (force-push) = everything. One deploy at a time (`concurrency`).
- OTA = matrix `preview` + `production` (channel = `--environment` = eas.json profile), `fail-fast: false`. Guard per channel: `print-fingerprint.js android` vs `eas build:list --channel <c> --runtime-version` → no finished build with that runtime on that channel = native change → job fails ("make a new build") instead of a silent no-op publish (#53). Official `continuous-deploy-fingerprint` action (auto build-or-update) not used: README says "not yet ready for use" (2026-11). CI runs Linux + LF + `npm ci` → same fingerprint as EAS builds.
- Secrets (repo → Settings → Secrets → Actions): `SUPABASE_DB_URL` = **Session pooler** string (runners are IPv4-only; direct `db.<ref>.supabase.co` is IPv6), `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF`, `EXPO_TOKEN`.
- Forced-update SQL: merge would run SQL immediately → split into 2 PRs: (1) `CLIENT_VERSION` bump (OTA ships) → set `MinClientVersion` → (2) the SQL.
- `reset.sql` never runs. `SubsTrack/package.json` untouched (#53).

### Forced update (MinClientVersion)

A DB change older app code must not write through (non-additive column, changed meaning): 1. bump `CLIENT_VERSION` (`Shared/src/modules/options/utils/clientVersion.ts`); 2. ship it (`npm run ota-prod`, or a build if native changed) + deploy `Web/`; 3. SuperAdminWeb → Options → `MinClientVersion` = new number (set `AppDownloadUrl` first if old phones need a new build); 4. only then run the SQL. Older phones stop pushing/pulling and show "Update needed"; older web tabs ask to reload. Same steps (no SQL) move phones onto a new native build after a fingerprint change: old builds never get another OTA. Last bump: 1 → 2 (2026-11-18, fingerprint change from `SubsTrack/package.json` scripts). Human step list per build: `build-checklist.md`. Rule + UI: docs/features.md → Legal Links, Account Deletion, Forced Update.

In-app `useAppUpdate` + `<UpdateBanner>` (mounted once in `app/(app)/_layout.tsx`) download in background, re-check every foreground, show "New version ready → Restart" pill. Both no-op on web + in dev builds.
