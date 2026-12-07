import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/meeting_repository.dart';
import '../../../data/models/user_summary.dart';
import '../../../data/user_repository.dart';
import '../../../l10n/app_localizations.dart';
import '../work_providers.dart';
import '../../../core/errors/user_facing_error.dart';

class CreateMeetingDialog extends ConsumerStatefulWidget {
  const CreateMeetingDialog._({super.key});

  static Future<void> show(BuildContext context) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => const CreateMeetingDialog._(),
    );
  }

  @override
  ConsumerState<CreateMeetingDialog> createState() =>
      _CreateMeetingDialogState();
}

class _CreateMeetingDialogState extends ConsumerState<CreateMeetingDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _locationController = TextEditingController();

  DateTime _startTime = DateTime.now().add(const Duration(minutes: 30));
  late DateTime _endTime;

  final List<UserSummary> _selectedParticipants = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    // Mặc định kết thúc sau bắt đầu 1 tiếng
    _endTime = _startTime.add(const Duration(hours: 1));
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _selectStartTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _startTime,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null) return;
    if (!mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_startTime),
    );
    if (time == null) return;
    if (!mounted) return;

    setState(() {
      _startTime = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      // Cập nhật lại end time nếu cần
      if (_endTime.isBefore(_startTime)) {
        _endTime = _startTime.add(const Duration(hours: 1));
      }
    });
  }

  Future<void> _selectEndTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _endTime,
      firstDate: _startTime,
      lastDate: _startTime.add(const Duration(days: 365)),
    );
    if (date == null) return;
    if (!mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_endTime),
    );
    if (time == null) return;
    if (!mounted) return;

    final picked = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (picked.isBefore(_startTime)) {
      if (mounted) {
        AppToast.show(
          context,
          AppLocalizations.of(context)!.meetingEndTimeAfterStart,
        );
      }
      return;
    }

    setState(() {
      _endTime = picked;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final repo = ref.read(meetingRepositoryProvider);
      await repo.createMeeting(
        title: _titleController.text.trim(),
        description: _descController.text.trim(),
        startTime: _startTime,
        endTime: _endTime,
        location: _locationController.text.trim(),
        participantUserIds: _selectedParticipants.map((e) => e.id).toList(),
      );

      if (mounted) {
        AppToast.show(
          context,
          AppLocalizations.of(context)!.toastCreateSuccess,
        );
        ref.invalidate(myMeetingsProvider);
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        showErrorToast(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isDesktop = MediaQuery.of(context).size.width >= 600;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      backgroundColor: AppColors.paneBg,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: isDesktop ? 480 : 340),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        l10n.createMeeting,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 20),
                        color: AppColors.textSecondary,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: _isLoading
                            ? null
                            : () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Divider(height: 1, color: AppColors.divider),
                  const SizedBox(height: 16),

                  // Title
                  TextFormField(
                    controller: _titleController,
                    enabled: !_isLoading,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      labelText: l10n.meetingTitle,
                      labelStyle: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return l10n.meetingTitle;
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),

                  // Description
                  TextFormField(
                    controller: _descController,
                    enabled: !_isLoading,
                    maxLines: 2,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      labelText: l10n.description,
                      labelStyle: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Location
                  TextFormField(
                    controller: _locationController,
                    enabled: !_isLoading,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      labelText: l10n.meetingLocation,
                      labelStyle: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                      prefixIcon: const Icon(
                        Icons.location_on_outlined,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Time Selection
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          mouseCursor: WidgetStateMouseCursor.clickable,
                          onTap: _isLoading ? null : _selectStartTime,
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              border: Border.all(color: AppColors.divider),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.startTimeLabel,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  DateFormat('dd/MM HH:mm').format(_startTime),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: InkWell(
                          mouseCursor: WidgetStateMouseCursor.clickable,
                          onTap: _isLoading ? null : _selectEndTime,
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              border: Border.all(color: AppColors.divider),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.endTimeLabel,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  DateFormat('dd/MM HH:mm').format(_endTime),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Invite Participants
                  Text(
                    l10n.inviteParticipants,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Autocomplete<UserSummary>(
                    displayStringForOption: (option) =>
                        '${option.displayName} (@${option.username})',
                    optionsBuilder: (TextEditingValue textEditingValue) async {
                      if (textEditingValue.text.trim().isEmpty) {
                        return const Iterable<UserSummary>.empty();
                      }
                      try {
                        final list = await ref
                            .read(userRepositoryProvider)
                            .search(textEditingValue.text);
                        return list.where(
                          (u) =>
                              !_selectedParticipants.any((sp) => sp.id == u.id),
                        );
                      } catch (_) {
                        return const Iterable<UserSummary>.empty();
                      }
                    },
                    onSelected: (UserSummary selection) {
                      setState(() {
                        _selectedParticipants.add(selection);
                      });
                    },
                    fieldViewBuilder:
                        (
                          context,
                          fieldTextController,
                          fieldFocusNode,
                          onFieldSubmitted,
                        ) {
                          return TextFormField(
                            controller: fieldTextController,
                            focusNode: fieldFocusNode,
                            enabled: !_isLoading,
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppColors.textPrimary,
                            ),
                            decoration: InputDecoration(
                              hintText: l10n.searchParticipantsHint,
                              hintStyle: const TextStyle(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                              prefixIcon: const Icon(
                                Icons.person_add_alt_1_outlined,
                                size: 20,
                              ),
                            ),
                          );
                        },
                  ),

                  // Render Selected Participants Chip List
                  if (_selectedParticipants.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: _selectedParticipants.map((user) {
                        return InputChip(
                          mouseCursor: WidgetStateMouseCursor.clickable,
                          label: Text(
                            user.displayName,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.brandBlue,
                            ),
                          ),
                          backgroundColor: AppColors.brandBlueSoft,
                          deleteIconColor: AppColors.brandBlue,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                          side: BorderSide.none,
                          onDeleted: _isLoading
                              ? null
                              : () {
                                  setState(() {
                                    _selectedParticipants.removeWhere(
                                      (e) => e.id == user.id,
                                    );
                                  });
                                },
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 24),

                  // Actions
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: _isLoading
                            ? null
                            : () => Navigator.of(context).pop(),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.textSecondary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        child: Text(l10n.cancel),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: _isLoading ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.brandBlue,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : Text(l10n.createMeeting),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
