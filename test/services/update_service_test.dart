import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:habesha_names/app/services/update_service.dart';
import 'package:habesha_names/app/translations/app_translations.dart';
import 'package:habesha_names/app/translations/locale_keys.dart';

class FakeChecker implements UpdateChecker {
  FakeChecker({this.available = true, this.fails = false});

  final bool available;
  final bool fails;
  int checks = 0;
  int starts = 0;

  @override
  Future<bool> isUpdateAvailable() async {
    checks++;
    if (fails) throw Exception('not a Play install');
    return available;
  }

  @override
  Future<bool> startUpdate() async {
    starts++;
    return true;
  }
}

void main() {
  setUp(() => Get.testMode = true);
  tearDown(Get.reset);

  Future<void> pumpApp(WidgetTester t) async {
    await t.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: AppTranslations.english,
        home: const Scaffold(body: SizedBox()),
      ),
    );
    await t.pump();
  }

  testWidgets('new release: popup, Update starts Play update', (t) async {
    await pumpApp(t);
    final FakeChecker c = FakeChecker();
    final Future<void> done = UpdateService(c).promptIfAvailable();
    await t.pumpAndSettle();
    expect(find.text(LocaleKeys.updateTitle.tr), findsOneWidget);
    await t.tap(find.text(LocaleKeys.updateNow.tr));
    await t.pumpAndSettle();
    await done;
    expect(c.starts, 1);
  });

  testWidgets('Later: no update, and no second popup this launch', (t) async {
    await pumpApp(t);
    final FakeChecker c = FakeChecker();
    final UpdateService s = UpdateService(c);
    final Future<void> done = s.promptIfAvailable();
    await t.pumpAndSettle();
    await t.tap(find.text(LocaleKeys.updateLater.tr));
    await t.pumpAndSettle();
    await done;
    await s.promptIfAvailable();
    await t.pumpAndSettle();
    expect(c.starts, 0);
    expect(c.checks, 1);
    expect(find.text(LocaleKeys.updateTitle.tr), findsNothing);
  });

  testWidgets('no release or check fails: no popup', (t) async {
    await pumpApp(t);
    await UpdateService(FakeChecker(available: false)).promptIfAvailable();
    await UpdateService(FakeChecker(fails: true)).promptIfAvailable();
    await t.pumpAndSettle();
    expect(find.text(LocaleKeys.updateTitle.tr), findsNothing);
  });
}
