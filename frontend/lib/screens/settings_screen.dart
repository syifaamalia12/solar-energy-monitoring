
import 'package:flutter/material.dart';

import '../config/app_config.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const Color primaryColor = Color(0xFF0866FF);
  static const Color textColor = Color(0xFF202B3C);
  static const Color secondaryTextColor = Color(0xFF75839A);

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // PERANGKAT SAYA
          _section(
            icon: Icons.solar_power_rounded,
            color: primaryColor,
            title: 'Perangkat Saya',
            subtitle: 'Informasi perangkat panel surya',
            children: [
              _infoRow(
                'Nama perangkat',
                'Perangkat Panel Surya',
              ),
              const SizedBox(height: 12),
              _infoRow(
                'ID perangkat',
                AppConfig.deviceId,
              ),
              const SizedBox(height: 12),
              const Text(
                'Perangkat ini merupakan prototipe pemantauan '
                'energi panel surya.',
                style: TextStyle(
                  fontSize: 13,
                  color: secondaryTextColor,
                  height: 1.5,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // PREFERENSI APLIKASI
          _section(
            icon: Icons.tune_rounded,
            color: const Color(0xFF14A75B),
            title: 'Preferensi Aplikasi',
            subtitle: 'Informasi pengaturan tampilan',
            children: [
              _infoRow(
                'Satuan energi',
                'Wh (Watt-hour)',
              ),
              const SizedBox(height: 12),
              _infoRow(
                'Zona waktu',
                'WIB (Waktu Indonesia Barat)',
              ),
              const SizedBox(height: 12),
              _infoRow(
                'Pembaruan data',
                '${AppConfig.refreshInterval.inSeconds} detik',
              ),
              const SizedBox(height: 12),
              const Text(
                'Pengaturan ini mengikuti konfigurasi aplikasi '
                'yang sedang digunakan.',
                style: TextStyle(
                  fontSize: 13,
                  color: secondaryTextColor,
                  height: 1.5,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // PUSAT BANTUAN
          _section(
            icon: Icons.help_outline_rounded,
            color: const Color(0xFFE5A000),
            title: 'Pusat Bantuan',
            subtitle: 'Panduan penggunaan aplikasi',
            children: [
              _helpItem(
                'Beranda',
                'Menampilkan ringkasan pengukuran, '
                'status perangkat, dan energi harian.',
              ),
              _helpItem(
                'Monitoring',
                'Menampilkan pembacaan sensor, grafik, '
                'dan tabel pemantauan energi.',
              ),
              _helpItem(
                'Prediksi',
                'Menampilkan hasil prediksi produksi energi '
                'panel surya yang tersedia.',
              ),
              _helpItem(
                'Riwayat',
                'Melihat data pengukuran berdasarkan periode '
                'harian, mingguan, atau bulanan.',
              ),
              _helpItem(
                'Pengaturan',
                'Melihat informasi perangkat, preferensi aplikasi, '
                'dan panduan penggunaan.',
              ),
              SizedBox(height: 12),
              Text(
                'Catatan: tanda -- menunjukkan data belum tersedia '
                'dan tidak selalu berarti nilainya nol.',
                style: TextStyle(
                  fontSize: 13,
                  color: secondaryTextColor,
                  height: 1.5,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // TENTANG APLIKASI
          _section(
            icon: Icons.info_outline_rounded,
            color: const Color(0xFF3478E5),
            title: 'Tentang Aplikasi',
            subtitle: AppConfig.appName,
            children: const [
              Text(
                'Solar Energy Monitoring merupakan aplikasi '
                'pemantauan dan prediksi produksi energi panel surya.',
                style: TextStyle(
                  fontSize: 13,
                  color: textColor,
                  height: 1.6,
                ),
              ),
              SizedBox(height: 12),
              Text(
                'Aplikasi ini membantu pengguna melihat hasil '
                'pengukuran energi, memantau kondisi perangkat, '
                'serta mengetahui prediksi produksi energi '
                'panel surya.',
                style: TextStyle(
                  fontSize: 13,
                  color: textColor,
                  height: 1.6,
                ),
              ),
              SizedBox(height: 12),
              Text(
                'Dikembangkan sebagai bagian dari proyek '
                'Sistem Manajemen Energi Panel Surya Berbasis '
                'Artificial Intelligence.',
                style: TextStyle(
                  fontSize: 13,
                  color: secondaryTextColor,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // KARTU PENGATURAN
  
Widget _section({
  required IconData icon,
  required Color color,
  required String title,
  required String subtitle,
  required List<Widget> children,
}) {
  return Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    color: Colors.white,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(
        color: const Color(0xFFE5EAF1),
        width: 1,
      ),
    ),
    child: ExpansionTile(
      backgroundColor: const Color(0xFFEAF2FF),
      collapsedBackgroundColor: Colors.white,

      iconColor: const Color(0xFF0866FF),
      collapsedIconColor: const Color(0xFF75839A),

      textColor: const Color(0xFF0866FF),
      collapsedTextColor: const Color(0xFF263244),

      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          icon,
          color: color,
        ),
      ),

      title: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),

      subtitle: Text(
        subtitle,
        style: const TextStyle(
          fontSize: 12,
          color: Color(0xFF75839A),
        ),
      ),

      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),

      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ],
    ),
  );
}


  // BARIS INFORMASI
  static Widget _infoRow(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: secondaryTextColor,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: textColor,
          ),
        ),
      ],
    );
  }

  // ITEM PANDUAN
  static Widget _helpItem(String title, String description) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            style: const TextStyle(
              fontSize: 13,
              color: secondaryTextColor,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
