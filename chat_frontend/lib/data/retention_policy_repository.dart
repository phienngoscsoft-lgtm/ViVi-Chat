import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';

/// Số ngày tin nhắn được giữ theo chính sách công ty (feature 044); 0 = vĩnh viễn.
/// Lỗi (mạng, máy chủ cũ) → coi như vĩnh viễn để không hiện thông báo sai.
final messageRetentionDaysProvider = FutureProvider.autoDispose<int>((
  ref,
) async {
  try {
    final raw =
        await ref.watch(apiClientProvider).get('/api/retention-policy')
            as Map<String, dynamic>;
    return (raw['messageRetentionDays'] as num?)?.toInt() ?? 0;
  } catch (_) {
    return 0;
  }
});
