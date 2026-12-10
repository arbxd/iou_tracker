import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/person.dart';
import '../models/debt.dart';
import '../models/expense_split.dart';
import '../models/payment.dart';
import 'who_owes_me_import.dart';

class SupabaseService {
  static SupabaseClient get _client => Supabase.instance.client;
  static const _uuid = Uuid();

  // ── Auth ──────────────────────────────────────────────────
  static User? get currentUser => _client.auth.currentUser;
  static String? get userId => currentUser?.id;

  static Stream<AuthState> get authStateChanges =>
      _client.auth.onAuthStateChange;

  static Future<AuthResponse> signUp(String email, String password) {
    return _client.auth.signUp(email: email, password: password);
  }

  static Future<AuthResponse> signIn(String email, String password) {
    return _client.auth.signInWithPassword(email: email, password: password);
  }

  static Future<void> signOut() => _client.auth.signOut();

  static Future<void> resetPassword(String email) {
    return _client.auth.resetPasswordForEmail(email);
  }

  // ── People ────────────────────────────────────────────────
  static Future<List<Person>> getPeople() async {
    final data = await _client
        .from('people')
        .select()
        .eq('user_id', userId!)
        .order('name');
    return data.map((json) => Person.fromJson(json)).toList();
  }

  static Future<Person> addPerson({
    required String name,
    String? phone,
    int avatarColorIndex = 0,
  }) async {
    final person = {
      'id': _uuid.v4(),
      'user_id': userId!,
      'name': name,
      'phone': phone,
      'avatar_color_index': avatarColorIndex,
      'created_at': DateTime.now().toIso8601String(),
    };
    final data = await _client.from('people').insert(person).select().single();
    return Person.fromJson(data);
  }

  static Future<void> updatePerson(Person person) async {
    await _client.from('people').update(person.toJson()).eq('id', person.id);
  }

  static Future<void> deletePerson(String personId) async {
    await _client.from('people').delete().eq('id', personId);
  }

  // ── Debts ─────────────────────────────────────────────────
  static Future<List<Debt>> getDebts({String? personId}) async {
    var query = _client.from('debts').select().eq('user_id', userId!);

    if (personId != null) {
      query = query.eq('person_id', personId);
    }

    final data = await query.order('created_at', ascending: false);
    return data.map((json) => Debt.fromJson(json)).toList();
  }

  static Future<List<Debt>> getActiveDebts() async {
    final data = await _client
        .from('debts')
        .select()
        .eq('user_id', userId!)
        .neq('status', 'paid')
        .order('created_at', ascending: false);
    return data.map((json) => Debt.fromJson(json)).toList();
  }

  static Future<Debt> addDebt({
    required String personId,
    required double amount,
    required DebtType type,
    String? description,
    DateTime? dueDate,
    String? splitGroupId,
    DateTime? createdAt,
  }) async {
    final debt = {
      'id': _uuid.v4(),
      'user_id': userId!,
      'person_id': personId,
      'amount': amount,
      'amount_paid': 0,
      'description': description,
      'type': type == DebtType.lent ? 'lent' : 'borrowed',
      'status': 'pending',
      'created_at': (createdAt ?? DateTime.now()).toIso8601String(),
      'due_date': dueDate?.toIso8601String(),
      'split_group_id': splitGroupId,
    };
    final data = await _client.from('debts').insert(debt).select().single();
    return Debt.fromJson(data);
  }

  static Future<void> updateDebt(Debt debt) async {
    await _client.from('debts').update(debt.toJson()).eq('id', debt.id);
  }

  static Future<void> markDebtPaid(String debtId) async {
    final debt = await _client.from('debts').select().eq('id', debtId).single();
    await _client.from('debts').update({
      'amount_paid': debt['amount'],
      'status': 'paid',
    }).eq('id', debtId);
  }

  static Future<void> deleteDebt(String debtId) async {
    await _client.from('debts').delete().eq('id', debtId);
  }

  // ── Payments ──────────────────────────────────────────────
  static Future<List<Payment>> getPayments(String debtId) async {
    final data = await _client
        .from('payments')
        .select()
        .eq('debt_id', debtId)
        .order('created_at', ascending: false);
    return data.map((json) => Payment.fromJson(json)).toList();
  }

  static Future<Payment> addPayment({
    required String debtId,
    required double amount,
    String? note,
  }) async {
    final payment = {
      'id': _uuid.v4(),
      'debt_id': debtId,
      'amount': amount,
      'note': note,
      'created_at': DateTime.now().toIso8601String(),
    };
    final data =
        await _client.from('payments').insert(payment).select().single();

    // Update the parent debt
    final debt = await _client.from('debts').select().eq('id', debtId).single();
    final newPaid = (debt['amount_paid'] as num).toDouble() + amount;
    final totalAmount = (debt['amount'] as num).toDouble();
    final newStatus = newPaid >= totalAmount ? 'paid' : 'partially_paid';

    await _client.from('debts').update({
      'amount_paid': newPaid,
      'status': newStatus,
    }).eq('id', debtId);

    return Payment.fromJson(data);
  }

  // ── Dashboard aggregates ──────────────────────────────────
  static Future<Map<String, double>> getDashboardStats() async {
    final debts = await getActiveDebts();
    double totalOwedToYou = 0;
    double totalYouOwe = 0;

    for (final debt in debts) {
      final remaining = debt.remaining;
      if (debt.type == DebtType.lent) {
        totalOwedToYou += remaining;
      } else {
        totalYouOwe += remaining;
      }
    }

    return {
      'owed_to_you': totalOwedToYou,
      'you_owe': totalYouOwe,
      'net': totalOwedToYou - totalYouOwe,
    };
  }

  /// Returns people with their net balances calculated
  static Future<List<Person>> getPeopleWithBalances() async {
    final people = await getPeople();
    final debts = await getActiveDebts();

    // Group debts by person
    final balanceMap = <String, double>{};
    for (final debt in debts) {
      final remaining = debt.remaining;
      final sign = debt.type == DebtType.lent ? 1 : -1;
      balanceMap[debt.personId] =
          (balanceMap[debt.personId] ?? 0) + (remaining * sign);
    }

    for (final person in people) {
      person.setNetBalance(balanceMap[person.id] ?? 0);
    }

    // Sort: people with balances first, then alphabetical
    people.sort((a, b) {
      if (a.netBalance != 0 && b.netBalance == 0) return -1;
      if (a.netBalance == 0 && b.netBalance != 0) return 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return people;
  }

  // ── Split expense ─────────────────────────────────────────
  static Future<void> createSplitExpense({
    required String description,
    required ExpenseSplit split,
  }) async {
    split.validate();
    final groupId = _uuid.v4();
    final ownerId = userId!;
    // Same timestamp convention as addDebt, so split and normal debts show
    // consistent times (the DB default now() would be stored as true UTC).
    final createdAt = DateTime.now().toIso8601String();
    await _client.from('debts').insert([
      for (final share in split.sharesInPaise.entries)
        {
          'user_id': ownerId,
          'person_id': share.key,
          'amount': share.value / 100,
          'description': 'Split: $description',
          'type': 'lent',
          'split_group_id': groupId,
          'created_at': createdAt,
        },
    ]);
  }

  // ── Import ────────────────────────────────────────────────
  /// Saves an imported backup. People are matched by name (case-insensitive)
  /// and created if missing. A debt is skipped if the same person already has
  /// a debt of the same type, amount and time, so importing the same file
  /// twice adds nothing the second time.
  static Future<ImportResult> importPlan(ImportPlan plan) async {
    final ownerId = userId!;

    final existingPeople = {
      for (final p in await getPeople()) p.name.trim().toLowerCase(): p.id,
    };
    final newPeople = <Map<String, dynamic>>[];
    final personIds = <ImportPerson, String>{};
    for (final (i, person) in plan.people.indexed) {
      final key = person.name.toLowerCase();
      var id = existingPeople[key];
      if (id == null) {
        id = _uuid.v4();
        existingPeople[key] = id;
        newPeople.add({
          'id': id,
          'user_id': ownerId,
          'name': person.name,
          'avatar_color_index': i,
          'created_at': _localIso(person.debts.isEmpty
              ? DateTime.now()
              : person.debts.first.createdAt),
        });
      }
      personIds[person] = id;
    }
    if (newPeople.isNotEmpty) await _client.from('people').insert(newPeople);

    final existingDebts = await _client
        .from('debts')
        .select('person_id, type, amount, created_at')
        .eq('user_id', ownerId);
    final seen = {
      for (final d in existingDebts)
        _debtKey(
          d['person_id'] as String,
          d['type'] as String,
          ((d['amount'] as num) * 100).round(),
          DateTime.parse(d['created_at'] as String).millisecondsSinceEpoch,
        ),
    };

    final debtRows = <Map<String, dynamic>>[];
    final paymentRows = <Map<String, dynamic>>[];
    var skipped = 0;
    for (final person in plan.people) {
      final personId = personIds[person]!;
      for (final debt in person.debts) {
        final type = debt.lent ? 'lent' : 'borrowed';
        final key = _debtKey(personId, type, debt.amountPaise,
            _asStoredUtc(debt.createdAt).millisecondsSinceEpoch);
        if (!seen.add(key)) {
          skipped++;
          continue;
        }
        final debtId = _uuid.v4();
        debtRows.add({
          'id': debtId,
          'user_id': ownerId,
          'person_id': personId,
          'amount': debt.amountPaise / 100,
          'amount_paid': debt.paidPaise / 100,
          'description': debt.description,
          'type': type,
          'status': debt.status,
          'created_at': _localIso(debt.createdAt),
        });
        for (final payment in debt.payments) {
          paymentRows.add({
            'debt_id': debtId,
            'amount': payment.amountPaise / 100,
            'note': payment.note,
            'created_at': _localIso(payment.createdAt),
          });
        }
      }
    }

    const chunk = 200;
    for (var i = 0; i < debtRows.length; i += chunk) {
      await _client.from('debts').insert(debtRows.sublist(
          i, i + chunk > debtRows.length ? debtRows.length : i + chunk));
    }
    for (var i = 0; i < paymentRows.length; i += chunk) {
      await _client.from('payments').insert(paymentRows.sublist(
          i, i + chunk > paymentRows.length ? paymentRows.length : i + chunk));
    }

    return ImportResult(
      peopleCreated: newPeople.length,
      debtsAdded: debtRows.length,
      debtsSkipped: skipped,
    );
  }

  static String _debtKey(String personId, String type, int paise, int ms) =>
      '$personId|$type|$paise|$ms';

  // The app stores local wall-clock time without an offset (see addDebt), so
  // Postgres reads it as UTC. These keep imported rows on the same convention.
  static String _localIso(DateTime t) => t.toLocal().toIso8601String();
  static DateTime _asStoredUtc(DateTime t) {
    final l = t.toLocal();
    return DateTime.utc(l.year, l.month, l.day, l.hour, l.minute, l.second,
        l.millisecond, l.microsecond);
  }

  // ── Realtime streams ──────────────────────────────────────
  static Stream<List<Map<String, dynamic>>> watchDebts() {
    return _client
        .from('debts')
        .stream(primaryKey: ['id']).eq('user_id', userId!);
  }

  static Stream<List<Map<String, dynamic>>> watchPeople() {
    return _client
        .from('people')
        .stream(primaryKey: ['id']).eq('user_id', userId!);
  }
}
