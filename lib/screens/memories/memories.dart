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
import '../../widgets/state_message.dart';

class Memories extends StatefulWidget {
  const Memories({super.key});

  @override
  MemoriesState createState() => MemoriesState();
}

class MemoriesState extends State<Memories> with RouteAware {
  late final AppLifecycleListener _lifecycleListener;

  /// Whether the user has this tab selected.
  bool _isSelected = false;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onShow: _reloadIfSelected);
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      UserSession.routeObserver.subscribe(this, ModalRoute.of(context)!);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The main menu keeps this tab alive and hides it while another one is
    // selected. Reading the visibility runs this method on each switch.
    final wasSelected = _isSelected;
    _isSelected = Visibility.of(context);
    if (_isSelected && !wasSelected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reloadIfSelected();
      });
    }
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    UserSession.routeObserver.unsubscribe(this);
    super.dispose();
  }

  /// Sign-out empties the provider, and it must then stay empty.
  @override
  void didPopNext() {
    if (UserSession().id != null) _reloadIfSelected();
  }

  /// A hidden tab loads when the user selects it.
  void _reloadIfSelected() {
    if (_isSelected) context.read<MemoriesProvider>().loadMemories();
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
        if (memoriesProvider.memories.isEmpty) {
          if (memoriesProvider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          if (memoriesProvider.error != null) {
            return StateMessage(
              variant: StateMessageVariant.error,
              title: l10n.errorPrefix(memoriesProvider.error!),
              actionLabel: l10n.retry,
              onAction: () => memoriesProvider.loadMemories(),
            );
          }

          return StateMessage(title: l10n.noMemoriesAvailable);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: MemoryList(
                notes: memoriesProvider.memories,
                onRefresh: memoriesProvider.loadMemories,
              ),
            ),
          ],
        );
      },
    );
  }
}
