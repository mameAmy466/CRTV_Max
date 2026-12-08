import 'package:flutter/material.dart';

import '../../api/tve_api.dart';
import '../../models/models.dart';
import '../../services/app_data.dart';
import '../../utils/format.dart';
import '../actions.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/skeleton.dart';
import '../widgets/focusable.dart';
import 'news_screen.dart' show FilterChipTv;
import 'shell.dart';

/// Guide TV : chaînes à gauche, jours en haut, programmes de la journée.
class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key});

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  late final Future<List<Channel>> _channels =
      AppData.channels.isNotEmpty ? Future.value(AppData.channels) : api.channels(includeNow: true);
  Channel? _channel;
  int _day = 0; // 0 = aujourd'hui

  DateTime get _today => toGroupTime(DateTime.now());

  String _dayLabel(int i) {
    if (i == 0) return 'Aujourd’hui';
    if (i == 1) return 'Demain';
    final d = _today.add(Duration(days: i));
    final n = dayName(d);
    return '${n[0].toUpperCase()}${n.substring(1)} ${d.day}';
  }

  @override
  Widget build(BuildContext context) {
    return TabBody(
      child: FutureBuilder<List<Channel>>(
        future: _channels,
        builder: (context, snap) {
          if (snap.hasError) return const ErrorPanel(message: 'Impossible de charger le guide.');
          if (!snap.hasData) {
            return const Padding(
              padding: EdgeInsets.fromLTRB(96, 20, 96, 110),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 360, child: SkeletonList(count: 8, itemHeight: 84, thumb: false)),
                SizedBox(width: 40),
                Expanded(child: Padding(padding: EdgeInsets.only(top: 170), child: SkeletonList(itemHeight: 92))),
              ]),
            );
          }
          final channels = snap.data!;
          if (channels.isEmpty) return const EmptyPanel('Aucune chaîne.');
          final ch = _channel ?? channels.first;
          return Padding(
            padding: const EdgeInsets.fromLTRB(88, 12, 96, 110),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 376,
                child: SingleChildScrollView(
                  // Marge de 8 px : le cadre de focus (extérieur) n'est pas coupé.
                  padding: const EdgeInsets.all(8),
                  child: Column(children: [
                    for (var i = 0; i < channels.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _ChannelItem(
                          channel: channels[i],
                          selected: channels[i].slug == ch.slug,
                          autofocus: i == 0,
                          onFocus: () => setState(() => _channel = channels[i]),
                        ),
                      ),
                  ]),
                ),
              ),
              const SizedBox(width: 32),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SizedBox(height: 8),
                  const Text('Guide TV', style: TextStyle(fontSize: 52, fontWeight: FontWeight.w400)),
                  const SizedBox(height: 20),
                  HRow(
                    alignStart: false,
                    height: 64,
                    spacing: 12,
                    padding: EdgeInsets.zero,
                    trapLeftEdge: false,
                    children: [
                      for (var i = 0; i < 7; i++)
                        FilterChipTv(
                            label: _dayLabel(i), selected: _day == i, onSelect: () => setState(() => _day = i)),
                    ],
                  ),
                  const SizedBox(height: 26),
                  Expanded(
                    child: AsyncView<List<ScheduleSlot>>(
                      loading: const SkeletonList(itemHeight: 92),
                      key: ValueKey('${ch.slug}-$_day'),
                      load: () => api.schedule(channel: ch.slug, date: isoDate(_today.add(Duration(days: _day)))),
                      isEmpty: (l) => l.isEmpty,
                      empty: const EmptyPanel('Aucun programme pour cette journée.', icon: Icons.event_busy_outlined),
                      builder: (context, slots) => ListView(
                        clipBehavior: Clip.none,
                        children: [
                          for (final s in slots)
                            _SlotItem(
                              slot: s,
                              onSelect: () {
                                if (s.isAiringAt(DateTime.now())) {
                                  Go.channelSlug(context, ch.slug,
                                      title: s.showTitle,
                                      channelName: ch.name,
                                      subtitle: '${s.startLabel} – ${s.endLabel}',
                                      artwork: s.showPoster,
                                      radio: ch.isRadio,
                                      backLabel: 'Retour au guide TV');
                                } else {
                                  Go.show(context, s.showSlug);
                                }
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }
}

class _ChannelItem extends StatelessWidget {
  const _ChannelItem({required this.channel, required this.selected, required this.onFocus, this.autofocus = false});
  final Channel channel;
  final bool selected;
  final VoidCallback onFocus;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TvFocusable(
        outline: true,
        autofocus: autofocus,
        onFocus: onFocus,
        onSelect: onFocus,
        builder: (_, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 96,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: selected ? AppColors.cardFocused : AppColors.card,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(children: [
            SizedBox(
              width: 110,
              child: NetImage(channel.logo,
                  asset: channel.assetLogo, fit: BoxFit.contain, placeholder: const SizedBox.shrink()),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Text(channel.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w400)),
            ),
          ]),
        ),
      );
}

class _SlotItem extends StatelessWidget {
  const _SlotItem({required this.slot, required this.onSelect});
  final ScheduleSlot slot;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final airing = slot.isAiringAt(now);
    final past = slot.endsAt.isBefore(now);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TvFocusable(
        outline: true,
        onSelect: onSelect,
        builder: (_, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 116,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: airing ? const Color(0xFF1C3A2B) : AppColors.card,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Opacity(
            opacity: past && !f ? .55 : 1,
            child: Row(children: [
              SizedBox(
                width: 150,
                child: Text('${slot.startLabel}\n${slot.endLabel}',
                    style: const TextStyle(fontSize: 24, color: AppColors.textDim, height: 1.4)),
              ),
              SizedBox(
                  width: 150,
                  child: ClipRRect(borderRadius: BorderRadius.circular(4), child: NetImage(slot.showPoster))),
              const SizedBox(width: 26),
              Expanded(
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(slot.showTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w400)),
                      if (airing) ...[
                        const SizedBox(height: 12),
                        SizedBox(width: 400, child: ThinProgress(slot.progressAt(now))),
                      ],
                    ]),
              ),
              if (airing) const Padding(padding: EdgeInsets.only(right: 16), child: LiveBadge(large: false)),
            ]),
          ),
        ),
      ),
    );
  }
}
