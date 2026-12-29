import 'dart:convert';
import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/project.dart';
import 'media_library.dart';

/// Keeps the list of projects and saves it to `projects.json` in app documents.
class ProjectStore extends ChangeNotifier {
  final List<Project> _projects = [];
  late File _file;

  List<Project> get projects => List.unmodifiable(_projects);

  Future<void> load() async {
    final docs = await getApplicationDocumentsDirectory();
    _file = File('${docs.path}/projects.json');
    if (!await _file.exists()) return;
    try {
      final raw = jsonDecode(await _file.readAsString());
      if (raw is List) {
        _projects
          ..clear()
          ..addAll(raw.whereType<Map<String, dynamic>>().map(Project.fromJson));
        _sort();
      }
    } catch (e) {
      debugPrint('Could not read projects: $e');
    }
    notifyListeners();
  }

  Future<void> save(Project project) async {
    project.updatedAt = DateTime.now();
    final index = _projects.indexWhere((p) => p.id == project.id);
    if (index >= 0) {
      _projects[index] = project.copy();
    } else {
      _projects.insert(0, project.copy());
    }
    _sort();
    notifyListeners();
    await _persist();
  }

  Future<void> delete(Project project) async {
    _projects.removeWhere((p) => p.id == project.id);
    notifyListeners();
    for (final c in [...project.clips, for (final l in project.layers) l.clip]) {
      await MediaLibrary.delete(c.fileName);
    }
    for (final a in project.audio) {
      await MediaLibrary.delete(a.fileName);
    }
    await _persist();
  }

  Future<void> rename(Project project, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    for (final p in _projects) {
      if (p.id == project.id) p.name = trimmed;
    }
    notifyListeners();
    await _persist();
  }

  /// Copies a project and its media, so deleting one leaves the other whole.
  Future<void> duplicate(Project project, String name) async {
    final json = project.duplicate(name).toJson();
    final copies = <String, String>{};
    for (final item in [...json['clips'], for (final l in json['layers']) l['clip'], ...json['audio']]) {
      final old = item['fileName'] as String;
      item['fileName'] = copies[old] ??= await MediaLibrary.copy(old);
    }
    await save(Project.fromJson(json));
  }

  /// Builds a new project from picked videos and photos and saves it.
  Future<Project> createProject(List<XFile> files, String baseName) async {
    final clips = await MediaLibrary.importClips(files);
    final project = Project(name: '$baseName ${_projects.length + 1}', clips: clips);
    await save(project);
    return project;
  }

  void _sort() => _projects.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  Future<void> _writing = Future.value();

  /// One write at a time, and the old file is only replaced by a complete new one,
  /// so a crash in the middle cannot lose the projects.
  Future<void> _persist() => _writing = _writing.then((_) async {
        final data = jsonEncode(_projects.map((p) => p.toJson()).toList());
        final fresh = File('${_file.path}.new');
        await fresh.writeAsString(data, flush: true);
        await fresh.rename(_file.path);
      }).catchError((Object e) => debugPrint('Could not save projects: $e'));
}
