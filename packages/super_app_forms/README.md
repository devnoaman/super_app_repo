# super_app_forms

Printable forms for super apps. A manager designs a form once as HTML with
placeholders, a mini app asks the shell to print it with its own data, and
the host turns it into a PDF **on the device**, online or offline.

```
Admin app ── FormTemplateEditor ──► your backend ──► host: SuperAppForms.sync()
                                                       │ (stored for offline)
mini app ── shell.printForm('leave-request', data) ───►│ fill → HTML → PDF → preview / print / share
```

| Library | For | Needs |
|---|---|---|
| `package:super_app_forms/super_app_forms.dart` | Models, template engine, document builder, rules | plain Dart |
| `package:super_app_forms/pdf.dart` | `FormPdf` (HTML → PDF with the platform's engine) | `printing` |
| `package:super_app_forms/editor.dart` | `FormTemplateEditor` widget for admin apps | Flutter, `printing` |

The shell side (`Capabilities.printForm`, `SuperAppForms`, `PrintFormHandler`)
lives in `super_app_common`, `super_app_manager` and `super_app_bridge`. See
the repository [ReadMe](../../ReadMe.md#-printable-forms).

## Writing a template

A template is the HTML **body** of one page plus optional CSS. The page size,
orientation, margin and direction are template settings, not CSS.

| Write | Prints |
|---|---|
| `{{employee_name}}` | A value the mini app passed, HTML-escaped. Dots reach into maps: `{{employee.name}}`. Line breaks print as `<br>`. |
| `{{@company_name}}` | A **variable** the manager set (text). |
| `{{@logo}}` | An image variable prints as `<img>`. Inside a tag it prints only the data URL: `<img src="{{@logo}}" style="height:60px">`. |
| `{{check leave_type "annual"}}` | ☑ when `leave_type` is `annual`, else ☐. `{{check approved}}` checks a truthy value. |
| `{{#if reason}}…{{else}}…{{/if}}` | A part shown when the value is present (not null, `""`, `false`, `0` or `[]`). `{{#unless x}}` is the opposite. |
| `{{#if status == "approved"}}` | Compares with a quoted value (`==`, `!=`). |
| `{{#each items}}…{{else}}…{{/each}}` | Repeats for each list item. Inside: `{{name}}` reads the item, then the outer data; `{{this}}` is the item; `{{$index}}` counts from 1; `{{$count}}` is the length. |
| `{{! note }}` | A comment. Prints nothing. |

Helper classes every document has: `sa-page-break` (start a new page after
this element), `sa-avoid-break` (keep this element on one page), and
`sa-var` on images printed by `{{@image}}`.

A missing value prints nothing. `FormRenderResult.missing` and
`PrintFormResult.missing` list them, and the editor warns about them.

### Variables

Variables are named values a manager keeps **outside** templates, so one
change (a new logo, a renamed company) reaches every form. Each has a `key`,
a `label`, a `kind` (`text` or `image`) and a `value`. An image value is a
`data:image/png|jpeg|gif|webp|svg+xml;base64,…` URL of at most 1 MB, so it
prints offline. A different logo for one form is just another variable:
add `logo_hr`, then write `{{@logo_hr}}` in that form.

### What a template cannot do

Every document carries a Content-Security-Policy that allows no scripts and no
network (`FormDocument.contentSecurityPolicy`): images and fonts must be
inline. This keeps forms printable offline and means a template cannot send
the personal data filled into it anywhere. `FormTemplateRules.problems`
refuses `<script>`, `on…=` handlers and `javascript:` up front, plus template
syntax errors, so a backend can reject them on save with a clear reason.

## The library format (backend contract)

A host downloads one JSON document for the mini apps it runs. Serve it from
any endpoint; the host's `SuperAppForms.fetcher` decides how to call it.

```http
GET /forms/library?miniAppIds=finance,hr&revision=3f9a…
```

```json
{
  "revision": "6b1c…",
  "templates": [
    {
      "id": "0b7…",
      "miniAppId": "hr",
      "key": "leave-request",
      "name": "Leave request",
      "html": "<h1>{{@company_name}}</h1>…",
      "css": "h1{font-size:16pt}",
      "page": { "size": "a4", "orientation": "portrait", "marginMm": 12 },
      "direction": "auto",
      "fields": [ { "key": "employee_name", "label": "Employee", "sample": "Taha" } ],
      "version": 3,
      "enabled": true,
      "updatedAt": "2026-11-14T08:00:00Z"
    }
  ],
  "variables": [
    { "key": "logo", "label": "Logo", "kind": "image", "value": "data:image/png;base64,…" },
    { "key": "company_name", "label": "Company", "kind": "text", "value": "Transforat" }
  ]
}
```

- Return only **enabled** templates of the requested `miniAppIds`, and every
  variable.
- `revision` must change whenever anything in that response changes (a hash
  of template ids + versions and variable keys + update times works). When
  the request's `revision` still matches, answer `304 Not Modified`, and the
  fetcher returns `FormLibraryFetch.unchanged()`.
- `size`: `a4`, `a5`, `letter`, `legal`. `orientation`: `portrait`,
  `landscape`. `direction`: `auto`, `ltr`, `rtl`. `marginMm`: 0–50.

## Using the editor

```dart
import 'package:super_app_forms/editor.dart';

FormTemplateEditor(
  key: ValueKey(template.id),        // a new key loads another template
  template: template,
  variables: variables,              // for the insert menu and the preview
  onChanged: (next) => setState(() => draft = next),
  onAddImage: () async {
    // pick an image, save it as an image variable in your backend,
    // return the FormVariable; the editor inserts {{@key}} at the cursor.
  },
  previewLanguage: 'ar',
)
```

The editor shows page settings, the field list (with sample values for the
preview), the HTML and CSS with insert menus for fields, variables and
blocks, live checks, and a PDF preview made by the same engine phones use.
Your app keeps its own page chrome, name and key fields, and save button.
English and Arabic strings are built in; pass `strings:` to change them.

On macOS the admin app needs the `com.apple.security.print` entitlement to
print from the preview.

## Rendering without the shell

```dart
final document = FormDocument.build(template, data: data, variables: vars);
final pdf = await FormPdf.render(template, data: data, variables: vars);
```

`FormPdf.convert` can be replaced, for tests or to render elsewhere.
