import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/api_models.dart';
import '../../models/article_ui.dart';
import '../../services/api_service.dart';
import '../../state/app_state.dart';
import '../../theme/app_colors.dart';
import '../../widgets/smooth_scroll.dart';
import '../../widgets/state_views.dart';
import '../responsive.dart';
import '../widgets/web_ui.dart';

/// Discover: natural-language search, category tags and a side panel.
class WebDiscoverPage extends StatefulWidget {
  const WebDiscoverPage({super.key});

  @override
  State<WebDiscoverPage> createState() => _WebDiscoverPageState();
}

class _WebDiscoverPageState extends State<WebDiscoverPage> {
  final _state = AppState.instance;
  late final _search = TextEditingController(text: _state.searchQuery);
  Timer? _debounce;
  final _scroll = SmoothScrollController();

  /// Stories the default list shows; "Load more" adds another step.
  static const _step = 24;
  int _shown = _step;

  // What this page shows of the app state; other changes do not rebuild it.
  List<Article> _feed = const [];
  List<(String, int)> _topics = const [];
  late int _stateSignature;

  // Arama
  int _searchSeq = 0;
  GroupedSearch? _results;
  bool _searching = false;
  ApiException? _searchError;

  // Kategori
  String? _tag;
  List<Article>? _tagArticles;
  bool _tagLoading = false;
  ApiException? _tagError;

  String get _query => _search.text.trim();

  @override
  void initState() {
    super.initState();
    _stateSignature = _signature();
    _readFeed();
    _state.addListener(_onStateChanged);
    _state.ensureFeed();
    if (_query.length >= ApiService.minSearchLength) _runSearch();
  }

  @override
  void dispose() {
    _state.removeListener(_onStateChanged);
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  int _signature() => Object.hash(
    Object.hashAll(_state.feed),
    _state.feedError,
    _state.feedHasMore,
    _state.feedLoading,
    _state.feedIsFallback,
    _state.isLive,
  );

  void _readFeed() {
    _feed = List.of(_state.feed);
    _topics = _SidePanel.topicsOf(_feed);
  }

  /// [AppState] notifies for everything (saves, scans, notifications); only a
  /// change this page shows rebuilds it. The cards listen on their own for
  /// bookmarks and Fact Check badges.
  void _onStateChanged() {
    final signature = _signature();
    if (signature == _stateSignature) return;
    _stateSignature = signature;
    setState(() {
      _readFeed();
      if (_feed.isEmpty) _shown = _step;
    });
  }

  void _loadMore() {
    setState(() => _shown += _step);
    if (_shown > _feed.length) _state.loadMoreFeed();
  }

  void _onQueryChanged(String value) {
    _state.setSearchQuery(value);
    _debounce?.cancel();
    if (value.trim().length < ApiService.minSearchLength) {
      _searchSeq++;
      setState(() {
        _results = null;
        _searching = false;
        _searchError = null;
      });
      return;
    }
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 600), _runSearch);
  }

  void _searchFor(String query) {
    _search.text = query;
    _onQueryChanged(query);
  }

  Future<void> _runSearch() async {
    final q = _query;
    if (q.length < ApiService.minSearchLength) return;
    final seq = ++_searchSeq;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final r = await _state.api.searchGrouped(q);
      if (!mounted || seq != _searchSeq) return;
      setState(() => _results = r);
      // Text matches came first; the meaning matches follow once the
      // server has the query's embedding (it keeps computing it).
      if (!r.semantic) _refineLater(q, seq);
    } on ApiException catch (e) {
      if (!mounted || seq != _searchSeq) return;
      setState(() => _searchError = e);
    } finally {
      if (mounted && seq == _searchSeq) setState(() => _searching = false);
    }
  }

  /// Asks again after 3, 6 and 10 s until the meaning matches are in; each
  /// repeat is cheap (text search plus a cached embedding once it is ready).
  void _refineLater(String q, int seq, {int attempt = 0}) {
    const delays = [3, 3, 4];
    if (attempt >= delays.length) return;
    Timer(Duration(seconds: delays[attempt]), () async {
      if (!mounted || seq != _searchSeq || q != _query) return;
      try {
        final r = await _state.api.searchGrouped(q);
        if (!mounted || seq != _searchSeq) return;
        setState(() => _results = r);
        if (!r.semantic) _refineLater(q, seq, attempt: attempt + 1);
      } on ApiException {
        // The text matches stay on screen.
      }
    });
  }

  Future<void> _selectTag(String? tag) async {
    setState(() {
      _tag = tag;
      _tagArticles = null;
      _tagError = null;
      _tagLoading = tag != null;
    });
    if (tag == null) return;
    try {
      final list = await _state.api.getArticles(macro: tag, pageSize: 50);
      if (!mounted || _tag != tag) return;
      setState(() => _tagArticles = list);
    } on ApiException catch (e) {
      if (!mounted || _tag != tag) return;
      setState(() => _tagError = e);
    } finally {
      if (mounted && _tag == tag) setState(() => _tagLoading = false);
    }
  }

  void _clearAll() {
    _search.clear();
    _onQueryChanged('');
    _selectTag(null);
  }

  bool _matchesTag(Article a) => _tag == null || a.macroTags.contains(_tag);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final page = pagePadding(
          context,
          const EdgeInsets.fromLTRB(40, 32, 40, 56),
        );
        // Centred, at most 1320 wide.
        final extra = math.max(0.0, c.maxWidth - page.horizontal - 1320) / 2;
        return CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverPadding(
              padding: page + EdgeInsets.symmetric(horizontal: extra),
              sliver: isMobileLayout(context) ? _mobileBody() : _desktopBody(),
            ),
          ],
        );
      },
    );
  }

  Widget _desktopBody() {
    return SliverCrossAxisGroup(
      slivers: [
        SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSearchBar(),
                  const SizedBox(height: 26),
                  _buildTags(),
                  const SizedBox(height: 34),
                ],
              ),
            ),
            ..._buildResults(),
          ],
        ),
        SliverConstrainedCrossAxis(
          maxExtent: 340 + 32,
          sliver: SliverPadding(
            padding: const EdgeInsets.only(left: 32),
            sliver: SliverToBoxAdapter(
              child: _SidePanel(
                state: _state,
                top: _feed.firstOrNull,
                topics: _topics,
                onTopic: _searchFor,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Mobile: one column; the trending topics are chips above the stories.
  Widget _mobileBody() {
    final searching = _query.length >= ApiService.minSearchLength;
    final topics = _topics;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSearchBar(),
        const SizedBox(height: 16),
        _buildTags(),
        if (!searching && _tag == null && topics.isNotEmpty) ...[
          const SizedBox(height: 18),
          const OverlineLabel('Trending topics'),
          const SizedBox(height: 10),
          ChipStrip(
            children: [
              for (final (tag, _) in topics)
                PillButton(
                  label: _SidePanel.label(tag),
                  selected: false,
                  dense: true,
                  onTap: () => _searchFor(_SidePanel.label(tag)),
                ),
            ],
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(child: header),
        ..._buildResults(),
      ],
    );
  }

  /// The results as slivers: [_Grid] builds only the cards near the screen.
  List<Widget> _buildResults() {
    final ranked = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.auto_awesome_outlined,
          size: 15,
          color: AppColors.textMuted,
        ),
        const SizedBox(width: 6),
        Text(
          'AI-ranked',
          style: GoogleFonts.inter(color: AppColors.textMuted, fontSize: 13),
        ),
      ],
    );

    // 1) Arama
    if (_query.length >= ApiService.minSearchLength) {
      if (_searchError != null) {
        return [_box(ErrorView(error: _searchError!, onRetry: _runSearch))];
      }
      if (_searching || _results == null) {
        return [
          _box(
            const LoadingView(
              message: 'Searching…',
              hint:
                  'The first search after the server starts can take up to '
                  'a minute.',
            ),
          ),
        ];
      }
      final direct = _results!.direct.where((h) => _matchesTag(h.article));
      final explore = _results!.explore.where((h) => _matchesTag(h.article));
      if (direct.isEmpty && explore.isEmpty) return [_box(_empty())];
      return [
        if (direct.isNotEmpty) ...[
          _box(SectionTitle('Top matches', trailing: ranked)),
          _gap(20),
          _Grid(hits: direct.toList()),
        ],
        if (explore.isNotEmpty) ...[
          if (direct.isNotEmpty) _gap(40),
          _box(const SectionTitle('You might also explore')),
          _gap(8),
          _box(
            Text(
              'Related stories from adjacent topics.',
              style: GoogleFonts.inter(
                color: AppColors.textMuted,
                fontSize: 13,
              ),
            ),
          ),
          _gap(20),
          _Grid(hits: explore.toList()),
        ],
      ];
    }

    // 2) Kategori
    if (_tag != null) {
      if (_tagError != null) {
        return [
          _box(ErrorView(error: _tagError!, onRetry: () => _selectTag(_tag))),
        ];
      }
      if (_tagLoading || _tagArticles == null) {
        return [_box(const LoadingView(message: 'Loading stories…'))];
      }
      if (_tagArticles!.isEmpty) return [_box(_empty())];
      return [
        _box(SectionTitle(_tag!, trailing: _count(_tagArticles!.length))),
        _gap(20),
        _Grid(articles: _tagArticles!),
      ];
    }

    // 3) Default: the newest stories
    final feed = _feed;
    if (feed.isEmpty && _state.feedError != null) {
      return [
        _box(ErrorView(error: _state.feedError!, onRetry: _state.loadMoreFeed)),
      ];
    }
    if (feed.isEmpty) {
      return [_box(const LoadingView(message: 'Loading stories…'))];
    }
    final allShown = _shown >= feed.length;
    return [
      _box(SectionTitle('Latest', trailing: _count(feed.length))),
      _gap(20),
      _Grid(articles: feed.take(_shown).toList()),
      if (!allShown || _state.feedHasMore) ...[
        _gap(24),
        _box(
          Center(
            child: allShown && _state.feedLoading
                ? const LoadingView(padding: 8)
                : WebButton(
                    label: 'Load more',
                    primary: false,
                    onTap: _loadMore,
                  ),
          ),
        ),
      ],
    ];
  }

  Widget _box(Widget child) => SliverToBoxAdapter(child: child);

  Widget _gap(double height) => _box(SizedBox(height: height));

  Widget _count(int n) => Text(
    '$n ${n == 1 ? 'story' : 'stories'}',
    style: GoogleFonts.inter(color: AppColors.textMuted, fontSize: 13),
  );

  Widget _empty() => EmptyView(
    icon: Icons.search_off_rounded,
    title: 'No results found',
    message: 'Try a different keyword or remove the category filter.',
    action: WebButton(label: 'Clear filters', primary: false, onTap: _clearAll),
  );

  Widget _buildSearchBar() {
    final mobile = isMobileLayout(context);
    return SizedBox(
      height: mobile ? 50 : 56,
      child: TextField(
        controller: _search,
        // On mobile it would open the keyboard over the page.
        autofocus: !mobile && _state.searchQuery.isEmpty,
        textInputAction: TextInputAction.search,
        onChanged: _onQueryChanged,
        onSubmitted: (_) {
          _debounce?.cancel();
          _runSearch();
        },
        cursorColor: AppColors.accentLight,
        style: GoogleFonts.inter(color: AppColors.textPrimary, fontSize: 15.5),
        decoration: InputDecoration(
          hintText: isPhoneLayout(context)
              ? 'Search, e.g. "new GPU chips"…'
              : 'Search in plain English, e.g. "new GPU chips"…',
          hintStyle: GoogleFonts.inter(
            color: AppColors.textMuted,
            fontSize: 15.5,
          ),
          prefixIcon: const Padding(
            padding: EdgeInsets.only(left: 8),
            child: Icon(Icons.search_rounded, color: AppColors.iconMuted),
          ),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear',
                  onPressed: () => _searchFor(''),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: AppColors.textMuted,
                    size: 20,
                  ),
                ),
          filled: true,
          fillColor: AppColors.surface,
          contentPadding: EdgeInsets.zero,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: AppColors.accent),
          ),
        ),
      ),
    );
  }

  Widget _buildTags() {
    final tags = [
      for (final tag in macroCategories)
        PillButton(
          label: tag,
          selected: _tag == tag,
          showCheck: true,
          onTap: () => _selectTag(_tag == tag ? null : tag),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const OverlineLabel('Categories'),
            const Spacer(),
            if (_tag != null)
              LinkButton(
                'Clear selection',
                icon: Icons.close_rounded,
                onTap: () => _selectTag(null),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (isMobileLayout(context))
          ChipStrip(children: tags)
        else
          Wrap(spacing: 10, runSpacing: 10, children: tags),
      ],
    );
  }
}

/// Story cards as a sliver that builds only the rows near the screen.
class _Grid extends StatelessWidget {
  const _Grid({this.articles, this.hits})
    : assert((articles == null) != (hits == null));

  final List<Article>? articles;
  final List<SearchHit>? hits;

  @override
  Widget build(BuildContext context) {
    const gap = 20.0;
    return SliverLayoutBuilder(
      builder: (context, c) {
        final columns = c.crossAxisExtent >= 900
            ? 3
            : isPhoneLayout(context)
            ? 1
            : 2;
        final count = articles?.length ?? hits!.length;
        final rows = (count / columns).ceil();
        // Rows, not a SliverGrid: card heights differ ("Also published by").
        return SliverList.builder(
          itemCount: rows,
          itemBuilder: (context, row) => Padding(
            padding: EdgeInsets.only(bottom: row == rows - 1 ? 0 : gap),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < columns; i++) ...[
                  if (i > 0) const SizedBox(width: gap),
                  Expanded(
                    child: row * columns + i < count
                        ? _card(row * columns + i)
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _card(int i) =>
      articles != null ? NewsGridCard(articles![i]) : _HitCard(hit: hits![i]);
}

/// Search result card: relevance score and (for explore results) the angle.
class _HitCard extends StatelessWidget {
  const _HitCard({required this.hit});

  final SearchHit hit;

  @override
  Widget build(BuildContext context) {
    final angle = hit.isDirect ? null : hit.exploreAngle;
    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NewsGridCard(hit.article),
            if (angle != null) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.alt_route_rounded,
                    size: 14,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      angle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
        if (hit.relevanceScore != null)
          Positioned(
            right: 12,
            top: 12,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xD9111110),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${hit.relevanceScore}% match',
                  style: GoogleFonts.inter(
                    color: hit.isDirect ? AppColors.mint : AppColors.iconMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SidePanel extends StatelessWidget {
  const _SidePanel({
    required this.state,
    required this.top,
    required this.topics,
    required this.onTopic,
  });

  final AppState state;
  final Article? top;
  final List<(String, int)> topics;
  final ValueChanged<String> onTopic;

  /// The most frequent subtopic tags in the feed.
  static List<(String, int)> topicsOf(List<Article> feed) {
    final counts = <String, int>{};
    for (final a in feed) {
      for (final t in a.microTags) {
        counts[t] = (counts[t] ?? 0) + 1;
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in sorted.take(6)) (e.key, e.value)];
  }

  static String label(String tag) => tag
      .split(RegExp(r'[_\s]+'))
      .where((w) => w.isNotEmpty)
      .map(
        (w) => w.length <= 3
            ? w.toUpperCase()
            : '${w[0].toUpperCase()}${w.substring(1)}',
      )
      .join(' ');

  @override
  Widget build(BuildContext context) {
    final top = this.top;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (top != null)
          PanelCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.bolt_rounded, size: 18, color: AppColors.mint),
                    SizedBox(width: 6),
                    OverlineLabel('Quick brief', color: AppColors.mint),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  top.title,
                  style: GoogleFonts.playfairDisplay(
                    color: AppColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  top.summary,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.sourceSerif4(
                    color: AppColors.textBody,
                    fontSize: 15,
                    height: 1.55,
                  ),
                ),
                if (state.isLive) ...[
                  const SizedBox(height: 16),
                  LinkButton(
                    'Dig deeper with WAI',
                    onTap: () => state.askAbout(top),
                  ),
                ],
              ],
            ),
          ),
        if (topics.isNotEmpty) ...[
          const SizedBox(height: 20),
          PanelCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const OverlineLabel('Trending topics'),
                const SizedBox(height: 14),
                for (var i = 0; i < topics.length; i++)
                  Hoverable(
                    onTap: () => onTopic(label(topics[i].$1)),
                    builder: (context, hovered) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: hovered ? AppColors.surfaceAlt : null,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 28,
                            child: Text(
                              '${i + 1}',
                              style: GoogleFonts.playfairDisplay(
                                color: AppColors.accentLight,
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              label(topics[i].$1),
                              style: GoogleFonts.inter(
                                color: AppColors.textPrimary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            '${topics[i].$2} '
                            '${topics[i].$2 == 1 ? 'story' : 'stories'}',
                            style: GoogleFonts.inter(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
