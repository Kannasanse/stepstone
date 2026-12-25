import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/upi_payment.dart';
import '../services/upi_payment_store.dart';

class UpiAttemptLogScreen extends StatefulWidget {
  const UpiAttemptLogScreen({
    required this.store,
    this.maskAmounts = false,
    super.key,
  });

  final UpiPaymentStore store;
  final bool maskAmounts;

  @override
  State<UpiAttemptLogScreen> createState() => _UpiAttemptLogScreenState();
}

class _UpiAttemptLogScreenState extends State<UpiAttemptLogScreen> {
  late Future<List<UpiPaymentAttempt>> _attempts;

  @override
  void initState() {
    super.initState();
    _attempts = widget.store.getAll();
  }

  Future<void> _refresh() async {
    setState(() => _attempts = widget.store.getAll());
  }

  Future<void> _exportCsv() async {
    try {
      final csv = await widget.store.exportCsv();
      await FilePicker.platform.saveFile(
        dialogTitle: 'Export UPI payment attempts',
        fileName: 'talli_upi_attempts.csv',
        type: FileType.custom,
        allowedExtensions: const ['csv'],
        bytes: Uint8List.fromList(utf8.encode(csv)),
      );
    } catch (error) {
      if (mounted) {
        _showMessage('Could not export the UPI test log: $error');
      }
    }
  }

  Future<void> _editTesterDetails(UpiPaymentAttempt attempt) async {
    final appController = TextEditingController(text: attempt.upiApp ?? '');
    final noteController = TextEditingController(text: attempt.note ?? '');
    try {
      final save = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Test details'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: appController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'UPI app used',
                  hintText: 'For example, Google Pay',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Test note',
                  hintText: 'Add any error or observation',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      if (save != true) return;
      await widget.store.update(
        attempt.copyWith(
          upiApp: appController.text.trim(),
          clearUpiApp: appController.text.trim().isEmpty,
          note: noteController.text.trim(),
          clearNote: noteController.text.trim().isEmpty,
        ),
      );
      await _refresh();
    } catch (error) {
      if (mounted) _showMessage('Could not save test details: $error');
    } finally {
      appController.dispose();
      noteController.dispose();
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _statusLabel(UpiPaymentStatus status) => switch (status) {
        UpiPaymentStatus.pending => 'Pending',
        UpiPaymentStatus.success => 'Success',
        UpiPaymentStatus.failed => 'Failed',
      };

  Color _statusColor(BuildContext context, UpiPaymentStatus status) =>
      switch (status) {
        UpiPaymentStatus.pending => Theme.of(context).colorScheme.tertiary,
        UpiPaymentStatus.success => Theme.of(context).colorScheme.primary,
        UpiPaymentStatus.failed => Theme.of(context).colorScheme.error,
      };

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('UPI test log'),
          actions: [
            IconButton(
              tooltip: 'Export attempts as CSV',
              onPressed: _exportCsv,
              icon: const Icon(Icons.download_outlined),
            ),
          ],
        ),
        body: FutureBuilder<List<UpiPaymentAttempt>>(
          future: _attempts,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                  child: Text('Could not load attempts: ${snapshot.error}'));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final attempts = snapshot.data!;
            if (attempts.isEmpty) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(28),
                  child: Text(
                    'UPI payment attempts will appear here. Export this log '
                    'after testing vendor QR codes with different UPI apps.',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            final totalAmount =
                attempts.fold<double>(0, (sum, item) => sum + item.amount);
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: attempts.length,
                itemBuilder: (context, index) {
                  final attempt = attempts[index];
                  final amountLabel = widget.maskAmounts
                      ? '${(totalAmount <= 0 ? 0 : attempt.amount / totalAmount * 100).toStringAsFixed(1)}% of attempts'
                      : '₹${attempt.amount.toStringAsFixed(2)}';
                  final title = attempt.payeeName?.trim().isNotEmpty == true
                      ? attempt.payeeName!
                      : attempt.payeeVpa ?? 'UPI payment';
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: ExpansionTile(
                      key: ValueKey('upi-attempt-${attempt.id}'),
                      leading: Icon(
                        Icons.qr_code_2_rounded,
                        color: _statusColor(context, attempt.status),
                      ),
                      title: Text(title),
                      subtitle: Text(
                        '${_statusLabel(attempt.status)} · '
                        '$amountLabel · '
                        '${DateFormat('d MMM yyyy, h:mm a').format(attempt.createdAt)}',
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      children: [
                        _LogValue(label: 'UPI ID', value: attempt.payeeVpa),
                        _LogValue(
                            label: 'Merchant code',
                            value: attempt.merchantCode),
                        _LogValue(
                          label: 'Category',
                          value: '${attempt.category} / ${attempt.subcategory}',
                        ),
                        _LogValue(
                          label: 'Amount appended',
                          value: attempt.amountAppended ? 'Yes' : 'No',
                        ),
                        _LogValue(
                          label: 'Status source',
                          value: attempt.statusSource?.name,
                        ),
                        _LogValue(
                            label: 'UPI reference',
                            value: attempt.upiReference),
                        _LogValue(label: 'UPI app used', value: attempt.upiApp),
                        _LogValue(label: 'Tester note', value: attempt.note),
                        _LogValue(
                          label: 'Raw QR',
                          value: widget.maskAmounts
                              ? 'Hidden while amount masking is enabled.'
                              : attempt.rawQr,
                        ),
                        _LogValue(
                          label: 'Raw response',
                          value: widget.maskAmounts
                              ? 'Hidden while amount masking is enabled.'
                              : attempt.rawResponse,
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () => _editTesterDetails(attempt),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Add app or note'),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        ),
      );
}

class _LogValue extends StatelessWidget {
  const _LogValue({required this.label, required this.value});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    if (value == null || value!.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 2),
          SelectableText(value!),
        ],
      ),
    );
  }
}
