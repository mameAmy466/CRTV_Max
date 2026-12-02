import 'package:flutter/material.dart';

import '../../api/disk_cache.dart';
import '../../api/tve_api.dart';
import '../../config.dart';
import '../../services/app_data.dart';
import '../../services/settings.dart';
import '../../utils/format.dart';
import '../theme.dart';
import '../widgets/focusable.dart';
import 'shell.dart';

/// Réglages : « Votre expérience CRTV ».
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

enum _Section { playback, language, privacy, about }

class _SettingsScreenState extends State<SettingsScreen> {
  _Section _section = _Section.playback;
  final _s = AppSettings.instance;
  String? _toast;

  String _title(_Section s) => switch (s) {
        _Section.playback => 'Lecture & qualité',
        _Section.language => 'Langue & accessibilité',
        _Section.privacy => 'Confidentialité',
        _Section.about => 'Aide & à propos',
      };

  @override
  Widget build(BuildContext context) {
    return TabBody(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(96, 20, 96, 110),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Votre expérience ${AppData.group?.appName ?? 'CRTV'}',
              style: const TextStyle(fontSize: 58, fontWeight: FontWeight.w400)),
          const SizedBox(height: 14),
          const Text('Personnalisez la lecture sur votre téléviseur.',
              style: TextStyle(fontSize: 28, color: AppColors.textDim)),
          const SizedBox(height: 50),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 476,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final s in _Section.values)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _MenuItem(
                        label: _title(s),
                        selected: s == _section,
                        autofocus: s == _Section.playback,
                        onFocus: () => setState(() {
                          _section = s;
                          _toast = null;
                        }),
                      ),
                    ),
                  const Spacer(),
                  Text('${AppData.group?.appName ?? 'CRTV'} · TV',
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w400)),
                  const SizedBox(height: 14),
                  const Text('Vos contenus, à votre rythme.', style: TextStyle(fontSize: 25, color: AppColors.textDim)),
                  const SizedBox(height: 30),
                ]),
              ),
              const SizedBox(width: 48),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(24, 30, 24, 30),
                  decoration: BoxDecoration(color: const Color(0xFF11271C), borderRadius: BorderRadius.circular(14)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: Text(_title(_section), style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w400)),
                    ),
                    const SizedBox(height: 34),
                    Expanded(child: SingleChildScrollView(clipBehavior: Clip.none, child: _panel())),
                  ]),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _panel() {
    switch (_section) {
      case _Section.playback:
        return ValueListenableBuilder(
          valueListenable: _s.autoplay,
          builder: (_, autoplay, __) => ValueListenableBuilder(
            valueListenable: _s.resume,
            builder: (_, resume, __) => Column(children: [
              const _OptionRow(label: 'Qualité vidéo', value: 'Automatique'),
              _OptionRow(
                label: 'Lecture automatique des directs',
                value: autoplay ? 'Activée' : 'Désactivée',
                onSelect: () => _s.set('autoplay', !autoplay),
              ),
              _OptionRow(
                label: 'Reprendre là où je me suis arrêté',
                value: resume ? 'Activée' : 'Désactivée',
                onSelect: () => _s.set('resume', !resume),
              ),
              const _Note('La qualité s’adapte à votre connexion Internet.'),
            ]),
          ),
        );
      case _Section.language:
        return Column(children: [
          _OptionRow(label: 'Langue de l’interface', value: AppData.group?.language == 'en' ? 'English' : 'Français'),
          const _OptionRow(label: 'Langue audio préférée', value: 'Selon la chaîne'),
          const _OptionRow(label: 'Sous-titres', value: 'Non disponibles'),
          const _Note('Les programmes sont diffusés en français et en anglais selon les éditions.'),
        ]);
      case _Section.privacy:
        return Column(children: [
          _OptionRow(
            label: 'Effacer l’historique de lecture',
            value: 'Effacer',
            onSelect: () async {
              await _s.clearHistory();
              if (mounted) setState(() => _toast = 'Historique de lecture effacé.');
            },
          ),
          _OptionRow(
            label: 'Effacer les données enregistrées',
            value: 'Effacer',
            onSelect: () async {
              await DiskCache.clear();
              api.clearCache();
              if (mounted)
                setState(
                    () => _toast = 'Données enregistrées effacées : elles seront rechargées au prochain démarrage.');
            },
          ),
          _Note(_toast ??
              (AppData.group?.privacyPolicy != null
                  ? htmlToText(AppData.group!.privacyPolicy)
                  : 'L’historique de lecture et les données de l’application sont conservés uniquement sur ce téléviseur.')),
        ]);
      case _Section.about:
        final g = AppData.group;
        return Column(children: [
          _OptionRow(label: 'Version', value: g?.version ?? '1.0.0'),
          if (g?.website != null) _OptionRow(label: 'Site web', value: g!.website!),
          if (g?.email != null) _OptionRow(label: 'Assistance', value: g!.email!),
          if (g?.phone != null) _OptionRow(label: 'Téléphone', value: g!.phone!),
          _OptionRow(label: 'Groupe', value: AppConfig.groupCode),
          if (g?.about != null) _Note(htmlToText(g!.about)),
        ]);
    }
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({required this.label, required this.selected, required this.onFocus, this.autofocus = false});
  final String label;
  final bool selected;
  final VoidCallback onFocus;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TvFocusable(
        autofocus: autofocus,
        onFocus: onFocus,
        onSelect: onFocus,
        builder: (_, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 476,
          height: 92,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: f ? const Color(0xFF0A120E) : (selected ? const Color(0xFF1A3A2B) : const Color(0xFF13261C)),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: f ? AppColors.focus : Colors.transparent, width: 2),
          ),
          child: Text(label, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w400)),
        ),
      );
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({required this.label, required this.value, this.onSelect});
  final String label;
  final String value;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: TvFocusable(
          onSelect: onSelect,
          builder: (_, f) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 88,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            decoration: BoxDecoration(
              color: f ? const Color(0xFF0A120E) : const Color(0xFF173126),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: f ? AppColors.focus : Colors.transparent, width: 2),
            ),
            child: Row(children: [
              Expanded(child: Text(label, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w400))),
              SizedBox(
                width: 320,
                child: Row(children: [
                  Flexible(
                    child: Text(value,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.w400,
                          color: onSelect != null ? AppColors.text : AppColors.textDim,
                        )),
                  ),
                  if (onSelect != null) ...[
                    const SizedBox(width: 10),
                    const Icon(Icons.chevron_right_rounded, size: 32),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      );
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Text(text, style: const TextStyle(fontSize: 26, color: AppColors.textDim, height: 1.4)),
      );
}
