# Fonts

Fonts are bundled instead of fetched at runtime (no `google_fonts`), so the app is offline-first
and looks identical on every platform. Both families are SIL OFL 1.1; the licence texts
(`OFL-Inter.txt`, `OFL-Vazirmatn.txt`) are declared as assets in `app/pubspec.yaml`.

| family | use | weights (files in this folder) | source |
|---|---|---|---|
| Inter | Latin text, every figure, the wordmark | 400 `Inter-Regular.ttf`, 500 `Inter-Medium.ttf`, 600 `Inter-SemiBold.ttf` (wordmark only) | https://rsms.me/inter/ |
| Vazirmatn | Persian text (fallback after Inter) | 400 `Vazirmatn-Regular.ttf`, 500 `Vazirmatn-Medium.ttf` | https://github.com/rastikerdar/vazirmatn |

The UI uses two weights, 400 and 500. Do not add Bold files.

Font chain: Inter, then Vazirmatn, then the system font (`Fonts` in `lib/theme/typography.dart`).
Figures always use Inter with tabular figures and slashed zero (`numberStyle`).

`app/test/theme_test.dart` checks that these files exist, that every `.ttf` here is declared in the
pubspec with the weights above, and that nothing else is declared.
