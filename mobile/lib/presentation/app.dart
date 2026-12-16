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
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _busy = true; _error = null; });
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
    } on AuthException catch (error) {
      final message = error.message.toLowerCase();
      setState(() {
        _error = message.contains('email not confirmed') ||
                message.contains('email_not_confirmed')
            ? 'الحساب غير مفعّل. أكّد البريد الإلكتروني أو فعّل المستخدم من Supabase.'
            : 'بيانات الدخول غير صحيحة، أو لا يوجد حساب بهذا البريد في Supabase.';
      });
    } catch (_) {
      setState(() => _error = 'تعذّر الاتصال. تحقق من الإنترنت ثم أعد المحاولة.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
                            Text('RASEED | رصيد', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 6),
                            Text('دفتر الزبائن والمخزون', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.blueGrey)),
                            const SizedBox(height: 8),
                            Text(
                              'يجب إنشاء حسابك أولًا من Supabase ← Authentication ← Users',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.blueGrey),
                            ),
                            const SizedBox(height: 24),
                            TextFormField(
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              textDirection: TextDirection.ltr,
                              decoration: const InputDecoration(labelText: 'البريد الإلكتروني', prefixIcon: Icon(Icons.mail_outline_rounded)),
                              validator: (value) => value == null || !value.contains('@') ? 'أدخل البريد الإلكتروني الكامل' : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _password,
                              obscureText: true,
                              decoration: const InputDecoration(labelText: 'كلمة المرور', prefixIcon: Icon(Icons.lock_outline_rounded)),
                              validator: (value) => value == null || value.isEmpty ? 'أدخل كلمة المرور' : null,
                              onFieldSubmitted: (_) => _signIn(),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                            ],
                            const SizedBox(height: 20),
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: FilledButton.icon(
                                onPressed: _busy ? null : _signIn,
                                icon: _busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.login_rounded),
                                label: const Text('دخول إلى الدفتر'),
                              ),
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
