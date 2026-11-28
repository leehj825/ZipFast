// Renders the app's real screens (with sample data) to PNGs for the Play Store listing.
//
//   STORE_OUT=/some/dir [STORE_LOCALE=ko] flutter test tool/store_screenshots_test.dart
//
// STORE_LOCALE=ko renders the Korean UI. The Flutter SDK has no Hangul font, so that run uses
// WenQuanYi Zen Hei (path in STORE_CJK_FONT) in place of Roboto.
//
// Not part of the normal test run (it lives in tool/, not test/). Needs the Flutter SDK's
// bundled Roboto and Material icon fonts (read from $FLUTTER_ROOT).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zipfast/app.dart';
import 'package:zipfast/l10n/gen/app_localizations.dart';
import 'package:zipfast/engine/archive_engine.dart';
import 'package:zipfast/engine/models.dart';
import 'package:zipfast/state/app_state.dart';
import 'package:zipfast/state/storage_service.dart';
import 'package:zipfast/ui/create_sheet.dart';
import 'package:zipfast/ui/viewer_page.dart';

Future<void> loadFonts(String locale) async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter';
  final dir = '$root/bin/cache/artifacts/material_fonts';
  Future<ByteData> bytes(String f) async => ByteData.sublistView(await File(f).readAsBytes());
  final roboto = FontLoader('Roboto');
  if (locale == 'ko') {
    // One font that has both Latin and Hangul glyphs.
    final cjk = Platform.environment['STORE_CJK_FONT'] ?? '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc';
    roboto.addFont(bytes(cjk));
  } else {
    for (final f in ['Regular', 'Medium', 'Bold', 'Italic']) {
      roboto.addFont(bytes('$dir/Roboto-$f.ttf'));
    }
  }
  await roboto.load();
  final icons = FontLoader('MaterialIcons')..addFont(bytes('$dir/MaterialIcons-Regular.otf'));
  await icons.load();
}

/// Creates a sparse file of [size] bytes (reads as zeros), dated [daysAgo] days ago.
File sparse(String path, int size, {int daysAgo = 0}) {
  File(path).parent.createSync(recursive: true);
  final raf = File(path).openSync(mode: FileMode.write)..truncateSync(size);
  raf.closeSync();
  File(path).setLastModifiedSync(DateTime(2026, 11, 27, 10).subtract(Duration(days: daysAgo)));
  return File(path);
}

const mb = 1024 * 1024;

void main() {
  final out = Directory(Platform.environment['STORE_OUT'] ?? '/tmp/zipfast_store_shots')..createSync(recursive: true);

  testWidgets('store screenshots', (tester) async {
    // flutter_test draws elevation shadows as solid black outlines; draw real shadows.
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true); // flutter_test checks it is restored
    // ignore: avoid_print
    print('step: fonts');
    final locale = Platform.environment['STORE_LOCALE'] ?? 'en';
    final l10n = lookupAppLocalizations(Locale(locale));
    await tester.runAsync(() => loadFonts(locale));
    // ignore: avoid_print
    print('step: fonts loaded');
    final root = Directory.systemTemp.createTempSync('zipfast_store_');
    addTearDown(() => root.deleteSync(recursive: true));
    final storage = StorageService.forTesting();

    // ---- sample files -------------------------------------------------------------------
    final arch = p.join(storage.appFilesDir, 'Archives');
    final rar = sparse(p.join(arch, 'work_2026_final.part1.rar'), 78 * mb, daysAgo: 0);
    final zip = sparse(p.join(arch, 'travel_photos_backup.zip'), 342 * mb, daysAgo: 1);
    final sevenZ = sparse(p.join(arch, 'project_draft.7z'), 12 * mb + 400 * 1024, daysAgo: 3);
    sparse(p.join(arch, 'server_logs.tar.gz'), 56 * mb, daysAgo: 6);
    sparse(p.join(arch, 'ubuntu-24.04.iso'), 1800 * mb, daysAgo: 9);
    sparse(p.join(storage.appFilesDir, 'Extracted', 'travel_photos_backup', 'Photos', 'IMG_0412.jpg'), 4 * mb, daysAgo: 1);
    sparse(p.join(storage.appFilesDir, 'Extracted', 'project_draft', 'Specs', 'design.pdf'), 3 * mb, daysAgo: 3);
    sparse(p.join(storage.appFilesDir, 'Extracted', 'project_draft', 'notes.txt'), 3 * 1024, daysAgo: 3);
    sparse(p.join(storage.appFilesDir, 'budget_2026.xlsx'), 240 * 1024, daysAgo: 2);
    sparse(p.join(storage.appFilesDir, 'contract_signed.pdf'), 2 * mb + 100 * 1024, daysAgo: 4);

    // ignore: avoid_print
    print('step: sample files done');
    // The zip shown in the viewer: realistic folder contents.
    final src = p.join(root.path, 'Trip');
    for (final f in <(String, int, int)>[
      ('Photos/IMG_0412.jpg', 4 * mb + 200 * 1024, 20),
      ('Photos/IMG_0413.jpg', 3 * mb + 800 * 1024, 20),
      ('Photos/IMG_0414.jpg', 5 * mb, 19),
      ('Documents/Itinerary.pdf', 1 * mb + 100 * 1024, 30),
      ('Documents/Hotel booking.pdf', 640 * 1024, 31),
      ('Maps/route.png', 2 * mb, 25),
      ('README.txt', 2 * 1024, 40),
      ('packing_list.txt', 1 * 1024, 40),
      ('budget.xlsx', 96 * 1024, 35),
    ]) {
      sparse(p.join(src, f.$1), f.$2, daysAgo: f.$3);
    }
    // The viewer opens a small real zip with the same name; the list shows the 342 MB placeholder.
    final zipPath = p.join(root.path, 'viewer', 'travel_photos_backup.zip');
    Directory(p.dirname(zipPath)).createSync(recursive: true);
    await tester.runAsync(() => const DartArchiveEngine()
        .create(CreateRequest(
          sourcePaths: [p.join(src, 'Photos'), p.join(src, 'Documents'), p.join(src, 'Maps'), p.join(src, 'README.txt'), p.join(src, 'packing_list.txt'), p.join(src, 'budget.xlsx')],
          outputPath: zipPath,
          tempDir: storage.tempDir,
        ))
        .result);
    // ignore: avoid_print
    print('step: zip built');
    zip.existsSync();

    // ---- app -----------------------------------------------------------------------------
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({
      'locale': locale,
      'history': '["${rar.path}","${zip.path}","${sevenZ.path}","${p.join(arch, 'server_logs.tar.gz')}","${p.join(arch, 'ubuntu-24.04.iso')}"]',
    });
    final state = AppState(await SharedPreferences.getInstance());
    final key = GlobalKey();
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
    tester.view
      ..physicalSize = const Size(1080, 1920)
      ..devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: state),
        Provider<StorageService>.value(value: storage),
      ],
      child: RepaintBoundary(key: key, child: const ZipFastApp()),
    ));

    Future<void> settle() async {
      await tester.pump();
      for (var i = 0; i < 60; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
        await tester.pump(const Duration(milliseconds: 50));
        if (i >= 2 && find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
      }
      await tester.pumpAndSettle();
    }

    Future<void> shot(String name) async {
      // No focus ring in the picture: force touch mode and drop any focus.
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      late Uint8List png;
      await tester.runAsync(() async {
        final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 3.0);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        png = data!.buffer.asUint8List();
      });
      File(p.join(out.path, '$name.png')).writeAsBytesSync(png);
      // ignore: avoid_print
      print('wrote $name.png (${png.length ~/ 1024} KB)');
    }

    NavigatorState nav() => tester.state<NavigatorState>(find.byType(Navigator).first);

    // 1. Home
    // ignore: avoid_print
    print('step: home');
    await settle();
    await shot('1_home');

    // 2. Archive viewer with a selection
    nav().push(MaterialPageRoute<void>(builder: (_) => ViewerPage(path: zipPath)));
    await settle();
    final boxes = find.byType(Checkbox);
    await tester.tap(boxes.at(2)); // Photos (3 files)
    await tester.pump();
    await tester.tap(boxes.at(3)); // budget.xlsx
    await tester.pump();
    await shot('2_viewer');

    // 3. Filename-encoding picker
    await tester.tap(find.textContaining('${l10n.encodingLabel}:'));
    await tester.pumpAndSettle();
    await shot('3_encoding');
    await tester.tapAt(const Offset(40, 40)); // dismiss the sheet
    await tester.pumpAndSettle();
    nav().pop();
    await settle();

    // 4. Create sheet
    final context = tester.element(find.text(l10n.createArchive).first);
    showCreateSheet(context, [rar.path, p.join(arch, 'server_logs.tar.gz'), p.join(storage.appFilesDir, 'budget_2026.xlsx')]);
    await tester.pumpAndSettle();
    await tester.tap(find.text('7Z').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.passwordProtect));
    await tester.pumpAndSettle();
    await shot('4_create');
    nav().pop(); // the tall sheet leaves no barrier to tap
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing, reason: 'create sheet should be closed');

    // 5. Files tab (file manager) with a selection
    await tester.tap(find.text(l10n.tabBrowse).first);
    await settle();
    await tester.tap(find.text('Archives'));
    await settle();
    await tester.longPress(find.text('project_draft.7z'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('server_logs.tar.gz'));
    await tester.pumpAndSettle();
    await shot('5_files');
  }, timeout: const Timeout(Duration(minutes: 4)));
}
