import 'package:alarm_clock/services/release_update_service.dart';
import 'package:flutter_test/flutter_test.dart';

const hash = '6e674f9a487bc0cbcce4de78845320edc9754db8261b8dfdc760f1848cbdd346';

Map<String, dynamic> release() => {
  'draft': false,
  'prerelease': false,
  'tag_name': 'v2.0.8+2010',
  'assets': [
    for (final abi in ['arm64-v8a', 'armeabi-v7a', 'x86_64'])
      {
        'state': 'uploaded',
        'name': 'app-$abi-release.apk',
        'size': 26000000,
        'digest': 'sha256:$hash',
        'browser_download_url':
            'https://github.com/JOJO-5/NonStopPony/releases/download/v2.0.8%2B2010/app-$abi-release.apk',
      },
  ],
};

ReleaseUpdate? select(
  Map<String, dynamic> json, {
  int installed = 2009,
  List<String> abis = const ['arm64-v8a', 'armeabi-v7a'],
}) =>
    ReleaseUpdate.fromGitHub(json, installedCode: installed, deviceAbis: abis);

Matcher rejects(String code) => throwsA(
  isA<ReleaseUpdateException>().having((error) => error.code, 'code', code),
);

void main() {
  test('decodes the official build tag, digest and encoded asset URL', () {
    final update = select(release())!;
    expect(update.versionName, '2.0.8');
    expect(update.versionCode, 2010);
    expect(update.sha256, hash);
    expect(update.abi, 'arm64-v8a');
    expect(update.url.pathSegments[4], 'v2.0.8+2010');
  });

  test('respects device ABI order and ignores unknown architectures', () {
    expect(select(release(), abis: ['arm64-v8a', 'x86_64'])!.abi, 'arm64-v8a');
    expect(select(release(), abis: ['x86_64', 'arm64-v8a'])!.abi, 'x86_64');
    expect(
      select(release(), abis: ['riscv64', 'armeabi-v7a'])!.abi,
      'armeabi-v7a',
    );
    expect(() => select(release(), abis: ['x86']), rejects('abi'));
  });

  test('does not offer same-version or downgrade builds', () {
    expect(select(release(), installed: 2010), isNull);
    expect(select(release(), installed: 2011), isNull);
  });

  test('declines draft and pre-release metadata', () {
    for (final flag in ['draft', 'prerelease']) {
      expect(() => select(release()..[flag] = true), rejects('preview'));
    }
    expect(
      () => select(release()..['tag_name'] = 'v2.1.0-rc.1+2020'),
      rejects('metadata'),
    );
  });

  test('missing digest for selected ABI fails closed', () {
    final json = release();
    (json['assets'] as List).first.remove('digest');
    expect(() => select(json), rejects('metadata'));
  });

  test('rejects wrong repo, insecure transport, and mislabeled downloads', () {
    for (final url in [
      'http://github.com/JOJO-5/NonStopPony/releases/download/v2.0.8%2B2010/app-arm64-v8a-release.apk',
      'https://github.com.evil.test/JOJO-5/NonStopPony/releases/download/v2.0.8%2B2010/app-arm64-v8a-release.apk',
      'https://github.com/other/NonStopPony/releases/download/v2.0.8%2B2010/app-arm64-v8a-release.apk',
      'https://github.com/JOJO-5%2FNonStopPony/releases/download/v2.0.8%2B2010/app-arm64-v8a-release.apk',
      'https://github.com/JOJO-5/NonStopPony/releases/download/v2.0.8%2B2010/app-x86_64-release.apk',
    ]) {
      final json = release();
      (json['assets'] as List).first['browser_download_url'] = url;
      expect(() => select(json), rejects('metadata'));
    }
  });

  test('redirect allowlist accepts only HTTPS on the release asset CDN', () {
    final allowed = Uri.parse(
      'https://release-assets.githubusercontent.com/github-production-release-asset/id/hash?ticket=x',
    );
    expect(ReleaseUpdateClient.isTrustedAssetRedirect(allowed), isTrue);
    for (final unsafe in [
      allowed.replace(scheme: 'http'),
      allowed.replace(host: 'objects.example.org'),
      allowed.replace(port: 8443),
      allowed.replace(userInfo: 'name'),
      allowed.replace(path: '/unrelated/asset'),
    ]) {
      expect(ReleaseUpdateClient.isTrustedAssetRedirect(unsafe), isFalse);
    }
  });
}
