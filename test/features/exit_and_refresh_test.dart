import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:habesha_names/app/data/models/name_model.dart';
import 'package:habesha_names/app/data/providers/names_remote_source.dart';
import 'package:habesha_names/app/modules/discover/controllers/discover_controller.dart';
import 'package:habesha_names/app/modules/shell/controllers/shell_controller.dart';
import 'package:habesha_names/app/services/partner_service.dart';
import 'package:habesha_names/app/services/preferences_service.dart';
import 'package:habesha_names/app/theme/app_theme.dart';
import 'package:habesha_names/app/translations/app_translations.dart';
import 'package:habesha_names/app/translations/locale_keys.dart';

import '../support/fake_partner.dart';
import '../support/fakes.dart';
import '../support/memory_storage.dart';

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  Future<void> pumpApp(WidgetTester t) async {
    await t.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: AppTranslations.english,
        theme: AppTheme.light(AppTranslations.english),
        home: const Scaffold(body: SizedBox()),
      ),
    );
    await t.pumpAndSettle();
  }

  group('Back button', () {
    late List<String> platformCalls;

    setUp(() {
      Get.testMode = true;
      platformCalls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            platformCalls.add(call.method);
            return null;
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      Get.reset();
    });

    ShellController shell() => ShellController(
      PartnerService(FakeRemote(FakeServer(), 'u'), MemoryStorageService()),
    );

    testWidgets('other tab → back goes to Discover, no dialog', (t) async {
      await pumpApp(t);
      final ShellController c = shell()..selectIndex(2);
      await c.onBack();
      await t.pumpAndSettle();
      expect(c.currentTab.value, ShellTab.discover);
      expect(find.text(LocaleKeys.exitTitle.tr), findsNothing);
    });

    testWidgets('Discover → asks; Stay keeps the app, Exit closes it', (
      t,
    ) async {
      await pumpApp(t);
      final ShellController c = shell();

      unawaited(c.onBack());
      await t.pumpAndSettle();
      expect(find.text(LocaleKeys.exitMessage.tr), findsOneWidget);
      await t.tap(find.text(LocaleKeys.exitStay.tr));
      await t.pumpAndSettle();
      expect(platformCalls, isNot(contains('SystemNavigator.pop')));

      unawaited(c.onBack());
      await t.pumpAndSettle();
      await t.tap(find.text(LocaleKeys.exitConfirm.tr));
      await t.pumpAndSettle();
      expect(platformCalls, contains('SystemNavigator.pop'));
    });
  });

  // Plain tests: the repository does real async work (see other repo tests).
  group('Discover pull-to-refresh', () {
    setUp(() => Get.testMode = true);
    tearDown(Get.reset);

    Future<(RepoHarness, DiscoverController)> setUpDiscover() async {
      final RepoHarness h = RepoHarness();
      await h.repo.ensureReady();
      final DiscoverController c = DiscoverController(
        h.repo,
        PreferencesService(MemoryStorageService()),
      );
      await c.load();
      return (h, c);
    }

    test('syncs new names from the server and redraws', () async {
      final (RepoHarness h, DiscoverController c) = await setUpDiscover();
      final NameModel fresh = NameModel.fromJson({
        ...sampleNames.first.toJson(),
        'id': 'brand-new',
        'name_latin': 'Brandnew',
        'updated_at': DateTime.utc(2030).toIso8601String(),
      });
      h.remote.next = RemoteNameChanges(
        upserts: [fresh],
        deletedIds: const [],
        maxUpdatedAt: fresh.updatedAt,
      );
      final int before = h.remote.requestedSince.length;
      await c.pullToRefresh();
      expect(h.remote.requestedSince.length, before + 1);
      expect(await h.repo.getById('brand-new'), isNotNull);
      expect(c.state, isNotNull);
    });

    test('offline: keeps the saved names', () async {
      final (RepoHarness h, DiscoverController c) = await setUpDiscover();
      final DiscoverData? before = c.state;
      h.remote.error = Exception('offline');
      await c.pullToRefresh(); // must not throw
      expect(c.state, isNotNull);
      expect(c.state!.nameOfDay?.id, before?.nameOfDay?.id);
    });
  });
}
