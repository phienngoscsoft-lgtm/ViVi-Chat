import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';

String getLocalizedTagName(BuildContext context, String tag) {
  final l10n = AppLocalizations.of(context)!;
  switch (tag) {
    case 'Tất cả':
      return l10n.all;
    case 'Khách hàng':
      return l10n.tagCustomer;
    case 'Gia đình':
      return l10n.tagFamily;
    case 'Công việc':
      return l10n.tagWork;
    case 'Bạn bè':
      return l10n.tagFriends;
    case 'Trả lời sau':
      return l10n.tagReplyLater;
    case 'Đồng nghiệp':
      return l10n.tagColleagues;
    default:
      return tag;
  }
}
