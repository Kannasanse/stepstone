import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/finance_data.dart';

class ImageAttachmentThumbnail extends StatelessWidget {
  const ImageAttachmentThumbnail({
    required this.attachment,
    this.width = 96,
    this.height = 72,
    this.onRemove,
    super.key,
  });

  final AttachmentRef attachment;
  final double width;
  final double height;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          Semantics(
            button: true,
            label: 'Preview image attachment ${attachment.name}',
            child: InkWell(
              key: ValueKey('attachment-image-preview-${attachment.path}'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => showImageAttachmentPreview(context, attachment),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  File(attachment.path),
                  width: width,
                  height: height,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Container(
                    width: width,
                    height: height,
                    color:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (onRemove != null)
            Positioned(
              top: 2,
              right: 2,
              child: IconButton.filledTonal(
                tooltip: 'Remove attachment',
                visualDensity: VisualDensity.compact,
                constraints:
                    const BoxConstraints.tightFor(width: 30, height: 30),
                padding: EdgeInsets.zero,
                onPressed: onRemove,
                icon: const Icon(Icons.close, size: 16),
              ),
            ),
        ],
      );
}

void showImageAttachmentPreview(
  BuildContext context,
  AttachmentRef attachment,
) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              child: Center(
                child: Image.file(
                  File(attachment.path),
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white70,
                    size: 48,
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: IconButton(
                key: const ValueKey('close-image-preview'),
                tooltip: 'Close image preview',
                onPressed: () => Navigator.of(dialogContext).pop(),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
