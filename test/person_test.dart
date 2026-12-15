import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/person.dart';

void main() {
  final json = {
    'id': 'p1',
    'user_id': 'u1',
    'name': 'Jane Doe',
    'phone': null,
    'avatar_color_index': 3,
    'created_at': '2026-01-02T03:04:05.000',
  };

  test('Person round-trips through JSON', () {
    final person = Person.fromJson(json);
    expect(person.name, 'Jane Doe');
    expect(person.avatarColorIndex, 3);
    expect(person.toJson(), json);
  });

  test('avatar color index defaults to 0', () {
    final person = Person.fromJson({...json, 'avatar_color_index': null});
    expect(person.avatarColorIndex, 0);
  });

  test('initials', () {
    Person named(String name) => Person.fromJson({...json, 'name': name});
    expect(named('Jane Doe').initials, 'JD');
    expect(named('  jane   van doe ').initials, 'JV');
    expect(named('alex').initials, 'AL');
    expect(named('a').initials, 'A');
    expect(named('').initials, '?');
    expect(named('   ').initials, '?');
  });
}
