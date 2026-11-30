import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/reports_providers.dart';
import '../data/reports_repository.dart';
import '../models/report_models.dart';

class SalesDetailReportScreen extends ConsumerStatefulWidget {
  const SalesDetailReportScreen({super.key});

  @override
  ConsumerState<SalesDetailReportScreen> createState() => _SalesDetailReportScreenState();
}

class _SalesDetailReportScreenState extends ConsumerState<SalesDetailReportScreen> {
  bool _downloadingExcel = false;
  bool _downloadingPdf = false;
  int? _categoryFilter;

  Future<void> _pickDateRange() async {
    final current = ref.read(salesDetailsDateRangeProvider);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: current,
    );
    if (picked != null) {
      ref.read(salesDetailsDateRangeProvider.notifier).set(picked);
    }
  }

  Future<void> _downloadExcel(SalesDetailReport report) async {
    setState(() => _downloadingExcel = true);
    try {
      final range = ref.read(salesDetailsDateRangeProvider);
      final bytes = await ref.read(reportsRepositoryProvider).exportSalesDetails(
            from: range?.start,
            to: range?.end,
          );
      await FileSaver.instance.saveFile(
        name: 'sales-details_${report.from}_to_${report.to}',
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

  Future<void> _downloadPdf(SalesDetailReport report) async {
    setState(() => _downloadingPdf = true);
    try {
      final range = ref.read(salesDetailsDateRangeProvider);
      final bytes = await ref.read(reportsRepositoryProvider).exportSalesDetailsPdf(
            from: range?.start,
            to: range?.end,
          );
      await FileSaver.instance.saveFile(
        name: 'sales-details_${report.from}_to_${report.to}',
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
    final reportAsync = ref.watch(salesDetailsReportProvider);
    final range = ref.watch(salesDetailsDateRangeProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sales Details Report'),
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
              error: (err, _) => Center(child: Text('Failed to load sales details: $err')),
              data: (report) {
                if (report.rows.isEmpty) {
                  return const Center(child: Text('No sales in this range.'));
                }

                final categories = <int, String>{};
                for (final row in report.rows) {
                  if (row.categoryId != null) {
                    categories[row.categoryId!] = row.categoryName ?? 'Unknown';
                  }
                }
                final sortedCategories = categories.entries.toList()
                  ..sort((a, b) => a.value.compareTo(b.value));

                final filteredRows = _categoryFilter == null
                    ? report.rows
                    : report.rows.where((row) => row.categoryId == _categoryFilter).toList();
                final filteredQuantity = filteredRows.fold<int>(0, (sum, row) => sum + row.quantity);
                final filteredTotal = filteredRows.fold<double>(0, (sum, row) => sum + row.lineTotal);
                final filteredProfit = filteredRows.any((row) => row.profit != null)
                    ? filteredRows.fold<double>(0, (sum, row) => sum + (row.profit ?? 0))
                    : null;

                return Column(
                  children: [
                    if (sortedCategories.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: DropdownButtonFormField<int?>(
                          initialValue: _categoryFilter,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            const DropdownMenuItem<int?>(value: null, child: Text('All categories')),
                            ...sortedCategories.map(
                              (entry) => DropdownMenuItem<int?>(value: entry.key, child: Text(entry.value)),
                            ),
                          ],
                          onChanged: (value) => setState(() => _categoryFilter = value),
                        ),
                      ),
                    Container(
                      width: double.infinity,
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('$filteredQuantity unit(s) · ${filteredRows.length} line(s)'),
                          Text(
                            'Total: ${filteredTotal.toStringAsFixed(2)}'
                            '${filteredProfit != null ? ' · Profit: ${filteredProfit.toStringAsFixed(2)}' : ''}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: filteredRows.isEmpty
                          ? const Center(child: Text('No sales in this category.'))
                          : ListView.separated(
                              itemCount: filteredRows.length,
                              separatorBuilder: (context, index) => const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final row = filteredRows[index];
                                return ListTile(
                                  title: Row(
                                    children: [
                                      if (row.categoryName != null)
                                        Container(
                                          margin: const EdgeInsets.only(right: 6),
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Theme.of(context).colorScheme.secondaryContainer,
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            row.categoryName!,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: Theme.of(context).colorScheme.onSecondaryContainer,
                                            ),
                                          ),
                                        ),
                                      Expanded(
                                        child: Text(
                                          row.isDemo ? '${row.displayName} · DEMO' : row.displayName,
                                          style: TextStyle(
                                            color: row.isDemo ? Colors.red.shade700 : null,
                                            fontWeight: row.isDemo ? FontWeight.bold : null,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  subtitle: Text(
                                    '${row.invoiceNumber} · ${row.saleDate}'
                                    '${row.customer != null ? ' · ${row.customer}' : ''}'
                                    '${row.imei != null ? ' · IMEI ${row.imei}' : ''}'
                                    '\n${row.quantity} × ${row.unitPrice.toStringAsFixed(2)}'
                                    '${row.discount > 0 ? ' - ${row.discount.toStringAsFixed(2)} disc.' : ''}'
                                    '${row.profit != null ? ' · profit ${row.profit!.toStringAsFixed(2)}' : ''}',
                                  ),
                                  isThreeLine: true,
                                  trailing: Text(
                                    row.lineTotal.toStringAsFixed(2),
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _fmt(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
