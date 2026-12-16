import 'package:material_ui/material_ui.dart';

import '../../application/app_controller.dart';
import '../../domain/entities/money.dart';
import '../ui_error_message.dart';

final class ExpenseScreen extends StatefulWidget {
  const ExpenseScreen({required this.controller, super.key});
  final AppController controller;

  @override
  State<ExpenseScreen> createState() => _ExpenseScreenState();
}

final class _ExpenseScreenState extends State<ExpenseScreen> {
  Future<void> _addExpense() async {
    final title = TextEditingController();
    final category = TextEditingController(text: 'تشغيل');
    final amount = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('تسجيل مصروف'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, autofocus: true, decoration: const InputDecoration(labelText: 'وصف المصروف')),
        const SizedBox(height: 10),
        TextField(controller: category, decoration: const InputDecoration(labelText: 'التصنيف')),
        const SizedBox(height: 10),
        TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ')),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ المصروف'))],
    ));
    if (ok != true || !mounted) return;
    try {
      await widget.controller.useCases.addExpense(owner: widget.controller.owner, title: title.text, category: category.text, amount: Money.parse(amount.text));
      await widget.controller.reload();
    } catch (error) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(uiErrorMessage(error)))); }
  }

  @override
  Widget build(BuildContext context) {
    final list = [...widget.controller.expenses]..sort((a, b) => (DateTime.tryParse(b['incurred_at'] as String? ?? '') ?? DateTime(2000)).compareTo(DateTime.tryParse(a['incurred_at'] as String? ?? '') ?? DateTime(2000)));
    final total = list.fold(const Money.zero(), (sum, row) => sum + Money.fromDecimal(row['amount'] as num));
    return CustomScrollView(slivers: [
      SliverPadding(padding: const EdgeInsets.fromLTRB(18, 18, 18, 110), sliver: SliverList.list(children: [
        Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('المصاريف', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)), Text('الإجمالي المسجل ${total.format()}', style: const TextStyle(color: Colors.blueGrey))])), FilledButton.icon(onPressed: _addExpense, icon: const Icon(Icons.add_rounded), label: const Text('مصروف'))]),
        const SizedBox(height: 14),
        Card(child: Padding(padding: const EdgeInsets.all(18), child: Row(children: [const CircleAvatar(child: Icon(Icons.trending_down_rounded)), const SizedBox(width: 12), const Expanded(child: Text('مصروفات اليوم')), Text(widget.controller.todayExpenses.format(), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17))]))),
        const SizedBox(height: 8),
        if (list.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(24), child: Center(child: Text('لا توجد مصروفات مسجلة.')))),
        ...list.map((expense) => Card(child: ListTile(
          leading: CircleAvatar(backgroundColor: Theme.of(context).colorScheme.errorContainer, child: Icon(Icons.receipt_long_outlined, color: Theme.of(context).colorScheme.error)),
          title: Text(expense['title'] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${expense['category']} · ${_shortDate(expense['incurred_at'] as String?) }'),
          trailing: Text(Money.fromDecimal(expense['amount'] as num).format(), style: const TextStyle(fontWeight: FontWeight.w800)),
        ))),
      ])),
    ]);
  }
}

String _shortDate(String? raw) {
  final date = DateTime.tryParse(raw ?? '')?.toLocal();
  return date == null ? '' : '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';
}
