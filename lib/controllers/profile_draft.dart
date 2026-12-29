import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/profile.dart";
import "package:nexus/models/profile_response.dart";

class ProfileDraftController(final String userId)
    extends Notifier<({Profile? edited, bool saving})> {
  @override
  ({Profile? edited, bool saving}) build() => (edited: null, saving: false);

  void edit(Profile Function(Profile profile) change) {
    final base =
        state.edited ??
        ref.read(ProfileController.provider(userId)).value?.profile;
    if (base != null) state = (edited: change(base), saving: state.saving);
  }

  Future<void> save() async {
    final edited = state.edited;
    final profile = ref.read(ProfileController.provider(userId)).value?.profile;
    if (profile == null || edited == null || state.saving) return;

    state = (edited: edited, saving: true);
    try {
      await ref.read(ProfileController.provider(userId).notifier).setFields({
        if (edited.displayName != profile.displayName)
          Profile.displayNameKey: edited.displayName,
        if (edited.avatarUrl != profile.avatarUrl)
          Profile.avatarUrlKey: edited.avatarUrl?.toString() ?? "",
        if (edited.pronouns != profile.pronouns)
          Profile.unstablePronounsKey: edited.pronouns.isEmpty
              ? null
              : edited.pronouns.map((pronoun) => pronoun.toJson()).toList(),
        if (edited.timezone != profile.timezone)
          Profile.timezoneKey: edited.timezone,
      });
      if (ref.mounted) state = (edited: null, saving: false);
    } finally {
      if (ref.mounted && state.saving) {
        state = (edited: state.edited, saving: false);
      }
    }
  }

  static final provider = NotifierProvider.autoDispose
      .family<ProfileDraftController, ({Profile? edited, bool saving}), String>(
        ProfileDraftController.new,
      );
}
