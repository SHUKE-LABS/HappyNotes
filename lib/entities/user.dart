class User {
  String username;
  String email;
  bool emailVerified;
  bool hasPassword;
  String gravatar;
  int createdAt;

  User({
    required this.username,
    required this.email,
    this.emailVerified = true,
    this.hasPassword = true,
    required this.gravatar,
    required this.createdAt,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      username: json['username'],
      email: json['email'],
      emailVerified: _parseEmailVerified(json['emailVerified']),
      hasPassword: _parseHasPassword(json['hasPassword']),
      gravatar: json['gravatar'],
      createdAt: json['createdAt'],
    );
  }

  static bool _parseEmailVerified(dynamic value) {
    if (value == null) return true;
    if (value is bool) return value;
    if (value is num) return value != 0;

    final normalized = value.toString().trim().toLowerCase();
    if (normalized == '0' || normalized == 'false') return false;
    return true;
  }

  static bool _parseHasPassword(dynamic value) {
    if (value == null) return true;
    if (value is bool) return value;
    if (value is num) return value != 0;

    final normalized = value.toString().trim().toLowerCase();
    if (normalized == '0' || normalized == 'false') return false;
    return true;
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['username'] = username;
    data['email'] = email;
    data['emailVerified'] = emailVerified;
    data['hasPassword'] = hasPassword;
    data['gravatar'] = gravatar;
    data['createdAt'] = createdAt;
    return data;
  }
}
