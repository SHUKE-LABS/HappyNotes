import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:happy_notes/app_config.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:happy_notes/screens/new_note/new_note_controller.dart';
import '../../dependency_injection.dart';
import '../../models/note_model.dart';
import '../../models/save_note_result.dart';
import '../../providers/notes_provider.dart';
import '../../services/dialog_services.dart';
import '../../services/draft_service.dart';
import '../../utils/date_format_helper.dart';
import '../../utils/util.dart';
import '../components/note_edit.dart';
import '../components/hour_picker_dialog.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';
import 'new_note_hint.dart';

class NewNote extends StatefulWidget {
  final bool isPrivate;
  final DateTime? date;
  final String? initialTag;
  final VoidCallback? onSaveSuccessInMainMenu;

  /// Explains the way this composer was opened, until the user dismisses it.
  final NewNoteHint? hint;

  const NewNote({
    Key? key,
    required this.isPrivate,
    this.initialTag,
    this.date,
    this.onSaveSuccessInMainMenu,
    this.hint,
  }) : super(key: key);

  @override
  NewNoteState createState() => NewNoteState();
}

class NewNoteState extends State<NewNote> {
  final _newNoteController = locator<NewNoteController>();
  final _draftService = locator<DraftService>();
  late NoteModel noteModel;
  bool isSaving = false;
  bool _draftLoaded = false;
  bool _showHint = false;

  /// Whether this composer may write or clear the single stored draft.
  /// A composer opened with an initial tag owns it only when no draft was
  /// stored beforehand; until that is known it must leave the store alone.
  late bool _ownsDraft = widget.initialTag == null;
  late final Future<void> _draftCheck;
  VoidCallback? _floatingActionButtonOnPressed;

  @override
  void initState() {
    super.initState();
    noteModel = NoteModel();
    noteModel.isPrivate = widget.isPrivate;
    noteModel.isMarkdown = AppConfig.markdownIsEnabled;
    noteModel.content = '';
    noteModel.publishDateTime = widget.date != null
        ? DateFormat('yyyy-MM-dd').format(widget.date!)
        : '';
    if (widget.initialTag != null) {
      noteModel.initialContent = widget.initialTag!;
    }
    _draftCheck = _loadDraft();
    noteModel.addListener(_onNoteModelChanged);
    _draftService.addListener(_onDraftCleared);
    _loadHint();
  }

  @override
  void dispose() {
    noteModel.removeListener(_onNoteModelChanged);
    _draftService.removeListener(_onDraftCleared);
    super.dispose();
  }

  Future<void> _loadHint() async {
    final show = await widget.hint?.shouldShow() ?? false;
    if (show && mounted) setState(() => _showHint = true);
  }

  void _dismissHint() {
    setState(() => _showHint = false);
    widget.hint?.dismiss();
  }

  void _onDraftCleared() {
    if (mounted && _ownsDraft) {
      _draftLoaded = false;
      setState(() {
        noteModel.content = '';
        noteModel.isPrivate = widget.isPrivate;
        noteModel.isMarkdown = AppConfig.markdownIsEnabled;
      });
      _draftLoaded = true;
    }
  }

  void _onNoteModelChanged() {
    if (_ownsDraft && _draftLoaded && !isSaving) {
      _draftService.saveDraft(
        content: noteModel.content,
        isPrivate: noteModel.isPrivate,
        isMarkdown: noteModel.isMarkdown,
      );
    }
  }

  Future<void> _loadDraft() async {
    final draft = await _draftService.loadDraft();
    final hasDraft = draft != null && draft.content.trim().isNotEmpty;
    if (widget.initialTag != null) {
      if (hasDraft || !mounted) return;
      _ownsDraft = true;
      _draftLoaded = true;
      // Store whatever was entered while the check was running.
      if (noteModel.content.isNotEmpty) _onNoteModelChanged();
      return;
    }
    if (hasDraft && mounted) {
      setState(() {
        noteModel.content = draft.content;
        noteModel.isPrivate = draft.isPrivate;
        noteModel.isMarkdown = draft.isMarkdown;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Util.showInfo(
            ScaffoldMessenger.of(context),
            context.l10n.draftRestoredFrom(
                Util.formatRelativeTime(draft.savedAt, context.l10n)),
          );
        }
      });
    }
    _draftLoaded = true;
  }

  /// Clears the stored draft, unless it belongs to another composer.
  Future<void> _clearOwnDraft() async {
    await _draftCheck;
    if (_ownsDraft) await _draftService.clearDraft();
  }

  /// Handle SaveNoteResult from controller
  Future<void> _handleSaveResultSync(
    ScaffoldMessengerState scaffoldMessenger,
    NavigatorState navigator,
    SaveNoteResult result,
    VoidCallback? onSaveSuccessInMainMenu,
  ) async {
    switch (result) {
      case SaveNoteSuccess success:
        await _clearOwnDraft();
        switch (success.action) {
          case SaveNoteAction.executeCallback:
            onSaveSuccessInMainMenu?.call();
            break;
          case SaveNoteAction.popWithNote:
            navigator.pop(success.savedNote);
            break;
        }
        break;
      case SaveNoteValidationError validationError:
        Util.showInfo(
          scaffoldMessenger,
          validationError.message == 'Please write something'
              ? context.l10n.pleaseWriteSomething
              : validationError.message,
        );
        break;
      case SaveNoteServiceError serviceError:
        Util.showError(
          scaffoldMessenger,
          serviceError.message.startsWith('Failed to save note')
              ? context.l10n.failedToSaveNote
              : serviceError.message,
        );
        break;
    }
  }

  Future<void> _handlePopResult(
    BuildContext context,
    PopHandlerResult result,
    NoteModel noteModel,
  ) async {
    switch (result) {
      case PopHandlerAllow():
        await _clearOwnDraft();
        if (!context.mounted) return;
        _draftLoaded = false;
        noteModel.initialContent = '';
        _draftLoaded = true;
        FocusScope.of(context).unfocus();
        Navigator.of(context).pop();
        break;
      case PopHandlerShowDialog():
        final shouldPop =
            await DialogService.showUnsavedChangesDialog(context) ?? false;
        if (shouldPop && context.mounted) {
          await _clearOwnDraft();
          if (!context.mounted) return;
          _draftLoaded = false;
          noteModel.initialContent = '';
          _draftLoaded = true;
          FocusScope.of(context).unfocus();
          Navigator.of(context).pop();
        }
        break;
      case PopHandlerPrevent():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
        create: (_) => noteModel,
        builder: (providerContext, child) {
          // Define FloatingActionButton callback inside the provider context
          _floatingActionButtonOnPressed = () async {
            if (isSaving) return;
            isSaving = true; // Set synchronously first
            setState(() {}); // Then trigger rebuild
            try {
              final noteModel = providerContext.read<NoteModel>();
              final notesProvider = providerContext.read<NotesProvider>();
              final scaffoldMessenger = ScaffoldMessenger.of(context);
              final navigator = Navigator.of(context);

              if (widget.date != null) {
                final selectedHour =
                    await HourPickerDialog.show(context, widget.date!);
                if (selectedHour == null) {
                  // User cancelled, stop saving
                  isSaving = false;
                  setState(() {});
                  return;
                }

                // Update noteModel with complete timestamp
                final now = DateTime.now();
                final selectedDateTime = DateTime(
                  widget.date!.year,
                  widget.date!.month,
                  widget.date!.day,
                  selectedHour,
                  now.minute,
                  now.second,
                );
                noteModel.publishDateTime =
                    DateFormat('yyyy-MM-dd HH:mm:ss').format(selectedDateTime);
              }
              final result = await _newNoteController.saveNoteAsync(
                noteModel,
                notesProvider,
                useCallback: widget.onSaveSuccessInMainMenu != null,
              );

              if (mounted) {
                await _handleSaveResultSync(
                  scaffoldMessenger,
                  navigator,
                  result,
                  widget.onSaveSuccessInMainMenu,
                );
              }
            } finally {
              if (mounted) {
                isSaving = false; // Reset synchronously
                setState(() {}); // Then trigger rebuild
              }
            }
          };
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, result) async {
              final noteModel = providerContext.read<NoteModel>();
              final popResult =
                  _newNoteController.handlePopAsync(noteModel, didPop);
              await _handlePopResult(context, popResult, noteModel);
            },
            child: Scaffold(
              appBar: AppBar(
                title: Consumer<NoteModel>(
                  builder: (context, noteModel, child) {
                    final colors = happyColors(context);
                    return Text(
                      _getNoteTitle(context, noteModel),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: colors.ink,
                          ),
                    );
                  },
                ),
              ),
              body: Padding(
                padding: const EdgeInsets.fromLTRB(16.0, 0, 16.0, 16.0),
                child: LayoutBuilder(
                  builder: (context, constraints) => Column(
                    children: [
                      if (_showHint)
                        NewNoteHintBanner(
                          text: _getHintText(context, widget.hint!),
                          maxHeight:
                              _getHintMaxHeight(context, constraints.maxHeight),
                          onDismiss: _dismissHint,
                        ),
                      Expanded(
                        child: NoteEdit(
                          onSubmit: _floatingActionButtonOnPressed,
                          isSaving: isSaving,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        });
  }

  String _getNoteTitle(BuildContext context, NoteModel noteModel) {
    final l10n = context.l10n;
    final visibility = noteModel.isPrivate ? l10n.private : l10n.public;
    final markdown = noteModel.isMarkdown ? l10n.withMarkdown : '';
    if (widget.date == null) {
      return l10n.privateNoteTitle(visibility, markdown);
    }
    return l10n.privateNoteOnDate(visibility, markdown, _formatDate(context));
  }

  String _formatDate(BuildContext context) => DateFormatHelper.format(
        widget.date!,
        Localizations.localeOf(context).toString(),
        UserDateFormat.newNoteDate,
      );

  String _getHintText(BuildContext context, NewNoteHint hint) => switch (hint) {
        NewNoteHint.addMemory =>
          context.l10n.addMemoryHint(_formatDate(context)),
        NewNoteHint.comment => context.l10n.commentHint(widget.initialTag!),
      };

  /// What is left of [available] once the toolbar and three lines of text fit.
  double _getHintMaxHeight(BuildContext context, double available) {
    const toolbar = 40.0;
    const editorPaddingAndBorder = 32.0;
    final style = Theme.of(context).textTheme.bodyLarge!;
    final fontSize = MediaQuery.textScalerOf(context).scale(style.fontSize!);
    final line = (fontSize * style.height!).ceilToDouble();
    return math.max(0, available - toolbar - editorPaddingAndBorder - 3 * line);
  }
}
