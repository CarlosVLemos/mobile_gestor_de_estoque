import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/theme/app_decorations.dart';
import '../../../../app/theme/app_icons.dart';
import '../../../../app/theme/app_spacing.dart';

class CatalogFilterBar extends StatefulWidget {
  const CatalogFilterBar({
    super.key,
    required this.searchValue,
    required this.categories,
    required this.selectedCategory,
    required this.onSearchChanged,
    required this.onCategorySelected,
  });

  final String searchValue;
  final List<String> categories;
  final String selectedCategory;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onCategorySelected;

  @override
  State<CatalogFilterBar> createState() => _CatalogFilterBarState();
}

class _CatalogFilterBarState extends State<CatalogFilterBar> {
  static const _searchDelay = Duration(milliseconds: 250);

  late final TextEditingController _searchController;
  Timer? _pendingSearch;
  late String _lastSubmitted;

  void _scheduleSearch(String value) {
    _pendingSearch?.cancel();
    if (value.isEmpty) {
      _submitSearch(value);
    } else {
      _pendingSearch = Timer(_searchDelay, () => _submitSearch(value));
    }
  }

  void _submitSearch(String value) {
    _pendingSearch?.cancel();
    _pendingSearch = null;
    if (value == _lastSubmitted) return;
    _lastSubmitted = value;
    widget.onSearchChanged(value);
  }

  @override
  void initState() {
    super.initState();
    _lastSubmitted = widget.searchValue;
    _searchController = TextEditingController(text: widget.searchValue);
  }

  @override
  void didUpdateWidget(covariant CatalogFilterBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchValue != widget.searchValue) {
      _lastSubmitted = widget.searchValue;
      _pendingSearch?.cancel();
      _pendingSearch = null;
    }
    if (oldWidget.searchValue != widget.searchValue &&
        _searchController.text != widget.searchValue) {
      _searchController.value = TextEditingValue(
        text: widget.searchValue,
        selection: TextSelection.collapsed(offset: widget.searchValue.length),
      );
    }
  }

  @override
  void dispose() {
    _pendingSearch?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: AppDecorations.glassSurface(context),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: _searchController,
              onChanged: _scheduleSearch,
              onFieldSubmitted: _submitSearch,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                prefixIcon: const Icon(AppIcons.search),
                labelText: 'Buscar produtos',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                hintText: 'Nome, marca ou SKU',
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _searchController,
                  builder: (context, value, _) => value.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: 'Limpar busca',
                          icon: const Icon(AppIcons.close),
                          onPressed: () {
                            _searchController.clear();
                            _submitSearch('');
                          },
                        ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final category in widget.categories) ...[
                    ChoiceChip(
                      label: Text(category),
                      selected: category == widget.selectedCategory,
                      onSelected: (_) => widget.onCategorySelected(category),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
