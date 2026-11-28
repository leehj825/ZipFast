# Google Play listing

Everything the Play Console asks for, in the layout used by [fastlane supply](https://docs.fastlane.tools/actions/supply/)
(`fastlane/metadata/android/<locale>/`), so it can be uploaded by hand or automated later.

| Console field | File | Limit |
| --- | --- | --- |
| App name | `title.txt` | 30 characters |
| Short description | `short_description.txt` | 80 characters |
| Full description | `full_description.txt` | 4000 characters |
| App icon | `images/icon.png` | 512 x 512 PNG |
| Feature graphic | `images/featureGraphic.png` | 1024 x 500 |
| Phone screenshots | `images/phoneScreenshots/1..5.png` | 1080 x 1920, 2 to 8 images |

Locales: `en-US` (default) and `ko-KR`.

## Uploading by hand
Play Console, then your app, then *Grow* / *Store presence* / *Main store listing*: paste the three text files, upload the
icon, feature graphic and the five screenshots in order. For Korean use *Manage translations*, then add Korean, and paste
the `ko-KR` files and images. The categories, contact details, privacy policy URL, content rating, Data safety form and ads
declaration are separate Console forms (see the main README, "Release builds and signing").

## How the images are made (all reproducible)
1. `STORE_OUT=store/raw/en-US flutter test tool/store_screenshots_test.dart` renders the **real app screens** with sample
   data into `store/raw/en-US/` (for Korean add `STORE_LOCALE=ko`; that run needs a Hangul font, `STORE_CJK_FONT`).
2. `python3 tool/make_store_assets.py` adds the captions and device frames, builds the feature graphic and copies the icon.
3. The icon comes from `tool/make_icon.py` (`assets/icon/play_store_512.png`).

Edit the captions and texts in `tool/make_store_assets.py` / the `.txt` files and re-run. The screenshots show sample file
names and sizes only; no personal data.
