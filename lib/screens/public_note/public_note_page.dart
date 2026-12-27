import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../dependency_injection.dart';
import '../../entities/public_note.dart';
import '../../exceptions/public_note_not_found_exception.dart';
import '../../services/legal_link_launcher.dart';
import '../../services/notes_services.dart';
import '../../services/seq_logger.dart';
import '../components/markdown_body_here.dart';
import '../../l10n/localizations.dart';
import '../../widgets/state_message.dart';

enum _PublicNoteLoadState { loading, loaded, notFound, error }

class PublicNotePage extends StatefulWidget {
  final int? noteId;
  final NotesService? notesService;
  final bool isWeb;
  final LegalLinkLauncher? linkLauncher;

  const PublicNotePage({
    super.key,
    required this.noteId,
    this.notesService,
    this.isWeb = kIsWeb,
    this.linkLauncher,
  });

  @override
  State<PublicNotePage> createState() => _PublicNotePageState();
}

class _PublicNotePageState extends State<PublicNotePage> {
  late final NotesService _notesService;
  late _PublicNoteLoadState _loadState;
  PublicNote? _note;

  @override
  void initState() {
    super.initState();
    _notesService = widget.notesService ?? locator<NotesService>();
    _loadState = widget.noteId == null
        ? _PublicNoteLoadState.notFound
        : _PublicNoteLoadState.loading;

    if (widget.noteId != null) {
      unawaited(_loadNote());
    }
  }

  Future<void> _loadNote() async {
    final noteId = widget.noteId;
    if (noteId == null) return;

    setState(() {
      _loadState = _PublicNoteLoadState.loading;
      _note = null;
    });

    try {
      final note = await _notesService.getPublic(noteId);
      if (!mounted) return;
      setState(() {
        _note = note;
        _loadState = _PublicNoteLoadState.loaded;
      });
    } on PublicNoteNotFoundException {
      if (!mounted) return;
      setState(() {
        _note = null;
        _loadState = _PublicNoteLoadState.notFound;
      });
    } catch (error) {
      SeqLogger.severe('PublicNotePage failed to load note $noteId: $error');
      if (!mounted) return;
      setState(() {
        _note = null;
        _loadState = _PublicNoteLoadState.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (_loadState) {
      case _PublicNoteLoadState.loading:
        return _buildScaffold(
          body: const Center(child: CircularProgressIndicator()),
        );
      case _PublicNoteLoadState.loaded:
        return _buildLoadedPage(_note!);
      case _PublicNoteLoadState.notFound:
        return _buildScaffold(
          body: StateMessage(title: context.l10n.noteNotFound),
        );
      case _PublicNoteLoadState.error:
        return _buildScaffold(
          body: StateMessage(
            variant: StateMessageVariant.error,
            title: context.l10n.unableToLoadPublicNote,
            actionLabel: context.l10n.retry,
            onAction: () => unawaited(_loadNote()),
          ),
        );
    }
  }

  Widget _buildScaffold({required Widget body}) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.publicNote)),
      body: body,
    );
  }

  Widget _buildLoadedPage(PublicNote note) {
    final content = note.isMarkdown
        ? MarkdownBodyHere(data: note.content)
        : Text(note.content, style: Theme.of(context).textTheme.bodyLarge);

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.publicNoteNumber(note.id))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectionArea(
                child: SizedBox(width: double.infinity, child: content),
              ),
              if (widget.isWeb) ...[
                const SizedBox(height: 24),
                _buildWrittenInLink(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWrittenInLink() {
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
        textStyle: Theme.of(context).textTheme.bodySmall,
        padding: EdgeInsets.zero,
      ),
      onPressed: () => unawaited(
        launchLegalLink(happyNotesHomeUrl, launcher: widget.linkLauncher),
      ),
      child: Text(context.l10n.writtenInHappyNotes),
    );
  }
}
