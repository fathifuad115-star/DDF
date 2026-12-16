import 'package:material_ui/material_ui.dart';

import '../../application/app_controller.dart';
import '../../domain/entities/money.dart';
import '../ui_error_message.dart';

final class TransferScreen extends StatefulWidget {
  const TransferScreen({required this.controller, super.key});
  final AppController controller;

  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

final class _TransferScreenState extends State<TransferScreen> {
  Future<void> _add() async {
    final sender = TextEditingController();
    final phone = TextEditingController();
    final amount = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('تسجيل تحويل وارد'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: sender, autofocus: true, decoration: const InputDecoration(labelText: 'اسم المُرسل')),
        const SizedBox(height: 10), TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف (اختياري)')),
        const SizedBox(height: 10), TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ')),
        const SizedBox(height: 10), TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة (اختيارية)')),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ التحويل'))],
    ));
    if (ok != true || !mounted) return;
    try {
      await widget.controller.useCases.recordTransfer(owner: widget.controller.owner, sender: sender.text, phone: phone.text, amount: Money.parse(amount.text), note: note.text);
      await widget.controller.reload();
    } catch (error) { if (mounted) _error(context, error); }
  }

  Future<void> _cancel(Map<String, dynamic> row) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('إلغاء التحويل'),
      content: TextField(controller: reason, autofocus: true, decoration: const InputDecoration(labelText: 'سبب الإلغاء')),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تأكيد'))],
    ));
    if (ok != true || !mounted) return;
    try {
      await widget.controller.useCases.voidTransfer(owner: widget.controller.owner, transfer: row, reason: reason.text);
      await widget.controller.reload();
    } catch (error) { if (mounted) _error(context, error); }
  }

  @override
  Widget build(BuildContext context) {
    final rows = [...widget.controller.transfers]..sort((a, b) => (DateTime.tryParse(b['occurred_at'] as String? ?? '') ?? DateTime(2000)).compareTo(DateTime.tryParse(a['occurred_at'] as String? ?? '') ?? DateTime(2000)));
    final total = rows.where((r) => r['voided'] != true).fold(const Money.zero(), (sum, r) => sum + Money.fromDecimal(r['amount'] as num));
    return CustomScrollView(slivers: [
      SliverPadding(padding: const EdgeInsets.fromLTRB(18, 18, 18, 110), sliver: SliverList.list(children: [
        Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('التحويلات الواردة', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)), const Text('سجل مستقل للمبالغ التي وصلتك من الآخرين.') ])), IconButton.filled(onPressed: _add, tooltip: 'إضافة تحويل', icon: const Icon(Icons.add_rounded))]),
        const SizedBox(height: 12),
        Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.account_balance_wallet_outlined)), title: const Text('إجمالي التحويلات غير الملغاة'), trailing: Text(total.format(), style: const TextStyle(fontWeight: FontWeight.w900)))),
        if (rows.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(22), child: Center(child: Text('لا توجد تحويلات مسجلة.')))),
        ...rows.map((row) => Card(child: ListTile(
          leading: CircleAvatar(child: Icon(row['voided'] == true ? Icons.undo_rounded : Icons.call_received_rounded)),
          title: Text(row['sender_name'] as String? ?? 'مُرسل'),
          subtitle: Text([row['sender_phone'], row['note'], row['voided'] == true ? 'ملغى · محفوظ في السجل' : null].whereType<String>().where((v) => v.isNotEmpty).join(' · ')),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [Text(Money.fromDecimal(row['amount'] as num).format(), style: const TextStyle(fontWeight: FontWeight.w800)), if (row['voided'] != true) IconButton(onPressed: () => _cancel(row), tooltip: 'إلغاء التحويل', icon: const Icon(Icons.undo_rounded))]),
        ))),
      ])),
    ]);
  }
}

void _error(BuildContext context, Object error) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(uiErrorMessage(error))));
