import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../application/app_controller.dart';
import '../../domain/entities/ledger_calculator.dart';
import '../../domain/entities/money.dart';
import '../pdf_reports.dart';
import '../ui_error_message.dart';

final class CustomerScreen extends StatefulWidget {
  const CustomerScreen({required this.controller, super.key});
  final AppController controller;

  @override
  State<CustomerScreen> createState() => _CustomerScreenState();
}

final class _CustomerScreenState extends State<CustomerScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() { _search.dispose(); super.dispose(); }

  Future<void> _addCustomer() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final opening = TextEditingController(text: '0');
    final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('إضافة زبون'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'اسم الزبون')),
        const SizedBox(height: 10),
        TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف (اختياري)')),
        const SizedBox(height: 10),
        TextField(controller: opening, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'رصيد افتتاحي')),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ'))],
    ));
    if (ok != true || !mounted) return;
    try {
      await widget.controller.useCases.addCustomer(
        owner: widget.controller.owner,
        name: name.text,
        phone: phone.text,
        openingBalance: Money.parse(opening.text.isEmpty ? '0' : opening.text),
      );
      await widget.controller.reload();
    } catch (error) { _showError(context, error); }
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.controller.customers.where((customer) {
      final query = _query.trim().toLowerCase();
      return query.isEmpty || '${customer['name']} ${customer['phone'] ?? ''}'.toLowerCase().contains(query);
    }).toList()..sort((a, b) => widget.controller.balanceFor(b).compareTo(widget.controller.balanceFor(a)));
    return CustomScrollView(slivers: [
      SliverPadding(padding: const EdgeInsets.fromLTRB(18, 18, 18, 110), sliver: SliverList.list(children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('الزبائن', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)), Text('${rows.length} حساب', style: const TextStyle(color: Colors.blueGrey))])),
          FilledButton.icon(onPressed: _addCustomer, icon: const Icon(Icons.person_add_alt_1_rounded), label: const Text('إضافة')),
        ]),
        const SizedBox(height: 14),
        TextField(controller: _search, onChanged: (value) => setState(() => _query = value), decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث بالاسم أو الهاتف')),
        const SizedBox(height: 10),
        if (rows.isEmpty) _CustomerEmpty(hasCustomers: widget.controller.customers.isNotEmpty)
        else ...rows.map((customer) => _CustomerTile(controller: widget.controller, customer: customer)),
      ])),
    ]);
  }
}

final class _CustomerTile extends StatelessWidget {
  const _CustomerTile({required this.controller, required this.customer});
  final AppController controller;
  final Map<String, dynamic> customer;

  @override
  Widget build(BuildContext context) {
    final balance = controller.balanceFor(customer);
    final name = customer['name'] as String? ?? 'زبون';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CustomerDetailScreen(controller: controller, customerId: customer['id'] as String))),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  CircleAvatar(radius: 24, backgroundColor: Theme.of(context).colorScheme.primaryContainer, child: Text(name.characters.first, style: TextStyle(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)), Text(customer['phone'] as String? ?? 'بدون رقم هاتف', style: const TextStyle(color: Colors.blueGrey, fontSize: 12))])),
                  const SizedBox(width: 6),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(balance.format(), style: TextStyle(fontWeight: FontWeight.w900, color: balance.isNegative ? const Color(0xff13816f) : const Color(0xffb84938))), const Text('الرصيد', style: TextStyle(color: Colors.blueGrey, fontSize: 11))]),
                  const SizedBox(width: 2),
                  const Icon(Icons.chevron_left_rounded, color: Colors.blueGrey),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CustomerDetailScreen(controller: controller, customerId: customer['id'] as String, startWithDebt: true))),
                icon: const Icon(Icons.add_rounded),
                label: const Text('تسجيل دين لهذا الزبون'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _CustomerEmpty extends StatelessWidget {
  const _CustomerEmpty({required this.hasCustomers});
  final bool hasCustomers;
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(24), child: Column(children: [Icon(hasCustomers ? Icons.search_off_rounded : Icons.people_outline_rounded, size: 38, color: Colors.blueGrey), const SizedBox(height: 8), Text(hasCustomers ? 'لا توجد نتائج مطابقة.' : 'أضف أول زبون لبدء دفتر الحسابات.')])));
}

final class CustomerDetailScreen extends StatefulWidget {
  const CustomerDetailScreen({required this.controller, required this.customerId, this.startWithDebt = false, super.key});
  final AppController controller;
  final String customerId;
  final bool startWithDebt;

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

final class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.startWithDebt) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _debt();
      });
    }
  }

  Map<String, dynamic>? get customer {
    for (final row in widget.controller.customers) {
      if (row['id'] == widget.customerId) return row;
    }
    return null;
  }

  Future<void> _payment() async {
    final amount = TextEditingController();
    final note = TextEditingController(text: 'سداد');
    final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('تسجيل سداد'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [TextField(controller: amount, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ')), const SizedBox(height: 10), TextField(controller: note, decoration: const InputDecoration(labelText: 'البيان'))]),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ السداد'))],
    ));
    if (ok != true || !mounted) return;
    try {
      await widget.controller.useCases.recordPayment(owner: widget.controller.owner, customerId: widget.customerId, amount: Money.parse(amount.text), description: note.text);
      await widget.controller.reload();
      if (mounted) setState(() {});
    } catch (error) { _showError(context, error); }
  }

  Future<void> _debt() async {
    final amount = TextEditingController();
    final note = TextEditingController();
    var selectedDate = DateTime.now();
    var selectedItems = <({Map<String, dynamic> product, num quantity})>[];
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final hasItems = selectedItems.isNotEmpty;
          final itemTotal = saleTotal([
            for (final line in selectedItems)
              (
                price: Money.fromDecimal(line.product['sale_price'] as num),
                quantity: line.quantity,
              ),
          ]);
          var enteredAmount = const Money.zero();
          if (amount.text.trim().isNotEmpty) {
            try {
              enteredAmount = Money.parse(amount.text);
            } on FormatException {
              // Keep the preview at zero until the entered amount is valid.
            }
          }
          return AlertDialog(
            title: const Text('تسجيل دين'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: amount,
                      autofocus: true,
                      onChanged: (_) => setDialogState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: hasItems ? 'مبلغ إضافي (اختياري)' : 'المبلغ',
                        helperText: hasItems ? 'أي مبلغ خارج قيمة الأصناف' : null,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: note,
                      decoration: const InputDecoration(labelText: 'ملاحظة (اختيارية)'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: dialogContext,
                          initialDate: selectedDate,
                          firstDate: DateTime(2000),
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                        );
                        if (picked != null) {
                          setDialogState(() => selectedDate = DateTime(
                                picked.year,
                                picked.month,
                                picked.day,
                                selectedDate.hour,
                                selectedDate.minute,
                              ));
                        }
                      },
                      icon: const Icon(Icons.calendar_month_outlined),
                      label: Text('التاريخ: ${_dateOnly(selectedDate)}'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final lines = await _chooseItems();
                        if (lines != null) setDialogState(() => selectedItems = lines);
                      },
                      icon: const Icon(Icons.add_shopping_cart_rounded),
                      label: Text(hasItems ? 'تعديل الأصناف' : 'إضافة أصناف (اختياري)'),
                    ),
                    if (hasItems) ...[
                      const SizedBox(height: 6),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${selectedItems.length} صنف · قيمة الأصناف ${itemTotal.format()}'),
                              for (final line in selectedItems)
                                Text('${line.product['name']} × ${line.quantity}'),
                              const Divider(),
                              Text(
                                'إجمالي الدين: ${(itemTotal + enteredAmount).format()}',
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                              if (selectedItems.any((line) => line.quantity > ((line.product['qty_on_hand'] as num?) ?? 0)))
                                const Text('تغير المخزون؛ راجع الكميات قبل الحفظ.', style: TextStyle(color: Colors.red)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
              FilledButton(
                onPressed: amount.text.trim().isEmpty && selectedItems.isEmpty
                    ? null
                    : () => Navigator.pop(context, true),
                child: const Text('حفظ الدين'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final enteredAmount = amount.text.trim().isEmpty ? const Money.zero() : Money.parse(amount.text);
      if (selectedItems.isEmpty) {
        await widget.controller.useCases.recordDebt(
          owner: widget.controller.owner,
          customerId: widget.customerId,
          amount: enteredAmount,
          description: note.text,
          occurredAt: selectedDate,
        );
      } else {
        await widget.controller.useCases.recordDebtWithItems(
          owner: widget.controller.owner,
          customerId: widget.customerId,
          additionalAmount: enteredAmount,
          lines: selectedItems,
          description: note.text,
          occurredAt: selectedDate,
        );
      }
      await widget.controller.reload();
      if (mounted) setState(() {});
    } catch (error) { if (mounted) _showError(context, error); }
  }

  Future<void> _sendSms(Map<String, dynamic> row) async {
    final phone = (row['phone'] as String? ?? '').trim();
    if (phone.isEmpty) { _showError(context, 'أضف رقم هاتف الزبون أولًا.'); return; }
    try {
      final link = await widget.controller.useCases.customerShareLink(owner: widget.controller.owner, customer: row);
      final balance = widget.controller.balanceFor(row);
      final message = 'السلام عليكم ${row['name']}، يوجد عليكم حساب بقيمة ${balance.format()}. يمكنكم مراجعة كشف الحساب من الرابط: $link';
      if (!mounted) return;
      final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
        title: const Text('مراجعة رسالة SMS'),
        content: SelectableText('إلى: $phone\n\n$message'),
        actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')), FilledButton.icon(onPressed: () => Navigator.pop(context, true), icon: const Icon(Icons.sms_outlined), label: const Text('فتح الرسائل'))],
      ));
      if (!mounted || confirmed != true) return;
      final uri = Uri(scheme: 'sms', path: phone, queryParameters: {'body': message});
      if (!await launchUrl(uri)) _showError(context, 'تعذر فتح تطبيق الرسائل على هذا الجهاز.');
      await widget.controller.reload();
    } catch (error) { if (mounted) _showError(context, error); }
  }

  Future<List<({Map<String, dynamic> product, num quantity})>?> _chooseItems() async {
    final available = widget.controller.products.where((p) => p['active'] != false && (p['qty_on_hand'] as num? ?? 0) > 0).toList();
    if (available.isEmpty) { _showError(context, 'لا يوجد مخزون متاح للبيع.'); return null; }
    final cart = <String, int>{};
    final lines = await showModalBottomSheet<List<({Map<String, dynamic> product, num quantity})>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(builder: (context, setSheetState) {
        Money total() {
          var sum = const Money.zero();
          for (final product in available) {
            final count = cart[product['id']] ?? 0;
            if (count > 0) sum += Money.fromDecimal(product['sale_price'] as num).timesQuantity(count);
          }
          return sum;
        }
        return SafeArea(child: Padding(
          padding: EdgeInsets.fromLTRB(18, 4, 18, 18 + MediaQuery.viewInsetsOf(context).bottom),
          child: SizedBox(height: MediaQuery.sizeOf(context).height * .72, child: Column(children: [
            Row(children: [const Expanded(child: Text('إضافة أصناف للحساب', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800))), Text(total().format(), style: const TextStyle(fontWeight: FontWeight.w800))]),
            const SizedBox(height: 10),
            Expanded(child: ListView.builder(itemCount: available.length, itemBuilder: (context, index) {
              final product = available[index];
              final id = product['id'] as String;
              final quantity = cart[id] ?? 0;
              return Card(child: ListTile(
                leading: CircleAvatar(child: product['image_url'] is String && (product['image_url'] as String).isNotEmpty ? ClipOval(child: Image.network(product['image_url'] as String, fit: BoxFit.cover, width: 44, height: 44, errorBuilder: (_, __, ___) => const Icon(Icons.inventory_2_outlined))) : const Icon(Icons.inventory_2_outlined)),
                title: Text(product['name'] as String),
                subtitle: Text('${Money.fromDecimal(product['sale_price'] as num).format()} · متوفر ${product['qty_on_hand']} ${product['unit'] ?? 'قطعة'}'),
                trailing: SizedBox(width: 112, child: Row(children: [IconButton(onPressed: quantity == 0 ? null : () => setSheetState(() => quantity == 1 ? cart.remove(id) : cart[id] = quantity - 1), icon: const Icon(Icons.remove_circle_outline)), Text('$quantity', style: const TextStyle(fontWeight: FontWeight.bold)), IconButton(onPressed: quantity >= (product['qty_on_hand'] as num) ? null : () => setSheetState(() => cart[id] = quantity + 1), icon: const Icon(Icons.add_circle_outline))])),
              ));
            })),
            SizedBox(width: double.infinity, height: 50, child: FilledButton.icon(onPressed: cart.isEmpty ? null : () => Navigator.pop(context, [for (final p in available) if ((cart[p['id']] ?? 0) > 0) (product: p, quantity: cart[p['id']!]!)]), icon: const Icon(Icons.add_shopping_cart_rounded), label: Text('تأكيد الأصناف · ${total().format()}'))),
          ])),
        ));
      }),
    );
    return lines;
  }

  Future<void> _sale() async {
    final lines = await _chooseItems();
    if (lines == null || !mounted) return;
    try {
      await widget.controller.useCases.sellToCustomer(owner: widget.controller.owner, customerId: widget.customerId, lines: lines);
      await widget.controller.reload();
      if (mounted) setState(() {});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('سُجّلت الأصناف على حساب الزبون وخُصمت من المخزون.')));
    } catch (error) { _showError(context, error); }
  }

  Future<void> _share({bool print = false}) async {
    final row = customer;
    if (row == null) return;
    if (print) {
      await PdfReports.printCustomer(widget.controller, row);
      return;
    }
    try {
      final link = await widget.controller.useCases.customerShareLink(owner: widget.controller.owner, customer: row);
      await SharePlus.instance.share(ShareParams(title: 'كشف حساب ${row['name']}', text: 'كشف حساب ${row['name']}:\n$link'));
      await widget.controller.reload();
    } catch (error) { if (mounted) _showError(context, error); }
  }

  Future<void> _edit(Map<String, dynamic> row) async {
    final name = TextEditingController(text: row['name'] as String? ?? '');
    final phone = TextEditingController(text: row['phone'] as String? ?? '');
    final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: const Text('تعديل بيانات الزبون'), content: Column(mainAxisSize: MainAxisSize.min, children: [TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'الاسم')), const SizedBox(height: 10), TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'الهاتف'))]), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ'))]));
    if (ok != true || !mounted) return;
    try { await widget.controller.useCases.editCustomer(owner: widget.controller.owner, customer: row, name: name.text, phone: phone.text); await widget.controller.reload(); } catch (error) { _showError(context, error); }
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: const Text('إخفاء حساب الزبون؟'), content: const Text('سيختفي من القائمة، مع بقاء السجل المالي محفوظًا.'), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تأكيد الحذف'))]));
    if (ok != true || !mounted) return;
    await widget.controller.useCases.deleteCustomer(owner: widget.controller.owner, customer: row);
    await widget.controller.reload();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _void(Map<String, dynamic> entry) async {
    final reason = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إلغاء الحركة'),
        content: TextField(
          controller: reason,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'سبب الإلغاء'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تأكيد الإلغاء'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      await widget.controller.useCases.voidTransaction(
        owner: widget.controller.owner,
        transaction: entry,
        reason: reason.text,
      );
      await widget.controller.reload();
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) _showError(context, error);
    }
  }

  Future<void> _correct(Map<String, dynamic> entry) async {
    final amount = TextEditingController(text: '${entry['amount']}');
    final note = TextEditingController(text: entry['description'] as String? ?? '');
    final reason = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('تصحيح الحركة'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ الصحيح')),
        const SizedBox(height: 10), TextField(controller: note, decoration: const InputDecoration(labelText: 'البيان الصحيح')),
        const SizedBox(height: 10), TextField(controller: reason, decoration: const InputDecoration(labelText: 'سبب التصحيح')),
        const SizedBox(height: 8), const Text('سيتم إلغاء الحركة القديمة مع إبقائها في السجل، ثم تسجيل حركة جديدة بالقيمة الصحيحة.'),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تصحيح'))],
    ));
    if (ok != true || !mounted) return;
    try {
      final replacementAmount = Money.parse(amount.text);
      if (reason.text.trim().isEmpty) throw const FormatException('أدخل سبب التصحيح.');
      await widget.controller.useCases.voidTransaction(owner: widget.controller.owner, transaction: entry, reason: reason.text);
      if (entry['type'] == 'payment') {
        await widget.controller.useCases.recordPayment(owner: widget.controller.owner, customerId: widget.customerId, amount: replacementAmount, description: note.text);
      } else {
        await widget.controller.useCases.recordDebt(owner: widget.controller.owner, customerId: widget.customerId, amount: replacementAmount, description: note.text);
      }
      await widget.controller.reload();
      if (mounted) setState(() {});
    } catch (error) { if (mounted) _showError(context, error); }
  }

  @override
  Widget build(BuildContext context) {
    final row = customer;
    if (row == null) return const Scaffold(body: Center(child: Text('حساب الزبون غير متاح')));
    final transactions = widget.controller.transactions.where((entry) => entry['customer_id'] == widget.customerId).toList()..sort((a, b) => (DateTime.tryParse(b['occurred_at'] as String? ?? '') ?? DateTime(2000)).compareTo(DateTime.tryParse(a['occurred_at'] as String? ?? '') ?? DateTime(2000)));
    final lineItems = widget.controller.saleItems;
    final balance = widget.controller.balanceFor(row);
    return Scaffold(
      appBar: AppBar(title: const Text('حساب الزبون'), actions: [PopupMenuButton<String>(onSelected: (action) { if (action == 'edit') _edit(row); if (action == 'delete') _delete(row); }, itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('تعديل البيانات'))), PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.archive_outlined), title: Text('إخفاء الحساب')))])]),
      body: ListView(padding: const EdgeInsets.fromLTRB(18, 8, 18, 24), children: [
        Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
          CircleAvatar(radius: 28, child: Text((row['name'] as String).characters.first, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
          const SizedBox(height: 8), Text(row['name'] as String, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          Text(row['phone'] as String? ?? '', style: const TextStyle(color: Colors.blueGrey)),
          const SizedBox(height: 12), Text(balance.format(), style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900, color: balance.isNegative ? Colors.teal : const Color(0xffae4839))),
          const Text('الرصيد الحالي', style: TextStyle(color: Colors.blueGrey)),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            OutlinedButton.icon(onPressed: () => _share(), icon: const Icon(Icons.link_rounded), label: const Text('مشاركة الكشف')),
            OutlinedButton.icon(onPressed: () => _share(print: true), icon: const Icon(Icons.print_outlined), label: const Text('طباعة PDF')),
          ]),
        ]))),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(onPressed: _debt, icon: const Icon(Icons.add_rounded), label: const Text('تسجيل دين')),
            FilledButton.tonalIcon(onPressed: _sale, icon: const Icon(Icons.add_shopping_cart_rounded), label: const Text('إضافة أصناف')),
            OutlinedButton.icon(onPressed: _payment, icon: const Icon(Icons.payments_outlined), label: const Text('تسجيل سداد')),
            OutlinedButton.icon(onPressed: () => _sendSms(row), icon: const Icon(Icons.sms_outlined), label: const Text('إرسال SMS')),
          ]),
        const SizedBox(height: 16),
        Text('سجل الحساب', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (transactions.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(20), child: Center(child: Text('لا توجد حركات بعد.')))),
        ...transactions.map((entry) {
          final isPayment = entry['type'] == 'payment';
          final items = lineItems.where((item) => item['transaction_id'] == entry['id']).toList();
          return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Icon(isPayment ? Icons.call_received_rounded : Icons.arrow_outward_rounded, color: isPayment ? Colors.teal : const Color(0xffbb4c3d)), const SizedBox(width: 8), Expanded(child: Text(isPayment ? 'سداد' : (items.isEmpty ? 'دين' : 'شراء أصناف'), style: const TextStyle(fontWeight: FontWeight.w800))), Text(Money.fromDecimal(entry['amount'] as num).format(), style: const TextStyle(fontWeight: FontWeight.w800))]),
            if ((entry['description'] as String? ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(entry['description'] as String, style: const TextStyle(color: Colors.blueGrey))),
            for (final item in items) Padding(padding: const EdgeInsets.only(top: 5), child: Text('• ${item['product_name']} × ${item['quantity']} · ${Money.fromDecimal(item['unit_price'] as num).format()}', style: const TextStyle(fontSize: 12, color: Colors.blueGrey))),
            const SizedBox(height: 4), Text(_date(entry['occurred_at'] as String?), style: const TextStyle(fontSize: 11, color: Colors.blueGrey)),
            if (entry['voided'] == true)
              const Padding(padding: EdgeInsets.only(top: 6), child: Text('ملغاة · محفوظة في السجل', style: TextStyle(color: Colors.red, fontSize: 12)))
            else
              Align(alignment: AlignmentDirectional.centerEnd, child: Wrap(spacing: 4, children: [
                if (items.isEmpty) TextButton.icon(onPressed: () => _correct(entry), icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('تصحيح')),
                TextButton.icon(onPressed: () => _void(entry), icon: const Icon(Icons.undo_rounded, size: 18), label: const Text('إلغاء الحركة')),
              ])),
          ])));
        }),
      ]),
    );
  }
}

String _date(String? raw) {
  final date = DateTime.tryParse(raw ?? '')?.toLocal();
  if (date == null) return '';
  return '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}  ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}

String _dateOnly(DateTime date) =>
    '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';

void _showError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(uiErrorMessage(error))));
}
