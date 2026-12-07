import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../l10n/app_localizations.dart';
import 'widgets/create_meeting_dialog.dart';
import 'widgets/create_task_dialog.dart';
import 'widgets/meeting_card_widget.dart';
import 'widgets/task_tile_widget.dart';
import 'work_providers.dart';
import '../../core/errors/user_facing_error.dart';

class WorkCalendarScreen extends ConsumerStatefulWidget {
  const WorkCalendarScreen({super.key});

  @override
  ConsumerState<WorkCalendarScreen> createState() => _WorkCalendarScreenState();
}

class _WorkCalendarScreenState extends ConsumerState<WorkCalendarScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _showCreateOptions() {
    final l10n = AppLocalizations.of(context)!;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.paneBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.videocam, color: AppColors.brandBlue),
                title: Text(l10n.createMeeting),
                onTap: () {
                  Navigator.of(context).pop();
                  CreateMeetingDialog.show(context);
                },
              ),
              const Divider(height: 1, color: AppColors.divider),
              ListTile(
                leading: const Icon(
                  Icons.assignment,
                  color: AppColors.brandBlue,
                ),
                title: Text(l10n.createTask),
                onTap: () {
                  Navigator.of(context).pop();
                  CreateTaskDialog.show(context);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.workCalendar,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: Colors.white,
          ),
        ),
        backgroundColor: AppColors.brandBlue,
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          tabs: [
            Tab(text: l10n.meetingsTab),
            Tab(text: l10n.tasksTab),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // Meetings Tab
          Consumer(
            builder: (context, ref, child) {
              final meetingsAsync = ref.watch(myMeetingsProvider);
              return meetingsAsync.when(
                data: (meetings) {
                  if (meetings.isEmpty) {
                    return _buildEmptyState(
                      icon: Icons.event_busy,
                      message: l10n.noMeetings,
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: () async => ref.invalidate(myMeetingsProvider),
                    child: ListView.builder(
                      itemCount: meetings.length,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemBuilder: (context, index) {
                        return MeetingCardWidget(meeting: meetings[index]);
                      },
                    ),
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(
                  child: Text(
                    AppLocalizations.of(
                      context,
                    )!.errorOccurredWith(friendlyErrorMessage(err)),
                    style: const TextStyle(color: AppColors.unreadRed),
                  ),
                ),
              );
            },
          ),

          // Tasks Tab
          Consumer(
            builder: (context, ref, child) {
              final tasksAsync = ref.watch(myTasksProvider);
              return tasksAsync.when(
                data: (tasks) {
                  if (tasks.isEmpty) {
                    return _buildEmptyState(
                      icon: Icons.assignment_turned_in_outlined,
                      message: l10n.noTasks,
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: () async => ref.invalidate(myTasksProvider),
                    child: ListView.builder(
                      itemCount: tasks.length,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemBuilder: (context, index) {
                        return TaskTileWidget(task: tasks[index]);
                      },
                    ),
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(
                  child: Text(
                    AppLocalizations.of(
                      context,
                    )!.errorOccurredWith(friendlyErrorMessage(err)),
                    style: const TextStyle(color: AppColors.unreadRed),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showCreateOptions,
        backgroundColor: AppColors.brandBlue,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildEmptyState({required IconData icon, required String message}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 64,
              color: AppColors.textSecondary.withOpacity(0.5),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
