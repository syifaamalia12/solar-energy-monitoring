import 'dart:async';

import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../models/dashboard_data.dart';
import '../models/energy_prediction.dart';
import '../services/api_dashboard_service.dart';
import '../services/dashboard_service.dart';
import '../services/prediction_service.dart';
import '../utils/measurement_format.dart';
import '../widgets/app_states.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    this.service,
    this.now,
    this.predictionService,
    this.onOpenPrediction,
  });

  final DashboardService? service;
  final DateTime Function()? now;
  final PredictionService? predictionService;
  final VoidCallback? onOpenPrediction;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  late final DashboardService _service;
  late Future<DashboardData?> _future;

  Timer? _timer;
  bool _isFetching = false;

  bool _connectionDialogPending = false;
  bool _isConnectionDialogShowing = false;

  DashboardData? _lastData;
  DeviceConnectionStatus? _connectionStatus;
  bool _statusUnavailable = false;

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Aplikasi menerima layanan API dari main.dart.
    // Fallback dipertahankan untuk tes tanpa service.
    _service =
        widget.service ?? MockDashboardService(deviceId: AppConfig.deviceId);

    _future = _fetch();

    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle == null || lifecycle == AppLifecycleState.resumed) {
      _startTimer();
    }
  }

  Future<DashboardData?> _fetch() {
    _isFetching = true;

    final future =
        Future<DashboardData?>.sync(() async {
          final results = await Future.wait<dynamic>([
            _service.fetchDashboard(),
            _refreshDeviceStatus(),
          ]);
          final data = results[0] as DashboardData?;
          _lastData = data;
          return data;
        }).whenComplete(() {
          _isFetching = false;
        });

    future.ignore();
    return future;
  }

  Future<void> _refreshDeviceStatus() async {
    final service = _service;

    if (service is! DeviceStatusService) return;

    try {
      final previousStatus = _connectionStatus;

      final newStatus = await (service as DeviceStatusService)
          .fetchDeviceStatus();

      _connectionStatus = newStatus;
      _statusUnavailable = false;

      final statusChanged =
          previousStatus != null &&
          previousStatus.isOnline != newStatus.isOnline;

      if (statusChanged) {
        _scheduleConnectionDialog(newStatus.isOnline);
      }
    } catch (_) {
      _statusUnavailable = true;
    }
  }

  Widget _connectionNotice() {
    final status = _connectionStatus;
    final lastSeen = status?.lastSeen;
    final offline = status != null && !status.isOnline;
    if (!offline && !_statusUnavailable) return const SizedBox.shrink();
    final color = offline ? const Color(0xFFB42318) : const Color(0xFF996000);
    return Container(
      key: ValueKey(
        offline ? 'device-offline-banner' : 'device-status-unknown',
      ),
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: offline ? const Color(0xFFFFE9E7) : const Color(0xFFFFF7DD),
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  offline
                      ? 'Pengiriman data perangkat terhenti'
                      : 'Status perangkat belum dapat diperiksa',
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 5),
                Text(
                  offline
                      ? 'Server belum menerima kiriman data yang berhasil disimpan dalam 3 menit terakhir. '
                            'Periksa koneksi internet dan sumber daya perangkat. '
                            'Peringatan hilang setelah backend mengonfirmasi status online.'
                      : 'Periksa koneksi internet HP atau komputer, lalu coba muat ulang. '
                            'Kondisi perangkat belum dapat dipastikan.',
                  style: TextStyle(color: color, fontSize: 12),
                ),
                if (offline && lastSeen != null) ...[
                  const SizedBox(height: 5),
                  Text(
                    'Kiriman terakhir diterima server: ${_formatWib(lastSeen)}',
                    style: TextStyle(color: color, fontSize: 11),
                  ),
                ],
                if (offline && _statusUnavailable) ...[
                  const SizedBox(height: 5),
                  Text(
                    'Pemeriksaan status terbaru gagal. Menampilkan status offline terakhir.',
                    style: TextStyle(color: color, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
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

  void _scheduleConnectionDialog(bool isOnline) {
    if (_connectionDialogPending || _isConnectionDialogShowing) return;

    _connectionDialogPending = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _connectionDialogPending = false;

      if (!mounted) return;

      _showConnectionDialog(isOnline);
    });
  }

  Future<void> _showConnectionDialog(bool isOnline) async {
    if (!mounted || _isConnectionDialogShowing) return;

    _isConnectionDialogShowing = true;

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          final color = isOnline
              ? const Color(0xFF087E58)
              : const Color(0xFFB42318);

          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            icon: Icon(
              isOnline
                  ? Icons.check_circle_rounded
                  : Icons.warning_amber_rounded,
              color: color,
              size: 48,
            ),
            title: Text(
              isOnline ? 'Perangkat Kembali Normal' : 'Peringatan Perangkat',
              textAlign: TextAlign.center,
            ),
            content: Text(
              isOnline
                  ? 'Pengiriman data panel surya sudah kembali diterima oleh server.'
                  : 'Pengiriman data panel surya terhenti lebih dari 3 menit. Silakan periksa koneksi dan perangkat IoT.',
              textAlign: TextAlign.center,
            ),
            actionsAlignment: MainAxisAlignment.center,
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: color),
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                },
                child: const Text('Mengerti'),
              ),
            ],
          );
        },
      );
    } finally {
      _isConnectionDialogShowing = false;
    }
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

  String _formatWib(DateTime timestamp) {
    final time = timestamp.toUtc().add(const Duration(hours: 7));

    String two(int value) => value.toString().padLeft(2, '0');

    return '${two(time.day)}/${two(time.month)}/${time.year}, '
        '${two(time.hour)}:${two(time.minute)} WIB';
  }

  String _todayWib() {
    return _now()
        .toUtc()
        .add(const Duration(hours: 7))
        .toIso8601String()
        .substring(0, 10);
  }

  bool _isStale(DateTime timestamp) {
    return _now().toUtc().difference(timestamp.toUtc()) >
        const Duration(minutes: 3);
  }

  String _readingAge(DateTime timestamp) {
    final age = _now().toUtc().difference(timestamp.toUtc());

    if (age.isNegative) {
      return 'Waktu pembacaan mendahului waktu perangkat';
    }

    if (age.inMinutes == 0) {
      return 'Pembacaan terakhir baru saja';
    }

    if (age.inHours == 0) {
      return 'Pembacaan terakhir ${age.inMinutes} menit lalu';
    }

    if (age.inDays == 0) {
      final hours = age.inHours;
      final minutes = age.inMinutes % 60;
      final duration = minutes == 0
          ? '$hours jam'
          : '$hours jam $minutes menit';

      return 'Pembacaan terakhir $duration lalu';
    }

    final days = age.inDays;
    final hours = age.inHours % 24;
    final duration = hours == 0 ? '$days hari' : '$days hari $hours jam';

    return 'Pembacaan terakhir $duration lalu';
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DashboardData?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          if (_lastData != null) return _buildData(context, _lastData!);
          return const AppLoading();
        }

        if (snapshot.hasError) {
          final error = snapshot.error;

          return Column(
            children: [
              _connectionNotice(),
              AppErrorState(
                message: error is DashboardApiException
                    ? error.message
                    : 'Data monitoring gagal dimuat. Silakan coba lagi.',
                onRetry: _reload,
              ),
            ],
          );
        }

        final data = snapshot.data;

        if (data == null) {
          return Column(
            children: [
              _connectionNotice(),
              const AppEmptyState(message: 'Data monitoring belum tersedia.'),
              OutlinedButton.icon(
                onPressed: _reload,
                icon: const Icon(Icons.refresh),
                label: const Text('Coba lagi'),
              ),
            ],
          );
        }

        return _buildData(context, data);
      },
    );
  }

  Widget _buildData(BuildContext context, DashboardData data) {
    final stale = _isStale(data.readingTimestamp);
    final energy = data.hasDailySummary && data.hasDailyReadings
        ? formatMeasurement(data.totalEnergyWh)
        : '--';

    final statusColor = stale
        ? const Color(0xFF996000)
        : const Color(0xFF087E58);
    final predictionService = widget.predictionService;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEDF4FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.solar_power,
                    color: Color(0xFF12477E),
                    size: 26,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Status Perangkat',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Icon(
                              Icons.circle,
                              size: 7,
                              color: statusColor,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              stale
                                  ? 'Belum ada data terbaru'
                                  : 'Pembacaan terbaru tersedia',
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        data.isTestData
                            ? 'Waktu pembacaan contoh'
                            : _readingAge(data.readingTimestamp),
                        style: const TextStyle(
                          color: Color(0xFF75839A),
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _formatWib(data.readingTimestamp),
                        style: const TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        _connectionNotice(),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0866FF), Color(0xFF12477E)],
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Produksi Energi Harian',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.bolt_rounded,
                    color: Color(0xFFFFD54F),
                    size: 28,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          energy,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Text(
                          'Wh',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (data.hasDailySummary) ...[
                Text(
                  'Tanggal rekap energi (WIB): ${data.summaryDate}',
                  style: const TextStyle(
                    color: Color(0xFFDCEAFF),
                    fontSize: 11,
                  ),
                ),
                if (!data.hasDailyReadings) ...[
                  const SizedBox(height: 6),
                  Text(
                    data.summaryDate == _todayWib()
                        ? 'Belum ada data energi hari ini.'
                        : 'Belum ada pembacaan pada tanggal rekap tersebut.',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ],
              ] else ...[
                const SizedBox(height: 6),
                const Text(
                  'Ringkasan energi harian sementara tidak tersedia.',
                  style: TextStyle(color: Colors.white, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(12) / 12;
            final columns = constraints.maxWidth >= 300 && textScale <= 1.2
                ? 2
                : 1;
            final width = (constraints.maxWidth - (columns - 1) * 10) / columns;

            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _MetricCard(
                  width: width,
                  label: 'Tegangan',
                  value: formatMeasurement(data.voltageV, decimals: 2),
                  unit: 'V',
                  icon: Icons.bolt_outlined,
                  color: const Color(0xFFFF3868),
                  background: const Color(0xFFFFEBF1),
                ),
                _MetricCard(
                  width: width,
                  label: 'Arus',
                  value: formatMeasurement(data.currentA),
                  unit: 'A',
                  icon: Icons.electrical_services_outlined,
                  color: const Color(0xFF14A75B),
                  background: const Color(0xFFE9FAEF),
                ),
                _MetricCard(
                  width: width,
                  label: 'Daya',
                  value: formatMeasurement(data.powerW),
                  unit: 'W',
                  icon: Icons.flash_on_rounded,
                  color: const Color(0xFFE5A000),
                  background: const Color(0xFFFFF7DD),
                ),
                _MetricCard(
                  width: width,
                  label: 'Energi harian',
                  value: energy,
                  unit: 'Wh',
                  icon: Icons.battery_charging_full_rounded,
                  color: const Color(0xFF0866FF),
                  background: const Color(0xFFEDF4FF),
                ),
              ],
            );
          },
        ),
        if (stale) ...[
          const SizedBox(height: 12),
          const Text(
            'Menampilkan pembacaan terakhir yang tersedia. '
            'Kondisi ini belum memastikan perangkat offline.',
            style: TextStyle(color: Color(0xFF79643A), fontSize: 11),
          ),
        ],
        if (predictionService != null) ...[
          const SizedBox(height: 12),
          _HomePredictionCard(
            // Setiap siklus pemuatan Dashboard membuat ringkasan baru.
            service: predictionService,
            onOpenPrediction: widget.onOpenPrediction,
          ),
        ],
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFEDF4FF),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                data.isTestData
                    ? Icons.science_outlined
                    : Icons.cloud_done_outlined,
                color: const Color(0xFF0866FF),
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  data.isTestData
                      ? 'Data pengujian\n'
                            'Angka berikut hanya contoh tampilan, '
                            'bukan pembacaan sensor atau hasil API.'
                      : 'Data dari API\n'
                            'Menampilkan pembacaan terakhir yang tersedia. '
                            'Data pada server masih dapat berupa data pengujian.',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF405B80),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (data.isTestData) ...[
          const SizedBox(height: 6),
          const Text('Belum terhubung ke API.'),
        ],
        const SizedBox(height: 10),
        Text(
          data.isTestData
              ? 'Simulasi diambil ulang setiap 60 detik. '
                    'Nilai contoh tetap sama.'
              : 'Data diambil ulang setiap 60 detik saat Dashboard aktif.',
          style: const TextStyle(color: Color(0xFF75839A), fontSize: 11),
        ),
      ],
    );
  }
}

class _HomePredictionCard extends StatefulWidget {
  const _HomePredictionCard({required this.service, this.onOpenPrediction});

  final PredictionService service;
  final VoidCallback? onOpenPrediction;

  @override
  State<_HomePredictionCard> createState() => _HomePredictionCardState();
}

class _HomePredictionCardState extends State<_HomePredictionCard> {
  late Future<EnergyPrediction?> _future;
  bool _isFetching = false;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<EnergyPrediction?> _fetch() {
    _isFetching = true;

    final future =
        Future<EnergyPrediction?>.sync(
          () => widget.service.fetchLatestPrediction(),
        ).whenComplete(() {
          _isFetching = false;
        });

    future.ignore();
    return future;
  }

  void _retry() {
    if (!mounted || _isFetching) return;

    setState(() {
      _future = _fetch();
    });
  }

  String _targetDate(String date) {
    final parts = date.split('-');
    return '${parts[2]}/${parts[1]}/${parts[0]}';
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const ValueKey('home-prediction-card'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.insights_rounded,
                  color: Color(0xFF0866FF),
                  size: 26,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Ringkasan Prediksi',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FutureBuilder<EnergyPrediction?>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Row(
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Memuat ringkasan prediksi...',
                          style: TextStyle(
                            color: Color(0xFF75839A),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  );
                }

                if (snapshot.hasError) {
                  final error = snapshot.error;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Ringkasan prediksi gagal dimuat.',
                        style: TextStyle(
                          color: Color(0xFF996000),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        error is PredictionApiException
                            ? error.message
                            : 'Silakan coba kembali.',
                        style: const TextStyle(
                          color: Color(0xFF75839A),
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextButton.icon(
                        key: const ValueKey('home-prediction-retry'),
                        onPressed: _retry,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Ulangi prediksi'),
                      ),
                    ],
                  );
                }

                final prediction = snapshot.data;

                if (prediction == null) {
                  return const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Prediksi energi belum tersedia.',
                        key: ValueKey('home-prediction-empty'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Belum ada hasil prediksi yang tersedia dari backend.',
                        style: TextStyle(
                          color: Color(0xFF75839A),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${formatMeasurement(prediction.predictedEnergyWh)} Wh',
                      key: const ValueKey('home-prediction-energy'),
                      style: const TextStyle(
                        color: Color(0xFF0866FF),
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      key: const ValueKey('home-prediction-target-date'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDF4FF),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.calendar_today_outlined,
                            size: 15,
                            color: Color(0xFF0866FF),
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              'Tanggal target: '
                              '${_targetDate(prediction.predictionDate)}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF24558D),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Model: ${prediction.modelName}',
                      style: const TextStyle(
                        color: Color(0xFF75839A),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Tanggal target mengikuti hasil backend, '
                      'tidak selalu untuk besok.',
                      style: TextStyle(color: Color(0xFF75839A), fontSize: 11),
                    ),
                  ],
                );
              },
            ),
            if (widget.onOpenPrediction != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: const ValueKey('home-open-prediction'),
                  onPressed: widget.onOpenPrediction,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  label: const Text('Lihat prediksi'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.width,
    required this.label,
    required this.value,
    required this.unit,
    required this.icon,
    required this.color,
    required this.background,
  });

  final double width;
  final String label;
  final String value;
  final String unit;
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        color: Color(0xFF75839A),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '$value $unit',
                      style: const TextStyle(
                        color: Color(0xFF18243A),
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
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
}
