## 0.0.1

* Form templates: HTML body with `{{field}}`, `{{@variable}}`, `{{check}}`,
  `{{#if}}`, `{{#unless}}` and `{{#each}}` placeholders.
* Manager variables (text and inline images) shared by every template.
* `FormDocument`: page size, orientation, direction, and a no-script,
  no-network content policy.
* `FormLibrary`: the JSON format hosts sync for offline printing.
* `FormPdf.supported`: Android, iOS and macOS convert on the device (the
  `printing` plugin only reports `canConvertHtml` on macOS).
* `FormPdf`: HTML to PDF on the device with `package:printing`.
* `FormTemplateEditor`: template editor widget with a live PDF preview
  (English and Arabic).
