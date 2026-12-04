import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app_config.dart';
import '../components/create_note_fab.dart';
import '../components/memory_list.dart';
import '../account/user_session.dart';
import '../../utils/navigation_helper.dart';
import '../../providers/memories_provider.dart';
import '../components/controllers/tag_cloud_controller.dart';
import '../components/tappable_app_bar_title.dart';
import '../../l10n/localizations.dart';

class Memories extends StatefulWidget {
  const Memories({super.key});

  @override
  MemoriesState createState() => MemoriesState();
}

class MemoriesState extends State<Memories> with RouteAware {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      UserSession.routeObserver.subscribe(this, ModalRoute.of(context)!);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Load memories when the screen appears
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final memoriesProvider = context.read<MemoriesProvider>();
      if (memoriesProvider.memories.isEmpty) {
        memoriesProvider.loadMemories();
      }
    });
  }

  @override
  void dispose() {
    UserSession.routeObserver.unsubscribe(this);
    super.dispose();
  }

  /// Refresh the memories page
  void refreshPage() {
    final memoriesProvider = context.read<MemoriesProvider>();
    memoriesProvider.refreshMemories();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: TappableAppBarTitle(
          title: l10n.myMemories,
          onTap: () => NavigationHelper.showTagInputDialog(context),
          onLongPress: () async {
            final navigator = Navigator.of(context);
            final tagCloudController = TagCloudController();
            final tagData = await tagCloudController.loadTagCloud(context);
            if (!mounted) return;
            NavigationHelper.showTagDiagram(navigator.context, tagData);
          },
        ),
      ),
      body: _buildBody(),
      floatingActionButton: CreateNoteFAB(
        isPrivate: AppConfig.privateNoteOnlyIsEnabled,
        heroTag: 'fab_memories',
      ),
    );
  }

  Widget _buildBody() {
    return Consumer<MemoriesProvider>(
      builder: (context, memoriesProvider, child) {
        final l10n = context.l10n;
        if (memoriesProvider.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (memoriesProvider.error != null) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(l10n.errorPrefix(memoriesProvider.error!)),
                ElevatedButton(
                  onPressed: () => memoriesProvider.refreshMemories(),
                  child: Text(l10n.retry),
                ),
              ],
            ),
          );
        }

        if (memoriesProvider.memories.isEmpty) {
          return Center(
            child: Text(l10n.noMemoriesAvailable),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: MemoryList(
                notes: memoriesProvider.memories,
                onRefresh: () async => await memoriesProvider.refreshMemories(),
              ),
            ),
          ],
        );
      },
    );
  }
}
