import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/meeting_repository.dart';
import '../../../data/models/meeting.dart';
import '../../../services/auth_storage.dart';
import '../../../l10n/app_localizations.dart';
import '../work_providers.dart';
import '../../../core/errors/user_facing_error.dart';

class MeetingCardWidget extends ConsumerStatefulWidget {
  final Meeting meeting;

  const MeetingCardWidget({required this.meeting, super.key});

  @override
  ConsumerState<MeetingCardWidget> createState() => _MeetingCardWidgetState();
}

class _MeetingCardWidgetState extends ConsumerState<MeetingCardWidget> {
  bool _isResponding = false;

  Future<void> _respond(String status) async {
    if (_isResponding) return;
    setState(() => _isResponding = true);

    try {
      final repo = ref.read(meetingRepositoryProvider);
      await repo.respondMeeting(widget.meeting.id, status);
      if (mounted) {
        AppToast.show(
          context,
          AppLocalizations.of(context)!.toastUpdateSuccess,
        );
        ref.invalidate(myMeetingsProvider);
      }
    } catch (e) {
      if (mounted) {
        showErrorToast(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => _isResponding = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final myIdAsync = ref.watch(myUserIdProvider);

    return myIdAsync.when(
      data: (myId) {
        if (myId == null) return const SizedBox.shrink();

        // Tìm trạng thái của tôi trong cuộc họp
        final myParticipant = widget.meeting.participants.firstWhere(
          (p) => p.userId == myId,
          orElse: () => MeetingParticipant(userId: myId, status: 'pending'),
        );

        final myStatus = myParticipant.status;
        final isCreator = widget.meeting.creatorId == myId;

        final startStr = DateFormat(
          'dd/MM/yyyy HH:mm',
        ).format(widget.meeting.startTime.toLocal());
        final endStr = DateFormat(
          'HH:mm',
        ).format(widget.meeting.endTime.toLocal());

        final acceptedCount = widget.meeting.participants
            .where((p) => p.status == 'accepted')
            .length;
        final declinedCount = widget.meeting.participants
            .where((p) => p.status == 'declined')
            .length;
        final pendingCount = widget.meeting.participants
            .where((p) => p.status == 'pending')
            .length;

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          elevation: 0.5,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: const BorderSide(color: AppColors.divider),
          ),
          color: AppColors.paneBg,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.brandBlueSoft,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        Icons.videocam,
                        color: AppColors.brandBlue,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.meeting.title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$startStr - $endStr',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Description
                if (widget.meeting.description != null &&
                    widget.meeting.description!.trim().isNotEmpty) ...[
                  Text(
                    widget.meeting.description!,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // Location / Link
                if (widget.meeting.location != null &&
                    widget.meeting.location!.trim().isNotEmpty) ...[
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 14,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          widget.meeting.location!,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.brandBlue,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],

                // Attendees summary
                Row(
                  children: [
                    const Icon(
                      Icons.people_outline,
                      size: 14,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${l10n.membersCount(widget.meeting.participants.length)} ($acceptedCount ${l10n.statusAccepted.toLowerCase()}, $declinedCount ${l10n.statusDeclined.toLowerCase()}, $pendingCount ${l10n.statusPending.toLowerCase()})',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),

                // Action / Status
                if (!isCreator && myStatus == 'pending') ...[
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton(
                        onPressed: _isResponding
                            ? null
                            : () => _respond('declined'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textSecondary,
                          side: const BorderSide(color: AppColors.divider),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        child: Text(l10n.decline),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: _isResponding
                            ? null
                            : () => _respond('accepted'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.brandBlue,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        child: _isResponding
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : Text(l10n.accept),
                      ),
                    ],
                  ),
                ] else ...[
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isCreator
                              ? AppColors.brandBlueSoft
                              : (myStatus == 'accepted'
                                    ? Colors.green.shade50
                                    : Colors.red.shade50),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          isCreator
                              ? l10n.meetingCreator
                              : (myStatus == 'accepted'
                                    ? l10n.statusAccepted
                                    : l10n.statusDeclined),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isCreator
                                ? AppColors.brandBlue
                                : (myStatus == 'accepted'
                                      ? AppColors.onlineGreen
                                      : AppColors.unreadRed),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}
