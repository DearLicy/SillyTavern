import 'dart:typed_data';

abstract interface class Vault {
  Future<Map<String, String>> load();
  Future<void> write(Map<String, String?> rows);
  Future<Uint8List?> image(String id);
  Future<void> storeImage(String id, Uint8List? bytes);
  Future<String> readKey();
  Future<void> setKey(String value);
}
