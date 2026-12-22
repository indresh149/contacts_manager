import 'package:contacts_manager/features/contacts/data/models/contact_dto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses a dummyjson user', () {
    final dto = ContactDto.fromJson({
      'id': 1,
      'firstName': 'Emily',
      'lastName': 'Johnson',
      'email': 'emily.johnson@x.dummyjson.com',
      'phone': '+81 965-431-3024',
      'image': 'https://dummyjson.com/icon/emilys/128',
      'birthDate': '1996-5-30',
      'address': {'address': '626 Main Street', 'city': 'Phoenix', 'country': 'United States'},
      'company': {'name': 'Dooley, Kozey and Cronin', 'title': 'Sales Manager'},
    });

    final c = dto.toEntity();
    expect(c.id, 'r_1');
    expect(c.remoteId, 1);
    expect(c.fullName, 'Emily Johnson');
    expect(c.city, 'Phoenix');
    expect(c.jobTitle, 'Sales Manager');
    expect(c.imageUrl, 'https://dummyjson.com/icon/emilys/128');
  });

  test('tolerates missing and wrongly typed fields', () {
    final dto = ContactDto.fromJson({'id': '4', 'firstName': null, 'image': '', 'company': 'oops'});
    final c = dto.toEntity();
    expect(c.remoteId, 4);
    expect(c.firstName, '');
    expect(c.imageUrl, isNull);
    expect(c.company, '');
    expect(c.initials, '?');
  });

  test('page parser skips users without id', () {
    final page = RemoteUsersPage.fromJson({
      'users': [
        {'id': 1, 'firstName': 'A'},
        {'firstName': 'no id'},
      ],
      'total': 208,
    });
    expect(page.users, hasLength(1));
    expect(page.total, 208);
  });

  test('toJson sends only editable fields', () {
    const dto = ContactDto(
      firstName: 'A',
      lastName: 'B',
      email: 'a@b.co',
      phone: '123',
      company: 'C',
      jobTitle: 'T',
      city: 'X',
    );
    expect(dto.toJson(), {
      'firstName': 'A',
      'lastName': 'B',
      'email': 'a@b.co',
      'phone': '123',
      'company': {'name': 'C', 'title': 'T'},
      'address': {'city': 'X'},
    });
  });
}
