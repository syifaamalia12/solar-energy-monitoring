
import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/daily_energy.dart';
import '../services/history_service.dart';
import '../utils/measurement_format.dart';
import '../widgets/app_states.dart';

const Color _primaryBlue = Color(0xFF0866FF);
const Color _lightBlue = Color(0xFFEDF4FF);
const Color _textDark = Color(0xFF18243A);
const Color _textMuted = Color(0xFF75839A);
const Color _pageBackground = Color(0xFFF4F7FD);

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, this.service});

  final HistoryService? service;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  int _days = 7;
  late Future<List<DailyEnergy>> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  @override
  void didUpdateWidget(covariant HistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.service != widget.service) {
      _future = _fetch();
    }
  }

  Future<List<DailyEnergy>> _fetch() {
    final future = Future<List<DailyEnergy>>.sync(() {
      final service = widget.service;

      if (service == null) {
        throw const HistoryApiException(
          'Layanan riwayat belum dikonfigurasi.',
        );
      }

      return service.fetchHistory(days: _days);
    });

    future.ignore();
    return future;
  }

  void _reload() {
    setState(() {
      _future = _fetch();
    });
  }

  void _selectPeriod(int days) {
    if (days == _days) return;

    setState(() {
      _days = days;
      _future = _fetch();
    });
  }

  String _displayDate(String date) {
    final parts = date.split('-');

    if (parts.length != 3) return date;

    return '${parts[2]}/${parts[1]}/${parts[0]}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _pageBackground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPeriodSelector(),
          const SizedBox(height: 16),

          FutureBuilder<List<DailyEnergy>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const AppLoading(
                  message: 'Memuat riwayat energi...',
                );
              }

              if (snapshot.hasError) {
                final error = snapshot.error;

                return AppErrorState(
                  message: error is HistoryApiException
                      ? error.message
                      : 'Riwayat energi gagal dimuat. Silakan coba lagi.',
                  onRetry: _reload,
                );
              }

              final rows = snapshot.data ?? const <DailyEnergy>[];

              if (rows.isEmpty) {
                return _buildEmptyState();
              }

              return _buildData(context, rows);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodSelector() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5EBF4)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Periode Riwayat',
            style: TextStyle(
              color: _textDark,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Pilih rentang waktu untuk melihat data energi',
            style: TextStyle(
              color: _textMuted,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 14),

          Row(
            children: [
              for (final days in const [7, 14, 30])
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: days == 30 ? 0 : 8,
                    ),
                    child: _PeriodButton(
                      label: switch (days) {
                        7 => '7 Hari',
                        14 => '14 Hari',
                        _ => '30 Hari',
                      },
                      selected: _days == days,
                      onTap: () => _selectPeriod(days),
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.calendar_month_rounded,
                size: 17,
                color: _primaryBlue,
              ),
              const SizedBox(width: 7),
              Text(
                'Periode $_days hari terakhir berdasarkan WIB',
                style: const TextStyle(
                  color: _textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 32,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5EBF4)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(17),
            decoration: const BoxDecoration(
              color: _lightBlue,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.history_rounded,
              size: 34,
              color: _primaryBlue,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Belum Ada Riwayat Energi',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Belum ada pembacaan yang tersedia '
            'untuk $_days hari terakhir.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: _textMuted,
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Muat Ulang'),
          ),
        ],
      ),
    );
  }

  Widget _buildData(
    BuildContext context,
    List<DailyEnergy> rows,
  ) {
    final total = rows.fold<double>(
      0,
      (sum, item) => sum + item.totalEnergyWh,
    );

    final totalReadings = rows.fold<int>(
      0,
      (sum, item) => sum + item.readingCount,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildChartCard(rows),
        const SizedBox(height: 14),

        _buildSummaryCard(
          total: total,
          totalReadings: totalReadings,
          totalDays: rows.length,
        ),

        const SizedBox(height: 12),

        Text(
          '${rows.length} hari memiliki pembacaan '
          'dalam periode $_days hari terakhir.',
          style: const TextStyle(
            fontSize: 11,
            color: _textMuted,
          ),
        ),

        const SizedBox(height: 5),

        const Text(
          'Hanya tanggal yang memiliki pembacaan ditampilkan. '
          'Hari tanpa data tidak dianggap sebagai energi nol.',
          style: TextStyle(
            fontSize: 11,
            color: _textMuted,
          ),
        ),

        if (rows.every((item) => item.totalEnergyWh == 0)) ...[
          const SizedBox(height: 10),
          _buildInformationNote(
            'Seluruh energi yang tercatat bernilai 0 Wh. '
            'Batang grafik berada pada garis dasar.',
          ),
        ],

        const SizedBox(height: 20),

        Row(
          children: [
            const Expanded(
              child: Text(
                'Daftar Energi Harian',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _textDark,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: _lightBlue,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${rows.length} data',
                style: const TextStyle(
                  color: _primaryBlue,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),

        for (var index = 0; index < rows.length; index++)
          _buildHistoryItem(rows[index], index),

        const SizedBox(height: 8),

        _buildInformationNote(
          'Data ditampilkan dari API. Data pada server '
          'masih dapat berupa data pengujian.',
        ),

        const SizedBox(height: 14),

        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Muat Ulang Riwayat'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _primaryBlue,
              side: const BorderSide(color: Color(0xFFCADBFA)),
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChartCard(List<DailyEnergy> rows) {
    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconContainer(
                Icons.bar_chart_rounded,
                _lightBlue,
                _primaryBlue,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Grafik Produksi Energi',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _textDark,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Total energi harian dalam Wh',
                      style: TextStyle(
                        fontSize: 11,
                        color: _textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _EnergyChart(rows: rows),
          const SizedBox(height: 8),
          const Row(
            children: [
              Icon(
                Icons.touch_app_outlined,
                size: 14,
                color: _textMuted,
              ),
              SizedBox(width: 5),
              Expanded(
                child: Text(
                  'Sentuh batang grafik untuk melihat detail energi.',
                  style: TextStyle(
                    fontSize: 10,
                    color: _textMuted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard({
    required double total,
    required int totalReadings,
    required int totalDays,
  }) {
    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ringkasan Periode',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 14),

          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 430;

              if (compact) {
                return Column(
                  children: [
                    _SummaryTile(
                      icon: Icons.bolt_rounded,
                      color: const Color(0xFFE5A000),
                      label: 'Total Energi',
                      value: '${formatMeasurement(total)} Wh',
                    ),
                    const SizedBox(height: 9),
                    _SummaryTile(
                      icon: Icons.calendar_month_rounded,
                      color: _primaryBlue,
                      label: 'Hari dengan Data',
                      value: '$totalDays hari',
                    ),
                    const SizedBox(height: 9),
                    _SummaryTile(
                      icon: Icons.sensors_rounded,
                      color: const Color(0xFF14A75B),
                      label: 'Jumlah Pembacaan',
                      value: '$totalReadings',
                    ),
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(
                    child: _SummaryTile(
                      icon: Icons.bolt_rounded,
                      color: const Color(0xFFE5A000),
                      label: 'Total Energi',
                      value: '${formatMeasurement(total)} Wh',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SummaryTile(
                      icon: Icons.calendar_month_rounded,
                      color: _primaryBlue,
                      label: 'Hari dengan Data',
                      value: '$totalDays hari',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SummaryTile(
                      icon: Icons.sensors_rounded,
                      color: const Color(0xFF14A75B),
                      label: 'Jumlah Pembacaan',
                      value: '$totalReadings',
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryItem(DailyEnergy item, int index) {
    return Container(
      key: ValueKey('history-row-${item.date}'),
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE7EDF5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              color: index.isEven
                  ? _lightBlue
                  : const Color(0xFFEAF8F1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.calendar_today_rounded,
              color: index.isEven
                  ? _primaryBlue
                  : const Color(0xFF14A75B),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_displayDate(item.date)} WIB',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _textDark,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${item.readingCount} pembacaan',
                  style: const TextStyle(
                    fontSize: 11,
                    color: _textMuted,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text(
                'Energi',
                style: TextStyle(
                  fontSize: 10,
                  color: _textMuted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${formatMeasurement(item.totalEnergyWh)} Wh',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _primaryBlue,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInformationNote(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _lightBlue,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: _primaryBlue,
            size: 17,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF536B8B),
                fontSize: 11,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconContainer(
    IconData icon,
    Color background,
    Color foreground,
  ) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        icon,
        color: foreground,
        size: 21,
      ),
    );
  }
}

class _PeriodButton extends StatelessWidget {
  const _PeriodButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _primaryBlue : const Color(0xFFF7F9FD),
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: selected
                  ? _primaryBlue
                  : const Color(0xFFE1E8F2),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : _textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFE7EDF5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFE),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEDF1F7)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              icon,
              color: color,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10,
                    color: _textMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _textDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EnergyChart extends StatelessWidget {
  const _EnergyChart({required this.rows});

  final List<DailyEnergy> rows;

  @override
  Widget build(BuildContext context) {
    final peak = rows.fold<double>(
      0,
      (maximum, item) => math.max(maximum, item.totalEnergyWh),
    );

    // Skala hanya untuk visualisasi grafik.
    // Nilai asli tetap digunakan pada tooltip dan ringkasan.
    final scale = peak > 0 ? peak : 1.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final chartWidth = math.max(
          constraints.maxWidth,
          rows.length * 64.0 + 88,
        );

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: chartWidth,
            height: 215,
            child: BarChart(
              key: const ValueKey('history-chart'),
              BarChartData(
                minY: 0,
                maxY: 1.2,
                alignment: BarChartAlignment.spaceAround,
                gridData: const FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 0.25,
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 76,
                      interval: 0.25,
                      maxIncluded: false,
                      getTitlesWidget: (value, meta) {
                        return Text(
                          formatMeasurement(
                            value * scale,
                            decimals: 3,
                          ),
                          style: const TextStyle(
                            fontSize: 10,
                            color: _textMuted,
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 32,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final index = value.round();

                        if ((value - index).abs() > 0.001 ||
                            index < 0 ||
                            index >= rows.length) {
                          return const SizedBox.shrink();
                        }

                        final parts = rows[index].date.split('-');

                        if (parts.length != 3) {
                          return const SizedBox.shrink();
                        }

                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            '${parts[2]}/${parts[1]}',
                            style: const TextStyle(
                              fontSize: 10,
                              color: _textMuted,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  enabled: true,
                  touchTooltipData: BarTouchTooltipData(
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipItem: (
                      group,
                      groupIndex,
                      rod,
                      rodIndex,
                    ) {
                      final item = rows[group.x];

                      return BarTooltipItem(
                        '${item.date}\n'
                        '${formatMeasurement(item.totalEnergyWh)} Wh',
                        const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      );
                    },
                  ),
                ),
                barGroups: [
                  for (var index = 0; index < rows.length; index++)
                    BarChartGroupData(
                      x: index,
                      barRods: [
                        BarChartRodData(
                          toY: rows[index].totalEnergyWh / scale,
                          gradient: const LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              Color(0xFF0866FF),
                              Color(0xFF53A5FF),
                            ],
                          ),
                          width: 22,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
