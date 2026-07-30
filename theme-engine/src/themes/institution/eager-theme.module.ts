import { NgModule } from '@angular/core';

/**
 * Empty by design. This theme extends 'dspace' (see
 * src/config/default-app-config.ts) and overrides nothing yet — it exists
 * so a real deployment can start theming by adding ONE overridden component
 * at a time under src/themes/institution/app/..., declaring it here, and
 * nothing else. See README.md "Adding a theme" section.
 *
 * Do not declare components here that aren't actually overridden — an
 * empty EagerThemeModule is the correct, working state for an unthemed
 * deployment; it is not a placeholder to be filled in wholesale.
 */
@NgModule({
  imports: [],
})
export class EagerThemeModule {
}
