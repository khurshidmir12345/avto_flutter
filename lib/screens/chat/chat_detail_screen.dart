import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:record/record.dart';

import '../../models/chat_elon_model.dart';
import '../../models/conversation_message_model.dart';
import '../../models/conversation_model.dart';
import '../../services/chat_service.dart';
import '../../services/moderation_service.dart';
import '../../utils/constants.dart';
import '../../utils/helpers.dart';
import '../../widgets/auth_network_image.dart';
import '../../widgets/full_screen_image_viewer.dart';
import '../../widgets/report_bottom_sheet.dart';
import '../listings/elon_detail_screen.dart';
import 'widgets/chat_elon_card.dart';
import 'widgets/voice_message_player.dart';

/// Chat oynasi — matn, rasm, ovozli xabar.
/// E'londan ochilsa ([elon]) birinchi xabarga o'sha e'lon biriktiriladi —
/// sotuvchi qaysi e'lon haqida so'ralayotganini ko'radi.
class ChatDetailScreen extends StatefulWidget {
  const ChatDetailScreen({
    super.key,
    required this.conversationId,
    required this.otherUser,
    this.elon,
  });

  final int conversationId;
  final ChatUserModel otherUser;
  final ChatElonModel? elon;

  @override
  State<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends State<ChatDetailScreen> with WidgetsBindingObserver {
  static const _pageSize = 30;
  static const _pollInterval = Duration(seconds: 4);
  static const _quickReplies = [
    'Assalomu alaykum! Mashina hali sotilmadimi?',
    'Narxida kelishsa bo\'ladimi?',
    'Mashinani qayerda ko\'rsa bo\'ladi?',
    'Kraska va ta\'mir bo\'yicha ma\'lumot bera olasizmi?',
  ];

  final _chatService = ChatService();
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  final _recorder = AudioRecorder();

  /// Eng yangisi birinchi (ro'yxat teskari chiziladi).
  List<ConversationMessageModel> _messages = [];
  int? _currentUserId;
  bool _loading = true;
  bool _loadError = false;
  bool _sending = false;
  bool _recording = false;
  bool _isBlocked = false;
  bool _hasMore = true;
  bool _loadingMore = false;
  int _page = 1;
  Timer? _pollTimer;
  ChatElonModel? _pendingElon;

  @override
  void initState() {
    super.initState();
    _pendingElon = widget.elon;
    WidgetsBinding.instance.addObserver(this);
    _textController.addListener(_onTextChanged);
    _scrollController.addListener(_onScroll);
    _loadCurrentUser();
    _load();
    _startPolling();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _textController.removeListener(_onTextChanged);
    _textController.dispose();
    _scrollController.dispose();
    _recorder.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _poll();
      _startPolling();
    } else if (state == AppLifecycleState.paused) {
      _pollTimer?.cancel();
    }
  }

  void _onTextChanged() => setState(() {});

  Future<void> _loadCurrentUser() async {
    final id = await currentUserId();
    if (mounted) setState(() => _currentUserId = id);
  }

  // ------------------------------------------------------------- yuklash

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = false;
    });
    final list = await _chatService.getMessages(widget.conversationId, perPage: _pageSize);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _loadError = list == null;
      if (list != null) {
        _messages = list;
        _page = 1;
        _hasMore = list.length >= _pageSize;
      }
    });
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (_) => _poll());
  }

  /// Yangi xabarlar va o'qildi belgilarini olib keladi.
  Future<void> _poll() async {
    if (_loading || !mounted) return;
    final fresh = await _chatService.getMessages(widget.conversationId, perPage: _pageSize);
    if (fresh == null || !mounted) return;
    _merge(fresh);
  }

  void _merge(List<ConversationMessageModel> incoming) {
    final byId = {for (final m in _messages) m.id: m};
    var changed = false;
    for (final m in incoming) {
      final old = byId[m.id];
      if (old == null || old.readAt != m.readAt) {
        byId[m.id] = m;
        changed = true;
      }
    }
    if (!changed) return;
    setState(() {
      _messages = byId.values.toList()..sort((a, b) => b.id.compareTo(a.id));
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    // Teskari ro'yxat: yuqoriga (eski xabarlar) surilganda maxScrollExtent tomon boradi
    if (pos.pixels > pos.maxScrollExtent - 300) _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _loading) return;
    setState(() => _loadingMore = true);
    final next = await _chatService.getMessages(widget.conversationId, page: _page + 1, perPage: _pageSize);
    if (!mounted) return;
    setState(() {
      _loadingMore = false;
      if (next == null) return;
      _page++;
      _hasMore = next.length >= _pageSize;
    });
    if (next != null) _merge(next);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
    });
  }

  // ------------------------------------------------------------ yuborish

  void _onSent(({bool success, ConversationMessageModel? message}) result, {String? restoreText, String? errorText}) {
    if (!mounted) return;
    setState(() => _sending = false);
    if (result.success && result.message != null) {
      setState(() {
        _pendingElon = null; // e'lon birinchi xabarga biriktirildi
        _messages = [result.message!, ..._messages.where((m) => m.id != result.message!.id)];
      });
      _scrollToBottom();
    } else {
      if (restoreText != null && _textController.text.isEmpty) _textController.text = restoreText;
      showSnackBar(context, errorText ?? 'Xabar yuborilmadi', isError: true);
    }
  }

  Future<void> _sendText([String? quick]) async {
    final text = (quick ?? _textController.text).trim();
    if (text.isEmpty || _sending) return;

    if (quick == null) _textController.clear();
    setState(() => _sending = true);
    final result = await _chatService.sendText(widget.conversationId, text, elonId: _pendingElon?.id);
    _onSent(result, restoreText: quick == null ? text : null);
  }

  Future<void> _pickAndSendImage() async {
    if (_sending) return;
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null) return;

    setState(() => _sending = true);
    final result = await _chatService.sendImage(widget.conversationId, picked.path, elonId: _pendingElon?.id);
    _onSent(result, errorText: 'Rasm yuborilmadi');
  }

  Future<void> _toggleRecording() async {
    if (_sending) return;

    if (!await _recorder.hasPermission()) {
      if (mounted) showSnackBar(context, 'Mikrofon ruxsati kerak', isError: true);
      return;
    }

    if (_recording) {
      final path = await _recorder.stop();
      if (mounted) setState(() => _recording = false);
      if (path == null || !mounted) return;

      setState(() => _sending = true);
      final result = await _chatService.sendVoice(widget.conversationId, path, elonId: _pendingElon?.id);
      _onSent(result, errorText: 'Ovozli xabar yuborilmadi');
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    } else {
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    }
  }

  // ------------------------------------------------------------ moderatsiya

  void _handleChatMenuAction(String action) {
    switch (action) {
      case 'report':
        ReportBottomSheet.show(
          context,
          reportableType: 'user',
          reportableId: widget.otherUser.id,
          title: 'Foydalanuvchiga shikoyat',
        );
      case 'block':
        _isBlocked ? _unblockUser() : _blockUser();
    }
  }

  Future<void> _blockUser() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Foydalanuvchini bloklash'),
        content: Text(
          '"${widget.otherUser.name}" ni bloklaysizmi?\n\nBloklangan foydalanuvchiga xabar yubora olmaysiz.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Bekor qilish')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Bloklash'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final result = await ModerationService().blockUser(widget.otherUser.id);
    if (!mounted) return;
    if (result.success) setState(() => _isBlocked = true);
    showSnackBar(context, result.message, isError: !result.success);
  }

  Future<void> _unblockUser() async {
    final result = await ModerationService().unblockUser(widget.otherUser.id);
    if (!mounted) return;
    if (result.success) setState(() => _isBlocked = false);
    showSnackBar(context, result.message, isError: !result.success);
  }

  void _openElon(ChatElonModel elon) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => ElonDetailScreen(elonId: elon.id)));
  }

  // ------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: _buildTitle(),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: _handleChatMenuAction,
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'report',
                child: ListTile(
                  leading: Icon(Icons.flag_outlined, color: Colors.orange),
                  title: Text('Shikoyat qilish'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'block',
                child: ListTile(
                  leading: Icon(
                    _isBlocked ? Icons.check_circle_outline : Icons.block,
                    color: _isBlocked ? Colors.green : Colors.red,
                  ),
                  title: Text(_isBlocked ? 'Blokdan chiqarish' : 'Bloklash'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _buildMessages()),
          if (_isBlocked) _buildBlockedBanner() else ...[
            if (_pendingElon != null) _buildPendingElon(_pendingElon!),
            _buildInputBar(),
          ],
        ],
      ),
    );
  }

  Widget _buildTitle() {
    final user = widget.otherUser;
    final theme = Theme.of(context);
    final hasAvatar = user.avatarUrl != null && user.avatarUrl!.isNotEmpty;
    return Row(
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: AppColors.primaryLight.withValues(alpha: 0.3),
          backgroundImage: hasAvatar ? CachedNetworkImageProvider(user.avatarUrl!) : null,
          child: hasAvatar
              ? null
              : Text(
                  user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
                  style: TextStyle(color: AppColors.primary, fontSize: 14),
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                user.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, color: theme.colorScheme.onSurface),
              ),
              Text(
                formatPhone(user.phone),
                style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMessages() {
    final theme = Theme.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());

    if (_loadError && _messages.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Xabarlarni yuklab bo\'lmadi', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('Qayta urinish'),
            ),
          ],
        ),
      );
    }

    if (_messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PhosphorIcon(PhosphorIconsDuotone.chatsCircle, size: 64, color: AppColors.primary),
              const SizedBox(height: 12),
              Text(
                _pendingElon != null ? 'Sotuvchiga e\'lon haqida yozing' : 'Xabar yuborishni boshlang',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );
    }

    final entries = _buildEntries();
    return ListView.builder(
      controller: _scrollController,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      itemCount: entries.length + (_hasMore ? 1 : 0),
      itemBuilder: (_, i) {
        if (i == entries.length) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
          );
        }
        final e = entries[i];
        return e.message != null ? _messageBubble(e.message!) : _dateSeparator(e.date!);
      },
    );
  }

  /// Xabarlar orasiga kun ajratgichlari (teskari tartibda).
  List<_Entry> _buildEntries() {
    final out = <_Entry>[];
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      out.add(_Entry.message(m));
      final day = _day(m.createdAt);
      final olderDay = i + 1 < _messages.length ? _day(_messages[i + 1].createdAt) : null;
      if (day != null && day != olderDay) out.add(_Entry.date(day));
    }
    return out;
  }

  DateTime? _day(String? iso) {
    final t = parseServerTime(iso);
    return t == null ? null : DateTime(t.year, t.month, t.day);
  }

  Widget _dateSeparator(DateTime day) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    const months = ['yanvar', 'fevral', 'mart', 'aprel', 'may', 'iyun', 'iyul', 'avgust', 'sentabr', 'oktabr', 'noyabr', 'dekabr'];
    final diff = today.difference(day).inDays;
    final label = diff == 0
        ? 'Bugun'
        : diff == 1
            ? 'Kecha'
            : '${day.day}-${months[day.month - 1]}${day.year != now.year ? ' ${day.year}' : ''}';

    final theme = Theme.of(context);
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(label, style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant)),
      ),
    );
  }

  Widget _buildBlockedBanner() {
    return Container(
      padding: EdgeInsets.only(left: 16, right: 16, top: 12, bottom: 12 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        border: Border(top: BorderSide(color: AppColors.error.withValues(alpha: 0.2))),
      ),
      child: Row(
        children: [
          Icon(Icons.block, color: AppColors.error, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text('Bu foydalanuvchi bloklangan', style: TextStyle(color: AppColors.error, fontSize: 14))),
          TextButton(
            onPressed: _unblockUser,
            child: Text('Blokdan chiqarish', style: TextStyle(color: AppColors.primary)),
          ),
        ],
      ),
    );
  }

  /// Kiritish maydoni ustida: "Shu e'lon haqida yozyapsiz" + tezkor savollar.
  Widget _buildPendingElon(ChatElonModel elon) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.surface,
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(width: 3, height: 44, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(child: ChatElonCard(elon: elon, label: 'Shu e\'lon haqida', compact: true, onTap: () => _openElon(elon))),
              IconButton(
                tooltip: 'Olib tashlash',
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => setState(() => _pendingElon = null),
              ),
            ],
          ),
          if (_messages.isEmpty)
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(top: 4, right: 8),
                itemCount: _quickReplies.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => ActionChip(
                  label: Text(_quickReplies[i], style: const TextStyle(fontSize: 12.5)),
                  onPressed: _sending ? null : () => _sendText(_quickReplies[i]),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  side: BorderSide(color: AppColors.primary.withValues(alpha: 0.3)),
                  backgroundColor: AppColors.primary.withValues(alpha: 0.06),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _messageBubble(ConversationMessageModel msg) {
    final isMe = msg.senderId == (_currentUserId ?? 0);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final otherBubbleColor = isDark ? Colors.grey.shade800 : Colors.grey.shade200;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: msg.isText && (msg.body ?? '').isNotEmpty ? () => _copy(msg.body!) : null,
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
          decoration: BoxDecoration(
            color: isMe ? AppColors.primary : otherBubbleColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isMe ? 16 : 4),
              bottomRight: Radius.circular(isMe ? 4 : 16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (msg.elon != null) ...[
                ChatElonCard(elon: msg.elon!, onDark: isMe, onTap: () => _openElon(msg.elon!)),
                const SizedBox(height: 6),
              ],
              _buildMessageContent(msg, isMe),
            ],
          ),
        ),
      ),
    );
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    showSnackBar(context, 'Nusxalandi');
  }

  String _fmtMsgTime(String? iso) {
    final t = parseServerTime(iso);
    if (t == null) return '';
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  Widget _buildTimeRow(String time, bool isMe, bool readAt, Color fgSec) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(time, style: TextStyle(fontSize: 10, color: fgSec)),
        if (isMe) ...[
          const SizedBox(width: 3),
          PhosphorIcon(
            readAt ? PhosphorIconsFill.checks : PhosphorIconsRegular.check,
            size: 14,
            color: readAt ? fgSec : fgSec.withValues(alpha: 0.5),
          ),
        ],
      ],
    );
  }

  Widget _buildMessageContent(ConversationMessageModel msg, bool isMe) {
    final fg = isMe ? Colors.white : Theme.of(context).colorScheme.onSurface;
    final fgSec = fg.withValues(alpha: 0.6);
    final timeRow = Align(
      alignment: Alignment.bottomRight,
      child: _buildTimeRow(_fmtMsgTime(msg.createdAt), isMe, msg.readAt, fgSec),
    );

    if (msg.isImage && msg.mediaUrl != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => FullScreenImageViewer.show(context, urls: [msg.mediaUrl!]),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: AuthNetworkImage(
                url: msg.mediaUrl!,
                width: 220,
                height: 220,
                fit: BoxFit.cover,
                errorWidget: PhosphorIcon(PhosphorIconsRegular.imageBroken, size: 48),
              ),
            ),
          ),
          if (msg.body != null && msg.body!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(msg.body!, style: TextStyle(color: fg)),
          ],
          const SizedBox(height: 2),
          timeRow,
        ],
      );
    }

    if (msg.isVoice && msg.mediaUrl != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          VoiceMessagePlayer(url: msg.mediaUrl!, isMe: isMe, foregroundColor: fg),
          timeRow,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(msg.body ?? '', style: TextStyle(color: fg, fontSize: 15.5)),
        const SizedBox(height: 2),
        timeRow,
      ],
    );
  }

  Widget _buildInputBar() {
    final hasText = _textController.text.trim().isNotEmpty;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final barColor = isDark ? const Color(0xFF1E1E1E) : Colors.white;
    final fieldColor = isDark ? Colors.grey.shade800 : Colors.grey.shade100;

    return Container(
      padding: EdgeInsets.only(left: 12, right: 12, top: 8, bottom: 8 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: barColor,
        boxShadow: [
          BoxShadow(color: isDark ? Colors.black45 : Colors.black12, blurRadius: 4, offset: const Offset(0, -2)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _buildCircleButton(
            icon: PhosphorIconsRegular.paperclip,
            onPressed: _sending || _recording ? null : _pickAndSendImage,
            tooltip: 'Rasm',
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _recording
                ? Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.fiber_manual_record, color: AppColors.error, size: 14),
                        const SizedBox(width: 8),
                        Text('Yozilmoqda... yuborish uchun ■ ni bosing',
                            style: TextStyle(color: AppColors.error, fontSize: 13)),
                      ],
                    ),
                  )
                : TextField(
                    controller: _textController,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Xabar',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                      filled: true,
                      fillColor: fieldColor,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    maxLines: 4,
                    minLines: 1,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendText(),
                  ),
          ),
          const SizedBox(width: 8),
          if (hasText)
            _buildCircleButton(
              icon: PhosphorIconsRegular.paperPlaneRight,
              onPressed: _sending ? null : () => _sendText(),
              tooltip: 'Yuborish',
              isPrimary: true,
              loading: _sending,
            )
          else
            _buildCircleButton(
              icon: _recording ? PhosphorIconsRegular.stop : PhosphorIconsRegular.microphone,
              onPressed: _sending ? null : _toggleRecording,
              tooltip: _recording ? 'To\'xtatish va yuborish' : 'Ovozli xabar',
              isRecording: _recording,
              loading: _sending,
            ),
        ],
      ),
    );
  }

  Widget _buildCircleButton({
    required IconData icon,
    VoidCallback? onPressed,
    required String tooltip,
    bool isPrimary = false,
    bool loading = false,
    bool isRecording = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultBg = isDark ? Colors.grey.shade700 : Colors.grey.shade200;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(24),
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isRecording
                  ? AppColors.error.withValues(alpha: 0.15)
                  : isPrimary
                      ? AppColors.primary
                      : defaultBg,
              shape: BoxShape.circle,
            ),
            child: loading
                ? Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: isPrimary ? Colors.white : AppColors.primary,
                      ),
                    ),
                  )
                : PhosphorIcon(
                    icon,
                    size: 22,
                    color: isRecording
                        ? AppColors.error
                        : isPrimary
                            ? Colors.white
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
          ),
        ),
      ),
    );
  }
}

class _Entry {
  _Entry.message(this.message) : date = null;
  _Entry.date(this.date) : message = null;

  final ConversationMessageModel? message;
  final DateTime? date;
}
