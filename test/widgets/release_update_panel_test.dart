import 'dart:io';

import 'package:alarm_clock/providers/schedule_provider.dart';
import 'package:alarm_clock/screens/settings_screen.dart';
import 'package:alarm_clock/services/release_update_service.dart';
import 'package:alarm_clock/widgets/release_update_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LoadedScheduleProvider extends ScheduleProvider {
  @override
  bool get loaded => true;
}

class _Client extends ReleaseUpdateClient {
  var checks = 0;
  var downloads = 0;
  bool offline = false;

  @override
  Future<ReleaseUpdate?> check() async {
    checks++;
    if (offline) throw const SocketException('offline');
    return ReleaseUpdate(
      versionName: '2.0.8',
      versionCode: 4010,
      abi: 'arm64-v8a',
      url: Uri.https('github.com', '/'),
      size: 8,
      sha256: '0' * 64,
    );
  }

  @override
  Future<void> download(
    ReleaseUpdate update,
    File destination,
    void Function(int bytes) progress,
  ) async {
    downloads++;
    destination.writeAsBytesSync(List.filled(8, 0));
    progress(8);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  const channel = MethodChannel('com.example.alarm_clock/release_update');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Finder button(String title) => find.ancestor(
    of: find.text(title),
    matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
  );

  Future<void> tap(WidgetTester tester, String title) async {
    final control = button(title);
    await tester.ensureVisible(control);
    await tester.tap(control);
    await tester.pumpAndSettle();
  }

  Widget settings() => ChangeNotifierProvider<ScheduleProvider>(
    create: (_) => _LoadedScheduleProvider(),
    child: const MaterialApp(home: SettingsScreen()),
  );

  testWidgets(
    'settings entry checks only through the foreground native bridge',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'release_update_auto_check': false,
      });
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        throw PlatformException(code: 'network');
      });
      await tester.pumpWidget(settings());
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('应用更新'));
      await tester.tap(find.text('应用更新'));
      await tester.pumpAndSettle();
      await tap(tester, '检查更新');
      expect(calls, ['device']);
      expect(find.text('无法连接 GitHub，请检查网络后重试。'), findsOneWidget);
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );

  testWidgets(
    'iOS settings omits Android updates',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(settings());
      await tester.pumpAndSettle();
      expect(find.byType(ReleaseUpdatePanel), findsNothing);
    },
    variant: const TargetPlatformVariant({TargetPlatform.iOS}),
  );

  testWidgets('automatic checks wait for the UI and throttle across resumes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final client = _Client()..offline = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ReleaseUpdatePanel(client: client)),
      ),
    );
    await tester.pumpAndSettle();
    expect(client.checks, 0);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(client.checks, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(client.checks, 1);
    expect(client.downloads, 0);
    await tap(tester, '检查更新');
    expect(client.checks, 2);
  });

  testWidgets(
    'corrupt download is blocked and installation requires explicit actions',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'release_update_auto_check': false,
      });
      final directory = Directory.systemTemp.createTempSync('update_test');
      addTearDown(() => directory.deleteSync(recursive: true));
      final staging = '${directory.path}/staging.apk';
      final verified = '${directory.path}/verified.apk';
      final calls = <String>[];
      String? verificationError = 'corrupt';
      var canInstall = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        switch (call.method) {
          case 'prepare':
            return staging;
          case 'verify':
            final code = verificationError;
            if (code != null) throw PlatformException(code: code);
            File(staging).renameSync(verified);
            return verified;
          case 'install':
            if (!canInstall) throw PlatformException(code: 'installPermission');
            return 'cancelled';
          case 'openInstallSettings':
            canInstall = true;
            return null;
          default:
            fail('Unexpected call ${call.method}');
        }
      });
      final client = _Client();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ReleaseUpdatePanel(client: client)),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, '检查更新');
      expect(calls, isEmpty);

      Future<void> downloadAndWait() async {
        // The Android bridge is mocked, but staging and cleanup use real files.
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(() async {
            if (i == 0) await tester.tap(button('下载 APK'));
            await Future<void>.delayed(const Duration(milliseconds: 10));
          });
          await tester.pump();
          if (find.text('安装更新').evaluate().isNotEmpty ||
              tester
                  .widgetList<ButtonStyleButton>(button('下载 APK'))
                  .any((widget) => widget.onPressed != null)) {
            break;
          }
        }
        await tester.pumpAndSettle();
      }

      await downloadAndWait();
      expect(find.text('APK 文件损坏或摘要不符，请重新下载。'), findsOneWidget);
      expect(find.text('安装更新'), findsNothing);
      verificationError = 'signature';
      await downloadAndWait();
      expect(find.text('APK 签名与当前安装不兼容，已停止更新。'), findsOneWidget);
      expect(find.text('安装更新'), findsNothing);
      verificationError = null;
      await downloadAndWait();
      expect(calls, [
        'prepare',
        'verify',
        'prepare',
        'verify',
        'prepare',
        'verify',
      ]);
      await tap(tester, '安装更新');
      expect(calls.last, 'install');
      expect(calls, isNot(contains('openInstallSettings')));
      await tap(tester, '打开安装授权设置');
      expect(calls.last, 'openInstallSettings');
      await tap(tester, '安装更新');
      expect(find.text('已取消安装，可再次安装。'), findsOneWidget);
      expect(File(verified).existsSync(), isTrue);
    },
  );
}
