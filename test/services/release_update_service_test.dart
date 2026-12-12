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
  int installed = 4009,
  String installedVersion = '2.0.7',
  List<String> abis = const ['arm64-v8a', 'armeabi-v7a'],
}) => ReleaseUpdate.fromGitHub(
  json,
  installedCode: installed,
  installedVersionName: installedVersion,
  deviceAbis: abis,
);

Matcher rejects(String code) => throwsA(
  isA<ReleaseUpdateException>().having((error) => error.code, 'code', code),
);

void main() {
  test('decodes the official build tag, digest and encoded asset URL', () {
    final update = select(release())!;
    expect(update.versionName, '2.0.8');
    expect(update.versionCode, 4010);
    expect(update.sha256, hash);
    expect(update.abi, 'arm64-v8a');
    expect(update.url.pathSegments[4], 'v2.0.8+2010');
  });

  test('respects device ABI order and ignores unknown architectures', () {
    expect(select(release(), abis: ['arm64-v8a', 'x86_64'])!.abi, 'arm64-v8a');
    expect(
      select(release(), abis: ['x86_64', 'arm64-v8a'], installed: 6009)!.abi,
      'x86_64',
    );
    expect(
      select(release(), abis: ['riscv64', 'armeabi-v7a'], installed: 3009)!.abi,
      'armeabi-v7a',
    );
    expect(() => select(release(), abis: ['x86']), rejects('abi'));
  });

  test('does not offer same-version or downgrade builds', () {
    expect(select(release(), installed: 4010), isNull);
    expect(select(release(), installed: 4011), isNull);
    expect(
      select(release(), installed: 2010, installedVersion: '2.0.8'),
      isNull,
    );
    expect(
      select(release(), installed: 2009, installedVersion: '2.0.9'),
      isNull,
    );
  });

  test('matches actual version codes for each official split APK', () {
    for (final entry in {
      'armeabi-v7a': 3010,
      'arm64-v8a': 4010,
      'x86_64': 6010,
    }.entries) {
      final update = select(
        release(),
        installed: entry.value - 1,
        abis: [entry.key],
      )!;
      expect(update.versionCode, entry.value);
      expect(ReleaseUpdateClient.isOfficialDownload(update), isTrue);
      final wrongTag = ReleaseUpdate(
        versionName: update.versionName,
        versionCode: update.versionCode,
        abi: update.abi,
        url: Uri.parse(
          update.url.toString().replaceFirst('2010', '${update.versionCode}'),
        ),
        size: update.size,
        sha256: update.sha256,
      );
      expect(ReleaseUpdateClient.isOfficialDownload(wrongTag), isFalse);
      expect(update.archiveArguments('/sample')['versionCode'], entry.value);
    }
    final rc = release()..['tag_name'] = 'v2.0.9+2011';
    for (final asset in rc['assets'] as List) {
      asset['browser_download_url'] = (asset['browser_download_url'] as String)
          .replaceFirst('v2.0.8%2B2010', 'v2.0.9%2B2011');
    }
    expect(
      select(
        rc,
        installed: 6010,
        installedVersion: '2.0.8',
        abis: ['x86_64'],
      )?.versionCode,
      6011,
    );
  });

  test('offers the 2.0.10 candidate to each official 2.0.9 split', () {
    final candidate = release()..['tag_name'] = 'v2.0.10+2012';
    for (final asset in candidate['assets'] as List) {
      asset['browser_download_url'] = (asset['browser_download_url'] as String)
          .replaceFirst('v2.0.8%2B2010', 'v2.0.10%2B2012');
    }
    for (final (abi, code) in [
      ('armeabi-v7a', 3012),
      ('arm64-v8a', 4012),
      ('x86_64', 6012),
    ]) {
      final update = select(
        candidate,
        installed: code - 1,
        installedVersion: '2.0.9',
        abis: [abi],
      )!;
      expect(update.versionCode, code);
      expect(update.versionName, '2.0.10');
      expect(ReleaseUpdateClient.isOfficialDownload(update), isTrue);
      expect(
        select(
          candidate,
          installed: code,
          installedVersion: '2.0.10',
          abis: [abi],
        ),
        isNull,
      );
    }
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
