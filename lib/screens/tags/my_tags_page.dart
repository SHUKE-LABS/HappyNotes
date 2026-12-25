import 'package:flutter/material.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/screens/components/tag_cloud.dart';
import 'package:happy_notes/screens/components/controllers/tag_cloud_controller.dart';
import 'package:happy_notes/screens/components/create_note_fab.dart';
import 'package:happy_notes/screens/components/shared_fab.dart';
import 'package:happy_notes/screens/tag_notes/tag_notes.dart';
import 'package:happy_notes/dependency_injection.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/widgets/state_message.dart';

class MyTagsPage extends StatefulWidget {
  const MyTagsPage({super.key});

  @override
  State<MyTagsPage> createState() => MyTagsPageState();
}

class MyTagsPageState extends State<MyTagsPage> {
  late TagCloudController _tagCloudController;
  Map<String, int>? _tagData;
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tagCloudController = locator<TagCloudController>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _tagData == null) {
        _loadTags();
      }
    });
  }

  Future<void> _loadTags() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await _tagCloudController.loadTagCloud(context);
      if (mounted) {
        setState(() {
          _tagData = data;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  void _onTagTap(String tag) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TagNotes(tag: tag, myNotesOnly: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tags),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadTags,
            tooltip: l10n.refresh,
          ),
        ],
      ),
      body: _buildBody(),
      floatingActionButton: CreateNoteFAB(
        isPrivate: AppConfig.privateNoteOnlyIsEnabled,
        heroTag: 'fab_tags',
      ),
    );
  }

  Widget _buildBody() {
    final l10n = context.l10n;
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return _buildRefreshableState(
        StateMessage(
          variant: StateMessageVariant.error,
          title: l10n.unableToLoadTags,
          subtitle: _error!,
          actionLabel: l10n.retry,
          actionIcon: Icons.refresh,
          onAction: _loadTags,
        ),
      );
    }

    if (_tagData == null || _tagData!.isEmpty) {
      return _buildRefreshableState(
        StateMessage(
          title: l10n.noTagsYet,
          subtitle: l10n.addTagsToNotes,
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadTags,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          SharedFab.listClearance + MediaQuery.paddingOf(context).bottom,
        ),
        child: TagCloud(
          tagData: _tagData!,
          onTagTap: _onTagTap,
        ),
      ),
    );
  }

  Widget _buildRefreshableState(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return RefreshIndicator(
          onRefresh: _loadTags,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
