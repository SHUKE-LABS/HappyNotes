/// The server-authoritative plan for the signed-in account.
enum EntitlementPlan {
  trial,
  free,
  premium,
  lifetime,
}

/// Entitlement data returned by HappyNotes.Api.
class EntitlementStatus {
  final EntitlementPlan plan;
  final DateTime? trialEndsAt;
  final DateTime? premiumExpiresAt;
  final int daysLeft;
  final bool syncPaused;

  const EntitlementStatus({
    required this.plan,
    required this.trialEndsAt,
    required this.premiumExpiresAt,
    required this.daysLeft,
    required this.syncPaused,
  });

  const EntitlementStatus.empty()
      : plan = EntitlementPlan.free,
        trialEndsAt = null,
        premiumExpiresAt = null,
        daysLeft = 0,
        syncPaused = false;

  factory EntitlementStatus.fromJson(Map<String, dynamic> json) {
    final rawPlan = json['plan']?.toString().toLowerCase();
    final plan = switch (rawPlan) {
      'trial' => EntitlementPlan.trial,
      'free' => EntitlementPlan.free,
      'premium' => EntitlementPlan.premium,
      'lifetime' => EntitlementPlan.lifetime,
      _ => throw FormatException('Unknown entitlement plan: $rawPlan'),
    };

    return EntitlementStatus(
      plan: plan,
      trialEndsAt: _readUnixSeconds(json['trialEndsAt'], 'trialEndsAt'),
      premiumExpiresAt:
          _readUnixSeconds(json['premiumExpiresAt'], 'premiumExpiresAt'),
      daysLeft: _readNonNegativeInt(json['daysLeft'], 'daysLeft'),
      syncPaused: _readBool(json['syncPaused'], 'syncPaused'),
    );
  }

  static DateTime? _readUnixSeconds(dynamic value, String field) {
    if (value == null) return null;
    if (value is! num || !value.isFinite) {
      throw FormatException('Invalid entitlement $field: $value');
    }
    return DateTime.fromMillisecondsSinceEpoch(
      (value * Duration.millisecondsPerSecond).round(),
      isUtc: true,
    );
  }

  static int _readNonNegativeInt(dynamic value, String field) {
    if (value is! num || !value.isFinite || value < 0 || value % 1 != 0) {
      throw FormatException('Invalid entitlement $field: $value');
    }
    return value.toInt();
  }

  static bool _readBool(dynamic value, String field) {
    if (value is! bool) {
      throw FormatException('Invalid entitlement $field: $value');
    }
    return value;
  }

  bool get isTrial => plan == EntitlementPlan.trial;
  bool get isPremium => plan == EntitlementPlan.premium;
  bool get isLifetime => plan == EntitlementPlan.lifetime;

  bool hasActivePaidPlan(DateTime now) {
    switch (plan) {
      case EntitlementPlan.trial:
      case EntitlementPlan.free:
        return false;
      case EntitlementPlan.premium:
        return premiumExpiresAt == null || premiumExpiresAt!.isAfter(now);
      case EntitlementPlan.lifetime:
        return true;
    }
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is EntitlementStatus &&
            other.plan == plan &&
            other.trialEndsAt == trialEndsAt &&
            other.premiumExpiresAt == premiumExpiresAt &&
            other.daysLeft == daysLeft &&
            other.syncPaused == syncPaused;
  }

  @override
  int get hashCode => Object.hash(
        plan,
        trialEndsAt,
        premiumExpiresAt,
        daysLeft,
        syncPaused,
      );
}
