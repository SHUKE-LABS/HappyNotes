import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:happy_notes/screens/components/note_edit.dart';
import 'package:provider/provider.dart';
import '../../app_config.dart';
import '../../entities/note.dart';
import '../../exceptions/api_exception.dart';
import '../../models/note_model.dart';
import '../../services/dialog_services.dart';
import '../../services/draft_service.dart';
import '../../services/notes_services.dart';
import '../account/user_session.dart';
import '../components/note_view.dart';
import '../components/note_number_pill.dart';
import '../trash_bin/trash_bin_page.dart';
import '../../providers/notes_provider.dart';
import '../../utils/util.dart';
import '../../utils/timezone_helper.dart';
import '../../services/seq_logger.dart';
import '../../services/note_update_coordinator.dart';
import '../../dependency_injection.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';
import '../../widgets/state_message.dart';

/// The parts of a note that the editor can change.
typedef _EditableValues = ({String content, bool isPrivate, bool isMarkdown});

class NoteDetail extends StatefulWidget {
  final Note? note;
  final int? noteId;
  final bool? enterEditing;
  final void Function(Note)? onNoteSaved; // Callback when note is saved
  final VoidCallback? onNoteRestored; // Callback when note is undeleted
  final bool fromDetailPage; // Flag to indicate if coming from detail page

  const NoteDetail({
    super.key,
    this.note,
    this.noteId,
    this.enterEditing,
    this.onNoteSaved,
    this.onNoteRestored,
    this.fromDetailPage = false,
  });

  @override
  NoteDetailState createState() => NoteDetailState();
}

class NoteDetailState extends State<NoteDetail> with RouteAware {
  Note? note;
  List<Note>? linkedNotes = [];
  bool _initialized = false;
  bool _editingFromDetailPage = false; // Track if editing from detail page
  bool _isSaving = false;
  bool _isEditing = false;
  bool _isLoading = false;
  bool _loadFailed = false;
  VoidCallback? _saveNoteHandler;

  /// The values last fetched or saved. The editor has unsaved changes when it
  /// differs from them.
  _EditableValues? _savedValues;

  /// Whose unsaved edit is stored on this device, or null when the note belongs
  /// to someone else.
  int? _editOwnerId;

  /// The version of the note that the current edit began from.
  int _editBaseVersion = 0;

  /// The unsaved edit as last stored, or null when none is.
  ({_EditableValues values, int baseVersion})? _storedEdit;

  /// Set once the user has given up the edit. A save that is still running must
  /// not store it again.
  bool _editDiscarded = false;

  /// The values of saves that failed. One of them can have reached the server
  /// all the same, which shows when the fetched note equals it.
  final Set<_EditableValues> _failedSaves = {};

  @override
  void initState() {
    _isEditing = widget.enterEditing ?? false;
    note = widget.note;
    _editingFromDetailPage = widget.fromDetailPage; // Initialize from widget
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      unawaited(_fetchNote());
    }
  }

  /// Loads the full note. [note] may only be a shortened or outdated list copy
  /// until this succeeds, so a failure must not leave it open for editing.
  Future<void> _fetchNote() async {
    setState(() {
      _isLoading = true;
      _loadFailed = false;
    });

    final notesProvider = Provider.of<NotesProvider>(context, listen: false);

    final fetchedNote = await notesProvider.getNote(
      note?.id ?? widget.noteId!,
    );

    if (!mounted) return;
    if (fetchedNote == null) {
      setState(() {
        _isLoading = false;
        _loadFailed = true;
      });
      return;
    }

    EditDraft? edit;
    if (fetchedNote.userId == UserSession().id) {
      _editOwnerId = fetchedNote.userId;
      edit = await _loadStoredEdit(fetchedNote);
      if (!mounted) return;
    }

    setState(() {
      _isLoading = false;
      note = fetchedNote;
      _savedValues = _noteValues(fetchedNote);
      _editBaseVersion = _versionOf(fetchedNote);
      if (edit != null) {
        _editBaseVersion = edit.baseVersion;
        _storedEdit =
            (values: _draftValues(edit), baseVersion: edit.baseVersion);
        if (!_isEditing) {
          _isEditing = true;
          _editingFromDetailPage = true;
        }
      }
    });
    if (edit != null) _showEditRestored(edit, fetchedNote);
  }

  /// The stored edit of [fetchedNote], if it still changes anything.
  Future<EditDraft?> _loadStoredEdit(Note fetchedNote) async {
    final int userId = fetchedNote.userId;
    final int noteId = fetchedNote.id;
    final edit = await _tryDraftStorage(
      (drafts) => drafts.loadEditDraft(userId: userId, noteId: noteId),
    );
    if (edit == null || _draftValues(edit) != _noteValues(fetchedNote)) {
      return edit;
    }
    await _tryDraftStorage(
      (drafts) => drafts.clearEditDraft(userId: userId, noteId: noteId),
    );
    return null;
  }

  void _showEditRestored(EditDraft edit, Note fetchedNote) {
    // The page's Scaffold, which shows the message, is built in this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final l10n = context.l10n;
      final time = Util.formatRelativeTime(edit.savedAt, l10n);
      Util.showInfo(
        ScaffoldMessenger.of(context),
        edit.baseVersion == _versionOf(fetchedNote)
            ? l10n.draftRestoredFrom(time)
            : l10n.editRestoredNoteChanged(time),
      );
    });
  }

  /// Runs [operation]. A storage failure is only logged: it must not keep the
  /// user from opening, saving or leaving the note.
  Future<T?> _tryDraftStorage<T>(
    Future<T> Function(DraftService drafts) operation,
  ) async {
    try {
      return await operation(locator<DraftService>());
    } catch (e, stackTrace) {
      SeqLogger.warning(
          'NoteDetail: storage of the unsaved edit failed: $e', e, stackTrace);
      return null;
    }
  }

  /// Stores the edit in [noteModel], or removes the stored one when nothing
  /// differs from the saved values any more.
  void _syncStoredEdit(NoteModel noteModel) {
    final int? userId = _editOwnerId;
    if (userId == null || _editDiscarded) return;
    final int noteId = note!.id;
    final values = _editorValues(noteModel);

    if (values == _savedValues) {
      _editBaseVersion = _versionOf(note!);
      if (_storedEdit == null) return;
      _storedEdit = null;
      unawaited(_tryDraftStorage(
        (drafts) => drafts.clearEditDraft(userId: userId, noteId: noteId),
      ));
      return;
    }

    final edit = (values: values, baseVersion: _editBaseVersion);
    if (edit == _storedEdit) return;
    _storedEdit = edit;
    unawaited(_tryDraftStorage(
      (drafts) => drafts.saveEditDraft(
        userId: userId,
        noteId: noteId,
        content: values.content,
        isPrivate: values.isPrivate,
        isMarkdown: values.isMarkdown,
        baseVersion: edit.baseVersion,
      ),
    ));
  }

  /// Removes the stored edit for good, because the user has given it up.
  void _discardStoredEdit() {
    final int? userId = _editOwnerId;
    if (userId == null) return;
    _editDiscarded = true;
    _storedEdit = null;
    final int noteId = note!.id;
    unawaited(_tryDraftStorage(
      (drafts) => drafts.clearEditDraft(userId: userId, noteId: noteId),
    ));
  }

  /// Changes whenever the note is updated, deleted or restored on the server.
  static int _versionOf(Note note) =>
      max(note.updatedAt ?? 0, note.deletedAt ?? 0);

  static _EditableValues _noteValues(Note note) => (
        content: note.content,
        isPrivate: note.isPrivate,
        isMarkdown: note.isMarkdown,
      );

  static _EditableValues _draftValues(Draft draft) => (
        content: draft.content,
        isPrivate: draft.isPrivate,
        isMarkdown: draft.isMarkdown,
      );

  /// Starts with the restored edit, if there is one, or else the loaded note.
  NoteModel _createNoteModel() {
    final values = _storedEdit?.values ?? _savedValues!;
    final noteModel = NoteModel(
      content: values.content,
      isPrivate: values.isPrivate,
      isMarkdown: values.isMarkdown,
    );
    noteModel.addListener(() => _syncStoredEdit(noteModel));
    return noteModel;
  }

  _EditableValues _editorValues(NoteModel noteModel) => (
        content: noteModel.content,
        isPrivate: noteModel.isPrivate,
        isMarkdown: noteModel.isMarkdown,
      );

  void _enterEditingMode() async {
    if (note?.userId != UserSession().id) return;
    if (!_isEditing) {
      _isEditing = true;
      // When entering editing mode from the detail page, set _editingFromDetailPage to true
      setState(() {
        _editingFromDetailPage = true;
      });
    }
    setState(() {});
  }

  @override
  void dispose() {
    UserSession.routeObserver.unsubscribe(this);
    super.dispose();
  }

  Future<void> _saveNote(NoteModel noteModel) async {
    // Logger calls replaced with SeqLogger
    final noteId = note?.id ?? widget.noteId!;

    SeqLogger.info(
        'NoteDetail._saveNote called: noteId=$noteId, content length=${noteModel.content.length}, fromDetailPage=$_editingFromDetailPage');

    if (_isSaving) {
      SeqLogger.info('NoteDetail._saveNote already saving, returning');
      return;
    }

    setState(() {
      _isSaving = true;
    });

    final navigator = Navigator.of(context);
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final colors = happyColors(context);
    final successMessage = context.l10n.noteUpdated;
    final coordinator = locator<NoteUpdateCoordinator>();

    try {
      final update = await _sendUpdate(noteId, noteModel);
      if (update == null) {
        if (mounted) setState(() => _isSaving = false);
        return;
      }
      final (:submitted, :updatedNote) = update;
      _savedValues = submitted;
      if (updatedNote != null) {
        note = updatedNote;
        _failedSaves.clear();
      }
      // An edit made while the request ran now builds on the saved version.
      _editBaseVersion = _versionOf(note!);
      _syncStoredEdit(noteModel);

      if (updatedNote != null) {
        SeqLogger.info(
            'NoteDetail._saveNote success: updated note ${updatedNote.id}');

        widget.onNoteSaved?.call(updatedNote);

        // Notify all relevant providers about the note update
        coordinator.notifyNoteUpdated(updatedNote);
      } else {
        SeqLogger.info(
            'NoteDetail._saveNote: no changes detected for noteId=$noteId');
      }

      // The user may have left while the request ran.
      if (!mounted) return;
      Util.showSaveSuccess(scaffoldMessenger, successMessage, colors: colors);

      final hasNewerEdit = _editorValues(noteModel) != submitted;
      if (!hasNewerEdit && !_editingFromDetailPage && _isCurrentRoute) {
        // Return to calling page - no need to pass updatedNote since caches are already updated
        navigator.pop(true);
        return;
      }

      setState(() {
        _isSaving = false;
        if (!hasNewerEdit && _editingFromDetailPage) _isEditing = false;
      });
    } catch (e) {
      SeqLogger.severe('NoteDetail._saveNote error: $e for noteId=$noteId');

      if (!mounted) return;
      setState(() {
        _isSaving = false;
      });
      Util.showError(
          scaffoldMessenger, context.l10n.failedToUpdateNote(e.toString()));
      // Don't pop on error - let user retry
    }
  }

  /// Sends the edit to the server. When the note was changed on another device,
  /// asks the user what to do.
  ///
  /// Returns the saved values with the server's answer, or null when the note
  /// was not updated because the user chose otherwise or has left.
  Future<({_EditableValues submitted, Note? updatedNote})?> _sendUpdate(
    int noteId,
    NoteModel noteModel,
  ) async {
    final notesService = locator<NotesService>();
    // The editor can still change while a request runs.
    var submitted = _editorValues(noteModel);
    // Kept apart from _editBaseVersion, which must not change before a save
    // succeeds: otherwise the next save would overwrite without asking.
    var baseVersion = _editBaseVersion;
    var isResent = false;

    while (true) {
      try {
        SeqLogger.info(
            'NoteDetail._sendUpdate calling NotesService.update for noteId=$noteId');
        final updatedNote = await notesService.update(
          noteId,
          submitted.content,
          submitted.isPrivate,
          submitted.isMarkdown,
          baseVersion: baseVersion,
        );
        return (submitted: submitted, updatedNote: updatedNote);
      } catch (e) {
        if (ApiException.errorCodeOf(e) != AppConfig.noteChangedErrorCode) {
          _failedSaves.add(submitted);
          rethrow;
        }
      }

      if (!_isOpen) return null;
      final serverNote = await notesService.get(noteId);
      if (!mounted || !_isOpen) return null;

      if (!isResent && _failedSaves.contains(_noteValues(serverNote))) {
        // The change is this page's own: that save did reach the server.
        isResent = true;
        baseVersion = _versionOf(serverNote);
        continue;
      }

      final choice = await DialogService.showNoteConflictDialog(
        context,
        inTrash: serverNote.isDeleted,
        makesPublic: serverNote.isPrivate && !noteModel.isPrivate,
      );
      if (!mounted) return null;
      switch (choice) {
        case NoteConflictChoice.cancel:
          return null;
        case NoteConflictChoice.saveAsNewNote:
          await _saveAsNewNote(noteModel, serverNote);
          return null;
        case NoteConflictChoice.overwrite:
          submitted = _editorValues(noteModel);
          baseVersion = _versionOf(serverNote);
      }
    }
  }

  /// Creates a note from the edit, then shows [serverNote], the current version
  /// of the note that was edited.
  Future<void> _saveAsNewNote(NoteModel noteModel, Note serverNote) async {
    final notesProvider = Provider.of<NotesProvider>(context, listen: false);
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final colors = happyColors(context);
    final l10n = context.l10n;
    final submitted = _editorValues(noteModel);

    final createdNote = await notesProvider.addNote(
      submitted.content,
      isPrivate: submitted.isPrivate,
      isMarkdown: submitted.isMarkdown,
    );
    if (createdNote == null) {
      if (!mounted) return;
      Util.showError(
          scaffoldMessenger, notesProvider.addError ?? l10n.failedToSaveNote);
      return;
    }

    // Text typed while the request ran is in neither note, so it stays in the
    // editor as an edit of the old version.
    final hasNewerEdit = _editorValues(noteModel) != submitted;
    if (!hasNewerEdit) {
      _savedValues = submitted;
      _syncStoredEdit(noteModel);
    }
    if (!mounted) return;
    Util.showSaveSuccess(scaffoldMessenger, l10n.noteSavedSuccessfully,
        colors: colors);
    if (hasNewerEdit) return;

    setState(() {
      note = serverNote;
      _savedValues = _noteValues(serverNote);
      _editBaseVersion = _versionOf(serverNote);
      _failedSaves.clear();
      _isEditing = false;
    });
    noteModel
      ..content = serverNote.content
      ..isPrivate = serverNote.isPrivate
      ..isMarkdown = serverNote.isMarkdown;
  }

  /// Whether the user has not left this page. It may be covered by a dialog.
  bool get _isOpen => mounted && (ModalRoute.of(context)?.isActive ?? true);

  /// Whether `pop` closes this page. It closes the topmost route, which is
  /// another one while a dialog is open or once the user has left this page.
  bool get _isCurrentRoute =>
      mounted && (ModalRoute.of(context)?.isCurrent ?? true);

  Future<void> _deleteNote() async {
    final notesProvider = Provider.of<NotesProvider>(context, listen: false);
    final navigator = Navigator.of(context);
    final scaffoldMessenger = ScaffoldMessenger.of(context);

    final result = await notesProvider.deleteNote(note?.id ?? widget.noteId!);

    if (result.isSuccess) {
      _discardStoredEdit();
      if (_isCurrentRoute) navigator.pop(true);
      if (mounted) {
        Util.showInfo(scaffoldMessenger, context.l10n.noteDeleted);
      }
    } else if (mounted) {
      Util.showError(scaffoldMessenger, result.errorMessage!);
    }
  }

  Future<void> _undeleteNote() async {
    final notesProvider = Provider.of<NotesProvider>(context, listen: false);
    final navigator = Navigator.of(context);
    final scaffoldMessenger = ScaffoldMessenger.of(context);

    final success =
        await notesProvider.undeleteNote(note?.id ?? widget.noteId!);

    if (success) {
      widget.onNoteRestored?.call();
      if (_isCurrentRoute) navigator.pop(true);
      if (mounted) {
        Util.showInfo(scaffoldMessenger, context.l10n.noteUndeleted);
      }
    } else if (mounted) {
      Util.showError(scaffoldMessenger, context.l10n.failedToUndeleteNote);
    }
  }

  Future<bool> _onPopInvoked(BuildContext context, bool didPop) async {
    if (!didPop && mounted) {
      final noteModel = context.read<NoteModel>();
      final navigator = Navigator.of(context);

      final hasUnsavedEdit =
          _isEditing && _editorValues(noteModel) != _savedValues;
      if (!hasUnsavedEdit ||
          (await DialogService.showUnsavedChangesDialog(context) ?? false)) {
        if (hasUnsavedEdit) _discardStoredEdit();
        // Return null when user cancels without saving
        navigator.pop(null);
        return true;
      }
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_loadFailed) {
      return Scaffold(
        appBar: AppBar(),
        body: StateMessage(
          variant: StateMessageVariant.error,
          title: context.l10n.failedToLoadNote,
          actionLabel: context.l10n.retry,
          onAction: () => unawaited(_fetchNote()),
        ),
      );
    }

    return ChangeNotifierProvider(
        create: (_) => _createNoteModel(),
        builder: (context, child) {
          // Set _saveNoteHandler here, before the Scaffold is built, so the FAB
          // always receives a non-null onSave regardless of Consumer build order.
          final nm = context.read<NoteModel>();
          _saveNoteHandler = () => _saveNote(nm);
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, result) =>
                _onPopInvoked(context, didPop),
            child: Scaffold(
              appBar: PreferredSize(
                preferredSize: const Size.fromHeight(kToolbarHeight),
                child:
                    Consumer<NoteModel>(builder: (context, noteModel, child) {
                  _saveNoteHandler = () => _saveNote(noteModel);
                  final colors = happyColors(context);
                  final visibility = noteModel.isPrivate
                      ? context.l10n.private
                      : context.l10n.public;
                  final title = noteModel.isMarkdown
                      ? context.l10n.noteDetailTitle(visibility, 'M↓')
                      : visibility;

                  return AppBar(
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  color: noteModel.isPrivate
                                      ? colors.privateAccent
                                      : colors.accent,
                                ),
                          ),
                        ),
                        if (note?.id != null || widget.noteId != null) ...[
                          const SizedBox(width: 8),
                          NoteNumberPill(
                            noteId: note?.id ?? widget.noteId!,
                            size: NoteNumberPillSize.large,
                          ),
                        ],
                      ],
                    ),
                    actions: [
                      if (note?.userId == UserSession().id) ...[
                        if (!_isEditing)
                          IconButton(
                            icon: const Icon(Icons.edit),
                            onPressed: _enterEditingMode,
                          ),
                        PopupMenuButton<String>(
                          onSelected: (value) async {
                            if (value == 'delete') {
                              await DialogService.showConfirmDialog(
                                context,
                                title: context.l10n.deleteNote,
                                text: context.l10n.deleteNoteQuestion,
                                yesCallback: _deleteNote,
                              );
                            } else if (value == 'undelete') {
                              await DialogService.showConfirmDialog(
                                context,
                                title: context.l10n.undeleteNote,
                                text: context.l10n.undeleteNoteQuestion,
                                yesCallback: _undeleteNote,
                              );
                            } else if (value == 'trash_bin') {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (context) => const TrashBinPage()),
                              );
                            }
                          },
                          itemBuilder: (BuildContext context) {
                            return [
                              PopupMenuItem<String>(
                                value: note?.deletedAt != null
                                    ? 'undelete'
                                    : 'delete',
                                child: Text(note?.deletedAt != null
                                    ? context.l10n.undeleteNote
                                    : context.l10n.delete),
                              ),
                              const PopupMenuDivider(),
                              PopupMenuItem<String>(
                                value: 'trash_bin',
                                child: Text(context.l10n.trashBin),
                              ),
                            ];
                          },
                        ),
                      ],
                    ],
                  );
                }),
              ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Publish time
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 8.0),
                    child: AnimatedBuilder(
                      animation: TimezoneHelper.readiness,
                      builder: (context, _) => Text(
                        context.l10n.publishedOn(
                            '${note?.createdDate}', '${note?.createdTime}'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: happyColors(context).muted,
                            ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16.0, 0, 16.0, 16.0),
                      child: Consumer<NoteModel>(
                        builder: (context, noteModel, child) {
                          return Column(
                            children: [
                              if (note?.deletedAt != null)
                                Container(
                                  width: double.infinity,
                                  color: happyColors(context)
                                      .danger
                                      .withValues(alpha: 0.12),
                                  padding: const EdgeInsets.all(8.0),
                                  child: Text(
                                    context.l10n.deletedNoteNotice,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: happyColors(context).danger,
                                        ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              Expanded(
                                child: _isEditing
                                    ? NoteEdit(
                                        // Without `note`, which would replace a
                                        // restored edit in the NoteModel.
                                        onSubmit: _saveNoteHandler,
                                        isSaving: _isSaving,
                                      )
                                    : GestureDetector(
                                        onDoubleTap: _enterEditingMode,
                                        child: NoteView(note: note!),
                                      ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        });
  }
}
