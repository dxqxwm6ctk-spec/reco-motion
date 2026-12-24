import 'package:material_ui/material_ui.dart';
import 'package:whisper_ggml/whisper_ggml.dart' show WhisperModel;

import '../l10n/app_localizations.dart';
import '../services/captioner.dart';
import '../services/exporter.dart';
import '../theme.dart';
import 'editor_controller.dart';

/// Chooses the language and quality, then writes the captions.
class CaptionsSheet extends StatefulWidget {
  const CaptionsSheet({super.key, required this.controller});

  final EditorController controller;

  @override
  State<CaptionsSheet> createState() => _CaptionsSheetState();
}

class _CaptionsSheetState extends State<CaptionsSheet> {
  static const _models = [WhisperModel.base, WhisperModel.small];

  Captioner? _running;
  final _installed = <WhisperModel>{};
  WhisperModel _model = WhisperModel.base;
  late String _language = Localizations.localeOf(context).languageCode == 'ar' ? 'ar' : 'en';
  double? _progress;
  bool _downloading = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _look();
  }

  Future<void> _look() async {
    for (final m in _models) {
      if (await Captioner().hasModel(m)) _installed.add(m);
    }
    if (!mounted) return;
    // The better one, when it is already here.
    setState(() => _model = _installed.contains(WhisperModel.small) ? WhisperModel.small : _model);
  }

  @override
  void dispose() {
    _running?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final l = AppLocalizations.of(context);
    final captioner = Captioner();
    void progress(double v) {
      if (mounted) setState(() => _progress = v);
    }

    setState(() {
      _running = captioner;
      _progress = null;
      _message = null;
      _downloading = !_installed.contains(_model);
    });
    String? message;
    try {
      await Exporter.keepAwake(true);
      if (_downloading) {
        await captioner.download(_model, progress);
        _installed.add(_model);
        if (mounted) {
          setState(() {
            _downloading = false;
            _progress = null;
          });
        }
      }
      await widget.controller.pause();
      final items = await captioner.run(widget.controller.project, _model, _language, progress);
      if (!mounted) return;
      if (items.isNotEmpty) {
        await widget.controller.setCaptions(items);
        if (mounted) Navigator.pop(context);
        return;
      }
      message = l.captionsNoSpeech;
    } on CaptionsCancelled {
      message = null;
    } catch (e) {
      debugPrint('Captions failed: $e');
      message = _downloading ? l.captionsDownloadFailed : l.captionsFailed;
    } finally {
      await Exporter.keepAwake(false);
    }
    if (!mounted) return;
    setState(() {
      _running = null;
      _message = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final has = widget.controller.project.captions.isNotEmpty;

    if (_running != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_downloading ? l.captionsDownloading : l.captionsListening, style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 16),
          LinearProgressIndicator(value: _progress, color: KadrColors.accent),
          const SizedBox(height: 8),
          Text('${((_progress ?? 0) * 100).round()}%'),
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.autoCaptions, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(l.captionsHint, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: KadrColors.textSecondary)),
        const SizedBox(height: 14),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            const ButtonSegment(value: 'ar', label: Text('العربية')),
            const ButtonSegment(value: 'en', label: Text('English')),
            ButtonSegment(value: 'auto', label: Text(l.captionsAuto)),
          ],
          selected: {_language},
          onSelectionChanged: (v) => setState(() => _language = v.first),
        ),
        const SizedBox(height: 8),
        for (final m in _models)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(
              m == _model ? Icons.radio_button_checked : Icons.radio_button_off,
              color: m == _model ? KadrColors.accent : KadrColors.textMuted,
            ),
            selected: m == _model,
            selectedColor: KadrColors.text,
            title: Text(m == WhisperModel.base ? l.captionsFast : l.captionsAccurate, style: const TextStyle(fontSize: 14)),
            subtitle: Text(
              _installed.contains(m) ? l.captionsReady : l.captionsDownloadSize((m.sizeBytes / 1000000).round()),
              style: const TextStyle(fontSize: 12, color: KadrColors.textSecondary),
            ),
            onTap: () => setState(() => _model = m),
          ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(_message!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Colors.redAccent)),
          ),
        FilledButton(onPressed: _start, child: Text(has ? l.captionsAgain : l.captionsStart)),
        if (has)
          TextButton(
            onPressed: () {
              widget.controller.setCaptions(const []);
              Navigator.pop(context);
            },
            child: Text(l.captionsDelete, style: const TextStyle(color: Colors.redAccent)),
          ),
      ],
    );
  }
}
