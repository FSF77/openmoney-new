import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/services/platform_io.dart';
import 'package:openmoney/workspace/workspace_descriptor.dart';

void main() {
  group('WorkspaceDescriptor identity & serialization', () {
    test('canonicalLocalPath resolves symlinks to the same identityKey', () {
      final tempDir = Directory.systemTemp.createTempSync('om_ws_id_');
      try {
        final realFile = File('${tempDir.path}/real_db.json')
          ..writeAsStringSync('{"v":7,"accounts":[],"txs":[]}');
        final linkPath = '${tempDir.path}/link_db.json';
        Link(linkPath).createSync(realFile.path);

        final d1 = WorkspaceDescriptor(
          id: 't1',
          kind: WorkspaceKind.local,
          path: realFile.path,
          title: 'real_db.json',
        );
        final d2 = WorkspaceDescriptor(
          id: 't2',
          kind: WorkspaceKind.local,
          path: linkPath,
          title: 'link_db.json',
        );

        expect(d1.identityKey, equals(d2.identityKey));
        expect(d1.identityKey.startsWith('local:'), isTrue);
      } finally {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    test('cloud identityKey uses userId and toJson/fromJson preserves fields', () {
      const desc = WorkspaceDescriptor(
        id: 'ws_1',
        kind: WorkspaceKind.cloud,
        userId: 'user_abc',
        title: 'Conta Pessoal',
        email: 'pessoal@example.com',
      );
      expect(desc.identityKey, 'cloud:user_abc');

      final roundTrip = WorkspaceDescriptor.fromJson(desc.toJson());
      expect(roundTrip.id, 'ws_1');
      expect(roundTrip.kind, WorkspaceKind.cloud);
      expect(roundTrip.userId, 'user_abc');
      expect(roundTrip.title, 'Conta Pessoal');
      expect(roundTrip.email, 'pessoal@example.com');
      expect(roundTrip.identityKey, desc.identityKey);
    });
  });
}
