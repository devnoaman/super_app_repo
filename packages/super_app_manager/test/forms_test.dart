import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_forms/pdf.dart';
import 'package:super_app_manager/src/capabilities/capability_registry.dart';
import 'package:super_app_manager/src/capabilities/handlers/print_form_handler.dart';
import 'package:super_app_manager/src/capabilities/shell_context.dart';
import 'package:super_app_manager/src/forms/super_app_forms.dart';
import 'package:super_app_manager/src/mini_app_entity/mini_app_entity.dart';
import 'package:super_app_manager/src/offline/super_app_connectivity.dart';

FormTemplate _template(String miniAppId, String key, {String html = '<p>{{name}}</p>'}) =>
    FormTemplate(miniAppId: miniAppId, key: key, name: key, html: html);

MiniAppEntity _app(String id) => MiniAppEntity(
  id: id,
  name: id,
  url: 'https://$id.example.com',
  version: '1.0.0',
  requiredVersion: '0.0.0',
  requiredPermissions: const ['forms'],
  authScopes: const [],
  primaryColor: const Color(0xFF000000),
);

Future<PrintFormResult> _print(
  PrintFormRequest request, {
  String miniAppId = 'hr',
  Set<String> granted = const {'forms'},
}) async {
  final registry = CapabilityRegistry([const PrintFormHandler()]);
  final envelope = jsonDecode(
    jsonEncode(ShellEnvelope.request(Capabilities.printForm, request)),
  );
  final response = await registry.dispatch(
    envelope,
    ShellContext(miniApp: _app(miniAppId)),
    grantedPermissions: granted,
  );
  return ShellEnvelope.decodeResponse(
    Capabilities.printForm,
    jsonDecode(jsonEncode(response)),
  );
}

Matcher _shellError(String code) =>
    throwsA(isA<ShellException>().having((e) => e.code, 'code', code));

/// Lists in a record compare by identity, so each part is checked alone.
void _expectCall((List<String>, String?) call, List<String> ids, String? rev) {
  expect(call.$1, ids);
  expect(call.$2, rev);
}

void main() {
  late List<(List<String>, String?)> calls;
  late FormLibraryFetch Function() answer;
  late FormDocument? converted;

  setUp(() {
    SuperAppForms.resetForTest();
    SuperAppConnectivity.debugSetOnline(true);
    calls = [];
    converted = null;
    answer = () => FormLibraryFetch.updated(
      FormLibrary(
        revision: 'r1',
        templates: [_template('hr', 'leave-request')],
        variables: const [FormVariable(key: 'company_name', value: 'Acme')],
      ),
    );
    SuperAppForms.fetcher = ({required miniAppIds, revision}) async {
      calls.add((miniAppIds, revision));
      return answer();
    };
    FormPdf.convert = (document) async {
      converted = document;
      return Uint8List.fromList(utf8.encode('%PDF-fake'));
    };
  });

  group('sync', () {
    test('stores the library and sends its revision next time', () async {
      expect(await SuperAppForms.sync(['hr', 'finance', 'hr']), isTrue);
      _expectCall(calls.single, ['finance', 'hr'], null);
      final library = await SuperAppForms.library();
      expect(library.revision, 'r1');
      expect(library.template('hr', 'leave-request'), isNotNull);

      answer = () => const FormLibraryFetch.unchanged();
      expect(await SuperAppForms.sync(['hr', 'finance']), isFalse);
      _expectCall(calls.last, ['finance', 'hr'], 'r1');
    });

    test('a different set of mini apps does not send a revision', () async {
      await SuperAppForms.sync(['hr']);
      await SuperAppForms.sync(['hr', 'finance']);
      expect(calls.last.$2, isNull);
    });

    test('a full sync replaces the set; 304 works again after it shrinks', () async {
      answer = () => FormLibraryFetch.updated(
        FormLibrary(
          revision: 'r1',
          templates: [_template('hr', 'a'), _template('finance', 'b')],
        ),
      );
      await SuperAppForms.sync(['hr', 'finance']);
      answer = () => FormLibraryFetch.updated(
        FormLibrary(revision: 'r2', templates: [_template('hr', 'a')]),
      );
      await SuperAppForms.sync(['hr']);
      final library = await SuperAppForms.library();
      expect(library.miniAppIds, ['hr']);
      expect(library.template('finance', 'b'), isNull);
      answer = () => const FormLibraryFetch.unchanged();
      await SuperAppForms.sync(['hr']);
      _expectCall(calls.last, ['hr'], 'r2');
    });

    test('syncs run one after another', () async {
      final results = await Future.wait([
        SuperAppForms.sync(['hr']),
        SuperAppForms.sync(['hr']),
        SuperAppForms.sync(['hr']),
      ]);
      expect(results, [true, true, true]);
      expect(calls.map((c) => c.$2), [null, 'r1', 'r1']);
    });

    test('offline does nothing', () async {
      SuperAppConnectivity.debugSetOnline(false);
      expect(await SuperAppForms.sync(['hr']), isFalse);
      expect(calls, isEmpty);
    });

    test('a failing fetch keeps what is stored', () async {
      await SuperAppForms.sync(['hr']);
      answer = () => throw StateError('500');
      expect(await SuperAppForms.sync(['hr']), isFalse);
      expect(
        (await SuperAppForms.library()).template('hr', 'leave-request'),
        isNotNull,
      );
    });
  });

  group('printForm', () {
    test('pdf: fills the template with data and variables', () async {
      SuperAppForms.fetcher = ({required miniAppIds, revision}) async =>
          FormLibraryFetch.updated(
            FormLibrary(
              templates: [
                _template('hr', 'leave-request', html: '{{@company_name}}: {{name}} {{title}}'),
              ],
              variables: const [FormVariable(key: 'company_name', value: 'Acme')],
            ),
          );
      final result = await _print(
        const PrintFormRequest(
          form: 'leave-request',
          data: {'name': 'Taha'},
          action: PrintFormAction.pdf,
        ),
      );
      expect(utf8.decode(result.pdf!), '%PDF-fake');
      expect(result.fileName, 'leave-request.pdf');
      expect(result.missing, ['title']);
      expect(converted!.html, contains('<body>Acme: Taha </body>'));
    });

    test('a mini app cannot print another mini app\'s form', () async {
      await SuperAppForms.sync(['hr']);
      expect(
        _print(
          const PrintFormRequest(
            form: 'leave-request',
            action: PrintFormAction.pdf,
          ),
          miniAppId: 'finance',
        ),
        _shellError(ShellErrorCode.failed),
      );
    });

    test('needs the forms permission', () async {
      expect(
        _print(
          const PrintFormRequest(form: 'leave-request'),
          granted: const {'share'},
        ),
        _shellError(ShellErrorCode.permissionDenied),
      );
    });

    test('a malformed template fails cleanly', () async {
      answer = () => FormLibraryFetch.updated(
        FormLibrary(templates: [_template('hr', 'bad', html: '{{#if a}}')]),
      );
      expect(
        _print(const PrintFormRequest(form: 'bad', action: PrintFormAction.pdf)),
        _shellError(ShellErrorCode.failed),
      );
    });
  });

  test('request and result survive the bridge', () {
    final request = PrintFormRequest.fromJson(
      jsonDecode(
        jsonEncode(
          const PrintFormRequest(
            form: 'f',
            data: {
              'a': 1,
              'b': ['x'],
            },
            action: PrintFormAction.share,
            fileName: 'x.pdf',
            language: 'ar',
          ).toJson(),
        ),
      ),
    );
    expect(request.action, PrintFormAction.share);
    expect(request.data['b'], ['x']);
    expect(request.language, 'ar');

    final result = PrintFormResult.fromJson(
      jsonDecode(
        jsonEncode(
          PrintFormResult(
            action: PrintFormAction.pdf,
            fileName: 'f.pdf',
            pdf: Uint8List.fromList([1, 2, 3]),
            templateVersion: 4,
            missing: const ['x'],
          ).toJson(),
        ),
      ),
    );
    expect(result.pdf, [1, 2, 3]);
    expect(result.templateVersion, 4);
    expect(result.missing, ['x']);
  });
}
