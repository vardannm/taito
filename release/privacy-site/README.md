# Privacy policy deployment

Public URL: https://gilt-ead46.web.app/privacy-policy.html

Source: assets/privacy/policy.json. After edits, run scripts/privacy_policy.py,
copy release/privacy-policy.html to this directory as privacy-policy.html and
index.html, then deploy using scripts/firebase.ps1 with:

    deploy --only hosting --config firebase.privacy.json --project gilt-ead46

The 23 November 2026 policy was published with owner approval and verified as
HTTP 200 with an exact byte match at both the site root and policy URL. It
describes production rewarded ads, consent-gated analytics, and optional Apple
sign-in with Firebase account saves and in-app deletion. `app-ads.txt` remains
unchanged. Firebase CLI credentials are stored only in the ignored local tools
configuration; never commit them.
