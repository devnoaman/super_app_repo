import 'super_app_manager_strings.dart';

class SuperAppManagerStringsAr extends SuperAppManagerStrings {
  const SuperAppManagerStringsAr();

  @override
  String get cancel => 'إلغاء';
  @override
  String get ok => 'موافق';
  @override
  String get back => 'العودة';
  @override
  String get close => 'اغلاق';
  @override
  String get retry => 'إعادة المحاولة';
  @override
  String get retrying => 'جارٍ المحاولة...';
  @override
  String get sendReport => 'إرسال بلاغ';
  @override
  String get reportSentTitle => 'تم إرسال البلاغ';
  @override
  String get reportSentMessage => 'شكراً. سنراجع البلاغ.';
  @override
  String get reportFailed => 'تعذّر إرسال البلاغ. حاول مرة أخرى.';

  @override
  String get reload => 'إعادة التحميل';
  @override
  String get aboutApp => 'حول التطبيق';
  @override
  String get aboutSection => 'حول';
  @override
  String get requiredPermissions => 'الأذونات المطلوبة';
  @override
  String get thisAppCan => 'يمكن لهذا التطبيق';
  @override
  String permissionLabel(String permission) => switch (permission) {
    'camera' => 'الكاميرا',
    'scan' => 'الماسح',
    'location' => 'الموقع',
    'fileSave' => 'حفظ الملفات',
    'share' => 'المشاركة',
    'uri' => 'الروابط',
    'drafts' => 'المسودات',
    'outbox' => 'صندوق الإرسال',
    'auth' => 'تسجيل الدخول',
    'alarm' => 'التذكيرات',
    'microphone' => 'الميكروفون',
    'forms' => 'طباعة النماذج',
    'payment' => 'المدفوعات',
    _ => permission,
  };
  @override
  String permissionDetail(String permission) => switch (permission) {
    'camera' => 'التقاط الصور',
    'scan' => 'قراءة رموز QR',
    'location' => 'استخدام موقعك',
    'fileSave' => 'حفظ الملفات التي تنزّلها',
    'share' => 'إرسال المحتوى إلى تطبيقات أخرى',
    'uri' => 'فتح مواقع وتطبيقات أخرى',
    'drafts' => 'حفظ العمل غير المكتمل',
    'outbox' => 'الإرسال لاحقاً عند غياب الشبكة',
    'auth' => 'استخدام حسابك في التطبيق الرئيسي',
    'alarm' => 'جدولة التنبيهات',
    'microphone' => 'استخدام الميكروفون للمكالمات',
    'forms' => 'تعبئة النماذج وطباعتها',
    'payment' => 'طلب الدفع منك',
    _ => '',
  };
  @override
  String get gotIt => 'حسناً';
  @override
  String get version => 'الإصدار';
  @override
  String get worksOffline => 'يعمل دون اتصال';
  @override
  String get offlinePackMissing =>
      'هذا التطبيق غير محفوظ على هذا الجهاز بعد. افتحه مرة واحدة أثناء الاتصال.';
  @override
  String get minRequiredVersion => 'الحد الأدنى المطلوب';
  @override
  String get verifying => 'جارٍ التحقق...';
  @override
  String loadError(String error) => 'خطأ: $error';
  @override
  String get addToHomeScreen => 'إضافة إلى الشاشة الرئيسية';
  @override
  String get addToHomeScreenIosHint =>
      'تمت الإضافة. اضغط مطولاً على أيقونة التطبيق في الشاشة الرئيسية لفتحه.';
  @override
  String get addToHomeScreenPinned => 'تمت الإضافة إلى الشاشة الرئيسية';
  @override
  String get addToHomeScreenUnsupported =>
      'هذا الجهاز لا يدعم تثبيت اختصارات الشاشة الرئيسية.';

  @override
  String externalLinkTitle(String appName) => 'مغادرة $appName';
  @override
  String get externalLinkMessage =>
      'هذا الرابط سيأخذك خارج التطبيق المصغّر. هل تريد فتحه في المتصفح؟';
  @override
  String get proceed => 'متابعة';
  @override
  String get open => 'فتح';
  @override
  String couldNotOpenLink(String target) => 'تعذّر فتح $target';

  @override
  String authConsentTitle(String appName) => 'تسجيل الدخول إلى $appName';
  @override
  String get authConsentMessage =>
      'يستخدم حسابك في التطبيق الرئيسي. يمكنك تغيير ذلك من شاشة معلومات التطبيق.';
  @override
  String get dontAllow => 'عدم السماح';
  @override
  String get authScopeIdentity => 'معرّف حسابك';
  @override
  String authScopeLabel(String scope) => switch (scope) {
    'profile' => 'اسمك وصورتك',
    'email' => 'بريدك الإلكتروني',
    'phone' => 'رقم هاتفك',
    _ => scope,
  };
  @override
  String get allow => 'سماح';
  @override
  String permissionConsentTitle(String appName) => 'السماح لـ $appName؟';
  @override
  String get permissionConsentMessage =>
      'يمكنك تغيير هذا من شاشة معلومات التطبيق.';

  @override
  String get failedNetworkTitle => 'تعذّر الاتصال بالشبكة';
  @override
  String get failedTimeoutTitle => 'انتهت مهلة الاتصال';
  @override
  String get failedServerTitle => 'خطأ في الخادم';
  @override
  String get failedNotFoundTitle => 'التطبيق غير موجود';
  @override
  String get failedUnknownTitle => 'فشل تحميل التطبيق';
  @override
  String get failedNetworkMessage => 'تحقق من الاتصال ثم أعد المحاولة.';
  @override
  String get failedTimeoutMessage => 'استغرق التطبيق وقتاً أطول من المتوقع.';
  @override
  String get failedServerMessage => 'حدثت مشكلة في خادم التطبيق.';
  @override
  String get failedNotFoundMessage => 'هذا التطبيق غير موجود أو نُقل.';
  @override
  String get failedUnknownMessage => 'تعذّر تحميل التطبيق.';
  @override
  String get failedNetworkHint =>
      'تأكد من اتصالك بالإنترنت أو جرب الاتصال بشبكة مختلفة';
  @override
  String get failedTimeoutHint =>
      'قد تكون الشبكة بطيئة، جرب مرة أخرى أو انتظر قليلاً';
  @override
  String get failedServerHint =>
      'المشكلة من طرف الخادم، يرجى إرسال بلاغ للمتابعة';
  @override
  String get failedNotFoundHint =>
      'تواصل مع الدعم الفني للتحقق من صحة رابط التطبيق';
  @override
  String get failedUnknownHint =>
      'جرب إعادة المحاولة أو أرسل بلاغاً إذا استمرت المشكلة';
  @override
  String get errorBadge => 'خطأ';
  @override
  String get diagnosticsTitle => 'تشخيص المشكلة';
  @override
  String get diagnosticWorking => 'يعمل';
  @override
  String get diagnosticFailed => 'فشل';
  @override
  String get errorCode => 'كود الخطأ';
  @override
  String get diagInternet => 'الاتصال بالإنترنت';
  @override
  String get diagServerReachable => 'الوصول إلى الخادم';
  @override
  String get diagNetworkSettings => 'إعدادات الشبكة';
  @override
  String get diagServerResponse => 'استجابة الخادم';
  @override
  String get diagLocalResources => 'الموارد المحلية';
  @override
  String get diagServerStatus => 'حالة الخادم';
  @override
  String get diagDataIntegrity => 'صحة البيانات';
  @override
  String get diagAppAddress => 'عنوان التطبيق';
  @override
  String get diagAccess => 'صلاحية الوصول';
  @override
  String get diagErrorCause => 'سبب الخطأ';

  @override
  String get unauthorizedApiKeyTitle => 'لا يمكن فتح هذا التطبيق';
  @override
  String get unauthorizedVersionTitle => 'يلزم تحديث';
  @override
  String get unauthorizedInsecureTitle => 'الاتصال غير آمن';
  @override
  String get unauthorizedInsecureMessage =>
      'هذا التطبيق لا يستخدم اتصالاً آمناً، لذلك لم يتم فتحه.';
  @override
  String get unauthorizedApiKeyMessage =>
      'مفتاحه غير صالح. اطلب من الناشر إصداراً محدّثاً.';
  @override
  String get unauthorizedVersionMessage => 'هذا الإصدار قديم ولا يعمل هنا.';
  @override
  String get unauthorizedApiKeyBadge => 'خطأ مفتاح';
  @override
  String get unauthorizedVersionBadge => 'محظور';
  @override
  String get errorDetails => 'تفاصيل الخطأ';
  @override
  String get invalidApiKeyMessage =>
      'مفتاح API غير صالح أو منتهي الصلاحية.\nيرجى التواصل مع مزود الخدمة.';
  @override
  String get invalidApiKeyHint => 'تأكد من صلاحية مفتاح الاتصال وأعد المحاولة';
  @override
  String get versionDetails => 'تفاصيل الإصدار';
  @override
  String get currentVersion => 'الإصدار الحالي';
  @override
  String get requiredVersion => 'الإصدار المطلوب';
  @override
  String get updateAppHint => 'يرجى تحديث التطبيق للوصول إلى هذه الخدمة';
  @override
  String versionNeeds(String current, String required) =>
      'إصدار التطبيق $current. المطلوب $required.';

  @override
  String get loadingStepIdentity => 'جارٍ التحقق من الهوية';
  @override
  String get loadingStepResources => 'جارٍ تحميل الموارد';
  @override
  String get loadingStepEnvironment => 'جارٍ تهيئة البيئة';
  @override
  String get loadingStepServer => 'جارٍ الاتصال بالخادم';
  @override
  String get loading => 'جارٍ التحميل';
  @override
  String get loadingBadge => 'تحميل';
  @override
  String get loadingProgress => 'تقدم التحميل';

  @override
  String get saveFile => 'حفظ الملف';
  @override
  String get saveFileSubtitle => 'اختر اسماً ثم احفظه على هذا الجهاز.';
  @override
  String get incomingFile => 'وارد';
  @override
  String get fileName => 'اسم الملف';
  @override
  String get fileNameHint => 'أدخل اسم الملف';
  @override
  String get fileNameTip => 'يمكنك تغيير اسم الملف قبل الحفظ';
  @override
  String get saving => 'جارٍ الحفظ...';
  @override
  String get saved => 'تم الحفظ';
  @override
  String get saveFailed => 'حدث خطأ';

  @override
  String get qrPointCamera => 'وجه الكاميرا الى رمز الاستجابة السريع';
  @override
  String get qrTroubleReading => 'هل تعاني من مشكلة في القراءة؟';
  @override
  String get qrHowToUse => 'كيفية استخدام الماسح';
  @override
  List<String> get qrTips => const [
    'اجعل الرمز بالكامل داخل الإطار.',
    'ثبّت الهاتف على بعد 15–30 سم من الرمز.',
    'شغّل الفلاش في الإضاءة المنخفضة.',
    'تجنب الانعكاسات واللمعان على الرمز.',
  ];
  @override
  String get cameraError => 'خطأ في الكاميرا';
  @override
  String get qrScanner => 'ماسح رمز الاستجابة السريع';
  @override
  String get simulateScan => 'محاكاة المسح';

  @override
  String get selectThisLocation => 'اختر هذا الموقع';
  @override
  String get setLocation => 'تحديد الموقع';
}
