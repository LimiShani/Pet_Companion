import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// How many rows the server gives in one answer (the API's "Max rows").
const rowsPerPage = 1000;

/// Every row of [query], page after page: one answer is cut at
/// [rowsPerPage] without saying so. [query] must have an order that does
/// not leave ties (end it with the id), so no row falls between two pages.
Future<sb.PostgrestList> allRows(
  sb.PostgrestTransformBuilder<sb.PostgrestList> query,
) async {
  final rows = <Map<String, dynamic>>[];
  while (true) {
    final page = await query.range(rows.length, rows.length + rowsPerPage - 1);
    rows.addAll(page);
    if (page.length < rowsPerPage) return rows;
  }
}
