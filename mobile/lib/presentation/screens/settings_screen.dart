import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../application/app_controller.dart';
import '../ui_error_message.dart';

final class SettingsScreen extends StatefulWidget {
  const SettingsScreen({required this.controller, super.key});
  final AppController controller;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

final class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _storeName;
  late int _color;
  bool _saving = false;
  bool _signingOut = false;
  String? _background;

  static const _colors = [
    0xff0b1220,
    0xffe7ac38,
    0xff137c6e,
    0xff3156a4,
    0xff814aa1,
    0xffb4642a,
    0xff2e6c43,
    0xff253348,
  ];

  String get _syncDescription {
    if (widget.controller.sync.lastError != null) {
      return 'تعذر إكمال المزامنة. بياناتك المحلية محفوظة؛ تحقق من الاتصال ثم أعد المحاولة.';
    }
    if (widget.controller.sync.isSyncing) return 'جارٍ مزامنة البيانات.';
    if (widget.controller.pending > 0) {
      return '${widget.controller.pending} تغيير محفوظ على هذا الجهاز بانتظار الإرسال.';
    }
    return widget.controller.sync.isSynchronized
        ? 'تمت مزامنة البيانات مع الحساب.'
        : 'لم تكتمل المزامنة بعد.';
  }

  @override
  void initState() {
    super.initState();
    final settings = widget.controller.settings;
    _storeName = TextEditingController(text: settings['store_name'] as String? ?? 'دكانة أبو فتحي');
    _background = settings['background_url'] as String?;
    _color = widget.controller.brandColorValue;
  }

  @override
  void dispose() { _storeName.dispose(); super.dispose(); }

  Future<void> _chooseBackground() async {
    final image = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1800, imageQuality: 82);
    if (image == null || !mounted) return;
    setState(() => _saving = true);
    try {
      _background = await widget.controller.uploadImage('${widget.controller.owner}-background', image.path);
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر رفع الصورة. تحقق من الاتصال والصورة ثم حاول مرة أخرى.')));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.controller.useCases.saveSettings(
        owner: widget.controller.owner,
        storeName: _storeName.text,
        backgroundUrl: _background,
        brandColor: _color,
      );
      await widget.controller.reload();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ إعدادات المحل.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(uiErrorMessage(error))));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _updates() async {
    final uri = Uri.parse('https://github.com/fathifuad115-star/DDF/releases/latest');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر فتح صفحة الإصدارات.')));
    }
  }

  Future<void> _signOut() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تسجيل الخروج. تحقق من الاتصال ثم أعد المحاولة.')),
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  Future<void> _acknowledgeConflict(Map<String, dynamic> conflict) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.controller.acknowledgeSyncConflict(conflict);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تمت مراجعة التنبيه وحُفظ في سجل التعارضات.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر حفظ مراجعة التنبيه. حاول مرة أخرى.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _conflictDetails(Map<String, dynamic> conflict) {
    final rawPayload = conflict['operation_payload'];
    if (rawPayload is! Map) return 'تفاصيل العملية محفوظة محليًا.';
    final payload = Map<String, dynamic>.from(rawPayload);
    final customerId = payload['p_customer_id'];
    final customer = widget.controller.customers.where(
      (item) => item['id'] == customerId,
    );
    final customerName = customer.isEmpty ? null : customer.first['name'];
    final rawItems = payload['p_items'];
    final itemDetails = rawItems is List
        ? rawItems.map((value) {
            if (value is! Map) return '';
            final item = Map<String, dynamic>.from(value);
            final product = widget.controller.products.where(
              (row) => row['id'] == item['product_id'],
            );
            final name = product.isEmpty ? 'صنف محفوظ' : product.first['name'];
            return '$name × ${item['quantity']}';
          }).where((value) => value.isNotEmpty).join('، ')
        : '';
    return [
      if (customerName is String && customerName.isNotEmpty) customerName,
      if (itemDetails.isNotEmpty) itemDetails,
      if (customerName == null && itemDetails.isEmpty)
        'تفاصيل العملية محفوظة محليًا.',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(18, 18, 18, 110), children: [
        Text('الإعدادات', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 14),
        for (final conflict in widget.controller.syncConflicts)
          Card(
            color: conflict['status'] == 'unresolved'
                ? Theme.of(context).colorScheme.errorContainer
                : null,
            child: ListTile(
              leading: Icon(conflict['status'] == 'unresolved'
                  ? Icons.warning_amber_rounded
                  : Icons.history_rounded),
              title: Text(conflict['status'] == 'unresolved'
                  ? 'عملية لم تُسجّل على الحساب'
                  : 'تنبيه مزامنة تمت مراجعته'),
              subtitle: Text(
                '${conflict['message'] ?? 'تعذر اعتماد العملية.'} '
                '${_conflictDetails(conflict)} '
                '${conflict['status'] == 'unresolved' ? 'راجع السجل ثم أعد تسجيلها عند الحاجة.' : 'بيانات العملية محفوظة في سجل التعارضات المحلي.'}',
              ),
              trailing: conflict['status'] == 'unresolved'
                  ? TextButton(
                      onPressed: _saving
                          ? null
                          : () => _acknowledgeConflict(conflict),
                      child: const Text('تمت المراجعة'),
                    )
                  : const Icon(Icons.check_circle_outline_rounded),
            ),
          ),
        Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('المحل والدفتر', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(controller: _storeName, decoration: const InputDecoration(labelText: 'اسم المحل')),
          const SizedBox(height: 10),
          const Text('السيولة ورأس المال يُحسبان من السدادات والتحويلات والمشتريات والمصاريف المسجلة. لا يوجد رصيد افتتاحي يُضاف تلقائيًا.'),
        ]))),
        Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('شكل التطبيق', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 10, children: [for (final color in _colors) InkWell(onTap: () => setState(() => _color = color), borderRadius: BorderRadius.circular(24), child: CircleAvatar(radius: 22, backgroundColor: Color(color), child: _color == color ? const Icon(Icons.check_rounded, color: Colors.white) : null))]),
          const SizedBox(height: 16),
          Container(height: 116, decoration: BoxDecoration(color: Color(_color), borderRadius: BorderRadius.circular(18), image: _background == null || _background!.isEmpty ? null : DecorationImage(image: NetworkImage(_background!), fit: BoxFit.cover, colorFilter: const ColorFilter.mode(Color(0x88000000), BlendMode.darken))), child: Center(child: Text(_storeName.text.isEmpty ? 'معاينة واجهة المحل' : _storeName.text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)))),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: _saving ? null : _chooseBackground, icon: const Icon(Icons.wallpaper_outlined), label: Text(_background == null ? 'اختيار صورة خلفية' : 'تغيير صورة الخلفية')),
        ]))),
        Card(child: ListTile(
          isThreeLine: true,
          leading: CircleAvatar(
            child: Icon(widget.controller.sync.lastError == null
                ? Icons.cloud_done_outlined
                : Icons.cloud_off_rounded),
          ),
          title: const Text('الحساب والمزامنة'),
          subtitle: Text(
            '${Supabase.instance.client.auth.currentUser?.email ?? ''}\n$_syncDescription',
          ),
          trailing: IconButton(
            onPressed: widget.controller.synchronize,
            icon: const Icon(Icons.sync_rounded),
            tooltip: 'مزامنة الآن',
          ),
        )),
        Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.system_update_alt_rounded)), title: const Text('تحديث التطبيق'), subtitle: const Text('فتح صفحة الإصدارات الجديدة.'), trailing: IconButton(onPressed: _updates, icon: const Icon(Icons.open_in_new_rounded), tooltip: 'فحص التحديثات'))),
        if (widget.controller.pending > 0) Card(child: ListTile(leading: const Icon(Icons.cloud_upload_outlined), title: Text('${widget.controller.pending} تغيير بانتظار المزامنة'), subtitle: const Text('بياناتك محفوظة محليًا على هذا الجهاز.'))),
        const SizedBox(height: 8),
        SizedBox(height: 52, child: FilledButton.icon(onPressed: _saving ? null : _save, icon: _saving ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined), label: const Text('حفظ الإعدادات'))),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _signingOut ? null : _signOut,
          icon: _signingOut
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.logout_rounded),
          label: Text(_signingOut ? 'جارٍ تسجيل الخروج…' : 'تسجيل الخروج'),
        ),
      ]);
}
