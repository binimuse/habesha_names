import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:habesha_names_admin/core/theme.dart';
import 'package:habesha_names_admin/data/admin_name.dart';
import 'package:habesha_names_admin/data/admin_repository.dart';
import 'package:habesha_names_admin/pages/names_page.dart';

class FakeRepo implements AdminRepository {
  @override
  Stream<List<AdminName>> watchNames() => Stream.value(const [
    AdminName(
      id: 'hiwot',
      nameLatin: 'Hiwot',
      nameGeez: 'ሕይወት',
      gender: 'girl',
      languages: ['amharic', 'tigrinya'],
      faiths: ['orthodox'],
      themes: ['life'],
      verified: true,
      audioUrl: 'https://x/h.mp3',
    ),
    AdminName(
      id: 'bethel',
      nameLatin: 'Bethel',
      nameGeez: 'ቤቴል',
      gender: 'girl',
      languages: ['amharic'],
      faiths: ['protestant'],
      themes: ['faith'],
      modern: true,
    ),
    AdminName(
      id: 'ahmed',
      nameLatin: 'Ahmed',
      nameGeez: 'አሕመድ',
      gender: 'boy',
      languages: ['oromo'],
      faiths: ['muslim'],
    ),
  ]);

  @override
  Stream<List<AdminName>> watchDrafts() => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  setUp(() => Get.testMode = true);
  tearDown(Get.reset);

  Future<NamesController> pumpAt(WidgetTester t, Size size) async {
    Get.put<AdminRepository>(FakeRepo());
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      GetMaterialApp(theme: AdminTheme.light(), home: const NamesPage()),
    );
    await t.pumpAndSettle();
    return Get.find<NamesController>();
  }

  List<String> ids(NamesController c) => c.visible.map((e) => e.id).toList();

  testWidgets('faith, language, theme, modern, verified, audio filters', (
    t,
  ) async {
    final NamesController c = await pumpAt(t, const Size(1280, 800));
    expect(ids(c), ['ahmed', 'bethel', 'hiwot']);

    c.faith.value = 'muslim';
    expect(ids(c), ['ahmed']);
    c.clearFilters();

    c.language.value = 'amharic';
    expect(ids(c), ['bethel', 'hiwot']);
    c.modern.value = true;
    expect(ids(c), ['bethel']);
    c.modern.value = false; // classic
    expect(ids(c), ['hiwot']);
    c.clearFilters();

    c.verified.value = false;
    expect(ids(c), ['ahmed', 'bethel']);
    c.verified.value = null;
    c.hasAudio.value = true;
    expect(ids(c), ['hiwot']);
    c.hasAudio.value = null;
    c.theme.value = 'faith';
    expect(ids(c), ['bethel']);
    expect(c.hasExtraFilters, isTrue);
    c.clearFilters();
    expect(c.hasExtraFilters, isFalse);
  });

  for (final Size size in const [Size(1280, 800), Size(390, 844)]) {
    testWidgets('filter menus work and fit at $size', (t) async {
      final NamesController c = await pumpAt(t, size);
      await t.tap(find.text('Faith'));
      await t.pumpAndSettle();
      await t.tap(find.text('Protestant').last);
      await t.pumpAndSettle();
      expect(ids(c), ['bethel']);
      expect(find.text('Faith: Protestant'), findsOneWidget);
      expect(find.text('Showing 1 of 3'), findsOneWidget);

      await t.tap(find.text('Faith: Protestant'));
      await t.pumpAndSettle();
      await t.tap(find.text('Any faith'));
      await t.pumpAndSettle();
      expect(c.faith.value, isNull); // "Any" really clears it
      expect(ids(c), hasLength(3));
      expect(t.takeException(), isNull);
    });
  }
}
