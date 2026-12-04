import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/models/openmoney_models.dart';

void main() {
  test('base de demonstração da apresentação carrega e mantém round-trip', () {
    final j = jsonDecode(File('docs/apresentacao/openmoney-demo.json').readAsStringSync());
    final db = Database.fromJson(Map<String, dynamic>.from(j));
    expect(db.accounts.length, 8);
    expect(db.txs.length, greaterThan(250));
    expect(db.investAssets.length, 9);
    expect(db.investOps.length, greaterThan(20));
    expect(db.recs.length, 10);
    // round-trip estável
    expect(Database.fromJson(db.toJson()).txs.length, db.txs.length);
  });
}
