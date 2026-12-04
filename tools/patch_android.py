#!/usr/bin/env python3
"""يضيف صلاحيات المكالمات، ويضبط minSdk بعد توليد منصة Android."""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
APP = ROOT / 'android' / 'app'
MANIFEST = APP / 'src' / 'main' / 'AndroidManifest.xml'

if not MANIFEST.exists():
    print('خطأ: لا يوجد AndroidManifest.xml. شغّل flutter create أولًا.')
    sys.exit(1)

PERMISSIONS = [
    'android.permission.INTERNET',
    'android.permission.CAMERA',
    'android.permission.RECORD_AUDIO',
    'android.permission.MODIFY_AUDIO_SETTINGS',
    'android.permission.ACCESS_NETWORK_STATE',
    'android.permission.CHANGE_NETWORK_STATE',
]

text = MANIFEST.read_text(encoding='utf-8')
for permission in PERMISSIONS:
    if permission not in text:
        text = re.sub(
            r'(<manifest[^>]*>)',
            lambda m, p=permission: m.group(1) + '\n    <uses-permission android:name="' + p + '" />',
            text,
            count=1,
        )
if 'android.hardware.camera' not in text:
    text = re.sub(
        r'(<manifest[^>]*>)',
        lambda m: m.group(1) + '\n    <uses-feature android:name="android.hardware.camera" android:required="false" />',
        text,
        count=1,
    )
MANIFEST.write_text(text, encoding='utf-8')
print('تمت إضافة صلاحيات المكالمات.')

# flutter_webrtc يحتاج minSdk 24 على الأقل
for name in ['build.gradle', 'build.gradle.kts']:
    gradle = APP / name
    if not gradle.exists():
        continue
    content = gradle.read_text(encoding='utf-8')
    new, count = re.subn(r'minSdk(Version)?( =)? *flutter\.minSdkVersion', 'minSdk = 24', content)
    gradle.write_text(new, encoding='utf-8')
    print(f'minSdk في {name}: عُدّل {count} مرة')
