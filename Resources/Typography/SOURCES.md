# Bundled SAT typography

Unmodified upright variable TTFs from Google Fonts, downloaded 2026-12-21.
Both include Cyrillic. The adjacent OFL files retain the upstream copyright
and SIL Open Font License 1.1. Fonts are loaded locally via UIAppFonts;
there is no runtime download.

| File | Pinned upstream source | SHA-256 |
| --- | --- | --- |
| NunitoSans-Variable.ttf | [google/fonts, 8b0a1d0](https://github.com/google/fonts/blob/8b0a1d0f5983c89bc2b93f1b5fb55f9e252744b5/ofl/nunitosans/NunitoSans%5BYTLC%2Copsz%2Cwdth%2Cwght%5D.ttf) | f934d7142fb4784bf828da485b7dcbd90c0c80d514e9d49a5da0ed3a1ae2491d |
| Montserrat-Variable.ttf | [google/fonts, 2697569](https://github.com/google/fonts/blob/26975696d3c3e450ebae6be2da3f2b86ad65500e/ofl/montserrat/Montserrat%5Bwght%5D.ttf) | 0f7b311b2f3279e4eef9b2f968bcdbab6e28f4daeb1f049f4f278a902bcd82f7 |

CoreText reports base PostScript names `NunitoSans-12ptExtraLight` and
`Montserrat-Thin`. These names identify the variable fonts, not the weight
used by the UI. SATTypography explicitly sets `wght` to 800 for Nunito Sans,
400 for Montserrat text/metrics, 500 for captions, and 600 for buttons/statuses (I19). Nunito Sans also
uses `wdth=100`, `opsz=12`, `YTLC=500` to match the approved Figma styles.

Nunito Sans axes: wght 200–1000 (default 200), wdth 75–125 (100),
opsz 6–12 (12), YTLC 440–540 (500). Montserrat: wght 100–900 (100).
Native iOS tests are maintained to verify the effective axes, including default axes omitted
from CTFontCopyVariation, registration, glyph fallback, and Dynamic Type.

The Typography folder is copied as a folder resource into the app target,
preserving these filenames. UIAppFonts lists only the two TTF files.
