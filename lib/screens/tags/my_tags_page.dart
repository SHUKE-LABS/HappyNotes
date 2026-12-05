import 'package:flutter/material.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/screens/components/tag_cloud.dart';
import 'package:happy_notes/screens/components/controllers/tag_cloud_controller.dart';
import 'package:happy_notes/screens/components/create_note_fab.dart';
import 'package:happy_notes/screens/tag_notes/tag_notes.dart';
import 'package:happy_notes/dependency_injection.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/theme/happy_colors.dart';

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
    final colors = happyColors(context);
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.cloud_off, size: 48, color: colors.muted),
            const SizedBox(height: 16),
            Text(
              l10n.unableToLoadTags,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontSize: 18),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: colors.muted),
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadTags,
              icon: const Icon(Icons.refresh),
              label: Text(l10n.retry),
            ),
          ],
        ),
      );
    }

    if (_tagData == null || _tagData!.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.tag, size: 64, color: colors.muted),
            SizedBox(height: 12),
            Text(
              l10n.noTagsYet,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontSize: 18, color: colors.muted),
            ),
            SizedBox(height: 8),
            Text(
              l10n.addTagsToNotes,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: colors.muted),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadTags,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16.0),
        child: TagCloud(
          tagData: _tagData!,
          onTagTap: _onTagTap,
        ),
      ),
    );
  }
}
