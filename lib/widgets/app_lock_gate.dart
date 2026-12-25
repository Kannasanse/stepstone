import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../services/app_lock_service.dart';

class AppLockGate extends StatefulWidget {
  const AppLockGate({
    required this.enabled,
    required this.service,
    required this.child,
    super.key,
  });

  final bool enabled;
  final AppLockService service;
  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  late bool _unlocked = !widget.enabled;
  bool _authenticating = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_authenticate());
      });
    }
  }

  @override
  void didUpdateWidget(covariant AppLockGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled == widget.enabled) return;
    if (!widget.enabled) {
      setState(() {
        _unlocked = true;
        _message = null;
      });
    } else {
      setState(() {
        _unlocked = false;
        _message = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_authenticate());
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.enabled) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      if (_unlocked) setState(() => _unlocked = false);
    } else if (state == AppLifecycleState.resumed && !_unlocked) {
      unawaited(_authenticate());
    }
  }

  Future<void> _authenticate() async {
    if (!widget.enabled || _unlocked || _authenticating) return;
    setState(() {
      _authenticating = true;
      _message = null;
    });
    try {
      final authenticated = await widget.service.authenticate();
      if (!mounted) return;
      setState(() {
        _unlocked = authenticated;
        _message = authenticated
            ? null
            : 'Authentication was canceled. Try again to unlock.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = 'Could not authenticate: $error';
      });
    } finally {
      if (mounted) setState(() => _authenticating = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          Positioned.fill(
            child: Visibility(
              visible: _unlocked,
              maintainState: true,
              child: widget.child,
            ),
          ),
          if (!_unlocked)
            Positioned.fill(
              child: Scaffold(
                body: SafeArea(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 56,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Talli is locked',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Unlock with your device fingerprint, face, PIN, '
                            'pattern, or password.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                          if (_message != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _message!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            onPressed: _authenticating ? null : _authenticate,
                            icon: _authenticating
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.fingerprint),
                            label: Text(
                              _authenticating ? 'Authenticating…' : 'Unlock',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
}
