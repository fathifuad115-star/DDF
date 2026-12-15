import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../application/app_controller.dart';
import '../../domain/entities/money.dart';

final class SettingsScreen extends StatefulWidget {
  const SettingsScreen({required this.controller, super.key});
  final AppController controller;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

final class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _storeName;
  late final TextEditingController _openingCash;
  late int _color;
  bool _saving = false;
  String? _background;

  static const _colors = [0xff137c6e, 0xff3156a4, 0xff814aa1, 0xffb4642a, 0xff2e6c43, 0xff253348];

  @override
  void initState() {
    super.initState();
    final settings = widget.controller.settings;
    _storeName = TextEditingController(text: settings['store_name'] as String? ?? 'دكانة أبو فتحي');
    _openingCash = TextEditingController(text: '${settings['opening_cash'] ?? 0}');
    _background = settings['background_url'] as String?;
    _color = widget.controller.brandColorValue;
  }

  @override
  void dispose() { _storeName.dispose(); _openingCash.dispose(); super.dispose(); }

  Future<void> _chooseBackground() async {
    final image = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1800, imageQuality: 82);
    if (image == null || !mounted) return;
    setState(() => _saving = true);
    try {
      _background = await widget.controller.uploadImage('${widget.controller.owner}-background', image.path);
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر رفع الصورة: $error')));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.controller.useCases.saveSettings(
        owner: widget.controller.owner,
        storeName: _storeName.text,
        openingCash: Money.parse(_openingCash.text.isEmpty ? '0' : _openingCash.text),
        backgroundUrl: _background,
        brandColor: _color,
      );
      await widget.controller.reload();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ إعدادات المحل.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('FormatException: ', ''))));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(18, 18, 18, 110), children: [
        Text('الإعدادات', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 14),
        Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('المحل والدفتر', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(controller: _storeName, decoration: const InputDecoration(labelText: 'اسم المحل')),
          const SizedBox(height: 10),
          TextField(controller: _openingCash, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'رأس المال النقدي عند البداية', helperText: 'إدخال هذا الرقم مرة واحدة يبني ملخص السيولة.' )),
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
        Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.cloud_done_outlined)), title: const Text('الحساب والمزامنة'), subtitle: Text(Supabase.instance.client.auth.currentUser?.email ?? ''), trailing: IconButton(onPressed: widget.controller.synchronize, icon: const Icon(Icons.sync_rounded), tooltip: 'مزامنة الآن'))),
        if (widget.controller.pending > 0) Card(child: ListTile(leading: const Icon(Icons.cloud_upload_outlined), title: Text('${widget.controller.pending} تغيير بانتظار المزامنة'), subtitle: const Text('بياناتك محفوظة محليًا على هذا الجهاز.'))),
        const SizedBox(height: 8),
        SizedBox(height: 52, child: FilledButton.icon(onPressed: _saving ? null : _save, icon: _saving ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined), label: const Text('حفظ الإعدادات'))),
        const SizedBox(height: 10),
        OutlinedButton.icon(onPressed: () => Supabase.instance.client.auth.signOut(), icon: const Icon(Icons.logout_rounded), label: const Text('تسجيل الخروج')),
      ]);
}
