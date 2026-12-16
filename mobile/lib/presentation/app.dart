import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../application/app_controller.dart';
import '../application/sync/sync_service.dart';
import '../domain/repositories/ledger_repository.dart';
import '../application/use_cases/ledger_use_cases.dart';
import 'screens/dashboard_screen.dart';
import 'screens/customer_screen.dart';
import 'screens/expense_screen.dart';
import 'screens/inventory_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/transfer_screen.dart';

final class DaftariApp extends StatelessWidget {
  const DaftariApp({required this.repository, required this.sync, super.key});

  final LedgerRepository repository;
  final SyncService sync;

  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
        stream: Supabase.instance.client.auth.onAuthStateChange,
        builder: (context, snapshot) {
          final user = Supabase.instance.client.auth.currentUser;
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'RASEED',
            theme: ThemeData(
              useMaterial3: true,
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xff0b1220),
                brightness: Brightness.light,
              ),
              scaffoldBackgroundColor: const Color(0xfff4f7f6),
              cardTheme: CardThemeData(
                elevation: 0,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                  side: const BorderSide(color: Color(0xffe7eeeb)),
                ),
              ),
              inputDecorationTheme: InputDecorationTheme(
                filled: true,
                fillColor: const Color(0xfff7f9f8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            home: snapshot.hasError
                ? const _AuthStreamErrorScreen()
                : user == null
                    ? const LoginScreen()
                    : UserShell(
                        key: ValueKey(user.id),
                        userId: user.id,
                        email: user.email ?? '',
                        repository: repository,
                        sync: sync,
                      ),
          );
        },
      );
}

final class _AuthStreamErrorScreen extends StatelessWidget {
  const _AuthStreamErrorScreen();

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cloud_off_rounded,
                          size: 42,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'تعذّر التحقق من حالة تسجيل الدخول',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'تحقق من اتصال الإنترنت ثم أعد فتح التطبيق.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

final class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

final class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _busy = false;
  bool _creatingAccount = false;
  String? _error;
  String? _notice;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  void _toggleAccountMode() {
    if (_busy) return;
    setState(() {
      _creatingAccount = !_creatingAccount;
      _error = null;
      _notice = null;
    });
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      if (_creatingAccount) {
        final result = await Supabase.instance.client.auth.signUp(
          email: _email.text.trim(),
          password: _password.text,
        );
        if (mounted && result.session == null) {
          setState(() {
            _notice = 'أرسلنا رابط تفعيل إلى بريدك الإلكتروني. افتحه ثم سجّل الدخول.';
          });
        }
      } else {
        await Supabase.instance.client.auth.signInWithPassword(
          email: _email.text.trim(),
          password: _password.text,
        );
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = _friendlyAuthError(error));
    } catch (_) {
      if (mounted) {
        setState(() => _error = _creatingAccount
            ? 'تعذر إنشاء الحساب الآن. تحقق من الاتصال وحاول مجددًا.'
            : 'تعذر الاتصال بالخدمة. تحقق من الإنترنت وحاول مجددًا.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyAuthError(AuthException error) {
    final message = error.message.toLowerCase();
    if (message.contains('email not confirmed') ||
        message.contains('email_not_confirmed')) {
      return 'تحقق من بريدك واضغط رابط التفعيل قبل تسجيل الدخول.';
    }
    if (_creatingAccount &&
        (message.contains('already registered') ||
            message.contains('user already exists'))) {
      return 'هذا البريد مسجّل بالفعل. بدّل إلى تسجيل الدخول.';
    }
    if (_creatingAccount &&
        (message.contains('signup_disabled') ||
            message.contains('signups not allowed') ||
            message.contains('signups are disabled'))) {
      return 'إنشاء الحسابات غير متاح حاليًا. اطلب من المسؤول تفعيله.';
    }
    if (_creatingAccount &&
        (message.contains('password') &&
            (message.contains('weak') ||
                message.contains('short') ||
                message.contains('characters')))) {
      return 'كلمة المرور قصيرة أو لا تحقق شروط الأمان. اختر كلمة مرور أقوى.';
    }
    if (message.contains('rate limit') || message.contains('too many requests')) {
      return 'محاولات كثيرة خلال وقت قصير. انتظر قليلًا ثم حاول مجددًا.';
    }
    if (_creatingAccount) {
      return 'تعذر إنشاء الحساب بهذه البيانات. تحقق من البريد وحاول مجددًا.';
    }
    return 'البريد الإلكتروني أو كلمة المرور غير صحيحة.';
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(24),
                              child: Image.asset(
                                'assets/brand/raseed-logo.png',
                                width: 88,
                                height: 88,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'RASEED | رصيد',
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _creatingAccount
                                  ? 'أنشئ حسابك لمتابعة دفتر المحل'
                                  : 'سجّل الدخول إلى دفتر المحل',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(color: Colors.blueGrey),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 24),
                            TextFormField(
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              textDirection: TextDirection.ltr,
                              autofillHints: const [AutofillHints.email],
                              decoration: const InputDecoration(
                                labelText: 'البريد الإلكتروني',
                                prefixIcon: Icon(Icons.mail_outline_rounded),
                              ),
                              validator: (value) => value == null ||
                                      !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                          .hasMatch(value.trim())
                                  ? 'أدخل بريدًا إلكترونيًا صحيحًا'
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _password,
                              obscureText: true,
                              autofillHints: _creatingAccount
                                  ? const [AutofillHints.newPassword]
                                  : const [AutofillHints.password],
                              decoration: const InputDecoration(
                                labelText: 'كلمة المرور',
                                prefixIcon: Icon(Icons.lock_outline_rounded),
                              ),
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'أدخل كلمة المرور';
                                }
                                if (_creatingAccount && value.length < 6) {
                                  return 'استخدم 6 أحرف أو أكثر';
                                }
                                return null;
                              },
                              onFieldSubmitted: (_) => _creatingAccount
                                  ? FocusScope.of(context).nextFocus()
                                  : _submit(),
                            ),
                            if (_creatingAccount) ...[
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _confirmPassword,
                                obscureText: true,
                                decoration: const InputDecoration(
                                  labelText: 'تأكيد كلمة المرور',
                                  prefixIcon: Icon(Icons.lock_reset_rounded),
                                ),
                                validator: (value) => value != _password.text
                                    ? 'كلمتا المرور غير متطابقتين'
                                    : null,
                                onFieldSubmitted: (_) => _submit(),
                              ),
                            ],
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ],
                            if (_notice != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                _notice!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: FilledButton.icon(
                                onPressed: _busy ? null : _submit,
                                icon: _busy
                                    ? const SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Icon(_creatingAccount
                                        ? Icons.person_add_alt_1_rounded
                                        : Icons.login_rounded),
                                label: Text(_busy
                                    ? 'جارٍ المعالجة…'
                                    : _creatingAccount
                                        ? 'إنشاء الحساب'
                                        : 'تسجيل الدخول'),
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: _busy ? null : _toggleAccountMode,
                              child: Text(_creatingAccount
                                  ? 'لديك حساب؟ سجّل الدخول'
                                  : 'ليس لديك حساب؟ أنشئ حسابًا'),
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

final class UserShell extends StatefulWidget {
  const UserShell({required this.userId, required this.email, required this.repository, required this.sync, super.key});

  final String userId;
  final String email;
  final LedgerRepository repository;
  final SyncService sync;

  @override
  State<UserShell> createState() => _UserShellState();
}

final class _UserShellState extends State<UserShell> {
  late final AppController _controller;
  late final Timer _timer;
  int _index = 0;
  bool _startupFailed = false;

  @override
  void initState() {
    super.initState();
    _controller = AppController(
      owner: widget.userId,
      repository: widget.repository,
      useCases: LedgerUseCases(widget.repository),
      sync: widget.sync,
    );
    unawaited(_initialize());
    _timer = widget.sync.startPeriodic(widget.userId);
  }

  Future<void> _initialize() async {
    try {
      await _controller.initialize();
    } catch (_) {
      if (mounted) setState(() => _startupFailed = true);
    }
  }

  Future<void> _retryInitialization() async {
    setState(() => _startupFailed = false);
    await _initialize();
  }

  @override
  void dispose() {
    _timer.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final pages = [
              DashboardScreen(controller: _controller),
              CustomerScreen(controller: _controller),
              InventoryScreen(controller: _controller),
              ExpenseScreen(controller: _controller),
              TransferScreen(controller: _controller),
              SettingsScreen(controller: _controller),
            ];
            return Theme(
              data: Theme.of(context).copyWith(
                colorScheme: ColorScheme.fromSeed(
                  seedColor: Color(_controller.brandColorValue),
                  brightness: Brightness.light,
                ),
              ),
              child: Scaffold(
                body: SafeArea(
                  bottom: false,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 720;
                      final content = _startupFailed
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.cloud_off_outlined, size: 40),
                                    const SizedBox(height: 12),
                                    const Text(
                                      'تعذر تحميل بيانات الدفتر. تحقق من الاتصال ثم أعد المحاولة.',
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 12),
                                    FilledButton.icon(
                                      onPressed: _retryInitialization,
                                      icon: const Icon(Icons.refresh_rounded),
                                      label: const Text('إعادة المحاولة'),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : _controller.loading
                          ? const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircularProgressIndicator(),
                                  SizedBox(height: 14),
                                  Text('جارٍ تحميل بيانات الدفتر…'),
                                ],
                              ),
                            )
                          : IndexedStack(index: _index, children: pages);
                      if (!wide) return content;
                      return Row(
                        children: [
                          NavigationRail(
                            selectedIndex: _index,
                            onDestinationSelected: (value) =>
                                setState(() => _index = value),
                            labelType: NavigationRailLabelType.all,
                            destinations: const [
                              NavigationRailDestination(
                                icon: Icon(Icons.grid_view_rounded),
                                label: Text('الرئيسية'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.people_alt_outlined),
                                label: Text('الزبائن'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.inventory_2_outlined),
                                label: Text('الأصناف'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.receipt_long_outlined),
                                label: Text('المصاريف'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.swap_horiz_rounded),
                                label: Text('التحويلات'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.tune_rounded),
                                label: Text('الإعدادات'),
                              ),
                            ],
                          ),
                          const VerticalDivider(width: 1),
                          Expanded(child: content),
                        ],
                      );
                    },
                  ),
                ),
                bottomNavigationBar: MediaQuery.sizeOf(context).width >= 720
                    ? null
                    : NavigationBar(
                        selectedIndex: _index,
                        onDestinationSelected: (value) =>
                            setState(() => _index = value),
                        destinations: const [
                          NavigationDestination(
                            icon: Icon(Icons.grid_view_rounded),
                            label: 'الرئيسية',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.people_alt_outlined),
                            label: 'الزبائن',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.inventory_2_outlined),
                            label: 'الأصناف',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.receipt_long_outlined),
                            label: 'المصاريف',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.swap_horiz_rounded),
                            label: 'التحويلات',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.tune_rounded),
                            label: 'الإعدادات',
                          ),
                        ],
                      ),
              ),
            );
          },
        ),
      );
}
