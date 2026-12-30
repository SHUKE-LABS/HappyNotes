class FanfouUserAccount {
  int? id;
  int? userId;
  final int syncType;
  final int? status;

  /// The authorizing user's Fanfou id / screen name.
  final String? fanfouUserId;

  String? statusText = '';

  bool get isActive {
    return statusText == 'Normal';
  }

  bool get isDisabled {
    return statusText == 'Disabled' || (statusText ?? '').contains('Inactive');
  }

  FanfouUserAccount({
    this.id,
    this.userId,
    required this.syncType,
    this.status,
    this.fanfouUserId,
    this.statusText,
  });

  factory FanfouUserAccount.fromJson(Map<String, dynamic> json) {
    return FanfouUserAccount(
      id: json['id'],
      userId: json['userId'],
      syncType: json['syncType'],
      status: json['status'],
      fanfouUserId: json['fanfouUserId'],
      statusText: json['statusText'],
    );
  }
}
