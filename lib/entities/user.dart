class User {
  String username;
  String email;
  bool emailVerified;
  String gravatar;
  int createdAt;

  User({
    required this.username,
    required this.email,
    this.emailVerified = true,
    required this.gravatar,
    required this.createdAt,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      username: json['username'],
      email: json['email'],
      emailVerified: _parseEmailVerified(json['emailVerified']),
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

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['username'] = username;
    data['email'] = email;
    data['emailVerified'] = emailVerified;
    data['gravatar'] = gravatar;
    data['createdAt'] = createdAt;
    return data;
  }
}
