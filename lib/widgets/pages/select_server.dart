import "package:app_links/app_links.dart";
import "package:material_ui/material_ui.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:flutter_svg/flutter_svg.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:nexus/controllers/auth_url.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/controllers/client_id.dart";
import "package:nexus/helpers/extensions/show_error_snack_bar.dart";
import "package:nexus/helpers/launch_helper.dart";
import "package:nexus/main.dart";
import "package:nexus/models/gomuks_exception.dart";
import "package:nexus/models/homeserver.dart";
import "package:nexus/models/oauth_auth_code_response.dart";
import "package:nexus/widgets/pages/settings.dart";
import "package:nexus/widgets/common/account_switcher.dart";
import "package:nexus/widgets/common/appbar.dart";
import "package:nexus/widgets/common/section_header.dart";

class const SelectServerPage({super.key}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    final launch = ref.read(LaunchHelper.provider).launchUrl;

    final isLoading = useState(false);
    final homeserverUrl = useTextEditingController();

    Future<void> setHomeserver(Uri? newHomeserver) async {
      if (newHomeserver == null) {
        ScaffoldMessenger.of(context).showErrorSnackBar(
          "Failed to parse homeserver URL. Are you sure you typed it correctly?",
        );
      }
      isLoading.value = true;

      try {
        if (newHomeserver?.hasScheme == false) {
          newHomeserver = .https(newHomeserver!.path);
        }

        final newUrl = await ref
            .read(ClientController.provider.notifier)
            .discoverHomeserver(newHomeserver!);

        if (context.mounted) {
          Future<void> tryLogin(Uri url) async {
            final OAuthAuthCodeResponse codeResponse;
            try {
              codeResponse = await ref.read(
                AuthUrlController.provider(url).future,
              );
            } on GomuksException catch (error) {
              if (error.errorCode != "M_UNRECOGNIZED") rethrow;
              if (context.mounted) {
                ScaffoldMessenger.of(context).showErrorSnackBar(
                  "${url.host} doesn't support OAuth login, which Nexus requires. Try a different homeserver, or ask your homeserver's admin to enable OAuth.",
                );
              }
              return;
            }

            if (!context.mounted) return;

            await ref.read(LaunchHelper.provider).launchUrl(codeResponse.url);

            AppLinks().uriLinkStream.listen((encodedUri) async {
              final state = encodedUri.queryParameters["state"];
              if (state != codeResponse.state) return;
              isLoading.value = true;

              try {
                final code = encodedUri.queryParameters["code"];

                if (code != null && context.mounted) {
                  await ref
                      .read(ClientController.provider.notifier)
                      .exchangeToken(
                        .new(
                          homeserverUrl: url,
                          codeVerifier: codeResponse.codeVerifier,
                          redirectUri: .new(
                            scheme: "nexus.federated.nexus",
                            path: "/",
                          ),
                          code: code,
                          clientId: await ref.read(
                            ClientIdController.provider(url).future,
                          ),
                        ),
                      );
                }
              } catch (error, stackTrace) {
                showError(error, stackTrace);
                rethrow;
              } finally {
                isLoading.value = false;
              }
            });
          }

          if (newUrl == null) {
            ScaffoldMessenger.of(context).showErrorSnackBar(
              "Homeserver verification failed.",
              action: (
                label: "Attempt log in anyways",
                onPressed: () => tryLogin(newHomeserver!).onError(showError),
              ),
            );
          } else {
            await tryLogin(newUrl);
          }
        }
      } catch (error, stackTrace) {
        showError(error, stackTrace);
        rethrow;
      } finally {
        isLoading.value = false;
      }
    }

    return Scaffold(
      appBar: Appbar(
        actions: .new([
          const AccountSwitcher(onlyWithOthers: true),
          IconButton(
            onPressed: () =>
                showDialog(context: context, builder: (_) => SettingsPage()),
            tooltip: "Open settings",
            icon: Icon(Icons.settings),
          ),
        ]),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: .new(maxWidth: 600),
            child: ListView(
              padding: .symmetric(vertical: 8, horizontal: 12),
              children: [
                Row(
                  spacing: 12,
                  children: [
                    SvgPicture.asset("assets/bundled/icon.svg", width: 128),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: .start,
                        children: [
                          Text("Nexus", style: theme.textTheme.displayMedium),
                          Text(
                            "A Simple Matrix Client",
                            style: theme.textTheme.titleLarge,
                            overflow: .ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Padding(padding: .symmetric(vertical: 12), child: Divider()),
                const SectionHeader(
                  "Enter a homeserver domain:",
                  padding: .fromLTRB(4, 8, 4, 8),
                ),
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: TextField(
                        textInputAction: .done,
                        autofocus: true,
                        keyboardType: .url,
                        onSubmitted: (text) => setHomeserver(.tryParse(text)),
                        controller: homeserverUrl,
                        decoration: .new(
                          labelText: "Homeserver URL",
                          hintText: "matrix.org",
                        ),
                      ),
                    ),
                    IconButton.filled(
                      tooltip: "Confirm homeserver choice",
                      onPressed: isLoading.value
                          ? null
                          : () => setHomeserver(.tryParse(homeserverUrl.text)),
                      icon: Icon(Icons.check),
                    ),
                  ],
                ),
                const SectionHeader(
                  "Or, choose from some popular homeservers:",
                  padding: .fromLTRB(4, 16, 4, 8),
                ),
                ...(<Homeserver>[
                  .new(
                    name: "Matrix.org",
                    description: "The Matrix.org Foundation offers the matrix.org homeserver as an easy entry point for anyone wanting to try out Matrix.",
                    url: .https("matrix.org"),
                    icon: SvgPicture.asset(
                      "assets/bundled/matrix.svg",
                      colorFilter: .mode(theme.colorScheme.onSurface, .srcIn),
                    ),
                  ),
                  .new(
                    name: "Federated Nexus",
                    description: "Federated Nexus is a community resource hosting multiple FOSS (especially federated) services, including Matrix and Forgejo. By the same developers who made Nexus client.",
                    url: .https("federated.nexus"),
                    icon: SvgPicture.asset(
                      "assets/bundled/federated_nexus.svg",
                    ),
                  ),
                  // TODO: Add back unredacted when they have MAS, find where new favicon is
                  // .new(
                  //   name: "Unredacted",
                  //   description: "Unredacted is a 501(c)(3) non-profit organization that builds Internet infrastructure and services to help people evade censorship and protect their right to privacy.",
                  //   url: .https("unredacted.org", "services/si/matrix"),
                  //   icon: Image.network("https://unredacted.org/favicon.ico"),
                  // ),
                ].map(
                  (homeserver) => Card(
                    clipBehavior: .antiAlias,
                    child: ListTile(
                      enabled: !isLoading.value,
                      title: Text(homeserver.name),
                      leading: SizedBox.square(
                        dimension: 32,
                        child: homeserver.icon,
                      ),
                      subtitle: Text(homeserver.description),
                      onTap: isLoading.value
                          ? null
                          : () => setHomeserver(homeserver.url),
                      trailing: IconButton(
                        tooltip: "Launch homeserver info page",
                        onPressed: () => launch(homeserver.url),
                        icon: Icon(Icons.info_outline),
                      ),
                    ),
                  ),
                )),

                TextButton(
                  onPressed: () => launch(.https("servers.joinmatrix.org")),
                  child: Text("See more homeservers..."),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
