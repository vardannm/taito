# Google Play closed-test preparation — 22 November 2026

- Created `Rollrise: Ball Balance` under VHT Games with the owner's approval
  of the Play App Signing terms, developer-policy and export declarations.
- Play app ID: `4974765001080031418`.
- Package: `com.giltarcade.balance_arcade`; free game, default language en-US.
- Dashboard explicitly requires at least 12 testers continuously opted in for
  14 days before applying for production access. No testers are enrolled yet.
- Created and saved a draft on the Closed testing — Alpha track
  (`4699405919912901617`), release 1, named `0.13.6 (24) - Closed test`.
- Built a fresh signed production AAB including the boss-order and Infinite
  ascent-speed changes from this chat:
  `build/app/outputs/bundle/release/app-release.aab`.
- Version: `0.13.6+24`; size: 87,609,154 bytes.
- SHA-256: `322bbd5029726783ec66515e22a174a3e0c2f65ff8d67dd707ab5d90ed51a049`.
- `jarsigner -verify` returned `jar verified`; compiled ARM64 app contains the
  production Android rewarded-ad unit.
- Automated file upload was blocked by the Chrome extension's file-URL
  permission. The owner chose to upload the AAB manually. Upload acceptance,
  Google processing, review submission and test rollout are not yet verified.
- App setup, track countries and tester selection still require completion.
  The dashboard also requests a trader-status declaration by February 2027.

The test is not live and the 14-day qualifying period has not started.

## Update — build 25 (later on 22 November 2026)

- Store setup completed in Play Console: contact details, target audience
  13+, Advertising ID, content rating (E / PEGI 3), Data safety, listing text,
  icon (`release/google-play/icon-variants/1-refined-original.png`), feature
  graphic (`release/google-play/feature-graphic-options/B-gameplay.png`) and
  six phone screenshots. Tablet screenshots are not attached.
- Closed test track now targets all 178 countries. No testers yet.
- Version 0.13.7+25 adds analytics events (ads, coins, bosses, daily prizes,
  achievements, tutorial, screens) and keeps analytics off by default where
  UMP reports privacy rules apply. AAB:
  `release/google-play/build-25/rollrise-0.13.7-25.aab`, SHA-256
  `5799079d8432f32bd807520ba0e7ae43b41ea1088d1a6001fb4e5f0191a01f6f`,
  `jarsigner -verify` passed.
- Draft release 1 on the Alpha track now holds only build 25, named
  `0.13.7 (25) - Closed test`. Not sent for review.
