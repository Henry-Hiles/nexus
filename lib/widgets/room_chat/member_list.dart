import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:material_ui/material_ui.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:m3e_buttons/m3e_buttons.dart";
import "package:m3e_card_list/m3e_card_list.dart";
import "package:m3e_menu/m3e_menu.dart";
import "package:nexus/widgets/common/pane.dart";
import "package:nexus/widgets/common/empty_state.dart";
import "package:nexus/controllers/banned_warning_dismissed.dart";
import "package:nexus/controllers/members.dart";
import "package:nexus/controllers/power_level.dart";
import "package:nexus/controllers/members_grouped.dart";
import "package:nexus/helpers/extensions/get_localpart.dart";
import "package:nexus/helpers/extensions/show_user_popover.dart";
import "package:nexus/helpers/extensions/displayname_color.dart";
import "package:nexus/models/content/membership.dart";
import "package:nexus/models/membership_status.dart";
import "package:nexus/widgets/avatars/avatar_or_hash.dart";
import "package:nexus/widgets/common/section_header.dart";
import "package:nexus/widgets/room_chat/banned_warning_dialog.dart";
import "package:nexus/widgets/common/error_dialog.dart";
import "package:nexus/widgets/common/loading.dart";

class const MemberList(final String roomId, {super.key})
    extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusIndex = useState(0);

    final options = <String, MembershipStatus>{
      "Joined": .join,
      "Invited": .invite,
      "Knocked": .knock,
      "Banned": .ban,
    };
    final status = options.values.toIList()[statusIndex.value];

    return Drawer(
      shape: Border(),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          children: [
            MemberStatusFilter(
              roomId,
              options: options,
              selectedIndex: statusIndex.value,
              onSelected: (index) async {
                if (options.values.toIList()[index] == .ban &&
                    !await ref.read(
                      BannedWarningDismissedController.provider.future,
                    )) {
                  if (!context.mounted) return;
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (_) => BannedWarningDialog(),
                  );
                  if (confirmed != true) return;
                  await ref
                      .read(BannedWarningDismissedController.provider.notifier)
                      .set(true);
                }
                statusIndex.value = index;
              },
            ),

            switch (ref.watch(
              MembersGroupedController.provider(
                .new(roomId: roomId, status: status),
              ),
            )) {
              AsyncError(:final error, :final stackTrace) => ErrorDialog(
                error,
                stackTrace,
              ),
              AsyncData(:final value) || AsyncLoading(:final value?) =>
                value.isEmpty
                    ? Expanded(
                        child: EmptyState(
                          Icons.people_outline,
                          "No ${options.keys.toIList()[statusIndex.value]} Members",
                        ),
                      )
                    : Expanded(
                        child: CustomScrollView(
                          slivers: value.expand((group) {
                            final MapEntry(key: powerLevel, value: members) =
                                group;

                            return [
                              SliverToBoxAdapter(
                                child: SectionHeader(
                                  powerLevel == null
                                      ? "Creators"
                                      : "Power Level $powerLevel",
                                  padding: const .fromLTRB(16, 20, 16, 8),
                                ),
                              ),
                              SliverM3ECardList(
                                // Concentric with the pane they're inset 12 in
                                outerRadius: Pane.radius - 12,
                                padding: .zero,
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainer,
                                margin: const .fromLTRB(12, 0, 12, 4),
                                itemCount: members.length,
                                itemBuilder: (context, index) =>
                                    switch (members[index].content) {
                                      MembershipContent(
                                        :final avatarUrl,
                                        :final displayName,
                                      ) =>
                                        Consumer(
                                          builder: (context, ref, _) =>
                                              ListTile(
                                                contentPadding: const .fromSTEB(
                                                  20,
                                                  4,
                                                  28,
                                                  4,
                                                ),
                                                onTap: () =>
                                                    context.showUserPopover(
                                                      members[index].stateKey!,
                                                      roomId: roomId,
                                                    ),
                                                title: Text(
                                                  displayName ??
                                                      members[index]
                                                          .stateKey!
                                                          .localpart!,
                                                  overflow: .ellipsis,
                                                  style: .new(
                                                    color: ref.displaynameColor(
                                                      roomId,
                                                      members[index].stateKey!,
                                                    ),
                                                    fontWeight: .bold,
                                                  ),
                                                ),
                                                subtitle: Text(
                                                  members[index].stateKey!,
                                                  overflow: .ellipsis,
                                                ),
                                                leading: Transform.translate(
                                                  offset: .new(0, 2),
                                                  child: AvatarOrHash(
                                                    avatarUrl,
                                                    dimension: 40,
                                                    displayName ??
                                                        members[index]
                                                            .stateKey!
                                                            .localpart!,
                                                  ),
                                                ),
                                              ),
                                        ),
                                      _ => throw Exception(
                                        "Member content was not MembershipContent",
                                      ),
                                    },
                              ),
                            ];
                          }).toList(),
                        ),
                      ),
              AsyncLoading _ => Loading(),
            },
          ],
        ),
        appBar: Scaffold.of(context).hasEndDrawer
            ? AppBar(
                scrolledUnderElevation: 0,
                leading: Icon(Icons.people),
                title: Text("Members"),
                actionsPadding: .only(right: 4),
                actions: [
                  IconButton(
                    onPressed: Scaffold.of(context).closeEndDrawer,
                    icon: Icon(Icons.close),
                    tooltip: "Close member list",
                  ),
                ],
              )
            : null,
      ),
    );
  }
}

class const MemberStatusFilter(
  final String roomId, {
  required final Map<String, MembershipStatus> options,
  required final int selectedIndex,
  required final void Function(int index) onSelected,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(
      MembersController.provider(roomId).select(
        (members) => members.value
            ?.map(
              (event) => switch (event.content) {
                MembershipContent(:final status) => status,
                _ => null,
              },
            )
            .nonNulls
            .fold<IMap<MembershipStatus, int>>(
              .new(),
              (counts, status) => counts.update(
                status,
                (count) => count + 1,
                ifAbsent: () => 1,
              ),
            ),
      ),
    );
    final canAcceptKnocks = ref.watch(
      PowerLevelController.provider(
        .membershipAction(action: .invite, roomId: roomId, targetUser: ""),
      ),
    );

    String labelOf(String name, MembershipStatus status) =>
        counts == null ? name : "$name (${counts[status] ?? 0})";

    final knocks = canAcceptKnocks ? (counts?[MembershipStatus.knock] ?? 0) : 0;
    final selected = options.entries.elementAt(selectedIndex);
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const .fromLTRB(12, 12, 12, 4),
      child: LayoutBuilder(
        builder: (context, constraints) => M3EMenuAnchor(
          style: M3EMenuStyle(
            minWidth: constraints.maxWidth,
            maxWidth: constraints.maxWidth,
            animationStyle: .dropdown,
          ),
          builder: (context, controller, _) => SizedBox(
            width: .infinity,
            child: M3EButton(
              style: .tonal,
              size: .md,
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
              child: Row(
                spacing: 8,
                children: [
                  Expanded(child: Text(labelOf(selected.key, selected.value))),
                  if (selected.value != .knock && knocks > 0)
                    Badge.count(count: knocks),
                  Icon(
                    controller.isOpen
                        ? Icons.arrow_drop_up
                        : Icons.arrow_drop_down,
                  ),
                ],
              ),
            ),
          ),
          menuChildren: [
            M3EMenuGroup(
              children: [
                for (final (index, MapEntry(key: name, value: status))
                    in options.entries.indexed)
                  M3ERadioMenuButton<int>(
                    value: index,
                    groupValue: selectedIndex,
                    onChanged: (index) {
                      if (index != null && index != selectedIndex) {
                        onSelected(index);
                      }
                    },
                    trailingIcon: status == .knock && knocks > 0
                        ? Badge.count(count: knocks)
                        : null,
                    itemStyle: M3EMenuItemStyle(
                      selectedBackgroundColor: colorScheme.secondaryContainer,
                      selectedForegroundColor: colorScheme.onSecondaryContainer,
                    ),
                    child: Text(labelOf(name, status)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
