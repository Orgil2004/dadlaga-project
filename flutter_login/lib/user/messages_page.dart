import 'package:flutter/material.dart';

import 'shared_widgets.dart';
import 'workspace.dart';

class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key, required this.workspace, this.conversationId});
  final UserWorkspace workspace;
  final String? conversationId;

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  final composer = TextEditingController();
  String? selectedId;
  bool sending = false;

  @override
  void initState() {
    super.initState();
    selectedId = widget.conversationId;
  }

  @override
  void didUpdateWidget(covariant MessagesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.conversationId != oldWidget.conversationId) {
      selectedId = widget.conversationId;
      composer.clear();
    }
  }

  @override
  void dispose() {
    composer.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (sending || selectedId == null || composer.text.trim().isEmpty) return;
    final text = composer.text;
    final id = selectedId!;
    setState(() => sending = true);
    await widget.workspace.addMessage(id, text);
    if (!mounted) return;
    setState(() => sending = false);
    if (widget.workspace.storageError != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(widget.workspace.storageError!)));
    } else if (selectedId == id && composer.text == text) {
      composer.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final conversations = widget.workspace.conversations;
    final selected = conversations
        .where((chat) => chat.id == selectedId)
        .firstOrNull;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageHeading(
            'Мессеж',
            'Зарын талаар шууд харилцаарай. Шинэ мессеж 10 секунд тутамд шинэчлэгдэнэ.',
          ),
          if (conversations.isEmpty)
            const Expanded(
              child: EmptyState(
                icon: Icons.chat_bubble_outline,
                title: 'Харилцан яриа алга',
                subtitle:
                    'Зарын дэлгэрэнгүйгээс «Мессеж бичих» товчийг дараарай.',
              ),
            )
          else
            Expanded(
              child: Column(
                children: [
                  DropdownButtonFormField<String>(
                    key: ValueKey(selected?.id),
                    initialValue: selected?.id,
                    decoration: const InputDecoration(
                      labelText: 'Харилцан яриа',
                      prefixIcon: Icon(Icons.forum_outlined),
                    ),
                    isExpanded: true,
                    items: [
                      for (final chat in conversations)
                        DropdownMenuItem(
                          value: chat.id,
                          child: Text(
                            '${chat.otherName} · ${chat.listing.title}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() {
                      selectedId = value;
                      composer.clear();
                    }),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: selected == null
                        ? const EmptyState(
                            icon: Icons.forum_outlined,
                            title: 'Харилцан яриагаа сонгоно уу',
                            subtitle: 'Дээрх жагсаалтаас сонгоорой.',
                          )
                        : selected.messages.isEmpty
                        ? const EmptyState(
                            icon: Icons.edit_note,
                            title: 'Мессежээ бичээрэй',
                            subtitle: 'Зарын талаар асууж, тохиролцоорой.',
                          )
                        : ListView.builder(
                            reverse: true,
                            itemCount: selected.messages.length,
                            itemBuilder: (context, index) {
                              final message =
                                  selected.messages[selected.messages.length -
                                      1 -
                                      index];
                              final time = TimeOfDay.fromDateTime(
                                message.createdAt.toLocal(),
                              ).format(context);
                              return Align(
                                alignment: message.isMine
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    maxWidth: 520,
                                  ),
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: message.isMine
                                        ? Colors.indigo.shade50
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(message.text),
                                      const SizedBox(height: 6),
                                      Text(
                                        '${message.sender} · $time',
                                        style: const TextStyle(
                                          color: Colors.blueGrey,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  if (selected != null)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: composer,
                            minLines: 1,
                            maxLines: 3,
                            maxLength: 2000,
                            decoration: const InputDecoration(
                              hintText: 'Мессеж бичих…',
                              counterText: '',
                            ),
                            onSubmitted: (_) => send(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          tooltip: 'Мессеж илгээх',
                          onPressed: sending ? null : send,
                          icon: const Icon(Icons.send),
                        ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
