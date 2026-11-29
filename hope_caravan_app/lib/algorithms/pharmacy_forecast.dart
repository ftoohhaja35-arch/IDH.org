class DispenseSample {
  const DispenseSample({required this.at, required this.quantity});

  final DateTime at;
  final int quantity;
}

class StockInput {
  const StockInput({
    required this.id,
    required this.drugName,
    required this.site,
    required this.available,
    required this.minLevel,
    required this.dispenses,
    this.expiry,
  });

  final String id;
  final String drugName;
  final String site;
  final int available;
  final int minLevel;
  final DateTime? expiry;
  final List<DispenseSample> dispenses;
}

class StockForecast {
  const StockForecast({
    required this.id,
    required this.drugName,
    required this.site,
    required this.available,
    required this.dailyBurnRate,
    required this.daysRemaining,
    required this.stockout,
    required this.lowStock,
    required this.expiryAlert,
    required this.expired,
    required this.expiry,
  });

  final String id;
  final String drugName;
  final String site;
  final int available;
  final double dailyBurnRate;

  /// Null when nothing was dispensed in the window, so a burn rate would be a guess.
  final double? daysRemaining;
  final bool stockout;
  final bool lowStock;
  final bool expiryAlert;
  final bool expired;
  final DateTime? expiry;

  bool get needsAttention => stockout || lowStock || expiryAlert || expired;
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Daily burn rate and days of stock left.
///
/// Burn rate = tablets dispensed in the last [windowDays] days / [windowDays],
/// including days with zero use so a quiet week is not hidden.
/// Low stock means a stock-out, available at or under [StockInput.minLevel],
/// or fewer than [lowDays] days left. Expiry is flagged inside [expiryHorizonDays].
List<StockForecast> forecastStock(
  List<StockInput> items, {
  DateTime? today,
  int windowDays = 14,
  int lowDays = 14,
  int expiryHorizonDays = 60,
}) {
  final todayDate = _dateOnly(today ?? DateTime.now());
  final windowStart = todayDate.subtract(Duration(days: windowDays - 1));
  final horizon = todayDate.add(Duration(days: expiryHorizonDays));
  final forecasts = <StockForecast>[];

  for (final item in items) {
    var dispensed = 0;
    for (final sample in item.dispenses) {
      if (sample.quantity <= 0) continue;
      final day = _dateOnly(sample.at);
      if (!day.isBefore(windowStart) && !day.isAfter(todayDate)) {
        dispensed += sample.quantity;
      }
    }
    final burn = windowDays <= 0 ? 0.0 : dispensed / windowDays;
    final double? days = burn <= 0 ? null : item.available / burn;
    final expiry = item.expiry == null ? null : _dateOnly(item.expiry!);
    final expired = expiry != null && expiry.isBefore(todayDate);
    final expiryAlert = expiry != null && !expired && !expiry.isAfter(horizon);
    final stockout = item.available <= 0;
    final low = stockout ||
        item.available <= item.minLevel ||
        (days != null && days < lowDays);
    forecasts.add(
      StockForecast(
        id: item.id,
        drugName: item.drugName,
        site: item.site,
        available: item.available,
        dailyBurnRate: burn,
        daysRemaining: days,
        stockout: stockout,
        lowStock: low,
        expiryAlert: expiryAlert,
        expired: expired,
        expiry: expiry,
      ),
    );
  }

  forecasts.sort((a, b) {
    int rank(StockForecast f) {
      if (f.stockout) return 0;
      if (f.expired) return 1;
      if (f.lowStock) return 2;
      if (f.expiryAlert) return 3;
      return 4;
    }

    final byRank = rank(a).compareTo(rank(b));
    if (byRank != 0) return byRank;
    final ad = a.daysRemaining ?? 9999;
    final bd = b.daysRemaining ?? 9999;
    return ad.compareTo(bd);
  });
  return forecasts;
}
