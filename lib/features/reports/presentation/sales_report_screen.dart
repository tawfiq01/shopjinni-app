import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/reports_providers.dart';
import '../data/reports_repository.dart';
import '../models/report_models.dart';

class SalesReportScreen extends ConsumerStatefulWidget {
  const SalesReportScreen({super.key});

  @override
  ConsumerState<SalesReportScreen> createState() => _SalesReportScreenState();
}

class _SalesReportScreenState extends ConsumerState<SalesReportScreen> {
  final _searchController = TextEditingController();
  final Map<int, GlobalKey> _categoryKeys = {};
  final Map<int, GlobalKey> _modelKeys = {};

  int? _highlightedCategoryId;
  int? _highlightedModelId;
  bool _downloadingExcel = false;
  bool _downloadingPdf = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  GlobalKey _categoryKeyFor(int id) => _categoryKeys.putIfAbsent(id, () => GlobalKey());

  GlobalKey _modelKeyFor(int id) => _modelKeys.putIfAbsent(id, () => GlobalKey());

  void _runSearch(SalesSummary summary) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return;

    for (final category in summary.byCategory) {
      if (category.name.toLowerCase().contains(query)) {
        _jumpTo(_categoryKeyFor(category.categoryId));
        setState(() {
          _highlightedCategoryId = category.categoryId;
          _highlightedModelId = null;
        });
        _clearHighlightLater();
        return;
      }
      for (final model in category.models) {
        if (model.name.toLowerCase().contains(query)) {
          _jumpTo(_modelKeyFor(model.modelId));
          setState(() {
            _highlightedModelId = model.modelId;
            _highlightedCategoryId = null;
          });
          _clearHighlightLater();
          return;
        }
      }
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No category or model matching "${_searchController.text}".')),
    );
  }

  void _jumpTo(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final targetContext = key.currentContext;
      if (targetContext != null) {
        Scrollable.ensureVisible(
          targetContext,
          duration: const Duration(milliseconds: 300),
          alignment: 0.1,
        );
      }
    });
  }

  void _clearHighlightLater() {
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() {
          _highlightedCategoryId = null;
          _highlightedModelId = null;
        });
      }
    });
  }

  Future<void> _downloadExcel(SalesSummary summary) async {
    setState(() => _downloadingExcel = true);
    try {
      final bytes = await ref.read(reportsRepositoryProvider).exportSalesSummaryExcel();
      await FileSaver.instance.saveFile(
        name: 'sales-summary_${summary.from}_to_${summary.to}',
        bytes: Uint8List.fromList(bytes),
        fileExtension: 'xlsx',
        mimeType: MimeType.microsoftExcel,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Excel file downloaded.')));
      }
    } on ReportsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _downloadingExcel = false);
    }
  }

  Future<void> _downloadPdf(SalesSummary summary) async {
    setState(() => _downloadingPdf = true);
    try {
      final bytes = await ref.read(reportsRepositoryProvider).exportSalesSummaryPdf();
      await FileSaver.instance.saveFile(
        name: 'sales-summary_${summary.from}_to_${summary.to}',
        bytes: Uint8List.fromList(bytes),
        fileExtension: 'pdf',
        mimeType: MimeType.pdf,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('PDF file downloaded.')));
      }
    } on ReportsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _downloadingPdf = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(salesSummaryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sales Summary'),
        actions: [
          summaryAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
            data: (summary) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: _downloadingExcel
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.grid_on_outlined),
                  tooltip: 'Download as Excel',
                  onPressed: _downloadingExcel ? null : () => _downloadExcel(summary),
                ),
                IconButton(
                  icon: _downloadingPdf
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.picture_as_pdf_outlined),
                  tooltip: 'Download as PDF',
                  onPressed: _downloadingPdf ? null : () => _downloadPdf(summary),
                ),
              ],
            ),
          ),
        ],
      ),
      body: summaryAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Failed to load sales summary: $err')),
        data: (summary) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search by category or model name',
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward),
                    onPressed: () => _runSearch(summary),
                  ),
                ),
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _runSearch(summary),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${summary.from} to ${summary.to}',
                              style: Theme.of(context).textTheme.labelLarge),
                          const SizedBox(height: 8),
                          _row(context, 'Invoices', '${summary.invoiceCount}'),
                          _row(context, 'Total Sales', summary.totalSales.toStringAsFixed(2)),
                          _row(context, 'Total Discount', summary.totalDiscount.toStringAsFixed(2)),
                          _row(context, 'Total Due', summary.totalDue.toStringAsFixed(2)),
                          if (summary.totalProfit != null)
                            _row(context, 'Total Profit', summary.totalProfit!.toStringAsFixed(2), bold: true),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Daily breakdown', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (summary.byDay.isEmpty) const Text('No sales in this range.'),
                  for (final day in summary.byDay)
                    ListTile(
                      title: Text(day.date),
                      subtitle: Text('${day.count} invoice(s)'),
                      trailing: Text(day.total.toStringAsFixed(2)),
                    ),
                  const SizedBox(height: 16),
                  Text('By category', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (summary.byCategory.isEmpty) const Text('No sales in this range.'),
                  for (final category in summary.byCategory) ...[
                    Container(
                      key: _categoryKeyFor(category.categoryId),
                      color: _highlightedCategoryId == category.categoryId
                          ? Theme.of(context).colorScheme.primaryContainer
                          : null,
                      child: ListTile(
                        title: Text(category.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${category.quantity} unit(s)'),
                        trailing: Text(category.total.toStringAsFixed(2),
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                    for (final model in category.models)
                      Container(
                        key: _modelKeyFor(model.modelId),
                        color: _highlightedModelId == model.modelId
                            ? Theme.of(context).colorScheme.primaryContainer
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 16),
                          child: ListTile(
                            title: Text(model.name),
                            subtitle: Text('${model.quantity} unit(s)'),
                            trailing: Text(model.total.toStringAsFixed(2)),
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 16),
                  Text('By model', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (summary.byModel.isEmpty) const Text('No sales in this range.'),
                  for (final row in summary.byModel)
                    ListTile(
                      title: Text(row.name),
                      subtitle: Text('${row.quantity} unit(s)'),
                      trailing: Text(row.total.toStringAsFixed(2)),
                    ),
                  const SizedBox(height: 16),
                  Text('By color', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (summary.byColor.isEmpty) const Text('No sales in this range.'),
                  for (final row in summary.byColor)
                    ListTile(
                      title: Text(row.name),
                      subtitle: Text('${row.quantity} unit(s)'),
                      trailing: Text(row.total.toStringAsFixed(2)),
                    ),
                  const SizedBox(height: 16),
                  Text('By salesperson', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (summary.bySalesperson.isEmpty) const Text('No sales in this range.'),
                  for (final row in summary.bySalesperson)
                    ListTile(
                      title: Text(row.name),
                      subtitle: Text('${row.count} invoice(s)'),
                      trailing: Text(row.total.toStringAsFixed(2)),
                    ),
                  const SizedBox(height: 16),
                  Text('By customer', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (summary.byCustomer.isEmpty) const Text('No sales in this range.'),
                  for (final row in summary.byCustomer)
                    ListTile(
                      title: Text(row.name),
                      subtitle: Text('${row.count} invoice(s)'),
                      trailing: Text(row.total.toStringAsFixed(2)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(value, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
        ],
      ),
    );
  }
}
