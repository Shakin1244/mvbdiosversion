# MVBD Mini App - iOS (SwiftUI + WKWebView)

Native iOS shell around the real site **https://mvbds.xyz/**. The site is loaded as-is; nothing is redesigned.
The Xcode project is generated in the cloud by XcodeGen, so you never create an `.xcodeproj` yourself.

## Folder structure (must be exactly like this in GitHub)

```
project.yml
codemagic.yaml
README.md
Sources/
  MVBDApp.swift          app entry + AppConfig (URL, allowed hosts, colours)
  ContentView.swift      splash/loading, progress line, offline/error screen
  WebView.swift          SwiftUI <-> WKWebView bridge
  WebViewStore.swift     all WebView logic (navigation, downloads, popups, refresh, offline)
Resources/
  Assets.xcassets/
    Contents.json
    AppIcon.appiconset/  AppIcon.png (1024x1024) + Contents.json
    LaunchBackground.colorset/Contents.json
    AccentColor.colorset/Contents.json
```
`Info.plist` is produced by XcodeGen from the `info:` section of `project.yml` (permissions, orientations, launch screen).

## Upload to GitHub from a phone
1. github.com > New repository (e.g. `mvbd-ios`) > Create.
2. For every text file: **Add file > Create new file**, type the full path in the name box
   (typing `Sources/ContentView.swift` creates the folder), paste the code, **Commit**.
3. For `AppIcon.png`: open the folder `Resources/Assets.xcassets/AppIcon.appiconset` on GitHub,
   **Add file > Upload files**, choose the PNG, Commit. (Replace it later with your own 1024x1024 logo, no transparency.)

## Step 1 - test that the code compiles (free, no Apple account)
1. codemagic.io > Sign up with GitHub > **Add application** > pick the repo > choose **codemagic.yaml** as the configuration.
2. Start a build with workflow **build-check**. Green = code compiles.

## Step 2 - build a real iPhone app (needs Apple Developer Program, USD 99/year)
1. developer.apple.com > enrol (can be done from iPhone with the Apple Developer app).
2. appstoreconnect.apple.com > Users and Access > Integrations > App Store Connect API > generate a key
   (Admin/App Manager role). Download the .p8 (only once), note Issuer ID and Key ID.
3. Codemagic > Teams > Personal account > Integrations > App Store Connect > add the key.
   Name it exactly **Codemagic** (or change `app_store_connect:` in `codemagic.yaml`).
4. App Store Connect > Apps > + > New App. Bundle ID must equal `com.mvbd.miniapp`
   (or your own; then change it in `project.yml` and twice in `codemagic.yaml`).
5. Codemagic > start workflow **ios-testflight**. When finished the build appears in TestFlight.
6. iPhone: install the TestFlight app > accept the invite > install MVBD Mini App.

## Step 3 - App Store
App Store Connect > your app > add screenshots, description, privacy policy URL, support URL, age rating >
select the TestFlight build > Submit for Review.

## Things you can edit (all in `Sources/MVBDApp.swift`, `AppConfig`)
- `internalHosts`: domains that stay inside the app. Add any domain your login or video player needs inside the app.
- `background` / `accent`: replace with the exact colours of your site.

## Known limits / review notes
- Google/Facebook sign-in is blocked by those providers inside any embedded WebView; email login on the site works.
- Apple Guideline 4.2 (minimum functionality) and 5.2 (intellectual property) apply. Be ready to show proof that you have the rights
  to the content. Approval cannot be guaranteed.
- Not verified because the site content could not be fetched: video player type, login method, download links.
  Test these on TestFlight and tell me what misbehaves.
