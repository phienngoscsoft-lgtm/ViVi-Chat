import 'dart:async';
import 'dart:io' as io;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../../data/attachment_repository.dart';
import '../../../data/models/attachment.dart';

import '../../../core/chat/message_limits.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/models/gif_item.dart';
import '../../../data/models/sticker.dart';
import '../../../services/auth_storage.dart';
import '../../../services/clipboard_service.dart';
import '../media/gallery_media_picker.dart' show galleryPickerIncludesVideo;
import '../text/emoticon_replacer.dart';
import '../text/composer_mentions.dart';
import '../text/mention_matcher.dart';
import 'composer_action_rail.dart';
import 'composer_draft.dart';
import 'composer_format_toolbar.dart';
import 'composer_more_panel.dart';
import 'draft_attachments_preview.dart';
import 'gif_inline_bar.dart';
import 'mention_suggestions.dart';
import 'rich_composer_controller.dart';
import '../text/rich_composer/composer_format_state.dart';
import '../../../data/models/message_text_format.dart';
import 'recording_indicator.dart';
import 'swipe_down_dismiss_panel.dart';
import 'unified_composer_picker.dart';
import 'inline_image_picker.dart';
import '../../../l10n/app_localizations.dart';
import '../../../data/models/room.dart' show RoomMember;
import '../my_documents/my_documents_identity.dart';
import '../../../core/errors/user_facing_error.dart';

/// Composer style Zalo: hàng icon mock + input phẳng + nút gửi.
/// Enter để gửi, Shift+Enter để xuống dòng.
class MessageComposer extends ConsumerStatefulWidget {
  const MessageComposer({
    super.key,
    required this.onSend,
    required this.enabled,
    this.disabledReason,
    this.replyPreview,
    this.onTyping,
    this.onQuickLike,
    this.onPickImages,
    this.onPickDraftImages,
    this.onPickFile,
    this.onPickSticker,
    this.onPickGif,
    this.onPickContact,
    this.onMore,
    this.onCreatePoll,
    this.onCreateAppointment,
    this.onCreateNote,
    this.onShareLocation,
    this.onOpenMyDocuments,
    this.roomMembers,
    this.onSendVoice,
    this.draftStore,
    this.draftKey,
  }) : assert(
         draftStore == null || draftKey != null,
         'draftStore cần draftKey để biết nháp thuộc hội thoại nào',
       );

  final Future<void> Function(
    String text, [
    List<ClipboardFile> files,
    List<String> mentionedUserIds,
    bool mentionsAll,
    // Feature 040 — định dạng chữ; null = tin chữ thường như trước.
    MessageTextFormat? format,
  ])
  onSend;
  final Future<void> Function(Attachment attachment)? onSendVoice;
  final bool enabled;

  /// Nơi cất nội dung đang soạn dở khi khung soạn này bị huỷ, và lấy lại khi
  /// khung soạn của cùng hội thoại ([draftKey]) được dựng lần sau. `null` =
  /// không giữ nháp.
  final ComposerDraftStore? draftStore;

  /// Định danh hội thoại mà khung soạn này thuộc về, dùng làm khoá trong
  /// [draftStore].
  final String? draftKey;

  /// Feature 029 — Lý do ô soạn bị vô hiệu, hiển thị ngay tại chỗ thay vì để
  /// người dùng gõ xong mới bị từ chối. Null = không có lý do nào cần nói (ví
  /// dụ vô hiệu tạm vì mất kết nối, đã có banner riêng báo).
  ///
  /// Nội dung đang gõ dở KHÔNG bị xoá khi ô chuyển sang vô hiệu — người dùng
  /// mất công gõ, và cờ có thể được bật lại ngay sau đó.
  final String? disabledReason;

  final List<RoomMember>? roomMembers;

  /// Khung "đang trả lời" (tin được quote) — gắn ngay trên ô soạn.
  /// `null` = không reply. Parent dựng widget này (vd `ReplyPreview`) và
  /// truyền vào để composer không cần biết chi tiết state.
  final Widget? replyPreview;

  /// Feature 004 — Callback gọi mỗi khi ô soạn có nội dung và nội dung
  /// thay đổi (user đang gõ). Parent chịu trách nhiệm debounce trước khi
  /// publish ra mạng (mặc định 2s — xem research.md R3).
  final VoidCallback? onTyping;

  /// Feature 005 — Tap nút 👍 ở vị trí nút Send khi ô soạn rỗng. Parent gọi
  /// `_send('👍')` để gửi 1 tin nhắn emoji. `null` = ẩn nút 👍.
  final VoidCallback? onQuickLike;

  /// Feature 008 — Tap nút "Gửi ảnh" trong hàng icon. Parent mở image_picker,
  /// upload từng ảnh qua AttachmentRepository, rồi gọi sendDm với attachment.
  /// `null` = nút hiển thị stub "sắp ra mắt".
  final VoidCallback? onPickImages;

  /// Bấm ô "+" trong khung ảnh chờ gửi: chọn thêm tối đa `limit` ảnh để gửi
  /// cùng lượt; trả thừa thì ô soạn bỏ phần thừa và báo quá giới hạn. Trả từng ảnh ngay khi nén xong để khung hiện dần thay vì đứng
  /// chờ cả lô. `null` = không có ô "+".
  final Stream<ClipboardFile> Function(int limit)? onPickDraftImages;

  /// Feature 009 — Tap nút "Đính kèm" (📎). Parent mở file_picker, upload
  /// qua AttachmentRepository, rồi gọi sendDm với attachment (contentType=file).
  /// `null` = nút hiển thị stub "sắp ra mắt".
  final VoidCallback? onPickFile;

  /// Feature 011 — Tap nút "Sticker". Parent nhận Sticker trực tiếp để gửi đi.
  /// `null` = nút hiển thị stub.
  final ValueChanged<Sticker>? onPickSticker;

  /// Tap một GIF trong tab GIF. Parent nhận [GifItem] rồi tự tải về và gửi.
  /// `null` = ẩn lối tắt GIF trong lưới tiện ích.
  final ValueChanged<GifItem>? onPickGif;

  /// Feature 012 — Tap nút "Chia sẻ danh thiếp" trong hàng icon (lối tắt của
  /// mục cùng tên trong menu "..."). `null` = nút hiển thị stub.
  final VoidCallback? onPickContact;

  /// Feature 012 — Tap nút "..." (Tuỳ chọn khác) ở **layout rộng**: parent mở
  /// `MoreActionsMenu` neo trên nút. Trên mobile nút này bung
  /// [ComposerMorePanel] ngay trong composer nên callback không được dùng.
  /// `null` = nút hiển thị stub.
  final VoidCallback? onMore;

  /// Tạo bình chọn — ô "Bình chọn" của lưới tiện ích mobile.
  /// `null` = ẩn ô (ngữ cảnh không hỗ trợ bình chọn).
  final VoidCallback? onCreatePoll;

  /// Tạo nhắc hẹn — ô "Nhắc hẹn".
  final VoidCallback? onCreateAppointment;

  /// Tạo ghi chú của bảng tin hội thoại — ô "Ghi chú".
  final VoidCallback? onCreateNote;

  /// Gửi vị trí hiện tại — ô "Vị trí".
  final VoidCallback? onShareLocation;

  /// Mở picker "My Documents" — chọn Text/Ảnh/File/Link đã lưu trong kho cá
  /// nhân rồi gửi vào hội thoại đang mở — ô "My Documents" của lưới tiện ích.
  /// `null` = ẩn ô (đang ở trong chính kho, hoặc composer đang bị khoá).
  final VoidCallback? onOpenMyDocuments;

  @override
  @override
  ConsumerState<MessageComposer> createState() => MessageComposerState();
}

/// Nút đã mở bảng chọn — quyết định popover bung ra ở đâu.
enum _PickerAnchor { emojiButton, composerTopLeft }

class MessageComposerState extends ConsumerState<MessageComposer> {
  late final RichComposerController _ctrl;
  final FocusNode _focus = FocusNode();
  bool _hasText = false;

  /// Độ dài ô soạn tính theo UTF-16 code unit — cùng đơn vị với
  /// [kMessageTextMaxLength] và với `@Size` phía backend.
  int _textLength = 0;
  static const int _maxDraftFiles = 10;
  final List<ClipboardFile> _draftFiles = [];
  // Feature 006/040 — Toggle hiển thị `ComposerFormatToolbar` ngay dưới hàng
  // icon. Mở/đóng bằng nút `Aa` hoặc `Cmd/Ctrl+Shift+X`.
  bool _showFormatPanel = false;

  /// Feature 040 — ô soạn phóng to để soạn tin dài (FR-014, chỉ máy tính/web).
  bool _isComposerExpanded = false;
  static const int _collapsedMaxLines = 5;
  static const int _expandedMinLines = 12;
  static const int _expandedMaxLines = 24;
  bool _showImagePicker = false;
  // Lưới tiện ích kiểu Zalo mobile (vị trí / tài liệu / nhắc hẹn / bình chọn…)
  // bung dưới ô soạn khi bấm nút "…". Chỉ dùng ở layout hẹp.
  bool _showMorePanel = false;
  // Feature 011 / Unified Picker - Toggle popover chọn Sticker, Emoji và GIF style Zalo.
  bool _showPicker = false;
  PickerTab _activePickerTab = PickerTab.emoji;
  bool _isPickerExpanded = false;
  final OverlayPortalController _pickerPortal = OverlayPortalController();
  final GlobalKey _emojiBtnKey = GlobalKey();
  final GlobalKey _stickerBtnKey = GlobalKey();
  final GlobalKey _moreBtnKey = GlobalKey();

  /// Chiều cao bàn phím mềm đo được ở lần gõ gần nhất. Panel emoji/sticker
  /// dựng đúng khoảng này để lúc thu bàn phím mở panel, nội dung chat không bị
  /// nhảy lên xuống — giống Zalo. Chưa gõ lần nào thì dùng [_defaultPanelHeight].
  double _lastKeyboardHeight = 0;
  static const double _defaultPanelHeight = 300;

  /// Lưới tiện ích cao hơn picker emoji/ảnh để ba hàng hiện trọn trong khoảng
  /// bàn phím vừa nhả ra, giống Zalo.
  static const double _morePanelHeight = 320;
  static const double _imagePickerHeight = 280;
  static const double _minPanelHeight = 260;
  static const double _maxPanelHeight = 380;

  /// Đổi emoticon (`:)`, `<3`…) thành emoji khi gõ. Giữ ở field vì formatter có
  /// trạng thái — dựng lại mỗi lần build sẽ mất khả năng nâng `:)` lên `:))`.
  final EmoticonInputFormatter _emoticonFormatter = EmoticonInputFormatter();

  // Chức năng nhắc tên (Mentions)
  bool _showSuggestions = false;
  // Mention đã auto-chèn ở đầu ô khi bắt đầu reply — để thay thế khi user đổi
  // tin được trả lời (xem [insertReplyMention]).
  MentionSpan? _autoReplyMention;
  String _suggestionQuery = '';
  int _selectedSuggestionIndex = 0;
  final OverlayPortalController _suggestionsPortal = OverlayPortalController();
  final LayerLink _suggestionsLink = LayerLink();
  final LayerLink _composerLink = LayerLink();
  final LayerLink _emojiBtnLink = LayerLink();

  /// Bảng chọn neo vào đúng nút vừa bấm để nó bung ra ngay cạnh chỗ người
  /// dùng đang nhìn: nút emoji nằm cuối ô soạn (canh phải), nút sticker nằm
  /// ở thanh tiện ích phía trên bên trái (canh trái mép composer).
  _PickerAnchor _pickerAnchor = _PickerAnchor.emojiButton;
  // Chức năng ghi âm thoại (Voice Message)
  /// Phần gõ sau lệnh `@GIF` khi composer đang ở chế độ tìm GIF; `null` là
  /// đang soạn tin bình thường. Xem [_gifCommandPattern].
  String? _gifQuery;

  /// Lệnh mở dải GIF: ô soạn bắt đầu bằng `@gif`, sau đó là hết chuỗi hoặc một
  /// khoảng trắng rồi tới từ khoá tìm. Ràng buộc "hết chuỗi hoặc khoảng trắng"
  /// để những từ mở đầu bằng `@gif` (vd `@gift`) vẫn là văn bản thường.
  static final RegExp _gifCommandPattern = RegExp(
    r'^@gif(?:\s([\s\S]*))?$',
    caseSensitive: false,
  );

  /// Dạng chuẩn của lệnh khi composer tự điền vào ô soạn.
  static const String _gifCommandPrefix = '@GIF';

  bool _isRecordingMode = false;
  bool _isRecording = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  AudioRecorder? _audioRecorder;
  String? _tempRecordPath;

  @override
  void initState() {
    super.initState();
    _ctrl = RichComposerController(
      getRoomMembers: () => widget.roomMembers ?? const [],
    );
    // Trả nháp TRƯỚC khi gắn listener: nội dung được khôi phục không phải là
    // người dùng đang gõ, nên không được phát "đang gõ" sang đối phương.
    _restoreSavedDraft();
    _ctrl.addListener(() {
      final text = _ctrl.text;
      final has = text.trim().isNotEmpty;
      if (has != _hasText) setState(() => _hasText = has);
      _syncTextLength(text);
      // Feature 004 — báo "đang gõ" mỗi keystroke khi ô có nội dung.
      // Parent debounce trước khi publish ra mạng.
      if (has) widget.onTyping?.call();

      _checkGifCommand();
      _checkMentions();
    });

    _focus.addListener(_onFocusChange);

    _focus.onKeyEvent = (node, event) {
      final formattingResult = _handleFormattingKey(event);
      if (formattingResult != null) return formattingResult;
      if (event is KeyDownEvent) {
        if (event.logicalKey == LogicalKeyboardKey.enter) {
          // Bàn phím mềm: nhường Enter cho ô soạn xuống dòng (Zalo mobile).
          if (_usesSoftKeyboard) return KeyEventResult.ignored;
          if (HardwareKeyboard.instance.isShiftPressed) {
            _insertNewline();
            return KeyEventResult.handled;
          }
          if (_showSuggestions) {
            final filtered = _getFilteredSuggestions(_suggestionQuery);
            if (filtered.isNotEmpty) {
              _applySuggestion(filtered[_selectedSuggestionIndex]);
              return KeyEventResult.handled;
            }
          } else {
            _submit();
            return KeyEventResult.handled;
          }
        } else if (event.logicalKey == LogicalKeyboardKey.escape) {
          if (_showSuggestions) {
            _hideSuggestions();
            return KeyEventResult.handled;
          } else if (_showPicker) {
            _pickerPortal.hide();
            setState(() {
              _showPicker = false;
              _isPickerExpanded = false;
            });
            return KeyEventResult.handled;
          }
        }
      }

      if (!_showSuggestions) return KeyEventResult.ignored;

      final filtered = _getFilteredSuggestions(_suggestionQuery);
      if (filtered.isEmpty) return KeyEventResult.ignored;

      if (event is KeyDownEvent) {
        if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
          setState(() {
            _selectedSuggestionIndex =
                (_selectedSuggestionIndex + 1) % filtered.length;
          });
          return KeyEventResult.handled;
        } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
          setState(() {
            _selectedSuggestionIndex =
                (_selectedSuggestionIndex - 1 + filtered.length) %
                filtered.length;
          });
          return KeyEventResult.handled;
        }
      }
      return KeyEventResult.ignored;
    };

    ClipboardService.registerPasteHandler(_onPaste);
  }

  static bool get _usesCommandKey =>
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.iOS;

  /// Feature 040 — phím tắt định dạng (FR-005) và Enter/Tab trong danh sách
  /// (FR-011). `null` = không phải phím của định dạng, để luồng cũ xử lý.
  KeyEventResult? _handleFormattingKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return null;
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    final modifier = _usesCommandKey
        ? keyboard.isMetaPressed
        : keyboard.isControlPressed;
    if (modifier) return _handleModifiedFormattingKey(key, keyboard);
    if (_showSuggestions || !_ctrl.isInListItem) return null;
    if (key == LogicalKeyboardKey.tab) {
      keyboard.isShiftPressed ? _ctrl.outdentList() : _ctrl.indentList();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter &&
        !_usesSoftKeyboard &&
        !keyboard.isShiftPressed) {
      // Enter trong mục danh sách tạo mục mới / thoát danh sách thay vì gửi;
      // Cmd/Ctrl+Enter luôn gửi (research QĐ-10).
      _insertNewline();
      return KeyEventResult.handled;
    }
    return null;
  }

  KeyEventResult? _handleModifiedFormattingKey(
    LogicalKeyboardKey key,
    HardwareKeyboard keyboard,
  ) {
    final shift = keyboard.isShiftPressed;
    void Function()? action;
    if (key == LogicalKeyboardKey.keyB) {
      action = () => _ctrl.toggleFlag(InlineFlag.bold);
    } else if (key == LogicalKeyboardKey.keyI) {
      action = () => _ctrl.toggleFlag(InlineFlag.italic);
    } else if (key == LogicalKeyboardKey.keyU) {
      action = () => _ctrl.toggleFlag(InlineFlag.underline);
    } else if (key == LogicalKeyboardKey.keyX && shift) {
      action = _toggleFormatPanel;
    } else if (key == LogicalKeyboardKey.keyZ) {
      action = shift ? _ctrl.redo : _ctrl.undo;
    } else if (key == LogicalKeyboardKey.keyY && !_usesCommandKey) {
      action = _ctrl.redo;
    } else if (key == LogicalKeyboardKey.enter) {
      action = _submit;
    }
    if (action == null) return null;
    action();
    return KeyEventResult.handled;
  }

  void _toggleComposerExpanded() {
    setState(() => _isComposerExpanded = !_isComposerExpanded);
    _focus.requestFocus();
  }

  Widget _buildFormatToolbar(bool isMobileLayout) => ComposerFormatToolbar(
    controller: _ctrl,
    onAfterAction: _focus.requestFocus,
    isExpanded: _isComposerExpanded,
    onToggleExpanded: isMobileLayout ? null : _toggleComposerExpanded,
  );

  void _restoreSavedDraft() {
    final draftKey = widget.draftKey;
    if (draftKey == null) return;
    final draft = widget.draftStore?.take(draftKey);
    if (draft == null) return;

    _ctrl.value = TextEditingValue(
      text: draft.text,
      selection: TextSelection.collapsed(offset: draft.text.length),
    );
    _hasText = draft.text.trim().isNotEmpty;
    _textLength = draft.text.length;
    _draftFiles.addAll(draft.files);
    _ctrl.restorePickedMentions(draft.mentions);
    _ctrl.restoreFormat(draft.format);
  }

  ComposerDraft get _currentDraft => ComposerDraft(
    // Lệnh `@GIF` đang gõ dở là thao tác tìm GIF, không phải nội dung tin nhắn.
    text: _gifQuery == null ? _ctrl.text : '',
    files: List.of(_draftFiles),
    mentions: _gifQuery == null ? _ctrl.pickedMentions : const [],
    format: _gifQuery == null ? _ctrl.format : ComposerFormatState.empty,
  );

  void _onFocusChange() {
    final isMobile = !kIsWeb && (io.Platform.isAndroid || io.Platform.isIOS);
    if (_focus.hasFocus) {
      if (_showPicker || _showImagePicker || _showMorePanel) {
        setState(() {
          _showPicker = false;
          _showImagePicker = false;
          _showMorePanel = false;
        });
        if (!isMobile && _pickerPortal.isShowing) {
          _pickerPortal.hide();
        }
      }
    }
  }

  int get _remainingDraftSlots => _maxDraftFiles - _draftFiles.length;

  Future<void> _addDraftImages() async {
    // Khung soạn thuộc về một hội thoại: người dùng đã bấm sang hội thoại khác
    // thì `mounted` là false và phần ảnh còn lại bị bỏ.
    await for (final image in widget.onPickDraftImages!(_remainingDraftSlots)) {
      if (!mounted) return;
      final isOverLimit = _remainingDraftSlots == 0;
      await _onPaste([image]);
      // Đã báo quá giới hạn: thôi nén các ảnh còn lại.
      if (isOverLimit) break;
    }
    if (mounted) _focus.requestFocus();
  }

  Future<void> _onPaste(List<ClipboardFile> files) async {
    if (!mounted || !widget.enabled) return;
    setState(() {
      if (files.length > _remainingDraftSlots) {
        AppToast.show(
          context,
          AppLocalizations.of(context)!.maxAttachmentsReached,
        );
        _draftFiles.addAll(files.take(_remainingDraftSlots));
      } else {
        _draftFiles.addAll(files);
      }
    });
  }

  /// Dán tệp bằng Ctrl/Cmd+V chỉ cần tự xử lý trên desktop native: web đã có
  /// sự kiện `paste` của trình duyệt (xem `ClipboardService`), còn mobile
  /// không có thao tác copy tệp từ hệ điều hành.
  bool get _supportsClipboardFilePaste =>
      !kIsWeb &&
      (io.Platform.isWindows || io.Platform.isMacOS || io.Platform.isLinux);

  /// Chen vào hành vi dán mặc định của `TextField` để ưu tiên ảnh/tệp trong
  /// clipboard. `EditableText` khai báo `PasteTextIntent` dạng overridable nên
  /// `Actions` bọc ngoài được gọi thay cho action gốc.
  /// Feature 040 — Hoàn tác/làm lại đi qua lịch sử riêng có định dạng, kể cả
  /// khi gọi từ menu chuột phải của ô soạn (ghi đè hành động mặc định của
  /// `EditableText`, vốn chỉ nhớ chữ).
  Widget _wrapWithFormattingUndo(Widget textField) => Actions(
    actions: {
      UndoTextIntent: CallbackAction<UndoTextIntent>(
        onInvoke: (_) {
          _ctrl.undo();
          return null;
        },
      ),
      RedoTextIntent: CallbackAction<RedoTextIntent>(
        onInvoke: (_) {
          _ctrl.redo();
          return null;
        },
      ),
    },
    child: textField,
  );

  Widget _wrapWithClipboardFilePaste(Widget textField) {
    if (!_supportsClipboardFilePaste) return textField;
    return Actions(
      actions: {
        PasteTextIntent: CallbackAction<PasteTextIntent>(
          onInvoke: (_) {
            unawaited(_pasteFromSystemClipboard());
            return null;
          },
        ),
      },
      child: textField,
    );
  }

  /// Menu chuột phải của ô soạn. Menu mặc định chỉ có mục "Dán" khi clipboard
  /// chứa CHỮ: vừa chụp màn hình xong, bấm chuột phải vào ô trống là không hiện
  /// gì. Ở nơi dán được tệp thì mục "Dán" luôn có và đi cùng đường với
  /// Ctrl/Cmd+V.
  Widget _buildComposerContextMenu(
    BuildContext context,
    EditableTextState editableTextState,
  ) {
    if (!_supportsClipboardFilePaste) {
      // Giữ đúng menu mặc định của TextField (iOS dùng menu hệ thống).
      return SystemContextMenu.isSupportedByField(editableTextState)
          ? SystemContextMenu.editableText(editableTextState: editableTextState)
          : AdaptiveTextSelectionToolbar.editableText(
              editableTextState: editableTextState,
            );
    }

    const typesBeforePaste = {
      ContextMenuButtonType.cut,
      ContextMenuButtonType.copy,
    };
    final defaultItems = editableTextState.contextMenuButtonItems.where(
      (item) => item.type != ContextMenuButtonType.paste,
    );
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: editableTextState.contextMenuAnchors,
      buttonItems: [
        ...defaultItems.where((item) => typesBeforePaste.contains(item.type)),
        ContextMenuButtonItem(
          type: ContextMenuButtonType.paste,
          onPressed: () {
            editableTextState.hideToolbar();
            unawaited(_pasteFromSystemClipboard());
          },
        ),
        ...defaultItems.where((item) => !typesBeforePaste.contains(item.type)),
      ],
    );
  }

  /// Ưu tiên ảnh/tệp; không có mới dán text. Đọc clipboard là bất đồng bộ nên
  /// không thể nhường lại cho action gốc (chỉ gọi được đồng bộ trong lúc
  /// invoke) — vì vậy nhánh text tự chèn vào ô soạn.
  ///
  /// Tệp đọc được giao thẳng cho chính khung soạn vừa nhận phím dán, không đi
  /// vòng qua nơi đăng ký dùng chung của [ClipboardService] (xem lý do ở đó).
  Future<void> _pasteFromSystemClipboard() async {
    if (!widget.enabled) return;

    final clipboardFiles = await ClipboardService.readClipboardFiles();
    if (!mounted) return;
    if (clipboardFiles.isNotEmpty) {
      await _onPaste(clipboardFiles);
      return;
    }

    final clipboardText = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (clipboardText == null || clipboardText.isEmpty || !mounted) return;
    _insertAtCursor(clipboardText);
  }

  /// Thay thao tác dán text mặc định: chèn tại con trỏ (đè vùng đang chọn) và
  /// cắt theo trần độ dài — `inputFormatters` của `TextField` không chạy khi
  /// controller bị gán trực tiếp.
  void _insertAtCursor(String text) {
    final value = _ctrl.value;
    final selection = value.selection;

    final merged = selection.isValid
        ? value.text.replaceRange(selection.start, selection.end, text)
        : value.text + text;
    final truncated = truncateMessageText(merged);

    final caret = selection.isValid
        ? selection.start + text.length
        : truncated.length;
    _ctrl.value = TextEditingValue(
      text: truncated,
      selection: TextSelection.collapsed(
        offset: caret.clamp(0, truncated.length),
      ),
    );
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _audioRecorder?.dispose();
    ClipboardService.unregisterPasteHandler(_onPaste);
    _saveDraftForNextVisit();
    _focus.removeListener(_onFocusChange);
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _saveDraftForNextVisit() {
    final draftKey = widget.draftKey;
    if (draftKey == null) return;
    widget.draftStore?.save(draftKey, _currentDraft);
  }

  /// Rect (toạ độ màn hình) của nút "..." — parent dùng để neo menu Tuỳ chọn
  /// khác ngay trên nút, kiểu Zalo. Null khi nút chưa gắn vào cây (composer
  /// đang ở chế độ ghi âm / chọn ảnh nên hàng nút bị ẩn).
  Rect? get moreButtonAnchor {
    final box = _moreBtnKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// Style Zalo — parent gọi khi bắt đầu trả lời tin của một người trong nhóm:
  /// chèn `@Tên ` vào đầu ô soạn rồi focus. Nếu đổi tin được trả lời thì
  /// mention auto cũ (còn nguyên ở đầu ô) được thay bằng mention mới; nếu ô đã
  /// nhắc người này rồi thì chỉ focus, không chèn trùng.
  void insertReplyMention({
    required String userId,
    required String displayName,
  }) {
    final name = displayName.trim();
    if (name.isEmpty) return;

    _removeStaleAutoReplyMention(exceptUserId: userId);
    if (!_alreadyMentions(userId, name)) {
      final label = '@$name';
      final text = '$label ${_ctrl.text}';
      _ctrl.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      final mention = MentionSpan(start: 0, userId: userId, label: label);
      _ctrl.addPickedMention(mention);
      _autoReplyMention = mention;
    }
    _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
    _focus.requestFocus();
  }

  /// Bỏ `@Tên ` auto-chèn cho tin trả lời trước nếu nó vẫn còn nguyên ở đầu ô
  /// và trỏ tới người khác.
  void _removeStaleAutoReplyMention({required String exceptUserId}) {
    final previous = _autoReplyMention;
    if (previous == null || previous.userId == exceptUserId) return;
    _autoReplyMention = null;
    final prefix = '${previous.label} ';
    final stillIntact = _ctrl.pickedMentions.any(
      (m) => m.start == 0 && m.userId == previous.userId,
    );
    if (!stillIntact || !_ctrl.text.startsWith(prefix)) return;
    _ctrl.value = TextEditingValue(
      text: _ctrl.text.substring(prefix.length),
      selection: TextSelection.collapsed(
        offset: _ctrl.text.length - prefix.length,
      ),
    );
  }

  /// Ô soạn đã nhắc [userId] chưa — kể cả khi gõ tay `@Tên` mà tên đó không
  /// trùng với ai khác trong nhóm (ô chưa có danh sách thành viên cũng vậy).
  bool _alreadyMentions(String userId, String name) {
    if (_ctrl.currentMentionSpans().any((m) => m.userId == userId)) {
      return true;
    }
    final members = widget.roomMembers ?? const <RoomMember>[];
    return !isAmbiguousMentionName(name, members) &&
        textMentionsName(_ctrl.text, name);
  }

  // Voice recording helper methods
  Future<void> startVoiceRecording() async {
    _audioRecorder ??= AudioRecorder();

    try {
      if (await _audioRecorder!.hasPermission()) {
        final tempDir = await getTemporaryDirectory();
        // Hộp xin quyền micro có thể treo lâu; người dùng đã sang hội thoại
        // khác thì khung soạn này không còn, đừng bắt đầu ghi.
        if (!mounted) return;
        final path =
            '${tempDir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
        _tempRecordPath = path;

        setState(() {
          _isRecordingMode = true;
          _isRecording = true;
          _recordSeconds = 0;
        });

        // Bắt đầu ghi âm với encoder AAC LC (phổ biến và nhẹ)
        await _audioRecorder!.start(
          const RecordConfig(encoder: AudioEncoder.aacLc),
          path: path,
        );

        _recordTimer?.cancel();
        _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (mounted) {
            setState(() {
              _recordSeconds++;
            });
            if (_recordSeconds >= 120) {
              // Tự động gửi sau 2 phút
              _submitVoiceRecording();
            }
          }
        });
      } else {
        if (mounted) {
          AppToast.show(
            context,
            AppLocalizations.of(context)!.micPermissionForVoice,
          );
        }
      }
    } catch (e) {
      debugPrint('Start recording failed: $e');
      if (mounted) {
        showErrorToast(context, e, action: 'Không thể bắt đầu ghi âm');
      }
      _cleanupRecord();
    }
  }

  Future<void> _cancelRecording() async {
    if (_audioRecorder == null) return;
    try {
      await _audioRecorder!.stop();
      if (_tempRecordPath != null) {
        final file = io.File(_tempRecordPath!);
        if (await file.exists()) {
          await file.delete();
        }
      }
    } catch (e) {
      debugPrint('Cancel recording error: $e');
    } finally {
      _cleanupRecord();
    }
  }

  Future<void> _submitVoiceRecording() async {
    if (_audioRecorder == null || !_isRecording) return;
    final durationMs = _recordSeconds * 1000;
    // Chốt nơi nhận ngay lúc bấm gửi: tải lên mất vài giây, trong lúc đó khung
    // soạn này có thể đã bị huỷ vì người dùng sang hội thoại khác.
    final sendVoice = widget.onSendVoice;
    _recordTimer?.cancel();

    try {
      final path = await _audioRecorder!.stop();
      if (path == null) {
        _cleanupRecord();
        return;
      }

      final file = io.File(path);
      if (!await file.exists()) {
        _cleanupRecord();
        return;
      }

      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        _cleanupRecord();
        return;
      }

      if (!mounted) return;
      setState(() {
        _isRecordingMode = false;
        _isRecording = false;
      });

      final repo = ref.read(attachmentRepositoryProvider);
      final filename = 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      final attachment = await repo.upload(
        bytes,
        filename: filename,
        durationMs: durationMs,
      );

      if (sendVoice != null) await sendVoice(attachment);

      // Xóa file tạm sau khi đã tải lên thành công
      try {
        await file.delete();
      } catch (_) {}
    } catch (e) {
      debugPrint('Submit voice recording error: $e');
      if (mounted) {
        showErrorToast(context, e, action: 'Gửi tin nhắn thoại thất bại');
      }
    } finally {
      _cleanupRecord();
    }
  }

  void _cleanupRecord() {
    _recordTimer?.cancel();
    _recordTimer = null;
    _tempRecordPath = null;
    // Chạy trong `finally` của các bước ghi/tải bất đồng bộ: khung soạn có thể
    // đã bị huỷ vì người dùng đổi hội thoại giữa chừng.
    if (!mounted) return;
    setState(() {
      _isRecordingMode = false;
      _isRecording = false;
      _recordSeconds = 0;
    });
  }

  String _formatSeconds(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  /// Thiết bị gõ bằng bàn phím mềm. Ở đó phím Enter theo kiểu Zalo: xuống
  /// dòng, còn gửi thì bấm nút gửi — bàn phím mềm không có Shift+Enter để
  /// phân biệt hai ý định.
  ///
  /// Không loại trừ web: bản web mở trên điện thoại cũng gõ bằng bàn phím mềm,
  /// và ở đó `defaultTargetPlatform` trả về android/iOS đúng như app native.
  /// Dùng `defaultTargetPlatform` thay `io.Platform` cũng để widget test lật
  /// được nền tảng qua `TargetPlatformVariant`.
  bool get _usesSoftKeyboard =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  /// Chèn xuống dòng tại con trỏ (Shift+Enter). Phải làm tay: ô soạn đặt
  /// `textInputAction: send` nên engine nuốt Enter thành hành động gửi và
  /// không bao giờ sinh newline, kể cả khi đang giữ Shift.
  void _insertNewline() {
    final value = _ctrl.value;
    if (value.text.length >= kMessageTextMaxLength) {
      AppToast.show(
        context,
        AppLocalizations.of(context)!.messageTooLong(kMessageTextMaxLength),
      );
      return;
    }

    final selection = value.selection;
    if (!selection.isValid) {
      final text = '${value.text}\n';
      _ctrl.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      return;
    }

    _ctrl.value = TextEditingValue(
      text: value.text.replaceRange(selection.start, selection.end, '\n'),
      selection: TextSelection.collapsed(offset: selection.start + 1),
    );
  }

  /// Cập nhật độ dài ô soạn cho bộ đếm, và báo một lần khi vừa chạm trần —
  /// [MessageLengthLimitingFormatter] chặn im lặng nên không nói thì user chỉ
  /// thấy gõ/dán mãi không vào.
  void _syncTextLength(String text) {
    final length = text.length;
    if (length == _textLength) return;

    final justHitLimit =
        length >= kMessageTextMaxLength && _textLength < kMessageTextMaxLength;
    setState(() => _textLength = length);
    if (justHitLimit && mounted) {
      AppToast.show(
        context,
        AppLocalizations.of(context)!.messageTooLong(kMessageTextMaxLength),
      );
    }
  }

  /// Bộ đếm ký tự dưới ô soạn. Ẩn khi còn nhiều hơn
  /// [kMessageTextCounterThreshold] ký tự để lúc soạn tin bình thường ô không
  /// bị nhiễu; chuyển đỏ khi đã chạm trần.
  Widget? _buildLengthCounter() {
    final remaining = kMessageTextMaxLength - _textLength;
    if (remaining > kMessageTextCounterThreshold) return null;

    return Text(
      '$_textLength/$kMessageTextMaxLength',
      style: TextStyle(
        fontSize: 11,
        color: remaining <= 0 ? AppColors.danger : AppColors.textSecondary,
      ),
    );
  }

  Future<void> _submit() async {
    // Ô soạn đang giữ lệnh `@GIF`, không phải nội dung để gửi đi.
    if (_gifQuery != null) return;
    if (await _sendComposed(_draftFiles) && mounted) _focus.requestFocus();
  }

  /// Gửi ảnh vừa chọn từ lưới ảnh trên điện thoại, kèm chữ đang gõ dở nếu có.
  ///
  /// Không gọi lại bàn phím như [_submit]: người dùng đang ở lưới ảnh, bàn phím
  /// bật lên sẽ che mất ảnh vừa gửi.
  Future<void> _sendPickedImages(List<ClipboardFile> images) =>
      _sendComposed([..._draftFiles, ...images]);

  /// Gửi chữ trong ô soạn cùng [files] rồi dọn ô. Trả `false` khi không gửi —
  /// ô soạn giữ nguyên để người dùng sửa.
  Future<bool> _sendComposed(List<ClipboardFile> files) async {
    // Emoticon cuối câu (`hí hí :)`) chưa có khoảng trắng phía sau nên chưa
    // được [EmoticonInputFormatter] chốt — đổi nốt trước khi gửi.
    // Feature 040 — dựng chữ gửi đi KÈM định dạng theo đúng chữ đó (mention đổi
    // thành `<@userId>`, emoticon, cắt khoảng trắng đều dời vị trí định dạng).
    final outgoing = _ctrl.buildOutgoing(
      members: widget.roomMembers ?? const [],
      transformPlainText: messageTextFromComposer,
    );
    final text = outgoing.text;
    if ((text.isEmpty && files.isEmpty) || !widget.enabled) return false;
    // Chốt chặn cuối, đo trên text SẼ GỬI: emoji/mention chèn qua controller
    // không đi qua inputFormatters, và `@Tên` đổi thành `<@userId>` dài hơn —
    // ô soạn chưa tới trần vẫn có thể vượt trần máy chủ.
    if (text.length > kMessageTextMaxLength) {
      AppToast.show(
        context,
        AppLocalizations.of(context)!.messageTooLong(kMessageTextMaxLength),
      );
      return false;
    }

    // Chép trước khi dọn: [files] có thể chính là [_draftFiles].
    final filesToSend = List<ClipboardFile>.of(files);
    _ctrl.clear();
    _ctrl.resetHistory();
    setState(() {
      _draftFiles.clear();
      _hasText = false;
      _isComposerExpanded = false;
      _showImagePicker = false;
    });
    await widget.onSend(
      text,
      filesToSend,
      outgoing.mentionedUserIds,
      outgoing.mentionsAll,
      outgoing.format,
    );
    return true;
  }

  /// Cụm nút bên phải input (style Zalo): Emoji popover + (QuickLike/Send).
  /// Emoji button wrap trong [OverlayPortal] để popover float trên content
  /// chat thay vì chiếm chỗ trong composer.
  Widget _buildTrailingAction() {
    final l10n = AppLocalizations.of(context)!;
    // Kiểu Viber: ô trống thì nút tròn bên phải là micro (ghi âm), có chữ
    // thì thành nút gửi.
    final showMic = !_hasText && _draftFiles.isEmpty;
    final sendOrLike = showMic
        ? _SolidRoundButton(
            icon: AppIcons.microphone,
            tooltip: l10n.voiceMessage,
            onPressed: widget.enabled ? startVoiceRecording : null,
          )
        : _SolidRoundButton(
            icon: AppIcons.send,
            tooltip: l10n.send,
            onPressed: (_hasText || _draftFiles.isNotEmpty) && widget.enabled
                ? _submit
                : null,
          );

    final isMobile = !kIsWeb && (io.Platform.isAndroid || io.Platform.isIOS);
    final emojiBtn = IconButton(
      key: _emojiBtnKey,
      tooltip: 'Emoji',
      onPressed: widget.enabled
          ? () => _toggleUnifiedPicker(
              PickerTab.emoji,
              anchor: _PickerAnchor.emojiButton,
            )
          : null,
      icon: Icon(
        AppIcons.emoji,
        size: 22,
        color: (_showPicker && _activePickerTab == PickerTab.emoji)
            ? AppColors.brandBlue
            : AppColors.textSecondary,
      ),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isMobile)
          emojiBtn
        else
          OverlayPortal(
            controller: _pickerPortal,
            overlayChildBuilder: _buildUnifiedPopover,
            child: CompositedTransformTarget(
              link: _emojiBtnLink,
              child: emojiBtn,
            ),
          ),
        sendOrLike,
      ],
    );
  }

  /// Hàng biểu tượng nét mảnh nằm cùng dòng, bên trái ô nhập, theo thứ tự
  /// Viber desktop: + (tệp) · ảnh · danh thiếp · bình chọn (khi được phép) ·
  /// nhãn dán · định dạng · ···. Ghi âm / gửi là nút tròn bên phải.
  Widget _buildDesktopInlineActions(AppLocalizations l10n) {
    return ComposerActionRail(
      actions: [
        ComposerAction(
          // Viber: nút + mở thẳng hộp chọn tệp, không có menu.
          icon: AppIcons.add,
          tooltip: widget.onPickFile == null
              ? l10n.attachFileComingSoon
              : l10n.attachFile,
          onTap: widget.onPickFile ?? () => _showComingSoon(l10n.attachFile),
        ),
        ComposerAction(
          icon: AppIcons.image,
          tooltip: widget.onPickImages == null
              ? l10n.imagesComingSoon
              : _galleryLabel(l10n),
          onTap:
              widget.onPickImages ?? () => _showComingSoon(_galleryLabel(l10n)),
        ),
        if (widget.onPickContact != null)
          ComposerAction(
            icon: AppIcons.contacts,
            tooltip: l10n.shareContact,
            onTap: widget.onPickContact!,
          ),
        if (widget.onCreatePoll != null)
          ComposerAction(
            icon: AppIcons.poll,
            tooltip: l10n.pollCreateTitle,
            onTap: widget.onCreatePoll!,
          ),
        ComposerAction(
          key: _stickerBtnKey,
          // Mặt cười giống Zalo nhưng có dấu "+" để không trùng
          // hệt nút emoji ở cuối ô nhập (hai nút mở hai tab khác
          // nhau của cùng bảng chọn).
          icon: AppIcons.sticker,
          tooltip: widget.onPickSticker == null
              ? l10n.stickerComingSoon
              : l10n.sticker,
          active: _showPicker && _activePickerTab == PickerTab.sticker,
          onTap: widget.onPickSticker == null
              ? () => _showComingSoon(l10n.sticker)
              : () => _toggleUnifiedPicker(
                  PickerTab.sticker,
                  anchor: _PickerAnchor.composerTopLeft,
                ),
        ),
        ComposerAction(
          icon: AppIcons.textFormat,
          tooltip: l10n.formatText,
          active: _showFormatPanel,
          onTap: _toggleFormatPanel,
        ),
        ComposerAction(
          key: _moreBtnKey,
          icon: AppIcons.more,
          tooltip: widget.onMore == null
              ? l10n.moreOptionsComingSoon
              : l10n.moreOptions,
          onTap: widget.onMore ?? () => _showComingSoon(l10n.moreOptions),
        ),
      ],
    );
  }

  /// Feature 007 — Chèn `emoji` vào vị trí cursor hiện tại. Nếu composer chưa
  /// focus / selection invalid → append cuối.
  void _insertEmoji(String emoji) {
    final sel = _ctrl.selection;
    final text = _ctrl.text;
    if (!sel.isValid) {
      _ctrl.value = TextEditingValue(
        text: '$text$emoji',
        selection: TextSelection.collapsed(offset: text.length + emoji.length),
      );
      return;
    }
    final newText = text.replaceRange(sel.start, sel.end, emoji);
    _ctrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: sel.start + emoji.length),
    );
  }

  /// Bật/tắt chế độ tìm GIF theo nội dung ô soạn.
  ///
  /// Chỉ chạy ở bố cục hẹp: dải GIF thay chỗ bàn phím mềm, còn desktop đã có
  /// tab GIF trong bảng chọn nổi nên không cần lối vào thứ hai.
  void _checkGifCommand() {
    final available = widget.onPickGif != null && usesMobileUi(context);
    final match = available ? _gifCommandPattern.firstMatch(_ctrl.text) : null;
    final next = match == null ? null : (match.group(1) ?? '').trim();
    if (next == _gifQuery) return;
    setState(() {
      _gifQuery = next;
      if (next != null) {
        // Dải GIF và các panel dưới ô soạn tranh nhau cùng một khoảng chỗ.
        _showPicker = false;
        _showImagePicker = false;
        _showMorePanel = false;
        _showFormatPanel = false;
      }
    });
  }

  /// Điền sẵn lệnh `@GIF ` rồi gọi bàn phím — lối vào cho người không biết gõ
  /// lệnh, dùng từ ô "GIF" của lưới tiện ích.
  void _enterGifMode() {
    const text = '$_gifCommandPrefix ';
    _ctrl.value = const TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _openKeyboard();
  }

  /// Rời chế độ GIF: xoá lệnh khỏi ô soạn, giữ bàn phím để gõ tiếp tin nhắn.
  void _exitGifMode() {
    _ctrl.clear();
    _openKeyboard();
  }

  /// Ghi từ khoá gợi ý vào sau lệnh, giữ nguyên chế độ GIF.
  void _applyGifKeyword(String keyword) {
    final text = '$_gifCommandPrefix $keyword';
    _ctrl.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _checkMentions() {
    // Ở chế độ GIF, `@gif` không phải là mention đang gõ dở.
    if (_gifQuery != null) {
      _hideSuggestions();
      return;
    }
    final text = _ctrl.text;
    final sel = _ctrl.selection;
    if (!sel.isValid) {
      _hideSuggestions();
      return;
    }
    final cursorIndex = sel.start;
    final textBeforeCursor = text.substring(0, cursorIndex);
    final lastAt = textBeforeCursor.lastIndexOf('@');
    if (lastAt >= 0) {
      final isWordStart =
          lastAt == 0 ||
          textBeforeCursor[lastAt - 1] == ' ' ||
          textBeforeCursor[lastAt - 1] == '\n';
      if (isWordStart) {
        final query = textBeforeCursor.substring(lastAt + 1);
        if (!query.contains('\n')) {
          final filtered = _getFilteredSuggestions(query);
          if (filtered.isNotEmpty) {
            if (!_showSuggestions || _suggestionQuery != query) {
              setState(() {
                _showSuggestions = true;
                _suggestionQuery = query;
                _selectedSuggestionIndex = 0;
              });
            }
            if (!_suggestionsPortal.isShowing) {
              _suggestionsPortal.show();
            }
            return;
          }
        }
      }
    }
    _hideSuggestions();
  }

  void _hideSuggestions() {
    if (_showSuggestions) {
      setState(() {
        _showSuggestions = false;
        _suggestionQuery = '';
        _selectedSuggestionIndex = 0;
      });
    }
    if (_suggestionsPortal.isShowing) {
      _suggestionsPortal.hide();
    }
  }

  void _applySuggestion(MentionSuggestion item) {
    final text = _ctrl.text;
    final sel = _ctrl.selection;
    if (!sel.isValid) return;

    final cursorIndex = sel.start;
    final textBeforeCursor = text.substring(0, cursorIndex);
    final lastAt = textBeforeCursor.lastIndexOf('@');
    if (lastAt >= 0) {
      final beforeAt = text.substring(0, lastAt);
      final afterCursor = text.substring(cursorIndex);
      final inserted = '${item.code} ';
      final newText = '$beforeAt$inserted$afterCursor';

      _ctrl.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: lastAt + inserted.length),
      );
      if (item.type == MentionSuggestionType.member) {
        _ctrl.addPickedMention(
          MentionSpan(start: lastAt, userId: item.id, label: item.code),
        );
      }
    }
    _hideSuggestions();
    _focus.requestFocus();
  }

  List<MentionSuggestion> _getAllSuggestions() {
    final list = <MentionSuggestion>[];
    final isGroup =
        widget.roomMembers != null && widget.roomMembers!.isNotEmpty;

    if (isGroup) {
      list.add(
        MentionSuggestion(
          type: MentionSuggestionType.preset,
          id: '@All',
          displayName: AppLocalizations.of(context)!.mentionAllName,
          description: AppLocalizations.of(context)!.mentionAllDesc,
          code: '@All',
        ),
      );
    }

    if (widget.roomMembers != null) {
      for (final m in widget.roomMembers!) {
        list.add(
          MentionSuggestion(
            type: MentionSuggestionType.member,
            id: m.userId,
            displayName: m.displayName,
            // Username là duy nhất — phân biệt được hai người trùng tên.
            description: '@${m.username}',
            code: '@${m.displayName}',
            avatar: m.avatar,
          ),
        );
      }
    }

    list.add(
      MentionSuggestion(
        type: MentionSuggestionType.preset,
        id: '@GIF',
        displayName: AppLocalizations.of(context)!.mentionGifName,
        description: AppLocalizations.of(context)!.mentionGifDesc,
        code: '@GIF',
      ),
    );

    list.add(
      MentionSuggestion(
        type: MentionSuggestionType.preset,
        id: '@STICKER',
        displayName: AppLocalizations.of(context)!.mentionStickerName,
        description: AppLocalizations.of(context)!.mentionStickerDesc,
        code: '@STICKER',
      ),
    );

    return list;
  }

  List<MentionSuggestion> _getFilteredSuggestions(String query) {
    final alreadyMentioned = _userIdsMentionedOutsideActiveQuery();
    final q = query.toLowerCase();
    return _getAllSuggestions().where((item) {
      final isMember = item.type == MentionSuggestionType.member;
      if (isMember && alreadyMentioned.contains(item.id)) return false;
      if (q.isEmpty) return true;
      return item.displayName.toLowerCase().contains(q) ||
          item.code.toLowerCase().contains(q) ||
          (isMember && item.description.toLowerCase().contains(q));
    }).toList();
  }

  /// userId đã được nhắc ở chỗ khác trong ô — bỏ qua đoạn `@query` đang gõ dở
  /// trước con trỏ, nếu không gõ tay đủ `@Tên` thì chính người đó bị ẩn khỏi
  /// gợi ý ngay lúc đang chọn.
  Set<String> _userIdsMentionedOutsideActiveQuery() {
    final sel = _ctrl.selection;
    final cursor = sel.isValid ? sel.start : _ctrl.text.length;
    final activeStart = _ctrl.text.substring(0, cursor).lastIndexOf('@');
    return {
      for (final mention in _ctrl.currentMentionSpans())
        if (activeStart < 0 || !mention.overlaps(activeStart, cursor))
          mention.userId,
    };
  }

  Widget _buildSuggestionsPopover(BuildContext context) {
    return MentionSuggestionsPopover(
      suggestions: _getFilteredSuggestions(_suggestionQuery),
      selectedIndex: _selectedSuggestionIndex,
      link: _suggestionsLink,
      onSelect: _applySuggestion,
      onDismiss: _hideSuggestions,
    );
  }

  /// Feature 007 — Toggle popover emoji picker style Zalo (floating overlay
  /// anchored với nút emoji, không chiếm chỗ trong composer). Click ngoài
  /// popover → đóng tự động (xử lý qua barrier full-screen trong overlay).
  void _toggleUnifiedPicker(
    PickerTab tab, {
    _PickerAnchor anchor = _PickerAnchor.emojiButton,
  }) {
    _pickerAnchor = anchor;
    // Bảng chọn và dải GIF cùng chiếm chỗ bàn phím vừa nhả — mở bảng thì rời
    // chế độ GIF (ô soạn lúc này chỉ chứa lệnh nên xoá đi không mất gì).
    if (_gifQuery != null) _ctrl.clear();
    final isMobile = !kIsWeb && (io.Platform.isAndroid || io.Platform.isIOS);
    if (isMobile) {
      if (_showPicker) {
        if (_activePickerTab == tab) {
          setState(() {
            _showPicker = false;
          });
          _focus.requestFocus();
        } else {
          setState(() {
            _activePickerTab = tab;
          });
        }
      } else {
        setState(() {
          _showPicker = true;
          _activePickerTab = tab;
          _showFormatPanel = false;
          _showImagePicker = false;
          _showMorePanel = false;
        });
        _focus.unfocus();
      }
      return;
    }

    if (_pickerPortal.isShowing) {
      if (_activePickerTab == tab) {
        _pickerPortal.hide();
        setState(() {
          _showPicker = false;
          _isPickerExpanded = false;
        });
        _focus.requestFocus();
      } else {
        setState(() {
          _activePickerTab = tab;
        });
      }
    } else {
      setState(() {
        _showPicker = true;
        _activePickerTab = tab;
        _showFormatPanel = false;
        _isPickerExpanded = false;
        _showImagePicker = false;
      });
      _pickerPortal.show();
    }
  }

  Widget _buildImagePickerButton(AppLocalizations l10n) => IconButton(
    tooltip: _galleryLabel(l10n),
    icon: Icon(_showImagePicker ? Icons.image : AppIcons.image, size: 24),
    color: _showImagePicker ? AppColors.brandBlue : AppColors.textSecondary,
    onPressed: widget.enabled ? _toggleImagePicker : null,
  );

  void _toggleImagePicker() {
    if (_showImagePicker) {
      setState(() {
        _showImagePicker = false;
      });
      _focus.requestFocus();
    } else {
      setState(() {
        _showImagePicker = true;
        _showPicker = false;
        _showFormatPanel = false;
        _showMorePanel = false;
      });
      _focus.unfocus();
    }
  }

  /// Nút "…" lật qua lại giữa lưới tiện ích và bàn phím: mở lưới thì thu bàn
  /// phím để lưới chiếm đúng chỗ vừa nhả ra (giống Zalo), bấm lần nữa thì thu
  /// lưới và gọi bàn phím trở lại.
  void _toggleMorePanel() {
    if (_showMorePanel) {
      setState(() => _showMorePanel = false);
      _openKeyboard();
      return;
    }
    setState(() {
      _showMorePanel = true;
      _showPicker = false;
      _showImagePicker = false;
      _showFormatPanel = false;
    });
    _focus.unfocus();
  }

  /// Chiều cao panel đang bung dưới ô soạn (lưới tiện ích / emoji / chọn ảnh);
  /// 0 khi không panel nào mở. Màn chat dùng số này làm mốc "vuốt tới đây thì
  /// đóng", đúng như mốc vùng bàn phím.
  ///
  /// Luôn 0 ở bố cục máy tính: ở đó bảng chọn là popover neo vào composer chứ
  /// không chiếm chỗ dưới ô soạn, đóng nó phải qua [_pickerPortal].
  double get openPanelHeight {
    if (!usesMobileUi(context)) return 0;
    if (_showMorePanel) return _morePanelHeight;
    if (_showPicker) return _panelHeight;
    if (_showImagePicker) return _imagePickerHeight;
    return 0;
  }

  /// Đóng panel đang mở. Không gọi bàn phím lên: người dùng vừa vuốt để dẹp
  /// panel đi chứ không phải để gõ tiếp.
  void closeOpenPanel() {
    if (openPanelHeight == 0) return;
    setState(() {
      _showMorePanel = false;
      _showPicker = false;
      _showImagePicker = false;
    });
  }

  /// Trả focus về ô soạn và gọi bàn phím mềm lên.
  ///
  /// Chỉ `requestFocus` là chưa đủ: nếu ô soạn vẫn đang giữ focus (bàn phím bị
  /// panel đẩy đi nhưng focus không đổi) thì Flutter coi như không có gì thay
  /// đổi và không gửi lệnh show xuống nền tảng — phải gọi thẳng kênh TextInput
  /// sau khi panel đã tháo khỏi cây widget.
  void _openKeyboard() {
    _focus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    });
  }

  /// Chạy [action] từ một ô của lưới rồi thu lưới lại — mỗi tiện ích đều mở
  /// dialog / panel riêng nên giữ lưới mở sẽ che mất nội dung.
  void _runMoreAction(VoidCallback action) {
    setState(() => _showMorePanel = false);
    action();
  }

  String _galleryLabel(AppLocalizations l10n) =>
      galleryPickerIncludesVideo ? l10n.photosAndVideos : l10n.images;

  /// Các ô tiện ích của lưới, xếp theo thứ tự Zalo: nhóm nội dung mới trước,
  /// nhóm chia sẻ / định dạng sau. Ô nào thiếu callback (ngữ cảnh không hỗ
  /// trợ) thì không hiện, tránh dẫn người dùng vào ngõ cụt.
  List<ComposerMoreItem> _buildMoreItems(AppLocalizations l10n) {
    return [
      if (widget.onShareLocation != null)
        ComposerMoreItem(
          icon: Icons.location_on,
          label: l10n.location,
          color: const Color(0xFFF2705B),
          onTap: () => _runMoreAction(widget.onShareLocation!),
        ),
      if (widget.onPickFile != null)
        ComposerMoreItem(
          icon: Icons.insert_drive_file,
          label: l10n.composerFileAction,
          color: const Color(0xFF3B49DF),
          onTap: () => _runMoreAction(widget.onPickFile!),
        ),
      if (widget.onCreateAppointment != null)
        ComposerMoreItem(
          icon: Icons.alarm,
          label: l10n.appointment,
          color: const Color(0xFFE7395E),
          onTap: () => _runMoreAction(widget.onCreateAppointment!),
        ),
      if (widget.onCreatePoll != null)
        ComposerMoreItem(
          icon: Icons.bar_chart,
          label: l10n.poll,
          color: const Color(0xFF21C17A),
          onTap: () => _runMoreAction(widget.onCreatePoll!),
        ),
      if (widget.onCreateNote != null)
        ComposerMoreItem(
          icon: Icons.sticky_note_2,
          label: l10n.note,
          color: const Color(0xFFF5A623),
          onTap: () => _runMoreAction(widget.onCreateNote!),
        ),
      if (widget.onPickContact != null)
        ComposerMoreItem(
          icon: Icons.contact_page,
          label: l10n.shareContact,
          color: const Color(0xFF2D9CDB),
          onTap: () => _runMoreAction(widget.onPickContact!),
        ),
      if (widget.onOpenMyDocuments != null)
        ComposerMoreItem(
          icon: MyDocumentsIdentity.icon,
          label: MyDocumentsIdentity.title,
          color: MyDocumentsIdentity.accent,
          onTap: () => _runMoreAction(widget.onOpenMyDocuments!),
        ),
      if (widget.onPickImages != null)
        ComposerMoreItem(
          icon: Icons.photo_library,
          label: _galleryLabel(l10n),
          color: const Color(0xFF00B8D9),
          onTap: () => _runMoreAction(widget.onPickImages!),
        ),
      ComposerMoreItem(
        icon: Icons.mic,
        label: l10n.voiceMessage,
        color: AppColors.brandBlue,
        onTap: () => _runMoreAction(startVoiceRecording),
      ),
      if (widget.onPickSticker != null)
        ComposerMoreItem(
          icon: Icons.add_reaction,
          label: l10n.sticker,
          color: const Color(0xFF8B5CF6),
          onTap: () =>
              _runMoreAction(() => _toggleUnifiedPicker(PickerTab.sticker)),
        ),
      if (widget.onPickGif != null)
        ComposerMoreItem(
          iconText: 'GIF',
          label: '@GIF',
          color: const Color(0xFF27AE60),
          // Lưới tiện ích chỉ có ở bố cục hẹp, nơi GIF hiện thành dải ngang
          // ngay trên ô soạn thay vì một tab của bảng chọn.
          onTap: () => _runMoreAction(_enterGifMode),
        ),
      ComposerMoreItem(
        iconText: 'Aa',
        label: l10n.formatText,
        color: const Color(0xFFD4A017),
        onTap: () => _runMoreAction(_toggleFormatPanel),
      ),
    ];
  }

  Widget _buildUnifiedPopover(BuildContext overlayContext) {
    final popW = _isPickerExpanded ? 550.0 : 360.0;
    final popH = _isPickerExpanded ? 500.0 : 380.0;
    final myUserId = ref.watch(myUserIdProvider).valueOrNull ?? '';

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () {
              _pickerPortal.hide();
              setState(() {
                _showPicker = false;
                _isPickerExpanded = false;
              });
            },
          ),
        ),
        CompositedTransformFollower(
          link: switch (_pickerAnchor) {
            _PickerAnchor.emojiButton => _emojiBtnLink,
            _PickerAnchor.composerTopLeft => _composerLink,
          },
          showWhenUnlinked: false,
          // Neo vào nút emoji thì bung lên NGAY TRÊN nút, canh mép phải theo
          // nút; neo vào composer thì canh mép trái như cũ (nút sticker nằm
          // ở góc trên bên trái).
          targetAnchor: switch (_pickerAnchor) {
            _PickerAnchor.emojiButton => Alignment.topRight,
            _PickerAnchor.composerTopLeft => Alignment.topLeft,
          },
          followerAnchor: switch (_pickerAnchor) {
            _PickerAnchor.emojiButton => Alignment.bottomRight,
            _PickerAnchor.composerTopLeft => Alignment.bottomLeft,
          },
          offset: switch (_pickerAnchor) {
            _PickerAnchor.emojiButton => const Offset(0, -8),
            _PickerAnchor.composerTopLeft => const Offset(8, -8),
          },
          child: Material(
            elevation: 8,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: popW,
              height: popH,
              child: UnifiedComposerPicker(
                initialTab: _activePickerTab,
                userId: myUserId,
                isExpanded: _isPickerExpanded,
                onToggleExpand: () {
                  setState(() {
                    _isPickerExpanded = !_isPickerExpanded;
                  });
                },
                onTabChanged: (tab) {
                  setState(() {
                    _activePickerTab = tab;
                  });
                },
                onPickEmoji: (emoji) => _insertEmoji(emoji),
                onPickGif: (gif) {
                  _pickerPortal.hide();
                  setState(() {
                    _showPicker = false;
                    _isPickerExpanded = false;
                  });
                  widget.onPickGif?.call(gif);
                },
                onPickSticker: (sticker) {
                  _pickerPortal.hide();
                  setState(() {
                    _showPicker = false;
                    _isPickerExpanded = false;
                  });
                  widget.onPickSticker?.call(sticker);
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _toggleFormatPanel() {
    setState(() {
      _showFormatPanel = !_showFormatPanel;
      if (_showFormatPanel) {
        _showImagePicker = false;
        _showPicker = false;
        _showMorePanel = false;
        if (_pickerPortal.isShowing) {
          _pickerPortal.hide();
          _isPickerExpanded = false;
        }
      }
    });
  }

  void _showComingSoon(String label) {
    final l10n = AppLocalizations.of(context)!;
    AppToast.show(context, l10n.featureComingSoon(label));
  }

  /// Ghi lại chiều cao bàn phím mềm mỗi lần nó hiện, để panel bung ra sau đó
  /// thế đúng chỗ vừa nhả — không đọc `MediaQuery.viewInsets` vì `Scaffold`
  /// (resizeToAvoidBottomInset) đã trừ sạch phần này khỏi body, phải hỏi thẳng
  /// [FlutterView].
  void _measureKeyboardHeight(BuildContext context) {
    final view = View.of(context);
    final ratio = view.devicePixelRatio;
    if (ratio <= 0) return;
    final keyboardHeight = view.viewInsets.bottom / ratio;
    if (keyboardHeight <= 0) return;
    // Composer nằm trong SafeArea nên lề dưới (home indicator) sẽ được chèn
    // lại bên dưới panel — trừ ra để tổng chiều cao khớp đúng bàn phím.
    _lastKeyboardHeight = keyboardHeight - view.viewPadding.bottom / ratio;
  }

  /// Chiều cao dành cho panel emoji/sticker bung dưới ô soạn. Kẹp trong khoảng
  /// an toàn phòng khi hệ điều hành báo số bất thường (bàn phím nổi, bàn phím
  /// ngoài cắm rời).
  double get _panelHeight {
    if (_lastKeyboardHeight <= 0) return _defaultPanelHeight;
    return _lastKeyboardHeight.clamp(_minPanelHeight, _maxPanelHeight);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isMobileLayout = usesMobileUi(context);
    final myUserId = ref.watch(myUserIdProvider).valueOrNull ?? '';
    final showTrailingIcons = !_hasText && _draftFiles.isEmpty;
    _measureKeyboardHeight(context);

    return OverlayPortal(
      controller: _suggestionsPortal,
      overlayChildBuilder: _buildSuggestionsPopover,
      child: CompositedTransformTarget(
        link: _composerLink,
        child: Container(
          decoration: const BoxDecoration(
            color: AppColors.paneBg,
            border: Border(top: BorderSide(color: AppColors.divider, width: 1)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!widget.enabled && widget.disabledReason != null)
                  _DisabledBanner(reason: widget.disabledReason!),
                if (widget.replyPreview != null) widget.replyPreview!,
                if (_draftFiles.isNotEmpty)
                  DraftAttachmentsPreview(
                    files: _draftFiles,
                    onRemove: (index) {
                      setState(() {
                        _draftFiles.removeAt(index);
                      });
                    },
                    onRemoveAll: () => setState(_draftFiles.clear),
                    onAddImages:
                        widget.enabled &&
                            widget.onPickDraftImages != null &&
                            _remainingDraftSlots > 0
                        ? _addDraftImages
                        : null,
                  ),
                if (!isMobileLayout && _showFormatPanel)
                  _buildFormatToolbar(isMobileLayout),
                // Mobile không có hàng nút trên đầu composer nên thanh định
                // dạng bám ngay trên ô soạn, mở từ ô "Aa" của lưới tiện ích.
                if (isMobileLayout && _showFormatPanel)
                  _buildFormatToolbar(isMobileLayout),
                // Dải GIF bám ngay trên ô soạn, bàn phím giữ nguyên: gõ tiếp
                // sau `@GIF` là kết quả đổi theo.
                if (isMobileLayout && _gifQuery != null)
                  GifInlineBar(
                    query: _gifQuery!,
                    onPickGif: (gif) {
                      _ctrl.clear();
                      widget.onPickGif?.call(gif);
                    },
                    onPickKeyword: _applyGifKeyword,
                  ),
                _isRecordingMode
                    ? Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              icon: const Icon(
                                AppIcons.delete,
                                color: AppColors.unreadRed,
                              ),
                              tooltip: AppLocalizations.of(
                                context,
                              )!.cancelRecording,
                              onPressed: _cancelRecording,
                            ),
                            const SizedBox(width: 12),
                            const RecordingIndicator(),
                            const SizedBox(width: 8),
                            Text(
                              AppLocalizations.of(context)!.recording,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              _formatSeconds(_recordSeconds),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: AppColors.brandBlue,
                              ),
                            ),
                            const SizedBox(width: 16),
                            IconButton(
                              icon: const Icon(
                                AppIcons.send,
                                color: AppColors.brandBlue,
                              ),
                              tooltip: AppLocalizations.of(
                                context,
                              )!.sendVoiceMessage,
                              onPressed: _submitVoiceRecording,
                            ),
                          ],
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (!isMobileLayout)
                              _buildDesktopInlineActions(l10n),
                            if (isMobileLayout)
                              IconButton(
                                key: _emojiBtnKey,
                                tooltip: 'Emoji',
                                onPressed: widget.enabled
                                    ? () =>
                                          _toggleUnifiedPicker(PickerTab.emoji)
                                    : null,
                                icon: Icon(
                                  AppIcons.emoji,
                                  size: 24,
                                  color:
                                      (_showPicker &&
                                          _activePickerTab == PickerTab.emoji)
                                      ? AppColors.brandBlue
                                      : AppColors.textSecondary,
                                ),
                              ),
                            Expanded(
                              child: CompositedTransformTarget(
                                link: _suggestionsLink,
                                child: _wrapWithClipboardFilePaste(
                                  _wrapWithFormattingUndo(
                                    TextField(
                                      controller: _ctrl,
                                      focusNode: _focus,
                                      enabled: widget.enabled,
                                      contextMenuBuilder:
                                          _buildComposerContextMenu,
                                      minLines: _isComposerExpanded
                                          ? _expandedMinLines
                                          : 1,
                                      maxLines: _isComposerExpanded
                                          ? _expandedMaxLines
                                          : _collapsedMaxLines,
                                      inputFormatters: [
                                        const MessageLengthLimitingFormatter(),
                                        _emoticonFormatter,
                                      ],
                                      // Mobile: phím Enter của bàn phím mềm xuống
                                      // dòng, gửi bằng nút gửi — giống Zalo. Máy
                                      // có bàn phím vật lý giữ Enter = gửi,
                                      // Shift+Enter = xuống dòng.
                                      textInputAction: _usesSoftKeyboard
                                          ? TextInputAction.newline
                                          : TextInputAction.send,
                                      onSubmitted: _usesSoftKeyboard
                                          ? null
                                          : (_) => _submit(),
                                      decoration: InputDecoration(
                                        // Kiểu Zalo PC: đang mở thanh định
                                        // dạng thì gợi ý phím tắt của nó.
                                        hintText:
                                            _showFormatPanel && !isMobileLayout
                                            ? l10n.formatHintWithShortcut(
                                                ComposerFormatToolbar.shortcutLabel(
                                                  'X',
                                                  shift: true,
                                                ),
                                              )
                                            : l10n.inputMessageHint,
                                        // Kiểu Viber: ô nhập nằm thẳng trên
                                        // nền trắng của composer, không khung.
                                        filled: false,
                                        isDense: true,
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        disabledBorder: InputBorder.none,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 10,
                                            ),
                                        // Bộ đếm chỉ hiện khi sắp chạm trần; xem
                                        // [_buildLengthCounter].
                                        counter: _buildLengthCounter(),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (isMobileLayout) ...[
                              if (_gifQuery != null)
                                IconButton(
                                  tooltip: AppLocalizations.of(
                                    context,
                                  )!.exitGifSearch,
                                  icon: const Icon(Icons.close, size: 24),
                                  color: AppColors.textSecondary,
                                  onPressed: _exitGifMode,
                                )
                              else if (showTrailingIcons) ...[
                                IconButton(
                                  key: _moreBtnKey,
                                  tooltip: l10n.moreOptions,
                                  icon: const Icon(AppIcons.more, size: 24),
                                  color: _showMorePanel
                                      ? AppColors.brandBlue
                                      : AppColors.textSecondary,
                                  onPressed: widget.enabled
                                      ? _toggleMorePanel
                                      : null,
                                ),
                                IconButton(
                                  icon: const Icon(
                                    AppIcons.microphone,
                                    size: 24,
                                  ),
                                  color: AppColors.textSecondary,
                                  onPressed: startVoiceRecording,
                                ),
                                _buildImagePickerButton(l10n),
                              ] else ...[
                                // Giữ nút ảnh khi đã gõ chữ: đó là lúc cần nó để
                                // gửi ảnh kèm lời nhắn.
                                _buildImagePickerButton(l10n),
                                _SolidRoundButton(
                                  icon: AppIcons.send,
                                  tooltip: l10n.send,
                                  onPressed: widget.enabled ? _submit : null,
                                ),
                              ],
                            ] else ...[
                              _buildTrailingAction(),
                            ],
                          ],
                        ),
                      ),
                if (isMobileLayout && _showPicker)
                  SwipeDownDismissPanel(
                    height: _panelHeight,
                    onDismissed: () => setState(() => _showPicker = false),
                    child: UnifiedComposerPicker(
                      initialTab: _activePickerTab,
                      userId: myUserId,
                      variant: ComposerPickerVariant.mobile,
                      isExpanded: false,
                      onToggleExpand: () {},
                      onTabChanged: (tab) {
                        setState(() {
                          _activePickerTab = tab;
                        });
                      },
                      onPickEmoji: (emoji) => _insertEmoji(emoji),
                      onPickGif: (gif) {
                        setState(() {
                          _showPicker = false;
                        });
                        widget.onPickGif?.call(gif);
                      },
                      onPickSticker: (sticker) {
                        setState(() {
                          _showPicker = false;
                        });
                        widget.onPickSticker?.call(sticker);
                      },
                    ),
                  ),
                if (isMobileLayout && _showMorePanel)
                  SwipeDownDismissPanel(
                    height: _morePanelHeight,
                    onDismissed: () => setState(() => _showMorePanel = false),
                    child: ComposerMorePanel(items: _buildMoreItems(l10n)),
                  ),
                if (isMobileLayout && _showImagePicker)
                  SwipeDownDismissPanel(
                    height: _imagePickerHeight,
                    onDismissed: () => setState(() => _showImagePicker = false),
                    child: InlineImagePicker(onSendImages: _sendPickedImages),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dải giải thích vì sao không gửi được tin, đặt ngay trên ô soạn.
class _DisabledBanner extends StatelessWidget {
  const _DisabledBanner({required this.reason});

  final String reason;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: AppColors.paneAltBg,
      child: Row(
        children: [
          const Icon(
            Icons.lock_outline,
            size: 16,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              reason,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nút tròn đặc màu chính, biểu tượng trắng (nút gửi / micro kiểu Viber).
/// Khi không bấm được thì nhạt màu.
class _SolidRoundButton extends StatelessWidget {
  const _SolidRoundButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  static const double _diameter = 36;
  static const double _iconSize = 19;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 2),
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: enabled ? AppColors.brandBlue : AppColors.paneAltBg,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            mouseCursor: enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onTap: onPressed,
            child: SizedBox(
              width: _diameter,
              height: _diameter,
              child: Icon(
                icon,
                size: _iconSize,
                color: enabled
                    ? AppColors.textInverse
                    : AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
