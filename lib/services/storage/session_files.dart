import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import '../../models/auth/auth_model.dart';
import '../auth/session_guard.dart';

final sessionFilesProvider = Provider<SessionFiles>(
  (ref) => SessionFiles(ref.read(sessionGuardProvider)),
);

/// Private PDFs are app-owned temporary files, never a permanent shared cache.
class SessionFiles {
  final SessionGuard guard;
  SessionFiles(this.guard);
  Future<void> _queue = Future<void>.value();
  Future<T> _serial<T>(Future<T> Function() work) {
    final result = _queue.then<T>((_) => work());
    _queue = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<Directory> _root() async => Directory(
    '${(await getTemporaryDirectory()).path}/workfloow_private_exports',
  );
  Future<String> writePdf(SessionSnapshot snapshot, List<int> bytes) =>
      _serial(() async {
        guard.requireCurrent(snapshot);
        final root = await _root();
        guard.requireCurrent(snapshot);
        final folder = Directory('${root.path}/${snapshot.sessionId}');
        await folder.create(recursive: true);
        guard.requireCurrent(snapshot);
        final file = File(
          '${folder.path}/form_${DateTime.now().microsecondsSinceEpoch}.pdf',
        );
        try {
          await file.writeAsBytes(bytes, flush: true);
          guard.requireCurrent(snapshot);
          return file.path;
        } catch (_) {
          try {
            if (await file.exists()) await file.delete();
          } catch (_) {}
          throw const InvalidSession();
        }
      });
  Future<void> clear() => _serial(() async {
    if (kIsWeb) return;
    final root = await _root();
    if (await root.exists()) await root.delete(recursive: true);
    // Remove only the old app-generated PDF cache naming pattern, not arbitrary
    // user files. Exported copies in other apps cannot be recalled here.
    final temp = await getTemporaryDirectory();
    await for (final entity in temp.list(followLinks: false)) {
      if (entity is File &&
          RegExp(r'^sketch_\d+\.png$').hasMatch(entity.uri.pathSegments.last))
        await entity.delete();
    }
    final docs = await getApplicationDocumentsDirectory();
    await for (final entity in docs.list(followLinks: false)) {
      if (entity is File &&
          RegExp(
            r'^form_\d+_[a-zA-Z0-9_]*_\d+\.pdf$',
          ).hasMatch(entity.uri.pathSegments.last)) {
        await entity.delete();
      }
    }
  });
}
