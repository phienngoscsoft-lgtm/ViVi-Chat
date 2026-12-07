import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/admin_user_repository.dart';
import '../../../data/api_client.dart' show ApiException;
import '../../../data/models/user.dart';
import '../../../core/errors/user_facing_error.dart';
import '../../../l10n/app_localizations.dart';

/// Hộp thoại sửa hồ sơ nhân viên, kèm tuỳ chọn đặt lại mật khẩu.
class EditUserDialog extends StatefulWidget {
  final AppUser user;
  final VoidCallback onUserUpdated;
  const EditUserDialog({
    super.key,
    required this.user,
    required this.onUserUpdated,
  });

  @override
  State<EditUserDialog> createState() => _EditUserDialogState();
}

class _EditUserDialogState extends State<EditUserDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _displayName;
  late final TextEditingController _department;
  late final TextEditingController _jobTitle;
  late final TextEditingController _workEmail;
  final _password = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _displayName = TextEditingController(text: widget.user.displayName);
    _department = TextEditingController(text: widget.user.department ?? '');
    _jobTitle = TextEditingController(text: widget.user.jobTitle ?? '');
    _workEmail = TextEditingController(text: widget.user.workEmail ?? '');
  }

  @override
  void dispose() {
    _displayName.dispose();
    _department.dispose();
    _jobTitle.dispose();
    _workEmail.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit(WidgetRef ref) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await ref
          .read(adminUserRepositoryProvider)
          .updateUser(
            widget.user.id,
            displayName: _displayName.text.trim(),
            department: _emptyToNull(_department.text),
            jobTitle: _emptyToNull(_jobTitle.text),
            workEmail: _emptyToNull(_workEmail.text),
            password: _password.text.isEmpty ? null : _password.text,
          );
      if (mounted) {
        AppToast.show(
          context,
          AppLocalizations.of(context)!.adminUpdateSuccess,
        );
        widget.onUserUpdated();
        Navigator.of(context).pop();
      }
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(e);
        _submitting = false;
      });
    }
  }

  String? _emptyToNull(String raw) => raw.trim().isEmpty ? null : raw.trim();

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          title: Text(
            AppLocalizations.of(
              context,
            )!.adminEditUserTitle(widget.user.username),
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          content: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: _displayName,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(
                          context,
                        )!.adminDisplayNameLabel,
                        labelStyle: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return AppLocalizations.of(
                            context,
                          )!.adminDisplayNameRequired;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _department,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context)!.department,
                        labelStyle: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                        hintText: AppLocalizations.of(
                          context,
                        )!.adminDepartmentHint,
                        hintStyle: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _jobTitle,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(
                          context,
                        )!.adminJobTitleLabel,
                        labelStyle: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                        hintText: AppLocalizations.of(
                          context,
                        )!.adminJobTitleHint,
                        hintStyle: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _workEmail,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(
                          context,
                        )!.adminWorkEmailLabel,
                        labelStyle: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                        hintText: AppLocalizations.of(
                          context,
                        )!.adminWorkEmailHint,
                        hintStyle: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                      validator: (val) {
                        if (val != null && val.trim().isNotEmpty) {
                          final emailRegExp = RegExp(
                            r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$',
                          );
                          if (!emailRegExp.hasMatch(val.trim())) {
                            return AppLocalizations.of(
                              context,
                            )!.adminInvalidEmail;
                          }
                        }
                        return null;
                      },
                    ),
                    // Tài khoản LDAP: mật khẩu thuộc hệ thống công ty (feature 041).
                    if (!widget.user.isLdapAccount) ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _password,
                        obscureText: true,
                        style: const TextStyle(color: AppColors.textPrimary),
                        decoration: InputDecoration(
                          labelText: AppLocalizations.of(
                            context,
                          )!.adminResetPasswordOptional,
                          labelStyle: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                          hintText: AppLocalizations.of(
                            context,
                          )!.adminMin8Chars,
                          hintStyle: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                        validator: (val) {
                          if (val != null && val.isNotEmpty && val.length < 8) {
                            return AppLocalizations.of(
                              context,
                            )!.adminResetPasswordMin8;
                          }
                          return null;
                        },
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        _error!,
                        style: const TextStyle(
                          color: AppColors.unreadRed,
                          fontSize: 13,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: _submitting ? null : () => Navigator.of(context).pop(),
              child: Text(
                AppLocalizations.of(context)!.cancel,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
            ElevatedButton(
              onPressed: _submitting ? null : () => _submit(ref),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.brandBlue,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              child: _submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Text(AppLocalizations.of(context)!.saveChanges),
            ),
          ],
        );
      },
    );
  }
}
