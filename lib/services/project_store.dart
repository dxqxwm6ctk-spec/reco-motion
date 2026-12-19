import 'dart:convert';
import 'dart:io';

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
    for (final c in project.clips) {
      await MediaLibrary.delete(c.fileName);
    }
    for (final a in project.audio) {
      await MediaLibrary.delete(a.fileName);
    }
    await _persist();
  }

  /// Builds a new project from imported video files and saves it.
  Future<Project> createProject(List<String> fileNames, String baseName) async {
    final clips = <VideoClip>[];
    for (final name in fileNames) {
      final seconds = await MediaLibrary.videoDuration(name);
      if (seconds > 0) {
        clips.add(VideoClip(fileName: name, sourceStart: 0, sourceEnd: seconds));
      }
    }
    final project = Project(name: '$baseName ${_projects.length + 1}', clips: clips);
    await save(project);
    return project;
  }

  void _sort() => _projects.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  Future<void> _persist() async {
    final data = jsonEncode(_projects.map((p) => p.toJson()).toList());
    await _file.writeAsString(data, flush: true);
  }
}
