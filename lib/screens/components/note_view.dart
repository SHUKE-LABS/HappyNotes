import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../entities/note.dart';
import '../../models/note_model.dart';
import '../../providers/linked_notes_provider.dart';
import 'package:happy_notes/screens/components/shared_fab.dart';
import '../new_note/new_note.dart';
import '../new_note/new_note_hint.dart';
import 'linked_notes.dart';
import 'markdown_body_here.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';

class NoteView extends StatefulWidget {
  final Note note;

  const NoteView({
    Key? key,
    required this.note,
  }) : super(key: key);

  @override
  NoteViewState createState() => NoteViewState();
}

class NoteViewState extends State<NoteView> {
  @override
  Widget build(BuildContext context) {
    return Consumer<NoteModel>(
      builder: (context, noteModel, child) {
        return Stack(
          children: [
            CustomScrollView(
              slivers: [
                // Original note content
                SliverToBoxAdapter(
                  child: SelectionArea(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        widget.note.isMarkdown
                            ? MarkdownBodyHere(
                                data: widget.note.content,
                                isPrivate: widget.note.isPrivate)
                            : Text(
                                widget.note.formattedContent,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyLarge
                                    ?.copyWith(
                                      color: widget.note.isPrivate
                                          ? happyColors(context).muted
                                          : happyColors(context).ink,
                                    ),
                              ),
                      ],
                    ),
                  ),
                ),

                // Linked notes section
                LinkedNotes(
                  linkedNotes: const [],
                  parentNote: widget.note,
                ),
                const SliverToBoxAdapter(
                  child: SizedBox(height: SharedFab.listClearance),
                ),
              ],
            ),
            Positioned(
              right: 16,
              bottom: 16,
              child: SharedFab(
                icon: Icons.add,
                label: context.l10n.addComment,
                isPrivate: widget.note.isPrivate,
                busy: false,
                mini: false,
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  final linkedNotesProvider =
                      context.read<LinkedNotesProvider>();
                  final newNote = await navigator.push(
                    MaterialPageRoute(
                      builder: (context) => NewNote(
                        isPrivate: widget.note.isPrivate,
                        initialTag: '@${widget.note.id}',
                        hint: NewNoteHint.comment,
                      ),
                    ),
                  );
                  if (newNote != null && mounted) {
                    linkedNotesProvider.addLinkedNote(
                        widget.note.id, newNote);
                  }
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
