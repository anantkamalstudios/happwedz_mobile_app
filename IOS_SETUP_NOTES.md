# iOS Setup Notes (Happy Wedz)

Ye file iOS-side ki saari configuration record karti hai. **Android project ke GitHub branch
(`recovered-local-code`) mein `ios/` folder update nahi hai** (Podfile, entitlements,
GoogleService-Info.plist, AppDelegate wagairah wahan nahi hain), isliye jab bhi Android ka code
merge/pull karo, **`ios/` folder hamesha is repo (iOS Mac) ka hi rakhna hai**.

Branch: `prathamesh-ios-app` (iOS), Android CI wali branch: `recovered-local-code` (sirf pull, kabhi push nahi).

---

## 1. Merge rule (sabse zaroori)

| Cheez | Kiska rakhna hai |
|---|---|
| `ios/**` (Podfile, Podfile.lock, Runner.xcodeproj, Info.plist, entitlements, AppDelegate, GoogleService-Info.plist) | **iOS (local)** |
| `lib/**` (Dart code, Google + Apple sign-in logic `lib/main.dart` + `lib/authservice.dart`) | **Android branch (origin)** - latest hai |
| `pubspec.yaml`, `pubspec.lock` | **Android branch (origin)** - isme sab iOS packages bhi hain |
| `android/**`, `.github/**`, `assets/**` | **Android branch (origin)** |
| `backend/` (React web reference) | `.gitignore` mein hai, git mein track nahi hota |

Merge ke baad `ios/` mein sirf wahi diff hona chahiye jo is file mein likha hai.

**Exception:** Android branch ne `ios/Runner/Info.plist` mein 2 cheezein badli thi (push notifications release):
`UIBackgroundModes -> remote-notification` aur `NSPhotoLibraryAddUsageDescription` ka naya text. Ye dono
Info.plist mein merge kar di gayi hain, baaki sab iOS ka hi hai.

## 2. App identity

| Item | Value |
|---|---|
| Bundle ID (Runner) | `com.happy.happyWedz` |
| Bundle ID (RunnerTests) | `com.example.happyWedz.RunnerTests` |
| Apple Team | `6629B5W5MT` |
| Signing | Automatic, `Apple Development` identity |
| iOS Deployment Target | **15.0** (Podfile + Runner target) |
| Swift | 5.0 |
| Display name | Happy Wedz |
| Version | `FLUTTER_BUILD_NAME` / `FLUTTER_BUILD_NUMBER` pubspec `version:` se aata hai |
| App Store category | `public.app-category.business` (`INFOPLIST_KEY_LSApplicationCategoryType`) |

### App version (iOS ka alag hai - merge mein dhyan rakho)

`pubspec.yaml` ka `version:` iOS branch par **`1.5.3+15`** hai; Android branch (`recovered-local-code`) par `1.0.0+xx` hota hai.
Merge karte waqt `version:` line par conflict aaye to **iOS wali (`1.5.x+N`) hi rakho**.

Kyun: app ka mandatory-update popup (`lib/core/services/update_service.dart`) installed version (pubspec se) ko
App Store ke live version se compare karta hai. Installed `1.0.0` aur store `1.5` ho to "Update Available" popup aata hai
jo app block kar deta hai.

- App Store/TestFlight: 1.5 live, 1.5.0 (11), 1.5.1 (12) - **1.5.1 approved, uski train band hai (Apple error 90062/90186)**, isliye naya version 1.5.2 (14) bana, phir 1.5.3 (15)
- **Jo version ek baar approve/release ho gaya use dobara upload nahi kar sakte** - agle upload par `X.Y.Z` badhana hi padega (sirf build number nahi).
- Har naye TestFlight/App Store upload se pehle `+N` (build number) badhao; version `X.Y.Z` store ke live version se **>=** hona chahiye.
- Version badalne ke baad full rebuild/re-run chahiye (hot restart se Info.plist ka version nahi badalta).

## 3. Firebase (iOS)

- File: `ios/Runner/GoogleService-Info.plist` (git mein tracked hai, **replace/delete mat karna**).
- Firebase project: `happywedz-9e055`
- iOS `BUNDLE_ID` plist mein: `com.happy.happyWedz` (Runner ke bundle ID se match hona zaroori hai).
- `REVERSED_CLIENT_ID` = Info.plist ke `CFBundleURLSchemes` wali value (Google Sign-In callback).
  **GoogleService-Info.plist replace karo to Info.plist ka URL scheme bhi naye `REVERSED_CLIENT_ID` se update karna zaroori hai.**
- Plist 18-Dec-2026 ko dobara download karke replace ki gayi (naya iOS OAuth client:
  `5404414440-5glvsuqtqatq7afcvqlo8m0ipodcvfsq`). Project, bundle ID aur API key same rahe.
- `lib/main.dart` ka `serverClientId` **web client** (type 3) hai, plist badalne se wo nahi badalta.
- `android/app/google-services.json` mein purana iOS client (`...h9lrfcs3...`) abhi bhi `other_platform_oauth_client` mein hai.
  Android ke liye harmless hai; Android PC par Firebase se naya `google-services.json` download karna ho to wahin se karo.
- `AppDelegate.swift` mein `import Firebase` + `FirebaseApp.configure()` **native side par** hota hai,
  phir `GeneratedPluginRegistrant.register(with: self)`. Dart side `Firebase.initializeApp()` bhi chalta hai.
- Info.plist: `FirebaseAppDelegateProxyEnabled = true`.

## 4. Sign-in (Continue with Google + Sign in with Apple)

Code `lib/main.dart` (`_signInWithGoogle`, `_signInWithApple`) mein hai. Android branch ke `main.dart`
mein dono already hain, Apple button sirf `Platform.isIOS` par dikhta hai.

**Google Sign-In ke liye iOS requirements**
- `CFBundleURLTypes` -> URL scheme = `REVERSED_CLIENT_ID`
  (`com.googleusercontent.apps.5404414440-5glvsuqtqatq7afcvqlo8m0ipodcvfsq`)
- `LSApplicationQueriesSchemes` -> `google`, `com.googleusercontent.apps`
- `GoogleService-Info.plist` sahi bundle ID ke saath

**Sign in with Apple ke liye iOS requirements**
- `ios/Runner/Runner.entitlements`:
  ```xml
  <key>com.apple.developer.applesignin</key>
  <array><string>Default</string></array>
  ```
- `Runner.xcodeproj` mein `CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements` (Debug/Release/Profile teeno)
- Info.plist: `NSAppleIDUsageDescription`
- Apple Developer portal par App ID `com.happy.happyWedz` ke liye "Sign In with Apple" capability ON honi chahiye.
- Sign in with Apple **simulator/real device par Apple ID logged-in** hone par hi chalta hai.

## 5. Info.plist - permissions aur keys (poori list)

| Key | Kyun |
|---|---|
| `NSLocationWhenInUseUsageDescription` | City-based venues/vendors (geolocator) |
| `NSLocationAlwaysAndWhenInUseUsageDescription` | geolocator |
| `NSPhotoLibraryUsageDescription` | image_picker (photo select/upload) |
| `NSPhotoLibraryAddUsageDescription` | images save karna |
| `NSCameraUsageDescription` | image_picker camera |
| `NSAppleIDUsageDescription` | Sign in with Apple |
| `CFBundleURLTypes` | Google Sign-In reversed client ID |
| `LSApplicationQueriesSchemes` | `google`, `com.googleusercontent.apps` |
| `FirebaseAppDelegateProxyEnabled` | Firebase |
| `CADisableMinimumFrameDurationOnPhone` | 120Hz devices |
| `UIBackgroundModes` -> `remote-notification` | FCM push notifications (naya, push_service ke liye) |

Origin ke `lib` ka code `tel:`, `mailto:`, `sms:`, `whatsapp:`, `upi:` links `url_launcher` se kholta hai.
`LSApplicationQueriesSchemes` mein sirf `canLaunchUrl` ke liye schemes chahiye hote hain; agar kisi jagah
`canLaunchUrl(whatsapp://...)` use ho aur iOS par false aaye, to `whatsapp`, `upi`, `tel`, `sms` yahan add karna.

## 6. Entitlements (`ios/Runner/Runner.entitlements`)

`com.apple.developer.applesignin` aur `aps-environment = development` (push ke liye). Archive/TestFlight/App Store build mein Xcode automatic signing isse khud `production` kar deta hai.

**Push notifications (Android branch se aaya feature) - iOS status**

Code side (done):
- `Runner.entitlements` -> `aps-environment`
- `Info.plist` -> `UIBackgroundModes: remote-notification`
- `AppDelegate.swift` -> `UNUserNotificationCenter.current().delegate = self` (foreground banners ke liye,
  kyunki `push_service.dart` foreground push khud `flutter_local_notifications` se dikhata hai aur FCM ka
  foreground alert `false` rakhta hai)
- `FirebaseAppDelegateProxyEnabled = true` (APNs token swizzling se Firebase ko mil jata hai)

Apple/Firebase portal side (code se nahi hota):
1. [x] **App ID par Push Notifications capability** - Xcode (Signing & Capabilities) mein Push Notifications dikh rahi hai, signing error nahi.
2. [x] **Background Modes -> Remote notifications** - Xcode mein tick hai (Info.plist mein bhi hai).
3. [x] **Firebase APNs Authentication Key (.p8)** - Firebase Console -> Cloud Messaging -> iOS app mein upload ho chuki hai
   (Key ID + Team ID `6629B5W5MT`). Dhyan rahe: Firebase mein jo Team ID diya hai wo Xcode ke Team ("DREAMS TO FLY") ka hi hona chahiye.
4. [ ] Real iPhone par test: login karo, permission Allow karo, Firebase se test message bhejo (background / killed / foreground).
   Push simulator par nahi aata.
5. [ ] Backend se iOS push: app token `platform: 'ios'` ke saath register karti hai; server ko FCM se iOS push bhejna aana chahiye.

Agar 1-3 mein se kuch missing ho, app crash nahi hogi - `push_service.dart` mein APNs token null ho to token register kiye bina
return ho jata hai (try/catch bhi hai) - bas iOS par push nahi aayega.

## 7. Podfile (`ios/Podfile`)

- `$FirebaseSDKVersion = '12.19.0'` (Podfile ke top par) - **zaroori, hatana mat.**
  `firebase_core 4.15.2` Firebase iOS SDK 12.19.3 maangta hai, lekin CocoaPods trunk par `FirebaseAnalytics`
  sirf 12.19.0 tak hai (Firebase ne Oct 2026 ke baad CocoaPods par naye versions publish karna band kar diya).
  Bina is pin ke `pod install` fail hota hai: `None of your spec sources contain a spec satisfying the dependency: FirebaseAnalytics (= 12.19.3)`.
  Sabhi FlutterFire plugins (`firebase_*`, `cloud_firestore`) ye global variable padhte hain. pubspec Android ke saath same rehta hai.
- `platform :ios, '15.0'`
- `use_frameworks!`
- `post_install` mein saare pods ke liye `IPHONEOS_DEPLOYMENT_TARGET = '15.0'` force kiya hai
- `Runner` + `RunnerTests` targets
- `ios/Flutter/Debug.xcconfig` / `Release.xcconfig` mein `Pods-Runner.*.xcconfig` include hai (CocoaPods ke liye zaroori)

**Note:** `permission_handler` ke liye Podfile mein `PERMISSION_*` preprocessor macros abhi nahi hain.
Origin ke `lib` mein `Permission.storage` / `manageExternalStorage` sirf commented-out code mein hai, runtime par koi permission_handler request nahi hoti, isliye iOS par issue nahi.
Agar kal ko iOS par `Permission.camera/photos/location` runtime request lagani ho, to Podfile `post_install` mein
`GCC_PREPROCESSOR_DEFINITIONS` ke andar `PERMISSION_CAMERA=1`, `PERMISSION_PHOTOS=1`, `PERMISSION_LOCATION=1` add karna.

## 8. AppDelegate (`ios/Runner/AppDelegate.swift`)

```swift
import UIKit
import Flutter
import Firebase

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(_ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    FirebaseApp.configure()
    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
```

## 9. iOS-relevant Flutter packages (pubspec.yaml)

Ye sab Android branch ke `pubspec.yaml` mein bhi hain, to pubspec origin ka lena safe hai.

| Package | iOS ke liye kya chahiye |
|---|---|
| `google_sign_in`, `firebase_auth`, `firebase_core` | GoogleService-Info.plist, URL scheme |
| `sign_in_with_apple` | entitlement + capability |
| `firebase_messaging`, `flutter_local_notifications` | Push capability + APNs key, `UIBackgroundModes` |
| `firebase_analytics`, `firebase_remote_config`, `firebase_app_check`, `firebase_storage`, `cloud_firestore` | Firebase plist (cocoapods se aate hain) |
| `geolocator` (+ `geocoding`) | Location permission strings |
| `image_picker` | Camera + Photo library strings |
| `razorpay_flutter` | Pod `razorpay-pod`; iOS 15 target ke saath chalta hai |
| `webview_flutter`, `url_launcher`, `share_plus`, `file_selector`, `open_filex`, `printing`, `pdf` | Koi extra plist entry nahi |
| `package_info_plus`, `permission_handler`, `connectivity_plus` | Podfile macros (upar note) |
| `media_store_plus`, `google_api_availability` | Android-only, iOS par no-op |

**`pubspec.lock` note:** iss Mac ka Flutter SDK (3.44.0) Android PC se purana hai, isliye `flutter pub get` ne
SDK-pinned packages (`meta`, `test_api`, `material_color_utilities`, `characters` wagairah) ko thoda purane
version par resolve kiya. Plugin versions (firebase_*, razorpay, geolocator, etc.) origin ke saath same hain.
Agar Flutter SDK upgrade karo to `flutter pub get` dobara chalana.

## 10. Merge ke baad build checklist

```bash
flutter clean
flutter pub get
cd ios && pod install --repo-update && cd ..
flutter build ios --no-codesign     # ya Xcode se Runner run karo
```
Agar `pod install` mein version conflict aaye (jaise `Firebase/Firestore (= 12.4.0)` vs `12.19.0`):
`ios/Podfile.lock` delete karke `pod install --repo-update` chalao (Pods/ git mein nahi hai, lock file regenerate hoti hai).
Network par kabhi kabhi `CDN: ... HTTP2 framing layer` error aata hai - bas `pod install` dobara chalao.
Jab pubspec ke Firebase plugins badlein to yahi process dohrana pad sakta hai.

Jaanchne wali baatein:
- `git diff origin/recovered-local-code -- ios` sirf is file mein likhe changes dikhaye
- Info.plist mein upar ki saari keys hain
- Runner.entitlements mein applesignin hai
- `GoogleService-Info.plist` ka `BUNDLE_ID` = `com.happy.happyWedz`
