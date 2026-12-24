import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/project.dart';
import '../theme.dart';
import '../widgets/tool_button.dart';
import 'editor_controller.dart';

/// Bottom tool bar. Shows the tools of the selected item, otherwise the main tools.
class EditorToolbar extends StatelessWidget {
  const EditorToolbar({
    super.key,
    required this.controller,
    required this.onSplit,
    required this.onAddAudio,
    required this.onAddText,
    required this.onEditText,
    required this.onCaptions,
    required this.onFormat,
    required this.onVolume,
    required this.onSpeed,
    required this.onFilter,
    required this.onTransition,
  });

  final EditorController controller;
  final VoidCallback onSplit;
  final void Function(AudioKind) onAddAudio;
  final VoidCallback onAddText;
  final void Function(TextItem) onEditText;
  final VoidCallback onCaptions;
  final VoidCallback onFormat;
  final VoidCallback onVolume;
  final void Function(VideoClip) onSpeed;
  final void Function(VideoClip) onFilter;
  final void Function(VideoClip) onTransition;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = controller;
    final clip = c.selectedClip;
    final audio = c.selectedAudio;
    final text = c.selectedText;

    final split = ToolButton(label: l.split, icon: Icons.vertical_split_outlined, onTap: onSplit);
    final volume = ToolButton(label: l.volume, icon: Icons.volume_up_outlined, onTap: onVolume);
    final delete = ToolButton(label: l.delete, icon: Icons.delete_outline, onTap: c.deleteSelected);
    final index = clip == null ? -1 : c.project.clips.indexOf(clip);

    final selected = clip != null || audio != null || text != null;
    final tools = selected
        ? <Widget>[
            if (clip != null) ...[
              split,
              // Near the start, so it is on the screen without scrolling.
              delete,
              if (!clip.isImage) ...[
                ToolButton(label: l.speed, icon: Icons.speed, onTap: () => onSpeed(clip)),
                volume,
              ],
              ToolButton(label: l.filter, icon: Icons.auto_awesome_outlined, onTap: () => onFilter(clip)),
              ToolButton(label: l.transition, icon: Icons.compare_arrows, onTap: () => onTransition(clip)),
              if (index > 0)
                ToolButton(label: l.moveEarlier, icon: Icons.west, onTap: () => c.moveClip(clip.id, index - 1)),
              if (index < c.project.clips.length - 1)
                ToolButton(label: l.moveLater, icon: Icons.east, onTap: () => c.moveClip(clip.id, index + 1)),
            ],
            if (audio != null) volume,
            if (text != null) ToolButton(label: l.edit, icon: Icons.edit_outlined, onTap: () => onEditText(text)),
            if (clip == null) delete,
          ]
        : <Widget>[
            ToolButton(label: l.edit, icon: Icons.content_cut, onTap: c.selectClipUnderPlayhead),
            split,
            ToolButton(label: l.music, icon: Icons.music_note_outlined, onTap: () => onAddAudio(AudioKind.music)),
            ToolButton(label: l.voiceover, icon: Icons.mic_none, onTap: () => onAddAudio(AudioKind.voiceover)),
            ToolButton(label: l.text, icon: Icons.text_fields, onTap: onAddText),
            ToolButton(label: l.captions, icon: Icons.closed_caption_outlined, onTap: onCaptions),
            ToolButton(label: l.format, icon: Icons.aspect_ratio, onTap: onFormat),
          ];

    return Container(
      height: 76,
      decoration: const BoxDecoration(
        color: KadrColors.bg,
        border: Border(top: BorderSide(color: KadrColors.line)),
      ),
      child: Row(
        children: [
          if (selected) ...[
            IconButton(
              tooltip: l.backToTools,
              onPressed: c.clearSelection,
              icon: const Icon(Icons.chevron_left, color: KadrColors.text),
            ),
            Container(width: 1, height: 36, color: KadrColors.line),
          ],
          Expanded(
            child: ListView(
              // Every set of tools starts at its beginning.
              key: ValueKey(c.selectedId),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              children: [
                for (final t in tools) Center(child: t),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
