
import 'dart:async';

import 'package:flutter/material.dart';

import '../models/energy_prediction.dart';
import '../services/prediction_service.dart';
import '../utils/measurement_format.dart';
import '../widgets/app_states.dart';

class PredictionScreen extends StatefulWidget {
  const PredictionScreen({super.key, this.service});

  final PredictionService? service;

  @override
  State<PredictionScreen> createState() => _PredictionScreenState();
}

class _PredictionScreenState extends State<PredictionScreen> {
  late Future<EnergyPrediction?> _future;

  static const Color _blue = Color(0xFF0866FF);
  static const Color _muted = Color(0xFF75839A);

  static const String _imagePath =
      'assets/images/Panel Surya di Bawah Sinar Matahari.png';

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  @override
  void didUpdateWidget(covariant PredictionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.service != widget.service) {
      _future = _fetch();
    }
  }

  Future<EnergyPrediction?> _fetch() {
    return Future<EnergyPrediction?>.sync(() {
      final service = widget.service;

      if (service == null) {
        throw const PredictionApiException(
          'Layanan prediksi belum dikonfigurasi.',
        );
      }

      return service.fetchLatestPrediction();
    });
  }

  void _reload() {
    setState(() {
      _future = _fetch();
    });
  }

  String _formatDate(String date) {
    final parts = date.split('-');
    if (parts.length != 3) return date;
    return '${parts[2]}/${parts[1]}/${parts[0]}';
  }

  String _formatWib(DateTime timestamp) {
    final time = timestamp.toUtc().add(
      const Duration(hours: 7),
    );

    String two(int value) => value.toString().padLeft(2, '0');

    return '${two(time.day)}/${two(time.month)}/${time.year}, '
        '${two(time.hour)}:${two(time.minute)}:'
        '${two(time.second)} WIB';
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<EnergyPrediction?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const AppLoading(
            message: 'Memuat prediksi energi...',
          );
        }

        if (snapshot.hasError) {
          final error = snapshot.error;

          return AppErrorState(
            message: error is PredictionApiException
                ? error.message
                : 'Prediksi energi gagal dimuat. Silakan coba lagi.',
            onRetry: _reload,
          );
        }

        final data = snapshot.data;

        if (data == null) {
          return _buildEmpty();
        }

        return _buildData(context, data);
      },
    );
  }

  Widget _buildEmpty() {
    return Card(
      margin: EdgeInsets.zero,
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppEmptyState(
                message: 'Prediksi energi belum tersedia.',
              ),
              const SizedBox(height: 8),
              const Text(
                'Belum ada hasil prediksi yang tersedia dari backend.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _muted,
                  fontSize: 12,
                ),
              ),

            ],
          ),
        ),
      ),
    );
  }

  Widget _buildData(BuildContext context, EnergyPrediction data) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Prediksi produksi energi harian panel surya',
          style: TextStyle(
            color: _muted,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 14),

        _buildPredictionCard(context, data),

        const SizedBox(height: 16),

        _buildModelCard(Theme.of(context), data),


      ],
    );
  }

  // KARTU UTAMA PREDIKSI ENERGI
  Widget _buildPredictionCard(
    BuildContext context,
    EnergyPrediction data,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = MediaQuery.sizeOf(context).width;
        final compact = screenWidth < 600;

        // Layar sempit mendapat tinggi tambahan agar tidak overflow.
        final cardHeight = screenWidth < 700 ? 280.0 : 250.0;

        final imageWidth = compact
            ? constraints.maxWidth * 0.66
            : (constraints.maxWidth * 0.48)
                .clamp(300.0, 560.0)
                .toDouble();

        return Container(
          width: double.infinity,
          height: cardHeight,
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                Color(0xFF0866FF),
                Color(0xFF0759C0),
                Color(0xFF12477E),
              ],
              stops: [0.0, 0.58, 1.0],
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: _blue.withValues(alpha: 0.18),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              // GAMBAR PANEL SURYA DI KANAN
              Positioned(
                right: compact ? -4 : 0,
                bottom: 0,
                width: imageWidth,
                height: cardHeight,
                child: Image.asset(
                  _imagePath,
                  fit: BoxFit.contain,
                  alignment: Alignment.bottomRight,
                  errorBuilder: (context, error, stackTrace) {
                    return const SizedBox.shrink();
                  },
                ),
              ),

              // INFORMASI PREDIKSI DI KIRI
              Positioned(
                left: 20,
                top: 16,
                bottom: 16,
                right: compact
                    ? imageWidth * 0.48
                    : imageWidth * 0.55,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.auto_graph_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 11),
                        const Expanded(
                          child: Text(
                            'Prediksi produksi energi',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${formatMeasurement(data.predictedEnergyWh)} Wh',
                        key: const ValueKey('prediction-energy'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),

                    const SizedBox(height: 14),

                    // TANGGAL TARGET
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.calendar_today_rounded,
                            color: Color(0xFFDCEAFF),
                            size: 15,
                          ),
                          const SizedBox(width: 9),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Tanggal target (WIB)',
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: Color(0xFFDCEAFF),
                                    fontSize: 11,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  _formatDate(data.predictionDate),
                                  key: const ValueKey(
                                    'prediction-target-date',
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white,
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
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // KARTU INFORMASI MODEL AI
  Widget _buildModelCard(
    ThemeData theme,
    EnergyPrediction data,
  ) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: theme.dividerColor.withValues(alpha: 0.55),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF2FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const _SolarPanelSunIllustration(),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Informasi Model AI',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF172033),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 18),

            const Text(
              'Model prediksi',
              style: TextStyle(
                color: _muted,
                fontSize: 12,
              ),
            ),

            const SizedBox(height: 5),

            Text(
              data.modelName,
              key: const ValueKey('prediction-model'),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),

            const SizedBox(height: 16),

            Divider(
              height: 1,
              color: theme.dividerColor.withValues(alpha: 0.65),
            ),

            const SizedBox(height: 14),

            const Text(
              'Waktu prediksi dibuat',
              style: TextStyle(
                color: _muted,
                fontSize: 12,
              ),
            ),

            const SizedBox(height: 5),

            Row(
              children: [
                const Icon(
                  Icons.schedule_rounded,
                  size: 16,
                  color: _muted,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    _formatWib(data.createdAt),
                    key: const ValueKey('prediction-created-at'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F6FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: _blue,
                    size: 18,
                  ),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Model dijalankan oleh layanan AI. '
                      'Aplikasi hanya mengambil dan menampilkan '
                      'hasil prediksi dari server.',
                      style: TextStyle(
                        color: Color(0xFF405B80),
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ILUSTRASI PANEL SURYA UNTUK KARTU INFORMASI MODEL AI
class _SolarPanelSunIllustration extends StatelessWidget {
  const _SolarPanelSunIllustration();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _SolarPanelSunPainter(),
      child: const SizedBox.expand(),
    );
  }
}

class _SolarPanelSunPainter extends CustomPainter {
  const _SolarPanelSunPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final unit = size.shortestSide;
    final stroke = unit * 0.035;

    // MATAHARI
    final sunCenter = Offset(
      size.width * 0.72,
      size.height * 0.27,
    );

    final sunRadius = unit * 0.16;

    canvas.drawCircle(
      sunCenter,
      sunRadius,
      Paint()..color = const Color(0xFFFFB900),
    );

    // SINAR MATAHARI
    final rayPaint = Paint()
      ..color = const Color(0xFFFFB900)
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < 8; i++) {
      final inner = sunRadius + unit * 0.055;
      final outer = sunRadius + unit * 0.13;

      canvas.drawLine(
        Offset(
          sunCenter.dx + inner * _cos(i),
          sunCenter.dy + inner * _sin(i),
        ),
        Offset(
          sunCenter.dx + outer * _cos(i),
          sunCenter.dy + outer * _sin(i),
        ),
        rayPaint,
      );
    }

    // PANEL SURYA
    final panel = Path()
      ..moveTo(size.width * 0.12, size.height * 0.48)
      ..lineTo(size.width * 0.83, size.height * 0.39)
      ..lineTo(size.width * 0.96, size.height * 0.72)
      ..lineTo(size.width * 0.25, size.height * 0.82)
      ..close();

    canvas.drawPath(
      panel,
      Paint()..color = const Color(0xFFDCEAFF),
    );

    canvas.drawPath(
      panel,
      Paint()
        ..color = const Color(0xFF0866FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 1.5
        ..strokeJoin = StrokeJoin.round,
    );

    // KISI-KISI PANEL
    final gridPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = stroke * 0.65
      ..style = PaintingStyle.stroke;

    for (var i = 1; i <= 3; i++) {
      final t = i / 4;

      canvas.drawLine(
        Offset(
          size.width * (0.12 + (0.83 - 0.12) * t),
          size.height * (0.48 + (0.39 - 0.48) * t),
        ),
        Offset(
          size.width * (0.25 + (0.96 - 0.25) * t),
          size.height * (0.82 + (0.72 - 0.82) * t),
        ),
        gridPaint,
      );
    }

    for (var i = 1; i <= 2; i++) {
      final t = i / 3;

      canvas.drawLine(
        Offset(
          size.width * (0.12 + (0.25 - 0.12) * t),
          size.height * (0.48 + (0.82 - 0.48) * t),
        ),
        Offset(
          size.width * (0.83 + (0.96 - 0.83) * t),
          size.height * (0.39 + (0.72 - 0.39) * t),
        ),
        gridPaint,
      );
    }

    // TIANG PENYANGGA
    final standPaint = Paint()
      ..color = const Color(0xFF0866FF)
      ..strokeWidth = stroke * 1.5
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(size.width * 0.58, size.height * 0.80),
      Offset(size.width * 0.58, size.height * 0.94),
      standPaint,
    );

    canvas.drawLine(
      Offset(size.width * 0.43, size.height * 0.95),
      Offset(size.width * 0.73, size.height * 0.95),
      standPaint,
    );
  }

  double _sin(int index) {
    const values = [
      0.0,
      0.70710678,
      1.0,
      0.70710678,
      0.0,
      -0.70710678,
      -1.0,
      -0.70710678,
    ];

    return values[index % 8];
  }

  double _cos(int index) {
    const values = [
      1.0,
      0.70710678,
      0.0,
      -0.70710678,
      -1.0,
      -0.70710678,
      0.0,
      0.70710678,
    ];

    return values[index % 8];
  }

  @override
  bool shouldRepaint(
    covariant _SolarPanelSunPainter oldDelegate,
  ) {
    return false;
  }
}
