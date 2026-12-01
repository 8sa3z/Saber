import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/errors.dart';
import '../../core/providers.dart';
import '../../data/repositories.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await supa.auth.signInWithPassword(email: _email.text.trim().toLowerCase(), password: _password.text);
      final active = await supa.rpc('is_staff') as bool? ?? false;
      if (!active) {
        await supa.auth.signOut();
        throw Exception('inactive');
      }
      await AdminRepo.logEvent('login');
    } catch (e) {
      setState(
        () => _error = e.toString().contains('inactive')
            ? 'هذا الحساب غير مفعّل أو موقوف، راجع الطبيب'
            : friendlyError(e),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Form(
                    key: _form,
                    child: AutofillGroup(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(child: Image.asset('assets/images/logo.png', width: 132, height: 132)),
                          const SizedBox(height: 16),
                          Text(AppConfig.clinicName, textAlign: TextAlign.center, style: t.textTheme.titleLarge),
                          const SizedBox(height: 4),
                          Text(
                            'نظام الإدارة الداخلي — للكادر فقط',
                            textAlign: TextAlign.center,
                            style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 28),
                          TextFormField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            textDirection: TextDirection.ltr,
                            autofillHints: const [AutofillHints.email],
                            decoration: const InputDecoration(
                              labelText: 'البريد الإلكتروني',
                              prefixIcon: Icon(Icons.alternate_email),
                            ),
                            validator: (v) => (v ?? '').contains('@') ? null : 'أدخل بريداً صحيحاً',
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _password,
                            obscureText: _obscure,
                            textDirection: TextDirection.ltr,
                            autofillHints: const [AutofillHints.password],
                            onFieldSubmitted: (_) => _submit(),
                            decoration: InputDecoration(
                              labelText: 'كلمة السر',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                tooltip: _obscure ? 'إظهار' : 'إخفاء',
                                icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                                onPressed: () => setState(() => _obscure = !_obscure),
                              ),
                            ),
                            validator: (v) => (v ?? '').isEmpty ? 'أدخل كلمة السر' : null,
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: t.colorScheme.error.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(_error!, style: TextStyle(color: t.colorScheme.error)),
                            ),
                          ],
                          const SizedBox(height: 22),
                          FilledButton(
                            onPressed: _busy ? null : _submit,
                            child: _busy
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(strokeWidth: 2.5),
                                  )
                                : const Text('تسجيل الدخول'),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'لا يوجد تسجيل حساب من التطبيق. الحسابات يضيفها الطبيب فقط.',
                            textAlign: TextAlign.center,
                            style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.outline),
                          ),
                          TextButton(
                            onPressed: () => launchUrl(Uri.parse(AppConfig.privacyPolicyUrl)),
                            child: const Text('سياسة الخصوصية'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
