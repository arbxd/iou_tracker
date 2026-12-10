class Person {
  final String id;
  final String userId; // Supabase auth user
  final String name;
  final String? phone;
  final int avatarColorIndex;
  final DateTime createdAt;

  Person({
    required this.id,
    required this.userId,
    required this.name,
    this.phone,
    required this.avatarColorIndex,
    required this.createdAt,
  });

  /// Net balance: positive = they owe you, negative = you owe them
  double get netBalance => _netBalance;
  double _netBalance = 0;

  void setNetBalance(double value) => _netBalance = value;

  factory Person.fromJson(Map<String, dynamic> json) {
    return Person(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      name: json['name'] as String,
      phone: json['phone'] as String?,
      avatarColorIndex: json['avatar_color_index'] as int? ?? 0,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'name': name,
      'phone': phone,
      'avatar_color_index': avatarColorIndex,
      'created_at': createdAt.toIso8601String(),
    };
  }

  Person copyWith({
    String? name,
    String? phone,
    int? avatarColorIndex,
  }) {
    return Person(
      id: id,
      userId: userId,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      avatarColorIndex: avatarColorIndex ?? this.avatarColorIndex,
      createdAt: createdAt,
    );
  }

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase();
  }

  /// Two Person objects are the same person if they share an id, even when
  /// loaded separately (e.g. preselected in a dropdown vs. fetched list).
  @override
  bool operator ==(Object other) => other is Person && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
