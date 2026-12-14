import 'dart:typed_data';
import 'package:sillytavern_app/platform/vault.dart';

class MemoryVault implements Vault {
  String key = '';
  final rows = <String, String>{};
  final images = <String, Uint8List>{};
  bool fail = false;
  @override
  Future<Map<String, String>> load() async => Map.of(rows);
  @override
  Future<void> write(Map<String, String?> data) async {
    if (fail) throw StateError('No space');
    for (final row in data.entries) {
      if (row.value == null) {
        rows.remove(row.key);
      } else {
        rows[row.key] = row.value!;
      }
    }
  }

  @override
  Future<Uint8List?> image(String id) async => images[id];
  @override
  Future<void> storeImage(String id, Uint8List? bytes) async {
    if (bytes == null) {
      images.remove(id);
    } else {
      images[id] = bytes;
    }
  }

  @override
  Future<String> readKey() async => key;
  @override
  Future<void> setKey(String value) async {
    key = value;
  }
}
