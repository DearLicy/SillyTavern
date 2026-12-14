import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite/sqflite.dart';
import 'vault.dart';

class LocalVault implements Vault {
  static const secure = FlutterSecureStorage();
  static const keyName = 'sillytavern.mobile.v3.connection';
  late final Future<Database> db = openDatabase(
    'tavern3.db',
    version: 1,
    onCreate: (database, version) async {
      await database.execute(
        'CREATE TABLE records(id TEXT PRIMARY KEY,payload TEXT NOT NULL)',
      );
      await database.execute(
        'CREATE TABLE portraits(id TEXT PRIMARY KEY,payload BLOB NOT NULL)',
      );
    },
  );
  @override
  Future<Map<String, String>> load() async => {
    for (final row in await (await db).query('records'))
      row['id'] as String: row['payload'] as String,
  };
  @override
  Future<void> write(Map<String, String?> rows) async {
    final batch = (await db).batch();
    for (final e in rows.entries) {
      if (e.value == null) {
        batch.delete('records', where: 'id=?', whereArgs: [e.key]);
      } else {
        batch.insert('records', {
          'id': e.key,
          'payload': e.value,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<Uint8List?> image(String id) async =>
      (await (await db).query(
            'portraits',
            where: 'id=?',
            whereArgs: [id],
          )).firstOrNull?['payload']
          as Uint8List?;
  @override
  Future<void> storeImage(String id, Uint8List? bytes) async {
    if (bytes == null) {
      await (await db).delete('portraits', where: 'id=?', whereArgs: [id]);
    } else {
      await (await db).insert('portraits', {
        'id': id,
        'payload': bytes,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  @override
  Future<String> readKey() async => await secure.read(key: keyName) ?? '';
  @override
  Future<void> setKey(String value) => value.isEmpty
      ? secure.delete(key: keyName)
      : secure.write(key: keyName, value: value);
}
