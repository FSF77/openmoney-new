import 'package:flutter/foundation.dart';
import '../services/platform_io.dart';

enum WorkspaceKind { local, cloud }

class WorkspaceDescriptor {
  final String id;
  final WorkspaceKind kind;
  final String? path;
  final String? userId;
  final String title;
  final String? email;

  const WorkspaceDescriptor({
    required this.id,
    required this.kind,
    this.path,
    this.userId,
    required this.title,
    this.email,
  });

  static String canonicalLocalPath(String rawPath) {
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty) return '';
    if (kIsWeb) return trimmed;
    String resolved = trimmed;
    try {
      final f = File(trimmed);
      if (f.existsSync()) {
        resolved = f.resolveSymbolicLinksSync();
      } else if (f.parent.existsSync()) {
        final parentResolved = f.parent.resolveSymbolicLinksSync();
        final fileName = trimmed.split(RegExp(r'[/\\]')).last;
        resolved = '$parentResolved${Platform.pathSeparator}$fileName';
      }
    } catch (_) {
      resolved = trimmed;
    }
    if (Platform.isWindows) {
      return resolved.replaceAll('/', '\\').toLowerCase();
    }
    return resolved;
  }

  String get identityKey {
    if (kind == WorkspaceKind.cloud) {
      return 'cloud:${(userId ?? '').trim()}';
    }
    return 'local:${canonicalLocalPath(path ?? '')}';
  }

  WorkspaceDescriptor copyWith({
    String? id,
    WorkspaceKind? kind,
    String? path,
    String? userId,
    String? title,
    String? email,
  }) {
    return WorkspaceDescriptor(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      path: path ?? this.path,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      email: email ?? this.email,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        if (path != null && path!.isNotEmpty) 'path': path,
        if (userId != null && userId!.isNotEmpty) 'userId': userId,
        'title': title,
        if (email != null && email!.isNotEmpty) 'email': email,
      };

  factory WorkspaceDescriptor.fromJson(Map<String, dynamic> json) {
    final rawKind = (json['kind'] ?? 'local').toString();
    final kind =
        rawKind == 'cloud' ? WorkspaceKind.cloud : WorkspaceKind.local;
    return WorkspaceDescriptor(
      id: (json['id'] ?? '').toString(),
      kind: kind,
      path: json['path']?.toString(),
      userId: json['userId']?.toString(),
      title: (json['title'] ?? '').toString(),
      email: json['email']?.toString(),
    );
  }
}
