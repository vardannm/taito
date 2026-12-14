# Restore the regular Rollrise icons

The pre-Christmas Android, iOS, and web icon files are preserved in commit
`60debcb1b3b76bb76b19b440ca58ab7bd5076c73`. After the holiday, run this
from the repository root to restore the exact PNGs:

```sh
git restore --source=60debcb1b3b76bb76b19b440ca58ab7bd5076c73 -- \
  'android/app/src/main/res/mipmap-*/ic_launcher.png' \
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png' \
  web/favicon.png 'web/icons/*.png'
```

In `android/app/src/main/AndroidManifest.xml`, set the application icon back
to `android:icon="@drawable/gilt_icon"` so Android uses the original drawable.

The regular Google Play listing artwork is `1-refined-original.png` in this
directory. If the listing uses the Santa artwork, switch it back in Play Console
when releasing the regular icons.
