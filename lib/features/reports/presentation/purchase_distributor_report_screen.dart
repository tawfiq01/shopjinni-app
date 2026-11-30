import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/reports_providers.dart';
import '../data/reports_repository.dart';
import '../models/report_models.dart';

class PurchaseDistributorReportScreen extends ConsumerStatefulWidget {
  const PurchaseDistributorReportScreen({super.key});

  @override
  ConsumerState<PurchaseDistributorReportScreen> createState() =>
      _PurchaseDistributorReportScreenState();
}

class _PurchaseDistributorReportScreenState extends ConsumerState<PurchaseDistributorReportScreen> {
  bool _downloadingExcel = false;
  bool _downloadingPdf = false;
  int? _distributorFilter;

  Future<void> _pickDateRange() async {
    final current = ref.read(distributorPurchasesDateRangeProvider);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: current,
    );
    if (picked != null) {
      ref.read(distributorPurchasesDateRangeProvider.notifier).set(picked);
    }
  }

  Future<void> _downloadExcel(DistributorWisePurchaseReport report) async {
    setState(() => _downloadingExcel = true);
    try {
      final range = ref.read(distributorPurchasesDateRangeProvider);
      final bytes = await ref.read(reportsRepositoryProvider).exportDistributorWisePurchasesExcel(
            from: range?.start,
            to: range?.end,
          );
      await FileSaver.instance.saveFile(
        name: 'purchases-by-distributor_${report.from}_to_${report.to}',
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

  Future<void> _downloadPdf(DistributorWisePurchaseReport report) async {
    setState(() => _downloadingPdf = true);
    try {
      final range = ref.read(distributorPurchasesDateRangeProvider);
      final bytes = await ref.read(reportsRepositoryProvider).exportDistributorWisePurchasesPdf(
            from: range?.start,
            to: range?.end,
          );
      await FileSaver.instance.saveFile(
        name: 'purchases-by-distributor_${report.from}_to_${report.to}',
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
    final reportAsync = ref.watch(distributorWisePurchasesProvider);
    final range = ref.watch(distributorPurchasesDateRangeProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Purchase Report by Distributor'),
        actions: [
          reportAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
            data: (report) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: _downloadingExcel
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.grid_on_outlined),
                  tooltip: 'Download as Excel',
                  onPressed: _downloadingExcel ? null : () => _downloadExcel(report),
                ),
                IconButton(
                  icon: _downloadingPdf
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.picture_as_pdf_outlined),
                  tooltip: 'Download as PDF',
                  onPressed: _downloadingPdf ? null : () => _downloadPdf(report),
                ),
              ],
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.date_range_outlined),
              label: Text(
                range == null
                    ? 'Last 30 days (tap to change)'
                    : '${_fmt(range.start)} to ${_fmt(range.end)}',
              ),
              onPressed: _pickDateRange,
            ),
          ),
          Expanded(
            child: reportAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Failed to load purchase report: $err')),
              data: (report) {
                if (report.distributors.isEmpty) {
                  return const Center(child: Text('No purchases in this range.'));
                }

                final sortedDistributors = report.distributors.toList()
                  ..sort((a, b) => a.distributorName.compareTo(b.distributorName));

                final filteredGroups = _distributorFilter == null
                    ? report.distributors
                    : report.distributors.where((d) => d.distributorId == _distributorFilter).toList();

                final summaryInvoiceCount = _distributorFilter == null
                    ? report.invoiceCount
                    : filteredGroups.fold<int>(0, (sum, d) => sum + d.invoiceCount);
                final summaryTotalPurchases = _distributorFilter == null
                    ? report.totalPurchases
                    : filteredGroups.fold<double>(0, (sum, d) => sum + d.totalPurchases);
                final summaryTotalDiscount = _distributorFilter == null
                    ? report.totalDiscount
                    : filteredGroups.fold<double>(0, (sum, d) => sum + d.totalDiscount);
                final summaryTotalDue = _distributorFilter == null
                    ? report.totalDue
                    : filteredGroups.fold<double>(0, (sum, d) => sum + d.totalDue);

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    DropdownButtonFormField<int?>(
                      initialValue: _distributorFilter,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Distributor',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<int?>(value: null, child: Text('All distributors')),
                        ...sortedDistributors.map(
                          (d) => DropdownMenuItem<int?>(value: d.distributorId, child: Text(d.distributorName)),
                        ),
                      ],
                      onChanged: (value) => setState(() => _distributorFilter = value),
                    ),
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${report.from} to ${report.to}',
                                style: Theme.of(context).textTheme.labelLarge),
                            const SizedBox(height: 8),
                            _row('Invoices', '$summaryInvoiceCount'),
                            _row('Total Purchases', summaryTotalPurchases.toStringAsFixed(2)),
                            if (summaryTotalDiscount > 0)
                              _row('Total Discount', summaryTotalDiscount.toStringAsFixed(2)),
                            _row('Total Due', summaryTotalDue.toStringAsFixed(2), bold: true),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (filteredGroups.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(child: Text('No purchases for this distributor in this range.')),
                      ),
                    for (final distributor in filteredGroups) ...[
                      ListTile(
                        title: Text(distributor.distributorName,
                            style: Theme.of(context).textTheme.titleMedium),
                        subtitle: Text(
                            '${distributor.invoiceCount} invoice(s) · ${distributor.totalQuantity} unit(s)'
                            '${distributor.totalDiscount > 0 ? ' · discount ${distributor.totalDiscount.toStringAsFixed(2)}' : ''}'),
                        trailing: Text(
                          'Total: ${distributor.totalPurchases.toStringAsFixed(2)}'
                          '${distributor.totalDue > 0 ? '\nDue: ${distributor.totalDue.toStringAsFixed(2)}' : ''}',
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        isThreeLine: distributor.totalDue > 0,
                      ),
                      for (final invoice in distributor.invoices) ...[
                        Padding(
                          padding: const EdgeInsets.only(left: 16),
                          child: ListTile(
                            dense: true,
                            title: Text('${invoice.invoiceNumber} · ${invoice.purchaseDate}'),
                            subtitle: Text('${invoice.quantity} unit(s)'
                                '${invoice.discount > 0 ? ' · discount ${invoice.discount.toStringAsFixed(2)}' : ''}'
                                '${invoice.dueAmount > 0 ? ' · due ${invoice.dueAmount.toStringAsFixed(2)}' : ''}'),
                            trailing: Text(invoice.total.toStringAsFixed(2)),
                          ),
                        ),
                        for (final item in invoice.items)
                          Padding(
                            padding: const EdgeInsets.only(left: 32),
                            child: ListTile(
                              dense: true,
                              title: Text(item.displayName, style: Theme.of(context).textTheme.bodySmall),
                              subtitle: Text('${item.quantity} × ${item.unitCost.toStringAsFixed(2)}'
                                  '${item.discount > 0 ? ' · discount ${item.discount.toStringAsFixed(2)}' : ''}'),
                              trailing: Text(item.lineTotal.toStringAsFixed(2)),
                            ),
                          ),
                      ],
                      const Divider(height: 24),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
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

  String _fmt(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
