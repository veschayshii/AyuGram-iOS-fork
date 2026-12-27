# Сборка IPA для AyuGram-iOS

Собрать `.ipa` можно только на macOS с Xcode (или в GitHub Actions на macOS-раннере). На Windows собрать iOS-приложение нельзя.

## Вариант 1. GitHub Actions (без своего Mac)

Форк `mapix3/AyuGram-iOS` уже содержит workflow `.github/workflows/ayugram-ios.yml`.

1. Сделай форк репозитория (или используй свой).
2. В **Settings → Secrets and variables → Actions** добавь:
   - `TELEGRAM_API_ID` — с https://my.telegram.org
   - `TELEGRAM_API_HASH` — с https://my.telegram.org
   - `APPLE_TEAM_ID` — 10-символьный Team ID из Apple Developer
   - `APP_BUNDLE_ID` — свой bundle id, например `com.example.ayugram`
3. **Actions → AyuGram iOS → Run workflow**, выбери вариант (`standard` / `custom`).
4. После завершения скачай артефакт с `.ipa`.

Workflow использует macOS-раннер с Xcode версии из `versions.json` (сейчас Xcode 27 / iOS 13.x) и идёт несколько часов. Подписанный `.ipa` требует сертификат и provisioning profile; артефакт из CI обычно неподписанный — подпиши его AltStore / SideStore / Sideloadly / ESign / Feather.

## Вариант 2. Локально на Mac

```bash
git clone --recursive -j8 -b custom https://github.com/mapix3/AyuGram-iOS.git
cd AyuGram-iOS

python3 -u build-system/Make/Make.py \
  --bazelUserRoot=/private/var/tmp/_bazel_containerhost \
  build \
  --configurationPath=build-system/appstore-configuration.json \
  --codesigningInformationPath=build-system/fake-codesigning \
  --configuration=release_arm64 \
  --buildNumber=1
```

Требования: macOS нужной версии, Xcode из `versions.json`, Python 3.12, Bazel (скачивается скриптом), ~60+ ГБ свободного места. Готовый `.ipa` появится в `build/artifacts/`.

## Проверка ядра перед сборкой

```bash
cd Swiftgram/AyuGramCore   # или AyuGramCore в корне
swift test
```

Workflow `.github/workflows/ayugram-core-tests.yml` запускает эти тесты на `macos-15` при каждом push/PR.

## Ограничения

- Apple ID / платный аккаунт разработчика нужен для установки на устройство дольше 7 дней.
- Неофициальные сборки AyuGram нарушают ToS Telegram в части ghost mode — используй на свой риск.
- Проект не связан с Telegram Messenger Inc.
