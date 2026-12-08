import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/tve_api.dart';
import '../../models/models.dart';
import '../../services/app_data.dart';
import '../../utils/format.dart';
import '../actions.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/focusable.dart';
import '../widgets/skeleton.dart';
import 'live_screen.dart' show LivePreview;
import 'shell.dart';

/// Guide TV en grille horaire : chaînes à gauche, programmes sur une frise de 4 h,
/// ligne rouge de l'heure actuelle, puis aperçu du direct et fiche du programme.
class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key});

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

const _chanW = 304.0; // colonne des chaînes
const _gap = 24.0; // entre la colonne des chaînes et la grille
const _rowH = 92.0;
const _rowGap = 8.0;
const _span = 240.0; // minutes visibles (4 h)
const _minDay = -3, _maxDay = 6;

class _GuideScreenState extends State<GuideScreen> {
  late final Future<List<Channel>> _channels =
      AppData.channels.isNotEmpty ? Future.value(AppData.channels) : api.channels(includeNow: true);
  List<Channel> _chs = const [];

  int _day = 0; // 0 = aujourd'hui
  final _cache = <int, Map<String, List<ScheduleSlot>>>{};
  Map<String, List<ScheduleSlot>>? _slots; // grille du jour affiché (null = chargement)
  bool _failed = false;

  final _grid = FocusNode(debugLabel: 'guide-grid');
  final _days = FocusNode(debugLabel: 'guide-days');
  final _play = FocusNode(debugLabel: 'guide-play');
  int _row = 0, _col = 0, _top = 0, _visible = 3;
  double _ws = 0; // début de la fenêtre visible (minutes depuis minuit)

  ScheduleSlot? _panel; // programme décrit dans le panneau du bas
  Channel? _panelCh;
  Timer? _panelT, _tick;
  final _shows = <String, Future<Show>>{};

  @override
  void initState() {
    super.initState();
    _grid.addListener(_rebuild);
    _days.addListener(_rebuild);
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => _rebuild());
    _channels.then((l) {
      if (!mounted) return;
      _chs = l;
      _load();
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _panelT?.cancel();
    _tick?.cancel();
    _grid.dispose();
    _days.dispose();
    _play.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  // ------------------------------------------------------------ Temps
  DateTime get _dayStart {
    final g = toGroupTime(DateTime.now());
    return DateTime.utc(g.year, g.month, g.day).add(Duration(days: _day));
  }

  double _min(DateTime t) => toGroupTime(t).difference(_dayStart).inSeconds / 60;
  double get _nowMin => _min(DateTime.now());

  double get _maxWs {
    var end = 1440.0;
    for (final l in (_slots ?? const {}).values) {
      if (l.isNotEmpty) end = math.max(end, _min(l.last.endsAt));
    }
    return math.max(0, end - _span);
  }

  String _dayLabel(int i) {
    if (i == 0) return 'Aujourd’hui';
    if (i == 1) return 'Demain';
    if (i == -1) return 'Hier';
    final d = toGroupTime(DateTime.now()).add(Duration(days: i));
    final n = dayName(d);
    return '${n[0].toUpperCase()}${n.substring(1)} ${d.day}';
  }

  // ------------------------------------------------------------ Données
  Future<void> _load() async {
    final day = _day;
    if (_cache[day] != null) {
      _apply(_cache[day]!);
      return;
    }
    setState(() {
      _slots = null;
      _failed = false;
    });
    final date = isoDate(toGroupTime(DateTime.now()).add(Duration(days: day)));
    var errors = 0;
    final lists = await Future.wait(_chs.map((c) => api.schedule(channel: c.slug, date: date).catchError((_) {
          errors++;
          return <ScheduleSlot>[];
        })));
    if (!mounted || day != _day) return;
    if (errors == _chs.length && _chs.isNotEmpty) {
      setState(() => _failed = true);
      return;
    }
    final map = <String, List<ScheduleSlot>>{
      for (var i = 0; i < _chs.length; i++) _chs[i].slug: [...lists[i]]..sort((a, b) => a.startsAt.compareTo(b.startsAt)),
    };
    _cache[day] = map;
    _apply(map);
  }

  void _apply(Map<String, List<ScheduleSlot>> map) {
    _slots = map;
    // Fenêtre initiale : aujourd'hui, 2 h avant l'heure actuelle ; sinon 18 h (soirée).
    final start = _day == 0 ? (_nowMin / 60).floor() * 60 - 120.0 : 18 * 60.0;
    _ws = start.clamp(0, _maxWs).toDouble();
    if (_rowSlots(_row).isEmpty) _row = _nextRow(-1, 1) ?? 0;
    _col = _colAt(_row, _day == 0 ? _nowMin : _ws + 1);
    _ensureVisible();
    _schedulePanel(immediate: true);
    setState(() {});
  }

  List<ScheduleSlot> _rowSlots(int r) => r < 0 || r >= _chs.length ? const [] : (_slots?[_chs[r].slug] ?? const []);

  ScheduleSlot? get _focused {
    final l = _rowSlots(_row);
    return _col >= 0 && _col < l.length ? l[_col] : null;
  }

  /// Programme de la ligne [r] qui couvre la minute [t] (sinon le plus proche).
  int _colAt(int r, double t) {
    final l = _rowSlots(r);
    if (l.isEmpty) return 0;
    var best = 0;
    var bestD = double.infinity;
    for (var i = 0; i < l.length; i++) {
      final s = _min(l[i].startsAt), e = _min(l[i].endsAt);
      if (t >= s && t < e) return i;
      final d = t < s ? s - t : t - e;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  int? _nextRow(int from, int dir) {
    for (var r = from + dir; r >= 0 && r < _chs.length; r += dir) {
      if (_rowSlots(r).isNotEmpty) return r;
    }
    return null;
  }

  void _ensureVisible() {
    final s = _focused;
    if (s != null) {
      final start = _min(s.startsAt), end = _min(s.endsAt);
      if (start < _ws && end - _ws < 60) {
        _ws = math.max(0, (start / 30).floor() * 30.0);
      } else if (start >= _ws + _span - 60 || (end > _ws + _span && start > _ws + 60)) {
        _ws = ((start / 30).floor() * 30.0 - 30).clamp(0, _maxWs).toDouble();
      }
    }
    if (_row < _top) _top = _row;
    if (_row >= _top + _visible) _top = _row - _visible + 1;
  }

  void _schedulePanel({bool immediate = false}) {
    _panelT?.cancel();
    void set() {
      if (!mounted || _chs.isEmpty) return;
      setState(() {
        _panel = _focused;
        _panelCh = _chs[_row.clamp(0, _chs.length - 1)];
      });
    }

    immediate ? set() : _panelT = Timer(const Duration(milliseconds: 350), set);
  }

  void _focus(int row, int col) {
    setState(() {
      _row = row;
      _col = col;
      _ensureVisible();
    });
    _schedulePanel();
  }

  void _setDay(int d) {
    if (d < _minDay || d > _maxDay || d == _day) return;
    setState(() => _day = d);
    _load();
  }

  // ------------------------------------------------------------ Touches
  bool _isSelect(LogicalKeyboardKey k) =>
      k == LogicalKeyboardKey.select ||
      k == LogicalKeyboardKey.enter ||
      k == LogicalKeyboardKey.numpadEnter ||
      k == LogicalKeyboardKey.gameButtonA;

  void _escapeLeft() => context.getInheritedWidgetOfExactType<EdgeEscape>()?.onLeft();

  KeyEventResult _gridKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final l = _rowSlots(_row);
    if (k == LogicalKeyboardKey.arrowRight) {
      if (_col + 1 < l.length) _focus(_row, _col + 1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft) {
      if (_col > 0) {
        _focus(_row, _col - 1);
      } else {
        _escapeLeft();
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp) {
      final r = _nextRow(_row, k == LogicalKeyboardKey.arrowDown ? 1 : -1);
      if (r == null) {
        if (k == LogicalKeyboardKey.arrowUp) {
          _days.requestFocus();
          return KeyEventResult.handled;
        }
        if (_play.context != null) _play.requestFocus(); // ↓ : lecteur du panneau du bas
        return KeyEventResult.handled;
      }
      final s = _focused;
      // Point de repère : l'heure actuelle pour un direct, sinon le début visible
      // du programme (+ 30 min au plus) pour rester aligné avec ce qu'on voit.
      double anchor = _ws;
      if (s != null) {
        final vs = math.max(_min(s.startsAt), _ws), ve = math.min(_min(s.endsAt), _ws + _span);
        anchor = _day == 0 && s.isAiringAt(DateTime.now()) ? _nowMin : vs + math.min(30, (ve - vs) / 2);
      }
      _focus(r, _colAt(r, anchor));
      return KeyEventResult.handled;
    }
    if (_isSelect(k) && e is KeyDownEvent) {
      _open();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _daysKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowLeft) {
      _day > _minDay ? _setDay(_day - 1) : _escapeLeft();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight) {
      _setDay(_day + 1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown) {
      if (_slots != null) _grid.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _open() {
    final s = _focused;
    if (s == null) return;
    final ch = _chs[_row];
    if (s.isAiringAt(DateTime.now())) {
      Go.channelSlug(context, ch.slug,
          title: s.showTitle,
          channelName: ch.name,
          subtitle: '${s.startLabel} – ${s.endLabel}',
          artwork: s.showPoster,
          radio: ch.isRadio,
          backLabel: 'Retour au guide TV');
    } else if (s.showSlug.isNotEmpty) {
      Go.show(context, s.showSlug);
    }
  }

  // ------------------------------------------------------------ Affichage
  @override
  Widget build(BuildContext context) {
    return TabBody(
      child: FutureBuilder<List<Channel>>(
        future: _channels,
        builder: (context, snap) {
          if (snap.hasError) return const ErrorPanel(message: 'Impossible de charger le guide.');
          if (snap.hasData && snap.data!.isEmpty) return const EmptyPanel('Aucune chaîne.');
          return Padding(
            padding: const EdgeInsets.fromLTRB(58, 4, 64, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _header(),
              const SizedBox(height: 10),
              // Un seul nœud de focus pour toute la grille : les flèches déplacent la
              // sélection (ligne / programme) et font défiler la frise.
              Expanded(
                child: Focus(
                  focusNode: _grid,
                  onKeyEvent: _gridKey,
                  child: LayoutBuilder(builder: (context, box) => _gridArea(box)),
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(height: 362, child: _bottomPanel()),
            ]),
          );
        },
      ),
    );
  }

  Widget _header() {
    final f = _days.hasFocus;
    return SizedBox(
      height: 64,
      child: Row(children: [
        const SizedBox(
          width: _chanW + _gap,
          child: Text('Guide TV', style: TextStyle(fontSize: 46, fontWeight: FontWeight.w600)),
        ),
        Focus(
          focusNode: _days,
          skipTraversal: true,
          onKeyEvent: _daysKey,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: f ? AppColors.cardFocused : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: f ? AppColors.focus : Colors.transparent, width: 2),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.chevron_left_rounded,
                  size: 36, color: _day > _minDay ? AppColors.textMuted : Colors.transparent),
              if (_day > _minDay) _dayText(_dayLabel(_day - 1), false),
              const SizedBox(width: 26),
              _dayText(_dayLabel(_day), true),
              const SizedBox(width: 26),
              if (_day < _maxDay) _dayText(_dayLabel(_day + 1), false),
              Icon(Icons.chevron_right_rounded,
                  size: 36, color: _day < _maxDay ? AppColors.textMuted : Colors.transparent),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _dayText(String s, bool current) => Text(s,
      style: TextStyle(
          fontSize: 28,
          fontWeight: current ? FontWeight.w500 : FontWeight.w400,
          color: current ? AppColors.text : AppColors.textMuted));

  Widget _gridArea(BoxConstraints box) {
    const rulerH = 44.0;
    _visible = math.max(1, ((box.maxHeight - rulerH + _rowGap) / (_rowH + _rowGap)).floor());
    if (_row >= _top + _visible) _top = _row - _visible + 1;
    final gridW = box.maxWidth - _chanW - _gap;
    final ppm = gridW / _span;
    final rows = [for (var r = _top; r < math.min(_chs.length, _top + _visible); r++) r];

    if (_chs.isEmpty) {
      return Shimmer(
        child: Column(children: [
          const SizedBox(height: rulerH),
          for (var i = 0; i < _visible; i++)
            const Padding(
              padding: EdgeInsets.only(bottom: _rowGap),
              child: Row(children: [
                SkeletonBox(width: _chanW, height: _rowH),
                SizedBox(width: _gap),
                Expanded(child: SkeletonBox(height: _rowH)),
              ]),
            ),
        ]),
      );
    }

    return TweenAnimationBuilder<double>(
      tween: Tween(end: _ws),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, ws, _) {
        final nowX = _day == 0 ? (_nowMin - ws) * ppm : -1.0;
        final showNow = nowX >= 0 && nowX <= gridW;
        return Stack(clipBehavior: Clip.none, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Frise des heures.
            SizedBox(
              height: rulerH,
              child: Row(children: [
                const SizedBox(width: _chanW + _gap),
                Expanded(
                  child: ClipRect(
                    child: Stack(children: [
                      for (var h = (ws / 60).ceil(); h * 60 < ws + _span; h++)
                        Positioned(
                          left: (h * 60 - ws) * ppm,
                          top: 0,
                          child: Text('${(h % 24).toString().padLeft(2, '0')}:00',
                              style: const TextStyle(fontSize: 26, color: AppColors.textDim)),
                        ),
                    ]),
                  ),
                ),
              ]),
            ),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: _rowGap),
                child: SizedBox(
                  height: _rowH,
                  child: Row(children: [
                    _ChannelCell(channel: _chs[r], selected: r == _row),
                    const SizedBox(width: _gap),
                    Expanded(child: _rowView(r, ws, ppm, gridW)),
                  ]),
                ),
              ),
          ]),
          if (showNow) ...[
            Positioned(
              left: _chanW + _gap + nowX - 1.5,
              top: rulerH - 6,
              width: 3,
              height: rows.length * (_rowH + _rowGap) + 2,
              child: const IgnorePointer(child: ColoredBox(color: AppColors.accent)),
            ),
            Positioned(
              left: _chanW + _gap + nowX - 7,
              top: rulerH - 12,
              child: const IgnorePointer(
                child: Icon(Icons.arrow_drop_down_rounded, size: 14, color: AppColors.accent),
              ),
            ),
          ],
        ]);
      },
    );
  }

  Widget _rowView(int r, double ws, double ppm, double gridW) {
    if (_failed) {
      return const _EmptyRow('Grille indisponible');
    }
    if (_slots == null) {
      return const Shimmer(child: SkeletonBox(height: _rowH, radius: 8));
    }
    final l = _rowSlots(r);
    if (l.isEmpty) return const _EmptyRow('Aucun programme');
    final now = DateTime.now();
    final gridFocused = _grid.hasFocus;
    final cells = <Widget>[];
    for (var i = 0; i < l.length; i++) {
      final s = l[i];
      final st = _min(s.startsAt), en = _min(s.endsAt);
      if (en <= ws || st >= ws + _span) continue;
      var left = (st - ws) * ppm;
      var width = (en - st) * ppm - _rowGap;
      if (left < 0) {
        width += left;
        left = 0;
      }
      // Coupé net au bord droit : la case s'arrête au bord de la grille (coins
      // arrondis, texte « … ») au lieu d'être tronquée au milieu d'une lettre.
      if (left + width > gridW) width = gridW - left;
      if (width < 6) continue;
      final focused = r == _row && i == _col;
      cells.add(Positioned(
        left: left,
        top: 0,
        bottom: 0,
        width: width,
        child: _SlotCell(
          slot: s,
          focused: focused && gridFocused,
          selected: focused,
          airing: s.isAiringAt(now),
          past: s.endsAt.isBefore(now),
          showIcon: r == _row,
        ),
      ));
    }
    return ClipRect(child: Stack(clipBehavior: Clip.none, children: cells));
  }

  Widget _bottomPanel() {
    final ch = _panelCh;
    final s = _panel;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: const Color(0xFF101D16), borderRadius: BorderRadius.circular(12)),
      child: ch == null
          ? const Shimmer(
              child: Row(children: [
                SkeletonBox(width: 580, height: 322),
                SizedBox(width: 56),
                Expanded(child: SkeletonText()),
              ]),
            )
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 580,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LivePreview(
                    key: ValueKey(ch.slug),
                    channel: ch,
                    badge: _badge(s),
                    videoHeight: 250,
                    barHeight: 72,
                    backLabel: 'Retour au guide TV',
                    playFocus: _play,
                  ),
                ),
              ),
              const SizedBox(width: 56),
              Expanded(child: _details(ch, s)),
            ]),
    );
  }

  String _badge(ScheduleSlot? s) {
    if (s == null) return '• DIRECT';
    final now = DateTime.now();
    if (s.startsAt.isAfter(now)) return '• PROCHAINEMENT EN DIRECT';
    return '• DIRECT';
  }

  Widget _details(Channel ch, ScheduleSlot? s) {
    final now = DateTime.now();
    final status = s == null
        ? ''
        : s.isAiringAt(now)
            ? 'EN DIRECT'
            : s.endsAt.isBefore(now)
                ? 'TERMINÉ'
                : 'À VENIR';
    final desc = s == null || s.showSlug.isEmpty
        ? null
        : _shows.putIfAbsent(s.showSlug, () => api.show(s.showSlug));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 14),
      Text('${ch.name.toUpperCase()}  /  ${_dayLabel(_day)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w500, color: AppColors.accent)),
      const SizedBox(height: 10),
      Text(s?.showTitle ?? ch.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 58, fontWeight: FontWeight.w600, height: 1.15)),
      if (s != null) ...[
        const SizedBox(height: 14),
        Text('${s.startLabel} – ${s.endLabel}   •   $status',
            style: TextStyle(
                fontSize: 24,
                color: status == 'EN DIRECT' ? AppColors.accent : AppColors.textMuted,
                letterSpacing: .4)),
      ],
      const SizedBox(height: 22),
      if (desc != null)
        FutureBuilder<Show>(
          future: desc,
          builder: (context, snap) {
            final t = htmlToText(snap.data?.description);
            if (t.isEmpty) return const SizedBox.shrink();
            return Text(t,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 26, color: AppColors.textDim, height: 1.3));
          },
        ),
    ]);
  }
}

class _ChannelCell extends StatelessWidget {
  const _ChannelCell({required this.channel, required this.selected});
  final Channel channel;
  final bool selected;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: _chanW,
        height: _rowH,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: selected ? AppColors.cardFocused : AppColors.card,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(children: [
          SizedBox(
            width: 112,
            height: 48,
            child: NetImage(channel.logo,
                asset: channel.assetLogo, fit: BoxFit.contain, placeholder: const SizedBox.shrink()),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(channel.name.toUpperCase(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w500, height: 1.2)),
          ),
        ]),
      );
}

class _SlotCell extends StatelessWidget {
  const _SlotCell({
    required this.slot,
    required this.focused,
    required this.selected,
    required this.airing,
    required this.past,
    required this.showIcon,
  });
  final ScheduleSlot slot;
  final bool focused, selected, airing, past, showIcon;

  @override
  Widget build(BuildContext context) {
    final border = focused
        ? AppColors.focus
        : airing
            ? AppColors.accent
            : Colors.transparent;
    final bg = focused || airing
        ? const Color(0xFF2E3313)
        : selected
            ? AppColors.cardFocused
            : AppColors.card;
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final icon = showIcon && w > 240
          ? (airing
              ? const Icon(Icons.sensors_rounded, size: 32, color: AppColors.accent)
              : past
                  ? Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.text, width: 2)),
                      child: const Icon(Icons.replay_rounded, size: 24),
                    )
                  : const Icon(Icons.skip_next_rounded, size: 34))
          : null;
      final deco = BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border, width: 3),
      );
      // Programme très étroit (bord de la frise, programme court, défilement en cours) :
      // la case seule, sans texte, pour que rien ne déborde.
      if (w < 48) return Container(decoration: deco);
      final dim = past && !focused;
      return Container(
        clipBehavior: Clip.antiAlias,
        padding: EdgeInsets.symmetric(horizontal: w < 140 ? 10 : 18),
        decoration: deco,
        child: Row(children: [
          Expanded(
            child: ClipRect(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(slot.showTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 26,
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                        color: airing && !focused
                            ? AppColors.focus
                            : dim
                                ? AppColors.textDim
                                : AppColors.text,
                      )),
                  if (w > 110) ...[
                    const SizedBox(height: 6),
                    Text('${slot.startLabel} – ${slot.endLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                        style: TextStyle(
                            fontSize: 24,
                            height: 1.2,
                            color: dim ? AppColors.textMuted : AppColors.text.withValues(alpha: .8))),
                  ],
                ],
              ),
            ),
          ),
          if (icon != null) ...[const SizedBox(width: 10), icon],
        ]),
      );
    });
  }
}

class _EmptyRow extends StatelessWidget {
  const _EmptyRow(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(color: AppColors.card.withValues(alpha: .5), borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: const TextStyle(fontSize: 23, color: AppColors.textMuted)),
      );
}
