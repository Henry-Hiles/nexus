import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/models/profile_response.dart";

class ProfileController(final String userId)
    extends AsyncNotifier<ProfileResponse> {
  @override
  Future<ProfileResponse> build() {
    final client = ref.read(ClientController.provider.notifier);
    return client.getProfile(userId);
  }

  /// Sets each of [fields], a null value deleting it, then fetches the profile again.
  Future<void> setFields(Map<String, Object?> fields) async {
    final client = ref.read(ClientController.provider.notifier);
    for (final MapEntry(:key, :value) in fields.entries) {
      await client.setProfileField(key, value);
    }
    if (!ref.mounted) return;
    ref.invalidateSelf();
    await future;
  }

  static final provider = AsyncNotifierProvider.family
      .autoDispose<ProfileController, ProfileResponse, String>(
        ProfileController.new,
      );
}
