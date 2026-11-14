import 'package:flutter/widgets.dart';

/// Every string [FormTemplateEditor] shows. English and Arabic are built in;
/// pass your own (extend one of them) to `FormTemplateEditor.strings` to
/// change any of them.
abstract class FormEditorStrings {
  const FormEditorStrings();

  /// Arabic for an `ar` locale, else English.
  static FormEditorStrings of(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'ar'
      ? const FormEditorStringsAr()
      : const FormEditorStringsEn();

  String get pageSection;
  String get paperSize;
  String get orientation;
  String get portrait;
  String get landscape;
  String get marginMm;
  String get direction;
  String get directionAuto;
  String get directionLtr;
  String get directionRtl;

  String get fieldsSection;
  String get fieldsHelp;
  String get fieldKey;
  String get fieldLabel;
  String get fieldSample;
  String get addField;
  String get addUsedFields;
  String get removeField;
  String get noFields;

  String get templateSection;
  String get templateHelp;
  String get html;
  String get css;
  String get insertField;
  String get insertVariable;
  String get insertBlock;
  String get addImage;
  String get blockCheckbox;
  String get blockIf;
  String get blockEach;
  String get blockPageBreak;
  String get blockSignature;

  String get issuesSection;
  String get noIssues;
  String missingSample(String field);
  String unknownVariable(String key);
  String undeclaredField(String field);

  String get previewSection;
  String get previewHelp;
  String get previewFailed;
  String get refreshPreview;
}

class FormEditorStringsEn extends FormEditorStrings {
  const FormEditorStringsEn();

  @override
  String get pageSection => 'Page';
  @override
  String get paperSize => 'Paper';
  @override
  String get orientation => 'Orientation';
  @override
  String get portrait => 'Portrait';
  @override
  String get landscape => 'Landscape';
  @override
  String get marginMm => 'Margin (mm)';
  @override
  String get direction => 'Direction';
  @override
  String get directionAuto => 'From content';
  @override
  String get directionLtr => 'Left to right';
  @override
  String get directionRtl => 'Right to left';

  @override
  String get fieldsSection => 'Fields';
  @override
  String get fieldsHelp =>
      'Values the mini app sends when it prints. The sample is used in the '
      'preview. For a list used with {{#each}}, write the sample as JSON.';
  @override
  String get fieldKey => 'Key';
  @override
  String get fieldLabel => 'Label';
  @override
  String get fieldSample => 'Sample';
  @override
  String get addField => 'Add field';
  @override
  String get addUsedFields => 'Add fields used in the template';
  @override
  String get removeField => 'Remove field';
  @override
  String get noFields => 'No fields yet.';

  @override
  String get templateSection => 'Template';
  @override
  String get templateHelp =>
      'HTML for one page. {{field}} prints a value the mini app sends; '
      '{{@name}} prints a variable you manage, such as {{@logo}}.';
  @override
  String get html => 'HTML';
  @override
  String get css => 'CSS';
  @override
  String get insertField => 'Insert field';
  @override
  String get insertVariable => 'Insert variable';
  @override
  String get insertBlock => 'Insert block';
  @override
  String get addImage => 'Add image';
  @override
  String get blockCheckbox => 'Checkbox';
  @override
  String get blockIf => 'Show if present';
  @override
  String get blockEach => 'Repeat for each item';
  @override
  String get blockPageBreak => 'Page break';
  @override
  String get blockSignature => 'Signature line';

  @override
  String get issuesSection => 'Checks';
  @override
  String get noIssues => 'No problems found.';
  @override
  String missingSample(String field) => '"$field" has no sample value.';
  @override
  String unknownVariable(String key) =>
      '@$key is not defined. Add it in variables.';
  @override
  String undeclaredField(String field) =>
      '"$field" is used but not listed in fields.';

  @override
  String get previewSection => 'Preview';
  @override
  String get previewHelp => 'Filled with the sample values.';
  @override
  String get previewFailed => 'The preview could not be made.';
  @override
  String get refreshPreview => 'Refresh preview';
}

class FormEditorStringsAr extends FormEditorStrings {
  const FormEditorStringsAr();

  @override
  String get pageSection => 'الصفحة';
  @override
  String get paperSize => 'الورق';
  @override
  String get orientation => 'الاتجاه';
  @override
  String get portrait => 'عمودي';
  @override
  String get landscape => 'أفقي';
  @override
  String get marginMm => 'الهامش (مم)';
  @override
  String get direction => 'اتجاه الكتابة';
  @override
  String get directionAuto => 'حسب المحتوى';
  @override
  String get directionLtr => 'من اليسار إلى اليمين';
  @override
  String get directionRtl => 'من اليمين إلى اليسار';

  @override
  String get fieldsSection => 'الحقول';
  @override
  String get fieldsHelp =>
      'القيم التي يرسلها التطبيق المصغّر عند الطباعة. تُستخدم القيمة '
      'التجريبية في المعاينة. للقوائم المستخدمة مع {{#each}} اكتبها بصيغة JSON.';
  @override
  String get fieldKey => 'المفتاح';
  @override
  String get fieldLabel => 'الاسم';
  @override
  String get fieldSample => 'قيمة تجريبية';
  @override
  String get addField => 'إضافة حقل';
  @override
  String get addUsedFields => 'إضافة الحقول المستخدمة في القالب';
  @override
  String get removeField => 'حذف الحقل';
  @override
  String get noFields => 'لا توجد حقول بعد.';

  @override
  String get templateSection => 'القالب';
  @override
  String get templateHelp =>
      'HTML لصفحة واحدة. {{field}} يطبع قيمة يرسلها التطبيق المصغّر، '
      'و{{@name}} يطبع متغيّرًا تديره أنت مثل {{@logo}}.';
  @override
  String get html => 'HTML';
  @override
  String get css => 'CSS';
  @override
  String get insertField => 'إدراج حقل';
  @override
  String get insertVariable => 'إدراج متغيّر';
  @override
  String get insertBlock => 'إدراج كتلة';
  @override
  String get addImage => 'إضافة صورة';
  @override
  String get blockCheckbox => 'مربع اختيار';
  @override
  String get blockIf => 'إظهار عند وجود قيمة';
  @override
  String get blockEach => 'تكرار لكل عنصر';
  @override
  String get blockPageBreak => 'فاصل صفحة';
  @override
  String get blockSignature => 'سطر توقيع';

  @override
  String get issuesSection => 'الفحص';
  @override
  String get noIssues => 'لا توجد مشكلات.';
  @override
  String missingSample(String field) => 'الحقل "$field" بلا قيمة تجريبية.';
  @override
  String unknownVariable(String key) =>
      'المتغيّر @$key غير معرّف. أضفه في المتغيّرات.';
  @override
  String undeclaredField(String field) =>
      'الحقل "$field" مستخدم لكنه غير مدرج في الحقول.';

  @override
  String get previewSection => 'المعاينة';
  @override
  String get previewHelp => 'مملوءة بالقيم التجريبية.';
  @override
  String get previewFailed => 'تعذّر إنشاء المعاينة.';
  @override
  String get refreshPreview => 'تحديث المعاينة';
}
