// ignore: deprecated_member_use
import 'package:flutter/material.dart';

class CategoryIconOption {
  const CategoryIconOption(this.key, this.label, this.icon);

  final String key;
  final String label;
  final IconData icon;
}

const _emojiIconPrefix = 'emoji:';

String? emojiFromCategoryIconKey(String key) => key.startsWith(_emojiIconPrefix)
    ? key.substring(_emojiIconPrefix.length)
    : null;

String categoryIconKeyForEmoji(String emoji) =>
    '$_emojiIconPrefix${emoji.trim()}';

const categoryIconPack = <CategoryIconOption>[
  CategoryIconOption('category', 'Category', Icons.category_outlined),
  CategoryIconOption('payments', 'Payments', Icons.payments_outlined),
  CategoryIconOption('food', 'Food', Icons.restaurant_outlined),
  CategoryIconOption('groceries', 'Groceries', Icons.shopping_cart_outlined),
  CategoryIconOption('coffee', 'Coffee', Icons.coffee_outlined),
  CategoryIconOption('home', 'Home', Icons.home_outlined),
  CategoryIconOption('utilities', 'Utilities', Icons.bolt_outlined),
  CategoryIconOption('water', 'Water', Icons.water_drop_outlined),
  CategoryIconOption('transport', 'Transport', Icons.directions_car_outlined),
  CategoryIconOption('travel', 'Travel', Icons.flight_takeoff_outlined),
  CategoryIconOption('shopping', 'Shopping', Icons.shopping_bag_outlined),
  CategoryIconOption('health', 'Health', Icons.medical_services_outlined),
  CategoryIconOption('fitness', 'Fitness', Icons.fitness_center_outlined),
  CategoryIconOption('education', 'Education', Icons.school_outlined),
  CategoryIconOption('entertainment', 'Entertainment', Icons.movie_outlined),
  CategoryIconOption('work', 'Work', Icons.work_outline),
  CategoryIconOption('technology', 'Technology', Icons.computer_outlined),
  CategoryIconOption('gift', 'Gift', Icons.card_giftcard_outlined),
  CategoryIconOption('investment', 'Investment', Icons.trending_up_outlined),
  CategoryIconOption('pets', 'Pets', Icons.pets_outlined),
  CategoryIconOption('family', 'Family', Icons.people_outline),
  CategoryIconOption('fuel', 'Fuel', Icons.local_gas_station_outlined),
  CategoryIconOption('phone', 'Phone', Icons.phone_android_outlined),
  CategoryIconOption('games', 'Games', Icons.sports_esports_outlined),
  CategoryIconOption('receipt', 'Receipt', Icons.receipt_long_outlined),
  CategoryIconOption('celebration', 'Celebration', Icons.celebration_outlined),
];

IconData categoryIconData(String key) {
  for (final option in categoryIconPack) {
    if (option.key == key) return option.icon;
  }
  return Icons.category_outlined;
}

class CategoryIconView extends StatelessWidget {
  const CategoryIconView({
    required this.iconKey,
    this.size = 24,
    this.color,
    super.key,
  });

  final String iconKey;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final emoji = emojiFromCategoryIconKey(iconKey);
    if (emoji != null) {
      return Text(
        emoji,
        style: TextStyle(fontSize: size, height: 1, color: color),
      );
    }
    return Icon(categoryIconData(iconKey), size: size, color: color);
  }
}

String categoryIconLabel(String key) {
  final emoji = emojiFromCategoryIconKey(key);
  if (emoji != null) return emoji;
  for (final option in categoryIconPack) {
    if (option.key == key) return option.label;
  }
  return 'Category';
}

Future<String?> showCategoryIconPicker(
  BuildContext context, {
  required String selectedKey,
}) =>
    showDialog<String>(
      context: context,
      builder: (context) => _CategoryIconPickerDialog(
        selectedKey: selectedKey,
      ),
    );

enum _IconPickerTab { material, emoji }

class _CategoryIconPickerDialog extends StatefulWidget {
  const _CategoryIconPickerDialog({required this.selectedKey});

  final String selectedKey;

  @override
  State<_CategoryIconPickerDialog> createState() =>
      _CategoryIconPickerDialogState();
}

class _CategoryIconPickerDialogState extends State<_CategoryIconPickerDialog> {
  late _IconPickerTab _tab =
      emojiFromCategoryIconKey(widget.selectedKey) == null
          ? _IconPickerTab.material
          : _IconPickerTab.emoji;
  late final TextEditingController _emojiController = TextEditingController(
    text: emojiFromCategoryIconKey(widget.selectedKey) ?? '',
  );

  @override
  void dispose() {
    _emojiController.dispose();
    super.dispose();
  }

  void _useEmoji() {
    final emoji = _emojiController.text.trim();
    if (emoji.isNotEmpty) {
      FocusScope.of(context).unfocus();
      Navigator.pop(context, categoryIconKeyForEmoji(emoji));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Choose an icon'),
        content: SizedBox(
          width: 340,
          height: 370,
          child: Column(
            children: [
              SegmentedButton<_IconPickerTab>(
                segments: const [
                  ButtonSegment(
                    value: _IconPickerTab.material,
                    label: Text('Icons'),
                    icon: Icon(Icons.category_outlined),
                  ),
                  ButtonSegment(
                    value: _IconPickerTab.emoji,
                    label: Text('Emoji'),
                    icon: Icon(Icons.emoji_emotions_outlined),
                  ),
                ],
                selected: {_tab},
                onSelectionChanged: (selection) =>
                    setState(() => _tab = selection.first),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _tab == _IconPickerTab.material
                    ? _buildMaterialIcons(context)
                    : _buildEmojiInput(context),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      );

  Widget _buildMaterialIcons(BuildContext context) => GridView.builder(
        itemCount: categoryIconPack.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
        ),
        itemBuilder: (context, index) {
          final option = categoryIconPack[index];
          final selected = option.key == widget.selectedKey;
          return Semantics(
            button: true,
            selected: selected,
            label: option.label,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => Navigator.pop(context, option.key),
              child: Container(
                decoration: BoxDecoration(
                  color: selected
                      ? Theme.of(context).colorScheme.secondaryContainer
                      : Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selected
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(option.icon, size: 23),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Text(
                        option.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );

  Widget _buildEmojiInput(BuildContext context) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (_emojiController.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: CategoryIconView(
                iconKey: categoryIconKeyForEmoji(_emojiController.text),
                size: 42,
              ),
            ),
          TextField(
            key: const ValueKey('category-icon-emoji-input'),
            controller: _emojiController,
            autofocus: true,
            maxLength: 4,
            textAlign: TextAlign.center,
            decoration: const InputDecoration(
              labelText: 'Emoji',
              hintText: 'Tap the emoji key on your keyboard',
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _useEmoji(),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _emojiController.text.trim().isEmpty ? null : _useEmoji,
            icon: const Icon(Icons.check),
            label: const Text('Use emoji'),
          ),
        ],
      );
}
