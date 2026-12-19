# Branding

Our build must not be branded "Mattermost" (trademark; CLAUDE.md rule 12). Product name, logo and colors come
from **one** branding module. The module itself is ticket **P0-01** in `docs/plans/phase-1-professional.md`;
this file is its specification and the list of "Mattermost" strings a human must review.

## The module (P0-01, to build)

| Item | Placeholder | Where it will be applied |
|------|-------------|--------------------------|
| Product name | `<OUR_PRODUCT_NAME>` | `TeamSettings.SiteName` default (`server/public/model/config.go:159`, `TeamSettingsDefaultSiteName`), i18n `{siteName}` values, emails, page titles |
| Short name / bot display | `<OUR_PRODUCT_SHORT_NAME>` | system bot, notifications |
| Logo (SVG + PNG 50/64/512) | `branding/logo.*` | `webapp/channels/src/images/logo.png`, `icon50x50.png`, `icon64x64.png`, `logo-email.png`, `favicon/`, `browser-icons/` |
| Colors | `branding/theme.json` | default theme, login page |
| Support/about URLs | `<OUR_SUPPORT_URL>`, `<OUR_SOURCE_URL>` | About dialog, help links, AGPL source link |

Design rules:

- One source: `branding/brand.json` (name, URLs, colors) plus `branding/assets/`. Build steps copy and apply them;
  nothing else hard-codes the brand.
- Prefer configuration that Team Edition already allows without a license: custom brand image and text and the
  site name (`EnableCustomBrand`, `CustomBrandText`, `SiteName`). Core changes only where defaults are compiled
  in (proposed P1 C-03).
- New user-facing strings use `{siteName}` or our brand values, never the literal word "Mattermost".

## Remaining "Mattermost" strings (human review)

Counted on 2026-12-19 (English catalogs only; other locales follow from translation runs):

| Catalog | Entries whose text contains "Mattermost" | Lines mentioning it (incl. translator descriptions) |
|---------|------------------------------------------|------------------------------------------------------|
| `server/i18n/en.json` | 106 | 290 |
| `webapp/channels/src/i18n/en.json` | 310 | 495 |

Not yet counted (P0-01 will inventory them): email templates (`server/templates/`), images and favicons
(`webapp/channels/src/images/`), the `TeamSettingsDefaultSiteName` constant, mobile/desktop app names, push
notification text, docker image names and labels, the `mmctl` CLI name, and the about dialog.

Review rule: replace the brand where users see it; keep "Mattermost" where it is a technical identifier or an
attribution that the AGPL notices require (copyright headers, `LICENSE.txt`, `NOTICE.txt`, API paths, plugin
API names, module paths). A human decides each borderline case.
