import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../application/app_controller.dart';
import '../../domain/entities/money.dart';
import '../pdf_reports.dart';

final class DashboardScreen extends StatelessWidget {
  const DashboardScreen({required this.controller, super.key});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final lowStock = controller.products.where((product) =>
        (product['qty_on_hand'] as num? ?? 0) <= (product['reorder_level'] as num? ?? 0));
    final syncFailed = controller.sync.lastError != null;
    return RefreshIndicator(
      onRefresh: controller.synchronize,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 100),
            sliver: SliverList.list(children: [
              _WelcomeHeader(controller: controller),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: () => PdfReports.printDashboard(controller),
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('طباعة التقرير اليومي'),
                ),
              ),
              const SizedBox(height: 16),
              _CapitalCard(controller: controller),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: _MetricCard(title: 'السيولة النقدية', amount: controller.cashBalance, icon: Icons.account_balance_wallet_rounded, color: const Color(0xffd99b24))),
                const SizedBox(width: 10),
                Expanded(child: _MetricCard(title: 'قيمة المخزون', amount: controller.inventoryValue, icon: Icons.inventory_2_rounded, color: const Color(0xff536cce))),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _MetricCard(title: 'مستحقات الزبائن', amount: controller.receivables, icon: Icons.people_alt_rounded, color: const Color(0xffd48632))),
                const SizedBox(width: 10),
                Expanded(child: _MetricCard(title: 'مبيعات اليوم', amount: controller.todaySales, icon: Icons.point_of_sale_rounded, color: const Color(0xff9a62bf))),
              ]),
              const SizedBox(height: 18),
              _SectionTitle(title: 'ملخص اليوم', trailing: 'مصروف ${controller.todayExpenses.format()}'),
              const SizedBox(height: 8),
              _WeeklyOverview(controller: controller),
              const SizedBox(height: 18),
              _SectionTitle(title: 'الأصناف التي تحتاج تعبئة', trailing: '${lowStock.length} صنف'),
              const SizedBox(height: 8),
              if (lowStock.isEmpty)
                const _EmptyCard(icon: Icons.check_circle_outline, text: 'المخزون جيد، لا توجد أصناف منخفضة.')
              else
                ...lowStock.take(4).map((product) => Card(
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.inventory_2_outlined)),
                        title: Text(product['name'] as String? ?? ''),
                        subtitle: Text('المتبقي ${(product['qty_on_hand'] as num? ?? 0)} ${product['unit'] ?? 'قطعة'}'),
                        trailing: Icon(Icons.warning_amber_rounded, color: Theme.of(context).colorScheme.error),
                      ),
                    )),
              const SizedBox(height: 18),
              _SectionTitle(
                title: 'مزامنة الدفتر',
                trailing: syncFailed
                    ? 'تعذرت'
                    : controller.sync.isSyncing
                        ? 'جارٍ التحديث'
                        : controller.pending > 0
                            ? '${controller.pending} معلّق'
                            : controller.sync.isSynchronized
                                ? 'محدّث'
                                : 'لم يكتمل',
              ),
              const SizedBox(height: 8),
              Card(child: ListTile(
                leading: Icon(
                  syncFailed
                      ? Icons.cloud_off_rounded
                      : controller.sync.isSyncing || controller.pending > 0
                          ? Icons.cloud_sync_rounded
                          : Icons.cloud_done_rounded,
                  color: syncFailed
                      ? Theme.of(context).colorScheme.error
                      : Theme.of(context).colorScheme.primary,
                ),
                title: Text(
                  syncFailed
                      ? 'تعذرت مزامنة الدفتر'
                      : controller.sync.isSyncing
                          ? 'جارٍ مزامنة الدفتر'
                          : controller.pending > 0
                              ? 'التغييرات محفوظة على الجهاز'
                              : controller.sync.isSynchronized
                                  ? 'كل التغييرات متزامنة'
                                  : 'جارٍ التحقق من المزامنة',
                ),
                subtitle: Text(
                  syncFailed
                      ? controller.syncConflicts.any(
                              (item) => item['status'] == 'unresolved',
                            )
                          ? 'رُفضت عملية وحُفظ تنبيهها. افتح الإعدادات لمراجعتها.'
                          : 'بياناتك المحلية محفوظة. تحقق من الاتصال ثم أعد المزامنة.'
                      : controller.sync.isSyncing
                          ? 'جارٍ الاتصال وتحديث البيانات.'
                          : controller.pending > 0
                              ? 'ستُرسل تلقائيًا عند عودة الاتصال.'
                              : 'اسحب الشاشة للأسفل للتحديث.',
                ),
                trailing: IconButton(onPressed: controller.synchronize, icon: const Icon(Icons.sync_rounded), tooltip: 'مزامنة'),
              )),
            ]),
          ),
        ],
      ),
    );
  }
}

final class _WelcomeHeader extends StatelessWidget {
  const _WelcomeHeader({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final background = controller.settings['background_url'] as String?;
    return Container(
      constraints: const BoxConstraints(minHeight: 124),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary,
        borderRadius: BorderRadius.circular(26),
        image: background == null || background.isEmpty
            ? null
            : DecorationImage(image: NetworkImage(background), fit: BoxFit.cover, colorFilter: const ColorFilter.mode(Color(0x99000000), BlendMode.darken)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('أهلاً وسهلاً 👋', style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white70)),
        const SizedBox(height: 4),
        Text(controller.settings['store_name'] as String? ?? 'دكانة أبو فتحي', style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        Text('نظرة سريعة على حسابات محلك ومخزونك', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white70)),
      ]),
    );
  }
}

final class _CapitalCard extends StatelessWidget {
  const _CapitalCard({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) => Card(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('إجمالي رأس المال العامل', style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.onPrimaryContainer)),
              const SizedBox(height: 6),
              Text(controller.workingCapital.format(), style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.onPrimaryContainer)),
              const SizedBox(height: 4),
              Text('سيولة + مخزون بسعر التكلفة + مستحقات', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onPrimaryContainer.withValues(alpha: .72))),
            ])),
            Container(width: 54, height: 54, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .72), borderRadius: BorderRadius.circular(18)), child: Icon(Icons.insights_rounded, color: Theme.of(context).colorScheme.primary, size: 30)),
          ]),
        ),
      );
}

final class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.title, required this.amount, required this.icon, required this.color});
  final String title;
  final Money amount;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 36, height: 36, decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: color, size: 20)),
            const SizedBox(height: 10),
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Colors.blueGrey)),
            const SizedBox(height: 3),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(amount.format(), maxLines: 1, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
          ]),
        ),
      );
}

final class _WeeklyOverview extends StatelessWidget {
  const _WeeklyOverview({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final bars = List<double>.filled(7, 0);
    final today = DateTime.now();
    final voidedTransactionIds = controller.transactions
        .where((row) => row['voided'] == true)
        .map((row) => row['id'])
        .toSet();
    for (final item in controller.saleItems) {
      if (voidedTransactionIds.contains(item['transaction_id'])) continue;
      final date = DateTime.tryParse(item['created_at'] as String? ?? '');
      if (date == null) continue;
      final difference = DateTime(today.year, today.month, today.day).difference(DateTime(date.year, date.month, date.day)).inDays;
      if (difference >= 0 && difference < 7) {
        bars[6 - difference] += ((item['unit_price'] as num) * (item['quantity'] as num)).toDouble();
      }
    }
    return Card(child: Padding(padding: const EdgeInsets.fromLTRB(12, 14, 12, 10), child: SizedBox(height: 126, child: CustomPaint(painter: _BarsPainter(bars, Theme.of(context).colorScheme.primary), child: const SizedBox.expand()))));
  }
}

final class _BarsPainter extends CustomPainter {
  const _BarsPainter(this.values, this.color);
  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final maxValue = math.max(1.0, values.fold<double>(0, (max, value) => value > max ? value : max));
    final grid = Paint()..color = const Color(0xffe9efed)..strokeWidth = 1;
    final barPaint = Paint()..color = color..style = PaintingStyle.fill;
    for (var line = 0; line < 3; line++) {
      final y = 14 + line * (size.height - 34) / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    const gap = 10.0;
    final barWidth = (size.width - gap * 8) / 7;
    for (var index = 0; index < values.length; index++) {
      final height = (values[index] / maxValue) * (size.height - 42);
      final left = gap + index * (barWidth + gap);
      final top = size.height - 20 - height;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(left, top, barWidth, height.clamp(3, size.height - 38).toDouble()), const Radius.circular(7)), barPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _BarsPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}

final class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.trailing});
  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
        Text(trailing, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Colors.blueGrey)),
      ]);
}

final class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [Icon(icon, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 10), Expanded(child: Text(text))])));
}
