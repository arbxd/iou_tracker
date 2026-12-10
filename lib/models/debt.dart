enum DebtType { lent, borrowed }
enum DebtStatus { pending, partiallyPaid, paid }

class Debt {
  final String id;
  final String userId;
  final String personId;
  final double amount;
  final double amountPaid;
  final String? description;
  final DebtType type; // lent = they owe you, borrowed = you owe them
  final DebtStatus status;
  final DateTime createdAt;
  final DateTime? dueDate;
  final String? splitGroupId; // non-null if from a split

  Debt({
    required this.id,
    required this.userId,
    required this.personId,
    required this.amount,
    this.amountPaid = 0,
    this.description,
    required this.type,
    this.status = DebtStatus.pending,
    required this.createdAt,
    this.dueDate,
    this.splitGroupId,
  });

  double get remaining => amount - amountPaid;
  bool get isFullyPaid => remaining <= 0;
  bool get isOverdue =>
      dueDate != null &&
      DateTime.now().isAfter(dueDate!) &&
      status != DebtStatus.paid;

  factory Debt.fromJson(Map<String, dynamic> json) {
    return Debt(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      personId: json['person_id'] as String,
      amount: (json['amount'] as num).toDouble(),
      amountPaid: (json['amount_paid'] as num?)?.toDouble() ?? 0,
      description: json['description'] as String?,
      type: json['type'] == 'lent' ? DebtType.lent : DebtType.borrowed,
      status: _parseStatus(json['status'] as String? ?? 'pending'),
      createdAt: DateTime.parse(json['created_at'] as String),
      dueDate: json['due_date'] != null
          ? DateTime.parse(json['due_date'] as String)
          : null,
      splitGroupId: json['split_group_id'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'person_id': personId,
      'amount': amount,
      'amount_paid': amountPaid,
      'description': description,
      'type': type == DebtType.lent ? 'lent' : 'borrowed',
      'status': _statusToString(status),
      'created_at': createdAt.toIso8601String(),
      'due_date': dueDate?.toIso8601String(),
      'split_group_id': splitGroupId,
    };
  }

  Debt copyWith({
    double? amountPaid,
    DebtStatus? status,
    String? description,
    DateTime? dueDate,
  }) {
    return Debt(
      id: id,
      userId: userId,
      personId: personId,
      amount: amount,
      amountPaid: amountPaid ?? this.amountPaid,
      description: description ?? this.description,
      type: type,
      status: status ?? this.status,
      createdAt: createdAt,
      dueDate: dueDate ?? this.dueDate,
      splitGroupId: splitGroupId,
    );
  }

  static DebtStatus _parseStatus(String s) {
    switch (s) {
      case 'partially_paid':
        return DebtStatus.partiallyPaid;
      case 'paid':
        return DebtStatus.paid;
      default:
        return DebtStatus.pending;
    }
  }

  static String _statusToString(DebtStatus s) {
    switch (s) {
      case DebtStatus.partiallyPaid:
        return 'partially_paid';
      case DebtStatus.paid:
        return 'paid';
      case DebtStatus.pending:
        return 'pending';
    }
  }
}
