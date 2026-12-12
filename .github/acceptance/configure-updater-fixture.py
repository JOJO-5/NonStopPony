"""Redirect only the fixture build's transport to an isolated runner."""

from pathlib import Path

source = Path("lib/services/release_update_service.dart")
original = "final request = await client.getUrl(uri).timeout(_idleTimeout);"
replacement = """
    final fixturePath = uri.host == 'api.github.com' ? '/latest' : '/future.apk';
    final fixture = Uri.http('127.0.0.1:8765', fixturePath);
    final request = await client.getUrl(fixture).timeout(_idleTimeout);
""".strip()
text = source.read_text()
assert text.count(original) == 1
source.write_text(text.replace(original, replacement))
manifest = Path("android/app/src/main/AndroidManifest.xml")
data = manifest.read_bytes()
assert data.count(b"<application") == 1 and b"usesCleartextTraffic" not in data
manifest.write_bytes(data.replace(b"<application", b'<application android:usesCleartextTraffic="true"'))
