# DSpace 9 Angular theme engine

A clean, **uncustomized** [dspace-angular](https://github.com/DSpace/dspace-angular)
`dspace-9.3` checkout with the theme mechanism already wired in and ready to
use, plus a production Docker build. This is the base to build a real,
component-level institutional theme on top of DSpace 9 — for logo/favicon/colour-only
branding, the lighter-weight `DARE-DSPACE-9-INSTALLATION-PACKAGE` engine
(which overlays assets on the official prebuilt image, no source build) is
usually enough. Use this repo when you need to change actual page structure
or content — the DARE 8.1 homepage banner customization is the proven
example of the workflow below.

## What's already done for you

| File | State |
|---|---|
| `src/themes/institution/` | New, empty theme. Extends `dspace`, overrides nothing yet. Builds and runs exactly like stock DSpace until you add something. |
| `src/config/default-app-config.ts` | `institution` registered in `themes: ThemeConfig[]`, listed first (priority), matches every route. |
| `src/themes/eager-themes.module.ts` | Imports `InstitutionEagerThemeModule`. |
| `angular.json` | `institution-theme` CSS bundle registered alongside `dspace-theme`/`custom-theme`. |
| `src/themes/institution/styles/*.scss` | Empty override hooks (Sass variables, CSS variables, global styles) — same pattern as the official `custom` theme scaffold, copied in. |
| `src/themes/institution/assets/i18n/en.json5` | Empty — add translation keys here, not hardcoded strings. |
| `Dockerfile` | Production multi-stage build (replaces the stock single-stage dev image, kept as `Dockerfile.dev`). Runs `merge-i18n` automatically. |

The stock `src/themes/custom/` scaffold is also still here, untouched — DSpace's
own reference example showing every eager component that *can* be themed. Use it
as a lookup when you need to find a component's real name/path; don't enable it
wholesale.

## Adding a theme — the proven workflow

This mirrors exactly what worked for the DARE 8.1 homepage customization:

1. **Override only what you actually need to change.** Don't copy an entire
   page component into the theme "to be safe" — find the specific
   component (e.g. `src/app/home-page/home-news/home-news.component.ts`),
   create the matching path under `src/themes/institution/app/...`, and
   `extends` the base component:

   ```ts
   import { Component } from '@angular/core';
   import { HomeNewsComponent as BaseComponent } from '../../../../../app/home-page/home-news/home-news.component';

   @Component({
     selector: 'ds-themed-home-news',
     styleUrls: ['./home-news.component.scss'],
     templateUrl: './home-news.component.html',
     standalone: true,
     imports: [/* ... */],
   })
   export class HomeNewsComponent extends BaseComponent {
     // only the overridden bits
   }
   ```

2. **Declare it** in `src/themes/institution/eager-theme.module.ts`'s
   `imports`/`declarations` (only components that are *eagerly* loaded —
   header, footer, navbar, home page pieces — need this; a lazily-routed
   page needs a `lazy-theme.module.ts` instead, which this repo doesn't
   have yet since nothing needs it).
3. **Use translation keys**, not hardcoded strings, and add them to
   `src/themes/institution/assets/i18n/en.json5`.
4. **Never edit files outside `src/themes/institution/`** and never leave
   backup files (`*.before-*`, `*.bak`) under `src/` — if a change doesn't
   belong in the theme folder, it's the wrong approach.

## Build

```bash
npm ci
CYPRESS_INSTALL_BINARY=0 npm ci   # if the plain npm ci above fails downloading Cypress's e2e binary — not needed to build
npm run merge-i18n -- -s src/themes/institution/assets/i18n
NODE_OPTIONS=--max_old_space_size=4096 npm run build:prod
```

Or just build the Docker image directly — it runs all of the above:

```bash
docker build -t institution-dspace-angular:9.3 .
```

## Test before replacing production

Same discipline as every other engine in this fleet: build, run on a spare
port, verify in a real browser, only then touch the running deployment.

```bash
docker run --rm -p 4001:4000 institution-dspace-angular:9.3
```

Check against `http://<server>:4001/`:
- [ ] Homepage loads
- [ ] Your theme's changes actually appear (and no raw i18n keys like
      `repository.title.prefix` — that means the `merge-i18n` step didn't run)
- [ ] Search, browse, an item page, and REST connectivity all still work

A bare `docker run` won't reach a real backend unless you also pass
`DSPACE_REST_HOST`/`DSPACE_REST_PORT` (or mount a `config.yml`) pointing at
it — see the DARE 8.1 engine's README for the exact env var contract, which
DSpace 9 uses unchanged.

## Known unverified piece

Built without Docker Hub access in this environment, so the actual
`docker build` has not been run end-to-end here. The equivalent local
build (`npm ci` + `npm run merge-i18n` + `npm run build:prod`, without
Docker) is what's been verified — see the commit history for the exact
output. Run the Docker build on a real server before trusting it in
production, same as every other engine in this fleet.
