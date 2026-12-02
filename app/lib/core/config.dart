/// إعدادات الاتصال تُمرر وقت البناء:
/// flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const privacyPolicyUrl = String.fromEnvironment('PRIVACY_URL', defaultValue: 'https://example.com/privacy');

  /// نسخة الموقع التجريبي (قاعدة بيانات داخل المتصفح)
  static bool get isDemo => supabaseUrl == 'https://demo.clinic.local';

  static bool get isConfigured => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// رابط التطبيق على الويب (لروابط المرضى)
  static const portalBaseUrl = String.fromEnvironment(
    'PORTAL_BASE_URL',
    defaultValue: 'https://8sa3z.github.io/Saber/',
  );

  static const clinicName = 'عيادة الدكتور أحمد عبدالواحد شيخو لتقويم الأسنان';
  static const clinicShortName = 'عيادة د. أحمد شيخو';
}
