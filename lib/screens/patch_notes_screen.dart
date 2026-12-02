import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/patch_notes_service.dart';
import '../theme/app_theme.dart';

/// 패치노트 원문 열람 (모바일: 인앱 WebView / 웹·데스크톱: 외부 브라우저)
Future<void> openPatchNoteArticle(
  BuildContext context,
  PubgPatchNote note,
) async {
  final isMobile = !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);
  if (!isMobile) {
    final uri = Uri.tryParse(note.url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    return;
  }

  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PatchNoteWebViewScreen(note: note),
    ),
  );
}

/// 전체 PUBG 패치노트 목록 화면 (당겨서 새로고침 지원)
class PatchNotesListScreen extends StatefulWidget {
  const PatchNotesListScreen({super.key, this.initialNotes = const []});

  final List<PubgPatchNote> initialNotes;

  @override
  State<PatchNotesListScreen> createState() => _PatchNotesListScreenState();
}

class _PatchNotesListScreenState extends State<PatchNotesListScreen> {
  List<PubgPatchNote> _notes = const [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _notes = widget.initialNotes;
    if (_notes.isEmpty) {
      _refresh(force: false);
    }
  }

  Future<void> _refresh({bool force = true}) async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final fetched = await PatchNotesService.fetchLatest(forceRefresh: force);
      if (mounted && fetched.isNotEmpty) {
        setState(() => _notes = fetched);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('배그 패치노트'),
        actions: [
          IconButton(
            tooltip: '최신 패치노트 새로고침',
            onPressed: _loading ? null : () => _refresh(force: true),
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _refresh(force: true),
        child: _notes.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(32),
                children: [
                  const SizedBox(height: 60),
                  Icon(
                    Icons.article_outlined,
                    size: 48,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _loading
                        ? '최신 PUBG 패치노트를 불러오는 중...'
                        : '불러온 패치노트가 아직 없어요.\n아래로 당겨서 새로고침해 주세요.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      height: 1.5,
                    ),
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                itemCount: _notes.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) => _PatchNoteListCard(
                  note: _notes[index],
                  onTap: () => openPatchNoteArticle(context, _notes[index]),
                ),
              ),
      ),
    );
  }
}

class _PatchNoteListCard extends StatelessWidget {
  const _PatchNoteListCard({required this.note, required this.onTap});

  final PubgPatchNote note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (note.thumbnailUrl.isNotEmpty)
                AspectRatio(
                  aspectRatio: 16 / 8.5,
                  child: Image.network(
                    note.thumbnailUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: AppColors.surfaceHigh,
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.newspaper_rounded,
                        size: 36,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (note.isRecent) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.coral,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'NEW',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.orange.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            note.sourceLabel,
                            style: TextStyle(
                              color: AppColors.orange,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          note.formattedDate,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      note.title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (note.summary.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        note.summary,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 인앱 패치노트 WebView 리더 (앱 이탈 없이 원문 열람)
class PatchNoteWebViewScreen extends StatefulWidget {
  const PatchNoteWebViewScreen({super.key, required this.note});

  final PubgPatchNote note;

  @override
  State<PatchNoteWebViewScreen> createState() => _PatchNoteWebViewScreenState();
}

class _PatchNoteWebViewScreenState extends State<PatchNoteWebViewScreen> {
  late final WebViewController _controller;
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p / 100.0);
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.note.url));
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.note.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 15),
        ),
        actions: [
          IconButton(
            tooltip: '외부 브라우저로 열기',
            onPressed: () async {
              final uri = Uri.tryParse(widget.note.url);
              if (uri != null) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
            icon: const Icon(Icons.open_in_new_rounded, size: 20),
          ),
        ],
        bottom: _progress < 1.0
            ? PreferredSize(
                preferredSize: const Size.fromHeight(2.5),
                child: LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                  minHeight: 2.5,
                  color: AppColors.orange,
                ),
              )
            : null,
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}
