import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/models/appointment.dart';
import '../../../l10n/app_localizations.dart';

/// Dialog tạo / sửa nhắc hẹn — bố cục tham chiếu tính năng "Create reminder"
/// của Zalo: ô nội dung (cho phép dán link), hàng chip chọn nhanh thời gian,
/// ô chọn ngày giờ mở lịch inline, và kiểu lặp.
class AppointmentDialog extends StatefulWidget {
  final Appointment? existingAppointment;
  final String myUserId;
  final bool isGroup;

  const AppointmentDialog({
    super.key,
    this.existingAppointment,
    required this.myUserId,
    this.isGroup = false,
  });

  @override
  State<AppointmentDialog> createState() => _AppointmentDialogState();
}

/// Mã định danh chip chọn nhanh đang được chọn.
enum _QuickTime { in15m, in30m, at9Tomorrow, custom }

class _AppointmentDialogState extends State<AppointmentDialog> {
  final GlobalKey<_DateTimePickerFieldState> _dateFieldKey = GlobalKey();

  late final TextEditingController _contentController;
  DateTime? _selectedDateTime;
  _QuickTime? _activeQuick;
  late String _repeatType;

  @override
  void initState() {
    super.initState();
    final app = widget.existingAppointment;
    _contentController = TextEditingController(text: app?.title ?? '');

    if (app != null) {
      _selectedDateTime = DateTime.fromMillisecondsSinceEpoch(
        app.appointmentTime,
      ).toLocal();
      _activeQuick = _QuickTime.custom;
      _repeatType = app.repeatType;
    } else {
      // Mặc định giống Zalo: chip "30 phút" được chọn sẵn.
      _selectedDateTime = DateTime.now().add(const Duration(minutes: 30));
      _activeQuick = _QuickTime.in30m;
      _repeatType = 'none';
    }
  }

  @override
  void dispose() {
    _contentController.dispose();
    super.dispose();
  }

  bool get _canSubmit {
    final dt = _selectedDateTime;
    return _contentController.text.trim().isNotEmpty &&
        dt != null &&
        dt.isAfter(DateTime.now());
  }

  void _selectQuick(_QuickTime quick, DateTime value) {
    setState(() {
      _activeQuick = quick;
      _selectedDateTime = value;
    });
    _dateFieldKey.currentState?.close();
  }

  /// Chip "Khác" = tự chọn ngày giờ: sáng ngay khi bấm, không đợi lịch phát ra
  /// giá trị mới (giá trị sẵn có vẫn hợp lệ nên lịch không phát gì).
  void _openCustomPicker() {
    setState(() => _activeQuick = _QuickTime.custom);
    _dateFieldKey.currentState?.open();
  }

  void _onCustomChanged(DateTime dt) {
    setState(() {
      _selectedDateTime = dt;
      _activeQuick = _QuickTime.custom;
    });
  }

  void _clearDateTime() {
    setState(() {
      _selectedDateTime = null;
      _activeQuick = null;
    });
  }

  void _submit() {
    final title = _contentController.text.trim();
    if (title.isEmpty) {
      AppToast.show(
        context,
        AppLocalizations.of(context)!.appointmentContentRequired,
      );
      return;
    }
    final dt = _selectedDateTime;
    if (dt == null) {
      AppToast.show(
        context,
        AppLocalizations.of(context)!.appointmentTimeRequired,
      );
      return;
    }
    if (dt.isBefore(DateTime.now())) {
      AppToast.show(
        context,
        AppLocalizations.of(context)!.appointmentTimeInPast,
      );
      return;
    }

    Navigator.of(context).pop({
      'title': title,
      'appointmentTime': dt.toUtc().millisecondsSinceEpoch,
      'repeatType': _repeatType,
      // Zalo không tách đối tượng — luôn nhắc mọi thành viên trong hội thoại.
      'remindAll': true,
      'assigneeIds': <String>[],
    });
  }

  DateTime get _nineTomorrow {
    final t = DateTime.now().add(const Duration(days: 1));
    return DateTime(t.year, t.month, t.day, 9, 0);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingAppointment != null;
    final now = DateTime.now();

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 8,
      // Lề hẹp hơn mặc định (40) để trên điện thoại nhỏ lịch còn đủ bề ngang.
      insetPadding: const EdgeInsets.symmetric(
        horizontal: _dialogInsetX,
        vertical: _dialogInsetY,
      ),
      child: Container(
        // Rộng hơn mặc định để lịch tháng và hàng chip thở hơn; gặp màn hẹp
        // thì constraints của Dialog tự co lại nên không tràn.
        width: 460,
        constraints: BoxConstraints(maxHeight: _maxDialogHeight(context)),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header — luôn thấy, không cuộn theo phần thân
            Row(
              children: [
                Expanded(
                  child: Text(
                    isEdit
                        ? AppLocalizations.of(context)!.editAppointment
                        : AppLocalizations.of(context)!.createAppointment,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => Navigator.of(context).pop(),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const Divider(height: 20, thickness: 1),

            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Nội dung
                    _label(
                      AppLocalizations.of(context)!.appointmentContentLabel,
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _contentController,
                      minLines: 3,
                      maxLines: 6,
                      maxLength: 500,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: AppLocalizations.of(
                          context,
                        )!.appointmentContentHint,
                        hintStyle: const TextStyle(
                          fontSize: 14,
                          color: Colors.grey,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF5F6F8),
                        contentPadding: const EdgeInsets.all(12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: AppColors.brandBlue,
                            width: 1.5,
                          ),
                        ),
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Chọn nhanh thời gian — gói gọn trên 1 dòng
                    _label(AppLocalizations.of(context)!.chooseTime),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _quickChip(
                            AppLocalizations.of(context)!.in15Minutes,
                            _activeQuick == _QuickTime.in15m,
                            () => _selectQuick(
                              _QuickTime.in15m,
                              now.add(const Duration(minutes: 15)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _quickChip(
                            AppLocalizations.of(context)!.in30Minutes,
                            _activeQuick == _QuickTime.in30m,
                            () => _selectQuick(
                              _QuickTime.in30m,
                              now.add(const Duration(minutes: 30)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _quickChip(
                            AppLocalizations.of(context)!.at9Tomorrow,
                            _activeQuick == _QuickTime.at9Tomorrow,
                            () => _selectQuick(
                              _QuickTime.at9Tomorrow,
                              _nineTomorrow,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _quickChip(
                            AppLocalizations.of(context)!.tabOther,
                            _activeQuick == _QuickTime.custom,
                            _openCustomPicker,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Ô ngày giờ — bung lịch inline khi bấm
                    _label(AppLocalizations.of(context)!.reminderDateTime),
                    const SizedBox(height: 6),
                    _DateTimePickerField(
                      key: _dateFieldKey,
                      value: _selectedDateTime,
                      onChanged: _onCustomChanged,
                      onClear: _clearDateTime,
                    ),
                    const SizedBox(height: 16),

                    // Lặp lại
                    _label(AppLocalizations.of(context)!.repeatLabel),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: _repeatType,
                      // Màn hẹp: nhãn phải co theo ô thay vì đẩy mũi tên ra ngoài.
                      isExpanded: true,
                      decoration: _dropdownDecoration(),
                      items: [
                        DropdownMenuItem(
                          value: 'none',
                          child: Text(
                            AppLocalizations.of(context)!.repeatNone,
                            style: TextStyle(fontSize: 14),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'daily',
                          child: Text(
                            AppLocalizations.of(context)!.repeatDaily,
                            style: TextStyle(fontSize: 14),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'weekly',
                          child: Text(
                            AppLocalizations.of(context)!.repeatWeekly,
                            style: TextStyle(fontSize: 14),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'monthly',
                          child: Text(
                            AppLocalizations.of(context)!.repeatMonthly,
                            style: TextStyle(fontSize: 14),
                          ),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _repeatType = val);
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Nút hành động — luôn thấy, không bị lịch đẩy khuất
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Flexible(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.textSecondary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                    ),
                    child: Text(
                      AppLocalizations.of(context)!.skip,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: ElevatedButton(
                    onPressed: _canSubmit ? _submit : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandBlue,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.brandBlue.withValues(
                        alpha: 0.4,
                      ),
                      disabledForegroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      isEdit
                          ? AppLocalizations.of(context)!.update
                          : AppLocalizations.of(context)!.createAppointment,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static const double _dialogInsetX = 24;
  static const double _dialogInsetY = 16;

  /// Dialog không được cao hơn khung nhìn — màn thấp (laptop, cửa sổ nhỏ) vẫn
  /// phải thấy đủ header và nút hành động khi lịch bung ra.
  double _maxDialogHeight(BuildContext context) {
    final available = MediaQuery.sizeOf(context).height - _dialogInsetY * 2;
    return available < 680 ? available : 680;
  }

  Widget _label(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.bold,
      color: AppColors.textSecondary,
    ),
  );

  InputDecoration _dropdownDecoration() => InputDecoration(
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
  );

  Widget _quickChip(String label, bool active, VoidCallback onTap) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? AppColors.brandBlue.withValues(alpha: 0.12)
              : const Color(0xFFEDEEF0),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active ? AppColors.brandBlue : Colors.transparent,
          ),
        ),
        // Máy hẹp: thu nhỏ chữ thay vì cắt cụt ("9:00 mai" → "9:00 …").
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 13,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? AppColors.brandBlue : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Ô ngày giờ + lịch inline (tham chiếu ảnh Zalo): bấm ô để bung lịch tháng
/// tự vẽ ngay bên dưới, có điều hướng tháng và ô Ngày/Giờ. Bung inline nên
/// hiển thị ổn định trên mọi kích thước màn hình (không dùng Overlay nổi).
class _DateTimePickerField extends StatefulWidget {
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final VoidCallback onClear;

  const _DateTimePickerField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onClear,
  });

  @override
  State<_DateTimePickerField> createState() => _DateTimePickerFieldState();
}

class _DateTimePickerFieldState extends State<_DateTimePickerField> {
  bool _open = false;

  late DateTime _visibleMonth; // ngày 1 của tháng đang xem
  DateTime? _pickedDate; // phần ngày (không giờ)
  late TimeOfDay _time;

  static const _weekdayLabels = ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'];

  void _seedFromValue() {
    final base = (widget.value != null && widget.value!.isAfter(DateTime.now()))
        ? widget.value!
        : DateTime.now().add(const Duration(minutes: 30));
    _visibleMonth = DateTime(base.year, base.month, 1);
    _pickedDate = DateTime(base.year, base.month, base.day);
    _time = TimeOfDay(hour: base.hour, minute: base.minute);
  }

  void open() {
    if (_open) return;
    _seedFromValue();
    if (widget.value == null) _emit();
    setState(() => _open = true);
    _revealAfterLayout();
  }

  /// Đưa ô ngày giờ lên đầu vùng cuộn để lịch vừa bung hiện được nhiều nhất;
  /// căn mép trên (alignment 0) nên chính ô ngày giờ không bị đẩy khuất.
  ///
  /// Phải đợi hai frame: frame đầu mới dựng lịch, tầm cuộn tối đa của vùng
  /// cuộn chỉ cập nhật ở frame sau — cuộn sớm sẽ bị chặn ở tầm cũ.
  void _revealAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = context;
        if (!mounted || !ctx.mounted) return;
        Scrollable.ensureVisible(
          ctx,
          alignment: 0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      });
    });
  }

  void close() {
    if (!_open) return;
    setState(() => _open = false);
  }

  void _toggle() => _open ? close() : open();

  void _emit() {
    final d = _pickedDate;
    if (d == null) return;
    widget.onChanged(
      DateTime(d.year, d.month, d.day, _time.hour, _time.minute),
    );
  }

  void _changeMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(
        _visibleMonth.year,
        _visibleMonth.month + delta,
        1,
      );
    });
  }

  void _selectDay(DateTime day) {
    setState(() {
      _pickedDate = DateTime(day.year, day.month, day.day);
      if (day.month != _visibleMonth.month || day.year != _visibleMonth.year) {
        _visibleMonth = DateTime(day.year, day.month, 1);
      }
    });
    _emit();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppColors.brandBlue,
            onPrimary: Colors.white,
            onSurface: AppColors.textPrimary,
          ),
        ),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() => _time = picked);
    _emit();
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  String _displayValue(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final that = DateTime(dt.year, dt.month, dt.day);
    final hm = '${_two(dt.hour)}:${_two(dt.minute)}';
    final diff = that.difference(today).inDays;
    final l10n = AppLocalizations.of(context)!;
    if (diff == 0) return l10n.todayAt(hm);
    if (diff == 1) return l10n.tomorrowAt(hm);
    return l10n.dateAt('${_two(dt.day)}/${_two(dt.month)}/${dt.year}', hm);
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Ô hiển thị + toggle
        InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: _toggle,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              border: Border.all(
                color: value != null || _open
                    ? AppColors.brandBlue
                    : Colors.grey.shade400,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.calendar_today_outlined,
                  size: 16,
                  color: value != null ? AppColors.brandBlue : Colors.grey,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    value != null
                        ? _displayValue(value)
                        : AppLocalizations.of(context)!.timeNotChosen,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: value != null
                          ? AppColors.textPrimary
                          : Colors.grey,
                    ),
                  ),
                ),
                if (value != null)
                  InkWell(
                    mouseCursor: WidgetStateMouseCursor.clickable,
                    onTap: () {
                      widget.onClear();
                      close();
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                const SizedBox(width: 4),
                Icon(
                  _open ? Icons.expand_less : Icons.expand_more,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
        if (_open) ...[const SizedBox(height: 8), _calendarCard()],
      ],
    );
  }

  Widget _calendarCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _monthHeader(),
          const SizedBox(height: 6),
          _weekdayRow(),
          _daysGrid(),
          const SizedBox(height: 8),
          _timeRow(),
        ],
      ),
    );
  }

  Widget _monthHeader() {
    return Row(
      children: [
        Expanded(
          child: Text(
            AppLocalizations.of(context)!.monthYearLabel(
              '${_visibleMonth.month}',
              '${_visibleMonth.year}',
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        _navButton(Icons.chevron_left, () => _changeMonth(-1)),
        _navButton(Icons.chevron_right, () => _changeMonth(1)),
      ],
    );
  }

  Widget _navButton(IconData icon, VoidCallback onTap) => InkWell(
    mouseCursor: WidgetStateMouseCursor.clickable,
    onTap: onTap,
    borderRadius: BorderRadius.circular(16),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Icon(icon, size: 20, color: AppColors.textSecondary),
    ),
  );

  Widget _weekdayRow() {
    return Row(
      children: _weekdayLabels
          .map(
            (w) => Expanded(
              child: SizedBox(
                height: 22,
                child: Center(
                  child: Text(
                    w,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          )
          .toList(),
    );
  }

  /// Cạnh ô ngày — cố định thay vì theo tỉ lệ bề ngang, để lịch không phình
  /// cao khi dialog rộng.
  static const double _dayCellSize = 30;

  Widget _daysGrid() {
    // Bề ngang mỗi cột = 1/7 khung; trên màn rất hẹp nó nhỏ hơn _dayCellSize
    // nên phải co vòng tròn lại, nếu không lưới tràn ra ngoài lịch.
    return LayoutBuilder(
      builder: (context, constraints) {
        final columnWidth = constraints.maxWidth / 7;
        return _daysGridOfSize(
          columnWidth < _dayCellSize ? columnWidth : _dayCellSize,
        );
      },
    );
  }

  Widget _daysGridOfSize(double cellSize) {
    final firstOfMonth = DateTime(_visibleMonth.year, _visibleMonth.month, 1);
    // Dart: weekday Mon=1..Sun=7. Lịch bắt đầu từ CN → offset = weekday % 7.
    final leading = firstOfMonth.weekday % 7;
    final daysInMonth = DateTime(
      _visibleMonth.year,
      _visibleMonth.month + 1,
      0,
    ).day;
    // Chỉ vẽ đúng số tuần tháng cần (4–6) — tránh một hàng trống thừa.
    final weeks = ((leading + daysInMonth) / 7).ceil();
    final gridStart = firstOfMonth.subtract(Duration(days: leading));
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final rows = <Widget>[];
    for (var week = 0; week < weeks; week++) {
      final cells = <Widget>[];
      for (var d = 0; d < 7; d++) {
        final day = gridStart.add(Duration(days: week * 7 + d));
        final inMonth = day.month == _visibleMonth.month;
        final isPast = day.isBefore(today);
        final isSelected =
            _pickedDate != null &&
            day.year == _pickedDate!.year &&
            day.month == _pickedDate!.month &&
            day.day == _pickedDate!.day;
        final isToday = day == today;

        cells.add(
          Expanded(
            child: _dayCell(
              day,
              isSelected,
              isToday,
              isPast,
              inMonth,
              cellSize,
            ),
          ),
        );
      }
      rows.add(Row(children: cells));
    }
    return Column(key: const Key('appointment-days-grid'), children: rows);
  }

  Widget _dayCell(
    DateTime day,
    bool isSelected,
    bool isToday,
    bool isPast,
    bool inMonth,
    double cellSize,
  ) {
    final Color textColor;
    if (isSelected) {
      textColor = Colors.white;
    } else if (isPast || !inMonth) {
      textColor = Colors.grey.shade400;
    } else {
      textColor = AppColors.textPrimary;
    }

    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: isPast ? null : () => _selectDay(day),
      borderRadius: BorderRadius.circular(cellSize / 2),
      child: SizedBox(
        height: cellSize,
        child: Center(
          child: Container(
            width: cellSize - 4,
            height: cellSize - 4,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isSelected ? AppColors.brandBlue : null,
              shape: BoxShape.circle,
              border: isToday && !isSelected
                  ? Border.all(color: AppColors.brandBlue, width: 1)
                  : null,
            ),
            child: Text(
              '${day.day}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: textColor,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Hàng cuối lịch: chọn giờ + đóng lịch. Không lặp lại phần ngày vì ô phía
  /// trên đã hiển thị đầy đủ ngày giờ đang chọn.
  Widget _timeRow() {
    return Row(
      children: [
        Expanded(child: _timeButton()),
        const SizedBox(width: 8),
        _doneButton(),
      ],
    );
  }

  Widget _timeButton() {
    final timeText = '${_two(_time.hour)}:${_two(_time.minute)}';

    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: _pickTime,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF5F6F8),
          borderRadius: BorderRadius.circular(8),
        ),
        // Cả nhãn lẫn giá trị đều co được (Flexible) nên ô không tràn trên máy
        // hẹp; khi rộng, spaceBetween đẩy giờ về sát mép phải.
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Icon(Icons.access_time, size: 16, color: AppColors.brandBlue),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                AppLocalizations.of(context)!.reminderTime,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                timeText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _doneButton() {
    return TextButton(
      onPressed: close,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.brandBlue,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        minimumSize: const Size(0, 36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: const Text(
        'Xong',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    );
  }
}
