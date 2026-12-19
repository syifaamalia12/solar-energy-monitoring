class DashboardData {
  const DashboardData({
    required this.deviceId,
    required this.voltageV,
    required this.currentA,
    required this.powerW,
    required this.totalEnergyWh,
    required this.summaryDate,
    required this.readingTimestamp,
    required this.isTestData,
    this.readingCount = 0,
    this.hasDailySummary = true,
  });

  final String deviceId;
  final double voltageV;
  final double currentA;
  final double powerW;

  // Total energi satu hari, bukan energi satu interval.
  final double totalEnergyWh;

  // Tanggal rekap berdasarkan WIB.
  final String summaryDate;

  // Waktu pembacaan, bukan waktu permintaan API.
  final DateTime readingTimestamp;

  final bool isTestData;
  final int readingCount;

  // Menandakan apakah ringkasan energi harian berhasil diperoleh.
  final bool hasDailySummary;

  bool get hasDailyReadings => readingCount > 0;
}

// Status komunikasi berdasarkan waktu penerimaan di server.
class DeviceConnectionStatus {
  const DeviceConnectionStatus({required this.isOnline, this.lastSeen});

  final bool isOnline;
  final DateTime? lastSeen;
}
