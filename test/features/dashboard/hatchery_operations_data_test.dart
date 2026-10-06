import 'package:flutter_test/flutter_test.dart';
import 'package:hatchaudit/features/dashboard/operations/hatchery_operations_data.dart';

void main() {
  test('period end ignores future receipts and expected hatch dates', () {
    final data = HatcheryOperationsData([
      {'id':'1','station_name':'A','set_date':'2026-11-19','expected_hatch_date':'2026-12-10'},
    ], [
      {'id':'2','station_name':'A','receipt_date':'2028-09-29'},
    ]);
    expect(data.latestThrough(DateTime(2026,11,20)), '2026-11-19');
    expect(data.select(data.intakes, 'receipt_date', null, null, '2026-11-19'), isEmpty);
  });
  test('uses matched counts and keeps true zero yield', () {
    final rows = [
      {'eggs_set':100,'healthy_chicks':60}, {'eggs_set':300,'healthy_chicks':300},
      {'healthy_chicks':20}, {'eggs_set':200},
    ];
    expect(HatcheryOperationsData.healthyPercent(rows),90);
    expect(HatcheryOperationsData.healthyPercent([{'eggs_set':100,'healthy_chicks':0}]),0);
    expect(HatcheryOperationsData.healthyPercent([{'healthy_chicks':1}]),isNull);
  });
}
