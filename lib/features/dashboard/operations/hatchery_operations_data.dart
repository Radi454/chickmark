import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../services/supabase/supabase_initializer.dart';

typedef OperationRow = Map<String, dynamic>;

class HatcheryOperationsData {
  const HatcheryOperationsData(this.batches, this.intakes);
  final List<OperationRow> batches;
  final List<OperationRow> intakes;

  static Future<HatcheryOperationsData> load(
    String customer,
    String hatchery,
  ) async {
    if (!await SupabaseInitializer.ensureInitialized() ||
        Supabase.instance.client.auth.currentSession == null) {
      throw StateError('Cloud session required');
    }
    Future<List<OperationRow>> read(String table, String columns) async {
      final rows = <OperationRow>[];
      const size = 400;
      while (true) {
        final page = await Supabase.instance.client
            .from(table)
            .select(columns)
            .eq('customer_id', customer)
            .eq('hatchery_id', hatchery)
            .order('id')
            .range(rows.length, rows.length + size - 1);
        rows.addAll(page);
        if (page.length < size) return rows;
      }
    }

    final results = await Future.wait([
      read(
        'hatchery_batches',
        'id,station_name,batch_number,actual_hatch_date,set_date,expected_hatch_date,eggs_set,healthy_chicks,second_grade,condemned,dead_chicks',
      ),
      read(
        'hatchery_egg_intakes',
        'id,station_name,receipt_date,eggs_received',
      ),
    ]);
    return HatcheryOperationsData(results.first, results.last);
  }

  List<String> get stations => {
    ...batches,
    ...intakes,
  }.map((r) => r['station_name'] as String).toSet().toList()..sort();

  String? latestThrough(DateTime asOf) {
    final cutoff = asOf.toIso8601String().substring(0, 10);
    final dates = [
      for (final row in batches) ...[row['set_date'], row['actual_hatch_date']],
      for (final row in intakes) row['receipt_date'],
    ].whereType<String>().where((d) => d.compareTo(cutoff) <= 0).toList()..sort();
    return dates.lastOrNull;
  }

  List<OperationRow> select(
    List<OperationRow> rows,
    String dateKey,
    String? station,
    String? start,
    String end,
  ) {
    return rows.where((row) {
      final date = row[dateKey] as String?;
      return date != null &&
          date.compareTo(end) <= 0 &&
          (start == null || date.compareTo(start) >= 0) &&
          (station == null || station == row['station_name']);
    }).toList()..sort((a, b) {
      final byDate = (b[dateKey] as String).compareTo(a[dateKey] as String);
      return byDate != 0
          ? byDate
          : (a['id'] as String).compareTo(b['id'] as String);
    });
  }

  static int sum(Iterable<OperationRow> rows, String key) =>
      rows.fold(0, (value, row) => value + (row[key] as int? ?? 0));

  static bool hasRatio(OperationRow row) =>
      (row['eggs_set'] as int? ?? 0) > 0 && row['healthy_chicks'] != null;

  static double? healthyPercent(Iterable<OperationRow> rows) {
    final eligible = rows.where(hasRatio);
    final eggs = sum(eligible, 'eggs_set');
    return eggs == 0 ? null : 100 * sum(eligible, 'healthy_chicks') / eggs;
  }
}
