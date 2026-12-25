// ignore: deprecated_member_use
import 'package:flutter/material.dart';

class AiResponseContent extends StatelessWidget {
  const AiResponseContent({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blocks = _parseBlocks(text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final block in blocks)
          switch (block.kind) {
            _BlockKind.heading => Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 6),
                child: Text(
                  block.text,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            _BlockKind.bullet => Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 7, right: 10),
                      child: Icon(
                        Icons.circle,
                        size: 7,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    Expanded(child: _richText(block.text, theme)),
                  ],
                ),
              ),
            _BlockKind.paragraph => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: _richText(block.text, theme),
              ),
          },
      ],
    );
  }

  Widget _richText(String value, ThemeData theme) {
    final baseStyle = theme.textTheme.bodyMedium?.copyWith(height: 1.5) ??
        const TextStyle(fontSize: 14, height: 1.5);
    final spans = <InlineSpan>[];
    final markdownPattern = RegExp(r'\*\*([^*]+)\*\*|`([^`]+)`|\*([^*]+)\*');
    var cursor = 0;
    for (final match in markdownPattern.allMatches(value)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: value.substring(cursor, match.start)));
      }
      if (match.group(1) != null) {
        spans.add(
          TextSpan(
            text: match.group(1),
            style: TextStyle(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.w800,
            ),
          ),
        );
      } else if (match.group(2) != null) {
        spans.add(
          TextSpan(
            text: match.group(2),
            style: TextStyle(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: match.group(3),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < value.length) {
      spans.add(TextSpan(text: value.substring(cursor)));
    }
    return Text.rich(
      TextSpan(style: baseStyle, children: spans),
    );
  }
}

enum _BlockKind { heading, bullet, paragraph }

class _ResponseBlock {
  const _ResponseBlock(this.kind, this.text);

  final _BlockKind kind;
  final String text;
}

List<_ResponseBlock> _parseBlocks(String source) {
  final blocks = <_ResponseBlock>[];
  final paragraphLines = <String>[];

  void flushParagraph() {
    if (paragraphLines.isNotEmpty) {
      blocks.add(
        _ResponseBlock(_BlockKind.paragraph, paragraphLines.join(' ')),
      );
      paragraphLines.clear();
    }
  }

  for (final rawLine in source.split(RegExp(r'\r?\n'))) {
    final line = rawLine.trim();
    if (line.isEmpty || RegExp(r'^-{3,}$').hasMatch(line)) {
      flushParagraph();
      continue;
    }

    final heading = RegExp(r'^#{1,3}\s+(.+)$').firstMatch(line);
    if (heading != null) {
      flushParagraph();
      blocks.add(_ResponseBlock(_BlockKind.heading, heading.group(1)!));
      continue;
    }

    final bullet = RegExp(r'^(?:[-*•]|\d+[.)])\s+(.+)$').firstMatch(line);
    if (bullet != null) {
      flushParagraph();
      blocks.add(_ResponseBlock(_BlockKind.bullet, bullet.group(1)!));
      continue;
    }

    paragraphLines.add(line);
  }
  flushParagraph();
  return blocks;
}
