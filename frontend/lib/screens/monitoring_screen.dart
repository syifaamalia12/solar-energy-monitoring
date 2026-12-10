
import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../models/dashboard_data.dart';
import '../models/sensor_reading.dart';
import '../services/api_dashboard_service.dart';
import '../services/dashboard_service.dart';
import '../services/monitoring_service.dart';
import '../utils/measurement_format.dart';
import '../widgets/app_states.dart';

class MonitoringScreen extends StatefulWidget {
  const MonitoringScreen({
    super.key,
    required this.dashboardService,
    required this.service,
  });

  final DashboardService? dashboardService;
  final MonitoringService? service;

  @override
  State<MonitoringScreen> createState() => _MonitoringScreenState();
}

class _MonitoringScreenState extends State<MonitoringScreen>
    with WidgetsBindingObserver {
  static const Color _blue = Color(0xFF0866FF);
  static const Color _muted = Color(0xFF75839A);

  late Future<_MonitoringData> _future;

  Timer? _timer;
  bool _isFetching = false;
  bool _showGraph = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _future = _fetch();

    final lifecycle = WidgetsBinding.instance.lifecycleState;

    if (lifecycle == null || lifecycle == AppLifecycleState.resumed) {
      _startTimer();
    }
  }

  Future<_MonitoringData> _fetch() {
    _isFetching = true;

    final future = Future<_MonitoringData>.sync(() async {
      final dashboardService = widget.dashboardService;
      final service = widget.service;

      if (dashboardService == null || service == null) {
        throw const MonitoringApiException(
          'Layanan monitoring belum dikonfigurasi.',
        );
      }

      final results = await Future.wait<Object?>([
        dashboardService.fetchDashboard(),
        service.fetchReadings(limit: 100),
      ]);

      return _MonitoringData(
        dashboard: results[0] as DashboardData?,
        readings: results[1] as List<SensorReading>,
      );
    }).whenComplete(() {
      _isFetching = false;
    });

    future.ignore();
    return future;
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(AppConfig.refreshInterval, (_) => _reload());
  }

  void _reload() {
    if (!mounted || _isFetching) return;

    setState(() {
      _future = _fetch();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reload();
      _startTimer();
    } else {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  String _timeWib(DateTime timestamp) {
    final time = timestamp.toUtc().add(const Duration(hours: 7));

    String two(int value) => value.toString().padLeft(2, '0');

    return '${two(time.day)}/${two(time.month)}/${time.year}, '
        '${two(time.hour)}:${two(time.minute)}:${two(time.second)} WIB';
  }

  String _clockWib(DateTime timestamp) {
    final time = timestamp.toUtc().add(const Duration(hours: 7));

    String two(int value) => value.toString().padLeft(2, '0');

    return '${two(time.hour)}:${two(time.minute)}';
  }

  String _readingAge(DateTime timestamp) {
    final age = DateTime.now().toUtc().difference(timestamp.toUtc());

    if (age.isNegative) {
      return 'Waktu pembacaan mendahului waktu perangkat';
    }

    if (age.inMinutes == 0) {
      return 'Baru saja diterima';
    }

    if (age.inHours == 0) {
      return '${age.inMinutes} menit yang lalu';
    }

    if (age.inDays == 0) {
      final hours = age.inHours;
      final minutes = age.inMinutes % 60;
      final duration = minutes == 0
          ? '$hours jam'
          : '$hours jam $minutes menit';

      return '$duration yang lalu';
    }

    final days = age.inDays;
    final hours = age.inHours % 24;
    final duration = hours == 0 ? '$days hari' : '$days hari $hours jam';

    return '$duration yang lalu';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildViewSelector(),
        const SizedBox(height: 12),
        Row(
          children: [
            const Icon(Icons.sync, size: 16, color: _blue),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Pembaruan otomatis setiap 60 detik selama halaman Monitoring aktif.',
                style: TextStyle(
                  color: Color(0xFF596B85),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        FutureBuilder<_MonitoringData>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const AppLoading(
                message: 'Memuat data monitoring...',
              );
            }

            if (snapshot.hasError) {
              final error = snapshot.error;

              return AppErrorState(
                message: error is MonitoringApiException
                    ? error.message
                    : error is DashboardApiException
                        ? error.message
                        : 'Data monitoring gagal dimuat. Silakan coba lagi.',
                onRetry: _reload,
              );
            }

            final data = snapshot.data!;

            if (data.dashboard == null && data.readings.isEmpty) {
              return const AppEmptyState(
                message: 'Data monitoring belum tersedia.',
              );
            }

            return _buildData(data);
          },
        ),
      ],
    );
  }

  Widget _buildViewSelector() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5EAF1)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _viewButton(
              label: 'Real-time',
              icon: Icons.sensors,
              selected: !_showGraph,
              onTap: () => setState(() => _showGraph = false),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _viewButton(
              label: 'Grafik',
              icon: Icons.show_chart,
              selected: _showGraph,
              onTap: () => setState(() => _showGraph = true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _viewButton({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFEAF2FF) : Colors.white,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: selected ? _blue : const Color(0xFFE5EAF1),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 17,
              color: selected ? _blue : _muted,
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                color: selected ? _blue : const Color(0xFF45546A),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildData(_MonitoringData data) {
    final dashboard = data.dashboard;
    final latest = data.readings.isEmpty ? null : data.readings.last;

    final timestamp = dashboard?.readingTimestamp ?? latest?.timestamp;
    final voltage = dashboard?.voltageV ?? latest?.voltageV;
    final current = dashboard?.currentA ?? latest?.currentA;
    final power = dashboard?.powerW ?? latest?.powerW;

    final stale = timestamp != null &&
        DateTime.now().toUtc().difference(timestamp.toUtc()) >
            const Duration(minutes: 3);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (timestamp != null) ...[
          _buildReadingStatus(timestamp, stale),
          const SizedBox(height: 16),
        ],
        if (!_showGraph) ...[
          LayoutBuilder(
            builder: (context, constraints) {
              final textScale =
                  MediaQuery.textScalerOf(context).scale(14) / 14;

              final columns =
                  constraints.maxWidth >= 300 && textScale <= 1.2 ? 2 : 1;

              final width =
                  (constraints.maxWidth - (columns - 1) * 10) / columns;

              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _metric(
                    width,
                    'Tegangan',
                    voltage == null
                        ? '-- V'
                        : '${formatMeasurement(voltage, decimals: 2)} V',
                    Icons.bolt,
                    const Color(0xFFFF3868),
                  ),
                  _metric(
                    width,
                    'Arus',
                    current == null
                        ? '-- A'
                        : '${formatMeasurement(current)} A',
                    Icons.electrical_services,
                    const Color(0xFF14A75B),
                  ),
                  _metric(
                    width,
                    'Daya',
                    power == null
                        ? '-- W'
                        : '${formatMeasurement(power)} W',
                    Icons.flash_on,
                    const Color(0xFFE5A000),
                  ),
                  _metric(
                    width,
                    'Energi harian',
                    dashboard != null && dashboard.hasDailyReadings
                        ? '${formatMeasurement(dashboard.totalEnergyWh)} Wh'
                        : '-- Wh',
                    Icons.battery_charging_full,
                    _blue,
                  ),
                ],
              );
            },
          ),
          if (dashboard != null) ...[
            const SizedBox(height: 12),
            Text(
              'Tanggal rekap energi (WIB): ${dashboard.summaryDate}',
              style: const TextStyle(
                color: _muted,
                fontSize: 12,
              ),
            ),
            if (!dashboard.hasDailyReadings) ...[
              const SizedBox(height: 4),
              const Text(
                'Belum ada pembacaan energi pada tanggal rekap ini.',
                style: TextStyle(color: _muted, fontSize: 12),
              ),
            ],
          ],
          const SizedBox(height: 16),
        ],
        if (_showGraph) _buildGraph(data.readings),
        const SizedBox(height: 16),
        Text(
          _showGraph ? 'Data Pembacaan' : 'Data Terbaru',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
            color: Color(0xFF18243A),
          ),
        ),
        const SizedBox(height: 8),
        if (data.readings.isEmpty)
          const AppEmptyState(
            message: 'Belum ada data pembacaan sensor yang tersedia.',
          )
        else ...[
          _buildTable(
            data.readings.reversed.take(_showGraph ? 100 : 5).toList(),
          ),
          const SizedBox(height: 8),
          Text(
            _showGraph
                ? 'Menampilkan hingga 100 pembacaan terakhir, dari yang terbaru.'
                : 'Menampilkan 5 pembacaan terbaru yang diterima server.',
            style: const TextStyle(
              color: _muted,
              fontSize: 11,
            ),
          ),
        ],
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFEAF2FF),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline,
                size: 18,
                color: _blue,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Data ditampilkan langsung dari API. Pembacaan yang terlihat '
                  'merupakan data terakhir yang tersedia di server dan dapat '
                  'mencakup data pengujian.',
                  style: TextStyle(
                    color: Color(0xFF596B85),
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReadingStatus(DateTime timestamp, bool stale) {
    final statusColor = stale
        ? const Color(0xFF9B6200)
        : const Color(0xFF087E58);

    final backgroundColor = stale
        ? const Color(0xFFFFF3D8)
        : const Color(0xFFE8F7EF);

    final borderColor = stale
        ? const Color(0xFFFFD88A)
        : const Color(0xFFB8E6CA);

    return Container(
      key: const ValueKey('monitoring-reading-status'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              stale
                  ? Icons.warning_amber_rounded
                  : Icons.check_circle_outline,
              color: statusColor,
              size: 28,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stale
                      ? 'BELUM ADA DATA TERBARU'
                      : 'DATA TERBARU TERSEDIA',
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  stale
                      ? 'Pembacaan terakhir ${_readingAge(timestamp)}'
                      : 'Pembacaan ${_readingAge(timestamp)}',
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Waktu pembacaan terakhir:',
                  style: TextStyle(
                    color: Color(0xFF596B85),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _timeWib(timestamp),
                  style: const TextStyle(
                    color: Color(0xFF26354A),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  stale
                      ? 'Angka pengukuran di bawah merupakan data terakhir '
                          'yang diterima server, bukan kondisi perangkat saat ini. '
                          'Periksa koneksi internet dan sumber daya perangkat.'
                      : 'Pembacaan terbaru tersedia dari server. Data akan '
                          'diperbarui secara otomatis selama halaman Monitoring aktif.',
                  style: const TextStyle(
                    color: Color(0xFF596B85),
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metric(
    double width,
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFE8EDF4)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 23),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      value,
                      style: const TextStyle(
                        color: Color(0xFF18243A),
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGraph(List<SensorReading> rows) {
    if (rows.isEmpty) {
      return const AppEmptyState(
        message: 'Data grafik monitoring belum tersedia.',
      );
    }

    final peak = rows.fold<double>(
      0,
      (maximum, row) => row.energyWh > maximum ? row.energyWh : maximum,
    );

    // Normalisasi hanya untuk penggambaran.
    // Nilai asli tetap digunakan pada tooltip.
    final scale = peak > 0 ? peak : 1.0;
    final firstTime = rows.first.timestamp.toUtc();
    final lastTime = rows.last.timestamp.toUtc();
    final spanMilliseconds = lastTime.difference(firstTime).inMilliseconds;
    final hasTimeRange = spanMilliseconds > 0;

    // Satu garis utuh; posisi horizontal mengikuti waktu pembacaan.
    final spots = [
      for (final row in rows)
        FlSpot(
          hasTimeRange
              ? row.timestamp.toUtc().difference(firstTime).inMilliseconds /
                  spanMilliseconds
              : 0.5,
          row.energyWh / scale,
        ),
    ];

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE8EDF4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Energi per interval pengukuran',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: Color(0xFF18243A),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Menampilkan energi yang dihasilkan pada setiap interval '
              'pembacaan, bukan total energi harian.',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 220,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: 1,
                  minY: 0,
                  maxY: 1.2,
                  borderData: FlBorderData(show: false),
                  gridData: const FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: 0.25,
                  ),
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
                        reservedSize: 70,
                        interval: 0.25,
                        maxIncluded: false,
                        getTitlesWidget: (value, meta) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(
                            formatMeasurement(value * scale),
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              color: _muted,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ),
                    ),
                    bottomTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                  ),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      maxContentWidth: 190,
                      getTooltipItems: (touchedSpots) {
                        return touchedSpots.map((spot) {
                          final row = rows[spot.spotIndex];

                          return LineTooltipItem(
                            '${_timeWib(row.timestamp)}\n'
                            '${formatMeasurement(row.energyWh)} Wh\n'
                            'Interval ${row.intervalSeconds} detik',
                            const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                            ),
                          );
                        }).toList();
                      },
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots,
                      isCurved: false,
                      color: _blue,
                      barWidth: 2.5,
                      dotData: FlDotData(show: rows.length <= 12),
                      belowBarData: BarAreaData(
                        show: true,
                        color: const Color(0x190866FF),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 70),
              child: hasTimeRange
                  ? Row(
                      children: [
                        Expanded(
                          child: Text(
                            _clockWib(firstTime),
                            style: const TextStyle(
                              color: _muted,
                              fontSize: 10,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            _clockWib(
                              firstTime.add(
                                Duration(
                                  milliseconds: spanMilliseconds ~/ 2,
                                ),
                              ),
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: _muted,
                              fontSize: 10,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            _clockWib(lastTime),
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              color: _muted,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Center(
                      child: Text(
                        _clockWib(firstTime),
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 10,
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 6),
            const Center(
              child: Text(
                'Waktu (WIB)',
                style: TextStyle(color: _muted, fontSize: 11),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              hasTimeRange
                  ? '${_timeWib(firstTime)}\nsampai ${_timeWib(lastTime)}'
                  : _timeWib(firstTime),
              style: const TextStyle(
                color: _muted,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${rows.length} pembacaan ditampilkan, dari yang terlama '
              'hingga terbaru. Sentuh grafik untuk melihat waktu dan nilai '
              'asli. Jarak mendatar mengikuti selisih waktu pembacaan.',
              style: const TextStyle(
                color: _muted,
                fontSize: 11,
                height: 1.5,
              ),
            ),
            if (peak == 0) ...[
              const SizedBox(height: 6),
              const Text(
                'Semua nilai energi interval yang diterima bernilai nol.',
                style: TextStyle(color: _muted, fontSize: 11),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTable(List<SensorReading> rows) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(11) / 11;
        final rowHeight =
            (46 * textScale).clamp(46.0, 100.0).toDouble();
        final headingHeight =
            (46 * textScale).clamp(46.0, 100.0).toDouble();

        return Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFFE8EDF4)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                columnSpacing: 14,
                horizontalMargin: 12,
                headingRowHeight: headingHeight,
                dataRowMinHeight: rowHeight,
                dataRowMaxHeight: rowHeight,
                headingTextStyle: const TextStyle(
                  color: _muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
                dataTextStyle: const TextStyle(
                  color: Color(0xFF26354A),
                  fontSize: 11,
                ),
                columns: const [
                  DataColumn(label: Text('Waktu (WIB)')),
                  DataColumn(label: Text('V'), numeric: true),
                  DataColumn(label: Text('A'), numeric: true),
                  DataColumn(label: Text('W'), numeric: true),
                  DataColumn(label: Text('Wh/interval'), numeric: true),
                ],
                rows: [
                  for (final row in rows)
                    DataRow(
                      cells: [
                        DataCell(Text(_timeWib(row.timestamp))),
                        DataCell(
                          Text(
                            formatMeasurement(row.voltageV, decimals: 2),
                          ),
                        ),
                        DataCell(Text(formatMeasurement(row.currentA))),
                        DataCell(Text(formatMeasurement(row.powerW))),
                        DataCell(Text(formatMeasurement(row.energyWh))),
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

class _MonitoringData {
  const _MonitoringData({
    required this.dashboard,
    required this.readings,
  });

  final DashboardData? dashboard;
  final List<SensorReading> readings;
}
