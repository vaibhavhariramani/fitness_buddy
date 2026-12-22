import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Firestore values as plain JSON — timestamps become ISO 8601 strings in
/// UTC, since `jsonEncode` can't handle [Timestamp].
Object? toExportJson(Object? value) => switch (value) {
  Timestamp() => value.toDate().toUtc().toIso8601String(),
  Map() => {
    for (final entry in value.entries)
      '${entry.key}': toExportJson(entry.value),
  },
  Iterable() => [for (final item in value) toExportJson(item)],
  _ => value,
};

String prettyJson(Object? value) =>
    const JsonEncoder.withIndent('  ').convert(value);

/// RFC 4180 CSV: fields holding a comma, quote or line break are quoted.
String toCsv(List<String> header, Iterable<List<Object?>> rows) {
  String field(Object? value) {
    final text = switch (value) {
      null => '',
      Timestamp() => value.toDate().toIso8601String(),
      _ => '$value',
    };
    return text.contains(RegExp('[",\r\n]'))
        ? '"${text.replaceAll('"', '""')}"'
        : text;
  }

  return [
    header,
    ...rows,
  ].map((row) => row.map(field).join(',')).followedBy(['']).join('\r\n');
}
