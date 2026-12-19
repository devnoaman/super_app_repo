import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_manager/super_app_manager.dart';

class _Turkish extends SuperAppManagerStringsEn {
  const _Turkish();
  @override
  String get cancel => 'İptal';
  @override
  String externalLinkTitle(String appName) =>
      '$appName uygulamasından çıkılıyor';
}

class _CustomArabic extends SuperAppManagerStringsAr {
  const _CustomArabic();
  @override
  String get proceed => 'افتح';
}

void main() {
  SuperAppManagerStrings resolve(
    String tag, [
    Map<String, SuperAppManagerStrings> locales = const {},
  ]) {
    final parts = tag.split('_');
    return SuperAppManagerLocalizations.resolve(
      Locale(parts[0], parts.length > 1 ? parts[1] : null),
      locales: locales,
    );
  }

  test('built-in languages', () {
    expect(resolve('ar').cancel, 'إلغاء');
    expect(resolve('ar_IQ').cancel, 'إلغاء');
    expect(resolve('en_US').cancel, 'Cancel');
  });

  test('unknown locale falls back to English', () {
    expect(resolve('tr').cancel, 'Cancel');
  });

  test('host adds a language; missing strings fall back to its base', () {
    final tr = resolve('tr_TR', {'tr': const _Turkish()});
    expect(tr.cancel, 'İptal');
    expect(
      tr.externalLinkTitle('Etkinlikler'),
      'Etkinlikler uygulamasından çıkılıyor',
    );
    expect(tr.proceed, 'Proceed');
  });

  test('host overrides single built-in strings', () {
    final ar = resolve('ar', {'ar': const _CustomArabic()});
    expect(ar.proceed, 'افتح');
    expect(ar.cancel, 'إلغاء');
  });

  test('full tag wins over language code', () {
    const ptBr = _Turkish();
    final s = resolve('pt_BR', {
      'pt': const SuperAppManagerStringsEn(),
      'pt_BR': ptBr,
    });
    expect(identical(s, ptBr), isTrue);
  });

  Future<SuperAppManagerStrings> stringsIn(
    WidgetTester tester, {
    required Locale locale,
    List<LocalizationsDelegate<dynamic>> delegates = const [],
  }) async {
    late SuperAppManagerStrings strings;
    await tester.pumpWidget(
      Localizations(
        locale: locale,
        delegates: [...delegates, DefaultWidgetsLocalizations.delegate],
        child: Builder(
          builder: (context) {
            strings = SuperAppManagerStrings.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    return strings;
  }

  testWidgets('of() uses the registered delegate', (tester) async {
    final s = await stringsIn(
      tester,
      locale: const Locale('tr'),
      delegates: [
        const SuperAppManagerLocalizations(locales: {'tr': _Turkish()}),
      ],
    );
    expect(s.cancel, 'İptal');
  });

  testWidgets('of() works without the delegate (built-ins only)', (
    tester,
  ) async {
    final s = await stringsIn(tester, locale: const Locale('ar'));
    expect(s.cancel, 'إلغاء');
  });
}
