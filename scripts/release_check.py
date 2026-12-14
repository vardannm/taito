"""Read-only release preflight. Reports blockers without altering testing settings."""
from pathlib import Path
import json
import re
import sys
from privacy_policy import release_blockers
from coin_release_check import testing_coin_blockers

root = Path(__file__).resolve().parents[1]
blockers = []
blockers.extend(release_blockers())
profile = (root / "lib/profile.dart").read_text(encoding="utf-8")
main = (root / "lib/main.dart").read_text(encoding="utf-8")
blockers.extend(testing_coin_blockers(profile, main))
if not (root / "android/key.properties").is_file():
    blockers.append("Android upload signing is not configured; local APKs use development signing.")
if 'google_sign_in:' in (root / 'pubspec.yaml').read_text(encoding='utf-8'):
    config_path = root / 'android/app/google-services.json'
    try:
        config = json.loads(config_path.read_text(encoding='utf-8'))
        clients = [c for c in config.get('client', [])
                   if c.get('client_info', {}).get('android_client_info', {}).get('package_name')
                   == 'com.giltarcade.balance_arcade']
        if not any(o.get('client_type') == 3 and o.get('client_id')
                   for c in clients for o in c.get('oauth_client', [])):
            blockers.append('Android Google sign-in needs the updated Firebase google-services.json with a web OAuth client; enable Google and register the Play signing certificates first.')
    except (OSError, ValueError):
        blockers.append('Android Firebase configuration is missing or invalid.')
# Dart reaches shared_preferences_android through JNI by exact class names.
# If R8 renames any of them, Android release builds silently lose all saves.
mapping = root / "build/app/outputs/mapping/release/mapping.txt"
if mapping.is_file():
    jni_classes = {"kotlin.coroutines.Continuation", "kotlin.Unit", "kotlin.Result",
                   "kotlin.Result$Failure", "kotlin.enums.EnumEntries",
                   "kotlin.coroutines.intrinsics.CoroutineSingletons",
                   "kotlin.coroutines.intrinsics.IntrinsicsKt",
                   "kotlin.jvm.internal.DefaultConstructorMarker"}
    text = mapping.read_text(encoding="utf-8")
    renamed = dict(re.findall(r"^(\S+) -> (\S+):$", text, re.M))
    # A class R8 removed entirely is missing from the mapping; that breaks the
    # JNI lookup too, so both renames and removals block the release.
    broken = sorted(c for c in jni_classes if renamed.get(c) != c)
    broken += sorted(a for a, b in renamed.items()
                     if a != b and a.startswith("io.flutter.plugins.sharedpreferences."))
    if broken:
        blockers.append("Release R8 renamed classes that shared_preferences finds via JNI, "
                        "so Android saves fail: " + ", ".join(broken[:4])
                        + (f" and {len(broken) - 4} more" if len(broken) > 4 else "")
                        + ". Fix android/app/proguard-rules.pro and rebuild.")
else:
    print("MANUAL: Build the Android release once so the R8 mapping can be checked for save-breaking renames.")
ios = (root / "ios/Runner.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
if not re.search(r"DEVELOPMENT_TEAM\s*=\s*[A-Z0-9]+;", ios):
    blockers.append("Set the iOS signing team on the release Mac and verify the registered bundle ID.")
for message in blockers:
    print("BLOCKED: " + message)
print("MANUAL: Check release/DEVICE_QA.md, store identity/support details, privacy disclosures, and real-player results.")
print("Online rankings/cloud deployment remain pending backend configuration; do not advertise them as live.")
sys.exit(1 if blockers else 0)
