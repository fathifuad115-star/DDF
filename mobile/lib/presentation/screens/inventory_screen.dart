import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../../application/app_controller.dart';
import '../../domain/entities/money.dart';
import '../ui_error_message.dart';

final class InventoryScreen extends StatefulWidget {
  const InventoryScreen({required this.controller, super.key});
  final AppController controller;
  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

final class _InventoryScreenState extends State<InventoryScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() { _search.dispose(); super.dispose(); }

  Future<void> _addProduct() async {
    final name = TextEditingController();
    final category = TextEditingController();
    final unit = TextEditingController(text: 'قطعة');
    final cost = TextEditingController();
    final price = TextEditingController();
    final stock = TextEditingController(text: '0');
    final reorder = TextEditingController(text: '3');
    XFile? image;
    final picker = ImagePicker();
    final ok = await showDialog<bool>(context: context, builder: (context) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
      title: const Text('إضافة صنف جديد'),
      content: SizedBox(width: 440, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'اسم الصنف')),
        const SizedBox(height: 8),
        Row(children: [Expanded(child: TextField(controller: category, decoration: const InputDecoration(labelText: 'التصنيف'))), const SizedBox(width: 8), Expanded(child: TextField(controller: unit, decoration: const InputDecoration(labelText: 'الوحدة')))]),
        const SizedBox(height: 8),
        Row(children: [Expanded(child: TextField(controller: cost, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر التكلفة'))), const SizedBox(width: 8), Expanded(child: TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر البيع')))]),
        const SizedBox(height: 8),
        Row(children: [Expanded(child: TextField(controller: stock, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'رصيد أولي'))), const SizedBox(width: 8), Expanded(child: TextField(controller: reorder, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'تنبيه عند')))]),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: () async { image = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1200, imageQuality: 82); setDialogState(() {}); }, icon: const Icon(Icons.add_photo_alternate_outlined), label: Text(image == null ? 'إضافة صورة للصنف (اختياري)' : 'تم اختيار صورة')),
      ]))),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton.icon(onPressed: () => Navigator.pop(context, true), icon: const Icon(Icons.save_outlined), label: const Text('حفظ الصنف'))],
    )));
    if (ok != true || !mounted) return;
    try {
      final id = await widget.controller.useCases.addProduct(
        owner: widget.controller.owner,
        name: name.text,
        category: category.text,
        unit: unit.text,
        cost: Money.parse(cost.text.isEmpty ? '0' : cost.text),
        salePrice: Money.parse(price.text.isEmpty ? '0' : price.text),
        openingStock: num.parse(stock.text.isEmpty ? '0' : stock.text),
        reorderLevel: num.parse(reorder.text.isEmpty ? '0' : reorder.text),
      );
      if (image != null) {
        final url = await widget.controller.uploadImage(id, image!.path);
        final product = await widget.controller.repository.get(widget.controller.owner, 'products', id);
        if (product != null) await widget.controller.useCases.saveProductImage(owner: widget.controller.owner, product: product, imageUrl: url);
      }
      await widget.controller.reload();
    } catch (error) { _show(context, error); }
  }

  Future<void> _restock(Map<String, dynamic> product) async {
    final quantity = TextEditingController();
    final unitCost = TextEditingController(text: '${product['cost_price']}');
    final note = TextEditingController(text: 'شراء بضاعة');
    final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text('تعبئة ${product['name']}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('المخزون الحالي: ${product['qty_on_hand']} ${product['unit'] ?? 'قطعة'}', style: const TextStyle(color: Colors.blueGrey)),
        const SizedBox(height: 10), TextField(controller: quantity, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الكمية المشتراة')),
        const SizedBox(height: 10), TextField(controller: unitCost, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'تكلفة الوحدة')),
        const SizedBox(height: 10), TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة')),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تسجيل الشراء'))],
    ));
    if (ok != true || !mounted) return;
    try {
      await widget.controller.useCases.restock(owner: widget.controller.owner, product: product, quantity: num.parse(quantity.text), unitCost: Money.parse(unitCost.text), note: note.text);
      await widget.controller.reload();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث الكمية والتكلفة المتوسطة، وأضيفت قيمة الشراء للمصاريف النقدية.')));
    } catch (error) { _show(context, error); }
  }

  Future<void> _edit(Map<String, dynamic> product) async {
    final name = TextEditingController(text: product['name'] as String);
    final category = TextEditingController(text: product['category'] as String? ?? '');
    final unit = TextEditingController(text: product['unit'] as String? ?? 'قطعة');
    final cost = TextEditingController(text: '${product['cost_price']}');
    final price = TextEditingController(text: '${product['sale_price']}');
    final reorder = TextEditingController(text: '${product['reorder_level']}');
    final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('تعديل الصنف'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم')),
        TextField(controller: category, decoration: const InputDecoration(labelText: 'التصنيف')),
        TextField(controller: unit, decoration: const InputDecoration(labelText: 'الوحدة')),
        Row(children: [Expanded(child: TextField(controller: cost, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'التكلفة'))), const SizedBox(width: 8), Expanded(child: TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'البيع')))]),
        TextField(controller: reorder, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'تنبيه المخزون عند')),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ'))],
    ));
    if (ok != true || !mounted) return;
    try {
      await widget.controller.useCases.editProduct(owner: widget.controller.owner, product: product, name: name.text, category: category.text, unit: unit.text, cost: Money.parse(cost.text), salePrice: Money.parse(price.text), reorderLevel: num.parse(reorder.text));
      await widget.controller.reload();
    } catch (error) { _show(context, error); }
  }

  Future<void> _archive(Map<String, dynamic> product) async {
    final yes = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: const Text('أرشفة الصنف؟'), content: const Text('يبقى سجل الشراء والبيع محفوظًا. يجب تصفية المخزون المتبقي أولًا.'), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('أرشفة'))]));
    if (yes != true || !mounted) return;
    try { await widget.controller.useCases.archiveProduct(owner: widget.controller.owner, product: product); await widget.controller.reload(); } catch (error) { _show(context, error); }
  }

  @override
  Widget build(BuildContext context) {
    final products = widget.controller.products.where((product) {
      if (product['active'] == false) return false;
      return _query.isEmpty || '${product['name']} ${product['category']}'.toLowerCase().contains(_query.toLowerCase());
    }).toList()..sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
    final stockValue = widget.controller.inventoryValue;
    return CustomScrollView(slivers: [
      SliverPadding(padding: const EdgeInsets.fromLTRB(18, 18, 18, 110), sliver: SliverList.list(children: [
        Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('الأصناف والمخزون', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)), Text('القيمة بسعر التكلفة ${stockValue.format()}', style: const TextStyle(color: Colors.blueGrey))])), IconButton.filledTonal(onPressed: _addProduct, icon: const Icon(Icons.add_rounded), tooltip: 'إضافة صنف')]),
        const SizedBox(height: 12), TextField(controller: _search, onChanged: (value) => setState(() => _query = value), decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث عن صنف')),
        const SizedBox(height: 8),
        if (products.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(24), child: Center(child: Text('لا توجد أصناف بعد. أضف مخزونك للبدء.')))),
        ...products.map((product) => _ProductCard(product: product, onRestock: () => _restock(product), onEdit: () => _edit(product), onArchive: () => _archive(product))),
      ])),
    ]);
  }
}

final class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.onRestock, required this.onEdit, required this.onArchive});
  final Map<String, dynamic> product;
  final VoidCallback onRestock;
  final VoidCallback onEdit;
  final VoidCallback onArchive;

  @override
  Widget build(BuildContext context) {
    final quantity = (product['qty_on_hand'] as num? ?? 0);
    final reorderAt = (product['reorder_level'] as num? ?? 0);
    final low = quantity <= reorderAt;
    final image = product['image_url'] as String?;
    return Card(child: Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: ListTile(
      leading: CircleAvatar(radius: 25, backgroundColor: Theme.of(context).colorScheme.secondaryContainer, backgroundImage: image == null || image.isEmpty ? null : NetworkImage(image), child: image == null || image.isEmpty ? const Icon(Icons.inventory_2_outlined) : null),
      title: Text(product['name'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text('${Money.fromDecimal(product['sale_price'] as num).format()} · المخزون $quantity ${product['unit'] ?? 'قطعة'}', style: TextStyle(color: low ? const Color(0xffb64c3c) : Colors.blueGrey, fontSize: 12)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [IconButton(onPressed: onRestock, icon: const Icon(Icons.add_box_outlined), tooltip: 'تسجيل شراء'), PopupMenuButton<String>(onSelected: (action) { if (action == 'edit') onEdit(); if (action == 'archive') onArchive(); }, itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('تعديل'))), PopupMenuItem(value: 'archive', child: ListTile(leading: Icon(Icons.archive_outlined), title: Text('أرشفة')))])]),
    )));
  }
}

void _show(BuildContext context, Object error) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(uiErrorMessage(error))));
