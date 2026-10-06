import 'package:hatchaudit/localized_material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'hatchery_operations_data.dart';

class HatcheryOperationsPanel extends StatefulWidget {
  const HatcheryOperationsPanel({
    super.key,
    required this.customer,
    required this.hatchery,
    required this.name,
  });
  final String customer, hatchery, name;
  @override
  State<HatcheryOperationsPanel> createState() => _OperationsState();
}

class _OperationsState extends State<HatcheryOperationsPanel> {
  late Future<HatcheryOperationsData> data = _load();
  String? station;
  int days = 30;
  int visible = 5;
  Future<HatcheryOperationsData> _load() =>
      HatcheryOperationsData.load(widget.customer, widget.hatchery);
  void refresh() => setState(() {
    data = _load();
    visible = 5;
  });
  String number(int value) =>
      MaterialLocalizations.of(context).formatDecimal(value);
  String pct(double? value) =>
      value == null ? '—' : '${value.toStringAsFixed(2)}%';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            color: const Color(0xff164b47),
            child: Row(
              children: [
                const Icon(
                  Icons.insights_rounded,
                  color: Colors.white,
                  size: 32,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.name,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: Colors.white70,
                        ),
                      ),
                      Text(
                        'Hatchery operations',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: context.tr('Refresh'),
                  onPressed: refresh,
                  icon: const Icon(Icons.refresh, color: Colors.white),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FutureBuilder<HatcheryOperationsData>(
              future: data,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const LinearProgressIndicator();
}
                if (snapshot.hasError) {
                  return Column(
                    children: [
                      const Text(
                        'Connect and sign in to load hatchery operations.',
                      ),
                      TextButton(
                        onPressed: refresh,
                        child: const Text('Retry'),
                      ),
                    ],
                  );
}
                final records = snapshot.requireData;
                final end = records.latestThrough(DateTime.now());
                if (end == null) {
                  return const Text(
                    'No operational records for this hatchery.',
                  );
}
                final start = days == 0
                    ? null
                    : DateTime.parse(end)
                          .subtract(Duration(days: days - 1))
                          .toIso8601String()
                          .substring(0, 10);
                final selected = records.stations.contains(station)
                    ? station
                    : null;
                final hatches = records.select(
                  records.batches,
                  'actual_hatch_date',
                  selected,
                  start,
                  end,
                );
                final sets = records.select(
                  records.batches,
                  'set_date',
                  selected,
                  start,
                  end,
                );
                final receipts = records.select(
                  records.intakes,
                  'receipt_date',
                  selected,
                  start,
                  end,
                );
                final byStation = <String, List<OperationRow>>{};
                for (final row in hatches) {
                  byStation
                      .putIfAbsent(row['station_name'] as String, () => [])
                      .add(row);
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        DropdownButton<String>(
                          value: selected ?? '',
                          items: [
                            DropdownMenuItem(
                              value: '',
                              child: Text('All stations'),
                            ),
                            for (final s in records.stations)
                              DropdownMenuItem(value: s, child: Text(s)),
                          ],
                          onChanged: (s) => setState(() {
                            station = s == '' ? null : s;
                            visible = 5;
                          }),
                        ),
                        for (final item in [
                          (7, '7 days'),
                          (30, '30 days'),
                          (0, 'All dates'),
                        ])
                          ChoiceChip(
                            label: Text(item.$2),
                            selected: days == item.$1,
                            onSelected: (_) => setState(() {
                              days = item.$1;
                              visible = 5;
                            }),
                          ),
                      ],
                    ),
                    Text(
                      start == null
                          ? '${context.tr("Through")} $end'
                          : '$start  –  $end',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, c) {
                        final cols = c.maxWidth >= 760
                            ? 4
                            : c.maxWidth >= 270
                            ? 2
                            : 1;
                        final width = (c.maxWidth - 10 * (cols - 1)) / cols;
                        return Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final metric in [
                              (
                                'Eggs received',
                                number(
                                  HatcheryOperationsData.sum(
                                    receipts,
                                    'eggs_received',
                                  ),
                                ),
                                Icons.egg_outlined,
                              ),
                              (
                                'Eggs set',
                                number(
                                  HatcheryOperationsData.sum(sets, 'eggs_set'),
                                ),
                                Icons.grid_view,
                              ),
                              (
                                'Healthy chicks',
                                number(
                                  HatcheryOperationsData.sum(
                                    hatches,
                                    'healthy_chicks',
                                  ),
                                ),
                                Icons.check_circle_outline,
                              ),
                              (
                                'Healthy chicks / eggs set',
                                pct(
                                  HatcheryOperationsData.healthyPercent(
                                    hatches,
                                  ),
                                ),
                                Icons.percent,
                              ),
                            ])
                              Container(
                                width: width,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      metric.$3,
                                      color: theme.colorScheme.primary,
                                      size: 19,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(metric.$1),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        metric.$2,
                                        style: theme.textTheme.headlineSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${context.tr("Hatch records with a known denominator")}  ${hatches.where(HatcheryOperationsData.hasRatio).length} / ${hatches.length}',
                      style: theme.textTheme.bodySmall,
                    ),
                    const Divider(height: 28),
                    Text(
                      'Hatch performance by station',
                      style: theme.textTheme.titleMedium,
                    ),
                    if (hatches.isEmpty)
                      const Text('No hatch results in this period.'),
                    for (final name in byStation.keys.toList()..sort())
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text(name)),
                                Text(
                                  pct(
                                    HatcheryOperationsData.healthyPercent(
                                      byStation[name]!,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            LinearProgressIndicator(
                              value:
                                  (HatcheryOperationsData.healthyPercent(
                                        byStation[name]!,
                                      ) ??
                                      0) /
                                  100,
                              minHeight: 6,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ],
                        ),
                      ),
                    if (hatches.isNotEmpty) ...[
                      const Divider(height: 28),
                      Text('Hatch records', style: theme.textTheme.titleMedium),
                      for (final row in hatches.take(visible))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            [
                              row['station_name'],
                              if (row['batch_number'] != null)
                                '#${row['batch_number']}',
                            ].join(' · '),
                          ),
                          subtitle: Text(row['actual_hatch_date'] as String),
                          trailing: Text(
                            '${row['healthy_chicks'] == null ? '—' : number(row['healthy_chicks'] as int)}  ›',
                          ),
                          onTap: () => _details(row),
                        ),
                      if (hatches.length > visible)
                        TextButton(
                          onPressed: () => setState(() => visible += 10),
                          child: const Text('Show more'),
                        ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _details(OperationRow row) {
    final future = Supabase.instance.client
        .from('hatchery_batch_details')
        .select(
          'detail_type,house_number,setter_number,hatcher_number,sample_label,eggs_examined,healthy_chicks,second_grade,dead_chicks,condemned,clears,early_deaths,mid_deaths,late_deaths,live_pips,dead_pips,contaminated,egg_weight_g,transfer_weight_g,chick_weight_g',
        )
        .eq('customer_id', widget.customer)
        .eq('hatchery_id', widget.hatchery)
        .eq('batch_id', row['id'] as String)
        .order('source_key');
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: .72,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                '${row['station_name']} · ${row['actual_hatch_date']}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              _fields(row),
              const Divider(),
              FutureBuilder<List<OperationRow>>(
                future: future,
                builder: (context, s) {
                  if (s.hasError) {
                    return const Text('Could not load batch details.');
}
                  if (!s.hasData) return const LinearProgressIndicator();
                  if (s.requireData.isEmpty) {
                    return const Text('No additional details recorded.');
}
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final detail in s.requireData)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: _fields(detail),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fields(OperationRow row) {
    const labels = {
      'batch_number': 'Batch number',
      'house_number': 'House',
      'setter_number': 'Setter',
      'hatcher_number': 'Hatcher',
      'sample_label': 'Sample',
      'set_date': 'Set date',
      'eggs_set': 'Eggs set',
      'eggs_examined': 'Eggs examined',
      'healthy_chicks': 'Healthy chicks',
      'second_grade': 'Second grade',
      'dead_chicks': 'Dead chicks',
      'condemned': 'Condemned chicks',
      'clears': 'Clears',
      'early_deaths': 'Early deaths',
      'mid_deaths': 'Mid deaths',
      'late_deaths': 'Late deaths',
      'live_pips': 'Live pips',
      'dead_pips': 'Dead pips',
      'contaminated': 'Contaminated',
      'egg_weight_g': 'Egg weight (g)',
      'transfer_weight_g': 'Transfer weight (g)',
      'chick_weight_g': 'Chick weight (g)',
    };
    return Column(
      children: [
        for (final e in labels.entries)
          if (row[e.key] != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(child: Text(e.value)),
                  Text(
                    row[e.key] is int
                        ? number(row[e.key] as int)
                        : row[e.key].toString(),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}
