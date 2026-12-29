# Rewind

Rewind is an iOS app for exploring retro photos and paintings on a map. 

Available in the App Store: https://apps.apple.com/app/rewind-history-on-a-map/id6755358800

Also in TestFlight: https://testflight.apple.com/join/vbJFFZgD

### Features

- **Vintage photos and paintings near you:** the app uses PastVu API to fetch photos, paintings, and their metadata and shows them on an Apple MapKit map
- **Colorize:** bring black-and-white photos to life in a few seconds. Runs entirely on device with Core ML: pick a model ([DDColor](https://arxiv.org/abs/2212.11613) or [ECCV16](https://arxiv.org/abs/1603.08511)), download it once, and nothing ever leaves your phone. Free, no account.
- **Favorites:** save what you like to view later
- **Compare:** take a photo to compare how a place looks like today and how it looked in the past. You can use either the camera or Google Street View.
- **Search:** quickly find places you know with a simple query. *Uses Apple MapKit search*
- **Translate:** read descriptions in your preferred language. Uses Google Translate.

### Screenshots

<p align="leading">
  <img src="screenshots/phone/en/jpgs/what-was-here.jpeg" width="15%" />
  <img src="screenshots/phone/en/jpgs/time-travel.jpeg" width="15%" />
  <img src="screenshots/phone/en/jpgs/paintings.jpeg" width="15%" />
  <img src="screenshots/phone/en/jpgs/colorize.jpeg" width="15%" />
  <img src="screenshots/phone/en/jpgs/then-and-now.jpeg" width="15%" />
  <img src="screenshots/phone/en/jpgs/translate.jpeg" width="15%" />
</p>

### Availability
iOS 18+

### PastVu

All photos and paintings in the app come from the [PastVu API](https://docs.pastvu.com/dev/api). You can see them all on [their website](https://pastvu.com). They have their rules, so better [check them out](https://docs.pastvu.com/en/rules) :)

### Stack

- SwiftUI
- Apple MapKit
- Core ML
- TCA-inspired Reducer
- [VGSL](https://github.com/yandex/vgsl)

### Setup

1. Copy `Config/Secrets.xcconfig.example` to `Config/Secrets.xcconfig`
2. Replace `REPLACE_ME` with your Google API key
3. Build and run

### License

The code is under the [MIT license](LICENSE). Photos and paintings from PastVu, the
colorization models, code written after OpenCV and other third-party parts keep their own terms —
see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

#### P.S. Previous attempts

This is not the first time I try to make this app - you can find repos [PhotoPlenka](https://github.com/chizberg/PhotoPlenka) and [CameraRoll](https://github.com/chizberg/Camera-Roll). These have pretty much the same functionality, but in PhotoPlenka the UX feels off, and in CameraRoll there are performance issues. Still, could be fun to check them out!
