import "dart:io";

import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:collection/collection.dart";
import "package:material_adaptive_sheets/material_adaptive_sheets.dart";
import "package:nexus/widgets/common/pane.dart";
import "package:nexus/widgets/composer/subprofile_button.dart";
import "package:nexus/controllers/bot_argument_suggestions.dart";
import "package:nexus/controllers/bot_command_draft.dart";
import "package:nexus/controllers/bot_commands.dart";
import "package:nexus/controllers/composer_draft.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/helpers/extensions/refocus_after_rebuild.dart";
import "package:nexus/helpers/extensions/show_error_snack_bar.dart";
import "package:nexus/helpers/extensions/with_latest_edit.dart";
import "package:nexus/models/bot_command.dart";
import "package:nexus/models/bot_command_draft.dart";
import "package:nexus/models/composer_params.dart";
import "package:nexus/models/text_command.dart";
import "package:nexus/widgets/composer/bot_command_form.dart";
import "package:nexus/widgets/composer/bot_command_panel.dart";
import "package:nexus/widgets/emoji/emoji_picker.dart";
import "package:material_ui/material_ui.dart";
import "package:flutter/services.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:nexus/controllers/attachment.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/controllers/settings.dart";
import "package:nexus/controllers/account_data.dart";
import "package:nexus/controllers/subprofiles.dart";
import "package:nexus/models/settings.dart";
import "package:nexus/controllers/image_picker.dart";
import "package:nexus/helpers/file_dialog_helper.dart";
import "package:image_picker/image_picker.dart";
import "package:nexus/controllers/power_level.dart";
import "package:nexus/controllers/image_packs.dart";
import "package:nexus/models/content/image_pack.dart";
import "package:nexus/models/content/message.dart";
import "package:nexus/widgets/renderers/message_media.dart";
import "package:nexus/helpers/extensions/is_media.dart";
import "package:nexus/models/content/poll_start.dart";
import "package:nexus/models/image_pack.dart";
import "package:nexus/widgets/emoji/mxc_emoji.dart";
import "package:nexus/widgets/emoji/sticker_picker.dart";
import "package:nexus/widgets/composer/create_poll_sheet.dart";
import "package:nexus/widgets/location/location_picker_sheet.dart";
import "package:nexus/models/location.dart";
import "package:nexus/widgets/composer/suggestion_list.dart";
import "package:nexus/widgets/composer/overlays/emoji_overlay.dart";
import "package:nexus/widgets/composer/overlays/room_overlay.dart";
import "package:nexus/widgets/composer/overlays/user_overlay.dart";
import "package:nexus/widgets/composer/tagged_text_controller.dart";
import "package:nexus/widgets/composer/paste_files_action.dart";
import "package:pasteboard/pasteboard.dart";
import "package:path/path.dart";
import "package:path_provider/path_provider.dart";
import "package:nexus/widgets/composer/relation_preview.dart";
import "package:nexus/widgets/composer/composer_replacement.dart";
import "package:nexus/main.dart";

class const Composer(
  final String roomId, {
  required final Future<void> Function(
    String text, {
    required bool shouldMention,
  })
  onSend,
  required final Future<void> Function(
    String shortcode,
    PackImage image, {
    required bool shouldMention,
  })
  onSendSticker,
  required final Future<void> Function(
    PollStart poll, {
    required bool shouldMention,
  })
  onSendPoll,
  required final Future<void> Function(
    LocationMessageContent location, {
    required bool shouldMention,
  })
  onSendLocation,
  required final Future<void> Function(BotCommandDraft draft) onSendBotCommand,
  final String? threadRoot,
  final FocusNode? node,

  /// Whether it's a pane of its own, rather than floating over a timeline.
  final bool isPane = false,
  super.key,
}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final ComposerParams composer = (roomId: roomId, threadRoot: threadRoot);
    final draftProvider = ComposerDraftController.provider(composer);
    final draftNotifier = ref.watch(draftProvider.notifier);
    final (
      :relatedEventRowId,
      :relationType,
      :editingEvent,
      :sticker,
      :poll,
      :location,
      :textCommands,
      :textReplacements,
    ) = ref.watch(
      draftProvider.select(
        (draft) => (
          relatedEventRowId: draft.relatedEvent,
          relationType: draft.relationType,
          editingEvent: draft.isEditing ? draft.relatedEvent : null,
          sticker: draft.sticker,
          poll: draft.poll,
          location: draft.location,
          textCommands: draft.textCommands,
          textReplacements: draft.textReplacements,
        ),
      ),
    );
    final isEditing = editingEvent != null;

    final botCommandProvider = BotCommandDraftController.provider(composer);
    final attachmentProvider = AttachmentController.provider((
      composer: composer,
      editingRowId: editingEvent,
    ));
    final botCommand = ref.watch(botCommandProvider);

    final hasReplacement =
        sticker != null ||
        poll != null ||
        location != null ||
        botCommand != null;

    final controller = useMemoized(
      () => TaggedTextController.fromMarkdown(ref.read(draftProvider).text),
      [composer, editingEvent, hasReplacement, textReplacements],
    );
    useEffect(
      // After the frame, as the TextField still uses it until then
      () =>
          () => WidgetsBinding.instance.addPostFrameCallback(
            (_) => controller.dispose(),
          ),
      [controller],
    );

    final suggestionKeyHandler = useRef<SuggestionKeyHandler?>(null);
    final shouldMention = ref.watch(
      SettingsController.provider.select(
        (settings) => settings.value?.mentionOnReply ?? true,
      ),
    );
    final canSendStickers =
        ref.watch(
          PowerLevelController.provider(
            .new(eventType: .sticker, roomId: roomId),
          ),
        ) &&
        (ref
                .watch(ImagePacksController.provider(roomId))
                .value
                ?.any((pack) => pack.stickers.isNotEmpty) ??
            false);
    final canSendPolls = ref.watch(
      PowerLevelController.provider(
        .new(eventType: .pollStart, roomId: roomId),
      ),
    );
    final relatedEvent = relatedEventRowId == null
        ? null
        : ref.watch(
            RoomsController.provider.select(
              (rooms) => rooms[roomId]?.withLatestEdit(relatedEventRowId),
            ),
          );

    void dismiss() {
      draftNotifier.dismiss();
      // Ending an edit replaces the text field
      if (isEditing && (node?.hasFocus ?? false)) node?.refocusAfterRebuild();
    }

    final sinceTypingSent = useMemoized(Stopwatch.new);
    final client = ref.watch(ClientController.provider.notifier);

    void stopTyping() {
      if (!sinceTypingSent.isRunning) return;
      sinceTypingSent
        ..stop()
        ..reset();
      client.setTyping(roomId, .zero).ignore();
    }

    // Stops typing in the previous room, or the message before an edit
    useEffect(() => stopTyping, [controller]);

    void onTextChanged() {
      final text = controller.markdown;
      final draft = ref.read(draftProvider);
      if (text == draft.text ||
          (draft.isEditing ? draft.relatedEvent : null) != editingEvent) {
        return;
      }

      draftNotifier.update((draft) => draft.copyWith(text: text));

      final shouldSend =
          ref.read(SettingsController.provider).value?.typingIndicators ==
          .showAndSend;

      if (!shouldSend || controller.text.isEmpty) return stopTyping();

      if (sinceTypingSent.isRunning &&
          sinceTypingSent.elapsed < const .new(seconds: 5)) {
        return;
      }

      sinceTypingSent
        ..reset()
        ..start();
      client.setTyping(roomId, const .new(seconds: 10)).ignore();
    }

    useEffect(() {
      controller.addListener(onTextChanged);
      return () => controller.removeListener(onTextChanged);
    }, [controller]);

    final search = useListenableSelector(controller, () => controller.search);

    final attachment = ref.watch(attachmentProvider);

    Future<void> attach(Future<XFile?> pick) async {
      if (await pick case final file?) {
        await ref.read(attachmentProvider.notifier).add(file);
      }
    }

    /// Attaches [bytes] as a file called [filename], e.g. for pasted images.
    Future<void> attachBytes(Uint8List bytes, String filename) async {
      // A new directory each time, so files with the same name don't clash
      final directory = await (await getTemporaryDirectory()).createTemp(
        "attachment",
      );
      final file = await File(join(directory.path, filename))
          .writeAsBytes(bytes);

      await ref.read(attachmentProvider.notifier).add(.new(file.path));
    }

    /// Attaches the first file on the clipboard, or the image on it if there
    /// are no files. Returns whether there was either, so that text can be
    /// pasted otherwise.
    Future<bool> pasteFiles() async {
      // Only one attachment is supported at a time
      if (attachment != null) return false;

      // Failing to read the clipboard counts as it being empty, so that text
      // can still be pasted
      final files = await Pasteboard.files().onError((_, _) => const []);
      if (files.firstOrNull case final path?) {
        ref
            .read(attachmentProvider.notifier)
            .add(.new(path))
            .onError(showError);
        return true;
      }

      if (await Pasteboard.image.onError((_, _) => null) case final image?) {
        attachBytes(image, "image.png").onError(showError);
        return true;
      }

      return false;
    }

    // Bot commands can't follow text commands, which gomuks sends as text
    final botCommands =
        isEditing ||
            hasReplacement ||
            attachment != null ||
            textCommands.isNotEmpty
        ? const IList<BotCommand>.empty()
        : ref.watch(BotCommandsController.provider(roomId)).value ??
              const .empty();

    final availableTextCommands = hasReplacement || attachment != null
        ? const IList<TextCommand>.empty()
        : TextCommand.values
              .where((command) => !textCommands.contains(command))
              .toIList();

    void setTextCommands(IList<TextCommand> commands) =>
        draftNotifier.update((draft) => draft.copyWith(textCommands: commands));

    void pickTextCommand(TextCommand command) {
      setTextCommands(command.addTo(textCommands));
      controller.text = "";
      node?.requestFocus();
    }

    void removeTextCommand(TextCommand command) {
      setTextCommands(textCommands.remove(command));
      node?.requestFocus();
    }

    /// Turns text commands typed at the start, like "/me ", into chips.
    /// Returns whether there were any.
    bool pickTypedTextCommands(String text) {
      if (availableTextCommands.isEmpty) return false;
      final parsed = TextCommand.parse(text, textCommands);
      if (parsed.text == text) return false;

      setTextCommands(parsed.commands);
      final removed = text.length - parsed.text.length;
      controller.value = .new(
        text: parsed.text,
        selection: .collapsed(
          offset: (controller.selection.baseOffset - removed).clamp(
            0,
            parsed.text.length,
          ),
        ),
      );
      return true;
    }

    void pickBotCommand(BotCommand command) {
      ref
          .read(botCommandProvider.notifier)
          .start(command, text: command.argumentsIn(controller.text) ?? "");
      controller.text = "";
    }

    BotCommand? typedBotCommand(String text) => switch (botCommands
        .where((command) => command.argumentsIn(text) != null)
        .sortedBy<num>((command) => -command.prefix.length)) {
      [final command, final other, ...] when command.prefix == other.prefix =>
        null,
      [final command, ...] => command,
      [] => null,
    };

    void pickTypedCommand(String text) {
      if (pickTypedTextCommands(text)) return;
      if (botCommands.any((command) => command.prefix.startsWith(text))) return;
      if (typedBotCommand(text) case final command?) pickBotCommand(command);
    }

    void removeBotCommand({required bool keepText}) {
      // The text field gets a new controller from the draft once it's back
      if (botCommand?.command.prefix case final prefix? when keepText) {
        draftNotifier.update((draft) => draft.copyWith(text: prefix));
      }
      ref.read(botCommandProvider.notifier).clear();
      // The text field replaces the command form
      node?.refocusAfterRebuild();
    }

    void send() {
      if (hasReplacement) {
        if (botCommand != null) {
          if (ref
              .read(
                BotArgumentSuggestionsController.provider(composer).notifier,
              )
              .pickTop()) {
            return;
          }
          if (botCommand.missing.firstOrNull case final next?
              when next.key != botCommand.focused &&
                  !botCommand.errors.containsKey(botCommand.focused)) {
            ref.read(botCommandProvider.notifier).focus(next.key);
            return;
          }
          if (botCommand.problem case final problem?) {
            ScaffoldMessenger.of(context).showErrorSnackBar(problem);
            ref.read(botCommandProvider.notifier).focusNext();
            return;
          }
        }

        if (sticker case (final shortcode, final image)?) {
          onSendSticker(shortcode, image, shouldMention: shouldMention);
        } else if (poll case final draft?) {
          onSendPoll(draft, shouldMention: shouldMention);
        } else if (location case final draft?) {
          onSendLocation(draft, shouldMention: shouldMention);
        } else if (botCommand != null) {
          onSendBotCommand(botCommand);
        }
        dismiss();
        // The draft is kept, so it can still be sent after the replacement
        draftNotifier.update(
          (draft) => draft.copyWith(sticker: null, poll: null, location: null),
        );
        ref.read(botCommandProvider.notifier).clear();
        // Once the text field is back
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => node?.requestFocus(),
        );
        return;
      }

      // In the order the command panel shows them
      if (typedBotCommand(controller.text) case final command?) {
        return pickBotCommand(command);
      }
      if (availableTextCommands.firstWhereOrNull(
            (command) => command.completes(controller.text),
          )
          case final command?) {
        return pickTextCommand(command);
      }
      if (botCommands.firstWhereOrNull(
            (command) => command.completes(controller.text),
          )
          case final command?) {
        return pickBotCommand(command);
      }

      if (controller.value.text.isEmpty && attachment == null ||
          attachment != null && attachment.$2 == null) {
        return;
      }
      final subprofiles = ref.read(SubprofilesController.provider(roomId));
      final match = subprofiles.triggerMatch(controller.text);
      void switchSubprofile(String id) {
        if (id == subprofiles.current?.id) return;
        ref
            .read(AccountDataController.provider.notifier)
            .setRoomProfile(roomId, id)
            .onError(showError);
      }

      // A trigger on its own would send an empty message, so it switches to
      // its subprofile instead
      if (match != null && match.body.trim().isEmpty && attachment == null) {
        switchSubprofile(match.profile.id);
        controller.text = "";
        return;
      }

      // gomuks sends this message as the triggered subprofile itself, this
      // keeps sending as it afterwards
      if (ref.read(SettingsController.provider).value
          case Settings(subprofiles: true, latchSubprofiles: true)
          when match != null) {
        switchSubprofile(match.profile.id);
      }

      onSend(
        "${TextCommand.prefixOf(textCommands)}${controller.markdown}",
        shouldMention: shouldMention,
      );

      // Before dismissing, which restores the draft from before an edit
      controller.text = "";
      setTextCommands(const .empty());
      dismiss();
    }

    KeyEventResult sendOnEnter(FocusNode _, KeyEvent event) {
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.enter &&
          !HardwareKeyboard.instance.isShiftPressed) {
        send();
        return .handled;
      }

      return .ignored;
    }

    KeyEventResult onTextFieldKeyEvent(FocusNode node, KeyEvent event) {
      if (event is KeyDownEvent && event.logicalKey == .escape) {
        // Closes the suggestions first, then the reply or edit
        suggestionKeyHandler.value == null
            ? dismiss()
            : controller.dismissSearch();
        return .handled;
      }
      if (suggestionKeyHandler.value?.call(event) == .handled) return .handled;

      if (textCommands.lastOrNull case final command?
          when event is KeyDownEvent &&
              event.logicalKey == .backspace &&
              controller.selection.isCollapsed &&
              controller.selection.baseOffset == 0) {
        setTextCommands(textCommands.removeLast());
        if (controller.text.isEmpty) {
          controller.value = .new(
            text: command.prefix,
            selection: .collapsed(offset: command.prefix.length),
          );
        }
        return .handled;
      }

      return sendOnEnter(node, event);
    }

    void pickTag(String markdown, int start) {
      controller.insert(markdown, from: start);
      node?.requestFocus();
    }

    final canSend = ref.watch(
      PowerLevelController.provider(.new(eventType: .message, roomId: roomId)),
    );
    final emojiButton = IconButton(
      onPressed: hasReplacement
          ? null
          : () => context.showAdaptiveSheet(
              (context) => EmojiPicker(
                roomId: roomId,
                onSelection: (value, {shortcode, description}) {
                  Navigator.of(context).pop();
                  controller.insert(
                    shortcode == null
                        ? value
                        : ImagePack.emojiMarkdown(
                            shortcode,
                            value,
                            description: description,
                          ),
                  );
                  node?.requestFocus();
                },
              ),
            ),
      icon: Icon(Icons.emoji_emotions),
      tooltip: "Insert emoji",
    );
    final addButton = AdaptiveMenuButton(
      tooltip: "Add media",
      enabled: attachment == null && !hasReplacement,
      itemBuilder: (context) => <PopupMenuItem>[
        for (final (source, title, icon) in [
          if (Platform.isAndroid || Platform.isIOS)
            (ImageSource.camera, "Camera", Icons.add_a_photo),
          (ImageSource.gallery, "Gallery", Icons.add_photo_alternate),
        ])
          .new(
            child: ListTile(title: Text(title), leading: Icon(icon)),
            onTap: () => attach(
              source == .gallery
                  ? ref.read(FileDialogHelper.provider).pickFile(images: true)
                  : ref
                        .read(ImagePickerController.provider)
                        .pickImage(source: source),
            ).onError(showError),
          ),
        .new(
          onTap: () =>
              attach(ref.read(FileDialogHelper.provider).pickFile())
                  .onError(showError),
          child: ListTile(
            title: Text("Files"),
            leading: Icon(Icons.attachment),
          ),
        ),
        if (canSendStickers)
          .new(
            // Stickers can't replace messages
            enabled: !isEditing,
            onTap: () => context.showAdaptiveSheet(
              (context) => StickerPicker(
                roomId: roomId,
                onSelection: (shortcode, image) {
                  Navigator.of(context).pop();
                  draftNotifier.update(
                    (draft) => draft.copyWith(sticker: (shortcode, image)),
                  );
                },
              ),
            ),
            child: ListTile(
              title: Text("Sticker"),
              leading: Icon(Icons.sticky_note_2),
            ),
          ),
        if (canSendPolls)
          .new(
            enabled: !isEditing,
            onTap: () => context.showAdaptiveSheet(
              (context) => CreatePollSheet(
                onCreate: (created) {
                  Navigator.of(context).pop();
                  draftNotifier.update(
                    (draft) => draft.copyWith(poll: created),
                  );
                },
              ),
            ),
            child: ListTile(title: Text("Poll"), leading: Icon(Icons.poll)),
          ),
        .new(
          enabled: !isEditing,
          onTap: () => context.showAdaptiveSheet(
            enableDrag: false,
            (context) => LocationPickerSheet(
              onPick: (picked) {
                Navigator.of(context).pop();
                draftNotifier.update(
                  (draft) => draft.copyWith(location: picked),
                );
              },
            ),
          ),
          child: ListTile(
            title: Text("Location"),
            leading: Icon(Icons.location_on),
          ),
        ),
      ],
      icon: Icon(Icons.add),
    );
    final sendIfReady = attachment != null && attachment.$2 == null
        ? null
        : send;
    final sendButton = isPane
        ? IconButton.filled(
            style: const ButtonStyle(
              sizeVariant: .small,
              fixedSize: WidgetStatePropertyAll(.square(48)),
            ),
            onPressed: sendIfReady,
            icon: Icon(Icons.send),
            tooltip: "Send message",
          )
        : IconButton(
            onPressed: sendIfReady,
            icon: Icon(Icons.send),
            tooltip: "Send message",
          );
    return TextFieldTapRegion(
      child: Padding(
        padding: isPane ? .zero : const .all(12),
        child: Column(
          children: [
            if (attachment != null)
              Card(
                margin: .only(bottom: 8),
                child: Column(
                  children: [
                    ListTile(
                      leading: switch (attachment.$2) {
                        null => SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(),
                        ),
                        ImageMessageContent() => Icon(Icons.image),
                        VideoMessageContent() => Icon(Icons.movie),
                        AudioMessageContent() => Icon(Icons.audiotrack),
                        _ => Icon(Icons.file_copy),
                      },
                      title: Text(attachment.$1),
                      trailing: Row(
                        mainAxisSize: .min,
                        children: [
                          if (attachment.$2
                              case ImageMessageContent(:final spoiler) ||
                                  VideoMessageContent(:final spoiler) ||
                                  AudioMessageContent(:final spoiler))
                            IconButton(
                              tooltip: spoiler == true
                                  ? "Remove spoiler"
                                  : "Mark as spoiler",
                              isSelected: spoiler == true,
                              onPressed: () => ref
                                  .read(attachmentProvider.notifier)
                                  .setSpoiler(spoiler: spoiler != true),
                              icon: Icon(Icons.visibility_outlined),
                              selectedIcon: Icon(Icons.visibility_off),
                            ),
                          IconButton(
                            onPressed: () => ref.invalidate(attachmentProvider),
                            icon: Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                    AnimatedSize(
                      duration: Durations.short4,
                      alignment: .topCenter,
                      child: switch (attachment.$2) {
                        ImageMessageContent(
                          spoiler: true,
                          :final spoilerReason,
                        ) ||
                        VideoMessageContent(
                          spoiler: true,
                          :final spoilerReason,
                        ) ||
                        AudioMessageContent(
                          spoiler: true,
                          :final spoilerReason,
                        ) => Padding(
                          padding: EdgeInsets.all(12).copyWith(top: 0),
                          child: TextFormField(
                            initialValue: spoilerReason,
                            keyboardType: .multiline,
                            maxLines: null,
                            decoration: InputDecoration(
                              labelText: "Spoiler reason (optional)",
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            onChanged: (reason) => ref
                                .read(attachmentProvider.notifier)
                                .setSpoiler(spoiler: true, reason: reason),
                          ),
                        ),
                        _ => SizedBox(width: .infinity),
                      },
                    ),
                    AnimatedSize(
                      duration: Durations.short4,
                      alignment: .topCenter,
                      child: switch (attachment.$2) {
                        final content?
                            when content is! FileMessageContent &&
                                content.isMedia =>
                          Padding(
                            padding: EdgeInsets.all(12).copyWith(top: 0),
                            child: Align(
                              alignment: .centerLeft,
                              child: ConstrainedBox(
                                constraints: .loose(.square(300)),
                                child: MessageMedia(content),
                              ),
                            ),
                          ),
                        _ => SizedBox(width: .infinity),
                      },
                    ),
                  ],
                ),
              ),
            AnimatedSize(
              duration: Durations.short4,
              alignment: .bottomCenter,
              child: switch (search) {
                _ when hasReplacement => SizedBox(width: .infinity),
                (trigger: "@", :final query, :final start) => UserOverlay(
                  query,
                  roomId: roomId,
                  keyHandler: suggestionKeyHandler,
                  onPick: (markdown) => pickTag(markdown, start),
                ),
                (trigger: "#", :final query, :final start) => RoomOverlay(
                  query,
                  keyHandler: suggestionKeyHandler,
                  onPick: (markdown) => pickTag(markdown, start),
                ),
                (trigger: ":", :final query, :final start) => EmojiOverlay(
                  query,
                  roomId: roomId,
                  keyHandler: suggestionKeyHandler,
                  onPick: (markdown) => pickTag(markdown, start),
                ),
                _ => SizedBox(width: .infinity),
              },
            ),
            AnimatedSize(
              duration: Durations.short4,
              alignment: .bottomCenter,
              child: BotCommandPanel(
                composer,
                commands: botCommands,
                textCommands: availableTextCommands,
                controller: controller,
                onPick: pickBotCommand,
                onPickText: pickTextCommand,
                keyHandler: suggestionKeyHandler,
              ),
            ),
            Row(
              crossAxisAlignment: .end,
              spacing: 8,
              children: [
                if (isPane && canSend)
                  IconButtonTheme(
                    data: .new(
                      variant: IconButtonTheme.of(context).variant,
                      style: ButtonStyle(
                        sizeVariant: .small,
                        fixedSize: const WidgetStatePropertyAll(.square(48)),
                        backgroundColor: WidgetStatePropertyAll(
                          theme.colorScheme.surfaceContainerHighest,
                        ),
                        foregroundColor: WidgetStatePropertyAll(
                          theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    child: Row(spacing: 8, children: [addButton, emojiButton]),
                  ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: .all(.circular(isPane ? Pane.radius : 24)),
                    child: Column(
                      children: [
                        RelationPreview(
                          relatedEvent,
                          shouldMention: shouldMention,
                          toggleShouldMention: () => ref
                              .read(SettingsController.provider.future)
                              .then(
                                (settings) => ref
                                    .read(SettingsController.provider.notifier)
                                    .set(
                                      settings.copyWith(
                                        mentionOnReply: !shouldMention,
                                      ),
                                    ),
                              )
                              .onError(showError),
                          relationType: relationType,
                          onDismiss: dismiss,
                        ),
                        Container(
                          color: theme.colorScheme.surfaceContainerHighest,
                          constraints: BoxConstraints(
                            minHeight: isPane ? 48 : 0,
                          ),
                          child: Row(
                            mainAxisAlignment: .center,
                            children: canSend
                                ? [
                                    SubprofileButton(
                                      roomId,
                                      controller: controller,
                                    ),
                                    if (!isPane) emojiButton,
                                    if (!isPane) addButton,
                                    // Clear of the rounder corner as a pane
                                    SizedBox(width: isPane ? 16 : 8),
                                    Expanded(
                                      child: AnimatedSize(
                                        duration: Durations.short4,
                                        alignment: .bottomCenter,
                                        child: switch ((
                                          sticker,
                                          poll,
                                          location,
                                          botCommand,
                                        )) {
                                          (_, final draft?, _, _) =>
                                            ComposerReplacement(
                                              removeTooltip: "Remove poll",
                                              onRemove: () {
                                                draftNotifier.update(
                                                  (draft) => draft.copyWith(
                                                    poll: null,
                                                  ),
                                                );
                                                node?.requestFocus();
                                              },
                                              onKeyEvent: sendOnEnter,
                                              ListTile(
                                                leading: Icon(
                                                  Icons.poll,
                                                  color:
                                                      theme.colorScheme.primary,
                                                ),
                                                title: Text(draft.question),
                                                subtitle: Text(
                                                  draft.answers
                                                      .map(
                                                        (answer) => answer.text,
                                                      )
                                                      .join(" · "),
                                                  maxLines: 1,
                                                  overflow: .ellipsis,
                                                ),
                                              ),
                                            ),
                                          (
                                            (final shortcode, final image)?,
                                            _,
                                            _,
                                            _,
                                          ) =>
                                            ComposerReplacement(
                                              removeTooltip: "Remove sticker",
                                              onRemove: () {
                                                draftNotifier.update(
                                                  (draft) => draft.copyWith(
                                                    sticker: null,
                                                  ),
                                                );
                                                node?.requestFocus();
                                              },
                                              onKeyEvent: sendOnEnter,
                                              Align(
                                                alignment: .centerLeft,
                                                child: ConstrainedBox(
                                                  constraints: .loose(
                                                    .square(128),
                                                  ),
                                                  child: MxcEmoji(
                                                    image.url,
                                                    label:
                                                        image.body ?? shortcode,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          (_, _, final draft?, _) =>
                                            ComposerReplacement(
                                              removeTooltip: "Remove location",
                                              onRemove: () {
                                                draftNotifier.update(
                                                  (draft) => draft.copyWith(
                                                    location: null,
                                                  ),
                                                );
                                                node?.requestFocus();
                                              },
                                              onKeyEvent: sendOnEnter,
                                              ListTile(
                                                leading: Icon(
                                                  draft.assetType == .pin
                                                      ? Icons.location_pin
                                                      : Icons.my_location,
                                                  color:
                                                      theme.colorScheme.primary,
                                                ),
                                                title: Text(
                                                  draft.description ??
                                                      (draft.assetType == .pin
                                                          ? "Location"
                                                          : "My location"),
                                                ),
                                                subtitle: Text(
                                                  draft.point?.formatted ??
                                                      draft.geoUri.toString(),
                                                  maxLines: 1,
                                                  overflow: .ellipsis,
                                                ),
                                              ),
                                            ),
                                          (_, _, _, final draft?) =>
                                            ComposerReplacement(
                                              removeTooltip: "Remove command",
                                              onRemove: () => removeBotCommand(
                                                keepText: false,
                                              ),
                                              onKeyEvent: (node, event) =>
                                                  suggestionKeyHandler.value
                                                          ?.call(event) ==
                                                      .handled
                                                  ? .handled
                                                  : sendOnEnter(node, event),
                                              BotCommandForm(
                                                draft,
                                                key: ValueKey(draft.command),
                                                onSubmit: send,
                                                onRemove: () =>
                                                    removeBotCommand(
                                                      keepText: true,
                                                    ),
                                              ),
                                            ),
                                          (null, null, null, null) => Focus(
                                            onKeyEvent: onTextFieldKeyEvent,
                                            // Overrides the keyboard shortcut for pasting
                                            child: Actions(
                                              actions: {
                                                PasteTextIntent:
                                                    PasteFilesAction(
                                                      pasteFiles,
                                                    ),
                                              },
                                              child: Row(
                                                spacing: 4,
                                                children: [
                                                  ...textCommands.map(
                                                    (command) => InputChip(
                                                      label: Text(
                                                        command.prefix,
                                                      ),
                                                      tooltip:
                                                          command.description,
                                                      visualDensity: .compact,
                                                      materialTapTargetSize:
                                                          .shrinkWrap,
                                                      onDeleted: () =>
                                                          removeTextCommand(
                                                            command,
                                                          ),
                                                    ),
                                                  ),
                                                  Expanded(
                                                    child: TextField(
                                                      maxLines: 12,
                                                      minLines: 1,
                                                      textCapitalization:
                                                          .sentences,
                                                      onChanged:
                                                          pickTypedCommand,
                                                      autofocus:
                                                          (Platform.isLinux ||
                                                          Platform.isMacOS ||
                                                          Platform.isWindows),
                                                      decoration: .new(
                                                        hintText: "Your message here...",
                                                        border: .none,
                                                        // Fits in the field as a pane
                                                        isDense: isPane,
                                                        contentPadding: isPane
                                                            ? const .symmetric(
                                                                vertical: 12,
                                                              )
                                                            : null,
                                                      ),
                                                      controller: controller,
                                                      focusNode: node,
                                                      // Touch taps outside don't unfocus on mobile by default
                                                      onTapOutside: (_) =>
                                                          node?.unfocus(),
                                                      // The toolbar's paste button doesn't use the shortcut's action, so replace it too
                                                      contextMenuBuilder: (_, editableText) => AdaptiveTextSelectionToolbar.buttonItems(
                                                        anchors: editableText
                                                            .contextMenuAnchors,
                                                        buttonItems: editableText
                                                            .contextMenuButtonItems
                                                            .map(
                                                              (item) =>
                                                                  item.type ==
                                                                      .paste
                                                                  ? item.copyWith(
                                                                      onPressed: () async {
                                                                        editableText
                                                                            .hideToolbar();
                                                                        if (!await pasteFiles()) {
                                                                          item.onPressed
                                                                              ?.call();
                                                                        }
                                                                      },
                                                                    )
                                                                  : item,
                                                            )
                                                            .toList(),
                                                      ),
                                                      // Images pasted from Android keyboards' clipboards are inserted as content
                                                      contentInsertionConfiguration: .new(
                                                        onContentInserted: (content) {
                                                          if (attachment !=
                                                              null) {
                                                            return;
                                                          }

                                                          if (content.data
                                                              case final data?) {
                                                            attachBytes(
                                                              data,
                                                              "image.${content.mimeType.split("/").last}",
                                                            ).onError(
                                                              showError,
                                                            );
                                                          }
                                                        },
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        },
                                      ),
                                    ),
                                    if (!isPane) sendButton,
                                  ]
                                : [
                                    Expanded(
                                      child: Padding(
                                        padding: .symmetric(
                                          horizontal: 8,
                                          vertical: 12,
                                        ),
                                        child: Text(
                                          "You don't have permission to send messages in this room...",
                                        ),
                                      ),
                                    ),
                                  ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (isPane && canSend) sendButton,
              ],
            ),
          ],
        ),
      ),
    );
  }
}
