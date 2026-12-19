import "dart:async";
import "dart:io";

import "package:boring_livekit/boring_livekit.dart";
import "package:dynamic_color/dynamic_color.dart";
import "package:flutter/foundation.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_emoji_picker/material_emoji_picker.dart";
import "package:nexus/helpers/call_notifications_helper.dart";
import "package:nexus/models/call_target.dart";
import "package:nexus/helpers/isolate_port.dart";
import "package:nexus/helpers/desktop_platform.dart";
import "package:nexus/controllers/active_account.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/controllers/client_state.dart";
import "package:nexus/controllers/gomuks_listener.dart";
import "package:nexus/controllers/key.dart";
import "package:nexus/controllers/member_list_opened.dart";
import "package:nexus/controllers/multi_provider.dart";
import "package:nexus/controllers/notification.dart";
import "package:nexus/controllers/settings.dart";
import "package:nexus/controllers/unified_push.dart";
import "package:nexus/helpers/extensions/scheme_to_theme.dart";
import "package:nexus/helpers/font_licenses.dart";
import "package:nexus/helpers/sound_licenses.dart";
import "package:nexus/widgets/pages/chat.dart";
import "package:nexus/widgets/pages/select_server.dart";
import "package:nexus/widgets/pages/settings.dart";
import "package:nexus/widgets/pages/verify.dart";
import "package:nexus/widgets/account_scope.dart";
import "package:nexus/widgets/common/appbar.dart";
import "package:nexus/widgets/common/error_dialog.dart";
import "package:nexus/widgets/common/loading.dart";
import "package:window_manager/window_manager.dart";
import "package:material_ui/material_ui.dart";

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
late final bool isInBackground;

final class Logger extends ProviderObserver {
  @override
  void didUpdateProvider(
    ProviderObserverContext context,
    Object? previousValue,
    Object? newValue,
  ) => debugPrint("""
Time: ${DateTime.now().toIso8601String()}
Provider: ${context.provider}
Previous Value: ${previousValue is AsyncData ? previousValue.value : previousValue}
New Value: ${newValue is AsyncData ? newValue.value : newValue}
""");
}

void showError(Object error, [StackTrace? stackTrace]) {
  debugPrintStack(stackTrace: stackTrace, label: error.toString());
  if (navigatorKey.currentContext != null) {
    Future.delayed(
      .zero,
      () => showDialog(
        context: navigatorKey.currentContext!,
        builder: (_) => ErrorDialog(error, stackTrace),
        barrierDismissible: false,
      ),
    );
  }
}

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  LicenseRegistry.addLicense(
    () => .fromIterable([...fontLicenses, ...soundLicenses]),
  );

  FlutterError.onError = (FlutterErrorDetails details) =>
      showError(details.exception.toString(), details.stack);

  isInBackground =
      Platform.environment["FLUTTER_HEADLESS"] != null ||
      args.contains("--unifiedpush-bg");

  final accountId = await ActiveAccountController.stored();

  if (isInBackground) {
    final container = ProviderContainer(
      overrides: ActiveAccountController.background(accountId),
    );
    final actions = <Future<void>>[];
    // Nexus may have opened in this process meanwhile, like by answering a call
    final released = Completer<void>();
    late final VoidCallback unregister;
    unregister = IsolatePort.background.register((message) {
      if (CallTarget.decode(message ?? "") case final action?) {
        actions.add(
          container
              .read(CallNotificationsHelper.provider)
              .handle(action)
              .catchError(
                (Object error) => debugPrint("Couldn't handle $action: $error"),
              ),
        );
        return;
      }
      unregister();
      container.dispose();
      released.complete();
    });
    try {
      await Future.wait([
        container.read(UnifiedPushController.provider.future),
        // For call notifications' buttons that don't open Nexus, like declining
        container.read(NotificationController.provider.future),
      ]).timeout(.new(seconds: 5));
    } finally {
      final notifications = released.isCompleted
          ? null
          : container.read(CallNotificationsHelper.provider);
      await Future.any([
        // And until calls rung on Linux ring out, to show them as missed
        .delayed(.new(seconds: 10)).then((_) => notifications?.ringingOut),
        released.future,
      ]);
      if (!released.isCompleted) {
        unregister();
        await Future.wait(actions);
        exit(0);
      }
    }
  } else {
    await IsolatePort.background.send();
    await BoringWebrtc.init();

    if (isDesktopPlatform) {
      WindowManager.instance.getCurrent()
        ?..titleBarStyle = .hidden
        ..isWindowControlButtonsVisible = false
        ..minimumSize = Size.square(320).toNative();
    }

    runApp(
      AccountScope(
        initialAccountId: accountId,
        retry: (_, _) => null,
        observers: [
          // Change false to true if you want debug information on provider reloads
          // ignore: dead_code
          if (false && kDebugMode) Logger(),
        ],
        child: App(),
      ),
    );
  }
}

class const App({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => DynamicColorBuilder(
    builder: (lightDynamic, darkDynamic) => Consumer(
      builder: (context, ref, child) {
        // Flutter turns off mobile behaviour like swiping drawers open on desktop platforms, so Linux mobile pretends to be Android
        ThemeData forPlatform(ThemeData theme) =>
            ref.watch(
              SettingsController.provider.select(
                (settings) => settings.value?.linuxMobileMode ?? false,
              ),
            )
            ? theme.copyWith(platform: .android)
            : theme;

        return MaterialApp(
          navigatorKey: navigatorKey,
          debugShowCheckedModeBanner: false,
          theme: forPlatform(
            (ref
                        .watch(SettingsController.provider)
                        .maybeWhen(
                          orElse: () => lightDynamic,
                          data: (settings) =>
                              settings.useDynamicTheming ? lightDynamic : null,
                        ) ??
                    ThemeData.light().colorScheme)
                .theme,
          ),
          darkTheme: forPlatform(
            (ref
                        .watch(SettingsController.provider)
                        .maybeWhen(
                          orElse: () => darkDynamic,
                          data: (settings) =>
                              settings.useDynamicTheming ? darkDynamic : null,
                        ) ??
                    ThemeData.dark().colorScheme)
                .theme,
          ),
          themeMode: ref
              .watch(SettingsController.provider)
              .maybeWhen(
                data: (settings) => settings.theme,
                orElse: () => .system,
              ),
          home: child,
        );
      },
      child: DefaultTextHeightBehavior(
        textHeightBehavior: .new(leadingDistribution: .even),
        child: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => switch (ref.watch(
              MultiProviderController.provider(
                .new([
                  GomuksListenerController.provider,
                  UnifiedPushController.provider,
                  NotificationController.provider,
                  MemberListOpenedController.provider,
                  KeyController.provider(KeyController.roomKey),
                  KeyController.provider(KeyController.spaceKey),
                  EmojiController.provider,
                ]),
              ),
            )) {
              AsyncData(value: _) || AsyncLoading(value: _?) => Consumer(
                builder: (_, ref, _) {
                  final clientState = ref.watch(ClientStateController.provider);

                  if (clientState == null || !clientState.isInitialized) {
                    return Loading();
                  }

                  if (!clientState.isLoggedIn) {
                    return SelectServerPage();
                  } else if (!clientState.isVerified) {
                    return VerifyPage();
                  } else {
                    return ChatPage();
                  }
                },
              ),

              AsyncLoading _ => Scaffold(
                appBar: Appbar(
                  actions: .new([
                    IconButton(
                      onPressed: () => showDialog(
                        context: context,
                        builder: (_) => SettingsPage(),
                      ),
                      icon: Icon(Icons.settings),
                    ),
                  ]),
                ),
                body: Loading(),
              ),
              AsyncError(:final error, :final stackTrace) => ErrorDialog(
                error,
                stackTrace,
                provider: ClientController.provider,
              ),
            },
          ),
        ),
      ),
    ),
  );
}
