import 'package:flutter/material.dart';

import 'package:chat_frontend/l10n/app_localizations.dart';

class GlobalSearchFileTypeDropdown extends StatelessWidget {
  const GlobalSearchFileTypeDropdown({
    super.key,
    required this.layerLink,
    required this.selectedType,
    required this.onSelected,
    required this.onClose,
  });

  final LayerLink layerLink;
  final String? selectedType;
  final ValueChanged<String?> onSelected;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final items = [
      _FileTypeItemData(
        type: 'pdf',
        label: 'PDF',
        icon: Icons.picture_as_pdf,
        iconColor: const Color(0xFFE53935), // Màu đỏ PDF
      ),
      _FileTypeItemData(
        type: 'word',
        label: 'Word',
        icon: Icons.description,
        iconColor: const Color(0xFF1E88E5), // Màu xanh lam Word
      ),
      _FileTypeItemData(
        type: 'powerpoint',
        label: 'PowerPoint',
        icon: Icons.slideshow,
        iconColor: const Color(0xFFF4511E), // Màu cam PowerPoint
      ),
      _FileTypeItemData(
        type: 'excel',
        label: 'Excel',
        icon: Icons.table_chart,
        iconColor: const Color(0xFF43A047), // Màu xanh lá Excel
      ),
    ];

    return Stack(
      children: [
        // Opaque overlay to capture tap outside
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onClose,
          ),
        ),
        CompositedTransformFollower(
          link: layerLink,
          showWhenUnlinked: false,
          offset: const Offset(0, 6),
          targetAnchor: Alignment.bottomLeft,
          followerAnchor: Alignment.topLeft,
          child: Material(
            elevation: 8,
            shadowColor: Colors.black26,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 180,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE4E6EB)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (selectedType != null) ...[
                    InkWell(
                      mouseCursor: WidgetStateMouseCursor.clickable,
                      onTap: () => onSelected(null),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.clear_all,
                              size: 16,
                              color: Color(0xFF757575),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                AppLocalizations.of(
                                  context,
                                )!.searchAllFileTypes,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFF1C1F23),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFE4E6EB)),
                  ],
                  ...items.map((item) {
                    final isSelected = selectedType == item.type;
                    return InkWell(
                      mouseCursor: WidgetStateMouseCursor.clickable,
                      onTap: () => onSelected(item.type),
                      child: Container(
                        color: isSelected ? const Color(0xFFE8F2FF) : null,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Icon(item.icon, size: 16, color: item.iconColor),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                item.label,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.w400,
                                  color: const Color(0xFF1C1F23),
                                ),
                              ),
                            ),
                            if (isSelected)
                              const Icon(
                                Icons.check,
                                size: 16,
                                color: Color(0xFF0068FF),
                              ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FileTypeItemData {
  const _FileTypeItemData({
    required this.type,
    required this.label,
    required this.icon,
    required this.iconColor,
  });

  final String type;
  final String label;
  final IconData icon;
  final Color iconColor;
}
