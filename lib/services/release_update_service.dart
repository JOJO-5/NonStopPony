import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';

class ReleaseUpdateException implements Exception {
  const ReleaseUpdateException(this.code);
  final String code;
}

class ReleaseUpdate {
  const ReleaseUpdate({
    required this.versionName,
    required this.versionCode,
    required this.abi,
    required this.url,
    required this.size,
    required this.sha256,
  });

  static const maxApkBytes = 128 * 1024 * 1024;
  static const _assetDirectory = [
    'JOJO-5',
    'NonStopPony',
    'releases',
    'download',
  ];
  // Flutter 3.38.9 adds ABI_VERSION * 1000 to --split-per-abi APKs.
  // The GitHub tag contains the base build number, not this Android code.
  static const _abiVersionOffsets = {
    'armeabi-v7a': 1000,
    'arm64-v8a': 2000,
    'x86_64': 4000,
  };

  final String versionName;
  final int versionCode;
  final String abi;
  final Uri url;
  final int size;
  final String sha256;

  static ReleaseUpdate? fromGitHub(
    Map<String, dynamic> json, {
    required int installedCode,
    required String installedVersionName,
    required List<String> deviceAbis,
  }) {
    if (json['prerelease'] == true || json['draft'] == true) {
      throw const ReleaseUpdateException('preview');
    }
    final tag = json['tag_name'];
    final version = tag is String
        ? RegExp(r'^v([0-9]+\.[0-9]+\.[0-9]+)\+([1-9][0-9]*)$').firstMatch(tag)
        : null;
    final code = int.tryParse(version?.group(2) ?? '');
    if (json['prerelease'] != false ||
        json['draft'] != false ||
        version == null ||
        code == null ||
        code > 2100000000) {
      throw const ReleaseUpdateException('metadata');
    }
    // A same-version split/universal or 32/64-bit switch is not an update.
    final installed = _semanticParts(installedVersionName);
    final available = _semanticParts(version.group(1)!);
    if (installed == null || available == null || installedCode <= 0) {
      throw const ReleaseUpdateException('metadata');
    }
    if (_compareVersions(available, installed) <= 0) return null;

    final assets = json['assets'];
    if (assets is! List) throw const ReleaseUpdateException('metadata');
    for (final abi in deviceAbis.where(_abiVersionOffsets.containsKey)) {
      final name = 'app-$abi-release.apk';
      final matches = assets.whereType<Map>().where((a) => a['name'] == name);
      if (matches.isEmpty) continue;
      if (matches.length != 1) throw const ReleaseUpdateException('metadata');
      final androidCode = code + _abiVersionOffsets[abi]!;
      if (androidCode > 2100000000) {
        throw const ReleaseUpdateException('metadata');
      }
      if (androidCode <= installedCode) return null;
      final asset = matches.single;
      final digest = asset['digest'];
      final size = asset['size'];
      final rawUrl = asset['browser_download_url'];
      final url = rawUrl is String ? Uri.tryParse(rawUrl) : null;
      if (asset['state'] != 'uploaded' ||
          digest is! String ||
          !RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest) ||
          size is! int ||
          size <= 0 ||
          size > maxApkBytes ||
          url == null ||
          !_isOfficialAsset(url, tag, abi)) {
        throw const ReleaseUpdateException('metadata');
      }
      return ReleaseUpdate(
        versionName: version.group(1)!,
        versionCode: androidCode,
        abi: abi,
        url: url,
        size: size,
        sha256: digest.substring(7),
      );
    }
    throw const ReleaseUpdateException('abi');
  }

  static List<int>? _semanticParts(String name) {
    final match = RegExp(r'^([0-9]{1,9})\.([0-9]{1,9})\.([0-9]{1,9})(Uri uri, String tag, String abi) =>
      _isHttpsHost(uri, 'github.com') &&
      !uri.hasQuery &&
      _abiVersionOffsets.containsKey(abi) &&
      listEquals(uri.pathSegments, [
        ..._assetDirectory,
        tag,
        'app-$abi-release.apk',
      ]);

  Map<String, Object> archiveArguments(String path) => {
    'path': path,
    'versionName': versionName,
    'versionCode': versionCode,
    'abi': abi,
    'size': size,
    'sha256': sha256,
  };
}

bool _isHttpsHost(Uri uri, String host) =>
    uri.scheme == 'https' &&
    uri.host == host &&
    uri.port == 443 &&
    uri.userInfo.isEmpty &&
    !uri.hasFragment;

class ReleaseUpdateClient {
  static const _idleTimeout = Duration(seconds: 20);
  static final _latest = Uri.https(
    'api.github.com',
    '/repos/JOJO-5/NonStopPony/releases/latest',
  );
  HttpClient? _downloadClient;

  static bool isTrustedAssetRedirect(Uri uri) =>
      _isHttpsHost(uri, 'release-assets.githubusercontent.com') &&
      uri.pathSegments.length > 1 &&
      uri.pathSegments.first == 'github-production-release-asset';

  Future<ReleaseUpdate?> check() async {
    const channel = MethodChannel('com.example.alarm_clock/release_update');
    final device = await channel.invokeMapMethod<String, dynamic>('device');
    if (device == null) throw const ReleaseUpdateException('unavailable');
    final client = HttpClient()..connectionTimeout = _idleTimeout;
    try {
      final response = await _get(
        client,
        _latest,
        'application/vnd.github+json',
      );
      if (response.statusCode == 404) {
        throw const ReleaseUpdateException('noRelease');
      }
      if (response.statusCode != 200) {
        throw const ReleaseUpdateException('server');
      }
      final body = <int>[];
      await for (final chunk in response.timeout(_idleTimeout)) {
        if (body.length + chunk.length > 1024 * 1024) {
          throw const ReleaseUpdateException('metadata');
        }
        body.addAll(chunk);
      }
      final json = jsonDecode(utf8.decode(body));
      if (json is! Map<String, dynamic>) {
        throw const ReleaseUpdateException('metadata');
      }
      return ReleaseUpdate.fromGitHub(
        json,
        installedCode: device['versionCode'] as int,
        installedVersionName: device['versionName'] as String? ?? '',
        deviceAbis: List<String>.from(device['abis'] as List),
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<void> download(
    ReleaseUpdate update,
    File destination,
    void Function(int bytes) progress,
  ) async {
    // Revalidate even if the caller constructed a ReleaseUpdate directly.
    if (!ReleaseUpdate._isOfficialAsset(
      update.url,
      'v${update.versionName}+${update.versionCode}',
      update.abi,
    )) {
      throw const ReleaseUpdateException('source');
    }
    final client = HttpClient()
      ..connectionTimeout = _idleTimeout
      ..autoUncompress = false;
    _downloadClient = client;
    try {
      var response = await _get(client, update.url, 'application/octet-stream');
      // The browser download URL redirects once to GitHub's release asset CDN.
      if ({301, 302, 303, 307, 308}.contains(response.statusCode)) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        final redirect = location == null ? null : Uri.tryParse(location);
        if (redirect == null || !isTrustedAssetRedirect(redirect)) {
          throw const ReleaseUpdateException('source');
        }
        await response.drain<void>().timeout(_idleTimeout);
        response = await _get(client, redirect, 'application/octet-stream');
      }
      if (response.statusCode != 200) {
        throw const ReleaseUpdateException('server');
      }
      if (response.contentLength >= 0 &&
          response.contentLength != update.size) {
        throw const ReleaseUpdateException('corrupt');
      }
      final file = await destination.open(mode: FileMode.writeOnly);
      try {
        var received = 0;
        await for (final chunk in response.timeout(_idleTimeout)) {
          received += chunk.length;
          if (received > update.size) {
            throw const ReleaseUpdateException('corrupt');
          }
          await file.writeFrom(chunk);
          progress(received);
        }
        if (received != update.size) {
          throw const ReleaseUpdateException('corrupt');
        }
      } finally {
        await file.close();
      }
    } finally {
      _downloadClient = null;
      client.close(force: true);
    }
  }

  void cancelDownload() => _downloadClient?.close(force: true);

  static Future<HttpClientResponse> _get(
    HttpClient client,
    Uri uri,
    String accept,
  ) async {
    final request = await client.getUrl(uri).timeout(_idleTimeout);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptHeader, accept);
    request.headers.set(HttpHeaders.userAgentHeader, 'NonStopPony-updater');
    return request.close().timeout(_idleTimeout);
  }
}
)
        .firstMatch(name);
    if (match == null) return null;
    return [for (var i = 1; i <= 3; i++) int.parse(match.group(i)!)];
  }

  static int _compareVersions(List<int> first, List<int> second) {
    for (var i = 0; i < 3; i++) {
      final cmp = first[i].compareTo(second[i]);
      if (cmp != 0) return cmp;
    }
    return 0;
  }

  static bool _isOfficialAsset(Uri uri, String tag, String abi) =>
      _isHttpsHost(uri, 'github.com') &&
      !uri.hasQuery &&
      _abiVersionOffsets.containsKey(abi) &&
      listEquals(uri.pathSegments, [
        ..._assetDirectory,
        tag,
        'app-$abi-release.apk',
      ]);

  Map<String, Object> archiveArguments(String path) => {
    'path': path,
    'versionName': versionName,
    'versionCode': versionCode,
    'abi': abi,
    'size': size,
    'sha256': sha256,
  };
}

bool _isHttpsHost(Uri uri, String host) =>
    uri.scheme == 'https' &&
    uri.host == host &&
    uri.port == 443 &&
    uri.userInfo.isEmpty &&
    !uri.hasFragment;

class ReleaseUpdateClient {
  static const _idleTimeout = Duration(seconds: 20);
  static final _latest = Uri.https(
    'api.github.com',
    '/repos/JOJO-5/NonStopPony/releases/latest',
  );
  HttpClient? _downloadClient;

  static bool isTrustedAssetRedirect(Uri uri) =>
      _isHttpsHost(uri, 'release-assets.githubusercontent.com') &&
      uri.pathSegments.length > 1 &&
      uri.pathSegments.first == 'github-production-release-asset';

  Future<ReleaseUpdate?> check() async {
    const channel = MethodChannel('com.example.alarm_clock/release_update');
    final device = await channel.invokeMapMethod<String, dynamic>('device');
    if (device == null) throw const ReleaseUpdateException('unavailable');
    final client = HttpClient()..connectionTimeout = _idleTimeout;
    try {
      final response = await _get(
        client,
        _latest,
        'application/vnd.github+json',
      );
      if (response.statusCode == 404) {
        throw const ReleaseUpdateException('noRelease');
      }
      if (response.statusCode != 200) {
        throw const ReleaseUpdateException('server');
      }
      final body = <int>[];
      await for (final chunk in response.timeout(_idleTimeout)) {
        if (body.length + chunk.length > 1024 * 1024) {
          throw const ReleaseUpdateException('metadata');
        }
        body.addAll(chunk);
      }
      final json = jsonDecode(utf8.decode(body));
      if (json is! Map<String, dynamic>) {
        throw const ReleaseUpdateException('metadata');
      }
      return ReleaseUpdate.fromGitHub(
        json,
        installedCode: device['versionCode'] as int,
        deviceAbis: List<String>.from(device['abis'] as List),
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<void> download(
    ReleaseUpdate update,
    File destination,
    void Function(int bytes) progress,
  ) async {
    // Revalidate even if the caller constructed a ReleaseUpdate directly.
    if (!ReleaseUpdate._isOfficialAsset(
      update.url,
      'v${update.versionName}+${update.versionCode}',
      update.abi,
    )) {
      throw const ReleaseUpdateException('source');
    }
    final client = HttpClient()
      ..connectionTimeout = _idleTimeout
      ..autoUncompress = false;
    _downloadClient = client;
    try {
      var response = await _get(client, update.url, 'application/octet-stream');
      // The browser download URL redirects once to GitHub's release asset CDN.
      if ({301, 302, 303, 307, 308}.contains(response.statusCode)) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        final redirect = location == null ? null : Uri.tryParse(location);
        if (redirect == null || !isTrustedAssetRedirect(redirect)) {
          throw const ReleaseUpdateException('source');
        }
        await response.drain<void>().timeout(_idleTimeout);
        response = await _get(client, redirect, 'application/octet-stream');
      }
      if (response.statusCode != 200) {
        throw const ReleaseUpdateException('server');
      }
      if (response.contentLength >= 0 &&
          response.contentLength != update.size) {
        throw const ReleaseUpdateException('corrupt');
      }
      final file = await destination.open(mode: FileMode.writeOnly);
      try {
        var received = 0;
        await for (final chunk in response.timeout(_idleTimeout)) {
          received += chunk.length;
          if (received > update.size) {
            throw const ReleaseUpdateException('corrupt');
          }
          await file.writeFrom(chunk);
          progress(received);
        }
        if (received != update.size) {
          throw const ReleaseUpdateException('corrupt');
        }
      } finally {
        await file.close();
      }
    } finally {
      _downloadClient = null;
      client.close(force: true);
    }
  }

  void cancelDownload() => _downloadClient?.close(force: true);

  static Future<HttpClientResponse> _get(
    HttpClient client,
    Uri uri,
    String accept,
  ) async {
    final request = await client.getUrl(uri).timeout(_idleTimeout);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptHeader, accept);
    request.headers.set(HttpHeaders.userAgentHeader, 'NonStopPony-updater');
    return request.close().timeout(_idleTimeout);
  }
}
