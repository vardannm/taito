"""Generate launcher sizes from the approved Santa icon (macOS sips)."""
from pathlib import Path
import json
import subprocess

root = Path(__file__).resolve().parents[1]
master = root / 'release/google-play/icon-variants/santa-1024.png'

def resize(target, size):
    subprocess.run(['sips', '-z', str(size), str(size), str(master),
                    '--out', str(target)], check=True, stdout=subprocess.DEVNULL)

catalog = root / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
for entry in json.loads((catalog / 'Contents.json').read_text())['images']:
    if 'filename' in entry:
        size = round(float(entry['size'].split('x')[0]) * float(entry['scale'][:-1]))
        resize(catalog / entry['filename'], size)
for density, size in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
    resize(root / f'android/app/src/main/res/mipmap-{density}/ic_launcher.png', size)
resize(root / 'web/favicon.png', 32)
for name, size in [('Icon-192', 192), ('Icon-512', 512), ('Icon-maskable-192', 192), ('Icon-maskable-512', 512)]:
    resize(root / f'web/icons/{name}.png', size)
resize(root / 'release/google-play/icon-variants/santa-512.png', 512)
