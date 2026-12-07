import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/user_repository.dart';
import '../../../data/models/user_summary.dart';
import 'avatar_with_presence.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/errors/user_facing_error.dart';

class AddConversationModal extends ConsumerStatefulWidget {
  const AddConversationModal({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (context) => const AddConversationModal(),
    );
  }

  @override
  ConsumerState<AddConversationModal> createState() =>
      _AddConversationModalState();
}

class _AddConversationModalState extends ConsumerState<AddConversationModal> {
  /// Chờ người dùng ngừng gõ trước khi gọi API tìm kiếm — tránh bắn request
  /// theo từng phím và giảm tải backend.
  static const Duration _searchDebounce = Duration(milliseconds: 300);

  final TextEditingController _inputController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  // Search state
  bool _isSearching = false;
  bool _hasSearched = false;
  List<UserSummary> _searchResults = const [];
  String? _searchError;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _inputController.addListener(_onInputChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _inputController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    _debounce?.cancel();
    final query = _inputController.text.trim();

    if (query.isEmpty) {
      if (_hasSearched) {
        setState(() {
          _hasSearched = false;
          _searchResults = const [];
          _searchError = null;
        });
      }
      return;
    }

    // Tự tìm kiếm sau khi người dùng ngừng gõ.
    _debounce = Timer(_searchDebounce, _performSearch);
  }

  Future<void> _performSearch() async {
    _debounce?.cancel();
    final query = _inputController.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _isSearching = true;
      _hasSearched = true;
      _searchResults = const [];
      _searchError = null;
    });

    try {
      final results = await ref.read(userRepositoryProvider).search(query);
      // Bỏ qua kết quả của truy vấn cũ nếu người dùng đã gõ tiếp (race):
      // chỉ áp dụng khi query khớp nội dung ô nhập hiện tại.
      if (!mounted || query != _inputController.text.trim()) return;

      if (results.isEmpty) {
        setState(() {
          _isSearching = false;
          _searchError = AppLocalizations.of(context)!.searchNoResultsFound;
        });
        return;
      }

      setState(() {
        _searchResults = results;
        _isSearching = false;
      });
    } catch (e) {
      if (!mounted || query != _inputController.text.trim()) return;
      setState(() {
        _isSearching = false;
        _searchError = AppLocalizations.of(
          context,
        )!.searchError(friendlyErrorMessage(e));
      });
    }
  }

  void _clearSearch() {
    setState(() {
      _inputController.clear();
      _hasSearched = false;
      _searchResults = const [];
      _searchError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      elevation: 16,
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: 440,
        constraints: const BoxConstraints(maxHeight: 600),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Text(
                    AppLocalizations.of(context)!.addConversation,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    color: AppColors.textSecondary,
                    onPressed: () => Navigator.pop(context),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    splashRadius: 18,
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.divider),

            // Input section
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  // Country selector mimic
                  InkWell(
                    mouseCursor: WidgetStateMouseCursor.clickable,
                    onTap: () {},
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Text('🇻🇳 (+84)', style: TextStyle(fontSize: 14)),
                        SizedBox(width: 4),
                        Icon(
                          Icons.arrow_drop_down,
                          size: 18,
                          color: AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(height: 24, width: 1, color: AppColors.divider),
                  const SizedBox(width: 12),
                  // Phone/Username Input
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      focusNode: _focusNode,
                      autofocus: true,
                      style: const TextStyle(fontSize: 14),
                      decoration: InputDecoration(
                        hintText: AppLocalizations.of(
                          context,
                        )!.searchFieldPlaceholder,
                        hintStyle: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 14,
                        ),
                        border: UnderlineInputBorder(
                          borderSide: BorderSide(color: AppColors.divider),
                        ),
                        enabledBorder: UnderlineInputBorder(
                          borderSide: BorderSide(color: AppColors.divider),
                        ),
                        focusedBorder: UnderlineInputBorder(
                          borderSide: BorderSide(
                            color: AppColors.brandBlue,
                            width: 1.5,
                          ),
                        ),
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 6),
                      ),
                      onSubmitted: (_) => _performSearch(),
                    ),
                  ),
                ],
              ),
            ),

            // Middle body
            Flexible(
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _hasSearched
                      ? _buildSearchResults()
                      : Padding(
                          padding: const EdgeInsets.symmetric(vertical: 40),
                          child: Center(
                            child: Text(
                              AppLocalizations.of(context)!.searchInitialPrompt,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                ),
              ),
            ),

            const SizedBox(height: 16),
            const Divider(height: 1, color: AppColors.divider),

            // Footer
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  // Cancel Button
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF1F2F4),
                      foregroundColor: AppColors.textPrimary,
                      elevation: 0,
                      shadowColor: Colors.transparent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    child: Text(
                      AppLocalizations.of(context)!.cancel,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Search Button
                  ElevatedButton(
                    onPressed: _performSearch,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandBlue,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shadowColor: Colors.transparent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    child: _isSearching
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                        : Text(
                            AppLocalizations.of(context)!.search,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchResults() {
    if (_isSearching) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_searchError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              _searchError!,
              style: const TextStyle(color: AppColors.unreadRed, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ),
          Center(
            child: TextButton.icon(
              onPressed: _clearSearch,
              icon: const Icon(Icons.arrow_back, size: 16),
              label: Text(AppLocalizations.of(context)!.back),
            ),
          ),
        ],
      );
    }

    if (_searchResults.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          AppLocalizations.of(context)!.searchResultsTitle,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 12),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _searchResults.length,
          separatorBuilder: (context, index) =>
              const Divider(height: 1, color: AppColors.divider),
          itemBuilder: (context, index) {
            final u = _searchResults[index];
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: AvatarWithPresence(
                displayName: u.displayName,
                seed: u.id,
                avatar: u.avatar,
                size: 40,
              ),
              title: Text(
                u.displayName,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  color: AppColors.textPrimary,
                ),
              ),
              subtitle: Text(
                '@${u.username}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              trailing: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  context.go('/chat/${u.id}', extra: u.displayName);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.brandBlue,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                child: Text(
                  AppLocalizations.of(context)!.sendMessageButton,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        Center(
          child: TextButton.icon(
            onPressed: _clearSearch,
            icon: const Icon(Icons.arrow_back, size: 16),
            label: Text(AppLocalizations.of(context)!.back),
          ),
        ),
      ],
    );
  }
}
