// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../services/gemini_ai_service.dart';

class GeminiSettingsScreen extends StatefulWidget {
  const GeminiSettingsScreen({required this.service, super.key});

  final GeminiAiService service;

  @override
  State<GeminiSettingsScreen> createState() => _GeminiSettingsScreenState();
}

class _GeminiSettingsScreenState extends State<GeminiSettingsScreen> {
  final _apiKeyController = TextEditingController();
  final _modelController = TextEditingController(text: defaultGeminiModel);
  bool _isConfigured = false;
  bool _loading = true;
  bool _validating = false;
  bool _obscureKey = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadSavedSettings();
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedSettings() async {
    try {
      final configured = await widget.service.hasValidatedApiKey();
      final model = await widget.service.savedModel();
      if (!mounted) return;
      setState(() {
        _isConfigured = configured;
        _modelController.text = model;
        _loading = false;
      });
    } on GeminiAiException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Secure key storage is unavailable on this device.';
        _loading = false;
      });
    }
  }

  Future<void> _validateAndSave() async {
    setState(() {
      _validating = true;
      _errorMessage = null;
    });
    try {
      await widget.service.validateAndSaveApiKey(
        apiKey: _apiKeyController.text,
        model: _modelController.text,
      );
      if (!mounted) return;
      _apiKeyController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gemini API key validated and saved.')),
      );
      Navigator.of(context).pop(true);
    } on GeminiAiException catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorMessage =
            'Could not validate the key. Check your connection and try again.',
      );
    } finally {
      if (mounted) setState(() => _validating = false);
    }
  }

  Future<void> _removeKey() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove Gemini API key?'),
        content: const Text(
          'Spend analyser will be disabled until another key is validated.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove key'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.service.removeCredentials();
      if (!mounted) return;
      _apiKeyController.clear();
      Navigator.of(context).pop(false);
    } on GeminiAiException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage = 'Could not remove the key from secure storage.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Gemini AI settings')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.auto_awesome_rounded,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Google Gemini',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (_isConfigured)
                                const Chip(
                                  label: Text('Key validated'),
                                  avatar: Icon(
                                    Icons.verified_rounded,
                                    size: 18,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Enter your Gemini API key. The key is kept in this device’s secure storage and is saved only after validation.',
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            key: const ValueKey('gemini-api-key'),
                            controller: _apiKeyController,
                            obscureText: _obscureKey,
                            autocorrect: false,
                            enableSuggestions: false,
                            decoration: InputDecoration(
                              labelText: 'Gemini API key',
                              hintText: _isConfigured
                                  ? 'Enter a replacement key'
                                  : 'Paste your API key',
                              suffixIcon: IconButton(
                                tooltip: _obscureKey
                                    ? 'Show API key'
                                    : 'Hide API key',
                                onPressed: () => setState(
                                  () => _obscureKey = !_obscureKey,
                                ),
                                icon: Icon(
                                  _obscureKey
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const ValueKey('gemini-model'),
                            controller: _modelController,
                            autocorrect: false,
                            decoration: const InputDecoration(
                              labelText: 'Gemini model',
                              helperText:
                                  'Use a Gemini model that supports generateContent.',
                            ),
                          ),
                          if (_errorMessage != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _errorMessage!,
                              key: const ValueKey('gemini-settings-error'),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              key: const ValueKey('validate-gemini-api-key'),
                              onPressed: _validating ? null : _validateAndSave,
                              icon: _validating
                                  ? const SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.verified_outlined),
                              label: Text(
                                _validating
                                    ? 'Validating…'
                                    : 'Validate and save key',
                              ),
                            ),
                          ),
                          if (_isConfigured) ...[
                            const SizedBox(height: 4),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: _validating ? null : _removeKey,
                                child: const Text('Remove key'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'What is sent for analysis',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSecondaryContainer,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Only monthly expense totals and anonymous groups from built-in everyday categories are sent to Gemini, and only when you tap Analyze. Income, loans, investments, custom categories, transaction descriptions, names, IDs, exact dates, and attachments are excluded. Google’s API usage and billing terms apply.',
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSecondaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      );
}
