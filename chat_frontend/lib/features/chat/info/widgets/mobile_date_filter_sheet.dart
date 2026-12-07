import '../../../../core/theme/app_colors.dart';
import 'package:flutter/material.dart';

class MobileDateFilterSheet extends StatefulWidget {
  const MobileDateFilterSheet({
    super.key,
    required this.initialFrom,
    required this.initialTo,
    required this.onSelected,
  });

  final DateTime? initialFrom;
  final DateTime? initialTo;
  final Function(DateTime? from, DateTime? to) onSelected;

  @override
  State<MobileDateFilterSheet> createState() => _MobileDateFilterSheetState();
}

class _MobileDateFilterSheetState extends State<MobileDateFilterSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _selectYesterday() {
    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    final from = DateTime(
      yesterday.year,
      yesterday.month,
      yesterday.day,
      0,
      0,
      0,
    );
    final to = DateTime(
      yesterday.year,
      yesterday.month,
      yesterday.day,
      23,
      59,
      59,
      999,
    );
    widget.onSelected(from, to);
    Navigator.pop(context);
  }

  void _selectLastWeek() {
    final now = DateTime.now();
    final from = now.subtract(const Duration(days: 7));
    final to = now;
    widget.onSelected(from, to);
    Navigator.pop(context);
  }

  void _selectLastMonth() {
    final now = DateTime.now();
    final from = now.subtract(const Duration(days: 30));
    final to = now;
    widget.onSelected(from, to);
    Navigator.pop(context);
  }

  Future<void> _selectCustom() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      initialDateRange: widget.initialFrom != null && widget.initialTo != null
          ? DateTimeRange(start: widget.initialFrom!, end: widget.initialTo!)
          : null,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.brandBlue,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Color(0xFF1C1F23),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      final toEnd = DateTime(
        picked.end.year,
        picked.end.month,
        picked.end.day,
        23,
        59,
        59,
        999,
      );
      widget.onSelected(picked.start, toEnd);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = [
      {
        'id': 'all',
        'title': 'All time',
        'icon': Icons.public,
        'action': () {
          widget.onSelected(null, null);
          Navigator.pop(context);
        },
      },
      {
        'id': 'yesterday',
        'title': 'Yesterday',
        'icon': Icons.history,
        'action': _selectYesterday,
      },
      {
        'id': 'week',
        'title': 'Last week',
        'icon': Icons.date_range,
        'action': _selectLastWeek,
      },
      {
        'id': 'month',
        'title': 'Last month',
        'icon': Icons.calendar_month,
        'action': _selectLastMonth,
      },
      {
        'id': 'custom',
        'title': 'Custom',
        'icon': Icons.edit_calendar,
        'action': _selectCustom,
      },
    ];

    final filteredOptions = options.where((o) {
      if (_searchQuery.isEmpty) return true;
      return (o['title'] as String).toLowerCase().contains(_searchQuery);
    }).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.55,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        children: [
          // Thanh kéo (Drag handle)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Header kèm ô tìm kiếm
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: Color(0xFF5F6368)),
                  onPressed: () => Navigator.pop(context),
                ),
                Expanded(
                  child: Container(
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppColors.brandBlue,
                        width: 1.5,
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        const Icon(Icons.search, color: Colors.grey, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: (val) {
                              setState(() {
                                _searchQuery = val.trim().toLowerCase();
                              });
                            },
                            decoration: const InputDecoration(
                              hintText: 'Search by time',
                              hintStyle: TextStyle(
                                color: Color(0xFF757575),
                                fontSize: 14,
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                            style: const TextStyle(
                              fontSize: 14,
                              color: Color(0xFF1C1F23),
                            ),
                          ),
                        ),
                        if (_searchQuery.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              _searchController.clear();
                              setState(() {
                                _searchQuery = '';
                              });
                            },
                            child: const Icon(
                              Icons.clear,
                              color: Colors.grey,
                              size: 18,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.separated(
              itemCount: filteredOptions.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: Color(0xFFE4E6EB)),
              itemBuilder: (context, index) {
                final opt = filteredOptions[index];
                final isSelected = _checkSelected(opt['id'] as String);

                return ListTile(
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: isSelected
                        ? const Color(0xFFE5F2FF)
                        : const Color(0xFFF2F4F7),
                    child: Icon(
                      opt['icon'] as IconData,
                      size: 16,
                      color: isSelected
                          ? AppColors.brandBlue
                          : const Color(0xFF5F6368),
                    ),
                  ),
                  title: Text(
                    opt['title'] as String,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: isSelected
                          ? AppColors.brandBlue
                          : const Color(0xFF1C1F23),
                    ),
                  ),
                  trailing: isSelected
                      ? const Icon(Icons.check, color: AppColors.brandBlue)
                      : null,
                  onTap: opt['action'] as VoidCallback,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  bool _checkSelected(String id) {
    if (id == 'all') {
      return widget.initialFrom == null && widget.initialTo == null;
    }
    if (widget.initialFrom == null || widget.initialTo == null) return false;

    final now = DateTime.now();
    final from = widget.initialFrom!;
    final to = widget.initialTo!;

    if (id == 'yesterday') {
      final yesterday = now.subtract(const Duration(days: 1));
      return from.year == yesterday.year &&
          from.month == yesterday.month &&
          from.day == yesterday.day;
    }

    if (id == 'week') {
      final diff = now.difference(from).inDays;
      return diff >= 6 && diff <= 8;
    }

    if (id == 'month') {
      final diff = now.difference(from).inDays;
      return diff >= 28 && diff <= 32;
    }

    if (id == 'custom') {
      return true;
    }

    return false;
  }
}
