// ignore: deprecated_member_use
import 'package:flutter/material.dart';

class FinanceLoadingSkeleton extends StatelessWidget {
  const FinanceLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Scaffold(
      key: const ValueKey('finance-startup-skeleton'),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SkeletonBlock(width: 76, height: 16, color: color),
            const SizedBox(height: 5),
            _SkeletonBlock(width: 130, height: 9, color: color),
          ],
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF173F35),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SkeletonBlock(
                    width: 82,
                    height: 10,
                    color: Colors.white.withValues(alpha: .24),
                  ),
                  const SizedBox(height: 12),
                  _SkeletonBlock(
                    width: 176,
                    height: 28,
                    color: Colors.white.withValues(alpha: .32),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: _SkeletonBlock(
                          width: double.infinity,
                          height: 34,
                          color: Colors.white.withValues(alpha: .2),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _SkeletonBlock(
                          width: double.infinity,
                          height: 34,
                          color: Colors.white.withValues(alpha: .2),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SkeletonBlock(width: 148, height: 16, color: color),
                  const SizedBox(height: 18),
                  Center(
                    child: Container(
                      width: 178,
                      height: 178,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      _SkeletonBlock(width: 92, height: 24, color: color),
                      const SizedBox(width: 8),
                      _SkeletonBlock(width: 110, height: 24, color: color),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            _SkeletonBlock(width: 138, height: 18, color: color),
            const SizedBox(height: 12),
            for (var index = 0; index < 3; index++) ...[
              Container(
                height: 82,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SkeletonBlock(width: 132, height: 13, color: color),
                          const SizedBox(height: 8),
                          _SkeletonBlock(width: 96, height: 10, color: color),
                        ],
                      ),
                    ),
                    _SkeletonBlock(width: 62, height: 14, color: color),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var index = 0; index < 3; index++)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    const SizedBox(height: 5),
                    _SkeletonBlock(width: 42, height: 8, color: color),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({
    required this.width,
    required this.height,
    required this.color,
  });

  final double width;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      );
}
