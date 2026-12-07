import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../widgets/ad_slots.dart';
import '../../discover/views/discover_view.dart';
import '../../favorites/views/favorites_view.dart';
import '../../search/views/search_view.dart';
import '../../studio/views/studio_view.dart';
import '../../swipe/views/swipe_view.dart';
import '../controllers/shell_controller.dart';
import '../widgets/app_bottom_nav.dart';

class ShellView extends GetView<ShellController> {
  const ShellView({super.key});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final int index = controller.currentTab.value.index;
      return PopScope(
        // Back never closes the app directly: other tabs go to Discover,
        // Discover asks "Are you sure you want to exit?".
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) controller.onBack();
        },
        child: Scaffold(
          body: IndexedStack(
            index: index,
            children: const [
              DiscoverView(),
              SearchView(),
              SwipeView(),
              FavoritesView(),
              StudioView(),
            ],
          ),
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BannerAdSlot(safeArea: false),
              AppBottomNav(
                selectedIndex: index,
                onSelected: controller.selectIndex,
              ),
            ],
          ),
        ),
      );
    });
  }
}
