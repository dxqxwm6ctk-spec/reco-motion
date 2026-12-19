import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../editor/editor_screen.dart';
import '../l10n/app_localizations.dart';
import '../models/project.dart';
import '../services/media_library.dart';
import '../services/project_store.dart';
import '../services/thumbnails.dart';
import '../theme.dart';
import '../widgets/tool_button.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store});

  final ProjectStore store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _importing = false;

  void _comingSoon() {
    final l = AppLocalizations.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l.comingSoon), duration: const Duration(seconds: 1)));
  }

  Future<void> _newProject() async {
    final l = AppLocalizations.of(context);
    final files = await ImagePicker().pickMultiVideo();
    if (files.isEmpty) return;
    setState(() => _importing = true);
    final names = <String>[];
    for (final f in files) {
      names.add(await MediaLibrary.importFile(f));
    }
    final project = await widget.store.createProject(names, l.project);
    if (!mounted) return;
    setState(() => _importing = false);
    _open(project);
  }

  void _open(Project project) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => EditorScreen(project: project, store: widget.store),
      ),
    );
  }

  Future<void> _confirmDelete(Project project) async {
    final l = AppLocalizations.of(context);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => SafeArea(
        child: ListTile(
          leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
          title: Text(l.delete, style: const TextStyle(color: Colors.redAccent)),
          onTap: () => Navigator.pop(context, true),
        ),
      ),
    );
    if (ok == true) await widget.store.delete(project);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);

    return Stack(
      children: [
        SafeArea(
          child: ListenableBuilder(
            listenable: widget.store,
            builder: (context, _) {
              final projects = widget.store.projects;
              return CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    sliver: SliverList.list(
                      children: [
                        _header(l),
                        const SizedBox(height: 18),
                        _newProjectCard(l),
                        const SizedBox(height: 18),
                        _quickTools(l),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Text(l.projects, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                            const SizedBox(width: 4),
                            Text('(${projects.length})', style: const TextStyle(fontSize: 13, color: KadrColors.textSecondary)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (projects.isEmpty)
                          SizedBox(
                            height: 120,
                            child: Center(
                              child: Text(l.noProjects, style: const TextStyle(color: KadrColors.textSecondary)),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    sliver: SliverGrid.builder(
                      itemCount: projects.length,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 12,
                        childAspectRatio: 0.62,
                      ),
                      itemBuilder: (context, i) => _ProjectCard(
                        project: projects[i],
                        onTap: () => _open(projects[i]),
                        onLongPress: () => _confirmDelete(projects[i]),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        if (_importing)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.55),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(color: KadrColors.surface, borderRadius: BorderRadius.circular(18)),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(color: KadrColors.accent),
                      const SizedBox(height: 12),
                      Text(l.importing),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _header(AppLocalizations l) {
    return Row(
      children: [
        const LogoMark(size: 32),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.appName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
            Text(l.tagline, style: const TextStyle(fontSize: 10, color: KadrColors.textSecondary)),
          ],
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(color: KadrColors.accent, borderRadius: BorderRadius.circular(14)),
          child: Text(l.pro, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: KadrColors.onAccent)),
        ),
        IconButton(tooltip: l.settings, onPressed: _comingSoon, icon: const Icon(Icons.settings_outlined)),
      ],
    );
  }

  Widget _newProjectCard(AppLocalizations l) {
    return Material(
      color: KadrColors.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: _newProject,
        child: SizedBox(
          height: 120,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(color: KadrColors.accent, shape: BoxShape.circle),
                child: const Icon(Icons.add, color: KadrColors.onAccent, size: 26),
              ),
              const SizedBox(height: 10),
              Text(l.newProject, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickTools(AppLocalizations l) {
    final tools = [
      (l.autoCut, Icons.content_cut),
      (l.autoCaptions, Icons.closed_caption_outlined),
      (l.textToVideo, Icons.auto_awesome_motion_outlined),
      (l.beatSync, Icons.graphic_eq),
      (l.removeBg, Icons.person_remove_alt_1_outlined),
      (l.cleanAudio, Icons.multitrack_audio),
    ];
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: tools.length,
        separatorBuilder: (_, _) => const SizedBox(width: 2),
        itemBuilder: (_, i) => ToolButton(
          label: tools[i].$1,
          icon: tools[i].$2,
          color: KadrColors.accent,
          boxed: true,
          onTap: _comingSoon,
        ),
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({required this.project, required this.onTap, required this.onLongPress});

  final Project project;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final first = project.clips.firstOrNull;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: KadrColors.surface),
                  if (first != null)
                    FutureBuilder<File?>(
                      future: Thumbnails.frame(first.fileName, first.sourceStart + 0.5, size: 240),
                      builder: (context, snap) => snap.data == null
                          ? const SizedBox.shrink()
                          : Image.file(snap.data!, fit: BoxFit.cover),
                    ),
                  PositionedDirectional(
                    start: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(5)),
                      child: Text(timecode(project.duration), style: const TextStyle(fontSize: 10, color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(project.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}
