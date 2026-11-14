import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_forms/super_app_forms.dart';

const _logo = FormVariable(
  key: 'logo',
  label: 'Company logo',
  kind: FormVariableKind.image,
  value: 'data:image/png;base64,iVBORw0KGgo=',
);

const _company = FormVariable(key: 'company_name', value: 'Transforat & Co');

final _variables = {_logo.key: _logo, _company.key: _company};

String _render(String source, [Map<String, Object?> data = const {}]) =>
    FormTemplateEngine.render(source, data: data, variables: _variables).html;

void main() {
  group('values', () {
    test('fills and escapes data', () {
      expect(
        _render('<p>{{name}}</p>', {'name': '<b>Taha</b> & "co"'}),
        '<p>&lt;b&gt;Taha&lt;/b&gt; &amp; &quot;co&quot;</p>',
      );
    });

    test('reads nested maps and list positions', () {
      expect(
        _render('{{employee.name}} / {{lines.1}}', {
          'employee': {'name': 'Taha'},
          'lines': ['a', 'b'],
        }),
        'Taha / b',
      );
    });

    test('line breaks print as <br> in text, not in attributes', () {
      expect(
        _render('<p title="{{note}}">{{note}}</p>', {'note': 'a\nb'}),
        '<p title="a\nb">a<br>b</p>',
      );
    });

    test('numbers, booleans and lists', () {
      expect(
        _render('{{a}}|{{b}}|{{c}}|{{d}}', {
          'a': 3.0,
          'b': 2.5,
          'c': true,
          'd': ['x', 'y'],
        }),
        '3|2.5|true|x, y',
      );
    });

    test('missing values print nothing and are reported', () {
      final result = FormTemplateEngine.render(
        '[{{name}}][{{title}}]',
        data: {'title': null},
      );
      expect(result.html, '[][]');
      expect(result.missing, {'name', 'title'});
    });

    test('accepts spaces inside braces', () {
      expect(_render('{{  name  }}', {'name': 'x'}), 'x');
    });
  });

  group('variables', () {
    test('text variable is escaped', () {
      expect(_render('{{@company_name}}'), 'Transforat &amp; Co');
    });

    test('image variable prints an <img> in text', () {
      expect(
        _render('<div>{{@logo}}</div>'),
        '<div><img class="sa-var sa-var-logo" '
        'src="data:image/png;base64,iVBORw0KGgo=" alt="Company logo"></div>',
      );
    });

    test('image variable prints the data URL inside a tag', () {
      expect(
        _render('<img src="{{@logo}}" width="80">'),
        '<img src="data:image/png;base64,iVBORw0KGgo=" width="80">',
      );
    });

    test('a > inside a quoted attribute does not end the tag', () {
      expect(
        _render('<img alt="a>b" src="{{@logo}}">'),
        '<img alt="a>b" src="data:image/png;base64,iVBORw0KGgo=">',
      );
    });

    test('after a tag closes, the placeholder is text again', () {
      expect(_render('<b class="x">{{@logo}}</b>'), contains('<img '));
    });

    test('an HTML comment does not open a tag', () {
      expect(_render('<!-- <a -->{{@logo}}'), contains('<img '));
    });

    test('an image that is not inline data is dropped', () {
      final result = FormTemplateEngine.render(
        '<img src="{{@remote}}">',
        variables: {
          'remote': const FormVariable(
            key: 'remote',
            kind: FormVariableKind.image,
            value: 'https://evil.example/pixel.png',
          ),
        },
      );
      expect(result.html, '<img src="">');
    });

    test('unknown variables are reported', () {
      final result = FormTemplateEngine.render('{{@stamp}}');
      expect(result.html, '');
      expect(result.unknownVariables, {'stamp'});
    });
  });

  group('check', () {
    test('compares to a value', () {
      expect(
        _render('{{check type "annual"}} {{check type "sick"}}', {
          'type': 'annual',
        }),
        '☑ ☐',
      );
    });

    test('checks truthiness', () {
      expect(_render('{{check a}}{{check b}}', {'a': true, 'b': 0}), '☑☐');
    });
  });

  group('if', () {
    test('then and else', () {
      const source = '{{#if reason}}R:{{reason}}{{else}}none{{/if}}';
      expect(_render(source, {'reason': 'Family'}), 'R:Family');
      expect(_render(source, {'reason': ''}), 'none');
      expect(_render(source), 'none');
    });

    test('unless', () {
      expect(_render('{{#unless ok}}no{{/unless}}', {'ok': false}), 'no');
    });

    test('== and !=', () {
      expect(
        _render('{{#if t == "a"}}A{{/if}}{{#if t != "a"}}B{{/if}}', {
          't': 'a',
        }),
        'A',
      );
    });

    test('nested blocks', () {
      expect(
        _render('{{#if a}}{{#if b}}ab{{else}}a{{/if}}{{/if}}', {
          'a': 1,
          'b': [],
        }),
        'a',
      );
    });
  });

  group('each', () {
    test('repeats with item scope, index, count and outer data', () {
      expect(
        _render(
          '{{#each items}}{{\$index}}/{{\$count}} {{name}} {{currency}};{{/each}}',
          {
            'currency': 'IQD',
            'items': [
              {'name': 'Pen'},
              {'name': 'Desk', 'currency': 'USD'},
            ],
          },
        ),
        '1/2 Pen IQD;2/2 Desk USD;',
      );
    });

    test('this is the item', () {
      expect(
        _render('{{#each tags}}[{{this}}]{{/each}}', {
          'tags': ['a', 'b'],
        }),
        '[a][b]',
      );
    });

    test('else when empty', () {
      expect(
        _render('{{#each items}}x{{else}}none{{/each}}', {'items': []}),
        'none',
      );
    });
  });

  group('variables in blocks', () {
    test('if, check and each read manager variables', () {
      final result = FormTemplateEngine.render(
        '{{#if @company_name}}[{{@company_name}}]{{/if}}'
        '{{check @company_name "Acme"}}{{#if @stamp}}x{{/if}}',
        variables: {'company_name': const FormVariable(key: 'company_name', value: 'Acme')},
      );
      expect(result.html, '[Acme]☑');
      expect(result.missing, isEmpty);
      expect(result.unknownVariables, {'stamp'});
    });
  });

  group('attributes', () {
    test('an apostrophe in a bare word does not open a quote', () {
      expect(
        _render("<td title=O'Brien>{{@logo}}</td>"),
        contains('<img class="sa-var sa-var-logo"'),
      );
    });

    test('a value in an unquoted attribute cannot add attributes', () {
      expect(
        _render('<b class={{x}}>', {'x': 'a onclick=alert(1)'}),
        '<b class=a&#32;onclick&#61;alert(1)>',
      );
    });
  });

  test('comments print nothing', () {
    expect(_render('a{{! note }}b'), 'ab');
  });

  group('errors', () {
    void fails(String source, String message, {int? line}) {
      expect(
        () => FormTemplateEngine.validate(source),
        throwsA(
          isA<FormTemplateException>()
              .having((e) => e.message, 'message', contains(message))
              .having((e) => e.line, 'line', line ?? anything),
        ),
      );
    }

    test('unclosed braces', () => fails('a {{name', 'never closed'));
    test('unclosed block, with its line', () {
      fails('<p>\n{{#if a}}\nx', '{{#if}} is never closed', line: 2);
    });
    test('wrong closing', () => fails('{{#if a}}{{/each}}', 'closes'));
    test('stray close', () => fails('{{/if}}', 'no opening'));
    test('two elses', () {
      fails('{{#if a}}{{else}}{{else}}{{/if}}', 'two {{else}}');
    });
    test('bad name', () => fails('{{a b}}', 'Unknown placeholder'));
    test('check needs quotes', () => fails('{{check a b}}', 'quotes'));
    test('unknown block', () => fails('{{#with a}}{{/with}}', 'Unknown block'));
    test('issues never throws', () {
      expect(FormTemplateEngine.issues('{{#if a}}'), hasLength(1));
      expect(FormTemplateEngine.issues('{{a}}'), isEmpty);
    });
  });

  test('placeholders lists fields and variables once, in order', () {
    final used = FormTemplateEngine.placeholders(
      '{{@logo}} {{name}} {{check type "a"}} {{#if reason}}{{reason}}{{/if}}'
      '{{#each items}}{{this}}{{\$index}}{{label}}{{/each}}{{@logo}}{{! x }}',
    );
    expect(used.fields, ['name', 'type', 'reason', 'items', 'label']);
    expect(used.variables, ['logo']);
  });
}
