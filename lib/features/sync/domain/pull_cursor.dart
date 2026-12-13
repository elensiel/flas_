import 'dart:convert';

typedef PullPosition = ({String syncedAt, String id});

Map<String, PullPosition> decodeCursor(String? cursor) {
  if (cursor == null) return {};
  try {
    final json = jsonDecode(cursor) as Map<String, dynamic>;
    return {
      for (final e in json.entries)
        e.key: (syncedAt: e.value['at'] as String, id: e.value['id'] as String),
    };
  } catch (_) {
    return {};
  }
}

String? encodeCursor(Map<String, PullPosition> positions) => positions.isEmpty
    ? null
    : jsonEncode({
        for (final e in positions.entries)
          e.key: {'at': e.value.syncedAt, 'id': e.value.id},
      });
