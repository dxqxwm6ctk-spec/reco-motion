import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/project.dart';
import '../theme.dart';
import '../widgets/tool_button.dart';
import 'editor_controller.dart';

/// Bottom tool bar. Shows clip tools while a clip is selected, otherwise the main tools.
class EditorToolbar extends StatelessWidget {
  const EditorToolbar({
    super.key,
    required this.controller,
    required this.onSplit,
    required this.onAddAudio,
    required this.onAddText,
  });

  final EditorController controller;
  final VoidCallback onSplit;
  final void Function(AudioKind) onAddAudio;
  final VoidCallback onAddText;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final clipSelected = controller.selectedClip != null;

    final tools = clipSelected
        ? <Widget>[
            IconButton(
              tooltip: l.backToTools,
              onPressed: controller.clearSelection,
              icon: const Icon(Icons.chevron_left, color: KadrColors.text),
            ),
            Container(width: 1, height: 36, color: KadrColors.line),
            ToolButton(label: l.split, icon: Icons.vertical_split_outlined, onTap: onSplit),
            ToolButton(label: l.delete, icon: Icons.delete_outline, onTap: controller.deleteSelectedClip),
          ]
        : <Widget>[
            ToolButton(label: l.edit, icon: Icons.content_cut, onTap: controller.selectClipUnderPlayhead),
            ToolButton(label: l.split, icon: Icons.vertical_split_outlined, onTap: onSplit),
            ToolButton(label: l.music, icon: Icons.music_note_outlined, onTap: () => onAddAudio(AudioKind.music)),
            ToolButton(label: l.voiceover, icon: Icons.mic_none, onTap: () => onAddAudio(AudioKind.voiceover)),
            ToolButton(label: l.text, icon: Icons.text_fields, onTap: onAddText),
          ];

    return Container(
      height: 76,
      decoration: const BoxDecoration(
        color: KadrColors.bg,
        border: Border(top: BorderSide(color: KadrColors.line)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        children: [
          for (final t in tools) Center(child: t),
        ],
      ),
    );
  }
}
