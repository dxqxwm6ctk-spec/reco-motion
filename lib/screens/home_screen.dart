import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../editor/editor_screen.dart';
import '../l10n/app_localizations.dart';
import '../models/project.dart';
import '../services/project_store.dart';
import '../services/theme_setting.dart';
import '../services/thumbnails.dart';
import '../theme.dart';
import '../widgets/tool_button.dart';

/// The same page is given to Google Play and the App Store.
final privacyPolicyUrl = Uri.parse('https://dxqxwm6ctk-spec.github.io/reco-motion/privacy.html');

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store, required this.theme});

  final ProjectStore store;
  final ThemeSetting theme;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _importing = false;

  Future<void> _newProject() async {
    final l = AppLocalizations.of(context);
    final files = await ImagePicker().pickMultipleMedia(requestFullMetadata: false);
    if (files.isEmpty) return;
    setState(() => _importing = true);
    try {
      final project = await widget.store.createProject(files, l.project);
      if (mounted) _open(project);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  void _open(Project project) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => EditorScreen(project: project, store: widget.store),
      ),
    );
  }

  Future<void> _showMenu(Project project) async {
    final l = AppLocalizations.of(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(l.rename),
              onTap: () => Navigator.pop(context, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.copy_outlined),
              title: Text(l.duplicate),
              onTap: () => Navigator.pop(context, 'duplicate'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: KadrColors.danger),
              title: Text(l.delete, style: TextStyle(color: KadrColors.danger)),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    switch (action) {
      case 'rename':
        await _rename(project);
      case 'duplicate':
        await widget.store.duplicate(project, l.copyOf(project.name));
      case 'delete':
        await widget.store.delete(project);
    }
  }

  Future<void> _rename(Project project) async {
    if (!mounted) return;
    final name = await showDialog<String>(context: context, builder: (_) => _RenameDialog(name: project.name));
    if (name != null) await widget.store.rename(project, name);
  }

  Future<void> _chooseTheme() async {
    final l = AppLocalizations.of(context);
    final mode = await showModalBottomSheet<ThemeMode>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 16),
            Text(l.appearance, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            for (final (mode, icon, name) in [
              (ThemeMode.dark, Icons.dark_mode_outlined, l.themeDark),
              (ThemeMode.light, Icons.light_mode_outlined, l.themeLight),
              (ThemeMode.system, Icons.smartphone, l.themeSystem),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(name),
                selected: mode == widget.theme.value,
                trailing: mode == widget.theme.value ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, mode),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (mode != null) await widget.theme.choose(mode);
  }

  Future<void> _openPrivacyPolicy() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(privacyPolicyUrl, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Privacy policy failed to open: $e');
    }
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(l.linkFailed)));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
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
                          Row(
                            children: [
                              Text(l.projects, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                              const SizedBox(width: 4),
                              Text('(${projects.length})', style: TextStyle(fontSize: 13, color: KadrColors.textSecondary)),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (projects.isEmpty)
                            SizedBox(
                              height: 120,
                              child: Center(
                                child: Text(l.noProjects, style: TextStyle(color: KadrColors.textSecondary)),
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
                          onMenu: () => _showMenu(projects[i]),
                        ),
                      ),
                    ),
                    // At the bottom of the screen, or below the projects when they fill it.
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Wrap(
                          children: [
                            TextButton(
                              onPressed: _openPrivacyPolicy,
                              child: Text(l.privacyPolicy, style: TextStyle(fontSize: 12, color: KadrColors.textSecondary)),
                            ),
                            TextButton(
                              onPressed: () => showLicensePage(context: context, applicationName: l.appName),
                              child: Text(
                                MaterialLocalizations.of(context).licensesPageTitle,
                                style: TextStyle(fontSize: 12, color: KadrColors.textSecondary),
                              ),
                            ),
                          ],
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
                        CircularProgressIndicator(color: KadrColors.accent),
                        const SizedBox(height: 12),
                        Text(l.importing),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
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
            // The slogan is English in both languages, so its full stop must stay at the end.
            Text(l.tagline,
                textDirection: TextDirection.ltr,
                style: TextStyle(fontSize: 10, color: KadrColors.textSecondary)),
          ],
        ),
        const Spacer(),
        IconButton(
          onPressed: _chooseTheme,
          tooltip: l.appearance,
          icon: Icon(Icons.brightness_6_outlined, color: KadrColors.text),
        ),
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
                decoration: BoxDecoration(color: KadrColors.accent, shape: BoxShape.circle),
                child: Icon(Icons.add, color: KadrColors.onAccent, size: 26),
              ),
              const SizedBox(height: 10),
              Text(l.newProject, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({required this.project, required this.onTap, required this.onMenu});

  final Project project;
  final VoidCallback onTap;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final first = project.clips.firstOrNull;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onMenu,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: KadrColors.surface),
                  if (first != null)
                    FutureBuilder<File?>(
                      future: Thumbnails.frame(first.fileName, first.sourceStart + 0.5, size: 240),
                      builder: (context, snap) => snap.data == null ? const SizedBox.shrink() : Image.file(snap.data!, fit: BoxFit.cover, cacheWidth: 360),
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
          Row(
            children: [
              Expanded(
                child: Text(project.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
              ),
              InkResponse(
                onTap: onMenu,
                radius: 20,
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Icon(
                    Icons.more_horiz,
                    size: 18,
                    color: KadrColors.textSecondary,
                    semanticLabel: MaterialLocalizations.of(context).showMenuTooltip,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.name});

  final String name;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.name)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.name.length);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      backgroundColor: KadrColors.surface,
      title: Text(l.rename, style: const TextStyle(fontSize: 17)),
      content: TextField(controller: _name, autofocus: true, onSubmitted: (v) => Navigator.pop(context, v)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        TextButton(onPressed: () => Navigator.pop(context, _name.text), child: Text(l.done)),
      ],
    );
  }
}
